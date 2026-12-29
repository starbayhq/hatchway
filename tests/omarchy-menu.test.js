const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { execFileSync } = require("node:child_process")
const M = require("../core/OmarchyMenu.js")

const treeOf = (text, user = "{}") => M.buildTree(M.parse(text).items, M.parse(user).items)
const sample = `{
  // comment line
  "system": {"icon":"x","label":"System","aliases":["power-menu"]},
  "system.lock": {"icon":"l","label":"Lock","action":"omarchy-system-lock"},
  "system.suspend": {"label":"Suspend","when":"false","action":"systemctl suspend"},
  "style": {"label":"Style"},
  "style.font": {"label":"Font","provider":"fonts"},
  "link.to-style": {"label":"Go Style","target":"style"},
}`

test("reads JSONC, and an unreadable file yields no items and an error", () => {
  const { items, error } = M.parse(sample)
  assert.deepEqual([error, items.map((i) => i.kind)], ["", ["menu", "action", "action", "menu", "menu", "link"]])
  assert.deepEqual([M.parse("{nope").items, !!M.parse("{nope").error], [[], true])
})

test("removing an override restores the original menu and its order", () => {
  const defaults = M.parse(sample).items.map(Object.freeze)
  const overrides = M.parse('{"system.lock":{"action":"my-lock"}}').items
  const custom = M.buildTree(defaults, overrides)
  const restored = M.buildTree(defaults, [])
  assert.equal(custom.items["system.lock"].action, "my-lock")
  assert.equal(restored.items["system.lock"].action, "omarchy-system-lock")
  assert.deepEqual(restored.order, defaults.map((item) => item.id))
})

test("menu translations change only shipped text and leave custom commands and search terms alone", () => {
  const defaults = M.parse(sample).items.map(Object.freeze)
  const mine = M.parse(JSON.stringify({
    "system.lock": { action: "custom", searchTerms: ["privacy", 5, "step away"] },
    "system.suspend": { label: "Nap" }, "system.extra": { label: "Break", action: "custom" }
  })).items
  const tree = M.buildTree(defaults, mine, {
    system: { label: "Rechner", title: "Mein Rechner" },
    "system.lock": { label: "Sperren", action: "different", when: "false", description: "Schützen" },
    "system.suspend": { label: "Bereitschaft" }, "system.extra": { label: "Pause" }, style: { label: [1] }
  })
  const rows = M.candidates(tree)
  const lock = rows.find(c => c.menuId === "system.lock")
  assert.deepEqual([lock.title, lock.subtitle, lock.action, lock.keywords], ["Sperren", "Rechner", "custom", ["privacy", "step away", "Schützen"]])
  assert.equal(tree.items.system.title, "Mein Rechner")
  assert.equal(tree.items["system.lock"].when, "")
  assert.equal(tree.items["system.suspend"].englishLabel, undefined)
  assert.deepEqual(["system.suspend", "system.extra", "style"].map(id => tree.items[id].label), ["Nap", "Break", "Style"])
  assert.equal(M.buildTree(defaults, mine).items["system.lock"].label, "Lock")
})

test("your items change fields of Omarchy's and add new ones", () => {
  const tree = treeOf(sample, `{"system.lock":{"label":"Lock Screen"},"personal":{"label":"Personal"},"personal.notes":{"label":"Notes","action":"obsidian"}}`)
  assert.deepEqual([tree.items["system.lock"].label, tree.items["system.lock"].action], ["Lock Screen", "omarchy-system-lock"])
  assert.deepEqual([tree.children.root, tree.children.personal], [["system", "style", "link.to-style", "personal"], ["personal.notes"]])
})

test("the bar's panels fill in for what the menu lacks, and everyday words find its items", () => {
  const stock = M.parse('{"setup":{"label":"Setup"},"setup.wifi":{"label":"Theirs","action":"x"},"system.reboot":{"label":"Reboot","action":"y"},"update.hardware.wifi":{"label":"Wi-Fi","action":"z"}}').items
  const mine = M.parse('{"setup.power":{"label":"Mine","action":"w"},"system.reboot":{"action":"my-reboot"}}').items
  const all = M.candidates(M.buildTree(M.completed(stock, mine), mine), {}, {}), row = (id) => all.filter((c) => c.menuId === id)
  assert.deepEqual(["setup.wifi", "setup.power", "setup.audio"].map((id) => row(id).map((c) => c.title)), [["Theirs"], ["Mine"], ["Audio"]])
  assert.deepEqual([row("system.reboot")[0].keywords, row("system.reboot")[0].changed, row("setup.wifi")[0].changed], [["restart"], true, false])
  assert.deepEqual([row("update.hardware.wifi")[0].place, row("update.hardware.wifi")[0].keywords], ["Restart", ["Restart WiFi"]])
})

test("a parent cycle ends the path and a hidden ancestor still hides its actions", () => {
  const tree = treeOf('{"one":{"parent":"two"},"two":{"parent":"one"},"run":{"parent":"one","action":"x"}}')
  const rows = M.candidates(tree)
  assert.deepEqual(rows.map(c => c.menuId), ["one", "two", "run"])
  assert.deepEqual(rows[2].menuPath, ["two", "one"])
  assert.deepEqual(M.candidates(tree, { when: { two: false } }), [])
})

