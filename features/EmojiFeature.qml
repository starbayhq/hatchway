import QtQuick
import Quickshell.Io
import "../services"
import "../core/Emoji.js" as Emoji
import "../core/Frecency.js" as Frecency
import "../core/Matcher.js" as Matcher
import "../core/RootSearch.js" as RootSearch

// Search Emoji & Symbols: a grid of every emoji, the recent and pinned first.
Feature {
  id: emoji

  ready: store.loaded
  kinds: ["emoji"]
  hotkey: "emoji"
  prefixes: ["emoji:"]
  candidates: [RootSearch.command({
    id: "builtin:emoji-picker", title: "Search Emoji & Symbols", glyph: "\uf118",   // nf-fa-smile_o
    keywords: ["emoji", "emoticon", "smiley", "symbols", "picker"]
  })]
  supersedes: ["omarchy:trigger.emoji"]
  view: ({
    layout: "grid", columns: Emoji.COLUMNS, placeholder: "Search Emoji & Symbols…",
    cellTitle: function(id) { return emoji.candidateFor(id).title },
    empty: {
      glyph: "\uf118", title: "No Emoji to Show", message: "The emoji list could not be read. Reinstalling Hatchway restores it.",
      noMatchTitle: "No Matching Emoji", noMatchMessage: "Try a simpler word, like smile or heart."
    }
  })

  // A direct lookup over IPC can come before the first visit to the grid.
  // Read the bundled list once, synchronously, on whichever comes first.
  property var catalog: null
  function loadCatalog() {
    if (!emoji.catalog) {
      var list = Emoji.parse(file.text()).list
      file.path = ""
      emoji.catalog = { list: list, positions: Emoji.positions(list) }
    }
    return emoji.catalog
  }

  readonly property var history: store.loaded ? store.doc : { items: {}, pinned: [], skinTone: "none" }

  function search(request, callback) { callback(emoji.results(request, true)) }
  function sections(request) { return emoji.results(request, false) }
  function results(request, grid) {
    var data = emoji.loadCatalog()
    var doc = emoji.history, now = Date.now() / 1000
    var scores = Object.create(null), recent = Object.keys(doc.items)
    recent.forEach(function(s) { scores[s] = Frecency.score(doc.items[s].anchor, now) })
    recent.sort(function(a, b) { return scores[b] - scores[a] })
    return Emoji.sections(data.list, request.query, {
      pinned: doc.pinned, recent: recent, tone: doc.skinTone, filter: request.filter, grid: grid,
      positions: data.positions, hits: Matcher.hits(data.list, request.query)
    })
  }

  function entryFor(id) {
    var data = emoji.loadCatalog()
    var entry = data.list[data.positions[id.slice("emoji:".length)]]
    if (!entry) throw new Error("Unknown emoji " + id.slice("emoji:".length))
    return entry
  }
  function candidateFor(id) {
    return Emoji.candidate(emoji.entryFor(id), emoji.history.skinTone, emoji.history.pinned)
  }

  function actions(id) { return Emoji.actionsFor(emoji.candidateFor(id), emoji.history.skinTone, emoji.history.pinned, emoji.catalog.positions) }
  function about(id) { return Emoji.aboutFor(emoji.candidateFor(id), emoji.entryFor(id)) }
  function confirmation(action) {
    return action === "clear-recent" ? { title: "Clear Recently Used", message: "This forgets every emoji you have pasted or copied.", primary: "Clear", destructive: true } : null
  }

  function perform(action, id, request) {
    var symbol = emoji.entryFor(id).id, shown = emoji.candidateFor(id)
    if (action.indexOf("tone:") === 0) {
      emoji.setTone(action.slice("tone:".length))
      return { toast: { style: "success", title: "Skin tone set" } }
    }
    if (action.startsWith("pin-earlier:") || action.startsWith("pin-later:")) {
      store.update(function(doc) { Emoji.movePin(doc.pinned, emoji.catalog.positions, symbol, action) })
      return { toast: { style: "success", title: "Pin moved" } }
    }
    switch (action) {
      case "open":
      case "paste":
        emoji.uprank(symbol, request.query)
        emoji.host.clipboard.paste(shown.symbol)
        return { close: true }
      case "copy":
        emoji.uprank(symbol, request.query)
        emoji.host.clipboard.copy(shown.symbol)
        return { close: true, hud: "Copied to Clipboard" }
      case "copy-name":
        emoji.host.clipboard.copy(shown.title)
        return { close: true, hud: "Copied to Clipboard" }
      case "pin":
      case "unpin":
        emoji.setPinned(symbol, action === "pin")
        return { toast: { style: "success", title: action === "pin" ? "Pinned" : "Unpinned" } }
      case "remove-recent":
        var used = store.doc.items[symbol]
        store.update(function(doc) { delete doc.items[symbol] })
        return { toast: { style: "success", title: "Removed from Recently Used", actions: [
          { id: "undo", title: "Undo", done: "Back in Recently Used", run: function() { store.update(function(doc) { doc.items[symbol] = used }) } }
        ] } }
      case "clear-recent":
        store.update(function(doc) { doc.items = {} })
        return { toast: { style: "success", title: "Recently Used cleared" } }
    }
    throw new Error("Unknown action " + action)
  }

  function uprank(symbol, query) {
    store.note(function(doc) { doc.items[symbol] = Frecency.recordVisit(doc.items[symbol] || null, Date.now(), query || "") })
  }
  function setPinned(symbol, pin) {
    store.update(function(doc) { doc.pinned = doc.pinned.filter(function(s) { return s !== symbol }).concat(pin ? [symbol] : []) })
  }
  function setTone(tone) {
    if (!Emoji.TONES.some(function(t) { return t.id === tone })) throw new Error("Skin tone must be one of " + Emoji.TONES.map(function(t) { return t.id }).join(", "))
    store.update(function(doc) { doc.skinTone = tone })
    return tone
  }

  Store { id: store; host: emoji.host; document: "emoji"; onReloaded: emoji.host.rowsChanged("emoji") }

  FileView {
    id: file
    path: decodeURIComponent(Qt.resolvedUrl("../data/emoji.json").toString().replace(/^file:\/\//, ""))
    preload: false
    blockLoading: true
    printErrors: false
    onLoadFailed: console.error("[hatchway] could not read " + path)
  }

  Component.onCompleted: {
    function idOf(request) { return "emoji:" + String(request && request.symbol || "") }
    emoji.host.register("emojiPicker", {
      search: function(request) { return emoji.sections(request || {}) },
      get: function(request) { return emoji.candidateFor(idOf(request)) },
      pin: function(request) { emoji.setPinned(emoji.entryFor(idOf(request)).id, true); return null },
      unpin: function(request) { emoji.setPinned(String(request && request.symbol || ""), false); return null },
      uprank: function(request) { emoji.uprank(emoji.entryFor(idOf(request)).id, ""); return null },
      resetRanking: function(request) { return emoji.perform("remove-recent", idOf(request), {}) },
      getSkinTone: function() { return emoji.history.skinTone },
      setSkinTone: function(request) { return emoji.setTone(String(request && request.tone || "")) }
    })
  }
}
