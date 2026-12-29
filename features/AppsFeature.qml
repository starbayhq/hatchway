import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "../core/Apps.js" as Apps
import "../core/Hotkeys.js" as Hotkeys
import "../core/Windows.js" as Windows

// Installed applications. Opening one that has a window switches to it.
Feature {
  id: apps

  property var library: null
  readonly property var hotkeys: apps.host.hotkeys

  // The apps with a window open, as {candidate id: true}. Rows bind to it
  // instead of carrying it in the search results, so a window opening or
  // closing turns one dot on or off and leaves the list alone. The classes are
  // joined into a string so a second window of an app changes nothing.
  readonly property string windowClasses: ToplevelManager.toplevels.values
    .map(function(t) { return String(t.appId || "") })
    .filter(function(c, i, all) { return c && all.indexOf(c) === i }).sort().join("\n")
  // Browser profiles some app names (Apps.claimedProfiles).
  readonly property var claimed: Apps.claimedProfiles(apps.candidates)
  readonly property var firstByKey: Apps.firstByWindowKey(apps.candidates)
  readonly property var running: Apps.runningApps(apps.candidates, apps.windowClasses.split("\n"), apps.claimed)

  function rebuild() {
    var entries = apps.library ? apps.library.sortedEntries("").map(function(row) { return row.entry })
      : (DesktopEntries.applications.values || []).filter(function(e) { return !e.noDisplay })
    var first = Object.create(null)
    apps.candidates = entries.filter(function(e) { return e && e.id }).map(function(e) {
      var app = Apps.appCandidate(e), name = app.title.trim().toLowerCase()
      app.hotkey = Hotkeys.forApp(e, apps.hotkeys)
      // Distinguish identical names, even across Favorites and Applications.
      // Keep the IDs out of subtitle matching or “org” finds every one.
      if (!first[name]) first[name] = app
      else if (first[name].id !== app.id) {
        first[name].displaySubtitle = first[name].appId + ".desktop"
        app.displaySubtitle = app.appId + ".desktop"
      }
      return app
    })
  }

  Component.onCompleted: later.restart()
  onLibraryChanged: later.restart()
  onHotkeysChanged: later.restart()
  Timer { id: later; interval: 30; onTriggered: apps.rebuild() }
  Connections {
    target: apps.library
    ignoreUnknownSignals: true
    function onAppsChanged() { later.restart() }
  }
  Connections {
    target: apps.library ? null : DesktopEntries.applications
    ignoreUnknownSignals: true
    function onValuesChanged() { later.restart() }
  }

  function commandActions(candidate) { return Apps.actionsFor(candidate) }
  function commandAbout(candidate) { return [{ label: "Desktop Entry", value: candidate.appId + ".desktop" }] }

  function run(action, candidate, request) {
    switch (action) {
      case "open": apps.open(candidate); return { close: true }
      case "open-new": apps.launch(candidate); return { close: true }
      case "copy-id":
        apps.host.clipboard.copy(candidate.appId + ".desktop")
        return { close: true }
    }
    throw new Error("Unknown action " + action)
  }

  // Whatever goes wrong on the way (no Hyprland, no match), the app starts.
  function open(candidate) {
    if (!candidate.windowKeys.length) { apps.launch(candidate); return }
    apps.host.windows.list(function(clients) {
      var address = Apps.findAppWindow(clients, candidate.windowKeys, apps.claimed)
      if (!address) { apps.launch(candidate); return }
      apps.host.windows.switchTo(address, { bring: clients.some(function(c) { return c.address === address && Windows.isMinimized(c) }) })
    })
  }

  function launch(candidate) {
    apps.host.whenHidden(function() {
      if (apps.library) apps.library.launch(candidate.appId, candidate.title)
      else Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", candidate.appId + ".desktop"])
    })
  }

  // {name, icon} of the app a window class belongs to.
  function appFor(windowClass) {
    var app = Apps.findApp(apps.candidates, windowClass, apps.claimed, apps.firstByKey)
    if (app) return { name: app.title, icon: app.iconName }
    var entry = windowClass ? DesktopEntries.heuristicLookup(windowClass) : null
    return { name: entry && entry.name ? String(entry.name) : windowClass, icon: entry && entry.icon ? String(entry.icon) : "" }
  }
}
