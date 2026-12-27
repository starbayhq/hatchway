const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

// `hatchway reload` against a shell that loads the new plugin a moment after the
// rescan. Until then the old one answers, and removing its link would reload the
// whole bar.
test("a reload keeps the old link until the new plugin answers", (t) => {
  const repo = path.join(__dirname, ".."), home = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway reload "))
  t.after(() => fs.rmSync(home, { recursive: true, force: true }))
  const plugins = home + "/.config/omarchy/plugins"
  for (const dir of [plugins, home + "/bin"]) fs.mkdirSync(dir, { recursive: true })
  const fake = (name, body) => fs.writeFileSync(home + "/bin/" + name, "#!/bin/bash\n" + body, { mode: 0o755 })
  fake("sleep", "exit 0")
  fake("omarchy-shell", String.raw`
cd "$HOME/.config/omarchy/plugins"
[[ -L $PREVIOUS ]] || { echo "the old link went too early" >&2; exit 1; }
case "$*" in
  "shell listPlugins") printf '[{"id":"starbay.hatchway","enabled":%s}]\n' "$ENABLED" ;;
  "shell rescanPlugins")
    if [[ -e $HOME/refuse ]]; then rm "$HOME/refuse"; exit 1; fi
    printf '%s\n' starbay.hatchway.dev-* | tail -n1 >"$HOME/next"; rm -f "$HOME/asked" ;;
  "hatchway pluginDirectory") if [[ -e $HOME/asked && $STALL == no ]]; then cat "$HOME/next"; else touch "$HOME/asked"; echo "$PREVIOUS"; fi ;;
esac
`)
  const links = () => fs.readdirSync(plugins).sort()
  const reload = (previous, options, command = "reload") => spawnSync(repo + "/bin/hatchway", [command], {
    encoding: "utf8", env: { HOME: home, PATH: home + "/bin:" + process.env.PATH, PREVIOUS: previous, ENABLED: "true", STALL: "no", ...options }
  })

  fs.symlinkSync(repo, plugins + "/starbay.hatchway")
  assert.equal(reload("starbay.hatchway", { ENABLED: "false" }).status, 1)
  assert.deepEqual(links(), ["starbay.hatchway"], "a disabled plugin is left alone")
  const first = reload("starbay.hatchway")
  assert.equal(first.status, 0, first.stderr)
  const [old, ...others] = links()
  assert.match(old, /^starbay\.hatchway\.dev-\d+$/)
  assert.deepEqual([others, fs.readlinkSync(plugins + "/" + old)], [[], repo])

  const stalled = reload(old, { STALL: "yes" })
  assert.equal(stalled.status, 1)
  assert.match(stalled.stderr, /new plugin did not answer/)
  assert.ok(links().includes(old))
  fs.symlinkSync(os.tmpdir(), plugins + "/starbay.hatchway.dev-0")
  assert.equal(reload(old).status, 0)
  assert.ok(!links().includes(old))
  assert.deepEqual([links().length, links()[0]], [2, "starbay.hatchway.dev-0"], "another checkout's link stays")

  fake("inotifywait", "echo Launcher.qml")
  fs.writeFileSync(home + "/refuse", "")
  const previous = links()[1], dev = reload(previous, {}, "dev")
  assert.match(dev.stderr, /could not rescan plugins/)
  assert.equal(dev.status, 0, "the next save can retry a failed rescan")
  assert.ok(!links().includes(previous))
  assert.equal(links().length, 2)
})
