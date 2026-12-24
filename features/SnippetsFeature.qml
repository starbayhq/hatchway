import QtQuick
import Quickshell
import Quickshell.Io
import "../services"
import "../core/Snippets.js" as Snippets
import "../core/RootSearch.js" as RootSearch

// Snippets: saved text, filled in and pasted. Nothing watches what
// you type in other apps; an alias finds a snippet in root search.
Feature {
  id: snippets

  ready: store.loaded
  kinds: ["snippets", "snippet"]
  hotkey: "snippets"
  prefixes: ["snippet:"]

  readonly property var list: store.loaded ? store.doc.snippets : []
  function current(id) { return snippets.list.filter(function(s) { return s.id === id })[0] }

  candidates: [
    { id: "builtin:search-snippets", title: "Search Snippets", glyph: Snippets.GLYPH, viewTitle: "Snippets", keywords: ["text", "template", "paste"] },
    { id: "builtin:create-snippet", title: "Create Snippet", browsable: false, glyph: Snippets.GLYPH, keywords: ["new", "add", "text", "template"],
      arguments: [{ name: "name", placeholder: "Name", required: true }, { name: "text", placeholder: "Text", required: true }] }
  ].concat(snippets.list.map(Snippets.candidate)).map(RootSearch.command)

  function viewSpec(view) {
    if (view.kind === "snippet") return {
      layout: "prompt", placeholder: "Type a name, then press ↵", submitTitle: "Save Snippet",
      empty: { glyph: Snippets.GLYPH, title: view.title, message: "The name to search for." }
    }
    return {
      layout: "split", placeholder: "Search snippets…",
      empty: {
        glyph: Snippets.GLYPH, title: "No Snippets Yet", message: "Create Snippet in the root search saves text you use a lot.",
        noMatchTitle: "No Matching Snippets", noMatchMessage: "No name or text matches your search."
      }
    }
  }

  // Its rows are the root commands themselves, with their ranking and actions.
  function sections(request) {
    var root = snippets.host.root, context = root.context()
    return Snippets.sections(snippets.candidates.filter(function(c) { return c.snippet })
      .map(function(c) { return Object.assign(RootSearch.decorate(c, context, root.deps), { typeLabel: "" }) }), request.query)
  }
  function actions(id) { return snippets.host.root.actions(id) }
  function about(id) { return snippets.host.root.about(id) }
  function perform(action, id, request) { return snippets.host.root.perform(action, id, request) }
  function detail(id) {
    var c = snippets.candidates.filter(function(c) { return c.id === id })[0]
    var asked = c.arguments.map(function(a) { return a.name }).join(", ")
    return { text: c.snippet.text, image: "", color: "", info: [{ label: "Name", value: c.title }].concat(asked ? [{ label: "Asks for", value: asked }] : []) }
  }

  function commandActions(candidate) {
    if (!candidate.snippet) return [{ id: "open", title: candidate.arguments.length ? candidate.title : "Open Command", icon: "open" }]
    var app = snippets.host.activeApp()
    return Snippets.actionsFor(app ? app.name : "")
  }

  function run(action, candidate, request) {
    // Root search catches up with a change a moment later.
    var s = candidate.snippet ? snippets.current(candidate.snippet.id) : null, values = request.arguments || {}
    if (candidate.snippet && !s) throw new Error("This snippet is gone")
    switch (action) {
      case "open":
      case "copy":
        var missing = RootSearch.missingArgument(candidate.arguments, values)
        if (missing >= 0) throw new Error("Type a " + candidate.arguments[missing].placeholder.toLowerCase() + " first")
        if (candidate.id === "builtin:search-snippets") return { push: { kind: "snippets", title: candidate.viewTitle } }
        if (!s) {
          snippets.save({ title: values.name.trim(), text: values.text })
          return { toast: { style: "success", title: values.name.trim() + " created" } }
        }
        snippets.fill(s.text, values, action === "open")
        return action === "open" ? { close: true } : { close: true, hud: "Copied to Clipboard" }
      case "edit-text":
        writer.edit(s)
        return { close: true }
      case "edit-title": return { push: { kind: "snippet", title: "Rename " + s.title, value: s.title, snippet: { id: s.id } } }
      case "delete-entry":
        store.update(function(doc) { doc.snippets = doc.snippets.filter(function(x) { return x.id !== s.id }) })
        Quickshell.execDetached(["rm", "-f", "--", snippets.draft(s.id)])
        return snippets.host.root.deleted(candidate.id, s.title, function() { snippets.save(s) })
    }
    throw new Error("Unknown action " + action)
  }

  // Changes the snippet with this id, or adds one.
  function save(fields) {
    store.update(function(doc) {
      var old = doc.snippets.filter(function(s) { return s.id === fields.id })[0]
      if (old) Object.assign(old, fields)
      else doc.snippets.push(Object.assign({ id: Date.now().toString(36) }, fields))
    })
  }

  // view.snippet: {id} to rename, or {text} to save under the typed name.
  function submit(view, text) {
    if (!text.trim()) throw new Error("Type a name first")
    snippets.save(Object.assign({ title: text.trim() }, view.snippet))
    return { pop: true, toast: { style: "success", title: "Snippet saved" } }
  }

  // Copies the text with its placeholders filled in, or pastes it, unless the
  // launcher opens again before the clipboard has been read.
  function opened() { clipboardReader.cancel() }
  function fill(text, values, paste) {
    var window = snippets.host.windows.front
    function done(clipboard) {
      var send = paste ? snippets.host.clipboard.paste : snippets.host.clipboard.copy
      send(Snippets.expand(text, {
        now: new Date(), values: values, clipboard: clipboard,
        clock: { "12h": "h:mm AP", "24h": "HH:mm" }[snippets.host.config.clockFormat] || Qt.locale().timeFormat(Locale.ShortFormat),
        formatDate: function(date, format) { return date.toLocaleString(Qt.locale(), format) }
      }), "", window)
    }
    clipboardReader.cancel()
    if (text.indexOf("{clipboard") >= 0) clipboardReader.queue({ script: "timeout 2s wl-paste --no-newline --type text", done: done })
    else done("")
  }
  Script { id: clipboardReader }

  // The launcher's field has one line, so a text is edited in a private file, and
  // every save of it comes back until the shell restarts.
  function draft(id) { return snippets.host.paths.runtime + "/snippet-" + id + ".txt" }
  property var drafts: []
  Process {
    id: writer
    property var snippet: null
    function edit(s) {
      writer.snippet = s
      writer.command = ["bash", "-lc", 'umask 077; cat >"$1.part" && mv -- "$1.part" "$1" && { omarchy-launch-editor "$1" </dev/null &>/dev/null & }', "hatchway-snippet", snippets.draft(s.id)]
      writer.stdinEnabled = true
      writer.running = true
    }
    onStarted: {
      write(writer.snippet.text + "\n")
      writer.stdinEnabled = false
    }
    onExited: if (snippets.drafts.indexOf(writer.snippet.id) < 0) snippets.drafts = snippets.drafts.concat([writer.snippet.id])
  }
  Instantiator {
    model: snippets.drafts
    FileView {
      required property string modelData
      path: snippets.draft(modelData)
      watchChanges: true
      printErrors: false
      onFileChanged: reload()
      onLoaded: {
        var s = snippets.current(modelData)
        if (s && Snippets.edited(s.text, text()) !== s.text) snippets.save({ id: s.id, text: Snippets.edited(s.text, text()) })
      }
    }
  }

  Store { id: store; host: snippets.host; document: "snippets" }
}
