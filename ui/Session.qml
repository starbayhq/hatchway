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
  signal infoScrolled(real steps)
  signal previewScrolled(real steps)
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
  readonly property string filterTitle: (session.filters || RootSearch.FILTERS).find(f => f.id === session.filter)?.title || ""

  // Hiding the button clears its choice, including the one under Settings.
  // The Applications and Commands hotkeys can still request a filter later.
  readonly property bool rootFilterEnabled: session.backend.config.rootFilter
  onRootFilterEnabledChanged: {
    if (session.rootFilterEnabled) return
    if (!session.atRoot) { session.stack[0].filter = "all"; return }
    if (session.popup === "filter") session.popup = ""
    else if (session.panelKind === "filter") session.helpFrom = ""
    if (session.filter !== "all") { session.filter = "all"; session.refresh() }
  }

  // Compact mode hides the list until something is typed, or until a key needs it.
  property bool unfolded: false
  readonly property bool compact: session.general.windowMode === "compact" && session.atRoot && !session.query && !session.unfolded

  function push(next) {
    session.closePopups()
    // The editor must not offer to save a shortened copy of a stored value.
    if (next.value && next.value.length > session.queryField.limit) {
      session.showToast("failure", "Too long to edit here (limit " + session.queryField.limit + ")")
      return
    }
    if (next.direct) {
      // The hotkey starts afresh. Only build the root list if Back needs it.
      session.unfolded = false
      session.select(-1)
      session.stack = [session.home, next]
    } else {
      var current = Object.assign({}, session.view, {
        query: session.query, filter: session.filter, selectedIndex: session.selectedIndex,
        // Some lists can reorder while a prompt is open.
        selectedId: session.spec.restoreById ? session.selectedRow?.itemId : "",
        selectedGuess: session.selectedRow?.risky, chosen: session.chosen
      })
      // Ctrl+, can interrupt a command halfway through. Keep only its
      // ordinary answers for Back, and only while the launcher stays open.
      if (next.kind === "settings" && current.selectedId && session.argFocus >= 0) {
        var values = Object.assign(Object.create(null), session.argValues)
        session.argDefs.forEach(function(d) { if (d.type === "password") delete values[d.name] })
        current.fields = { target: session.selectedRow.targetKey, defs: session.selectedRow.argsJson,
          values: values, action: session.argAction, focus: session.argFocus }
      }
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
    var fields = top.fields
    if (fields) delete top.fields
    session.stack = below
    session.filter = top.filter || "all"
    session.query = top.query || ""
    session.enterView(-1, top.selectedIndex)
    // The same quicklink ID can now lead to a different site.
    if (fields && session.selectedRow?.itemId === top.selectedId
        && session.selectedRow.targetKey === fields.target && session.selectedRow.argsJson === fields.defs) {
      session.argValues = fields.values
      session.argAction = fields.action
      session.argFocus = fields.focus
    }
  }

  function enterView(side, restoreIndex) {
    session.historyIndex = -1
    session.rebuild(restoreIndex === undefined, restoreIndex)
    // Keep the last answer while typing, but never leave rows from another
    // view or a previous opening clickable while the new list is on its way.
    if (session.searchPending) session.clearRows()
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
    if (typeof text === "string" && text.length > session.queryField.limit) {
      session.showToast("failure", "Search too long (limit " + session.queryField.limit + ")")
      text = undefined
    }
    var supplied = typeof text === "string"
    if (supplied) session.query = text
    session.interrupt()
    session.historyIndex = -1
    session.argFocus = -1
    // What was left in the field is selected, so typing replaces it.
    if (!supplied) session.queryField.selectAll()
    // Hiding pops to root and rebuilds, so an unchanged root list is reused
    // and the card shows on the next frame instead of after a search. Any
    // other list may have changed since (a new copy in Clipboard History).
    var key = session.rootKey()
    if (supplied || !key || key !== session.builtRootKey) session.enterView(0)
    else session.select(session.nextSelectable(-1, 1), 0)
    Qt.callLater(session.focusField)
  }

  onShownChanged: {
    if (session.shown) return
    session.backend.cancelSearch()
    session.pendingSelection = null
    session.unfolded = false
    session.hideNumbers()
    session.interrupt()
    // The switcher must look up every window again on reopen. Only its
    // query needs to survive the pop-to-root delay.
    if (session.spec.clearOnHide) session.clearRows()
    session.stack.forEach(function(view) { if (view.fields) delete view.fields })
    if (session.argAction) session.argFocus = -1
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
    session.historyIndex = -1
    session.filter = id
    session.rebuild(true)
  }

  // -------------------------------------------------------------- search

  readonly property ListModel rows: ListModel {}
  // The query the rows answer. Files and windows can lag behind the field.
  property string rowsQuery: ""
  property var pendingSelection: null
  readonly property bool searchPending: !!session.pendingSelection

  function clearRows() {
    Rows.update(session.rows, [])
    session.select(-1)
  }

  // Only settings and visits change the order of the same candidates.
  // A new clipboard entry, for instance, leaves the warmed list intact.
  property string builtRootKey: ""
  function rootKey() {
    return session.atRoot && session.query === "" && session.filter === "all"
      ? session.backend.candidatesRevision + ":" + session.backend.settings.revision + ":" + session.backend.root.frecency.revision : ""
  }

  function rebuild(resetSelection, restoreIndex) {
    // A refresh inherits the pending search's selection and keystrokes.
    // A new query or view starts over.
    var selection = session.pendingSelection || {}
    if (resetSelection || restoreIndex !== undefined) {
      session.later = []
      selection = { reset: resetSelection, restoreIndex }
    }
    session.pointerReset()
    session.backend.cancelSearch()
    session.pendingSelection = session.prompt ? null : selection
    if (session.prompt) { session.clearRows(); return }
    // "Search Google" on top gives way to what comes late, unless you chose it.
    var yields = !session.chosen && session.rows.count > 0 && session.rows.get(0).itemId === "section:fallback-commands"
    var keepId = selection.reset || yields ? "" : session.selectedRow?.itemId
    var rootKey = session.rootKey()
    session.backend.search({ query: session.query, view: session.view, filter: session.filter }, result => {
      session.pendingSelection = null
      session.rowsQuery = session.query
      session.applySearch(result, keepId, selection.restoreIndex)
      session.builtRootKey = result.ok ? rootKey : ""
      session.runWaitingKeys()
    })
  }

  // Result keys wait for the current search. Typing, clicking or Esc cancels them.
  property var later: []
  readonly property bool composing: session.focusedField()?.preeditText > ""
  onComposingChanged: session.later = []
  // Consume the key even if it only reveals the list or waits for results.
  function withResults(run, move) {
    if (session.searchPending) session.later.push({ run, move, popup: session.popup })
    else if (session.compact) session.unfolded = true
    else run()
    return true
  }

  function keepMoves() {
    if (session.later.length) session.later = session.later.filter(k => k.move)
  }

  function runWaitingKeys() {
    if (!session.later.length && session.panelKind !== "actions") return
    var waiting = session.later, view = session.view
    session.later = []
    // Queued Enter must not clear a query that failed and can be retried.
    if (!session.rows.count && session.spec.searchError) return
    // Apply earlier navigation before giving the panel that result's actions.
    if (session.panelKind === "actions" || session.showingInfo) {
      for (var key of waiting) if (key.move) key.run()
      if (session.panelKind !== "actions") return
      session.actions = session.actionsForSelected(true)
      waiting = waiting.filter(k => k.popup === "actions")
    }
    for (var k of waiting) {
      if (!session.shown || session.view !== view || session.alert) break
      if (session.popup === k.popup) session.withResults(k.run, k.move)
    }
  }

  function applySearch(result, keepId, restoreIndex) {
    if (!result.ok) {
      session.clearRows()
      session.showToast("failure", result.error)
      return
    }
    var next = Rows.layout(result.data, session.spec), restoring = restoreIndex !== undefined
    var priorId = restoring ? session.view.selectedId : keepId || (!session.query && session.view.focusId)
    var wasGuess = restoring ? session.view.selectedGuess : session.selectedRow?.risky
    var at = Rows.find(next, priorId)
    var chosen = restoring ? session.view.chosen && at.index >= 0 : session.chosen && !!keepId
    Rows.update(session.rows, next)
    if (at.index < 0 && restoreIndex >= 0 && restoreIndex < next.length && session.isSelectable(restoreIndex)) at = { index: restoreIndex }
    if (at.index < 0 && session.spec.startOnChecked && !session.query) at = { index: next.findIndex(r => r.checked), column: 0 }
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
  // A pending panel has no row yet. Finishing a file scan can be the
  // refresh that supplies its first one.
  readonly property bool holdingRow: !!session.alert || session.argFocus >= 0
    || (!!session.selectedRow && !session.searchPending && (session.popup === "actions" || session.showingInfo))
  function refresh() {
    session.refreshDue = session.shown && session.holdingRow
    if (session.shown && !session.holdingRow) session.rebuild(false)
  }
  // Later, because the action that closed the panel still needs its row.
  onHoldingRowChanged: if (!session.holdingRow && session.refreshDue) Qt.callLater(session.refresh)

  property int detailRevision: 0
  readonly property var detail: {
    session.detailRevision
    if (!session.shown || !session.split || !session.selectedRow) return null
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
    function onDetailChanged(kind) { if (kind === session.view.kind) session.detailRevision++ }
    function onToast(style, title) { if (session.shown) session.showToast(style, title); else session.backend.hud(title, style) }
  }

  // What to say when there are no rows, or null.
  readonly property var emptyInfo: session.rows.count > 0 && !session.prompt ? null : EmptyStates.forView(session.spec.empty, {
    prompt: session.prompt, query: session.rowsQuery, filter: session.filter, filterTitle: session.filterTitle, searchError: session.spec.searchError,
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
    // A command can change without changing its id or arguments.
    if (snap?.itemId !== previous?.itemId || snap?.targetKey !== previous?.targetKey) session.clearArguments()
    // A refresh of the same row must not rebuild the pill being typed in.
    if ((snap?.argsJson || "[]") !== (previous?.argsJson || "[]")) session.updateArguments(snap?.argsJson)
    if (index >= 0 && !hovered) session.reveal(index, index === session.nextSelectable(-1, 1))
  }

  function move(delta) {
    if (Math.abs(delta) === 1 && session.walkHistory(delta)) return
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
    session.pointerReset()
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
  function walkHistory(direction) {
    // Paging, jumping sections or pointing at a result ends history
    // navigation. A background refresh of the list doesn't.
    if (session.chosen) session.historyIndex = -1
    if (!session.atRoot || session.argFocus >= 0) return false
    if (session.historyIndex < 0 && (direction > 0 || session.query)) return false
    if (direction < 0 && session.selectedIndex !== session.nextSelectable(-1, 1)) return false
    var r = session.backend.callSync("rootSearch.getSearchHistory", null)
    // An older store can contain a longer URL than the field can show.
    // Never offer to open a target whose end is missing from the query.
    var history = r.ok ? r.data.filter(q => q.length <= session.queryField.limit) : []
    if (history.length === 0) return direction > 0
    var next = Math.max(-1, Math.min(history.length - 1, session.historyIndex - direction))
    if (next === session.historyIndex) return true
    session.query = next < 0 ? "" : history[next]
    session.rebuild(true)
    session.historyIndex = next
    return true
  }

  // Ctrl held on its own for a moment numbers the rows that Ctrl+1–9 open. A
  // chord typed at normal speed never flashes them.
  readonly property bool canNumberRows: !session.grid && !session.prompt && session.argFocus < 0
  property bool numbersShown: false
  Timer {
    id: numbersDelay
    interval: 300
    onTriggered: session.numbersShown = session.shown && !session.popup && !session.alert && session.canNumberRows
  }
  function hideNumbers() {
    numbersDelay.stop()
    session.numbersShown = false
  }
  // Only count rows for a held Ctrl or an actual number shortcut.
  function numberedRows() {
    var indices = []
    for (var i = 0; i < session.rows.count && indices.length < 9; i++)
      if (session.isSelectable(i)) indices.push(i)
    return indices
  }
  readonly property var shownNumbers: session.numbersShown ? session.numberedRows() : []
  function rowNumber(index) { return session.shownNumbers.indexOf(index) + 1 }
  function openNumber(n) {
    var index = session.numberedRows()[n - 1]
    if (index === undefined) return
    session.select(index)
    session.perform("open")
  }

  // ----------------------------------------------------------- arguments

  // Inline argument pills for the selected command: argFocus -1 is the
  // search field, 0.. an argument.
  property var argDefs: []
  property var argValues: Object.create(null)
  property int argFocus: -1
  // When Copy asks for a field, Enter must still copy. Leaving those
  // fields cancels the choice and keeps the answers out of Open or Paste.
  property string argAction: ""
  onArgFocusChanged: {
    if (session.argFocus >= 0) {
      session.historyIndex = -1
      session.queryField.deselect()
    }
    else if (session.argAction) {
      session.argAction = ""
      session.argValues = Object.create(null)
    }
    session.focusField()
  }

  function clearArguments() {
    session.argValues = Object.create(null)
    session.argFocus = -1
  }
  function updateArguments(json) {
    // Keep answers only for unchanged fields. A password must never
    // appear in a plain text field with the same name.
    var defs = JSON.parse(json || "[]"), kept = Object.create(null)
    var old = session.argDefs.map(d => JSON.stringify(d))
    for (var d of defs)
      if (session.argValues[d.name] && old.includes(JSON.stringify(d))) kept[d.name] = session.argValues[d.name]
    session.argValues = kept
    session.argDefs = defs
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

  function actionsForSelected(explain) {
    if (!session.selectedRow) return []
    var r = session.backend.callSync("rootSearch.getActions", { id: session.selectedRow.itemId })
    var list = r.ok ? r.data : []
    if (session.argAction) {
      var chosen = list.find((a) => a.id === session.argAction)
      if (!chosen) list = []
      // Leave the action in its original slot too. Pressing Ctrl+Enter
      // again must not run the next action, which might open a browser.
      else list[0] = Object.assign({}, chosen, { section: "primary", shortcut: "↵", also: chosen.shortcut })
    }
    // A field keeps its row even if the command disappears. Only report
    // this on a request for an action, never while drawing the footer.
    if (!list.length && explain && session.argFocus >= 0)
      session.showToast("failure", "Command unavailable. Press Esc to leave the field.")
    return list
  }

  // What ↵ does right now, for the footer's button: {title, subject}, or null. `subject` tells one from another.
  readonly property var primary: {
    session.backend.runningApps
    if (session.prompt) return { title: session.spec.submitTitle, subject: "submit" }
    if (session.emptyInfo) return session.emptyInfo.action ? { title: session.emptyInfo.action.title, subject: session.emptyInfo.action.id } : null
    var first = session.actionsForSelected()[0]
    return first ? { title: first.title, shortTitle: first.shortTitle,
      subject: session.selectedRow.itemId + "\n" + first.id + "\n" + session.selectedRow.targetKey } : null
  }

  function performNth(n, chord) {
    if (session.prompt) { if (n === 0) session.submit(); return }
    if (session.emptyInfo) { if (n === 0) session.performEmpty(); return }
    var action = Keymap.enterAction(session.actionsForSelected(true), n, chord)
    if (action) session.perform(action.id)
  }

  function performEmpty() {
    var action = session.emptyInfo?.action
    if (!action) return
    if (action.id === "clear-search") session.queryField.removeRange(0, session.queryField.length)
    else if (action.id === "retry") session.spec.empty.retry()
    else if (action.id === "show-all") session.setFilter("all")
    else if (action.id === "go-back") session.pop()
    session.focusField()
  }

  function perform(actionId) {
    if (!session.selectedRow) return
    if (session.popup === "actions") session.popup = ""
    if (actionId === "open" && session.argAction) actionId = session.argAction
    var alternate = actionId === "open-private" || actionId === "copy"
    if (session.argDefs.length && (actionId === "open" || alternate)) {
      var missing = RootSearch.missingArgument(session.argDefs, session.argValues)
      // Even a complete answer can fail validation. Retrying with Enter
      // must never turn a private search or a copy into an ordinary visit.
      if (alternate) session.argAction = actionId
      if (missing >= 0) { session.argFocus = missing; return }
      if (alternate && session.argFocus < 0) session.argFocus = 0
    }
    session.request({ id: session.selectedRow.itemId, targetKey: session.selectedRow.targetKey, alias: session.selectedRow.alias,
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
      session.clearArguments()
      if (session.atRoot) session.setQuery("")
      return
    }
    // A command that ran keeps the window open; a second ↵ starts it fresh.
    session.clearArguments()
    session.rebuild(false)
    if (outcome.toast) session.showToast(outcome.toast.style, outcome.toast.title, outcome.toast.actions)
  }

  function submit() {
    var r = session.backend.callSync("rootSearch.submit", { view: session.view, text: session.query })
    if (!r.ok) { session.showToast("failure", r.error); return }
    if (r.data?.pop) session.pop()
    var toast = r.data?.toast
    if (toast) session.showToast(toast.style, toast.title, toast.actions)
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
    session.goBack(false)
    session.focusField()
    return true
  }
  function clickRow(index, column) {
    if (session.dismissPopup() || session.edits !== session.editsAtPress) return
    session.select(index, column)
    session.perform("open")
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
    if (!open) session.openPopup(kind)
    session.focusField()
  }

  function activatePopup(id) {
    if (session.popup === "filter") session.setFilter(id)
    else if (session.popup === "toast") session.runToastAction(id)
    else session.perform(id)
  }

  // -------------------------------------------------- popups and messages

  // "actions" (Ctrl+K), "filter" (Ctrl+P), "toast" (Ctrl+T), "about"
  // (Ctrl+Shift+K), "keys" (F1) or "": one at a time.
  property string popup: ""
  // Behind F1 a searchable panel keeps its filter, scroll and selection.
  property string helpFrom: ""
  readonly property string panelKind: session.popup === "keys" ? session.helpFrom : session.popup
  readonly property bool showingInfo: session.popup === "about" || session.popup === "keys"
  readonly property bool panelOpen: !!session.popup && !session.showingInfo
  // No text field takes text.
  readonly property bool blocked: !session.shown || session.showingInfo || !!session.alert || !!session.spec.run
  property var actions: []
  property var aboutRows: []
  // {spec, payload}: a question before running payload.
  property var alert: null

  function closePopups() {
    session.popup = ""
    session.alert = null
  }

  function toggleGuide() {
    session.keepMoves()
    if (session.popup === "keys") session.popup = session.helpFrom
    else {
      session.unfolded = true
      session.helpFrom = session.popup
      session.popup = "keys"
    }
    session.focusField()
  }

  function keyGuide() {
    var panel = session.helpFrom, editing = session.argFocus >= 0
    return Keymap.guide({
      panel: panel, vim: session.vim, prompt: session.prompt, submitTitle: session.spec.submitTitle,
      completion: session.selectedRow?.completion, enclosingFolder: session.spec.enclosingFolder?.(session.query),
      preview: session.spec.scrollPreview && !!session.detail?.text,
      run: !!session.spec.run, emptyAction: session.emptyInfo?.action?.title,
      arguments: session.argDefs.length, inField: editing, dropdown: session.argDefs[session.argFocus]?.type === "dropdown",
      grid: session.grid, filters: !!session.filters, numbers: session.canNumberRows && !!session.selectedRow,
      history: session.atRoot && !session.query && !editing, toast: !!session.toast?.actions.length
    }, panel || session.searchPending || session.prompt || session.emptyInfo ? [] : session.actionsForSelected())
  }

  // A click or a fresh start: what was still waiting was meant for before it.
  function interrupt() {
    session.later = []
    session.closePopups()
  }

  function openPopup(kind) {
    session.unfolded = true
    if (kind === "actions") {
      // The next keystroke already belongs to the action filter, even
      // when the file or window it will act on is still being found.
      session.actions = session.searchPending ? [] : session.actionsForSelected(true)
      if (session.searchPending || session.actions.length) session.popup = kind
    } else session.withResults(() => session.showPopup(kind))
  }

  function showPopup(kind) {
    if (kind === "filter" && !session.filters) return
    if (kind === "toast" && !session.toast?.actions.length) return
    if (kind === "about") {
      if (!session.selectedRow) return
      var r = session.backend.callSync("rootSearch.getItemInfo", { id: session.selectedRow.itemId, query: session.query })
      if (!r.ok) { session.showToast("failure", r.error); return }
      if (!r.data.length) return
      session.aboutRows = r.data
    }
    session.popup = kind
  }

  // A double click can land on the new button. Give it the same guard
  // as a double Enter, independent of changes to the system clock.
  Timer { id: confirmDelay; interval: 250 }
  onAlertChanged: { if (session.alert) confirmDelay.restart(); else confirmDelay.stop() }
  readonly property bool canConfirm: !!session.alert && !confirmDelay.running
  function confirmAlert() {
    if (!session.canConfirm) return
    var payload = Object.assign({}, session.alert.payload, { confirmed: true, confirmation: session.alert.spec })
    session.alert = null
    session.request(payload)
  }

  // {style, title, actions}. A failure always offers its message to copy (Ctrl+T).
  property var toast: null
  function showToast(style, title, actions) {
    var list = (actions || []).slice()
    if (style === "failure") list.push({ id: "copy-error", title: "Copy Error Message", copy: String(title || "") })
    if (session.panelKind === "toast") session.popup = ""
    session.toast = { style: style, title: String(title || ""), actions: list }
    toastTimer.interval = list.length ? 6000 : 2500
    toastTimer.restart()
  }
  Timer { id: toastTimer; onTriggered: if (session.panelKind !== "toast") session.toast = null }
  // However its panel closed: Esc, a click elsewhere, another popup.
  onPanelKindChanged: {
    session.keepMoves()
    // Details can include window titles and file paths. F1 temporarily
    // covers a panel without changing panelKind.
    if (session.panelKind !== "about" && session.aboutRows.length) session.aboutRows = []
    if (session.panelKind !== "actions" && session.actions.length) session.actions = []
    if (session.panelKind === "toast") toastTimer.stop()
    else if (session.toast && !toastTimer.running) toastTimer.restart()
  }

  // A toast action copies something or runs, with `done` as the success toast.
  function runToastAction(actionId) {
    var action = session.toast?.actions.find(a => a.id === actionId)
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
    if (session.popup && session.popup !== "about" && session.popup !== "keys" && session.popupPanel) return session.popupPanel.field
    return (session.argFocus >= 0 && session.pillField(session.argFocus)) || session.queryField
  }
  function focusField() { session.focusedField().forceActiveFocus() }

  // ---------------------------------------------------------------- keys

  // Sees every key before the text field that has the keyboard, and returns
  // true for the ones it handled; the rest edit the text (LineInput).
  function handleKey(event) {
    // Keys still arrive for a moment after hiding, until the compositor moves
    // the keyboard: the second half of a double ↵ must not launch again.
    if (!session.shown) return true
    var key = Keymap.key(event)
    if (key === "Control") {
      if (!event.isAutoRepeat) numbersDelay.restart()
      return false
    }
    session.hideNumbers()
    var chord = Keymap.chord(event, key), global = Keymap.GLOBAL[chord]
    var command = Keymap.listCommand(chord, session.vim)
    // One press opens or leaves one layer. Otherwise a held key can run
    // a command and confirm it, discard a draft or flicker a panel.
    if (event.isAutoRepeat) {
      if (key === "↵" || key === "Esc" || global === "back") return true
      // Ctrl+P moves up inside the actions panel.
      var navigating = command === "filter" && session.panelOpen && session.popup !== "filter"
      if (!navigating && Keymap.POPUPS.includes(command)) return true
    }
    if (session.alert || session.showingInfo) {
      var section = Keymap.SECTION[command]
      var move = section ? section * Infinity : Keymap.SCROLL[key] || Keymap.direction(chord, session.vim, true)
      if (move) { session.infoScrolled(move); return true }
    }
    if (session.alert) {
      if (key === "Esc" || global === "back") session.alert = null
      else if (key === "↵") session.confirmAlert()
      return true
    }
    // An input method is still composing. What it lets through belongs to that
    // text: ↵ confirms it, and Esc drops it.
    if (!session.showingInfo && session.composing) {
      if (key !== "Esc") return false
      // Qt.inputMethod.reset() leaves it in the field on Wayland; a caret move clears it.
      var field = session.focusedField()
      field.cursorPosition = field.cursorPosition
      return true
    }
    if (key === "Esc") { session.goBack(Keymap.has(event, Keymap.SHIFT)); return true }
    if (global) { session.handleGlobalKey(global, event.isAutoRepeat); return true }
    if (session.showingInfo) {
      if (session.popup === "about" && command === "about") session.popup = ""
      return true
    }
    if (Keymap.PASTE.includes(chord)) { session.focusedField().insertText(Quickshell.clipboardText); return true }
    if (session.panelOpen) return session.handlePanelKey(event, key, chord, command)
    if (session.prompt) {
      if (command === "toast") { session.showPopup("toast"); return true }
      if (key === "↵") { session.submit(); return true }
    } else if (session.handleListKey(event, key, chord, command)) return true

    // Holding Backspace stops at an empty field instead of leaving the view.
    if (key === "Backspace" && !session.query && !session.atRoot && session.argFocus < 0) {
      if (!event.isAutoRepeat) session.pop()
      return true
    }
    return false
  }

  function handleGlobalKey(command, repeat) {
    switch (command) {
      case "shortcuts": if (!repeat) session.toggleGuide(); break
      case "zoom-in": session.setZoom(session.zoom + 0.1); break
      case "zoom-out": session.setZoom(session.zoom - 0.1); break
      case "zoom-reset": session.setZoom(1); break
      case "back":
        if (session.popup || session.argFocus >= 0) session.goBack(false)
        else { session.interrupt(); session.pop() }
        break
      case "settings":
        session.interrupt()
        if (session.view.kind !== "settings" || session.view.section) session.push({ kind: "settings", title: "Hatchway Settings" })
        break
    }
  }

  // A panel can open before a search finishes. Earlier moves in the result
  // list select its target, then panel moves apply to that target's actions.
  function handleNavigation(chord, command) {
    var panel = session.panelOpen, section = Keymap.SECTION[command]
    var delta = Keymap.direction(chord, session.vim, panel)
    if (command === "page-up" || command === "page-down") delta = Keymap.SCROLL[chord]
    if (!section && !delta) return false
    // Moving away from a field could put the rest of a password in search.
    if (!panel && session.argFocus >= 0) return true
    var list = panel ? session.popupPanel : session
    function move() {
      if (section) list.jumpSection(section)
      else list.move(delta)
    }
    if (panel && session.popup !== "actions") move()
    else if (!panel && session.compact && delta === -1) session.move(-1) // Recall history.
    else session.withResults(move, !panel)
    return true
  }

  function handlePanelKey(event, key, chord, command) {
    if (command === session.popup) { session.popup = ""; return true }
    if (session.handleNavigation(chord, command)) return true
    var actions = session.popup === "actions"
    function run() {
      if (actions && session.runShortcut(chord, session.actions)) return true
      if (key !== "↵") return false
      // Retry a failed lookup without losing the action filter.
      if (actions && chord === "↵" && session.emptyInfo?.action?.id === "retry") session.performEmpty()
      else session.popupPanel.activateSelected()
      return true
    }
    if (!actions || !session.searchPending) return run()
    if (key !== "↵" && !command && !Keymap.isShortcut(event, chord, session.vim)) return false
    return session.withResults(run)
  }

  function handleListKey(event, key, chord, command) {
    if (key === "↵") {
      // Read the modifiers while Qt's key event is still current.
      var nth = Keymap.has(event, Keymap.CTRL) ? (Keymap.has(event, Keymap.SHIFT) ? 2 : 1) : 0
      return session.withResults(() => session.performNth(nth, chord))
    }
    if (session.argFocus >= 0 && session.handleArgumentKey(event, key)) return true
    if (session.handleNavigation(chord, command)) return true
    if (session.spec.scrollPreview && Keymap.PREVIEW[chord])
      return session.withResults(() => session.previewScrolled(Keymap.PREVIEW[chord]))
    // The grid owns the plain arrows; the caret still moves with Ctrl or Shift.
    if (session.grid && (chord === "←" || chord === "→")) return session.withResults(() => session.moveColumn(chord === "←" ? -1 : 1))

    if (Keymap.POPUPS.includes(command)) { session.openPopup(command); return true }
    // Shift+Tab can leave a folder even while its listing is stalled.
    if (command === "last-argument" && session.spec.enclosingFolder) {
      var parent = session.spec.enclosingFolder(session.query)
      if (parent && !event.isAutoRepeat) session.complete(parent.query, parent.id)
      return true
    }
    if (command === "arguments" || command === "last-argument") return session.withResults(() => {
      if (session.argDefs.length) session.argFocus = command === "arguments" ? 0 : session.argDefs.length - 1
      else if (command === "arguments" && session.selectedRow?.completion) session.complete(session.selectedRow.completion)
    })
    if (command.startsWith("open-"))
      return event.isAutoRepeat || !session.canNumberRows || session.withResults(() => session.openNumber(Number(key)))
    // Ctrl+C copies the selected text, or the selected result when there is none.
    if (chord === "Ctrl C" && !session.focusedField().selectedText && session.argFocus < 0) return session.withResults(function() {
      var copy = session.actionsForSelected().find(a => a.id.startsWith("copy"))
      if (copy) session.perform(copy.id)
    })
    // A held action key such as Ctrl+D must not act on the next row too.
    if (Keymap.isShortcut(event, chord, session.vim)) return event.isAutoRepeat || session.withResults(() => session.runShortcut(chord))
    return false
  }

  // Tab and Shift+Tab are ordinary, undoable edits. On the way back,
  // reselect the folder we left, even if the listing has changed.
  function complete(text, id) {
    session.queryField.selectAll()
    session.queryField.insertText(text)
    if (id) session.withResults(function() {
      for (var i = 0; i < session.rows.count; i++) {
        if (session.rows.get(i).itemId === id) { session.select(i); return }
      }
      session.select(-1)
    }, true)
  }

  // Runs the selected row's action with this shortcut, if it has one.
  function runShortcut(chord, actions) {
    // A letter without a key name must not match an action without a shortcut.
    if (!chord) return false
    var action = Keymap.shortcutAction(actions || session.actionsForSelected(), chord)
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
    if (session.popup === "keys") { session.toggleGuide(); return }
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
