import QtQuick
import Quickshell
import Quickshell.Io
import "../services"
import "../core/Files.js" as Files
import "../core/Frecency.js" as Frecency
import "../core/RootSearch.js" as RootSearch

// Search Files: by name, or by walking a path like ~/Projects/. Without a
// search, the files opened last.
Feature {
  id: files

  readonly property string home: files.host.paths.home
  readonly property bool timedOut: service.expired(service.searchStatus)
  readonly property string searchError: files.timedOut ? "File Search Timed Out"
    : service.searchStatus === 3 ? "File Search Needs fd" : service.searchStatus ? "Couldn’t List Files" : ""
  readonly property string searchHint: files.timedOut ? "Reopen Search Files to try again, or type a folder path."
    : !service.folders.length ? "Add a folder in Settings, or type a path starting with ~/ or /."
    : service.searchStatus === 3 ? "Omarchy comes with it. Install it again with: sudo pacman -S fd"
    : service.searchStatus ? "Check your search folders in Settings, then reopen Search Files." : ""

  kinds: ["files"]
  hotkey: "files"
  function settingsTarget(id) { return "File Search" }
  prefixes: [Files.PREFIX, "files:"]
  candidates: [RootSearch.command({
    id: "builtin:search-files", title: "Search Files", glyph: "\uf002",   // nf-fa-search
    keywords: ["open file", "folder", "find", "document", "finder"]
  })]
  view: ({
    layout: "split", placeholder: "Search files, or type a path…", loading: !service.listed, searchError: files.searchError,
    empty: {
      glyph: "\uf15b", title: files.searchError || "No Recent Files",   // nf-fa-file
      message: files.searchHint || "Type a name to search your folders.",
      noMatchTitle: files.searchError || "No Matching Files",
      noMatchMessage: files.searchHint || "Hidden and ignored files are left out. Settings can change that."
    }
  })

  function fallbacks() {
    return files.isOn("builtin:search-files") ? [{ id: "files:search", title: "Search Files", glyph: "\uf07c" }] : []   // nf-fa-folder_open
  }

  // ----------------------------------------------------------- the list

  // The files on screen, by row id. Changed in place: the detail pane's binding
  // reads them, and must not run again for it.
  readonly property var shown: ({ files: {} })

  function entering() { service.refresh() }
  // Files that no longer count are forgotten. Commands aren't: once used, they show before you type.
  function opened() {
    var store = files.host.root.frecency, old = Frecency.spent(store.doc?.items || {}, Files.PREFIX, Date.now())
    if (old.length) store.note((doc) => old.forEach((id) => { delete doc.items[id] }))
  }

  function score(path) {
    var used = files.host.root.frecency.doc.items[Files.PREFIX + path]
    return used ? Frecency.score(used.anchor, Date.now() / 1000) : 0
  }
  function recent() {
    var items = files.host.root.frecency.doc?.items || {}
    var own = Object.keys(items).filter((id) => id.startsWith(Files.PREFIX))
      .sort((a, b) => items[b].openedAt - items[a].openedAt).map((id) => id.slice(Files.PREFIX.length))
    return [...new Set(own.concat(Files.recentPaths(recentFile.text())))].filter((path) => !path.includes("\n")).slice(0, 60)
  }

  function cancelSearch() { service.cancel() }
  function search(request, callback) {
    var query = request.query.trim(), path = Files.pathQuery(query, files.home)
    function answer(title, list) {
      files.shown.files = {}
      list.forEach((f) => { files.shown.files[Files.PREFIX + f.path] = f })
      callback(list.length ? [{ id: "files", title: title, rows: list.map((f) => Files.candidate(f, files.home)) }] : [])
    }
    if (!query) service.find("paths", files.recent().join("\n"), files.home, (found) => answer("Recent Files", found))
    else if (path) service.find("folder", Files.folderLines(path), path.folder, (found) => answer(Files.shortPath(path.folder, files.home), Files.inFolder(found, path.name).slice(0, 500)))
    else service.find("search", Files.searchLines(query), files.home, (found) => answer("", Files.rank(found, query, files.score).slice(0, 100)))
  }

  function fileFor(id) {
    var file = files.shown.files[id]
    if (!file) throw new Error("This file is no longer listed")
    return file
  }

  // The last preview stays up while the next one loads, but not for long. `of`
  // is the file as it was.
  readonly property var preview: ({ of: "", detail: null })
  function detail(id) {
    var file = files.fileFor(id), of = JSON.stringify(file)
    if (files.preview.of !== of) {
      files.preview.of = of
      Qt.callLater(files.loadPreview, of, file)
    }
    return files.preview.detail || files.detailOf(file, null)
  }
  function detailOf(file, preview) { return Files.detail(file, preview, files.home, (ms) => RootSearch.relativeTime(ms, Date.now())) }
  function loadPreview(of, file) {
    if (files.preview.of !== of) return
    function show(preview) {
      if (files.preview.of !== of) return
      slow.stop()
      files.preview.detail = files.detailOf(file, preview)
      files.host.detailChanged("files")
    }
    slow.show = () => show(null)
    slow.restart()
    service.preview(file.path, show)
  }
  Timer { id: slow; property var show: null; interval: 150; onTriggered: slow.show() }

  // ------------------------------------------------------------- one file

  function actions(id) {
    if (id === "files:search") return [{ id: "open", title: "Search Files", shortcut: "↵", section: "primary", icon: "search" }]
    return Files.actionsFor(files.fileFor(id))
  }
  function about(id) { return id === "files:search" ? [{ label: "Title", value: "Search Files" }] : files.detailOf(files.fileFor(id), null).info }

  function perform(action, id, request) {
    if (id === "files:search") return { push: { kind: "files", title: "Search Files", value: request.query } }
    var file = files.fileFor(id), folder = file.folder ? file.path : Files.parentOf(file.path)
    switch (action) {
      case "open":
        files.host.root.recordVisit(id, "")
        files.host.openTarget(file.path)
        return { close: true }
      case "reveal":
        Quickshell.execDetached(["bash", "-c", 'busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 org.freedesktop.FileManager1 ShowItems ass 1 "$1" "" &>/dev/null || exec xdg-open "$2"',
          "hatchway-files", Files.fileUri(file.path), folder])
        return { close: true }
      case "terminal":
        Quickshell.execDetached(["uwsm-app", "--", "xdg-terminal-exec", "--dir=" + folder])
        return { close: true }
      case "copy-path":
      case "copy-name":
        files.host.clipboard.copy(action === "copy-name" ? file.name : file.path)
        return { close: true }
      case "copy-file":
        files.host.clipboard.copy(Files.fileUri(file.path) + "\r\n", "text/uri-list")
        return { close: true }
      case "trash":
        if (trasher.running) throw new Error("Still moving the last one to the Trash")
        trasher.file = file
        trasher.running = true
        return {}
    }
    throw new Error("Unknown action " + action)
  }

  Process {
    id: trasher
    property var file: null
    command: ["gio", "trash", "--", trasher.file ? trasher.file.path : ""]
    onExited: function(exitCode) {
      if (exitCode !== 0) { files.host.toast("failure", "Could not move " + trasher.file.name + " to the Trash"); return }
      files.host.toast("success", trasher.file.name + " moved to the Trash")
      service.refresh()
      files.host.rowsChanged("files")
    }
  }

  FileSearch {
    id: service
    open: files.host.launcherOpen
    home: files.home
    directory: files.host.paths.runtime
    scopes: files.host.config.fileSearchScopes
    ignored: files.host.config.fileSearchIgnorePatterns
    hidden: files.host.config.fileSearchIncludeHiddenFiles
    // Names that came or went while the view was opening.
    onListChanged: files.host.rowsChanged("files")
  }

  FileView {
    id: recentFile
    path: (Quickshell.env("XDG_DATA_HOME") || files.home + "/.local/share") + "/recently-used.xbel"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
}
