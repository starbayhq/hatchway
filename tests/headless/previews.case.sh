#!/bin/bash
# File previews follow the selection, including a slow or replaced file.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

before_launch() {
  docs=$HEADLESS_DIR/home/Documents
  mkdir -p "$docs/Records" "$docs/empty" "$docs/large"
  touch "$docs/large/"entry{01..61}
  touch "$docs/Records"/{.notes,visible.txt}
  printf 'ordinary text\n' >"$docs/summary.txt"
  printf '%%PDF-1.4\n' >"$docs/manual.pdf"
  cp "$HEADLESS_DIR/icons/firefox.svg" "$docs/figure #1.svg"
  printf 'Sample lines for the journal %s\n' {1..500} >"$docs/journal.txt"

  cat >"$HEADLESS_DIR/fakebin/file" <<'SH'
#!/bin/bash
if [[ -e $HEADLESS_DIR/hold-type ]]; then
  touch "$HEADLESS_DIR/detecting"
  while [[ -e $HEADLESS_DIR/hold-type ]]; do sleep 0.02; done
fi
exec /usr/bin/file "$@"
SH
  cat >"$HEADLESS_DIR/fakebin/pdftoppm" <<'SH'
#!/bin/bash
trap 'touch "$HEADLESS_DIR/stopped"; exit 1' TERM
if [[ -e $HEADLESS_DIR/blank-pdf ]]; then : >"${!#}.png"; exit 0; fi
cp "$HEADLESS_DIR/icons/firefox.svg" "${!#}.png"
touch "$HEADLESS_DIR/rendering"
while [[ -e $HEADLESS_DIR/hold-pdf ]]; do sleep 0.02; done
[[ ! -e $HEADLESS_DIR/fail-pdf ]]
SH
  cat >"$HEADLESS_DIR/fakebin/ls" <<'SH'
#!/bin/bash
if [[ -e $HEADLESS_DIR/fail-listing ]]; then echo incomplete; exit 2; fi
exec /usr/bin/ls "$@"
SH
  chmod +x "$HEADLESS_DIR/fakebin/"{file,pdftoppm,ls}
}

start_session 1000x620 1
query() { key ctrl+a; type_text "$1"; }
detail() { window_get detail | jq -r ".detail | $1"; }
ready() { items detailImage status | jq '[.[]|select(.visible and .status == 1)]|length'; }
page() { items previewText atYBeginning atYEnd contentY | jq -r ".[0] | $1"; }
thumbs() { find "$HEADLESS_DIR/run/hatchway" -name 'preview-*.png' -printf '%m\n'; }
released() { request '{"op":"filePreviewReleased"}'; }

echo "paging in a slow text preview"
open_view builtin:search-files
touch "$HEADLESS_DIR/hold-type"
query journal
check_output "file detection started" "" test -e "$HEADLESS_DIR/detecting"
key alt+End
check_output "the file is identified before the preview loads" "journal.txt" detail '.info[0].value'
check_output "slow previews have feedback" "Loading preview…" detail .notice
rm "$HEADLESS_DIR/hold-type"
check_output "an early End reaches the last line" true page .atYEnd
check_output "the end identifies a partial file" "Showing the first 12 KB" detail .excerptNote
key alt+Page_Up
check_output "Page Up moves in the preview" true page '(.atYEnd or .atYBeginning) | not'
key alt+Home
check_output "Home returns to the start" true page .atYBeginning
set_output 640x360 1
call settings.updateGeneralSettings '{"uiZoom":1.5}' >/dev/null
check_output "the excerpt still fits" true page '.height > 70 and .y > 0 and .y + .height < 360'
key alt+Page_Down F1 Escape
check_output "help leaves the reading position alone" true page '.contentY > 0'
check "the selection stayed put" '[.query,.selected.title]|join("|")' 'journal|journal.txt'
query summary
check_output "the next file starts at the top" true page .atYBeginning
check_output "the right text is shown" "ordinary text" detail .text
check_output "a complete file needs no limit notice" "" detail .excerptNote
close_launcher
check_output "hiding drops cached text and rows" true released
check_output "the hidden pane releases its text" '[]' items previewText
set_output 1000x620 1
call settings.updateGeneralSettings '{"uiZoom":1}' >/dev/null
open_launcher

