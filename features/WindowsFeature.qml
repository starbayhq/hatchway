import QtQuick
import "../core/Matcher.js" as Matcher
import "../core/Ranker.js" as Ranker
import "../core/RootSearch.js" as RootSearch
import "../core/Windows.js" as Windows

// Switch Windows: every open window, the one used before this one first.
Feature {
  id: windows

  kinds: ["windows"]
  hotkey: "windows"
  prefixes: [Windows.PREFIX]
  candidates: [RootSearch.command({
    id: "builtin:switch-windows", title: "Switch Windows", glyph: "\uf2d2",   // nf-fa-window_restore
    keywords: ["window", "app switcher", "windows switch", "alt tab", "workspace", "close window", "quit app",
      "move to workspace", "bring window", "restore minimized window", "fullscreen", "copy window title"]
  })]
  view: ({
    layout: "list", placeholder: "Search windows…", restoreById: true, clearOnHide: true,
    searchError: windows.searchError,
    empty: {
      glyph: "\uf2d2", title: "No Open Windows", retry: windows.retry,
      message: windows.searchError ? "Press Enter to ask Hyprland again." : "Open an app and its windows show up here.",
      noMatchTitle: "No Matching Windows", noMatchMessage: "Try a window title, app or workspace."
    }
  })

  // As of the last look, which only holds while the launcher is open.
  readonly property bool browsing: windows.host.activeView === "windows"
  property var clients: []
  property var shown: []
  readonly property var windowRows: Windows.candidates(windows.clients, windows.host.appFor)
  property bool fresh: false
  property string searchError: ""
  property var fetching: null
  property var waiting: null
  onBrowsingChanged: if (!windows.browsing) {
    if (windows.fetching) windows.host.windows.forget(windows.fetching)
    windows.fetching = windows.waiting = null
    Matcher.forget(windows.windowRows)
    windows.shown = windows.clients = []
    windows.fresh = false
    windows.searchError = ""
  }
  Connections {
    target: windows.host.windows
    function onChanged() { if (windows.browsing && windows.fresh) windows.refresh() }
  }

  function retry() {
    windows.fresh = false
    windows.host.rowsChanged("windows")
  }
  function refresh() {
    if (windows.fetching) return
    windows.fetching = function(list, valid, timedOut) {
      windows.fetching = null
      Matcher.forget(windows.windowRows)
      windows.clients = list
      windows.searchError = valid ? "" : timedOut ? "Window List Timed Out" : "Couldn’t Read Windows"
      windows.fresh = true
      var next = windows.waiting
      windows.waiting = null
      if (next) windows.search(next.request, next.callback)
      else windows.host.rowsChanged("windows")
    }
    windows.host.windows.list(windows.fetching, true)
  }

  function cancelSearch() { windows.waiting = null }
  function search(request, callback) {
    if (windows.fresh) {
      windows.shown = windows.clients
      callback(windows.sections(request))
      return
    }
    windows.waiting = { request: request, callback: callback }
    windows.refresh()
  }
  function sections(request) {
    var rows = windows.windowRows
    var query = request.query.trim()
    if (query) rows = Ranker.rank(rows, query, { hits: Matcher.hits(rows, query) })
    return rows.length ? [{ id: "windows", title: "", rows: rows }] : []
  }

  function clientFor(id, request) {
    function matches(c) {
      return Windows.PREFIX + c.address === id && (request?.targetKey === undefined || request.targetKey === Windows.targetKey(c))
    }
    var client = windows.clients.find(matches)
    // A panel can hold the previous title and fullscreen action. Verify
    // the window still exists, then honor the row the user actually saw.
    if (client && request?.targetKey !== undefined && windows.shown !== windows.clients) client = windows.shown.find(matches)
    if (!client) throw new Error("That window is no longer open")
    return client
  }
  function siblingsOf(client) { return client.class ? windows.clients.filter((c) => c.class === client.class) : [] }

  function actions(id) {
    var client = windows.clientFor(id)
    return Windows.actionsFor(client, windows.host.appFor(client.class).name, windows.siblingsOf(client).length)
  }
  function about(id) {
    var client = windows.clientFor(id)
    return Windows.about(client, windows.host.appFor(client.class).name)
  }
  function confirmation(action, id, request) {
    if (action !== "close-all") return null
    var client = windows.clientFor(id, request), name = windows.host.appFor(client.class).name
    var targets = windows.siblingsOf(client).map(Windows.targetKey)
    return { title: "Close All Windows", message: "This closes the " + targets.length + " open windows of " + name + ".", primary: "Close All", destructive: true, targets: targets }
  }

  function perform(action, id, request) {
    var client = windows.clientFor(id, request), service = windows.host.windows
    switch (action) {
      case "open": case "bring": case "fullscreen": case "restore":
        var from = action === "restore" ? Windows.minimizedFrom(client) : ""
        if (action === "restore" && !from) throw new Error("Original workspace unavailable")
        service.switchTo(client.address, {
          targetKey: Windows.targetKey(client), bring: action === "bring", restoreTo: from,
          fullscreen: action === "fullscreen" ? (client.fullscreen >= 2 ? "unset" : "set") : ""
        })
        return { close: true }
      case "copy-title":
        if (!client.title) throw new Error("This window has no title")
        windows.host.clipboard.copy(client.title)
        return { close: true }
      // The list follows once the window is really gone: it may ask to save first.
      case "close-window": service.close([Windows.targetKey(client)]); return {}
      case "close-all":
        // A window opened while the question was up was never confirmed.
        var siblings = windows.siblingsOf(client).map(Windows.targetKey)
        var targets = request.confirmation?.targets
        service.close(targets ? siblings.filter((key) => targets.includes(key)) : siblings)
        return {}
    }
    throw new Error("Unknown action " + action)
  }
}
