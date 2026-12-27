const test = require("node:test")
const assert = require("node:assert/strict")
const Apps = require("../core/Apps.js")
const Hotkeys = require("../core/Hotkeys.js")

test("an app's windows are known by its id, its StartupWMClass or its web address", () => {
  const apps = [{ id: "firefox", name: "Firefox", execString: "firefox https://example.com" }, { id: "sublime_text", name: "Sublime", startupClass: "subl" },
    { id: "WhatsApp", name: "WhatsApp", execString: '/home/u/.local/bin/chrome-webapp "https://web.whatsapp.com/"' }, { id: "Chat", name: "Chat", command: ["omarchy-launch-webapp", "https://app.parlichat.com/chats"] }].map(Apps.appCandidate)
  const claimed = Apps.claimedProfiles(apps)
  for (const [windowClass, id] of [["Firefox", "firefox"], ["subl", "sublime_text"], ["chrome-web.whatsapp.com__-Default", "WhatsApp"], ["brave-app.parlichat.com__chats-Profile_1", "Chat"], ["foot", null], ["", null], ["constructor", null]]) {
    // The row says the app runs exactly when Enter would find its window.
    assert.deepEqual(Object.keys(Apps.runningApps(apps, [windowClass])), id ? ["app:" + id] : [], windowClass)
    assert.deepEqual(apps.filter((a) => Apps.findAppWindow([{ class: windowClass, address: "0x1", focusHistoryID: 0 }], a.windowKeys, claimed)).map((a) => a.id), id ? ["app:" + id] : [], windowClass)
    assert.equal(Apps.findApp(apps, windowClass)?.id || null, id && "app:" + id, windowClass)
  }
})

test("Enter goes to the most recently used window that is there", () => {
  const window = (address, focusHistoryID, mapped) => ({ class: "firefox", address, focusHistoryID, mapped })
  assert.equal(Apps.findAppWindow([window("0xa", 3, true), window("0xb", 1, true), window("0xc", 0, false)], ["firefox"]), "0xb")
  assert.equal(Apps.findAppWindow([window("0xa", -1), window("0xb", 0), window("0xc", undefined)], ["firefox"]), "0xb")
  assert.equal(Apps.findAppWindow([window("0xa", undefined), window("0xb", 1)], ["firefox"]), "0xb")
  assert.equal(Apps.findAppWindow([window("0xa", -1)], ["firefox"]), "0xa")
})

test("a terminal app finds the window Omarchy named after its command", () => {
  const apps = [
    { id: "nvim", runInTerminal: true, command: ["/usr/bin/nvim", "%F"] },
    { id: "editor", command: ["nvim", "%U"] },
    { id: "monitor", execString: "omarchy-launch-tui --app-id=org.omarchy.watch btop" },
    { id: "console", execString: "xdg-terminal-exec --app-id=TUI.tile -e helper" }
  ].map(Apps.appCandidate)
  assert.deepEqual(Apps.runningApps(apps, ["org.omarchy.nvim", "org.omarchy.watch", "TUI.tile"]), { "app:nvim": true, "app:monitor": true })
  assert.equal(Apps.findApp(apps, "org.omarchy.nvim").id, "app:nvim")
  assert.equal(Apps.findAppWindow([{ class: "org.omarchy.nvim", address: "0xa" }], apps[0].windowKeys), "0xa")
})

// Two web apps on one site, each in its own browser profile.
test("a web app that names a browser profile only gets that profile's windows", () => {
  const app = (id, args) => Apps.appCandidate({ id, name: id, execString: `chromium ${args} --app=https://chat.example.com/` })
  const work = app("Work", '--profile-directory="Profile 1"'), home = app("Home", "--profile-directory=Default"), any = app("Any", "")
  const clients = ["Default", "Profile_1", "Profile_2"].map((profile, i) => ({ class: "chrome-chat.example.com__-" + profile, address: profile, focusHistoryID: i }))
  const claimed = Apps.claimedProfiles([work, home, any])
  assert.deepEqual([work, home, any].map((a) => Apps.findAppWindow(clients, a.windowKeys, claimed)), ["Profile_1", "Default", "Profile_2"])
  assert.deepEqual(Apps.runningApps([work, home, any], [clients[1].class]), { "app:Work": true })
  assert.equal(Apps.findAppWindow(clients, any.windowKeys, Apps.claimedProfiles([any])), "Default", "without others, any profile")
})

