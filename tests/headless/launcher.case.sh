#!/bin/bash
# Rows, the footer, popups, empty states and views, with real keys and pointer.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

item_center() { items "$1" | jq -r '[.[] | select(.visible)][0] | "\(.x + .width / 2 | round) \(.y + .height / 2 | round)"'; }
item_title() { items "$1" title | jq -r '.[0].title'; }
check_item() {
  local deadline=$((${EPOCHREALTIME/./} + 3000000)) value
  until value=$(item_title "$2") && [[ $value == "$3" ]]; do
    ((${EPOCHREALTIME/./} < deadline)) || { bad "$1 (wanted $3, got $value)"; return; }
    sleep 0.02
  done
  pass "$1"
}

mkdir -p "$HEADLESS_DIR/home/.config/hatchway/script-commands"
cat >"$HEADLESS_DIR/home/.config/hatchway/script-commands/deploy.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Deploy Site
# @raycast.mode compact
# @raycast.argument1 { "type": "text", "placeholder": "Branch" }
# @raycast.argument2 { "type": "password", "placeholder": "Token", "optional": true }
# @raycast.argument3 { "type": "dropdown", "placeholder": "Target", "data": [{"title": "Staging", "value": "s"}, {"title": "Production", "value": "p"}] }
[[ $1 == fail ]] && { echo "No such branch"; exit 1; }
echo "Deployed $1 to $3, token ${#2}"
SCRIPT
cat >"$HEADLESS_DIR/home/.config/hatchway/script-commands/build.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Build Site
# @raycast.mode fullOutput
# @raycast.argument2 { "type": "password", "placeholder": "Token" }
printf 'Token %s' "${2::4}"; sleep 0.8; echo "${2:4}, ok"
sleep 1234 & wait
SCRIPT
cat >"$HEADLESS_DIR/home/.config/hatchway/script-commands/visitors.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Visitors Today
# @raycast.mode inline
# @raycast.refreshTime 1m
printf '12 so far\nmore\n'
SCRIPT
chmod +x "$HEADLESS_DIR"/home/.config/hatchway/script-commands/*.sh

echo "row numbers"
open_launcher
wtype -P Control_L -s 1200 -p Control_L &
sleep 0.8
[[ $(window_get numbersShown | jq .numbersShown) == true ]] && pass "holding Ctrl numbers the rows" || bad "no numbers while Ctrl is held"
wait $!
type_text "ma"
settle
second=$(state '[.rows[] | select(.rowKind == "item")][1].itemId')
forget_calls
key ctrl+2
check "Ctrl+2 opens the second row" '.launches[0].id // "none" | "app:" + .' "$second"

echo "running apps"
open_launcher
key ctrl+u
type_text "fire"
check_item "Enter opens an app that isn't running" primaryButton "Open Application"
key ctrl+c
check_output "Ctrl+C with no text selected copies the result" firefox.desktop get_clipboard
open_launcher
key ctrl+u
type_text "editor"
check "the app under the launcher is found" '[.selected.title, .searchPending] | join(",")' "Text Editor,false"
check_item "Enter switches to one that is" primaryButton "Switch to Application"

echo "footer"
click $(item_center actionsButton)
check "Actions opens the panel" '.actionPanelOpen' true
click $(item_center actionsButton)
check "and closes it again" '[.actionPanelOpen, .opened] | join(",")' "false,true"
type_text "!"
check "typing still goes to the search field" '.query' "editor!"
key BackSpace
settle
forget_calls
click $(item_center primaryButton)
check "the first button opens the result" '[.launches[].id] | join(",")' org.example.TextEditor
check "and closes the launcher" '.opened' false

echo "a script command"
open_launcher
type_text "deploy"
check "the script is selected" '[.selected.title, .searchPending] | join(",")' "Deploy Site,false"
key shift+Tab
check "Shift+Tab enters the last field from search" .argFocus 2
key shift+Tab
check "and steps back to the password" .argFocus 1
key Escape
key Return
check "Enter goes to the first empty pill it needs" '[.opened, .argFocus] | map(tostring) | join(",")' "true,0"
type_text "main"
key Tab
type_text "sec"
key Down Page_Down ctrl+Down ctrl+n super+j F1 Escape
type_text "ret"
check "movement cannot spill a password into search" '[.query,.argFocus,.argValues.argument2]|join("|")' 'deploy|1|secret'
key ctrl+comma Escape ctrl+z
check "Back restores the branch and leaves the password blank" '[.argFocus,.argValues.argument1,.argValues.argument2,.argumentInputs[1].activeFocus]|join("|")' '1|main||true'
type_text "secret"
key Tab Right Right
check "the pills keep their values" '.argValues | [.argument1, .argument2, .argument3] | join(",")' "main,secret,p"
check "the password is hidden" '.argumentInputs[1].echoMode != 0' true
key Return
check "the script gets them" '.toast.title' "Deployed main to p, token 6"
type_text "x"
key ctrl+u
type_text "deploy"
settle
key Tab ctrl+a
type_text "fail"
key Tab Tab Right Return
check "a failure says so" '[.toast.style, .toast.title] | join(",")' "failure,No such branch"
settle  # The footer positions the newly visible button on the next frame.
click $(item_center toastButton)
check "its button opens the toast's actions" '[.toastPanelOpen, (.panel.actions | join(","))] | join(":")' "true:Copy Error Message"
key Return
check "Enter copies the message" '.toast.title' "Copied to Clipboard"
check_output "the message is on the clipboard" "No such branch" get_clipboard

echo "script output"
key ctrl+u
type_text "visitors"
subtitle() { window_get selectedRow | jq -r .selectedRow.subtitle; }
check_output "an inline script's first line shows beside its title" "12 so far" subtitle
key ctrl+u
type_text "build"
key Return
type_text "hunter2"
key Return
copied() { key Return; get_clipboard; }
sleep 0.4
check_output "half a password isn't there to copy" "No such branch" copied
key ctrl+s
check_output "nor is it when you stop there" "No such branch" copied
key ctrl+r
check_output "its output is there while it runs, without the password" "Token ••••, ok" copied
shot script-output
running() { local p; for p in $(session_pids); do tr '\0' ' ' </proc/$p/cmdline; done 2>/dev/null | grep -q "[s]leep 1234" && echo yes || echo no; }
check_output "with what it started" yes running
key Escape
check_output "going back stops all of it" no running
check "and says so" '[.view, .toast.title] | join(",")' "root,Build Site stopped"

echo "empty states"
key Escape
key ctrl+u
type_text "zzqx"
key ctrl+p
type_text "app"
key Return
check "a filter can leave nothing" '[.rows[] | select(.rowKind == "item")] | length' 0
check_item "with a way out" emptyButton "Show All"
key ctrl+p
check "the filter opens over the empty view" .dropdownOpen true
click $(item_center emptyButton)
check "a click beside it keeps the filter" '[.dropdownOpen, (.rows | length)] | join("|")' "false|0"
key Return
check "Enter takes it and keeps the query" '[.query, ([.rows[] | select(.rowKind == "item")] | length > 0)] | map(tostring) | join(",")' "zzqx,true"

echo "clipboard history"
key ctrl+u
printf 'first copy' | set_clipboard
sleep 0.3
run_command builtin:clipboard-history
check "it opens on the newest copy" '[.view, .selected.title] | join(",")' "clipboard,first copy"
close_launcher
printf 'hunter2' | wl-copy --sensitive >/dev/null 2>&1
sleep 0.3
run_command builtin:clipboard-history
check "a password manager's copy is not kept" '[.view, .selected.title] | join(",")' "clipboard,first copy"
grep -rq hunter2 "$HEADLESS_DIR/home" && bad "it was written to disk" || pass "nor written to disk"
close_launcher
printf 'second copy' | set_clipboard
sleep 0.3
run_command builtin:clipboard-history
wait_for '.opened and .hasKeyboard' true
check "a new copy is there on reopening" '[.view, .selected.title] | join(",")' "clipboard,second copy"
type_text "nothing like this"
check_item "no match offers to clear the search" emptyButton "Clear Search"
key Return
check "Enter clears it" '[.query, .selected.title] | join(",")' ",second copy"
background_text clear >/dev/null
key Return
check_background "Enter pastes into the window underneath" "second copy"

echo "the list while a popup is open"
run_command builtin:clipboard-history
wait_for '.opened and .hasKeyboard' true
settle
before=$(state .selected.itemId)
key ctrl+k
check "the panel is open" '.actionPanelOpen' true
printf 'third copy' | set_clipboard
sleep 0.5
check "a new copy waits for the panel" '[.rows[] | select(.rowKind == "item")][0].itemId' "$before"
key Escape
check "and shows once it closes" '[.rows[] | select(.rowKind == "item")][0].title' "third copy"
check "with the same row selected" .selected.itemId "$before"

echo "one launch"
key Escape Escape
open_launcher
key ctrl+u
type_text "music"
settle
forget_calls
key Return Return Return
sleep 0.4
check "three quick Enters launch once" '[.launches[].id] | join(",")' org.example.Music

echo "a question"
open_launcher
type_text "shutdown"
settle
wtype -P Return -s 900 -p Return
check "holding Enter asks once and doesn't answer" .alert "Shut Down"
key Escape Return Return
sleep 0.3
check "nor does the second Enter of a double press" .alert "Shut Down"
type_text "x"
key BackSpace BackSpace ctrl+v
check "and no key edits the text behind it" '[.alert, .query] | join(",")' "Shut Down,shutdown"
confirm=$(items confirmationButton | jq -r '.[1] | "\(.x + .width/2 | round) \(.y + .height/2 | round)"')
key Escape
check "Esc takes it back" '[.alert, .opened, .query] | map(tostring) | join(",")' "null,true,shutdown"
input "$(move $confirm)"
key Return
input press
sleep 0.3
input release
check "an immediate click cannot confirm, even if released later" .alert "Shut Down"
[[ $(call_count omarchy-system) == 0 ]] && pass "nothing has shut down" || bad "it shut down"
key Return
check_output "until Enter says so" 1 call_count omarchy-system

exit $headless_fail
