import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard capture for Clipboard History: `wl-paste --watch`
// runs captureScript on every new selection, which prints one JSON line per
// copy. Images and long text go to files under `directory` (0700), named by
// content hash; short text travels in the JSON line, never on a command line.
// Until it is wanted, a copy is only in `staging` (0700), which is in memory.
// Password managers' copies (x-kde-passwordManagerHint, CLIPBOARD_STATE
// sensitive) are skipped before anything is read or written.
Item {
  id: watcher

  property string directory: ""
  required property string staging
  property bool enabled: true
  // The app a copy is from, or false to leave the copy out. Asked when something is
  // copied, not when it has been read: by then you may be elsewhere.
  required property var source
  // Takes a copy with its file in place, and whether to record it.
  required property var record

  readonly property bool wanted: watcher.enabled && watcher.directory !== ""
  onWantedChanged: {
    watch.running = false
    if (watcher.directory) reap.running = true
  }

  // $1 is the clipboard directory, $2 the staging one. Each copy is read in the background, so that
  // the next one is reported at once. A file stays `pending` until it is kept.
  readonly property string captureScript: '
echo $$
[[ ${CLIPBOARD_STATE:-} == data ]] || exit 0
dir=$1 max=8192
umask 077
exec 3<&0
(
trap "" PIPE
tmp=$(mktemp -p "$2" capture.XXXXXX) || exit
trap \'rm -f -- "$tmp"\' EXIT
types=$(timeout 1s wl-paste --list-types 2>/dev/null)
grep -qx x-kde-passwordManagerHint <<<"$types" && exit
# The selection owner streams the copy and can stall; a cut-off copy is dropped.
timeout 2s cat <&3 >"$tmp" 2>/dev/null || exit
type=text mime=text/plain ext=txt
image=$(grep -m1 -xE "image/(png|jpeg|webp|gif|bmp)" <<<"$types")
if [[ $image ]]; then
  timeout 2s wl-paste --type "$image" >"$tmp" 2>/dev/null || exit
  type=image mime=$image ext=${image#image/}; [[ $ext == jpeg ]] && ext=jpg
elif ! grep -qE "^(text/|UTF8_STRING$|STRING$|TEXT$)" <<<"$types"; then exit
elif grep -qx text/uri-list <<<"$types"; then
  # Files copied in a file manager: keep their URI list, not the plain-text paths.
  # A sentinel keeps command substitution from stripping the final LF of CRLF.
  uris=$(timeout 2s wl-paste --no-newline --type text/uri-list 2>/dev/null && printf .) || exit
  if [[ $uris == file://* ]]; then printf %s "${uris%.}" >"$tmp" || exit; mime=text/uri-list; fi
fi
bytes=$(stat -c %s -- "$tmp")
hash=$(md5sum <"$tmp") && hash=${hash%% *} || exit
path= text=/dev/null
[[ $type == image ]] || text=$tmp
if [[ $type == image ]] || ((bytes > max)); then path=$dir/$([[ $type == text ]] && echo file-)$hash.$ext; fi
line=$(head -c $max -- "$text" | jq -cRs --arg id $$ --arg type $type --arg mime "$mime" --arg path "$path" --arg pending "${path:+$tmp}" --arg hash "$hash" --argjson bytes "$bytes" \
  \'{$id, $type, text: ., $mime, $path, $pending, $hash, $bytes}\') || exit
# One line at a time. If nobody reads it any more, the file goes.
exec 4<"$dir" && flock 4 && printf "%s\\n" "$line" && [[ $path ]] && tmp=
) &
'

  // Ends what an earlier instance of the plugin left running (hatchway reload),
  // and clears away copies nobody kept. pdeathsig ends ours with the shell.
  Process {
    id: reap
    command: ["bash", "-c", 'pkill -f "^(wl-paste --watch )?bash -c .* [h]atchway-clipboard "; rm -f -- "$1"/capture.* "$2"/capture.*', "hatchway-reap", watcher.staging, watcher.directory]
    onExited: if (watcher.wanted) watch.running = true
  }

  // The newest copy: {id, source}. One that was replaced while it was read is
  // dropped, since what it was and where it came from can't be told any more.
  property var latest: null

  // Copies in the order they came: {copy, kept}. A big one is kept later than a
  // short one that came after it.
  property var queue: []
  function flush() { while (watcher.queue[0]?.kept) watcher.record(watcher.queue.shift().copy, watcher.wanted) }

  Process {
    id: watch
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "bash", "-c", watcher.captureScript, "hatchway-clipboard", watcher.directory, watcher.staging]
    onStarted: watcher.latest = null
    stdout: SplitParser {
      onRead: function(line) {
        if (/^\d+$/.test(line)) {
          // The first is what was there when it started, which is old news.
          var source = !!watcher.latest && watcher.source()
          watcher.latest = { id: source === false ? "" : line, source: source }
          return
        }
        var copy = JSON.parse(line), pending = copy.pending, current = watcher.wanted && copy.id === watcher.latest.id
        delete copy.id
        delete copy.pending
        copy.source = watcher.latest.source
        if (current) {
          var item = { copy: copy, kept: !pending }
          watcher.queue.push(item)
          if (pending) keeper.createObject(watcher, { pending: pending, path: copy.path, running: true }).exited.connect(function(exitCode) {
            item.kept = !exitCode
            if (exitCode) watcher.queue.splice(watcher.queue.indexOf(item), 1)
            watcher.flush()
          })
          watcher.flush()
        } else if (pending) Quickshell.execDetached(["rm", "-f", "--", pending])
      }
    }
    // A dead watcher silently stops the history; bring it back.
    onExited: function(exitCode) {
      if (!watcher.wanted) return
      console.warn("[hatchway] the clipboard watcher stopped (" + exitCode + "); starting it again")
      // 127 is wl-paste missing (wl-clipboard not installed): retry once a
      // minute rather than spawning a process every 2 s for nothing.
      restartTimer.interval = exitCode === 127 ? 60000 : 2000
      restartTimer.restart()
    }
  }

  // Puts a copy's file in the directory, whole or, on a full disk, not at all.
  Component {
    id: keeper
    Process {
      id: keeping
      property string pending
      property string path
      command: ["bash", "-c", 'umask 077; new=${2%/*}/capture.$$; trap \'rm -f -- "$1" "$new"\' EXIT
cmp -s -- "$1" "$2" || { cp -- "$1" "$new" && mv -- "$new" "$2"; }', "hatchway-keep", keeping.pending, keeping.path]
      onExited: keeping.destroy()
    }
  }

  Timer {
    id: restartTimer
    onTriggered: if (watcher.wanted && !watch.running) watch.running = true
  }
}