test("Omarchy's generated Default class cannot override the browser profile in Exec", () => {
  const app = (id, flags) => Apps.appCandidate({ id, startupClass: "chrome-chat.example.com__my_team-Default",
    execString: `omarchy-launch-webapp "https://chat.example.com/my_team?view=chat#new" ${flags}` })
  const apps = [app("Work", '--profile-directory="Profile 1"'), app("Home", "--profile-directory=Default"), app("Other", "")]
  const claimed = Apps.claimedProfiles(apps)
  for (const [suffix, id] of [["Default", "Home"], ["Profile_1", "Work"], ["Profile_2", "Other"]]) {
    const cls = "chrome-chat.example.com__my_team-" + suffix
    assert.deepEqual(Object.keys(Apps.runningApps(apps, [cls])), ["app:" + id], suffix)
    assert.equal(Apps.findApp(apps, cls, claimed).id, "app:" + id)
    assert.deepEqual(apps.filter(a => Apps.findAppWindow([{ class: cls, address: "0xa" }], a.windowKeys, claimed)).map(a => a.appId), [id])
  }
  assert.deepEqual(Apps.runningApps(apps, ["chrome-chat.example.com__other-Default", "chrome-elsewhere.example.com__my_team-Default"]), {})
})

test("desktop shortcuts follow custom and system-wide browser and terminal preferences", () => {
  const env = { HOME: "/home/me", XDG_CONFIG_DIRS: "/etc/first:/etc/xdg", XDG_DATA_DIRS: "/opt/share:/usr/share", XDG_CURRENT_DESKTOP: "Hyprland:Other" }
  const files = Hotkeys.preferenceFiles((name) => env[name])
  for (const path of ["/home/me/.config/mimeapps.list", "/home/me/.local/share/applications/hyprland-mimeapps.list",
    "/etc/first/other-xdg-terminals.list", "/etc/xdg/xdg-terminals.list", "/opt/share/applications/mimeapps.list",
    "/usr/share/xdg-terminal-exec/hyprland-xdg-terminals.list"]) assert.ok(files.includes(path), path)
})

test("an app shows the hotkey that runs the same command, and no other", () => {
  const keys = Hotkeys.parse(["SUPER SHIFT + W → Web\texec\tuwsm-app -- sample-web", "SUPER ALT + W → Web\texec\tsample-web", "SUPER + W → Private\texec\tsample-web --private",
    "SUPER + RETURN → Chat\texec\tomarchy-launch-or-focus-webapp Chat \"https://chat.example.com/\"", "W → In a submap\texec\tsample-top"].join("\n"))
  const hotkey = (execString, runInTerminal) => Hotkeys.forApp({ id: "x", execString, runInTerminal }, keys)
  assert.equal(hotkey("/usr/bin/sample-web %U"), "Super Alt W", "the shorter of two")
  assert.equal(hotkey("omarchy-launch-webapp https://chat.example.com"), "Super ↵")
  for (const other of ["sample-web --new-window", "sample", "sample-top"]) assert.equal(hotkey(other), undefined, other)
  assert.equal(hotkey("sample-web", true), undefined, "a terminal app of that name")
})

test("a window matching several apps uses the first in app order and marks all as running", () => {
  const cls = "chrome-chat.example.com__-Default"
  const apps = [{ id: "Chat", execString: "omarchy-launch-webapp https://chat.example.com" },
    { id: "Other", startupClass: cls }, { id: "Duplicate", startupClass: cls }].map(Apps.appCandidate)
  for (const list of [apps, apps.slice().reverse()]) {
    const claimed = Apps.claimedProfiles(list), first = Apps.firstByWindowKey(list)
    assert.equal(Apps.findApp(list, cls, claimed, first), list[0])
    assert.deepEqual(Object.keys(Apps.runningApps(list, [cls], claimed)), list.map((c) => c.id))
  }
})
