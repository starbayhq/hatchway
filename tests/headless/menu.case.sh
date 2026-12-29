#!/bin/bash
# Search results, held actions and open submenus follow a changing Omarchy menu.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
before_launch() {
  extension=$HEADLESS_DIR/home/.config/omarchy/extensions/omarchy-menu.jsonc
  catalog=$HEADLESS_DIR/omarchy/default/i18n/de/menu.json
  language=$HEADLESS_DIR/home/.config/omarchy/language
  settings=$HEADLESS_DIR/home/.local/share/hatchway/db/settings.json
  mkdir -p "${extension%/*}" "${catalog%/*}" "${settings%/*}"
}
start_session
open_launcher

echo "a menu command changes while its row is held"
change_menu() {
  printf '{"setup.sample":{"label":"Sample Panel","action":"notify-send %s"},"system.shutdown":{"action":"notify-send %s"},"system.more":{"label":"Custom Item","action":"notify-send unused"}}\n' "$1" "$2" >"$extension.new"
  mv "$extension.new" "$extension"
}
menu_action() { call rootSearch.search "$(jq -cn --arg query "$1" '{query:$query}')" | jq -r '.data[0].rows[0].action'; }
change_menu original original
check_output "the test menu is ready" "notify-send original" menu_action shutdown
key ctrl+u
type_text "sample panel"
key ctrl+k
check "the panel offers the old command" .panel.actions[0] Run
change_menu replaced original
check_output "the same menu ID now has a different command" "notify-send replaced" menu_action "sample panel"
forget_calls
key Return
check "Run refuses the replacement" '[.opened, .toast.style] | join("|")' 'true|failure'
check_output "the replacement did not run" 0 call_count notify-send
open_launcher
key ctrl+u
type_text "shutdown"
key Return
check "a question is open for the original command" .alert "Shut Down"
change_menu replaced changed
check_output "the menu changed behind the question" "notify-send changed" menu_action shutdown
sleep 0.3
key Return
check "confirmation applies only to the original command" '[.opened, .alert, .toast.style] | join("|")' 'true||failure'
check_output "neither stale choice ran" 0 call_count notify-send
key Return
check "a fresh choice has its own question" .alert "Shut Down"
change_menu unrelated changed
check_output "another command changed" "notify-send unrelated" menu_action "sample panel"
sleep 0.3
key Return
check_output "the unchanged choice still runs" changed bash -c 'jq -r "select(.command == \"notify-send\") | .args[0]" "$HEADLESS_DIR/calls.log"'

echo "Omarchy's display language"
echo '{"system":{"label":"Rechner"},"system.lock":{"label":"Sperren"},"system.shutdown":{"label":"Ausschalten"}}' >"$catalog"
open_launcher
type_text sperren
echo de >"$language"
check "a language switch updates the open search" .selected.itemId omarchy:system.lock
menu_label() { window_get selectedRow | jq -r '.selectedRow | [.title,.subtitle] | join("|")'; }
check_output "the result and its menu path follow Omarchy" "Sperren|Rechner" menu_label
key ctrl+u
type_text "system lock"
check "English still finds the translated item by path" .selected.title Sperren
key ctrl+u
type_text "rechner sperren"
check "the translated path narrows the same search" .selected.itemId omarchy:system.lock
key ctrl+u
type_text ausschalten
key Return
check "the translated command still asks before shutdown" .alert "Shut Down"
key Escape ctrl+u
type_text lock
echo en >"$language"
check_output "switching back restores the English names" "Lock|System" menu_label

echo "a change inside an open menu"
key ctrl+u
type_text system
key Return
check "System opens" .view menu
echo de >"$language"
check "the first command is translated" .selected.title Sperren
placeholder() { window_get spec | jq -r .spec.placeholder; }
check_output "the heading follows the language too" "Search Rechner…" placeholder
key Down
check "the second command is selected" .selected.itemId omarchy:system.shutdown
key ctrl+comma
check "Settings opens over the menu" .view settings
echo '{"commands":{"omarchy:system.lock":{"enabled":false}}}' >"$settings"
lock_visible() { call rootSearch.search '{"query":"lock"}' | jq -r 'any(.data[].rows[]; .id == "omarchy:system.lock")'; }
check_output "the first command disappears" false lock_visible
key Escape
check "Back follows the command that moved" .selected.itemId omarchy:system.shutdown
key Return
check "the question is about this command" .alert "Shut Down"
echo '{"commands":{"omarchy:system.shutdown":{"enabled":false}}}' >"$settings"
check_output "the first command returns and the second is disabled" true lock_visible
sleep 0.3
forget_calls
key Return
check "the earlier question cannot run a disabled command" '[.opened,.toast.style] | join("|")' 'true|failure'
check_output "no command was run" 0 call_count notify-send

echo "a menu extension caught mid-edit"
echo en >"$language"
echo '{}' >"$settings"
check_output "the override is restored" "notify-send changed" menu_action shutdown
echo '[]' >"$extension"
check_output "the unreadable menu was seen" "" grep -q 'ignoring unreadable .*omarchy-menu.jsonc' "$HEADLESS_DIR/logs/shell.log"
settle
check_output "a bad edit keeps the last override" "notify-send changed" menu_action shutdown
echo '{}' >"$extension"
check_output "a valid empty extension restores the original" "omarchy-system shutdown" menu_action shutdown

echo "a command is being checked again"
key shift+Escape
close_launcher
cat >"$HEADLESS_DIR/fakebin/check-sample" <<'STUB'
#!/bin/bash
[[ -e $HEADLESS_DIR/checking ]] || exit 1
touch "$HEADLESS_DIR/asked"
while [[ -e $HEADLESS_DIR/checking ]]; do sleep 0.02; done
exit 0
STUB
chmod +x "$HEADLESS_DIR/fakebin/check-sample"
echo '{"setup.conditional":{"label":"Conditional Action","disabled":"check-sample","action":"notify-send conditional"},
       "setup.fast":{"label":"Independent Action","action":"notify-send fast"}}' >"$extension"
disabled() { call rootSearch.search '{"query":"conditional action"}' | jq -r '.data[].rows[] | select(.id == "omarchy:setup.conditional").disabled'; }
check_output "the command starts enabled" false disabled
check "the initial check finished" .ready true
touch "$HEADLESS_DIR/checking"
open_launcher
check_output "the next check is waiting" "" test -f "$HEADLESS_DIR/asked"
type_text "conditional action"
check "the old answer is still on screen" .selected.itemId omarchy:setup.conditional
forget_calls
key Return
check "Enter won't rely on the old answer" .toast.title "Still checking this command. Try again."
check_output "the old command stayed stopped" 0 call_count notify-send
key ctrl+u
type_text "independent action"
key Return
check_output "an unrelated action still runs" fast bash -c 'jq -r "select(.command == \"notify-send\") | .args[0]" "$HEADLESS_DIR/calls.log"'
rm "$HEADLESS_DIR/checking"
check_output "the latest answer disables the command" true disabled

exit $headless_fail
