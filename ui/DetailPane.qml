import QtQuick
import qs.Commons

// The right side of a split view: a preview (text, an image or a color) above
// its Information rows (ClipboardHistory.detail).
Item {
  id: pane

  property var detail: null

  Rectangle {
    width: Style.spacing.hairline
    height: parent.height
    color: Util.alpha(Look.foreground, 0.12)
  }

  Item {
    id: preview
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: info.top
    anchors.margins: Look.px(14)
    clip: true

    Label {
      anchors.fill: parent
      visible: !!pane.detail && !pane.detail.image && !pane.detail.color
      text: pane.detail ? pane.detail.text : ""
      wrapMode: Text.WrapAnywhere
      elide: Text.ElideRight
      font.family: Style.fontFamily
    }

    // Two images: the new one decodes hidden and the old one stays up until it's
    // ready, so moving through a list doesn't flash an empty pane.
    readonly property url wanted: pane.detail && pane.detail.image ? Util.fileUrl(pane.detail.image) : ""
    property int front: 0
    onWantedChanged: {
      var back = images.itemAt(1 - preview.front)
      if (!back) return
      back.source = preview.wanted
      if (back.status === Image.Ready || !preview.wanted) preview.front = 1 - preview.front
    }

    Repeater {
      id: images
      // Keep both buffers while browsing. Release even the hidden one on exit.
      model: pane.detail ? 2 : 0
      Image {
        objectName: "detailImage"
        anchors.fill: parent
        visible: index === preview.front && !!pane.detail && !!pane.detail.image
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
        // Decode at the pane's size: a 4K screenshot needn't cost 33 MB.
        sourceSize.width: Math.max(1, Math.round(width * 2))
        sourceSize.height: Math.max(1, Math.round(height * 2))
        Component.onCompleted: if (index === 0) source = preview.wanted
        onStatusChanged: if (index !== preview.front && source === preview.wanted && status !== Image.Loading) preview.front = index
      }
    }

    Column {
      anchors.centerIn: parent
      visible: !!pane.detail && !!pane.detail.color
      spacing: Look.px(10)

      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Look.px(96)
        height: Look.px(96)
        radius: Style.cornerRadius
        color: pane.detail && pane.detail.color ? pane.detail.color : "transparent"
        border.width: 1
        border.color: Util.alpha(Look.foreground, 0.2)
      }
      Label {
        anchors.horizontalCenter: parent.horizontalCenter
        size: Style.font.body
        text: pane.detail ? pane.detail.text.trim() : ""
        font.family: Style.fontFamily
      }
    }
  }

  Column {
    id: info
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: Look.px(14)
    anchors.rightMargin: Look.px(14)
    anchors.bottomMargin: Look.px(8)
    spacing: Look.px(5)

    Rectangle {
      width: parent.width
      height: Style.spacing.hairline
      color: Util.alpha(Look.foreground, 0.12)
    }

    Label {
      text: "Information"
      opacity: 0.7
      font.bold: true
    }

    Repeater {
      model: pane.detail ? pane.detail.info : []

      Item {
        required property var modelData
        width: info.width
        height: label.implicitHeight

        Label {
          id: label
          text: modelData.label
          opacity: 0.55
        }
        Label {
          anchors.right: parent.right
          width: parent.width - label.implicitWidth - Look.px(12)
          horizontalAlignment: Text.AlignRight
          text: modelData.value
          elide: Text.ElideLeft
        }
      }
    }
  }
}
