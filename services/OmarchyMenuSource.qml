import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../core/OmarchyMenu.js" as OmarchyMenu

// Omarchy's menu file and the user's additions to it, which of their conditions
// hold right now, and the rows some menus get from a command, like the fonts.
Item {
  id: source

  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  property var defaultItems: []
  property var userItems: []
  // Older shells only have the English menu. Let the shell watch the choice
  // of language and read just the corresponding menu catalog.
  readonly property string language: typeof I18n === "undefined" ? "en" : I18n.language
  readonly property var catalog: source.language === "en" ? null : I18n.parseCatalog(catalogFile.text())
  FileView {
    id: catalogFile
    path: source.language === "en" ? "" : source.omarchyPath + "/default/i18n/" + source.language + "/menu.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
  }
  readonly property var tree: OmarchyMenu.buildTree(OmarchyMenu.completed(source.defaultItems, source.userItems), source.userItems, source.catalog)
  // Keep the same candidates when an opening gets the same answers. The
  // shell checks conditions in parallel, so only their order may differ.
  property string guardRecords: ""
  readonly property var guards: OmarchyMenu.parseGuardOutput(source.guardRecords)
  property string providerRecords: ""
  readonly property var providerItems: OmarchyMenu.providerItems(source.tree, source.providerRecords)
  readonly property bool loading: guardProc.running || providerProc.running

  onTreeChanged: {
    // Rows from an old provider must never run a new provider's command.
    source.providerRecords = ""
    source.refresh()
  }

  function refresh() {
    if (stock.model) source.check(guardProc, source.guardScript)
    source.check(providerProc, OmarchyMenu.providerScript)
  }

  // On opening, the menu still shows its last answers. Only a condition
  // that can hide or disable this particular action should hold up Enter.
  function checkingAction(candidate) {
    if (!guardProc.running) return false
    var items = source.tree.items, item = items[candidate.menuId]
    return !!(item?.disabled || item?.when || candidate.menuPath.some(id => items[id]?.when))
  }

  // Compile the checks once per menu, then run them on every opening.
  function check(proc, compile) {
    // A quick reopen may follow a change that the running check missed.
    if (proc.running) { proc.again = true; return }
    proc.again = false
    if (proc.requestTree !== source.tree) {
      var script = compile(source.tree)
      proc.command = script ? ["bash", "-lc", script] : []
      proc.requestTree = source.tree
    }
    if (proc.command.length) proc.running = true
    else if (proc === guardProc) source.guardRecords = ""
  }

  function guardScript(tree) {
    var items = {}
    tree.order.forEach(function(id) { if (/^[A-Za-z0-9._-]+$/.test(id)) items[id] = tree.items[id] })
    return stock.model.guardScript(items)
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
    property bool again: false
    property var requestTree: null
    stdout: StdioCollector { id: guardRows }
    onExited: function(exitCode) {
      if (guardProc.again || guardProc.requestTree !== source.tree) source.check(guardProc, source.guardScript)
      else if (exitCode === 0) source.guardRecords = guardRows.text.split("\n").sort().join("\n")
      else console.warn("[hatchway] could not check the menu's conditions; keeping the last answers")
    }
  }

  Process {
    id: providerProc
    property bool again: false
    property var requestTree: null
    stdout: StdioCollector { id: providerRows }
    onExited: {
      if (providerProc.again || providerProc.requestTree !== source.tree) source.check(providerProc, OmarchyMenu.providerScript)
      else source.providerRecords = providerRows.text
    }
  }

  // As in Omarchy, a read during a save must not drop a user's overrides.
  // Only the extension can legitimately be empty.
  function parse(text, path, previous, required) {
    var parsed = OmarchyMenu.parse(text)
    if (parsed.error) console.warn("[hatchway] ignoring unreadable " + path + ": " + parsed.error)
    return parsed.error || (required && !parsed.items.length) ? previous : parsed.items
  }

  FileView {
    path: source.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.defaultItems = source.parse(text(), path, source.defaultItems, true)
    onLoadFailed: console.error("[hatchway] no Omarchy menu at " + path)
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/extensions/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: source.userItems = source.parse(text(), path, source.userItems, false)
    onLoadFailed: if (source.userItems.length) source.userItems = []
  }
}
