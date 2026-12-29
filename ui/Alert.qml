import QtQuick
import qs.Commons
import qs.Commons as Commons

// A centered confirm dialog over the card: ↵
// confirms, Esc cancels. spec: {title, message, primary, destructive}.
Rectangle {
  id: alert

  property var spec: null
  required property bool canConfirm

  signal confirmed()
  signal cancelled()
  function scroll(steps) { details.scroll(steps) }

  color: Util.alpha("#000000", 0.35)
  radius: Style.cornerRadius

  MouseArea { anchors.fill: parent; onClicked: alert.cancelled() }

  Rectangle {
    id: dialog
    readonly property bool shortScreen: alert.height < Look.px(210)
    readonly property int padding: Look.px(shortScreen ? 10 : 18)
    anchors.centerIn: parent
    width: Math.min(Look.px(320), alert.width - Look.px(24))
    height: Math.min(alert.height - Look.px(16), details.implicitHeight + buttons.height + 2 * padding)
    radius: Style.cornerRadius
    color: Look.popup
    border.width: 1
    border.color: Util.alpha(Look.foreground, 0.18)

    MouseArea { anchors.fill: parent }

    ScrollColumn {
      id: details
      viewportName: "confirmationText"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: buttons.top
      anchors.margins: dialog.padding
      anchors.bottomMargin: 0
      spacing: Look.px(10)

      Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        size: Style.font.title
        text: alert.spec ? alert.spec.title : ""
        wrapMode: Text.Wrap
        font.bold: true
      }

      Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: alert.spec ? alert.spec.message : ""
        visible: text.length > 0
        opacity: 0.7
        wrapMode: Text.Wrap
      }
    }

    Row {
      id: buttons
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: dialog.padding
      topPadding: Look.px(dialog.shortScreen ? 10 : 24)
      spacing: Look.px(10)

      Repeater {
        model: [
          { primary: false, title: "Cancel", key: "Esc" },
          { primary: true, title: alert.spec ? alert.spec.primary : "", key: "↵" }
        ]

        Rectangle {
          id: button
          objectName: "confirmationButton"
          required property var modelData
          readonly property bool danger: modelData.primary && !!alert.spec && !!alert.spec.destructive
          // A tint and an outline, as Omarchy's own dialogs do: themes pick
          // reds that neither white nor dark text always reads on.
          readonly property color tone: button.danger ? Commons.Color.urgent : Look.foreground
          readonly property real lift: pointer.pressed ? 0.12 : pointer.containsMouse ? 0.06 : 0
          width: (details.width - buttons.spacing) / 2
          height: Look.px(34)
          radius: Style.cornerRadius
          color: Util.alpha(button.tone, (button.danger ? 0.22 : modelData.primary ? 0.14 : 0.06) + button.lift)
          border.width: modelData.primary ? 1 : 0
          border.color: Util.alpha(button.tone, button.danger ? 0.7 : 0.25)

          Row {
            anchors.centerIn: parent
            spacing: Look.px(8)

            Label {
              id: label
              anchors.verticalCenter: parent.verticalCenter
              size: Style.font.body
              text: modelData.title
              width: Math.min(implicitWidth, button.width - Look.px(6))
              fontSizeMode: Text.HorizontalFit
            }
            KeyHint {
              anchors.verticalCenter: parent.verticalCenter
              keys: modelData.key
              visible: label.implicitWidth + width + Look.px(14) <= button.width
            }
          }

          MouseArea {
            id: pointer
            enabled: !modelData.primary || alert.canConfirm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: modelData.primary ? alert.confirmed() : alert.cancelled()
          }
        }
      }
    }
  }
}
