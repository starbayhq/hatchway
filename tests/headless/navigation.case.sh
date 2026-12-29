#!/bin/bash
# Keys and clicks should act on just one view, even as it changes.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1
open_launcher
type_text "emoji"
check "the picker is first" .selected.itemId builtin:emoji-picker
wtype -M ctrl -P 1 -s 950 -p 1 -m ctrl
check "holding a row number opens only that result" '[.opened,.view] | join("|")' "true|emoji"
selected_glyph() {
  items emojiGlyph | jq -r --arg symbol "$(state '.selected.itemId | sub("^emoji:"; "")')" 'any(.[]; .visible and .text == $symbol)'
}
check_output "the first grid selection has a glyph" true selected_glyph
key Page_Down
check "paging moves past the initial grid" '.selectedIndex >= 8 and .rows[.selectedIndex].rect != null' true
check_output "a newly visible line draws the selected glyph" true selected_glyph
key Page_Up
check "paging back reveals the first grid row" '.selectedIndex == 1 and .rows[1].rect != null' true
check_output "its glyph comes back too" true selected_glyph
key Right
tile_id=$(state .selected.itemId)
key ctrl+2
check "a grid has no numbered rows to paste" '[.opened,.selected.itemId] | join("|")' "true|$tile_id"
close_launcher
open_view builtin:emoji-picker
type_text avocado
check "the selected tile has its full title" '[.selected.rowKind,.selected.title] | join("|")' 'cells|Avocado'
key ctrl+k
check "the actions are open" .actionPanelOpen true
back=$(state '.queryInput | "\(.x - 26 | round) \(.y + .height / 2 | round)"')
click $back
check "Back beside a panel only dismisses it" '[.view,.actionPanelOpen,.queryInput.activeFocus] | join("|")' "emoji|false|true"
settle
tile() { state "[.rows[] | select(.rowKind==\"cells\" and .rect)][0].rect | \"\\(.x + $1 | round) \\(.y + .height / 2 | round)\""; }
click $(tile '.width - 12')
sleep 0.15
check "clicking the empty end of a row pastes nothing" .opened true
click $(tile 20)
check "the tile itself still works" .opened false
check_output "and copies the selected emoji" 🥑 get_clipboard

echo "moving pins"
call emojiPicker.pin '{"symbol":"🥑"}' >/dev/null
call emojiPicker.pin '{"symbol":"🌱"}' >/dev/null
open_view builtin:emoji-picker
check "the first pin is selected" .selected.itemId emoji:🥑
key ctrl+k
type_text "move pin later"
key Return
check "the moved pin stays selected" .selected.itemId emoji:🥑
key Left
check "the next pin took its place" .selected.itemId emoji:🌱
key ctrl+alt+Down
check "the shortcut moves the selected pin too" .selected.itemId emoji:🌱
key Left
check "the original order is back" .selected.itemId emoji:🥑
close_launcher

echo "direct hotkeys"
open_view builtin:emoji-picker
type_text avocado
key ctrl+k
check "the picker has its actions open" .actionPanelOpen true
open_view builtin:clipboard-history
check "a hotkey replaces the whole view" '[.view,.depth,.query,.actionPanelOpen,.queryInput.activeFocus] | join("|")' 'clipboard|2||false|true'
click $(state '.queryInput | "\(.x - 26 | round) \(.y + .height / 2 | round)"')
check "Back builds a fresh root and selects its first item" '.view == "root" and .depth == 1 and .selected.itemId == ([.rows[] | select(.rowKind == "item")][0].itemId) and .selected != null' true
open_view builtin:emoji-picker
type_text avocado
close_launcher
open_view builtin:clipboard-history
check "a different hotkey starts fresh after hiding" '[.view,.depth,.query] | join("|")' 'clipboard|2|'
key Escape
check "Escape closes the direct view and resets the stack" '[.opened,.view,.depth] | join("|")' 'false|root|1'
open_view builtin:emoji-picker
key shift+Escape
check "Shift+Escape returns to the list without closing" '[.opened,.view,.depth,.query] | join("|")' 'true|root|1|'
type_text "create quick"
key Tab
type_text "Docs"
key ctrl+2
check "a row number cannot launch something else while filling a field" '[.opened,.argFocus,.argValues.name] | join("|")' "true|0|Docs"

