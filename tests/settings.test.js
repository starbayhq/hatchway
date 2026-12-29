const test = require("node:test")
const assert = require("node:assert/strict")
const Schema = require("../core/Schema.js")
const S = require("../core/Settings.js")
const { currencyNames } = require("../core/Calculator.js")

test("root shortcuts recognise exact settings and leave unrelated searches alone", () => {
  for (const s of S.SETTINGS) {
    assert.equal(S.shortcut(s.title), s.key)
    assert.equal(S.shortcut(s.section + " settings"), s.section)
  }
  assert.equal(S.shortcut("Settings   clipboard"), "Clipboard History")
  assert.equal(S.shortcut("file settings"), "File Search")
  assert.equal(S.shortcut("Logbook setup"), "logbookUrl")
  for (const q of ["clipboard", "network", "settings", "constructor", "logbook settings for tomorrow"])
    assert.ok(!S.shortcut(q))
})

test("every key of config.json can be changed, and every choice it allows is offered", () => {
  assert.deepEqual(S.SETTINGS.filter((s) => !s.general).map((s) => s.key).sort(), Object.keys(Schema.configDefaults).sort())
  for (const [key, values] of Object.entries({ ...Schema.configChoices, ...Schema.generalChoices })) assert.deepEqual(S.find(key).values, values, key)
  const defaults = { ...Schema.configDefaults, ...Schema.generalDefaults }
  for (const s of S.SETTINGS) {
    assert.notEqual(defaults[s.key], undefined, s.key)
    if (s.values) assert.ok(s.values.includes(defaults[s.key]), s.key)
    if (s.titles) assert.deepEqual(Object.keys(s.titles), s.values.map(String), s.key)
  }
})

test("Logbook is opt-in and only takes an origin the browser can use for sharing", () => {
  const key = "logbookUrl", typed = (text) => S.typed(S.find(key), "", text)
  assert.equal(Schema.configDefaults[key], "")
  for (const suffix of ["/", "/log", "/log/", "/log?small"])
    assert.equal(typed("  https://notes.example.test:8443" + suffix + " "), "https://notes.example.test:8443")
  for (const good of ["", "https://notes.example.test:9443/", "http://localhost", "http://127.0.0.1:8000", "http://[::1]:65535"])
    assert.ok(Schema.validConfigValue(key, good), good)
  for (const bad of ["/", "https://host//", "http://notes.example.test", "http://localhost.example.test", "https://user@host",
    "https://host/entry", "https://host?key=x", "https://host#log", "https://host:0", "https://host:65536", "file:///notes",
    "https://host/note/log", "https://host/log?key=x", "https://a..b", "https://notes test", "https://host\\@elsewhere"])
    assert.equal(Schema.validConfigValue(key, typed(bad)), false, bad)
})

test("a choice marks the current value, even one set by hand", () => {
  const checked = (value) => S.optionSections(S.find("popToRootTimeout"), value, {}, [])[0].rows.filter((r) => r.checked).map((r) => r.title)
  assert.deepEqual([checked(90), checked(45)], [["After 90 Seconds"], ["After 45 Seconds"]])
})

test("your currency is any the calculator knows", () => {
  S.addCurrencies(currencyNames())
  const rows = S.optionSections(S.find("currency"), "INR", {}, [])[0].rows
  assert.deepEqual([rows.length > 140, rows[0].title, rows.filter((r) => r.checked).map((r) => r.title)], [true, "Local Currency", ["Indian Rupee (INR)"]])
  assert.deepEqual(["auto", "INR", "inr", "rupee", 1].map((value) => Schema.validConfigValue("currency", value)), [true, true, false, false, false])
})

test("typed values are checked and tidied", () => {
  const typed = (key, value, text, old) => S.typed(S.find(key), value, text, old)
  assert.equal(typed("workHoursPerDay", 8, " 7,5 "), 7.5)
  for (const bad of ["", "x", "0", "25", "Infinity"]) assert.throws(() => typed("workHoursPerDay", 8, bad), /Type a number from 1 to 24/)
  assert.deepEqual(typed("fileSearchScopes", ["~"], "~/Work/"), ["~", "~/Work"])
  assert.deepEqual(typed("fileSearchScopes", ["~"], "/", "~"), ["/"])
  assert.throws(() => typed("fileSearchScopes", ["~", "/srv"], "/srv/"), /already in the list/)
  assert.deepEqual(typed("fileSearchIgnorePatterns", ["a", "b", "c"], "x", "b"), ["a", "x", "c"])
  assert.deepEqual(typed("fileSearchIgnorePatterns", ["a", "b"], " ", "b"), ["a"])
  assert.throws(() => typed("workHoursPerDay", 7, "9", 8), /setting changed/)
  assert.throws(() => typed("logbookUrl", "https://new.example.test", "https://draft.example.test", ""), /setting changed/)
  assert.throws(() => typed("fileSearchScopes", ["~/Other"], "~/Draft", "~"), /setting changed/)
  assert.deepEqual(typed("fileSearchScopes", ["~/Other", "~"], "~/Draft", "~"), ["~/Other", "~/Draft"])
})

test("only keeping copies for less time deletes some", () => {
  assert.deepEqual([["P1M", "P1W"], ["unlimited", "P1Y"], ["P1W", "P1W"], ["P1W", "unlimited"]].map(([from, to]) => S.dropsCopies(from, to)), [true, true, false, false])
})
