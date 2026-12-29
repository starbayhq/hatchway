
function stripJsonc(raw) {
  return String(raw || "")
    .replace(/^\s*\/\/[^\n]*(\n|$)/gm, "")
    .replace(/,(\s*[}\]])/g, "$1")
}

function parentOf(id) {
  var dot = id.lastIndexOf(".")
  return dot < 0 ? "root" : id.slice(0, dot)
}

function terms(value) {
  return Array.isArray(value) ? value.filter(function(a) { return typeof a === "string" && a })
    : (typeof value === "string" && value ? [value] : [])
}

function normalizeItem(id, raw) {
  return {
    id: id,
    parent: typeof raw.parent === "string" ? raw.parent : parentOf(id),
    kind: raw.action ? "action" : (raw.target ? "link" : "menu"),
    icon: String(raw.icon || ""),
    iconFont: String(raw.iconFont || ""),
    label: String(raw.label || id),
    title: String(raw.title || ""),
    description: String(raw.description || ""),
    action: String(raw.action || ""),
    target: String(raw.target || ""),
    provider: String(raw.provider || ""),
    aliases: terms(raw.aliases),
    searchTerms: terms(raw.searchTerms),
    when: String(raw.when || ""),
    checked: String(raw.checked || ""),
    disabled: String(raw.disabled || "")
  }
}

