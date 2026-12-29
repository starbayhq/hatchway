#!/bin/bash
# A stub gets the real browser handoff. No browser runs in this session.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  db=$HEADLESS_DIR/home/.local/share/hatchway/db
  mkdir -p "$db"
  cat >"$db/quicklinks.json" <<'JSON'
{"quicklinks":[
  {"id":"docs","title":"Project Docs","link":"https://docs.example.org/{project}?topic={topic}&p={project}"},
  {"id":"issue","title":"Issue Lookup","link":"https://tracker.example.org/{issue}"},
  {"id":"folder","title":"Project Folder","link":"~/Projects"}
]}
JSON
}
start_session 1280x800 1

history() { call rootSearch.getSearchHistory | jq -c .data; }
subtitle() { window_get selectedRow | jq -r '.selectedRow.subtitle'; }
page() { calls omarchy-launch-browser | tail -1 | jq -r '.args[-1] | sub("^file://"; "")'; }
destination() { grep -o 'url=[^"]*' "$(page)" 2>/dev/null; }

echo "web actions"
forget_calls
rejected=$(call rootSearch.performAction '{"id":"fallback:google","query":"unsubmitted text","action":"unknown"}' | jq .ok)
[[ $rejected == false ]] && pass "an unknown action is refused" || bad "an unknown action ran"
check_output "nothing went into search history" '[]' history
check_output "no browser started" "" calls omarchy-launch-browser

echo "copying a completed link"
open_launcher
type_text "project docs"
check "the quicklink is selected" .selected.itemId quicklink:docs
check_output "the row shows just the destination host" docs.example.org subtitle
key ctrl+shift+c
check_output "the original shortcut still copies the template" 'https://docs.example.org/{project}?topic={topic}&p={project}' get_clipboard
open_launcher
type_text "project docs"
key ctrl+alt+c
check "copy asks for the first missing value" .argFocus 0
type_text "a/b"
key Return
check "the next field keeps the same action" .argFocus 1
type_text "cats & dogs"
key ctrl+k
check "the panel says what Enter will do" .panel.actions[0] "Copy Search Link"
key Escape Return
check_output "copy fills repeated fields and encodes each answer" 'https://docs.example.org/a%2Fb?topic=cats%20%26%20dogs&p=a%2Fb' get_clipboard
open_launcher
type_text "search google"
check "the named search is selected" .selected.itemId builtin:google-search
key ctrl+Return
check "the second action needs a query" .argFocus 0
type_text "a+b #1"
key ctrl+Return
check_output "repeating Ctrl+Enter still copies the link" 'https://www.google.com/search?q=a%2Bb%20%231' get_clipboard
open_launcher
type_text "zzmissing 42"
check "a fallback uses the current query" .selected.itemId fallback:google
key Down Down
check "the saved search takes the query" .selected.itemId fallback:quicklink:issue
check_output "the fallback shows where the query will go" tracker.example.org subtitle
key ctrl+k
type_text "copy search"
key Return
check_output "the action panel copies the fallback URL" 'https://tracker.example.org/zzmissing%2042' get_clipboard
check_output "copying doesn't add searches" '[]' history
check_output "copying never opens a browser" "" calls omarchy-launch-browser
close_launcher

echo "private searches"
open_launcher
type_text "project folder"
key ctrl+k
check "a folder has no private browser action" '(.panel.actions | contains(["Open in Private Window"]))' false
key Escape ctrl+u
type_text "issue lookup"
key ctrl+shift+n
check "the private action asks for an issue" .argFocus 0
type_text "secret topic"
key Escape
check "cancelling drops the answer before ordinary search" '[.argFocus,.argValues.issue] | join("|")' '-1|'
key ctrl+k
type_text private
key Return
check "the action panel can also start a private search" .argFocus 0
type_text "local & private"
key ctrl+k
check "Enter still means private" .panel.actions[0] "Open in Private Window"
key Escape Return
check_output "the private page goes to the filled link" "url=https://tracker.example.org/local%20%26%20private" destination
flags() { calls omarchy-launch-browser | jq -sr 'map(.args[:-1] | join(" ")) | join("|")'; }
check_output "Omarchy gets its private flag" --private flags
check_output "private searches leave no history" '[]' history
check_output "only the owner can read the handoff" 600 stat -c %a "$(page)"
grep -Eq 'tracker.example|local%20' "$HEADLESS_DIR/calls.log" && bad "the private link was on a command line" || pass "the private link stayed off command lines"

