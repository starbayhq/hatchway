import QtQuick
import qs.Commons

// Everything a script prints, as it arrives (ScriptRunner). It stays at the end
// until you scroll away from there.
Flickable {
  id: view

  required property var session
  readonly property var run: view.session.spec.run || null
  property bool following: true

  visible: !!view.run
  clip: true
  contentWidth: width
  contentHeight: text.height
  boundsBehavior: Flickable.StopAtBounds

  function scrollTo(y) { view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, y)) }
  onRunChanged: view.following = true
  onContentHeightChanged: if (view.following) view.scrollTo(Infinity)
  onMovementEnded: view.following = view.atYEnd
  Connections {
    target: view.session
    function onScrolled(steps) {
      view.scrollTo(view.contentY + steps * view.height / 10)
      view.following = view.atYEnd
    }
  }

  Binding { target: view.run; property: "watched"; value: view.session.shown }

  Label {
    id: text
    width: view.width
    text: !view.run ? "" : view.run.output || (view.run.running ? "" : "No output")
    wrapMode: Text.Wrap
    font.family: Style.fontFamily
  }
}
