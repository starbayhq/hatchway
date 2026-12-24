import QtQuick
import qs.Commons

// Plain text in the menu's font and color.
Text {
  // One of Style.font's sizes, before the zoom.
  property real size: Style.font.bodySmall

  textFormat: Text.PlainText
  color: Look.foreground
  font.family: Look.fontFamily
  font.pixelSize: Math.round(size * Look.zoom)
}
