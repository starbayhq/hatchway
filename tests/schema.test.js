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

test("config keeps known keys with allowed values and drops the rest", () => {
  assert.deepEqual(Schema.withConfigDefaults(null), Schema.configDefaults)
  const c = Schema.withConfigDefaults({ rootFilter: false, keepVisibleOnFocusLoss: "yes", workHoursPerDay: 0, clockFormat: "36h", clipboardDisabledApplications: ["a"], extra: 1 })
  assert.deepEqual([c.rootFilter, c.keepVisibleOnFocusLoss, c.workHoursPerDay, c.clockFormat, c.clipboardDisabledApplications, c.extra], [false, false, 8, "auto", ["a"], undefined])
})
