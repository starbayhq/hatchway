#!/bin/bash
# Retention and destructive actions when the list changes underneath them.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session
store=$HEADLESS_DIR/home/.local/share/hatchway/db/clipboard.json
copy() {
  printf %s "$1" | set_clipboard
  check_output "recorded $1" "$1" jq -r '.entries[0].text' "$store"
}
titles='[.rows[] | select(.rowKind == "item") | .title] | join("|")'

echo "clearing history while new copies arrive"
copy pinned
open_view builtin:clipboard-history
key ctrl+k
type_text "clipboard settings"
key Return
check "a copy opens its settings" "$titles" 'Record Copies|Keep Copies For|Private Apps'
key Escape
check "Back returns to the copy" .selected.title pinned
chmod a-w "${store%/*}"
key ctrl+shift+p
check "a failed pin is reported" .toast.title "Could not save clipboard.json"
chmod u+w "${store%/*}"
key ctrl+shift+p
check "the pin can be retried" .toast.title Pinned
copy old
copy another
key ctrl+shift+d
check "clearing asks" .alert "Delete All Entries"
copy new
copy another
sleep 0.3
key Return
check "a pin, a new copy and a re-copy survive" "$titles" 'pinned|another|new'
type_text "ano"
check "a search narrows the list" "$titles" another
copy anomaly
type_text "m"
check "typing on finds a copy that arrived during search" "$titles" anomaly
key ctrl+u
check "clearing search restores the full list" "$titles" 'pinned|anomaly|another|new'
close_launcher

echo "deleted copies expire while hidden"
# Put two Undo deadlines close at hand, in reverse order in the file.
jq --argjson now "$(date +%s%3N)" '
  (.entries[] | select(.text == "another").deletedAt) = ($now - 59500) |
  (.entries[] | select(.text == "anomaly").deletedAt) = ($now - 58000)
' "$store" >"$store.new" && mv "$store.new" "$store"
check_output "the first expiration leaves the next Undo intact" 'anomaly|new|pinned' jq -r '[.entries[].text] | sort | join("|")' "$store"
check_output "the second needs no launcher opening" 'new|pinned' jq -r '[.entries[].text] | sort | join("|")' "$store"

echo "unpinning a copy past the normal retention period"
jq '(.entries[] | select(.text == "pinned") | .updatedAt) -= 8 * 86400000' "$store" >"$store.new" && mv "$store.new" "$store"
restart_launcher
open_view builtin:clipboard-history
check "the pin still comes first" .selected.title pinned
key ctrl+shift+p
check "the entry is unpinned" .toast.title Unpinned
check "unpinning keeps the copy" .selected.title pinned
close_launcher
restart_launcher
open_view builtin:clipboard-history
check "and it survives the next opening" 'any(.rows[]; .title == "pinned")' true
close_launcher

echo "copying a file list out of history"
require_private
printf 'file:///tmp/a%%20b.txt\r\nfile:///tmp/c.txt\r\n' >"$HEADLESS_DIR/uris"
wl-copy --type text/uri-list <"$HEADLESS_DIR/uris" >/dev/null 2>&1
check_output "a file list is recorded" text/uri-list jq -r '.entries[0].mime' "$store"
copy later
open_view builtin:clipboard-history
type_text "a%20b"
check "the list has both files" .selected.title "2 Files"
key ctrl+Return
same_files() { wl-paste --type text/uri-list --no-newline 2>/dev/null | cmp -s - "$HEADLESS_DIR/uris"; }
check_output "the file list keeps its exact line endings" "" same_files

echo "pasting a long entry"
seq 1 3000 | set_clipboard
check_output "the full entry is on disk" true jq -r '.entries[0].bytes > 8192' "$store"
file=$(jq -r '.entries[0].path' "$store")
check_output "history and its files stay private" $'700\n600\n600' stat -c %a "${file%/*}" "$store" "$file"
open_view builtin:clipboard-history
key Return
same_text() { background_text | cmp -s - <(seq 1 3000; echo); }
check_output "the window receives more than the preview" "" same_text

open_view builtin:clipboard-history
rm "$file"
key ctrl+Return
check "a missing file reports a failed copy" .hud "Could not copy to the clipboard"

exit $headless_fail
