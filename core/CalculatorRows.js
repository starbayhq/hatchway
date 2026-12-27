// The calculator's rows: the answer above the root results, and Calculator
// History. core/Calculator.js does the sums.

var RESULT_ID = "calculator:result"
var HISTORY_PREFIX = "calculator-history:"

// The inline row for a Calculator.evaluate() result. Not a stored candidate: its actions re-run the query.
function resultCandidate(calc) {
  return {
    id: RESULT_ID, type: "command", kind: "calculator",
    title: calc.result, subtitle: calc.input, typeLabel: "Calculator",
    calcInput: calc.input, calcResult: calc.result, calcInputCaption: calc.inputCaption || "", calcResultCaption: calc.resultCaption || ""
  }
}

// One saved calculation in Calculator History.
function historyCandidate(entry, when) {
  return {
    id: HISTORY_PREFIX + entry.id, type: "command", kind: "calculator-history",
    title: entry.result, subtitle: entry.query, typeLabel: when, glyph: "\uf1ec"   // nf-fa-calculator
  }
}

// Calculator History: newest first, split into Today and Earlier. `ago` words a time, like "5 min ago".
function historySections(history, nowMs, ago) {
  var midnight = new Date(nowMs); midnight.setHours(0, 0, 0, 0)
  var today = [], earlier = []
  history.forEach(function(entry) {
    (entry.createdAt >= midnight.getTime() ? today : earlier).push(historyCandidate(entry, ago(entry.createdAt, nowMs)))
  })
  return [{ id: "history-today", title: "Today", rows: today }, { id: "history-older", title: "Earlier", rows: earlier }]
    .filter(function(s) { return s.rows.length > 0 })
}

// ↵ copies, Ctrl ↵ pastes.
function actionsFor(saved) {
  var list = [
    { id: "copy-answer", title: "Copy Answer", shortcut: "↵", section: "primary", icon: "copy" },
    { id: "paste-answer", title: "Paste Answer", shortcut: "Ctrl ↵", section: "primary", icon: "paste" },
    { id: "copy-question-answer", title: "Copy Question and Answer", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" }
  ]
  if (!saved) return list.concat([{ id: "open-history", title: "Open Calculator History", shortcut: "", section: "configure", icon: "history" }])
  return list.concat([
    { id: "edit-calculation", title: "Edit Calculation", section: "edit", icon: "edit" },
    { id: "delete-entry", title: "Delete Entry", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true },
    { id: "delete-all-entries", title: "Delete All Entries", shortcut: "Ctrl Shift D", section: "delete", icon: "removeAll", destructive: true }
  ])
}

function about(question, answer, extra) {
  return [{ label: "Question", value: question }, { label: "Answer", value: answer }, extra].filter(function(r) { return r.value })
}

if (typeof module !== "undefined") {
  module.exports = {
    RESULT_ID: RESULT_ID, resultCandidate: resultCandidate,
    historySections: historySections, actionsFor: actionsFor, about: about
  }
}
