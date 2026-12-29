import QtQuick
import Quickshell.Io
import qs.Commons
import "../services"
import "../core/RootSearch.js" as RootSearch
import "../core/ScriptCommands.js" as ScriptCommands

// Script Commands: the user's own scripts as commands.
Feature {
  id: scripts

  kinds: ["script-output"]
  prefixes: ["output:"]
  candidates: source.commands.map(function(c) { return ScriptCommands.candidate(c, scripts.lines[c.path]) }).concat([
    { id: "builtin:create-script-command", title: "Create Script Command", keywords: ["script", "new", "template"], arguments: [{ name: "name", placeholder: "Name", required: true }] },
    { id: "builtin:script-commands-folder", title: "Open Script Commands Folder", keywords: ["script"] }
  ].map(function(c) { return RootSearch.command(Object.assign({ browsable: false, glyph: "\uf120" }, c)) }))   // nf-fa-terminal

  // An inline result can change without changing the command.
  onCandidatesChanged: scripts.trackTargets((old, c) => old.script === c.script || JSON.stringify(old.script) === JSON.stringify(c.script))

  function opened() { source.refresh() }

  readonly property var editAction: ({ id: "edit-script", title: "Edit Script", shortcut: "Ctrl E", section: "script", icon: "edit" })
  function commandActions(candidate) {
    if (!candidate.script) return [{ id: "open", title: candidate.title, icon: "open" }]
    return [{ id: "open", title: "Run Script", icon: "run" }, scripts.editAction, { id: "show-folder", title: "Show in Folder", section: "script", icon: "folder" }]
  }
  function commandAbout(candidate) { return candidate.script ? [{ label: "Script", value: candidate.script.path }, { label: "Mode", value: candidate.script.mode }] : [] }

  function argumentsFor(candidate, request) {
    if (source.scanning) throw new Error("Still checking scripts. Try again.")
    scripts.checkTarget(candidate, request, scripts.changed)
    var args = ScriptCommands.argv(candidate.script, request.arguments || {})
    if (args.error) throw new Error(args.error)
    return args.argv
  }

  function question(script) {
    return script.needsConfirmation ? { title: script.title, message: "Are you sure you want to run this script?", primary: "Run", destructive: false } : null
  }
  function commandConfirmation(action, candidate, request) {
    if (action !== "open" || !candidate.script || !candidate.script.needsConfirmation) return null
    scripts.argumentsFor(candidate, request)
    return scripts.question(candidate.script)
  }

  function run(action, candidate, request) {
    var script = candidate.script
    if (action === "edit-script") return scripts.edit(script.path)
    if (action === "show-folder" || candidate.id === "builtin:script-commands-folder") {
      scripts.host.openTarget(source.directory)
      return { close: true }
    }
    if (action !== "open") throw new Error("Unknown action " + action)
    if (!script) return scripts.create(String(request.arguments.name || "").trim() || "Script")
    var args = scripts.argumentsFor(candidate, request), last = scripts.runs[script.path]
    if (script.mode === "fullOutput") {
      // Closing the launcher leaves it running; this is the way back to it.
      if (!last || !last.running) scripts.start(script, args)
      return { push: { kind: "script-output", title: script.title, path: script.path } }
    }
    scripts.start(script, args)
    if (script.mode === "silent") return { close: true }
    return { toast: { style: "success", title: "Running " + script.title + "…" } }
  }

  ScriptCommandSource {
    id: source
    directory: scripts.host.directoriesReady ? scripts.host.paths.scriptCommands : ""
    onDirectoryChanged: refresh()
  }

  // Only fullOutput has a view to return to, with Copy Output and Run Again.
  property var runs: ({})
  property var inlineRuns: ({})
  function start(script, args) {
    var run = runner.run(script, args)
    if (script.mode === "inline") scripts.inlineRuns[script.path] = run
    if (script.mode !== "fullOutput") return
    var last = scripts.runs[script.path]
    if (last && !last.running) last.destroy()
    scripts.runs = Object.assign({}, scripts.runs, { [script.path]: run })
  }

  // What the inline scripts printed, by path.
  property var lines: ({})

  ScriptRunner {
    id: runner
    onFinished: function(run) {
      var script = run.script, result = ScriptCommands.outcome(run)
      if (script.mode === "inline") {
        // A manual run can finish before an earlier automatic refresh.
        if (scripts.inlineRuns[script.path] === run) {
          scripts.inlineRuns[script.path] = { startedAt: run.startedAt }
          if (result.title !== scripts.lines[script.path]) scripts.lines = Object.assign({}, scripts.lines, { [script.path]: result.title })
        }
      } else if (script.mode === "silent") scripts.host.hud(result.title, result.style)
      else if (!run.watched) scripts.host.toast(result.style, result.title)
      if (scripts.runs[script.path] !== run) run.destroy()
    }
  }

  // Inline scripts run again while the launcher is open, one at a time and never
  // on the frame that opens it, so that typing doesn't wait for them.
  Timer {
    interval: 300
    repeat: true
    // A replacement at the same path may now need confirmation.
    running: scripts.host.launcherHasKeyboard && scripts.host.settings.loaded && !source.scanning
      && source.commands.some(function(c) { return c.mode === "inline" })
    onTriggered: {
      var due = source.commands.find(function(c) {
        if (c.mode !== "inline") return false
        var last = scripts.inlineRuns[c.path], settings = scripts.host.settings.doc.commands["script:" + c.path]
        return !(settings && settings.enabled === false) && (!last || (!last.running && Date.now() - last.startedAt >= c.refreshTime))
      })
      if (due) scripts.start(due, [])
    }
  }

  function viewSpec(view) {
    return { layout: "output", run: scripts.runs[view.path], placeholder: ScriptCommands.status(scripts.runs[view.path]), empty: {} }
  }
  // One row that is never drawn, for the actions to be about.
  function sections(request) { return [{ id: "output", title: "", rows: [{ id: "output:" + request.view.path, title: request.view.title }] }] }

  function runFor(id) { return scripts.runs[id.slice("output:".length)] }
  function actions(id) {
    return [{ id: "copy-output", title: "Copy Output", shortcut: "↵", section: "primary", icon: "copy" },
      scripts.runFor(id).running ? { id: "stop", title: "Stop Script", shortcut: "Ctrl S", section: "script", icon: "close" }
        : { id: "run-again", title: "Run Again", shortcut: "Ctrl R", section: "script", icon: "run" }, scripts.editAction]
  }
  readonly property string changed: "Script changed or removed. Find it again in Search."
  function matchesRun(run) {
    var current = source.commands.find((c) => c.path === run.script.path)
    return JSON.stringify(current) === JSON.stringify(run.script)
  }
  function confirmation(action, id) {
    if (action !== "run-again") return null
    var run = scripts.runFor(id)
    if (!source.scanning && !scripts.matchesRun(run)) throw new Error(scripts.changed)
    return scripts.question(run.script)
  }
  function perform(action, id) {
    var run = scripts.runFor(id)
    if (action === "edit-script") return scripts.edit(run.script.path)
    if (action === "stop") run.stop()
    // Headers may have changed while the question was open. Reuse arguments
    // only for the same command and while its output is still on screen.
    if (action === "run-again") source.refresh(function() {
      if (run !== scripts.runFor(id) || !run.watched || run.running) return
      if (!scripts.matchesRun(run)) scripts.host.toast("failure", scripts.changed)
      else scripts.start(run.script, run.args)
    })
    if (action !== "copy-output") return {}
    if (!run.output) return { toast: { style: "failure", title: "No output to copy" } }
    scripts.host.clipboard.copy(run.output)
    return {}
  }

  function edit(path) {
    Util.execArgv(["omarchy-launch-editor", path])
    return { close: true }
  }

  function create(title) {
    creator.path = source.directory + "/" + ScriptCommands.fileName(title)
    creator.title = title
    creator.stdinEnabled = true
    creator.running = true
    return { close: true }
  }
  Process {
    id: creator
    property string path: ""
    property string title: ""
    // The path is the first line. -C: never over a script that is there.
    command: ["bash", "-c", 'umask 077; set -C; IFS= read -r path; { cat && chmod u+x /dev/stdout; } >"$path"']
    onStarted: { write(creator.path + "\n" + ScriptCommands.template(creator.title)); stdinEnabled = false }
    onExited: function(exitCode) {
      if (exitCode !== 0) { scripts.host.toast("failure", "Could not create " + creator.path + ". Is it there already?"); return }
      source.refresh()
      scripts.edit(creator.path)
    }
  }
}
