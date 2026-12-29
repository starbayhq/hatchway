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
key ctrl+k
type_text "delete  e"
check "a direct match keeps Delete All out of the results" '.panel.actions | join("|")' "Delete Entry"
key Escape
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
key ctrl+p
type_text pinned
key Return
check "the pinned filter keeps only pins" "$titles" pinned
type_text ano
check "search stays within pins" "$titles" ""
key Return
check "Show All Types keeps the query" "$titles" 'anomaly|another'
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
type_text "a b.txt"
check "the list has both files" .selected.title "2 Files"
key ctrl+Return
same_files() { wl-paste --type text/uri-list --no-newline 2>/dev/null | cmp -s - "$HEADLESS_DIR/uris"; }
check_output "the file list keeps its exact line endings" "" same_files
open_view builtin:clipboard-history
type_text "a%20b"
key ctrl+shift+c
check_output "Copy File Paths gives decoded text in order" $'/tmp/a b.txt\n/tmp/c.txt' get_clipboard

echo "pasting a long entry"
seq 1 3000 | set_clipboard
check_output "the full entry is on disk" true jq -r '.entries[0].bytes > 8192' "$store"
file=$(jq -r '.entries[0].path' "$store")
copied_at=$(jq '.entries[0].updatedAt' "$store")
check_output "history and its files stay private" $'700\n600\n600' stat -c %a "${file%/*}" "$store" "$file"
open_view builtin:clipboard-history
key Return
same_text() { background_text | cmp -s - <(seq 1 3000; echo); }
check_output "the window receives more than the preview" "" same_text
check_output "the paste moves the entry up without counting as a copy" true jq ".entries[0] | .updatedAt > $copied_at and .copyCount == 1" "$store"

open_view builtin:clipboard-history
rm "$file"
key ctrl+Return
check "a missing file reports a failed copy" .hud "Could not copy to the clipboard"
seq 1 3000 | set_clipboard
check_output "a failed write leaves the next copy to its app" 2 jq '.entries[0].copyCount' "$store"

echo "a file list longer than the preview"
printf 'file:///tmp/item%%20%d.txt\r\n' {1..500} | wl-copy --type text/uri-list >/dev/null 2>&1
check_output "the list is backed by a file" true jq '.entries[0] | .mime == "text/uri-list" and .bytes > 8192' "$store"
open_view builtin:clipboard-history
key ctrl+shift+c
all_paths() { get_clipboard | cmp -s - <(printf '/tmp/item %d.txt\n' {1..500} | head -c -1); }
check_output "all 500 paths reach the clipboard" "" all_paths

echo "excluding the app that made a copy"
config=$HEADLESS_DIR/home/.config/hatchway/config.json
copy "private test"
open_view builtin:clipboard-history
type_text "private test"
exclude() { key ctrl+k; type_text "exclude app"; }
exclude
check "the source can be excluded" .panel.actions[0] "Exclude App from Clipboard History"
# Simulate another app copying the same text while the panel holds the row.
jq '.entries[0].source = {appId:"org.example.Files",name:"Files"}' "$store" >"$store.new" && mv "$store.new" "$store"
source_name() { window_get detail | jq -r '.detail.info[0].value'; }
check_output "the stored source changed" Files source_name
key Return
check "a stale action cannot exclude the new source" .toast.style failure
exclude
key Return
check "the source was added" .toast.title "Files added to Private Apps"
check_output "the source and existing exclusions are private" true jq '.clipboardDisabledApplications | contains(["1Password","org.example.Files"]) and (index("org.example.TextEditor") == null)' "$config"
exclude
check "an existing exclusion is not offered again" .panel.actions '[]'
key Escape ctrl+t Return
check "Undo leaves the original entry" '[.toast.title,.selected.title] | join("|")' 'Removed from Private Apps|private test'
check_output "Undo restores the default exclusions" false jq 'has("clipboardDisabledApplications")' "$config"

echo "copying the same text again after a history write"
copy "another entry"
key ctrl+Return
source_count() { jq -r '.entries[0] | [.source.appId, .copyCount] | join("|")' "$store"; }
check_output "the history write keeps the original source and count" 'org.example.Files|1' source_count
printf 'private test' | set_clipboard
check_output "a fresh copy immediately updates the source and count" 'org.example.TextEditor|2' source_count

echo "naming a copy while the list changes"
copy "return address"
open_view builtin:clipboard-history
key ctrl+r
check "a new name starts blank" '[.view, .query] | join("|")' 'clipboard-name|'
type_text "  Shipping  "
copy "delivery date"
chmod a-w "${store%/*}"
key Return
check "a failed rename preserves the draft" '[.toast.style,.view,.query] | join("|")' 'failure|clipboard-name|  Shipping  '
chmod u+w "${store%/*}"
key Return
check "the named copy stays selected after another arrives" '[.view,.selected.title] | join("|")' 'clipboard|Shipping'
check_output "naming leaves the clipboard alone" "delivery date" get_clipboard
close_launcher
restart_launcher
open_view builtin:clipboard-history
type_text shipp
check "the name is searchable after restart" "$titles" Shipping
key ctrl+Return
check_output "Copy still copies the original text" "return address" get_clipboard
open_view builtin:clipboard-history
type_text "return add"
check "the original text still finds the named entry" "$titles" Shipping
key ctrl+k
type_text rename
key Return
check "Rename Entry starts with the saved name" .query Shipping
key ctrl+u
type_text Transit
jq '(.entries[] | select(.text == "return address").name) = "Post"' "$store" >"$store.new" && mv "$store.new" "$store"
saved_name() { call rootSearch.search '{"view":{"kind":"clipboard"},"query":"return add"}' | jq -r '.data[0].rows[0].title'; }
check_output "the name changed during the edit" Post saved_name
key Return
check "a stale rename cannot replace a newer one" '[.toast.style,.query] | join("|")' 'failure|Transit'
key Escape
check "cancel returns to the updated entry" .selected.title Post
key ctrl+r
key ctrl+u Return
check "clearing the name restores the automatic title" .selected.title "return address"

echo "moving pins"
key ctrl+shift+p ctrl+u
type_text "delivery"
check "the other entry is selected" .selected.title "delivery date"
key ctrl+shift+p ctrl+u
check "new pins start at the end" "($titles) | split(\"|\")[:2] | join(\"|\")" "return address|delivery date"
key Down ctrl+alt+Up
check "moving a pin keeps it selected" '[.selected.title, .selectedIndex, .toast.title] | join("|")' "delivery date|1|Pin moved"
key ctrl+alt+Down
check "it can move back" '[.selected.title, .selectedIndex] | join("|")' "delivery date|2"
check_output "moving pins leaves the clipboard alone" "return address" get_clipboard

echo "a copy expires during a rename"
copy "near expiry"
type_text "near expiry"
key ctrl+r
type_text Reminder
jq '.entries[0].updatedAt -= 8 * 86400000' "$store" >"$store.new" && mv "$store.new" "$store"
age_group() { call rootSearch.search '{"view":{"kind":"clipboard"},"query":"near expiry"}' | jq -r '.data[0].title'; }
check_output "the copy has reached its retention limit" Earlier age_group
key Return
check "an expired entry cannot report a successful rename" .toast.title "This clipboard entry expired"

exit $headless_fail
