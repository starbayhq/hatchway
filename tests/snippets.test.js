const test = require("node:test")
const assert = require("node:assert/strict")
const Snippets = require("../core/Snippets.js")

const ctx = {
  now: new Date(2026, 0, 31, 23, 30), clock: "HH:mm", clipboard: " a b ", values: { name: "Ada" },
  formatDate: (d, format) => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()} ${d.getHours()}:${d.getMinutes()} as ${format}`
}

test("placeholders are filled in, and every other brace is left alone", () => {
  for (const [text, want] of [
    ["Dear {argument name=\"name\"},{cursor} {argument name=\"tone\" default=\"hi\"}", "Dear Ada, hi"],
    ["{clipboard}", " a b "],
    ["{date}", "2026-1-31 23:30 as d MMM yyyy"],
    ["{date format=\"EEEE d 'at' h a\" offset=\"+1M\"}", "2026-2-28 23:30 as dddd d 'at' h AP"],
    ["{time offset=\"+1h -10m\"}", "2026-2-1 0:20 as HH:mm"],
    ["const { date } = x; {} {foo} {date bogus=1} {clipboard offset=1} {date | nope}", "const { date } = x; {} {foo} {date bogus=1} {clipboard offset=1} {date | nope}"]
  ]) assert.equal(Snippets.expand(text, ctx), want, text)
  assert.deepEqual(Snippets.argumentsOf("{argument name=\"a\"} {argument name=\"b\" default=\"x\"} {argument name=\"a\"}").map((a) => [a.placeholder, a.required]), [["A", true], ["B: x", false]])
})

test("a save in the editor keeps the lines, and a half-written file wipes nothing", () => {
  assert.equal(Snippets.edited("old", "one\n\ntwo\n"), "one\n\ntwo")
  assert.equal(Snippets.edited("old", ""), "old")
  assert.equal(Snippets.edited("old", "\n"), "old")
})
