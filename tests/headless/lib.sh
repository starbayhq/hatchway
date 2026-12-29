#!/bin/bash
# Drives the real launcher in a private headless sway session. A case file
# sources this, calls start_session, then uses the helpers below.
#
#   start_session [WxH] [scale]     fresh copy of the tree, sway, launcher (closed)
#   open_launcher | close_launcher  wait until it has, or has given up, the keyboard
#   run_command <id>                as `hatchway run`, e.g. builtin:clipboard-history
#   open_view <id>                  the same, and waits until its view takes keys
#   restart_launcher                new launcher process, same private data
#   crash_launcher                  the same after killing the old one
#   key ctrl+a shift+Home Return    XKB key names, with ctrl, shift, alt, super
#   type_text "fire"                or text on stdin; TYPE_DELAY=ms between keys
#   state [jq option…] '.selected.title'    jq filter over the launcher's state
#   items queryInput [property…]    every item with that objectName, as JSON
#   window_get glassy zoom          LauncherWindow properties by name, as JSON
#   call <method> [json]            backend RPC, as `hatchway call`
#   wait_for <jq> <expected>        polls; WAIT_TIMEOUT=ms (5000)
#   check <label> <jq> <expected>   wait_for, reported as ok or FAIL
#   check_output <label> <expected> <command…>    the same for what a command prints,
#                                   e.g. check_output "copied" fire get_clipboard
#   check_background <label> <expected>    the same for background_text
#   settle                          until the state stops changing
#   click <x> <y> [count] | drag <x1> <y1> <x2> <y2> | hover <x> <y>
#   char_xy queryInput 3            "x y" of a character boundary, for click and drag
#   center '.queryInput'            "x y" of any state object with x, y, width, height
#   set_clipboard <<<text | get_clipboard
#   background_text [clear]         text in the window under the launcher, where keys and pastes land
#   ime on | off | preedit <text> | commit <text>
#   spy <command…>                  in before_launch: logs them like the stubs, then runs them
#   calls [command] | call_count <command> | stub_output <command> [first arg] <<<text | forget_calls
#   set_output <WxH> <scale> | shot <name>
#   submap                          Hyprland's current submap, with HEADLESS_HYPRLAND=1
#
# Coordinates are logical pixels. A case may set HEADLESS_HYPRLAND=1 to have the
# launcher think Hyprland runs, and define before_launch, which is called with
# the session's files in place. QML errors and warnings in the shell log fail the
# case, except those matching the regex HEADLESS_EXPECT. HEADLESS_SOURCE picks another tree to copy,
# HEADLESS_SHOTS the screenshot folder, HEADLESS_KEEP=1 keeps the session's files.

set -uo pipefail
headless_here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
headless_repo=$(cd -- "$headless_here/../.." && pwd -P)
headless_omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
headless_case=$(basename -- "$0" .case.sh)
HEADLESS_SHOTS=${HEADLESS_SHOTS:-/tmp/hatchway-headless-shots-$UID}
headless_fail=0
headless_sandbox=
HEADLESS_DIR=

