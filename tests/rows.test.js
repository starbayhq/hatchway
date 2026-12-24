const test = require("node:test")
const assert = require("node:assert/strict")
const { update, layout, find } = require("../core/Rows.js")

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

test("a list has a title row per section and one shape for every row", () => {
  const sections = [{ id: "one", title: "One", rows: [{ id: "a", title: "A", favoriteOrder: 0 }, { id: "calc", kind: "calculator" }, { id: "c", title: "C" }] }, { id: "two", title: "", rows: [{ id: "b", pinned: true }] }]
  const list = layout(sections, { layout: "list" }), grid = layout(sections, { layout: "grid", columns: 2 })
  assert.deepEqual(list.map((r) => [r.rowKind, r.itemId, r.favorite]), [["section", "section:one", false], ["item", "a", true], ["calculator", "calc", false], ["item", "c", false], ["section", "section:two", false], ["item", "b", true]])
  assert.deepEqual(layout(sections.slice(1), { layout: "list" }).map((r) => r.itemId), ["b"], "a first section without a title has no title row")
  // A ListModel takes its roles, and their types, from the first row.
  assert.equal(new Set([...list, ...grid].map((r) => Object.entries(r).map(([k, v]) => k + ":" + typeof v).join())).size, 1)
  assert.deepEqual([find(list, "c"), find(grid, "calc"), find(grid, "c"), find(grid, "zz")], [{ index: 3, column: 0 }, { index: 1, column: 1 }, { index: 2, column: 0 }, { index: -1, column: 0 }])
})
