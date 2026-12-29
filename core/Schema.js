// What Hatchway keeps: its own files, the settings, and config.json.

var generalDefaults = {
  windowMode: "expanded",
  popToRootTimeout: 90,
  escapeKeyBehavior: "pop-back-or-close",
  navigationBindings: "emacs",
  uiZoom: 1
}

// Each file and what a new one holds. Raise VERSION with the first change that
// an older build could not read, and convert older files in read().
var VERSION = 1
var documents = {
  settings: { file: "settings.json", empty: { general: generalDefaults, commands: {} } },
  // Frecency.recordVisit entries by command, and past searches (↑), newest first.
  frecency: { file: "frecency.json", empty: { items: {}, searchHistory: [] } },
  // Newest first: {id, query, result, copy, kind, createdAt} (Calculator.pushHistory).
  calculator: { file: "calculator.json", empty: { history: [] } },
  // Frecency by symbol, pinned symbols in order, an Emoji.TONES id.
  emoji: { file: "emoji.json", empty: { items: {}, pinned: [], skinTone: "none" } },
  // Newest first (ClipboardHistory.add).
  clipboard: { file: "clipboard.json", empty: { entries: [] } },
  // Oldest first: {id, title, link, tags?}.
  quicklinks: { file: "quicklinks.json", empty: { quicklinks: [] } },
  // Oldest first: {id, title, text}.
  snippets: { file: "snippets.json", empty: { snippets: [] } }
}

// Check the fields the views and automatic cleanup rely on. A bad row
// leaves the whole file alone, so a later save can't silently discard it.
function object(value) { return value !== null && typeof value === "object" && !Array.isArray(value) }
function strings(list) { return Array.isArray(list) && list.every((v) => typeof v === "string") }
function rows(list, fields) {
  return Array.isArray(list) && list.every((row) => object(row) && fields.every((key) => typeof row[key] === "string"))
}

// Rows in these lists are deleted and restored by id alone.
var idLists = { snippets: "snippets", quicklinks: "quicklinks", calculator: "history", clipboard: "entries" }
function ids(list) { return new Set(list.map((row) => row.id)) }
function newId(list, nowMs, base = 36) {
  const used = ids(list)
  while (used.has(nowMs.toString(base))) nowMs++
  return nowMs.toString(base)
}

function usable(doc, name) {
  if (!Number.isInteger(doc.schemaVersion) || doc.schemaVersion < 0) return false
  switch (name) {
    case "settings":
      return object(doc.commands) && Object.values(doc.commands).every(object) && object(doc.general)
        && Object.keys(generalDefaults).every((key) => validGeneralValue(key, doc.general[key]))
    case "emoji":
    case "frecency":
      return (name === "emoji" ? strings(doc.pinned) : strings(doc.searchHistory))
        && object(doc.items) && Object.values(doc.items).every((visit) =>
          visit != null && (doc.schemaVersion > VERSION || Number.isFinite(visit.anchor))
          && (visit.searchTerms === undefined || rows(visit.searchTerms, ["term"])))
    case "snippets": return rows(doc.snippets, ["id", "title", "text"])
    case "quicklinks": return rows(doc.quicklinks, ["id", "title", "link"])
      && doc.quicklinks.every((q) => q.tags === undefined || strings(q.tags))
    case "calculator": return rows(doc.history, ["id", "query", "result", "copy"]) && doc.history.every((h) => Number.isFinite(h.createdAt))
    case "clipboard":
      // Older file-backed images have no text field.
      return rows(doc.entries, ["id", "hash", "type"]) && doc.entries.every((e) =>
        (typeof e.text === "string" || (e.type === "image" && e.path && e.text == null))
        && (e.name === undefined || typeof e.name === "string")
        && Number.isFinite(e.updatedAt) && (e.deletedAt == null || Number.isFinite(e.deletedAt)) && (e.pinned == null || Number.isFinite(e.pinned))
        && (e.restoredAt == null || Number.isFinite(e.restoredAt)) && strings(e.categories) && e.categories.length && (!e.path || typeof e.path === "string"))
  }
}

// The document in a file's text: {doc, problem}. With a problem the file must
// not be written.
function read(text, name) {
  const empty = copy(documents[name].empty)
  let doc = {}
  if (text.trim()) {
    try { doc = JSON.parse(text) } catch (e) { return { doc: null, problem: "is not JSON (" + e.message + ")" } }
    if (!object(doc)) return { doc: null, problem: "is not a JSON object" }
  }
  if (name === "settings" && object(doc.general)) doc.general = Object.assign({}, empty.general, doc.general)
  doc = Object.assign({ schemaVersion: VERSION }, empty, doc)
  const newer = doc.schemaVersion > VERSION ? "comes from a newer Hatchway" : ""
  if (!usable(doc, name)) return { doc: null, problem: newer || "has an unexpected format" }
  const field = idLists[name]
  if (field && ids(doc[field]).size !== doc[field].length)
    return { doc: null, problem: newer || "has duplicate IDs" }
  return { doc, problem: newer }
}

