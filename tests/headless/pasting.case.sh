#!/bin/bash
# What the launcher pastes reaches the window underneath, and only that.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  spy wtype wl-copy wl-paste bash
  sed -i '/^exec/i [[ $1 == -M && $2 == shift && -e $HEADLESS_DIR/fail-keys ]] && exit 1' "$HEADLESS_DIR/fakebin/wtype"
  # They wait while there is a file named hold and their first argument.
  sed -i 's|^exec|while [[ -e $HEADLESS_DIR/hold$1 ]]; do sleep 0.01; done\n&|' "$HEADLESS_DIR/fakebin/"wl-{copy,paste}
  sed -i '/^exec/i if [[ -e $HEADLESS_DIR/stall ]] && mv "$HEADLESS_DIR/stall" "$HEADLESS_DIR/stalled"; then while [[ -e $HEADLESS_DIR/stalled ]]; do sleep 0.01; done; fi' "$HEADLESS_DIR/fakebin/wl-copy"
  sed -i '/^exec/i if [[ $1 == --no-newline && -e $HEADLESS_DIR/fail-read ]]; then /usr/bin/wl-paste "$@"; touch "$HEADLESS_DIR/read-failed"; exit 1; fi' "$HEADLESS_DIR/fakebin/wl-paste"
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

echo "a new paste while the old clipboard write is stuck"
background_text clear >/dev/null
store=$HEADLESS_DIR/home/.local/share/hatchway/db/clipboard.json
printf 'stalled text' | set_clipboard
check_output "the source entry is ready" "stalled text" jq -r '.entries[0].text' "$store"
touch "$HEADLESS_DIR/stall"
open_view builtin:clipboard-history
key Return
check_output "the first write is waiting" "" test -f "$HEADLESS_DIR/stalled"
open_launcher
key shift+Escape
type_text "7 * 7"
key ctrl+Return
WAIT_TIMEOUT=1300 check_background "the next paste does not wait for the first" 49
rm -f "$HEADLESS_DIR/stalled"
sleep 0.2
check_output "the old write cannot replace it" 49 get_clipboard
check_background "and only one paste arrived" 49
printf 'stalled text' | set_clipboard
check_output "a superseded paste no longer owns a matching copy" 2 jq '.entries[] | select(.text == "stalled text").copyCount' "$store"

echo "another copy while the paste is being checked"
hold --no-newline
open_launcher
type_text "7 * 8"
key ctrl+Return
check_output "the answer was copied" 56 /usr/bin/wl-paste --no-newline
printf 'newer clipboard' | set_clipboard
release --no-newline
sleep 0.2
check_background "neither copy was pasted" 49

echo "a clipboard check that returns the text but reports failure"
touch "$HEADLESS_DIR/fail-read"
open_launcher
type_text "7 * 9"
key ctrl+Return
check_output "the clipboard reader failed" "" test -f "$HEADLESS_DIR/read-failed"
rm "$HEADLESS_DIR/fail-read"
sleep 0.2
check_background "a failed check never pastes" 49

touch "$HEADLESS_DIR/fail-keys"
open_launcher
type_text "7 * 3"
key ctrl+Return
check "failed keystrokes are reported" .hud "Could not send the paste shortcut"
rm "$HEADLESS_DIR/fail-keys"
check_background "no extra paste" 49

hold --type
open_launcher
type_text "8 * 9"
key Return
WAIT_TIMEOUT=1000 check "a blocked copy closes the launcher without claiming success" '.opened == false and .hud != "Copied to Clipboard"' true
open_view builtin:clipboard-history
key ctrl+d ctrl+t
check "a new deletion offers Undo" .toastPanelOpen true
release --type
check "the copy reports success when it finishes" .hud "Copied to Clipboard"
check_output "the answer reached the clipboard" 72 get_clipboard
key Return
check "the late copy left Undo available" .toast.title "Entry restored"
key shift+Escape
close_launcher

echo "into a terminal"
focused() { swaymsg -t get_tree | jq -r '.. | select(.focused? == true) | .app_id'; }
pasted() { calls wtype | jq -r '.args | join(" ")' | grep shift || :; }
for id in org.omarchy.nvim TUI.float org.codeberg.dnkl.foot com.mitchellh.ghostty; do
  mkdir "$HEADLESS_DIR/$id"
  sed "s/org.example.TextEditor/$id/; s/app-window.sock/$id.sock/" "$HEADLESS_DIR/app-window/shell.qml" >"$HEADLESS_DIR/$id/shell.qml"
  require_private
  qs --no-color -p "$HEADLESS_DIR/$id" &>/dev/null &
  check_output "one is open" "$id" focused
  open_launcher
  type_text "8 * 8"
  settle
  forget_calls
  key ctrl+Return
  check_output "$id gets Ctrl+Shift+V" "-M ctrl -M shift -k v -m shift -m ctrl" pasted
done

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
whole() { local file; file=$(newest) && [[ -f $file ]] && md5sum <"$file"; }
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

echo "an image from an older history"
require_private
grim -g "0,0 16x16" - | wl-copy --type image/png >/dev/null 2>&1
store=$data/db/clipboard.json
check_output "the image is recorded" image jq -r '.entries[0].type' "$store"
jq 'del(.entries[0].text)' "$store" >"$store.new" && mv "$store.new" "$store"
restart_launcher
open_view builtin:clipboard-history
check "an image without text still opens" .selected.title Image
close_launcher
printf 'after restart' | set_clipboard
check_output "recording continues" '["after restart","image"]' jq -c '[.entries[0].text, .entries[1].type]' "$store"

exit $headless_fail
