import QtQuick
import "../services"
import "../core/Themes.js" as Themes
import "../core/RootSearch.js" as RootSearch

// Switch Theme, for Omarchy's themes.
Feature {
  id: themes

  loading: source.loading
  kinds: ["theme"]
  hotkey: "theme"
  prefixes: ["theme:"]
  candidates: [RootSearch.command({
    id: "builtin:switch-theme", title: "Switch Theme", glyph: "\uf1fc",   // nf-fa-paint_brush
    keywords: ["change theme", "themes", "appearance", "colors", "colours", "dark mode", "light mode", "omarchy"]
  })]
  supersedes: ["omarchy:appearance.theme"]
  // Names only, flush left, opening on the current one.
  view: ({
    layout: "split", placeholder: "Search themes…", iconless: true, startOnChecked: true, loading: themes.loading,
    empty: {
      glyph: "\uf1fc", title: "No Themes Found", message: "Themes you add to Omarchy show up here.",
      noMatchTitle: "No Matching Themes", noMatchMessage: "No installed theme has that name."
    }
  })

  function entering() { source.refresh() }
  function sections(request) { return Themes.sections(source.themes, source.current, request.query) }

  function themeFor(id) {
    var theme = source.themes.find((t) => "theme:" + t.slug === id)
    if (!theme) throw new Error("No such theme")
    return theme
  }
  function actions(id) { return Themes.actionsFor(themes.themeFor(id), source.current) }
  function detail(id) { return Themes.detail(themes.themeFor(id), source.current) }
  function about(id) { return themes.detail(id).info }
  function perform(action, id) {
    source.apply(themes.themeFor(id).slug)
    return { close: true }
  }

  ThemeSource {
    id: source
    onLoaded: themes.host.rowsChanged("theme")
  }
}
