#!/bin/bash
# Hyprland state can change between choosing a window and acting on it.
. "$(dirname -- "$BASH_SOURCE")/lib.sh"
HEADLESS_HYPRLAND=1

before_launch() {
  cat <<'JSON' | stub_output hyprctl clients
[
  {"address":"0xaa","class":"foot","title":"Terminal","workspace":{"name":"1"},"mapped":true,"focusHistoryID":0},
  {"address":"0xbb","class":"firefox","title":"First","pid":17,"workspace":{"name":"2"},"mapped":true,"focusHistoryID":1},
  {"address":"0xcc","class":"firefox","title":"Second","pid":17,"workspace":{"name":"3"},"mapped":true,"focusHistoryID":2}
]
JSON
  echo '{"address":"0xbb","fullscreen":0}' | stub_output hyprctl activewindow
  # Hold a list captured before a title change. Later, simulate a compositor
  # that rejects Lua without causing hyprctl to return a failing exit status.
  sed -i '/^for reply/,$d' "$HEADLESS_DIR/fakebin/hyprctl"
  cat >>"$HEADLESS_DIR/fakebin/hyprctl" <<'SH'
if [[ $1 == clients && -f $HEADLESS_DIR/hold ]]; then
  slot=$(<"$HEADLESS_DIR/hold")
  cat "$HEADLESS_DIR/stub-output/hyprctl.clients"
  touch "$HEADLESS_DIR/asked$slot"
  trap 'touch "$HEADLESS_DIR/cancelled"; exit 1' TERM
  while [[ -e $HEADLESS_DIR/hold && $(<"$HEADLESS_DIR/hold") == "$slot" ]]; do sleep .01; done
  exit 0
fi
if [[ $2 == hl.dsp.window.fullscreen* && -f $HEADLESS_DIR/legacy ]]; then
  cp "$HEADLESS_DIR/legacy" "$HEADLESS_DIR/stub-output/hyprctl.activewindow"
  echo 'Invalid dispatcher'
  exit 0
fi
if [[ $1 == activewindow && -f $HEADLESS_DIR/focusing ]]; then
  touch "$HEADLESS_DIR/first-focus"
  while [[ -f $HEADLESS_DIR/focusing ]]; do sleep .01; done
fi
if [[ $2 == hl.dsp.window.close*0xbb* ]]; then
  while [[ -f $HEADLESS_DIR/closing ]]; do sleep .01; done
fi
SH
  sed -n '/^for reply/,$p' "$headless_here/stub.sh" >>"$HEADLESS_DIR/fakebin/hyprctl"
}
start_session
change() {
  local f=$HEADLESS_DIR/stub-output/hyprctl.clients
  jq -c "$1" "$f" >"$f.new" && mv "$f.new" "$f"
}
event() { require_private; printf 'event %s\n' "$1" | socat - "UNIX-CONNECT:$XDG_RUNTIME_DIR/hypr/headless/.socket.sock" >/dev/null; }
dispatches() { calls hyprctl | jq -r 'select(.args[0]=="dispatch") | .args[1]'; }
last_dispatch() { dispatches | tail -1; }
hold() { echo "$1" >"$HEADLESS_DIR/hold"; }
asked() { check_output "lookup $1 in flight" "" test -f "$HEADLESS_DIR/asked$1"; }
released() { check_output "window data released" true request '{"op":"windowListReleased"}'; }

echo "events during and after the lookup"
hold 1
run_command builtin:switch-windows
asked 1
change '.[1].title="Updated"'
event 'windowtitlev2>>bb,Updated'
sleep .06
hold 2
asked 2
change '.[0].title="New terminal"'
event 'closewindow>>aa'
event 'openwindow>>aa,1,foot,New terminal'
sleep .06
hold 3
asked 3
check "a late snapshot doesn't lose the title change" .selected.title Updated
check "the list is usable without a retired address" '[.rows[].title] | join(" ")' "Updated Second"
rm "$HEADLESS_DIR/hold"
check "the next lookup brings in the new window" '.rows[-1].title' "New terminal"
key Down
change '.[2].workspace.name="special:minimized" | .[2].focusHistoryID=1 | .[1].focusHistoryID=2'
event 'movewindowv2>>cc,-98,special:minimized'
check "selection follows a move and reorder" '[.selected.title,.selected.typeLabel] | join(" ")' "Second Minimized"
type_text 'firefox min'
check "match an app and a place together" '[.rows[].title] | join(" ")' Second
key ctrl+u
key ctrl+comma
check "left the window list" .view settings
released
key Escape
check "the selection returns" .selected.title Second
details() { window_get aboutRows | jq -r '.aboutRows[0].value // empty'; }
key ctrl+shift+k F1 Escape
check_output "the help overlay preserves window details" Second details
key Escape
check_output "dismissing details releases the title" "" details
key ctrl+k
close_launcher
released
action_count() { window_get actions | jq '.actions|length'; }
check_output "hiding releases the action list" 0 action_count
check "the hidden model has no titles" '(.rows|length) == 0 and .selected == null' true

