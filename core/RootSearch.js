// Root search: which commands and apps show, in which sections and order, and
// what every one of them offers besides opening it. Each feature brings its own
// candidates; Matcher says which of them match a text, Ranker in which order.

var SUGGESTIONS_LIMIT = 6
// Only a letter or two finds more than this.
var RESULTS_LIMIT = 20

// A feature's command as a candidate. `def`: {id, title, subtitle, glyph,
// keywords, arguments, …}; without a glyph it wears Omarchy's logo. One that
// isn't browsable shows once you type.
function command(def) {
  var out = {
    type: "command", kind: "command", subtitle: "", keywords: [], arguments: [], typeLabel: "Command",
    glyphFont: def.glyph ? "" : "omarchy", browsable: true
  }
  for (var k in def) out[k] = def[k]
  return out
}

function aliasOf(settings) { return settings?.alias ? String(settings.alias).toLowerCase() : "" }

function decorate(candidate, ctx, deps) {
  var out = Object.assign({}, candidate)
  var settings = ctx.commands?.[candidate.id], visits = ctx.frecency?.[candidate.id]
  out.alias = aliasOf(settings)
  out.favoriteOrder = typeof settings?.favoriteOrder === "number" ? settings.favoriteOrder : null
  out.frecency = visits ? deps.Frecency.score(visits.anchor, ctx.nowMs / 1000) : 1
  out.openedAt = visits ? visits.openedAt : null
  out.searchTerms = visits && visits.searchTerms ? visits.searchTerms : []
  out.running = !!(ctx.running && ctx.running[candidate.id])
  return out
}

// Not turned off, and with a text a match. Asked first, because decorating
// every candidate would take longer than the search.
function isWanted(candidate, ctx, hits) {
  var settings = ctx.commands?.[candidate.id]
  return settings?.enabled !== false && (!hits || hits[candidate.id] || settings?.alias)
}

function relativeTime(ms, nowMs) {
  var s = Math.max(0, Math.round((nowMs - ms) / 1000))
  if (s < 60) return "Just now"
  if (s < 3600) return Math.floor(s / 60) + " min ago"
  if (s >= 86400) {
    // Even 24 hours ago can be today when the clocks go back.
    var d = Math.round((new Date(nowMs).setHours(0, 0, 0, 0) - new Date(ms).setHours(0, 0, 0, 0)) / 86400000)
    if (d > 0) return d === 1 ? "Yesterday" : d + " days ago"
  }
  return Math.floor(s / 3600) + " h ago"
}

// The root dropdown (Ctrl+P), which narrows root search by type.
var FILTERS = [
  { id: "all", title: "All" },
  { id: "applications", title: "Applications" },
  { id: "commands", title: "Commands" }
]

function isApp(c) { return c.type === "application" }
function isNotApp(c) { return !isApp(c) }

// Before you type: what isn't hidden until then, and what you use.
function isBrowsable(candidate, ctx) {
  return candidate.browsable || typeof ctx.commands?.[candidate.id]?.favoriteOrder === "number" || !!ctx.frecency?.[candidate.id]
    || (ctx.filter === "commands" && !candidate.menuId)
}

