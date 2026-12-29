const test = require("node:test")
const assert = require("node:assert/strict")
const { update, snapshot, layout, find } = require("../core/Rows.js")

test("a new answer changes only the rows that differ, so the others keep their delegates", () => {
  const rows = [{ itemId: "a" }, { itemId: "b" }], first = rows[0], calls = []
  const model = {
    get count() { return rows.length }, get: (i) => rows[i],
    set(i, data) { calls.push("set"); rows[i] = data }, remove(i, n) { calls.push("remove"); rows.splice(i, n) }, append(data) { calls.push("append"); rows.push(...data) }
  }
  update(model, [{ itemId: "a" }, { itemId: "c" }, { itemId: "d" }])
  update(model, [{ itemId: "a" }])
  assert.deepEqual(calls, ["set", "append", "remove"])
  assert.equal(rows[0], first)
  update(model, [])
  assert.equal(rows.length, 0)
})

test("a row can keep its id while its arguments or emoji change", () => {
  const rows = [], writes = []
  const model = {
    get count() { return rows.length }, get: (i) => rows[i], append(data) { rows.push(...data) },
    set(i, data) { writes.push(i); Object.assign(rows[i], data) }
  }
  const section = { id: "results", title: "Results", rows: [{ id: "a", arguments: [] }, { id: "b" }, { id: "c" }] }
  update(model, layout([section], {}))
  const selected = snapshot(model, 1)
  section.rows[0].arguments.push({ name: "name" })
  update(model, layout([section], {}))
  assert.deepEqual(writes, [1])
  assert.equal(selected.argsJson, "[]")
  assert.equal(rows[1].argsJson, '[{"name":"name"}]')

  const grid = { layout: "grid", columns: 1 }
  update(model, layout([section], grid))
  writes.length = 0
  section.rows[2].symbol = "👍🏽"
  update(model, layout([section], grid))
  assert.deepEqual(writes, [3])
  assert.deepEqual(JSON.parse(rows[3].cellsJson), [{ id: "c", symbol: "👍🏽" }])
})

test("a list has a title row per section and one shape for every row", () => {
  const sections = [{ id: "one", title: "One", rows: [{ id: "a", title: "A", favoriteOrder: 0 }, { id: "calc", kind: "calculator" }, { id: "c", title: "C" }] }, { id: "two", title: "", rows: [{ id: "b", pinned: true }] }]
  const list = layout(sections, { layout: "list" }), grid = layout(sections, { layout: "grid", columns: 2 })
  assert.deepEqual(list.map((r) => [r.rowKind, r.itemId, r.favorite]), [["section", "section:one", false], ["item", "a", true], ["calculator", "calc", false], ["item", "c", false], ["section", "section:two", false], ["item", "b", true]])
  assert.deepEqual(layout(sections.slice(1), { layout: "list" }).map((r) => r.itemId), ["b"], "a first section without a title has no title row")
  // A ListModel takes its roles, and their types, from the first row.
  assert.equal(new Set([...list, ...grid].map((r) => Object.entries(r).map(([k, v]) => k + ":" + typeof v).join())).size, 1)
  assert.deepEqual([find(list, "c"), find(grid, "calc"), find(grid, "c"), find(grid, "zz")], [{ index: 3, column: 0 }, { index: 1, column: 1 }, { index: 2, column: 0 }, { index: -1, column: 0 }])
})

test("only the matching command highlights its title, even with an identically named fallback", () => {
  const rows = layout([
    { id: "results", rows: [{ id: "builtin:search-files", title: "Search Files" }] },
    { id: "fallback-commands", rows: [{ id: "files:search", title: "Search Files" }, { id: "logbook:draft:1", title: "Add to Logbook", manual: true }] }
  ], {})
  assert.deepEqual(rows.filter(r => r.rowKind === "item").map(r => [r.fallback, r.risky]), [[false, false], [true, false], [true, true]])
})
