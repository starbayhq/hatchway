// The window switcher's rows. A client is one entry of `hyprctl clients -j`.

var PREFIX = "window:"

// Omarchy's dock keeps minimized windows on a workspace of their own.
function isMinimized(client) { return client.workspace.name === "special:minimized" }

function placeOf(client) {
  const name = client.workspace.name
  if (!name.startsWith("special")) return "Workspace " + name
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
    const app = appFor(c.class)
    return {
      id: PREFIX + c.address, title: c.title || app.name, subtitle: c.title && c.title !== app.name ? app.name : "", typeLabel: placeOf(c),
      iconName: app.icon, glyph: app.icon ? "" : "\uf2d0", keywords: [c.class, placeOf(c)],   // nf-fa-window_maximize
      // Between equally good matches the one used last wins.
      frecency: all.length - i
    }
  })
}

// `siblings`: how many windows its app has open.
function actionsFor(client, appName, siblings) {
  var list = [
    { id: "open", title: "Switch to Window", shortcut: "↵", section: "primary", icon: "switchTo" },
    { id: "bring", title: "Move to This Workspace", shortcut: "Ctrl ↵", section: "primary", icon: "bring" },
    { id: "fullscreen", title: client.fullscreen >= 2 ? "Leave Fullscreen" : "Make Fullscreen", shortcut: "Ctrl Shift ↵", section: "primary", icon: "fullscreen" },
    { id: "close-window", title: "Close Window", shortcut: "Ctrl D", section: "delete", icon: "close", destructive: true }
  ]
  if (siblings > 1) list.push({ id: "close-all", title: "Close All " + siblings + " Windows of " + appName, shortcut: "Ctrl Shift D", section: "delete", icon: "closeAll", destructive: true })
  return list
}

function about(client, appName) {
  return [
    { label: "Title", value: client.title }, { label: "Application", value: appName }, { label: "Class", value: client.class },
    { label: "Place", value: placeOf(client) }, { label: "Size", value: Array.isArray(client.size) && client.size.join(" × ") }, { label: "Process", value: client.pid && String(client.pid) }
  ].filter((r) => r.value)
}
