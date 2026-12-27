import QtQuick
import "../core/Web.js" as Web

// An explicit destination for the text in All. No note index or searches
// against the server. Only the user's browser talks to Logbook.
Feature {
  id: logbook

  prefixes: ["logbook:"]
  readonly property string origin: logbook.host.configProblem ? "" : logbook.host.config.logbookUrl.replace(/\/$/, "")
  // A row held open in the action panel must never send to a new address.
  property int revision: 0
  readonly property string rowId: "logbook:draft:" + logbook.revision
  onOriginChanged: {
    logbook.revision++
    logbook.lastDraft = ""
    logbook.host.rowsChanged("root")
  }

  function fallbacks() {
    return logbook.origin ? [{ id: logbook.rowId, title: "Add to Logbook", subtitle: logbook.origin,
      glyph: "\uf02d", manual: true }] : []
  }

  // A browser launch cannot tell us whether the share handler was ready.
  // Keep just one retry in memory, never in the normal search history.
  property string lastDraft: ""
  Timer { id: forget; interval: 60000; onTriggered: logbook.lastDraft = "" }

  function actions(id) {
    var list = [{ id: "open", title: "Add to Logbook", shortcut: "↵", section: "primary", icon: "edit" }]
    if (logbook.lastDraft) list.push({ id: "retry", title: "Reopen Last Draft", section: "primary", icon: "open" })
    return list
  }
  function about(id) { return [{ label: "Logbook", value: logbook.origin }] }

  function perform(action, id, request) {
    if (!logbook.origin || id !== logbook.rowId) throw new Error("Check the Logbook address in Settings")
    if (action !== "open" && action !== "retry") throw new Error("Unknown Logbook action")
    if (action === "retry" && !logbook.lastDraft) throw new Error("The last draft has expired")
    if (logbook.host.browser.busy) throw new Error("The browser is still opening. Try again in a moment.")
    var text = action === "retry" ? logbook.lastDraft : request.rawQuery
    var page = Web.logbookPage(logbook.origin, text)
    logbook.lastDraft = text
    forget.restart()
    logbook.host.whenHidden(function() {
      if (id === logbook.rowId) logbook.host.browser.openPage(page)
    })
    return { close: true }
  }
}
