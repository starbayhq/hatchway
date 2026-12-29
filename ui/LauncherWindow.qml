import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../core/Keymap.js" as Keymap

// The launcher on screen: a layer surface that stays mapped while hidden,
// and the card in it. Session.qml decides what it shows and what keys and clicks do.
PanelWindow {
  id: window

  required property var backend
  property bool shown: false
  readonly property alias session: session
  signal dismissRequested()

  // What loads in less than this isn't worth a word.
  readonly property bool busy: window.shown && window.backend.loading
  Timer { id: loadingDelay; interval: 500; running: window.busy }

  Session {
    id: session
    backend: window.backend
    shown: window.shown
    onDismissRequested: window.dismissRequested()
    onPointerReset: pointerGate.reset()
    onPreviewScrolled: function(steps) { detailPane.scroll(steps) }
    onInfoScrolled: function(steps) {
      var panel = session.alert ? confirmation : session.popup === "keys" ? guide : about
      if (panel.item) panel.item.scroll(steps)
    }
    onReveal: function(index, first) {
      list.positionViewAtIndex(index, ListView.Contain)
      if (first) list.positionViewAtBeginning()
    }
    onArrived: function(side) { window.arriveFrom(side) }
  }

  // ------------------------------------------------------------- surface

  // Map while hidden so the compositor can send the size and scale before
  // the first open. The empty mask, keyboard mode and opacity below keep
  // the surface transparent and input-free until shown.
  property bool mapped: false
  visible: window.mapped
  screen: window.pinnedScreen
  property var pinnedScreen: null
  // Under another compositor (labwc, sway, …) there is no Hyprland: no
  // focused monitor, no monitor scale to wait for, no submaps.
  readonly property bool usingHyprland: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
  function focusedScreen() {
    var monitor = window.usingHyprland ? Hyprland.focusedMonitor : null
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) {
      if (monitor && screens[i].name === monitor.name) return screens[i]
    }
    return screens.indexOf(window.pinnedScreen) >= 0 ? window.pinnedScreen : (screens[0] || null)
  }
  function mapOnFocusedScreen() {
    var target = window.focusedScreen()
    if (!target) return
    // Losing an output destroys its layer surface without clearing visible.
    if (window.mapped && !window.backingWindowVisible) window.mapped = false
    if (target !== window.pinnedScreen) window.pinnedScreen = target
    window.mapped = true
  }
  mask: window.shown ? null : noInput
  Region { id: noInput }
  // The window is active while Hyprland gives it the keyboard. Hiding drops
  // the keyboard request, and this turns false once Hyprland has moved the
  // keyboard elsewhere: the earliest moment another window can take focus.
  // Qt can leave a destroyed surface active when its output disappears.
  readonly property bool hasKeyboard: card.Window.active && Quickshell.screens.indexOf(window.pinnedScreen) >= 0
  // Reopened within some 30 ms, ask for the keyboard only once Qt has seen it go.
  // When it goes and comes back in one turn of the event loop, Qt compares with
  // a change still in its queue and ends up without it (QWaylandDisplay::
  // handleWaylandSync), and the launcher would show but take no keys. The card
  // waits for it too: the frame that shows it also sends the request.
  property bool releasing: false
  onHasKeyboardChanged: if (!window.hasKeyboard) {
    window.releasing = false
    // A key waiting on a lookup belongs to the previous keyboard grab.
    if (window.shown) session.later = []
  }
  // Keep enough space for the warm card, without retaining screen-sized
  // buffers while idle. When shown the layer covers the whole output again
  // to catch clicks outside the card. Wait for that size before revealing it.
  readonly property int cardWidth: Look.px(750)
  readonly property int cardHeight: Look.px(475)
  // Give back input at once, at the existing size. Keep the buffer for two
  // 60 Hz frames after release so an immediate reopen avoids two resizes.
  property bool expanded: false
  Timer {
    interval: 32
    running: window.expanded && !window.shown && !window.hasKeyboard
    onTriggered: window.expanded = false
  }
  anchors { top: true; left: true; bottom: window.expanded; right: window.expanded }
  implicitWidth: Math.min(window.screen?.width || window.cardWidth, window.cardWidth + 2 * Style.gapsOut)
  // Before the first opening, warm just the header, footer and first rows.
  implicitHeight: Math.min(window.screen?.height || window.cardHeight,
    (window.firstLayout ? Look.px(198) : window.cardHeight) + 2 * Style.gapsOut)
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "hatchway"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: window.shown && !window.releasing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

  // A sleeping output or another overlay can leave us without the
  // keyboard. A stale scale can leave us with it but no visible card.
  readonly property bool ownsSubmap: window.usingHyprland && window.shown && !window.releasing
    && window.hasKeyboard && window.contentRevealed
  onOwnsSubmapChanged: window.setSubmap(window.ownsSubmap ? "hatchway" : "reset")
  Timer {
    interval: 500
    running: window.usingHyprland && window.shown && !window.ownsSubmap
    onTriggered: if (window.shown && !window.ownsSubmap) window.dismissRequested()
  }
  // Hyprland keeps a submap even if the shell that requested it crashes.
  function setSubmap(name) { if (window.usingHyprland) Hyprland.dispatch('hl.dsp.submap("' + name + '")') }
  Component.onCompleted: {
    window.mapOnFocusedScreen()
    if (!window.shown) window.setSubmap("reset")
  }
  Component.onDestruction: if (window.ownsSubmap) window.setSubmap("reset")
  onShownChanged: {
    if (window.shown) {
      // An early opening takes the place of the hidden draw.
      warmUp.cancelled = true
      warmUp.drawing = false
      window.expanded = true
      window.mapOnFocusedScreen()
      // The first scale change can predate Hyprland's monitor list.
      if (!window.scaleReady) Hyprland.refreshMonitors()
      glassToggle.reload()
    } else {
      window.releasing = window.hasKeyboard
      arrive.complete()
    }
  }
  Connections {
    target: Quickshell
    function onScreensChanged() { if (window.shown && Quickshell.screens.indexOf(window.pinnedScreen) < 0) window.dismissRequested() }
  }

  // Hold the content transparent until the surface has the output's size and
  // scale, as Omarchy's OverlayWindow does. Qt draws the first frame after
  // mapping at scale 1, which showed stretched and soft, with scale-dependent
  // sizes jumping as the real scale landed.
  readonly property var targetMonitor: window.usingHyprland && window.screen
    ? Hyprland.monitors.values.find(function(monitor) { return monitor.name === window.screen.name }) : null
  // Qt keeps devicePixelRatio at 1 on an output scaled below 1.
  readonly property bool scaleReady: !window.usingHyprland || (!!window.targetMonitor
    && Math.round(window.devicePixelRatio * 120) === Math.round(Math.max(1, window.targetMonitor.scale) * 120))
  readonly property bool contentReady: window.shown && !window.releasing && !!window.screen
    && window.scaleReady && window.width === window.screen.width && window.height === window.screen.height
  // On the first resize, let Qt commit the keyboard request before it
  // paints the cold card. Later resizes can draw in the very same frame.
  property bool firstLayout: true
  onContentReadyChanged: if (window.contentReady && window.firstLayout)
    Qt.callLater(function() { if (window.contentReady) window.firstLayout = false })
  readonly property bool contentRevealed: window.contentReady && !window.firstLayout
    && window.contentItem.width === window.width && window.contentItem.height === window.height
  // Live monitor scaling emits no Hyprland event, so refresh the cached scale.
  onDevicePixelRatioChanged: if (window.usingHyprland) Hyprland.refreshMonitors()
  // Also what keeps the mapped surface blank while hidden: contentReady needs shown.
  Binding {
    target: window.contentItem
    property: "opacity"
    value: window.contentRevealed ? 1 : warmUp.drawing ? 0.002 : 0
  }
  // Warm the color glyph renderer without reading the emoji catalog.
  Text {
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: warmUp.drawing ? "😀" : ""
    font.pixelSize: Look.px(36)
  }
  // Draw the list once, too faint to see, so the first opening finds its
  // text and icons ready. Leave the live rows in place for that opening.
  Timer {
    id: warmUp
    property bool cancelled: false
    property bool drawing: false
    interval: warmUp.drawing ? 300 : 100
    running: window.backend.ready && !warmUp.cancelled
    onTriggered: {
      warmUp.drawing = !warmUp.drawing
      if (warmUp.drawing) {
        session.rebuild(true)
        warmUp.restart()
      } else {
        // The menu build and first draw leave temporary objects in the
        // shared shell. Collect once, only if we stayed hidden throughout.
        gc()
      }
    }
  }

  // ---------------------------------------------------------------- look

  readonly property var look: Look   // for the tests
  Binding { target: Look; property: "zoom"; value: session.zoom }

  readonly property var borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))

  // Omarchy's Glassy windows (`omarchy hyprland window transparency glassy`):
  // the card turns see-through and Hyprland blurs what is behind it, through
  // the blur rule on the hatchway layer in hatchway.lua. Panels drawn over the
  // card stay solid. Checked on every show, so switching modes needs no restart.
  property bool glassy: false
  readonly property color cardBackground: window.glassy
    ? Util.alpha(Look.background, Math.min(Look.background.a, 0.65)) : Look.background
  FileView {
    id: glassToggle
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/toggles/hypr/window-glassy.lua"
    // A few bytes on local disk: read in place so the first frame already has the right card.
    blockLoading: true
    printErrors: false
    onLoaded: window.glassy = true
    onLoadFailed: window.glassy = false
  }

  // On a narrow screen (a phone or a small portrait display) the card sits at
  // the top, just under the bar, leaving the lower half free for an
  // on-screen keyboard, instead of a quarter of the way down.
  readonly property bool narrow: width < Look.px(500)
  readonly property int narrowTop: Style.bar.sizeHorizontal + Style.gapsOut
  readonly property int fullHeight: Math.min(window.cardHeight, height - Style.gapsOut - (window.narrow ? window.narrowTop : Style.gapsOut))
  readonly property int headerHeight: Look.px(66)
  readonly property int footerHeight: Look.px(42)
  // Popups stay inside the card, whatever its size and the zoom.
  function popupWidth(wanted) { return Math.min(Look.px(wanted), header.width - Look.px(20)) }

  // Going into a view brings its rows in from the right, going back from the
  // left. Only what is already on screen moves: opening the launcher, straight
  // into a view or not, stays instant.
  function arriveFrom(side) {
    if (!window.contentRevealed) return
    arrive.stop()
    arrive.from = side * Look.px(14)
    arrive.start()
  }
  ParallelAnimation {
    id: arrive
    property real from: 0
    readonly property int duration: typeof Style.duration === "function" ? Style.duration(150) : 150
    NumberAnimation { target: bodyShift; property: "x"; from: arrive.from; to: 0; duration: arrive.duration; easing.type: Easing.OutCubic }
    NumberAnimation { target: body; property: "opacity"; from: 0.25; to: 1; duration: arrive.duration; easing.type: Easing.OutCubic }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  // ---------------------------------------------------------------- card

  MouseArea {
    anchors.fill: parent
    onClicked: if (!window.backend.config.keepVisibleOnFocusLoss) window.dismissRequested()
  }

  BorderSurface {
    id: card
    width: Math.min(window.cardWidth, window.width - Style.gapsOut * 2)
    height: session.compact ? window.headerHeight + card.borderTop + card.borderBottom : window.fullHeight
    radius: Style.cornerRadius
    anchors.horizontalCenter: parent.horizontalCenter
    y: window.narrow ? window.narrowTop
      : Math.max(Style.gapsOut, Math.min(Math.round(window.height / 4), window.height - window.fullHeight - Style.gapsOut))
    color: window.cardBackground
    borderSpec: window.borderSpec
    clip: true

    MouseArea { anchors.fill: parent; onClicked: { session.interrupt(); session.focusField() } }

    Header {
      id: header
      session: session
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.topMargin: card.borderTop
      anchors.leftMargin: card.borderLeft
      anchors.rightMargin: card.borderRight
      height: window.headerHeight
    }

    Item {
      id: body
      visible: !session.compact
      transform: Translate { id: bodyShift }
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: header.bottom
      anchors.bottom: footer.top
      anchors.leftMargin: card.borderLeft + Look.px(8)
      anchors.rightMargin: card.borderRight + Look.px(8)

      ListView {
        id: list
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // List on the left, detail on the right.
        width: session.split ? Math.round(parent.width * 0.4) : parent.width
        anchors.topMargin: Look.px(4)
        anchors.bottomMargin: Look.px(4)
        visible: !session.prompt && !session.spec.run
        clip: true
        model: session.rows
        reuseItems: true
        // Keep two ordinary rows in reserve. Emoji lines decode color
        // glyphs, so don't prefetch them.
        cacheBuffer: session.grid ? 0 : Look.px(84)
        boundsBehavior: Flickable.StopAtBounds
        // After a resize, Enter should still act on a visible row.
        onHeightChanged: if (session.shown) Qt.callLater(function() {
          if (list.visible && session.selectedIndex >= 0) list.positionViewAtIndex(session.selectedIndex, ListView.Contain)
        })

        delegate: ResultRow {
          id: row
          selected: index === session.selectedIndex
          appLibrary: window.backend.appLibrary
          selectedColumn: session.selectedColumn
          shortcutNumber: session.numbersShown ? session.rowNumber(index) : 0
          query: session.rowsQuery
          running: window.backend.runningApps[itemId] === true
          columns: session.spec.columns || 1
          onHovered: function(mouse) {
            if (!session.popup && !session.blocked && session.argFocus < 0 && pointerGate.moved(row, mouse)) session.select(index, row.columnAt(mouse.x), true)
          }
          onClicked: function(column) { session.clickRow(index, column) }
        }
      }

      DetailPane {
        id: detailPane
        scrollable: !!session.spec.scrollPreview
        previewId: scrollable && session.shown && session.selectedRow ? session.selectedRow.itemId : ""
        visible: session.split && session.rows.count > 0 && !!detail
        anchors.left: list.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        detail: session.detail
      }

      OutputView {
        anchors.fill: parent
        anchors.margins: Look.px(8)
        session: session
      }

      EmptyState {
        anchors.fill: parent
        visible: !!session.emptyInfo
        info: session.emptyInfo
        onActivated: if (!session.dismissPopup()) session.performEmpty()
      }
    }

    Footer {
      id: footer
      visible: !session.compact
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.bottomMargin: card.borderBottom
      anchors.leftMargin: card.borderLeft
      anchors.rightMargin: card.borderRight
      height: window.footerHeight
      title: session.grid && session.selectedRow ? session.selectedRow.title : session.spec.title || session.view.title
      loading: window.busy && !loadingDelay.running
      toast: session.toast
      action: session.primary
      showActions: !session.prompt && !session.emptyInfo
      actionsOpen: session.popup === "actions"
      toastOpen: session.popup === "toast"
      actionsKeys: Keymap.actionPanelKey(session.vim)
      onPrimaryActivated: function(subject) { session.clickPrimary(subject) }
      onActionsToggled: session.clickPopup("actions")
      onToastActivated: session.clickPopup("toast")
    }

    // The searchable popups: what fills each, and where it hangs.
    component Popup: Loader {
      required property string kind
      property string placeholder: "Search actions or shortcuts…"
      property string emptyText: "No actions found"
      property var actions: []
      active: session.panelKind === kind
      visible: session.popup === kind
      z: 10
      onItemChanged: {
        if (item) session.popupPanel = item
        session.focusField()
      }
      sourceComponent: ActionPanel {
        session: window.session
        actions: parent.actions
        placeholder: parent.placeholder
        emptyText: parent.emptyText
        maximumHeight: window.fullHeight - (parent.kind === "filter" ? window.headerHeight : window.footerHeight) - Look.px(16)
      }
    }

    Popup {
      kind: "actions"
      actions: session.actions
      emptyText: session.searchPending ? "Waiting for results…" : session.actions.length ? "No actions found"
        : session.emptyInfo?.action?.id === "retry" ? "Press Enter to retry" : "No result selected"
      width: window.popupWidth(340)
      anchors.right: parent.right
      anchors.rightMargin: card.borderRight + Look.px(10)
      anchors.bottom: footer.top
      anchors.bottomMargin: Look.px(6)
    }

    Popup {
      kind: "filter"
      placeholder: "Filter…"
      emptyText: "No matching types"
      actions: (session.filters || []).map(function(f) { return { id: f.id, title: f.title, section: "filter", icon: f.id === session.filter ? "check" : "" } })
      width: window.popupWidth(240)
      anchors.right: parent.right
      anchors.rightMargin: card.borderRight + Look.px(10)
      anchors.top: header.bottom
      anchors.topMargin: Look.px(4)
    }

    Popup {
      kind: "toast"
      placeholder: "Search toast actions…"
      actions: (session.toast ? session.toast.actions : []).map(function(a) { return { id: a.id, title: a.title, section: "toast", icon: a.copy !== undefined ? "copy" : "reset" } })
      width: window.popupWidth(280)
      anchors.left: parent.left
      anchors.leftMargin: card.borderLeft + Look.px(10)
      anchors.bottom: footer.top
      anchors.bottomMargin: Look.px(6)
    }

    // Keep a long About page at its reading position during a visit to F1.
    component Details: Loader {
      required property string kind
      visible: session.popup === kind
      active: visible || session.panelKind === kind
      z: 10
      width: window.popupWidth(400)
      anchors.right: parent.right
      anchors.rightMargin: card.borderRight + Look.px(10)
      anchors.bottom: footer.top
      anchors.bottomMargin: Look.px(6)
      sourceComponent: InfoPanel {
        keys: parent.kind === "keys"
        title: keys ? "Keyboard Shortcuts" : session.selectedRow ? session.selectedRow.title : ""
        rows: keys ? session.keyGuide() : session.aboutRows
        maximumHeight: window.fullHeight - window.footerHeight - Look.px(16)
      }
    }
    Details { id: about; kind: "about" }
    Details { id: guide; kind: "keys" }

    Loader {
      id: confirmation
      active: !!session.alert
      z: 20
      anchors.fill: parent
      sourceComponent: Alert {
        spec: session.alert ? session.alert.spec : null
        canConfirm: session.canConfirm
        onConfirmed: session.confirmAlert()
        onCancelled: session.alert = null
      }
    }
  }

  // Sees every press first and takes none.
  Item {
    anchors.fill: parent
    PointHandler { acceptedButtons: Qt.AllButtons; onActiveChanged: if (active) session.pressed() }
  }
}
