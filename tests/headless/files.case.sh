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
shot files

echo "walking folders"
key ctrl+u
type_text "~/Doc"
check "a path lists its folder" "$names" Documents
key Tab
check "Tab goes into the one selected" '.query' "~/Documents/"
check "folders come first" "$names" 'taxes|odd $(touch pwned) "name".txt|old report.txt|report.txt'
key Down
check_output "an odd name is only a name" '$(touch pwned)' detail .text
[[ -e $HEADLESS_DIR/home/pwned || -e $HEADLESS_DIR/pwned ]] && bad "a file name ran as a command" || pass "and runs nothing"

grep -iE 'report|readme|logo|documents' "$HEADLESS_DIR/calls.log" && bad "a search or a name is on a command line" || pass "no search or name is on a command line"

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
key ctrl+d
check_output "Ctrl+D moves it to the Trash" "trash -- $HEADLESS_DIR/home/Documents/report.txt" bash -c 'jq -r "select(.command == \"gio\") | .args | join(\" \")" "$HEADLESS_DIR/calls.log"'
check "and says so" .toast.title "report.txt moved to the Trash"
close_launcher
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

exit $headless_fail
