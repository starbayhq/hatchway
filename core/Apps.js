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

// host+path of a web app URL, the shape both sides of the match reduce to.
// The trailing slash is dropped rather than forced: web apps disagree on it.
function webappKey(url) {
  return "webapp:" + String(url).replace(/^[a-z]+:\/\//i, "").replace(/\/+$/, "").toLowerCase()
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
  add(String(entry.startupClass || "").toLowerCase())
  var exec = String(entry.execString || "")
  if (!exec && entry.command && entry.command.length) exec = Array.prototype.join.call(entry.command, " ")
  if (/--app=|webapp/.test(exec)) {
    var url = exec.match(/https?:\/\/[^\s"']+/)
    var profile = exec.match(/--profile-directory=(?:"([^"]+)"|'([^']+)'|((?:\\ |[^\s"'])+(?: \d+(?=\s|$))?))/)
    var key = url ? webappKey(url[0]) : ""
    if (key) add(profile ? withProfile(key, (profile[1] || profile[2] || profile[3]).replace(/\\/g, "")) : key)
  }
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
  var app = webappKey(url.replace(/-[^-]*$/, "").replace(/__/g, "/").replace(/_/g, "/"))
  var inProfile = withProfile(app, url.replace(/^.*-/, ""))
  if (!(claimed && claimed[inProfile])) keys.push(app)
  keys.push(inProfile)
  return keys
}

// Address of the most recently focused window of an app, or "" when none is
// open. focusHistoryID 0 is the focused window, higher is older.
function findAppWindow(clients, keys, claimed) {
  if (!keys || !keys.length) return ""
  var best = null
  for (var i = 0; i < (clients || []).length; i++) {
    var c = clients[i]
    if (!c || !c.class || c.mapped === false) continue
    var matches = windowClassKeys(c.class, claimed).some(function(k) { return keys.indexOf(k) >= 0 })
    if (matches && (!best || c.focusHistoryID < best.focusHistoryID)) best = c
  }
  return best ? String(best.address) : ""
}

// {candidate id: true} for the apps with a window of one of these classes
// open: the apps findAppWindow would find a window for.
function runningApps(candidates, windowClasses) {
  var open = Object.create(null), out = {}, claimed = claimedProfiles(candidates)
  for (var i = 0; i < windowClasses.length; i++)
    if (windowClasses[i]) windowClassKeys(windowClasses[i], claimed).forEach(function(k) { open[k] = true })
  for (var j = 0; j < candidates.length; j++)
    if ((candidates[j].windowKeys || []).some(function(k) { return open[k] })) out[candidates[j].id] = true
  return out
}

// The app a window of this class belongs to, or null.
function findApp(candidates, windowClass, claimed) {
  var keys = windowClass ? windowClassKeys(windowClass, claimed) : []
  return candidates.filter(function(c) { return (c.windowKeys || []).some(function(k) { return keys.indexOf(k) >= 0 }) })[0] || null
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
    appCandidate: appCandidate, claimedProfiles: claimedProfiles,
    findAppWindow: findAppWindow, findApp: findApp, runningApps: runningApps, actionsFor: actionsFor
  }
}
