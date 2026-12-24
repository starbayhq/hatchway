import QtQuick
import qs.Commons

// A quiet button: a title, its key hint, or both. The footer and the empty
// states use it.
Rectangle {
  id: button

  property string title: ""
  property string keys: ""
  property bool outlined: false
  // Stays filled while what it opened is open.
  property bool held: false
  property real titleOpacity: 1
  property real maximumWidth: Infinity

  signal pressed()
  signal clicked()

  readonly property int padding: Look.px(button.outlined ? 10 : 6)
  readonly property real textRoom: button.maximumWidth - hint.width - (hint.visible ? row.spacing : 0) - button.padding * 2

  implicitWidth: row.implicitWidth + button.padding * 2
  implicitHeight: Look.px(28)
  radius: Math.min(Style.cornerRadius, height / 2)
  color: Util.alpha(Look.foreground, !button.enabled ? 0 : pointer.pressed ? 0.14 : pointer.containsMouse || button.held ? 0.08 : 0)
  border.width: button.outlined ? 1 : 0
  border.color: Util.alpha(Look.foreground, 0.15)
  opacity: button.enabled ? 1 : 0.4

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Look.px(8)

    Label {
      anchors.verticalCenter: parent.verticalCenter
      visible: text.length > 0 && button.textRoom > Look.px(24)
      width: Math.min(implicitWidth, Math.max(0, button.textRoom))
      text: button.title
      opacity: button.titleOpacity
      elide: Text.ElideRight
    }

    KeyHint {
      id: hint
      anchors.verticalCenter: parent.verticalCenter
      visible: button.keys.length > 0
      keys: button.keys
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: button.pressed()
    onClicked: button.clicked()
  }
}
