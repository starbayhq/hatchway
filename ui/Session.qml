import QtQuick
import Quickshell
import "../core/EmptyStates.js" as EmptyStates
import "../core/Keymap.js" as Keymap
import "../core/RootSearch.js" as RootSearch
import "../core/Rows.js" as Rows
import "../core/Schema.js" as Schema
import "../core/ScriptCommands.js" as ScriptCommands

// What the launcher is doing, apart from how it looks: the views you went
// through, the search and its results, the selection, the open popup, and what
// every key and click does. LauncherWindow and Header draw it.
Item {
  id: session

  required property var backend
  property bool shown: false

  // The text fields, from Header, and the open popup's list (ActionPanel).
  property var queryField: null
  property var pillField: function(index) { return null }
  property var popupPanel: null
  // A row picked by the pointer moves under it; only then may a hover select.
  signal pointerReset()
  signal reveal(int index, bool first)
  // Up or down a script's output, which has no rows to move between.
  signal scrolled(real steps)
  // A view came in: from the right going in (1), from the left going back (-1).
  signal arrived(int side)
  signal dismissRequested()

  readonly property var general: session.backend.settings.doc?.general || Schema.generalDefaults
  readonly property real zoom: session.general.uiZoom > 0 ? session.general.uiZoom : 1

  // Navigation bindings: "emacs" moves with Ctrl+N, "vim-motions"
  // with Ctrl+J/K. See core/Keymap.js.
  readonly property bool vim: session.general.navigationBindings === "vim-motions"

  // --------------------------------------------------------------- views

  readonly property var home: ({ kind: "root", title: "Hatchway" })
  // {kind, title, …}; the ones below the top also keep their query, filter and
  // selection. `direct`: opened by its own hotkey, so Esc closes it.
  property var stack: [session.home]
  readonly property var view: session.stack[session.stack.length - 1]
  readonly property bool atRoot: session.stack.length === 1
  // How the view looks (Feature.viewSpec).
  readonly property var spec: session.backend.viewSpec(session.view)
  readonly property bool prompt: session.spec.layout === "prompt"
  readonly property bool grid: session.spec.layout === "grid"
  readonly property bool split: session.spec.layout === "split"

  property string query: ""
  // Which of the view's filters is on (Ctrl+P).
  property string filter: "all"
  readonly property var filters: session.spec.filters || null
  readonly property string filterTitle: (session.filters || RootSearch.FILTERS).filter(function(f) { return f.id === session.filter }).concat([{ title: "" }])[0].title

  // Hiding the button clears its choice, including the one under Settings.
  // The Applications and Commands hotkeys can still request a filter later.
  readonly property bool rootFilterEnabled: session.backend.config.rootFilter
  onRootFilterEnabledChanged: {
    if (session.rootFilterEnabled) return
    if (!session.atRoot) { session.stack[0].filter = "all"; return }
    if (session.popup === "filter") session.popup = ""
    if (session.filter !== "all") { session.filter = "all"; session.refresh() }
  }

  // Compact mode hides the list until something is typed, or until a key needs it.
  property bool unfolded: false
  readonly property bool compact: session.general.windowMode === "compact" && session.atRoot && !session.query && !session.unfolded

  function push(next) {
    session.closePopups()
    if (next.direct) {
      // The hotkey starts afresh. Only build the root list if Back needs it.
      session.unfolded = false
      session.select(-1)
      session.stack = [session.home, next]
    } else {
      var current = Object.assign({}, session.view, {
        query: session.query, filter: session.filter, selectedIndex: session.selectedIndex,
        // Opening a command can move it into Suggestions before we come back.
        selectedId: session.atRoot && session.selectedRow ? session.selectedRow.itemId : "",
        selectedGuess: session.selectedRow?.risky, chosen: session.chosen
      })
      session.stack = session.stack.slice(0, -1).concat([current, next])
    }
    session.filter = "all"
    session.query = String(next.value || "")
    // When opening, backend.opened and prepare enter this view once.
    if (!session.shown) return
    session.backend.entering(next)
    session.enterView(1)
  }

  function pop() {
    if (session.atRoot) return
    // Going back stops the script whose output was on screen.
    session.spec.run?.stop()
    session.closePopups()
    var below = session.stack.slice(0, -1)
    var top = below[below.length - 1]
    session.stack = below
    session.filter = top.filter || "all"
    session.query = top.query || ""
    session.enterView(-1, top.selectedIndex)
  }

  function enterView(side, restoreIndex) {
    session.historyIndex = -1
    session.rebuild(restoreIndex === undefined, restoreIndex)
    // Keep the last answer while typing, but never leave rows from another
    // view or a previous opening clickable while the new list is on its way.
    if (session.searchPending) {
      Rows.update(session.rows, [])
      session.select(-1)
    }
    if (side) session.arrived(side)
  }

  function resetRoot(filter) {
    session.interrupt()
    session.unfolded = !!filter
    session.stack = [session.home]
    session.historyIndex = -1
    session.query = ""
    session.filter = filter || "all"
  }

  function popToRoot() {
    popTimer.stop()
    session.resetRoot()
    session.rebuild(true)
  }

  // The launcher is about to show.
  function prepare(text) {
    popTimer.stop()
    if (typeof text === "string") session.query = text
    session.interrupt()
    session.historyIndex = -1
    session.argFocus = -1
    // What was left in the field is selected, so typing replaces it.
    if (typeof text !== "string") session.queryField.selectAll()
    // Hiding pops to root and rebuilds, so an unchanged root list is reused
    // and the card shows on the next frame instead of after a search. Any
    // other list may have changed since (a new copy in Clipboard History).
    var key = session.rootKey()
    if (typeof text === "string" || !key || key !== session.builtRootKey) session.enterView(0)
    else session.select(session.nextSelectable(-1, 1), 0)
    Qt.callLater(session.focusField)
  }

  onShownChanged: {
    if (session.shown) return
    session.backend.cancelSearch()
    session.searchPending = false
    session.unfolded = false
    session.hideNumbers()
    session.interrupt()
    session.argDefs.forEach(function(d) { if (d.type === "password") session.setArgument(d.name, "") })
    var seconds = Number(session.general.popToRootTimeout)
    if (!(seconds > 0)) session.popToRoot()
    else { popTimer.interval = seconds * 1000; popTimer.restart() }
  }
  Timer { id: popTimer; onTriggered: session.popToRoot() }

  function setQuery(next) {
    if (session.query === next) return
    session.query = next
    session.historyIndex = -1
    session.rebuild(true)
  }

  function setFilter(id) {
    session.closePopups()
    if (session.filter === id) return
    session.filter = id
    session.rebuild(true)
  }

  // -------------------------------------------------------------- search

  readonly property ListModel rows: ListModel {}
  // Results are there at once, except those of a search through files. The query
  // the rows answer; `query` runs ahead while such a search is in flight.
  property string rowsQuery: ""
  property bool searchPending: false
  // What it does with the selection: {reset, restoreIndex}.
  property var landing: null

  // Only settings and visits change the order of the same candidates.
  // A new clipboard entry, for instance, leaves the warmed list intact.
  property string builtRootKey: ""
  function rootKey() {
    return session.atRoot && session.query === "" && session.filter === "all"
      ? session.backend.candidatesRevision + ":" + session.backend.settings.revision + ":" + session.backend.root.frecency.revision : ""
  }

  function rebuild(resetSelection, restoreIndex) {
    // Another list: what waited for the one before was not meant for this one.
    if (resetSelection || restoreIndex !== undefined) session.later = []
    // A mere refresh takes over from the search it replaces. Keeping the
    // selection instead would leave it on a row of the text before that.
    else if (session.searchPending) {
      resetSelection = session.landing.reset
      restoreIndex = session.landing.restoreIndex
    }
    // "Search Google" on top gives way to what comes late, unless you chose it.
    var yields = !session.chosen && session.rows.count > 0 && session.rows.get(0).itemId === "section:fallback-commands"
    var keepId = !resetSelection && session.selectedRow && !yields ? session.selectedRow.itemId : "", rootKey = session.rootKey()
    session.landing = { reset: !!resetSelection, restoreIndex: restoreIndex }
    session.pointerReset()
    session.backend.cancelSearch()
    session.searchPending = !session.prompt
    if (session.prompt) { Rows.update(session.rows, []); session.select(-1); return }
    session.backend.search({ query: session.query, view: session.view, filter: session.filter }, function(result) {
      session.searchPending = false
      session.rowsQuery = session.query
      session.applySearch(result, keepId, restoreIndex)
      session.builtRootKey = result.ok ? rootKey : ""
      // Once one of them closed the launcher or opened something, the rest is off.
      // Queued Enter must not clear a query that failed and can be retried.
      var waiting = !session.rows.count && session.spec.searchError ? [] : session.later, view = session.view
      session.later = []
      waiting.forEach(function(run) {
        if (session.shown && session.view === view && !session.popup && !session.alert) session.withResults(run)
      })
    })
  }

  // A key that acts on a result waits for the search in flight, so a quick ↵ is
  // neither lost nor lands on a row for the text before it; unless you type,
  // press a mouse button or press Esc in the meantime.
  property var later: []
  readonly property bool composing: session.focusedField()?.preeditText > ""
  onComposingChanged: session.later = []
  function withResults(run) {
    if (session.searchPending) session.later = session.later.concat([run])
    else run()
  }

  function applySearch(result, keepId, restoreIndex) {
    if (!result.ok) {
      Rows.update(session.rows, [])
      session.showToast("failure", result.error)
      session.select(-1)
      return
    }
    var next = Rows.layout(result.data, session.spec), restoring = restoreIndex !== undefined
    var priorId = restoring ? session.view.selectedId : keepId || (!session.query && session.view.focusId)
    var wasGuess = restoring ? session.view.selectedGuess : session.selectedRow?.risky
    var at = Rows.find(next, priorId)
    var chosen = restoring ? session.view.chosen && at.index >= 0 : session.chosen && !!keepId
    Rows.update(session.rows, next)
    if (at.index < 0 && restoreIndex >= 0 && restoreIndex < next.length && session.isSelectable(restoreIndex)) at = { index: restoreIndex }
    if (at.index < 0 && session.spec.startOnChecked && !session.query) at = { index: next.map(function(r) { return r.checked }).indexOf(true), column: 0 }
    // The selected row is gone, deleted or closed: the one in its place is next.
    if (at.index < 0 && keepId) {
      var below = session.nextSelectable(session.selectedIndex - 1, 1)
      at = { index: below >= 0 ? below : session.nextSelectable(session.rows.count, -1) }
    }
    // Removing an alias can turn a clear command into a guess. Enter must
    // reach a guess only if it was picked while already in that section.
    if (next[at.index]?.risky && !(wasGuess && next[at.index].itemId === priorId)) at.index = -1
    if (at.index >= 0) session.select(at.index, at.column)
    else {
      // With every other fallback off, sharing text still needs an explicit pick.
      var first = session.nextSelectable(-1, 1)
      session.select(next[first]?.risky ? -1 : first, 0)
    }
    session.chosen = chosen && at.index >= 0
  }

  // The list changed under the user. The rows hold still while a panel, an alert
  // or the argument being typed is about the selected one, and catch up after:
  // a password must not end up in the search text because its command went away.
  property bool refreshDue: false
  readonly property bool holdingRow: session.popup === "actions" || session.popup === "about" || !!session.alert || session.argFocus >= 0
  function refresh() {
    session.refreshDue = session.shown && session.holdingRow
    if (session.shown && !session.holdingRow) session.rebuild(false)
  }
  // Later, because the action that closed the panel still needs its row.
  onHoldingRowChanged: if (!session.holdingRow && session.refreshDue) Qt.callLater(session.refresh)

  property int detailRevision: 0
  readonly property var detail: {
    session.detailRevision
    if (!session.split || !session.selectedRow) return null
    var r = session.backend.callSync("rootSearch.getDetail", { id: session.selectedRow.itemId })
    return r.ok ? r.data : null
  }

  Connections {
    target: session.backend
    function onCandidatesRevisionChanged() { session.refresh() }
    function onRowsChanged(kind) {
      if (kind !== session.view.kind) return
      session.detailRevision++
      // At the root this is an exchange rate or a time zone, for a sum on screen.
      if (kind !== "root" || session.query) session.refresh()
    }
  }

  Connections {
    target: session.backend
    function onDetailChanged(kind) { if (kind === session.view.kind) session.detailRevision++ }
    function onToast(style, title) { if (session.shown) session.showToast(style, title); else session.backend.hud(title, style) }
  }

  // What to say when there are no rows, or null.
  readonly property var emptyInfo: session.rows.count > 0 && !session.prompt ? null : EmptyStates.forView(session.spec.empty, {
    prompt: session.prompt, query: session.rowsQuery, filter: session.filter, filterTitle: session.filterTitle,
    loading: session.searchPending || !session.backend.ready || !!session.spec.loading
  })

  // ----------------------------------------------------------- selection

  property int selectedIndex: -1
  // You moved it there, a new list didn't.
  property bool chosen: false
  // A grid line's selected cell.
  property int selectedColumn: 0
  // A copy of the selected row. For a grid line it stands for the cell, so
  // actions, About and the footer all see that one.
  property var selectedRow: null

  function isSelectable(index) { return session.rows.get(index).rowKind !== "section" }

  function nextSelectable(from, direction) {
    for (var i = from + direction; i >= 0 && i < session.rows.count; i += direction)
      if (session.isSelectable(i)) return i
    return -1
  }

  // `hovered`: the pointer is on the row, so the list must not move under it.
  function select(index, column, hovered) {
    session.selectedIndex = index
    session.chosen = true
    var snap = Rows.snapshot(session.rows, index)
    if (snap && snap.rowKind === "cells") {
      var cells = JSON.parse(snap.cellsJson)
      var at = Math.max(0, Math.min(cells.length - 1, column === undefined ? session.selectedColumn : column))
      session.selectedColumn = at
      snap.itemId = cells[at].id
      snap.title = session.spec.cellTitle ? session.spec.cellTitle(snap.itemId) : cells[at].title
    }
    var previous = session.selectedRow
    session.selectedRow = snap
    // A quicklink can change destination without changing its id or arguments.
    if (snap?.itemId !== previous?.itemId || snap?.targetUrl !== previous?.targetUrl) {
      session.argValues = Object.create(null)
      session.argFocus = -1
    }
    // A refresh of the same row must not rebuild the pill being typed in.
    var argsJson = snap && snap.argsJson || "[]"
    if (argsJson !== session.argsJson) {
      // A value stays with its argument. One that was hidden must not show up in
      // a pill that isn't.
      var defs = JSON.parse(argsJson), old = session.argDefs.map(function(d) { return JSON.stringify(d) }), kept = Object.create(null)
      defs.forEach(function(d) { if (session.argValues[d.name] && old.indexOf(JSON.stringify(d)) >= 0) kept[d.name] = session.argValues[d.name] })
      session.argValues = kept
      session.argsJson = argsJson
      session.argDefs = defs
    }
    if (index >= 0 && !hovered) session.reveal(index, index === session.nextSelectable(-1, 1))
  }

  function move(delta) {
    if (session.spec.run) { session.scrolled(delta); return }
    session.pointerReset()
    if (session.selectedIndex < 0) { session.select(session.nextSelectable(-1, 1)); return }
    var target = session.selectedIndex
    for (var n = 0; n < Math.abs(delta); n++) {
      var next = session.nextSelectable(target, delta > 0 ? 1 : -1)
      if (next < 0) break
      target = next
    }
    session.select(target)
  }

  // ← → in a grid, wrapping onto the neighbouring line.
  function moveColumn(delta) {
    if (!session.selectedRow || session.selectedRow.rowKind !== "cells") return
    session.pointerReset()
    var column = session.selectedColumn + delta
    if (column >= 0 && column < JSON.parse(session.selectedRow.cellsJson).length) { session.select(session.selectedIndex, column); return }
    var line = session.nextSelectable(session.selectedIndex, delta)
    if (line >= 0) session.select(line, delta > 0 ? 0 : session.spec.columns - 1)
  }

  function jumpSection(direction) {
    if (session.spec.run) { session.scrolled(direction * Infinity); return }
    var i = session.selectedIndex
    for (i += direction; i >= 0 && i < session.rows.count; i += direction)
      if (!session.isSelectable(i)) break
    if (direction < 0) {
      for (i -= 1; i >= 0; i--) if (!session.isSelectable(i)) break
    }
    var first = session.nextSelectable(Math.max(-1, i), 1)
    if (first >= 0) session.select(first)
  }

  // Up and down in the list. At an empty root, up walks back through past searches.
  property int historyIndex: -1
  function step(direction) {
    if (direction < 0 && session.atRoot && (session.query === "" || session.historyIndex >= 0)
        && session.selectedIndex === session.nextSelectable(-1, 1) && session.recallHistory(1)) return
    if (direction > 0 && session.historyIndex >= 0) { session.recallHistory(-1); return }
    session.move(direction)
  }

  function recallHistory(direction) {
    var r = session.backend.callSync("rootSearch.getSearchHistory", null)
    var history = r.ok ? r.data : []
    if (history.length === 0) return false
    var next = Math.max(-1, Math.min(history.length - 1, session.historyIndex + direction))
    if (next === session.historyIndex) return true
    session.query = next < 0 ? "" : history[next]
    session.rebuild(true)
    session.historyIndex = next
    return true
  }

  // Ctrl held on its own for a moment numbers the rows that Ctrl+1–9 open. A
  // chord typed at normal speed never flashes them.
  property bool numbersShown: false
  Timer {
    id: numbersDelay
    interval: 300
    onTriggered: session.numbersShown = session.shown && !session.popup && !session.alert && !session.grid && session.argFocus < 0
  }
  function hideNumbers() {
    numbersDelay.stop()
    session.numbersShown = false
  }
  // 1-9, or 0 for a row past those.
  function rowNumber(index) {
    // A row on its way out of the list has no index.
    if (index < 0 || index >= session.rows.count || !session.isSelectable(index)) return 0
    var n = 1
    for (var i = 0; i < index && n <= 9; i++) if (session.isSelectable(i)) n++
    return n <= 9 ? n : 0
  }
  function nthItem(n) {
    for (var i = 0; i < session.rows.count; i++) if (session.rowNumber(i) === n) return i
    return -1
  }

  // ----------------------------------------------------------- arguments

  // Inline argument pills for the selected command: argFocus -1 is the
  // search field, 0.. an argument.
  property var argDefs: []
  property string argsJson: "[]"
  property var argValues: Object.create(null)
  property int argFocus: -1
  onArgFocusChanged: {
    if (session.argFocus >= 0) session.queryField.deselect()
    session.focusField()
  }

  function setArgument(name, value) {
    session.edits++
    var values = Object.assign(Object.create(null), session.argValues)
    values[name] = value
    session.argValues = values
  }
  function cycleArgument(def, step) {
    session.setArgument(def.name, ScriptCommands.cycleOption(def, session.argValues[def.name] || "", step))
  }

  // ------------------------------------------------------------- actions

  function actionsForSelected() {
    if (!session.selectedRow) return []
    var r = session.backend.callSync("rootSearch.getActions", { id: session.selectedRow.itemId })
    return r.ok ? r.data : []
  }

  // What ↵ does right now, for the footer's button: {title, subject}, or null. `subject` tells one from another.
  readonly property var primary: {
    session.backend.runningApps
    if (session.prompt) return { title: session.spec.submitTitle, subject: "submit" }
    if (session.emptyInfo) return session.emptyInfo.action ? { title: session.emptyInfo.action.title, subject: session.emptyInfo.action.id } : null
    var first = session.actionsForSelected()[0]
    return first ? { title: first.title, subject: session.selectedRow.itemId + "\n" + first.id + "\n" + session.selectedRow.targetUrl } : null
  }

  function performNth(n) {
    if (session.prompt) { if (n === 0) session.submit(); return }
    if (session.emptyInfo) { if (n === 0) session.performEmpty(); return }
    var list = session.actionsForSelected()
    if (list.length > n) session.perform(list[n].id)
  }

  function performEmpty() {
    var action = session.emptyInfo && session.emptyInfo.action
    if (!action) return
    if (action.id === "clear-search") session.queryField.removeRange(0, session.queryField.length)
    else if (action.id === "show-all") session.setFilter("all")
    else if (action.id === "go-back") session.pop()
    session.focusField()
  }

  function perform(actionId, index) {
    if (index !== undefined && index >= 0) session.select(index)
    if (!session.selectedRow) return
    if (session.popup === "actions") session.popup = ""
    // Running a command, or copying a snippet, with an empty required argument focuses that pill.
    if (actionId === "open" || actionId === "copy") {
      var missing = RootSearch.missingArgument(session.argDefs, session.argValues)
      if (missing >= 0) { session.argFocus = missing; return }
    }
    session.request({ id: session.selectedRow.itemId, targetUrl: session.selectedRow.targetUrl,
      action: actionId, query: session.rowsQuery, arguments: session.argValues })
  }

  function request(payload) {
    var r = session.backend.callSync("rootSearch.performAction", payload)
    if (!r.ok) { session.showToast("failure", r.error); return }
    var outcome = r.data || {}
    if (outcome.confirm) { session.alert = { spec: outcome.confirm, payload: payload }; return }
    if (outcome.push) { session.push(outcome.push); return }
    if (outcome.pop) { session.pop(); return }
    if (outcome.rootQuery) { session.resetRoot(); session.queryField.insertText(outcome.rootQuery); return }
    if (outcome.close) {
      if (outcome.hud) session.hud(outcome.hud)
      session.dismissRequested()
      session.argValues = Object.create(null)
      session.argFocus = -1
      if (session.atRoot) session.setQuery("")
      return
    }
    // A command that ran keeps the window open; a second ↵ starts it fresh.
    session.argValues = Object.create(null)
    session.argFocus = -1
    session.rebuild(false)
    if (outcome.toast) session.showToast(outcome.toast.style, outcome.toast.title, outcome.toast.actions)
  }

  function submit() {
    var r = session.backend.callSync("rootSearch.submit", { view: session.view, text: session.query })
    if (!r.ok) { session.showToast("failure", r.error); return }
    if (r.data && r.data.pop) session.pop()
    if (r.data && r.data.toast) session.showToast(r.data.toast.style, r.data.toast.title, r.data.toast.actions)
  }

  // -------------------------------------------------------------- clicks

  // A click must not run text that was typed while the button was held.
  property int edits: 0
  onQueryChanged: session.edits++
  property int editsAtPress: 0
  function pressed() {
    session.later = []
    session.editsAtPress = session.edits
  }

  // A click is about what it landed on, even if that still answers the text
  // before the last key. One beside a popup only closes it.
  function dismissPopup() {
    if (!session.popup) return false
    session.interrupt()
    session.focusField()
    return true
  }
  function clickRow(index, column) {
    if (session.dismissPopup()) return
    if (session.edits !== session.editsAtPress) return
    if (session.grid) session.select(index, column)
    session.perform("open", index)
  }

  // The footer's ↵ button, pressed when it named `subject`.
  function clickPrimary(subject) {
    if (session.popup) session.closePopups()
    else if (session.primary && session.primary.subject === subject && session.edits === session.editsAtPress) session.performNth(0)
    session.focusField()
  }

  function clickPopup(kind) {
    var open = session.popup === kind
    session.interrupt()
    if (!open) session.withResults(function() { session.toggle(kind) })
    session.focusField()
  }

  function activatePopup(id) {
    if (session.popup === "filter") session.setFilter(id)
    else if (session.popup === "toast") session.runToastAction(id)
    else session.perform(id)
  }

  // -------------------------------------------------- popups and messages

  // "actions" (Ctrl+K), "filter" (Ctrl+P), "toast" (Ctrl+T), "about"
  // (Ctrl+Shift+K) or "": one at a time.
  property string popup: ""
  readonly property bool panelOpen: session.popup !== "" && session.popup !== "about"
  // No text field takes text.
  readonly property bool blocked: !session.shown || session.popup === "about" || !!session.alert || !!session.spec.run
  property var actions: []
  property var aboutRows: []
  // {spec, payload}: a question before running payload.
  property var alert: null

  function closePopups() {
    session.popup = ""
    session.alert = null
  }

  // A click or a fresh start: what was still waiting was meant for before it.
  function interrupt() {
    session.later = []
    session.closePopups()
  }

  function toggle(kind) {
    var open = session.popup === kind
    session.closePopups()
    if (open) return
    if (kind === "actions") {
      session.actions = session.actionsForSelected()
      if (session.actions.length) session.popup = kind
    } else if (kind === "filter") {
      if (session.filters) session.popup = kind
    } else if (kind === "toast") {
      if (session.toast && session.toast.actions.length) session.popup = kind
    } else if (session.selectedRow) {
      var r = session.backend.callSync("rootSearch.getItemInfo", { id: session.selectedRow.itemId, query: session.query })
      if (!r.ok) { session.showToast("failure", r.error); return }
      session.aboutRows = r.data
      if (r.data.length) session.popup = kind
    }
  }

  // The second ↵ of a double press must not confirm a question nobody has read.
  property double alertedAt: 0
  onAlertChanged: session.alertedAt = Date.now()
  function confirmAlert() {
    var payload = Object.assign({}, session.alert.payload, { confirmed: true, confirmation: session.alert.spec })
    session.alert = null
    session.request(payload)
  }

  // {style, title, actions}. A failure always offers its message to copy (Ctrl+T).
  property var toast: null
  function showToast(style, title, actions) {
    var list = (actions || []).slice()
    if (style === "failure") list.push({ id: "copy-error", title: "Copy Error Message", copy: String(title || "") })
    if (session.popup === "toast") session.popup = ""
    session.toast = { style: style, title: String(title || ""), actions: list }
    toastTimer.interval = list.length ? 6000 : 2500
    toastTimer.restart()
  }
  Timer { id: toastTimer; onTriggered: if (session.popup !== "toast") session.toast = null }
  // However its panel closed: Esc, a click elsewhere, another popup.
  onPopupChanged: {
    if (session.popup === "toast") toastTimer.stop()
    else if (session.toast && !toastTimer.running) toastTimer.restart()
  }

  // A toast action copies something or runs, with `done` as the success toast.
  function runToastAction(actionId) {
    var action = (session.toast ? session.toast.actions : []).filter(function(a) { return a.id === actionId })[0]
    session.popup = ""
    if (!action) return
    if (action.copy !== undefined) {
      session.backend.clipboard.copy(action.copy)
      return
    }
    try { action.run() } catch (e) { session.showToast("failure", e.message); return }
    session.toast = null
    session.rebuild(false)
    if (action.done) session.showToast("success", action.done)
  }

  // A message once the launcher is gone.
  function hud(text) { session.backend.hud(String(text)) }

  // ---------------------------------------------------------------- text

  // The field that has the keyboard: a popup's filter, an argument pill or the
  // search text.
  function focusedField() {
    // Not panelOpen: a popup asks while that binding still has to catch up.
    if (session.popup && session.popup !== "about" && session.popupPanel) return session.popupPanel.field
    return (session.argFocus >= 0 && session.pillField(session.argFocus)) || session.queryField
  }
  function focusField() { session.focusedField().forceActiveFocus() }

  function pasteClipboard() { session.focusedField().insertText(Quickshell.clipboardText) }

  // ---------------------------------------------------------------- keys

  // Sees every key before the text field that has the keyboard, and returns
  // true for the ones it handled; the rest edit the text (LineInput).
  function handleKey(event) {
    var key = Keymap.key(event), chord = Keymap.chord(event)
    // Keys still arrive for a moment after hiding, until the compositor moves
    // the keyboard: the second half of a double ↵ must not launch again.
    if (!session.shown) return true
    if (key !== "Control") session.hideNumbers()
    else {
      if (!event.isAutoRepeat) numbersDelay.restart()
      return false
    }
    // Holding ↵ would run a command and then confirm its alert, or paste the
    // first entry of the view it opened.
    if (key === "↵" && event.isAutoRepeat) return true
    if (session.alert) {
      if (key === "Esc") session.alert = null
      else if (key === "↵" && Date.now() - session.alertedAt > 250) session.confirmAlert()
      return true
    }
    // An input method is still composing. What it lets through belongs to that
    // text: ↵ confirms it, and Esc drops it.
    if (session.popup !== "about" && session.focusedField().preeditText) {
      if (key !== "Esc") return false
      // Qt.inputMethod.reset() leaves it in the field on Wayland; a caret move clears it.
      session.focusedField().cursorPosition = session.focusedField().cursorPosition
      return true
    }
    if (key === "Esc") { session.goBack(Keymap.has(event, Keymap.SHIFT)); return true }
    switch (Keymap.GLOBAL[chord]) {
      case "zoom-in": session.setZoom(session.zoom + 0.1); return true
      case "zoom-out": session.setZoom(session.zoom - 0.1); return true
      case "zoom-reset": session.setZoom(1); return true
      case "back": session.interrupt(); session.pop(); return true
      case "settings":
        session.interrupt()
        if (session.view.kind !== "settings" || session.view.section) session.push({ kind: "settings", title: "Hatchway Settings" })
        return true
    }
    if (session.popup === "about") {
      if (Keymap.listCommand(chord, session.vim) === "about") session.popup = ""
      return true
    }
    if (Keymap.PASTE.indexOf(chord) >= 0) { session.pasteClipboard(); return true }
    if (session.panelOpen) return session.handlePanelKey(key, chord)
    if (session.prompt) {
      if (key === "↵") { session.submit(); return true }
    } else if (session.handleListKey(event, key, chord)) return true

    // Holding Backspace stops at an empty field instead of leaving the view.
    if (key === "Backspace" && !session.query && !session.atRoot && session.argFocus < 0) {
      if (!event.isAutoRepeat) session.pop()
      return true
    }
    return false
  }

  // Keys for an open popup's list. An action's own shortcut works here too.
  function handlePanelKey(key, chord) {
    if (Keymap.listCommand(chord, session.vim) === session.popup) { session.popup = ""; return true }
    var direction = Keymap.direction(chord, session.vim, true)
    if (direction) { session.popupPanel.move(direction); return true }
    if (session.popup === "actions" && session.runShortcut(chord, session.actions)) return true
    if (key === "↵") { session.popupPanel.activateSelected(); return true }
    return false
  }

  // Keys for the result list. In compact mode the ones that act on a row only
  // bring the list up when it is out of sight.
  function handleListKey(event, key, chord) {
    function act(run) {
      session.withResults(function() { if (session.compact) session.unfolded = true; else run() })
      return true
    }
    if (key === "↵") {
      // Read the modifiers while Qt's key event is still current.
      var nth = Keymap.has(event, Keymap.CTRL) ? (Keymap.has(event, Keymap.SHIFT) ? 2 : 1) : 0
      return act(function() { if (!session.runShortcut(chord)) session.performNth(nth) })
    }
    if (session.argFocus >= 0 && session.handleArgumentKey(event, key)) return true

    var direction = Keymap.direction(chord, session.vim, false)
    // Up at an empty root recalls the last search, which brings the list up by itself.
    if (direction < 0 && session.compact) { session.step(direction); return true }
    if (direction) return act(function() { session.step(direction) })
    // The grid owns the plain arrows; the caret still moves with Ctrl or Shift.
    if (session.grid && (chord === "←" || chord === "→")) return act(function() { session.moveColumn(chord === "←" ? -1 : 1) })

    var command = Keymap.listCommand(chord, session.vim)
    switch (command) {
      case "actions": case "filter": case "toast": case "about":
        session.withResults(function() { session.unfolded = true; session.toggle(command) })
        return true
      case "arguments": return act(function() {
        if (session.argDefs.length && session.argFocus < 0) session.argFocus = 0
        // A row that is a place to go into, like a folder, completes the text.
        else if (session.selectedRow && session.selectedRow.completion) {
          session.queryField.selectAll()
          session.queryField.insertText(session.selectedRow.completion)
        }
      })
      case "previous-section": return act(function() { session.jumpSection(-1) })
      case "next-section": return act(function() { session.jumpSection(1) })
      case "page-up": return act(function() { session.move(-8) })
      case "page-down": return act(function() { session.move(8) })
    }
    if (command.indexOf("open-") === 0) return event.isAutoRepeat || act(function() {
      var target = session.nthItem(Number(command.slice("open-".length)))
      if (target >= 0) session.perform("open", target)
    })
    // Ctrl+C copies the selected text, or the selected result when there is none.
    if (chord === "Ctrl C" && !session.focusedField().selectedText && session.argFocus < 0) return act(function() {
      var copy = session.actionsForSelected().filter(function(a) { return /^copy/.test(a.id) })[0]
      if (copy) session.perform(copy.id)
    })
    // A held action key such as Ctrl+D must not act on the next row too.
    if (Keymap.isShortcut(event, chord, session.vim)) return event.isAutoRepeat || act(function() { session.runShortcut(chord) })
    return false
  }

  // Runs the selected row's action with this shortcut, if it has one.
  function runShortcut(chord, actions) {
    // A letter without a key name must not match an action without a shortcut.
    if (!chord) return false
    var action = (actions || session.actionsForSelected()).find(function(a, i) { return i > 0 && a.shortcut === chord })
    if (action) session.perform(action.id)
    return !!action
  }

  // Keys an argument pill adds to its text field.
  function handleArgumentKey(event, key) {
    var def = session.argDefs[session.argFocus]
    var value = session.argValues[def.name] || ""
    if (key === "Tab" || key === "Backtab") {
      var next = session.argFocus + (key === "Backtab" || Keymap.has(event, Keymap.SHIFT) ? -1 : 1)
      session.argFocus = next >= session.argDefs.length ? 0 : next
      return true
    }
    if (key === "Backspace" && !value) {
      if (!event.isAutoRepeat) session.argFocus--
      return true
    }
    // A dropdown pill (script commands) steps through its options; typing
    // doesn't edit it.
    if (def.type !== "dropdown") return false
    if (key === "→" || key === "↓") { session.cycleArgument(def, 1); return true }
    if (key === "←" || key === "↑") { session.cycleArgument(def, -1); return true }
    if (key === "Backspace") { session.setArgument(def.name, ""); return true }
    return false
  }

  // Closes the innermost thing that is open.
  function goBack(shift) {
    session.later = []
    if (session.popup) { session.popup = ""; return }
    if (session.argFocus >= 0 && !shift) { session.argFocus = -1; return }
    if (shift) { session.spec?.run?.stop(); session.popToRoot(); return }
    var close = session.general.escapeKeyBehavior === "close-and-pop-to-root"
    if (!close && session.query && !session.prompt) { session.queryField.removeRange(0, session.queryField.length); return }
    if (!close && !session.atRoot && !session.view.direct) { session.pop(); return }
    session.dismissRequested()
    if (close || !session.atRoot) session.popToRoot()
  }

  function setZoom(value) {
    var result = session.backend.callSync("settings.updateGeneralSettings", { uiZoom: Math.round(Math.max(0.8, Math.min(1.5, value)) * 10) / 10 })
    if (!result.ok) session.showToast("failure", result.error)
  }
}
