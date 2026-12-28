const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")
const { version } = require("../manifest.json")

// `hatchway doctor`, with stand-ins on PATH for the shell, Hyprland and `qs log`.
// log(plugin) builds the shell log for the path the plugin is loaded from; info is
// what the running plugin says about itself.
function runDoctor(t, { log = () => "", binds = [], info = { ready: true, version }, managed = false, active } = {}) {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-doctor-")), root = path.join(__dirname, "..")
  t.after(() => fs.rmSync(home, { recursive: true, force: true }))
  const plugin = home + "/.config/omarchy/plugins/starbay.hatchway" + (managed ? "" : ".dev-2")
  active ??= path.basename(plugin)
  for (const dir of [home + "/bin", path.dirname(plugin)]) fs.mkdirSync(dir, { recursive: true })
  if (managed) {
    fs.mkdirSync(plugin + "/bin", { recursive: true })
    for (const file of ["bin/hatchway", "manifest.json"]) fs.copyFileSync(path.join(root, file), path.join(plugin, file))
  } else fs.symlinkSync(root, plugin)
  if (active !== path.basename(plugin)) fs.symlinkSync(root, path.join(path.dirname(plugin), active))
  fs.writeFileSync(home + "/binds.json", JSON.stringify(binds))
  if (log) fs.writeFileSync(home + "/shell.log", log(plugin))
  if (info) fs.writeFileSync(home + "/info.json", JSON.stringify({ ok: true, data: info }))
  const shell = `case $* in
    "hatchway call system.info"*) cat "$HOME/info.json" ;;
    "hatchway ping") echo ok ;;
    "hatchway pluginDirectory") echo "${active}" ;;
  esac`
  const fake = {
    sleep: "exit 0", socat: "exit 0", "omarchy-shell": shell,
    omarchy: `echo '[{"id":"starbay.hatchway","enabled":true}]'`,
    hyprctl: 'if [[ $* == "-j binds" ]]; then cat "$HOME/binds.json"; fi',
    qs: '[[ $1 == log ]] && cat "$HOME/shell.log"'
  }
  for (const [name, body] of Object.entries(fake)) fs.writeFileSync(home + "/bin/" + name, "#!/bin/bash\n" + body + "\n", { mode: 0o755 })
  return spawnSync(path.join(plugin, "bin/hatchway"), ["doctor"], {
    encoding: "utf8", env: { HOME: home, XDG_CONFIG_HOME: home + "/.config", OMARCHY_PATH: home, PATH: home + "/bin:" + process.env.PATH }
  })
}

test("doctor catches old code in the right plugin directory and gives the right recovery command", (t) => {
  for (const managed of [true, false]) {
    const fresh = runDoctor(t, { managed })
    assert.equal(fresh.status, 0, fresh.stdout)
    assert.ok(fresh.stdout.includes(version), fresh.stdout)

    const stale = runDoctor(t, { managed, info: { ready: true, version: "0.0.1" } })
    assert.equal(stale.status, 1, stale.stdout)
    assert.match(stale.stdout, /FAIL .*running Hatchway 0\.0\.1/)
    assert.ok(stale.stdout.includes("installed " + version), stale.stdout)
    assert.ok(stale.stdout.includes(managed ? "omarchy restart shell" : "hatchway reload"), stale.stdout)
    assert.doesNotMatch(stale.stdout, managed ? /hatchway reload/ : /omarchy restart shell/)
  }
})

test("doctor flags a missing version separately from readiness", (t) => {
  const result = runDoctor(t, { info: { ready: true } })
  assert.equal(result.status, 1, result.stdout)
  assert.match(result.stdout, /FAIL .*did not report its version/)
  assert.match(result.stdout, /ok {4}backend has read its files/)
})

