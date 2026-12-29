// Clipboard History: categories, dedup by content hash, retention, sections, the detail pane and actions. Pure logic; the
// watcher (services/ClipboardWatcher.qml) and the store live in QML.

// A text of more than 8 KB lives in a file, the entry's `path`, and its
// `text` is only the start of it. An image has a `path` and no `text`.

// Search and the list read only this much of each entry. shortcut: a match
// past 8 KB of a long paste is missed; index the full text if anyone notices.
var SEARCH_LIMIT = 8192
// Unpinned entries kept regardless of age, so a busy week can't grow the
// JSON store without bound.
var MAX_ENTRIES = 1000
var DAY = 86400000
// A deleted entry is only marked for this long, so that Undo still finds its file.
var UNDO_MS = 60000

var FILTERS = [
  { id: "all", title: "All Types" },
  { id: "text", title: "Text" },
  { id: "image", title: "Images" },
  { id: "file", title: "Files" },
  { id: "link", title: "Links" },
  { id: "color", title: "Colors" },
  { id: "pinned", title: "Pinned Entries" }
]

// What clipboardHistoryDuration means, in days.
var DURATIONS = { P1D: 1, P1W: 7, P1M: 30, P3M: 91, P6M: 182, P1Y: 365, unlimited: Infinity }

var KINDS = {
  text: { title: "Text", glyph: "\uf15c" },     // nf-fa-file_text
  link: { title: "Link", glyph: "\uf0c1" },     // nf-fa-link
  email: { title: "Email", glyph: "\uf0e0" },   // nf-fa-envelope
  image: { title: "Image", glyph: "\uf03e" },   // nf-fa-picture_o
  file: { title: "File", glyph: "\uf15b" },     // nf-fa-file
  color: { title: "Color", glyph: "\uf1fc" }    // nf-fa-paint_brush
}

// The paths of files copied in a file manager, or [] for any other text.
function filePaths(text) {
  if (!/^\s*file:\/\//.test(text)) return []
  const paths = text.split("\n").filter((line) => line.trim()).map((line) => {
    const path = line.trim().match(/^file:\/\/(?:localhost)?(\/.*)$/)?.[1] || ""
    try { return decodeURIComponent(path) } catch (e) { return path }
  })
  return paths.every(Boolean) ? paths : []
}

function isImagePath(path) { return /\.(png|jpe?g|webp|gif|bmp|tiff?|svg)$/i.test(path) }

// "#abc", "#a1b2c3", "#a1b2c3d4", "rgb(1, 2, 3)" and "rgba(…)" as Qt writes a
// color, "#[aa]rrggbb", else "". hsl() and named colours stay text.
function colorHex(text) {
  const t = text.trim().toLowerCase()
  if (/^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$/.test(t)) {
    const hex = t.length > 5 ? t.slice(1) : t.slice(1).replace(/./g, "$&$&")
    return "#" + hex.slice(6) + hex.slice(0, 6)
  }
  const m = t.match(/^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*(?:,\s*([\d.]+)(%?)\s*)?\)$/)
  if (!m) return ""
  const parts = m.slice(1, 4).map(Number)
  if (m[4]) parts.unshift(Math.round(parseFloat(m[4]) / (m[5] ? 100 : 1) * 255))
  return parts.every((n) => n <= 255) ? "#" + parts.map((n) => n.toString(16).padStart(2, "0")).join("") : ""
}

// Its categories, the one it is shown as last.
function categorize(copy, web) {
  if (copy.type === "image") return ["image"]
  const files = filePaths(copy.text), text = copy.text.trim()
  if (files.length) return files.length === 1 && isImagePath(files[0]) ? ["file", "image"] : ["file"]
  if (/^mailto:\S+$/i.test(text)) return ["link", "email"]
  if (/^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(text) || (!copy.path && web?.parseAddress(text)?.sure)) return ["link"]
  return colorHex(text) ? ["color"] : ["text"]
}

function kindOf(entry) {
  const kind = entry.categories[entry.categories.length - 1]
  return KINDS.hasOwnProperty(kind) ? KINDS[kind] : KINDS.text
}
function isPinned(entry) { return typeof entry.pinned === "number" }

