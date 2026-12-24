// The desktop's own hotkeys by the command each one runs. Only the same command
// counts: "Browser (private)" is not the browser's.

var KEYS = { RETURN: "↵", ESCAPE: "Esc", LEFT: "←", RIGHT: "→", UP: "↑", DOWN: "↓", COMMA: ",", PERIOD: ".", SLASH: "/", MINUS: "-", EQUAL: "=" }

// A command without what starts it (uwsm-app, looking for its window first), or
// a desktop entry's path and %U.
function plain(command) {
  return command.replace(/["']|^\/usr\/bin\/| %\w$/g, "")
    .replace(/^omarchy-launch-or-focus-webapp .*?(?=https?:)/, "omarchy-launch-webapp ")
    .replace(/^(omarchy-launch-or-focus-tui|xdg-terminal-exec .*-e) /, "omarchy-launch-tui ")
    .replace(/^(omarchy-launch-or-focus .*)?uwsm-app -- /, "").replace(/\/$/, "")
}

// {command: hotkey} from lines like "SUPER SHIFT + B → Browser⇥exec⇥omarchy-launch-browser",
// without media keys, the mouse, and plain letters, which can only be a submap's.
function parse(records) {
  var out = Object.create(null)
  records.split("\n").map(function(line) { return /^((?:[A-Z]+ )+\+ (?!XF86|mouse)[^ :]+|PRINT|F\d+) +(?:\/ .*)?→ .*?\texec\t(.+)$/.exec(line) })
    // Longest first, so a command keeps its shortest one.
    .filter(function(m) { return m }).sort(function(a, b) { return b[1].length - a[1].length })
    .forEach(function(m) {
      out[m[2]] = out[plain(m[2])] = m[1].split(/ \+ | /).map(function(key) { return KEYS[key] || key[0] + key.slice(1).toLowerCase() }).join(" ")
    })
  return out
}

function forApp(entry, hotkeys) {
  return hotkeys[entry.id + ".desktop"] || hotkeys[plain((entry.runInTerminal ? "omarchy-launch-tui " : "") + entry.execString)]
}

if (typeof module !== "undefined") module.exports = { parse: parse, forApp: forApp }
