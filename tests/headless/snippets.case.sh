#!/bin/bash
# Snippets: one is created, found, and pasted with its placeholders filled in.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  cat >"$HEADLESS_DIR/fakebin/wl-paste" <<'SH'
#!/bin/bash
if [[ $* == "--no-newline --type text" && -e $HEADLESS_DIR/delay ]]; then
  touch "$HEADLESS_DIR/reading"
  while [[ -e $HEADLESS_DIR/delay ]]; do sleep 0.01; done
  if [[ -e $HEADLESS_DIR/fail ]]; then printf 'partial'; exit 1; fi
fi
exec /usr/bin/wl-paste "$@"
SH
  chmod +x "$HEADLESS_DIR/fakebin/wl-paste"
}
start_session 1280x800 1

open_launcher
type_text "create snippet"
settle
key Tab
type_text "Greeting"
key Tab
template='Dear {argument name="name"}, re: {clipboard}'
type_text "$template"
key Return
check "one is created" .toast.title "Greeting created"
close_launcher
echo -n "your order" | set_clipboard
open_view builtin:search-snippets
type_text "dear"
check "its text finds it" .selected.title Greeting
shot snippets
key Return
check "Enter asks for the argument" .argFocus 0
type_text "Ada"
key Return
check_background "and pastes it filled in" "Dear Ada, re: your order"
check_output "in a private file" 600 stat -c %a "$HEADLESS_DIR/home/.local/share/hatchway/db/snippets.json"

echo "when it can't be saved"
db=$HEADLESS_DIR/home/.local/share/hatchway/db
chmod a-w "$db"
open_launcher
key shift+Escape ctrl+u
type_text "greeting"
settle
key ctrl+k
type_text "rename"
key Return
check "renaming asks for the name" .view snippet
key ctrl+a
type_text "Hello"
for again in "you're told, and keep what you typed" "also the second time"; do
  key Return
  sleep 0.2
  check "$again" '[.toast.title, .query] | join("|")' "Could not save snippets.json|Hello"
done
chmod u+w "$db"
key Return
check "when it can be, it is" .toast.title "Snippet saved"
check_output "really" Hello jq -r '.snippets[0].title' "$db/snippets.json"

echo "a late or failed clipboard read"
printf 'original' | set_clipboard
background_text clear >/dev/null
for outcome in "reopening" "a failed read"; do
  open_view builtin:search-snippets
  key Return
  type_text Ada
  rm -f "$HEADLESS_DIR/reading"
  touch "$HEADLESS_DIR/delay"
  key Return
  check_output "the placeholder asks for the clipboard" "" test -f "$HEADLESS_DIR/reading"
  if [[ $outcome == reopening ]]; then open_launcher; else touch "$HEADLESS_DIR/fail"; fi
  rm -f "$HEADLESS_DIR/delay"
  sleep 0.25
  check_output "$outcome preserves the clipboard" original get_clipboard
  check_background "$outcome pastes nothing" ""
  close_launcher
done
open_view builtin:search-snippets
key Return
type_text "Ada"
key ctrl+Return
check_output "Ctrl+Enter copies the full snippet after a retry" "Dear Ada, re: original" get_clipboard
check_output "the reader and writer release both copies" true request '{"op":"scriptsIdle"}'

echo "working with the unfilled template"
rm -f "$HEADLESS_DIR/reading"
touch "$HEADLESS_DIR/delay"
open_launcher
key shift+Escape ctrl+u
type_text "hello"
check "the original is in root search" .selected.title Hello
key ctrl+k
type_text duplicate
key Return
check "duplication asks only for a name" '[.view,.query] | join("|")' 'snippet|'
type_text "Salutation"
key Return
check_output "a distinct snippet keeps the template" true jq '.snippets | length == 2 and .[1].id != .[0].id and .[1].text == .[0].text' "$db/snippets.json"
check_output "duplication leaves the clipboard alone" "Dear Ada, re: original" get_clipboard
open_view builtin:search-snippets
type_text salutation
check "the copy has its own name" .selected.title Salutation
key ctrl+k
type_text template
key Return
check_output "copying a template preserves its placeholders" "$template" get_clipboard
[[ ! -e $HEADLESS_DIR/reading ]] || bad "a template action read the clipboard"
rm -f "$HEADLESS_DIR/delay"

echo "two drafts in the editor"
id=$(jq -r '.snippets[0].id' "$db/snippets.json")
draft=$HEADLESS_DIR/run/hatchway/snippet-$id.txt
open_view builtin:search-snippets
key ctrl+e
check_output "the editor gets a private file" 600 stat -c %a "$draft"
printf 'one\ntwo\n' >"$draft.new" && mv "$draft.new" "$draft"
check_output "saving from the editor keeps multiple lines" $'one\ntwo' jq -r '.snippets[0].text' "$db/snippets.json"
check_output "the draft writer releases the original text" true request '{"op":"draftReleased"}'
jq '.snippets[0].text = "newer" | .snippets += [{id:"second", title:"Second", text:"other"}]' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
open_view builtin:search-snippets
type_text "second"
check "the store was reloaded" .selected.title Second
key ctrl+e
check_output "the second draft opens" other cat "$HEADLESS_DIR/run/hatchway/snippet-second.txt"
sleep 0.15
check_output "the first draft did not overwrite the newer text" newer jq -r '.snippets[0].text' "$db/snippets.json"