// Adds a copy, or bumps the entry with the same hash (count, time, source).
// `ours`: we wrote it from the history ourselves, which moves the entry up
// without counting a copy or changing its source. Entries stay newest first.
function add(entries, copy, nowMs, ours, web) {
  // The start of a long list of files can end halfway one.
  if (copy.path && copy.mime === "text/uri-list") copy.text = copy.text.replace(/[^\n]*$/, "")
  const old = entries.find((e) => e.hash === copy.hash && !e.deletedAt)
  const entry = Object.assign({}, old || {
    id: copy.hash, hash: copy.hash, source: copy.source, copyCount: 1, createdAt: nowMs, pinned: null
  }, {
    updatedAt: nowMs, type: copy.type, bytes: copy.bytes, path: copy.path,
    mime: copy.mime, text: copy.text, categories: categorize(copy, web)
  })
  if (old && !ours) {
    entry.copyCount++
    entry.source = copy.source || old.source
  }
  return [entry].concat(entries.filter((e) => e.hash !== copy.hash))
}

// Deletes an entry, or brings it back with `deletedAt` null.
function setDeleted(entries, id, deletedAt) {
  if (!entries.some((e) => e.id === id)) throw new Error("This entry is gone")
  return entries.map((e) => (e.id === id ? Object.assign({}, e, { deletedAt: deletedAt }) : e))
}

function nextDeletion(entries) {
  let at = Infinity
  for (let i = 0; i < entries.length; i++) {
    const time = entries[i].deletedAt
    if (time && time < at) at = time
  }
  return at + UNDO_MS
}

// Drops deleted entries, and unpinned ones older than the retention and past
// MAX_ENTRIES. Pinned entries are kept.
function prune(entries, nowMs, duration, restoreId) {
  const oldest = nowMs - DURATIONS[duration] * DAY, kept = [], removed = []
  let unpinned = 0
  entries.forEach((e) => {
    const recent = e.updatedAt >= oldest || e.restoredAt >= oldest
    const keep = e.deletedAt ? nowMs - e.deletedAt < UNDO_MS : isPinned(e) || (recent && unpinned++ < MAX_ENTRIES)
    if (keep) kept.push(e)
    else removed.push(e)
  })
  // Undo and unpin can bring back a copy older than the time or count limit.
  // Give only that copy a fresh place without changing when it was copied.
  const lost = restoreId && removed.find((e) => e.id === restoreId && !e.deletedAt)
  if (lost) return prune([Object.assign({}, lost, { restoredAt: nowMs }), ...entries.filter((e) => e !== lost)], nowMs, duration)
  return { entries: kept, removed: removed }
}

// The files of `before` that no entry of `after` uses, safe to delete.
function orphanedPaths(before, after) {
  const used = new Set(after.map((e) => e.path))
  return before.map((e) => e.path).filter((path) => path && !used.has(path))
}

function title(entry) {
  if (entry.name) return entry.name
  if (entry.type === "image") return "Image"
  // The copy was classified on arrival. A list title only needs a count,
  // so don't decode every file name again for every key the user types.
  if (entry.categories.includes("file")) {
    const text = entry.text.trim()
    if (text.includes("\n")) return entry.path ? "Files" : text.split(/\n\s*/).length + " Files"
    const path = filePaths(text)[0]
    if (path) return path.split("/").pop() || path
  }
  const line = entry.text.slice(0, 400).replace(/\s+/g, " ").trim()
  return line.length > 200 ? line.slice(0, 200) + "…" : line || "Text"
}

// `needle` is a RegExp, or null for no search. Lowering the case of every text
// would take several times as long.
function matches(entry, needle, filter, tail, paths, index) {
  if (filter === "pinned" ? !isPinned(entry) : filter !== "all" && !entry.categories.includes(filter)) return false
  if (!needle || (entry.name && needle.test(entry.name))) return true
  // Even a full-length slice makes a copy in QML.
  let text = entry.type === "image" ? "image" : entry.text
  if (text.length > SEARCH_LIMIT) text = text.slice(0, SEARCH_LIMIT)
  if (needle.test(text)) return true
  // Keep URI searches working, but also find the file names the preview shows.
  if (entry.categories.includes("file") && text.includes("%")) {
    if (paths[index] === undefined) {
      // Decode a whole list at once unless a malformed escape needs per-file handling.
      try { paths[index] = decodeURIComponent(text) } catch (e) { paths[index] = filePaths(text).join("\n") }
    }
    if (needle.test(paths[index])) return true
  }
  const name = entry.source?.name
  // A phrase can span the space before the app name. Only the end of
  // the copy can be part of that match.
  return !!name && needle.test(tail ? text.slice(-tail) + " " + name : name)
}

