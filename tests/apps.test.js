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

test("an app shows the hotkey that runs the same command, and no other", () => {
  const keys = Hotkeys.parse(["SUPER SHIFT + W → Web\texec\tuwsm-app -- sample-web", "SUPER ALT + W → Web\texec\tsample-web", "SUPER + W → Private\texec\tsample-web --private",
    "SUPER + RETURN → Chat\texec\tomarchy-launch-or-focus-webapp Chat \"https://chat.example.com/\"", "W → In a submap\texec\tsample-top"].join("\n"))
  const hotkey = (execString, runInTerminal) => Hotkeys.forApp({ id: "x", execString, runInTerminal }, keys)
  assert.equal(hotkey("/usr/bin/sample-web %U"), "Super Alt W", "the shorter of two")
  assert.equal(hotkey("omarchy-launch-webapp https://chat.example.com"), "Super ↵")
  for (const other of ["sample-web --new-window", "sample", "sample-top"]) assert.equal(hotkey(other), undefined, other)
  assert.equal(hotkey("sample-web", true), undefined, "a terminal app of that name")
})