echo "the editor saves while the store is unwritable"
open_view builtin:search-snippets
type_text "hello"
check "the first snippet is selected" .selected.title Hello
chmod a-w "$db"
printf 'unsaved edit\n' >"$draft"
check "an editor save failure is reported" .toast.title "Could not save snippets.json"
chmod u+w "$db"
key ctrl+e
check_output "reopening retries the save" "unsaved edit" jq -r '.snippets[0].text' "$db/snippets.json"
check_output "the editor keeps the new text" "unsaved edit" cat "$draft"

echo "a snippet disappears during a rename"
open_view builtin:search-snippets
type_text "hello"
key ctrl+k
type_text "rename"
key Return ctrl+a
type_text "New name"
check "a rename is in progress" .view snippet
call rootSearch.performAction "{\"id\":\"snippet:$id\",\"action\":\"delete-entry\"}" >/dev/null
check_output "the snippet was deleted" 2 jq '.snippets | length' "$db/snippets.json"
key Return
check "an old rename cannot recreate it" .toast.title "This snippet is gone"
check_output "no incomplete row was saved" 2 jq '.snippets | length' "$db/snippets.json"
check_output "editing and deleting the original left the copy intact" "$template" jq -r '.snippets[] | select(.title == "Salutation") | .text' "$db/snippets.json"

echo "a duplicate ID in a file edited outside Hatchway"
open_view builtin:search-snippets
type_text second
check "one snippet is selected" .selected.title Second
jq '.snippets[0].id = "second"' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
check "duplicate IDs explain why saving stopped" '.toast.title | endswith("has duplicate IDs")' true
key ctrl+d
check "deletion is blocked" .toast.title "Not saved: snippets.json can’t be changed right now"
check_output "both entries survive" '["second","second"]' jq -c '[.snippets[].id]' "$db/snippets.json"
jq '.snippets[0].id = "first" | .snippets[1].title = "Second repaired"' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
check "the repaired list reloads" .selected.title "Second repaired"
key ctrl+d
check_output "deleting works again for just the selected row" '["first"]' jq -c '[.snippets[].id]' "$db/snippets.json"

echo "a rename changes the order of the list"
jq '.snippets += [{id:"other",title:"Yankee",text:"other"}]' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
open_view builtin:search-snippets
check "two snippets are in name order" '[.rows[].title] | join("|")' "Salutation|Yankee"
key ctrl+r ctrl+a
type_text Zulu
key Return
check "the renamed snippet stays selected in its new position" '[.selected.itemId,.selectedIndex] | join("|")' "snippet:first|1"
key ctrl+r ctrl+a
type_text Draft
jq '.snippets[].title += " edited"' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
edited() { call rootSearch.search '{"view":{"kind":"snippets"}}' | jq -r '.data[0].rows[0].title'; }
check_output "another edit arrived" "Yankee edited" edited
key Return
check "the conflict keeps the draft open" '[.view,.query,.toast.style] | join("|")' "snippet|Draft|failure"
check_output "the newer name survives" "Zulu edited" jq -r '.snippets[0].title' "$db/snippets.json"

echo "a template changes while filling in its argument"
key Escape
check "the renamed template is still selected" .selected.title "Zulu edited"
printf 'untouched' | set_clipboard
key Return
type_text Ada
template_for() { call rootSearch.search '{"query":"edited"}' | jq -r --arg id "snippet:$1" '.data[].rows[] | select(.id == $id) | .snippet.text'; }
replacement='Send {argument name="name"}'
jq --arg text "$replacement" '.snippets[0].text = $text' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
check_output "the same field now belongs to a different template" "$replacement" template_for first
key ctrl+Return
check "the old argument cannot be sent to the new template" '[.opened,.toast.title,.argValues.name] | join("|")' 'true|Snippet changed. Select it again.|Ada'
check_output "nothing was copied" untouched get_clipboard
key Return
check "pasting the changed template is blocked too" '[.opened,.argFocus] | join("|")' 'true|0'
check_background "nothing was pasted" ""
key Escape
check "leaving the field drops the old value" '.argValues.name // "empty"' empty
key Return
type_text Bea
jq '.snippets[1].text = "elsewhere"' "$db/snippets.json" >"$db/new" && mv "$db/new" "$db/snippets.json"
check_output "a different template changed" elsewhere template_for other
key ctrl+Return
check_output "an unrelated edit leaves the argument usable" "Send Bea" get_clipboard

close_launcher
open_view builtin:search-snippets
type_text "Zulu edited"
key ctrl+Return
check "Copy can ask for a missing answer" .argFocus 0
type_text Carl
key Return
check_output "Enter finishes the copy" "Send Carl" get_clipboard
check_output "the writer finished" true request '{"op":"scriptsIdle"}'
check_background "Copy never became Paste" ""

exit $headless_fail
