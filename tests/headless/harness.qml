//@ pragma OmarchyLoadPatch
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "services"

// Stands in for Omarchy's shell.qml in the headless test session. It loads
// Launcher.qml from the copied working tree the way shell.qml loads a
// keepLoaded "menu" plugin (same scoped API objects, invented apps) and
// answers one JSON request per connection on $XDG_RUNTIME_DIR/harness.sock.
// lib.sh is the client. Test-only: nothing in the plugin refers to it.
ShellRoot {
  id: harness

  readonly property string dir: Quickshell.env("HEADLESS_DIR")
  readonly property string pluginDir: harness.dir + "/plugin"
  readonly property string pluginId: "starbay.hatchway"
  readonly property var apps: JSON.parse(appsFile.text())
  property var launches: []
  readonly property var launcher: pluginLoader.item && pluginLoader.item.launcher

  // Simulate another shell overlay taking the keyboard after an opening.
  LazyLoader {
    id: otherOverlay
    PanelWindow {
      implicitWidth: 40
      implicitHeight: 40
      WlrLayershell.namespace: "headless-overlay"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    }
  }

  FileView { id: appsFile; path: harness.dir + "/apps.json"; blockLoading: true }
  FileView { id: manifestFile; path: harness.pluginDir + "/manifest.json"; blockLoading: true }

  PluginAppLibraryApi {
    id: library
    ownerPluginId: harness.pluginId
    _entryName: function(entry) { return entry.name }
    _entrySubtext: function(entry) { return entry.genericName || "" }
    _sortedEntries: function(query) {
      return harness.apps.slice().sort(function(a, b) { return a.name.localeCompare(b.name) }).map(function(entry) { return { entry: entry } })
    }
    _iconSource: function(icon) { return Util.fileUrl(harness.dir + "/icons/" + icon + ".svg") }
    // As AppLibrary.launch, without the OSD; uwsm-app is a logging stub.
    _launch: function(id, name) {
      harness.launches = harness.launches.concat([{ id: id, name: name }])
      Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
    }
  }

  PluginShellApi {
    id: shellApi
    pluginId: harness.pluginId
    appLibrary: library
    // Omarchy lets a plugin summon and hide only itself.
    _summon: function(id, payload) {
      if (id !== harness.pluginId) return false
      pluginLoader.item.open(payload)
      return true
    }
    _hide: function(id) {
      if (id !== harness.pluginId) return false
      pluginLoader.item.close()
      return true
    }
  }

  Loader {
    id: pluginLoader
    asynchronous: true
    source: Util.fileUrl(harness.pluginDir + "/Launcher.qml")
    onLoaded: {
      item.omarchyPath = Quickshell.env("OMARCHY_PATH")
      item.shell = shellApi
      item.manifest = Object.assign(JSON.parse(manifestFile.text()), { __sourceDir: harness.pluginDir })
    }
  }

  // ------------------------------------------------------- object lookup

  function childrenOf(object) {
    var out = []
    function add(list) {
      if (!list || typeof list !== "object") return
      for (var i = 0; i < list.length; i++)
        if (list[i] && typeof list[i] === "object" && out.indexOf(list[i]) < 0) out.push(list[i])
    }
    ["data", "children", "resources"].forEach(function(name) { try { add(object[name]) } catch (e) {} })
    try { if (object.contentItem) add([object.contentItem]) } catch (e) {}
    return out
  }

  // Depth-first walk through data, children, resources and contentItem.
  function findAll(root, matches, onlyFirst) {
    var found = []
    var seen = new Set()
    function visit(object) {
      if (!object || seen.has(object) || (onlyFirst && found.length)) return
      seen.add(object)
      var hit = false
      try { hit = matches(object) } catch (e) {}
      if (hit) found.push(object)
      if (hit && onlyFirst) return
      harness.childrenOf(object).forEach(visit)
    }
    visit(root)
    return found
  }

  function window() {
    return harness.findAll(harness.launcher, function(o) { return o.contentItem !== undefined && o.session !== undefined }, true)[0] || null
  }
  function named(name) { return harness.findAll(harness.window(), function(o) { return o.objectName === name }, false) }

  function round(value) { return Math.round(value * 100) / 100 }
  // An item's rectangle in the window, which is also the output's logical pixels.
  function rectOf(item, x, y, width, height) {
    var from = item.mapToItem(null, x || 0, y || 0)
    var to = item.mapToItem(null, (x || 0) + (width === undefined ? item.width : width), (y || 0) + (height === undefined ? item.height : height))
    return { x: round(from.x), y: round(from.y), width: round(to.x - from.x), height: round(to.y - from.y) }
  }

  function plain(value) {
    if (value === undefined || typeof value === "function") return null
    if (value === null || typeof value !== "object") return value
    try { return JSON.parse(JSON.stringify(value)) } catch (e) { return String(value) }
  }

  readonly property var fieldProperties: ["text", "cursorPosition", "selectedText", "activeFocus", "visible", "echoMode", "preeditText"]
  function describe(item, extra) {
    var out = { objectName: item.objectName }
    harness.fieldProperties.concat(extra || []).forEach(function(name) { out[name] = harness.plain(item[name]) })
    if (extra && extra.includes("accessibleName")) out.accessibleName = item.Accessible.name
    try { Object.assign(out, harness.rectOf(item)) } catch (e) {}
    try {
      var caret = item.positionToRectangle(item.cursorPosition)
      out.caret = harness.rectOf(item, caret.x, caret.y, caret.width, caret.height)
    } catch (e) {}
    return out
  }

  // ------------------------------------------------------------- requests

  function state() {
    var w = harness.window()
    if (!w) return { loaded: false, error: "LauncherWindow not found" }
    var list = harness.findAll(w, function(o) { return typeof o.itemAtIndex === "function" && o.model && typeof o.model.get === "function" }, true)[0]
    var rows = []
    for (var i = 0; list && i < list.count; i++) {
      var row = list.model.get(i)
      var item = list.itemAtIndex(i)
      // No rectangle for a row whose middle is scrolled out of sight.
      var middle = item ? item.mapToItem(list, 0, item.height / 2).y : -1
      rows.push({ rowKind: row.rowKind, title: row.title, itemId: row.itemId, typeLabel: row.typeLabel, checked: row.checked, rect: middle >= 0 && middle < list.height ? harness.rectOf(item) : null })
    }
    var panel = harness.findAll(w, function(o) { return o.visibleActions !== undefined && typeof o.activateSelected === "function" }, true)[0]
    var s = w.session, selected = s.selectedRow
    return {
      loaded: true,
      ready: w.backend.ready && !w.backend.loading,
      candidates: w.backend.candidates.length,
      opened: harness.launcher.opened,
      hasKeyboard: w.hasKeyboard,
      contentRevealed: w.contentRevealed,
      screen: w.screen ? { width: w.screen.width, height: w.screen.height } : null,
      window: { width: w.width, height: w.height, devicePixelRatio: w.devicePixelRatio },
      query: s.query,
      view: s.view.kind,
      depth: s.stack.length,
      selectedIndex: s.selectedIndex,
      selected: selected ? { title: selected.title, itemId: selected.itemId, rowKind: selected.rowKind, typeLabel: selected.typeLabel } : null,
      rows: rows,
      searchPending: s.searchPending,
      argFocus: s.argFocus,
      argValues: harness.plain(s.argValues),
      actionPanelOpen: s.popup === "actions",
      dropdownOpen: s.popup === "filter",
      toastPanelOpen: s.popup === "toast",
      aboutOpen: s.popup === "about",
      panel: panel ? { filter: panel.filter, selectedIndex: panel.selectedIndex, actions: panel.visibleActions.map(function(a) { return a.title }) } : null,
      alert: s.alert && s.alert.spec ? s.alert.spec.title : null,
      toast: s.toast ? { style: s.toast.style, title: s.toast.title } : null,
      hud: Array.from(w.backend.children).find(o => typeof o.show === "function" && typeof o.message === "string")?.message,
      queryInput: harness.named("queryInput").map(function(o) { return harness.describe(o) })[0] || null,
      filterInput: harness.named("filterInput").map(function(o) { return harness.describe(o) })[0] || null,
      argumentInputs: harness.named("argumentInput").map(function(o) { return harness.describe(o) }),
      launches: harness.launches
    }
  }

  function answer(request) {
    if (pluginLoader.status === Loader.Error) return { loaded: false, error: "Launcher.qml failed to load" }
    if (!harness.launcher) return { loaded: false }
    switch (request.op) {
      case "state": return harness.state()
      case "otherOverlay": otherOverlay.active = request.show; return true
      case "performAndReopen": {
        // Reopen in the same turn, before the compositor can move focus.
        var w = harness.window()
        w.session.performNth(0)
        var queued = !harness.launcher.opened && w.backend.afterHiding.length === 1
        harness.launcher.show()
        return queued && harness.launcher.opened && !w.backend.afterHiding.length
      }
      case "expireLogbookDraft": {
        var timer = harness.findAll(harness.window().backend.notebook, o => o.interval === 60000 && o.running, true)[0]
        timer.stop()
        timer.triggered()
        return !harness.window().backend.notebook.lastDraft
      }
      case "scriptsIdle": {
        // Check for retained clipboard data without sending it to the client.
        var runners = harness.findAll(harness.window().backend, o => typeof o.queue === "function" && typeof o.cancel === "function", false)
        return runners.length > 0 && runners.every(o => !o.job && !o.next && !o.stdout?.text)
      }
      case "draftReleased": {
        var writers = harness.findAll(harness.window().backend, o => typeof o.edit === "function" && o.snippet !== undefined, false)
        return writers.length === 1 && writers[0].snippet === null
      }
      case "filePreviewReleased": {
        var files = harness.window().backend.featureForView({ kind: "files" })
        return !files.preview.of && !files.preview.detail && !Object.keys(files.shown.files).length
      }
      case "windowListReleased": {
        var windows = harness.window().backend.featureForView({ kind: "windows" })
        return !windows.clients.length && !windows.shown.length && !windows.windowRows.length && !windows.fetching && !windows.waiting
      }
      // Every item with this objectName, with any extra properties asked for.
      case "items": return harness.named(request.name).map(function(o) { return harness.describe(o, request.properties) })
      // Where character `position` of a text field starts, vertically centred.
      case "char": {
        var field = harness.named(request.name)[request.index || 0]
        if (!field) return null
        var at = field.positionToRectangle(request.position)
        var spot = field.mapToItem(null, at.x, at.y + at.height / 2)
        return { x: harness.round(spot.x), y: harness.round(spot.y) }
      }
      // Any LauncherWindow or Session properties by name.
      case "window": {
        var w = harness.window(), out = {}
        request.properties.forEach(function(name) { out[name] = harness.plain(w[name] === undefined ? w.session[name] : w[name]) })
        return out
      }
      case "show": harness.launcher.show(); return harness.launcher.opened
      case "hide": harness.launcher.hide(); return harness.launcher.opened
      case "run": return harness.launcher.run(request.id)
      case "toggleOnly": harness.launcher.toggleOnly(request.filter); return harness.launcher.opened
      case "call": return harness.window().backend.callSync(request.method, request.data === undefined ? null : request.data)
      case "forget": harness.launches = []; return true
      case "quit": Qt.callLater(Qt.quit); return true
    }
    throw new Error("Unknown request " + request.op)
  }

  SocketServer {
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/harness.sock"
    handler: Socket {
      id: connection
      parser: SplitParser {
        onRead: function(line) {
          var reply
          try { reply = harness.answer(JSON.parse(line)) } catch (e) { reply = { error: String(e) } }
          connection.write(JSON.stringify(reply === undefined ? null : reply) + "\n")
          connection.flush()
          connection.connected = false
        }
      }
    }
  }
}
