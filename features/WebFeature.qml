import QtQuick
import "../services"
import "../core/Web.js" as Web
import "../core/RootSearch.js" as RootSearch
import "../core/Schema.js" as Schema

// Web searches, quicklinks and web addresses typed into the search field.
Feature {
  id: web

  ready: store.loaded
  kinds: ["quicklink"]
  prefixes: ["fallback:", "link:"]
  function settingsTarget(id) { return /^(fallback:(?!quicklink:)|builtin:.+-search$)/.test(id) ? "webSearches" : "" }

  readonly property var engines: Web.engines(web.host.config.webSearches)
  readonly property var quicklinks: store.loaded ? store.doc.quicklinks : []

  candidates: web.engines.map(Web.searchCommand).concat(web.quicklinks.map(Web.quicklinkCandidate), [{
    id: "builtin:create-quicklink", title: "Create Quicklink", browsable: false, glyph: "\uf0c1",   // nf-fa-link
    keywords: ["quicklink", "bookmark", "link", "url", "search engine", "add", "new"],
    arguments: [{ name: "name", placeholder: "Name", required: true }, { name: "link", placeholder: "Link, with {query} to ask", required: true }]
  }]).map(RootSearch.command)

  // ------------------------------------------------------------- commands

  function isQuicklink(candidate) { return candidate.id.indexOf("quicklink:") === 0 }

  function commandActions(candidate) {
    if (candidate.id === "builtin:create-quicklink") return [{ id: "open", title: "Create Quicklink", icon: "open" }]
    var list = [{ id: "open", title: candidate.arguments.length ? "Search" : "Open Link", icon: candidate.arguments.length ? "search" : "open" }]
    if (!web.isQuicklink(candidate)) return list
    return list.concat([
      { id: "copy-link", title: "Copy Link", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" },
      { id: "edit-name", title: "Rename Quicklink", shortcut: "", section: "edit", icon: "edit" },
      { id: "edit-link", title: "Edit Link", shortcut: "", section: "edit", icon: "edit" },
      { id: "duplicate", title: "Duplicate Quicklink", section: "edit", icon: "link" },
      { id: "delete-entry", title: "Delete Quicklink", shortcut: "Ctrl D", section: "edit", icon: "remove", destructive: true }
    ])
  }
  function commandAbout(candidate) { return [{ label: "URL", value: candidate.url }] }

  // A held row can outlive its destination. Named commands also lag the store
  // until root search rebuilds. Direct IPC actions have no displayed row.
  function checkLink(request, url, id) {
    if ((request.targetUrl !== undefined && request.targetUrl !== url)
        || (id !== undefined && web.quicklinks.find((q) => q.id === id)?.link !== url))
      throw new Error("Quicklink changed. Select it again.")
  }

  function run(action, candidate, request) {
    var id = candidate.id.slice("quicklink:".length)
    if (web.isQuicklink(candidate)) web.checkLink(request, candidate.url, id)
    switch (action) {
      case "open":
        var values = request.arguments
        var missing = RootSearch.missingArgument(candidate.arguments, values)
        if (missing >= 0) throw new Error("Type a " + candidate.arguments[missing].placeholder.toLowerCase() + " first")
        if (candidate.id === "builtin:create-quicklink") return web.create(values.name, values.link)
        web.host.openTarget(web.target(candidate.arguments.length ? Web.fill(candidate.url, values) : candidate.url))
        return { close: true }
      case "copy-link":
        web.host.clipboard.copy(candidate.url)
        return { close: true }
      case "edit-name": return { push: { kind: "quicklink", field: "title", quicklink: id, title: "Rename " + candidate.title, value: candidate.title } }
      case "edit-link": return { push: { kind: "quicklink", field: "link", quicklink: id, title: "Link for " + candidate.title, value: candidate.url } }
      case "duplicate": return { push: { kind: "quicklink", field: "title", title: "Duplicate " + candidate.title, link: candidate.url } }
      case "delete-entry":
        var gone = web.quicklinks.find((q) => q.id === id)
        store.update(function(doc) { doc.quicklinks = doc.quicklinks.filter((q) => q.id !== id) })
        return web.host.root.deleted(candidate.id, candidate.title, () => web.save(gone))
    }
    throw new Error("Unknown action " + action)
  }

  // ----------------------------------------------------------- quicklinks

  // What was typed as a link, made complete.
  function target(text) {
    var result = Web.parseTarget(text)
    if (result.error) throw new Error(result.error)
    return result.link
  }

  function create(name, link) {
    web.save({ id: Schema.newId(web.quicklinks, Date.now()), title: name.trim(), link: web.target(link) })
    return { toast: { style: "success", title: name.trim() + " created" } }
  }

  // Replaces the one with the same id, or adds it.
  function save(quicklink) {
    store.update(function(doc) {
      var old = doc.quicklinks.find((q) => q.id === quicklink.id)
      if (old) Object.assign(old, quicklink)
      else doc.quicklinks.push(quicklink)
    })
  }

  function viewSpec(view) {
    var naming = view.field === "title"
    return {
      layout: "prompt", placeholder: naming ? "Type a name, then press ↵" : "Type a link, then press ↵",
      submitTitle: view.link ? "Save Quicklink" : naming ? "Save Name" : "Save Link",
      empty: { glyph: "\uf0c1", title: view.link || view.title, message: naming ? "The name to search for." : "Put {query} where the text you type should go." }
    }
  }

  function submit(view, text) {
    if (view.field === "title" && !text.trim()) throw new Error("Type a name first")
    if (view.link) return Object.assign({ pop: true }, web.create(text, view.link))
    if (!web.quicklinks.some((q) => q.id === view.quicklink)) throw new Error("This quicklink is gone")
    web.save({ id: view.quicklink, [view.field]: view.field === "title" ? text.trim() : web.target(text) })
    return { pop: true, toast: { style: "success", title: "Quicklink saved" } }
  }

  // -------------------------------------------------------- the typed text

  function instant(query) {
    var address = Web.parseAddress(query)
    return address && address.sure ? { id: "link", title: "Link", rows: [Web.addressCandidate(address.url)] } : null
  }

  readonly property var searches: web.engines.filter((e) => web.isOn(Web.searchCommand(e).id))
  // The quicklinks that also take the text there: only the three you use most,
  // since any of them does by its name and Tab.
  readonly property var able: web.quicklinks.filter((q) => Web.takesText(q) && !Web.parseTarget(q.link).error && web.isOn("quicklink:" + q.id))
  readonly property var takers: {
    var used = web.host.root.frecency.doc?.items || {}
    return web.able.map((q, at) => ({ link: q, at: at, used: used["quicklink:" + q.id]?.anchor || 0 }))
      .sort((a, b) => b.used - a.used || a.at - b.at).slice(0, 3).map((r) => r.link)
  }
  function fallbacks(query) {
    var address = Web.parseAddress(query)
    return (address && !address.sure ? [Web.addressCandidate(address.url)] : []).concat(Web.fallbacks(web.searches, web.takers))
  }

  // An address row's id is "link:" and the address itself.
  function rowFor(id) {
    if (/^link:https?:\/\//i.test(id)) return { url: id.slice(5) }
    var fallback = Web.fallbacks(web.searches, web.able).find((f) => f.id === id)
    if (!fallback) throw new Error("Unknown command " + id)
    return fallback
  }

  function actions(id) {
    var row = web.rowFor(id)
    if (row.id) return [{ id: "open", title: row.title, shortcut: "↵", section: "primary", icon: "search" }]
    return [{ id: "open", title: "Open Link", shortcut: "↵", section: "primary", icon: "open" },
      { id: "copy-link", title: "Copy Link", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" }, Web.SAVE_QUICKLINK]
  }
  function about(id) {
    var row = web.rowFor(id)
    return (row.id ? [{ label: "Title", value: row.title }] : []).concat([{ label: "URL", value: row.url }])
  }

  function perform(action, id, request) {
    var row = web.rowFor(id)
    if (id.startsWith("fallback:quicklink:")) web.checkLink(request, row.url)
    if (action === "save-quicklink") return Web.quicklinkPrompt(row.id ? "" : row.url)
    var target = row.id ? web.target(Web.fill(row.url, { [Web.placeholders(row.url)[0]]: request.query })) : web.target(row.url)
    if (id.startsWith("fallback:quicklink:")) web.host.root.recordVisit(id.slice("fallback:".length), "", request.query)
    else web.host.root.remember(request.query)
    if (action === "copy-link") {
      web.host.clipboard.copy(row.url)
      return { close: true }
    }
    web.host.browser.open(target)
    return { close: true }
  }

  Store { id: store; host: web.host; document: "quicklinks" }
  Component.onCompleted: web.host.register("quicklinks", { getAll: () => web.quicklinks })
}
