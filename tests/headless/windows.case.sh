#!/bin/bash
# Switching to an open window: from its app in root search and from Switch Windows.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

window() { jq -cn --arg address "$1" --argjson used "$2" --arg class "$3" --arg title "$4" --arg workspace "$5" \
  '{address: $address, focusHistoryID: $used, class: $class, title: $title, workspace: {name: $workspace}, mapped: true, size: [800, 600], pid: 1}'; }
windows() { jq -cs . | stub_output hyprctl clients; }
before_launch() { { window 0xa1 0 foot "~/code" 1; window 0xb2 2 firefox "Hatchway - Mozilla Firefox" 2; window 0xb3 1 firefox "Weather - Mozilla Firefox" 3; } | windows; }
start_session 1280x800 1
echo '{"address": "0xb3"}' | stub_output hyprctl activewindow
echo '{"id": 4}' | stub_output hyprctl activeworkspace
dispatched() { calls hyprctl | jq -r 'select(.args[0] == "dispatch") | .args[1]' | sed -n "${1:-1}p"; }
titles='[.rows[].title] | join("|")'

echo "an app that is open"
open_launcher
type_text "firef"
settle
key Return
check_output "Enter goes to its last used window" 'hl.dsp.focus({ window = "address:0xb3" })' dispatched
check "and starts nothing" '[(.launches | length), .opened] | map(tostring) | join(" ")' "0 false"
open_launcher
type_text "firef"
settle
key shift+Return
check "Shift+Enter opens another" '[.launches[].id] | join(" ")' firefox
open_launcher
type_text "calen"
settle
key Return
check "an app without a window starts" '[.launches[].id] | last' "$(jq -r '.[] | select(.name | test("calen"; "i")) | .id' "$HEADLESS_DIR/apps.json")"

echo "the switcher"
forget_calls
open_view builtin:switch-windows
check "lists windows, the last used one first and this one last" "$titles" "Weather - Mozilla Firefox|Hatchway - Mozilla Firefox|~/code"
key Return
check_output "Enter goes back to it" 'hl.dsp.focus({ window = "address:0xb3" })' dispatched
check_output "and raises it" 'hl.dsp.window.alter_zorder({ mode = "top", window = "address:0xb3" })' dispatched 2
forget_calls
open_view builtin:switch-windows
type_text "hatch"
check "typing finds one by its title" "$titles" "Hatchway - Mozilla Firefox"
echo '{"address": "0xb2"}' | stub_output hyprctl activewindow
key ctrl+Return
check_output "Ctrl+Enter brings it here first" 'hl.dsp.window.move({ workspace = "4", window = "address:0xb2" })' dispatched 1
check_output "then goes to it" 'hl.dsp.focus({ window = "address:0xb2" })' dispatched 2

echo "closing windows"
open_view builtin:switch-windows
settle
key ctrl+u
settle
shot windows
key Down
forget_calls
{ window 0xa1 0 foot "~/code" 1; window 0xb3 1 firefox "Weather - Mozilla Firefox" 3; } | windows
key ctrl+d
check_output "Ctrl+D asks the window to close" 'hl.dsp.window.close({ window = "address:0xb2" })' dispatched
check "and the launcher stays" .opened true
close_launcher
{ window 0xa1 0 foot "~/code" 1; window 0xa2 1 foot "~/notes" 1; window 0xb3 2 firefox "Weather - Mozilla Firefox" special:minimized; } | windows
open_view builtin:switch-windows
check "the next time shows what is open then" "$titles" "~/notes|Weather - Mozilla Firefox|~/code"
key ctrl+shift+d
check "closing all of them asks" .alert "Close All Windows"
forget_calls
sleep 0.3
key Return
check_output "and closes each" 2 bash -c 'jq -r "select(.args[0] == \"dispatch\") | .args[1]" "$HEADLESS_DIR/calls.log" | grep -c window.close'
key Down
forget_calls
key Return
check_output "a minimized one comes back to this workspace" 'hl.dsp.window.move({ workspace = "4", window = "address:0xb3" })' dispatched
# A Hyprland that doesn't know the Lua form.
echo '{"address": "0xb3"}' | stub_output hyprctl activewindow
sleep 0.1
sed -i '2i [[ $2 == hl.* ]] && exit 1' "$HEADLESS_DIR/fakebin/hyprctl"
open_view builtin:switch-windows
key Down
forget_calls
key Return
check_output "also with Hyprland's classic dispatchers" "movetoworkspacesilent focuswindow alterzorder" bash -c 'jq -r "select(.args[0] == \"dispatch\") | .args[1]" "$HEADLESS_DIR/calls.log" | uniq | xargs'

echo "without an answer from Hyprland"
printf 'no\n' | stub_output hyprctl clients
open_view builtin:switch-windows
check "the view says there is nothing" '.rows | length' 0
close_launcher
forget_calls
open_launcher
key ctrl+u shift+Escape
type_text "firef"
settle
key Return
check "and apps still start" '[.launches[].id] | join(" ")' firefox

echo "deleting row by row"
for text in one two three four; do echo "$text" | set_clipboard; sleep 0.3; done
open_view builtin:clipboard-history
check "copies are listed" '[.rows[] | select(.rowKind == "item")] | length >= 4' true
key Down ctrl+d
check "the row after a deleted one is next" .selected.title two
key ctrl+d
check "and again" .selected.title one

exit $headless_fail
