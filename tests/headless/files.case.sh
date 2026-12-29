#!/bin/bash
# Search Files: names, paths, recent files, previews and what can be done to a file.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

before_launch() {
  local home=$HEADLESS_DIR/home
  spy bash fd rg find file head ls
  mkdir -p "$home"/{Documents/taxes,Projects/hatchway/node_modules/readme,Pictures}
  echo "quarterly numbers" >"$home/Documents/report.txt"
  echo "older" >"$home/Documents/old report.txt"
  echo "# Hatchway" >"$home/Projects/hatchway/README.md"
  echo "secret" >"$home/Projects/hatchway/.env-report"
  echo '$(touch pwned)' >"$home/Documents/odd \$(touch pwned) \"name\".txt"
  touch -d "2 days ago" "$home/Documents/old report.txt"
  cp "$HEADLESS_DIR/icons/firefox.svg" "$home/Pictures/logo.svg"
  mkdir -p "$home/Archive/estimate.pdf-backup"
  touch "$home/Archive/"{Estimate.pdf,estimate.pdf.txt,"estimate #50%?.txt"}
  touch -d "2 days ago" "$home/Archive/estimate.pdf"
  printf '<xbel>\n<bookmark href="file://%s/Pictures/logo.svg" modified="2026-01-02T00:00:00Z" visited="2026-01-02T00:00:00Z">\n<bookmark href="file://%s/gone.txt" modified="2026-01-03T00:00:00Z" visited="2026-01-03T00:00:00Z">\n</xbel>\n' "$home" "$home" >"$home/.local/share/recently-used.xbel"
}
start_session 1280x800 1
names='[.rows[] | select(.rowKind == "item") | .title] | join("|")'
detail() { window_get detail | jq -r ".detail | $1"; }

echo "finding a file"
open_view builtin:search-files
check "starts with recent files that still exist" "$names" logo.svg
type_text "report"
check "finds names, the closest first, and no hidden ones" "$names" "report.txt|old report.txt"
check_output "shows what is in it" "quarterly numbers" detail .text
check_output "and where it is" "~/Documents" detail '.info[] | select(.label == "Where").value'
key ctrl+k
type_text "file search settings"
key Return
check "a file leads to its search folders" .selected.itemId setting:fileSearchScopes
key Escape
check "Back restores the file search" '[.query,.selected.title] | join("|")' "report|report.txt"
key ctrl+u
type_text "readme"
check "leaves out what is ignored" "$names" README.md
check_output "shows it" "# Hatchway" detail .text
echo "changed" >"$HEADLESS_DIR/home/Projects/hatchway/README.md"
key BackSpace
check_output "and what is in it once it changed" "changed" detail .text
key ctrl+u
type_text "proj hatch"
check "looks for the other words in the folders" "$names" hatchway
check_output "a folder shows its contents" "README.md" detail '.text | split("\n") | map(select(. == "README.md"))[0]'
key ctrl+u
type_text "logo"
check_output "a picture shows itself" "$HEADLESS_DIR/home/Pictures/logo.svg" detail .image
ready_images() { items detailImage status | jq '[.[] | select(.visible and .status == 1)] | length'; }
check_output "the picture finished loading" 1 ready_images
shot files
key shift+Escape
check_output "returning to root releases both preview buffers" '[]' items detailImage
open_view builtin:search-files
check_output "the preview loads again on reopening" 1 ready_images

echo "walking folders"
key ctrl+u
type_text "~/Doc"
check "a path lists its folder" "$names" Documents
key Tab
check "Tab goes into the one selected" '.query' "~/Documents/"
check "folders come first" "$names" 'taxes|odd $(touch pwned) "name".txt|old report.txt|report.txt'
key Down
check_output "an odd name is only a name" '$(touch pwned)' detail .text
copy_name() {
  key ctrl+k
  type_text "$1"
  check "finds $2 by $1" '.panel.actions | join("|")' "$2"
  key Return
  check_output "$2" "$3" get_clipboard
}
copy_name "copy name" "Copy File Name" 'odd $(touch pwned) "name".txt'
[[ -e $HEADLESS_DIR/home/pwned || -e $HEADLESS_DIR/pwned ]] && bad "a file name ran as a command" || pass "and runs nothing"
open_view builtin:search-files
type_text "~/Doc"
check "a folder can be selected again" .selected.title Documents
copy_name "name  copy" "Copy Folder Name" Documents
open_view builtin:search-files

