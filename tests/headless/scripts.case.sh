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
exit $headless_fail
