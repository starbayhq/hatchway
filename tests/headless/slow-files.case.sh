#!/bin/bash
# Keys, clicks and answers that cross while a file search is still running. Each
# does what it would have done had the user waited, or nothing.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

# fd and rg wait while $HEADLESS_DIR/hold-<name> exists, fd also after its work.
before_launch() {
  local name home=$HEADLESS_DIR/home
  mkdir -p "$home/Documents"
  touch "$home/Documents/"{readme.md,report.txt,taxes.pdf}
  touch -d "2 days ago" "$home/Documents/report-old.txt"
  for name in fd rg; do
    printf '#!/bin/bash\nwhile [[ -e $HEADLESS_DIR/hold-%s ]]; do sleep 0.01; done\nexec /usr/bin/%s "$@"\n' "$name" "$name" >"$HEADLESS_DIR/fakebin/$name"
    chmod +x "$HEADLESS_DIR/fakebin/$name"
  done
  sed -i 's|^exec \(.*\)|\1\nwhile [[ -e $HEADLESS_DIR/hold-end ]]; do sleep 0.01; done|' "$HEADLESS_DIR/fakebin/fd"
  cat >"$HEADLESS_DIR/fakebin/rm" <<'SH'
#!/bin/bash
if [[ ${!#} == "$XDG_RUNTIME_DIR/hatchway/files.list" && -e $HEADLESS_DIR/hold-cleanup ]]; then
  touch "$HEADLESS_DIR/cleaning"
  while [[ -e $HEADLESS_DIR/hold-cleanup ]]; do sleep 0.01; done
fi
exec /usr/bin/rm "$@"
SH
  chmod +x "$HEADLESS_DIR/fakebin/rm"
  # Exercise the real deadlines without spending the whole scan budget.
  cat >"$HEADLESS_DIR/fakebin/timeout" <<'SH'
#!/bin/bash
if [[ $1 == -k && $4 == bash && -e $HEADLESS_DIR/short-deadline ]]; then
  set -- "$1" "$2" 0.8 "${@:4}"
fi
exec /usr/bin/timeout "$@"
SH
  chmod +x "$HEADLESS_DIR/fakebin/timeout"
}
start_session 1280x800 1
hold() { touch "$HEADLESS_DIR/hold-$1"; }
release() { rm -f "$HEADLESS_DIR/hold-$1"; }
names='[.rows[] | select(.rowKind == "item") | .title] | join("|")'
opened() { jq -r 'select(.command == "xdg-open") | .args[0] | split("/")[-1]' "$HEADLESS_DIR/calls.log" | xargs; }
# The view with "report" searched for, and the next search held back.
fresh() {
  release rg
  open_view builtin:search-files
  key ctrl+a
  type_text "report"
  check "searched" "$names" "report.txt|report-old.txt"
  settle
  forget_calls
  hold rg
}
nothing() { sleep 0.2; check "$1" .opened true; check_output "and opens nothing" "" opened; }

echo "entering Search Files"
hold rg
open_launcher
type_text "readme"
settle
key $(state '[.rows[] | select(.rowKind == "item") | .itemId] | index("files:search") | [range(.) | "Down"] | join(" ")')
check "the fallback is selected" .selected.itemId files:search
key Return
check "no command stays clickable while waiting for files" '.view == "files" and .searchPending and (.rows | length == 0) and .selected == null' true
key ctrl+shift+Return Left
release rg
check_output "the queued Enter keeps its modifiers" "xdg-terminal-exec" bash -c 'jq -r "select(.command == \"uwsm-app\") | .args[1]" "$HEADLESS_DIR/calls.log"'

echo "Enter before the answer"
fresh
key ctrl+a
type_text "readme"
key Return
sleep 0.1
check "waits for it" '[.opened, .searchPending] | join(",")' true,true
release rg
check_output "and opens the new result" readme.md opened
check "once" .opened false
fresh
key ctrl+a
type_text "taxes"
key Return Return
release rg
check_output "a second Enter opens nothing more" taxes.pdf opened
sleep 0.2
check_output "really" taxes.pdf opened

echo "a new file while the list is old"
touch "$HEADLESS_DIR/home/Documents/plan-old.txt"
open_view builtin:search-files
key ctrl+a
type_text "plan"
check "the old one is found" "$names" plan-old.txt
key Escape Escape
wait_for .opened false
touch "$HEADLESS_DIR/home/Documents/plan.txt"
hold fd
forget_calls
open_view builtin:search-files
type_text "plan"
key Return
sleep 0.2
check_output "Enter waits for the new list" "" opened
release fd
check_output "and opens the better match" plan.txt opened
key Escape Escape
wait_for .opened false
touch "$HEADLESS_DIR/home/Documents/notes-old.txt"
hold end
open_view builtin:search-files
sleep 0.2
key Escape Escape
wait_for .opened false
touch "$HEADLESS_DIR/home/Documents/notes.txt"
forget_calls
open_view builtin:search-files
key ctrl+a
type_text "notes"
key Return
release end
check_output "also when the old list was still being made" notes.txt opened
hold fd
hold rg
forget_calls
open_view builtin:search-files
key ctrl+a
type_text "report"
key Down Return
release fd
sleep 0.2
release rg
check_output "keys wait in order, also when the list of files changes meanwhile" report-old.txt opened

echo "taking Enter back"
# Read the field's position after fresh opens the full-size layer.
click_field() { click $(center .queryInput); }
for change in "typing: type_text s" "Esc: key Escape" "a click: click_field"; do
  fresh
  key ctrl+a
  type_text "taxe"
  key Return
  ${change#*: }
  release rg
  nothing "${change%%: *} keeps the launcher open"
done

fresh
key ctrl+a
type_text "taxe"
key Return
input "$(move $(center .queryInput))" press
release rg
nothing "holding a mouse button keeps the launcher open"
input release

fresh
key ctrl+a
type_text "taxes"
key Return
open_view builtin:emoji-picker
release rg
nothing "a direct hotkey cancels the waiting Enter"
check "a late file search can't replace the picker" '[.view,.depth,.query,.selected.rowKind] | join("|")' 'emoji|2||cells'

echo "a late answer"
fresh
key ctrl+a
type_text "taxes"
sleep 0.1
key ctrl+a
type_text "readme"
release rg
check "never replaces a newer one" '[.searchPending, .query] | join(",")' false,readme
check "which stays" "$names" readme.md

echo "clicks"
fresh
button=$(items primaryButton | jq -r '[.[] | select(.visible)][0] | "\(.x + .width / 2 | round) \(.y + .height / 2 | round)"')
row=$(center '.rows[] | select(.title == "report.txt") | .rect')
key ctrl+a
type_text "taxes"
click $button
check_output "the button opens the file it was about" report.txt opened
for at in "$button" "$row"; do
  fresh
  key ctrl+a
  type_text "taxes"
  input "$(move $at)" press
  release rg
  check "what is under the pointer changes" "$names" taxes.pdf
  input release
  nothing "letting go keeps the launcher open"
done

echo "reopening during cleanup"
hold cleanup
close_launcher
check_output "removing the list has started" "" test -e "$HEADLESS_DIR/cleaning"
touch "$HEADLESS_DIR/home/Documents/newest.txt"
open_view builtin:search-files
type_text "newest"
release cleanup
check "the new list survives the old one's removal" "$names" newest.txt

echo "a stuck scan and a stuck search"
empty_title() { window_get emptyInfo | jq -r .emptyInfo.title; }
touch "$HEADLESS_DIR/short-deadline"
for tool in fd rg; do
  close_launcher
  forget_calls
  hold "$tool"
  open_view builtin:search-files
  type_text "report"
  key Return
  check "Enter waits for $tool" .searchPending true
  check_output "the $tool timeout is visible" "File Search Timed Out" empty_title
  check "a stalled $tool leaves the query intact" '[.searchPending, .query, (.rows | length)] | join("|")' 'false|report|0'
  check_output "no partial list remains" "" test ! -e "$HEADLESS_DIR/run/hatchway/files.list.new"
  release "$tool"
  check_output "no delayed launch" "" opened
  if [[ $tool == fd ]]; then
    key ctrl+u
    type_text "~/Documents/readme"
    check "a path still works without the list" .selected.title readme.md
    type_text "x"
    check_output "path results have their own status" "No Matching Files" empty_title
  fi
  open_view builtin:search-files
  type_text "report"
  check "a fresh search works again" .selected.title report.txt
done

exit $headless_fail