// ctx.instant: sections made from the text itself, like a calculation;
// ctx.fallbacks: what else can take the text. Both come from the features and
// hide while a filter is on.
function rootSections(candidates, query, ctx, deps) {
  var q = String(query || "").trim(), filtered = ctx.filter && ctx.filter !== "all"
  var include = !filtered ? null : ctx.filter === "applications" ? isApp : isNotApp
  var hits = q ? deps.Matcher.hits(candidates, q, false, include) : null
  var left = []
  for (var i = 0; i < candidates.length; i++) {
    var c = candidates[i]
    // An alias can match without a hit, so it must pass the filter too.
    if (isWanted(c, ctx, hits) && (!include || include(c)) && (q || isBrowsable(c, ctx))) left.push(decorate(c, ctx, deps))
  }
  function ranked(list) { return deps.Ranker.rank(list, q, { hits: hits, nowMs: ctx.nowMs }) }
  // Each takes what the ones before it left. What a row
  // is shows in its icon and in the title.
  function section(id, title, test, order) {
    var rows = order(left.filter(test))
    // The last section can have hundreds of apps. No need to find what remains.
    if (id !== "apps") left = left.filter(function(c) { return rows.indexOf(c) < 0 })
    rows.forEach(function(c) { if (/^(Application|Command|Menu)$/.test(c.typeLabel)) c.typeLabel = "" })
    return { id: id, title: title, rows: rows }
  }

  var results = q ? ranked(left).slice(0, RESULTS_LIMIT) : [], fallbacks = !filtered && ctx.fallbacks || []
  var sections = q ? [
    { id: "results", title: "Results", rows: results.filter(function(c) { return !isRisky(c) }) }
  ] : [
    section("favorites", "Favorites", function(c) { return c.favoriteOrder !== null }, function(list) {
      return list.sort(function(a, b) { return a.favoriteOrder - b.favoriteOrder })
    }),
    section("suggestions", "Suggestions", function(c) { return c.frecency > 1 }, function(list) { return ranked(list).slice(0, SUGGESTIONS_LIMIT) }),
    section("commands", "Commands", function(c) { return !isApp(c) && !c.menuId }, ranked),
    // In the order of Omarchy's own menu.
    section("omarchy", "Omarchy", function(c) { return c.menuId && c.browsable }, withoutSubtitles),
    section("apps", "Applications", isApp, ranked)
  ]
  // An app or alias with the same name still gets Enter.
  if (q && ctx.setting && sections[0].rows.length < RESULTS_LIMIT) sections[0].rows.push(ctx.setting)
  if (q && !filtered) {
    sections = (ctx.instant || []).concat(sections, { id: "fallback-commands", title: "Use “" + q + "” with…", rows: fallbacks },
      { id: "guesses", title: "Did you mean…", rows: fallbacks.length && !fallbacks[0].manual ? results.filter(isRisky) : [] })
  }
  return sections.filter(function(s) { return s.rows.length > 0 })
}

// A guess at something in Omarchy's menu that acts at once. ↵ must not land on
// it: "mouse" isn't meant to install Muse.
function isRisky(c) { return c.guess && c.kind === "omarchy-action" }

// For a list whose title says the same.
function withoutSubtitles(list) { return list.map(function(c) { return Object.assign(c, { subtitle: "" }) }) }

function submenuSections(candidates, menuId, query, ctx, deps) {
  var q = String(query || "").trim()
  var hits = q ? deps.Matcher.hits(candidates, q) : null
  var inside = []
  for (var i = 0; i < candidates.length; i++) {
    var c = candidates[i], path = c.menuPath
    if (!path || (q ? path.indexOf(menuId) < 0 : path[path.length - 1] !== menuId)) continue
    if (!isWanted(c, ctx, hits)) continue
    inside.push(decorate(c, ctx, deps))
  }
  if (!q) return inside.length ? [{ id: "menu", title: "", rows: withoutSubtitles(inside) }] : []
  var ranked = deps.Ranker.rank(inside, q, { hits: hits, nowMs: ctx.nowMs }).filter(function(c) { return !isRisky(c) })
  return ranked.length ? [{ id: "results", title: "Results", rows: ranked }] : []
}