# Nothing here may reach the desktop running the tests. Remember where it is to
# compare against, then forget it, so even a bare wtype in a case has no target.
headless_live_runtime=${XDG_RUNTIME_DIR:-/run/user/$UID}
headless_live_display=${WAYLAND_DISPLAY:-wayland-0}
[[ $headless_live_display == /* ]] || headless_live_display=$headless_live_runtime/$headless_live_display
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=/nonexistent

pass() { printf '  ok    %s\n' "$1"; }
bad() {
  printf '  FAIL  %s\n' "$1"
  headless_fail=1
  [[ $headless_sandbox ]] || return 0
  local underneath
  underneath=$(background_text 2>/dev/null) && [[ $underneath ]] && printf '        the window underneath has "%s"\n' "$underneath"
  shot "FAIL-$headless_case" >/dev/null && printf '        screenshot %s\n' "$HEADLESS_SHOTS/FAIL-$headless_case.png"
}
die() { printf '  FAIL  %s\n' "$1" >&2; exit 1; }

headless_missing() {
  local tool
  for tool in bwrap sway swaymsg wtype grim qs jq socat node wl-copy wl-paste dbus-daemon; do
    command -v "$tool" >/dev/null || { echo "$tool is not installed"; return 0; }
  done
  [[ -f $headless_omarchy/shell/Commons/qmldir && -f $headless_omarchy/shell/Ui/qmldir ]] || { echo "Omarchy's shell is not at $headless_omarchy/shell"; return 0; }
  bwrap --ro-bind / / --unshare-all true 2>/dev/null || { echo "bwrap cannot create a sandbox here"; return 0; }
  return 1
}

# Checked before every call that talks to a compositor.
require_private() {
  [[ $HEADLESS_DIR == /tmp/hatchway-headless.?????? && -f $HEADLESS_DIR/.hatchway-headless
    && $XDG_RUNTIME_DIR == "$HEADLESS_DIR/run" && $WAYLAND_DISPLAY == "$HEADLESS_DIR/run/wayland-1"
    && $SWAYSOCK == "$HEADLESS_DIR/run/sway.sock"
    && ! $XDG_RUNTIME_DIR -ef $headless_live_runtime && ! $WAYLAND_DISPLAY -ef $headless_live_display ]] ||
    die "refusing to run: this is not the private session"
}

prepare_files() {
  local size=$1 scale=$2 d=$HEADLESS_DIR theme icon color letter
  local config=$d/home/.config data=$d/home/.local/share state=$d/home/.local/state
  mkdir -p "$d"/{run,logs,fakebin,stub-output,icons,plugin,app-window} "$config/hatchway" "$data" "$state/omarchy/current/theme" \
    "$d"/omarchy/{shell/plugins/menu,default/omarchy,default/i18n}

  # The plugin: what is in the working tree right now.
  tar -C "${HEADLESS_SOURCE:-$headless_repo}" --exclude=./.git --exclude=./tests \
    --warning=no-file-changed -cf - . | tar -C "$d/plugin" -xf -
  [[ -f $d/plugin/Launcher.qml ]] || die "could not copy the working tree"

  # Omarchy's own QML modules, with our shell.qml in place of its.
  cp -rL -- "$headless_omarchy"/shell/{Commons,Ui,services} "$d/omarchy/shell/"
  cp -L -- "$headless_omarchy/shell/plugins/menu/MenuModel.js" "$d/omarchy/shell/plugins/menu/"
  cp -rL -- "$headless_omarchy"/default/i18n/{en,locales.json} "$d/omarchy/default/i18n/"
  cp -- "$headless_here/harness.qml" "$d/omarchy/shell/shell.qml"
  cp -- "$headless_here/app-window.qml" "$d/app-window/shell.qml"
  cp -- "$headless_here/omarchy-menu.jsonc" "$d/omarchy/default/omarchy/"
  theme=$headless_omarchy/themes/${HEADLESS_THEME:-tokyo-night}
  cp -L -- "$theme"/*.toml "$state/omarchy/current/theme/"
  basename -- "$theme" >"$state/omarchy/current/theme.name"
  # The exchange rates are the launcher's only network request.
  echo '{"currencyRates": false, "clockFormat": "24h"}' >"$config/hatchway/config.json"

  cp -- "$headless_here"/{apps.json,session.sh,input-devices.js,fake-hyprland.js} "$d/"
  while IFS=$'\t' read -r icon color letter; do
    printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="4" y="4" width="56" height="56" rx="14" fill="%s"/><text x="32" y="44" font-family="sans-serif" font-size="34" font-weight="bold" fill="#fff" text-anchor="middle">%s</text></svg>' \
      "$color" "$letter" >"$d/icons/$icon.svg"
  done < <(jq -r '.[] | [.icon, .color, .name[0:1]] | @tsv' "$d/apps.json")

  # A logging stub under every name that acts on the machine or the desktop.
  # pkill matters most: ClipboardWatcher uses it on processes by name.
  local names=("$headless_omarchy"/bin/omarchy* /usr/bin/omarchy*)
  names=("${names[@]##*/}")
  (cd "$d/fakebin" && tee -- "${names[@]}" hyprctl uwsm uwsm-app gtk-launch gio xdg-open notify-send \
    pkill killall systemctl loginctl busctl powerprofilesctl pactl wpctl playerctl brightnessctl \
    setsid systemd-run xdg-terminal-exec <"$headless_here/stub.sh" >/dev/null && chmod +x -- *)
  echo '[]' >"$d/stub-output/hyprctl.clients"
  echo ok >"$d/stub-output/hyprctl.dispatch"
  : >"$d/calls.log"

  printf 'output HEADLESS-1 mode --custom %s scale %s\nxwayland disable\ndefault_border none\n' "$size" "$scale" >"$d/sway.conf"
  # No service directories: nothing on this bus can start a program.
  printf '<busconfig><type>session</type><listen>unix:path=%s/run/bus</listen><auth>EXTERNAL</auth><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>\n' "$d" >"$d/bus.conf"
}

