import QtQuick
import qs.Commons

// The About panel (Ctrl+Shift+K): label/value rows describing the selected
// row (RootSearch.aboutFor).
Rectangle {
  id: panel

  property string title: ""
  property var rows: []

  height: content.implicitHeight + Look.px(24)
  radius: Style.cornerRadius
  color: Look.background
  border.width: 1
  border.color: Util.alpha(Look.foreground, 0.15)

  MouseArea { anchors.fill: parent }

  Column {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Look.px(12)
    spacing: Look.px(6)

    Label {
      width: parent.width
      size: Style.font.body
      text: panel.title
      elide: Text.ElideRight
      font.bold: true
    }

    Rectangle {
      width: parent.width
      height: 1
      color: Util.alpha(Look.foreground, 0.1)
    }

    Repeater {
      model: panel.rows

      Row {
        required property var modelData
        spacing: Look.px(10)

        Label {
          width: Look.px(100)
          text: modelData.label
          opacity: 0.55
          elide: Text.ElideRight
        }
        Label {
          width: content.width - Look.px(110)
          text: modelData.value
          wrapMode: Text.WrapAnywhere
          maximumLineCount: 4
          elide: Text.ElideRight
        }
      }
    }
  }
}
