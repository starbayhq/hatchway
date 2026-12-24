import QtQuick
import Quickshell
import Quickshell.Io
import "../core/OmarchyMenu.js" as OmarchyMenu

// Omarchy's menu file and the user's additions to it, which of their conditions
// hold right now, and the rows some menus get from a command, like the fonts.
Item {
  id: source

  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  property var defaultItems: []
  property var userItems: []
  readonly property var tree: OmarchyMenu.buildTree(OmarchyMenu.completed(source.defaultItems, source.userItems), source.userItems)
  property var guards: ({ when: {}, checked: {}, disabled: {} })
  property var providerItems: ({})
  readonly property bool loading: guardProc.running || providerProc.running


  onTreeChanged: source.refresh()

  function refresh() {
    if (stock.model && !guardProc.running) {
      var items = {}
      source.tree.order.forEach(function(id) { if (/^[A-Za-z0-9._-]+$/.test(id)) items[id] = source.tree.items[id] })
      guardProc.requestTree = source.tree
      guardProc.command = ["bash", "-lc", stock.model.guardScript(items)]
      guardProc.running = true
    }
    if (!providerProc.running) {
      providerProc.command = ["bash", "-lc", OmarchyMenu.providerScript(source.tree)]
      providerProc.running = true
    }
  }

  // The menu's own compiler asks each thing once for all the conditions about
  // it, five times faster than one check after another. If Omarchy ever moves
  // it, every item shows.
  QtObject {
    id: stock
    property var model: null
    Component.onCompleted: {
      var url = "file://" + (source.omarchyPath + "/shell/plugins/menu/MenuModel.js").split("/").map(encodeURIComponent).join("/")
      try {
        stock.model = Qt.createQmlObject("import QtQml\nimport " + JSON.stringify(url) + " as Stock\n"
          + "QtObject { function guardScript(items) { return Stock.guardScript(items) } }", source, "OmarchyMenuModel")
      } catch (e) { console.warn("[hatchway] Omarchy's menu conditions are not checked: " + e) }
      source.refresh()
    }
  }

  Process {
    id: guardProc
    property var requestTree: null
    stdout: StdioCollector { id: guardRows }
    onExited: function(exitCode) {
      if (guardProc.requestTree !== source.tree) source.refresh()
      else if (exitCode === 0) source.guards = OmarchyMenu.parseGuardOutput(guardRows.text)
      else console.warn("[hatchway] could not check the menu's conditions; keeping the last answers")
    }
  }

  Process {
    id: providerProc
    stdout: StdioCollector { id: providerRows }
    onExited: source.providerItems = OmarchyMenu.providerItems(source.tree, providerRows.text)
  }

  function parse(text, path) {
    var parsed = OmarchyMenu.parse(text)
    if (parsed.error) console.warn("[hatchway] ignoring unreadable " + path + ": " + parsed.error)
    return parsed.items
  }

  FileView {
    path: source.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.defaultItems = source.parse(text(), path)
    onLoadFailed: console.error("[hatchway] no Omarchy menu at " + path)
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/extensions/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.userItems = source.parse(text(), path)
    onLoadFailed: source.userItems = []
  }
}
