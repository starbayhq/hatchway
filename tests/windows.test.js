const test = require("node:test")
const assert = require("node:assert/strict")
const Windows = require("../core/Windows.js")
const Keymap = require("../core/Keymap.js")

const client = (address, changes) => ({
  address, class: "browser", initialClass: "browser", title: "Documentation", pid: 75, mapped: true, workspace: { name: "2" }, ...changes
})

test("only a nonzero hexadecimal window address can be dispatched", () => {
  assert.equal(Windows.addressOf("0x00F"), "0xf")
  for (const invalid of [null, ["0x1"], "0x00", "0x", "1", "0x1,0x2", "0x1\n", "0x1 x"])
    assert.equal(Windows.addressOf(invalid), "")
})

test("an ambiguous address cannot be selected or closed twice", () => {
  const ambiguous = [client("0xaa"), client("0x0AA", { pid: 91 }), client("0xaa")]
  assert.equal(Windows.clients(ambiguous, {}), null)
  const list = Windows.clients([...ambiguous, null, { mapped: false }, client("0xbb")], { "0xbb": 3 })
  assert.deepEqual(list, [client("0xbb", { generation: 3 })])
  assert.deepEqual(Windows.clients([{ mapped: false }], {}), [])
  assert.equal(Windows.clients([null, client("0x0"), client("0xff", { title: [] })], {}), null)
  assert.equal(Windows.clients({}, {}), null)
})

test("only Hyprland special workspaces lose the workspace label", () => {
  for (const [name, expected] of [["special", "Scratchpad"], ["special:minimized", "Minimized"],
    ["special:notes", "Notes"], ["special-projects", "Workspace special-projects"], ["3", "Workspace 3"]]) {
    assert.equal(Windows.placeOf({ workspace: { name } }), expected)
  }
})

test("restore uses only an unambiguous Omarchy workspace on a minimized client", () => {
  const tag = "omarchy-minimized-from-"
  const minimized = client("0xaa", { workspace: { name: "special:minimized" }, tags: ["browser", tag + "12"] })
  const actions = Windows.actionsFor(minimized, "Browser", 1)
  assert.equal(Windows.minimizedFrom(minimized), "12")
  assert.equal(actions[0].title, "Restore Window Here")
  assert.equal(Keymap.enterAction(actions, 1).id, "open")
  assert.equal(Keymap.enterAction(actions, 2).id, "fullscreen")
  assert.equal(actions.find(a => a.id === "restore").title, "Restore to Workspace 12")
  assert.equal(Windows.minimizedFrom({ ...minimized, workspace: { name: "3" } }), "")
  for (const tags of [undefined, tag + "2", [tag + "0"], [tag + "-5"], [tag + "2,3"], [tag + "1\n"],
    [tag + "2147483648"], [tag + "4", tag + "5"], [[tag + "4"]]]) {
    const c = { ...minimized, tags }
    assert.equal(Windows.minimizedFrom(c), "")
    assert.equal(Windows.actionsFor(c, "Browser", 1).some(a => a.id === "restore"), false)
  }
})

test("window targets survive title and workspace changes but never a known replacement", () => {
  const original = client("0xaa", { stableId: "401" })
  const keys = [Windows.targetKey(original)]
  const moved = { ...original, title: "New tab", workspace: { name: "special:minimized" }, fullscreen: 2 }
  assert.deepEqual(Windows.targets([moved, client("0xbb")], keys), [moved])
  for (const change of [{ pid: 104 }, { stableId: "403" }, { generation: 1 }, { class: "other" }])
    assert.deepEqual(Windows.targets([{ ...original, ...change }], keys), [])
})
