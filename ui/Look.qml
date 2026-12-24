pragma Singleton
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../core/Contrast.js" as Contrast

// What everything in here is drawn with: the colors of the theme's menu, its
// font and the launcher's zoom.
QtObject {
  id: look

  // LauncherWindow keeps this at the setting.
  property real zoom: 1
  function px(v) { return Math.round(Style.space(v) * look.zoom) }

  readonly property string fontFamily: Style.font.menuFamily
  readonly property color background: Commons.Color.menu.background
  readonly property color foreground: Commons.Color.menu.text
  readonly property color opaque: Util.alpha(look.background, 1)
  // A popup is solid even on a see-through menu background, and a step off the
  // list behind it: on black themes a shadow doesn't show.
  readonly property color popup: Qt.tint(look.opaque, Util.alpha(look.foreground, 0.03))

  // A theme's selected row can be the other way round from the rest of the menu,
  // light where that is dark. So text on it, and the accent off it, are only
  // used where they can be read (WCAG: 4.5 for text, 3 for marks).
  readonly property color selectedBackground: Commons.Color.menu.selectedBackground
  readonly property color selectedForeground: look.readable([look.foreground, Commons.Color.menu.selectedText], look.selectedBackground, 4.5)
  readonly property color accent: look.readable(look.accents, look.background, 3)
  readonly property color selectedAccent: look.readable(look.accents, look.selectedBackground, 3)
  readonly property var accents: [Commons.Color.menu.selectedText, Commons.Color.accent, look.foreground]
  function readable(colors, fill, least) { return Contrast.readable(colors, Contrast.over(fill, look.opaque), least) }
}
