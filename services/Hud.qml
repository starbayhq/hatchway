import QtQuick
import Quickshell
import Quickshell.Io

// Omarchy's on-screen display, for a message once the launcher is gone. It can
// be the last line of a script's output, so it goes to the shell's own socket
// (see omarchy-shell) and not through a command line others can read.
Item {
  id: hud

  property string message: ""

  function show(text) {
    hud.message = String(text).replace(/[\x00-\x1f]/g, " ")
    socket.connected = false
    socket.connected = true
  }

  Socket {
    id: socket
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/omarchy-shell-"
      + String(Qt.md5(Quickshell.env("OMARCHY_PATH") + "/shell\n" + Quickshell.env("WAYLAND_DISPLAY"))).slice(0, 16) + ".sock"
    onConnectionStateChanged: {
      if (!socket.connected) return
      socket.write(["osd", "show", JSON.stringify({ icon: "\uf00c", message: hud.message, duration: 1500 })].join("\x1f") + "\x1e")   // nf-fa-check
      socket.flush()
    }
    // "OK" or "SKIP"; either way this is over.
    parser: SplitParser { splitMarker: "\x1e"; onRead: socket.connected = false }
  }
}
