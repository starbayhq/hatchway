import QtQuick
import Quickshell

// Used only in the disposable test shell. Both launchers run through
// their usual menu entry point, one per process.
Item {
  id: probe
  required property var host
  required property var loader
  // The memory test loads Hatchway into a shell already running Omarchy's menu.
  property var resident: null
  readonly property var menu: loader.active ? loader.item : resident?.item
  readonly property bool stock: host.pluginId === "omarchy.menu" || !loader.active
  property bool applicationsOnly: false
  property var panel: null
  readonly property bool keyboard: !!panel && panel.contentItem.Window.active
  readonly property bool interactive: keyboard && panel.contentRevealed
  property real openMs: 0
  ElapsedTimer { id: opening }
  ElapsedTimer { id: typing }
  onInteractiveChanged: if (interactive) openMs = opening.elapsedNs() / 1e6

  function state() {
    if (!panel) panel = host.findAll(menu, o => o.contentRevealed !== undefined, true)[0] || null
    if (!panel) return { loaded: false }
    const ready = stock ? menu.rowsLoaded && menu.defaultMenuSettled && menu.userMenuSettled : panel.backend.ready && !panel.backend.loading
    return {
      loaded: true, ready: ready, candidates: stock ? menu.defaultMenuItems.length : panel.backend.candidates.length,
      apps: host.apps.length,
      opened: menu.opened, hasKeyboard: keyboard, contentRevealed: panel.contentRevealed,
      scaleReady: stock ? panel.strictReady : panel.contentReady,
      emojiSelected: !stock && panel.session.view.kind === "emoji" && !!panel.session.selectedRow?.title,
      rows: stock ? menu.displayRows.length : panel.session.rows.count, openMs: openMs
    }
  }

  // In the stress run each round uses exactly the same data. Compare the
  // selection and the complete row order outside the timed part of the edit.
  property var orders: ({})
  function query(text, checkOrder) {
    const session = stock ? null : panel.session
    typing.restartNs()
    if (stock) menu.setFilter(text)
    else session.setQuery(text)
    const ms = typing.elapsedNs() / 1e6
    const expected = {
      firefox: stock ? "apps.firefox" : "app:firefox",
      terminal: "app:org.example.Terminal",
      shutdown: stock ? "system.shutdown" : "omarchy:system.shutdown"
    }[text]
    const count = stock ? menu.displayRows.length : session.rows.count
    if (!interactive || !count || (stock ? menu.filterText !== text : session.searchPending || session.rowsQuery !== text))
      throw new Error("No synchronous result for " + text)
    if (expected) {
      let found = false
      for (let i = 0; i < count; i++)
        if ((stock ? menu.displayRows[i] : session.rows.get(i)).itemId === expected) found = true
      if (!found) throw new Error("Missing " + expected)
    }
    if (checkOrder) {
      const ids = [session.selectedRow?.itemId]
      for (let i = 0; i < count; i++) {
        const row = session.rows.get(i)
        if (applicationsOnly && row.rowKind !== "section" && !row.itemId.startsWith("app:"))
          throw new Error("Unexpected result in Applications for " + text)
        ids.push(row.itemId)
      }
      const order = JSON.stringify(ids)
      if (orders[text] && orders[text] !== order) throw new Error("Result order changed for " + text)
      orders[text] = order
    }
    return text ? { queryMs: ms } : {}
  }

  function answer(request) {
    if (loader.status === Loader.Error || resident?.status === Loader.Error) return { error: "Menu failed to load" }
    if (!menu) return { loaded: false }
    switch (request.op) {
      case "state": return state()
      case "load":
        if (!resident || loader.active || menu.opened || keyboard) return false
        panel = null
        loader.active = true
        return true
      case "orders": return orders
      case "applicationsOnly": applicationsOnly = true; return true
      case "show":
      case "emoji":
        openMs = 0
        opening.restartNs()
        if (request.op === "emoji") return menu.launcher.run("builtin:emoji-picker")
        if (applicationsOnly) menu.launcher.showOnly("applications")
        else menu.open("{}")
        return true
      case "hide": menu.close(); return true
      case "query": return query(request.text, request.checkOrder)
    }
  }
}
