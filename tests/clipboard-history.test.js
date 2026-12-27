const test = require("node:test")
const assert = require("node:assert/strict")
const C = require("../core/ClipboardHistory.js")
const Web = require("../core/Web.js")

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

test("only complete text and links offer a draft or quicklink, with Paste still first", () => {
  const actions = (copy, id) => C.actionsFor(C.add([], copy, now)[0], "App", id, "", Web).map(a => a.id)
  for (const copy of [text("a note"), text("https://example.org")]) {
    const list = actions(copy, "draft")
    assert.equal(list[0], "paste")
    assert.ok(list.includes("draft"))
    assert.deepEqual(list.filter(id => id !== "draft"), actions(copy))
  }
  for (const copy of [text("file:///tmp/example"), { ...text("https://example.org"), path: "/long" }, { type: "image", path: "/image" }])
    assert.ok(!actions(copy, "draft").some(id => id === "draft" || id === "save-quicklink"))
  for (const link of ["https://example.org", "localhost:8080/docs"]) assert.ok(actions(text(link)).includes("save-quicklink"))
  for (const other of ["readme.md", "a note", "https://x:99999", "javascript:alert(1)"]) assert.ok(!actions(text(other)).includes("save-quicklink"))
})

test("a second copy counts and moves up; what the launcher copies itself doesn't count", () => {
  let list = C.add([], text("a"), now - 2000)
  list = C.add(list, text("b"), now - 1000)
  list = C.add(list, { ...text("a"), mime: "text/uri-list" }, now)
  assert.deepEqual(list.map((e) => [e.id, e.copyCount, e.mime]), [["a", 2, "text/uri-list"], ["b", 1, undefined]])
  list = C.add(list, { ...text("b"), source: { name: "Firefox", appId: "firefox" } }, now + 1, true)
  assert.deepEqual([list[0].id, list[0].copyCount, list[0].source.name], ["b", 1, "Ghostty"])
})

