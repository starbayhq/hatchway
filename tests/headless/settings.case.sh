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
call rootSearch.search '{"query":"clipboard settings","filter":"applications"}' | jq -e '.ok and .data == []' >/dev/null ||
  bad "a setting appeared among applications"
open_launcher
type_text "clipboard settings"
check "settings appear before web searches" .selected.itemId "settings:Clipboard History"
key Return
check "only clipboard controls are shown" "$titles" "Record Copies|Keep Copies For|Private Apps"
key Escape
check "Back restores the search" '[.view,.query] | join("|")' "root|clipboard settings"
key ctrl+u
type_text "record copies"
key Return
check "opening a toggle leaves it on" '[.view,.selected.title,.selected.typeLabel] | join("|")' "settings|Record Copies|On"
check_output "there was no write" false saved 'has("clipboardHistory")'
type_text retention
check "retention finds the duration" .selected.title "Keep Copies For"
key shift+Escape
type_text clock
check "the Clock app keeps Enter" .selected.itemId app:org.example.Clock
key ctrl+u
type_text "clipboard retention"
key Return
check "an individual setting is selected and visible" '[.view,.selected.itemId,(.rows[.selectedIndex].rect != null)] | join("|")' "settings|setting:clipboardHistoryDuration|true"
key shift+Escape
type_text "2+2"
key ctrl+k
type_text "calculator settings"
key Return
check "a calculation leads to its settings" .selected.title "Exchange Rates"
key ctrl+comma
check "Ctrl+comma still opens all settings" .selected.title "Window Size"
key shift+Escape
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
check "the new folder takes the Add row's place" .selected.title "~/Projects"
check_output "and saves it" '["~","~/Projects"]' saved .fileSearchScopes
key Up ctrl+d
check "Ctrl+D removes one" "$titles" "~/Projects|Add Folder…"
jq '.fileSearchScopes += ["~/Other"]' "$real" >"$real.new" && cat "$real.new" >"$real"
check "the list picks up another edit" "$titles" "~/Projects|~/Other|Add Folder…"
key ctrl+t Return
check "Undo keeps that edit" "$titles" "~|~/Projects|~/Other|Add Folder…"
type_text "projects"
key Return ctrl+a
type_text "~/Draft"
jq '.fileSearchScopes = ["~","~/Other"]' "$real" >"$real.new" && cat "$real.new" >"$real"
folders() { call rootSearch.search '{"view":{"kind":"setting","key":"fileSearchScopes"}}' | jq -r '[.data[].rows[].title]|join("|")'; }
check_output "the folder disappeared during the edit" "~|~/Other|Add Folder…" folders
key Return
check "a failed replacement keeps the draft" '[.view,.query,.toast.style]|join("|")' 'setting-text|~/Draft|failure'
check_output "the removed folder stays removed" '["~","~/Other"]' saved .fileSearchScopes
key Escape ctrl+u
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
type_text "work day"
key Return ctrl+a
type_text "9"
jq '.workHoursPerDay = 7' "$real" >"$real.new" && cat "$real.new" >"$real"
work_day() { call rootSearch.search '{"view":{"kind":"settings"},"query":"work day"}' | jq -r '.data[0].rows[0].typeLabel'; }
check_output "the work day changed during the edit" "7 Hours" work_day
key Return
check "a stale number stays in the editor" '[.view,.query,.toast.style]|join("|")' 'setting-text|9|failure'
check_output "the newer number wins" 7 saved .workHoursPerDay
key Escape ctrl+u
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

echo '{"commands": null}' >"$store"
check "recognizes a broken command list" '.toast.title | endswith("has an unexpected format")' true
key ctrl+equal
check "a zoom shortcut reports a failed save" .toast.title "Not saved: settings.json can’t be changed right now"
key ctrl+u
type_text "fire"
check "a broken command list can't break app search" .selected.itemId app:firefox
key alt+shift+d
check "still refuses a save" .toast.title "Not saved: settings.json can’t be changed right now"
check_output "or be overwritten" '{"commands": null}' cat "$store"
echo '{"general": {"uiZoom": 1.1}, "extra": "kept"}' >"$store"
zoom() { window_get zoom | jq -r .zoom; }
check_output "a repaired file takes effect immediately" 1.1 zoom
key alt+shift+d
check_output "saving works again" false jq -r '.commands["app:firefox"].enabled' "$store"
check_output "an older file gains the defaults and keeps other keys" '1|90|kept' jq -r '[.schemaVersion, .general.popToRootTimeout, .extra] | join("|")' "$store"
key ctrl+u
check "the disabled app is missing" 'any(.rows[]; .itemId == "app:firefox")' false
echo '{}' >"$store"
check "restoring settings updates the open root list" 'any(.rows[]; .itemId == "app:firefox")' true
key ctrl+comma
type_text zoom
check "shows the restored zoom" .selected.typeLabel 100%
key ctrl+equal
check "the value follows the keyboard shortcut" .selected.typeLabel 110%
call settings.updateGeneralSettings '{"uiZoom":2}' | jq -e '.ok == false' >/dev/null && pass "out-of-range zoom is refused" || bad "accepted an out-of-range zoom"
check_output "the last good zoom is still saved" 1.1 jq -r .general.uiZoom "$store"

exit $headless_fail
