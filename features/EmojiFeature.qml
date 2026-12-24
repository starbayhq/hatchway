import QtQuick
import Quickshell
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
    empty: {
      glyph: "\uf118", title: "No Emoji to Show", message: "The emoji list could not be read. Reinstalling Hatchway restores it.",
      noMatchTitle: "No Matching Emoji", noMatchMessage: "Try a simpler word, like smile or heart."
    }
  })

  property string raw: ""
  property string keywords: ""
  readonly property var list: Emoji.parse(emoji.raw, emoji.keywords).list
  readonly property var entries: Emoji.searchEntries(emoji.list)

  function state(filter) {
    var doc = store.loaded ? store.doc : { items: {}, pinned: [], skinTone: "none" }
    var now = Date.now() / 1000
    var recent = Object.keys(doc.items).sort(function(a, b) { return Frecency.score(doc.items[b].anchor, now) - Frecency.score(doc.items[a].anchor, now) })
    return { pinned: doc.pinned, recent: recent, tone: doc.skinTone, filter: filter || "all" }
  }

  function sections(request) {
    return Emoji.sections(emoji.list, request.query, Object.assign(emoji.state(request.filter), { hits: Matcher.hits(emoji.entries, request.query) }))
  }

  function entryFor(id) {
    var entry = emoji.list.filter(function(e) { return "emoji:" + e.symbol === id })[0]
    if (!entry) throw new Error("Unknown emoji " + id.slice("emoji:".length))
    return entry
  }
  function candidateFor(id) {
    var state = emoji.state()
    return Emoji.candidate(emoji.entryFor(id), state.tone, state.pinned)
  }

  function actions(id) { return Emoji.actionsFor(emoji.candidateFor(id), emoji.state().tone) }
  function about(id) { return Emoji.aboutFor(emoji.candidateFor(id), emoji.entryFor(id)) }
  function confirmation(action) {
    return action === "clear-recent" ? { title: "Clear Recently Used", message: "This forgets every emoji you have pasted or copied.", primary: "Clear", destructive: true } : null
  }

  function perform(action, id, request) {
    var symbol = emoji.entryFor(id).symbol, shown = emoji.candidateFor(id)
    if (action.indexOf("tone:") === 0) {
      emoji.setTone(action.slice("tone:".length))
      return { toast: { style: "success", title: "Skin tone set" } }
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
        store.update(function(doc) { delete doc.items[symbol] })
        return { toast: { style: "success", title: "Removed from Recently Used" } }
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

  Store { id: store; host: emoji.host; document: "emoji" }

  FileView {
    path: decodeURIComponent(Qt.resolvedUrl("../data/emoji.json").toString().replace(/^file:\/\//, ""))
    printErrors: false
    onLoaded: emoji.raw = text()
    onLoadFailed: console.error("[hatchway] could not read " + path)
  }

  // Omarchy's emoji keywords (MIT, read in place) make searches like "lol" work.
  FileView {
    path: Quickshell.env("OMARCHY_PATH") ? Quickshell.env("OMARCHY_PATH") + "/shell/plugins/emojis/emojis.json" : ""
    printErrors: false
    onLoaded: emoji.keywords = text()
  }

  Component.onCompleted: {
    function idOf(request) { return "emoji:" + String(request && request.symbol || "") }
    emoji.host.register("emojiPicker", {
      search: function(request) { return emoji.sections(request || {}) },
      get: function(request) { return emoji.candidateFor(idOf(request)) },
      pin: function(request) { emoji.setPinned(emoji.entryFor(idOf(request)).symbol, true); return null },
      unpin: function(request) { emoji.setPinned(String(request && request.symbol || ""), false); return null },
      uprank: function(request) { emoji.uprank(emoji.entryFor(idOf(request)).symbol, ""); return null },
      resetRanking: function(request) { return emoji.perform("remove-recent", idOf(request), {}) },
      getSkinTone: function() { return emoji.state().tone },
      setSkinTone: function(request) { return emoji.setTone(String(request && request.tone || "")) }
    })
  }
}
