// The Settings view: what can be changed, in the order it is shown, and the
// words for each value. Schema.js holds the defaults and what is allowed.

// ↵ on a "toggle" flips it; a "choice" has one value of a few, `titles` by value
// or plain `values`; "picks" several of a few, in order; a "list" any number of
// typed entries; "number" is typed. `general` ones are in settings.json, the
// rest in config.json. Glyphs: nf-fa.
var SETTINGS = [
  { key: "windowMode", glyph: "\uf2d0", general: true, section: "Window", type: "choice", title: "Window Size", about: "Compact is only the search field until you type",
    titles: { expanded: "Full", compact: "Compact" }, keywords: ["mode"] },
  { key: "uiZoom", glyph: "\uf00e", general: true, section: "Window", type: "choice", title: "Zoom", about: "Also Ctrl + and Ctrl −",
    values: [0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.4, 1.5], unit: "percent", keywords: ["text size", "scale", "font"] },
  { key: "escapeKeyBehavior", glyph: "\uf08b", general: true, section: "Window", type: "choice", title: "Esc Key", about: "What Esc does first",
    titles: { "pop-back-or-close": "Goes Back", "close-and-pop-to-root": "Closes the Window" }, keywords: ["escape"] },
  { key: "popToRootTimeout", glyph: "\uf1da", general: true, section: "Window", type: "choice", title: "Forget Where I Was", about: "How long a closed launcher keeps your text and view",
    values: [0, 10, 30, 90, 300, 900], unit: "seconds", keywords: ["pop to root", "timeout", "reset"] },
  { key: "keepVisibleOnFocusLoss", glyph: "\uf08d", section: "Window", type: "toggle", title: "Stay Open", about: "When you click outside the window", keywords: ["focus"] },
  { key: "navigationBindings", glyph: "\uf11c", general: true, section: "Window", type: "choice", title: "List Keys", about: "Besides the arrow keys",
    titles: { emacs: "Ctrl N", "vim-motions": "Ctrl J and Ctrl K" }, keywords: ["vim", "emacs", "navigation", "bindings", "shortcuts"] },

  { key: "rootFilter", glyph: "\uf0c9", section: "Search", type: "toggle", title: "Filter Button", about: "All, Applications or Commands", keywords: ["dropdown"] },
  { key: "webSearches", glyph: "\uf0ac", section: "Search", type: "picks", title: "Search Engines", about: "The first one is on top", keywords: ["web", "google", "browser", "fallback"] },
  { key: "logbookUrl", glyph: "\uf02d", section: "Search", type: "address", title: "Logbook Address", about: "Add to Logbook from search or Clipboard History",
    hint: "Sign in to Logbook in your default browser, then paste its address here. Clear it to turn off.", keywords: ["notes", "draft", "starbay", "logbook setup", "logbook server"] },

  { key: "clipboardHistory", glyph: "\uf0ea", section: "Clipboard History", type: "toggle", title: "Record Copies", about: "What you copied before stays when this is off", keywords: ["clipboard", "privacy", "clipboard recording"] },
  { key: "clipboardHistoryDuration", glyph: "\uf017", section: "Clipboard History", type: "choice", title: "Keep Copies For", about: "Pinned ones stay",
    titles: { P1D: "1 Day", P1W: "1 Week", P1M: "1 Month", P3M: "3 Months", P6M: "6 Months", P1Y: "1 Year", unlimited: "No Limit" }, keywords: ["clipboard", "duration", "clipboard retention", "clipboard duration", "expiry"] },
  { key: "clipboardDisabledApplications", glyph: "\uf023", section: "Clipboard History", type: "list", title: "Private Apps", about: "Copies from these are never recorded", noun: "App",
    hint: "The app's window class, such as org.keepassxc.KeePassXC.", keywords: ["clipboard", "password", "ignore", "disabled applications", "excluded apps", "clipboard exclusions"] },

  { key: "fileSearchScopes", glyph: "\uf07b", section: "File Search", type: "list", title: "Folders to Search", about: "With everything inside them", noun: "Folder",
    hint: "It starts with ~ or /, such as ~/Projects.", keywords: ["files", "scopes", "directories"] },
  { key: "fileSearchIgnorePatterns", glyph: "\uf070", section: "File Search", type: "list", title: "Files to Leave Out", about: "Besides those in .gitignore", noun: "Pattern",
    hint: "The name of a file or folder. * stands for anything, as in *.log.", keywords: ["files", "ignore", "patterns", "exclude"] },
  { key: "fileSearchIncludeHiddenFiles", glyph: "\uf06e", section: "File Search", type: "toggle", title: "Hidden Files", about: "Names that start with a dot", keywords: ["dotfiles"] },

  { key: "currencyRates", glyph: "\uf0d6", section: "Calculator", type: "toggle", title: "Exchange Rates", about: "Downloaded from frankfurter.dev", keywords: ["currency", "network", "calculator"] },
  { key: "currency", glyph: "\uf155", section: "Calculator", type: "choice", title: "Your Currency", about: "What “100 usd” is converted to",
    titles: { auto: "Local Currency" }, keywords: ["money", "home", "conversion", "calculator"] },     // and those of addCurrencies
  { key: "clockFormat", glyph: "\uf017", section: "Calculator", type: "choice", title: "Clock", about: "For times in answers",
    titles: { auto: "As the System", "12h": "12 Hours", "24h": "24 Hours" }, keywords: ["time", "calculator"] },
  { key: "workHoursPerDay", glyph: "\uf0b1", section: "Calculator", type: "number", title: "Work Day", about: "For “40 hours in work days”", unit: "hours", min: 1, max: 24, keywords: ["hours", "calculator"] },
  { key: "remToPxRate", glyph: "\uf031", section: "Calculator", type: "number", title: "Rem Size", about: "For “2 rem to px”", unit: "pixels", min: 1, max: 1000, keywords: ["css", "px", "calculator"] }
]
// Only exact names and phrases in root search. A single keyword like
// "network" is useful inside Settings but shouldn't suggest Exchange Rates.
var shortcuts = Object.create(null)
SETTINGS.forEach((s) => {
  if (s.titles) s.values = Object.keys(s.titles)
  shortcuts[s.title.toLowerCase()] = s.key
  s.keywords.forEach((k) => { if (k.includes(" ")) shortcuts[k] = s.key })
  shortcuts[s.section.toLowerCase() + " settings"] = s.section
})
Object.assign(shortcuts, {
  "clipboard settings": "Clipboard History", "file settings": "File Search", "files settings": "File Search",
  "logbook settings": "logbookUrl", "web settings": "webSearches"
})

