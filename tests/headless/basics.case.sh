#!/bin/bash
# Opening, finding, moving, launching and closing.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

echo "opening"
check "closed at start, without the keyboard" '[.opened, .hasKeyboard] | join(",")' "false,false"
open_launcher
check "open shows the root list" '[.view, .query, (.rows | length > 20)] | join(",")' "root,,true"
check "every sample app is listed" '[.rows[] | select(.itemId | startswith("app:"))] | length' 15
check "the first command is selected" '.selectedIndex == ([.rows[].rowKind] | index("item"))' true
shot root-1x
first=$(state .selectedIndex)
key Down
check "Down selects the next row" ".selectedIndex > $first" true
key Up
check "Up goes back" .selectedIndex "$first"

echo "launching"
type_text $'fire\n'
check "Enter right after typing launches what was typed" '[(.launches[].id), .opened] | map(tostring) | join(",")' firefox,false
settle
[[ $(calls uwsm-app) == '{"command":"uwsm-app","args":["--","gtk-launch","--","firefox.desktop"]}' ]] &&
  pass "the launch reached uwsm-app once" || bad "uwsm-app calls: $(calls uwsm-app)"
open_launcher
type_text "music"
check "typing searches" '[.query, .selected.title, .searchPending] | join(",")' "music,Music,false"
settle
forget_calls
click $(center '.rows[] | select(.itemId == "app:org.example.Music") | .rect')
check "a click launches the row" '[(.launches[].id), .opened] | map(tostring) | join(",")' org.example.Music,false

echo "closing"
open_launcher
type_text "fire"
key ctrl+k
check "Ctrl+K opens the action panel" '[.actionPanelOpen, (.panel.actions | length > 3)] | join(",")' true,true
shot actions-1x
type_text "é"
check "a letter without a shortcut filters the panel" '[.view, .panel.filter] | join(",")' "root,é"
key Escape
check "Esc closes only the panel" '[.actionPanelOpen, .opened, .query] | join(",")' "false,true,fire"
key Escape
check "then clears the query" '[.query, .opened] | join(",")' ",true"
key Escape
check "then closes the launcher" '[.opened, .hasKeyboard] | join(",")' "false,false"
open_launcher
click 5 5
check "a click outside the card closes it" '.opened' false

echo "only applications"
request '{"op":"toggleOnly","filter":"applications"}' >/dev/null
# With the keyboard: Qt can miss it leaving when it arrives in the same moment.
check "the shortcut lists only applications" '.hasKeyboard and ([.rows[] | select(.rowKind == "item") | .itemId | startswith("app:")] | length > 0 and all)' true
request '{"op":"toggleOnly","filter":"applications"}' >/dev/null
check "a second press closes" '.opened' false
open_launcher
check "the next opening lists everything" '[.rows[] | select(.rowKind == "item") | .itemId | startswith("app:")] | all' false

echo "leaving search history"
key Up
check "Up recalls the last search" .query music
key ctrl+comma Down
check "Down moves in Settings after recalling a search" '.view == "settings" and .selectedIndex > ([.rows[].rowKind] | index("item"))' true

key shift+Escape
key $(state '[.rows[] | select(.rowKind == "item") | .itemId] | index("builtin:settings") | [range(.) | "Down"] | join(" ")')
key Return
check "Settings opens from the list" .view settings
key Escape
check "Back keeps the command selected after it moves into Suggestions" .selected.itemId builtin:settings

echo "turning off the filter"
key ctrl+p Down Return
check "Applications hides commands" 'all(.rows[] | select(.rowKind == "item"); .itemId | startswith("app:"))' true
key ctrl+comma
type_text "filter button"
key Return
check "the filter button is off" .selected.typeLabel Off
key Escape Escape
type_text "2+2"
check "returning from Settings also clears the hidden filter" .selected.rowKind calculator

