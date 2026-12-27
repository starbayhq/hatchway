// Installed applications: their rows, and which open windows belong to them.

function appCandidate(entry) {
  var desktopId = String(entry.id || "")
  var keywords = []
  if (entry.genericName) keywords.push(String(entry.genericName))
  try {
    if (entry.keywords && entry.keywords.length) for (var i = 0; i < entry.keywords.length; i++) if (entry.keywords[i]) keywords.push(String(entry.keywords[i]))
  } catch (e) {}
  return {
    id: "app:" + desktopId,
    type: "application",
    kind: "app",
    title: String(entry.name || desktopId),
    subtitle: "",
    keywords: keywords,
    typeLabel: "Application",
    appId: desktopId,
    windowKeys: appWindowKeys(entry),
    iconName: String(entry.icon || ""),
    browsable: true
  }
}

// Match omarchy-webapp-window-class. Encode the URL, since an underscore
// in a window class can be a slash or a literal underscore in the path.
function webappKey(url) {
  var parts = url.replace(/^https?:\/\//i, "").replace(/[?#].*$/, "").toLowerCase().split("/")
  var host = parts.shift().replace(/^.*@/, "").replace(/:\d+$/, "")
  return "webapp:" + (host + "__" + parts.join("_")).replace(/_+$/, "")
}

// Chromium writes the profile directory "Profile 1" as Profile_1 in the class.
function withProfile(key, profile) { return key + "#" + String(profile).toLowerCase().replace(/ /g, "_") }

// Keys a Hyprland window class can match for one desktop entry. No single
// one covers everything: StartupWMClass is the declared answer but often
// wrong or absent, the desktop id covers files named after their class, and
// web apps declare no class at all, so their URL is rebuilt from Exec. A web
// app that names a browser profile only answers for windows of that profile.
function appWindowKeys(entry) {
  var keys = []
  function add(key) { if (key && keys.indexOf(key) < 0) keys.push(key) }
  add(String(entry.id || "").toLowerCase())
  var startup = String(entry.startupClass || "").toLowerCase()
  var exec = String(entry.execString || "")
  if (!exec && entry.command && entry.command.length) exec = Array.prototype.join.call(entry.command, " ")
  // omarchy-launch-tui names a terminal after its command unless given an app id.
  var appId = exec.match(/(?:^|\s)--app-id=(org\.omarchy\.[^\s"']+)/)
  if (appId) add(appId[1].toLowerCase())
  else if (entry.runInTerminal && entry.command && entry.command[0])
    add("org.omarchy." + String(entry.command[0]).split("/").pop().toLowerCase())
  if (/--app=|webapp/.test(exec)) {
    var url = exec.match(/https?:\/\/[^\s"']+/i)
    var profile = exec.match(/--profile-directory=(?:"([^"]+)"|'([^']+)'|((?:\\ |[^\s"'])+(?: \d+(?=\s|$))?))/)
    var key = url ? webappKey(url[0]) : ""
    if (key) add(profile ? withProfile(key, (profile[1] || profile[2] || profile[3]).replace(/\\/g, "")) : key)
    // Omarchy generates a Default class even for a custom Exec. Don't let
    // that redundant class bypass the profile checks for the same URL.
    if (startup && key && windowClassKeys(startup).indexOf(key) >= 0) startup = ""
  }
  add(startup)
  return keys
}

// The browser profiles some app names: {window key: true}. A window of one of
// them belongs to that app alone.
function claimedProfiles(candidates) {
  var out = {}
  for (var i = 0; i < candidates.length; i++)
    (candidates[i].windowKeys || []).forEach(function(k) { if (k.indexOf("webapp:") === 0 && k.indexOf("#") > 0) out[k] = true })
  return out
}

// Keys for one window class. Chromium-based browsers build a web app's class
// off its URL and the profile directory: chrome-web.whatsapp.com__-Default ->
// web.whatsapp.com in "default".
function windowClassKeys(windowClass, claimed) {
  var cls = String(windowClass || "").toLowerCase()
  var keys = [cls]
  var url = cls.replace(/^(brave|chrome|chromium)-/, "")
  if (url === cls) return keys
  var app = "webapp:" + url.replace(/-[^-]*$/, "").replace(/_+$/, "")
  var inProfile = withProfile(app, url.replace(/^.*-/, ""))
  if (!(claimed && claimed[inProfile])) keys.push(app)
  keys.push(inProfile)
  return keys
}

// Address of the most recently focused window of an app, or "" when none is
// open. focusHistoryID 0 is the focused window, higher is older.
function findAppWindow(clients, keys, claimed) {
  if (!keys || !keys.length) return ""
  function age(c) { return Number.isFinite(c.focusHistoryID) && c.focusHistoryID >= 0 ? c.focusHistoryID : Infinity }
  var best = null
  for (var i = 0; i < (clients || []).length; i++) {
    var c = clients[i]
    if (!c || !c.class || c.mapped === false) continue
    var matches = windowClassKeys(c.class, claimed).some(function(k) { return keys.indexOf(k) >= 0 })
    if (matches && (!best || age(c) < age(best))) best = c
  }
  return best ? String(best.address) : ""
}

// {candidate id: true} for the apps with a window of one of these classes
// open: the apps findAppWindow would find a window for.
function runningApps(candidates, windowClasses, claimed) {
  var open = Object.create(null), out = {}
  claimed = claimed || claimedProfiles(candidates)
  for (var i = 0; i < windowClasses.length; i++)
    if (windowClasses[i]) windowClassKeys(windowClasses[i], claimed).forEach(function(k) { open[k] = true })
  for (var j = 0; j < candidates.length; j++)
    if ((candidates[j].windowKeys || []).some(function(k) { return open[k] })) out[candidates[j].id] = true
  return out
}

// A class may match several keys. Keep the earliest app for each key,
// and choose the earliest of those, just as a scan in app order would.
function firstByWindowKey(candidates) {
  var first = Object.create(null)
  for (var i = candidates.length - 1; i >= 0; i--)
    for (var key of candidates[i].windowKeys || []) first[key] = i
  return first
}

function findApp(candidates, windowClass, claimed, first) {
  if (!windowClass) return null
  first = first || firstByWindowKey(candidates)
  var at = candidates.length
  for (var key of windowClassKeys(windowClass, claimed))
    if (first[key] < at) at = first[key]
  return candidates[at] || null
}

function actionsFor(app) {
  return [
    app.running ? { id: "open", title: "Switch to Application", icon: "switchTo" } : { id: "open", title: "Open Application", icon: "open" },
    { id: "open-new", title: "Open New Window", shortcut: "Shift ↵", section: "primary", icon: "openNew" },
    { id: "copy-id", title: "Copy Desktop ID", shortcut: "Ctrl Shift C", section: "copy", icon: "copy" }
  ]
}

if (typeof module !== "undefined") {
  module.exports = {
    appCandidate: appCandidate, claimedProfiles: claimedProfiles, firstByWindowKey: firstByWindowKey,
    findAppWindow: findAppWindow, findApp: findApp, runningApps: runningApps, actionsFor: actionsFor
  }
}
