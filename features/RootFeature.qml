import QtQuick
import "../services"
import "../core/RootSearch.js" as RootSearch
import "../core/Matcher.js" as Matcher
import "../core/Ranker.js" as Ranker
import "../core/Frecency.js" as Frecency
import "../core/Schema.js" as Schema

// Root search: every feature's commands in one list, ranked by use, with
// aliases, favorites and disabled commands. Opening one is its feature's job.
Feature {
  id: root

  readonly property var deps: ({ Matcher: Matcher, Ranker: Ranker, Frecency: Frecency })
  property var all: []
  property var byId: ({})
  property var owners: ({})
  property int revision: 0

  ready: frecency.loaded
  kinds: ["root", "alias"]

  function viewSpec(view) {
    if (view.kind === "alias") return {
      layout: "prompt", placeholder: "Type an alias, then press ↵", submitTitle: "Save Alias", oneWord: true,
      empty: { glyph: "\uf02b", title: view.title, message: "Typing the alias exactly in the root search puts this command on top. Leave it empty to remove it." }   // nf-fa-tag
    }
    return {
      layout: "list", placeholder: "Search for apps and commands…", filters: root.host.config.rootFilter ? RootSearch.FILTERS : null, restoreById: true,
      empty: {
        title: "Nothing to Show", message: "Your apps and commands show up here.",
        noMatchTitle: "No Results", noMatchMessage: "Nothing matches your search.",
        showAll: "Show All", filterMessage: "Everything else is hidden right now.", filterNoMatchMessage: "Other kinds of results may match."
      }
    }
  }

  // ------------------------------------------------------------ the list

  function rebuild() {
    var next = [], byId = ({}), owners = ({}), gone = ({})
    root.host.features.forEach(function(f) { if (f.candidates.some((c) => f.isOn(c.id))) f.supersedes.forEach(function(id) { gone[id] = true }) })
    root.host.features.forEach(function(f) {
      f.candidates.forEach(function(c) {
        if (gone[c.id] && !c.changed || byId[c.id]) return
        next.push(c)
        byId[c.id] = c
        owners[c.id] = f
      })
    })
    // The old search index can never be reused, even if we stay closed.
    Matcher.forget(root.all)
    root.all = next
    root.byId = byId
    root.owners = owners
    root.revision++
  }

  function context() {
    var settings = root.host.settings
    return {
      commands: settings.loaded ? settings.doc.commands : ({}),
      frecency: frecency.loaded ? frecency.doc.items : ({}),
      running: root.host.runningApps,
      nowMs: Date.now()
    }
  }

  function decorated(id) {
    var c = root.byId[id]
    if (!c) throw new Error("Unknown command " + id)
    return RootSearch.decorate(c, root.context(), root.deps)
  }

  function sections(request) {
    if (request.view && request.view.kind === "alias") return []
    var query = String(request.query || "")
    var ctx = Object.assign(root.context(), { filter: String(request.filter || "all") })
    var trimmed = query.trim()
    if (trimmed && ctx.filter !== "applications") ctx.setting = root.host.settingsView.match(trimmed)
    if (trimmed && ctx.filter === "all") {
      ctx.instant = []
      ctx.fallbacks = []
      root.host.features.forEach(function(f) {
        var instant = f.instant(query), fallbacks = f.fallbacks(trimmed)
        if (instant) ctx.instant.push(instant)
        if (fallbacks.length) ctx.fallbacks.push(...fallbacks)
      })
    }
    return RootSearch.rootSections(root.all, query, ctx, root.deps)
  }

  // The inside of an Omarchy menu, which has root search's ranking too.
  function submenu(menuId, query) { return RootSearch.submenuSections(root.all, menuId, query, root.context(), root.deps) }

  // ------------------------------------------------------------- one row

  function settingsTarget(id) { return root.owners[id]?.settingsTarget(id) || "" }
  function actions(id) {
    var c = root.decorated(id)
    return RootSearch.actionsFor(c, root.owners[id].commandActions(c))
  }
  function about(id) {
    var c = root.decorated(id)
    return RootSearch.aboutFor(c, root.owners[id].commandAbout(c), Date.now())
  }
  function confirmation(action, id, request) { return root.owners[id] ? root.owners[id].commandConfirmation(action, root.decorated(id), request) : null }

  function perform(action, id, request) {
    var c = root.decorated(id)
    switch (action) {
      case "favorite-add": return root.moveFavorite(id, action, "Added to Favorites")
      case "favorite-remove": return root.moveFavorite(id, action, "Removed from Favorites")
      case "favorite-up": return root.moveFavorite(id, action, "Moved Up")
      case "favorite-down": return root.moveFavorite(id, action, "Moved Down")
      case "set-alias": return { push: { kind: "alias", commandId: id, title: "Alias for " + c.title, value: c.alias } }
      case "remove-alias":
        root.setAlias(id, "", request.alias)
        return { toast: { style: "success", title: "Alias removed" } }
      case "reset-ranking":
        frecency.update(function(doc) { delete doc.items[id] })
        return { toast: { style: "success", title: "Ranking reset" } }
      case "disable":
        root.updateCommand(id, function(s) { s.enabled = false })
        return { toast: { style: "success", title: c.title + " disabled", actions: [
          { id: "undo", title: "Undo", done: c.title + " enabled", run: function() { root.updateCommand(id, function(s) { delete s.enabled }) } }
        ] } }
    }
    var outcome = root.owners[id].run(action, c, request) || {}
    // What only asked or complained wasn't used.
    var used = !outcome.confirm && !(outcome.toast && outcome.toast.style === "failure")
    if (used && (action === "open" || action === "open-new")) root.recordVisit(id, request.query)
    return outcome
  }

  function moveFavorite(id, action, done) {
    root.host.settings.update(function(doc) {
      var orders = RootSearch.reorderFavorites(doc.commands, id, action)
      for (var key in orders) root.patch(doc.commands, key, function(s) {
        if (orders[key] === null) delete s.favoriteOrder
        else s.favoriteOrder = orders[key]
      })
    })
    return { toast: { style: "success", title: done } }
  }

  // An entry with nothing set goes away.
  function patch(commands, id, change) {
    var entry = commands[id] || {}
    change(entry)
    if (Object.keys(entry).length) commands[id] = entry
    else delete commands[id]
  }

  function updateCommand(id, change) {
    root.host.settings.update(function(doc) { root.patch(doc.commands, id, change) })
    root.host.rebuildSoon()
  }

  function setAlias(id, text, previous) {
    var alias = String(text).trim().toLowerCase()
    if (/\s/.test(alias)) throw new Error("An alias cannot contain spaces")
    var commands = root.host.settings.doc.commands
    if (previous !== undefined && RootSearch.aliasOf(commands[id]) !== previous)
      throw new Error("Alias changed. Select it again.")
    for (var other in commands)
      if (alias && other !== id && RootSearch.aliasOf(commands[other]) === alias)
        throw new Error("Alias “" + alias + "” is already used by " + ((root.byId[other] || {}).title || other))
    root.updateCommand(id, function(s) { if (alias) s.alias = alias; else delete s.alias })
    return alias
  }

  function submit(view, text) {
    if (!root.byId[view.commandId]) throw new Error("This command is gone")
    var alias = root.setAlias(view.commandId, text, view.value)
    return { pop: true, toast: { style: "success", title: alias ? "Alias saved" : "Alias removed" } }
  }

  // The toast for a command that was deleted, like a quicklink. Its alias and
  // ranking go too, and come back when `restore` does.
  function deleted(id, title, restore) {
    var kept = root.host.settings.doc.commands[id], visits = frecency.doc.items[id]
    if (kept) root.host.settings.note(function(doc) { delete doc.commands[id] })
    if (visits) frecency.note(function(doc) { delete doc.items[id] })
    return { toast: { style: "success", title: title + " deleted", actions: [{ id: "undo", title: "Undo", done: title + " restored", run: function() {
      restore()
      if (kept) root.host.settings.note(function(doc) { doc.commands[id] = kept })
      if (visits) frecency.note(function(doc) { doc.items[id] = visits })
    } }] } }
  }

  // ----------------------------------------------------- use and history

  // The command is found by `query` from now on, but not by text that was `given` to it.
  function recordVisit(id, query, given) {
    var typed = given || query
    frecency.note(function(doc) {
      doc.items[id] = Frecency.recordVisit(doc.items[id] || null, Date.now(), query || "")
      if (typed) doc.searchHistory = Schema.pushSearchHistory(doc.searchHistory, typed)
    })
  }

  // ↑ on an empty root brings these back.
  function remember(query) {
    if (query) frecency.note(function(doc) { doc.searchHistory = Schema.pushSearchHistory(doc.searchHistory, query) })
  }
  function forget(queries) {
    frecency.note(function(doc) { doc.searchHistory = doc.searchHistory.filter(function(q) { return queries.indexOf(q) < 0 }) })
  }

  readonly property alias frecency: frecency
  Store { id: frecency; host: root.host; document: "frecency"; onReloaded: root.host.rebuildSoon() }

  Component.onCompleted: {
    root.host.register("frecency", {
      visit: function(data) { root.recordVisit(String(data.id), String(data.query || "")); return null },
      get: function(data) {
        var entry = frecency.doc.items[String(data && data.id || "")]
        return entry ? { anchor: entry.anchor, openedAt: entry.openedAt, score: Frecency.score(entry.anchor, Date.now() / 1000), searchTerms: entry.searchTerms } : null
      }
    })
  }
}
