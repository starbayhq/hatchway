#!/bin/bash
# The launcher on a fractionally scaled output, and across a live change of scale.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1920x1200 1.5

open_launcher
check "1920x1200 at 1.5 is 1280x800 logical" '.window | "\(.width)x\(.height)@\(.devicePixelRatio)"' "1280x800@1.5"
shot root-1.5x
type_text "fire"
check "typing searches" '[.selected.title, .searchPending] | join(",")' "Firefox,false"
key ctrl+k
check "Ctrl+K opens the action panel" '.actionPanelOpen' true
shot actions-1.5x
key Escape
set_output 1280x800 1
check "the card is still shown after a change of scale" '[.opened, .contentRevealed, .query] | join(",")' "true,true,fire"
shot rescaled-1x
