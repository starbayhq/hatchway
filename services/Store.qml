import QtQuick
import Quickshell.Io
import "../core/Schema.js" as Schema

// One of Hatchway's own files (Schema.documents), by name. A change is written
// at once, the whole file in one step, which takes a millisecond, or up to 80
// for the longest clipboard history. A file that can't be read, or that a later
// build wrote, is never written over.
Item {
  id: store

  required property var host
  required property string document
  readonly property string name: Schema.documents[store.document].file
  readonly property string path: store.host.paths.db + "/" + store.name

  property var doc: null
  property var copyDocument: Schema.copy
  property int revision: 0
  onDocChanged: store.revision++
  // Initial read or a change made outside Hatchway. The owning feature
  // knows which views need to pick up the new document.
  signal reloaded()
  property bool loaded: false
  property bool readOnly: false
  // What the file holds, as far as we know.
  property string written: ""
  property bool wrote: false

  function update(change) {
    if (!store.loaded || store.readOnly) throw new Error("Not saved: " + store.name + " can’t be changed right now")
    var next = store.copyDocument(store.doc), old = store.written
    change(next)
    store.written = JSON.stringify(next, null, 2) + "\n"
    if (store.written !== old) {
      store.wrote = false
      file.setText(store.written)
      if (!store.wrote) {
        store.written = old
        // Or it takes the same text for saved the next time.
        file.reload()
        throw new Error("Could not save " + store.name)
      }
    }
    store.doc = next
  }

  // For what nobody asked to save, like what was opened when. False if it failed.
  function note(change) {
    try { store.update(change); return true } catch (e) { if (!store.readOnly) console.error("[hatchway] " + e.message) }
    return false
  }

  function read(text) {
    if (store.loaded && !store.readOnly && text === store.written) return
    store.take(text, Schema.read(text, store.document))
  }
  // A mistake in the file leaves what we have, or starts empty.
  function take(text, result) {
    store.readOnly = !!result.problem
    if (result.problem) {
      console.error("[hatchway] " + store.path + " " + result.problem + "; leaving it alone")
      store.host.toast("failure", "Changes to " + store.name + " aren’t saved: it " + result.problem)
    }
    store.written = text
    store.doc = result.doc || store.doc || Schema.read("", store.document).doc
    store.loaded = true
    store.reloaded()
  }

  FileView {
    id: file
    path: store.host.directoriesReady ? store.path : ""
    watchChanges: true
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: store.read(text())
    onFileChanged: reload()
    onLoadFailed: function(error) {
      if (error === FileViewError.FileNotFound) store.read("")
      else store.take("", { problem: "can't be read" })
    }
    onSaved: store.wrote = true
    onSaveFailed: function(error) { console.error("[hatchway] can't write " + store.path + ": " + FileViewError.toString(error)) }
  }
}
