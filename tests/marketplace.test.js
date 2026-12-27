const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const { execFileSync } = require("node:child_process")

// What omarchy-plugin-validate and the marketplace's SUBMISSION.md ask for, so
// that CI catches a broken listing without Omarchy installed.
const root = path.join(__dirname, "..")
const manifest = JSON.parse(fs.readFileSync(root + "/manifest.json", "utf8"))

function validRelease(before, after, paths) {
  // Compare numeric components so 0.1.10 follows 0.1.9.
  const order = after.localeCompare(before, "en", { numeric: true })
  const runtime = /^(?:[^/]+\.qml$|manifest\.json$|(?:bin|core|data|features|services|ui)\/)/
  return order > 0 || (order === 0 && !paths.some((file) => runtime.test(file)))
}

test("shipping code needs a higher version, updating tests and docs does not", () => {
  const docs = ["docs/design.md", "tests/headless/harness.qml", "tests/performance.sh", ".github/workflows/ci.yml"]
  assert.ok(validRelease("0.1.9", "0.1.9", docs))
  for (const file of ["Launcher.qml", "bin/hatchway", "core/Apps.js", "services/qmldir", "data/emoji.json", "manifest.json"]) {
    assert.ok(!validRelease("0.1.9", "0.1.9", [...docs, file]), file)
    assert.ok(validRelease("0.1.9", "0.1.10", [file]), file)
    assert.ok(!validRelease("0.1.10", "0.1.9", [file]), file)
  }
})

// A new branch has an all-zero "before" SHA. Ordinary unit tests also run
// without a base, including in a copy of the plugin without Git metadata.
const base = process.env.HATCHWAY_RELEASE_BASE
if (base && !/^0{40}$/.test(base)) test("the plugin version covers all changes since the release base", () => {
  const git = (...args) => execFileSync("git", args, { cwd: root, encoding: "utf8" })
  const sha = git("rev-parse", "--verify", "--end-of-options", base + "^{commit}").trim()
  const previous = JSON.parse(git("show", sha + ":manifest.json")).version
  // Count both sides of renames, including a move out of a runtime directory.
  const changed = git("diff", "--no-renames", "--name-only", "-z", sha, "--") + git("ls-files", "--others", "--exclude-standard", "-z")
  assert.ok(validRelease(previous, manifest.version, changed.split("\0")),
    "Raise version above " + previous + " in manifest.json and Backend.qml before shipping these changes")
})

test("the shell can find every plugin component through its qmldir", () => {
  for (const folder of ["features", "services", "ui"]) {
    const dir = path.join(root, folder)
    const files = fs.readdirSync(dir).filter((name) => name.endsWith(".qml"))
    const entries = fs.readFileSync(path.join(dir, "qmldir"), "utf8").replace(/#.*/g, "")
    const listed = Array.from(entries.matchAll(/^\s*(?:singleton\s+)?(\w+)\s+\d+\.\d+\s+(\S+\.qml)\s*$/gm), ([, type, file]) => {
      assert.equal(file, type + ".qml", folder)
      return file
    })
    assert.deepEqual(listed.sort(), files.sort(), folder)
  }
})

test("the marketplace and the shell accept the plugin", () => {
  assert.deepEqual([manifest.schemaVersion, manifest.id, manifest.name], [1, "starbay.hatchway", "Hatchway"])
  for (const field of ["version", "author", "description"]) assert.ok(manifest[field], field)
  const version = fs.readFileSync(root + "/Backend.qml", "utf8").match(/^\s*readonly property string version: "([^"]+)"/m)
  assert.equal(version?.[1], manifest.version, "Hatchway notices an update by its version")
  assert.ok(Array.isArray(manifest.kinds) && manifest.kinds.includes("menu"))
  assert.equal(manifest.entryPoints.menu, "Launcher.qml", "the shell must enter through the loader")
  assert.equal(manifest.keepLoaded, true)
  for (const kind of manifest.kinds) assert.ok(manifest.entryPoints[kind], kind)
  for (const file of Object.values(manifest.entryPoints)) {
    assert.doesNotMatch(file, /^\/|\.\.|\n/)
    assert.ok(fs.statSync(path.join(root, file)).isFile(), file)
  }
  for (const file of ["README.md", "preview.png"]) assert.ok(fs.existsSync(path.join(root, file)), file)
  assert.ok(fs.statSync(root + "/bin/hatchway").mode & 0o100, "the installed CLI must be executable")
  const license = fs.readFileSync(root + "/LICENSE", "utf8")
  assert.match(license, /^MIT License/)
  const notices = [license, fs.readFileSync(root + "/THIRD-PARTY.md", "utf8")].map((text) => text.match(/^Copyright (\(c\)|©)/gm).length)
  assert.deepEqual(notices, [1, 4], "every copyright notice stays")
  // Match omarchy-plugin-validate, even before a new file is staged.
  const link = execFileSync("find", [".", "-name", ".git", "-prune", "-o", "-type", "l", "-print", "-quit"], { cwd: root, encoding: "utf8" })
  assert.equal(link, "", "Omarchy rejects symlinks anywhere in the plugin")
})
