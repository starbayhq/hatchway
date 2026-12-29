import QtQuick

// The launcher's one-line text field: the search text, an argument pill or a
// popup's filter. Typing, selecting, word movement, undo, dead keys and
// input-method text are Qt's own. This adds the caret, the placeholder, clean
// pasted text and the few editing keys Qt doesn't know.
TextInput {
  id: field

  // The owner's text. An edit goes out through edited(); the owner stores it
  // and it comes back in here, so the text lives in one place.
  property string value: ""
  property string placeholder: ""
  Accessible.name: field.placeholder
  property real placeholderOpacity: 0.45
  // For a field sized to its content, like an argument pill.
  readonly property real fittedWidth: Math.ceil(Math.max(field.contentWidth, hint.implicitWidth + hint.anchors.leftMargin)) + field.caretWidth
  // Whether typing lands here. Only this field shows a caret. Not activeFocus:
  // that turns on a few frames after the launcher shows.
  property bool active: false
  // Text can arrive without a key press (input methods, dictation, middle
  // click), so a dialog over the field locks it. readOnly would also move the
  // caret to the end.
  property bool locked: false
  // An alias is a single word.
  property bool allowSpaces: true
  // A query can be opened as a URL, saved or passed on to a command.
  property bool requireWhole: false
  property bool replacing: false
  readonly property int limit: 2000
  // Which Ctrl keys step the caret: "emacs" B/F, "vim-motions" H/L.
  property string caretKeys: "emacs"
  property color caretColor: field.color
  property int caretWidth: 2
  // Sees every key first and returns true for the ones it handled.
  property var keyFilter: null

  signal edited(string text)
  signal tooLong()
  signal pressed()
  signal keyReleased(int key)

  clip: true
  selectByMouse: true
  // The highlight survives a visit to the action panel.
  persistentSelection: true
  selectionColor: Qt.alpha(field.color, 0.2)
  selectedTextColor: field.color
  horizontalAlignment: TextInput.AlignLeft
  verticalAlignment: TextInput.AlignVCenter
  // Room for the caret after the last character of text that fills the field.
  rightPadding: field.caretWidth
  // Far beyond any search, and short enough that a huge paste can't stall it.
  // One extra slot lets us catch an overflowing native paste too.
  maximumLength: field.limit + (field.requireWhole ? 1 : 0)

  // One line, and no half of an emoji: a URL can't be made from that.
  function clean(text) {
    return String(text).replace(field.allowSpaces ? /[\r\n\u2028\u2029]+/g : /\s+/g, field.allowSpaces ? " " : "")
      .replace(/[\uD800-\uDBFF](?![\uDC00-\uDFFF])/g, "").replace(/(^|[^\uD800-\uDBFF])[\uDC00-\uDFFF]+/g, "$1")
  }

  onValueChanged: if (field.text !== field.value) field.text = field.value
  onTextChanged: {
    field.holdCaret()
    if (field.replacing || field.text === field.value) return
    if (field.locked || (field.requireWhole && field.text.length > field.limit)) {
      var place = field.cursorPosition - field.text.length + field.value.length
      field.text = field.value
      field.cursorPosition = Math.max(0, place)
      if (!field.locked) field.tooLong()
      return
    }
    var text = field.clean(field.text)
    if (text !== field.text) {
      var at = field.clean(field.text.slice(0, field.cursorPosition)).length
      field.text = text
      field.cursorPosition = at
      return
    }
    field.edited(text)
  }

  // Puts text at the caret, over any selection.
  function insertText(text) {
    if (field.readOnly || field.locked) return
    var from = field.selectionStart, to = field.selectionEnd
    var room = field.limit - field.length + to - from
    text = field.clean(text)
    if (text.length > room) {
      if (field.requireWhole) { field.tooLong(); return }
      text = field.clean(text.slice(0, room))
    }
    if (!text) return
    field.startUndoStep()
    if (from < to) {
      // Don't search for the intermediate text or discard a command's
      // arguments while replacing the selection with the same query.
      field.replacing = true
      field.remove(from, to)
      field.replacing = false
    }
    field.insert(field.cursorPosition, text)
  }

  function removeRange(from, to) {
    if (field.readOnly || from >= to) return
    field.startUndoStep()
    field.remove(from, to)
  }

  // Deletes the selection, or back to `start` when there is none.
  function removeBack(start) {
    if (field.selectionStart < field.selectionEnd) field.removeRange(field.selectionStart, field.selectionEnd)
    else field.removeRange(start, field.cursorPosition)
  }

  // Qt folds insert() and remove() into the typing before them, so one Ctrl+Z
  // would take back both. A caret move ends that step (and the selection).
  function startUndoStep() {
    var at = field.cursorPosition
    field.cursorPosition = at > 0 ? 0 : field.length
    field.cursorPosition = at
  }

  // One character left or right; Qt offers this only as a key press.
  function stepCaret(direction) {
    if (field.selectionStart < field.selectionEnd) field.cursorPosition = direction < 0 ? field.selectionStart : field.selectionEnd
    else field.cursorPosition = field.characterFrom(field.cursorPosition, direction)
  }

  // Every position inside an emoji or an accented letter has the x of its end.
  function characterFrom(at, direction) {
    function x(at) { return field.positionToRectangle(at).x }
    if (direction > 0) {
      if (at < field.length) at++
      while (at < field.length && x(at + 1) === x(at)) at++
    } else {
      var from = x(at)
      if (at > 0) at--
      while (at > 0 && x(at) === from) at--
    }
    return at
  }

  // The start of the word before the caret, or the end of the one after it.
  // Spaces and punctuation separate words. QML's regexes don't know \p{L}.
  function wordEdge(direction) {
    var separator = /[\s!-/:-@\[-^`{-~\u00a0-\u00bf\u2000-\u206f\u3000-\u303f]/
    var at = field.cursorPosition, text = field.text
    function next() { return text.charAt(direction < 0 ? at - 1 : at) }
    while (next() && separator.test(next())) at += direction
    while (next() && !separator.test(next())) at += direction
    return at
  }

  function editingKey(event) {
    var modifiers = event.modifiers & ~Qt.KeypadModifier
    var key = event.key
    // By the word with Alt, as on a Mac. Qt knows only Ctrl.
    if ((modifiers & ~Qt.ShiftModifier) === Qt.AltModifier) {
      var side = key === Qt.Key_Left || key === Qt.Key_Backspace ? -1 : key === Qt.Key_Right || key === Qt.Key_Delete ? 1 : 0
      if (side && (key === Qt.Key_Left || key === Qt.Key_Right)) {
        if (modifiers & Qt.ShiftModifier) field.moveCursorSelection(field.wordEdge(side), TextInput.SelectCharacters)
        else field.cursorPosition = field.wordEdge(side)
        return true
      }
      if (side && field.selectionStart < field.selectionEnd) field.removeRange(field.selectionStart, field.selectionEnd)
      else if (side) field.removeRange(Math.min(field.cursorPosition, field.wordEdge(side)), Math.max(field.cursorPosition, field.wordEdge(side)))
      if (side) return true
    }
    if (modifiers === Qt.ControlModifier) {
      // Clear all, as Omarchy's filters do. Ctrl+Z brings it back.
      if (key === Qt.Key_U) { field.removeRange(0, field.length); return true }
      // The shell's word rubout: back to the previous space.
      if (key === Qt.Key_W) {
        field.removeBack(field.text.slice(0, field.cursorPosition).replace(/\s+$/, "").replace(/\S+$/, "").length)
        return true
      }
      var vim = field.caretKeys === "vim-motions"
      if (key === (vim ? Qt.Key_H : Qt.Key_B)) { field.stepCaret(-1); return true }
      if (key === (vim ? Qt.Key_L : Qt.Key_F)) { field.stepCaret(1); return true }
    }
    // Omarchy's universal clipboard keys. The "hatchway" submap lets them
    // through raw instead of turning them into the app's own shortcuts.
    if (modifiers === Qt.MetaModifier) {
      if (key === Qt.Key_A) { field.selectAll(); return true }
      if (key === Qt.Key_C) { field.copy(); return true }
      if (key === Qt.Key_X) { field.cut(); return true }
      if (key === Qt.Key_Backspace) { field.removeBack(0); return true }
    }
    // Other Alt and Super chords are shortcuts, never text, and Tab never
    // leaves for another item.
    return (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0 || key === Qt.Key_Tab || key === Qt.Key_Backtab
  }

  Keys.priority: Keys.BeforeItem
  Keys.onPressed: function(event) {
    event.accepted = (field.keyFilter ? field.keyFilter(event) === true : false) || field.editingKey(event)
  }

  Keys.onReleased: function(event) { if (!event.isAutoRepeat) field.keyReleased(event.key) }

  // Solid while typing or moving, blinking once idle.
  property bool caretOn: true
  function holdCaret() {
    field.caretOn = true
    if (blink.running) blink.restart()
  }
  onCursorPositionChanged: field.holdCaret()
  onActiveChanged: field.holdCaret()

  Timer {
    id: blink
    interval: Math.max(100, Application.styleHints.cursorFlashTime / 2)
    running: field.active && !field.readOnly && Application.styleHints.cursorFlashTime > 0
    repeat: true
    onTriggered: field.caretOn = !field.caretOn
  }

  // TextInput moves this and gives it the line's height.
  cursorDelegate: Item {
    width: field.caretWidth
    Rectangle {
      objectName: "caret"
      width: field.caretWidth
      height: Math.min(parent.height, Math.round(field.font.pixelSize * 1.3))
      anchors.verticalCenter: parent.verticalCenter
      color: field.caretColor
      visible: field.active && !field.readOnly && field.caretOn && field.selectionStart === field.selectionEnd
    }
  }

  Text {
    id: hint
    anchors.fill: parent
    // Clear of the caret, which stands where the text will start.
    anchors.leftMargin: field.caretWidth + 1
    visible: !field.text && !field.preeditText
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    text: field.placeholder
    color: field.color
    opacity: field.placeholderOpacity
    font: field.font
    elide: Text.ElideRight
  }

  HoverHandler { cursorShape: field.readOnly ? Qt.PointingHandCursor : Qt.IBeamCursor }
  // A passive look at presses; the field itself places the caret.
  TapHandler { onPressedChanged: if (pressed) field.pressed() }
}
