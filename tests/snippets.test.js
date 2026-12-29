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

test("only a clipboard placeholder needs the clipboard", () => {
  assert.equal(Snippets.needsClipboard("Copy: {clipboard }"), true)
  assert.equal(Snippets.needsClipboard('{argument default="{clipboard}"} {clipboard offset=1}'), false)
})

test("renaming a snippet keeps its fields, but replacing the template invalidates them", () => {
  const source = { id: "one", title: "Greeting", text: "Hello {argument}" }
  const first = Snippets.candidates([source], [], 1)
  const renamed = Snippets.candidates([{ ...source, title: "Salutation" }], first, 2)
  assert.equal(renamed[0].title, "Salutation")
  assert.equal(renamed[0].targetKey, first[0].targetKey)
  assert.equal(renamed[0].arguments, first[0].arguments)
  const changed = Snippets.candidates([{ ...source, text: "Bye {argument}" }], renamed, 3)
  assert.notEqual(changed[0].targetKey, first[0].targetKey)
  assert.deepEqual(changed[0].arguments, first[0].arguments)
})

test("title matches stay first and sorting never rereads a snippet's text", () => {
  let reads = 0
  const row = (title, text, frecency) => ({ title, frecency, snippet: { get text() { reads++; return text } } })
  const rows = [row("Invoice", "blue", 4), row("Blue invoice", "", 1), row("A", "BLUE invoice", 4),
    row("B", "invoice", 9), row("C", "Invoice\nBlue", 5)]
  const result = Snippets.sections(rows, " INVOICE  blue ")[0].rows
  assert.deepEqual(result.map((r) => r.title), ["Blue invoice", "C", "A", "Invoice"])
  assert.equal(reads, 4)
})

test("a save in the editor keeps the lines, and a half-written file wipes nothing", () => {
  assert.equal(Snippets.edited("old", "one\n\ntwo\n"), "one\n\ntwo")
  assert.equal(Snippets.edited("old", ""), "old")
  assert.equal(Snippets.edited("old", "\n"), "old")
})
