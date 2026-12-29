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
    if (web.isQuicklink(candidate))
      list.push({ id: "copy-link", title: candidate.arguments.length ? "Copy Template" : "Copy Link",
        shortTitle: candidate.arguments.length ? "Template" : "", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" })
    if (candidate.arguments.length) list.push(Web.COPY_SEARCH)
    if (/^https?:\/\//i.test(candidate.url)) list.push(Web.OPEN_PRIVATE)
    if (!web.isQuicklink(candidate)) return list
    return list.concat([
      { id: "edit-name", title: "Rename Quicklink", shortcut: "Ctrl R", section: "edit", icon: "edit" },
      { id: "edit-link", title: "Edit Link", shortcut: "Ctrl E", section: "edit", icon: "edit" },
      { id: "edit-tags", title: "Edit Tags", shortcut: "Ctrl Shift T", section: "edit", icon: "tags" },
      { id: "duplicate", title: "Duplicate Quicklink", section: "edit", icon: "link" },
      { id: "delete-entry", title: "Delete Quicklink", shortcut: "Ctrl D", section: "edit", icon: "remove", destructive: true }
    ])
  }
  function commandAbout(candidate) {
    var rows = [{ label: "URL", value: candidate.url }]
    if (candidate.tags?.length) rows.push({ label: "Tags", value: candidate.tags.join(", ") })
    return rows
  }

  // A held row can outlive its destination. Named commands also lag the store
  // until root search rebuilds. Direct IPC actions have no displayed row.
  function checkLink(request, url) {
    var target = request.targetKey ?? request.targetUrl
    if (target !== undefined && target !== url) throw new Error("Quicklink changed. Select it again.")
  }

  function run(action, candidate, request) {
    if (web.isQuicklink(candidate)) {
      var id = candidate.id.slice("quicklink:".length)
      var at = web.quicklinks.findIndex((q) => q.id === id), current = web.quicklinks[at]
      if (!current || current.link !== candidate.url) throw new Error("Quicklink changed. Select it again.")
      web.checkLink(request, current.link)
    }
    if (!web.commandActions(candidate).some((a) => a.id === action)) throw new Error("Unknown action " + action)
    switch (action) {
      case "open":
      case "open-private":
      case "copy":
        var values = request.arguments
        var missing = RootSearch.missingArgument(candidate.arguments, values)
        if (missing >= 0) throw new Error("Type a " + candidate.arguments[missing].placeholder.toLowerCase() + " first")
        if (candidate.id === "builtin:create-quicklink") return web.create(values.name, values.link)
        return web.useLink(action, candidate.arguments.length ? Web.fill(candidate.url, values) : candidate.url)
      case "copy-link":
        web.host.clipboard.copy(candidate.url)
        return { close: true }
      case "edit-name": return { push: { kind: "quicklink", field: "title", quicklink: id, title: "Rename " + current.title, value: current.title } }
      case "edit-link": return { push: { kind: "quicklink", field: "link", quicklink: id, title: "Link for " + current.title, value: current.link } }
      case "edit-tags": return { push: { kind: "quicklink", field: "tags", quicklink: id, title: "Tags for " + current.title, value: (current.tags || []).join(", ") } }
      case "duplicate": return { push: { kind: "quicklink", field: "title", title: "Duplicate " + current.title, link: current.link, tags: current.tags } }
      case "delete-entry":
        web.update(function(doc) { doc.quicklinks.splice(at, 1) })
        // File order breaks ties for the three searches below the results.
        return web.host.root.deleted(candidate.id, current.title, () => web.update(function(doc) {
          if (doc.quicklinks.some((q) => q.id === id)) throw new Error("Can't restore this quicklink. Its ID is in use.")
          doc.quicklinks.splice(at, 0, current)
        }))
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

  function useLink(action, text) {
    var target = web.target(text)
    if (action === "copy" || action === "copy-link") web.host.clipboard.copy(target)
    else if (action === "open-private") web.host.browser.open(target, true)
    else if (action === "open") web.host.openTarget(target)
    else throw new Error("Unknown action " + action)
    return { close: true }
  }

  function create(name, link, tags) {
    if (tags !== undefined && !Schema.strings(tags)) throw new Error("Quicklink tags must be a list of strings")
    var quicklink = { id: Schema.newId(web.quicklinks, Date.now()), title: name.trim(), link: web.target(link) }
    if (tags?.length) quicklink.tags = tags.slice()
    web.update(function(doc) { doc.quicklinks.push(quicklink) })
    return { toast: { style: "success", title: name.trim() + " created" } }
  }

  // Return to the edited command with its new fields, even if the next
  // key arrives before the usual batch of catalog changes.
  function update(change) {
    store.update(change)
    web.host.rebuildNow()
  }

  function viewSpec(view) {
    if (view.field === "tags") return {
      layout: "prompt", placeholder: "Tags, separated by commas…", submitTitle: "Save Tags",
      empty: { glyph: "\uf02c", title: view.title, message: "Search by #tag. Clear the field to remove all tags." }
    }
    var naming = view.field === "title"
    return {
      layout: "prompt", placeholder: naming ? "Type a name, then press ↵" : "Type a link, then press ↵",
      submitTitle: view.link ? "Save Quicklink" : naming ? "Save Name" : "Save Link",
      empty: { glyph: "\uf0c1", title: view.link || view.title, message: naming ? "The name to search for." : "Put {query} where the text you type should go." }
    }
  }

  function submit(view, text) {
    if (view.field === "title" && !text.trim()) throw new Error("Type a name first")
    if (view.link) return Object.assign({ pop: true }, web.create(text, view.link, view.tags))
    web.update(function(doc) {
      var current = doc.quicklinks.find((q) => q.id === view.quicklink)
      if (!current) throw new Error("This quicklink is gone")
      var previous = view.field === "tags" ? (current.tags || []).join(", ") : current[view.field]
      if (previous !== view.value) throw new Error("Quicklink changed. Select it again.")
      if (view.field === "tags") {
        var tags = Web.parseTags(text)
        if (tags.length) current.tags = tags
        else delete current.tags
      } else if (view.field === "title") current.title = text.trim()
      else if (view.field === "link") current.link = web.target(text)
      else throw new Error("Unknown quicklink field")
    })
    return { pop: true, toast: { style: "success", title: "Quicklink saved" } }
  }

  // -------------------------------------------------------- the typed text

  function instant(query) {
    var address = Web.parseAddress(query)
    return address && address.sure ? { id: "link", title: "Link", rows: [Web.addressCandidate(address.url)] } : null
  }

  readonly property var searches: web.engines.filter((e) => web.isOn(Web.searchCommand(e).id)).map(Web.searchFallback)
  // The quicklinks that also take the text there: only the three you use most,
  // since any of them does by its name and Tab.
  readonly property var able: web.quicklinks.filter((q) => Web.takesText(q) && !Web.parseTarget(q.link).error && web.isOn("quicklink:" + q.id))
  readonly property var choices: Web.searchChoices(web.searches, web.able, web.host.root.frecency.doc?.items || {})
  function fallbacks(query) {
    var address = Web.parseAddress(query)
    var rows = /^\d{1,5}$/.test(query) && Number(query) <= 65535 ? web.choices.ports : web.choices.text
    return address && !address.sure ? [Web.addressCandidate(address.url)].concat(rows) : rows
  }

  // An address row's id is "link:" and the address itself.
  function rowFor(id) {
    if (/^link:https?:\/\//i.test(id)) return { url: id.slice(5) }
    // The footer asks on every key. Only look beyond the displayed
    // searches for a direct request or an item that moved out of the top three.
    var fallback = web.choices.text.find((f) => f.id === id) || web.choices.ports.find((f) => f.id === id)
    if (fallback) return fallback
    var link = web.able.find((q) => "fallback:quicklink:" + q.id === id)
    if (link) return Web.quicklinkFallback(link)
    throw new Error("Unknown command " + id)
  }

  function actions(id) {
    var row = web.rowFor(id)
    if (row.id) return [{ id: "open", title: row.title, shortcut: "↵", section: "primary", icon: "search" }, Web.COPY_SEARCH, Web.OPEN_PRIVATE]
    return [{ id: "open", title: "Open Link", shortcut: "↵", section: "primary", icon: "open" },
      { id: "copy-link", title: "Copy Link", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" }, Web.SAVE_QUICKLINK, Web.OPEN_PRIVATE]
  }
  function about(id) {
    var row = web.rowFor(id)
    return (row.id ? [{ label: "Title", value: row.title }] : []).concat([{ label: "URL", value: row.url }])
  }

  function perform(action, id, request) {
    var row = web.rowFor(id)
    if (id.startsWith("fallback:quicklink:")) web.checkLink(request, row.url)
    if (!row.id && action === "save-quicklink") return Web.quicklinkPrompt(row.url)
    if (row.id && !request.query) throw new Error("Type a query first")
    var outcome = web.useLink(action, row.id ? Web.fill(row.url, { [Web.placeholders(row.url)[0]]: request.query }) : row.url)
    if (action === "open") {
      if (id.startsWith("fallback:quicklink:")) web.host.root.recordVisit(id.slice("fallback:".length), "", request.query)
      else web.host.root.remember(request.query)
    }
    return outcome
  }

  Store { id: store; host: web.host; document: "quicklinks" }
  Component.onCompleted: web.host.register("quicklinks", { getAll: () => web.quicklinks })
}
