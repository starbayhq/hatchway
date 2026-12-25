const test = require("node:test")
const assert = require("node:assert/strict")
const Paths = require("../core/Paths.js")

test("our directories follow the XDG variables, except relative ones", () => {
  const p = Paths.resolve((name) => ({ HOME: "/home/u/", XDG_RUNTIME_DIR: "/run/user/1", XDG_CONFIG_HOME: "/cfg/", XDG_DATA_HOME: "relative" })[name])
  assert.deepEqual([p.configFile, p.db, p.runtime], ["/cfg/hatchway/config.json", "/home/u/.local/share/hatchway/db", "/run/user/1/hatchway"])
  assert.equal(Paths.resolve((name) => ({ HOME: "/home/u" })[name]).runtime, "/home/u/.cache/hatchway", "never one that others can write to")
})