echo "finding actions with the keyboard"
key shift+Escape
type_text firefox
guide() { items infoPanel rows | jq -r --arg key "$1" '.[0].rows[]? | select(.label == $key) | .value'; }
key F1
check_output "the guide names the second action" "Open New Window" guide Ctrl+Enter
check_output "and the third" "Copy Desktop ID" guide Ctrl+Shift+Enter
key Return ctrl+d Escape
check "help never runs an action or changes the search" '[.query,.queryInput.activeFocus,.opened,.selected.itemId]|join("|")' 'firefox|true|true|app:firefox'
key ctrl+k ctrl+Down
action='.panel | .actions[.selectedIndex]'
check "the next group starts with Copy" "$action" "Copy Desktop ID"
key ctrl+Up
check "the previous group starts with Open" "$action" "Open Application"
key Page_Down Page_Down
check "paging stops at the last action" "$action" "Disable Command"
key Page_Up
check "paging back reaches the top" .panel.selectedIndex 0
type_text "ctrl + shift"
check "the filter can show all shortcuts with both modifiers" '.panel.actions|join("|")' "Copy Desktop ID|Add to Favorites"
key ctrl+Down
check "section jumps use the filtered list" "$action" "Add to Favorites"
click $(items shortcutsButton | jq -r '.[0] | "\(.x+.width/2|round) \(.y+.height/2|round)"')
check_output "the Keys button explains this panel" "Run the highlighted action" guide Enter
key F1
check "returning keeps the filter and selection" '[.panel.filter,.panel.selectedIndex,.filterInput.activeFocus]|join("|")' 'ctrl + shift|1|true'
type_text " + x"
key ctrl+Up Page_Down Return
check "an empty match runs nothing" '[.actionPanelOpen,.query,(.panel.actions|length)] | join("|")' "true|firefox|0"
key ctrl+u
type_text "shift enter"
check "Enter can be spelled out" "$action" "Open New Window"
key ctrl+u
type_text "ctrl enter"
check "the guide's alternate shortcut finds it too" "$action" "Open New Window"
key ctrl+u
type_text "Ctrl+Shift+C"
check "the shortcut finds the correct action" "$action" "Copy Desktop ID"
key Return
check_output "Enter runs the single match" firefox.desktop get_clipboard

echo "leaving search history"
call frecency.visit '{"id":"app:firefox","query":"fire"}' >/dev/null
call frecency.visit '{"id":"builtin:google-search","query":"search google"}' >/dev/null
open_launcher
key Up Up
check "Up keeps stepping through history" .query fire
key Down
check "Down recalls the newer search" .query "search google"
key Tab
type_text "draft"
key Up
check "Up in the first argument keeps the recalled command" '[.query,.argFocus,.argValues.query]|join("|")' 'search google|0|draft'
key shift+Escape Up Page_Down Down
check "paging leaves history and keeps the query" .query "search google"
key shift+Escape Up ctrl+p Down Return Down
check "changing filters leaves history even without results" '[.query,.selected.title]|join("|")' 'search google|'
key shift+Escape

echo "shortcuts while filling a field"
call settings.updateGeneralSettings '{"navigationBindings":"vim-motions"}' >/dev/null
type_text "search google"
key ctrl+shift+n
type_text "part one"
key F1
check_output "the guide reflects the current Enter action" "Open in Private Window" guide Enter
check_output "and the chosen list keys" "Search actions and shortcuts" guide Alt+K
key Escape
type_text " two"
check "typing resumes in the same field" '[.argFocus,.argValues.query]|join("|")' '0|part one two'
key ctrl+comma Escape alt+k
check "Back from Settings keeps the draft and the chosen action" '[.argFocus,.argValues.query,.panel.actions[0]]|join("|")' '0|part one two|Open in Private Window'
key Escape ctrl+comma
close_launcher
open_launcher
key Escape
check "hiding in Settings discards those answers" '[.view,.argFocus,.argValues.query]|join("|")' 'root|-1|'
exit $headless_fail
