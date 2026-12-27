import QtQuick
import Quickshell.Io
import "../core/Schema.js" as Schema

// ~/.config/hatchway/config.json, which people also edit by hand: it holds only
// what differs from the defaults, and keeps keys this version doesn't know.
Item {
  id: config

  // "" until the directory is there.
  required property string path
  // Until it is read, nothing is recorded, deleted or downloaded that it may say to leave alone.
  property var values: Object.assign(Schema.withConfigDefaults(null), { clipboardHistory: false, clipboardHistoryDuration: "unlimited", currencyRates: false })
  // Why it can't be written: a mistake in it that saving would wipe out.
  property string problem: ""

  property var saved: ({})
  // The file's text, as far as we know.
  property var written: null
  property bool wrote: false

  function set(key, value) {
    if (config.problem) throw new Error(config.problem)
    if (!Schema.validConfigValue(key, value)) {
      if (key === "logbookUrl") throw new Error("Use an HTTPS address or localhost, without a path")
      throw new Error("“" + String(value) + "” does not fit " + key)
    }
    var next = Object.assign({}, config.saved)
    if (JSON.stringify(value) === JSON.stringify(Schema.configDefaults[key])) delete next[key]
    else next[key] = value
    var text = JSON.stringify(next, null, 2) + "\n"
    if (text !== config.written) {
      config.wrote = false
      config.written = text
      // Atomic, through a link, and with the file's mode as it was (QSaveFile).
      file.setText(text)
      if (!config.wrote) {
        config.written = null
        // Or it takes the same text for saved the next time.
        file.reload()
        throw new Error("Could not save config.json")
      }
    }
    config.take(next)
  }

  function take(next) {
    gone.stop()
    config.problem = ""
    config.saved = next
    config.values = Schema.withConfigDefaults(next)
  }

  // An editor may empty or remove the file for a moment while it saves.
  Timer { id: gone; interval: 1000; onTriggered: config.take({}) }

  FileView {
    id: file
    path: config.path
    watchChanges: true
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var text = file.text()
      if (text === config.written) return
      config.written = text
      if (!text.trim()) { gone.restart(); return }
      try {
        var next = JSON.parse(text)
        if (!next || typeof next !== "object" || Array.isArray(next)) throw new Error("it must be a {…} object")
        for (var key in next)
          if (Schema.configDefaults[key] !== undefined && !Schema.validConfigValue(key, next[key])) throw new Error("Invalid value for " + key)
        config.take(next)
      } catch (e) {
        // What it said before still counts.
        gone.stop()
        config.problem = "config.json has a mistake in it, fix that first"
        console.warn("[hatchway] ignoring unreadable " + config.path + ": " + e)
      }
    }
    onLoadFailed: function(error) {
      if (!config.path) return
      config.written = null
      if (error === FileViewError.FileNotFound) { gone.restart(); return }
      gone.stop()
      config.problem = "config.json can't be read"
    }
    onSaved: config.wrote = true
  }
}
