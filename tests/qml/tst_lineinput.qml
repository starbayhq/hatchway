import QtQuick
import QtTest
import "../../ui"

// What search-field.case.sh can't see: undo steps, whole characters, odd text,
// a locked field and the clipboard's side of a password.
Item {
  id: root
  width: 400
  height: 80

  property string stored: ""

  LineInput {
    id: field
    width: 200
    height: 40
    focus: true
    active: true
    value: root.stored
    font.pixelSize: 16
    onEdited: function(text) { root.stored = text }
  }

  TextEdit { id: clipboard; visible: false }
  SignalSpy { id: edits; target: field; signalName: "edited" }

  TestCase {
    name: "LineInput"
    when: windowShown

    function init() {
      field.locked = false
      field.requireWhole = false
      field.allowSpaces = true
      field.caretKeys = "emacs"
      field.echoMode = TextInput.Normal
      root.stored = "x"
      root.stored = ""
      field.forceActiveFocus()
    }

    function type(text) { for (var i = 0; i < text.length; i++) keyClick(text[i]) }
    function setClipboard(text) { clipboard.text = text; clipboard.selectAll(); clipboard.copy() }
    // Where the caret stands after each press.
    function places(key, modifiers, times) { var out = []; for (var i = 0; i < times; i++) { keyClick(key, modifiers); out.push(field.cursorPosition) } return out.join() }

    function test_alt_moves_selects_and_deletes_by_word() {
      field.insertText("open my-file, 日本 née")
      var alt = Qt.AltModifier, shift = Qt.AltModifier | Qt.ShiftModifier
      compare(places(Qt.Key_Left, alt, 6), "17,14,8,5,0,0")
      compare(places(Qt.Key_Right, alt, 6), "4,7,12,16,20,20")
      places(Qt.Key_Left, shift, 2)
      compare(field.selectedText, "日本 née")
      keyClick(Qt.Key_Right, shift)
      compare(field.selectedText, " née")
      for (var i = 0; i < 3; i++) keyClick(Qt.Key_Backspace, alt)
      compare(root.stored, "open my-")
      keyClick(Qt.Key_Home)
      keyClick(Qt.Key_Delete, alt)
      compare(root.stored, " my-")
    }

    function test_undo_takes_back_one_step_data() {
      return [
        { tag: "clear", act: function() { keyClick(Qt.Key_U, Qt.ControlModifier) }, after: "" },
        { tag: "word rubout", act: function() { keyClick(Qt.Key_W, Qt.ControlModifier) }, after: "one " },
        { tag: "delete to start", act: function() { keyClick(Qt.Key_Backspace, Qt.MetaModifier) }, after: "" },
        { tag: "paste over selection", act: function() { field.select(0, 3); field.insertText("six") }, after: "six two" }
      ]
    }
    function test_undo_takes_back_one_step(data) {
      type("one two")
      data.act()
      compare(root.stored, data.after)
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(root.stored, "one two")
    }

    function test_alt_super_and_tab_never_type() {
      type("a")
      keyClick("x", Qt.AltModifier)
      keyClick("y", Qt.MetaModifier)
      keyClick(Qt.Key_Tab)
      keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
      compare(root.stored, "a")
      verify(field.activeFocus)
    }

    function test_text_becomes_one_clean_line() {
      field.insertText("<b>你好</b> $(id)\r\nsecond\nthird\u2028fourth")
      compare(root.stored, "<b>你好</b> $(id) second third fourth")
      root.stored = "ad"
      field.cursorPosition = 1
      setClipboard("b\r\n\nc")
      field.paste()
      compare(root.stored, "ab cd", "text that didn't come through insertText")
      compare(field.cursorPosition, 4)
      root.stored = ""
      field.insertText("a".repeat(1999) + "🔥🔥")
      compare(field.length, 1999, "a cut never leaves half an emoji")
      root.stored = ""
      field.insertText("a\uD83Db\uDD25c🔥")
      compare(root.stored, "abc🔥")
      root.stored = ""
      field.allowSpaces = false
      field.insertText("an alias\nis one\tword")
      compare(root.stored, "analiasisoneword")
    }

    function test_whole_value_or_no_edit() {
      field.requireWhole = true
      type("abc")
      field.select(1, 2)
      field.insertText("x".repeat(1999))
      compare([field.text, root.stored, field.selectedText], ["abc", "abc", "b"])
      edits.clear()
      field.insertText("x".repeat(1998))
      compare(field.length, 2000)
      compare(edits.count, 1, "a replacement starts just one search")
      keyClick(Qt.Key_Z, Qt.ControlModifier)
      compare(root.stored, "abc")
      setClipboard("x".repeat(2001))
      field.paste()
      compare([field.text, root.stored], ["abc", "abc"], "a native paste also stays whole")
    }

    function test_locked_field_refuses_text() {
      type("abc")
      field.locked = true
      setClipboard("zzz")
      field.paste()
      field.insertText("zzz")
      compare([field.text, root.stored], ["abc", "abc"])
    }

    // As the arrow keys do, which are Qt's.
    function test_caret_keys_step_over_whole_characters_data() {
      return [{ tag: "emacs", back: Qt.Key_B, forward: Qt.Key_F }, { tag: "vim-motions", back: Qt.Key_H, forward: Qt.Key_L }]
    }
    function test_caret_keys_step_over_whole_characters(data) {
      field.caretKeys = data.tag
      root.stored = "a👨‍👩‍👧e\u0301👍🏽z"
      field.cursorPosition = 0
      var arrows = places(Qt.Key_Right, Qt.NoModifier, 6)
      field.cursorPosition = 0
      compare(places(data.forward, Qt.ControlModifier, 6), arrows)
      arrows = places(Qt.Key_Left, Qt.NoModifier, 6)
      field.cursorPosition = field.length
      compare(places(data.back, Qt.ControlModifier, 6), arrows)
    }

    function test_password_is_never_copied() {
      field.echoMode = TextInput.Password
      type("secret")
      setClipboard("before")
      field.selectAll()
      keyClick(Qt.Key_C, Qt.ControlModifier)
      keyClick(Qt.Key_C, Qt.MetaModifier)
      clipboard.text = ""
      clipboard.paste()
      compare(clipboard.text, "before")
    }
  }
}
