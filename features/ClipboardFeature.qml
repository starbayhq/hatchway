import QtQuick
import Quickshell
import "../services"
import "../core/ClipboardHistory.js" as ClipboardHistory
import "../core/RootSearch.js" as RootSearch
import "../core/Web.js" as Web

// Clipboard History: what was copied, ready to paste again.
Feature {
  id: history

  readonly property var config: history.host.config
  onConfigChanged: history.prune()
  kinds: ["clipboard", "clipboard-name"]
  hotkey: "clipboard"
  function settingsTarget(id) { return "Clipboard History" }
  prefixes: ["clipboard:"]
  candidates: [RootSearch.command({
    id: "builtin:clipboard-history", title: "Clipboard History", glyph: "\uf0ea",   // nf-fa-clipboard
    keywords: ["clipboard manager", "history", "paste", "copy", "copied", "pasteboard", "clear clipboard"]
  })]
  supersedes: history.config.clipboardHistory ? ["omarchy:trigger.clipboard-history"] : []
  view: ({
    layout: "split", placeholder: "Type to filter entries…", filters: ClipboardHistory.FILTERS, restoreById: true,
    empty: {
      glyph: "\uf0ea",
      title: history.config.clipboardHistory ? "No Clipboard Entries" : "Clipboard History Is Off",
      message: history.config.clipboardHistory ? "Copy something to see it here. Ctrl+, opens Settings." : "Press Ctrl+, and turn on Record Copies in Settings.",
      noMatchTitle: "No Matching Entries", noMatchMessage: "Nothing in your clipboard history matches your search.",
      showAll: "Show All Types", filterMessage: "No entries match this filter.", filterNoMatchMessage: "Try searching all types."
    }
  })

  function viewSpec(view) {
    if (view.kind === "clipboard") return history.view
    return {
      layout: "prompt", placeholder: "Name this entry…", submitTitle: "Save Name",
      empty: { glyph: "\uf0ea", title: view.title, message: "Search by name or content. Leave the name blank to restore the original title." }
    }
  }

  function submit(view, text) {
    var e = history.entryFor(view.entryId), name = text.trim()
    if (e.createdAt !== view.createdAt || (e.name || "") !== view.value)
      throw new Error("Entry changed. Select it again.")
    if (name === view.value) return { pop: true }
    history.update((entries) => ClipboardHistory.rename(entries, e.id, name))
    if (!history.entries.some(item => item.id === e.id)) throw new Error("This clipboard entry expired")
    return { pop: true, toast: { style: "success", title: name ? "Entry renamed" : "Original title restored" } }
  }

  readonly property var entries: store.loaded ? store.doc.entries : []
  // Forget the search on close or as soon as the history changes.
  readonly property var searchCache: history.host.launcherOpen ? ({ entries: history.entries, titles: [], paths: [] }) : null
  function opened() { pathReader.cancel(); history.prune() }
  function sections(request) {
    return ClipboardHistory.sections(history.entries, request.query, request.filter, Date.now(), RootSearch.relativeTime, history.searchCache)
  }

  function entryFor(id) {
    var entry = history.entries.find((e) => "clipboard:" + e.id === id && !e.deletedAt)
    if (!entry) throw new Error("No such clipboard entry")
    return entry
  }

  function excludableApp(entry) {
    var app = entry.source?.appId
    return typeof app === "string" && app.trim() && !ClipboardHistory.isDisabledSource(entry.source, history.config.clipboardDisabledApplications) ? app : ""
  }
  function actions(id) {
    var notebook = history.host.notebook, entry = history.entryFor(id), app = history.excludableApp(entry)
    var list = ClipboardHistory.actionsFor(entry, history.host.activeApp()?.name, notebook.rowId, notebook.origin, Web, history.entries)
    if (app) list.push({ id: "exclude-app:" + app, title: "Exclude App from Clipboard History", subtitle: entry.source.name || app, section: "configure", icon: "disable" })
    return list
  }
  function detail(id) { return ClipboardHistory.detail(history.entryFor(id)) }
  function about(id) { return history.detail(id).info }
  function confirmation(action) {
    if (action !== "delete-all-entries") return null
    var targets = Object.create(null)
    history.entries.forEach((e) => { if (!ClipboardHistory.isPinned(e)) targets[e.id] = e.updatedAt })
    return {
      title: "Delete All Entries", message: "This removes every unpinned entry from Clipboard History. Pinned entries are kept.", primary: "Delete All", destructive: true, targets: targets
    }
  }

  function perform(action, id, request) {
    if (action === "delete-all-entries") {
      // The same content copied again has the same id, but a new time.
      var targets = request.confirmation?.targets
      history.update((entries) => entries.filter((e) => ClipboardHistory.isPinned(e) || (targets && targets[e.id] !== e.updatedAt)))
      return { toast: { style: "success", title: "History cleared" } }
    }
    var e = history.entryFor(id)
    if (action.startsWith("pin-earlier:") || action.startsWith("pin-later:")) {
      history.update((entries) => ClipboardHistory.movePin(entries, e.id, action))
      return { toast: { style: "success", title: "Pin moved" } }
    }
    if (action.startsWith("logbook:") && ClipboardHistory.canShare(e))
      return history.host.notebook.perform("open", action, { rawQuery: e.text })
    if (action.startsWith("exclude-app:")) {
      // Another app may have copied the same text while the panel was open.
      var app = history.excludableApp(e), key = "clipboardDisabledApplications"
      if (!app || action !== "exclude-app:" + app) throw new Error("The source app changed or is already private")
      history.host.saveConfig(key, history.config[key].concat([app]))
      return { toast: { style: "success", title: (e.source.name || app) + " added to Private Apps", actions: [
        { id: "undo", title: "Undo", done: "Removed from Private Apps", run: () => history.host.saveConfig(key, history.config[key].filter((id) => id !== app)) }
      ] } }
    }
    switch (action) {
      case "open":
      case "paste":
      case "copy":
        history.host.clipboard.copyEntry(e, action !== "copy")
        return { close: true }
      case "copy-path":
        if (!e.categories.includes("file")) throw new Error("Select a file first")
        if (e.path) pathReader.queue({ script: 'exec cat -- "$1"', parameters: [e.path], timeout: 2, done: history.copyPaths })
        else history.copyPaths(e.text, 0)
        return { close: true }
      case "open-link":
      case "open-private":
        var target = action === "open-link" && e.categories.includes("file") ? ClipboardHistory.filePaths(e.text)[0] : ClipboardHistory.linkOf(e, Web)
        if (!target) throw new Error("Select a file or a complete web address")
        if (action === "open-private") history.host.browser.open(target, true)
        else history.host.openTarget(target)
        return { close: true }
      case "save-snippet": return { push: { kind: "snippet", title: "Save as Snippet", snippet: { text: e.text } } }
      case "save-quicklink":
        return Web.quicklinkPrompt(ClipboardHistory.linkOf(e, Web))
      case "rename":
        return { push: { kind: "clipboard-name", title: "Rename Entry", entryId: id, createdAt: e.createdAt, value: e.name || "" } }
      case "pin":
      case "unpin":
        history.update((entries) => ClipboardHistory.setPinned(entries, e.id, action === "pin"), e.id)
        return { toast: { style: "success", title: action === "pin" ? "Pinned" : "Unpinned" } }
      case "delete-entry":
        history.update((entries) => ClipboardHistory.setDeleted(entries, e.id, Date.now()))
        return { toast: { style: "success", title: "Entry deleted", actions: [
          { id: "undo", title: "Undo", done: "Entry restored", run: () => history.update((entries) => ClipboardHistory.setDeleted(entries, e.id, null), e.id) }
        ] } }
    }
    throw new Error("Unknown action " + action)
  }

  // ------------------------------------------------------------- the store

  // Applies change(entries) → entries, then retention, and deletes the files
  // no entry uses any more.
  function update(change, restoreId) { history.changed(change, store.update, restoreId) }
  // The same for what nobody asked for. False if it couldn't be saved.
  function note(change) { return history.changed(change, store.note) }
  function changed(change, save, restoreId) {
    var before = history.entries
    if (save(function(doc) { doc.entries = history.pruned(change(doc.entries), restoreId).entries }) === false) return false
    history.deleteFiles(ClipboardHistory.orphanedPaths(before, history.entries))
    history.host.rowsChanged("clipboard")
    return true
  }
  function pruned(entries, restoreId) { return ClipboardHistory.prune(entries, Date.now(), history.config.clipboardHistoryDuration, restoreId) }
  function prune() {
    if (store.readOnly || !history.pruned(history.entries).removed.length) return true
    return history.note((entries) => entries)
  }

  // Wake once when the first Undo expires. Restoring or copying the entry
  // again can move that deadline or cancel it altogether.
  readonly property double deleteAt: store.readOnly ? Infinity : ClipboardHistory.nextDeletion(history.entries)
  onDeleteAtChanged: cleanup.schedule()
  Timer {
    id: cleanup
    function schedule() {
      cleanup.stop()
      if (!isFinite(history.deleteAt)) return
      cleanup.interval = Math.min(2147483647, Math.max(1, history.deleteAt - Date.now()))
      cleanup.start()
    }
    onTriggered: {
      if (Date.now() < history.deleteAt) cleanup.schedule()
      else if (!history.prune()) { cleanup.interval = 10000; cleanup.restart() }
    }
  }

  // Only files inside our clipboard directory, whatever the store says.
  function deleteFiles(paths) {
    var dir = history.host.paths.clipboard + "/"
    var mine = paths.filter((p) => p.startsWith(dir) && !p.includes("/.."))
    if (mine.length) Quickshell.execDetached(["rm", "-f", "--"].concat(mine))
  }

  // ---------------------------------------------------- copying and pasting

  // A long file list has only its first few paths in the preview.
  Script { id: pathReader }
  function copyPaths(text, code) {
    var paths = code ? [] : ClipboardHistory.filePaths(text)
    if (!paths.length) history.host.toast("failure", "Could not read file paths")
    else history.host.clipboard.copy(paths.join("\n"))
  }

  // Whether you are in an app whose copies aren't recorded. We hear of a copy a
  // moment late and a password manager may close as it copies, so for half a
  // second after you left one nothing is recorded.
  readonly property var app: history.host.activeApp()
  readonly property bool secret: ClipboardHistory.isDisabledSource(history.app, history.config.clipboardDisabledApplications)
  property double secretUntil: 0
  onSecretChanged: if (!secret) history.secretUntil = Date.now() + 500
  function source() { return !history.secret && Date.now() > history.secretUntil && history.app }

  // Saving a long history keeps the shell busy, so the paste of an entry goes
  // before moving it up.
  property var held: null
  readonly property bool pasting: !!history.host.clipboard.pasting
  onPastingChanged: if (!history.pasting) history.release()
  function release() {
    var copy = history.held
    history.held = null
    if (copy) history.save(copy, true, true)
  }
  function record(copy, wanted) {
    history.release()
    var own = history.host.clipboard.takeEcho(copy.hash)
    if (own && wanted && history.pasting) history.held = copy
    else history.save(copy, wanted, own)
  }
  function save(copy, wanted, own) {
    var now = Date.now()
    if (wanted && (copy.path || copy.text.trim())) history.note((entries) => ClipboardHistory.add(entries, copy, now, own, Web))
    if (!history.entries.some((e) => e.path === copy.path)) history.deleteFiles([copy.path])
  }

  ClipboardWatcher {
    directory: history.host.directoriesReady && store.loaded ? history.host.paths.clipboard : ""
    staging: history.host.paths.runtime
    enabled: history.config.clipboardHistory && !store.readOnly
    source: history.source
    record: history.record
  }

  Store {
    id: store
    host: history.host
    document: "clipboard"
    // changed() replaces the list and every edited entry. Unchanged entries
    // can be shared with the last successful save, even if this write fails.
    copyDocument: (doc) => Object.assign({}, doc)
    onReloaded: history.host.rowsChanged("clipboard")
    // Later, since `entries` doesn't have them yet.
    onLoadedChanged: Qt.callLater(history.prune)
  }
}
