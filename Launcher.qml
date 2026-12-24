import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.Commons
import "ui"

Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  // After an update Omarchy goes on with the code it has, and what loads later
  // comes from the new files. Transient, or it would be back after the restart.
  readonly property bool outdated: !!root.manifest && root.manifest.version !== backend.version
  onOutdatedChanged: if (root.outdated) Quickshell.execDetached(["omarchy-notification-send", "Hatchway was updated", "Click to restart the shell and use the new version.",
    "--sticky", "--transient", "--exec", "omarchy", "restart", "shell"])

  readonly property string pluginId: (root.manifest && root.manifest.id) || "starbay.hatchway"

  property bool opened: false

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }
    if (!root.opened) {
      root.opened = true
      backend.opened(launcher.session.view)
    }
    launcher.session.prepare(payload.query)
  }

  function close() {
    if (!root.opened) return
    root.opened = false
    if (root.narrowed) launcher.session.popToRoot()
    root.narrowed = false
  }

  function show() {
    if (root.opened) return
    if (root.shell && root.shell.summon(root.pluginId, "{}")) return
    root.open("{}")
  }

  function hide() {
    if (!root.opened) return
    if (root.shell && root.shell.hide(root.pluginId)) {
      root.close()
      return
    }
    root.close()
  }

  function toggle() {
    if (root.opened) root.hide()
    else root.show()
  }

  // A command's own hotkey toggles it: a second press while its view is on
  // screen closes the launcher, as the launcher hotkey does.
  function toggleView(commandId, kind) {
    if (root.opened && launcher.session.view.kind === kind) root.hide()
    else root.run(commandId)
  }

  // Root search on one of its filters. The next opening starts on All again.
  property bool narrowed: false
  function showOnly(filter) {
    launcher.session.popToRoot()
    root.show()
    launcher.session.unfolded = true
    launcher.session.setFilter(filter)
    root.narrowed = true
  }
  function toggleOnly(filter) {
    if (root.opened && launcher.session.atRoot && launcher.session.filter === filter) root.hide()
    else root.showOnly(filter)
  }

  function run(commandId) {
    // `hatchway run` is explicit, so it skips the confirmation alert.
    var r = backend.callSync("rootSearch.performAction", { id: commandId, action: "open", query: "", confirmed: true })
    if (!r.ok) return r
    var outcome = r.data || {}
    if (outcome.push) {
      // Before showing, so that the view it was on doesn't start anything. `direct`: Esc closes it.
      launcher.session.popToRoot()
      root.show()
      launcher.session.push(Object.assign({ direct: true }, outcome.push))
    } else if (outcome.close) {
      root.hide()
      if (outcome.hud) launcher.session.hud(outcome.hud)
    }
    return r
  }

  Backend {
    id: backend
    appLibrary: root.shell ? root.shell.appLibrary : null
    launcherOpen: root.opened
    launcherHasKeyboard: launcher.hasKeyboard
  }

  LauncherWindow {
    id: launcher
    shown: root.opened
    backend: backend
    onDismissRequested: root.hide()
  }

  GlobalShortcut {
    appid: "hatchway"
    name: "toggle"
    description: "Toggle Hatchway"
    onPressed: root.toggle()
  }

  // A feature's own, like hl.dsp.global("hatchway:clipboard").
  Instantiator {
    model: backend.features.filter(function(f) { return f.hotkey })
    GlobalShortcut {
      required property var modelData
      appid: "hatchway"
      name: modelData.hotkey
      description: "Toggle Hatchway " + name
      onPressed: root.toggleView(modelData.candidates[0].id, modelData.kinds[0])
    }
  }

  GlobalShortcut { appid: "hatchway"; name: "applications"; description: "Toggle Hatchway applications"; onPressed: root.toggleOnly(name) }
  GlobalShortcut { appid: "hatchway"; name: "commands"; description: "Toggle Hatchway commands"; onPressed: root.toggleOnly(name) }

  IpcHandler {
    target: "hatchway"

    function toggle(): string {
      root.toggle()
      return root.opened ? "shown" : "hidden"
    }

    function show(): string {
      root.show()
      return "shown"
    }

    function showOnly(filter: string): string {
      root.showOnly(filter)
      return "shown"
    }

    function hide(): string {
      root.hide()
      return "hidden"
    }

    function isOpen(): string {
      return root.opened ? "true" : "false"
    }

    function ping(): string {
      return "ok"
    }

    // A ping can still come from the old instance during a checkout reload.
    function pluginDirectory(): string {
      return String(root.manifest && root.manifest.__sourceDir || "").split("/").pop()
    }

    function run(commandId: string): string {
      return JSON.stringify(root.run(commandId))
    }

    function call(method: string, dataJson: string): string {
      var data = null
      if (dataJson && dataJson.length > 0) {
        try { data = JSON.parse(dataJson) } catch (e) {
          return JSON.stringify({ ok: false, error: "data is not JSON: " + e })
        }
      }
      return JSON.stringify(backend.callSync(method, data))
    }
  }
}
