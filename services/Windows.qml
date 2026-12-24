import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The open windows as Hyprland lists them, and what can be done to one. An
// address goes into a command, so anything that doesn't look like one is refused.
Item {
  id: service

  required property var host
  property var waiting: []

  readonly property var active: ToplevelManager.activeToplevel
  // The window you are in, or were in when the launcher opened: it has the
  // keyboard now. Null on an empty workspace.
  property QtObject front: null
  Binding on front { when: !service.host.launcherOpen; value: service.active; restoreMode: Binding.RestoreNone }

  // callback(the array `hyprctl clients -j` prints, or null without an answer).
  function list(callback) {
    service.waiting = service.waiting.concat([callback])
    if (!clients.running) clients.running = true
  }
  function answer(list) {
    var callbacks = service.waiting
    service.waiting = []
    callbacks.forEach(function(callback) { callback(list) })
  }

  Process {
    id: clients
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        var list = null
        try { list = JSON.parse(text) } catch (e) {}
        service.answer(list)
      }
    }
    // Also reached when there is no hyprctl to start.
    onRunningChanged: if (!clients.running && service.waiting.length) service.answer(null)
  }

  // ---------------------------------------------------------------- focus

  // Focusing the window is what moves you to its workspace. `bring` moves it to
  // the workspace in front of you first; `fullscreen` toggles that once it has
  // the focus.
  function switchTo(address, options) {
    if (service.isAddress(address)) service.host.whenHidden(function() {
      Quickshell.execDetached(["bash", "-c", service.focusScript, address, options.bring ? "1" : "", options.fullscreen ? "1" : ""])
    })
  }

  // Each dispatch is tried in Hyprland's Lua form, then in its classic one. The
  // focus is retried for half a second in case it still lands early. It doesn't
  // raise a window on Omarchy's floating workspaces, so that comes after.
  readonly property string focusScript: '
    dispatch() { hyprctl dispatch "$1" &>/dev/null || hyprctl dispatch "$2" "$3" &>/dev/null; }
    window="window = \\"address:$0\\""
    if [[ $1 ]]; then
      here=$(hyprctl activeworkspace -j | jq -r .id)
      dispatch "hl.dsp.window.move({ workspace = \\"$here\\", $window })" movetoworkspacesilent "$here,address:$0"
    fi
    for _ in {1..10}; do
      dispatch "hl.dsp.focus({ $window })" focuswindow "address:$0"
      if [[ $(hyprctl activewindow -j | jq -r .address) == "$0" ]]; then
        dispatch "hl.dsp.window.alter_zorder({ mode = \\"top\\", $window })" alterzorder "top,address:$0"
        if [[ $2 ]]; then dispatch "hl.dsp.window.fullscreen({ mode = \\"fullscreen\\", action = \\"toggle\\", $window })" fullscreen 0; fi
        exit 0
      fi
      sleep 0.05
    done'

  // Asks the window to close, as its own close button does.
  function close(address) {
    if (service.isAddress(address))
      Quickshell.execDetached(["bash", "-c", 'hyprctl dispatch "hl.dsp.window.close({ window = \\"address:$0\\" })" &>/dev/null || hyprctl dispatch closewindow "address:$0" &>/dev/null', address])
  }

  function isAddress(text) { return /^0x[0-9a-f]+$/i.test(text) }
}
