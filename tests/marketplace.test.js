const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

// What omarchy-plugin-validate and the marketplace's SUBMISSION.md ask for, so
// that CI catches a broken listing without Omarchy installed.
const root = path.join(__dirname, "..")

test("the shell can find every plugin component through its qmldir", () => {
  for (const folder of ["features", "services", "ui"]) {
    const dir = path.join(root, folder)
    const files = fs.readdirSync(dir).filter((name) => name.endsWith(".qml"))
    const listed = fs.readFileSync(path.join(dir, "qmldir"), "utf8").match(/\S+\.qml\b/g)
    assert.deepEqual(listed.sort(), files.sort(), folder)
  }
})

test("the marketplace and the shell accept the plugin", () => {
  const manifest = JSON.parse(fs.readFileSync(root + "/manifest.json", "utf8"))
  assert.deepEqual([manifest.schemaVersion, manifest.id, manifest.name], [1, "starbay.hatchway", "Hatchway"])
  for (const field of ["version", "author", "description"]) assert.ok(manifest[field], field)
  assert.ok(fs.readFileSync(root + "/Backend.qml", "utf8").includes(`version: "${manifest.version}"`), "Hatchway notices an update by its version")
  assert.ok(manifest.kinds.length)
  for (const kind of manifest.kinds) assert.ok(fs.statSync(path.join(root, manifest.entryPoints[kind])).isFile(), kind)
  for (const file of ["README.md", "preview.png"]) assert.ok(fs.existsSync(path.join(root, file)), file)
  const license = fs.readFileSync(root + "/LICENSE", "utf8")
  assert.match(license, /^MIT License/)
  const notices = [license, fs.readFileSync(root + "/THIRD-PARTY.md", "utf8")].map((text) => text.match(/^Copyright (\(c\)|©)/gm).length)
  assert.deepEqual(notices, [1, 4], "every copyright notice stays")
  // The shell refuses a plugin with symlinks in it.
  assert.doesNotMatch(spawnSync("git", ["ls-files", "-s"], { cwd: root, encoding: "utf8" }).stdout || "", /^120000/m)
})
