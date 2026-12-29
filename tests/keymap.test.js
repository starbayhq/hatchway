const test = require("node:test")
const assert = require("node:assert/strict")
const K = require("../core/Keymap.js")

test("no key of the list also edits the text, moves or pastes", () => {
  const meanings = [Object.keys(K.GLOBAL), K.PASTE, Object.keys(K.PREVIEW), Object.keys(K.LIST), K.EDITING, K.actionPanelKey(false), K.actionPanelKey(true)].flat()
  assert.equal(new Set(meanings).size, meanings.length)
  for (const chord of Object.keys(K.LIST)) for (const vim of [false, true]) assert.equal(K.direction(chord, vim, false), 0, chord)
})

test("only chords that type nothing and edit nothing can be an action's", () => {
  const shortcut = (letter, modifiers, text, vim) => { const e = { key: letter.charCodeAt(0), modifiers, text }; return K.isShortcut(e, K.chord(e), vim) }
  assert.ok(shortcut("D", K.CTRL, "\x04") && shortcut("D", K.ALT | K.SHIFT, "D") && shortcut("B", K.CTRL, "", true))
  assert.ok(!shortcut("D", 0, "d") && !shortcut("A", K.CTRL, "\x01") && !shortcut("B", K.CTRL, "") && !shortcut("H", K.CTRL, "", true))
  assert.ok(!shortcut("E", K.CTRL | K.ALT, "€"), "AltGr types")
  assert.ok(!shortcut("D", K.CTRL | K.SUPER, ""), "Super belongs to the compositor")
})

test("the action panel tries the phrase, then title words, then shortcuts", () => {
  const list = [
    { title: "Open", shortcut: "↵" },
    { title: "Copy File Name", shortcut: "Ctrl Shift C" },
    { title: "Copy Name" },
    { title: "Open New Window", shortcut: "Shift ↵" },
    { title: "Pin Later", shortcut: "Ctrl Alt ↓" },
    { title: "Delete All", shortcut: "Ctrl Shift D" },
    { title: "Delete", shortcut: "Ctrl D" }
  ]
  const find = text => K.filterActions(list, text).map(a => a.title)
  assert.equal(K.filterActions(list, " "), list)
  assert.deepEqual(find(" copy    name "), ["Copy Name"])
  assert.deepEqual(find("name copy"), ["Copy File Name", "Copy Name"])
  assert.deepEqual(find("CTRL + SHIFT + C"), ["Copy File Name"])
  assert.deepEqual(find("alt ctrl down"), ["Pin Later"])
  assert.deepEqual(find("shift enter"), ["Open New Window"])
  assert.deepEqual(find("ctrl return"), ["Copy File Name"])
  assert.deepEqual(find("Ctrl+Shift+Enter"), ["Copy Name"])
  assert.deepEqual(find("Ctrl+Shift"), ["Copy File Name", "Delete All"])
  assert.deepEqual(find("ctrl d"), ["Delete"])
  assert.deepEqual(find("ctrl ctrl d"), [])
  assert.deepEqual(find("ctrl shift x"), [])
})

test("F1 shows the way out of an empty folder and the keys for a loaded excerpt", () => {
  const help = (view) => K.guide(view, []).map(({ label }) => label)
  assert.ok(help({ enclosingFolder: true }).includes("Shift+Tab"))
  assert.ok(!help({}).includes("Shift+Tab"))
  assert.ok(help({ preview: true }).includes("Alt+Home / End"))
})

test("F1 uses the actual Enter bindings, including an action chosen before filling fields", () => {
  assert.equal(K.GLOBAL[K.key({ key: 0x01000030 })], "shortcuts")
  const actions = [
    { id: "copy", title: "Copy", also: "Ctrl ↵" },
    { id: "edit", title: "Edit" },
    { id: "info", title: "Info" }
  ]
  const guide = K.guide({ vim: true, inField: true, arguments: 1 }, actions)
  const title = label => guide.find(row => row.label === label)?.value
  assert.equal(title("Enter"), "Copy")
  assert.equal(title("Ctrl+Enter"), undefined, "the shortcut still copies, so don't claim it edits")
  assert.equal(title("Ctrl+Shift+Enter"), "Info")
  assert.equal(title("Alt+K"), "Search actions and shortcuts")
  assert.equal(title("Ctrl+1–9"), undefined)
  assert.equal(title("↑ / ↓"), undefined, "list movement is inactive while editing")
  assert.equal(title("Esc"), "Return to the result list")
  assert.deepEqual(K.filterActions(actions, "Ctrl+Enter"), [actions[0]])
  const chosen = [
    { id: "copy", title: "Copy", shortcut: "↵", also: "Ctrl Shift C" },
    { id: "copy", title: "Copy", shortcut: "Ctrl Shift C" },
    { id: "private", title: "Open in Private Window", shortcut: "Ctrl Shift N" },
    { id: "favorite", title: "Add to Favorites" }
  ]
  assert.deepEqual(K.filterActions(chosen, "copy", "copy"), [chosen[0]])
  assert.deepEqual(K.filterActions(chosen, "ctrl enter", "copy"), [chosen[0]])
  assert.deepEqual(K.filterActions(chosen, "ctrl shift enter", "copy"), [chosen[2]])
  assert.equal(K.enterAction(chosen, 2), chosen[2])
})
