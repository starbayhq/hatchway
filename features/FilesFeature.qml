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
    : service.searchStatus === service.missingAddress ? "Can’t Find Local File"
    : service.searchStatus === service.unreadableFolder ? "Couldn’t Read Folder"
    : service.searchStatus === service.failedLookup ? "Couldn’t Search Files"
    : service.searchStatus === 3 ? "File Search Needs fd" : service.searchStatus ? "Couldn’t List Files" : ""
  readonly property string searchHint: files.timedOut ? "Reopen Search Files to try again, or type a folder path."
    : service.searchStatus === service.missingAddress ? "Paste the address of one local file or folder, or type a path starting with ~/ or /."
    : service.searchStatus === service.unreadableFolder ? "Check the folder path and that you have permission to open it."
    : service.searchStatus === service.failedLookup ? "Reopen Search Files to try again, or type a folder path."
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
    layout: "split", scrollPreview: true, restoreById: true, placeholder: "Search files, or type a path…", searchError: files.searchError,
    enclosingFolder: (query) => Files.enclosingFolder(query, files.home),
    empty: {
      glyph: "\uf15b", title: "No Recent Files",   // nf-fa-file
      message: files.searchHint || "Type a name to search your folders.",
      noMatchTitle: files.emptyFolder?.title || "No Matching Files",
      noMatchMessage: files.emptyFolder?.message || files.searchHint
        || (service.hidden ? "Check the folders and exclusions in File Search settings." : "Hidden and ignored files are left out. Settings can change that.")
    }
  })

  function fallbacks() {
    return files.isOn("builtin:search-files") ? [{ id: "files:search", title: "Search Files", glyph: "\uf07c" }] : []   // nf-fa-folder_open
  }

  // ----------------------------------------------------------- the list

  // The files on screen, by row id. Changed in place: the detail pane's binding
  // reads them, and must not run again for it.
  readonly property var shown: ({ files: {} })
  property var emptyFolder: null

  function folderHint(path) {
    var hint = path.name ? "Try a shorter name." : service.hidden ? "" : "Type a dot to see hidden names."
    var leave = path.folder === "/" ? "Try another path." : "Shift+Tab goes up one folder."
    return { title: path.name ? "No Matching Files" : service.hidden ? "Empty Folder" : "No Visible Items",
      message: hint ? hint + " " + leave : leave }
  }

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
    return [...new Set(own.filter(Files.validPath).concat(Files.recentPaths(recentFile.text())))].slice(0, 60)
  }

  function cancelSearch() { service.cancel() }
  function search(request, callback) {
    var query = request.query.trim(), path = Files.pathQuery(query, files.home)
    function answer(title, list) {
      files.shown.files = {}
      files.emptyFolder = path && !list.length ? files.folderHint(path) : null
      if (!list.length) files.clearPreview()
      list.forEach((f) => { files.shown.files[Files.PREFIX + f.path] = f })
      callback(list.length ? [{ id: "files", title: title, rows: list.map((f) => Files.candidate(f, files.home)) }] : [])
    }
    if (!query) service.find("paths", files.recent().join("\n"), files.home, (found) => answer("Recent Files", found))
    else if (/^file:\/\//i.test(query)) {
      // Copy File puts a single local address on the clipboard. If that
      // file is gone, never substitute another one with a similar name.
      const target = Files.localPath(query)
      if (!target) { service.searchStatus = service.missingAddress; answer("", []); return }
      service.find("address", target, files.home, (found) => answer("", found))
    }
    else if (path) service.find("folder", Files.folderLines(path, service.hidden), path.folder, (found) => answer(Files.shortPath(path.folder, files.home), Files.inFolder(found, path.name, service.hidden)))
    else service.find("search", Files.searchLines(query), files.home, (found) => answer("", Files.rank(found, query, files.score).slice(0, 100)))
  }

  function fileFor(id) {
    var file = files.shown.files[id]
    if (!file) throw new Error("This file is no longer listed")
    return file
  }

  // The information belongs to the current selection, even while the
  // renderer is working. Only a slow preview needs a loading message.
  readonly property var preview: ({ of: "", detail: null })
  function clearPreview() {
    slow.stop()
    slow.show = null
    files.preview.of = ""
    files.preview.detail = null
    service.clearPreview()
  }
  function detail(id) {
    var file = files.fileFor(id), of = JSON.stringify(file) + (file.folder && service.hidden ? "+hidden" : "")
    if (files.preview.of !== of) {
      files.preview.of = of
      files.preview.detail = files.detailOf(file, null)
      Qt.callLater(files.loadPreview, of, file)
    }
    return files.preview.detail
  }
  function detailOf(file, preview) { return Files.detail(file, preview, files.home, (ms) => RootSearch.relativeTime(ms, Date.now())) }
  function loadPreview(of, file) {
    if (files.preview.of !== of) return
    function show(preview) {
      if (files.preview.of !== of) return
      slow.stop()
      slow.show = null
      files.preview.detail = files.detailOf(file, preview)
      files.host.detailChanged("files")
    }
    slow.show = () => show({ notice: "Loading preview…" })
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
        if (request.targetKey !== undefined && request.targetKey !== file.revision) throw new Error("Selection changed. Check the file again.")
        service.trash(file, (success, changed) => {
          if (changed) files.host.toast("failure", "File changed or removed. Check the selection.")
          else if (!success) { files.host.toast("failure", "Could not move " + file.name + " to the Trash"); return }
          else files.host.toast("success", file.name + " moved to the Trash")
          service.refresh()
          files.host.rowsChanged("files")
        })
        return {}
    }
    throw new Error("Unknown action " + action)
  }

  FileSearch {
    id: service
    open: files.host.activeView === "files"
    onOpenChanged: if (!open) {
      files.shown.files = {}
      files.emptyFolder = null
      files.clearPreview()
    }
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
