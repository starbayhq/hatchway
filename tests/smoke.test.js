const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

test("smoke --status only observes the launcher, including on a sleeping display", (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-smoke-"))
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }))
  for (const sub of ["bin", "tests"]) fs.mkdirSync(path.join(dir, sub))
  const script = path.join(dir, "tests/smoke.sh")
  fs.copyFileSync(path.join(__dirname, "smoke.sh"), script)
  for (const tool of ["omarchy-shell", "hyprctl", "hatchway"]) {
    fs.writeFileSync(path.join(dir, "bin", tool), `#!/bin/bash
echo "$*" >> "$HOME/calls"
case "$1" in
  hatchway) echo "$OPEN" ;;
  submap) echo "$MAP" ;;
  repl) echo "$LAYER" ;;
esac
`, { mode: 0o755 })
  }
  function run(options, OPEN, MAP, LAYER) {
    fs.writeFileSync(dir + "/calls", "")
    const env = { HOME: dir, PATH: dir + "/bin:" + process.env.PATH, OPEN, MAP, LAYER }
    const r = spawnSync(script, options, { env, encoding: "utf8", timeout: 3000 })
    const calls = fs.readFileSync(dir + "/calls", "utf8")
    if (options.length === 1 && options[0] === "--status") {
      assert.match(calls, /^hatchway isOpen\nsubmap\nrepl [\s\S]*hl\.get_layers\(\)/)
      assert.doesNotMatch(calls, /\b(show|hide|toggle|dispatch|exec_cmd)\b/)
    } else assert.equal(calls, "")
    return r.status
  }
  for (const args of [[""], ["--unknown"], ["--status", "extra"]]) assert.equal(run(args), 2)
  for (const size of ["full", "small"])
    assert.equal(run(["--status"], "false", "default", size + " 0 false asleep 1.6"), 0)
  assert.equal(run(["--status"], "false", "default", "invalid 0 false asleep 1.6"), 1)
  assert.equal(run(["--status"], "false", "hatchway", "small 0 true awake 1.6"), 1)
  assert.equal(run(["--status"], "true", "hatchway", "full 1 true awake 1.6"), 0)
  for (const layer of ["small 1 true awake 1.6", "invalid 1 true awake 1.6", "full 0 true awake 1.6", "full 1 false awake 1.6", "full 1 true asleep 1.6"])
    assert.equal(run(["--status"], "true", "hatchway", layer), 1, layer)
})
