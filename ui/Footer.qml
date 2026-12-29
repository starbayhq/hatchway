import QtQuick
import qs.Commons
import qs.Commons as Commons

// The bar under the list: where you are, or what just happened, on the left;
// what ↵ does and the action panel on the right. Every key hint here is also
// a button.
Rectangle {
  id: footer

  // The view's name, or the selected emoji's.
  property string title: ""
  property bool loading: false
  // {style, title, actions}, or null.
  property var toast: null
  // The selected row's first action ({title, subject}), or null. `subject` is
  // what it acts on, and comes back with the click.
  property var action: null
  property bool showActions: true
  property bool actionsOpen: false
  property bool toastOpen: false
  property string actionsKeys: "Ctrl K"

  signal primaryActivated(string subject)
  signal actionsToggled()
  signal toastActivated()

  readonly property bool failed: !!footer.toast && footer.toast.style === "failure"

  color: Util.alpha(Look.foreground, 0.04)
  bottomLeftRadius: Style.cornerRadius
  bottomRightRadius: Style.cornerRadius

  Rectangle {
    width: parent.width
    height: Style.spacing.hairline
    color: Util.alpha(Look.foreground, 0.12)
  }

  Row {
    id: status
    anchors.left: parent.left
    anchors.leftMargin: Look.px(16)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Look.px(8)

    Logo {
      id: mark
      anchors.verticalCenter: parent.verticalCenter
      visible: !footer.toast
      // The small drawing blurs below 16 px.
      size: Math.max(16, Look.px(16))
    }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      visible: !!footer.toast && footer.width > Look.px(240)
      width: mark.width
      horizontalAlignment: Text.AlignHCenter
      text: footer.failed ? "\uf071" : "\uf00c"   // nf-fa-warning, nf-fa-check
      color: footer.failed ? Commons.Color.urgent : Look.accent
      font.pixelSize: Look.px(12)
    }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      text: footer.toast ? footer.toast.title : footer.loading ? "Loading…" : footer.title
      opacity: footer.toast ? 0.9 : 0.6
      elide: Text.ElideRight
      width: Math.min(implicitWidth, Math.max(0, buttons.x - status.x - mark.width - status.spacing * 2
        - (toastButton.visible ? toastButton.width + status.spacing : 0)))
    }
    HintButton {
      id: toastButton
      objectName: "toastButton"
      anchors.verticalCenter: parent.verticalCenter
      visible: !!footer.toast && footer.toast.actions.length > 0
      keys: "Ctrl T"
      held: footer.toastOpen
      onClicked: footer.toastActivated()
    }
  }

  Row {
    id: buttons
    anchors.right: parent.right
    anchors.rightMargin: Look.px(8)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Look.px(2)

    HintButton {
      objectName: "primaryButton"
      visible: footer.action !== null
      title: !footer.action ? "" : footer.width <= Look.px(440) && footer.action.shortTitle ? footer.action.shortTitle : footer.action.title
      keys: "↵"
      // On a narrow card the mark and the toast's button keep their place.
      maximumWidth: Math.min(footer.width * 0.4, footer.width - status.x * 2 - mark.width - (actionsButton.visible ? actionsButton.width : 0) - Look.px(16)
        - (toastButton.visible ? toastButton.width + status.spacing : 0))
      property string pressedSubject: ""
      onPressed: pressedSubject = footer.action.subject
      onClicked: footer.primaryActivated(pressedSubject)
    }
    Rectangle {
      visible: footer.showActions && footer.action !== null
      anchors.verticalCenter: parent.verticalCenter
      width: 1
      height: Look.px(14)
      color: Util.alpha(Look.foreground, 0.2)
    }
    HintButton {
      id: actionsButton
      objectName: "actionsButton"
      visible: footer.showActions
      enabled: footer.action !== null
      title: footer.width > Look.px(440) ? "Actions" : ""
      titleOpacity: 0.7
      keys: footer.actionsKeys
      held: footer.actionsOpen
      onClicked: footer.actionsToggled()
    }
  }
}
