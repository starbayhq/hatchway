const test = require("node:test")
const assert = require("node:assert/strict")
const { compare, decision } = require("./performance/check.js")

function report(mixed = false) {
  const memory = { anonKiB: 140000 }
  const samples = Array.from({ length: mixed ? 5 : 6 }, (_, i) => ({
    round: (i + 1) * (mixed ? 4 : 20), openMs: { p95: 32 }, ...memory
  }))
  const counters = { beforeOpen: memory, samples, ...memory }
  if (mixed) return { menu: "Hatchway Mixed", rounds: 20, characters: 920, ...counters }
  return {
    menu: "Hatchway", apps: 225, menuItems: 492, firstOpenMs: 75, firstQueryMs: 8,
    openMs: { n: 120, p95: 32 }, queryMs: { n: 2640, median: 1, p95: 3 },
    orders: Object.fromEntries(Array.from({ length: 23 }, (_, i) => ["q" + i, '["a","a","b"]'])),
    idleSeconds: 5, cpuMs: 0, tickMs: 10, ...counters
  }
}

test("a stable but different selection, missing sample or changed fixture fails comparison", () => {
  const base = report()
  assert.deepEqual(compare(base, report()), [])
  for (const change of [
    r => { r.orders.q2 = '["b","a","b"]' }, r => { r.orders.q2 = '["a","b","a"]' },
    r => { r.queryMs.n-- }, r => { r.apps++ }, r => { r.samples.pop() },
    r => { delete r.openMs.p95 }, r => { delete r.firstQueryMs }
  ]) {
    const current = report()
    change(current)
    assert.throws(() => compare(base, current), assert.AssertionError)
  }
  assert.throws(() => compare(report(true), { ...report(true), characters: 919 }), assert.AssertionError)
})

test("the first edit has its own budget before the warm samples", () => {
  for (const [menu, firstQueryMs, budget] of [["Hatchway", 8, 12], ["Hatchway Applications", 2, 4]]) {
    const base = { ...report(), menu, firstQueryMs }
    assert.deepEqual(compare(base, { ...base, firstQueryMs: budget }), [])
    assert.deepEqual(compare(base, { ...base, firstQueryMs: budget + 1 }).map(f => f.name), ["firstQueryMs"])
  }
})

test("a single heap peak is tolerated, sustained or idle growth fails both workloads", () => {
  for (const mixed of [false, true]) {
    const base = report(mixed), current = report(mixed)
    current.samples.at(-1).anonKiB += 20000
    assert.deepEqual(compare(base, current), [])
    current.samples.at(-2).anonKiB += 20000
    current.anonKiB += 20000
    assert.deepEqual(compare(base, current).map(f => f.name), ["sustainedKiB", "idleKiB"])
  }
})

test("the resident profile budgets added memory before opening and after use independently", () => {
  function profile(resident, startup = 110000, idle = 95000) {
    return {
      menu: "Hatchway Memory", apps: 225, menuItems: 492, firstOpenMs: 75, firstQueryMs: 8,
      openMs: { n: 20, p95: 32 }, queryMs: { n: 440 }, idleSeconds: 5, tickMs: 10,
      resident: { anonKiB: resident }, beforeOpen: { anonKiB: resident + startup }, anonKiB: resident + idle,
      addedBeforeOpen: { anonKiB: startup }, addedAfterUse: { anonKiB: idle }
    }
  }
  const base = profile(80000)
  assert.deepEqual(compare(base, profile(100000)), [])
  assert.deepEqual(compare(base, profile(60000, 130000)).map(f => f.name), ["addedBeforeOpenKiB"])
  assert.deepEqual(compare(base, profile(60000, 110000, 115000)).map(f => f.name), ["addedAfterUseKiB"])
  const incomplete = profile(80000)
  incomplete.resident.anonKiB++
  assert.throws(() => compare(base, incomplete), assert.AssertionError)
  assert.throws(() => compare(base, { ...base, queryMs: { n: 439 } }), assert.AssertionError)
})

test("cold and warm opening, query latency and hidden CPU have separate budgets", () => {
  const current = report()
  current.openMs.p95 = 55
  current.samples[0].openMs.p95 = 61
  assert.deepEqual(compare(report(), current), [])
  for (const sample of current.samples) sample.openMs.p95 = 55
  assert.deepEqual(compare(report(), current).map(f => f.name), ["batchOpenP95ms"])
  current.firstOpenMs = 101
  current.openMs.p95 = 101
  current.queryMs.median = 1.5
  current.queryMs.p95 = 4
  current.cpuMs = 30
  assert.deepEqual(compare(report(), current).map(f => f.name),
    ["firstOpenMs", "openP95ms", "batchOpenP95ms", "queryMs.median", "queryMs.p95", "idleCpuMs"])
})

test("relative failures get a reverse-order check, hard limits fail at once", () => {
  const miss = [{ name: "queryMs.p95" }]
  assert.equal(decision([], 1), "pass")
  assert.equal(decision(miss, 1), "repeat")
  assert.equal(decision(miss, 2), "fail")
  assert.equal(decision([], 2), "repeat")
  assert.equal(decision([], 3), "pass")
  assert.equal(decision(miss, 3), "fail")
  for (const name of ["firstOpenMs", "openP95ms"]) assert.equal(decision([{ name }], 1), "fail")
})
