// Every keyboard shortcut of the launcher, by the name the interface shows:
// "Ctrl Shift C", "Alt K", "↵". An action's own `shortcut` uses the same names
// and needs no entry here: Session matches the pressed chord against it.

// Qt::Key values, so this file needs no Qt.
var KEYS = {
  0x01000000: "Esc", 0x01000001: "Tab", 0x01000002: "Backtab", 0x01000003: "Backspace", 0x01000004: "↵", 0x01000005: "↵",
  0x01000006: "Insert", 0x01000007: "Delete", 0x01000010: "Home", 0x01000011: "End", 0x01000012: "←", 0x01000013: "↑",
  0x01000014: "→", 0x01000015: "↓", 0x01000016: "PageUp", 0x01000017: "PageDown", 0x01000021: "Control", 0x01000030: "F1", 0x20: "Space"
}
var SHIFT = 0x02000000, CTRL = 0x04000000, ALT = 0x08000000, SUPER = 0x10000000

function key(event) {
  if (KEYS[event.key]) return KEYS[event.key]
  return event.key > 0x20 && event.key < 0x7f ? String.fromCharCode(event.key) : ""
}

function has(event, modifier) { return (event.modifiers & modifier) !== 0 }

// "" for a key without a name, such as a letter with an accent.
function chord(event, name = key(event)) {
  if (!name) return ""
  return (has(event, CTRL) ? "Ctrl " : "") + (has(event, ALT) ? "Alt " : "") + (has(event, SHIFT) ? "Shift " : "")
    + (has(event, SUPER) ? "Super " : "") + name
}

// Work whatever is open, short of an alert.
var GLOBAL = {
  "Ctrl +": "zoom-in", "Ctrl Shift +": "zoom-in", "Ctrl =": "zoom-in", "Ctrl Shift =": "zoom-in",
  "Ctrl -": "zoom-out", "Ctrl 0": "zoom-reset", "Ctrl [": "back", "Ctrl ,": "settings", "F1": "shortcuts"
}

// Ctrl+Shift+V is the terminal habit. The "hatchway" submap lets Super+V
// through instead of Omarchy's universal paste, which sends Shift+Insert.
var PASTE = ["Ctrl V", "Ctrl Shift V", "Super V", "Shift Insert"]

var SCROLL = { PageUp: -8, PageDown: 8, Home: -Infinity, End: Infinity }
var PREVIEW = {}
for (var scrollKey in SCROLL) PREVIEW["Alt " + scrollKey] = SCROLL[scrollKey]
var SECTION = { "previous-section": -1, "next-section": 1 }

// Keys of the result list.
var LIST = {
  "Ctrl Shift K": "about", "Ctrl P": "filter", "Ctrl T": "toast", "Tab": "arguments",
  "Shift Tab": "last-argument", "Shift Backtab": "last-argument", "Backtab": "last-argument",
  "Ctrl ↑": "previous-section", "Ctrl ↓": "next-section", "PageUp": "page-up", "PageDown": "page-down"
}
for (var digit = 1; digit <= 9; digit++) LIST["Ctrl " + digit] = "open-" + digit
var POPUPS = ["actions", "filter", "toast", "about"]

// vim-motions moves with Ctrl+J/K, so its action panel is on Alt+K.
function actionPanelKey(vim) { return vim ? "Alt K" : "Ctrl K" }

// What a chord means in the list, or "".
function listCommand(name, vim) { return name === actionPanelKey(vim) ? "actions" : LIST[name] || "" }

function shortcutAction(actions, chord) {
  return actions.find((a, i) => (i ? a.shortcut : a.also) === chord)
}

var ENTER_KEYS = ["↵", "Ctrl ↵", "Ctrl Shift ↵"]
function enterAction(actions, index, chord) {
  return shortcutAction(actions, chord || ENTER_KEYS[index]) || actions[index]
}

// Enter shortcuts can override position. Show each action just once.
function guideActions(actions, vim, add) {
  const shown = new Set()
  ENTER_KEYS.forEach((keys, i) => {
    const action = enterAction(actions, i)
    if (!action || shown.has(action.id)) return
    shown.add(action.id)
    add(keys.replace(/ /g, "+").replace("↵", "Enter"), action.title)
  })
  add(actionPanelKey(vim).replace(" ", "+"), "Search actions and shortcuts")
  add("Ctrl+Shift+K", "About this result")
}