start_session() {
  local why
  if why=$(headless_missing); then echo "  skip  $why"; exit 0; fi
  umask 077
  HEADLESS_DIR=$(mktemp -d /tmp/hatchway-headless.XXXXXX) || die "no temp directory"
  touch "$HEADLESS_DIR/.hatchway-headless"
  trap 'exit 130' INT TERM HUP
  trap 'headless_status=$?; trap - EXIT; stop_session; exit $((headless_status ? headless_status : headless_fail))' EXIT
  mkdir -p -m 700 -- "$HEADLESS_SHOTS"
  prepare_files "${1:-1280x800}" "${2:-1}"
  if declare -F before_launch >/dev/null; then before_launch; fi

  local home=$HEADLESS_DIR/home variable
  local environment=(
    HEADLESS_DIR="$HEADLESS_DIR" HEADLESS_HYPRLAND="${HEADLESS_HYPRLAND:-}" PATH="$HEADLESS_DIR/fakebin:/usr/bin" HOME="$home" USER="${USER:-tester}" SHELL=/bin/bash
    LANG=C.UTF-8 TZ=UTC OMARCHY_PATH="$HEADLESS_DIR/omarchy"
    XDG_RUNTIME_DIR="$HEADLESS_DIR/run" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share"
    XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache" XDG_CURRENT_DESKTOP=sway
    WAYLAND_DISPLAY="$HEADLESS_DIR/run/wayland-1" SWAYSOCK="$HEADLESS_DIR/run/sway.sock"
    DBUS_SESSION_BUS_ADDRESS="unix:path=$HEADLESS_DIR/run/bus"
  )
  for variable in "${environment[@]}"; do export "${variable?}"; done
  require_private

  # Own process, network and IPC namespaces, no devices, and only the session's
  # directory writable: the launcher can't see the real home, runtime directory
  # or processes, and closing the sandbox takes everything in it along.
  env -i "${environment[@]}" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
    QT_QPA_PLATFORM=wayland LIBGL_ALWAYS_SOFTWARE=1 \
    bwrap --unshare-all --die-with-parent --ro-bind / / --dev /dev --proc /proc \
    --tmpfs /run --tmpfs /home --tmpfs /tmp --tmpfs /etc/profile.d --bind "$HEADLESS_DIR" "$HEADLESS_DIR" \
    --chdir "$HEADLESS_DIR" bash "$HEADLESS_DIR/session.sh" </dev/null &>"$HEADLESS_DIR/logs/session.log" &
  headless_sandbox=$!
  wait_ready
}

