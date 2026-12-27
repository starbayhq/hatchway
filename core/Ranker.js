// Which match comes first: your alias, what you opened for
// the same text before, how well the text matches, then what you use most.
// Matcher says what matches and how well.

var SEARCH_TERM_WINDOW_MS = 1468800000
var TYPE_PRIORITY = { application: 5, command: 4, quicklink: 3 }
var NAME_ORDER = { numeric: true, sensitivity: "base" }

// Matcher's scores for a text that is the query, and the least one of a match
// that isn't a guess.
var EXACT = 5000000
var CLEAR = 3000000

// With what you used in the last ten days, or more often before that, the start
// of any word counts as much as the start of the name does for the rest. An item
// of Omarchy's menu still comes after the apps, as in Matcher.forMenu.
var OFTEN = 50
var STEP = 650000

// How well a text you opened this for before fits: 30 when it's the same, 20
// when it goes on, 11 to 13 when the query goes on by that many letters.
var SAME = 30
var LONGER = 20

function aliasMatch(alias, query) {
  var a = String(alias || "").toLowerCase()
  if (!a || !query || a.indexOf(query) !== 0) return "unmatched"
  return a === query ? "exact" : "prefix"
}

function searchTermMatch(terms, query, frecency, openedAt, nowMs) {
  if (!query || !(frecency > 1) || !openedAt || nowMs - openedAt > SEARCH_TERM_WINDOW_MS) return 0
  return (terms || []).reduce(function(best, entry) {
    var term = String(entry.term).toLowerCase(), left = query.length - term.length
    if (term === query) return SAME
    if (term.indexOf(query) === 0) return Math.max(best, LONGER)
    return term && query.indexOf(term) === 0 && left <= 3 ? Math.max(best, 10 + left) : best
  }, 0)
}

function record(candidate, at, query, hits, nowMs) {
  var frecency = candidate.frecency || 1, type = TYPE_PRIORITY[candidate.type] || 0
  // Clearing the field sorts the whole list, using only comparePlain.
  if (!query) return { candidate: candidate, at: at, frecency: frecency, type: type }
  var hit = hits && hits[candidate.id] || {}, title = hit.title || 0, subtitle = hit.subtitle || 0, keyword = hit.keyword || 0
  var alias = aliasMatch(candidate.alias, query)
  var term = searchTermMatch(candidate.searchTerms, query, frecency, candidate.openedAt, nowMs)
  var best = Math.max(title, subtitle), step = frecency >= OFTEN && best > CLEAR ? STEP * (candidate.place ? 0.15 : 1) : 0
  var fits = alias !== "unmatched" || !candidate.disabled && (best >= CLEAR || keyword >= (query.length > 2 ? CLEAR : EXACT))
  return {
    candidate: candidate, at: at, frecency: frecency, alias: alias, term: term, title: title, best: best + step, keyword: keyword,
    exactSubtitle: subtitle === EXACT,
    type: type,
    matches: alias !== "unmatched" || title + subtitle + keyword > 0,
    // A guess stays one after you picked it, but shows as if it weren't.
    guess: !fits, clear: fits || term > 0
  }
}

function byName(a, b) { return a.candidate.title.localeCompare(b.candidate.title, undefined, NAME_ORDER) }

function comparePlain(a, b) {
  return b.frecency - a.frecency || !!b.candidate.alias - !!a.candidate.alias || b.type - a.type || byName(a, b)
}

function compareMatched(a, b, titleAndTerm) {
  var used = b.frecency - a.frecency, sameTerm = (b.term === SAME) - (a.term === SAME)
  return (b.alias === "exact") - (a.alias === "exact")
    || titleAndTerm && (sameTerm || a.term === SAME && used)
    || (b.title === EXACT) - (a.title === EXACT)
    || a.title === EXACT && (b.term - a.term || comparePlain(a, b))
    || sameTerm || a.term === SAME && comparePlain(a, b)
    || b.exactSubtitle - a.exactSubtitle || a.exactSubtitle && (used || b.title - a.title || comparePlain(a, b))
    || (b.alias === "prefix") - (a.alias === "prefix")
    || (b.term === LONGER) - (a.term === LONGER)
    || (a.alias === "prefix" || a.term === LONGER) && used
    || (b.term === 13) - (a.term === 13)
    || b.best - a.best || !a.best && b.keyword - a.keyword
    || used || b.title - a.title || b.type - a.type
    || a.candidate.title.length - b.candidate.title.length || byName(a, b)
}

// The candidates in order; with a query those that match it, and the guesses
// among them, marked as such, only when nothing matches clearly or you picked them
// before: scattered letters, typos, the start of a keyword after a letter or two,
// and what is already set up.
function rank(candidates, query, options) {
  var q = String(query || "").trim().toLowerCase(), opts = options || {}
  var records = candidates.map(function(c, i) { return record(c, i, q, opts.hits, opts.nowMs) })
  if (q) {
    var clear = records.filter(function(r) { return r.matches && r.clear })
    records = clear.length ? clear : records.filter(function(r) { return r.matches })
    records.forEach(function(r) { r.candidate.guess = r.guess })
    var titleAndTerm = records.some(function(r) { return r.title === EXACT }) && records.some(function(r) { return r.term === SAME })
  }
  // Qt's sort mixes up equals, so their place decides.
  return records.sort(function(a, b) { return (q ? compareMatched(a, b, titleAndTerm) : comparePlain(a, b)) || a.at - b.at })
    .map(function(r) { return r.candidate })
}

if (typeof module !== "undefined") module.exports = { aliasMatch: aliasMatch, searchTermMatch: searchTermMatch, rank: rank }
