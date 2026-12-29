#!/bin/bash
# What every feature owes the interface (features/Feature.qml): each view words
# its own empty state, each row's actions can be drawn, pressed and explained.
# Then Omarchy's menu, a screenshot taken from it, which must not have the
# launcher in it, and a theme with a light selection on a dark menu.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

before_launch() {
  # No catalog is available until after startup.
  mv "$HEADLESS_DIR/plugin/data/emoji.json" "$HEADLESS_DIR/emoji.json"
  local config=$HEADLESS_DIR/home/.config/hatchway theme=$HEADLESS_DIR/home/.local/state/omarchy/current/theme
  mkdir -p "$config/script-commands"
  jq '.logbookUrl = "https://notes.example.test"' "$config/config.json" >"$config/next" && mv "$config/next" "$config/config.json"
  printf '#!/bin/bash\n# @raycast.schemaVersion 1\n# @raycast.title Hello\n# @raycast.mode compact\necho hi\n' >"$config/script-commands/hello.sh"
  chmod +x "$config/script-commands/hello.sh"
  extension=$HEADLESS_DIR/home/.config/omarchy/extensions/omarchy-menu.jsonc
  mkdir -p "${extension%/*}"
  echo '{"fonts":{"parent":"setup","label":"Fonts","provider":"fonts"},"setup.muse":{"label":"Muse","action":"omarchy-never"},"setup.github":{"label":"GitHub","action":"notify-send test"}}' >"$extension"
  mkdir -p "$HEADLESS_DIR/home/.local/share/hatchway/db"
  echo '{"quicklinks":[{"id":"docs","title":"Project Wiki","link":"https://example.org/{topic}","tags":["reference"]}]}' >"$HEADLESS_DIR/home/.local/share/hatchway/db/quicklinks.json"
  echo '{"commands":{"omarchy:setup.muse":{"alias":"mouse"}}}' >"$HEADLESS_DIR/home/.local/share/hatchway/db/settings.json"
  printf 'Iosevka\nHack\n' | stub_output omarchy-font-list
  echo Hack | stub_output omarchy-font-current
  printf '[menu]\nbackground = "#0b2529"\nbackground-alpha = 0.92\ntext = "#e2f2ea"\nselected-background = "#d9e8df"\nselected-background-alpha = 0.94\nselected-text = "#06171a"\n' >"$theme/shell.toml"
  # The screenshot command takes one, of what is on the screen when it starts.
  printf '#!/bin/bash\ngrim -g "240,60 800x680" "$HEADLESS_DIR/capture.part" && mv "$HEADLESS_DIR/capture.part" "$HEADLESS_DIR/capture.png"\n' >"$HEADLESS_DIR/fakebin/omarchy-capture-screenshot"
}
start_session 1280x800 1

mv "$HEADLESS_DIR/emoji.json" "$HEADLESS_DIR/plugin/data/emoji.json"
emoji_name() { call emojiPicker.get '{"symbol":"🥑"}' | jq -r .data.title; }
check_output "a direct lookup loads emoji before visiting the picker" Avocado emoji_name
rm "$HEADLESS_DIR/plugin/data/emoji.json"
check_output "the picker keeps its catalog after the first lookup" Avocado emoji_name