echo "copying what is on screen"
change '.[2].title="Case <17> & notes"'
open_view builtin:switch-windows
type_text case
key ctrl+a ctrl+c
check_output "selected query text takes precedence" case get_clipboard
key Right ctrl+c
check_output "otherwise Ctrl+C copies the title as text" "Case <17> & notes" get_clipboard
printf 'Other copy' | set_clipboard
open_view builtin:switch-windows
key ctrl+k
type_text "copy title"
check "the panel offers Copy Window Title" '.panel.actions[0]' "Copy Window Title"
change '.[2].title="Tab changed" | .[2].fullscreen=2'
event 'windowtitlev2>>cc,Tab changed'
full_action() { call rootSearch.getActions "{\"id\":\"window:$1\"}" | jq -r '.data[]|select(.id=="fullscreen").title'; }
check_output "the tab changed under the panel" "Leave Fullscreen" full_action 0xcc
key Return
check "the action completed" .opened false
check_output "the panel copied the title it showed" "Case <17> & notes" get_clipboard
open_view builtin:switch-windows
key ctrl+shift+c
check_output "a fresh selection copies the new title" "Tab changed" get_clipboard
if grep -qF 'Case <17>' "$HEADLESS_DIR/calls.log"; then bad "a title reached an argument"; fi

echo "leaving with a lookup in flight"
hold 4
run_command builtin:switch-windows
asked 4
key shift+Escape
check_output "popping cancels the process" "" test -e "$HEADLESS_DIR/cancelled"
released
rm "$HEADLESS_DIR/hold"
close_launcher

echo "another layer takes the keyboard"
forget_calls
hold 5
run_command builtin:switch-windows
asked 5
check "the switcher has the keyboard" '.hasKeyboard and .searchPending' true
key ctrl+d
overlay() { request "{\"op\":\"otherOverlay\",\"show\":$1}" >/dev/null; }
overlay true
check "the other layer has the keyboard" '.opened and (.hasKeyboard|not)' true
check_output "desktop keys work immediately" default submap
rm "$HEADLESS_DIR/hold"
check "the lookup finishes" .searchPending false
overlay false
check "a brief interruption keeps the list" '.opened and .hasKeyboard' true
type_text firefox
check "typing resumes" .query firefox
check_output "no close queued across the handoff" "" dispatches
# This time the list is ready and the close itself is waiting for a fresh lookup.
rm -f "$HEADLESS_DIR/cancelled"
hold 5b
key ctrl+d
asked 5b
key Down ctrl+d
overlay true
check_output "focus loss cancels the close lookup" "" test -e "$HEADLESS_DIR/cancelled"
rm "$HEADLESS_DIR/hold"
check "a persistent focus loss dismisses the switcher" '.opened or .hasKeyboard' false
check_output "neither close was dispatched" "" dispatches
released
overlay false

echo "reused addresses"
change '.[1].focusHistoryID=1 | .[2].focusHistoryID=2'
open_view builtin:switch-windows
key ctrl+shift+d
check "the question is up" .alert "Close All Windows"
change '.[2].title="New tab"'
event 'closewindow>>cc'
event 'openwindow>>cc,3,firefox,New tab'
sleep .32
forget_calls
key Return
check "the new tab appeared" 'any(.rows[]; .title=="New tab")' true
check_output "the original still closes" 'hl.dsp.window.close({ window = "address:0xbb" })' last_dispatch
check_output "finished closing" true request '{"op":"scriptsIdle"}'
check_output "the replacement in the same process stays" 'hl.dsp.window.close({ window = "address:0xbb" })' dispatches
forget_calls
hold 6
event 'fullscreen>>1'
asked 6
change '.[1].stableId="f7"'
key ctrl+Return
check "the switcher let go" .opened false
rm "$HEADLESS_DIR/hold"
check "a list taken before the key cannot authorize a move" .hud "That window is no longer open"
check_output "no move or focus" "" dispatches

