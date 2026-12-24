const test = require("node:test")
const assert = require("node:assert/strict")
const K = require("../core/Keymap.js")

test("no key of the list also edits the text, moves or pastes", () => {
  const meanings = [Object.keys(K.GLOBAL), K.PASTE, Object.keys(K.LIST), K.EDITING, K.actionPanelKey(false), K.actionPanelKey(true)].flat()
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
