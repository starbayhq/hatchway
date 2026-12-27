// Compare runs made on the same machine with identical fixtures. A budget
// breach calls for another measurement. A changed selection is always a bug.
const assert = require("node:assert/strict")
const fs = require("node:fs")

function compare(base, current) {
  assert.equal(current.menu, base.menu, "different workloads")
  const mixed = base.menu === "Hatchway Mixed"
  const profile = base.menu === "Hatchway Memory"
  assert.ok(profile || mixed || base.menu === "Hatchway" || base.menu === "Hatchway Applications")
  const failures = []
  function limit(name, before, after, allowance, ceiling = Infinity) {
    assert.ok(Number.isFinite(before) && Number.isFinite(after) && before >= 0 && after >= 0, "invalid " + name)
    const budget = Math.min(ceiling, before + allowance)
    if (after > budget) failures.push({ name, before, after, budget })
  }
  function sustained(run) {
    const n = mixed ? 5 : 6
    assert.equal(run.samples.length, n, "incomplete memory samples")
    if (mixed) {
      assert.equal(run.rounds, 20)
      assert.equal(run.characters, 920)
    }
    run.samples.forEach(({ round, anonKiB }, i) => {
      assert.equal(round, (i + 1) * (mixed ? 4 : 20))
      assert.ok(anonKiB > 0 && Number.isFinite(anonKiB))
    })
    return run.samples.slice(-3).map(s => s.anonKiB).sort((a, b) => a - b)[1]
  }

  // Shared mappings fluctuate with unrelated processes. For the resident
  // menu profile, subtract each process's own warmed anonymous memory.
  if (profile) {
    for (const run of [base, current]) {
      assert.ok(run.resident.anonKiB > 0)
      assert.equal(run.addedBeforeOpen.anonKiB, run.beforeOpen.anonKiB - run.resident.anonKiB)
      assert.equal(run.addedAfterUse.anonKiB, run.anonKiB - run.resident.anonKiB)
    }
    limit("addedBeforeOpenKiB", base.addedBeforeOpen.anonKiB, current.addedBeforeOpen.anonKiB, 16 * 1024)
    limit("addedAfterUseKiB", base.addedAfterUse.anonKiB, current.addedAfterUse.anonKiB, 16 * 1024)
  } else {
    limit("beforeOpenKiB", base.beforeOpen.anonKiB, current.beforeOpen.anonKiB, 16 * 1024)
    limit("sustainedKiB", sustained(base), sustained(current), 16 * 1024)
    limit("idleKiB", base.anonKiB, current.anonKiB, 16 * 1024)
  }
  if (!mixed) {
    assert.equal(current.apps, base.apps)
    assert.equal(current.menuItems, base.menuItems)
    for (const run of [base, current]) {
      assert.equal(run.openMs.n, profile ? 20 : 120)
      assert.equal(run.queryMs.n, profile ? 440 : 2640)
      assert.ok(run.firstQueryMs > 0, "missing first edit")
      assert.equal(run.idleSeconds, 5)
      assert.ok(Number.isFinite(run.tickMs) && run.tickMs > 0)
    }
    limit("firstOpenMs", base.firstOpenMs, current.firstOpenMs, Infinity, 100)
    limit("openP95ms", base.openMs.p95, current.openMs.p95, Infinity, 100)
    // One cold measurement per process is noisier than the warm distribution.
    limit("firstQueryMs", base.firstQueryMs, current.firstQueryMs, Math.max(2, base.firstQueryMs / 2))
    if (profile) return failures
    for (const run of [base, current]) assert.equal(Object.keys(run.orders).length, 23, "missing search prefixes")
    for (const prefix of Object.keys(base.orders))
      assert.equal(current.orders[prefix], base.orders[prefix], "selection or order changed for " + JSON.stringify(prefix))
    // One busy interval can skew the overall p95. Compare the median of
    // six batch p95s as well, allowing one frame on the 60 Hz output.
    function typical(run) {
      const times = run.samples.map(s => s.openMs.p95).sort((a, b) => a - b)
      assert.ok(times.every(ms => Number.isFinite(ms) && ms > 0))
      return (times[2] + times[3]) / 2
    }
    limit("batchOpenP95ms", typical(base), typical(current), 17)
    for (const key of ["median", "p95"]) {
      const before = base.queryMs[key]
      limit("queryMs." + key, before, current.queryMs[key], Math.max(0.25, before / 4))
    }
    limit("idleCpuMs", base.cpuMs, current.cpuMs, 2 * current.tickMs)
  }
  return failures
}

// Only a relative budget miss calls for a second pair, in reverse order.
// If it passes, the third pair breaks the tie. Never retry correctness
// errors or a missed absolute opening deadline.
function decision(failures, trial) {
  if (failures.some(f => f.name === "firstOpenMs" || f.name === "openP95ms")) return "fail"
  if (trial === 1 && failures.length || trial === 2 && !failures.length) return "repeat"
  return failures.length ? "fail" : "pass"
}

if (require.main === module) {
  const read = file => JSON.parse(fs.readFileSync(file, "utf8"))
  const trial = Number(process.argv[4])
  const [base, current] = process.argv.slice(2, 4).map(file => {
    const run = read(file)
    if (run.menu === "Hatchway" || run.menu === "Hatchway Applications") run.orders = read(file + ".orders")
    return run
  })
  const failures = compare(base, current)
  delete base.orders
  delete current.orders
  const result = decision(failures, trial)
  console.log(JSON.stringify({ trial, baseline: base, current, failures, result }))
  process.exitCode = { pass: 0, fail: 1, repeat: 2 }[result]
}

module.exports = { compare, decision }
