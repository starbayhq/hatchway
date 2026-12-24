#!/bin/bash
# Snippets: one is created, found, and pasted with its placeholders filled in.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
start_session 1280x800 1

open_launcher
type_text "create snippet"
settle
key Tab
type_text "Greeting"
key Tab
type_text 'Dear {argument name="name"}, re: {clipboard}'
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

exit $headless_fail
