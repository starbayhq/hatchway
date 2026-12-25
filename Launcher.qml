import QtQuick
import Quickshell

// What Omarchy loads: it holds the place of Hatchway.qml and builds it in one go.
//
// Omarchy builds a plugin bit by bit while the shell goes on working, and Qt
// collects garbage in small steps in between. Objects made halfway through a
// collection can lose their functions and stop following their bindings, without
// a word in the log: Hatchway then runs, but reads and saves nothing. So finish
// any collection first, and leave no reason to start one during the build.
// tests/headless/loading.case.sh shows it (Qt 6.12.1).
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  readonly property alias launcher: loader.item
  readonly property bool opened: !!root.launcher && root.launcher.opened

  // What it was asked to open with before it was there.
  property string waiting: ""

  function open(payloadJson) {
    if (root.launcher) root.launcher.open(payloadJson)
    else root.waiting = payloadJson || "{}"
  }

  function close() {
    root.waiting = ""
    if (root.launcher) root.launcher.close()
  }

  // From the event loop, or it would be built bit by bit along with this file.
  Timer {
    interval: 0
    running: true
    onTriggered: {
      // Qt starts the next collection when there is twice as much as this one leaves, counting text and the rest
      // apart. The build takes about 1 MB of text and 5 MB of the rest, so have 4 and 16 MB around meanwhile. Only a
      // heap that is mostly small gaps would still need one; Omarchy's shell has far fewer, also after many reloads.
      var room = ["x".repeat(2 ** 21)]
      for (var i = 0; i < 512; i++) room.push(new Array(4000))
      gc()
      loader.active = true
      room = null
      gc()
    }
  }

  Loader {
    id: loader
    active: false
    sourceComponent: Hatchway {
      omarchyPath: root.omarchyPath
      shell: root.shell
      manifest: root.manifest
    }
    onLoaded: if (root.waiting) {
      item.open(root.waiting)
      root.waiting = ""
    }
  }
}
