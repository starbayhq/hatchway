import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "../core/Icons.js" as Icons
import "../core/Keymap.js" as Keymap

Rectangle {
  id: panel

  required property var session
  property var actions: []
  property string placeholder: ""
  property string emptyText: ""
  property string filter: ""
  property int selectedIndex: 0
  readonly property alias field: filterInput
  // The most it may take of the card, which can be shorter than a full panel.
  property real maximumHeight: Infinity

  readonly property var visibleActions: Keymap.filterActions(panel.actions, panel.filter,
    panel.session.panelKind === "actions" ? panel.session.argAction : "")

  function rowHeight(a) { return Look.px(a.subtitle ? 52 : 34) }
  FontMetrics {
    id: titleMetrics
    font.family: Look.fontFamily
    font.pixelSize: Math.round(Style.font.body * Look.zoom)
  }
  readonly property int sectionGap: Look.px(9)
  // Added up here: ListView only estimates contentHeight for rows it hasn't built.
  readonly property int rowsHeight: {
    var rows = panel.visibleActions
    if (rows.length === 0) return Look.px(56)
    var height = 0
    for (var i = 0; i < rows.length; i++) {
      height += panel.rowHeight(rows[i])
      if (i && rows[i - 1].section !== rows[i].section) height += panel.sectionGap
    }
    return height
  }

  // Rows appear and move under a still pointer when the panel opens, filters
  // or scrolls; only a pointer that moves takes the selection. Measured in the
  // window, where a still pointer stays put while the panel changes size.
  Ui.PointerMoveGate {
    id: pointerGate
    referenceItem: panel.Window.contentItem
  }

  function select(index) {
    pointerGate.reset()
    panel.selectedIndex = index
    list.positionViewAtIndex(index, ListView.Contain)
  }

  function move(delta) {
    var n = panel.visibleActions.length
    if (n === 0) return
    // Arrow keys wrap. A page stops at the ends, as in the result list.
    var next = panel.selectedIndex + delta
    panel.select(Math.abs(delta) === 1 ? (next + n) % n : Math.max(0, Math.min(next, n - 1)))
  }

  function jumpSection(direction) {
    var rows = panel.visibleActions, at = panel.selectedIndex
    if (!rows.length) return
    var section = rows[at].section
    while (rows[at] && rows[at].section === section) at += direction
    if (at >= rows.length) return
    if (direction < 0) while (at > 0 && rows[at - 1].section === rows[at].section) at--
    panel.select(Math.max(0, at))
  }

  function activateSelected() {
    var a = panel.visibleActions[panel.selectedIndex]
    if (a) panel.session.activatePopup(a.id)
  }

  onFilterChanged: { panel.session.keepMoves(); pointerGate.reset(); selectedIndex = 0 }
  onActionsChanged: selectedIndex = 0

  height: Math.min(Look.px(360), panel.maximumHeight, panel.rowsHeight + separator.height + filterInput.height + Look.px(12))
  radius: Style.cornerRadius
  color: Look.popup
  border.width: 1
  border.color: Util.alpha(Look.foreground, 0.18)

  RectangularShadow {
    z: -1
    anchors.fill: parent
    radius: panel.radius
    offset.y: Look.px(4)
    blur: Look.px(20)
    color: Util.alpha("#000000", 0.28)
  }

  // Keeps clicks, scrolling and the cursor shape from the rows behind.
  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.ArrowCursor
    onWheel: function(wheel) { wheel.accepted = true }
  }

  ListView {
    id: list
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: separator.top
    anchors.margins: Look.px(6)
    clip: true
    model: panel.visibleActions
    boundsBehavior: Flickable.StopAtBounds

    delegate: Item {
      id: action
      required property var modelData
      required property int index
      readonly property bool newSection: index > 0 && panel.visibleActions[index - 1].section !== modelData.section
      readonly property bool selected: index === panel.selectedIndex
      readonly property color ink: selected && !modelData.destructive ? Look.selectedForeground : Look.foreground
      width: ListView.view.width
      height: panel.rowHeight(modelData) + (newSection ? panel.sectionGap : 0)

      Rectangle {
        visible: action.newSection
        y: Math.floor((panel.sectionGap - 1) / 2)
        width: parent.width
        height: 1
        color: Util.alpha(Look.foreground, 0.1)
      }

      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: panel.rowHeight(modelData)
        radius: Style.cornerRadius
        color: !action.selected ? "transparent"
          : modelData.destructive ? Util.alpha(Commons.Color.urgent, 0.16) : Look.selectedBackground

        // Wide glyphs run past their advance, so center the ink: icons of any
        // width then share one axis.
        TextMetrics {
          id: iconInk
          font: actionIcon.font
          text: actionIcon.text
        }

        Label {
          id: actionIcon
          x: Look.px(10) + Math.round((Look.px(18) - iconInk.tightBoundingRect.width) / 2 - iconInk.tightBoundingRect.x)
          anchors.verticalCenter: parent.verticalCenter
          text: Icons.glyph(modelData.icon)
          color: modelData.destructive ? Commons.Color.urgent : action.ink
          opacity: modelData.destructive ? 1 : 0.75
          font.family: modelData.icon === "omarchy" ? "omarchy" : Look.fontFamily
          font.pixelSize: Look.px(13)
        }

        Label {
          anchors.left: parent.left
          anchors.leftMargin: Look.px(36)
          anchors.right: keys.left
          anchors.rightMargin: Look.px(8)
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: modelData.subtitle ? -Look.px(8) : 0
          font: titleMetrics.font
          // Keep the distinguishing word when shortcuts leave little room.
          text: modelData.shortTitle && titleMetrics.advanceWidth(modelData.title) > width ? modelData.shortTitle : modelData.title
          Accessible.name: modelData.title
          // Softened toward the text color: some themes' red alone is too
          // close to the background to read.
          color: modelData.destructive ? Qt.tint(Look.foreground, Util.alpha(Commons.Color.urgent, 0.6)) : action.ink
          elide: Text.ElideRight

          Label {
            anchors.top: parent.bottom
            width: parent.width
            text: modelData.subtitle || ""
            color: action.ink
            opacity: 0.75
            elide: Text.ElideMiddle
          }
        }

        KeyHint {
          id: keys
          anchors.right: parent.right
          anchors.rightMargin: Look.px(8)
          anchors.verticalCenter: parent.verticalCenter
          keys: modelData.shortcut || ""
          color: action.ink
        }

        MouseArea {
          id: pointer
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPositionChanged: function(mouse) { if (pointerGate.moved(pointer, mouse)) panel.selectedIndex = index }
          onClicked: { panel.selectedIndex = index; panel.activateSelected() }
        }
      }
    }
  }

  // Fade the edge that has more rows past it.
  component Fade: Rectangle {
    property bool atTop: false
    anchors.left: list.left
    anchors.right: list.right
    height: Look.px(22)
    rotation: atTop ? 180 : 0
    gradient: Gradient {
      GradientStop { position: 0; color: Util.alpha(panel.color, 0) }
      GradientStop { position: 1; color: panel.color }
    }
  }
  Fade { anchors.top: list.top; atTop: true; visible: !list.atYBeginning }
  Fade { anchors.bottom: list.bottom; visible: !list.atYEnd }

  Label {
    visible: panel.visibleActions.length === 0
    anchors.centerIn: list
    width: list.width - Look.px(20)
    horizontalAlignment: Text.AlignHCenter
    size: Style.font.body
    text: panel.emptyText
    opacity: 0.5
    elide: Text.ElideRight
  }

  Rectangle {
    id: separator
    anchors.bottom: filterInput.top
    width: parent.width
    height: 1
    color: Util.alpha(Look.foreground, 0.1)
  }

  HintButton {
    id: shortcuts
    objectName: "shortcutsButton"
    anchors.right: parent.right
    anchors.rightMargin: Look.px(8)
    anchors.verticalCenter: filterInput.verticalCenter
    visible: panel.session.panelKind === "actions"
    title: panel.width >= Look.px(300) ? "Keys" : ""
    titleOpacity: 0.7
    keys: "F1"
    Accessible.name: "Keyboard Shortcuts"
    onClicked: panel.session.toggleGuide()
  }

  LineInput {
    id: filterInput
    objectName: "filterInput"
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: Look.px(14)
    anchors.rightMargin: Look.px(14) + (shortcuts.visible ? shortcuts.width : 0)
    height: Look.px(38)
    value: panel.filter
    onEdited: function(text) { panel.filter = text }
    keyFilter: panel.session.handleKey
    active: true
    caretKeys: panel.session.general.navigationBindings
    placeholder: shortcuts.visible && width < Look.px(195) ? "Action or keys…" : panel.placeholder
    Accessible.name: panel.placeholder
    color: Look.foreground
    caretColor: Look.accent
    caretWidth: Math.max(1, Style.space(2))
    font.family: Look.fontFamily
    font.pixelSize: Math.round(Style.font.body * Look.zoom)
  }
}
