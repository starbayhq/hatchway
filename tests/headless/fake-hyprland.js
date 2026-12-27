// Enough of Hyprland for the launcher to think it runs there. Quickshell asks
// for monitors, which are sway's outputs, and dispatches, which are written to
// hypr.log. $HEADLESS_DIR/submap has the current submap: as in Hyprland, it
// stays when the client that asked for it dies.
const fs = require("node:fs")
const net = require("node:net")
const { execFileSync, spawn } = require("node:child_process")

const dir = process.env.HEADLESS_DIR
const sockets = `${process.env.XDG_RUNTIME_DIR}/hypr/${process.env.HYPRLAND_INSTANCE_SIGNATURE}`
const listeners = new Set()
fs.mkdirSync(sockets, { recursive: true })
fs.writeFileSync(dir + "/submap", "default")

const outputs = () => JSON.parse(execFileSync("swaymsg", ["-t", "get_outputs"], { encoding: "utf8" })).filter((o) => o.active)
const workspace = (i) => ({ id: i + 1, name: String(i + 1) })
const monitors = () => outputs().map((o, i) => ({
  id: i, name: o.name, description: o.name, make: "", model: "", serial: "", width: o.current_mode.width, height: o.current_mode.height,
  refreshRate: 60, x: o.rect.x, y: o.rect.y, activeWorkspace: workspace(i), specialWorkspace: { id: 0, name: "" }, reserved: [0, 0, 0, 0],
  scale: fs.existsSync(dir + "/stale-scale") ? 1 : o.scale,
  transform: 0, focused: !!o.focused, dpmsStatus: true, vrr: false, disabled: false
}))

function answer(request) {
  if (request.startsWith("event ")) {
    for (const listener of listeners) listener.write(request.slice(6).trim() + "\n")
    return "ok"
  }
  if (request.includes("dispatch")) {
    fs.appendFileSync(dir + "/hypr.log", request + "\n")
    const submap = request.match(/submap\("(\w+)"\)/)
    if (submap) fs.writeFileSync(dir + "/submap", submap[1] === "reset" ? "default" : submap[1])
    return "ok"
  }
  if (request.includes("monitors")) return JSON.stringify(monitors())
  if (request.includes("workspaces")) return JSON.stringify(monitors().map((m, i) => ({ ...workspace(i), monitor: m.name, monitorID: i, windows: 0, hasfullscreen: false, lastwindow: "0x0", lastwindowtitle: "", ispersistent: false })))
  return request.includes("clients") ? "[]" : request.startsWith("j/") ? "{}" : "ok"
}

// Monitors coming, going and getting the focus.
let known = new Set(), focused = ""
function watch() {
  const now = outputs(), names = new Set(now.map((o) => o.name)), events = []
  for (const name of known) if (!names.has(name)) events.push("monitorremoved>>" + name)
  for (const name of names) if (!known.has(name)) events.push("monitoradded>>" + name)
  const focus = (now.find((o) => o.focused) || {}).name
  if (focus && focus !== focused) events.push(`focusedmon>>${focus},1`)
  known = names
  focused = focus
  for (const listener of listeners) for (const event of events) listener.write(event + "\n")
}
watch()
spawn("swaymsg", ["-m", "-t", "subscribe", '["output", "workspace"]'], { stdio: ["ignore", "pipe", "inherit"] }).stdout.on("data", watch)

net.createServer((client) => {
  listeners.add(client)
  client.on("close", () => listeners.delete(client)).on("error", () => {})
}).listen(sockets + "/.socket2.sock")
net.createServer((client) => client.on("error", () => {}).once("data", (request) => client.end(answer(request.toString())))).listen(sockets + "/.socket.sock")