// ↑ on an empty root brings back this many searches.
var SEARCH_HISTORY_LIMIT = 20
function pushSearchHistory(history, query) { return [query, ...history.filter((q) => q !== query)].slice(0, SEARCH_HISTORY_LIMIT) }

var configDefaults = {
  keepVisibleOnFocusLoss: false,
  // Daily central bank rates from frankfurter.dev for currency conversion.
  // The only network request Hatchway makes.
  currencyRates: true,
  // What "100 usd" is converted to: a code, or "auto" for the local currency.
  currency: "auto",
  // For "2 rem to px" and "40 hours in work days".
  remToPxRate: 16,
  workHoursPerDay: 8,
  // "auto" follows the Qt locale; "12h" or "24h" forces a clock.
  clockFormat: "auto",
  // Web searches (Web.ENGINES), the default first: each is a command, and all
  // of them take whatever was typed.
  webSearches: ["google", "duckduckgo"],
  // Send drafts only to a Logbook the user chose.
  logbookUrl: "",
  // File search: the folders to look in, patterns to leave out, and whether hidden files count.
  // .gitignore, .ignore and .fdignore files are followed.
  fileSearchScopes: ["~"],
  fileSearchIgnorePatterns: ["node_modules", ".git"],
  fileSearchIncludeHiddenFiles: false,
  // The All / Applications / Commands filter button (Ctrl+P) beside the root
  // search; false hides it and leaves every result in one list.
  rootFilter: true,
  // clipboardHistory false stops recording; the history stays.
  clipboardHistory: true,
  clipboardHistoryDuration: "P1W",
  // Wayland app ids whose copies are never recorded.
  clipboardDisabledApplications: ["org.keepassxc.KeePassXC", "Bitwarden", "1Password", "seahorse", "org.gnome.seahorse.Application"]
}

// Values a config key or general setting may take, beyond its type.
var configChoices = {
  clockFormat: ["auto", "12h", "24h"],
  clipboardHistoryDuration: ["P1D", "P1W", "P1M", "P3M", "P6M", "P1Y", "unlimited"]
}

var generalChoices = {
  windowMode: ["expanded", "compact"],
  escapeKeyBehavior: ["pop-back-or-close", "close-and-pop-to-root"],
  navigationBindings: ["emacs", "vim-motions"]
}

function validGeneralValue(key, value) {
  if (!generalDefaults.hasOwnProperty(key) || typeof value !== typeof generalDefaults[key]) return false
  if (key === "uiZoom") return value >= 0.8 && value <= 1.5
  // The timer takes a signed 32-bit count of milliseconds.
  if (key === "popToRootTimeout") return value >= 0 && value * 1000 <= 2147483647
  return generalChoices[key].includes(value)
}

// Logbook's share handler needs a secure browser context. An address
// names one server, with no sign-in details, path or query.
function validLogbookUrl(value) {
  if (value === "") return true
  const match = /^(https?):\/\/([a-z0-9.-]+|\[::1\])(?::(\d{1,5}))?\/?$/i.exec(value)
  if (!match || (match[3] && !(Number(match[3]) > 0 && Number(match[3]) <= 65535))) return false
  const host = match[2].toLowerCase()
  if (["localhost", "127.0.0.1", "[::1]"].includes(host)) return true
  return match[1].toLowerCase() === "https" &&
    host.split(".").every((label) => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label))
}

function validConfigValue(key, value) {
  if (!configDefaults.hasOwnProperty(key) || typeof value !== typeof configDefaults[key]) return false
  if (key === "logbookUrl") return validLogbookUrl(value)
  if (Array.isArray(configDefaults[key])) return strings(value)
  if (configChoices[key]) return configChoices[key].includes(value)
  if (key === "currency") return /^(auto|[A-Z]{3})$/.test(value)
  return typeof value !== "number" || (isFinite(value) && value > 0)
}

function withConfigDefaults(values) {
  const out = Object.assign({}, configDefaults)
  for (const key in values) if (validConfigValue(key, values[key])) out[key] = values[key]
  return out
}

// A document to change without touching the one in use. JSON would take 80 ms for
// a clipboard history of 10 MB, since it copies the texts too.
function copy(value) {
  if (!value || typeof value !== "object") return value
  if (Array.isArray(value)) return value.map(copy)
  const out = {}
  for (const key in value) out[key] = copy(value[key])
  return out
}

if (typeof module !== "undefined") {
  module.exports = { generalDefaults, generalChoices, validGeneralValue, configDefaults, configChoices, validConfigValue, withConfigDefaults, read, newId }
}