wait_ready() {
  local deadline=$((${EPOCHREALTIME/./} + 30000000)) now
  until now=$(state '[.loaded, .ready, (.candidates // 0) > 0, .error] | @csv' 2>/dev/null) && [[ $now == true,true,true,* ]]; do
    if [[ $now == *'"' ]] || ! kill -0 "$headless_sandbox" 2>/dev/null || ((${EPOCHREALTIME/./} > deadline)); then
      tail -n 25 "$HEADLESS_DIR"/logs/*.log >&2
      die "the launcher did not load${now:+ ($now)}"
    fi
    sleep 0.05
  done
  settle
}

stop_session() {
  [[ $HEADLESS_DIR == /tmp/hatchway-headless.?????? && -f $HEADLESS_DIR/.hatchway-headless ]] || return 0
  if [[ $headless_sandbox ]]; then
    local errors
    errors=$(grep -E 'scene:.*(Error:|Binding loop|Unable to assign)' "$HEADLESS_DIR/logs/shell.log" | grep -vE "${HEADLESS_EXPECT:-^$}" | sort | uniq -c)
    [[ $errors ]] && bad "QML errors in the shell log:"$'\n'"$errors"
    kill "$headless_sandbox" 2>/dev/null
    wait "$headless_sandbox" 2>/dev/null
    headless_sandbox=
  fi
  # wl-copy runs outside the sandbox and leaves with the compositor. Anything
  # still carrying this session's directory in its environment is ours.
  local tries pids
  for tries in {1..40}; do
    pids=$(session_pids)
    [[ $pids ]] || break
    ((tries == 20)) && kill $pids 2>/dev/null
    sleep 0.05
  done
  [[ $pids ]] && { echo "  FAIL  processes left behind: $pids"; headless_fail=1; }
  if [[ ${HEADLESS_KEEP:-} ]]; then echo "        kept $HEADLESS_DIR"; else rm -rf -- "$HEADLESS_DIR"; fi
}

session_pids() {
  local found
  found=$(env -u HEADLESS_DIR grep -lzFx -- "HEADLESS_DIR=$HEADLESS_DIR" /proc/[0-9]*/environ 2>/dev/null)
  found=${found//\/proc\//}
  echo ${found//\/environ/}
}

session_shell_pid() {
  local pid
  for pid in $(session_pids); do
    # A short-lived helper can exit between the two reads of /proc.
    if [[ $(tr '\0' ' ' 2>/dev/null <"/proc/$pid/cmdline") == "qs --no-color -p $HEADLESS_DIR/omarchy/shell " ]]; then
      echo "$pid"
      return 0
    fi
  done
  return 1
}

# ------------------------------------------------------------------ launcher

request() { printf '%s\n' "$1" | socat -t 10 - "UNIX-CONNECT:$HEADLESS_DIR/run/harness.sock"; }
state() { request '{"op":"state"}' | jq -r "${@:-.}"; }
items() { request "$(jq -cn --arg name "$1" '{op: "items", name: $name, properties: $ARGS.positional}' --args -- "${@:2}")" | jq .; }
window_get() { request "$(jq -cn '{op: "window", properties: $ARGS.positional}' --args -- "$@")" | jq .; }
call() { request "$(jq -cn --arg method "$1" --argjson data "${2:-null}" '{op: "call", method: $method, data: $data}')" | jq .; }
# As its hotkey does, back when it takes keys.
open_view() {
  run_command "$1"
  wait_for '.opened and .hasKeyboard and .contentRevealed and (.searchPending | not)' true || die "$1 did not open"
}
run_command() { request "$(jq -cn --arg id "$1" '{op: "run", id: $id}')" >/dev/null; }

open_launcher() {
  # Just after a close, hasKeyboard is still true until sway has moved the
  # keyboard to the window; reopening then would mistake it for the new one.
  wait_for '.opened == .hasKeyboard' true || die "the launcher kept the keyboard after closing"
  request '{"op":"show"}' >/dev/null
  wait_for '.opened and .hasKeyboard and .contentRevealed and (.searchPending | not)' true || die "the launcher did not open"
}
close_launcher() {
  request '{"op":"hide"}' >/dev/null
  wait_for '.opened or .hasKeyboard' false || die "the launcher did not close"
}
restart_launcher() {
  touch "$HEADLESS_DIR/restart"
  request '{"op":"quit"}' >/dev/null
  while [[ -e $HEADLESS_DIR/restart ]]; do sleep 0.02; done
  wait_ready
}

crash_launcher() {
  local pid
  pid=$(session_shell_pid) || die "could not find the private shell"
  touch "$HEADLESS_DIR/restart"
  kill -9 "$pid" || die "could not stop the private shell"
  while [[ -e $HEADLESS_DIR/restart ]]; do sleep 0.02; done
  wait_ready
}
submap() { cat -- "$HEADLESS_DIR/submap"; }

# Leaves the last value in $got, for a caller's failure message.
wait_for() {
  local deadline=$((${EPOCHREALTIME/./} + ${WAIT_TIMEOUT:-5000} * 1000))
  while :; do
    got=$(state "$1" 2>&1)
    [[ $got == "$2" ]] && return 0
    ((${EPOCHREALTIME/./} < deadline)) || return 1
    sleep 0.02
  done
}
check_output() {
  local deadline=$((${EPOCHREALTIME/./} + ${WAIT_TIMEOUT:-5000} * 1000)) output
  until output=$("${@:3}") && [[ $output == "$2" ]]; do
    ((${EPOCHREALTIME/./} < deadline)) || { bad "$1 (wanted $2, got $output)"; return; }
    sleep 0.02
  done
  pass "$1"
}
check_background() { check_output "$1" "$2" background_text; }
check() { if wait_for "$2" "$3"; then pass "$1"; else bad "$1 (wanted $3, got $got)"; fi; }

settle() {
  local before after=
  for _ in {1..100}; do
    before=$after
    after=$(state 'del(.queryInput.caret, .filterInput.caret)')
    [[ $before && $before == "$after" && $after != *'"searchPending": true'* ]] && return 0
    sleep 0.1
  done
  return 1
}

# --------------------------------------------------------------------- input

key() {
  require_private
  local chord part arguments
  for chord; do
    arguments=()
    local parts=(${chord//+/ })
    for part in "${parts[@]::${#parts[@]}-1}"; do arguments+=(-M "${part/#super/logo}"); done
    wtype "${arguments[@]}" -k "${parts[-1]}" || die "wtype could not press $chord"
  done
}
type_text() {
  require_private
  if (($#)); then printf %s "$1"; else cat; fi | wtype ${TYPE_DELAY:+-d "$TYPE_DELAY"} -
}

# Commands for input-devices.js, one per argument. Returns once the compositor
# has passed them on, so keys pressed next arrive after them.
input() {
  require_private
  local reply
  reply=$(printf '%s\n' "$@" | socat -t 10 - "UNIX-CONNECT:$HEADLESS_DIR/run/input.sock")
  [[ $reply == ok ]] || die "input-devices.js: ${reply:-no answer} ($*)"
}
move() { echo "move $1 $2 $(state '.screen | "\(.width) \(.height)"')"; }
# Comes in over a few pixels: a row answers to movement inside it, not to entry.
hover() {
  local x=${1%.*}
  input "$(move $((x - 6)) "$2")" "$(move $((x - 3)) "$2")" "$(move "$1" "$2")"
}
click() {
  local commands=("$(move "$1" "$2")") i
  for ((i = 0; i < ${3:-1}; i++)); do commands+=(press release); done
  input "${commands[@]}"
}
# Ten steps; jq does the sums, since a rectangle may have fractions.
drag() {
  local size points
  size=$(state '.screen | "\(.width) \(.height)"')
  mapfile -t points < <(jq -rn --arg size "$size" '[$ARGS.positional[] | tonumber] as [$x1, $y1, $x2, $y2]
    | range(0; 11) | "move \($x1 + ($x2 - $x1) * . / 10) \($y1 + ($y2 - $y1) * . / 10) \($size)"' --args -- "$@")
  input "${points[0]}" press "${points[@]:1}" release
}
char_xy() { request "$(jq -cn --arg name "$1" --argjson position "$2" --argjson index "${3:-0}" '{op: "char", name: $name, position: $position, index: $index}')" | jq -r '"\(.x | round) \(.y | round)"'; }
center() { state "$1 | \"\\(.x + .width / 2 | round) \\(.y + .height / 2 | round)\""; }

set_clipboard() { require_private; wl-copy >/dev/null 2>&1; }
get_clipboard() { require_private; wl-paste --no-newline 2>/dev/null; }
background_text() { echo "${1:-read}" | socat -t 10 - "UNIX-CONNECT:$HEADLESS_DIR/run/app-window.sock" | jq -r .text; }
ime() { input "$*"; }

# --------------------------------------------------------------- surroundings

calls() { jq -c --arg command "${1:-}" 'select($command == "" or .command == $command)' "$HEADLESS_DIR/calls.log"; }
spy() {
  local name
  for name; do
    sed "s|^exit 0$|exec /usr/bin/$name \"\$@\"|" "$headless_here/stub.sh" >"$HEADLESS_DIR/fakebin/$name"
    chmod +x "$HEADLESS_DIR/fakebin/$name"
  done
}
call_count() { calls "$1" | wc -l; }
forget_calls() { : >"$HEADLESS_DIR/calls.log"; request '{"op":"forget"}' >/dev/null; }
stub_output() { cat >"$HEADLESS_DIR/stub-output/$1${2:+.$2}"; }

# WxH in physical pixels, as in a monitor's mode.
set_output() {
  require_private
  swaymsg -q "output HEADLESS-1 mode --custom $1 scale $2" || die "swaymsg: output $1 scale $2"
  wait_for "((.window.devicePixelRatio - $2) | fabs) < 0.01
    and ((.screen.width - ${1%x*} / $2) | fabs) < 1 and ((.screen.height - ${1#*x} / $2) | fabs) < 1
    and (if .opened then .window.width == .screen.width and .window.height == .screen.height
         else .window.width > 0 and .window.width <= .screen.width and .window.height > 0 and .window.height <= .screen.height end)" true ||
    die "the launcher did not take $1 at scale $2"
}
shot() {
  require_private
  settle
  grim -o HEADLESS-1 "$HEADLESS_SHOTS/$1.png" && printf '  shot  %s\n' "$HEADLESS_SHOTS/$1.png"
}
