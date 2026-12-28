const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

// `hatchway setup hyprland`: when it writes, and the file it writes, run against
// a stand-in for Hyprland's Lua API. `hatchway uninstall` takes it out again.
const noLua = spawnSync("lua", ["-v"]).status !== 0 && "lua is not installed"

function tempHome(t, bindings = "") {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-setup-"))
  t.after(() => fs.rmSync(home, { recursive: true, force: true }))
  for (const dir of ["bin", ".config/hypr", "omarchy/default/hypr/bindings"]) fs.mkdirSync(path.join(home, dir), { recursive: true })
  fs.writeFileSync(home + "/.config/hypr/hyprland.lua", "")
  fs.writeFileSync(home + "/.config/hypr/bindings.lua", bindings)
  fs.writeFileSync(home + "/omarchy/default/hypr/bindings/dictation.lua", 'o.bind("ALT + SPACE", "Toggle dictation", "dictation")\n')
  // Nothing here may reach a running shell or Hyprland.
  for (const name of ["hyprctl", "omarchy", "omarchy-shell"]) fs.writeFileSync(home + "/bin/" + name, "#!/bin/bash\nexit 0\n", { mode: 0o755 })
  fs.writeFileSync(home + "/bin/omarchy-shell", '#!/bin/bash\ncase $2 in ping) echo ok ;; pluginDirectory) echo starbay.hatchway ;; esac\n')
  const file = home + "/.config/hypr/hatchway.lua"
  const run = (cli, ...options) => spawnSync(cli, options, {
    env: { HOME: home, XDG_CONFIG_HOME: home + "/.config", OMARCHY_PATH: home + "/omarchy", PATH: home + "/bin:" + process.env.PATH }, encoding: "utf8"
  })
  const hatchway = (...options) => run(path.join(__dirname, "../bin/hatchway"), ...options)
  return {
    home, file, hatchway, run, written: () => fs.existsSync(file) && fs.readFileSync(file, "utf8"), main: () => fs.readFileSync(home + "/.config/hypr/hyprland.lua", "utf8"),
    setup: (option = "--yes") => hatchway("setup", "hyprland", option)
  }
}