echo "a fullscreen change with the panel open"
open_view builtin:switch-windows
key ctrl+k
check "the panel offers fullscreen" '.panel.actions | index("Make Fullscreen") != null' true
change '.[1].fullscreen=2'
event 'fullscreen>>1'
check_output "the window has gone fullscreen" "Leave Fullscreen" full_action 0xbb
key ctrl+shift+Return
check_output "the panel still requests what it offered" 'hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = "address:0xbb" })' last_dispatch
open_view builtin:switch-windows
key ctrl+shift+Return
check_output "a new action can leave fullscreen" 'hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset", window = "address:0xbb" })' last_dispatch

echo "classic fullscreen targets the focused window"
change '.[1].fullscreen=0'
echo '{"address":"0xbb","fullscreen":0}' >"$HEADLESS_DIR/legacy"
open_view builtin:switch-windows
key ctrl+shift+Return
check_output "the error text triggers a fallback" fullscreen last_dispatch
echo '{"address":"0xcc","fullscreen":0}' >"$HEADLESS_DIR/legacy"
open_view builtin:switch-windows
forget_calls
key ctrl+shift+Return
check "losing focus aborts the fallback" .hud "Could not change fullscreen"
check_output "no toggle on the other window" 'hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = "address:0xbb" })' last_dispatch

echo "the target closes during focus retries"
rm "$HEADLESS_DIR/legacy"
open_view builtin:switch-windows
touch "$HEADLESS_DIR/focusing"
key ctrl+shift+Return
check_output "first focus sent" "" test -f "$HEADLESS_DIR/first-focus"
forget_calls
event 'closewindow>>bb'
event 'openwindow>>bb,2,firefox,Replacement'
check "the handoff stops on close" .hud "That window is no longer open"
echo '{"address":"0xbb","floating":true}' | stub_output hyprctl activewindow
rm "$HEADLESS_DIR/focusing"
sleep .12
check_output "the replacement is neither focused nor raised nor made fullscreen" "" dispatches

echo "a second window closes during Close All"
open_view builtin:switch-windows
key ctrl+shift+d
check "the group is confirmed" .alert "Close All Windows"
sleep .32
touch "$HEADLESS_DIR/closing"
forget_calls
key Return
check_output "the first request is in flight" 'hl.dsp.window.close({ window = "address:0xbb" })' last_dispatch
change '.[2].title="Reused"'
event 'closewindow>>cc'
event 'openwindow>>cc,3,firefox,Reused'
check "the other window has been replaced" 'any(.rows[]; .title == "Reused")' true
rm "$HEADLESS_DIR/closing"
check_output "the group finishes" true request '{"op":"scriptsIdle"}'
check_output "the retired address was skipped" 'hl.dsp.window.close({ window = "address:0xbb" })' dispatches

echo "successive close shortcuts"
start_close() {
  touch "$HEADLESS_DIR/closing"
  forget_calls
  key ctrl+d
  check_output "one slow close" 'hl.dsp.window.close({ window = "address:0xbb" })' last_dispatch
  key ctrl+d Down ctrl+d ctrl+d
  check "the next window is selected" .selected.itemId window:0xcc
}
start_close
rm "$HEADLESS_DIR/closing"
closed() { dispatches | grep -o '0x[[:xdigit:]]*' | xargs; }
check_output "both selected windows, once each" "0xbb 0xcc" closed
check_output "the second request finishes" true request '{"op":"scriptsIdle"}'
key Up
start_close
key shift+Escape
check "left the switcher" .view root
rm "$HEADLESS_DIR/closing"
check_output "the first request finishes" true request '{"op":"scriptsIdle"}'
check_output "leaving cancels the later request" "0xbb" closed
open_view builtin:switch-windows
echo "Invalid dispatcher" | stub_output hyprctl dispatch
key ctrl+d
check "a rejected close is visible" .toast.title "Could not close that window"

exit $headless_fail
