const test = require("node:test")
const assert = require("node:assert/strict")
const Schema = require("../core/Schema.js")

test("a new file starts empty, and an older one keeps everything it holds", () => {
  const { doc, problem } = Schema.read("", "settings")
  assert.deepEqual([doc.schemaVersion, doc.general, doc.commands, problem], [1, Schema.generalDefaults, {}, ""])
  assert.notEqual(doc.general, Schema.generalDefaults)
  const old = Schema.read('{"schemaVersion":1,"general":{"uiZoom":1.2},"extra":[1]}', "settings").doc
  assert.deepEqual([old.general.uiZoom, old.general.popToRootTimeout, old.commands, old.extra], [1.2, 90, {}, [1]])
})

test("a file that can't be read or is newer must not be written", () => {
  for (const text of ["{oops", "[1]", "null"]) assert.deepEqual([Schema.read(text, "frecency").doc, !!Schema.read(text, "frecency").problem], [null, true], text)
  const newer = Schema.read('{"schemaVersion":7,"items":{"a":1}}', "frecency")
  assert.deepEqual([newer.doc.items, !!newer.problem], [{ a: 1 }, true])
})

test("well-formed JSON with unusable rows never reaches a view or automatic pruning", () => {
  for (const [name, bad] of [
    ["settings", { commands: null }], ["settings", { commands: { app: null } }], ["settings", { general: null }],
    ["settings", { general: { uiZoom: "big" } }], ["settings", { general: { uiZoom: 100 } }],
    ["settings", { general: { windowMode: "typo" } }], ["settings", { general: { popToRootTimeout: -1 } }],
    ["frecency", { items: { app: { anchor: 1, searchTerms: [null] } } }],
    ["frecency", { items: { "file:/old": {} } }],
    ["frecency", { items: { "file:/old": null } }], ["frecency", { searchHistory: [42] }],
    ["emoji", { pinned: {} }], ["snippets", { snippets: [null] }], ["quicklinks", { quicklinks: [{ id: "1", title: "Link" }] }],
    ["quicklinks", { quicklinks: [{ id: "1", title: "Link", link: "https://example.org", tags: [null] }] }],
    ["calculator", { history: [{}] }], ["clipboard", { entries: {} }], ["clipboard", { schemaVersion: 7, entries: [null] }]
  ]) {
    const text = JSON.stringify(bad), result = Schema.read(text, name)
    assert.deepEqual([result.doc, !!result.problem], [null, true], name + ": " + text)
  }
})

test("deleting one entry must never target two rows with the same ID", () => {
  for (const [name, field, row] of [
    ["snippets", "snippets", (id) => ({ id, title: "Same", text: id })],
    ["quicklinks", "quicklinks", (id) => ({ id, title: "Same", link: "https://example.org/" + id })],
    ["calculator", "history", (id) => ({ id, query: id + "+1", result: "4", copy: "4", createdAt: 100 })],
    ["clipboard", "entries", (id) => ({ id, hash: id, type: "text", text: id, categories: ["text"], updatedAt: 100 })]
  ]) {
    const list = ["a", "b"].map(row)
    const read = () => Schema.read(JSON.stringify({ [field]: list }), name)
    assert.deepEqual(read().doc[field], list)
    list[1].id = list[0].id
    const bad = read()
    assert.deepEqual([bad.doc, bad.problem], [null, "has duplicate IDs"])
  }
})

test("creating another entry in the same millisecond skips existing IDs", () => {
  assert.equal(Schema.newId([{ id: "z" }, { id: "10" }], 35), "11")
  assert.equal(Schema.newId([{ id: "35" }, { id: "36" }], 35, 10), "37")
})

test("clipboard retention needs valid times and pin positions", () => {
  const history = require("../core/ClipboardHistory.js")
  const entry = history.add([], { type: "text", text: "note", hash: "a", bytes: 4 }, 100)[0]
  const load = (patch) => Schema.read(JSON.stringify({ entries: [{ ...entry, ...patch }] }), "clipboard")
  assert.equal(load({ pinned: 0 }).problem, "")
  assert.equal(load({ name: "Invoice" }).problem, "")
  assert.equal(load({ name: [] }).doc, null)
  for (const patch of [{ pinned: "0" }, { deletedAt: "yesterday" }, { restoredAt: "today" }, { updatedAt: null }]) assert.equal(load(patch).doc, null)
  const future = load({ categories: ["unknown"] }).doc.entries[0]
  assert.equal(history.sections([future], "", "all", 100, () => "")[0].rows[0].title, "note")
})

test("a file-backed clipboard image can have no text", () => {
  const history = require("../core/ClipboardHistory.js")
  const image = history.add([], { type: "image", hash: "a", bytes: 40, path: "/test/a.png" }, 100)[0]
  const read = (patch) => Schema.read(JSON.stringify({ entries: [{ ...image, ...patch }] }), "clipboard").doc
  for (const patch of [{}, { text: null }, { text: "" }]) {
    const entry = read(patch).entries[0]
    assert.equal(history.detail(entry).image, image.path)
    assert.equal(history.sections([entry], "image", "all", 100, () => "")[0].rows[0].title, "Image")
  }
  assert.equal(read({ type: "text" }), null)
  assert.equal(read({ path: "" }), null)
})

test("config keeps known keys with allowed values and drops the rest", () => {
  assert.deepEqual(Schema.withConfigDefaults(null), Schema.configDefaults)
  const c = Schema.withConfigDefaults({ rootFilter: false, keepVisibleOnFocusLoss: "yes", workHoursPerDay: 0, clockFormat: "36h", clipboardDisabledApplications: ["a"], extra: 1 })
  assert.deepEqual([c.rootFilter, c.keepVisibleOnFocusLoss, c.workHoursPerDay, c.clockFormat, c.clipboardDisabledApplications, c.extra], [false, false, 8, "auto", ["a"], undefined])
})
