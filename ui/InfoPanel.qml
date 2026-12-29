import QtQuick
import qs.Commons

// About a result (Ctrl+Shift+K) or the shortcuts available here (F1).
Rectangle {
  id: panel
  objectName: "infoPanel"

  property string title: ""
  property var rows: []
  property bool keys: false
  required property real maximumHeight
  readonly property bool stacked: width < Look.px(300)
  readonly property real labelWidth: Look.px(panel.keys ? 118 : 100)

  height: Math.min(panel.maximumHeight, heading.height + rule.height + details.implicitHeight + 2 * (Look.px(12) + Look.px(6)))
  radius: Style.cornerRadius
  color: Look.popup
  border.width: 1
  border.color: Util.alpha(Look.foreground, 0.15)

  MouseArea {
    anchors.fill: parent
    onWheel: function(wheel) { wheel.accepted = true }
  }

  // Keep the title in sight while reading long values on a small screen.
  Label {
    id: heading
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Look.px(12)
    size: Style.font.body
    text: panel.title
    elide: Text.ElideRight
    font.bold: true
  }

  Rectangle {
    id: rule
    x: heading.x
    y: heading.y + heading.height + Look.px(6)
    width: heading.width
    height: 1
    color: Util.alpha(Look.foreground, 0.1)
  }

  function scroll(steps) { details.scroll(steps) }

  ScrollColumn {
    id: details
    viewportName: "aboutDetails"
    x: heading.x
    width: heading.width
    anchors.top: rule.bottom
    anchors.topMargin: Look.px(6)
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Look.px(12)
    spacing: Look.px(6)

    Repeater {
      model: panel.rows

      Grid {
        required property var modelData
        columns: panel.stacked ? 1 : 2
        columnSpacing: Look.px(10)
        rowSpacing: Look.px(2)

        Label {
          width: panel.stacked ? details.width : panel.labelWidth
          text: modelData.label
          opacity: panel.keys ? 0.8 : 0.55
          wrapMode: Text.Wrap
        }
        Label {
          width: panel.stacked ? details.width : details.width - panel.labelWidth - Look.px(10)
          text: modelData.value
          wrapMode: Text.Wrap
        }
      }
    }
  }
}
