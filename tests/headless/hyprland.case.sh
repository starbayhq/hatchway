#!/bin/bash
# Under Hyprland: its submap is left however the launcher goes away, and the
# launcher survives losing the monitor it is on.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
HEADLESS_HYPRLAND=1
start_session 1280x800 1
output() { swaymsg -q "output $1 $2" || die "swaymsg: output $1 $2"; }
works='[.opened, .hasKeyboard, .contentRevealed] | map(tostring) | join(",")'

echo "the submap"
check_output "starts out as Hyprland's own" default submap
open_launcher
check_output "is Hatchway's while the launcher is open" hatchway submap
close_launcher
check_output "and goes with it" default submap
open_launcher
crash_launcher
check "a crash closes the launcher" .opened false
check_output "and the new one puts the submap back" default submap

echo "a monitor scaled below 1"
swaymsg -q "output HEADLESS-1 scale 0.8"
sleep 0.2
open_launcher
check "shows the launcher" "$works" true,true,true
close_launcher
swaymsg -q "output HEADLESS-1 scale 1"

echo "losing a monitor"
swaymsg -q create_output
until [[ $(swaymsg -t get_outputs | jq length) == 2 ]]; do sleep 0.02; done
open_launcher
output HEADLESS-1 disable
check "closes the launcher that was on it" .opened false
check_output "and leaves the submap" default submap
open_launcher
check "it opens on the other one" "$works" true,true,true
type_text "fire"
check "and takes keys" .selected.title Firefox
close_launcher

echo "every monitor gone and back, as after sleep"
output HEADLESS-2 disable
sleep 0.3
output HEADLESS-1 enable
open_launcher
check "the launcher opens" "$works" true,true,true
output HEADLESS-1 disable
check_output "gone while it is open: the submap goes" default submap
output HEADLESS-1 enable
sleep 0.3
check "it is closed when they are back" .opened false
open_launcher
check "and opens again" "$works" true,true,true

exit $headless_fail