echo "editing a calculation from Commands"
key Return
check_output "Enter copies the answer" 4 get_clipboard
# A clipboard update can beat the focus change. Don't mistake the old
# keyboard grant for a new one when opening Commands immediately.
check "copying gives the keyboard back" '.opened or .hasKeyboard' false
printf unchanged | set_clipboard
request '{"op":"toggleOnly","filter":"commands"}' >/dev/null
wait_for '.opened and .hasKeyboard and .contentRevealed and (.searchPending | not)' true || die "Commands did not open"
type_text "calculator history"
key Return
check "Commands opens the saved calculation" '[.view, .selected.title] | join("|")' "calculator-history|4"
check_background "the search stayed in the launcher" ""
type_text "4"
key ctrl+k
type_text "edit calculation"
key Return
check "editing restores the question in All" '[.view, .query, .selected.rowKind] | join("|")' "root|2+2|calculator"
type_text "+3"
check "typing continues the calculation" '[.query, .selected.title] | join("|")' "2+2+3|7"
check_output "editing leaves the clipboard alone" unchanged get_clipboard
check_output "the stored entry stays unchanged" '["2+2"]' jq -c '[.history[].query]' "$HEADLESS_DIR/home/.local/share/hatchway/db/calculator.json"
request '{"op":"toggleOnly","filter":"applications"}' >/dev/null
check "the Applications shortcut still works" '[.rows[] | select(.itemId | startswith("app:"))] | length' 15

echo "a failed clear keeps calculations in recent searches"
close_launcher
open_view builtin:calculator-history
db=$HEADLESS_DIR/home/.local/share/hatchway/db
jq '.history += .history' "$db/calculator.json" >"$db/new" && mv "$db/new" "$db/calculator.json"
check "duplicate calculation IDs block writes" '.toast.title | endswith("has duplicate IDs")' true
clear_history() { key ctrl+shift+d; check "clearing asks first" .alert "Delete All Entries"; sleep 0.3; key Return; }
clear_history
check "clearing failed" .toast.title "Not saved: calculator.json can’t be changed right now"
check_output "the calculation is still recalled" true jq '.searchHistory | contains(["2+2"])' "$db/frecency.json"
jq '.history |= unique_by(.id)' "$db/calculator.json" >"$db/new" && mv "$db/new" "$db/calculator.json"
clear_history
check "the clear succeeds after repair" .toast.title "History cleared"
check_output "the cleared query is forgotten" false jq '.searchHistory | contains(["2+2"])' "$db/frecency.json"

echo "aliases follow the same case rules in the editor and search"
key shift+Escape
type_text firefox
alias_prompt() {
  key ctrl+k
  type_text alias
  key Return
  check "editing the alias" .view alias
}
alias_prompt
type_text ff
firefox_alias() { call rootSearch.search '{"query":"firefox"}' | jq -r '.data[0].rows[0].alias'; }
echo '{"commands":{"app:firefox":{"alias":"fx"},"app:org.example.Files":{"alias":"FM"}}}' >"$db/settings.json"
check_output "the saved alias changed during typing" fx firefox_alias
key Return
check "a stale edit leaves the draft open" '[.view,.query,.toast.style] | join("|")' 'alias|ff|failure'
check_output "the newer alias survives" fx firefox_alias
key Escape
key ctrl+u
type_text firefox
alias_prompt
key ctrl+a
type_text fm
key Return
check "case differences cannot steal an existing alias" '[.view, .toast.title] | join("|")' 'alias|Alias “fm” is already used by Files'
key Escape
key ctrl+u
type_text fm
check "the original app still owns Enter" .selected.itemId app:org.example.Files
key ctrl+u
type_text firefox
key ctrl+k
type_text "remove alias"
check "the panel refers to the old alias" .panel.actions[0] "Remove Alias"
jq '.commands["app:firefox"].alias = "fox"' "$db/settings.json" >"$db/new" && mv "$db/new" "$db/settings.json"
check_output "the alias changed under the panel" fox firefox_alias
key Return
check "an old panel cannot remove the new alias" .toast.title "Alias changed. Select it again."
check_output "the changed alias is still searchable" fox firefox_alias

exit $headless_fail
