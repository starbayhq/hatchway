import QtQuick
import "../core/ScriptCommands.js" as ScriptCommands

// Scans the script commands folder (not the folders in it):
// executable regular files, 1 byte to 2 MB, no ".template." in the name.
// Only the first 60 lines are read; headers live at the top.
Item {
  id: source

  property string directory: ""
  property var commands: []
  readonly property bool scanning: scan.running

  function refresh(after) {
    if (!source.directory) return
    scan.queue({ script: source.scanScript, parameters: [source.directory], done: function(text) {
      source.readCommands(text)
      after?.()
    } })
  }
  Script { id: scan }

  function readCommands(text) {
    var next = []
    var files = ScriptCommands.splitScan(text)
    for (var i = 0; i < files.length; i++) {
      var r = ScriptCommands.parse(files[i].text, files[i].path)
      if (r.command) next.push(r.command)
      else console.warn("[hatchway] skipping " + files[i].path + ": " + r.error)
    }
    if (JSON.stringify(next) !== JSON.stringify(source.commands)) source.commands = next
  }

  // Keep the shell's filename order and pass names on stdin. One find and
  // one awk read the whole batch instead of a stat and a head per file.
  readonly property string scanScript: `
    shopt -s nullglob
    set -- "$1"/*
    (( $# )) || exit 0
    printf "%s\\0" "$@" |
      find -L -files0-from - -maxdepth 0 -type f -executable ! -path "*.template.*" -size +0c -size -2097153c -print0 |
      LC_ALL=C awk 'BEGIN { RS = "\\0" }
        {
          path = $0
          printf "\\036%s\\n", path
          RS = "\\n"
          for (i = 0; i < 60 && (getline line < path) > 0; i++) printf "%s%s", line, RT
          close(path)
          RS = "\\0"
        }'`
}