test("a new copy replaces the old file reference without losing the pin", () => {
  const copy = { ...text("preview"), bytes: 9000, path: "/old/copy.txt" }
  const pinned = C.setPinned(C.add([], copy, now), copy.hash, true)
  const next = C.add(pinned, { ...copy, path: "/new/copy.txt" }, now + 1)
  assert.deepEqual([next[0].path, next[0].pinned, next[0].copyCount], ["/new/copy.txt", 0, 2])
  assert.deepEqual(C.orphanedPaths(pinned, next), ["/old/copy.txt"])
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

test("unpin and Undo keep a copy that would immediately expire or fall out of history", () => {
  const old = C.setPinned(C.add([], text("old"), now - 8 * DAY), "old", true)
  const unpinned = C.prune(C.setPinned(old, "old", false), now, "P1W", "old").entries
  assert.equal(unpinned.length, 1)
  assert.equal(unpinned[0].updatedAt, now - 8 * DAY, "last copied still tells the truth")
  assert.equal(C.prune(unpinned, now + DAY, "P1W").entries.length, 1)
  assert.equal(C.prune(unpinned, now + 8 * DAY, "P1W").entries.length, 0)

  const deleted = C.setDeleted(C.add([], text("last"), now - 1000), "last", now)
  const full = Array.from({ length: C.MAX_ENTRIES }, (_, i) => ({ ...deleted[0], id: String(i), deletedAt: null }))
  const undo = C.setDeleted(full.concat(deleted), "last", null)
  const restored = C.prune(undo, now + 1, "unlimited", "last")
  assert.equal(restored.entries.length, C.MAX_ENTRIES)
  assert.deepEqual(restored.removed.map((e) => e.id), [String(C.MAX_ENTRIES - 1)])
  assert.ok(C.prune(restored.entries, now + 2, "unlimited").entries.some((e) => e.id === "last"))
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

test("cleanup follows the earliest Undo deadline across edits", () => {
  const entries = C.add(C.add([], text("a"), now), text("b"), now + 1)
  const both = C.setDeleted(C.setDeleted(entries, "a", now), "b", now + 5000)
  assert.equal(C.nextDeletion(entries), Infinity)
  assert.equal(C.nextDeletion(both), now + 60000)
  assert.deepEqual(C.prune(both, now + 59999, "P1W").removed, [])
  const left = C.prune(both, now + 60000, "P1W").entries
  assert.equal(C.nextDeletion(left), now + 65000)
  assert.equal(C.nextDeletion(C.setDeleted(both, "a", null)), now + 65000)
  assert.equal(C.nextDeletion(C.add(left, text("b"), now + 60001)), Infinity)
})

test("pinned copies first, then by day, narrowed by type, text or app", () => {
  let list = C.add([], text("yesterday note"), now - DAY)
  list = C.add(list, text("https://a.org"), now - 60000)
  list = C.setPinned(C.add(list, text("today note"), now), "https://a.org", true)
  const see = (query, filter) => C.sections(list, query, filter, now, () => "").map((s) => [s.title, s.rows.map((r) => r.id)])
  assert.deepEqual(see("", "all"), [["Pinned", ["clipboard:https://a.org"]], ["Today", ["clipboard:today note"]], ["Yesterday", ["clipboard:yesterday note"]]])
  assert.deepEqual([see("", "link").length, see("NOTE", "all").length, see("ghostty", "all").length], [1, 2, 3])
  assert.deepEqual([see("A.ORG", "all").length, see("a.o.g", "all"), see("(", "all")], [1, [], []], "what you type is no pattern")
  list = C.setPinned(list, "today note", true)
  assert.deepEqual(see("", "pinned"), [["Pinned", ["clipboard:https://a.org", "clipboard:today note"]]])
  assert.deepEqual(see("note", "pinned"), [["Pinned", ["clipboard:today note"]]])
  assert.deepEqual(see("yesterday", "pinned"), [])
})

test("a literal phrase can cross from the end of the searchable text into the app name", () => {
  let entries = C.add([], text("Alpha (notes)".padStart(8192, "x") + "outside"), now)
  entries = C.add(entries, { type: "image", hash: "pic", source: { name: "Image Viewer" } }, now)
  const find = (query) => C.sections(entries, query, "all", now, () => "").flatMap((s) => s.rows.map((r) => r.title))
  assert.equal(find("alpha (notes) GHOST").length, 1)
  assert.deepEqual(find("outside"), [])
  assert.deepEqual(find("notes)Ghost"), [])
  assert.deepEqual(find("image Image Viewer"), ["Image"])
})

test("narrowing a search keeps the same rows through edits, filter changes and midnight", () => {
  let entries = C.add([], text("Alpha (notes)"), now)
  entries = C.add(entries, text("https://alpha.org"), now - DAY)
  entries = C.setPinned(C.add(entries, text("Beta"), now), "Beta", true)
  const cache = { entries, titles: [] }
  function compare(query, filter = "all", time = now) {
    const args = [entries, query, filter, time, (at, t) => String(t - at)]
    assert.deepEqual(C.sections(...args, cache), C.sections(...args), query)
  }
  for (const q of ["a", "al", "alpha", "alpha (", "alpha (n", "alpha (none", "alpha", "Al", "", "ghost", "ghostty"]) compare(q)
  compare("al", "link")
  compare("al", "pinned")
  compare("alp", "all")
  compare("alpha", "all", now + DAY)
  compare("alpha.org Gh")
  entries = C.add(entries, text("alpha.org Ghost"), now)
  compare("alpha.org Gho")
})

test("history edits leave the previous save intact", () => {
  const entries = C.add(C.add([], text("first"), now - DAY), text("second"), now)
  const before = structuredClone(entries)
  C.setPinned(entries, "first", true)
  C.setDeleted(entries, "second", now)
  C.add(entries, text("first"), now)
  C.prune(entries, now + 10 * DAY, "P1D", "first")
  assert.deepEqual(entries, before)
})

test("file lists count nonempty lines and keep the decoded names in the detail pane", () => {
  const first = "file:///tmp/a%20b.txt", both = first + "\r\n \r\nfile://localhost/tmp/c.txt\r\n"
  const entry = C.add([], text(both), now)[0]
  const title = (e) => C.sections([e], "", "file", now, () => "")[0].rows[0].title
  assert.equal(title(entry), "2 Files")
  assert.equal(title({ ...entry, path: "/history/files.txt" }), "Files")
  assert.equal(title({ ...entry, text: first + "\r\n" }), "a b.txt")
  assert.equal(C.detail(entry).text, "/tmp/a b.txt\n/tmp/c.txt")
  const actions = (e) => C.actionsFor(e, "App").map(a => a.title)
  assert.deepEqual(actions(entry).slice(0, 4), ["Paste to App", "Copy to Clipboard", "Open File", "Copy File Paths"])
  assert.ok(actions({ ...entry, text: first + "\r\n" }).includes("Copy File Path"))
  assert.ok(!actions(C.add([], text("file://remote/tmp/a"), now)[0]).includes("Copy File Path"))
})

test("the details count the words of a text, not those of a file's address", () => {
  const labels = (t) => C.detail(C.add([], text(t), now)[0]).info.map((r) => r.label).filter((l) => l === "Characters" || l === "Words")
  assert.deepEqual([labels("two words"), labels("file:///home/u/a%20b.png")], [["Characters", "Words"], []])
})

test("an app turned off in the settings is known by any spelling of its id", () => {
  assert.ok(C.isDisabledSource({ appId: "org.keepassxc.KeePassXC" }, ["org.keepassxc.keepassxc"]))
  assert.ok(!C.isDisabledSource(null, ["x"]))
})
