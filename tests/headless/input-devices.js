// The pointer and the input method of the headless compositor.
//
// A headless sway seat has no pointer, so clients never bind one, and
// `swaymsg seat - cursor …` sends no motion while a button is down. This holds
// a virtual pointer for the life of the session. It can also act as an input
// method (fcitx5's role) to compose text. lib.sh connects to
// $XDG_RUNTIME_DIR/input.sock and sends one command per line:
//   move <x> <y> <width> <height>        a point on an output of that logical size
//   press | release                      left button
//   on | off | preedit <text> | commit <text>     the input method
// The reply comes once the compositor has handled them all, so keys sent after
// it arrive after them. Speaks the Wayland wire format itself, which is little
// more than 32-bit numbers.
const net = require("node:net")

const DISPLAY = 1, BTN_LEFT = 0x110
// Object ids, taken in order as the protocol wants them.
let lastId = DISPLAY
const newObject = () => ++lastId
const registry = newObject()
let seat, methods, virtualPointer
let method = 0        // the zwp_input_method_v2 object while the input method is on
let done = 0          // its `done` events so far; commit() must repeat the count
const globals = {}
const syncs = new Map()

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const numbers = (...values) => Buffer.from(Uint32Array.from(values, (v) => v >>> 0).buffer)
function string(text) {
  const raw = Buffer.from(text + "\0")
  return Buffer.concat([numbers(raw.length), raw, Buffer.alloc(-raw.length & 3)])
}

const wayland = net.connect(process.env.WAYLAND_DISPLAY)
wayland.on("close", () => process.exit(0))
wayland.on("error", () => process.exit(0))

function send(target, opcode, ...payload) {
  const body = Buffer.concat(payload)
  wayland.write(Buffer.concat([numbers(target, (8 + body.length) * 65536 + opcode), body]))
}

function event(target, opcode, body) {
  if (target === DISPLAY && opcode === 0) { console.error("wayland error: " + body.toString("latin1")); process.exit(1) }
  if (target === registry && opcode === 0) globals[body.toString("utf8", 8, 8 + body.readUInt32LE(4) - 1)] = body.readUInt32LE(0)
  if (target === method && opcode === 5) done++
  if (target === method && opcode === 6) console.error("another input method is already running")
  const synced = syncs.get(target)
  syncs.delete(target)
  if (synced) synced()
}

let pending = Buffer.alloc(0)
wayland.on("data", (part) => {
  pending = Buffer.concat([pending, part])
  while (pending.length >= 8 && pending.length >= pending.readUInt16LE(6)) {
    const size = pending.readUInt16LE(6)
    event(pending.readUInt32LE(0), pending.readUInt16LE(4), pending.subarray(8, size))
    pending = pending.subarray(size)
  }
})

function roundtrip() {
  const callback = newObject()
  send(DISPLAY, 0, numbers(callback))
  return new Promise((resolve) => syncs.set(callback, resolve))
}
function bind(name) {
  const id = newObject()
  send(registry, 0, numbers(globals[name]), string(name), numbers(1, id))
  return id
}

function pointer(opcode, ...values) {
  send(virtualPointer, opcode, numbers(performance.now(), ...values))
  send(virtualPointer, 4)    // frame
}

function command(line) {
  const [, verb, text] = line.match(/^(\S+) ?(.*)$/s) || []
  if (verb === "move") pointer(1, ...text.split(" ").map((n) => Math.round(Number(n) * 100)))
  else if (verb === "press" || verb === "release") pointer(2, BTN_LEFT, verb === "press" ? 1 : 0)
  else if (verb === "on" && !method) {
    method = newObject()
    done = 0
    send(methods, 0, numbers(seat, method))
  } else if (verb === "off" && method) {
    send(method, 6)
    method = 0
  } else if (verb === "preedit" && method) {
    const end = Buffer.byteLength(text)
    send(method, 1, string(text), numbers(end, end))
    send(method, 3, numbers(done))
  } else if (verb === "commit" && method) {
    send(method, 0, string(text))
    send(method, 3, numbers(done))
  } else throw new Error("cannot do " + line)
}

async function handle(request) {
  try {
    for (const line of request.split("\n").filter(Boolean)) {
      command(line)
      await roundtrip()
      await sleep(5)    // a hand is slower still
    }
    return "ok"
  } catch (error) { return error.message }
}

wayland.on("connect", async () => {
  send(DISPLAY, 1, numbers(registry))
  await roundtrip()
  seat = bind("wl_seat")
  methods = bind("zwp_input_method_manager_v2")
  const pointers = bind("zwlr_virtual_pointer_manager_v1")
  virtualPointer = newObject()
  send(pointers, 0, numbers(seat, virtualPointer))
  await roundtrip()

  let last = Promise.resolve()
  net.createServer({ allowHalfOpen: true }, (client) => {
    let request = ""
    client.setEncoding("utf8").on("data", (part) => { request += part })
      .on("end", () => { last = last.then(() => handle(request)).then((reply) => client.end(reply + "\n")) })
      .on("error", () => {})
  }).listen(process.env.XDG_RUNTIME_DIR + "/input.sock")
})
