import QtQuick
import Quickshell
import qs.Commons
import "../core/Highlight.js" as Highlight

// One line of the list: a result, a section title, the calculator's answer or
// a line of the emoji grid.
Item {
  id: row

  required property int index
  required property string rowKind
  required property string itemId
  required property string targetKey
  required property string title
  required property string subtitle
  required property string glyph
  required property string glyphFont
  required property string iconName
  required property string typeLabel
  required property string alias
  required property string hotkey
  required property bool checked
  required property bool iconless
  required property bool disabled
  required property bool fallback
  required property bool favorite
  required property string calcInput
  required property string calcResult
  required property string calcInputCaption
  required property string calcResultCaption
  required property string cellsJson

  // Grid line (rowKind "cells"): up to `columns` cells; the
  // selected one is selectedColumn.
  property int selectedColumn: 0
  property int columns: 8
  readonly property var cells: row.isGrid && row.cellsJson ? JSON.parse(row.cellsJson) : []
  readonly property real cellWidth: row.width / row.columns
  function columnAt(x) { return Math.max(0, Math.min(row.cells.length - 1, Math.floor(x / row.cellWidth))) }

  property bool selected: false
  // The query the rows on screen answer, for marking what it matched.
  property string query: ""
  // An application with a window open. Bound to Backend.runningApps, not part
  // of the row data, so windows come and go without touching the list.
  property bool running: false
  // 1-9 shows that number in place of the type label; 0 shows the label.
  property int shortcutNumber: 0
  // Text and accent on this row's own background.
  readonly property color ink: row.selected ? Look.selectedForeground : Look.foreground
  readonly property color mark: row.selected ? Look.selectedAccent : Look.accent
  property var appLibrary: null

  // What a press lands on. The list can change before the release, and the
  // click must not go to whatever took the place.
  function keyAt(x) {
    var cell = row.cells[row.columnAt(x)]
    return cell ? cell.id : row.itemId + "\n" + row.targetKey
  }

  signal hovered(var mouse)
  signal clicked(int column)

  readonly property bool isSection: row.rowKind === "section"
  readonly property bool isCalculator: row.rowKind === "calculator"
  readonly property bool isGrid: row.rowKind === "cells"
  // When a list becomes a grid its old delegates outnumber the taller
  // lines that fit. Avoid decoding their glyphs before Qt recycles them.
  readonly property bool gridVisible: row.isGrid && ListView.view
    && row.y < ListView.view.contentY + ListView.view.height && row.y + row.height > ListView.view.contentY
  readonly property bool isItem: !row.isSection && !row.isCalculator && !row.isGrid

  readonly property string needle: row.query.trim()
  // A row found by its alias marks the badge, not letters of the title. The
  // fallback searches take any query, so nothing in them matched it.
  readonly property bool aliasMatched: row.needle.length > 0 && row.alias.indexOf(row.needle.toLowerCase()) === 0
  // Keep the title and its ranges together so reusing a row never formats
  // a new title with the previous title's ranges.
  readonly property var match: row.isItem && row.needle && !row.aliasMatched && !row.fallback
    ? { title: row.title, ranges: Highlight.ranges(row.title, row.needle) } : null
  // With a query every title steps back a little and the matched characters
  // stay at full strength, so a row found by a keyword doesn't stand out.
  readonly property color titleColor: row.needle ? Util.alpha(row.ink, row.selected ? 0.78 : 0.7) : row.ink
  // Beside a detail pane.
  readonly property bool narrow: row.width < Look.px(500)
  // Two quicklinks can have the same name. Keep their hosts visible
  // in a narrow list, even if that costs the "Quicklink" label.
  readonly property bool webQuicklink: row.typeLabel === "Quicklink" || row.itemId.startsWith("fallback:quicklink:")
  // Subtitle, marks and type label; the last two a step quieter still.
  readonly property real quiet: row.selected ? 0.65 : 0.55

  width: ListView.view ? ListView.view.width : 0
  height: row.isSection ? Look.px(row.title ? 30 : 6) : row.isCalculator ? Look.px(118) : row.isGrid ? Math.round(row.cellWidth * 0.86) : Look.px(42)

  // The emoji grid: a tile per emoji, the
  // selected one filled and outlined.
  Repeater {
    // Keep the tiles when a search just changes which emoji they show.
    model: row.cells.length

    Rectangle {
      required property int index
      readonly property bool current: row.selected && index === row.selectedColumn
      x: index * row.cellWidth + Look.px(3)
      y: Look.px(3)
      width: row.cellWidth - Look.px(6)
      height: row.height - Look.px(6)
      radius: Style.cornerRadius
      color: current ? Look.selectedBackground : Util.alpha(row.ink, 0.04)
      border.width: current ? Math.max(1, Style.space(2)) : 0
      border.color: row.mark

      Text {
        objectName: "emojiGlyph"
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: row.gridVisible ? row.cells[index]?.symbol || "" : ""
        font.pixelSize: Math.round(parent.height * 0.5)
      }
    }
  }

  // The inline calculator: question on the left,
  // answer on the right, each with a caption, an arrow between them.
  Loader {
    active: row.isCalculator
    anchors.fill: parent
    sourceComponent: Rectangle {
      radius: Style.cornerRadius
      color: row.selected ? Look.selectedBackground : Util.alpha(row.ink, 0.04)
      border.width: 1
      border.color: Util.alpha(row.ink, row.selected ? 0 : 0.08)

      Repeater {
        model: [
          { text: row.calcInput, caption: row.calcInputCaption, answer: false },
          { text: row.calcResult, caption: row.calcResultCaption, answer: true }
        ]

        Item {
          required property var modelData
          x: modelData.answer ? parent.width / 2 + Look.px(20) : 0
          width: parent.width / 2 - Look.px(20)
          height: parent.height

          Label {
            id: calcText
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Look.px(10)
            width: parent.width - Look.px(24)
            horizontalAlignment: Text.AlignHCenter
            size: Style.font.heading * 1.25
            text: modelData.text
            color: modelData.answer && row.selected ? row.mark : row.ink
            font.weight: modelData.answer ? Font.DemiBold : Font.Normal
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.round(Style.font.body * Look.zoom)
            elide: Text.ElideRight
          }

          Rectangle {
            visible: modelData.caption.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: calcText.bottom
            anchors.topMargin: Look.px(8)
            width: Math.min(captionText.implicitWidth + Look.px(16), parent.width - Look.px(24))
            height: captionText.implicitHeight + Look.px(6)
            radius: height / 2
            color: Util.alpha(row.ink, 0.08)

            Label {
              id: captionText
              anchors.centerIn: parent
              width: Math.min(implicitWidth, parent.parent.width - Look.px(40))
              size: Style.font.caption
              text: modelData.caption
              color: row.ink
              opacity: 0.7
              elide: Text.ElideRight
            }
          }
        }
      }

      Rectangle {
        anchors.centerIn: parent
        width: Look.px(28)
        height: Look.px(28)
        radius: width / 2
        color: Util.alpha(row.ink, 0.08)

        Label {
          anchors.centerIn: parent
          size: Style.font.body
          text: "→"
          color: row.ink
          opacity: 0.7
        }
      }

      NumberHint {
        anchors.top: parent.top
        anchors.topMargin: Look.px(10)
        anchors.rightMargin: Look.px(12)
      }
    }
  }

  // The number that opens this row while Ctrl is held.
  component NumberHint: Loader {
    active: row.shortcutNumber > 0
    anchors.right: parent.right
    sourceComponent: KeyHint {
      keys: String(row.shortcutNumber)
      color: row.ink
    }
  }

  Label {
    visible: row.isSection && row.title.length > 0
    anchors.left: parent.left
    anchors.leftMargin: Look.px(12)
    anchors.right: parent.right
    anchors.rightMargin: Look.px(12)
    horizontalAlignment: Text.AlignLeft
    elide: Text.ElideMiddle
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Look.px(6)
    size: Style.font.caption
    text: row.isSection ? row.title : ""
    color: row.ink
    opacity: 0.5
    font.weight: Font.DemiBold
  }

  Rectangle {
    visible: row.isItem
    anchors.fill: parent
    radius: Style.cornerRadius
    color: row.selected ? Look.selectedBackground : "transparent"
    opacity: row.disabled ? 0.45 : 1

    Item {
      id: iconBox
      width: row.iconless ? 0 : Look.px(22)
      height: Look.px(22)
      anchors.left: parent.left
      anchors.leftMargin: Look.px(12)
      anchors.verticalCenter: parent.verticalCenter

      Image {
        id: icon
        // Not `visible`: that turns false whenever the launcher hides, which
        // dropped every icon and reloaded it blank on the next open.
        readonly property bool wanted: row.iconName.length > 0 && row.glyph.length === 0
        anchors.fill: parent
        visible: wanted
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        // Keep the old icon while a new source or size decodes, instead of a
        // blank frame (Qt 6.8+).
        retainWhileLoading: true
        sourceSize.width: width * Screen.devicePixelRatio
        sourceSize.height: height * Screen.devicePixelRatio
        source: !wanted ? "" : (row.appLibrary ? row.appLibrary.iconSource(row.iconName) : Quickshell.iconPath(row.iconName, "application-x-executable"))
      }

      Label {
        anchors.centerIn: parent
        // A window stands in for an icon the theme doesn't have.
        visible: row.glyph.length > 0 || icon.status === Image.Error
        text: row.glyph || "\uf2d0"   // nf-fa-window_maximize
        color: row.selected ? row.mark : row.ink
        font.family: row.glyphFont || Look.fontFamily
        font.pixelSize: row.glyphFont === "omarchy" ? Look.px(14) : Look.px(17)
      }

      // As under a dock icon: this app has a window open.
      Rectangle {
        visible: row.running
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: Look.px(3)
        width: Look.px(4)
        height: width
        radius: width / 2
        color: row.ink
        opacity: row.quiet
      }
    }

    // The type label's column. In a full-width list it is as wide as the
    // longest label, so the marks to its left line up between rows. A number
    // hint takes the label's place without moving anything, except beside a
    // detail pane, where a row without a label needs the room for its title.
    Item {
      id: labelColumn
      anchors.right: parent.right
      anchors.rightMargin: Look.px(12)
      height: parent.height
      width: row.narrow && !typeText.text && !row.shortcutNumber ? 0 : Math.ceil(Math.max(Look.px(18), typeText.implicitWidth, row.typeLabel && !row.narrow ? longestLabel.advanceWidth : 0))

      TextMetrics {
        id: longestLabel
        font: typeText.font
        text: "Script Command"
      }

      Label {
        id: typeText
        visible: row.shortcutNumber === 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: row.narrow && row.webQuicklink ? "" : row.typeLabel
        color: row.ink
        opacity: row.quiet - 0.05
      }

      NumberHint { anchors.verticalCenter: parent.verticalCenter }
    }

    Row {
      id: marks
      anchors.right: labelColumn.left
      anchors.rightMargin: Look.px(hotkeyHint.visible && !row.typeLabel ? 6 : 10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Look.px(8)

      KeyHint {
        id: hotkeyHint
        visible: row.hotkey.length > 0 && !row.narrow
        anchors.verticalCenter: parent.verticalCenter
        opacity: 0.7
        keys: row.hotkey
        color: row.ink
      }

      Rectangle {
        visible: row.alias.length > 0
        anchors.verticalCenter: parent.verticalCenter
        height: aliasText.implicitHeight + Look.px(4)
        width: Math.ceil(aliasText.implicitWidth) + Look.px(10)
        radius: Look.px(4)
        color: Util.alpha(row.ink, row.aliasMatched ? 0.12 : 0)
        border.width: 1
        border.color: Util.alpha(row.ink, row.aliasMatched ? 0.4 : 0.2)

        Label {
          id: aliasText
          anchors.centerIn: parent
          size: Style.font.caption
          text: row.alias
          color: row.ink
          opacity: row.aliasMatched ? 1 : 0.6
        }
      }

      Label {
        visible: row.favorite
        anchors.verticalCenter: parent.verticalCenter
        width: Look.px(12)
        horizontalAlignment: Text.AlignHCenter
        size: Style.font.caption
        text: "\uf005"                     // nf-fa-star
        color: row.ink
        opacity: row.quiet - 0.1
      }

      Label {
        visible: row.checked
        anchors.verticalCenter: parent.verticalCenter
        width: Look.px(12)
        horizontalAlignment: Text.AlignHCenter
        size: Style.font.body
        text: "✓"
        color: row.mark
      }
    }

    Item {
      id: texts
      anchors.left: iconBox.right
      anchors.leftMargin: row.iconless ? 0 : Look.px(10)
      anchors.right: marks.left
      anchors.rightMargin: marks.width > 0 ? Look.px(10) : 0
      height: parent.height

      // What a long title leaves the subtitle: all it needs, up to a third.
      // Beside a detail pane the whole width goes to the title first.
      readonly property real gap: row.subtitle ? Look.px(8) : 0
      readonly property real reserved: row.subtitle && (!row.narrow || row.webQuicklink) ? Math.min(Math.ceil(wholeSubtitle.advanceWidth) + 1, Math.round(width / 3)) : 0

      TextMetrics {
        id: wholeSubtitle
        font: subtitleText.font
        text: row.subtitle
      }

      Label {
        id: titleText
        anchors.verticalCenter: parent.verticalCenter
        // StyledText, since PlainText items per run can't share kerning or one
        // ellipsis. Escape every title, marked or not.
        textFormat: Text.StyledText
        text: !row.isItem ? "" : row.match ? Highlight.markup(row.match.title, row.match.ranges, row.ink) : Highlight.escape(row.title)
        // Set, so right-to-left text stays beside its icon and title.
        horizontalAlignment: Text.AlignLeft
        color: row.titleColor
        size: Style.font.title
        // A colour change ends kerning at that letter, which would nudge the
        // rest of the title in a proportional font as the match grows.
        font.kerning: false
        elide: Text.ElideRight
        width: Math.max(0, Math.min(Math.ceil(implicitWidth), texts.width - texts.gap - texts.reserved))
      }

      Label {
        id: subtitleText
        visible: row.subtitle.length > 0 && (width >= implicitWidth || width > Look.px(30))
        anchors.left: titleText.right
        anchors.leftMargin: texts.gap
        anchors.right: parent.right
        anchors.baseline: titleText.baseline
        size: Style.font.body
        text: Highlight.crumbs(row.subtitle)
        horizontalAlignment: Text.AlignLeft
        color: row.ink
        opacity: row.quiet
        elide: Text.ElideRight
      }
    }
  }

  MouseArea {
    width: row.isGrid ? row.cellWidth * row.cells.length : row.width
    height: row.height
    enabled: !row.isSection
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPositionChanged: function(mouse) { row.hovered(mouse) }
    property string pressedKey: ""
    onPressed: function(mouse) { pressedKey = row.keyAt(mouse.x) }
    onClicked: function(mouse) { if (row.keyAt(mouse.x) === pressedKey) row.clicked(row.columnAt(mouse.x)) }
  }
}
