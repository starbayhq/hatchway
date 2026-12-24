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

  property bool listed: false
  property bool available: true
  signal listChanged()

  // ------------------------------------------------------------ the list

  // One that is running may have missed what came in since, so another follows.
  property bool again: false
  function refresh() {
    service.again = lister.running
    lister.running = true
  }

  Process {
    id: lister
    // Paths inside the home folder are listed relative to it, so that its own
    // name matches nothing. The five levels closest to the folders to search come
    // first: a search only gets to the first 400 READMEs.
    command: ["bash", "-c", 'umask 077; list=$1; shift; cd ~ || exit
      command -v fd >/dev/null || exit 3
      for part in --max-depth=5 --min-depth=6; do nice fd --color never --type f --type d --type l $part "$@" 2>/dev/null; done | sed "s|^\\./||; s|/$||" >"$list.new"
      mv -f -- "$list.new" "$list"', "hatchway-files", service.directory + "/files.list"]
      // A name with a line break would be two paths in the list.
      .concat(service.hidden ? ["--hidden"] : [], ["*\n*"].concat(service.ignored).map((pattern) => "--exclude=" + pattern), ["."],
        service.scopes.map((folder) => Files.shortPath(folder, service.home).replace(/\/+$/, "").replace(/^~(?=\/|$)/, ".") || "/"))
    onExited: function(exitCode) {
      if (service.again) { service.refresh(); return }
      service.available = exitCode !== 3
      service.listed = true
      service.listChanged()
    }
  }

  // ------------------------------------------------------------ searching

  // done([file…]) (Files.parse), unless it is cancelled or another one comes.
  // `folder`: what the paths are in.
  function find(kind, input, folder, done) {
    // listChanged() asks again: a new file may be the better answer.
    if (kind === "search" && lister.running) return
    finder.queue({ script: service.scripts[kind], parameters: [service.directory + "/files.list"], input: input, done: (text) => done(Files.parse(text, folder)) })
  }
  function cancel() { finder.cancel() }
  Script { id: finder }

  readonly property var scripts: ({
    // A pattern for the last word in the name, then every word on its own line. The
    // better matches come first: every word in the name, the first at its start;
    // every word in the name; or the others in its folders, like "proj readme". A
    // file is there twice when one of the folders to search is inside another.
    search: 'cd ~ && IFS= read -r last && exec 3<&0 || exit
      rg --no-config -i -f <(printf "%s\\n" "$last") "$1" | awk \'
        NR == FNR { words[++n] = $0; next }
        {
          path = name = tolower($0); sub(/.*\\//, "", name); outside = 0
          for (i = 1; i <= n; i++) { if (!index(path, words[i])) next; if (!index(name, words[i])) outside = 1 }
          if (seen[$0]++) next
          rank = outside ? 2 : index(name, words[1]) != 1
          if (count[rank]++ < 400) found[rank] = found[rank] $0 "\\n"
          if (count[0] == 400) exit
        }
        END { printf "%s%s%s", found[0], found[1], found[2] }\' /dev/fd/3 - | head -n 400 | ' + service.describe,
    // A folder.
    folder: 'IFS= read -r folder && cd -P -- "$folder" && find -L . -mindepth 1 -maxdepth 1 ! -name "*\n*" -printf "%T@\\t%s\\t%y\\t%P\\n" 2>/dev/null | head -n 5000',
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
