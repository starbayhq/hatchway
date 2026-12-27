import QtQuick
import "../services"
import "../core/Calculator.js" as Calculator
import "../core/CalculatorRows.js" as Rows
import "../core/RootSearch.js" as RootSearch
import "../core/Schema.js" as Schema

// The calculator above the root results, and Calculator History.
Feature {
  id: calculator

  ready: store.loaded
  kinds: ["calculator-history"]
  function settingsTarget(id) { return "Calculator" }
  prefixes: ["calculator:", Rows.HISTORY_PREFIX]
  candidates: [RootSearch.command({
    id: "builtin:calculator-history", title: "Calculator History", browsable: false, glyph: "\uf1da",   // nf-fa-history
    keywords: ["calculator", "calc", "math", "history", "conversions"]
  })]
  view: ({
    layout: "list", placeholder: "Search calculations…",
    empty: {
      glyph: "\uf1ec", title: "No Calculations Yet", message: "Type a calculation in the root search, then copy or paste the answer.",   // nf-fa-calculator
      noMatchTitle: "No Matching Calculations", noMatchMessage: "No saved question or answer matches your search."
    }
  })
  function opened() {
    data.refresh()
    calculator.prune()
  }

  // 12- or 24-hour clock from config.json clockFormat, else the Qt locale.
  readonly property bool hour12: calculator.host.config.clockFormat === "auto"
    ? Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().indexOf("ap") >= 0
    : calculator.host.config.clockFormat === "12h"

  function calculate(query) {
    var config = calculator.host.config
    try {
      return Calculator.evaluate(query, {
        nowMs: Date.now(),
        localOffset: -new Date().getTimezoneOffset(),
        hour12: calculator.hour12,
        rates: config.currencyRates ? data.rates : null,
        currency: Calculator.CURRENCIES[config.currency] ? config.currency : data.currency,
        zones: data.zones,
        remToPxRate: config.remToPxRate,
        workHoursPerDay: config.workHoursPerDay
      })
    } catch (e) {
      console.warn("[hatchway] calculator: evaluating failed: " + e)
      return null
    }
  }

  // The answer on screen is the one its actions take, whatever the rates do meanwhile.
  property var shown: null
  function instant(query) {
    var calc = calculator.calculate(query)
    if (calc) calculator.shown = calc
    return calc ? { id: "calculator", title: "Calculator", rows: [Rows.resultCandidate(calc)] } : null
  }

  readonly property var currencyNames: Object.assign({ auto: "Local Currency" + (data.currency ? " (" + data.currency + ")" : "") }, Calculator.currencyNames())

  readonly property var history: store.loaded ? store.doc.history : []
  function sections(request) {
    return Rows.historySections(Calculator.filterHistory(calculator.history, request.query), Date.now(), RootSearch.relativeTime)
  }

  function saved(id) { return calculator.history.find((h) => Rows.HISTORY_PREFIX + h.id === id) || null }

  // What a row stands for: {query, result, copy, kind}, with an id once saved.
  // The row above the results is the typed text itself.
  function entryFor(id, request) {
    if (id !== Rows.RESULT_ID) {
      var entry = calculator.saved(id)
      if (!entry) throw new Error("No such history entry")
      return entry
    }
    var query = String(request.query || ""), calc = calculator.shown?.input === query.trim() ? calculator.shown : calculator.calculate(query)
    if (!calc) throw new Error("Nothing to calculate")
    return { query: calc.input, result: calc.result, copy: calc.copy, kind: calc.kind, caption: calc.resultCaption }
  }

  function actions(id) { return Rows.actionsFor(id !== Rows.RESULT_ID) }
  function about(id, request) {
    var entry = calculator.entryFor(id, request)
    return Rows.about(entry.query, entry.result, entry.id ? { label: "Saved", value: RootSearch.relativeTime(entry.createdAt, Date.now()) } : { label: "Type", value: entry.caption })
  }
  function confirmation(action, id) {
    return action === "delete-all-entries"
      ? { title: "Delete All Entries", message: "This removes every calculation from Calculator History.", primary: "Delete All", destructive: true } : null
  }

  function perform(action, id, request) {
    switch (action) {
      case "open-history": return { push: { kind: "calculator-history", title: "Calculator History" } }
      case "delete-entry":
        var gone = calculator.entryFor(id, request)
        calculator.update((history) => history.filter((h) => h.id !== gone.id))
        calculator.host.root.forget([gone.query])
        return { toast: { style: "success", title: "Entry deleted", actions: [{ id: "undo", title: "Undo", done: "Entry restored", run: function() {
          calculator.update((history) => Calculator.pushHistory(history, gone, Date.now()).sort((a, b) => b.createdAt - a.createdAt))
          calculator.host.root.remember(gone.query)
        } }] } }
      case "delete-all-entries":
        var queries = calculator.history.map((h) => h.query)
        calculator.update(() => [])
        calculator.host.root.forget(queries)
        return { toast: { style: "success", title: "History cleared" } }
    }
    var entry = calculator.entryFor(id, request)
    if (action === "edit-calculation" && id !== Rows.RESULT_ID) return { rootQuery: entry.query }
    if (["open", "copy-answer", "paste-answer", "copy-question-answer"].indexOf(action) < 0) throw new Error("Unknown action " + action)
    if (!entry.id) {
      const now = Date.now()
      store.note((doc) => { doc.history = Calculator.pushHistory(doc.history, { id: Schema.newId(doc.history, now, 10), query: entry.query, result: entry.result, copy: entry.copy, kind: entry.kind }, now) })
      calculator.host.root.remember(entry.query)
    }
    if (action === "paste-answer") {
      calculator.host.clipboard.paste(entry.copy)
      return { close: true }
    }
    calculator.host.clipboard.copy(action === "copy-question-answer" ? entry.query + " = " + entry.result : entry.copy)
    return { close: true }
  }

  function update(change) {
    store.update(function(doc) { doc.history = change(doc.history) })
  }
  function prune() {
    var kept = Calculator.pruneHistory(calculator.history, Date.now())
    if (kept.length < calculator.history.length) store.note((doc) => { doc.history = kept })
  }

  Store {
    id: store
    host: calculator.host
    document: "calculator"
    onReloaded: calculator.host.rowsChanged("calculator-history")
    // Later, since `history` doesn't have it yet.
    onLoadedChanged: Qt.callLater(calculator.prune)
  }

  CalculatorData {
    id: data
    engine: Calculator
    cacheDir: calculator.host.directoriesReady ? calculator.host.paths.cache : ""
    ratesEnabled: calculator.host.config.currencyRates
    open: calculator.host.launcherOpen
    // Work out a sum on screen again.
    onRatesFetchedAtChanged: calculator.host.rowsChanged("root")
    onZonesAtChanged: calculator.host.rowsChanged("root")
  }

  Component.onCompleted: calculator.host.register("calculator", {
    calculate: function(request) { return calculator.calculate(String(request && request.query || "")) },
    historyGetAll: function() { return calculator.history },
    historyDelete: function(request) { return calculator.perform("delete-entry", Rows.HISTORY_PREFIX + String(request && request.id || ""), {}) },
    historyDeleteAll: function() { return calculator.perform("delete-all-entries", "", {}) },
    refreshCurrencies: function() {
      if (!calculator.host.config.currencyRates) throw new Error("currencyRates is off in config.json")
      data.fetchRates()
      return null
    },
    getCurrencies: function() {
      var r = data.rates
      return {
        enabled: calculator.host.config.currencyRates,
        date: r ? r.date : null,
        base: r ? r.base : null,
        local: data.currency,
        currencies: r ? Object.keys(r.rates).concat([r.base]).sort() : [],
        fetchedAt: data.ratesFetchedAt || null,
        zones: Object.keys(data.zones).length
      }
    }
  })
}
