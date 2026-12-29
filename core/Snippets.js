// Snippets: saved text with placeholders such as {date} and
// {argument name="…"}, filled in when it is pasted.

var GLYPH = "\uf10d"   // nf-fa-quote_left

// {keyword option="value"}, as in Raycast's snippets. Anything else in braces is text and stays as it was written.
var PLACEHOLDER = /\{(clipboard|cursor|datetime|date|time|day|argument)((?:\s+[a-z]+\s*=\s*(?:"[^"\n]*"|'[^'\n]*'|[^\s{}"']+))*)\s*\}/g
var DATED = ["format", "offset"]
var OPTIONS = { clipboard: [], cursor: [], date: DATED, time: DATED, datetime: DATED, day: DATED, argument: ["name", "default", "options"] }
var OFFSET = /^(\s*[+-]?\d{1,5}[mhHdDMyY])+\s*$/

// The text with fill(keyword, options) in place of every placeholder.
function replace(text, fill) {
  return String(text || "").replace(PLACEHOLDER, function(source, keyword, options) {
    var o = {}
    options.replace(/([a-z]+)\s*=\s*("[^"]*"|'[^']*'|\S+)/g, function(_, name, value) { o[name] = value.replace(/^(["'])(.*)\1$/, "$2") })
    var known = Object.keys(o).every(function(name) { return OPTIONS[keyword].indexOf(name) >= 0 }) && (o.offset === undefined || OFFSET.test(o.offset))
    return known ? fill(keyword, o) : source
  })
}

// A literal such as {clipboard offset=1} needs no clipboard access.
function needsClipboard(text) {
  if (!text.includes("{clipboard")) return false
  var needed = false
  replace(text, function(keyword) { if (keyword === "clipboard") needed = true; return "" })
  return needed
}

// What to ask for, as argument pills: each name once, and only one with a
// default can be left empty.
function argumentsOf(text) {
  var defs = []
  replace(text, function(keyword, o) {
    var name = o.name || "Argument", preset = o["default"]
    if (keyword === "argument" && !defs.some(function(d) { return d.name === name }))
      defs.push({ name: name, placeholder: name.charAt(0).toUpperCase() + name.slice(1) + (preset ? ": " + preset : ""), required: preset === undefined })
    return ""
  })
  return defs
}

// "+1d -2h": minutes, hours, days, Months and years.
function shift(date, offset) {
  var out = new Date(date.getTime())
  ;(String(offset || "").match(/[+-]?\d+[a-zA-Z]/g) || []).forEach(function(step) {
    var n = parseInt(step, 10), unit = step.slice(-1), day = out.getDate()
    if (unit === "m") out.setMinutes(out.getMinutes() + n)
    else if (/h/i.test(unit)) out.setHours(out.getHours() + n)
    else if (/d/i.test(unit)) out.setDate(day + n)
    else {
      out.setMonth(out.getMonth() + (unit === "M" ? n : n * 12))
      // A month after January 31 is the last of February, not March 3.
      if (out.getDate() !== day) out.setDate(0)
    }
  })
  return out
}

// Date patterns are Unicode's; Qt spells weekdays and AM/PM its own way.
function qtFormat(pattern) {
  return pattern.replace(/'[^']*'|E+|a/g, function(run) { return run.charAt(0) === "'" ? run : run === "a" ? "AP" : run.length > 3 ? "dddd" : "ddd" })
}

// ctx: {now, clock (a Qt time format), clipboard, values, formatDate(date, format)}.
function expand(text, ctx) {
  var formats = { date: "d MMM yyyy", time: ctx.clock, datetime: "d MMM yyyy, " + ctx.clock, day: "dddd" }
  return replace(text, function(keyword, o) {
    if (keyword === "clipboard") return ctx.clipboard
    if (keyword === "argument") return ctx.values[o.name || "Argument"] || o["default"] || ""
    // Moving the caret back takes pressing ← in an app that may not have pasted yet.
    if (keyword === "cursor") return ""
    return ctx.formatDate(shift(ctx.now, o.offset), o.format ? qtFormat(o.format) : formats[keyword])
  })
}

// The snippet's text after a save in the editor, which ends the last line. Blank
// is a file only half written, and must not wipe the snippet.
function edited(before, file) { return file.trim() ? file.replace(/\r?\n$/, "") : before }

// A row only needs a revision to know which template its arguments belong to.
// Reuse the parsed fields when the name or a different snippet changed.
function candidates(list, previous, revision) {
  const old = Object.create(null)
  previous.forEach(c => { old[c.snippet.id] = c })
  return list.map(function(s) {
    const prior = old[s.id], unchanged = prior && prior.snippet.text === s.text
    return { id: "snippet:" + s.id, title: s.title, typeLabel: "Snippet", glyph: GLYPH,
      arguments: unchanged ? prior.arguments : argumentsOf(s.text), snippet: s,
      targetKey: unchanged ? prior.targetKey : String(revision) }
  })
}

// The most used first; while searching, those with the words in their name
// before those with them in the text. `list` is decorated candidates.
function sections(list, query) {
  var words = String(query || "").trim().toLowerCase().split(/\s+/), matches = []
  // A long snippet only needs to be read once, even when many results tie.
  list.forEach(function(c) {
    var title = c.title.toLowerCase(), body
    for (var i = 0; i < words.length; i++) {
      if (title.indexOf(words[i]) >= 0) continue
      if (body === undefined) body = c.snippet.text.toLowerCase()
      if (body.indexOf(words[i]) < 0) return
    }
    matches.push({ row: c, distance: body === undefined ? 0 : 1 })
  })
  var rows = matches.sort(function(a, b) {
    return a.distance - b.distance || b.row.frecency - a.row.frecency || a.row.title.localeCompare(b.row.title)
  }).map(function(m) { return m.row })
  return rows.length ? [{ id: "snippets", title: "", rows: rows }] : []
}

function actionsFor(appName) {
  return [
    { id: "open", title: "Paste to " + (appName || "Active App"), icon: "paste" },
    { id: "copy", title: "Copy to Clipboard", shortcut: "Ctrl ↵", section: "primary", icon: "copy" },
    { id: "edit-text", title: "Edit in Your Editor", shortcut: "Ctrl E", section: "edit", icon: "edit" },
    { id: "edit-title", title: "Rename Snippet", shortcut: "Ctrl R", section: "edit", icon: "edit" },
    { id: "duplicate", title: "Duplicate Snippet", section: "edit", icon: "snippet" },
    { id: "copy-template", title: "Copy Snippet Template", section: "edit", icon: "copy" },
    { id: "delete-entry", title: "Delete Snippet", shortcut: "Ctrl D", section: "edit", icon: "remove", destructive: true }
  ]
}

if (typeof module !== "undefined") {
  module.exports = {
    GLYPH: GLYPH, needsClipboard: needsClipboard, argumentsOf: argumentsOf, expand: expand, edited: edited, candidates: candidates, sections: sections, actionsFor: actionsFor
  }
}
