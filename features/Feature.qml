import QtQuick

// One self-contained part of Hatchway: the commands it adds to root search, the
// view it opens, the rows in it and what they do. Backend.qml routes each
// request to the feature that owns the view or the row, so a new feature is a
// file here and one line there.
//
// A row is a candidate: {id, title, subtitle, glyph, typeLabel, …}. An action is
// {id, title, icon (core/Icons.js), shortcut (core/Keymap.js), section,
// destructive}; the first one is ↵. What an action returns is an outcome:
//   {close, hud}                 close the launcher, with a message
//   {push: {kind, title, …}}     open a view
//   {rootQuery}                  edit this text in All
//   {toast: {style, title, actions}, pop}
//   {confirm: {title, message, primary, destructive}}
// Throw an Error to show its message as a failure.
Item {
  id: feature

  // Backend.qml: config, stores, clipboard, browser and the rest.
  required property var host
  property bool ready: true
  property bool loading: false

  // ------------------------------------------------------- in root search

  // Its commands (RootSearch.command) and the Omarchy commands they replace
  // unless you disable them or gave those another action.
  property var candidates: []
  property var supersedes: []
  onCandidatesChanged: feature.host.rebuildSoon()
  onSupersedesChanged: feature.host.rebuildSoon()
  // Whether you left the command enabled.
  function isOn(id) { return feature.host.settings.doc?.commands[id]?.enabled !== false }

  // For commands that can change in place. Give only the changed ones a new
  // targetKey, keeping command text out of the list and other choices valid.
  property var targets: null
  function trackTargets(same) {
    var next = Object.create(null), revision = (feature.targets?.revision || 0) + 1
    feature.candidates.forEach(function(c) {
      if (next[c.id]) return  // Root search keeps the first occurrence.
      var old = feature.targets?.byId[c.id]
      c.targetKey = old && same(old, c) ? old.targetKey : String(revision)
      next[c.id] = c
    })
    feature.targets = { byId: next, revision: revision }
  }

  // Root search may still have the previous list. Check both its command
  // and the displayed row, including when a question is answered.
  function checkTarget(candidate, request, message) {
    var current = feature.targets.byId[candidate.id]
    if (!current || current.targetKey !== candidate.targetKey
        || (request.targetKey !== undefined && request.targetKey !== current.targetKey))
      throw new Error(message)
  }

  // The command's own actions, About rows and question to ask first. `candidate`
  // carries the user's alias, ranking and whether it runs (RootSearch.decorate).
  // A request from the UI carries the displayed row's targetKey (its URL by
  // default). Check it before using arguments if the target can change in place.
  function commandActions(candidate) { return [{ id: "open", title: "Open Command", icon: "open" }] }
  // A Settings section or key for the action panel of a command or row.
  function settingsTarget(id) { return "" }
  function commandAbout(candidate) { return [] }
  function commandConfirmation(action, candidate, request) { return null }
  // Any of those actions; "open" is ↵. request: {id, action, query, arguments}.
  function run(action, candidate, request) { return { push: { kind: feature.kinds[0], title: candidate.viewTitle || candidate.title } } }

  // A section made from the text itself, above the results.
  function instant(query) { return null }
  // Rows that offer to do something with the text, below them. A manual
  // row must be picked explicitly. request.rawQuery keeps the outer spaces.
  function fallbacks(query) { return [] }

  // ------------------------------------------------------------- its views

  // The view kinds it answers for, and how each looks: {layout: "list" | "split"
  // (with detail()) | "grid" (optional cellTitle(id) for the selection)
  // | "prompt" (one line of text, then submit()),
  // placeholder, filters: [{id, title}], empty (core/EmptyStates.js), …}.
  // Set restoreById if Back should follow a moved item instead of its position.
  property var kinds: []
  property var view: ({ layout: "list" })
  function viewSpec(view) { return feature.view }
  // Set, its first command has the global shortcut "hatchway:<hotkey>".
  property string hotkey: ""
  // About to show, also with the launcher; and the launcher opening on anything.
  function entering(view) {}
  function opened() {}

  // Its rows for {query, filter, view}: [{id, title, rows: [candidate]}].
  function sections(request) { return [] }
  // Override this instead when the answer takes a while: callback(sections) once,
  // and not after cancelSearch().
  function search(request, callback) { callback(feature.sections(request)) }
  function cancelSearch() {}
  function submit(view, text) { return { pop: true } }

  // ------------------------------------------- rows that aren't commands

  // What their ids start with, like "clipboard:".
  property var prefixes: []
  function actions(id) { return [] }
  function about(id, request) { return [] }
  function detail(id) { return null }
  function confirmation(action, id, request) { return null }
  function perform(action, id, request) { throw new Error("Unknown action " + action) }
}
