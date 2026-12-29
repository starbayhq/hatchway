// File search: what to look for in the list of names, and how the finds are
// ordered and shown. services/FileSearch.qml runs the commands.

var PREFIX = "file:"

// ------------------------------------------------------------ searching

function words(query) { return query.toLowerCase().split(/\s+/).filter(Boolean) }

function escapeRegex(text) { return text.replace(/[\\.\[\]{}()*+?^$|]/g, "\\$&") }

// Paths reach find one per line, then as NUL-separated names.
function validPath(path) { return path.startsWith("/") && !/[\0\r\n]/.test(path) }

function localPath(uri) {
  const match = uri.match(/^file:\/\/(?:localhost)?(\/[^?#]*)$/i)
  if (!match || /%2f/i.test(match[1])) return ""
  try {
    const path = decodeURIComponent(match[1])
    return validPath(path) ? path : ""
  } catch (e) { return "" }
}

// Only explicit folders. A blank entry in config.json must never become /.
// Paths under home are relative so the user's name doesn't match a search.
function searchFolders(scopes, home) {
  return scopes.filter((path) => /^(\/|~(\/|$))/.test(path) && !/[\0\r\n]/.test(path))
    .map((path) => shortPath(path, home).replace(/\/+$/, "").replace(/^~(?=\/|$)/, ".") || "/")
}

// What FileSearch's search script reads.
function searchLines(query) {
  const all = words(query)
  const exact = "(^|/)" + escapeRegex(all.join(" ")) + "(\\.[^./]+)?$"
  const literal = "(^|/)" + escapeRegex(query.trim()) + "$"
  return [escapeRegex(all[all.length - 1]) + "[^/]*$", exact, literal].concat(all).join("\n") + "\n"
}

// A query that is a path walks folders instead: {folder, name}, or null.
function pathQuery(query, home) {
  let q = query.trim().replace(/^~(?=\/|$)/, home)
  if (!q.startsWith("/")) return null
  if (q === home) q += "/"
  const cut = q.lastIndexOf("/")
  return { folder: q.slice(0, cut) || "/", name: q.slice(cut + 1) }
}

function enclosingFolder(query, home) {
  const path = pathQuery(query, home)
  const folder = path && path.folder.replace(/\/+$/, "")
  if (!folder) return null
  return { query: folderQuery(parentOf(folder), home), id: PREFIX + folder }
}

function folderQuery(folder, home) { return shortPath(folder, home).replace(/\/?$/, "/") }

// Match the typed prefix before limiting the list, even in a very large folder.
function folderLines(path, hidden) {
  return path.folder + "\n" + path.name + "\n^" + (path.name ? escapeRegex(path.name) : hidden ? "." : "[^.]") + "\n"
}

// Tab-separated metadata followed by the path, which can itself contain
// tabs. Keep the device, inode and change time together at full precision.
function parse(output, folder) {
  return output.split("\n").map((line) => line.match(/^(-?[\d.]+)\t(\d+)\t([^\t]+)\t([^\t]+)\t(.+)$/)).filter(Boolean).map((m) => {
    const path = (m[5].startsWith("/") ? m[5] : folder.replace(/\/$/, "") + "/" + m[5]).replace(/(.)\/+$/, "$1")
    return { path: path, name: path.slice(path.lastIndexOf("/") + 1) || "/", folder: m[3] === "d",
      modified: Math.round(m[1] * 1000), size: Number(m[2]), revision: m[4] }
  })
}

// Closest name first, then the ones you opened from here most, then the
// newest, those deep in a source tree or a cache after your own. `score(path)`: how much it was opened, 0 for never.
function rank(files, query, score) {
  const parts = words(query), whole = parts.join(" "), starts = parts.map((p) => new RegExp("(^|[^a-z0-9])" + escapeRegex(p)))
  // A complete name beats one with another extension, even if less recent.
  function closeness(original) {
    if (original === query) return -2
    const name = original.toLowerCase()
    if (name === whole) return -1
    if (name.replace(/\.[^.]+$/, "") === whole) return 0
    if (name.startsWith(whole)) return 1
    if (starts.every((start) => start.test(name))) return 2
    return parts.every((p) => name.includes(p)) ? 3 : 4
  }
  return files.map((f) => ({ file: f, close: closeness(f.name), used: score(f.path), deep: f.path.split("/").length > 8 }))
    .sort((a, b) => a.close - b.close || b.used - a.used || a.deep - b.deep || b.file.modified - a.file.modified)
    .map((r) => r.file)
}

// The literal name can arrive twice, once before the folder's cutoff
// and once among the prefixes. A dot explicitly asks for hidden names.
function inFolder(files, name, hidden, limit = 500) {
  const prefix = name.toLowerCase(), matches = []
  let exact = false
  for (const file of files) {
    if (!hidden && file.name.startsWith(".") && !name.startsWith(".")) continue
    const lower = file.name.toLowerCase()
    if (!lower.startsWith(prefix)) continue
    if (file.name === name) {
      if (exact) continue
      exact = true
    }
    matches.push({ file, lower, order: file.name === name ? 0 : lower === prefix ? 1 : 2 })
  }
  function compare(a, b) { return a.order - b.order || b.file.folder - a.file.folder || a.lower.localeCompare(b.lower) }

  // Qt's Array.sort can make millions of comparisons on a few thousand
  // names. Sort short runs and merge only as far as the visible list.
  function first(rows) {
    if (rows.length <= 48) return rows.sort(compare).slice(0, limit)
    const half = rows.length >> 1, a = first(rows.slice(0, half)), b = first(rows.slice(half))
    const top = []
    let i = 0, j = 0
    while (top.length < limit && (i < a.length || j < b.length)) {
      if (j === b.length || (i < a.length && compare(a[i], b[j]) <= 0)) top.push(a[i++])
      else top.push(b[j++])
    }
    return top
  }
  return first(matches).map((r) => r.file)
}

// Paths from recently-used.xbel, the desktop's list of opened files, newest first.
function recentPaths(xbel) {
  var out = []
  xbel.replace(/<bookmark\s([^>]*)>/g, function(_, attributes) {
    function value(name) { return (attributes.match(new RegExp("\\b" + name + '="([^"]*)"')) || ["", ""])[1] }
    var href = value("href").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&")
    const path = localPath(href)
    if (path) out.push({ path: path, at: Math.max(Date.parse(value("visited")) || 0, Date.parse(value("modified")) || 0) })
  })
  return out.sort((a, b) => b.at - a.at).map((r) => r.path)
}

// ------------------------------------------------------------- showing

function parentOf(path) { return path.slice(0, path.lastIndexOf("/")) || "/" }
function shortPath(path, home) { return path === home || path.startsWith(home + "/") ? "~" + path.slice(home.length) : path }

var KINDS = [
  { name: "Image", glyph: "\uf1c5", endings: "png jpg jpeg gif webp svg bmp avif heic tiff ico xcf psd" },   // nf-fa-file_image_o
  { name: "Video", glyph: "\uf1c8", endings: "mp4 mkv webm mov avi m4v mpg" },                             // nf-fa-file_video_o
  { name: "Audio", glyph: "\uf1c7", endings: "mp3 flac ogg opus wav m4a aac" },                            // nf-fa-file_audio_o
  { name: "PDF", glyph: "\uf1c1", endings: "pdf" },                                                        // nf-fa-file_pdf_o
  { name: "Archive", glyph: "\uf1c6", endings: "zip tar gz xz zst bz2 7z rar iso" },                       // nf-fa-file_archive_o
  { name: "Document", glyph: "\uf1c2", endings: "doc docx odt rtf epub" },                                 // nf-fa-file_word_o
  { name: "Spreadsheet", glyph: "\uf1c3", endings: "xls xlsx ods csv tsv" },                               // nf-fa-file_excel_o
  { name: "Presentation", glyph: "\uf1c4", endings: "ppt pptx odp key" },                                  // nf-fa-file_powerpoint_o
  { name: "Text", glyph: "\uf15c", endings: "txt md markdown org log" },                                   // nf-fa-file_text
  { name: "Code", glyph: "\uf1c9", endings: "js ts jsx tsx mjs py rb rs go c h cc cpp hpp java kt swift lua sh bash zsh fish qml html css scss json jsonc yaml yml toml xml sql php vue svelte ex exs hs ml zig nix conf ini" }   // nf-fa-file_code_o
]

function kindOf(file) {
  if (file.folder) return { name: "Folder", glyph: "\uf07b" }                                              // nf-fa-folder
  const ending = file.name.match(/.\.([^.]+)$/)?.[1].toLowerCase()
  return KINDS.find((k) => k.endings.split(" ").includes(ending)) || { name: "File", glyph: "\uf15b" }   // nf-fa-file
}

function candidate(file, home) {
  return {
    id: PREFIX + file.path, targetKey: file.revision, title: file.name, subtitle: shortPath(parentOf(file.path), home), glyph: kindOf(file).glyph,
    // Tab goes into a folder.
    completion: file.folder ? folderQuery(file.path, home) : ""
  }
}

function formatSize(bytes) {
  if (bytes === 1) return "1 byte"
  const units = ["bytes", "KB", "MB", "GB", "TB"]
  let n = bytes, u = 0
  while (n >= 1000 && u < units.length - 1) { n /= 1000; u++ }
  return (n >= 100 ? Math.round(n) : Math.round(n * 10) / 10) + " " + units[u]
}

var PREVIEW_BYTES = 12000
var PREVIEW_ITEMS = 60

// preview: {image, text, notice, more} once it is there (FileSearch.preview).
function detail(file, preview, home, when) {
  return {
    image: preview?.image || "", text: preview?.text || "", notice: preview?.notice || "",
    excerptNote: preview?.more ? "Showing the first " + PREVIEW_ITEMS + " items"
      : preview?.text && !file.folder && file.size > PREVIEW_BYTES ? "Showing the first " + formatSize(PREVIEW_BYTES) : "",
    imageRevision: preview?.image === file.path ? file.revision : "",
    info: [{ label: "Name", value: file.name }, { label: "Where", value: shortPath(parentOf(file.path), home) }, { label: "Type", value: kindOf(file).name }]
      .concat(file.folder ? [] : [{ label: "Size", value: formatSize(file.size) }], [{ label: "Modified", value: when(file.modified) }])
  }
}

// What Qt can draw itself; the preview script makes pictures of some others.
function isPicture(mime) { return /^image\/(png|jpeg|gif|webp|svg\+xml|bmp|x-ms-bmp|avif)$/.test(mime) }

function fileUri(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }

function actionsFor(file) {
  return [
    { id: "open", title: file.folder ? "Open Folder" : "Open", shortcut: "↵", section: "primary", icon: file.folder ? "folder" : "open" },
    { id: "reveal", title: "Show in File Manager", shortcut: "Ctrl ↵", section: "primary", icon: file.folder ? "reveal" : "folder" },
    { id: "terminal", title: "Open Terminal Here", shortcut: "Ctrl Shift T", section: "primary", icon: "terminal" },
    { id: "copy-path", title: "Copy Path", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" },
    { id: "copy-file", title: file.folder ? "Copy Folder" : "Copy File", shortcut: "Ctrl Alt C", section: "copy", icon: "copy" },
    { id: "copy-name", title: file.folder ? "Copy Folder Name" : "Copy File Name", section: "copy", icon: "copy" },
    { id: "trash", title: "Move to Trash", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true }
  ]
}

if (typeof module !== "undefined") {
  module.exports = { searchFolders, searchLines, pathQuery, enclosingFolder, folderLines, parse, rank, inFolder, recentPaths, localPath, fileUri }
}
