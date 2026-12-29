#!/bin/bash
# Switching to an open window: from its app in root search and from Switch Windows.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

window() { jq -cn --arg address "$1" --argjson used "$2" --arg class "$3" --arg title "$4" --arg workspace "$5" \
  '{address: $address, focusHistoryID: $used, class: $class, title: $title, workspace: {name: $workspace}, mapped: true, size: [800, 600], pid: 1}'; }
windows() { jq -cs . | stub_output hyprctl clients; }
before_launch() {
  { window 0xa1 0 foot "~/code" 1; window 0xb2 2 firefox "Hatchway - Mozilla Firefox" 2; window 0xb3 1 firefox "Weather - Mozilla Firefox" 3; } | windows
  jq '. + [{id:"org.work.Notes", name:"Notes", icon:"notes"}]' "$headless_here/apps.json" >"$HEADLESS_DIR/apps.json"
}
start_session 1280x800 1
echo '{"address": "0xb3", "floating": true}' | stub_output hyprctl activewindow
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
type_text "firef"
settle
key ctrl+k shift+Return
check "Shift+Enter also opens another from the actions panel" '[.launches[].id] | join(" ")' "firefox firefox"
open_launcher
type_text "calen"
settle
key Return
check "an app without a window starts" '[.launches[].id] | last' "$(jq -r '.[] | select(.name | test("calen"; "i")) | .id' "$HEADLESS_DIR/apps.json")"

echo "two apps with the same name"
open_launcher
type_text notes
check "both apps appear" '[.rows[] | select(.title=="Notes")] | length' 2
desktop_label() { window_get selectedRow | jq -r '.selectedRow | .subtitle == ((.itemId | ltrimstr("app:")) + ".desktop")'; }
check_output "the first shows its desktop ID" true desktop_label
first=$(state .selected.itemId)
key Down
check "Down reaches the other entry" ".selected.title == \"Notes\" and .selected.itemId != \"$first\"" true
check_output "the second shows its own ID" true desktop_label
chosen=$(state '.selected.itemId | ltrimstr("app:")')
key ctrl+shift+c
check_output "Copy Desktop ID copies that entry" "$chosen.desktop" get_clipboard
open_launcher
key ctrl+v
check "pasting the ID finds that same app" .selected.itemId "app:$chosen"
key Return
check "Enter launches the chosen app" '.launches[-1].id' "$chosen"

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
sleep 0.1
check_output "a tiled window keeps its place in the cycle" "" dispatched 3

