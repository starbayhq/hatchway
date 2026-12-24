import QtQuick
import qs.Commons
import "../services"
import "../core/OmarchyMenu.js" as OmarchyMenu
import "../core/RootSearch.js" as RootSearch

// Everything in Omarchy's own menu, as commands and as views to walk through.
Feature {
  id: menu

  loading: source.loading
  kinds: ["menu"]
  candidates: OmarchyMenu.candidates(source.tree, source.guards, source.providerItems, menu.host.hotkeys).concat([RootSearch.command({
    id: "builtin:omarchy-menu", title: "Omarchy Menu", browsable: false, keywords: ["menu", "omarchy"]
  })])

  function opened() { source.refresh() }

  function viewSpec(view) {
    return {
      layout: "list", placeholder: "Search " + view.title + "…",
      empty: {
        glyph: "\uf0c9", title: "Nothing Here", message: "Omarchy has nothing to show in " + view.title + " right now.",   // nf-fa-reorder
        action: { id: "go-back", title: "Go Back", shortcut: "↵" },
        noMatchTitle: "No Matching Items", noMatchMessage: "Nothing in " + view.title + " matches your search."
      }
    }
  }
  function sections(request) { return menu.host.root.submenu(request.view.menuId, request.query) }

  function commandActions(candidate) {
    return candidate.kind === "command" ? [{ id: "open", title: "Open Command", icon: "open" }] : OmarchyMenu.actionsFor(candidate)
  }
  function commandAbout(candidate) { return [{ label: "Command", value: candidate.action }, { label: "Opens", value: candidate.target }] }
  function commandConfirmation(action, candidate) { return action === "open" && candidate.menuId ? OmarchyMenu.confirmationFor(candidate) : null }

  function run(action, candidate, request) {
    if (action === "copy-command") {
      menu.host.clipboard.copy(candidate.action)
      return { close: true, hud: "Copied to Clipboard" }
    }
    if (candidate.kind === "command" || action === "open-in-omarchy-menu") return menu.openOriginal(candidate.menuId ? menu.routeFor(candidate) : "root")
    if (action !== "open") throw new Error("Unknown action " + action)
    if (candidate.kind === "omarchy-action") {
      if (candidate.disabled) return { toast: { style: "failure", title: candidate.title + " is already set up" } }
      menu.host.runWhenHidden(candidate.action)
      return { close: true }
    }
    var id = candidate.kind === "omarchy-link" ? candidate.target : candidate.menuId
    var item = source.tree.items[id]
    if (!item) return { toast: { style: "failure", title: "Menu " + id + " not found" } }
    if (item.provider && !OmarchyMenu.PROVIDERS[item.provider]) return menu.openOriginal(item.id)
    return { push: { kind: "menu", menuId: item.id, title: item.title || item.label } }
  }

  function openOriginal(route) {
    menu.host.whenHidden(function() { Util.execArgv(["omarchy-shell", "shell", "summon", "omarchy.menu", JSON.stringify({ menu: route })]) })
    return { close: true }
  }

  function routeFor(candidate) {
    if (candidate.kind === "omarchy-action") {
      var item = source.tree.items[candidate.menuId]
      return item && item.parent ? item.parent : "root"
    }
    return candidate.kind === "omarchy-link" ? candidate.target : candidate.menuId
  }

  OmarchyMenuSource { id: source }
}
