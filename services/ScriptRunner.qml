import QtQuick
import Quickshell
import Quickshell.Io
import "../core/ScriptCommands.js" as ScriptCommands

// Runs one script command per Process: the file itself (it needs +x and a
// shebang), from its currentDirectoryPath, under a login shell for the
// user's PATH. stdin is closed.
Item {
  id: runner

  signal finished(var run)

  // Arguments reach the script as $1..$3, so they are in its argv: that is
  // the Script Commands interface, and the script is the user's own.
  // setsid, so that stopping it reaches everything it started.
  function run(command, args) {
    var run = processComponent.createObject(runner, {
      args: args, startedAt: Date.now(),
      command: ["/usr/bin/setsid", "bash", "-lc", runner.wrapper, "script", command.cwd, command.path].concat(args)
    })
    // createObject reorders object keys. Keep the parsed header intact for Run Again.
    run.script = command
    run.running = true
    return run
  }

  // Passes the output on in whole characters, and no faster than `read` takes it.
  // What the script leaves in the background keeps the pipe open, not the run.
  readonly property string wrapper: 'exec 2>&1; cd -- "$1" || exit; shift
    exec 4< <(exec "$@" </dev/null 2>&1); script=$!
    while IFS= read -rN 65536 -t 0.1 -u 4 part; status=$?; [[ $part ]] || { ((status > 128)) && kill -0 $script 2>/dev/null; }; do
      printf %s "$part"
    done
    wait $script'

  Component {
    id: processComponent
    Process {
      id: run
      property var script: null
      property var args: []
      property double startedAt: 0
      property int elapsed: 0
      property var exitCode: null
      property bool stopped: false
      // Its output is on screen (OutputView).
      property bool watched: false
      property var raw: ""
      property string output: ""

      readonly property var passwords: (run.script?.arguments || []).filter((def) => def.type === "password")
        .map((def) => run.args[def.position - 1]).filter(Boolean)
      function show() {
        // Only the end of a very long output, from a whole line on.
        if (run.raw.length > 100000) {
          run.raw = ScriptCommands.hide(run.raw, run.passwords)
          run.raw = "…\n" + run.raw.slice(run.raw.indexOf("\n", run.raw.length - 100000) + 1).slice(-100000)
        }
        // A line that isn't finished, or never will be, may have the first half of a password.
        var whole = run.passwords.length && (run.stopped || run.exitCode !== 0) ? run.raw.lastIndexOf("\n") + 1 : run.raw.length
        run.output = ScriptCommands.clean(run.raw.slice(0, whole), run.passwords)
      }
      function stop() {
        if (!run.running) return
        run.stopped = true
        Quickshell.execDetached(["bash", "-c", 'kill -- -$1; sleep 2; kill -KILL -- -$1', "hatchway-stop", run.processId])
      }

      property Timer painter: Timer { interval: 100; onTriggered: run.show() }
      property Timer clock: Timer { interval: 1000; repeat: true; running: run.running; onTriggered: run.elapsed += 1000 }
      stdout: SplitParser {
        splitMarker: ""
        onRead: function(part) { run.raw += part; run.painter.start() }
      }
      onExited: function(code) {
        run.painter.stop()
        run.elapsed = Date.now() - run.startedAt
        run.exitCode = code
        run.show()
        run.raw = ""
        runner.finished(run)
      }
      Component.onDestruction: run.stop()
    }
  }
}
