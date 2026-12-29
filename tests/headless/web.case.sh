#!/bin/bash
# Web addresses typed into the search field, quicklinks, and views opened by
# their own hotkey.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

first='.rows[] | select(.rowKind == "item") | .title'
titles="[$first] | join(\"|\")"
quicklinks() { call quicklinks.getAll | jq -r '[.data[] | .title + " " + .link] | join(", ")'; }
# The page the browser was last sent to.
opened() {
  local page
  page=$(calls omarchy-launch-browser | tail -n 1 | jq -r '.args[-1]')
  [[ $page == file://* ]] && grep -o 'url=[^"]*' "${page#file://}"
}

echo "typed addresses"
open_launcher
type_text '$19.99 * 0.5'
check "the calculator takes Enter for arithmetic" .selected.rowKind calculator
key Return
check_output "and copies the rounded price" '$10.00' get_clipboard
open_launcher
type_text "https://example.org:65536"
check "an invalid port leaves Enter to search" '.selected.title' "Search Google"
key ctrl+k
type_text settings
key Return
check "web search settings highlight the engines" .selected.itemId setting:webSearches
key Escape
check "Back leaves the search intact" .query "https://example.org:65536"
key ctrl+u
type_text "github.com/omacom"
check "an address can be opened" "[$first][0]" "Open github.com/omacom"
key Return
check_output "and Enter does" "url=https://github.com/omacom" opened
open_launcher

echo "quicklinks"
bad_tags=$(call rootSearch.submit '{"view":{"kind":"quicklink","field":"title","link":"https://example.org","tags":"work"},"text":"Docs"}' | jq .ok)
[[ $bad_tags == false ]] && pass "a malformed tag list is refused before saving" || bad "invalid tags reached the store"
type_text "create quick"
settle
key Tab
type_text "Crates"
key Tab
type_text "docs.rs/{crate}"
key Return
check "one is made from a name and a link" .toast.title "Crates created"
check_output "and kept" "Crates https://docs.rs/{crate}" quicklinks
key Escape Escape
wait_for .opened false || key Escape
wait_for .opened false
open_launcher
key ctrl+u
type_text "crates"
check "it is found by name" .selected.title Crates
key Tab
type_text "serde json"
key Return
check_output "and asks for what it needs" "url=https://docs.rs/serde%20json" opened
open_launcher
key ctrl+u
type_text "tokio"
check "it takes any typed text too" "$titles" "Search Google|Search DuckDuckGo|Crates|Search Files"

echo "a quicklink changes while its row is held"
replace_link() {
  local file=$HEADLESS_DIR/home/.local/share/hatchway/db/quicklinks.json
  jq --arg link "$1" '.quicklinks[0].link = $link' "$file" >"$file.new" && mv "$file.new" "$file"
  check_output "the command picked up $1" "$1" current_link
}
current_link() { call rootSearch.search '{"query":"crates"}' | jq -r '.data[].rows[] | select(.id | startswith("quicklink:")) | .url'; }
forget_calls
key Down Down ctrl+k
check "the panel holds the old fallback" .panel.actions[0] Crates
replace_link 'https://other.example.test/{crate}'
key Return
check "the old search cannot use the new destination" .toast.style failure
key ctrl+u
type_text crates
key Tab
type_text "held value"
replace_link 'https://docs.rs/{crate}'
key Return
check "a changed command keeps the argument private" '[.opened,.toast.style,.argValues.crate] | join("|")' 'true|failure|held value'
key Escape
check "leaving the argument refreshes the link without reusing its value" '.argValues.crate // "empty"' empty
key ctrl+alt+c
type_text "a draft"
key ctrl+comma
replace_link 'https://changed.example.test/{crate}'
key Escape
check "Back never restores answers to a different destination" '[.selected.title,.argFocus,.argValues.crate]|join("|")' 'Crates|-1|'
replace_link 'https://docs.rs/{crate}'
check_output "neither replacement opened a browser" "" calls omarchy-launch-browser

key ctrl+e
check "Ctrl+E opens the address for editing" '[.view,.query] | join("|")' 'quicklink|https://docs.rs/{crate}'
key ctrl+a
type_text 'https://draft.example.test/{crate}'
replace_link 'https://newer.example.test/{crate}'
key Return
check "a concurrent edit keeps the draft open" '[.view,.query,.toast.style] | join("|")' 'quicklink|https://draft.example.test/{crate}|failure'
check_output "the newer address survives" 'https://newer.example.test/{crate}' current_link
key Escape
replace_link 'https://docs.rs/{crate}'

key ctrl+u
type_text "google"
settle
key alt+shift+d ctrl+u
type_text "tokio"
check "but not a search you turned off" "$titles" "Search DuckDuckGo|Crates|Search Files"
key ctrl+u
type_text "crates"
settle
key ctrl+r
check "renaming asks for the name" '[.view, .query] | join(" ")' "quicklink Crates"
key Down ctrl+1 ctrl+d
sleep 0.2
check "where the keys of a list do nothing" '[.view, .query] | join(" ")' "quicklink Crates"
key ctrl+a
type_text "Rust Docs"
key Return
check "and says so" '[.view, .toast.title] | join(" ")' "root Quicklink saved"
key ctrl+u
type_text "rust d"
check "the new name works" .selected.title "Rust Docs"
key ctrl+k
type_text "edit link"
key Return ctrl+a
type_text "javascript:alert(1)"
key Return
check "a link that can't be opened is refused" .toast.style failure
key Escape
check "Esc leaves without clearing the text first" '[.view, .query] | join(" ")' "root rust d"
settle
key ctrl+k
type_text "alias"
key Return
type_text "rd"
key Return
check "it takes an alias" .toast.title "Alias saved"
settle
tags() { call quicklinks.getAll | jq -c '[.data[] | .tags // []]'; }
key ctrl+shift+t
check "tag editing starts empty" '[.view,.query] | join("|")' 'quicklink|'
type_text "Work, #work, Docs"
key Return
check_output "a tag keeps its first spelling" '[["Work","Docs"]]' tags
key ctrl+d
check "Ctrl+D deletes" .toast.title "Rust Docs deleted"
aliases() { jq -r '[.commands[].alias // empty] | join(",")' "$HEADLESS_DIR/home/.local/share/hatchway/db/settings.json"; }
check_output "with its alias" "" aliases
key ctrl+t Return
check "and the toast brings it back" .toast.title "Rust Docs restored"
check_output "alias and all" rd aliases
check_output "as it was" "Rust Docs https://docs.rs/{crate}" quicklinks
close_launcher
restart_launcher
check_output "it survives a restart" "Rust Docs https://docs.rs/{crate}" quicklinks
forget_calls
open_launcher
type_text "#work rust"
check "a tag and name still find the restored link" .selected.title "Rust Docs"
key ctrl+k
type_text "duplicate"
key Return
check "duplicating asks only for a name" '[.view,.query] | join("|")' 'quicklink|'
type_text "Rust Copy"
key Return
check_output "both quicklinks keep the placeholder" "Rust Docs https://docs.rs/{crate}, Rust Copy https://docs.rs/{crate}" quicklinks
check_output "the duplicate starts with the same tags" '[["Work","Docs"],["Work","Docs"]]' tags
check_output "duplication leaves the browser closed" "" calls omarchy-launch-browser

echo "editing tags on a duplicate"
key ctrl+u
type_text "rust copy"
check "the copy is selected" .selected.title "Rust Copy"
key ctrl+k
type_text tags
key Return
check "the list is ready to edit" .query "Work, Docs"
key ctrl+a
type_text Draft
links=$HEADLESS_DIR/home/.local/share/hatchway/db/quicklinks.json
jq '.quicklinks[-1].tags = ["Latest"]' "$links" >"$links.new" && mv "$links.new" "$links"
check_output "the other edit came in" '[["Work","Docs"],["Latest"]]' tags
key Return
check "a conflict keeps the draft" '[.view,.query,.toast.style] | join("|")' 'quicklink|Draft|failure'
key Escape ctrl+shift+t
check "a fresh edit has the new tags" .query Latest
key ctrl+u Return
check_output "clearing the copy's tags leaves the original alone" '[["Work","Docs"],[]]' tags

echo "a quicklink disappears during argument entry"
key Tab
type_text serde
jq '.quicklinks |= map(select(.title != "Rust Copy"))' "$links" >"$links.new" && mv "$links.new" "$links"
has_copy() { call rootSearch.search '{"query":"rust copy"}' | jq -r 'any(.data[].rows[]; .title == "Rust Copy")'; }
check_output "the copy is gone from search" false has_copy
key Return
check "Enter explains how to leave the missing command" '[.argValues.crate,.toast.title] | join("|")' 'serde|Command unavailable. Press Esc to leave the field.'
key Escape
check "the answer stays out of search" '[.query,.argFocus,.argValues.crate] | join("|")' 'rust copy|-1|'
check_output "the missing link opened nothing" "" calls omarchy-launch-browser

key ctrl+u
type_text "create quick"
settle
key Tab
type_text "Local Docs"
key Tab
type_text "localhost:3030?find={constructor}"
key Return
check "a port can be followed by a query" .toast.title "Local Docs created"
close_launcher
open_launcher
type_text "local docs"
check "the local quicklink is selected" .selected.title "Local Docs"
key Return
check "the field starts empty and gets focus" .argFocus 0
type_text "steel frame"
key Return
check_output "the browser gets the filled link" "url=http://localhost:3030?find=steel%20frame" opened
close_launcher

echo "editing a local address"
forget_calls
open_launcher
type_text "local docs"
key ctrl+e ctrl+a
type_text "localhost:bad"
key Return
check "a malformed port isn't saved as an app link" '[.view,.query,.toast.style] | join("|")' 'quicklink|localhost:bad|failure'
key ctrl+a
type_text "[::1]:{port}/help pages/{topic}"
key Return ctrl+alt+c
check "an immediate Copy uses the new fields" '[.view,.argFocus,(.argumentInputs | length)] | join("|")' 'root|0|2'
type_text "65536"
key Tab
type_text "menu actions"
key Return
check "a bad port keeps both answers editable" '[.argValues.port,.argValues.topic,.toast.style] | join("|")' '65536|menu actions|failure'
key ctrl+shift+n ctrl+k
check "changing to a private window survives a rejected port" .panel.actions[0] "Open in Private Window"
key Escape ctrl+alt+c ctrl+k
check "switching back to Copy also survives validation" .panel.actions[0] "Copy Search Link"
key Escape
key shift+Tab ctrl+a
type_text "8080"
key Return
check_output "the corrected link encodes both kinds of spaces" "http://[::1]:8080/help%20pages/menu%20actions" get_clipboard
check_output "the draft never reached another app" "" calls xdg-open
check_output "no search opened" "" calls omarchy-launch-browser
close_launcher

echo "saving an address without opening it"
save_link() { key ctrl+k; type_text "save as quicklink"; key Return; }
last_link() { call quicklinks.getAll | jq -r '.data[-1] | .title + " " + .link'; }
forget_calls
open_launcher
type_text "example.org/guide?x=1&y=2#intro"
key ctrl+shift+s
check "only a name is needed" '[.view,.query] | join("|")' 'quicklink|'
key Return
check "an empty name is refused" .toast.title "Type a name first"
type_text "Guide"
key Return
check "saving returns to search" .view root
check_output "a bare address keeps its query and fragment" "Guide https://example.org/guide?x=1&y=2#intro" last_link
close_launcher
printf %s https://example.org/reference | set_clipboard
open_view builtin:clipboard-history
type_text "reference"
check "the link is selected" .selected.title https://example.org/reference
key ctrl+shift+s
key Escape
check "cancelling returns to the copy" .view clipboard
save_link
check "a copied link also asks for a name" .view quicklink
printf %s "a newer copy" | set_clipboard
type_text "Reference"
key Return
check_output "a later copy cannot replace the chosen link" "Reference https://example.org/reference" last_link
check_output "saving leaves the clipboard alone" "a newer copy" get_clipboard
check_output "neither save opened a browser" "" calls omarchy-launch-browser
close_launcher

dirs=("$HEADLESS_DIR"/home/{.config,.cache,.local/share}/hatchway "$HEADLESS_DIR/run/hatchway")
[[ ! -d $HEADLESS_DIR/home/.local/state/hatchway ]] || dirs+=("$HEADLESS_DIR/home/.local/state/hatchway")
readable=$(find "${dirs[@]}" -perm /077 ! -type l) || bad "could not check file permissions"
[[ $readable ]] && bad "others can read $readable" || pass "and nobody else can read any of Hatchway's files"

echo "a view opened by its own hotkey"
open_view builtin:emoji-picker
check "opens" '[.view, .opened] | map(tostring) | join(" ")' "emoji true"
key Escape
check "and Esc closes it" .opened false
open_launcher
check "root search comes next" .view root
type_text "emoji"
settle
key Return
check "the same view opened from root search" .view emoji
key Escape
check "goes back there" '[.view, .opened] | map(tostring) | join(" ")' "root true"

exit $headless_fail
