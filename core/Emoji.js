// Emoji & Symbols: data parsing, search, sections,
// skin tones and grid navigation. Pure JS, shared by QML and node tests.

var COLUMNS = 8
var RECENT_LIMIT = 16    // two grid rows
var CLEAR = 3000000      // Matcher's least score for a match that isn't a guess,
var EXACT = 5000000      // and the one for the whole text

// The most used ones, roughly in Unicode's order, for searches that fit many.
var POPULAR = "😂 ❤️ 🤣 👍 😭 🙏 😘 🥰 😍 😊 🎉 😁 💕 🥺 😅 🔥 🤦 🤷 🙄 😆 🤗 😉 🎂 🤔 👏 🙂 😳 🥳 😎 👌 😔 💪 ✨ 💖 👀 😋 😢 👉 💯 🌹 💙 😡 💀 👋 ✅ 😄 😀 😃".split(" ")

// The skin tone setting.
var TONES = [
  { id: "none", title: "Default", modifier: "" },
  { id: "light", title: "Light", modifier: "🏻" },
  { id: "medium-light", title: "Medium-Light", modifier: "🏼" },
  { id: "medium", title: "Medium", modifier: "🏽" },
  { id: "medium-dark", title: "Medium-Dark", modifier: "🏾" },
  { id: "dark", title: "Dark", modifier: "🏿" }
]

// data: data/emoji.json; keywordsRaw: Omarchy's emojis.json ([{e, k}]),
// whose keywords are merged in when it is present.
function parse(dataRaw, keywordsRaw) {
  var data
  try { data = JSON.parse(String(dataRaw || "")) } catch (e) { return { groups: [], list: [] } }
  var extra = {}
  try {
    var omarchy = JSON.parse(String(keywordsRaw || "[]"))
    for (var i = 0; i < omarchy.length; i++) if (omarchy[i] && omarchy[i].e) extra[omarchy[i].e] = String(omarchy[i].k || "")
  } catch (e) {}
  var groups = data.groups || []
  var list = (data.emoji || []).map(function(r) {
    var name = String(r[1])
    return {
      symbol: r[0], name: name, title: titleCase(name), group: groups[r[2]] || "", toneable: r[3] === 1,
      // Omarchy's keywords lack the emoji-variation selector on some symbols.
      words: (name + " " + (extra[r[0]] || extra[r[0].replace(/\uFE0F/g, "")] || "")).toLowerCase()
    }
  })
  return { groups: groups, list: list }
}

function titleCase(name) {
  return name.replace(/(^|[\s:(-])([a-z])/g, function(_, pre, ch) { return pre + ch.toUpperCase() })
}

function applyTone(symbol, tone) {
  var t = TONES.filter(function(x) { return x.id === tone })[0]
  if (!t || !t.modifier) return symbol
  // Not Array.from: QML's engine splits strings into UTF-16 units there.
  var first = codePoints(symbol)[0] || ""
  var rest = symbol.slice(first.length)
  return first + t.modifier + (rest.charAt(0) === "\uFE0F" ? rest.slice(1) : rest)
}

function codePoints(s) {
  var out = []
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i)
    var pair = c >= 0xD800 && c <= 0xDBFF && i + 1 < s.length
    out.push(pair ? s.slice(i, i + 2) : s.charAt(i))
    if (pair) i++
  }
  return out
}

