#!/bin/bash
# Popups, small screens, compact mode, composing text and web searches.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

mkdir -p "$HEADLESS_DIR/home/.config/hatchway/script-commands"
cat >"$HEADLESS_DIR/home/.config/hatchway/script-commands/deploy.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Deploy Site
# @raycast.mode compact
# @raycast.argument1 { "type": "text", "placeholder": "Branch name" }
# @raycast.argument2 { "type": "password", "placeholder": "Access token", "optional": true }
# @raycast.argument3 { "type": "dropdown", "placeholder": "Target", "data": [{"title": "Staging", "value": "s"}, {"title": "Production", "value": "p"}] }
echo ok
SCRIPT
chmod +x "$HEADLESS_DIR/home/.config/hatchway/script-commands/deploy.sh"
launched='[.launches[].id] | join(",")'
popups='[.actionPanelOpen, .dropdownOpen, .toastPanelOpen, .aboutOpen] | map(tostring) | join(",")'

echo "one popup at a time"
open_launcher
type_text "calen"
settle
key ctrl+k
check "the action panel is open" "$popups" true,false,false,false
hover $(items filterInput | jq -r '.[0] | "\(.x + 40 | round) \(.y - 24 | round)"')
check "the pointer picks an action" '.panel.selectedIndex == (.panel.actions | length - 1)' true
key ctrl+k ctrl+k
sleep 0.2
check "but not by resting where one appears" .panel.selectedIndex 0
click 970 235
check "the filter takes its place" "$popups" false,true,false,false
type_text "comm"
key Return
check "Enter picks the filter" "$popups" false,false,false,false
key ctrl+p Return ctrl+u
type_text "fire"
settle
key ctrl+k
run_command builtin:clipboard-history
check "another view closes the panel of the last one" "[.view, ($popups)] | join(\" \")" "clipboard false,false,false,false"
key shift+Escape
type_text "fi"
settle
key ctrl+shift+k
check "About is open" "$popups" false,false,false,true
before=$(state .selected.title)
hover $(center '[.rows[] | select(.rowKind == "item" and .rect)][1].rect')
sleep 0.2
check "the pointer doesn't change what it is about" .selected.title "$before"
type_text "x"
key BackSpace BackSpace
check "nor does typing change the text behind it" .query fi
key ctrl+shift+k
check "its shortcut closes it" "$popups" false,false,false,false

key ctrl+u
type_text "fire"
settle
key ctrl+k
click $(items primaryButton | jq -r '[.[] | select(.visible)][0] | "\(.x + .width / 2 | round) \(.y + .height / 2 | round)"')
check "a click beside a panel only closes it" "[($popups), .opened, ($launched)] | map(tostring) | join(\" \")" "false,false,false,false true "
key ctrl+u
type_text "zzold"
settle
input "$(move $(center '.rows[] | select(.itemId == "fallback:google") | .rect'))" press
key ctrl+a
type_text "zznew"
settle
input release
sleep 0.2
check "a click takes no newer text along" '.opened' true

echo "vim motions"
call settings.updateGeneralSettings '{"navigationBindings": "vim-motions"}' >/dev/null
first=$(state .selectedIndex)
key ctrl+j
check "Ctrl+J goes down" ".selectedIndex > $first" true
key ctrl+k
check "Ctrl+K goes up" '[.selectedIndex, .actionPanelOpen] | map(tostring) | join(",")' "$first,false"
key alt+k
check "Alt+K opens the action panel" "$popups" true,false,false,false
key Escape
call settings.updateGeneralSettings '{"navigationBindings": "emacs"}' >/dev/null

echo "composing text"
key ctrl+u
type_text "fi"
settle
forget_calls
ime on
ime preedit re
check "the text shows" .queryInput.preeditText re
key Return
sleep 0.3
check "Enter doesn't open a result under it" '[(.launches | length), .opened] | join(",")' 0,true
ime preedit re
key Escape
sleep 0.2
check "Esc drops only the composed text" '[.opened, .query, .queryInput.preeditText] | join(",")' true,fi,
ime commit ""
key ctrl+u
type_text "deploy"
settle
key Tab Tab
pixels() { grim -t ppm -g "$(state '.argumentInputs[1] | "\(.x | floor),\(.y | floor) \(.width | ceil)x\(.height | floor)"')" - | md5sum; }
ime preedit SECRET
check "a password can be composed" .argumentInputs[1].preeditText SECRET
sleep 0.2
composed=$(pixels)
ime preedit HIDDEN
sleep 0.2
check_output "and other letters look the same" "$composed" pixels
ime commit ""
key Escape
ime off

key Tab Tab Tab Right
check "the dropdown has a selection" .argValues.argument3 s
key ctrl+k
check "actions open over the dropdown" .actionPanelOpen true
click $(center '.argumentInputs[2]')
check "a click beside the panel leaves the option alone" '[.actionPanelOpen, .argValues.argument3] | join("|")' "false|s"
key Escape

echo "web searches"
key ctrl+u
type_text "zebra stripes & more"
settle
forget_calls
key Return
WAIT_TIMEOUT=3000 check "a web search closes the launcher" .opened false
until (($(call_count omarchy-launch-browser))) || ((${tries:=0} > 100)); do sleep 0.02; ((tries++)); done
address=$(calls omarchy-launch-browser | jq -r '.args | join(" ")')
[[ $address == "file://$HEADLESS_DIR/run/hatchway/open-"*.html ]] && pass "the browser gets the path of a page" || bad "the browser got: $address"
grep -q zebra "$HEADLESS_DIR/calls.log" && bad "the query is in a command line" || pass "no command line has the query"
page=${address#file://}
grep -qF 'content="0;url=https://www.google.com/search?q=zebra%20stripes%20%26%20more"' "$page" && pass "the page leads to the search" || bad "page: $(cat "$page")"
[[ $(stat -c %a "$page") == 600 ]] && pass "and only its owner can read it" || bad "mode $(stat -c %a "$page")"

echo "a phone-sized screen"
set_output 390x844 1
open_launcher
key ctrl+u
type_text "deploy"
settle
key Tab
type_text "a-branch-name-longer-than-its-pill"
settle
check "the caret of a long value is in view" ".argumentInputs[0].caret.x < $(items filterButton | jq '.[0].x')" true
check "and so is some of the search text" '.queryInput.width > 60' true
shot narrow-pills
key Escape
call settings.updateGeneralSettings '{"uiZoom": 1.5}' >/dev/null
settle
key ctrl+k
settle
check "the action panel fits when zoomed" '(.window.width) as $w | .filterInput | .x > 10 and .x + .width < $w - 10' true
shot narrow-panel
key Escape
call settings.updateGeneralSettings '{"uiZoom": 1}' >/dev/null
set_output 1280x800 1

echo "compact mode"
key ctrl+u
call settings.updateGeneralSettings '{"windowMode": "compact"}' >/dev/null
close_launcher
open_launcher
[[ $(window_get compact | jq .compact) == true ]] && pass "only the search field shows" || bad "not compact"
forget_calls
key Return
sleep 0.2
check "Enter doesn't open what can't be seen" '[(.launches | length), .opened] | join(",")' 0,true
[[ $(window_get compact | jq .compact) == false ]] && pass "it brings the list up" || bad "still compact"
close_launcher
open_launcher
[[ $(window_get compact | jq .compact) == true ]] && pass "and the next time starts small" || bad "stayed unfolded"
key ctrl+k
check "Ctrl+K shows its panel" .actionPanelOpen true
[[ $(window_get compact | jq .compact) == false ]] && pass "in a full card" || bad "in a clipped card"

exit $headless_fail
