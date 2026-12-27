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
exit $headless_fail