echo "reopening"
open_launcher
wait_for .ready true
settle
root_key() { window_get builtRootKey | jq -r .builtRootKey; }
before=$(root_key)
close_launcher
echo "copied text" | set_clipboard
check_output "a copy is recorded" "copied text" jq -r '.entries[0].text' "$HEADLESS_DIR/home/.local/share/hatchway/db/clipboard.json"
open_launcher
wait_for .ready true
settle
check_output "an unchanged menu and a new copy reuse the root list" "$before" root_key
close_launcher
# Hold the old answer until the launcher has reopened with a different font.
cat >"$HEADLESS_DIR/fakebin/omarchy-font-current" <<'SH'
#!/bin/bash
cat "$HEADLESS_DIR/stub-output/omarchy-font-current"
touch "$HEADLESS_DIR/asked"
while [[ -e $HEADLESS_DIR/hold ]]; do sleep 0.02; done
SH
touch "$HEADLESS_DIR/hold"
open_launcher
check_output "the first opening asks for the font" "" test -f "$HEADLESS_DIR/asked"
close_launcher
echo Iosevka | stub_output omarchy-font-current
open_launcher
rm "$HEADLESS_DIR/hold"
type_text "iosevka"
check "reopening during a check gets the latest font" '[.selected.title, (.rows[] | select(.itemId == "omarchy:fonts.iosevka").checked)] | join(",")' Iosevka,true
key ctrl+Return
check_output "Ctrl+Enter goes to the provider's menu" 'shell summon omarchy.menu {"menu":"fonts"}' \
  bash -c 'jq -r "select(.command == \"omarchy-shell\") | .args | join(\" \")" "$HEADLESS_DIR/calls.log"'
forget_calls