test("a menu without anything to show is hidden, and so is a link to it", () => {
  const tree = treeOf(`{"tools":{"label":"Tools"},"tools.deep":{"label":"Deep"},"tools.deep.gone":{"label":"Gone","action":"x","when":"false"},"to.tools":{"label":"To Tools","target":"tools"},
    "font":{"label":"Font","provider":"fonts"},"to.font":{"label":"To Font","target":"font"},"loop":{"label":"Loop"},"loop.again":{"label":"Again","target":"loop"}}`)
  const shown = (when) => M.candidates(tree, { when }, {}).map((c) => c.menuId)
  assert.deepEqual(shown({}), ["tools", "tools.deep", "tools.deep.gone", "to.tools", "font", "to.font"])
  assert.deepEqual(shown({ "tools.deep.gone": false }), ["font", "to.font"])
})

for (const [version, style] of [["4.0.0", "style"], ["4.5.0-rc2", "appearance"]]) test("the menu of Omarchy " + version, () => {
  const { items, error } = M.parse(fs.readFileSync(path.join(__dirname, "fixtures/omarchy-menu-v" + version + ".jsonc"), "utf8")), tree = M.buildTree(items, [])
  assert.equal(error, "")
  for (const id of ["apps", "system", style, "setup", "install", "remove", "update"]) assert.ok(tree.children.root.includes(id), id)
  const font = M.providerItems(tree, `${style}.font\tIosevka\tIosevka\n`)
  const row = (guards) => M.candidates(tree, guards, font).find((c) => c.id === `omarchy:${style}.font.iosevka`)
  assert.ok(row({}).checked)
  assert.deepEqual(row({}).menuPath, [style, style + ".font"])
  assert.equal(row({ when: { [style]: false } }), undefined, "a hidden menu hides all in it")
})

// The rows come from what is installed, so a name with a quote in it must stay a name.
test("a row a script listed sets its value literally", (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-kernels-"))
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }))
  fs.writeFileSync(dir + "/omarchy-kernel", '#!/bin/bash\ncase "$1" in\nget) echo linux-lts ;;\nlist) printf "linux\\nlinux-lts\\n" ;;\nset) printf "%s\\0" "$@" ;;\nesac\n', { mode: 0o755 })
  const env = { ...process.env, PATH: dir + ":" + process.env.PATH }, bash = (script) => execFileSync("bash", ["-c", script], { env, encoding: "utf8" })
  const tree = treeOf('{"update.kernel":{"label":"Kernel","provider":"kernels"}}')
  assert.deepEqual(M.providerItems(tree, bash(M.providerScript(tree)))["update.kernel"].map((r) => [r.label, r.isCurrent]), [["linux", false], ["linux-lts", true]])
  const value = `it's $(touch ${dir}/injected) \`id\``
  assert.equal(bash(M.providerItems(tree, "update.kernel\t" + value + "\t")["update.kernel"][0].action), "set\0" + value + "\0")
  assert.equal(fs.existsSync(dir + "/injected"), false)
})

test("ending the session, resetting a configuration and removing something ask first", () => {
  const ask = (menuId, kind) => M.confirmationFor({ menuId, title: "It", kind: kind || "omarchy-action" })
  for (const id of ["shutdown", "reboot", "firmware", "logout"]) assert.equal(ask("system." + id).destructive, true, id)
  assert.deepEqual(["update.config.tmux", "remove.development.javascript.node"].map((id) => ask(id).title), ["Reset It", "Remove It"])
  for (const id of ["system.lock", "setup.config.tmux", "remove.package", "constructor", ""]) assert.equal(ask(id), null, id)
  assert.equal(ask("remove.development.javascript", "omarchy-menu"), null)
})

test("search also asks before a custom reset or removal, even with an unrelated id", () => {
  const tree = treeOf('{"update":{},"update.config":{},"remove":{},"remove.apps":{},"other":{}}', JSON.stringify({
    resetEditor: { parent: "update.config", label: "Editor", action: "reset" },
    uninstall: { parent: "remove.apps", label: "Example", action: "remove" },
    "remove.apps.moved": { parent: "other", label: "Moved", action: "remove" },
    pick: { parent: "remove", label: "Pick", action: "pick" }
  }))
  const asks = M.candidates(tree).filter((c) => c.action).map((c) => M.confirmationFor(c)?.title)
  assert.deepEqual(asks, ["Reset Editor", "Remove Example", "Remove Moved", undefined])
})

const shell = process.env.OMARCHY_PATH || "/usr/share/omarchy"
test("the installed Omarchy's menu and its own conditions can be read", { skip: !fs.existsSync(shell + "/shell/plugins/menu/MenuModel.js") }, () => {
  const { items, error } = M.parse(fs.readFileSync(shell + "/default/omarchy/omarchy-menu.jsonc", "utf8"))
  assert.equal(error, "")
  assert.ok(items.length > 300, "only " + items.length)
  for (const { action } of M.completed([], []).filter((i) => i.id !== "trigger.activity")) assert.ok(fs.existsSync(shell + "/shell/plugins/panels/" + action.split("omarchy.")[1]), action)
  const script = require(shell + "/shell/plugins/menu/MenuModel.js").guardScript(treeOf(sample).items)
  assert.deepEqual(M.parseGuardOutput(execFileSync("bash", ["-c", script], { encoding: "utf8" })).when, { "system.suspend": false })
})