function shortcut(query) {
  const q = query.toLowerCase().replace(/\s+/g, " ").replace(/^settings (.+)$/, "$1 settings")
  return shortcuts[q] || (q.endsWith(" settings") && shortcuts[q.slice(0, -9)])
}

// {code: name}, as the calculator knows them, and auto's title.
function addCurrencies(names) {
  const setting = find("currency")
  Object.assign(setting.titles, names)
  setting.values = Object.keys(setting.titles)
}

function find(key) {
  const setting = SETTINGS.find((s) => s.key === key)
  if (!setting) throw new Error("Unknown setting " + key)
  return setting
}

function counted(n, noun) { return n + " " + noun + (n === 1 ? "" : "s") }

function inUnit(value, unit) {
  if (unit === "percent") return Math.round(value * 100) + "%"
  if (unit === "hours") return counted(value, "Hour")
  if (unit === "pixels") return value + " px"
  if (!(value > 0)) return "Right Away"
  return "After " + (value >= 120 && value % 60 === 0 ? counted(value / 60, "Minute") : counted(value, "Second"))
}

// nameOf(setting, value): what a value of a list is called.
function valueTitle(setting, value, nameOf) {
  if (setting.type === "toggle" || setting.type === "address") return value ? "On" : "Off"
  if (setting.unit) return inUnit(value, setting.unit)
  if (setting.titles) return setting.titles[value] || String(value)
  if (!value.length) return "None"
  return value.length === 1 ? nameOf(setting, value[0]) : counted(value.length, setting.noun || "Engine")
}

// ----------------------------------------------------------------- rows

// Every setting with its value: [{id, title, rows: [candidate]}].
function sections(values, nameOf) {
  return [...new Set(SETTINGS.map((s) => s.section))].map((name) => ({
    id: "settings-" + name, title: name,
    rows: SETTINGS.filter((s) => s.section === name).map((s) => ({
      id: "setting:" + s.key, title: s.title, subtitle: s.about, glyph: s.glyph, typeLabel: valueTitle(s, values[s.key], nameOf),
      keywords: s.keywords.concat([s.section, s.key])
    }))
  }))
}

