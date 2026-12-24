const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")
const Paths = require("../core/Paths.js")
const Web = require("../core/Web.js")

// Marketplace review: histories must stay private under a normal umask 022, and
// no private text may reach any argv, where other users can read it.
const root = path.join(__dirname, "..")
const read = (file) => fs.readFileSync(path.join(root, file), "utf8")

function tempHome(t) {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-privacy-"))
  t.after(() => fs.rmSync(home, { recursive: true, force: true }))
  return home
}

test("a start under umask 022 makes everything private, and never less private or empty", (t) => {
  const home = tempHome(t), p = Paths.resolve((name) => ({ HOME: home, XDG_RUNTIME_DIR: home + "/run" })[name])
  const mode = (file) => (fs.statSync(file).mode & 0o777).toString(8), db = (name) => p.db + "/" + name
  fs.mkdirSync(p.db, { recursive: true })
  for (const [name, was] of [["frecency.json", 0o644], ["settings.json", 0o400]]) { fs.writeFileSync(db(name), "{}"); fs.chmodSync(db(name), was) }
  fs.mkdirSync(home + "/run")
  const [cmd, ...args] = Paths.setupArgv(p, ["frecency.json", "settings.json", "calculator.json"])
  const r = spawnSync("bash", ["-c", 'umask 022; exec "$@"', "umask-022", cmd, ...args], { encoding: "utf8" })
  assert.equal(r.status, 0, r.stderr)
  for (const dir of [p.config, p.data, p.cache, p.runtime, p.scriptCommands, p.db, p.clipboard]) assert.equal(mode(dir), "700", dir)
  assert.deepEqual(["frecency.json", "settings.json", "calculator.json"].map((name) => mode(db(name))), ["600", "400", "600"])
  assert.equal(fs.readFileSync(db("frecency.json"), "utf8"), "{}")
})

test("the page that opens a web address can't be broken out of", () => {
  assert.match(Web.redirectPage('https://example.com/?a=1&b="><script>x</script>'), /content="0;url=https:\/\/example\.com\/\?a=1&amp;b=&quot;&gt;&lt;script&gt;x&lt;\/script&gt;"/)
})

test("no code hands private text to a command, or calls Raycast", () => {
  const files = ["Backend.qml", "Launcher.qml", "Hatchway.qml", "bin/hatchway", ...["ui", "features", "services", "core"].flatMap((d) => fs.readdirSync(path.join(root, d)).map((f) => d + "/" + f))]
  for (const file of files) assert.doesNotMatch(read(file), /\["wl-copy"|omarchy-clipboard-paste-text"|omarchy-agent|\braycast\.com/, file)
})
