import QtQuick
import qs.Commons

// The middle of a view with no rows (EmptyStates.forView): a mark, a title,
// a line of help and sometimes a way out.
Item {
  id: empty

  // {glyph, logo, title, message, action: {id, title, shortcut} | null}
  property var info: null

  signal activated()

  Column {
    anchors.centerIn: parent
    // A little above the middle, where it looks centered over the footer.
    anchors.verticalCenterOffset: -Look.px(6)
    width: Math.min(parent.width - Look.px(32), Look.px(400))

    Logo {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: !!empty.info && empty.info.logo
      size: Look.px(30)
    }

    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: text.length > 0
      text: empty.info ? empty.info.glyph : ""
      opacity: 0.4
      font.pixelSize: Look.px(28)
    }

    Item { width: 1; height: Look.px(12) }

    Label {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      size: Style.font.title
      text: empty.info ? empty.info.title : ""
      elide: Text.ElideRight
    }

    Item { visible: message.visible; width: 1; height: Look.px(6) }

    Label {
      id: message
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      visible: text.length > 0
      text: empty.info ? empty.info.message : ""
      opacity: 0.55
      wrapMode: Text.Wrap
      lineHeight: 1.25
    }

    Item { visible: button.visible; width: 1; height: Look.px(14) }

    HintButton {
      id: button
      objectName: "emptyButton"
      anchors.horizontalCenter: parent.horizontalCenter
      visible: !!empty.info && !!empty.info.action
      title: visible ? empty.info.action.title : ""
      keys: visible ? empty.info.action.shortcut : ""
      outlined: true
      onClicked: empty.activated()
    }
  }
}