// What a setting can be: its choices, or a list's entries and what could be
// added to it. `offers`: values for a list, some of them in it already.
function optionSections(setting, value, nameOf, offers) {
  function row(v, title, extra) { return Object.assign({ id: "setting-option:" + setting.key + ":" + v, title: title }, extra) }
  if (setting.type === "choice") {
    const values = setting.values.includes(value) ? setting.values : setting.values.concat([value])
    return [{ id: "options", title: "", rows: values.map((v) => row(v, valueTitle(setting, v), v === value ? { checked: true, typeLabel: "Current" } : {})) }]
  }
  const picks = setting.type === "picks", rest = offers.filter((v) => !value.includes(v))
  const chosen = value.map((v, i) => {
    const title = nameOf(setting, v)
    return row(v, title, picks ? { checked: true, typeLabel: i === 0 ? "Default" : "On" } : { subtitle: title === v ? "" : v })
  })
  if (!picks) chosen.push({ id: "setting-add:" + setting.key, title: "Add " + setting.noun + "…", keywords: ["add", "new"] })
  return [
    { id: "options", title: "", rows: chosen },
    { id: "offers", title: picks ? "Off" : "Open Now", rows: rest.map((v) => row(v, nameOf(setting, v))) }
  ].filter((s) => s.rows.length)
}

// --------------------------------------------------------------- actions

function actionsFor(setting, value, standard, extra) {
  const open = setting.type !== "toggle" ? { title: "Change " + setting.title, icon: "edit" }
    : value ? { title: "Turn Off", icon: "disable" } : { title: "Turn On", icon: "enable" }
  const list = [Object.assign({ id: "open", shortcut: "↵", section: "primary" }, open)]
  if (extra) list.push(...extra)
  if (JSON.stringify(value) !== JSON.stringify(standard)) list.push({ id: "reset", title: "Reset to " + (Array.isArray(standard) ? "Default" : "“" + valueTitle(setting, standard) + "”"), shortcut: "Ctrl Shift R", section: "primary", icon: "reset" })
  if (!setting.general) list.push({ id: "open-config", title: "Open Config File", shortcut: "Ctrl O", section: "file", icon: "open" })
  return list
}

function optionActions(setting, value, option) {
  if (setting.type === "choice") return [{ id: "open", title: "Choose", shortcut: "↵", section: "primary", icon: "check" }]
  const at = value.indexOf(option)
  if (at < 0) return [{ id: "open", title: setting.type === "picks" ? "Turn On" : "Add to List", shortcut: "↵", section: "primary", icon: "enable" }]
  if (setting.type === "list") return [
    { id: "open", title: "Edit " + setting.noun, shortcut: "↵", section: "primary", icon: "edit" },
    { id: "remove", title: "Remove from List", shortcut: "Ctrl D", section: "delete", icon: "remove", destructive: true }
  ]
  return [{ id: "open", title: "Turn Off", shortcut: "↵", section: "primary", icon: "disable" }]
    .concat(at > 0 ? [{ id: "first", title: "Make Default", shortcut: "Ctrl ↵", section: "primary", icon: "up" }] : [])
}

// ---------------------------------------------------------------- values

function without(list, value) { return list.filter((v) => v !== value) }

// `old` is the value or list entry shown when the editor opened.
function typed(setting, value, text, old) {
  if (old !== undefined && (setting.type === "list" ? !value.includes(old) : value !== old))
    throw new Error("This setting changed. Copy your edit and reopen it.")
  let t = text.trim()
  if (setting.type === "address") return t.replace(/^(https?:\/\/[^/?#]+)\/(?:log(?:\/|\?small)?)?$/i, "$1")
  if (setting.type === "number") {
    const n = Number(t.replace(",", "."))
    if (!t || !(n >= setting.min && n <= setting.max)) throw new Error("Type a number from " + setting.min + " to " + setting.max)
    return n
  }
  // Emptying an entry removes it.
  if (!t) return old === undefined ? value : without(value, old)
  if (setting.key === "fileSearchScopes") {
    if (!/^(~(\/|$)|\/)/.test(t)) throw new Error("A folder starts with ~ or /")
    t = t.replace(/(.)\/+$/, "$1")
  }
  if (t !== old && value.includes(t)) throw new Error("“" + t + "” is already in the list")
  return old === undefined ? value.concat([t]) : value.map((v) => (v === old ? t : v))
}

// Whether keeping copies for `next` drops some that `value` kept.
function dropsCopies(value, next) {
  const order = find("clipboardHistoryDuration").values
  return order.indexOf(next) < order.indexOf(value)
}

if (typeof module !== "undefined") {
  module.exports = { SETTINGS, addCurrencies, find, shortcut, optionSections, typed, dropsCopies }
}