// What a row offers: its feature's own actions first (the first one is ↵),
// then those every command and app has.
function actionsFor(candidate, own) {
  var list = own.map(function(a, i) {
    return i === 0 ? Object.assign({ shortcut: "↵", section: "primary" }, a) : a
  })
  if (typeof candidate.favoriteOrder !== "number") {
    list.push({ id: "favorite-add", title: "Add to Favorites", shortcut: "Ctrl Shift F", section: "favorites", icon: "favoriteAdd" })
  } else {
    list.push({ id: "favorite-remove", title: "Remove from Favorites", shortcut: "Ctrl Shift F", section: "favorites", icon: "favoriteRemove" })
    list.push({ id: "favorite-up", title: "Move Up in Favorites", shortcut: "Ctrl Alt ↑", section: "favorites", icon: "up" })
    list.push({ id: "favorite-down", title: "Move Down in Favorites", shortcut: "Ctrl Alt ↓", section: "favorites", icon: "down" })
  }
  list.push({ id: "set-alias", title: candidate.alias ? "Change Alias" : "Set Alias", shortcut: "", section: "configure", icon: "alias" })
  if (candidate.alias) list.push({ id: "remove-alias", title: "Remove Alias", shortcut: "", section: "configure", icon: "aliasRemove" })
  if (candidate.frecency > 1) list.push({ id: "reset-ranking", title: "Reset Ranking", shortcut: "", section: "configure", icon: "reset" })
  // Undone from its toast, so not marked destructive.
  list.push({ id: "disable", title: "Disable Command", shortcut: "Alt Shift D", section: "delete", icon: "disable" })
  return list
}

function reorderFavorites(commands, id, action) {
  var favs = []
  for (var key in commands) if (typeof commands[key].favoriteOrder === "number") favs.push({ id: key, order: commands[key].favoriteOrder })
  favs.sort(function(a, b) { return a.order - b.order })
  var ids = favs.map(function(f) { return f.id })
  var at = ids.indexOf(id)
  if (action === "favorite-add" && at < 0) ids.push(id)
  else if (action === "favorite-remove" && at >= 0) ids.splice(at, 1)
  else if (action === "favorite-up" && at > 0) { ids.splice(at, 1); ids.splice(at - 1, 0, id) }
  else if (action === "favorite-down" && at >= 0 && at < ids.length - 1) { ids.splice(at, 1); ids.splice(at + 1, 0, id) }
  var out = {}
  for (var i = 0; i < favs.length; i++) out[favs[i].id] = null
  for (var j = 0; j < ids.length; j++) out[ids[j]] = j
  return out
}

// Index of the first required argument left empty, or -1.
function missingArgument(defs, values) {
  for (var i = 0; i < (defs || []).length; i++) {
    const name = defs[i].name
    if (defs[i].required && !(values && Object.prototype.hasOwnProperty.call(values, name) && String(values[name] || "").trim())) return i
  }
  return -1
}

// The About panel (Ctrl+Shift+K): what a row
// is and where it comes from, as label/value pairs. `own` are its feature's.
function aboutFor(c, own, nowMs) {
  var rows = []
  function add(label, value) {
    if (value !== undefined && value !== null && String(value) !== "") rows.push({ label: label, value: String(value) })
  }
  add("Title", c.title)
  add("Type", c.typeLabel)
  if (c.subtitle !== c.typeLabel) add("Location", c.subtitle)
  add("ID", c.id)
  own.forEach(function(r) { add(r.label, r.value) })
  add("Arguments", (c.arguments || []).map(function(a) { return a.name + (a.required ? "" : " (optional)") }).join(", "))
  add("Keywords", (c.keywords || []).join(", "))
  add("Hotkey", c.hotkey)
  add("Alias", c.alias)
  if (typeof c.favoriteOrder === "number") add("Favorite", "#" + (c.favoriteOrder + 1))
  if (c.openedAt) add("Last Opened", relativeTime(c.openedAt, nowMs))
  if (c.frecency > 1) add("Frecency", Math.round(c.frecency * 10) / 10)
  return rows
}

if (typeof module !== "undefined") {
  module.exports = {
    FILTERS: FILTERS, command: command, aliasOf: aliasOf, decorate: decorate, relativeTime: relativeTime,
    rootSections: rootSections, submenuSections: submenuSections, actionsFor: actionsFor, reorderFavorites: reorderFavorites,
    missingArgument: missingArgument, aboutFor: aboutFor
  }
}
