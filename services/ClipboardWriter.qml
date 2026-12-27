import QtQuick
import Quickshell.Io

// Copies text without putting it in any process's argv, where other local users
// could read it from /proc: it goes to wl-copy on stdin. To paste, it presses
// the keys for that once the launcher is gone, unless meanwhile the launcher
// opened again, another window took over or something else was copied.
Item {
  id: writer

  required property var host
  // What is still to be pasted.
  property var pasting: null
  signal failed(string message)

  function copy(text, mime) { writer.send({ text: text, mime: mime }) }
  // Into `window`, or the one you are in.
  function paste(text, mime, window) { writer.send({ text: text, mime: mime, window: window || writer.host.windows.front, paste: true }) }
  // A file of ours (a Clipboard History image or long text): its path and
  // MIME type are on the command line, never its contents.
  function copyFile(path, mime, paste) { writer.send({ file: path, mime: mime, window: writer.host.windows.front, paste: paste }) }

  // Text is always named as such: left to guess, wl-copy asks xdg-mime, which
  // can't tell for a single character and says binary, so nothing pastes it.
  function send(item) {
    // A blocked clipboard owner must not hold the next copy behind it.
    copier.cancel()
    checker.cancel()
    writer.pasting = item.paste ? item : null
    writer.run(copier, item, 'exec timeout -k 0.2 2 wl-copy --type "$1"', function(exitCode) {
      if (exitCode) {
        writer.pasting = null
        writer.failed("Could not copy to the clipboard")
      } else if (item === writer.pasting) writer.host.whenHidden(function() {
        item.until = Date.now() + 2000
        writer.check(item)
      })
    })
  }

  // The launcher's own field must not get it.
  function cancelPaste() {
    writer.pasting = null
    checker.cancel()
    keys.running = false
  }

  // Whether the clipboard still has it. Reading a huge copy takes a while, so if
  // something was copied meanwhile it starts over: it needn't be anything else,
  // a clipboard manager takes copies over. So does an answer we read late, when
  // the shell was busy.
  function check(item) {
    if (item !== writer.pasting) return
    var left = (item.until - Date.now()) / 1000
    if (left <= 0) { writer.press(item, false); return }
    writer.run(checker, item, `
      LC_ALL=C
      set -o pipefail
      exec 3< <(exec setpriv --pdeathsig TERM wl-paste --watch echo)
      read -rt ${left} -u 3 || exit 1
      exec 4<&0
      timeout ${left} wl-paste --no-newline --type "$1" | cmp -s - /dev/fd/4 || exit 1
      echo $EPOCHREALTIME
      ! read -t 0 -u 3 || exit 2`, function(exitCode, checkedAt) {
      if (item !== writer.pasting) return
      if (exitCode === 2 || !exitCode && Date.now() - checkedAt * 1000 > 15) writer.check(item)
      else writer.press(item, !exitCode && Date.now() <= item.until)
    })
  }

  function press(item, unchanged) {
    var window = writer.host.windows.active
    if (!unchanged || !window || window !== item.window || writer.host.launcherHasKeyboard) {
      writer.pasting = null
      writer.failed("Not pasted: the window or the clipboard changed, or it took too long")
      return
    }
    // Terminals: most map Shift+Insert to the primary selection, and
    // Herdr passes it to the pane's program.
    // Omarchy gives terminal apps their own ids (default/hypr/apps/terminals.lua).
    keys.command = /alacritty|kitty|^foot(client)?$|^org\.codeberg\.dnkl\.foot$|^(org\.omarchy|TUI)\.|wezterm|ghostty|konsole|gnome[-.]terminal|ptyxis|herdr/i.test(window.appId)
      ? ["wtype", "-M", "ctrl", "-M", "shift", "-k", "v", "-m", "shift", "-m", "ctrl"] : ["wtype", "-M", "shift", "-k", "Insert", "-m", "shift"]
    keys.running = true
    writer.pasting = null
  }
  Process { id: keys }

  // Runs a script with the item on stdin; $1 is its MIME type.
  function run(runner, item, script, done) {
    runner.queue({
      script: 'if [[ $2 ]]; then exec <"$2" || exit; fi; ' + script, parameters: [item.mime || "text/plain", item.file || ""],
      input: item.text, done: function(output, exitCode) { done(exitCode, output) }
    })
  }
  Script { id: copier }
  Script { id: checker }
}
