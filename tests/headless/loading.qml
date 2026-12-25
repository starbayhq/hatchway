//@ pragma OmarchyLoadPatch
//@ pragma Env QV4_GC_TIMELIMIT=1
import QtQuick
import Quickshell
import qs.Commons

// Loads the plugin again and again the way Omarchy does, in a shell that is busy
// enough for Qt to be collecting garbage all along, in the smallest steps it
// takes. After each load the launcher has to have read its files and to open.
// Logs a line for each load that didn't, then the total, for loading.case.sh.
ShellRoot {
  id: shell

  readonly property int rounds: Number(Quickshell.env("LOADING_ROUNDS"))
  property int round: 0
  property int broken: 0

  // What a real shell keeps, and what it throws away. It has little at first.
  property var kept: null
  function fill() {
    var list = []
    for (var i = 0; i < 60000; i++) list.push({ i: i, more: { list: [i] } })
    shell.kept = list
  }
  property var thrownAway: null
  Timer {
    interval: 1; repeat: true; running: true
    onTriggered: {
      var list = []
      for (var i = 0; i < (shell.kept ? 15000 : 2000); i++) list.push({ i: i, text: "x" + i })
      shell.thrownAway = list
    }
  }

  // Why the launcher doesn't work, or "" when it does.
  function problem() {
    var launcher = plugin.item && plugin.item.launcher
    if (!launcher) return "not there"
    var backend = Array.from(launcher.data).find(function(o) { return o.session !== undefined }).backend
    if (!backend.ready) return "never read: " + backend.features.filter(function(f) { return !f.ready }).map(function(f) { return String(f).split("_QML")[0] }).join(", ")
    try {
      plugin.item.open("{}")
      plugin.item.close()
    } catch (e) { return String(e) }
    return ""
  }

  Loader {
    id: plugin
    asynchronous: true
    active: false
    source: Util.fileUrl(Quickshell.env("HEADLESS_DIR") + "/plugin/Launcher.qml")
    onLoaded: check.restart()
  }

  Timer {
    id: next
    interval: 40; running: true
    onTriggered: {
      if (shell.round === Math.floor(shell.rounds / 2)) shell.fill()
      shell.round++
      check.left = 12
      plugin.active = true
    }
  }

  Timer {
    id: check
    property int left: 0
    interval: 150
    onTriggered: {
      var problem = shell.problem()
      // The first build is slow, and the files are read after it.
      if (/^n/.test(problem) && check.left-- > 0) { check.restart(); return }
      if (problem) {
        shell.broken++
        console.log("LOADING load " + shell.round + ": " + problem)
      }
      plugin.active = false
      if (shell.round < shell.rounds) next.restart()
      else {
        console.log("LOADING done: " + shell.broken + " broken")
        Qt.callLater(Qt.quit)
      }
    }
  }
}