test("doctor finds your launcher binding and names the hardware keys it hides", (t) => {
  const report = (binds) => runDoctor(t, { binds }).stdout
  const launcher = { submap: "", dispatcher: "HL.Dispatcher(global)", arg: "367", description: "Hatchway launcher" }
  assert.match(report([launcher]), /Hyprland has a Hatchway launcher binding/)
  assert.match(report([{ ...launcher, description: "Hatchway Switch Theme" }]), /setup hyprland/)

  const main = [["XF86AudioMute", 0], ["XF86AudioMute", 1], ["PRINT", 0], ["switch:on:Lid Switch", 0], ["K", 64], ["C", 76, "Screenshot"]].map(([key, modmask, description]) => ({ submap: "", submap_universal: "false", key, modmask, description }))
  const open = main.map((bind) => ({ ...bind, submap: "hatchway" }))
  assert.match(report([...main, { ...open[0], key: "F24", modmask: 64 }]), /do nothing while Hatchway is open: PRINT, XF86AudioMute, switch:on:Lid Switch and 2 more\n.*setup hyprland --print/)
  for (const binds of [[...main, ...open], [...main.map((b) => ({ ...b, submap_universal: "true" })), open[4]], main]) assert.doesNotMatch(report(binds), /do nothing while/)
})

test("doctor reports the QML errors of the loaded plugin since its last reload, once each", (t) => {
  const report = (log) => runDoctor(t, { log }).stdout
  const unavailable = report(null)
  assert.doesNotMatch(unavailable, /no QML errors/)
  assert.match(unavailable, /could not read the shell log/)
  const warn = (plugin, message) => `\x1b[33m  WARN\x1b[97m scene\x1b[0m: qs://${plugin}/ui/LauncherWindow.qml[170:-1]: ${message}\n`
  const reloading = "\x1b[34m DEBUG\x1b[97m qml\x1b[0m: Local plugin changed, reloading: starbay.hatchway.dev-2\n"
  const quiet = report((plugin) => warn(plugin, "ReferenceError: old is not defined") + reloading + warn(plugin.replace(/2$/, "1"), "ReferenceError: x is not defined") + warn(plugin + "0", "TypeError: x is null"))
  assert.match(quiet, /ok {4}no QML errors in the shell log/)
  const failing = report((plugin) => reloading + warn(plugin, "ReferenceError: x is not defined").repeat(3) + warn(plugin, "Type Header unavailable"))
  assert.match(failing, /FAIL {2}the shell logged QML errors for the plugin:/)
  assert.equal(failing.split("ReferenceError: x is not defined").length, 2, failing)
  assert.match(failing, /Type Header unavailable/)
})

test("doctor identifies the older instance still answering after a failed reload", (t) => {
  const log = (plugin) => `${plugin.replace(/2$/, "1")}/Header.qml: TypeError: active\n${plugin}/Launcher.qml: Type Header unavailable\n`
  const result = runDoctor(t, { log, active: "starbay.hatchway.dev-1" }).stdout
  assert.match(result, /FAIL .*starbay\.hatchway\.dev-1.*starbay\.hatchway\.dev-2/)
  assert.match(result, /TypeError: active/)
  assert.match(result, /Type Header unavailable/)
})

test("doctor fails a plugin that never read its files, or that the shell couldn't open", (t) => {
  assert.match(runDoctor(t).stdout, /ok {4}backend has read its files/)
  for (const info of [{ ready: false, version }, null]) assert.match(runDoctor(t, { info }).stdout, /FAIL {2}backend has read its files\n.*omarchy restart shell/)
  const threw = (id) => `\x1b[33m  WARN\x1b[97m qml\x1b[0m: plugin ${id} open() threw: TypeError: Property 'cancel' of object Script(0x1) is not a function\n`
  assert.match(runDoctor(t, { log: () => threw("starbay.hatchway").repeat(2) + threw("starbay.other") }).stdout, /FAIL {2}the shell logged QML errors for the plugin:\n +plugin starbay\.hatchway open\(\) threw: .*\n +fix them/)
  assert.match(runDoctor(t, { log: () => threw("starbay.other") }).stdout, /ok {4}no QML errors in the shell log/)
})
