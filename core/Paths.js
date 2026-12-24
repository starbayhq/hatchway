
var APP = "hatchway"

function xdg(env, name, homeFallback) {
  var value = String(env(name) || "")
  if (value.charAt(0) === "/") return value.replace(/\/+$/, "")
  return homeFallback
}

function resolve(env) {
  var home = String(env("HOME") || "").replace(/\/+$/, "")
  if (!home) throw new Error("HOME is not set")
  var uid = String(env("UID") || "")
  var config = xdg(env, "XDG_CONFIG_HOME", home + "/.config") + "/" + APP
  var data = xdg(env, "XDG_DATA_HOME", home + "/.local/share") + "/" + APP

  return {
    home: home,
    config: config,
    configFile: config + "/config.json",
    scriptCommands: config + "/script-commands",
    data: data,
    db: data + "/db",
    clipboard: data + "/clipboard",
    cache: xdg(env, "XDG_CACHE_HOME", home + "/.cache") + "/" + APP,
    runtime: xdg(env, "XDG_RUNTIME_DIR", uid ? "/run/user/" + uid : "/tmp") + "/" + APP
  }
}

// Histories and settings are private: other local users must not read them, not
// even what an older build left readable. Stores are created before the first
// write, because an atomic save keeps the mode of the file it replaces.
var SETUP_SCRIPT = [
  'umask 077',
  'dirs=(); while [[ $1 != -- ]]; do dirs+=("$1"); shift; done; shift',
  'mkdir -p -- "${dirs[@]}"; status=$?',
  'find "${dirs[@]}" -xdev ! -type l -perm /077 -exec chmod go-rwx -- {} + || status=1',
  'for file; do [[ -e $file || -L $file ]] || : >"$file" || status=1; done',
  'exit $status'
].join("\n")

function setupArgv(paths, stores) {
  return ["bash", "-c", SETUP_SCRIPT, "hatchway-setup",
    paths.config, paths.data, paths.cache, paths.runtime, paths.scriptCommands, paths.db, paths.clipboard, "--"]
    .concat(stores.map(function(file) { return paths.db + "/" + file }))
}

if (typeof module !== "undefined") module.exports = { resolve: resolve, setupArgv: setupArgv }