echo "closing windows"
open_view builtin:switch-windows
settle
key ctrl+u
settle
shot windows
key Down
forget_calls
key ctrl+d
check_output "Ctrl+D asks the window to close" 'hl.dsp.window.close({ window = "address:0xb2" })' dispatched
check "and the launcher stays" .opened true
{ window 0xa1 0 foot "~/code" 1; window 0xb3 1 firefox "Weather - Mozilla Firefox" 3; } | windows
forget_calls
key ctrl+d
check "a stale selection is reported" .toast.title "That window is no longer open"
check "the missing window drops out" "$titles" "Weather - Mozilla Firefox|~/code"
check_output "a second close never reaches the old address" "" dispatched
close_launcher
{ window 0xa1 0 foot "~/code" 1; window 0xa2 1 foot "~/notes" 1; window 0xb3 2 firefox "Weather - Mozilla Firefox" special:minimized; } | windows
open_view builtin:switch-windows
check "the next time shows what is open then" "$titles" "~/notes|Weather - Mozilla Firefox|~/code"
key ctrl+shift+d
check "closing all of them asks" .alert "Close All Windows"
forget_calls
# Another window of the same app appears while the question is on screen.
jq '. + [$new]' --argjson new "$(window 0xa3 3 foot "~/new" 1)" "$HEADLESS_DIR/stub-output/hyprctl.clients" >"$HEADLESS_DIR/extra.json"
stub_output hyprctl clients <"$HEADLESS_DIR/extra.json"
mkdir "$HEADLESS_DIR/extra"
sed 's/app-window.sock/extra.sock/' "$HEADLESS_DIR/app-window/shell.qml" >"$HEADLESS_DIR/extra/shell.qml"
require_private
qs --no-color -p "$HEADLESS_DIR/extra" &>/dev/null &
known() { call rootSearch.getActions '{"id":"window:0xa3"}' | jq -r .ok; }
check_output "the new window has arrived" true known
sleep 0.3
key Return
check "the switcher catches up" '.rows | length' 4
closed() { calls hyprctl | jq -r 'select(.args[1] | startswith("hl.dsp.window.close")) | .args[1]' | grep -o '0x[0-9a-f]*' | sort | xargs; }
sleep 0.1
check_output "only the two windows in the question close" "0xa1 0xa2" closed
key Down
echo '{"address": "0xb3"}' | stub_output hyprctl activewindow
forget_calls
key Return
check_output "a minimized one comes back to this workspace" 'hl.dsp.window.move({ workspace = "4", window = "address:0xb3" })' dispatched
echo '{"id": -1}' | stub_output hyprctl activeworkspace
open_view builtin:switch-windows
key Down
forget_calls
key Return
check "the launcher let go" '.opened or .hasKeyboard' false
check "a failed restore is reported" .hud "Could not switch to that window"
check_output "a missing destination leaves it minimized" "" dispatched
echo '{"id": 4}' | stub_output hyprctl activeworkspace
sed -i '/^for reply/i [[ $2 == hl.dsp.window.move* || $2 == movetoworkspacesilent ]] && exit 1' "$HEADLESS_DIR/fakebin/hyprctl"
open_view builtin:switch-windows
key Down
forget_calls
key Return
check_output "a rejected move tries the classic dispatcher" movetoworkspacesilent dispatched 2
sleep 0.15
check_output "a failed move stops before focus" "" dispatched 3
sed -i '/movetoworkspacesilent/d' "$HEADLESS_DIR/fakebin/hyprctl"

echo "restoring a minimized window"
minimized() {
  window 0xb3 1 firefox Weather special:minimized | jq --arg from "$1" '.tags=["omarchy-minimized-from-" + $from]' | windows
}
minimized 7
open_launcher
key ctrl+u shift+Escape
type_text "restore window"
check "find the switcher from the main search" .selected.itemId builtin:switch-windows
key Return
check "its previous workspace is visible" .selected.typeLabel "Minimized from 7"
type_text "firefox 7"
check "the app and original workspace both match" .selected.title Weather
forget_calls
key ctrl+shift+r
check_output "restore to its original workspace" 'hl.dsp.window.move({ workspace = "7", window = "address:0xb3" })' dispatched
check_output "focus the restored window" 'hl.dsp.focus({ window = "address:0xb3" })' dispatched 2
open_view builtin:switch-windows
forget_calls
key Return
check_output "Enter still restores here" 'hl.dsp.window.move({ workspace = "4", window = "address:0xb3" })' dispatched
check_output "focus after the move" 'hl.dsp.focus({ window = "address:0xb3" })' dispatched 2
open_view builtin:switch-windows
key ctrl+k
type_text "restore 7"
check "the panel names the destination" '.panel.actions[0]' "Restore to Workspace 7"
minimized 5
forget_calls
key Return
check "a changed destination is reported" .hud "Original workspace changed. Check the window again."
check_output "the window stayed in place" "" dispatched

echo "windows without an application class"
{ window 0xe1 1 "" "Maximized" 1 | jq '.fullscreen=1'; window 0xe2 2 "" "Full" 1 | jq '.fullscreen=2'; } | windows
open_view builtin:switch-windows
actions() { call rootSearch.getActions "{\"id\":\"window:$1\"}" | jq -r '.data[] | select(.id == "fullscreen" or .id == "close-all") | .title'; }
check_output "a maximized window can go fullscreen" "Make Fullscreen" actions 0xe1
check_output "unidentified windows cannot be closed as a group" "Leave Fullscreen" actions 0xe2
close_launcher
stub_output hyprctl clients <"$HEADLESS_DIR/extra.json"
# A Hyprland that doesn't know the Lua form.
echo '{"address": "0xb3", "floating": true}' | stub_output hyprctl activewindow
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