function parse(raw) {
  var stripped = stripJsonc(raw)
  if (!stripped.trim()) return { items: [], error: "" }
  var parsed
  try {
    parsed = JSON.parse(stripped)
  } catch (e) {
    return { items: [], error: String(e && e.message || e) }
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return { items: [], error: "menu is not an object" }
  var source = parsed.items && typeof parsed.items === "object" && !Array.isArray(parsed.items) ? parsed.items : parsed
  var items = []
  for (var id in source) {
    var entry = source[id]
    if (!entry || typeof entry !== "object" || Array.isArray(entry) || id === "root") continue
    items.push(normalizeItem(id, entry))
  }
  return { items: items, error: "" }
}

// What Omarchy has and its menu leaves out. Panels of the bar: [id, label, icon, plugin, words].
var PANELS = [
  ["setup.audio", "Audio", "\uf028", "omarchy.audio", ["sound", "volume", "speakers", "headphones", "microphone", "mute"]],   // nf-fa-volume_up
  ["setup.bluetooth", "Bluetooth", "\uf294", "omarchy.bluetooth", ["pair", "headphones", "devices"]],                          // nf-fa-bluetooth_b
  ["setup.wifi", "Wi-Fi", "\uf1eb", "omarchy.network", ["wifi", "network", "internet"]],                                       // nf-fa-wifi
  ["setup.display", "Display", "\uf108", "omarchy.monitor", ["monitor", "screen", "brightness", "resolution", "scale"]],        // nf-fa-desktop
  ["setup.power", "Power", "\uf240", "omarchy.power", ["battery", "energy", "performance", "power profile"]],                  // nf-fa-battery_full
  ["trigger.calendar", "Calendar", "\uf073", "omarchy.clock", ["date", "month"]],                                              // nf-fa-calendar
  ["trigger.world-clock", "World Clock", "\uf0ac", "omarchy.elsewhen", ["time zones"]],                                        // nf-fa-globe
  ["trigger.weather", "Weather", "\uf0c2", "omarchy.weather", ["forecast", "temperature", "rain"]]                             // nf-fa-cloud
].map(function(p) {
  return normalizeItem(p[0], { label: p[1], icon: p[2], aliases: p[4], when: "omarchy-bar get " + p[3] + " id", action: "omarchy-shell shell summon " + p[3] })
}).concat(normalizeItem("trigger.activity", {   // Omarchy hides btop from the apps and has a hotkey for it
  label: "Activity", icon: "\uf201", aliases: ["activity monitor", "system monitor", "task manager", "processes", "cpu", "memory", "btop"],   // nf-fa-line_chart
  when: "omarchy-cmd-present btop", action: "omarchy-launch-tui btop"
}))

// What people call the things that Omarchy has under another name.
var WORDS = {
  "system.lock": ["lock screen"], "system.suspend": ["sleep"], "system.reboot": ["restart"], "system.logout": ["log out", "log off", "sign out"],
  "system.shutdown": ["shut down", "power off", "poweroff", "turn off"],
  "trigger.capture.color": ["color picker"], "trigger.capture.text": ["ocr", "extract text"], "trigger.capture.screenrecord": ["screen recording"],
  "trigger.toggle.notifications-off": ["do not disturb"], "trigger.toggle.notifications-on": ["do not disturb"],
  "trigger.toggle.idle-lock-on": ["keep awake", "caffeine"], "trigger.toggle.idle-lock-off": ["keep awake", "caffeine"],
  "trigger.toggle.nightlight-on": ["blue light"], "trigger.toggle.nightlight-off": ["blue light"], "trigger.reminder.set": ["timer", "alarm"],
  "learn.keybindings": ["keyboard shortcuts", "hotkeys"], "learn.omarchy": ["manual", "help", "documentation"],
  "system.about": ["version", "system info"], "setup.default": ["default apps"],
  "update.omarchy": ["upgrade", "software update"], "setup.input": ["mouse", "touchpad", "trackpad"], "setup.keyboard.inputs": ["keyboard layout"]
}

// What the items of a menu do, where only its title says so: "Wi-Fi" and
// "Hyprland" alone don't tell that they restart it and reset its configuration.
var VERBS = { "update.process": "Restart", "update.hardware": "Restart", "update.config": "Reset" }

// Omarchy's items with those words, after the panels that neither it nor the
// user has an item for.
function completed(items, userItems) {
  var all = items.concat(userItems)
  return PANELS.filter(function(p) { return !all.some(function(i) { return i.id === p.id || i.action === p.action }) })
    .concat(items.map(function(i) { return WORDS[i.id] ? Object.assign({}, i, { aliases: i.aliases.concat(WORDS[i.id]) }) : i }))
}

// Translate only the shipped text, before applying the user's own labels.
// A catalog never supplies an action, a condition or an ID.
function translated(item, text) {
  if (!text) return item
  var result = Object.assign({}, item)
  for (var key of ["label", "title", "description"])
    if (typeof text[key] === "string" && text[key].trim()) result[key] = text[key]
  if (result.label !== item.label) result.englishLabel = item.label
  return result
}

function buildTree(defaultItems, userItems, catalog) {
  var byId = {}
  var order = []
  var sources = [defaultItems || [], userItems || []]
  for (var s = 0; s < sources.length; s++) {
    for (var i = 0; i < sources[s].length; i++) {
      var entry = sources[s][i]
      var prior = byId[entry.id]
      if (!prior) {
        order.push(entry.id)
        byId[entry.id] = s === 0 ? translated(entry, catalog && catalog[entry.id]) : Object.assign({ changed: true }, entry)
        continue
      }
      var merged = {}
      for (var k in prior) merged[k] = prior[k]
      var blank = normalizeItem(entry.id, {})
      for (var f in entry) {
        if (f === "id") continue
        var value = entry[f]
        var isDefault = Array.isArray(value) ? value.length === 0 : value === blank[f]
        if (!isDefault) merged[f] = value
      }
      if (entry.label !== blank.label) delete merged.englishLabel
      merged.kind = merged.action ? "action" : (merged.target ? "link" : "menu")
      merged.changed = merged.action !== prior.action
      byId[entry.id] = merged
    }
  }

  var children = { root: [] }
  for (var j = 0; j < order.length; j++) {
    var item = byId[order[j]]
    var parent = byId[item.parent] || item.parent === "root" ? item.parent : "root"
    if (!children[parent]) children[parent] = []
    children[parent].push(item.id)
  }
  return { items: byId, order: order, children: children }
}

// A menu can give an item a parent other than the one implied by its id.
// Check each ancestor as we build the path for browsing and searching.
// A hidden ancestor hides the whole branch. An empty path is a top-level row.
function menuPath(tree, item, guards) {
  var path = [], parent = item.parent
  while (parent && parent !== "root" && tree.items[parent] && path.indexOf(parent) < 0) {
    if (isHidden(guards, parent)) return null
    path.unshift(parent)
    parent = tree.items[parent].parent
  }
  return path
}

function isHidden(guards, id) { return !!(guards && guards.when) && guards.when[id] === false }

function visiblePath(tree, item, guards) {
  if (!item || isHidden(guards, item.id)) return null
  var path = menuPath(tree, item, guards)
  return path && hasContent(tree, guards, item) ? path : null
}

// Like Omarchy, hide a menu, or a link to one, with nothing to show in it.
function hasContent(tree, guards, item, seen) {
  if (item.kind === "link") item = tree.items[item.target]
  if (!item || (seen && seen[item.id])) return false
  if (item.kind === "action" || item.provider) return true
  if (!seen) seen = Object.create(null)
  seen[item.id] = true
  return (tree.children[item.id] || []).some(function(id) { return !isHidden(guards, id) && hasContent(tree, guards, tree.items[id], seen) })
}

// Lines like "system.lock:w:1": which conditions hold.
function parseGuardOutput(text) {
  var out = { when: {}, checked: {}, disabled: {} }
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^([A-Za-z0-9._-]+):([wcd]):([01])$/.exec(lines[i].trim())
    if (!m) continue
    var bucket = m[2] === "w" ? out.when : (m[2] === "c" ? out.checked : out.disabled)
    bucket[m[1]] = m[3] === "1"
  }
  return out
}

