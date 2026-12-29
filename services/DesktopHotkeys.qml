import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core/Hotkeys.js" as Hotkeys

// The hotkeys beside the results. Only Omarchy's help can tell us what
// a Lua bind runs. Even a cache hit reads every Lua file, so ask for
// records only when something changed, and always while hidden.
Item {
  id: source

  required property var host
  readonly property var hotkeys: Hotkeys.parse(source.records)
  property string records: ""
  readonly property bool hidden: !source.host.launcherOpen && !source.host.launcherHasKeyboard
  readonly property var preferences: Hotkeys.preferenceFiles((name) => Quickshell.env(name))
  property string lastCheck: ""
  property bool pending: true
  onHiddenChanged: source.pending = true

  function invalidate() {
    source.lastCheck = ""
    source.pending = true
  }
  Timer {
    running: source.hidden && source.pending && !probe.running && !hotkeysHelp.running
    interval: 200
    onTriggered: {
      source.pending = false
      probe.running = true
    }
  }
  Connections {
    target: source.host.desktop === "hyprland" ? Hyprland : null
    function onRawEvent(event) {
      if (event.name === "configreloaded" || event.name.includes("activelayout")) source.invalidate()
    }
  }
  Connections {
    target: source.host.appLibrary
    ignoreUnknownSignals: true
    function onAppsChanged() { source.invalidate() }
  }
  Instantiator {
    model: source.preferences
    FileView {
      required property string modelData
      path: modelData
      watchChanges: true
      printErrors: false
      onFileChanged: reload()
      readonly property string contents: text()
      onContentsChanged: source.invalidate()
    }
  }

  // A runtime bind can change with no reload event. Check Hyprland and
  // file metadata once after closing. Include the preferences in case
  // their directory didn't exist when FileView started watching it.
  Process {
    id: probe
    property string check: ""
    command: ["timeout", "-k", "0.2", "2", "bash", "-c", 'set -o pipefail
      cd "$OMARCHY_PATH" || exit
      shopt -s nullglob globstar
      files=(bin/omarchy-menu-keybindings "$HOME"/.config/hypr/**/*.lua default/hypr/bindings/**/*.lua)
      IFS=: read -ra data <<<"${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
      for dir in "${data[@]}"; do set -- "$@" "$dir/applications/mimeinfo.cache"; done
      for f in "$@" default/hypr/bindings.lua bin/omarchy-{cmd-default-browser,launch-files} /usr/share/omarchy-platform/key-names
      do [[ ! -e $f ]] || files+=("$f"); done
      live=$(timeout -k 0.2 1 hyprctl --batch "j/getoption input:kb_layout ; j/getoption input:kb_variant ; binds") && [[ $live ]] || exit 1
      {
        printf %s "$live"
        LC_ALL=C stat -Lc "%n %i %.9Y %.9Z" -- "${files[@]}"
      } | sha256sum', "hatchway-hotkeys"].concat(source.preferences)
    stdout: StdioCollector { id: stamp }
    onExited: function(code) {
      if (source.pending) return
      probe.check = code === 0 ? stamp.text : ""
      if (!probe.check || probe.check !== source.lastCheck) hotkeysHelp.running = true
    }
  }

  Process {
    id: hotkeysHelp
    // An older help has no --records and would open instead. The sed adds the app
    // behind each of Omarchy's own launchers. Allow for Omarchy's ten-second
    // Lua limit, but don't let a stuck helper block every later refresh.
    command: ["timeout", "-k", "0.2", "12", "bash", "-c", 'set -o pipefail
      cd "$OMARCHY_PATH/bin" && grep -q -- --records omarchy-menu-keybindings || exit 1
      status=0
      browser=$(omarchy-cmd-default-browser) || status=2
      terminal=$(xdg-terminal-exec --print-id) || status=2
      files=$(sed -n "s/.*uwsm-app -- //p" omarchy-launch-files) || status=2
      omarchy-menu-keybindings --records | sed -E "
        s/\\tlua\\t.*omarchy:panel\\.(\\S+)\\"\\)$/\\texec\\tomarchy-shell shell summon \\1/
        /\\tomarchy-launch-browser$/{p; s/\\S+$/$browser/}
        /\\tomarchy-launch-terminal$/{p; s/\\S+$/$terminal/}
        /\\tomarchy-launch-files$/{p; s/\\S+$/$files/}" || exit 1
      exit "$status"']
    stdout: StdioCollector { id: hotkeyOutput }
    onExited: function(code) {
      // A reopen or another change supersedes this read. Keep the last
      // good hints on failure and retry on the next close.
      // With a missing default (2), the other shortcuts are still usable.
      if (!source.pending && (code === 0 || code === 2)) source.records = hotkeyOutput.text
      source.lastCheck = !source.pending && code === 0 ? probe.check : ""
    }
  }
}
