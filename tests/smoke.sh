#!/bin/bash
# --status only reads the running launcher and Hyprland, even during sleep.
# Without it, run on an idle desktop. This opens and closes the launcher.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
cli=bin/hatchway
fail=0
pass() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }

# Read the layer's own monitor: a hidden surface can still be on the last
# output used. Only an open launcher needs to follow the focused output.
desktop_status() {
  local opened map layer fits keyboard focused power scale
  opened=$(omarchy-shell hatchway isOpen) || return 1
  map=$(hyprctl submap) || return 1
  layer=$(hyprctl repl '
    for _, l in ipairs(hl.get_layers()) do
      if l.namespace == "hatchway" and l.mapped and l.monitor then
        local m = l.monitor
        local w, h = m.width, m.height
        if m.transform % 2 == 1 then w, h = h, w end
        w, h = w / m.scale, h / m.scale
        local full = math.abs(l.w - w) <= 1 and math.abs(l.h - h) <= 1
        local fits = l.w > 0 and l.h > 0 and l.w <= w + 1 and l.h <= h + 1
        return string.format("%s %d %s %s %g", full and "full" or fits and "small" or "invalid", l.keyboard_interactivity or l.interactivity,
                             tostring(m.focused), m.dpms_status and "awake" or "asleep", m.scale)
      end
    end') || return 1
  read -r fits keyboard focused power scale <<<"$layer"
  [[ ( $fits == full || ( $opened == false && $fits == small ) ) && -n $scale && -n $map ]] ||
    { bad "expected a mapped layer fitting its monitor and covering it when open"; return 1; }
  printf '        %s at %s×, open=%s, keyboard=%s, submap=%s\n' "$power" "$scale" "$opened" "$keyboard" "$map"
  [[ -z ${1:-} || $opened == "$1" ]] || return 1
  if [[ $opened == true ]]; then
    [[ $keyboard == 1 && $map == hatchway && $focused == true && $power == awake ]]
  else
    [[ $opened == false && $keyboard == 0 && $map != hatchway ]]
  fi
}

if (( $# )); then
  [[ $# == 1 && $1 == --status ]] || { echo "usage: tests/smoke.sh [--status]" >&2; exit 2; }
  desktop_status && exit 0
  bad "inconsistent launcher or desktop state"
  exit 1
fi

echo "doctor"
$cli doctor | sed 's/^/  /' || fail=1

echo "ipc"
[[ $($cli call foo.bar) == '{"ok":false,"error":"Unknown method foo.bar"}' ]] && pass "unknown methods are errors" || bad "unknown methods are errors"
$cli call settings.getGeneralSettings | grep -q '"popToRootTimeout"' && pass "settings document loaded" || bad "settings document loaded"

echo "root search"
search() { $cli call rootSearch.search "{\"query\":\"$1\"}"; }
first() { search "$1" | jq -r '.data[0].rows[0].title // ""'; }
[[ $(first nightlight) =~ ^Nightlight(\ On|\ Off)?$ ]] && pass "Omarchy menu items are searchable (nightlight)" || bad "Omarchy menu items are searchable (nightlight)"
[[ $(first "") != "" ]] && pass "empty root has sections" || bad "empty root has sections"
search zzzz-no-match | grep -q '"id":"fallback-commands"' && pass "fallback section for unmatched queries" || bad "fallback section for unmatched queries"
count=$($cli call system.info | jq -r '.data.candidates // 0')
(( count > 300 )) && pass "$count candidates (apps + Omarchy menu)" || bad "only $count candidates"

# The surface is mapped before the first open, so time the commit that takes or
# gives back the keyboard (Hyprland sends no event for it), polled over IPC.
echo "toggle latency (show -> keyboard taken, hide -> given back; budget 100 ms)"
ki() { hyprctl repl "for _, l in ipairs(hl.get_layers()) do if l.namespace == 'hatchway' then return l.keyboard_interactivity or l.interactivity end end return -1" 2>/dev/null; }
until_ki() { local deadline=$(( $(date +%s%N) + 1000000000 )); until [[ $(ki) == "$1" ]]; do (( $(date +%s%N) < deadline )) || return 1; done; }
if ! hyprctl -j monitors | jq -e 'any(.[]; .focused and .dpmsStatus == true)' >/dev/null; then
  bad "toggle latency requires an awake, focused display"
  exit 1
fi
desktop_status false && [[ $(hyprctl submap) == default ]] || { bad "start with Hatchway closed in the default submap"; exit 1; }
pass "surface mapped without the keyboard before show"
active_window() { hyprctl -j activewindow | jq -er '.address // "none"'; }
# A failed show can still have entered the Hatchway submap. Always close
# the launcher we opened, including on interruption.
trap 'exit 1' INT TERM HUP
worst=0
for i in 1 2 3 4 5; do
  before=$(active_window) || { bad "could not read the active window"; exit 1; }
  trap '$cli hide' EXIT
  t0=$(date +%s%N); $cli show && until_ki 1 || { bad "run $i: launcher never took the keyboard"; exit 1; }
  show_ms=$(( ($(date +%s%N) - t0) / 1000000 )); sleep 0.3
  desktop_status true || { bad "run $i: expected Hatchway on the focused display with its submap"; exit 1; }
  t1=$(date +%s%N); $cli hide && until_ki 0 || { bad "run $i: launcher kept the keyboard"; exit 1; }
  trap - EXIT
  hide_ms=$(( ($(date +%s%N) - t1) / 1000000 )); sleep 0.3
  [[ $(hyprctl submap) == default && $(active_window) == "$before" ]] || { bad "run $i: focus or the default submap did not return"; exit 1; }
  printf '        run %d: show %3d ms, hide %3d ms\n' "$i" "$show_ms" "$hide_ms"
  (( show_ms > worst )) && worst=$show_ms
  (( hide_ms > worst )) && worst=$hide_ms
done
(( worst > 0 && worst < 100 )) && pass "worst toggle ${worst} ms" || bad "worst toggle ${worst} ms"

exit $fail
