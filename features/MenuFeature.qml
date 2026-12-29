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

  // An extension or provider can replace a command without changing its ID.
  readonly property string changed: "Menu item changed. Select it again."
  onCandidatesChanged: menu.trackTargets((old, c) =>
    old.kind === c.kind && old.action === c.action && old.target === c.target && old.provider === c.provider
      && old.disabled === c.disabled && old.title === c.title && old.subtitle === c.subtitle)

  function opened() { source.refresh() }

  function viewSpec(view) {
    var item = source.tree.items[view.menuId]
    var title = item?.title || item?.label || view.title
    return {
      layout: "list", restoreById: true, title: title, placeholder: "Search " + title + "…",
      empty: {
        glyph: "\uf0c9", title: "Nothing Here", message: "Omarchy has nothing to show in " + title + " right now.",   // nf-fa-reorder
        action: { id: "go-back", title: "Go Back", shortcut: "↵" },
        noMatchTitle: "No Matching Items", noMatchMessage: "Nothing in " + title + " matches your search."
      }
    }
  }
  function sections(request) { return menu.host.root.submenu(request.view.menuId, request.query) }

  function commandActions(candidate) {
    return candidate.kind === "command" ? [{ id: "open", title: "Open Command", icon: "open" }] : OmarchyMenu.actionsFor(candidate)
  }
  function commandAbout(candidate) { return [{ label: "Command", value: candidate.action }, { label: "Opens", value: candidate.target }] }
  function commandConfirmation(action, candidate, request) {
    if (action !== "open" || !candidate.menuId) return null
    menu.checkTarget(candidate, request, menu.changed)
    return OmarchyMenu.confirmationFor(candidate)
  }

  function run(action, candidate, request) {
    menu.checkTarget(candidate, request, menu.changed)
    if (action === "copy-command") {
      menu.host.clipboard.copy(candidate.action)
      return { close: true }
    }
    if (candidate.kind === "command" || action === "open-in-omarchy-menu") return menu.openOriginal(candidate.menuId ? menu.routeFor(candidate) : "root")
    if (action !== "open") throw new Error("Unknown action " + action)
    if (candidate.kind === "omarchy-action") {
      if (request.targetKey !== undefined && source.checkingAction(candidate))
        throw new Error("Still checking this command. Try again.")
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
    if (candidate.kind === "omarchy-action") return candidate.menuPath[candidate.menuPath.length - 1] || "root"
    return candidate.kind === "omarchy-link" ? candidate.target : candidate.menuId
  }

  OmarchyMenuSource { id: source }
}
