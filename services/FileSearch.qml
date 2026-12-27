import QtQuick
import Quickshell.Io
import "../core/Files.js" as Files

// Finds files by name with fd and ripgrep, which come with Omarchy. fd writes
// every name to a list, which takes a fraction of a second, so there is no index
// to keep up to date; ripgrep goes through that list for each search. What was
// typed, and the names of files, reach the commands on stdin only.
Item {
  id: service

  required property string home
  // Private directory for the list and for pictures of videos and PDFs.
  required property string directory
  required property var scopes
  required property var ignored
  required property bool hidden
  required property bool open

  property bool listed: false
  property int listStatus: 0
  property int searchStatus: 0
  signal listChanged()

  // ------------------------------------------------------------ the list

  readonly property string listPath: service.directory + "/files.list"
  readonly property var folders: Files.searchFolders(service.scopes, service.home)
  // Settings can be opened on top of Search Files, or edited in config.json.
  // Only rebuild the list when the view asks for it.
  readonly property string options: JSON.stringify([service.folders, service.ignored, service.hidden])
  property string listingFor: ""
  onOptionsChanged: if (service.listingFor) {
    service.cancel()
    Qt.callLater(service.listChanged)
  }

  // The next opening always scans again. Remove the list from the runtime
  // directory (usually in RAM) once the current scan has finished.
  onOpenChanged: if (!service.open && service.listingFor) {
    service.listingFor = ""
    service.runLister()
  }
  function refresh() {
    if (!service.open) return
    service.listingFor = service.options
    service.runLister()
  }

  // Serialize removal and scanning. A quick reopen supersedes a queued removal.
  property bool again: false
  function runLister() {
    service.again = lister.running
    lister.running = true
  }

  Process {
    id: lister
    // No folders means no search. With no paths fd would search all of home.
    // The first five levels come first: a search only gets to the first 400 READMEs.
    command: !service.listingFor || !service.folders.length ? ["rm", "-f", "--", service.listPath + ".new", service.listPath]
      : ["timeout", "-k", "0.2", "15", "bash", "-c", 'umask 077; set -o pipefail; list=$1; shift; cd ~ || exit
      trap \'rm -f -- "$list.new"; exit 1\' TERM
      command -v fd >/dev/null || exit 3
      for part in --max-depth=5 --min-depth=6; do nice fd --color never --type f --type d --type l $part "$@" 2>/dev/null || exit 1; done |
        sed "s|^\\./||; s|/$||" >"$list.new" || { rm -f -- "$list.new"; exit 1; }
      mv -f -- "$list.new" "$list"', "hatchway-files", service.listPath]
      // A name with a line break would be two paths in the list.
      .concat(service.hidden ? ["--hidden"] : [], ["*\n*"].concat(service.ignored).map((pattern) => "--exclude=" + pattern), ["."], service.folders)
    onExited: function(exitCode) {
      if (service.again) { service.runLister(); return }
      if (!service.listingFor) return
      service.listStatus = exitCode
      service.listed = true
      service.listChanged()
    }
  }

  // ------------------------------------------------------------ searching

  // timeout exits 124, or reports SIGKILL when its grace period expires.
  function expired(code) { return code === 124 || code === 137 || code === 9 }

  // done([file…]) (Files.parse), unless it is cancelled or another one comes.
  // `folder`: what the paths are in.
  function find(kind, input, folder, done) {
    if (service.listingFor !== service.options) service.refresh()
    // listChanged() asks again: a new file may be the better answer.
    if (kind === "search" && lister.running) return
    // On failure the previous list can still be on disk, with different scopes.
    if (kind === "search" && (!service.folders.length || service.listStatus !== 0)) {
      service.searchStatus = service.listStatus
      done([])
      return
    }
    finder.queue({ timeout: 5, script: service.scripts[kind], parameters: [service.listPath], input: input, done: (text, code) => {
      // A stalled lookup may have printed some matches before it stopped.
      var timedOut = service.expired(code)
      service.searchStatus = timedOut ? code : kind === "folder" ? 0 : service.listStatus
      done(timedOut ? [] : Files.parse(text, folder))
    } })
  }
  function cancel() { finder.cancel() }
  Script { id: finder }

  readonly property var scripts: ({
    // Patterns for the last word and the exact name, then a line per word. The
    // better matches come first: every word in the name, the first at its start;
    // every word in the name; or the others in its folders, like "proj readme". A
    // file is there twice when one of the folders to search is inside another.
    // Only remember duplicates for the files we keep: "." can match almost all.
    // At the cutoff, let rg find exact names farther down. For one word it
    // can find the remaining prefixes too, without awk reading every match.
    search: 'cd ~ && IFS= read -r last && IFS= read -r exact && exec 3<&0 || exit
      mapfile -t hits < <(rg --no-config -i -f <(printf "%s\\n" "$last") "$1" | awk \'
        NR == FNR { words[++n] = $0; next }
        {
          path = name = tolower($0); sub(/.*\\//, "", name); outside = 0
          for (i = 1; i <= n; i++) { if (!index(path, words[i])) next; if (!index(name, words[i])) outside = 1 }
          rank = outside ? 2 : index(name, words[1]) != 1
          if (count[rank] >= 400 || seen[$0]++) next
          count[rank]++
          found[rank] = found[rank] $0 "\\n"
          if (count[0] == 400 || (n == 1 && count[0] + count[1] == 400)) exit
        }
        END { printf "%s%s%s", found[0], found[1], found[2] }\' /dev/fd/3 - | head -n 400)
      if (( ${#hits[@]} == 400 )); then
        {
          rg --no-config -i -m 400 -f <(printf "%s\\n" "$exact") "$1"
          if [[ $exact != *" "* ]]; then rg --no-config -i -m 400 -f <(printf "(^|/)%s\\n" "$last") "$1"; fi
          printf "%s\\n" "${hits[@]}"
        } | awk \'!seen[$0]++\' | head -n 400
      elif (( ${#hits[@]} )); then printf "%s\\n" "${hits[@]}"; fi | ' + service.describe,
    // A folder, then the pattern for its names. Only stat matching entries.
    folder: 'IFS= read -r folder && cd -P -- "$folder" || exit
      rg --no-config -i -m 5000 -f - <(find . -mindepth 1 -maxdepth 1 ! -name "*\n*" -printf "%P\\n" 2>/dev/null) | ' + service.describe,
    // A path a line.
    paths: service.describe
  })
  // Paths that are gone drop out.
  readonly property string describe: 'tr "\\n" "\\0" | find -L -files0-from - -maxdepth 0 ! -type l -printf "%T@\\t%s\\t%y\\t%p\\n" 2>/dev/null'

  // ------------------------------------------------------------- previews

  property int previews: 0
  Script { id: previewer }

  // done({image, text}), unless another preview is asked for first.
  function preview(path, done) {
    previewer.queue({ script: service.previewScript, parameters: [service.directory + "/preview-" + ++service.previews], input: path + "\n", done: (output) => {
      const [type, picture, ...text] = output.split("\n"), itself = Files.isPicture(type)
      done({ image: picture || (itself ? path : ""), text: itself ? "" : text.join("\n") })
    } })
  }

  // The type, the picture made of it if any, then text.
  readonly property string previewScript: 'umask 077; IFS= read -r path; rm -f -- "${1%-*}"-*.png
      if [[ -d $path ]]; then
        cd -P -- "$path" && printf "inode/directory\\n\\n" && ls -A --group-directories-first | head -n 60
        exit
      fi
      [[ -f $path ]] && exec <"$path" || exit
      type=$(file -Lb --mime-type /dev/stdin); picture=
      case $type in
        video/*) timeout 5 ffmpegthumbnailer -s 640 -i /dev/stdin -o "$1.png" ;;
        application/pdf) timeout 5 pdftoppm -png -singlefile -scale-to 900 /dev/stdin "$1" ;;
      esac &>/dev/null
      [[ -s $1.png ]] && picture=$1.png
      printf "%s\\n%s\\n" "$type" "$picture"
      case $type in
        text/*|*/json|*+json|*/xml|*+xml|*/javascript|*/x-shellscript|*/toml|*/yaml|*/x-yaml|*/x-ndjson|*/sql) head -c 12000 ;;
      esac 2>/dev/null'
}
