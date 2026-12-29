// Emoji & Symbols: data parsing, search, sections,
// skin tones and grid navigation. Pure JS, shared by QML and node tests.

var COLUMNS = 8
var RECENT_LIMIT = 16    // two grid rows
var CLEAR = 3000000      // Matcher's least score for a match that isn't a guess,
var EXACT = 5000000      // and the one for the whole text

// The most used ones, roughly in Unicode's order, for searches that fit many,
// then what people mean by a plain word like "car", "moon" or "time".
var POPULAR = ("😂 ❤️ 🤣 👍 😭 🙏 😘 🥰 😍 😊 🎉 😁 💕 🥺 😅 🔥 🤦 🤷 🙄 😆 🤗 😉 🎂 🤔 👏 🙂 😳 🥳 😎 👌 😔 💪 ✨ 💖 👀 😋 😢 👉 💯 🌹 💙 😡 💀 👋 ✅ 😄 😀 😃 "
  + "🚗 🌙 ⭐ 🌞 🌈 🌧️ ❄️ 💧 🎵 📱 💰 ⏰ ⏳ 🏆 🏠 💻 🚩 ➡️").split(" ")

// The skin tone setting.
var TONES = [
  { id: "none", title: "Default", modifier: "" },
  { id: "light", title: "Light", modifier: "🏻" },
  { id: "medium-light", title: "Medium-Light", modifier: "🏼" },
  { id: "medium", title: "Medium", modifier: "🏽" },
  { id: "medium-dark", title: "Medium-Dark", modifier: "🏾" },
  { id: "dark", title: "Dark", modifier: "🏿" }
]

