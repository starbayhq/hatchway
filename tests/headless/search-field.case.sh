#!/bin/bash
# The search text, argument pills and popup filters, with real keys and pointer.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

one_caret() { [[ $(items caret visible | jq '[.[] | select(.visible)] | length') == 1 ]] && pass "$1" || bad "$1"; }

echo "typing and the caret"
open_launcher
label() { items "$1" accessibleName | jq -r '.[0].accessibleName'; }
check_output "the search field has an accessible name" "Search for apps and commands…" label queryInput
check "the field has the keyboard on open" '.queryInput.activeFocus' true
one_caret "one caret on screen"
type_text "firfox"
key Left Left Left
type_text "e"
check "a letter goes in at the caret" '.query' firefox
check "the caret stays behind it" '.queryInput.cursorPosition' 4
key Home Delete End BackSpace
check "Home, Delete, End and Backspace" '.query' irefo
key ctrl+u
type_text "foo bar baz"
key ctrl+Left ctrl+BackSpace
check "Ctrl+Left and Ctrl+Backspace work by word" '.query' "foo baz"
key ctrl+w
check "Ctrl+W deletes back to a space" '.query' "baz"
key ctrl+z
check "Ctrl+Z takes it back" '.query' "foo baz"
key ctrl+a
check "Ctrl+A selects everything" '.queryInput.selectedText' "foo baz"
type_text "n"
check "typing replaces the selection" '.query' n
key ctrl+u
printf 'cafe\u0301 你好 👍🏽 <b>x</b>' | type_text
check "accents, CJK, emoji and markup are plain text" '.query' "$(printf 'cafe\u0301 你好 👍🏽 <b>x</b>')"
key ctrl+u
type_text "fire"

echo "clipboard"
key ctrl+a ctrl+c
check_output "Ctrl+C copies the selected text" fire get_clipboard
key ctrl+x
check "Ctrl+X cuts" '.query' ""
key ctrl+v
check "Ctrl+V pastes" '.query' fire
printf 'https://example.org/%02000d#end' 1 | set_clipboard
key ctrl+a ctrl+v
check "an oversized paste cannot turn into an incomplete URL" '[.query,.queryInput.selectedText,.toast.style] | join("|")' 'fire|fire|failure'
printf 'one\r\ntwo\nthree' | set_clipboard
key ctrl+a ctrl+v
check "a paste is one line and replaces the selection" '.query' "one two three"
key Home
printf 'zero ' | set_clipboard
key shift+Insert
check "Shift+Insert pastes at the caret" '.query' "zero one two three"
key super+a super+x super+v
check "Super+A, X and V do the same" '.query' "zero one two three"
printf 'teXt\u00a0Editor' | set_clipboard
key ctrl+a ctrl+v
check "a pasted nonbreaking space matches without rewriting the query" '[.selected.title, .query] | join("|")' $'Text Editor|teXt\u00a0Editor'

echo "reopening"
key ctrl+u
type_text "files"
close_launcher
open_launcher
check "the old query is still there, selected" '[.query, .queryInput.selectedText] | join("|")' "files|files"
type_text "c"
check "typing replaces it" '.query' c
key Escape ctrl+z
check "Ctrl+Z brings a cleared query back" '.query' c
key Escape

echo "mouse"
type_text "hello brave world"
settle
click $(char_xy queryInput 5)
check "a click puts the caret there" '.queryInput.cursorPosition' 5
click $(char_xy queryInput 8) 2
check "a double click selects the word" '.queryInput.selectedText' brave
drag $(char_xy queryInput 0) $(char_xy queryInput 5)
check "a drag selects" '.queryInput.selectedText' hello
key ctrl+k
type_text "cpy"
key Left Left
type_text "o"
check "typing goes to the action panel's filter" '[.panel.filter, .query] | join("|")' "copy|hello brave world"
check_output "the popup names its own filter" "Search actions or shortcuts…" label filterInput
one_caret "which has the only caret"
click $(char_xy queryInput 17)
check "a click on the search text closes the panel" '.actionPanelOpen' false
type_text "!"
check "and typing goes to the query" '.query' "hello brave world!"

echo "argument pills"
key ctrl+u
type_text "google"
settle
key Tab
type_text "cats"
check "Tab goes into the pill" '[.query, .argFocus, .argValues.query] | map(tostring) | join("|")' "google|0|cats"
check_output "the argument keeps its label after typing" Query label argumentInput
one_caret "the caret is in the pill"
key Left Left
type_text "r"
check "a pill edits at its caret" '.argValues.query' carts
printf 'my dogs' | set_clipboard
key ctrl+a ctrl+v
check "Ctrl+V pastes into it" '[.query, .argValues.query] | join("|")' "google|my dogs"
key ctrl+k Escape
check "Esc closes a panel over the pill first" '[.actionPanelOpen, .argFocus] | map(tostring) | join("|")' "false|0"
key Escape
check "then leaves the pill" '[.argFocus, .query] | map(tostring) | join("|")' "-1|google"
click $(center '.argumentInputs[0]')
check "a click on the pill enters it" '.argFocus' 0
key ctrl+a BackSpace BackSpace
check "Backspace on an empty pill goes back to the query" '[.argFocus, .query] | map(tostring) | join("|")' "-1|google"

echo "input method"
key ctrl+u
type_text "ab"
key Left
ime on
ime preedit にほ
check "composing text shows at the caret" '.queryInput.preeditText' にほ
check "and doesn't search yet" '.query' ab
ime commit 日本
check "the committed text goes in at the caret" '.query' a日本b
ime off

echo "views"
key ctrl+u
run_command builtin:emoji-picker
check "the emoji grid opens" '.view' emoji
type_text "cat"
settle
first=$(state .selected.itemId)
key Right
check "arrows move in the grid" ".selected.itemId != \"$first\"" true
key ctrl+Left
check "Ctrl+Left moves the caret" '.queryInput.cursorPosition' 0
key End
wtype -P BackSpace -s 900 -p BackSpace
check "holding Backspace stops at the empty field" '[.view, .query] | join("|")' "emoji|"
key BackSpace
check "another Backspace goes back" '.view' root

echo "long text"
type_text "the quick brown fox jumps over the lazy dog and then does it all over again, twice"
settle
[[ $(state '.queryInput | .caret.x + 2 <= .x + .width and .caret.x > .x + .width - 20') == true ]] && pass "the caret stays in view" || bad "caret at $(state -c '.queryInput | [.x, .width, .caret.x]')"
shot search-long
key Home
check "Home scrolls back" '.queryInput | (.caret.x - .x | round)' 0

exit $headless_fail
