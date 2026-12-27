#!/bin/bash
# The launcher on a fractionally scaled output, and across a live change of scale.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1920x1200 1.5

small='(.opened or .hasKeyboard or .contentRevealed | not) and .window.width > 0 and .window.height > 0 and .window.width < .screen.width and .window.height < .screen.height'
check "the initial layer warms only the first rows" "($small) and .window.height < 350" true
open_launcher
check "1920x1200 at 1.5 is 1280x800 logical" '.window | "\(.width)x\(.height)@\(.devicePixelRatio)"' "1280x800@1.5"
shot root-1.5x
click 1230 750
check "a click beyond the hidden size dismisses and shrinks the layer" "$small" true
open_launcher
type_text "fire"
check "typing searches" '[.selected.title, .searchPending] | join(",")' "Firefox,false"
key ctrl+k
check "Ctrl+K opens the action panel" '.actionPanelOpen' true
shot actions-1.5x
key Escape
set_output 1280x800 1
check "the card is still shown after a change of scale" '[.opened, .contentRevealed, .query] | join(",")' "true,true,fire"
shot rescaled-1x
key ctrl+u Down Down Down Down Down Down
settle
selected=$(state .selected.itemId)
set_output 800x300 1
check "the same result stays visible after shrinking" '.window.height == 300 and .rows[.selectedIndex].rect != null' true
check "resizing keeps the target of Enter" .selected.itemId "$selected"
close_launcher
call settings.updateGeneralSettings '{"uiZoom":1.5}' >/dev/null
open_view builtin:clipboard-history
key ctrl+p
check "the filter fits below the header on a short screen" '.dropdownOpen and .filterInput.activeFocus and (.filterInput.y + .filterInput.height <= .window.height)' true
exit $headless_fail
