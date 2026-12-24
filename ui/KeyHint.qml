import QtQuick
import qs.Commons

// A shortcut as key caps, from its keys with a space between them.
Row {
  id: hint

  property string keys: ""
  property color color: Look.foreground

  spacing: Math.max(2, Look.px(3))

  // Every cap is as tall as the font's own line. A key drawn from a fallback
  // font brings other metrics, and its cap would stand taller than the rest.
  FontMetrics {
    id: metrics
    font.family: Look.fontFamily
    font.pixelSize: Math.round(Style.font.caption * Look.zoom)
  }

  Repeater {
    model: hint.keys ? hint.keys.split(" ") : []

    Rectangle {
      required property string modelData
      height: Math.round(metrics.height) + Look.px(4)
      // Single keys are square, so they line up down a list of shortcuts.
      width: modelData.length === 1 ? height : Math.round(label.implicitWidth) + Look.px(10)
      radius: Look.px(4)
      color: Util.alpha(hint.color, 0.1)

      Text {
        id: label
        anchors.centerIn: parent
        textFormat: Text.PlainText
        // Few fonts have ↵; the Nerd Font key matches the action icons.
        text: parent.modelData === "↵" ? "\udb80\udf11" : parent.modelData   // nf-md-keyboard_return
        color: hint.color
        opacity: 0.75
        font: metrics.font
      }
    }
  }
}
