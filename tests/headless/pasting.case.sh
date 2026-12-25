#!/bin/bash
# What the launcher pastes reaches the window underneath, and only that.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  spy wtype wl-copy wl-paste bash
  # They wait while there is a file named hold and their first argument.
  sed -i 's|^exec|while [[ -e $HEADLESS_DIR/hold$1 ]]; do sleep 0.01; done\n&|' "$HEADLESS_DIR/fakebin/"wl-{copy,paste}
}
start_session
hold() { touch "$HEADLESS_DIR/hold$1"; }
release() { rm "$HEADLESS_DIR/hold$1"; }

type_text "before "
check_background "keys go to the window while the launcher is closed" "before "
open_launcher
type_text "6 * 7"
check "the calculator answers" '[.selected.rowKind, .searchPending] | join(",")' "calculator,false"
check_background "keys typed into the launcher stay there" "before "
forget_calls
key ctrl+Return
check "Ctrl+Enter closes the launcher" '[.opened, .hasKeyboard] | join(",")' "false,false"
check_background "and pastes the answer into the window" "before 42"
grep -q 42 "$HEADLESS_DIR/calls.log" && bad "which was on a command line" || pass "which was on no command line"

echo "opening again at once"
open_launcher
key ctrl+u
type_text "7 * 9"
settle
key ctrl+Return
request '{"op":"show"}' >/dev/null
sleep 0.4
check "nothing is pasted into the launcher" '[.opened, .query] | join(" ")' "true "
check_background "nor into the window" "before 42"
check_output "but it is on the clipboard" 63 get_clipboard
close_launcher

echo "a second one while the first is being checked"
background_text clear >/dev/null
hold --no-newline
for sum in "8 * 3" "5 * 5"; do
  open_launcher
  key ctrl+u
  type_text "$sum"
  settle
  key ctrl+Return
  wait_for .hasKeyboard false
  sleep 0.1
done
release --no-newline
check_background "only the second is pasted, once" 25
sleep 0.2
check_background "really" 25

echo "into a terminal"
mkdir "$HEADLESS_DIR/terminal"
sed 's/org.example.TextEditor/com.mitchellh.ghostty/; s/app-window.sock/terminal.sock/' "$HEADLESS_DIR/app-window/shell.qml" >"$HEADLESS_DIR/terminal/shell.qml"
qs --no-color -p "$HEADLESS_DIR/terminal" &>/dev/null &
focused() { swaymsg -t get_tree | jq -r '.. | select(.focused? == true) | .app_id'; }
check_output "one is open" com.mitchellh.ghostty focused
open_launcher
type_text "8 * 8"
settle
forget_calls
key ctrl+Return
pasted() { calls wtype | jq -r '.args | join(" ")' | grep shift || :; }
check_output "the keys are Ctrl+Shift+V" "-M ctrl -M shift -k v -m shift -m ctrl" pasted

echo "going to another window meanwhile"
swaymsg -q '[app_id="org.example.TextEditor"] focus'
check_output "the first window is back" org.example.TextEditor focused
sleep 0.1
open_launcher
type_text "9 * 9"
settle
forget_calls
hold --type
key ctrl+Return
wait_for .hasKeyboard false
swaymsg -q '[app_id="com.mitchellh.ghostty"] focus'
release --type
check_output "the answer is only copied" 81 get_clipboard
sleep 0.2
check_output "and not pasted" "" pasted

echo "copying in an app that is left out"
data=$HEADLESS_DIR/home/.local/share/hatchway
swaymsg -q '[app_id="org.example.TextEditor"] focus'
check_output "it is in front" org.example.TextEditor focused
echo '{"currencyRates": false, "clipboardDisabledApplications": ["org.example.TextEditor"]}' >"$HEADLESS_DIR/home/.config/hatchway/config.json"
sleep 0.2
hold --list-types
seq 5001 9000 | set_clipboard
swaymsg -q '[app_id="com.mitchellh.ghostty"] focus'
check_output "you are elsewhere before it is read" com.mitchellh.ghostty focused
release --list-types
sleep 0.6
seq 1 4000 | set_clipboard
newest() { jq -r '.entries[0].path' "$data/db/clipboard.json"; }
whole() { md5sum <"$(newest)"; }
check_output "the next copy is kept whole" "$(seq 1 4000 | md5sum)" whole
check_output "and is the only one on disk" "$(basename -- "$(newest)")" ls -A "$data/clipboard"

echo "deleting a copy"
top='[.rows[] | select(.rowKind != "section")][0].title[:7]'
open_view builtin:clipboard-history
check "it is on top" "$top" "1 2 3 4"
key ctrl+d
check "Ctrl+D deletes it" "[($top) == \"1 2 3 4\", .toast.title] | join(\" \")" "false Entry deleted"
key ctrl+t Return
check "Undo brings it back" "[($top), .toast.title] | join(\" \")" "1 2 3 4 Entry restored"
check_output "whole" "$(seq 1 4000 | md5sum)" whole
settle
key Up ctrl+d
check "deleted again" "($top) == \"1 2 3 4\"" false
close_launcher
deleted=$(jq '.entries[0].deletedAt -= 60000' "$data/db/clipboard.json") && printf '%s\n' "$deleted" >"$data/db/clipboard.json"
restart_launcher
check_output "it is gone for good a minute later" "" ls -A "$data/clipboard"
check_output "from the history too" 0 jq '[.entries[] | select(.deletedAt)] | length' "$data/db/clipboard.json"

exit $headless_fail
