import QtQuick

// Copy the four drawings unchanged from starbay-branding/hatchway/.
Image {
  id: logo

  property real size: 0
  // On the wrong background the drawing's main shape disappears.
  readonly property bool onDark: (Look.background.r * 299 + Look.background.g * 587 + Look.background.b * 114) / 1000 < 0.5

  width: size
  height: size
  sourceSize.width: Math.round(size * Screen.devicePixelRatio)
  sourceSize.height: Math.round(size * Screen.devicePixelRatio)
  // The two-color drawing keeps the hatch open at the footer's 16 px.
  source: Qt.resolvedUrl("hatchway-" + (logo.size < 20 ? "small" : "logo") + (logo.onDark ? "-dark" : "") + ".svg")
}
