import QtQuick
import Quickshell.Io
import "../core/Web.js" as Web

// Opens a web address in the default browser without putting it in any
// process's argv, where other local users could read a search from /proc. The
// browser's command line only gets the path of an owner-only page that sends it
// on; the page itself goes in on stdin and is deleted a minute later.
Item {
  id: opener

  // An owner-only directory.
  property string directory: ""
  readonly property bool busy: proc.running
  property var queued: []
  signal failed(string message)

  function open(url) {
    if (proc.running) { opener.queued = opener.queued.concat([url]); return }
    opener.openPage(Web.redirectPage(url))
  }

  // Only ordinary links may wait in the queue. A draft's destination
  // can change and its retry can expire before the browser responds.
  function openPage(page) {
    if (proc.running) { opener.failed("The browser is still opening"); return }
    proc.page = page
    proc.stdinEnabled = true
    proc.running = true
  }

  // Constant: $1 is the directory.
  readonly property string script: 'umask 077
page=$(mktemp -- "$1/open-XXXXXXXXXX.html") || exit
cat >"$page" || { rm -f -- "$page"; exit 1; }
(sleep 60; rm -f -- "$page") </dev/null &>/dev/null &
exec omarchy-launch-browser "file://$page"'

  Process {
    id: proc
    property string page: ""
    command: ["bash", "-lc", opener.script, "hatchway-open", opener.directory]
    onStarted: {
      write(proc.page)
      proc.page = ""
      proc.stdinEnabled = false
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) opener.failed("Could not open the browser")
      var next = opener.queued[0]
      opener.queued = opener.queued.slice(1)
      if (next) opener.open(next)
    }
  }
}