var INITIAL = /(^|[\s:(-])([a-z])/g
function capitalize(_, pre, ch) { return pre + ch.toUpperCase() }

// Keep the original name for matching. The bundled keywords are individual
// words separated by spaces, which Matcher accepts as one string.
function parse(dataRaw) {
  var data
  try { data = JSON.parse(String(dataRaw || "")) } catch (e) { return { groups: [], list: [] } }
  var groups = data.groups || []
  var list = (data.emoji || []).map(function(r) {
    return {
      id: r[0], title: r[1],
      group: groups[r[2]] || "", toneable: r[3] === 1, keywords: r[4]
    }
  })
  return { groups: groups, list: list }
}

// Unicode order is also the last tie-breaker for search results.
function positions(list) {
  var at = Object.create(null)
  for (var i = 0; i < list.length; i++) at[list[i].id] = i
  return at
}

function applyTone(symbol, tone) {
  var t = TONES.find(function(x) { return x.id === tone })
  if (!t || !t.modifier) return symbol
  // Insert after the first code point, replacing its optional variation selector.
  var n = symbol.codePointAt(0) > 0xFFFF ? 2 : 1
  return symbol.slice(0, n) + t.modifier + symbol.slice(symbol.charAt(n) === "\uFE0F" ? n + 1 : n)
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

// state: { pinned: [symbol], recent: [symbol by frecency], tone, filter,
// positions: the list's symbol index, hits: what Matcher found in the list,
// grid: only the tile fields used by the picker }
function sections(list, query, state) {
  var filter = state.filter && state.filter !== "all" ? state.filter : ""
  var at = state.positions || positions(list)
  function entry(symbol) { return list[at[symbol]] }
  function rows(items) { return items.map(function(e) { return candidate(e, state.tone, state.pinned, state.grid) }) }

  if (String(query || "").trim()) {
    var hits = [], usual = (state.recent || []).concat(POPULAR), rank = Object.create(null)
    // The first mention wins when a popular emoji was used too.
    for (var i = usual.length - 1; i >= 0; i--) rank[usual[i]] = i
    for (var symbol in state.hits) {
      var e = entry(symbol), h = state.hits[symbol]
      if (!e || !h || filter && e.group !== filter) continue
      // The best field wins, then the very name, then what you use, what most
      // people use, how the name matches and Unicode's order.
      hits.push({ e: e, s: Math.max(h.title, h.keyword), n: h.title === EXACT, u: rank[symbol] ?? usual.length, t: h.title, i: at[symbol] })
    }
    hits.sort(function(a, b) { return b.s - a.s || b.n - a.n || a.u - b.u || b.t - a.t || a.i - b.i })
    // Guesses only when nothing matches clearly, as in Ranker.rank.
    if (hits.length && hits[0].s >= CLEAR) hits = hits.filter(function(h) { return h.s >= CLEAR })
    return hits.length ? [{ id: "results", title: "Results", rows: rows(hits.map(function(h) { return h.e })) }] : []
  }

  var out = []
  if (!filter) {
    var pinned = (state.pinned || []).map(entry).filter(Boolean)
    var recent = (state.recent || []).filter(function(s) { return (state.pinned || []).indexOf(s) < 0 })
      .map(entry).filter(Boolean).slice(0, RECENT_LIMIT)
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

function candidate(e, tone, pinned, grid) {
  var id = "emoji:" + e.id, symbol = e.toneable && tone !== "none" ? applyTone(e.id, tone) : e.id
  // Only the selected tile needs a name. IPC, actions and About use the
  // full candidate, including a label we format the first time it's needed.
  if (grid) return { id: id, symbol: symbol }
  if (!e.label) e.label = e.title.replace(INITIAL, capitalize)
  return {
    id: id, type: "emoji", kind: "emoji", title: e.label, subtitle: e.group,
    glyph: symbol, symbol: symbol, pinned: (pinned || []).indexOf(e.id) >= 0
  }
}

// Skip symbols missing from this catalog, leaving their saved slots alone.
function pinNeighbor(pinned, positions, symbol, step) {
  var at = pinned.indexOf(symbol)
  if (at < 0) return -1
  for (var i = at + step; i >= 0 && i < pinned.length; i += step)
    if (positions[pinned[i]] !== undefined) return i
  return -1
}

function movePin(pinned, positions, symbol, action) {
  var parts = action.split(":")
  var to = pinNeighbor(pinned, positions, symbol, parts[0] === "pin-earlier" ? -1 : 1)
  if (to < 0 || pinned[to] !== parts[1]) throw new Error("Pinned emoji have changed")
  pinned[pinned.indexOf(symbol)] = pinned[to]
  pinned[to] = symbol
}

// tone: the current skin tone, offered as "Skin Tone: …" actions.
function actionsFor(c, tone, pinned, positions) {
  var list = [
    { id: "paste", title: "Paste to Active App", shortcut: "↵", section: "primary", icon: "paste" },
    { id: "copy", title: "Copy to Clipboard", shortcut: "Ctrl ↵", section: "primary", icon: "copy" },
    { id: "copy-name", title: "Copy Name", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" },
    { id: c.pinned ? "unpin" : "pin", title: c.pinned ? "Unpin Emoji" : "Pin Emoji", shortcut: "Ctrl Shift P", section: "pin", icon: c.pinned ? "unpin" : "pin" }
  ]
  if (c.pinned && pinned) {
    var symbol = c.id.slice("emoji:".length)
    var before = pinNeighbor(pinned, positions, symbol, -1), after = pinNeighbor(pinned, positions, symbol, 1)
    if (before >= 0) list.push({ id: "pin-earlier:" + pinned[before], title: "Move Pin Earlier", shortcut: "Ctrl Alt ↑", section: "pin", icon: "up" })
    if (after >= 0) list.push({ id: "pin-later:" + pinned[after], title: "Move Pin Later", shortcut: "Ctrl Alt ↓", section: "pin", icon: "down" })
  }
  return list.concat([
    { id: "remove-recent", title: "Remove from Recently Used", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true },
    { id: "clear-recent", title: "Clear Recently Used", shortcut: "Ctrl Shift D", section: "delete", icon: "removeAll", destructive: true }
  ], TONES.map(function(t) {
    return { id: "tone:" + t.id, title: "Skin Tone: " + t.title, shortcut: "", section: "tone", icon: t.id === tone ? "chosen" : "choice" }
  }))
}

function aboutFor(c, e) {
  return [
    { label: "Emoji", value: c.symbol },
    { label: "Name", value: c.title },
    { label: "Category", value: c.subtitle },
    { label: "Code Points", value: codePoints(c.symbol).map(function(ch) { return "U+" + ch.codePointAt(0).toString(16).toUpperCase() }).join(" ") },
    { label: "Keywords", value: e ? e.keywords.replace(/ /g, ", ") : "" }
  ].filter(function(r) { return r.value })
}

if (typeof module !== "undefined") {
  module.exports = {
    COLUMNS: COLUMNS, TONES: TONES,
    parse: parse, positions: positions, applyTone: applyTone,
    sections: sections, candidate: candidate, actionsFor: actionsFor, movePin: movePin, aboutFor: aboutFor
  }
}
