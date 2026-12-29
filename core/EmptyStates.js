// What a view says when it has no rows: nothing here yet, nothing matches, or
// a filter hides the rest. Each feature words its own; ui/EmptyState.qml draws it.

var NO_MATCH = "\uf002"                 // nf-fa-search

function state(glyph, title, message, action) {
  return { glyph: glyph || "", logo: !glyph, title: title, message: message || "", action: action || null }
}

// `empty` is the view's wording: {glyph, title, message, action, noMatchTitle,
// noMatchMessage, showAll, filterMessage, filterNoMatchMessage}. ctx: {query,
// filter, filterTitle, loading, prompt, searchError}. The query is never repeated back: it
// is right there in the search field. ↵ runs the action, as it does a row's.
function forView(empty, ctx) {
  if (ctx.prompt) return state(empty.glyph, empty.title, empty.message)
  if (ctx.loading) return state("", "Loading…")
  if (ctx.searchError) return state(empty.glyph, ctx.searchError, empty.message,
    empty.retry ? { id: "retry", title: "Retry", shortcut: "↵" } : null)
  const searching = ctx.query.trim() !== ""
  if (ctx.filter !== "all") {
    const showAll = { id: "show-all", title: empty.showAll, shortcut: "↵" }
    return searching ? state(NO_MATCH, "No Matching " + ctx.filterTitle, empty.filterNoMatchMessage, showAll)
      : state(empty.glyph, "No " + ctx.filterTitle, empty.filterMessage, showAll)
  }
  if (searching) return state(NO_MATCH, empty.noMatchTitle, empty.noMatchMessage, { id: "clear-search", title: "Clear Search", shortcut: "↵" })
  return state(empty.glyph, empty.title, empty.message, empty.action)
}

if (typeof module !== "undefined") module.exports = { forView: forView }
