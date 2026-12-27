import QtQuick
import Quickshell.Io
import "../services"
import "../core/Schema.js" as Schema
import "../core/Web.js" as Web

// Only the user's browser handles drafts and sign-in.
Feature {
  id: logbook

  prefixes: ["logbook:"]
  function settingsTarget(id) { return "logbookUrl" }
  readonly property string origin: logbook.host.configProblem ? "" : logbook.host.config.logbookUrl.replace(/\/$/, "")
  // A row held open in the action panel must never send to a new address.
  property int revision: 0
  readonly property string rowId: logbook.origin ? "logbook:draft:" + logbook.revision : ""
  onOriginChanged: {
    logbook.revision++
    probe.cancel()
    logbook.lastDraft = ""
    logbook.host.rowsChanged("root")
  }

  // Read only when editing a blank address. Flight Kit keeps the address
  // in a file. Logbook's own installer puts it in the shortcut.
  FileView { id: address; preload: false; blockLoading: true; printErrors: false }
  function quickLogAddress() {
    address.path = logbook.host.paths.config + "/../flight-kit/logbook.url"
    var urls = [address.text().trim()]
    address.path = ""
    for (var command in logbook.host.hotkeys) {
      var match = /^(?:~\/\.local\/bin\/)?logbook-entry (https?:\/\/\S+)$/.exec(command)
      if (match) urls.push(match[1])
    }
    var valid = urls.filter(u => u && Schema.validConfigValue("logbookUrl", u)).map(u => u.replace(/\/$/, ""))
    return new Set(valid).size === 1 ? valid[0] : ""
  }

  // Check the public share target, without cookies, redirects or draft text.
  Script { id: probe }
  loading: probe.running
  function check(id) {
    probe.queue({
      script: "exec curl -qfs --globoff --max-time 5 --max-filesize 16384 --config -",
      input: 'url = "' + logbook.origin + '/manifest.webmanifest"\n',
      done: function(output, code) {
        if (id !== logbook.rowId) return
        var app
        try { app = JSON.parse(output) } catch (e) {}
        if (code || app?.short_name !== "Logbook" || app.share_target?.action !== "/share" || app.share_target.method !== "POST")
          logbook.host.toast("failure", "Could not verify Logbook at this address")
        else if (app.x_logbook_drafts === true) logbook.host.toast("success", "Logbook supports drafts")
        else logbook.host.toast("success", "Logbook is reachable. Draft support unconfirmed")
      }
    })
    return {}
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
    var setup = id === "setting:logbookUrl"
    if (!logbook.rowId) return []
    var list = setup ? [
      { id: logbook.rowId, title: "Check Logbook Connection", section: "primary", icon: "check" },
      { id: logbook.rowId + "/visit", title: "Open Logbook", section: "primary", icon: "open" }
    ] : [{ id: "open", title: "Add to Logbook", shortcut: "↵", section: "primary", icon: "edit" }]
    if (logbook.lastDraft) list.push({ id: setup ? logbook.rowId + "/retry" : "retry", title: "Reopen Last Draft", section: "primary", icon: "open" })
    return list
  }
  function about(id) { return [{ label: "Logbook", value: logbook.origin }] }

  function perform(action, id, request) {
    if (!logbook.origin || id !== logbook.rowId) throw new Error("Check the Logbook address in Settings")
    if (action === "check") return logbook.check(id)
    if (action !== "open" && action !== "retry" && action !== "visit") throw new Error("Unknown Logbook action")
    if (action === "retry" && !logbook.lastDraft) throw new Error("The last draft has expired")
    if (logbook.host.browser.busy) throw new Error("The browser is still opening. Try again in a moment.")
    var page
    if (action === "visit") page = Web.redirectPage(logbook.origin + "/log")
    else {
      var text = action === "retry" ? logbook.lastDraft : request.rawQuery
      page = Web.logbookPage(logbook.origin, text)
      logbook.lastDraft = text
      forget.restart()
    }
    logbook.host.whenHidden(function() {
      if (id === logbook.rowId) logbook.host.browser.openPage(page)
    })
    return { close: true }
  }
}
