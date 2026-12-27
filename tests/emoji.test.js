const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const Emoji = require("../core/Emoji.js")
const Matcher = require("../core/Matcher.js")
const Rows = require("../core/Rows.js")

const { groups, list } = Emoji.parse(fs.readFileSync(path.join(__dirname, "../data/emoji.json"), "utf8"))
const state = { pinned: [], recent: [], tone: "none", filter: "all" }

test("the bundled data has every emoji once, without skin tones or components", () => {
  assert.ok(list.length > 1800 && !groups.includes("Component"))
  assert.equal(new Set(list.map((e) => e.id)).size, list.length)
  assert.ok(!list.some((e) => /[\u{1F3FB}-\u{1F3FF}]/u.test(e.id)))
})

test("without text: pinned, recent, then the categories; a filter leaves one", () => {
  const sections = Emoji.sections(list, "", { ...state, pinned: ["🔥"], recent: ["🔥", "👍"] })
  assert.deepEqual(sections.slice(0, 3).map((s) => s.title), ["Pinned", "Recently Used", "Smileys & Emotion"])
  assert.deepEqual(sections[1].rows.map((r) => r.symbol), ["👍"])
  assert.deepEqual(Emoji.sections(list, "", { ...state, filter: "Flags" }).map((s) => s.title), ["Flags"])
})

test("moving a pin swaps visible neighbors by base symbol and rejects a stale action", () => {
  const pinned = ["👋", "missing", "🌱", "💙"], positions = Emoji.positions(list)
  const moves = (symbol) => {
    const row = Emoji.candidate(list[positions[symbol]], "medium", pinned)
    return Emoji.actionsFor(row, "medium", pinned, positions).filter(a => a.id.startsWith("pin-")).map(a => a.id)
  }
  assert.deepEqual(moves("🔥"), [])
  assert.deepEqual(moves("🌱"), ["pin-earlier:👋", "pin-later:💙"])
  assert.deepEqual(moves("💙"), ["pin-earlier:🌱"])
  const later = moves("👋")
  assert.deepEqual(later, ["pin-later:🌱"])
  Emoji.movePin(pinned, positions, "👋", later[0])
  assert.deepEqual(pinned, ["🌱", "missing", "👋", "💙"])
  assert.throws(() => Emoji.movePin(pinned, positions, "👋", later[0]), /changed/)
  Emoji.movePin(pinned, positions, "👋", moves("👋")[0])
  assert.deepEqual(pinned, ["👋", "missing", "🌱", "💙"])
})

test("the grid keeps only tile data while lookups and search still return full names", () => {
  const { list } = Emoji.parse(JSON.stringify({ groups: ["People"], emoji: [
    ["👋", "waving hand", 0, 1, "bye hello wave"], ["🤷", "person shrugging", 0, 1, "doubt"]
  ] }))
  const options = { ...state, pinned: ["👋"], recent: ["🤷"], tone: "medium" }
  const grid = Emoji.sections(list, "", { ...options, grid: true })
  const rows = Rows.layout(grid, { layout: "grid", columns: Emoji.COLUMNS })
  assert.deepEqual(JSON.parse(rows.at(-1).cellsJson), [
    { id: "emoji:👋", symbol: "👋🏽" }, { id: "emoji:🤷", symbol: "🤷🏽" }
  ])
  assert.equal(Emoji.candidate(list[0], options.tone, options.pinned).title, "Waving Hand")
  const search = Emoji.sections(list, "wave", { ...options, hits: Matcher.hits(list, "wave") })
  assert.deepEqual(search[0].rows[0], {
    id: "emoji:👋", type: "emoji", kind: "emoji", title: "Waving Hand", subtitle: "People",
    glyph: "👋🏽", symbol: "👋🏽", pinned: true
  })
})

test("indexed emoji keep Unicode order on ties and skip symbols absent from this list", () => {
  const some = ["🌵", "🪴", "🌱", "💙", "😂"].map((symbol) => list.find((e) => e.id === symbol))
  const positions = Emoji.positions(some)
  const hits = Object.fromEntries(["🪴", "👋", "🌱", "😂", "🌵", "💙"].map((s) => [s, { title: 4000000, keyword: 0 }]))
  const options = { ...state, positions, hits, recent: ["💙", "👋"], pinned: ["👋", "🌱"] }
  const search = (filter) => Emoji.sections(some, "x", { ...options, filter })[0].rows.map((r) => r.symbol)
  assert.deepEqual(search("all"), ["💙", "😂", "🌵", "🪴", "🌱"])
  assert.deepEqual(search(some[0].group), ["🌵", "🪴", "🌱"])
  assert.deepEqual(Emoji.sections(some, " ", options).slice(0, 2).map((s) => s.rows.map((r) => r.symbol)), [["🌱"], ["💙"]])
})

test("a search that fits many shows the very name first, then what you use, then what most people use", () => {
  const some = list.filter((e) => /heart|^sun/.test(e.title)).map((e) => ({ ...e, keywords: "heart sun" }))
  const first = (query, recent = []) => Emoji.sections(some, query, { ...state, recent, hits: Matcher.hits(some, query) })[0].rows[0].symbol
  assert.deepEqual([first("heart"), first("heart", ["💙"]), first("sun", ["🌞"])], ["❤️", "💙", "☀️"])
})

test("an everyday word finds the emoji people mean by it", () => {
  const first = (query) => Emoji.sections(list, query, { ...state, hits: Matcher.hits(list, query) })[0].rows[0].symbol
  const words = { congrats: "🎉", "thank you": "🙏", lol: "😂", idk: "🤷", hi: "👋", car: "🚗", home: "🏠", usa: "🇺🇸" }
  for (const word in words) assert.equal(first(word), words[word], word)
})

test("joined keywords score like individual words and stay readable in About", () => {
  const { list } = Emoji.parse(JSON.stringify({ emoji: [["👋", "waving hand", 0, 1, "bye hello wave"]] }))
  const separate = [{ id: "👋", title: "waving hand", keywords: ["bye", "hello", "wave"] }]
  for (const q of ["hello", "wav", "wave bye", "hand hello", "waving hand", "helo"])
    assert.deepEqual(Matcher.hits(list, q), Matcher.hits(separate, q), q)
  const row = Emoji.candidate(list[0], "medium", [])
  assert.equal(row.title, "Waving Hand")
  assert.equal(Emoji.aboutFor(row, list[0]).find((r) => r.label === "Keywords").value, "bye, hello, wave")
})

test("your skin tone goes where an emoji takes one, and the row stays the same", () => {
  assert.equal(Emoji.applyTone("✌️", "medium"), "✌🏽")
  assert.equal(Emoji.applyTone("🧑‍💻", "medium"), "🧑🏽‍💻")
  assert.deepEqual([["👋", "medium"], ["🖐️", "dark"], ["🏃‍♂️", "light"]].map(([symbol, tone]) => Emoji.applyTone(symbol, tone)), ["👋🏽", "🖐🏿", "🏃🏻‍♂️"])
  const rows = Emoji.sections(list, "", { ...state, tone: "dark" }).flatMap((s) => s.rows)
  assert.deepEqual(["emoji:👋", "emoji:😀"].map((id) => rows.find((r) => r.id === id).symbol), ["👋🏿", "😀"])
})