// Pinned (in pin order), then Today, Yesterday and Earlier by last copy.
// `ago` words a time, like "5 min ago".
function sections(entries, query, filter, nowMs, ago, cache) {
  const words = query.trim(), day = new Date(nowMs)
  // Midnight itself can be skipped, so compute each date's start independently.
  const today = day.setHours(0, 0, 0, 0), yesterday = day.setHours(-24, 0, 0, 0)
  const tail = words.includes(" ") ? words.length - 1 : 0
  const needle = words ? new RegExp(words.replace(/[\\.\[\]{}()*+?^$|]/g, "\\$&"), "i") : null
  // A longer literal search can only narrow the previous result. Group
  // afresh every time so the day and the relative times can still change.
  if (cache?.entries !== entries) cache = null
  const paths = cache?.paths || []
  const last = cache?.last
  const prior = last && last.filter === filter && words.startsWith(last.words) ? last.found : null
  const found = cache && words ? [] : null
  const groups = { Pinned: [], Today: [], Yesterday: [], Earlier: [] }
  for (let i = 0, n = prior ? prior.length : entries.length; i < n; i++) {
    const index = prior ? prior[i] : i, e = entries[index]
    if (e.deletedAt || !matches(e, needle, filter, tail, paths, index)) continue
    if (found) found.push(index)
    groups[isPinned(e) ? "Pinned" : e.updatedAt >= today ? "Today" : e.updatedAt >= yesterday ? "Yesterday" : "Earlier"].push(index)
  }
  if (cache) cache.last = found ? { words, filter, found } : null
  groups.Pinned.sort((a, b) => entries[a].pinned - entries[b].pinned)
  function row(index) {
    const e = entries[index]
    let label = cache?.titles[index]
    if (!label) {
      label = title(e)
      if (cache) cache.titles[index] = label
    }
    return { id: "clipboard:" + e.id, title: label, typeLabel: ago(e.updatedAt, nowMs), glyph: kindOf(e).glyph, pinned: isPinned(e) }
  }
  return Object.keys(groups).filter((name) => groups[name].length).map((name) => ({
    id: "clipboard-" + name.toLowerCase(), title: name, rows: groups[name].map(row)
  }))
}

function formatBytes(n) {
  if (n < 1024) return n + " B"
  if (n < 1048576) return (Math.round(n / 102.4) / 10) + " KB"
  return (Math.round(n / 104857.6) / 10) + " MB"
}

function formatDate(ms) {
  const d = new Date(ms)
  return d.toDateString() + " " + d.toTimeString().slice(0, 5)
}

// The detail pane: what to preview, then Information rows.
function detail(entry) {
  const text = entry.text || "", files = filePaths(text), info = []
  const row = (label, value) => info.push({ label: label, value: String(value) })
  if (entry.source) row("Source", entry.source.name)
  row("Content type", kindOf(entry).title)
  if (entry.type === "image") row("Image size", formatBytes(entry.bytes))
  else if (entry.path) row("Size", formatBytes(entry.bytes))
  else if (!files.length) {
    row("Characters", text.length)
    row("Words", text.trim().split(/\s+/).length)
  }
  row("Times copied", entry.copyCount)
  row("Last copied", formatDate(entry.updatedAt))
  row("First copied", formatDate(entry.createdAt))
  return {
    text: files.length ? files.join("\n") : text.slice(0, SEARCH_LIMIT),
    image: entry.type === "image" ? entry.path : files.length === 1 && isImagePath(files[0]) ? files[0] : "",
    color: colorHex(text), info: info
  }
}

// Use the same address for Open and Save. A name like readme.md is
// ambiguous, and a file-backed copy could end halfway through the URL.
function linkOf(entry, web) {
  const address = web && canShare(entry) && web.parseAddress(entry.text)
  return address?.sure ? address.url : ""
}