echo "a slow browser receives ordinary and private requests in order"
forget_calls
sed -i '/^exit 0/i while [[ -e $HEADLESS_DIR/hold ]]; do sleep 0.02; done; [[ ! -e $HEADLESS_DIR/fail ]] || exit 1' "$HEADLESS_DIR/fakebin/omarchy-launch-browser"
touch "$HEADLESS_DIR/hold"
open_launcher
type_text "example.org/guide"
key Return
check_output "ordinary opening works" "url=https://example.org/guide" destination
open_launcher
type_text "zzhidden search"
key ctrl+shift+n
check "the private fallback was accepted" .opened false
open_launcher
type_text "example.org/end"
key Return
check "the ordinary address was accepted" .opened false
check_output "only the first handoff has started" 1 call_count omarchy-launch-browser
rm "$HEADLESS_DIR/hold"
check_output "only the middle request is private" '|--private|' flags
second=$(calls omarchy-launch-browser | sed -n 2p | jq -r '.args[-1] | sub("^file://"; "")')
grep -Fq 'url=https://www.google.com/search?q=zzhidden%20search"' "$second" && pass "the right search went to the private window" || bad "wrong private search"
check_output "the third page is the ordinary address" "url=https://example.org/end" destination
check_output "only ordinary searches are recalled" '["example.org/end","example.org/guide"]' history
if grep -Eq 'zzhidden|example.org' "$HEADLESS_DIR/calls.log"; then bad "a URL or query reached a command line"; else pass "no URL or query on the command line"; fi

echo "a browser launch fails after reopening"
forget_calls
touch "$HEADLESS_DIR/hold" "$HEADLESS_DIR/fail"
open_launcher
type_text "example.org/failure"
key ctrl+shift+n
check_output "the address is with the browser" 'url=https://example.org/failure' destination
failed=$(page)
open_launcher
type_text "issue lookup"
key ctrl+d ctrl+t
check "deleting a quicklink offers Undo" .toastPanelOpen true
rm "$HEADLESS_DIR/hold"
check "the late failure is reported separately" .hud "Could not open the browser"
[[ ! -e $failed ]] && pass "a failed handoff leaves no page" || bad "the failed page is still on disk"
check "Undo is still open" .toastPanelOpen true
key Return
check "the quicklink can still be restored" .toast.title "Issue Lookup restored"
ids() { call quicklinks.getAll | jq -r '[.data[].id] | join(",")'; }
check_output "Undo restores the order of the searches" "docs,issue,folder" ids
rm "$HEADLESS_DIR/fail"

echo "a quicklink ID is reused before Undo"
check "the restored command is selected" .selected.itemId quicklink:issue
key ctrl+d
check_output "the command was removed" "docs,folder" ids
jq '.quicklinks += [{id:"issue",title:"Replacement",link:"https://example.org/latest"}]' "$db/quicklinks.json" >"$db/next" && mv "$db/next" "$db/quicklinks.json"
check_output "a newer quicklink arrived" "docs,folder,issue" ids
key ctrl+t Return
check "Undo explains the conflict" .toast.style failure
check_output "the newer quicklink survives" Replacement jq -r '.quicklinks[-1].title' "$db/quicklinks.json"
close_launcher

echo "addresses in Clipboard History"
forget_calls
printf %s "localhost:3030/guide" | set_clipboard
open_view builtin:clipboard-history
key ctrl+p
type_text "links"
key Return
type_text "3030"
check "Links includes a copied address without its scheme" .selected.title "localhost:3030/guide"
key ctrl+o
check_output "Ctrl+O supplies the scheme" "url=http://localhost:3030/guide" destination
close_launcher
open_view builtin:clipboard-history
type_text "3030"
key ctrl+shift+n
check_output "the same copy can open privately" '|--private' flags
check_output "a private opening uses the same address" "url=http://localhost:3030/guide" destination
close_launcher

echo "the most used quicklinks that accept this search"
cat >"$db/next" <<'JSON'
{"quicklinks":[
  {"id":"local","title":"Server","link":"http://localhost:{port}/"},
  {"id":"school","title":"School","link":"https://study.example.org/{text}"},
  {"id":"bugs","title":"Bugs","link":"https://issues.example.org/{issue}"},
  {"id":"news","title":"News","link":"https://news.example.org/?q={word}"}
]}
JSON
mv "$db/next" "$db/quicklinks.json"
suggested() {
  call rootSearch.search "{\"query\":\"$1\"}" | jq -r '[.data[].rows[] | select(.id | startswith("fallback:quicklink:")) | .title] | join(",")'
}
check_output "a port can go to a local server" "Server,School,Bugs" suggested 8080
check_output "words get three usable searches" "School,Bugs,News" suggested "tea time"
check_output "a number too large for a port does too" "School,Bugs,News" suggested 65536
visit_news() { call rootSearch.performAction "{\"action\":\"$1\",\"id\":\"fallback:quicklink:news\",\"query\":\"tea time\"}" | jq .ok; }
check_output "a private search works" true visit_news open-private
check_output "without changing suggestions" "Server,School,Bugs" suggested 8080
check_output "an ordinary visit works" true visit_news open
check_output "suggestions update at once" "News,Server,School" suggested 8080
exit "$headless_fail"
