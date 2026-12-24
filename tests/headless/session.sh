#!/bin/bash
# The headless session itself. start_session in lib.sh runs this inside the
# sandbox; it ends when the launcher's shell exits without restart_launcher.
cd "$HEADLESS_DIR" || exit
# As on most machines: what is private has to be made so.
umask 022

dbus-daemon --config-file=bus.conf --nofork --nopidfile &>logs/dbus.log &
sway -c sway.conf &>logs/sway.log &
until [[ -S $WAYLAND_DISPLAY && -S $SWAYSOCK && -S $XDG_RUNTIME_DIR/bus ]]; do sleep 0.02; done

# A seat with no keyboard drops focus, and wtype's own keyboard only lives for
# one call. This one types nothing and keeps the seat's keyboard present.
while wtype -s 3600000; do :; done &>logs/wtype.log &
node input-devices.js &>logs/input-devices.log &
until [[ -S $XDG_RUNTIME_DIR/input.sock ]] && swaymsg -t get_seats | jq -e '.[0].capabilities == 3' >/dev/null; do sleep 0.02; done

qs --no-color -p app-window &>logs/app-window.log &
until echo read | socat -t 5 - "UNIX-CONNECT:$XDG_RUNTIME_DIR/app-window.sock" 2>/dev/null | jq -e .hasKeyboard >/dev/null; do sleep 0.02; done

if [[ $HEADLESS_HYPRLAND ]]; then
  export HYPRLAND_INSTANCE_SIGNATURE=headless
  node fake-hyprland.js &>logs/hyprland.log &
  until [[ -S $XDG_RUNTIME_DIR/hypr/headless/.socket.sock ]]; do sleep 0.02; done
fi

while :; do
  qs --no-color -p "$OMARCHY_PATH/shell" &>>logs/shell.log
  [[ -e restart ]] || break
  rm -- restart
done
