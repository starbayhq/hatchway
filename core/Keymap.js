// Every keyboard shortcut of the launcher, by the name the interface shows:
// "Ctrl Shift C", "Alt K", "↵". An action's own `shortcut` uses the same names
// and needs no entry here: Session matches the pressed chord against it.

// Qt::Key values, so this file needs no Qt.
var KEYS = {
  0x01000000: "Esc", 0x01000001: "Tab", 0x01000002: "Backtab", 0x01000003: "Backspace", 0x01000004: "↵", 0x01000005: "↵",
  0x01000006: "Insert", 0x01000007: "Delete", 0x01000010: "Home", 0x01000011: "End", 0x01000012: "←", 0x01000013: "↑",
  0x01000014: "→", 0x01000015: "↓", 0x01000016: "PageUp", 0x01000017: "PageDown", 0x01000021: "Control", 0x20: "Space"
}
var SHIFT = 0x02000000, CTRL = 0x04000000, ALT = 0x08000000, SUPER = 0x10000000

function key(event) {
  if (KEYS[event.key]) return KEYS[event.key]
  return event.key > 0x20 && event.key < 0x7f ? String.fromCharCode(event.key) : ""
}

function has(event, modifier) { return (event.modifiers & modifier) !== 0 }

// "" for a key without a name, such as a letter with an accent.
function chord(event) {
  var name = key(event)
  if (!name) return ""
  return (has(event, CTRL) ? "Ctrl " : "") + (has(event, ALT) ? "Alt " : "") + (has(event, SHIFT) ? "Shift " : "")
    + (has(event, SUPER) ? "Super " : "") + name
}

// Work whatever is open, short of an alert.
var GLOBAL = {
  "Ctrl +": "zoom-in", "Ctrl Shift +": "zoom-in", "Ctrl =": "zoom-in", "Ctrl Shift =": "zoom-in",
  "Ctrl -": "zoom-out", "Ctrl 0": "zoom-reset", "Ctrl [": "back", "Ctrl ,": "settings"
}

// Ctrl+Shift+V is the terminal habit. The "hatchway" submap lets Super+V
// through instead of Omarchy's universal paste, which sends Shift+Insert.
var PASTE = ["Ctrl V", "Ctrl Shift V", "Super V", "Shift Insert"]

// Keys of the result list.
var LIST = {
  "Ctrl Shift K": "about", "Ctrl P": "filter", "Ctrl T": "toast", "Tab": "arguments",
  "Ctrl ↑": "previous-section", "Ctrl ↓": "next-section", "PageUp": "page-up", "PageDown": "page-down"
}
for (var digit = 1; digit <= 9; digit++) LIST["Ctrl " + digit] = "open-" + digit

// vim-motions moves with Ctrl+J/K, so its action panel is on Alt+K.
function actionPanelKey(vim) { return vim ? "Alt K" : "Ctrl K" }

// What a chord means in the list, or "".
function listCommand(name, vim) { return name === actionPanelKey(vim) ? "actions" : LIST[name] || "" }

// -1 up, 1 down or 0. Ctrl+P only moves up inside popups: in the list it opens
// the filter. Super+J/K work in every mode.
function direction(name, vim, inPopup) {
  switch (name) {
    case "↓": case "Shift ↓": case "Super J": return 1
    case "↑": case "Shift ↑": case "Super K": return -1
    case "Ctrl J": return vim ? 1 : 0
    case "Ctrl K": return vim ? -1 : 0
    case "Ctrl N": return vim ? 0 : 1
    case "Ctrl P": return !vim && inPopup ? -1 : 0
  }
  return 0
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

if (typeof module !== "undefined") {
  module.exports = {
    SHIFT: SHIFT, CTRL: CTRL, ALT: ALT, SUPER: SUPER, GLOBAL: GLOBAL, PASTE: PASTE, LIST: LIST, EDITING: EDITING,
    key: key, has: has, chord: chord, actionPanelKey: actionPanelKey, listCommand: listCommand, direction: direction, isShortcut: isShortcut
  }
}
