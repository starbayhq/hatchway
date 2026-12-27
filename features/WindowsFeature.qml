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
    keywords: ["window", "app switcher", "windows switch", "alt tab", "workspace", "close window", "quit app"]
  })]
  view: ({
    layout: "list", placeholder: "Search windows…",
    empty: {
      glyph: "\uf2d2", title: "No Open Windows", message: "Open an app and its windows show up here.",
      noMatchTitle: "No Matching Windows", noMatchMessage: "No open window has that title or app."
    }
  })

  // As of the last look, which only holds while the launcher is open.
  property var clients: []
  property bool fresh: false
  property bool fetching: false
  property var waiting: null
  function opened() {
    windows.fresh = false
    windows.fetching = false
  }
  Connections {
    target: windows.host.windows
    function onChanged() { if (windows.host.launcherOpen && windows.fresh) windows.refresh() }
  }

  function refresh() {
    if (windows.fetching) return
    windows.fetching = true
    windows.host.windows.list(function(list) {
      windows.fetching = false
      windows.clients = list
      windows.fresh = true
      var next = windows.waiting
      windows.waiting = null
      if (next) next.callback(windows.sections(next.request))
      else windows.host.rowsChanged("windows")
    })
  }

  function cancelSearch() { windows.waiting = null }
  function search(request, callback) {
    if (windows.fresh) { callback(windows.sections(request)); return }
    windows.waiting = { request: request, callback: callback }
    windows.refresh()
  }
  function sections(request) {
    var rows = Windows.candidates(windows.clients, windows.host.appFor)
    var query = request.query.trim()
    if (query) rows = Ranker.rank(rows, query, { hits: Matcher.hits(rows, query, true) })
    return rows.length ? [{ id: "windows", title: "", rows: rows }] : []
  }

  function clientFor(id) {
    var client = windows.clients.find((c) => Windows.PREFIX + c.address === id)
    if (!client) throw new Error("This window is gone")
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
  function confirmation(action, id) {
    if (action !== "close-all") return null
    var client = windows.clientFor(id), name = windows.host.appFor(client.class).name
    var targets = windows.siblingsOf(client).map((c) => c.address)
    return { title: "Close All Windows", message: "This closes the " + targets.length + " open windows of " + name + ".", primary: "Close All", destructive: true, targets: targets }
  }

  function perform(action, id, request) {
    var client = windows.clientFor(id), service = windows.host.windows
    switch (action) {
      case "open": service.switchTo(client.address, { bring: Windows.isMinimized(client) }); return { close: true }
      case "bring": service.switchTo(client.address, { bring: true }); return { close: true }
      case "fullscreen": service.switchTo(client.address, { bring: Windows.isMinimized(client), fullscreen: true }); return { close: true }
      // The list follows once the window is really gone: it may ask to save first.
      case "close-window": service.close(client.address); return {}
      case "close-all":
        // A window opened while the question was up was never confirmed.
        var targets = request.confirmation?.targets
        windows.siblingsOf(client).forEach((c) => { if (!targets || targets.includes(c.address)) service.close(c.address) })
        return {}
    }
    throw new Error("Unknown action " + action)
  }
}
