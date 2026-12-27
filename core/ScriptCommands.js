// Script Commands: executables in the script
// commands folder whose comment headers (`# @raycast.title …`) make them
// root-search commands. Pure logic; services/ScriptCommandSource.qml scans
// the folder and services/ScriptRunner.qml runs them.

var HEADER = /^(?:#|REM|::|\/{2})\s*@raycast\.(\w+)\s+(.*)$/i
var KEYS = ["schemaVersion", "title", "mode", "packageName", "icon", "iconDark", "description", "author",
  "authorURL", "currentDirectoryPath", "needsConfirmation", "refreshTime", "argument1", "argument2", "argument3"]
var MODES = { fullOutput: "fullOutput", "full-output": "fullOutput", compact: "compact", silent: "silent", inline: "inline" }
var TERMINAL_GLYPH = ""   // nf-fa-terminal

// One file per record: "\x1e<path>\n<first lines>" (the scan script's output).
function splitScan(output) {
  return String(output || "").split("\x1e").slice(1).map(function(chunk) {
    var nl = chunk.indexOf("\n")
    return nl < 0 ? { path: chunk, text: "" } : { path: chunk.slice(0, nl), text: chunk.slice(nl + 1) }
  })
}

function titleCase(name) {
  return String(name).replace(/[-_]+/g, " ").replace(/\b\w/g, function(c) { return c.toUpperCase() })
}

// "10s", "5m", "2h" or "1d" in milliseconds, 10 s at least; 0 for anything else.
function refreshTime(text) {
  var m = String(text || "").match(/^(\d+)([smhd])$/)
  return m ? Math.max(10, m[1] * { s: 1, m: 60, h: 3600, d: 86400 }[m[2]]) * 1000 : 0
}

function dirname(path) { return String(path).replace(/\/[^\/]*$/, "") || "/" }

// {command} or {error} for one script's text.
function parse(text, path) {
  var h = {}
  var lower = {}
  KEYS.forEach(function(k) { lower[k.toLowerCase()] = k })
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = lines[i].trim().match(HEADER)
    if (m && lower[m[1].toLowerCase()]) h[lower[m[1].toLowerCase()]] = m[2].trim()
  }
  if (h.schemaVersion !== "1") return { error: "needs @raycast.schemaVersion 1" }
  if (!h.title) return { error: "needs @raycast.title" }
  var mode = MODES[h.mode]
  if (typeof mode !== "string") return { error: "needs @raycast.mode (fullOutput, compact, silent or inline)" }
  var refresh = refreshTime(h.refreshTime)
  if (mode === "inline" && !refresh) mode = "compact"

  var args = []
  if (mode !== "inline") {
    for (var n = 1; n <= 3; n++) {
      var raw = h["argument" + n]
      if (!raw) continue
      var a
      try { a = JSON.parse(raw) } catch (e) { return { error: "argument" + n + " is not JSON" } }
      if (!a || typeof a !== "object" || Array.isArray(a)) return { error: "argument" + n + " needs a JSON object" }
      var type = a.type || "text"
      if (["text", "password", "dropdown"].indexOf(type) < 0) return { error: "argument" + n + " has unknown type " + type }
      var options = []
      if (type === "dropdown") {
        options = (Array.isArray(a.data) ? a.data : []).filter(function(o) { return o && o.value !== undefined })
          .map(function(o) { return { title: String(o.title || o.value), value: String(o.value) } })
        if (!options.length) return { error: "argument" + n + " dropdown has no data" }
      }
      args.push({
        name: "argument" + n, position: n, type: type, placeholder: String(a.placeholder || "Argument " + n),
        required: a.optional !== true, percentEncoded: a.percentEncoded === true, options: options
      })
    }
  }

  var dir = dirname(path)
  return {
    command: {
      path: path,
      title: h.title,
      mode: mode,
      refreshTime: refresh,
      packageName: h.packageName || titleCase(dir.replace(/^.*\//, "")),
      description: h.description || "",
      icon: h.icon || "",
      // Relative to the script's folder; the runner's `cd` resolves "..".
      cwd: (h.currentDirectoryPath || "").charAt(0) === "/" ? h.currentDirectoryPath : dir + "/" + (h.currentDirectoryPath || "."),
      needsConfirmation: h.needsConfirmation === "true" && mode !== "inline",
      arguments: args
    }
  }
}

// Emoji and other short text icons render as a glyph; image paths and URLs
// fall back to the terminal glyph. shortcut: no image icons, add them when
// someone ships scripts with .png icons.
function glyphFor(icon) {
  var s = String(icon || "")
  return s && s.length <= 8 && !/[\/.]/.test(s) ? s : TERMINAL_GLYPH
}

// `line`: what an inline script printed last time.
function candidate(cmd, line) {
  return {
    id: "script:" + cmd.path,
    type: "command",
    kind: "script",
    title: cmd.title,
    subtitle: (cmd.mode === "inline" && line) || (cmd.packageName === "Script Commands" ? "" : cmd.packageName),
    keywords: [cmd.packageName].concat(cmd.description ? [cmd.description] : []),
    typeLabel: "Script Command",
    glyph: glyphFor(cmd.icon),
    glyphFont: "",
    arguments: cmd.arguments,
    script: cmd,
    browsable: true
  }
}

// Positional $1..$3 for the run, or {error, index} for the first bad one.
// Empty optional arguments still hold their place as "".
function argv(cmd, values) {
  var out = []
  for (var i = 0; i < cmd.arguments.length; i++) {
    var def = cmd.arguments[i]
    var v = String((values && values[def.name]) || "")
    if (def.type !== "password") v = v.trim()
    if (!v && def.required) return { error: "Type a " + def.placeholder.toLowerCase() + " first", index: i }
    if (v && def.type === "dropdown" && !def.options.some(function(o) { return o.value === v }))
      return { error: v + " is not a " + def.placeholder.toLowerCase() + " option", index: i }
    while (out.length < def.position - 1) out.push("")
    out.push(def.percentEncoded ? encodeURIComponent(v) : v)
  }
  return { argv: out }
}

// Output as plain text: no escape codes, only the end of a line written over
// with \r, and none of `secrets`, the passwords the script was given.
function clean(output, secrets) {
  // Loops, because a pattern would look at a long run of \r again and again.
  function lastWritten(line) {
    var end = line.length
    while (line[end - 1] === "\r") end--
    return line.slice(line.lastIndexOf("\r", end - 1) + 1, end)
  }
  return hide(output.replace(/\x1b(?:\[[0-9;:?]*[@-~]?|\][^\x07\x1b]*(?:\x07|\x1b\\)?|.)|[\x00-\x08\x0b\x0c\x0e-\x1f]/g, "")
    .split("\n").map(lastWritten).join("\n"), secrets)
}
function hide(text, secrets) { return secrets.reduce(function(t, secret) { return t.split(secret).join("••••") }, text) }

// The toast or HUD a finished run shows: the last line of its combined stdout
// and stderr. For an inline script, the first, beside its title.
function outcome(run) {
  var cmd = run.script
  if (run.stopped) return { style: "success", title: cmd.title + " stopped" }
  var lines = run.output.split("\n").filter(function(l) { return l.trim() })
  var inline = cmd.mode === "inline"
  var line = (lines[inline ? 0 : lines.length - 1] || "").trim()
  if (run.exitCode === 0) return { style: "success", title: line || (inline ? "" : cmd.title + " finished") }
  return { style: "failure", title: (inline ? "⚠️ Error: " : "") + (line || cmd.title + " failed (exit " + run.exitCode + ")") }
}

// Above the output, like "Finished in 1.2 s".
function status(run) {
  var s = Math.round(run.elapsed / 100) / 10
  var time = s < 60 ? s + " s" : Math.floor(s / 60) + " min " + Math.floor(s % 60) + " s"
  if (run.running) return "Running…" + (run.elapsed ? " " + time : "")
  return (run.stopped ? "Stopped after " : run.exitCode === 0 ? "Finished in " : "Failed (exit " + run.exitCode + ") after ") + time
}

function fileName(title) { return (title.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "script") + ".sh" }

// A new script. Headers behind ## are ignored.
function template(title) {
  return [
    "#!/bin/bash",
    "# @raycast.schemaVersion 1",
    "# @raycast.title " + title,
    "# @raycast.mode fullOutput",
    "",
    "# Other modes: compact shows the last line, silent the same after closing the",
    "# launcher, and inline the first line beside the title, every refreshTime.",
    "# More to set, by removing one #:",
    "## @raycast.icon 👋",
    "## @raycast.description What it does",
    "## @raycast.refreshTime 5m",
    "## @raycast.needsConfirmation true",
    '## @raycast.argument1 { "type": "text", "placeholder": "Name" }',
    '## @raycast.argument2 { "type": "password", "placeholder": "Token", "optional": true }',
    '## @raycast.argument3 { "type": "dropdown", "placeholder": "Size", "data": [{ "title": "Small", "value": "s" }, { "title": "Large", "value": "l" }] }',
    "",
    'echo "Hello $1"',
    ""
  ].join("\n")
}

// The dropdown option after `value`, `step` places on, wrapping.
function cycleOption(def, value, step) {
  var opts = def.options || []
  if (!opts.length) return ""
  var at = -1
  for (var i = 0; i < opts.length; i++) if (opts[i].value === value) at = i
  if (at < 0) return opts[step > 0 ? 0 : opts.length - 1].value
  return opts[(at + step + opts.length) % opts.length].value
}

function optionTitle(def, value) {
  var opts = def.options || []
  for (var i = 0; i < opts.length; i++) if (opts[i].value === value) return opts[i].title
  return value
}

if (typeof module !== "undefined") {
  module.exports = {
    splitScan: splitScan, parse: parse, candidate: candidate, argv: argv, clean: clean,
    outcome: outcome, status: status, fileName: fileName, template: template, cycleOption: cycleOption, optionTitle: optionTitle
  }
}
