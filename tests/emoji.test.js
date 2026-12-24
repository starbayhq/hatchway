const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const Emoji = require("../core/Emoji.js")
const Matcher = require("../core/Matcher.js")

const { groups, list } = Emoji.parse(fs.readFileSync(path.join(__dirname, "../data/emoji.json"), "utf8"))
const state = { pinned: [], recent: [], tone: "none", filter: "all" }

test("the bundled data has every emoji once, without skin tones or components", () => {
  assert.ok(list.length > 1800 && !groups.includes("Component"))
  assert.equal(new Set(list.map((e) => e.symbol)).size, list.length)
  assert.ok(!list.some((e) => /[\u{1F3FB}-\u{1F3FF}]/u.test(e.symbol)))
})

test("without text: pinned, recent, then the categories; a filter leaves one", () => {
  const sections = Emoji.sections(list, "", { ...state, pinned: ["🔥"], recent: ["🔥", "👍"] })
  assert.deepEqual(sections.slice(0, 3).map((s) => s.title), ["Pinned", "Recently Used", "Smileys & Emotion"])
  assert.deepEqual(sections[1].rows.map((r) => r.symbol), ["👍"])
  assert.deepEqual(Emoji.sections(list, "", { ...state, filter: "Flags" }).map((s) => s.title), ["Flags"])
})

test("a search that fits many shows the very name first, then what you use, then what most people use", () => {
  const some = list.filter((e) => /heart|^sun/.test(e.name)).map((e) => ({ ...e, words: ["heart", "sun"] }))
  const first = (query, recent = []) => Emoji.sections(some, query, { ...state, recent, hits: Matcher.hits(Emoji.searchEntries(some), query) })[0].rows[0].symbol
  assert.deepEqual([first("heart"), first("heart", ["💙"]), first("sun", ["🌞"])], ["❤️", "💙", "☀️"])
})

test("an everyday word finds the emoji people mean by it", () => {
  const first = (query) => Emoji.sections(list, query, { ...state, hits: Matcher.hits(Emoji.searchEntries(list), query) })[0].rows[0].symbol
  const words = { congrats: "🎉", "thank you": "🙏", lol: "😂", idk: "🤷", hi: "👋", car: "🚗", home: "🏠", usa: "🇺🇸" }
  for (const word in words) assert.equal(first(word), words[word], word)
})

test("your skin tone goes where an emoji takes one, and the row stays the same", () => {
  assert.deepEqual([["👋", "medium"], ["🖐️", "dark"], ["🏃‍♂️", "light"]].map(([symbol, tone]) => Emoji.applyTone(symbol, tone)), ["👋🏽", "🖐🏿", "🏃🏻‍♂️"])
  const rows = Emoji.sections(list, "", { ...state, tone: "dark" }).flatMap((s) => s.rows)
  assert.deepEqual(["emoji:👋", "emoji:😀"].map((id) => rows.find((r) => r.id === id).symbol), ["👋🏿", "😀"])
})
