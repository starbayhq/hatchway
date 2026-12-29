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

  property int listStatus: 0
  property int searchStatus: 0
  readonly property int missingAddress: -1
  readonly property int failedLookup: -2
  readonly property int unreadableFolder: -3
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

  // The next opening scans again. Stop reading names as soon as the
  // view closes, then remove the list and any unfinished replacement.
  onOpenChanged: if (!service.open && service.listingFor) {
    service.listingFor = ""
    service.listStatus = service.searchStatus = 0
    service.runLister(true)
  }
  function refresh() {
    if (!service.open) return
    var replacing = !!service.listingFor && service.listingFor !== service.options
    service.listingFor = service.options
    service.runLister(replacing)
  }

  // Serialize removal and scanning. A quick reopen supersedes a queued removal.
  property bool again: false
  function runLister(stopScan) {
    service.again = lister.running
    if (service.again && stopScan) lister.running = false
    else lister.running = true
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
      // Failed lookups can have printed a partial answer. A queued Enter
      // must never reach a match from one of those.
      if (code) {
        service.searchStatus = service.expired(code) ? code : kind === "folder" ? service.unreadableFolder : service.failedLookup
        done([])
        return
      }
      service.searchStatus = kind === "address" && !text ? service.missingAddress : kind === "paths" ? service.listStatus : 0
      done(Files.parse(text, folder))
    } })
  }
  function cancel() { finder.cancel() }
  Script { id: finder }

  // rg exits 1 for no hits. It can also lose its reader once awk has enough.
  readonly property string lookup: 'set -o pipefail
    matches() { rg --no-config -i "$@" 2>/dev/null; case $? in 0|1|141) return 0;; *) return 2;; esac; }
    '
  readonly property var scripts: ({
    // Patterns for the last word, stem and complete name, then a line per word. The
    // better matches come first: every word in the name, the first at its start;
    // every word in the name; or the others in its folders, like "proj readme". A
    // file is there twice when one of the folders to search is inside another.
    // Only remember duplicates for the files we keep: "." can match almost all.
    // At the cutoff, let rg find exact names farther down. For one word it
    // can find the remaining prefixes too, without awk reading every match.
    // Even the stem matches can fill a page with report.pdf.001, .002, …
    search: service.lookup + 'cd ~ && IFS= read -r last && IFS= read -r exact && IFS= read -r literal && exec 3<&0 || exit
      mapfile -t hits < <(matches -f <(printf "%s\\n" "$last") "$1" | awk \'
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
        END { printf "%s%s%s", found[0], found[1], found[2] }\' /dev/fd/3 -)
      wait "$!" || exit 2
      if (( ${#hits[@]} >= 400 )); then
        mapfile -t names < <(matches -m 400 -f <(printf "%s\\n" "$exact") "$1")
        wait "$!" || exit 2
        {
          if (( ${#names[@]} == 400 )); then matches -m 400 -f <(printf "%s\\n" "$literal") "$1" || exit 2; fi
          if (( ${#names[@]} )); then printf "%s\\n" "${names[@]}"; fi
          if [[ $exact != *" "* ]]; then matches -m 400 -f <(printf "(^|/)%s\\n" "$last") "$1" || exit 2; fi
          printf "%s\\n" "${hits[@]}"
        } | awk \'!seen[$0]++ && kept++ < 400\'
      elif (( ${#hits[@]} )); then printf "%s\\n" "${hits[@]}"; fi | ' + service.describe,
    // Include the exact name even if it comes after 5,000 other prefixes.
    folder: service.lookup + 'IFS= read -r folder && IFS= read -r name && cd -P -- "$folder" 2>/dev/null && exec 3<&0 || exit
      {
        if [[ $name != . && $name != .. && -e $name ]]; then printf "%s\\n" "$name"; fi
        { find . -mindepth 1 -maxdepth 1 ! -name "*\n*" -printf "%P\\n" 2>/dev/null || [[ $? == 141 ]]; } | matches -m 5000 -f /dev/fd/3
      } | ' + service.describe,
    // A path a line.
    paths: service.describe,
    address: service.describe
  })
  // A missing path makes find exit 1. Keep the others.
  readonly property string revision: "%D:%i:%C@"
  readonly property string describe: 'tr "\\n" "\\0" | { find -L -files0-from - -maxdepth 0 ! -type l -printf "%T@\\t%s\\t%y\\t'
    + service.revision + '\\t%p\\n" 2>/dev/null || [[ $? == 1 ]]; }'

  // The file may have been replaced while its action panel was open.
  // Check again just before giving the path to gio.
  Script { id: trasher }
  function trash(file, done) {
    if (trasher.running) throw new Error("Still moving the last one to the Trash")
    trasher.queue({ input: file.path + "\n" + file.revision + "\n", script: '
      IFS= read -r path && IFS= read -r expected || exit 1
      current=$(printf "%s\\0" "$path" | find -L -files0-from - -maxdepth 0 -printf "' + service.revision + '" 2>/dev/null) || exit 42
      [[ -n $current && $current == "$expected" ]] || exit 42
      exec gio trash -- "$path"', done: (_, code) => done(code === 0, code === 42) })
  }

  // ------------------------------------------------------------- previews

  property int previews: 0
  property bool mayHavePicture: false
  Script { id: previewer }

  // Serialize cleanup with rendering, including a rapid close and reopen.
  readonly property string clearPictures: 'rm -f -- "$1"/preview-*.png'
  function clearPreview() {
    if (!service.mayHavePicture) return
    previewer.cancel()
    service.mayHavePicture = false
    previewer.queue({ script: service.clearPictures, parameters: [service.directory] })
  }

  // done({image, text, notice}), unless another preview is asked for first.
  function preview(path, done) {
    // One deadline covers detection, listing and rendering. Cancelling
    // the timeout also stops the renderer when the selection moves.
    previewer.cancel()
    service.mayHavePicture = true
    previewer.queue({ timeout: 5, script: service.previewScript,
      parameters: [service.directory, String(++service.previews), service.hidden ? "-A" : ""],
      input: path + "\n", done: (output, code) => {
        if (code) {
          service.clearPreview()
          done({ notice: service.expired(code) ? "Preview timed out" : "Preview unavailable" })
          return
        }
        const [type, picture, ...lines] = output.split("\n")
        const more = type === "inode/directory" && !!lines[Files.PREVIEW_ITEMS]
        const text = (more ? lines.slice(0, Files.PREVIEW_ITEMS) : lines).join("\n")
        service.mayHavePicture = !!picture
        if (picture || Files.isPicture(type)) done({ image: picture || path })
        else if (text) done({ text: text, more: more })
        else done({ notice: type === "inode/directory" ? "No visible items" : type === "inode/x-empty" ? "Empty file" : "Preview unavailable" })
    } })
  }

  // The type, the picture made of it if any, then text.
  readonly property string previewScript: service.clearPictures + '
      umask 077; IFS= read -r path; out=$1/preview-$2
      if [[ -d $path ]]; then
        cd -P -- "$path" 2>/dev/null || exit 1
        printf "inode/directory\\n\\n"
        ls -q --group-directories-first ${3:+"$3"} 2>/dev/null | head -n ' + (Files.PREVIEW_ITEMS + 1) + '
        case ${PIPESTATUS[0]} in 0|141) exit 0;; *) exit 1;; esac
      fi
      [[ -f $path ]] && exec <"$path" || exit 1
      type=$(file -Lb --mime-type /dev/stdin) || exit 1
      picture=
      case $type in
        video/*) ffmpegthumbnailer -s 640 -i /dev/stdin -o "$out.png" ;;
        application/pdf) pdftoppm -png -singlefile -scale-to 900 /dev/stdin "$out" ;;
      esac &>/dev/null || exit 1
      if [[ -e $out.png ]]; then [[ -s $out.png ]] || exit 1; picture=$out.png; fi
      printf "%s\\n%s\\n" "$type" "$picture"
      case $type in
        text/*|*/json|*+json|*/xml|*+xml|*/javascript|*/x-shellscript|*/toml|*/yaml|*/x-yaml|*/x-ndjson|*/sql) head -c ' + Files.PREVIEW_BYTES + ' ;;
      esac 2>/dev/null'
}
