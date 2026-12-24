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
type_text "github.com/omacom"
check "an address can be opened" "[$first][0]" "Open github.com/omacom"
key Return
check_output "and Enter does" "url=https://github.com/omacom" opened
open_launcher

echo "quicklinks"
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
key ctrl+u
type_text "google"
settle
key alt+shift+d ctrl+u
type_text "tokio"
check "but not a search you turned off" "$titles" "Search DuckDuckGo|Crates|Search Files"
key ctrl+u
type_text "crates"
settle
key ctrl+k
type_text "rename"
key Return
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
readable=$(find "$HEADLESS_DIR"/home/{.config,.cache,.local/share,.local/state}/hatchway "$HEADLESS_DIR/run/hatchway" -perm /077 ! -type l)
[[ $readable ]] && bad "others can read $readable" || pass "and nobody else can read any of Hatchway's files"

echo "a view opened by its own hotkey"
run_command builtin:emoji-picker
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
