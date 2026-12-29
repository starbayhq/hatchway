#!/bin/bash
# Prompts, arguments and confirmations on small screens.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  local db=$HEADLESS_DIR/home/.local/share/hatchway/db
  mkdir -p "$db"
  jq -cn '{quicklinks:[{id:"long", title:"Long Link", link:("https://example.org/" + ("a" * 2000) + "#last")}]}' >"$db/quicklinks.json"
  jq -cn '{searchHistory:[("https://example.org/" + ("x" * 2000) + "#end"), "firefox"]}' >"$db/frecency.json"
  local script=$HEADLESS_DIR/home/.config/hatchway/script-commands/confirm.sh
  mkdir -p "${script%/*}"
  {
    echo '#!/bin/bash'
    echo '# @raycast.schemaVersion 1'
    printf '# @raycast.title Confirm Document Cleanup %0400d\n' 1
    echo '# @raycast.mode compact'
    echo '# @raycast.needsConfirmation true'
    echo 'touch "$HEADLESS_DIR/unwanted"'
  } >"$script"
  chmod +x "$script"
}
start_session

echo "a prompt error with a draft"
open_launcher
key Up
check "history skips addresses too long to show in full" '[.query,.selected.itemId]|join("|")' 'firefox|app:firefox'
key Down
type_text "example.org/item"
key ctrl+shift+s
type_text "Draft"
key ctrl+a
printf '%02001d' 0 | set_clipboard
key ctrl+v
check "a paste that doesn't fit leaves the whole selection" '[.view,.query,.queryInput.selectedText,.toast.style]|join("|")' 'quicklink|Draft|Draft|failure'
message=$(state .toast.title)
key ctrl+t
check "Ctrl+T opens the action shown in the footer" .panel.actions[0] "Copy Error Message"
wtype -M ctrl -P bracketleft -s 920 -p bracketleft -m ctrl
check "holding Back closes only the popup" '[.view,.query,.toastPanelOpen,.queryInput.activeFocus]|join("|")' 'quicklink|Draft|false|true'
key ctrl+t Return
check_output "Enter copies the message" "$message" get_clipboard
check "the draft still has the keyboard" '[.view,.query,.queryInput.activeFocus]|join("|")' 'quicklink|Draft|true'
wtype -P Escape -s 920 -p Escape
check "holding Escape cancels just the edit" '[.opened,.view,.query]|join("|")' 'true|root|example.org/item'

echo "an existing value longer than the field"
key ctrl+u
type_text "long link"
check "the saved link is selected" .selected.itemId quicklink:long
key ctrl+e
check "editing refuses to present a partial link" '[.view,.selected.itemId,.toast.style]|join("|")' 'root|quicklink:long|failure'
link() { call quicklinks.getAll | jq -r '.data[0].link|endswith("#last")'; }
check_output "the end is still on disk" true link

echo "an argument that would be cut short"
key ctrl+u
type_text "create quick"
key Tab
type_text "Docs"
key Tab
printf 'https://example.org/%02000d#end' 1 | set_clipboard
key ctrl+v Return
check "Enter cannot submit a partial URL" '[.argFocus,.argValues.name,.argValues.link,.toast.style]|join("|")' '1|Docs||failure'
key ctrl+bracketleft
check "Back leaves the fields" '[.argFocus,.query]|join("|")' '-1|create quick'
key Tab Tab
printf '%02000d' 0 | set_clipboard
key ctrl+v
check "the full field limit is available" '(.argValues.link|length)' 2000
key ctrl+a
type_text "example.org/docs"
key Return
check "a shorter replacement can be saved" .toast.title "Docs created"
titles() { call quicklinks.getAll | jq -r '[.data[].title]|join(",")'; }
check_output "exactly one new link was saved" 'Long Link,Docs' titles

echo "reading a long address in About"
key ctrl+u
type_text "long link"
set_output 800x450 1
call settings.updateGeneralSettings '{"uiZoom":1.5}' >/dev/null
key ctrl+shift+k
details() { items aboutDetails contentY contentHeight atYBeginning atYEnd | jq -r ".[0] | $1"; }
check_output "the first line fits on the screen" true details '.y > 0 and .atYBeginning and .height < .contentHeight'
key Page_Down
check_output "Page Down scrolls inside About" true details '.contentY > 0'
key End
check_output "End reaches the last line" true details .atYEnd
key F1
guide_title() { items infoPanel title | jq -r '.[] | select(.visible) | .title'; }
check_output "F1 shows help for About" "Keyboard Shortcuts" guide_title
key Home Escape
check_output "About keeps its place after help" true details .atYEnd
key Home
check_output "Home returns to the top" true details .atYBeginning
key ctrl+bracketleft
check "the search and selection stayed put" '[.query,.selected.itemId,.queryInput.activeFocus]|join("|")' 'long link|quicklink:long|true'

echo "a setting changes behind the guide"
key ctrl+p F1
config=$HEADLESS_DIR/home/.config/hatchway/config.json
jq '.rootFilter = false' "$config" >"$config.new" && mv "$config.new" "$config"
has_filter() { window_get rootFilterEnabled | jq -r .rootFilterEnabled; }
check_output "the filter was turned off" false has_filter
key F1
check "a vanished filter gives focus back to search" '[.queryInput.activeFocus,.panel == null,.query]|join("|")' 'true|true|long link'

echo "a long confirmation"
key ctrl+u
type_text "confirm document"
key Return
buttons() { items confirmationButton | jq -c '[.[] | select(.visible and .y > 0 and .y + .height <= 450) | .y]'; }
question() { items confirmationText atYBeginning atYEnd | jq -r ".[0] | $1"; }
check_output "the start of the title is readable" true question '.atYBeginning and (.atYEnd | not)'
before=$(buttons)
check_output "both buttons fit" 2 jq length <<<"$before"
key End
check_output "the question is reachable" true question .atYEnd
check_output "the buttons stay put" "$before" buttons
key ctrl+bracketleft
check "Back cancels only the confirmation" '[.alert,.query,.opened]|join("|")' '|confirm document|true'
[[ ! -e $HEADLESS_DIR/unwanted ]] || bad "the script ran"
exit "$headless_fail"
