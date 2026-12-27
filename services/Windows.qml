import QtQuick
import Quickshell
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

  // A lookup can outlive the key that dismissed the launcher. Neither that
  // reply nor a focus retry belongs to the next opening.
  function opened() {
    service.waiting = []
    clients.cancel()
    focusProcess.cancel()
  }

  // Share a single snapshot between callers. A failed lookup still answers.
  function list(callback) {
    service.waiting = service.waiting.concat([callback])
    if (service.waiting.length === 1) service.readClients()
  }
  function readClients() {
    clients.queue({ script: "exec timeout -k 0.2 1 hyprctl clients -j", done: service.answer })
  }
  signal changed()
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() {
      // Script discards the old snapshot, keeping everyone waiting for the new one.
      if (service.waiting.length) service.readClients()
      service.changed()
    }
  }
  function answer(text, code) {
    var list = []
    if (code === 0) {
      try {
        var parsed = JSON.parse(text)
        if (Array.isArray(parsed)) list = parsed.filter(function(c) {
          return c && c.mapped === true && service.isAddress(c.address) && typeof c.workspace?.name === "string"
            && (!c.class || typeof c.class === "string") && (!c.title || typeof c.title === "string") && (c.class || c.title)
        })
      } catch (e) {}
    }
    var callbacks = service.waiting
    service.waiting = []
    callbacks.forEach(function(callback) { callback(list) })
  }

  Script { id: clients }

  // ---------------------------------------------------------------- focus

  // Focusing the window is what moves you to its workspace. `bring` moves it to
  // the workspace in front of you first; `fullscreen` toggles that once it has
  // the focus.
  function switchTo(address, options) {
    if (service.isAddress(address)) service.host.whenHidden(function() {
      focusProcess.queue({
        timeout: 2, script: service.focusScript, parameters: [address, options.bring ? "1" : "", options.fullscreen ? "1" : ""],
        done: function(output, code) { if (code) service.host.toast("failure", "Could not switch to that window") }
      })
    })
  }
  Script { id: focusProcess }

  // Each dispatch is tried in Hyprland's Lua form, then in its classic one. The
  // focus is retried for half a second in case it still lands early. As in
  // Omarchy's dock, raising a tiled window would change the cycling order.
  readonly property string focusScript: '
    set -o pipefail
    dispatch() { hyprctl dispatch "$1" &>/dev/null || hyprctl dispatch "$2" "$3" &>/dev/null; }
    window="window = \\"address:$1\\""
    if [[ $2 ]]; then
      here=$(hyprctl activeworkspace -j | jq -r .id) || exit 1
      [[ $here =~ ^[1-9][0-9]*$ ]] || exit 1
      dispatch "hl.dsp.window.move({ workspace = \\"$here\\", $window })" movetoworkspacesilent "$here,address:$1" || exit 1
    fi
    for _ in {1..10}; do
      dispatch "hl.dsp.focus({ $window })" focuswindow "address:$1"
      active=$(hyprctl activewindow -j | jq -r "[.address, .floating] | @tsv") || exit 1
      read -r address floating <<<"$active"
      if [[ $address == "$1" ]]; then
        if [[ $floating == true ]]; then dispatch "hl.dsp.window.alter_zorder({ mode = \\"top\\", $window })" alterzorder "top,address:$1"; fi
        if [[ $3 ]]; then dispatch "hl.dsp.window.fullscreen({ mode = \\"fullscreen\\", action = \\"toggle\\", $window })" fullscreen 0; fi
        exit 0
      fi
      sleep 0.05
    done
    exit 1'

  // Asks the window to close, as its own close button does.
  function close(address) {
    if (service.isAddress(address))
      Quickshell.execDetached(["bash", "-c", 'hyprctl dispatch "hl.dsp.window.close({ window = \\"address:$0\\" })" &>/dev/null || hyprctl dispatch closewindow "address:$0" &>/dev/null', address])
  }

  function isAddress(text) { return typeof text === "string" && /^0x0*[1-9a-f][0-9a-f]*$/i.test(text) }
}
