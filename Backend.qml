import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "core/Paths.js" as Paths
import "core/Schema.js" as Schema
import "services"
import "features"

// Hatchway without its window: the features, what they share, and the methods
// the interface and `hatchway call` go through.
Item {
  id: backend

  readonly property string version: "0.1.21"
  readonly property var paths: Paths.resolve(function(name) { return Quickshell.env(name) })
  readonly property string desktop: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland" : "unknown"
  readonly property double startedAt: Date.now()

  property var appLibrary: null
  property bool launcherOpen: false
  property string activeView: ""
  // Whether the launcher window holds the keyboard.
  property bool launcherHasKeyboard: false

  readonly property alias config: configFile.values
  readonly property alias configProblem: configFile.problem
  property bool directoriesReady: false
  readonly property bool ready: backend.directoriesReady && settingsStore.loaded && backend.features.every(function(f) { return f.ready })
  readonly property bool loading: backend.features.some(function(f) { return f.loading })

  // What a view of this kind lists has changed.
  signal rowsChanged(string kind)
  // More to show in its detail pane (Feature.detail).
  signal detailChanged(string kind)
  // Something finished later than the action that started it.
  signal toast(string style, string title)

  // ------------------------------------------------------------- features

  // In the order equally good results show up.
  readonly property var features: [rootSearch, apps, menu, web, openWindows, clipboardHistory, snippets, themes, emoji, calculator, scripts, files, preferences, logbook]

  RootFeature { id: rootSearch; host: backend }
  AppsFeature { id: apps; host: backend; library: backend.appLibrary }
  MenuFeature { id: menu; host: backend }
  WebFeature { id: web; host: backend }
  WindowsFeature { id: openWindows; host: backend }
  ClipboardFeature { id: clipboardHistory; host: backend }
  SnippetsFeature { id: snippets; host: backend }
  ThemesFeature { id: themes; host: backend }
  EmojiFeature { id: emoji; host: backend }
  CalculatorFeature { id: calculator; host: backend }
  ScriptsFeature { id: scripts; host: backend }
  FilesFeature { id: files; host: backend }
  SettingsFeature { id: preferences; host: backend; currencyNames: calculator.currencyNames }
  LogbookFeature { id: logbook; host: backend }

  readonly property alias root: rootSearch
  readonly property alias settingsView: preferences
  readonly property alias notebook: logbook
  readonly property alias candidates: rootSearch.all
  readonly property alias candidatesRevision: rootSearch.revision
  readonly property alias runningApps: apps.running

  // Several features usually change together, at startup most of all.
  function rebuildSoon() { rebuildTimer.restart() }
  function rebuildNow() { rebuildTimer.stop(); rootSearch.rebuild() }
  Timer { id: rebuildTimer; interval: 30; onTriggered: rootSearch.rebuild() }

  function featureForView(view) {
    var kind = view && view.kind || "root"
    var feature = backend.features.filter(function(f) { return f.kinds.indexOf(kind) >= 0 })[0]
    if (!feature) throw new Error("Unknown view " + kind)
    return feature
  }
  function featureForRow(id) {
    return backend.features.filter(function(f) { return f.prefixes.some(function(p) { return id.indexOf(p) === 0 }) })[0] || rootSearch
  }

  function viewSpec(view) { return backend.featureForView(view).viewSpec(view) }
  function entering(view) { backend.featureForView(view).entering(view) }
  // The launcher opened, on this view.
  function opened(view) {
    hiddenTimeout.stop()
    backend.afterHiding = []
    windowService.opened()
    clipboardWriter.opened()
    backend.features.forEach(function(f) { f.opened() })
    backend.entering(view)
  }

  // callback({ok, data | error}); data is the view's sections.
  function search(request, callback) {
    try {
      backend.featureForView(request.view).search(request, function(sections) { callback({ ok: true, data: sections }) })
    } catch (e) { callback({ ok: false, error: e.message }) }
  }
  function cancelSearch() { backend.features.forEach(function(f) { f.cancelSearch() }) }

  function actionsFor(id) {
    var feature = backend.featureForRow(id), actions = feature.actions(id)
    var target = feature.settingsTarget(id)
    if (target) actions = actions.concat([{ id: "open-settings", title: preferences.titleFor(target), section: "configure", icon: "settings" }])
    return actions
  }

  function performAction(data) {
    var request = Object.assign({ action: "open", query: "", arguments: {} }, data), feature = backend.featureForRow(request.id)
    // A panel or question can still show a command disabled elsewhere.
    // Explicit hotkeys and CLI calls have no displayed row.
    if (feature === rootSearch && request.targetKey !== undefined && !rootSearch.isOn(request.id))
      throw new Error("This command is disabled")
    if (request.action === "open-settings") return preferences.openTarget(feature.settingsTarget(request.id))
    request.rawQuery = request.query
    request.query = request.query.trim()
    // Commands that can't be undone come back as a question unless confirmed.
    var confirm = request.confirmed ? null : feature.confirmation(request.action, request.id, request)
    return confirm ? { confirm: confirm } : feature.perform(request.action, request.id, request)
  }

  // ------------------------------------------------------------- methods

  readonly property var methods: ({})
  function register(namespace, functions) { for (var name in functions) backend.methods[namespace + "." + name] = functions[name] }
  // {ok, data | error}; it never throws.
  function callSync(method, data) {
    if (!backend.methods[method]) return { ok: false, error: "Unknown method " + method }
    try {
      var result = backend.methods[method](data)
      return { ok: true, data: result === undefined ? null : result }
    } catch (e) { return { ok: false, error: e.message } }
  }

  Component.onCompleted: {
    backend.register("system", {
      info: function() {
        return {
          version: backend.version,
          desktop: backend.desktop,
          ready: backend.ready,
          uptimeMs: Date.now() - backend.startedAt,
          candidates: backend.candidates.length,
          appLibrary: !!backend.appLibrary,
          methods: Object.keys(backend.methods).sort()
        }
      },
      getPaths: function() { return backend.paths }
    })

    backend.register("rootSearch", {
      // Without the answers that come later, those of a search through files.
      search: function(data) { return backend.featureForView(data.view).sections(Object.assign({ query: "", filter: "all" }, data)) },
      getActions: function(data) { return backend.actionsFor(data.id) },
      getItemInfo: function(data) { return backend.featureForRow(data.id).about(data.id, data) },
      getDetail: function(data) { return backend.featureForRow(data.id).detail(data.id) },
      performAction: function(data) { return backend.performAction(data) },
      submit: function(data) { return backend.featureForView(data.view).submit(data.view, data.text) },
      getSearchHistory: function() { return rootSearch.frecency.loaded ? rootSearch.frecency.doc.searchHistory : [] }
    })
    mkdirs.running = true
  }

  // ---------------------------------------------- what the features share

  readonly property alias settings: settingsStore
  // Enabling a built-in command can also replace one in Omarchy's menu.
  Store { id: settingsStore; host: backend; document: "settings"; onReloaded: backend.rebuildSoon() }

  // Clipboard text goes over stdin, never argv (other users can read argv).
  readonly property alias clipboard: clipboardWriter
  ClipboardWriter { id: clipboardWriter; host: backend }

  readonly property alias browser: browserOpener
  BrowserOpener {
    id: browserOpener
    directory: backend.paths.runtime
    // This opening already closed Hatchway. A late failure must not
    // replace an Undo in a newly opened launcher.
    onFailed: function(message) { backend.hud(message, "failure") }
  }

  function hud(text, style) { hudService.show(text, style) }
  Hud { id: hudService }

  // A web address, a file or an app link that was saved or copied earlier.
  // Only a web address may hold text just typed: the rest goes on a command line.
  function openTarget(target) {
    if (/^https?:/i.test(target)) browserOpener.open(target)
    else Util.execArgv(["xdg-open", target.replace(/^~(?=\/|$)/, Quickshell.env("HOME"))])
  }

  readonly property alias windows: windowService
  Windows { id: windowService; host: backend }

  DesktopHotkeys { id: desktopKeys; host: backend }
  readonly property alias hotkeys: desktopKeys.hotkeys

  function appFor(windowClass) { return apps.appFor(windowClass) }

  // The focused app: the source of a copy, and where a paste lands.
  function activeApp() {
    var appId = windowService.front ? String(windowService.front.appId || "") : ""
    return appId ? { appId: appId, name: apps.appFor(appId).name } : null
  }

  // Runs something once the launcher is off the screen: a screenshot must not
  // catch it, and Hyprland refuses to focus a window while the launcher holds the
  // keyboard, then returns to the one you were in when it lets go. The surface
  // stays mapped, so letting go is the moment to wait for; the timer covers one
  // that is never reported. Opening the launcher again drops what still waits.
  property var afterHiding: []
  function whenHidden(run) {
    if (!backend.launcherHasKeyboard) { run(); return }
    backend.afterHiding = backend.afterHiding.concat([run])
    hiddenTimeout.restart()
  }
  // One of Omarchy's own commands.
  function runWhenHidden(command) { backend.whenHidden(function() { Util.execDetached(command) }) }
  function runAfterHiding() {
    hiddenTimeout.stop()
    var waiting = backend.afterHiding
    backend.afterHiding = []
    waiting.forEach(function(run) { run() })
  }
  onLauncherHasKeyboardChanged: {
    if (backend.launcherHasKeyboard) backend.afterHiding = []
    else backend.runAfterHiding()
  }
  Timer { id: hiddenTimeout; interval: 500; onTriggered: backend.runAfterHiding() }

  Process {
    id: mkdirs
    command: Paths.setupArgv(backend.paths, Object.keys(Schema.documents).map(function(name) { return Schema.documents[name].file }))
    onExited: function(exitCode) {
      if (exitCode !== 0) console.error("[hatchway] could not create or protect its directories")
      backend.directoriesReady = true
    }
  }

  function saveConfig(key, value) { configFile.set(key, value) }
  ConfigFile {
    id: configFile
    path: backend.directoriesReady ? backend.paths.configFile : ""
  }
}
