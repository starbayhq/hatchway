#!/bin/bash
# Sending a draft is always a deliberate choice, even with all searches off.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1
config=$HEADLESS_DIR/home/.config/hatchway/config.json
titles='[.rows[] | select(.rowKind == "item") | .title] | join("|")'
draft='  - [ ] Café & "tea" <today> https://example.com/a?b=1&c=2  '
offers() { call rootSearch.search "$1" | jq '[.data[].rows[] | select(.title == "Add to Logbook")] | length'; }
page_path() { calls omarchy-launch-browser | tail -1 | jq -r '.args[-1] | sub("^file://"; "")'; }
page_mode() { local page; page=$(page_path); [[ $page == "$HEADLESS_DIR"/* ]] && stat -c %a "$page"; }
change() { jq "$1" "$config" >"$config.next" && mv "$config.next" "$config"; }

check_output "off by default" 0 offers '{"query":"a draft"}'
mkdir -p "$XDG_CONFIG_HOME/flight-kit"
echo 'https://quick.example.test' >"$XDG_CONFIG_HOME/flight-kit/logbook.url"
cat >"$HEADLESS_DIR/fakebin/curl" <<'SH'
#!/bin/bash
[[ $* != *example.test* ]] || exit 1
cat >"$HEADLESS_DIR/probe"
cat "$HEADLESS_DIR/manifest"
SH
chmod +x "$HEADLESS_DIR/fakebin/curl"
open_launcher
key ctrl+comma
type_text logbook
check "the address is in Settings" .selected.title "Logbook Address"
key Return
check "Flight Kit's address is suggested" .query https://quick.example.test
key Escape
check "declining the suggestion leaves sharing off" .selected.typeLabel Off
rm "$XDG_CONFIG_HOME/flight-kit/logbook.url"
key Return
check "no suggestion is kept" '[.view,.query] | join("|")' 'setting-text|'
type_text "http://notes.example.test"
key Return
check "an insecure remote address is rejected" .toast.style failure
key ctrl+u
type_text "https://notes.example.test/log"
key Return
check "a secure server enables drafts" '[.view, .selected.typeLabel] | join(" ")' "settings On"
[[ ! -e $HEADLESS_DIR/probe ]] || bad "a connection was checked without asking"
echo '{}' >"$HEADLESS_DIR/manifest"
key ctrl+k Down Return
check "another site does not pass the check" .toast.title "Could not verify Logbook at this address"
echo '{"short_name":"Logbook","share_target":{"action":"/share","method":"POST"}}' >"$HEADLESS_DIR/manifest"
key ctrl+k Down Return
check "a Logbook share target passes" .toast.title "Logbook is reachable"
check_output "the probe requests only the manifest" 'url = "https://notes.example.test/manifest.webmanifest"' cat "$HEADLESS_DIR/probe"
key shift+Escape
check "return to All" .view root
check_output "nothing to share on opening" 0 offers '{"query":" "}'
check_output "Applications stays apps only" 0 offers '{"query":"a draft","filter":"applications"}'
check_output "Commands stays commands only" 0 offers '{"query":"a draft","filter":"commands"}'

type_text "2+2"
check "the calculator keeps Enter" .selected.rowKind calculator
key ctrl+u
type_text "$draft"
check "searches stay in their usual order" "$titles" "Search Google|Search DuckDuckGo|Search Files|Add to Logbook"
check "Enter is still search" .selected.title "Search Google"
key Down Down Down
check "Down selects Add to Logbook" .selected.title "Add to Logbook"
check_output "typing and selection opened nothing" "" calls omarchy-launch-browser
key Return
check "Enter closes the launcher" .opened false
check_output "the browser gets an owner-only file" 600 page_mode
page=$(page_path)
grep -Fq 'action="https://notes.example.test/share"' "$page" &&
  grep -Fq 'name="mode" value="draft"' "$page" &&
  grep -Fq 'value="  - [ ] Café &amp; &quot;tea&quot; &lt;today&gt; https://example.com/a?b=1&amp;c=2  "' "$page" &&
  pass "the form keeps the entire draft" || bad "wrong form"
if grep -Fq "Café" "$HEADLESS_DIR/calls.log"; then bad "draft on a command line"; else pass "no draft on a command line"; fi
history() { call rootSearch.getSearchHistory | jq -c .data; }
check_output "no draft in search history" '[]' history

forget_calls
open_launcher
key ctrl+u
type_text zzznewdraft
key Down Down Down ctrl+k
check "a lost handoff can be retried" '.panel.actions | contains(["Reopen Last Draft"])' true
# Hold the browser after it receives the file, as a slow start might do.
touch "$HEADLESS_DIR/hold"
sed -i '/^exit 0/i while [[ -f $HEADLESS_DIR/hold ]]; do sleep 0.02; done' "$HEADLESS_DIR/fakebin/omarchy-launch-browser"
key Down Return
check_output "retry opens a fresh file" 600 page_mode
cmp -s "$page" "$(page_path)" && pass "retry keeps the original text" || bad "wrong retry text"

open_launcher
type_text zzzsecond
key Down Down Down Return
check "a busy browser leaves the draft in place" '[.opened, .query, .toast.title] | join(" ")' "true zzzsecond The browser is still opening. Try again in a moment."
rm "$HEADLESS_DIR/hold"
close_launcher

open_launcher
key ctrl+u
type_text zzznewdraft
key Down Down Down ctrl+k
check "hold the old destination in the panel" .actionPanelOpen true
change '.logbookUrl = "https://other.example.test"'
destination() { call rootSearch.search '{"query":"a draft"}' | jq -r '.data[].rows[] | select(.title == "Add to Logbook") | .subtitle'; }
check_output "the address changed while the panel was open" https://other.example.test destination
forget_calls
key Return
check "a stale action cannot send to the new address" .toast.title "Check the Logbook address in Settings"
check_output "nothing was sent" "" calls omarchy-launch-browser
key ctrl+u
type_text zzzanotherdraft
key Down Down Down ctrl+k
check "retrying cannot carry a draft across servers" '.panel.actions | join("|")' "Add to Logbook"
close_launcher

printf %s "$draft" | set_clipboard
open_view builtin:clipboard-history
check "the copied text appears" '.selected.title | contains("Café")' true
key ctrl+k
type_text logbook
check "the clipboard offers a draft" '.panel.actions[0]' "Add to Logbook"
key Return
check_output "the clipboard uses the private handoff" 600 page_mode
sed 's/notes.example.test/other.example.test/' "$page" | cmp -s - "$(page_path)" || bad "the clipboard draft changed"
check_output "the clipboard is unchanged" "$draft" get_clipboard
forget_calls

change '.webSearches = []'
echo '{"commands":{"builtin:search-files":{"enabled":false}}}' >"$HEADLESS_DIR/home/.local/share/hatchway/db/settings.json"
restart_launcher
open_launcher
type_text zzznewdraft
check "all other fallbacks can be off" "$titles" "Add to Logbook"
check "a lone Add to Logbook is never preselected" .selected null
key Return
check "Enter does not send the draft" .opened true
key Down
check "Down still selects it" .selected.title "Add to Logbook"
type_text x
check "editing the text requires a new choice" .selected null

# Simulate a full disk after the first few bytes of the page.
cat >"$HEADLESS_DIR/fakebin/cat" <<'SH'
#!/bin/bash
page=$(readlink "/proc/$$/fd/1")
if [[ $page == */open-*.html ]]; then
  head -c 10
  echo "$page" >"$HEADLESS_DIR/partial"
  exit 1
fi
exec /usr/bin/cat "$@"
SH
chmod +x "$HEADLESS_DIR/fakebin/cat"
key Down Return
removed() { [[ -s $HEADLESS_DIR/partial && ! -f $(<"$HEADLESS_DIR/partial") ]]; }
check_output "a failed write leaves no partial page" "" removed
check_output "a partial draft never opens" "" calls omarchy-launch-browser
open_launcher
key ctrl+comma
type_text logbook
key ctrl+shift+r
check "reset disables sharing" .selected.typeLabel Off
check_output "the option disappears immediately" 0 offers '{"query":"a draft"}'
exit $headless_fail
