// The window switcher's rows. A client is one entry of `hyprctl clients -j`.

var PREFIX = "window:"

function addressOf(value) {
  return typeof value === "string" && /^0x0*[1-9a-f][0-9a-f]*$/i.test(value)
    ? value.toLowerCase().replace(/^0x0+/, "0x") : ""
}

// One address must identify exactly one usable row. Keep unrelated windows
// available even when part of the compositor's reply is malformed.
function clients(entries, generations) {
  if (!Array.isArray(entries)) return null
  const found = new Map()
  let invalid = false
  for (const c of entries) {
    if (c?.mapped === false) continue
    const address = addressOf(c?.address)
    if (!address || c.mapped !== true || typeof c.workspace?.name !== "string"
        || (c.class != null && typeof c.class !== "string") || (c.title != null && typeof c.title !== "string")
        || !(c.class || c.title)) { invalid = true; continue }
    c.address = address
    c.generation = generations[address] || 0
    if (found.has(address)) { invalid = true; found.set(address, null) }
    else found.set(address, c)
  }
  const list = Array.from(found.values()).filter(Boolean)
  return invalid && !list.length ? null : list
}

// An address can be reused before a question or action panel closes.
// A title, workspace or fullscreen change is still the same window.
function targetKey(c) {
  return JSON.stringify([c.address, c.stableId, c.pid, c.class, c.initialClass, c.generation || 0])
}

function targets(clients, keys) {
  const wanted = new Set(keys)
  return clients.filter((c) => wanted.has(targetKey(c)))
}

// Omarchy's dock keeps minimized windows on a workspace of their own.
function isMinimized(client) { return client.workspace.name === "special:minimized" }

// omarchy-hyprland-window-minimize remembers where a window came from.
// The tag can outlive a restore, so only trust it while minimized.
function minimizedFrom(client) {
  if (!isMinimized(client) || !Array.isArray(client.tags)) return ""
  let from = ""
  for (const tag of client.tags) {
    const match = typeof tag === "string" && /^omarchy-minimized-from-([1-9][0-9]*)$/.exec(tag)
    if (!match) continue
    if (Number(match[1]) > 2147483647 || (from && from !== match[1])) return ""
    from = match[1]
  }
  return from
}

function placeOf(client) {
  const name = client.workspace.name
  if (name !== "special" && !name.startsWith("special:")) return "Workspace " + name
  const from = minimizedFrom(client)
  if (from) return "Minimized from " + from
  const special = name.slice("special:".length) || "scratchpad"
  return special.charAt(0).toUpperCase() + special.slice(1)
}

// Most recently used first, except that the window you are in (focusHistoryID
// 0) comes last: ↵ right after opening goes back to the one before it.
function byUse(clients) {
  function age(c) { return c.focusHistoryID > 0 ? c.focusHistoryID : c.focusHistoryID === 0 ? 1e6 : 1e5 }
  return clients.slice().sort((a, b) => age(a) - age(b))
}

// appFor(window class): {name, icon}.
function candidates(clients, appFor) {
  return byUse(clients).map((c, i, all) => {
    const app = appFor(c.class), place = placeOf(c), from = minimizedFrom(c)
    return {
      id: PREFIX + c.address, targetKey: targetKey(c), title: c.title || app.name, subtitle: c.title && c.title !== app.name ? app.name : "", typeLabel: place,
      iconName: app.icon, glyph: app.icon ? "" : "\uf2d0", keywords: [c.class, place, from ? "Workspace " + from : ""],   // nf-fa-window_maximize
      // Between equally good matches the one used last wins.
      frecency: all.length - i
    }
  })
}

// `siblings`: how many windows its app has open.
function actionsFor(client, appName, siblings) {
  const minimized = isMinimized(client), from = minimizedFrom(client)
  const list = [{ id: "open", title: minimized ? "Restore Window Here" : "Switch to Window", shortcut: "↵", section: "primary", icon: "switchTo" }]
  if (minimized) list[0].also = "Ctrl ↵"
  else list.push({ id: "bring", title: "Move to This Workspace", shortcut: "Ctrl ↵", section: "primary", icon: "bring" })
  if (from) list.push({ id: "restore", title: "Restore to Workspace " + from, shortcut: "Ctrl Shift R", section: "primary", icon: "bring" })
  list.push({ id: "fullscreen", title: client.fullscreen >= 2 ? "Leave Fullscreen" : "Make Fullscreen", shortcut: "Ctrl Shift ↵", section: "primary", icon: "fullscreen" })
  if (client.title) list.push({ id: "copy-title", title: "Copy Window Title", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" })
  list.push({ id: "close-window", title: "Close Window", shortcut: "Ctrl D", section: "delete", icon: "close", destructive: true })
  if (siblings > 1) list.push({
    id: "close-all", title: "Close All " + siblings + " Windows of " + appName, shortTitle: "Close All " + siblings + " (" + appName + ")",
    shortcut: "Ctrl Shift D", section: "delete", icon: "closeAll", destructive: true
  })
  return list
}

function about(client, appName) {
  return [
    { label: "Title", value: client.title }, { label: "Application", value: appName }, { label: "Class", value: client.class },
    { label: "Place", value: placeOf(client) }, { label: "Size", value: Array.isArray(client.size) && client.size.join(" × ") }, { label: "Process", value: client.pid && String(client.pid) }
  ].filter((r) => r.value)
}

if (typeof module !== "undefined") {
  module.exports = { addressOf, clients, targetKey, targets, isMinimized, minimizedFrom, placeOf, byUse, candidates, actionsFor, about }
}