// state: { pinned: [symbol], recent: [symbol by frecency], tone, filter, and
// with a query hits: what Matcher found in searchEntries }
function sections(list, query, state) {
  var words = String(query || "").toLowerCase().split(/\s+/).filter(Boolean)
  var filter = state.filter && state.filter !== "all" ? state.filter : ""
  var bySymbol = {}
  for (var i = 0; i < list.length; i++) bySymbol[list[i].symbol] = list[i]
  function rows(items) { return items.map(function(e) { return candidate(e, state.tone, state.pinned) }) }

  if (words.length) {
    var hits = [], usual = (state.recent || []).concat(POPULAR)
    for (var j = 0; j < list.length; j++) {
      if (filter && list[j].group !== filter) continue
      var e = list[j], h = state.hits[e.symbol], u = usual.indexOf(e.symbol)
      // The best field wins, then the very name, then what you use, what most
      // people use, how the name matches and Unicode's order.
      if (h) hits.push({ e: e, s: Math.max(h.title, h.keyword), n: h.title === EXACT, u: u < 0 ? usual.length : u, t: h.title, i: j })
    }
    hits.sort(function(a, b) { return b.s - a.s || b.n - a.n || a.u - b.u || b.t - a.t || a.i - b.i })
    // Guesses only when nothing matches clearly, as in Ranker.rank.
    if (hits.length && hits[0].s >= CLEAR) hits = hits.filter(function(h) { return h.s >= CLEAR })
    return hits.length ? [{ id: "results", title: "Results", rows: rows(hits.map(function(h) { return h.e })) }] : []
  }

  var out = []
  if (!filter) {
    var pinned = (state.pinned || []).map(function(s) { return bySymbol[s] }).filter(Boolean)
    var recent = (state.recent || []).filter(function(s) { return (state.pinned || []).indexOf(s) < 0 })
      .map(function(s) { return bySymbol[s] }).filter(Boolean).slice(0, RECENT_LIMIT)
    if (pinned.length) out.push({ id: "pinned", title: "Pinned", rows: rows(pinned) })
    if (recent.length) out.push({ id: "recent", title: "Recently Used", rows: rows(recent) })
  }
  var byGroup = {}, order = []
  for (var k = 0; k < list.length; k++) {
    var g = list[k].group
    if (filter && g !== filter) continue
    if (!byGroup[g]) { byGroup[g] = []; order.push(g) }
    byGroup[g].push(list[k])
  }
  for (var n = 0; n < order.length; n++) out.push({ id: "group-" + n, title: order[n], rows: rows(byGroup[order[n]]) })
  return out
}

function candidate(e, tone, pinned) {
  var symbol = e.toneable ? applyTone(e.symbol, tone) : e.symbol
  return {
    id: "emoji:" + e.symbol, type: "emoji", kind: "emoji", title: e.title, subtitle: e.group,
    glyph: symbol, symbol: symbol, pinned: (pinned || []).indexOf(e.symbol) >= 0
  }
}

// tone: the current skin tone, offered as "Skin Tone: …" actions.
function actionsFor(c, tone) {
  return [
    { id: "paste", title: "Paste to Active App", shortcut: "↵", section: "primary", icon: "paste" },
    { id: "copy", title: "Copy to Clipboard", shortcut: "Ctrl ↵", section: "primary", icon: "copy" },
    { id: "copy-name", title: "Copy Name", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" },
    { id: c.pinned ? "unpin" : "pin", title: c.pinned ? "Unpin Emoji" : "Pin Emoji", shortcut: "Ctrl Shift P", section: "pin", icon: c.pinned ? "unpin" : "pin" },
    { id: "remove-recent", title: "Remove from Recently Used", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true },
    { id: "clear-recent", title: "Clear Recently Used", shortcut: "Ctrl Shift D", section: "delete", icon: "removeAll", destructive: true }
  ].concat(TONES.map(function(t) {
    return { id: "tone:" + t.id, title: "Skin Tone: " + t.title, shortcut: "", section: "tone", icon: t.id === tone ? "chosen" : "choice" }
  }))
}

function aboutFor(c, e) {
  return [
    { label: "Emoji", value: c.symbol },
    { label: "Name", value: c.title },
    { label: "Category", value: c.subtitle },
    { label: "Code Points", value: codePoints(c.symbol).map(function(ch) { return "U+" + ch.codePointAt(0).toString(16).toUpperCase() }).join(" ") },
    { label: "Keywords", value: e ? e.words.slice(e.name.length).trim().split(/\s+/).filter(Boolean).join(", ") : "" }
  ].filter(function(r) { return r.value })
}

// The list as Matcher's candidates: the name as title and the extra keywords.
function searchEntries(list) {
  return list.map(function(e) {
    return { id: e.symbol, title: e.name, keywords: e.words.slice(e.name.length).split(/\s+/).filter(Boolean) }
  })
}

if (typeof module !== "undefined") {
  module.exports = {
    COLUMNS: COLUMNS, TONES: TONES,
    parse: parse, applyTone: applyTone,
    sections: sections, searchEntries: searchEntries, candidate: candidate, actionsFor: actionsFor, aboutFor: aboutFor
  }
}
