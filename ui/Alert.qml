import QtQuick
import qs.Commons
import qs.Commons as Commons

// A centered confirm dialog over the card: ↵
// confirms, Esc cancels. spec: {title, message, primary, destructive}.
Rectangle {
  id: alert

  property var spec: null

  signal confirmed()
  signal cancelled()

  color: Util.alpha("#000000", 0.35)
  radius: Style.cornerRadius

  MouseArea { anchors.fill: parent; onClicked: alert.cancelled() }

  Rectangle {
    anchors.centerIn: parent
    width: Math.min(Look.px(320), alert.width - Look.px(24))
    height: column.implicitHeight + Look.px(36)
    radius: Style.cornerRadius
    color: Look.popup
    border.width: 1
    border.color: Util.alpha(Look.foreground, 0.18)

    MouseArea { anchors.fill: parent }

    Column {
      id: column
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Look.px(18)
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

      Row {
        topPadding: Look.px(4) + column.spacing
        spacing: Look.px(10)

        Repeater {
          model: [
            { primary: false, title: "Cancel", key: "Esc" },
            { primary: true, title: alert.spec ? alert.spec.primary : "", key: "↵" }
          ]

          Rectangle {
            id: button
            required property var modelData
            readonly property bool danger: modelData.primary && !!alert.spec && !!alert.spec.destructive
            // A tint and an outline, as Omarchy's own dialogs do: themes pick
            // reds that neither white nor dark text always reads on.
            readonly property color tone: button.danger ? Commons.Color.urgent : Look.foreground
            readonly property real lift: pointer.pressed ? 0.12 : pointer.containsMouse ? 0.06 : 0
            width: (column.width - Look.px(10)) / 2
            height: Look.px(34)
            radius: Style.cornerRadius
            color: Util.alpha(button.tone, (button.danger ? 0.22 : modelData.primary ? 0.14 : 0.06) + button.lift)
            border.width: modelData.primary ? 1 : 0
            border.color: Util.alpha(button.tone, button.danger ? 0.7 : 0.25)

            Row {
              anchors.centerIn: parent
              spacing: Look.px(8)

              Label {
                anchors.verticalCenter: parent.verticalCenter
                size: Style.font.body
                text: modelData.title
              }
              KeyHint {
                anchors.verticalCenter: parent.verticalCenter
                keys: modelData.key
              }
            }

            MouseArea {
              id: pointer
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
}
