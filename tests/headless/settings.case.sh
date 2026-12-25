#!/bin/bash
# Changing settings from the launcher, and what that leaves in config.json.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

# As with dotfiles kept in a repository: a link, readable by others, with a key
# from some other version.
before_launch() {
  config=$HEADLESS_DIR/home/.config/hatchway/config.json real=$HEADLESS_DIR/home/dotfiles/hatchway.json
  mkdir -p "${real%/*}"
  jq '. + {fromTheFuture: {a: [1]}}' "$config" >"$real"
  chmod 640 "$real"
  ln -sf "$real" "$config"
}
start_session 1280x800 1
saved() { jq -c "$1" "$config"; }
titles='[.rows[] | select(.rowKind != "section") | .title] | join("|")'

echo "finding a setting"
open_launcher
key ctrl+comma
check "Ctrl+comma opens the settings" .view settings
settle
shot settings
check "the first one is ready to change" .selected.title "Window Size"
key ctrl+comma
check "and only once" .depth 2
type_text "hidden"
check "typing finds one, with its value" '[.selected.title, .selected.typeLabel] | join(" ")' "Hidden Files Off"
key Return
check "Enter turns it on" .selected.typeLabel On
check_output "which config.json now says" true saved .fileSearchIncludeHiddenFiles
key ctrl+shift+r
check "Ctrl+Shift+R resets it" .selected.typeLabel Off
check_output "which leaves nothing in config.json" false saved 'has("fileSearchIncludeHiddenFiles")'
check_output "and other keys as they were" '[false,"24h",{"a":[1]}]' saved '[.currencyRates, .clockFormat, .fromTheFuture]'
check_output "the file is still a link" "$real" readlink "$config"
check_output "to a file with the same mode" 640 stat -c %a "$real"

echo "one of a few"
key ctrl+u
type_text "window size"
key Return
check "Enter lists the choices, on the current one" "[.selected.title, ($titles)] | join(\" \")" "Full Full|Compact"
key Down Return
check "Enter picks and goes back" '[.view, .selected.title, .selected.typeLabel] | join(" ")' "settings Window Size Compact"
key ctrl+shift+r

key ctrl+u
type_text "your currency"
key Return
type_text "rupiah"
key Return
settle
key Return
type_text "inr"
key Return
check "typing finds one, whichever is on" .selected.typeLabel "Indian Rupee (INR)"
key ctrl+shift+r

echo "keeping copies for less time asks first"
key ctrl+u
type_text "keep copies"
key Return
settle
key Up Return
check "a shorter time asks" .alert "Delete Older Copies?"
key Escape
key Down Down Return
check "a longer one doesn't" .selected.typeLabel "1 Month"

echo "lists"
key ctrl+u
type_text "folders to"
key Return
check "a list shows its entries and a way to add" "$titles" "~|Add Folder…"
key Down Return
check "adding one asks for it" .view setting-text
type_text "Projects"
key Return
check "a folder must be a path" .toast.title "A folder starts with ~ or /"
key ctrl+u
type_text "~/Projects/"
key Return
check "Enter adds it" "$titles" "~|~/Projects|Add Folder…"
check_output "and saves it" '["~","~/Projects"]' saved .fileSearchScopes
key Up ctrl+d
check "Ctrl+D removes one" "$titles" "~/Projects|Add Folder…"
key ctrl+t Return
check "with a way back" "$titles" "~|~/Projects|Add Folder…"
key Escape ctrl+u
type_text "engines"
key Return
settle
shot settings-engines
key Down ctrl+Return
check "Ctrl+Enter makes one the default" '[.rows[] | select(.checked) | .title] | join("|")' "DuckDuckGo|Google"
type_text "kagi"
key Return
check_output "and Enter turns one on" '["duckduckgo","google","kagi"]' saved .webSearches
key shift+Escape
check "Shift+Esc goes back to the start" .view root
type_text "zzzz"
check "the new engines are offered in that order" '[.rows[] | select(.itemId | startswith("fallback:")) | .title] | join("|")' "Search DuckDuckGo|Search Google|Search Kagi"

echo "commands you turned off or named"
key ctrl+u
type_text "calen"
settle
key alt+shift+d
check "an app is disabled" '.toast.title | endswith("disabled")' true
key ctrl+comma
settle
key ctrl+u
type_text "disabled"
check "the settings list it" '[.selected.typeLabel, .selected.title | test("Off|Calendar")] | all' true
key Return
check "Enter brings it back" '.toast.title | endswith("enabled")' true
check "and it is gone from the list" '[.rows[] | select(.itemId | startswith("setting-enable:"))] | length' 0

echo "editing the file by hand"
key ctrl+u
type_text "clock"
check "shows what the file says" .selected.typeLabel "24 Hours"
jq '.clockFormat = "12h"' "$real" >"$real.new" && cat "$real.new" >"$real"
check "follows an edit at once" .selected.typeLabel "12 Hours"
echo '{"clockFormat": "24h", "clipboardHistoryDuration": "unlimted"}' >"$real"
sleep 0.2
check "ignores a file with a value that can't be" .selected.typeLabel "12 Hours"
echo '{"clockFormat": "24h",}' >"$real"
sleep 0.2
check "or any other mistake" .selected.typeLabel "12 Hours"
key ctrl+u
type_text "hidden"
settle
key Return
check "and won't write over it" .toast.title "config.json has a mistake in it, fix that first"
check_output "so it stays" '{"clockFormat": "24h",}' cat "$real"
key ctrl+o
check_output "Ctrl+O opens it in your editor" "$config" bash -c 'jq -r "select(.command == \"omarchy-launch-editor\") | .args[0]" "$HEADLESS_DIR/calls.log"'

echo "a damaged file"
store=$HEADLESS_DIR/home/.local/share/hatchway/db/settings.json
restart_launcher
open_launcher
key ctrl+comma
type_text "copies"
check "nothing is recorded or deleted before config.json can be read" '[.rows[] | select(.rowKind != "section") | .typeLabel] | join(",")' "5 Apps,Off,No Limit"
key shift+Escape
echo '{oops' >"$store"
check "you're told" '.toast.title | startswith("Changes to settings.json aren’t saved")' true
restart_launcher
open_launcher
type_text "calen"
check "doesn't stop the launcher" .selected.title Calendar
key alt+shift+d
check "a change to it fails" .toast.title "Not saved: settings.json can’t be changed right now"
check_output "and leaves it alone" '{oops' cat "$store"

exit $headless_fail
