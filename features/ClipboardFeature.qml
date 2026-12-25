import QtQuick
import Quickshell
import "../services"
import "../core/ClipboardHistory.js" as ClipboardHistory
import "../core/RootSearch.js" as RootSearch

// Clipboard History: what was copied, ready to paste again.
Feature {
  id: history

  readonly property var config: history.host.config
  onConfigChanged: history.prune()
  kinds: ["clipboard"]
  hotkey: "clipboard"
  prefixes: ["clipboard:"]
  candidates: [RootSearch.command({
    id: "builtin:clipboard-history", title: "Clipboard History", glyph: "\uf0ea",   // nf-fa-clipboard
    keywords: ["clipboard manager", "history", "paste", "copy", "copied", "pasteboard", "clear clipboard"]
  })]
  supersedes: history.config.clipboardHistory ? ["omarchy:trigger.clipboard-history"] : []
  view: ({
    layout: "split", placeholder: "Type to filter entries…", filters: ClipboardHistory.FILTERS,
    empty: {
      glyph: "\uf0ea",
      title: history.config.clipboardHistory ? "No Clipboard Entries" : "Clipboard History Is Off",
      message: history.config.clipboardHistory ? "Copy something and it shows up here." : "Turn on Record Copies in Settings to keep what you copy.",
      noMatchTitle: "No Matching Entries", noMatchMessage: "Nothing in your clipboard history matches your search.",
      showAll: "Show All Types", filterMessage: "Nothing of this type is in your clipboard history.", filterNoMatchMessage: "What you’re looking for may be another type."
    }
  })

  readonly property var entries: store.loaded ? store.doc.entries : []
  function opened() { history.prune() }
  function sections(request) { return ClipboardHistory.sections(history.entries, request.query, request.filter, Date.now(), RootSearch.relativeTime) }

  function entryFor(id) {
    var entry = history.entries.find((e) => "clipboard:" + e.id === id && !e.deletedAt)
    if (!entry) throw new Error("No such clipboard entry")
    return entry
  }

  function actions(id) { return ClipboardHistory.actionsFor(history.entryFor(id), history.host.activeApp()?.name) }
  function detail(id) { return ClipboardHistory.detail(history.entryFor(id)) }
  function about(id) { return history.detail(id).info }
  function confirmation(action) {
    return action === "delete-all-entries" ? {
      title: "Delete All Entries", message: "This removes every unpinned entry from Clipboard History. Pinned entries are kept.", primary: "Delete All", destructive: true
    } : null
  }

  function perform(action, id) {
    if (action === "delete-all-entries") {
      history.update((entries) => entries.filter(ClipboardHistory.isPinned))
      return { toast: { style: "success", title: "History cleared" } }
    }
    var e = history.entryFor(id)
    switch (action) {
      case "open":
      case "paste":
        history.write(e, true)
        return { close: true }
      case "copy":
        history.write(e, false)
        return { close: true, hud: "Copied to Clipboard" }
      case "open-link":
        history.host.openTarget(ClipboardHistory.filePaths(e.text)[0] || ClipboardHistory.linkOf(e))
        return { close: true }
      case "save-snippet": return { push: { kind: "snippet", title: "Save as Snippet", snippet: { text: e.text } } }
      case "pin":
      case "unpin":
        history.update((entries) => ClipboardHistory.setPinned(entries, e.id, action === "pin"))
        return { toast: { style: "success", title: action === "pin" ? "Pinned" : "Unpinned" } }
      case "delete-entry":
        history.update((entries) => ClipboardHistory.setDeleted(entries, e.id, Date.now()))
        return { toast: { style: "success", title: "Entry deleted", actions: [
          { id: "undo", title: "Undo", done: "Entry restored", run: () => history.update((entries) => ClipboardHistory.setDeleted(entries, e.id, null)) }
        ] } }
    }
    throw new Error("Unknown action " + action)
  }

  // ------------------------------------------------------------- the store

  // Applies change(entries) → entries, then retention, and deletes the files
  // no entry uses any more.
  function update(change) { history.changed(change, store.update) }
  // The same for what nobody asked for. False if it couldn't be saved.
  function note(change) { return history.changed(change, store.note) }
  function changed(change, save) {
    var before = history.entries
    if (save(function(doc) { doc.entries = history.pruned(change(doc.entries)).entries }) === false) return false
    history.deleteFiles(ClipboardHistory.orphanedPaths(before, history.entries))
    history.host.rowsChanged("clipboard")
    return true
  }
  function pruned(entries) { return ClipboardHistory.prune(entries, Date.now(), history.config.clipboardHistoryDuration) }
  function prune() { if (!store.readOnly && history.pruned(history.entries).removed.length) history.note((entries) => entries) }
  // Until the deleted ones are off the disk too.
  Timer { running: history.entries.some((e) => e.deletedAt); interval: 10000; repeat: true; onTriggered: history.prune() }

  // Only files inside our clipboard directory, whatever the store says.
  function deleteFiles(paths) {
    var dir = history.host.paths.clipboard + "/"
    var mine = paths.filter((p) => p.startsWith(dir) && !p.includes("/.."))
    if (mine.length) Quickshell.execDetached(["rm", "-f", "--"].concat(mine))
  }

  // ---------------------------------------------------- copying and pasting

  // Our own write from the history comes back through the watcher; it moves
  // the entry up without counting as a new copy.
  property string writtenHash: ""
  property double writtenAt: 0

  // Puts an entry back on the clipboard, pasting it into the focused app if asked.
  function write(e, paste) {
    history.writtenHash = e.hash
    history.writtenAt = Date.now()
    var clipboard = history.host.clipboard
    if (e.path) clipboard.copyFile(e.path, e.mime, paste)
    else if (paste) clipboard.paste(e.text, e.mime)
    else clipboard.copy(e.text, e.mime)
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
    if (copy) history.save(copy, true)
  }
  function record(copy, wanted) {
    history.release()
    if (history.pasting && copy.hash === history.writtenHash) history.held = copy
    else history.save(copy, wanted)
  }
  function save(copy, wanted) {
    var now = Date.now()
    var own = copy.hash === history.writtenHash && now - history.writtenAt < 5000
    if (wanted && (copy.path || copy.text.trim())) history.note((entries) => ClipboardHistory.add(entries, copy, now, own))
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
    // Later, since `entries` doesn't have them yet.
    onLoadedChanged: Qt.callLater(history.prune)
  }
}
