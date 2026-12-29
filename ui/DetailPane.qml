import QtQuick
import qs.Commons

// The right side of a split view: a preview (text, an image or a color) above
// its Information rows (ClipboardHistory.detail).
Item {
  id: pane

  property var detail: null
  property bool scrollable: false
  property string previewId: ""
  readonly property bool compact: pane.height < Look.px(250)

  // Alt+End can arrive while we're still finding the type of this file.
  property real pendingScroll: 0
  onPreviewIdChanged: pendingScroll = 0
  function scroll(steps) {
    if (excerpt.item) excerpt.item.scroll(steps)
    else if (pane.previewId) pane.pendingScroll = steps
  }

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
    anchors.bottom: info.visible ? info.top : parent.bottom
    anchors.margins: Look.px(pane.compact ? 8 : 14)
    clip: true

    Label {
      anchors.fill: parent
      visible: !pane.scrollable && !!pane.detail && !pane.detail.image && !pane.detail.color
      text: !pane.scrollable && pane.detail ? pane.detail.text : ""
      wrapMode: Text.WrapAnywhere
      elide: Text.ElideRight
      font.family: Style.fontFamily
    }

    // Only the bounded excerpt of a file is laid out in full. A copy
    // from the clipboard can be much longer.
    Loader {
      id: excerpt
      anchors.fill: parent
      anchors.rightMargin: Look.px(7)
      active: pane.scrollable && !!pane.detail?.text
      onLoaded: if (pane.pendingScroll) {
        item.scroll(pane.pendingScroll)
        pane.pendingScroll = 0
      }
      sourceComponent: ScrollColumn {
        viewportName: "previewText"
        Label {
          width: parent.width
          text: pane.detail?.text || ""
          wrapMode: Text.Wrap
          font.family: Style.fontFamily
        }
        Label {
          objectName: "previewLimit"
          width: parent.width
          visible: !!text
          topPadding: Look.px(8)
          opacity: 0.7
          text: pane.detail?.excerptNote || ""
          wrapMode: Text.Wrap
        }
      }
    }

    Label {
      objectName: "previewNotice"
      anchors.fill: parent
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      wrapMode: Text.Wrap
      opacity: 0.65
      text: pane.detail?.notice || (preview.wanted && images.itemAt(preview.front)?.status === Image.Error ? "Preview unavailable" : "")
      visible: !!text
    }

    // Two images: the new one decodes hidden and the old one stays up until it's
    // ready, so moving through a list doesn't flash an empty pane.
    // A local image can be overwritten without changing its path. A new
    // fragment tells Qt to decode it again, even in a reused buffer.
    readonly property url wanted: pane.detail?.image
      ? Util.fileUrl(pane.detail.image) + (pane.detail.imageRevision ? "#" + pane.detail.imageRevision : "") : ""
    property int front: 0
    onWantedChanged: {
      var next = 1 - preview.front, back = images.itemAt(next)
      if (!back) return
      back.source = preview.wanted
      if (back.status === Image.Ready || !preview.wanted) preview.front = next
    }

    Repeater {
      id: images
      // Keep both buffers between images. A switch to text releases both.
      model: pane.detail?.image ? 2 : 0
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
    visible: pane.height >= Look.px(135) && pane.width >= Look.px(160)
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
      visible: !pane.compact
      text: "Information"
      opacity: 0.7
      font.bold: true
    }

    Repeater {
      model: !info.visible || !pane.detail ? [] : pane.compact ? pane.detail.info.slice(0, 2) : pane.detail.info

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
