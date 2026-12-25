const test = require("node:test")
const assert = require("node:assert/strict")
const C = require("../core/ClipboardHistory.js")

const DAY = 86400000
const now = new Date(2026, 10, 4, 15, 0).getTime()
const text = (t) => ({ type: "text", text: t, hash: t, bytes: t.length, source: { name: "Ghostty", appId: "com.mitchellh.ghostty" } })

test("tells links, colors and files from text", () => {
  for (const [t, want] of [["hello world", ["text"]], ["see https://x.org", ["text"]], ["https://omarchy.org/x?y=1", ["link"]], ["mailto:a@b.co", ["link", "email"]],
    ["#1e1e2e", ["color"]], ["rgb(255, 0, 10)", ["color"]], ["file:///home/u/a%20b.png", ["file", "image"]], ["file:///a\nfile:///b", ["file"]]])
    assert.deepEqual(C.categorize(text(t)), want, t)
  assert.deepEqual(C.filePaths("file:///home/u/a%20b.png"), ["/home/u/a b.png"])
  assert.deepEqual(["#1e1e2ecc", "rgba(1, 2, 3, 50%)"].map(C.colorHex), ["#cc1e1e2e", "#80010203"], "Qt wants the alpha first")
})

test("a second copy counts and moves up; what the launcher copies itself doesn't count", () => {
  let list = C.add([], text("a"), now - 2000)
  list = C.add(list, text("b"), now - 1000)
  list = C.add(list, { ...text("a"), mime: "text/uri-list" }, now)
  assert.deepEqual(list.map((e) => [e.id, e.copyCount, e.mime]), [["a", 2, "text/uri-list"], ["b", 1, undefined]])
  list = C.add(list, { ...text("b"), source: { name: "Firefox", appId: "firefox" } }, now + 1, true)
  assert.deepEqual([list[0].id, list[0].copyCount, list[0].source.name], ["b", 1, "Ghostty"])
})

test("old copies go, but never a pinned one or a file another copy still needs", () => {
  const old = { ...C.add([], text("old"), now - 8 * DAY)[0], path: "/c/old.txt" }
  const pinned = { ...old, id: "p", hash: "p", pinned: 0, path: "/c/shared.png" }
  const fresh = { ...C.add([], text("new"), now)[0], path: "/c/shared.png" }
  const { entries, removed } = C.prune([fresh, old, pinned], now, "P1W")
  assert.deepEqual(entries.map((e) => e.id), ["new", "p"])
  assert.deepEqual(C.orphanedPaths(removed, entries), ["/c/old.txt"])
  assert.equal(C.prune([old], now, "unlimited").entries.length, 1)
  const many = Array.from({ length: C.MAX_ENTRIES + 5 }, (_, i) => ({ ...fresh, id: String(i) }))
  assert.equal(C.prune(many, now, "unlimited").entries.length, C.MAX_ENTRIES)
})

test("a deleted copy is out of sight and can come back for a minute, file and all", () => {
  const list = C.add(C.add([], text("a"), now - 2000), text("b"), now - 1000).map((e) => ({ ...e, path: "/c/" + e.id }))
  const gone = C.setDeleted(C.setPinned(list, "a", true), "a", now), ids = (entries) => entries.map((e) => e.id)
  assert.deepEqual(C.sections(gone, "", "all", now, () => "").map((s) => s.title), ["Today"])
  assert.deepEqual(ids(C.prune(gone, now + 59000, "P1W").entries), ["b", "a"])
  const back = C.setDeleted(gone, "a", null)
  assert.deepEqual([ids(C.prune(back, now + 61000, "P1W").entries), C.sections(back, "", "all", now, () => "")[0].title], [["b", "a"], "Pinned"])
  const { entries, removed } = C.prune(gone, now + 61000, "P1W")
  assert.deepEqual([ids(entries), C.orphanedPaths(removed, entries)], [["b"], ["/c/a"]])
  assert.throws(() => C.setDeleted(entries, "a", null), /gone/)
  const again = C.add(gone, text("a"), now + 1)
  assert.deepEqual([ids(again), again[0].copyCount, again[0].pinned, again[0].deletedAt], [["a", "b"], 1, null, undefined], "copied again, it starts over")
})

test("pinned copies first, then by day, narrowed by type, text or app", () => {
  let list = C.add([], text("yesterday note"), now - DAY)
  list = C.add(list, text("https://a.org"), now - 60000)
  list = C.setPinned(C.add(list, text("today note"), now), "https://a.org", true)
  const see = (query, filter) => C.sections(list, query, filter, now, () => "").map((s) => [s.title, s.rows.map((r) => r.id)])
  assert.deepEqual(see("", "all"), [["Pinned", ["clipboard:https://a.org"]], ["Today", ["clipboard:today note"]], ["Yesterday", ["clipboard:yesterday note"]]])
  assert.deepEqual([see("", "link").length, see("NOTE", "all").length, see("ghostty", "all").length], [1, 2, 3])
  assert.deepEqual([see("A.ORG", "all").length, see("a.o.g", "all"), see("(", "all")], [1, [], []], "what you type is no pattern")
})

test("the details count the words of a text, not those of a file's address", () => {
  const labels = (t) => C.detail(C.add([], text(t), now)[0]).info.map((r) => r.label).filter((l) => l === "Characters" || l === "Words")
  assert.deepEqual([labels("two words"), labels("file:///home/u/a%20b.png")], [["Characters", "Words"], []])
})

test("an app turned off in the settings is known by any spelling of its id", () => {
  assert.ok(C.isDisabledSource({ appId: "org.keepassxc.KeePassXC" }, ["org.keepassxc.keepassxc"]))
  assert.ok(!C.isDisabledSource(null, ["x"]))
})
