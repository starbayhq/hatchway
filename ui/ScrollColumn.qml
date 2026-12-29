import QtQuick
import qs.Commons

// A popup or preview can keep its controls in place while the text scrolls.
Item {
  id: area
  default property alias content: column.data
  property alias spacing: column.spacing
  property alias viewportName: view.objectName
  implicitHeight: column.implicitHeight

  function scroll(steps) {
    view.cancelFlick()
    column.forceLayout()
    view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + steps * view.height / 10))
  }

  Flickable {
    id: view
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: column.implicitHeight
    Column { id: column; width: view.width }
  }

  Rectangle {
    visible: view.contentHeight > view.height
    x: area.width + Look.px(4)
    y: visible ? view.contentY * (view.height - height) / (view.contentHeight - view.height) : 0
    width: Look.px(3)
    height: Math.max(Look.px(12), view.visibleArea.heightRatio * view.height)
    radius: width / 2
    color: Util.alpha(Look.foreground, 0.35)
  }
}