test("setup binds Ctrl+Alt+Space once; --print only shows the file", (t) => {
  const { setup, written, main } = tempHome(t)
  const printed = setup("--print").stdout
  assert.deepEqual([written(), main()], [false, ""])
  for (let i = 0; i < 2; i++) assert.equal(setup().status, 0)
  assert.equal(written(), printed)
  assert.match(printed, /^o\.bind\("CTRL \+ ALT \+ SPACE", .*hl\.dsp\.global\("hatchway:toggle"\)/m)
  assert.equal(main().match(/require\("hypr\.hatchway"\)/g).length, 1)
})

test("your own hatchway.lua is never touched", (t) => {
  const { file, setup, main } = tempHome(t), own = 'o.bind("SUPER + R", "launcher", hl.dsp.global("hatchway:toggle"))\n'
  fs.writeFileSync(file, own, { mode: 0o600 })
  assert.equal(setup().status, 0)
  assert.deepEqual([fs.readFileSync(file, "utf8"), fs.statSync(file).mode & 0o777], [own, 0o600])
  assert.match(main(), /^require\("hypr\.hatchway"\)$/m)
})

test("setup changes nothing while something else still binds the hotkey", (t) => {
  const free = ['hl.unbind("CTRL + ALT + SPACE")', '--[[\no.bind("CTRL + ALT + SPACE", "Old", action)\n]]', "# bind = CTRL ALT, SPACE, exec, old", 'o.bind("CTRL + ALT + SHIFT + SPACE", "B", action)']
  const taken = ['hl.unbind("CTRL + ALT + SPACE"); o.bind("CTRL + ALT + SPACE", "Mine", action)', '--[[ old ]] hl.bind("Alt+Ctrl+Space", action)', "bindd = CTRL ALT, SPACE, Mine, exec, example"]
  for (const line of [...free, ...taken]) {
    const { setup, written, main } = tempHome(t, line + "\n"), r = setup()
    assert.deepEqual([r.status, !!written(), !!main()], free.includes(line) ? [0, true, true] : [1, false, false], line + "\n" + r.stderr)
    if (r.status) assert.match(r.stderr, /already bound:\n.*\/bindings\.lua:/, line)
  }
})

test("uninstalling removes the hotkey, also from a hyprland.lua that is a link", (t) => {
  const { home, setup, hatchway, written, main } = tempHome(t), lua = home + "/.config/hypr/hyprland.lua", dotfile = home + "/dotfile.lua"
  fs.renameSync(lua, dotfile)
  fs.symlinkSync(dotfile, lua)
  assert.equal(setup().status, 0)
  assert.match(main(), /hypr\.hatchway/)
  assert.equal(hatchway("uninstall", "--yes").status, 0)
  assert.deepEqual([written(), fs.lstatSync(lua).isSymbolicLink(), fs.readFileSync(dotfile, "utf8").trim()], [false, true, ""])
})

test("an old instance answering ping does not hide a failed install", (t) => {
  const { home, hatchway } = tempHome(t)
  fs.writeFileSync(home + "/bin/omarchy-shell", '#!/bin/bash\n[[ $2 != ping ]] || echo ok\n')
  fs.writeFileSync(home + "/bin/omarchy", '#!/bin/bash\necho "enable failed" >&2\nexit 1\n')
  const failed = hatchway("install")
  assert.equal(failed.status, 1)
  assert.match(failed.stderr, /enable failed/)
  assert.doesNotMatch(failed.stdout, /Hatchway is running/)
  // Omarchy's quiet mode returns success even when the rescan fails.
  fs.writeFileSync(home + "/bin/omarchy-shell", '#!/bin/bash\n[[ $1 == -q ]] && exit 0\n[[ $2 == ping ]] || exit 1\necho ok\n')
  assert.match(hatchway("install").stderr, /could not rescan/)
  const plugin = home + "/.config/omarchy/plugins/starbay.hatchway"
  assert.equal(hatchway("uninstall", "--yes").status, 1, "cannot tell whether the plugin is running")
  assert.ok(fs.existsSync(plugin))
  fs.writeFileSync(home + "/bin/omarchy-shell", '#!/bin/bash\n[[ $2 != listPlugins ]] || echo "[]"\n')
  assert.equal(hatchway("uninstall", "--yes").status, 0, "the shell confirms the links are unused")
  assert.ok(!fs.existsSync(plugin))
})

test("install waits for the newest checkout link even after enable succeeds", (t) => {
  const { home, hatchway } = tempHome(t)
  assert.equal(hatchway("install").status, 0)
  fs.symlinkSync(path.join(__dirname, ".."), home + "/.config/omarchy/plugins/starbay.hatchway.dev-2")
  fs.writeFileSync(home + "/bin/sleep", "#!/bin/bash\nexit 0\n", { mode: 0o755 })
  const stale = hatchway("install")
  assert.equal(stale.status, 1)
  assert.match(stale.stderr, /starbay\.hatchway\.dev-2/)
  assert.doesNotMatch(stale.stdout, /Hatchway is running/)
})

test("a cancelled marketplace removal keeps the CLI and hotkey", (t) => {
  const { home, setup, run, written, main } = tempHome(t)
  assert.equal(setup().status, 0)
  const cli = home + "/.config/omarchy/plugins/starbay.hatchway/bin/hatchway", link = home + "/.local/bin/hatchway"
  for (const file of [cli, link]) fs.mkdirSync(path.dirname(file), { recursive: true })
  fs.copyFileSync(path.join(__dirname, "../bin/hatchway"), cli)
  fs.symlinkSync(cli, link)
  fs.writeFileSync(home + "/bin/omarchy", '#!/bin/bash\nexit 1\n')
  assert.equal(run(link, "uninstall", "--yes").status, 1)
  assert.equal(fs.readlinkSync(link), cli)
  assert.ok(written())
  assert.match(main(), /require\("hypr.hatchway"\)/)
  fs.writeFileSync(home + "/bin/omarchy", '#!/bin/bash\nmv "$HOME/.config/omarchy/plugins/starbay.hatchway" "$HOME/removed"\n')
  assert.equal(run(link, "uninstall", "--yes").status, 0)
  assert.equal(fs.lstatSync(link, { throwIfNoEntry: false }), undefined)
  assert.equal(written(), false)
})

test("uninstall leaves a command replaced during removal alone", (t) => {
  const { home, hatchway } = tempHome(t), link = home + "/.local/bin/hatchway"
  assert.equal(hatchway("install").status, 0)
  fs.writeFileSync(home + "/bin/omarchy", '#!/bin/bash\nln -sfn "$HOME/other" "$HOME/.local/bin/hatchway"\n')
  assert.equal(hatchway("uninstall", "--yes").status, 0)
  assert.equal(fs.readlinkSync(link), home + "/other")
})

test("install replaces a hatchway command only if it leads to Hatchway", (t) => {
  const { home, hatchway } = tempHome(t), link = home + "/.local/bin/hatchway", self = path.join(__dirname, "../bin/hatchway")
  fs.mkdirSync(path.dirname(link), { recursive: true })
  for (const [dir, id] of [["copy", "starbay.hatchway"], ["other", "someone.hatchway"]]) {
    fs.mkdirSync(`${home}/${dir}/bin`, { recursive: true })
    fs.writeFileSync(`${home}/${dir}/bin/hatchway`, "")
    fs.writeFileSync(`${home}/${dir}/manifest.json`, JSON.stringify({ id }))
  }
  fs.writeFileSync(home + "/tool", "")
  const install = () => { const r = hatchway("install"); assert.equal(r.status, 0, r.stderr); return r.stdout }
  const plugin = home + "/.config/omarchy/plugins/starbay.hatchway"
  const reset = (target) => {
    for (const old of [link, plugin]) fs.rmSync(old, { force: true })
    if (target) fs.symlinkSync(target, link)
  }
  for (const target of [null, home + "/copy/bin/hatchway", plugin + "/bin/hatchway", home + "/moved/bin/hatchway"]) {
    reset(target)
    if (target?.includes("moved")) fs.symlinkSync(home + "/moved", plugin)
    assert.match(install(), /^linked .*\/\.local\/bin\/hatchway$/m, target)
    assert.equal(fs.readlinkSync(link), fs.realpathSync(self), target)
  }
  const made = fs.lstatSync(link).ino
  install()
  assert.equal(fs.lstatSync(link).ino, made, "a link that is right stays as it is")
  for (const target of [home + "/other/bin/hatchway", home + "/tool", home + "/gone", home + "/unplugged/bin/hatchway"]) {
    reset(target)
    assert.match(install(), /^left your own /m, target)
    assert.equal(hatchway("uninstall", "--yes").status, 0)
    assert.equal(fs.readlinkSync(link), target)
  }
})

test("uninstall keeps the hotkey file when a linked Lua file can't be read", (t) => {
  const { home, setup, hatchway, written } = tempHome(t)
  assert.equal(setup().status, 0)
  fs.symlinkSync(home + "/missing.lua", home + "/.config/hypr/extra.lua")
  const result = hatchway("uninstall", "--yes")
  assert.ok(written())
  assert.match(result.stderr, /kept .*hatchway\.lua.*could not check/)
})

test("uninstalling keeps the hotkey file while something still loads it", (t) => {
  const load = 'require("hypr.hatchway")'
  const cases = {
    "a line of your own": ({ lua }) => fs.writeFileSync(lua, load + " -- launcher\n"),
    "another file": ({ lua, home }) => fs.writeFileSync(home + "/.config/hypr/bindings.lua", "pcall(require, 'hypr.hatchway')\n"),
    "a file that can't be replaced": ({ lua, home }) => {
      fs.mkdirSync(home + "/dotfiles")
      fs.renameSync(lua, home + "/dotfiles/hyprland.lua")
      fs.symlinkSync(home + "/dotfiles/hyprland.lua", lua)
      fs.chmodSync(home + "/dotfiles", 0o555)
    }
  }
  for (const [name, change] of Object.entries(cases)) {
    if (name.includes("replaced") && process.getuid() === 0) continue // Root can.
    const { home, setup, hatchway, written } = tempHome(t), lua = home + "/.config/hypr/hyprland.lua"
    assert.equal(setup().status, 0)
    change({ home, lua })
    const r = hatchway("uninstall", "--yes")
    if (fs.existsSync(home + "/dotfiles")) fs.chmodSync(home + "/dotfiles", 0o755)
    assert.ok(written(), name)
    assert.match(r.stderr, /^kept .*hatchway\.lua, because your config still loads it:\n.*\.lua:\d+:.*hypr\.hatchway/m, name)
    assert.doesNotMatch(r.stdout, /removed .*hatchway\.lua/, name)
  }
  // A comment loads nothing.
  const { home, setup, hatchway, written } = tempHome(t, "-- hypr.hatchway has my launcher\n")
  assert.equal(setup().status, 0)
  assert.equal(hatchway("uninstall", "--yes").status, 0)
  assert.equal(written(), false)
})

test("setup and install say so when they can't write", { skip: process.getuid() === 0 && "root can write anywhere" }, (t) => {
  const { home, setup, hatchway } = tempHome(t), hypr = home + "/.config/hypr", bin = home + "/.local/bin"
  fs.writeFileSync(home + "/bin/omarchy", '#!/bin/bash\necho "$@" >> "$HOME/asked"\n', { mode: 0o755 })
  fs.mkdirSync(bin, { recursive: true })
  for (const [path, mode, run] of [[bin, 0o555, () => hatchway("install")], [hypr, 0o555, setup], [hypr + "/hyprland.lua", 0o444, setup]]) {
    const before = fs.statSync(path).mode
    fs.chmodSync(path, mode)
    const r = run()
    fs.chmodSync(path, before)
    assert.equal(r.status, 1, path + r.stdout)
    assert.match(r.stderr, /^hatchway: could not (add|write) /m, path)
  }
  assert.equal(fs.existsSync(home + "/asked"), false)
})

// Loads Omarchy's binding files, the user's and then the generated one, the way
// hyprland.lua does, and returns what the launcher's submap binds: [keys, action, flags].
function submapBinds(t, omarchy, user) {
  const { home, file, setup } = tempHome(t, user)
  fs.writeFileSync(home + "/omarchy/default/hypr/bindings/media.lua", omarchy)
  fs.writeFileSync(file, setup("--print").stdout)
  fs.writeFileSync(home + "/run.lua", `
local binds, submap, calls, layer = {}, "", 0
hl = {
  dsp = setmetatable({}, { __index = function(_, name) return function(arg) return name .. ":" .. tostring(arg or "") end end }),
  bind = function(keys, action, options)
    local flags = {}
    for name, value in pairs(options or {}) do flags[#flags + 1] = name .. "=" .. tostring(value) end
    table.sort(flags)
    binds[#binds + 1] = { submap, keys, action, table.concat(flags, " ") }
    return { set_enabled = function() end }
  end,
  -- Like Hyprland's, it takes the chord out of every submap.
  unbind = function(keys) for i = #binds, 1, -1 do if binds[i][2] == keys then table.remove(binds, i) end end end,
  define_submap = function(name, fill) submap = name; fill(); submap = "" end,
  layer_rule = function(rule) layer = rule end,
  exec_cmd = function() calls = calls + 1 end,
}
o = { bind = function(keys, description, action, options)
  options = options or {}
  options.description = description
  hl.bind(keys, hl.dsp.exec_cmd(action), options)
end }
package.path = "${home}/.config/?.lua;${home}/omarchy/?.lua"
require("default.hypr.bindings.media")
require("hypr.bindings")
local own_hl, own_o, before = hl, o, calls
require("hypr.hatchway")
assert(layer and layer.match.namespace == "^hatchway$" and layer.no_anim, "Hatchway opens without animating the layer resize")
assert(layer.blur and layer.ignore_alpha == 0.3, "Glassy windows keep their blur")
assert(hl == own_hl and o == own_o, "the real hl and o are back")
assert(calls == before, "nothing but binds ran a second time")
for _, bind in ipairs(binds) do if bind[1] == "hatchway" then print(table.concat(bind, "\\t", 2)) end end
`)
  const r = spawnSync("lua", [home + "/run.lua"], { encoding: "utf8", env: { HOME: home, PATH: process.env.PATH } })
  assert.equal(r.status, 0, r.stderr)
  return r.stdout.split("\n").slice(0, -1).map((line) => line.split("\t"))
}

const wayOut = ["SUPER + ESCAPE", "submap:reset", ""]
const media = `o.bind("XF86AudioRaiseVolume", "Volume up", "volume-up", { locked = true, repeating = true })
o.bind("SUPER + K", "Keybindings", "keybindings")
o.bind("PRINT", "Screenshot", "screenshot")
o.bind("SUPER + CTRL + ALT + C", "Screenshot", "screenshot")
o.bind("XF86PowerOff", "Power menu", "power")
o.bind("switch:on:Lid Switch", nil, "lid-close", { locked = true })
hl.exec_cmd("once")
`

test("hardware keys keep working while the launcher is open, as you bound them", { skip: noLua }, (t) => {
  const user = `hl.unbind("PRINT")
o.bind("PRINT", "Mine", "my-screenshot")
hl.unbind("XF86PowerOff")
o.bind("XF86AudioMute", "Mine", "my-mute", { submap_universal = true })
`
  assert.deepEqual(submapBinds(t, media, user), [
    wayOut, ["XF86AudioRaiseVolume", "exec_cmd:volume-up", "locked=true repeating=true"], ["SUPER + CTRL + ALT + C", "exec_cmd:screenshot", ""], ["switch:on:Lid Switch", "exec_cmd:lid-close", "locked=true"], ["PRINT", "exec_cmd:my-screenshot", ""]
  ])
})

test("a screenshot key you replaced, switched off or named otherwise stays out", { skip: noLua }, (t) => {
  const user = `hl.unbind("CTRL + ALT + SUPER + C")
o.bind("SUPER + J", "Screenshots folder", "folder")
hl.bind("SUPER + F6", hl.dsp.exec_cmd("record"), { description = "Screen recording" }):set_enabled(false)
o.bind("SUPER + F7", "Screen recording", "record")
`
  assert.deepEqual(submapBinds(t, 'o.bind("SUPER + CTRL + ALT + C", "Screenshot", "screenshot")\n', user), [wayOut, ["SUPER + F7", "exec_cmd:record", ""]])
})

test("a binding file that fails the second time costs only its own keys", { skip: noLua }, (t) => {
  const failing = 'if loaded_once then error("changed") end\nloaded_once = true\n' + media
  assert.deepEqual(submapBinds(t, failing, 'o.bind("PRINT", "Mine", "my-screenshot")\n'), [wayOut, ["PRINT", "exec_cmd:my-screenshot", ""]])
})
