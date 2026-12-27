const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const http = require("node:http")
const os = require("node:os")
const path = require("node:path")
const { spawn } = require("node:child_process")

const root = path.join(__dirname, "..")
const source = fs.readFileSync(path.join(root, "services/CalculatorData.qml"), "utf8")
const RATES_URL = '"https://api.frankfurter.dev/v2/rates"'

test("the rates address is fixed and the only one", () => {
  assert.equal(source.split(RATES_URL).length, 2)
  assert.deepEqual(source.match(/https?:\/\/[^"\s]*/g), [RATES_URL.slice(1, -1)])
  assert.match(source, /xhr\.open\("GET", data\.ratesUrl\)\s+xhr\.send\(\)/)
})

// The real service against a server on this machine: each instance has its own
// cache directory, and its name is the path it asks for.
test("rates are fetched once and only for an open launcher, cached, and an old cache is used while the full list loads", { skip: !process.env.HATCHWAY_QML_RUNNER, timeout: 30000 }, async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "hatchway-rates-"))
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }))
  const requests = []
  const reply = [["EUR", 1], ["USD", 1.069], ["AED", 3.9258], ["BTC", 0.00001]].map(([quote, rate]) => ({ date: "2026-12-24", base: "EUR", quote, rate }))
  const server = http.createServer((request, response) => {
    requests.push(request.method + " " + request.url)
    if (request.url === "/broken") { response.writeHead(500); response.end("no"); return }
    response.setHeader("Content-Type", "application/json")
    response.end(JSON.stringify(reply))
  })
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve))
  t.after(() => server.close())
  const address = "http://127.0.0.1:" + server.address().port + "/"

  fs.mkdirSync(path.join(dir, "core"))
  fs.mkdirSync(path.join(dir, "services"))
  fs.copyFileSync(path.join(root, "core/Calculator.js"), path.join(dir, "core/Calculator.js"))
  fs.writeFileSync(path.join(dir, "services/CalculatorData.qml"), source.replace(RATES_URL, JSON.stringify(address) + " + data.objectName"))
  const cacheFile = (name) => path.join(dir, "cache", name, "currencies.json")
  const old = { fetchedAt: Date.now(), base: "EUR", date: "2026-12-23", rates: { USD: 1.0678 } }
  const caches = { empty: null, old, fresh: { ...old, source: address + "fresh" }, stale: { ...old, source: address + "stale", fetchedAt: Date.now() - 13 * 3600e3 }, off: old, closed: old, broken: old }
  for (const name in caches) {
    fs.mkdirSync(path.dirname(cacheFile(name)), { recursive: true })
    if (caches[name]) fs.writeFileSync(cacheFile(name), JSON.stringify(caches[name]))
  }
  fs.writeFileSync(path.join(dir, "shell.qml"), `import QtQuick
import Quickshell
import "services"
import "core/Calculator.js" as Calculator
ShellRoot {
  id: shell
  property var seen: ({})
  component Rates: CalculatorData {
    id: rates
    engine: Calculator
    open: true
    cacheDir: ${JSON.stringify(path.join(dir, "cache") + "/")} + objectName
    onRatesChanged: { var s = shell.seen; s[objectName] = (s[objectName] || []).concat([Object.keys(rates.rates.rates).join("+")]) }
  }
  Rates { objectName: "empty" }
  Rates { objectName: "old" }
  Rates { objectName: "fresh" }
  Rates { objectName: "stale" }
  Rates { objectName: "off"; ratesEnabled: false }
  Rates { objectName: "closed"; open: false }
  Rates { objectName: "broken" }
  Timer { interval: 1200; running: true; onTriggered: { console.log("HATCHWAY_RATES:" + JSON.stringify(shell.seen)); Qt.quit() } }
}
`)
  const env = { ...process.env, HOME: dir, QT_QPA_PLATFORM: "offscreen", QML_DISABLE_DISK_CACHE: "1", XDG_RUNTIME_DIR: path.join(dir, "run"), XDG_CACHE_HOME: path.join(dir, "xdg") }
  fs.mkdirSync(env.XDG_RUNTIME_DIR, { mode: 0o700 })
  const child = spawn(process.env.HATCHWAY_QML_RUNNER, ["-p", path.join(dir, "shell.qml")], { cwd: dir, env })
  const killer = setTimeout(() => child.kill("SIGKILL"), 20000)
  let output = ""
  child.stdout.on("data", (d) => { output += d })
  child.stderr.on("data", (d) => { output += d })
  await new Promise((resolve) => child.on("close", resolve))
  clearTimeout(killer)

  const line = /HATCHWAY_RATES:(\{.*\})/.exec(output)
  assert.ok(line, output)
  assert.deepEqual(JSON.parse(line[1]), {
    empty: ["USD+AED"], old: ["USD", "USD+AED"], fresh: ["USD"], stale: ["USD", "USD+AED"], off: ["USD"], closed: ["USD"], broken: ["USD"]
  })
  assert.deepEqual(requests.sort(), ["GET /broken", "GET /empty", "GET /old", "GET /stale"])
  const saved = JSON.parse(fs.readFileSync(cacheFile("old"), "utf8"))
  assert.deepEqual([saved.source, saved.base, saved.date, saved.rates], [address + "old", "EUR", "2026-12-24", { USD: 1.069, AED: 3.9258 }])
  assert.deepEqual(JSON.parse(fs.readFileSync(cacheFile("broken"), "utf8")), old, "a failed download keeps the cache")
})
