import QtQuick
import Quickshell.Io

// Runs one bash script at a time. A job is {script, parameters ($1…), input
// (stdin), done(output, exitCode)}. One that arrives meanwhile waits, in place of
// any that waited already, and what runs still ends by itself but isn't `done`.
Process {
  id: runner
  property var job: null
  property var next: null
  function queue(job) {
    runner.next = job
    if (!runner.running) runner.start()
  }
  // Ends what runs too.
  function cancel() {
    runner.next = null
    if (runner.job) runner.job.done = null
    runner.running = false
  }
  function start() {
    runner.job = runner.next
    runner.next = null
    runner.command = ["bash", "-c", runner.job.script, "hatchway-script"].concat(runner.job.parameters || [])
    runner.stdinEnabled = true
    runner.running = true
  }
  onStarted: { write(runner.job.input || ""); runner.stdinEnabled = false }
  stdout: StdioCollector { id: output }
  onExited: function(exitCode) {
    if (runner.next) runner.start()
    else runner.job.done?.(output.text, exitCode)
  }
}