// F1 describes the layer that has the keyboard, even over script output.
function guide(view, actions) {
  const rows = [], panel = view.panel
  function add(label, value) { rows.push({ label, value }) }
  if (panel === "about") {
    add("↑ / ↓", "Scroll the details")
    add("PgUp / PgDn", "Move by a page")
    add("Home / End", "Jump to the top or bottom")
    add("Ctrl+Shift+K", "Close About")
    add("F1", "Return to About")
    return rows
  }
  if (panel) {
    add("Enter", panel === "filter" ? "Apply the selected filter" : "Run the highlighted action")
    if (panel === "actions") add("Type", "Find an action by name or keys, like Ctrl+Shift+C")
    add("Esc", "Close the panel")
  } else if (view.prompt) {
    add("Enter", view.submitTitle)
    add("Esc", "Cancel this edit")
  } else {
    if (view.emptyAction) add("Enter", view.emptyAction)
    if (actions.length) guideActions(actions, view.vim, add)
    if (view.arguments) add("Tab / Shift+Tab", "Next or previous field")
    if (view.completion) add("Tab", "Search inside this folder")
    if (view.enclosingFolder) add("Shift+Tab", "Go up one folder")
    if (view.preview) {
      add("Alt+PgUp / PgDn", "Scroll the preview")
      add("Alt+Home / End", "Start or end of the preview")
    }
    if (view.grid) add("← / →", "Move between symbols")
    if (view.filters) add("Ctrl+P", "Filter results")
    if (view.numbers) add("Ctrl+1–9", "Hold Ctrl to see row numbers")
    if (view.history) add("↑", "Recall a recent search")
    add("Esc", view.inField ? "Return to the result list" : "Clear the search, go back or close")
  }
  const output = !panel && view.run, dropdown = !panel && view.dropdown
  if (dropdown) add("Arrow keys", "Change the option")
  if (panel || (!view.prompt && !view.inField)) {
    add("↑ / ↓", output ? "Scroll through output" : "Move the selection")
    if (!output && view.vim) add("Ctrl+K / Ctrl+J", "Move up or down")
    else if (panel && panel !== "filter") add("Ctrl+P / Ctrl+N", "Move up or down")
    else if (!output) add("Ctrl+N", "Move down")
    add("PgUp / PgDn", "Move by a page")
    if (!panel || panel === "actions") add("Ctrl+↑ / Ctrl+↓", output ? "Start or end of output" : "Previous or next section")
  }
  if (!output && !dropdown) {
    add("Ctrl+U", "Clear the field")
    add("Ctrl+W", "Delete the previous word")
    add("Ctrl+Z", "Undo a text edit")
  }
  if (!panel && view.toast) add("Ctrl+T", "Show message actions")
  add("Ctrl+,", "Open Settings")
  add("F1", "Close this guide")
  return rows
}

// Keep a phrase match on Enter. Only try separate words if the phrase
// missed, so "copy name" can still find "Copy File Name".
function byTitle(actions, phrase) {
  const words = phrase.split(" "), exact = [], partial = []
  for (const action of actions) {
    const title = action.title.toLowerCase()
    if (title.includes(phrase)) exact.push(action)
    else if (words.length > 1 && words.every(word => title.includes(word))) partial.push(action)
  }
  return exact.length ? exact : partial
}

// A modifier alone browses its shortcuts. Once a key is specified,
// Ctrl+D must never also find Ctrl+Shift+D.
function shortcutQuery(phrase) {
  const keys = phrase.replace(/\s*\+\s*/g, " ").trim().replace(/\b(enter|return)\b/g, "↵")
    .replace(/\bup\b/g, "↑").replace(/\bdown\b/g, "↓").split(" ")
  function modifier(key) { return /^(ctrl|alt|shift|super)$/.test(key) }
  if ((!modifier(keys[0]) && keys[0] !== "↵") || new Set(keys).size !== keys.length) return null
  const browsing = keys.every(modifier)
  function fits(shortcut) {
    if (!shortcut) return false
    const parts = shortcut.toLowerCase().split(" ")
    return (browsing || keys.length === parts.length) && keys.every(key => parts.includes(key))
  }
  return { fits, enter: keys.includes("↵") ? ENTER_KEYS.findIndex(fits) : -1 }
}

function filterActions(bindings, text, chosen) {
  // A chosen action appears once. Its old slot still counts for Ctrl+Enter.
  const actions = chosen ? bindings.filter((a, i) => !i || a.id !== chosen) : bindings
  const phrase = text.trim().toLowerCase().replace(/\s+/g, " ")
  if (!phrase) return actions
  const titles = byTitle(actions, phrase)
  if (titles.length) return titles
  const query = shortcutQuery(phrase)
  if (!query) return []
  if (query.enter < 0 || bindings[0]?.shortcut !== "↵")
    return actions.filter(a => query.fits(a.shortcut) || query.fits(a.also))
  const action = enterAction(bindings, query.enter)
  if (!action) return []
  return [chosen && action.id === chosen ? actions[0] : action]
}

// Ctrl+P opens the filter outside popups. Super+J/K work in both modes.
var ARROWS = { "↓": 1, "Shift ↓": 1, "Super J": 1, "↑": -1, "Shift ↑": -1, "Super K": -1 }
var VIM = { "Ctrl J": 1, "Ctrl K": -1 }, EMACS = { "Ctrl N": 1, "Ctrl P": -1 }
function direction(name, vim, inPopup) {
  if (name === "Ctrl P" && !inPopup) return 0
  return ARROWS[name] || (vim ? VIM : EMACS)[name] || 0
}

// Chords that edit the text and so never run an action.
var EDITING = ["Ctrl A", "Ctrl C", "Ctrl X", "Ctrl Z", "Ctrl Shift Z", "Ctrl Y", "Ctrl U", "Ctrl W", "Ctrl ←", "Ctrl →",
  "Ctrl Shift ←", "Ctrl Shift →", "Ctrl Home", "Ctrl End", "Ctrl Shift Home", "Ctrl Shift End",
  "Ctrl Backspace", "Ctrl Shift Backspace", "Ctrl Delete", "Ctrl Shift Delete",
  "Alt ←", "Alt →", "Alt Shift ←", "Alt Shift →", "Alt Backspace", "Alt Delete"]

// A chord that could be an action's shortcut. AltGr types characters on many
// layouts and arrives with text, which is never a shortcut.
function isShortcut(event, name, vim) {
  if (!name || !(has(event, CTRL) || has(event, ALT)) || has(event, SUPER)) return false
  if (String(event.text || "").charCodeAt(0) > 126) return false
  return EDITING.indexOf(name) < 0 && (vim ? ["Ctrl H", "Ctrl L"] : ["Ctrl B", "Ctrl F"]).indexOf(name) < 0
}

if (typeof module !== "undefined") module.exports = {
  SHIFT, CTRL, ALT, SUPER, GLOBAL, PASTE, SCROLL, PREVIEW, SECTION, LIST, POPUPS, EDITING,
  key, has, chord, actionPanelKey, listCommand, filterActions, shortcutAction, enterAction, guide, direction, isShortcut
}
