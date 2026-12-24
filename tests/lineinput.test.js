const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

// tests/qml/tst_lineinput.qml, with an empty stand-in for the shell's qs.Commons.
// Opt in: HATCHWAY_QML_RUNNER=/usr/bin/qs node --test tests/lineinput.test.js
test("LineInput edits, selects and undoes (Qt Quick Test)", { skip: !process.env.HATCHWAY_QML_RUNNER }, (t) => {
  const runner = ["/usr/lib/qt6/bin/qmltestrunner", "/usr/lib/qt/bin/qmltestrunner"].find((p) => fs.existsSync(p))
  if (!runner) return t.skip("qmltestrunner is not installed")
  const env = { ...process.env, QT_QPA_PLATFORM: "offscreen", QT_QPA_PLATFORMTHEME: "", QT_IM_MODULE: "", QML_DISABLE_DISK_CACHE: "1" }
  const result = spawnSync(runner, ["-import", path.join(__dirname, "qml"), "-input", path.join(__dirname, "qml/tst_lineinput.qml")], { env, encoding: "utf8", timeout: 60000 })
  assert.equal(result.status, 0, result.error || result.stdout + result.stderr)
})
