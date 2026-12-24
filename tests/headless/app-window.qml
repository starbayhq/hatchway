//@ pragma AppId org.example.TextEditor
import QtQuick
import Quickshell
import Quickshell.Io

// The application under the launcher: takes the keyboard back when it closes
// and receives what it pastes. lib.sh reads it through $XDG_RUNTIME_DIR/app-window.sock.
ShellRoot {
  FloatingWindow {
    id: window
    title: "Text Editor"
    color: "#2b2f3a"

    TextEdit {
      id: editor
      anchors.fill: parent
      anchors.margins: 24
      focus: true
      textFormat: TextEdit.PlainText
      color: "#c8ccd8"
      font.pixelSize: 16
      readonly property bool hasKeyboard: Window.active
    }
  }

  SocketServer {
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/app-window.sock"
    handler: Socket {
      id: connection
      parser: SplitParser {
        onRead: function(line) {
          if (line === "clear") editor.clear()
          connection.write(JSON.stringify({ text: editor.text, hasKeyboard: editor.hasKeyboard }) + "\n")
          connection.flush()
          connection.connected = false
        }
      }
    }
  }
}