echo "hidden names in a folder"
query records
check_output "the preview skips dotfiles" "visible.txt" detail .text
config=$HEADLESS_DIR/home/.config/hatchway/config.json
jq '.fileSearchIncludeHiddenFiles = true' "$config" >"$config.new" && mv "$config.new" "$config"
check_output "the preview follows Hidden Files" true detail '.text|contains(".notes")'
key Tab
check "the list matches the preview" '[.rows[]|select(.rowKind=="item")|.title]|join("|")' '.notes|visible.txt'
jq '.fileSearchIncludeHiddenFiles = false' "$config" >"$config.new" && mv "$config.new" "$config"
check "the setting applies inside the folder too" .selected.title "visible.txt"
check_output "an empty file is identified" "Empty file" detail .notice
type_text "."
check "an explicit dot still finds hidden names" .selected.title ".notes"
query empty
check_output "an empty folder is identified" "No visible items" detail .notice
touch "$HEADLESS_DIR/fail-listing"
query records
check_output "a failed listing never looks complete" "Preview unavailable" detail .notice
rm "$HEADLESS_DIR/fail-listing"
query large
check_output "a partial listing is labelled" "Showing the first 60 items" detail .excerptNote
check_output "only 60 names are shown" 60 detail '.text | split("\n") | length'
rm "$docs/large/entry61"
key BackSpace
check_output "a complete listing of exactly 60 needs no notice" "" detail .excerptNote

echo "an image changed in place"
query 'figure'
check_output "a path with spaces and # loads" 1 ready
pixels() { grim -t ppm -g "$(items detailImage | jq -r '.[] | select(.visible) | "\(.x|floor),\(.y|floor) \(.width|floor)x\(.height|floor)"')" - | md5sum; }
settle
original=$(pixels)
printf '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="red"/></svg>' >"$docs/figure #1.svg"
key BackSpace
changed() { [[ $(ready) == 1 && $(pixels) != "$original" ]]; }
check_output "the pixels update too" "" changed
query summary
check_output "switching to text releases both images" '[]' items detailImage

echo "interrupted thumbnails"
touch "$HEADLESS_DIR/hold-pdf"
query manual
check_output "the renderer started" "" test -e "$HEADLESS_DIR/rendering"
check_output "its output is private" 600 thumbs
query summary
WAIT_TIMEOUT=1800 check_output "text never waits for the old renderer" "ordinary text" detail .text
check_output "the old renderer stopped" "" test -e "$HEADLESS_DIR/stopped"
check_output "no partial page survives" "" thumbs
rm "$HEADLESS_DIR/hold-pdf"
touch "$HEADLESS_DIR/fail-pdf"
query manual
check_output "failed output is never shown" "Preview unavailable" detail .notice
check_output "a failed render is cleaned up" "" thumbs
rm "$HEADLESS_DIR/fail-pdf"
touch "$HEADLESS_DIR/blank-pdf"
query missing
check_output "an empty list clears the preview" true released
query manual
check_output "a zero-byte page is unavailable" "Preview unavailable" detail .notice
check_output "the empty file is removed" "" thumbs
rm "$HEADLESS_DIR/blank-pdf"
query summary
check_output "the file can be selected afresh" "ordinary text" detail .text
query manual
check_output "a complete page loads" 1 ready
key ctrl+comma
check_output "leaving for Settings removes the picture" "" thumbs
check_output "and the temporary list" "" test ! -e "$HEADLESS_DIR/run/hatchway/files.list"
key Escape
check_output "Back can render the page again" 1 ready
close_launcher
check_output "hiding removes the last picture" "" thumbs
check_output "hiding releases both image buffers" '[]' items detailImage
exit "$headless_fail"
