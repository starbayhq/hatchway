#!/bin/bash
# The shortcuts beside app names follow the desktop without a scan on every close.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
HEADLESS_HYPRLAND=1

binding() { printf 'SUPER + %s → Browser\texec\tomarchy-launch-browser\n' "$1" | stub_output omarchy-menu-keybindings; }
before_launch() {
  mkdir "$HEADLESS_DIR/omarchy/bin"
  echo '# --records' >"$HEADLESS_DIR/omarchy/bin/omarchy-menu-keybindings"
  echo 'exec setsid uwsm-app -- folio' >"$HEADLESS_DIR/omarchy/bin/omarchy-launch-files"
  cat >"$HEADLESS_DIR/fakebin/omarchy-menu-keybindings" <<'SH'
#!/bin/bash
trap 'touch "$HEADLESS_DIR/stopped"; exit 1' TERM
cat "$HEADLESS_DIR/stub-output/omarchy-menu-keybindings"
echo read >>"$HEADLESS_DIR/reads"
while [[ -e $HEADLESS_DIR/hold ]]; do sleep 0.02; done
[[ ! -e $HEADLESS_DIR/fail ]]
SH
  binding B
  echo initial | stub_output hyprctl --batch
  echo firefox.desktop | stub_output omarchy-cmd-default-browser
  echo org.example.Terminal.desktop | stub_output xdg-terminal-exec
}
start_session
event() { printf 'event %s\n' "$1" | socat - "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/headless/.socket.sock" >/dev/null; }
shortcut() { call rootSearch.search "{\"query\":\"$1\"}" | jq -r '.data[0].rows[0].hotkey'; }
reads() { wc -l <"$HEADLESS_DIR/reads"; }

check_output "reads the browser shortcut on startup" 'Super B' shortcut firefox
open_launcher
close_launcher
sleep 0.6
[[ $(reads) == 1 ]] && pass "closing alone needs no new scan" || bad "repeated shortcut scan"

touch "$HEADLESS_DIR/hold"
binding C
event 'configreloaded>>'
check_output "a reload starts a scan" 2 reads
open_launcher
binding D
event 'activelayout>>keyboard,English (US)'
rm "$HEADLESS_DIR/hold"
sleep 0.3
check_output "a late result leaves the open list alone" 'Super B' shortcut firefox
close_launcher
check_output "closing picks up the latest layout" 'Super D' shortcut firefox

echo org.example.Music.desktop | stub_output omarchy-cmd-default-browser
echo changed >"$XDG_CONFIG_HOME/mimeapps.list"
check_output "a new default moves its shortcut" 'Super D' shortcut music
echo firefox.desktop | stub_output omarchy-cmd-default-browser
echo restored >"$XDG_CONFIG_HOME/mimeapps.list.new"
mv "$XDG_CONFIG_HOME/mimeapps.list.new" "$XDG_CONFIG_HOME/mimeapps.list"
check_output "replacing the file moves it back" 'Super D' shortcut firefox
touch "$HEADLESS_DIR/fail"
binding F
event 'activelayout>>keyboard,English (UK)'
check_output "a layout change starts a scan" 6 reads
sleep 0.3
check_output "a failed read keeps the previous shortcut" 'Super D' shortcut firefox
rm "$HEADLESS_DIR/fail"
open_launcher
close_launcher
check_output "a later close retries it" 'Super F' shortcut firefox

open_launcher
binding G
echo changed | stub_output hyprctl --batch
close_launcher
check_output "a runtime binding changes without a reload event" 'Super G' shortcut firefox

open_launcher
binding H
mkdir -p "$XDG_CONFIG_HOME/hypr/custom"
echo '-- changed Lua command' >"$XDG_CONFIG_HOME/hypr/custom/bindings.lua"
close_launcher
check_output "a Lua change matters even with identical live binds" 'Super H' shortcut firefox

echo org.example.Music.desktop | stub_output omarchy-cmd-default-browser
echo changed >"$XDG_CONFIG_HOME/sway-mimeapps.list"
check_output "a desktop-specific default changes while closed" 'Super H' shortcut music

sed -i '2i [[ ! -e $HEADLESS_DIR/no-browser ]] || exit 1' "$HEADLESS_DIR/fakebin/omarchy-cmd-default-browser"
touch "$HEADLESS_DIR/no-browser"
event 'configreloaded>>'
check_output "a missing default clears the old hint" null shortcut music
rm "$HEADLESS_DIR/no-browser"
open_launcher
close_launcher
check_output "a failed default lookup is retried with unchanged binds" 'Super H' shortcut music

# Shorten the deadline only for the deliberately stalled records helper.
cat >"$HEADLESS_DIR/fakebin/timeout" <<'SH'
#!/bin/bash
if [[ $1 == -k && $4 == bash && $6 == *'omarchy-menu-keybindings --records'* && -f $HEADLESS_DIR/hold ]]; then
  set -- "$1" "$2" 0.6 "${@:4}"
fi
exec /usr/bin/timeout "$@"
SH
chmod +x "$HEADLESS_DIR/fakebin/timeout"
touch "$HEADLESS_DIR/hold"
binding I
event 'configreloaded>>'
check_output "a stuck records helper is stopped" "" test -f "$HEADLESS_DIR/stopped"
check_output "partial records leave the last hint intact" 'Super H' shortcut music
rm "$HEADLESS_DIR/hold"
open_launcher
close_launcher
check_output "a later close can refresh again" 'Super I' shortcut music

open_launcher
binding J
printf 'ALT + A → Quick Log\texec\t~/.local/bin/logbook-entry https://quick.example.test/\n' >>"$HEADLESS_DIR/stub-output/omarchy-menu-keybindings"
: | stub_output hyprctl --batch
close_launcher
check_output "an empty check falls back to Omarchy's help" 'Super J' shortcut music
open_launcher
key ctrl+comma
type_text logbook
key Return
check "Quick Log's shortcut suggests its address" .query https://quick.example.test
exit $headless_fail
