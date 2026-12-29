#!/bin/bash
# Changes made while the shell is still scanning should show up on opening.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  folder="$HEADLESS_DIR/home/.config/hatchway/script-commands"
  mkdir -p "$folder"
  printf '%s\n' '#!/bin/bash' '# @raycast.schemaVersion 1' '# @raycast.title Broken' '# @raycast.mode compact' '# @raycast.argument1 null' >"$folder/broken.sh"
  cat >"$HEADLESS_DIR/fakebin/find" <<'STUB'
#!/bin/bash
if [[ $1 == -L && $2 == -files0-from && ! -e $HEADLESS_DIR/release ]]; then
  touch "$HEADLESS_DIR/scanning"
  while [[ ! -e $HEADLESS_DIR/release ]]; do sleep 0.02; done
fi
exec /usr/bin/find "$@"
STUB
  chmod +x "$folder/broken.sh" "$HEADLESS_DIR/fakebin/find"
}
start_session
check_output "the first scan has started" "" test -f "$HEADLESS_DIR/scanning"
cat >"$folder/new.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Fresh Script
# @raycast.mode compact
# @raycast.currentDirectoryPath workshop
echo "Working in ${PWD##*/}"
SCRIPT
cat >"$folder/inline.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Inline Counter
# @raycast.mode inline
# @raycast.refreshTime 1m
printf x >>"$HEADLESS_DIR/ticks"
ticks=$(cat "$HEADLESS_DIR/ticks")
if [[ $ticks == x ]]; then
  touch "$HEADLESS_DIR/refreshing"
  while [[ ! -e $HEADLESS_DIR/finish ]]; do sleep 0.02; done
fi
echo "$ticks"
touch "$HEADLESS_DIR/done-$ticks"
SCRIPT
cat >"$folder/report.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Report
# @raycast.mode fullOutput
# @raycast.argument1 { "type": "text", "placeholder": "Name" }
printf %s "$1" >>"$HEADLESS_DIR/report"
cat "$HEADLESS_DIR/report"
SCRIPT
chmod +x "$folder"/{new,inline,report}.sh
open_launcher
touch "$HEADLESS_DIR/release"
type_text "fresh script"
check "opening during a scan picks up new commands even beside a malformed one" .selected.title "Fresh Script"
key Return
check "a missing working folder reports failure" .toast.style failure
mkdir "$folder/workshop"
key Return
check "a retry runs in the repaired folder" .toast.title "Working in workshop"

key ctrl+u
type_text "inline counter"
subtitle() { window_get selectedRow | jq -r .selectedRow.subtitle; }
check_output "the inline script runs on opening" "" test -f "$HEADLESS_DIR/refreshing"
check "the inline command is selected" .selected.title "Inline Counter"
key Return
check_output "it can be run again by hand" xx subtitle
touch "$HEADLESS_DIR/finish"
check_output "the earlier refresh finishes" "" test -f "$HEADLESS_DIR/done-x"
settle
check_output "a late refresh keeps the newer result" xx subtitle
key ctrl+u
type_text "report"
check "the report is selected" .selected.title Report
key Return
type_text abc
key Return
check "the script opens its output" .view script-output
copy_report() { key Return; get_clipboard; }
check_output "a completed script's output can be copied" abc copy_report
close_launcher
open_launcher
key ctrl+r
check_output "Run Again keeps its arguments after reopening" abcabc copy_report
check_output "reopening before the inline refresh time leaves the counter alone" xx cat "$HEADLESS_DIR/ticks"

rm "$HEADLESS_DIR"/{release,scanning}
key ctrl+r
check_output "Run Again checks the headers" "" test -f "$HEADLESS_DIR/scanning"
key Escape
touch "$HEADLESS_DIR/release"
check "Escape leaves the output" .view root
key Return
type_text x
key Return
check_output "only the fresh run appends to the report" abcabcx copy_report

# A command at the same path may now need confirmation.
close_launcher
rm "$HEADLESS_DIR"/{release,scanning}
sed -i 's/@raycast.title Report/@raycast.title Updated Report\n# @raycast.needsConfirmation true/' "$folder/report.sh"
open_launcher
check_output "the report rescan is waiting" "" test -f "$HEADLESS_DIR/scanning"
key ctrl+r
touch "$HEADLESS_DIR/release"
check "Run Again rejects a changed command" .toast.title "Script changed or removed. Find it again in Search."
check_output "the replacement never received saved arguments" abcabcx cat "$HEADLESS_DIR/report"
key Escape
check "search has the replacement" .selected.title "Updated Report"
key Return
type_text xyz
key Return
check "the replacement asks before running" .alert "Updated Report"
sleep 0.3
key Return
check_output "the new run uses fresh arguments" abcabcxxyz copy_report
key ctrl+r
check "Run Again asks too" .alert "Updated Report"
rm "$folder/report.sh"
sleep 0.3
key Return
check "a command removed during confirmation stays stopped" .toast.title "Script changed or removed. Find it again in Search."
check_output "the last output is still available" abcabcxxyz copy_report

# Start with an inline command due on the first opening, then change its mode.
close_launcher
cat >>"$folder/new.sh" <<'SCRIPT'
# @raycast.argument1 { "type": "text", "placeholder": "Name" }
printf %s "$1" >>"$HEADLESS_DIR/names"
SCRIPT
restart_launcher
counter_title() { call rootSearch.search '{"query":"inline counter"}' | jq -r '.data[0].rows[0].title'; }
check_output "the hidden launcher knows the inline command" "Inline Counter" counter_title
rm "$HEADLESS_DIR"/{release,scanning}
sed -i 's/Inline Counter/Manual Counter/; s/@raycast.mode inline/@raycast.mode compact\n# @raycast.needsConfirmation true/' "$folder/inline.sh"
sed -i 's/Fresh Script/Fresh Label/' "$folder/new.sh"
open_launcher
check_output "the rescan is waiting" "" test -f "$HEADLESS_DIR/scanning"
type_text fresh
check "the previous script is still listed" .selected.title "Fresh Script"
key Tab
type_text Ada
key Return
check "Enter waits for current headers" '[.toast.title,.argValues.argument1] | join("|")' 'Still checking scripts. Try again.|Ada'
sleep 0.7 # two inline timer ticks
touch "$HEADLESS_DIR/release"
fresh_title() { call rootSearch.search '{"query":"fresh"}' | jq -r '.data[0].rows[0].title'; }
check_output "the command changed during argument entry" "Fresh Label" fresh_title
key Return
check "answers stay with the original script" '[.toast.title,.argValues.argument1] | join("|")' 'Script changed or removed. Find it again in Search.|Ada'
key Escape
check "leaving the field clears the old answer" '[.selected.title,.argValues.argument1 // "empty"] | join("|")' 'Fresh Label|empty'
key Return
type_text Bea
key Return
check_output "only a fresh answer reaches the replacement" Bea cat "$HEADLESS_DIR/names"
key ctrl+u
type_text "manual counter"
check "the new command replaces the inline one" .selected.title "Manual Counter"
key Return
check "the replacement asks for confirmation" .alert "Manual Counter"
check_output "the stale inline timer never ran the replacement" xx cat "$HEADLESS_DIR/ticks"
exit $headless_fail
