#!/bin/bash
# Delay a snapshot until after the launcher has closed or reopened.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

before_launch() {
  jq 'map(if .id == "org.example.Terminal" then . + {id:"nvim", name:"Neovim", runInTerminal:true, command:["/usr/bin/nvim","%F"]} else . end)' \
    "$headless_here/apps.json" >"$HEADLESS_DIR/apps.json"
  cat >"$HEADLESS_DIR/fakebin/hyprctl" <<'SH'
#!/bin/bash
if [[ $1 == clients && -e $HEADLESS_DIR/hold && ! -e $HEADLESS_DIR/asked ]]; then
  cat "$HEADLESS_DIR/stub-output/hyprctl.clients"
  touch "$HEADLESS_DIR/asked"
  while [[ -e $HEADLESS_DIR/hold ]]; do sleep 0.01; done
  exit 0
fi
SH
  cat "$headless_here/stub.sh" >>"$HEADLESS_DIR/fakebin/hyprctl"
}
start_session
hold() { rm -f "$HEADLESS_DIR/asked"; touch "$HEADLESS_DIR/hold"; }
asked() { check_output "the window lookup started" "" test -f "$HEADLESS_DIR/asked"; }
release() { rm -f "$HEADLESS_DIR/hold"; }
first_dispatch() { calls hyprctl | jq -sr '[.[] | select(.args[0] == "dispatch")][0].args[1] // empty'; }
client='{"address":"0xabc","mapped":true,"class":"firefox","title":"News","workspace":{"name":"1"}}'

echo "reopening during an app lookup"
open_launcher
type_text firef
hold
key Return
asked
open_launcher
release
sleep 0.2
check "the old lookup cannot launch an app over the new search" '.launches | length' 0
close_launcher

echo "reopening Switch Windows during a lookup"
hold
run_command builtin:switch-windows
asked
close_launcher
echo "[$client]" | stub_output hyprctl clients
request '{"op":"show"}' >/dev/null
release
check "only the new snapshot reaches the switcher" '.hasKeyboard and .selected.title == "News"' true
close_launcher

echo "reopening with an old list"
hold
request '{"op":"show"}' >/dev/null
asked
check "old windows cannot be clicked during the lookup" '.searchPending and (.rows | length == 0)' true
release
check "the current window is selectable" '.hasKeyboard and .selected.title == "News"' true

echo "reopening during a focus retry"
echo '{}' | stub_output hyprctl activewindow
key Return
check_output "tries to focus it" 'hl.dsp.focus({ window = "address:0xabc" })' first_dispatch
open_launcher
sleep 0.08
forget_calls
sleep 0.15
check_output "no more attempts while the launcher is open" "" first_dispatch
check "a cancelled switch reports no failure" '.toast == null and .hud == ""' true
close_launcher

echo "a terminal app opens while the window list is on its way"
hold
run_command builtin:switch-windows
asked
jq -c '[., . + {address:"0xdef",class:"org.omarchy.nvim",title:"Editor"}]' <<<"$client" | stub_output hyprctl clients
mkdir "$HEADLESS_DIR/editor"
sed 's/org.example.TextEditor/org.omarchy.nvim/; s/app-window.sock/editor.sock/' "$HEADLESS_DIR/app-window/shell.qml" >"$HEADLESS_DIR/editor/shell.qml"
require_private
qs --no-color -p "$HEADLESS_DIR/editor" &>/dev/null &
app_action() { call rootSearch.getActions '{"id":"app:nvim"}' | jq -r '.data[0].title'; }
check_output "the application sees its terminal window" "Switch to Application" app_action
release
check "the switcher picks up the change too" 'any(.rows[]; .title == "Editor")' true
close_launcher

echo "unusable window lists"
jq -c '[null, . + {address:["0x1"]}, . + {workspace:null}, . + {address:"0x0"}, .]' <<<"$client" | stub_output hyprctl clients
run_command builtin:switch-windows
check "a bad client does not hide a good one" '(.searchPending | not) and [.rows[].title] == ["News"]' true
close_launcher
echo '{}' | stub_output hyprctl clients
run_command builtin:switch-windows
check "a non-list answer finishes the search" '.opened and .hasKeyboard and (.searchPending | not) and (.rows | length == 0)' true
empty_title() { window_get emptyInfo | jq -r .emptyInfo.title; }
check_output "a broken list isn't an empty workspace" "Couldn’t Read Windows" empty_title
type_text news
echo "[$client]" | stub_output hyprctl clients
hold
key Return
asked
key ctrl+k
type_text copy
key Return
check_output "a stalled retry ignores its partial results" "Window List Timed Out" empty_title
check "queued Enter keeps the query and filter" '.opened and .query == "news" and .panel.filter == "copy" and .selected == null' true
release
key Return
check "Retry returns to the same search" '.query == "news" and .selected.title == "News"' true
check "the waiting panel receives the new actions" '.panel.actions[0]' "Copy Window Title"
check_output "no input carried through the error" "" first_dispatch
close_launcher

echo "a stalled lookup that printed a match"
hold
run_command app:firefox
asked
check "apps still start when the lookup times out" '[.launches[].id] | join(" ")' firefox
release
check_output "the partial answer is ignored" "" first_dispatch

echo "focus stays on the wrong window"
echo '{"address":"0xdef"}' | stub_output hyprctl activewindow
open_view builtin:switch-windows
key Return
check "the switcher reports exhausted focus retries" .hud "Could not switch to that window"
check_output "all ten tries went to the requested window" 10 grep -Fc "address:0xabc" "$HEADLESS_DIR/calls.log"

exit $headless_fail
