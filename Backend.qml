import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "core/Paths.js" as Paths
import "core/Hotkeys.js" as Hotkeys
import "core/Schema.js" as Schema
import "services"
import "features"

// Hatchway without its window: the features, what they share, and the methods
// the interface and `hatchway call` go through.
Item {
  id: backend

  readonly property string version: "0.1.4"
  readonly property var paths: Paths.resolve(function(name) { return Quickshell.env(name) })
  readonly property string desktop: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ? "hyprland" : "unknown"
  readonly property double startedAt: Date.now()

  property var appLibrary: null
  property bool launcherOpen: false
  // Whether the launcher window holds the keyboard.
  property bool launcherHasKeyboard: false

  readonly property alias config: configFile.values
  property bool directoriesReady: false
  readonly property bool ready: backend.directoriesReady && settingsStore.loaded && backend.features.every(function(f) { return f.ready })
  readonly property bool loading: backend.features.some(function(f) { return f.loading })
  // Bumped by every change to a stored document.
  property int storeRevision: 0

  // What a view of this kind lists has changed.
  signal rowsChanged(string kind)
  // More to show in its detail pane (Feature.detail).
  signal detailChanged(string kind)
  // Something finished later than the action that started it.
  signal toast(string style, string title)

  // ------------------------------------------------------------- features

  // In the order equally good results show up.
  readonly property var features: [rootSearch, apps, menu, web, openWindows, clipboardHistory, snippets, themes, emoji, calculator, scripts, files, preferences]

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

  readonly property alias root: rootSearch
  readonly property alias candidates: rootSearch.all
  readonly property alias candidatesRevision: rootSearch.revision
  readonly property alias runningApps: apps.running

  // Several features usually change together, at startup most of all.
  function rebuildSoon() { rebuildTimer.restart() }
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
    clipboardWriter.cancelPaste()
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

  function performAction(data) {
    var request = Object.assign({ action: "open", query: "", arguments: {} }, data), feature = backend.featureForRow(request.id)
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
      getActions: function(data) { return backend.featureForRow(data.id).actions(data.id) },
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
  Store { id: settingsStore; host: backend; document: "settings" }

  // Clipboard text goes over stdin, never argv (other users can read argv).
  readonly property alias clipboard: clipboardWriter
  ClipboardWriter {
    id: clipboardWriter
    host: backend
    onFailed: function(message) { backend.toast("failure", message) }
  }

  readonly property alias browser: browserOpener
  BrowserOpener {
    id: browserOpener
    directory: backend.paths.runtime
    onFailed: function(message) { backend.toast("failure", message) }
  }

  function hud(text) { hudService.show(text) }
  Hud { id: hudService }

  // A web address, a file or an app link that was saved or copied earlier.
  // Only a web address may hold text just typed: the rest goes on a command line.
  function openTarget(target) {
    if (/^https?:/i.test(target)) browserOpener.open(target)
    else Util.execArgv(["xdg-open", target.replace(/^~(?=\/|$)/, Quickshell.env("HOME"))])
  }

  readonly property alias windows: windowService
  Windows { id: windowService; host: backend }

  // The desktop's hotkeys, from the help Omarchy shows: `hyprctl binds` can't say
  // what a Lua bind runs. Read a second after each close, so nothing waits for it.
  property string hotkeyRecords: ""
  readonly property var hotkeys: Hotkeys.parse(backend.hotkeyRecords)
  Timer { running: !backend.launcherHasKeyboard; interval: 1000; onTriggered: hotkeysHelp.running = true }
  Process {
    id: hotkeysHelp
    // An older help has no --records and would open instead. The sed adds the app
    // behind each of Omarchy's own launchers.
    command: ["bash", "-c", 'cd "$OMARCHY_PATH/bin" && grep -q -- --records omarchy-menu-keybindings || exit
      omarchy-menu-keybindings --records | sed -E "
        s/\\tlua\\t.*omarchy:panel\\.(\\S+)\\"\\)$/\\texec\\tomarchy-shell shell summon \\1/
        /\\tomarchy-launch-browser$/{p; s/\\S+$/$(omarchy-cmd-default-browser)/}
        /\\tomarchy-launch-terminal$/{p; s/\\S+$/$(xdg-terminal-exec --print-id)/}
        /\\tomarchy-launch-files$/{p; s/\\S+$/$(sed -n "s/.*uwsm-app -- //p" omarchy-launch-files)/}"']
    stdout: StdioCollector { onStreamFinished: if (!backend.launcherHasKeyboard) backend.hotkeyRecords = text }
  }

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