echo "exact names and local file addresses"
type_text "estimate.pdf"
check "the whole name beats an extra extension" .selected.title "estimate.pdf"
key ctrl+u
type_text "~/Archive/Estimate.pdf"
check "an exact path beats a folder and a case variant" .selected.title "Estimate.pdf"
key ctrl+u
type_text "~/Archive/estimate #"
key ctrl+alt+c
check "the selected file is copied" .opened false
open_view builtin:search-files
key ctrl+v
check "pasting Copy File resolves the escaped name" "$names" "estimate #50%?.txt"
key ctrl+a
type_text "file://$HEADLESS_DIR/home/Archive/estimate"
check "a missing address never resolves to a prefix" '[.searchPending, (.rows|length)]|join("|")' 'false|0'
key ctrl+a
type_text "file://$HEADLESS_DIR/home/Archive/Estimate.pdf%00/"
check "a malformed address yields no paths" "$names" ""
grep -iE 'report|readme|logo|documents|estimate' "$HEADLESS_DIR/calls.log" && bad "a search or a name is on a command line" || pass "no search or name is on a command line"

echo "what can be done"
key ctrl+a
type_text "report"
settle
forget_calls
key Return
check_output "Enter opens it" "$HEADLESS_DIR/home/Documents/report.txt" bash -c 'jq -r "select(.command == \"xdg-open\") | .args[0]" "$HEADLESS_DIR/calls.log"'
open_view builtin:search-files
key ctrl+u
check "and it is recent the next time" "$names" "report.txt|logo.svg"
type_text "report"
settle
key ctrl+shift+c
check_output "Ctrl+Shift+C copies its path" "$HEADLESS_DIR/home/Documents/report.txt" get_clipboard
open_view builtin:search-files
settle
key ctrl+alt+c
check_output "Ctrl+Alt+C copies the file" "file://$HEADLESS_DIR/home/Documents/report.txt" bash -c 'wl-paste --type text/uri-list | tr -d "\r"'
open_view builtin:search-files
settle
forget_calls
key ctrl+k
type_text "trash"
check "Trash is about the original file" .panel.actions[0] "Move to Trash"
report=$HEADLESS_DIR/home/Documents/report.txt
printf 'different numbers\n' >"$report.new"
touch -r "$report" "$report.new"
mv "$report.new" "$report"
key Return
check "a replacement with the same size and date is protected" .toast.title "File changed or removed. Check the selection."
check_output "the replacement preview loads" "different numbers" detail .text
check_output "the new file never reached Trash" 0 call_count gio
touch "$HEADLESS_DIR/reject-trash"
sed -i '/^exit 0/i [[ -f $HEADLESS_DIR/reject-trash ]] \&\& exit 1' "$HEADLESS_DIR/fakebin/gio"
key ctrl+d
check "a failed Trash action keeps the file selected" '[.toast.title, .selected.title] | join("|")' "Could not move report.txt to the Trash|report.txt"
rm "$HEADLESS_DIR/reject-trash"
forget_calls
wtype -M ctrl -P d -s 950 -p d -m ctrl
check_output "holding Ctrl+D moves only one file" 1 call_count gio
check_output "Ctrl+D moves it to the Trash" "trash -- $HEADLESS_DIR/home/Documents/report.txt" bash -c 'jq -r "select(.command == \"gio\") | .args | join(\" \")" "$HEADLESS_DIR/calls.log"'
check "and says so" .toast.title "report.txt moved to the Trash"
close_launcher
check_output "closing releases the runtime file list" "" test ! -e "$HEADLESS_DIR/run/hatchway/files.list"
store=$HEADLESS_DIR/home/.local/share/hatchway/db/frecency.json
old=$(jq '(.items[] | .anchor) -= 70 * 86400 | .items["app:old"] = (.items | to_entries[0].value)' "$store") && printf '%s\n' "$old" >"$store"
restart_launcher
open_launcher
check_output "a file not opened for months is forgotten, a command isn't" "app:old" jq -r '.items | keys | map(select(test("^file:|^app:old"))) | join(" ")' "$store"
close_launcher