echo "views"
tokyo_time() { call calculator.calculate '{"query": "3am utc in Tokyo"}' | jq -r .data.copy; }
check_output "the calculator knows the current time zone offsets" 12:00 tokyo_time
for view in root switch-windows search-files clipboard-history emoji-picker switch-theme calculator-history; do
  if [[ $view == root ]]; then open_launcher; else run_command "builtin:$view"; settle; fi
  spec=$(window_get spec | jq -c .spec)
  problems=$(jq -r '
    def words: type == "string" and length > 0;
    [ (if (.layout | IN("list", "split", "grid")) then empty else "layout" end),
      (if (.placeholder | words) then empty else "placeholder" end),
      ("title", "message", "noMatchTitle", "noMatchMessage" | . as $k | $k),
      (if .filters then "showAll", "filterMessage", "filterNoMatchMessage" else empty end) ] as $keys
    | . as $spec | [$keys[] | select(($spec.empty[.] // "") | words | not)] | join(" ")' <<<"$spec")
  [[ -z $problems ]] && pass "$view says what it is and what an empty list means" || bad "$view lacks: $problems"
  key Escape
  wait_for .opened false
done

echo "rows"
# What an action may wear, and the shortcuts that already mean something else.
known=$(node -p 'const core = process.argv[1], K = require(core + "/Keymap.js")
  JSON.stringify({ icons: Object.keys(require(core + "/Icons.js").GLYPHS), taken: [...K.EDITING, ...K.PASTE, ...Object.keys({ ...K.GLOBAL, ...K.LIST, ...K.PREVIEW }),
    "Ctrl B", "Ctrl F", "Ctrl H", "Ctrl J", "Ctrl K", "Ctrl L", "Ctrl N", "Alt K"] })' "${HEADLESS_SOURCE:-$headless_repo}/core")
open_launcher
type_text "2+2"
settle
ids=$({
  call rootSearch.search '{"query": ""}'
  call rootSearch.search '{"query": "example.com"}'
  for query in "e" "hello" "2+2" "clipboard settings" "logbook address"; do call rootSearch.search "$(jq -cn --arg query "$query" '{query: $query}')"; done
  for kind in clipboard emoji theme calculator-history; do call rootSearch.search "$(jq -cn --arg kind "$kind" '{view: {kind: $kind}}')" | jq -c '.data |= map(.rows |= .[:3])'; done
} | jq -r '.data[].rows[].id' | sort -u)
count=0
while IFS= read -r id; do
  ((++count))
  request=$(jq -cn --arg id "$id" '{id: $id, query: "2+2"}')
  actions=$(call rootSearch.getActions "$request")
  wrong=$(jq -r --argjson known "$known" 'if .ok | not then .error elif .data == [] then "no actions" elif .data[0].shortcut != "↵" then "Enter is not first"
    elif ([.data[].shortcut | select(. != "" and . != null)] | length != (unique | length)) then "one shortcut twice"
    elif any(.data[]; (.id and .title and .icon and .section) | not) then "an unfinished action"
    else .data[] | (.icon | select(IN($known.icons[]) | not) | "no icon \(.)"), (.shortcut // "" | select(IN($known.taken[])) | "\(.) is taken") end' <<<"$actions")
  about=$(call rootSearch.getItemInfo "$request" | jq -r 'if .ok and (.data | length > 0) and all(.data[]; .label and .value) then empty else "About: " + (.error // "empty") end')
  [[ -z $wrong$about ]] || bad "$id: $wrong $about"
done <<<"$ids"
((count > 30)) && pass "$count rows have actions and an About panel" || bad "only $count rows"
key ctrl+u

echo "Omarchy's menu"
type_text "githhub"
check "a repeated capital is a typo, never a direct action" '.selected.itemId == "fallback:google" and any(.rows[]; .itemId == "omarchy:setup.github")' true
key ctrl+u
type_text "mouse"
check "an alias selects the command" .selected.itemId omarchy:setup.muse
key Down Up ctrl+k
type_text "remove alias"
key Return
check "a command that became a guess gives up Enter" '.selected.itemId == "fallback:google" and any(.rows[]; .itemId == "omarchy:setup.muse")' true
key ctrl+Down ctrl+comma Escape
check "Back restores a deliberately selected guess" .selected.itemId omarchy:setup.muse
key ctrl+shift+f
check "it stays selected after an action" '[.selected.itemId, .toast.title] | join(",")' "omarchy:setup.muse,Added to Favorites"
key ctrl+u
type_text "future"
settle
key Return
check_output "a submenu Hatchway can't fill opens in Omarchy's own" 'shell summon omarchy.menu {"menu":"setup.future"}' \
  bash -c 'jq -r "select(.command == \"omarchy-shell\") | .args | join(\" \")" "$HEADLESS_DIR/calls.log"'
open_launcher
type_text "hidden here"
settle
check "a row whose condition fails is left out" 'any(.rows[]; .itemId == "omarchy:setup.hidden")' false
echo '{"setup.hidden":{"when":"true"}}' >"$extension"
check "an edited menu gets its new conditions" .selected.itemId omarchy:setup.hidden
key ctrl+u

echo "themes"
printf '/p/tokyo-night.png\t/t/a.jpg\n/p/last-horizon.mp4\t/t/b.jpg\n/p/catppuccin-latte.png\t/t/c.jpg\n' | stub_output omarchy-theme-switcher
detail_image() { window_get detail | jq -r .detail.image; }
open_view builtin:switch-theme
check "Switch Theme lists Omarchy's, on the current one" '[.selected.title, .selected.typeLabel, ([.rows[].title] | join("|"))] | join(",")' "Tokyo Night,Current,Catppuccin Latte|Last Horizon|Tokyo Night"
type_text "horizon"
check_output "a video shows its first frame" /t/b.jpg detail_image
key Return
check_output "Enter applies one" last-horizon bash -c 'jq -r "select(.command == \"omarchy-theme-set\") | .args[0]" "$HEADLESS_DIR/calls.log"'

echo "a screenshot from the menu"
close_launcher
# Where the launcher would be: the caret beside it blinks.
grim -g "240,60 800x680" "$HEADLESS_DIR/without.png"
open_launcher
key ctrl+u shift+Escape
type_text "screenshot"
check "is found" .selected.title Screenshot
key Return
for _ in {1..150}; do [[ -f $HEADLESS_DIR/capture.png ]] && break; sleep 0.02; done
cmp -s "$HEADLESS_DIR/without.png" "$HEADLESS_DIR/capture.png" && pass "doesn't have the launcher in it" || bad "shows more than the screen without the launcher"

echo "a light selection on a dark menu"
open_launcher
green() { window_get look | jq -r ".look.$1.g * 255 | round"; }
[[ $(green selectedForeground) == 23 ]] && pass "gets the theme's dark text" || bad "selected text is $(window_get look)"
(($(green accent) > 100)) && pass "and marks off it stay light" || bad "accent is $(window_get look)"
type_text "fi"
shot light-selection

exit $headless_fail