// Keys follow the rest of Hatchway: Ctrl+Shift+P pins, Ctrl+D / Ctrl+Shift+D
// delete, as in Calculator History.
function actionsFor(entry, appName, draftId, origin, web, entries) {
  const pinned = isPinned(entry), isFile = entry.categories.includes("file"), link = linkOf(entry, web)
  const list = [
    { id: "paste", title: "Paste to " + (appName || "Active App"), shortcut: "↵", section: "primary", icon: "paste" },
    { id: "copy", title: "Copy to Clipboard", shortcut: "Ctrl ↵", section: "primary", icon: "copy" }
  ]
  if (isFile || link) list.push({ id: "open-link", title: isFile ? "Open File" : "Open in Browser", shortcut: "Ctrl O", section: "primary", icon: "open" })
  if (link) list.push(web.OPEN_PRIVATE)
  if (isFile) list.push({ id: "copy-path", title: entry.path || entry.text.trim().includes("\n") ? "Copy File Paths" : "Copy File Path", shortcut: "Ctrl Shift C", section: "primary", icon: "copy" })
  if (!isFile && !entry.path) list.push({ id: "save-snippet", title: "Save as Snippet", shortcut: "Ctrl S", section: "save", icon: "snippet" })
  if (link) list.push(web.SAVE_QUICKLINK)
  if (draftId && canShare(entry)) list.push({ id: draftId, title: "Add to Logbook", subtitle: origin, section: "save", icon: "edit" })
  list.push(
    { id: "rename", title: "Rename Entry", shortcut: "Ctrl R", section: "edit", icon: "edit" },
    { id: pinned ? "unpin" : "pin", title: pinned ? "Unpin Entry" : "Pin Entry", shortcut: "Ctrl Shift P", section: "pin", icon: pinned ? "unpin" : "pin" }
  )
  if (pinned && entries) {
    const { before, after } = neighbors(entries, entry.id)
    if (before) list.push({ id: "pin-earlier:" + before.id, title: "Move Pin Earlier", shortcut: "Ctrl Alt ↑", section: "pin", icon: "up" })
    if (after) list.push({ id: "pin-later:" + after.id, title: "Move Pin Later", shortcut: "Ctrl Alt ↓", section: "pin", icon: "down" })
  }
  return list.concat([
    { id: "delete-entry", title: "Delete Entry", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true },
    { id: "delete-all-entries", title: "Delete All Entries", shortcut: "Ctrl Shift D", section: "delete", icon: "removeAll", destructive: true }
  ])
}

// File-backed entries have only a preview here. Never send a partial copy.
function canShare(entry) { return entry.type === "text" && !entry.path && !entry.categories.includes("file") }

function rename(entries, id, name) {
  return entries.map((e) => {
    if (e.id !== id) return e
    const next = Object.assign({}, e)
    if (name) next.name = name
    else delete next.name
    return next
  })
}

function setPinned(entries, id, pin) {
  const last = Math.max(-1, ...entries.filter(isPinned).map((e) => e.pinned))
  return entries.map((e) => (e.id === id ? Object.assign({}, e, { pinned: pin ? last + 1 : null }) : e))
}

// A deleted pin still owns its place until Undo expires.
function neighbors(entries, id) {
  const order = entries.filter(isPinned).sort((a, b) => a.pinned - b.pinned)
  const pins = order.filter(e => !e.deletedAt)
  const i = pins.findIndex(e => e.id === id)
  return i < 0 ? {} : { order, before: pins[i - 1], entry: pins[i], after: pins[i + 1] }
}

function movePin(entries, id, action) {
  const { order, before, entry, after } = neighbors(entries, id)
  const other = action.startsWith("pin-earlier:") ? before : after
  if (!other || action.slice(action.indexOf(":") + 1) !== other.id) throw new Error("Pinned entries have changed")
  // Assign distinct positions even if two pins had the same number.
  const positions = Object.create(null)
  order.forEach((e, i) => { positions[e.id] = i })
  positions[entry.id] = order.indexOf(other)
  positions[other.id] = order.indexOf(entry)
  return entries.map(e => !isPinned(e) || e.pinned === positions[e.id] ? e : Object.assign({}, e, { pinned: positions[e.id] }))
}

// Clipboard changes from these apps are not recorded; matched against
// the Wayland app id, case-insensitively.
function isDisabledSource(source, disabled) {
  return !!source && disabled.some((app) => app.toLowerCase() === source.appId.toLowerCase())
}

if (typeof module !== "undefined") {
  module.exports = { MAX_ENTRIES, FILTERS, filePaths, colorHex, categorize, add, setDeleted, nextDeletion, prune, orphanedPaths, sections, detail, actionsFor, canShare, rename, setPinned, movePin, isDisabledSource }
}