echo "from root search"
open_launcher
key ctrl+u shift+Escape
close_launcher
forget_calls
open_launcher
[[ $(call_count fd) == 0 ]] && pass "opening the launcher looks for no files" || bad "opening the launcher lists files"
type_text "taxes"
settle
key $(state '[.rows[] | select(.rowKind == "item") | .itemId] | index("files:search") | [range(.) | "Down"] | join(" ")')
check "any text can be looked for in files" .selected.itemId files:search
key Return
check "with what was typed" "[.view, .query, ($names)] | join(\" \")" "files taxes taxes"
[[ $(stat -c %a "$HEADLESS_DIR/run/hatchway/files.list") == 600 ]] && pass "the list of names is private" || bad "files.list is readable by others"

echo "changing the folders to search"
# A failed save must not leave the old names searchable under new settings.
config=$HEADLESS_DIR/home/.config/hatchway/config.json
original=$(cat "$config")
mkdir "$HEADLESS_DIR/run/hatchway/files.list.new"
jq '.fileSearchScopes = ["~/Pictures"]' <<<"$original" >"$config"
empty_title() { window_get emptyInfo | jq -r .emptyInfo.title; }
check_output "a failed scan doesn't reuse the old list" "Couldn’t List Files" empty_title
rmdir "$HEADLESS_DIR/run/hatchway/files.list.new"
echo "$original" >"$config"
check "correcting the settings restores results" "$names" taxes
# Put the exact name beyond the first batch regardless of directory order.
touch "$HEADLESS_DIR/home/Archive"/{annual{001..401},annual,nnu-summary}.txt
printf 'Archive/%s\n' annual{001..401}.txt annual.txt nnu-summary.txt >>"$HEADLESS_DIR/run/hatchway/files.list"
key ctrl+u
type_text "annual"
check "an exact name beats hundreds of prefixes" .selected.title annual.txt
touch "$HEADLESS_DIR/home/Archive"/ledger.pdf{.{001..401},}
printf 'Archive/%s\n' ledger.pdf.{001..401} ledger.pdf >>"$HEADLESS_DIR/run/hatchway/files.list"
key ctrl+u
type_text "ledger.pdf"
check "a complete name beats hundreds of numbered copies" .selected.title ledger.pdf
key ctrl+u
type_text "nnu"
check "a prefix beats hundreds of partial matches" .selected.title nnu-summary.txt
key ctrl+u
type_text "taxes"
check "the original search still works" "$names" taxes
forget_calls
key ctrl+comma
type_text "folders to"
key Return
check "starts with the home folder" .selected.title "~"
key ctrl+d
check "removes the last folder" .selected.title "Add Folder…"
key Escape Escape Escape
check "the old list no longer answers" "[.view, .query, .searchPending, ($names)] | join(\"|\")" "files|taxes|false|"
[[ $(call_count fd) == 0 ]] && pass "no folders means no scan" || bad "fd ran without a folder"
key ctrl+u
check "recent files still work" "$names" "logo.svg"

# Directory order varies. Ask for the one just beyond the old cutoff.
many="$HEADLESS_DIR/home/Many"
mkdir "$many"
touch "$many"/item{1000..6000}
last=$(find "$many" -mindepth 1 -maxdepth 1 -printf '%f\n' | tail -n 1)
type_text "~/Many/$last"
check "an explicit path finds even the last name in a large folder" "$names" "$last"

echo "leaving a folder"
work="$HEADLESS_DIR/home/Work"
mkdir -p "$work/"{April,May/Receipts}
key ctrl+a
type_text "~/Work/May"
key Tab Tab
check "Tab can reach an empty folder" '[.query,.searchPending,.selected == null]|join("|")' '~/Work/May/Receipts/|false|true'
way_out() { window_get emptyInfo | jq '.emptyInfo.message | contains("Shift+Tab")'; }
check_output "it explains how to get back" true way_out
key shift+Tab shift+Tab
check "each Shift+Tab goes up once and selects the folder" '[.query,.selected.title]|join("|")' '~/Work/|May'
key ctrl+z
check "Undo returns inside" .query '~/Work/May/'
key shift+Tab
check "back on the second folder" '[.selectedIndex,.selected.title]|join("|")' '2|May'
key ctrl+comma
check "Settings opened" .view settings
mkdir "$work/February"
key Escape
check "Back follows a moved folder" '[.selectedIndex,.selected.title]|join("|")' '3|May'

exit $headless_fail