function shellQuote(value) {
  return "'" + String(value === undefined || value === null ? "" : value).replace(/'/g, "'\\''") + "'"
}

// Menus filled by a command that prints "label<tab>value<tab>current" lines.
var PROVIDERS = {
  "kernels": { list: "omarchy-kernel list", current: "omarchy-kernel get", set: "omarchy-kernel set ", icon: "\uf17c" },
  "fonts": { list: "omarchy-font-list", current: "omarchy-font-current", set: "omarchy-font-set ", icon: "\uf031" },
  "power-profiles": { list: "omarchy-powerprofiles-list", current: "powerprofilesctl get", set: "omarchy-powerprofiles-set autodetect ", icon: "\udb81\udc0b" }
}

// Prints "menu<tab>value<tab>current" for every row of every such menu.
function providerScript(tree) {
  return tree.order.filter(function(id) { return PROVIDERS[tree.items[id].provider] }).map(function(id) {
    var p = PROVIDERS[tree.items[id].provider]
    return "current=$(" + p.current + "); " + p.list + " | while read -r row; do [[ $row ]] && printf '%s\\t%s\\t%s\\n' " + shellQuote(id) + ' "$row" "$current"; done'
  }).join("\n")
}

function slugify(value) {
  return String(value || "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") || "item"
}

// {menu id: its rows}, from what providerScript printed.
function providerItems(tree, output) {
  var out = {}
  String(output || "").split("\n").forEach(function(line) {
    var parts = line.split("\t"), menu = tree.items[parts[0]], provider = menu && PROVIDERS[menu.provider]
    if (!provider || !parts[1]) return
    var rows = out[menu.id] = out[menu.id] || [], id = menu.id + "." + slugify(parts[1])
    while (rows.some(function(r) { return r.id === id })) id += "-"
    var item = normalizeItem(id, { icon: provider.icon, label: parts[1], action: provider.set + shellQuote(parts[1]) })
    item.parent = menu.id
    item.isCurrent = parts[1] === parts[2]
    rows.push(item)
  })
  return out
}

function words(value) {
  return String(value || "").replace(/([a-z0-9])([A-Z])/g, "$1 $2").replace(/[._:/\\-]+/g, " ").trim()
}

// One menu item as a root-search command, its place in the menu as subtitle.
// Only the top level shows before you type.
function candidate(tree, item, guards, path) {
  var verb = VERBS[item.parent]
  var englishPlace = ""
  var place = path.map(function(id) {
    var parent = tree.items[id]
    if (parent.englishLabel) englishPlace += (englishPlace ? " › " : "") + parent.englishLabel
    return parent.label
  }).concat(verb || []).join(" › ")
  var keywords = item.aliases.concat(item.searchTerms).map(words).filter(function(k) { return k })
  if (item.title && item.title !== item.label) keywords.push(item.title)
  if (item.description) keywords.push(item.description)
  if (verb) keywords.push(verb + " " + item.label.replace("-", ""))
  return {
    id: "omarchy:" + item.id,
    type: "command",
    kind: item.kind === "action" ? "omarchy-action" : (item.kind === "link" ? "omarchy-link" : "omarchy-menu"),
    title: item.label,
    englishTitle: item.englishLabel || "",
    subtitle: place || "Omarchy",
    place: place,
    englishPlace: englishPlace,
    keywords: keywords,
    typeLabel: item.kind === "action" ? "Command" : "Menu",
    menuId: item.id,
    menuPath: path,
    action: item.action,
    changed: !!item.changed,
    target: item.target,
    provider: item.provider,
    glyph: item.icon,
    glyphFont: item.iconFont,
    checked: !!(item.isCurrent || (guards && guards.checked && guards.checked[item.id])),
    disabled: !!(guards && guards.disabled && guards.disabled[item.id]),
    browsable: !place
  }
}

function candidates(tree, guards, providerRows, hotkeys) {
  var out = []
  for (var i = 0; i < tree.order.length; i++) {
    var item = tree.items[tree.order[i]]
    var path = visiblePath(tree, item, guards)
    if (path) out.push(candidate(tree, item, guards, path))
  }
  for (var menuId in providerRows || {}) {
    if (!visiblePath(tree, tree.items[menuId], guards)) continue
    for (var j = 0; j < providerRows[menuId].length; j++) {
      var row = providerRows[menuId][j]
      out.push(candidate(tree, row, guards, menuPath(tree, row)))
    }
  }
  if (hotkeys) out.forEach(function(c) { c.hotkey = hotkeys[c.action] })
  return out
}

// Commands that end the session ask first. Omarchy's own scripts don't.
var CONFIRMATIONS = {
  "system.shutdown": { title: "Shut Down", message: "Are you sure you want to shut down?", primary: "Shut Down" },
  "system.reboot": { title: "Restart", message: "Are you sure you want to restart?", primary: "Restart" },
  "system.firmware": { title: "Restart to Firmware Setup", message: "Are you sure you want to restart into the firmware setup?", primary: "Restart" },
  "system.logout": { title: "Log Out", message: "Are you sure you want to log out?", primary: "Log Out" }
}

// So do the ones in its menus for resetting and removing, which a search leaves
// out of sight: "node" and ↵ would uninstall it. The others in Remove ask or
// let you pick.
function confirmationFor(candidate) {
  // Custom entries can declare a parent. Keep the id checks too, since a
  // built-in command can be moved without changing what it does.
  var id = candidate.menuId, path = candidate.menuPath || [], isAction = candidate.kind === "omarchy-action"
  var c = Object.prototype.hasOwnProperty.call(CONFIRMATIONS, id) ? CONFIRMATIONS[id]
    : isAction && (parentOf(id) === "update.config" || path.includes("update.config")) ? {
      title: "Reset " + candidate.title, primary: "Reset",
      message: candidate.changed ? "Are you sure you want to reset this configuration?" : "Omarchy’s defaults replace your configuration. A backup stays next to it."
    }
    : isAction && (/^remove\..+\./.test(id) || path.slice(0, -1).includes("remove")) ? {
      title: "Remove " + candidate.title, message: "Are you sure you want to remove it from your computer?", primary: "Remove"
    }
    : null
  return c ? { title: c.title, message: c.message, primary: c.primary, destructive: true } : null
}

function actionsFor(c) {
  var isAction = c.kind === "omarchy-action"
  var primary = { id: "open", title: isAction ? "Run" : "Open Menu", icon: isAction ? "run" : "menu" }
  if (confirmationFor(c)) primary.destructive = true
  var list = [primary, { id: "open-in-omarchy-menu", title: "Open in Omarchy Menu", shortcut: "Ctrl ↵", section: "primary", icon: "omarchy" }]
  if (isAction) list.push({ id: "copy-command", title: "Copy Command", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" })
  return list
}

if (typeof module !== "undefined") {
  module.exports = {
    parse: parse, completed: completed, buildTree: buildTree, parseGuardOutput: parseGuardOutput,
    PROVIDERS: PROVIDERS, providerScript: providerScript, providerItems: providerItems,
    candidates: candidates, confirmationFor: confirmationFor, actionsFor: actionsFor
  }
}
