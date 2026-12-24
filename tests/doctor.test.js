const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

// `hatchway doctor`, with stand-ins on PATH for the shell, Hyprland and `qs log`.
// log(plugin) builds the shell log for the path the plugin is loaded from.
function doctor(t, log, binds = []) {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-doctor-")), root = path.join(__dirname, "..")
  t.after(() => fs.rmSync(home, { recursive: true, force: true }))
  const plugin = home + "/.config/omarchy/plugins/starbay.hatchway.dev-2"
  for (const dir of [home + "/bin", path.dirname(plugin)]) fs.mkdirSync(dir, { recursive: true })
  fs.symlinkSync(root, plugin)
  fs.writeFileSync(home + "/binds.json", JSON.stringify(binds))
  fs.writeFileSync(home + "/shell.log", log(plugin))
  const fake = { "omarchy-shell": "exit 1", omarchy: "exit 1", hyprctl: '[[ $* == "-j binds" ]] && cat "$HOME/binds.json"', qs: '[[ $1 == log ]] && cat "$HOME/shell.log"' }
  for (const [name, body] of Object.entries(fake)) fs.writeFileSync(home + "/bin/" + name, "#!/bin/bash\n" + body + "\n", { mode: 0o755 })
  return spawnSync(path.join(root, "bin/hatchway"), ["doctor"], {
    encoding: "utf8", env: { HOME: home, XDG_CONFIG_HOME: home + "/.config", OMARCHY_PATH: home, PATH: home + "/bin:" + process.env.PATH }
  }).stdout
}

test("doctor finds your launcher binding and names the hardware keys it hides", (t) => {
  const launcher = { submap: "", dispatcher: "HL.Dispatcher(global)", arg: "367", description: "Hatchway launcher" }
  assert.match(doctor(t, () => "", [launcher]), /Hyprland has a Hatchway launcher binding/)
  assert.match(doctor(t, () => "", [{ ...launcher, description: "Hatchway Switch Theme" }]), /setup hyprland/)

  const main = [["XF86AudioMute", 0], ["XF86AudioMute", 1], ["PRINT", 0], ["switch:on:Lid Switch", 0], ["K", 64], ["C", 76, "Screenshot"]].map(([key, modmask, description]) => ({ submap: "", submap_universal: "false", key, modmask, description }))
  const open = main.map((bind) => ({ ...bind, submap: "hatchway" }))
  assert.match(doctor(t, () => "", [...main, { ...open[0], key: "F24", modmask: 64 }]), /do nothing while Hatchway is open: PRINT, XF86AudioMute, switch:on:Lid Switch and 2 more\n.*setup hyprland --print/)
  for (const binds of [[...main, ...open], [...main.map((b) => ({ ...b, submap_universal: "true" })), open[4]], main]) assert.doesNotMatch(doctor(t, () => "", binds), /do nothing while/)
})

test("doctor reports the QML errors of the loaded plugin since its last reload, once each", (t) => {
  const warn = (plugin, message) => `\x1b[33m  WARN\x1b[97m scene\x1b[0m: qs://${plugin}/ui/LauncherWindow.qml[170:-1]: ${message}\n`
  const reloading = "\x1b[34m DEBUG\x1b[97m qml\x1b[0m: Local plugin changed, reloading: starbay.hatchway.dev-2\n"
  const quiet = doctor(t, (plugin) => warn(plugin, "ReferenceError: old is not defined") + reloading + warn(plugin.replace(/2$/, "1"), "ReferenceError: x is not defined") + warn(plugin + "0", "TypeError: x is null"))
  assert.match(quiet, /ok {4}no QML errors in the shell log/)
  const failing = doctor(t, (plugin) => reloading + warn(plugin, "ReferenceError: x is not defined").repeat(3) + warn(plugin, "Type Header unavailable"))
  assert.match(failing, /FAIL {2}the shell logged QML errors for the plugin:/)
  assert.equal(failing.split("ReferenceError: x is not defined").length, 2, failing)
  assert.match(failing, /Type Header unavailable/)
})
