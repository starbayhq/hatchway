#!/bin/bash
# Compare keep-loaded menus in separate copies of the headless shell.
# See docs/performance.md for the measurement boundaries.
. "$(dirname -- "$0")/headless/lib.sh"
HEADLESS_HYPRLAND=1

before_launch() {
  local shell=$HEADLESS_DIR/omarchy/shell
  cp -- "$headless_here/../performance/Probe.qml" "$shell/" || die "missing probe"
  sed -i '/^  id: harness$/a\  Probe { id: probe; host: harness; loader: pluginLoader }
    /^  function answer(request) {/,/^  }/c\  function answer(request) { return probe.answer(request) }' "$shell/shell.qml" || die "cannot attach probe"
  if [[ $menu == Omarchy ]]; then
    cp -L -- "$headless_omarchy"/shell/plugins/menu/{Menu.qml,MenuModel.js,manifest.json} "$HEADLESS_DIR/plugin/" || die "missing Omarchy menu"
    sed -i 's/starbay\.hatchway/omarchy.menu/g; s/Launcher\.qml/Menu.qml/g' "$shell/shell.qml" || die "cannot select menu"
  elif [[ $profile ]]; then
    cp -L -- "$headless_omarchy/shell/plugins/menu/Menu.qml" "$shell/plugins/menu/" || die "missing Omarchy menu"
    sed -i '/^    id: pluginLoader$/a\    active: false
      /Probe { id: probe/s/loader: pluginLoader/loader: pluginLoader; resident: stockLoader/
      /^  id: harness$/a\  Loader { id: stockLoader; source: "plugins/menu/Menu.qml"; onLoaded: item.shell = shellApi }' \
      "$shell/shell.qml" || die "cannot prepare resident menu"
  fi
  if [[ $menu == OmaCast ]]; then
    # Copy only the plugin, leaving out Rust build products and the optional search helper.
    mv -- "$HEADLESS_DIR/plugin" "$HEADLESS_DIR/hatchway" && mkdir "$HEADLESS_DIR/plugin" &&
      cp -r -- "$omacast"/{manifest.json,Launcher.qml,Backend.qml,core,data,services,ui} "$HEADLESS_DIR/plugin/" ||
      die "cannot copy OmaCast"
    mv -- "$HEADLESS_DIR/home/.config/"{hatchway,omacast} || die "cannot prepare OmaCast config"
    sed -i 's/starbay\.hatchway/typecraft.omacast/g; s/pluginLoader\.item\.launcher/pluginLoader.item/' "$shell/shell.qml" ||
      die "cannot select OmaCast"
  fi
  prepare_catalog
}

prepare_catalog() {
  # Keep the installed menu's labels, hierarchy and guards. Give every
  # condition a fixed answer so neither menu probes this computer.
  node - "$HEADLESS_DIR" "$headless_omarchy" <<'JS' || die "cannot prepare menu and applications"
const fs = require("node:fs")
const [dir, omarchy] = process.argv.slice(2)
const { stripJsonc } = require(dir + "/omarchy/shell/plugins/menu/MenuModel.js")
const path = "/default/omarchy/omarchy-menu.jsonc"
const menu = JSON.parse(stripJsonc(fs.readFileSync(omarchy + path, "utf8")))
for (const item of Object.values(menu.items || menu)) {
  if (item.when) item.when = "true"
  if (item.checked) item.checked = "true"
  if (item.disabled) item.disabled = "false"
}
fs.writeFileSync(dir + "/omarchy" + path, JSON.stringify(menu))
const apps = JSON.parse(fs.readFileSync(dir + "/apps.json", "utf8"))
for (const subject of "Network Audio Video PDF Mouse System Desktop Graphics Photo Document Backup Archive Software Screen Font Disk Task Cloud Music Project Work".split(" "))
  for (const tool of "Manager Editor Viewer Monitor Studio Client Browser Tools Setup Assistant".split(" "))
    apps.push({ id: "org.example." + subject + tool, name: subject + " " + tool, genericName: tool, keywords: [subject, tool], icon: "files" })
fs.writeFileSync(dir + "/apps.json", JSON.stringify(apps))
JS
}

memory() {
  awk '/^Pss:/ { total = $2 } /^Pss_Anon:/ { anon = $2 }
       END { if (!total || !anon) exit 1; printf "{\"pssKiB\":%d,\"anonKiB\":%d}\n", total, anon }' "$1/smaps_rollup"
}

measure() (
  local menu=$1 rounds=$2 pid proc start end tick idle initial=null i word prefix items check=false last=shutdown
  local profile=${3:-} resident=null order_file=${4:-}
  local -a prefixes=()
  if [[ $profile == 4k ]]; then start_session 3840x2160 1.6; else start_session; fi
  if [[ $menu == "Hatchway Applications" ]]; then
    request '{"op":"applicationsOnly"}' | jq -e '. == true' >/dev/null || die "could not select Applications"
    last=terminal
  fi
  items=$(jq '(.items // .) | length' "$HEADLESS_DIR/omarchy/default/omarchy/omarchy-menu.jsonc") || die "missing menu"
  pid=$(session_shell_pid) || die "could not find the private shell"
  proc=/proc/$pid
  if [[ $profile ]]; then
    # Warm Qt, the renderer, the menu and the shared app library first.
    open_launcher
    request '{"op":"query","text":"firefox"}' | jq -e '.queryMs >= 0' >/dev/null || die "resident menu failed"
    close_launcher
    sleep 1
    resident=$(memory "$proc") || die "missing resident memory counters"
    [[ $(request '{"op":"load"}') == true ]] || die "could not start $menu beside Omarchy"
    wait_ready || die "$menu did not settle"
    [[ $(session_shell_pid) == "$pid" ]] || die "shell restarted during profiling"
  fi
  if ((rounds > 20)) || [[ $profile ]]; then
    # Let the hidden window finish its first draw before sampling.
    sleep 1
    state -e --arg menu "$menu" '.ready and ($menu == "OmaCast" or .rows > 0) and (.opened or .hasKeyboard or .contentRevealed | not)' >/dev/null ||
      die "$menu did not settle while hidden"
    initial=$(memory "$proc") || die "missing memory counters"
  fi
  if [[ $profile == emoji ]]; then
    request '{"op":"emoji"}' | jq -e '.ok' >/dev/null || die "could not start the picker"
    wait_for '.opened and .hasKeyboard and .contentRevealed' true || die "picker did not open"
    state -ce 'select(.openMs > 0 and .scaleReady and .emojiSelected and .rows > 0) |
      {menu:"Hatchway Emoji", firstOpenMs:.openMs, rows}' || die "missing emoji selection"
    close_launcher
    exit 0
  fi

  # Each request gives Qt a turn to process the previous edit. The probe
  # records only the work in the shell, excluding the socket round trip.
  for word in firefox network "$last"; do
    for ((i = 1; i <= ${#word}; i++)); do prefixes+=("${word:0:i}"); done
    prefixes+=("") # clear the field between words
  done
  # Include the cold search so building the index can't change the answer.
  if ((rounds > 20)); then check=true; fi
  for ((i = 0; i <= rounds; i++)); do
    open_launcher
    state -ce 'select(.openMs > 0 and .rows > 0 and .scaleReady) | {openMs, apps}' >>"$HEADLESS_DIR/times" ||
      die "$menu did not open on the configured output"
    if [[ $profile == paired && $i == 0 ]]; then
      # OmaCast first tries its optional helper asynchronously. Prime both matchers equally.
      [[ $(request '{"op":"prime"}') == true ]] && wait_for '.searchPending' false || die "$menu did not finish searching"
      request '{"op":"query","text":""}' | jq -e '. == {}' >/dev/null || die "$menu did not clear"
    fi
    for prefix in "${prefixes[@]}"; do
      request '{"op":"query","text":"'"$prefix"'","checkOrder":'"$check"'}' >>"$HEADLESS_DIR/times" || die "query failed"
    done
    close_launcher
    if ((i > 0 && i % 20 == 0)); then
      memory "$proc" >>"$HEADLESS_DIR/memory" || die "missing memory counters"
    fi
  done

  # Leave time for the last close and any provider processes to finish.
  sleep 1
  tick=$(getconf CLK_TCK)
  start=$(awk '{print $14 + $15}' "$proc/stat") || die "missing CPU counter"
  sleep 5
  end=$(awk '{print $14 + $15}' "$proc/stat") || die "missing CPU counter"
  idle=$(memory "$proc") || die "missing memory counters"
  if [[ $order_file ]]; then
    request '{"op":"orders"}' | jq -ce 'select(length == 23)' >"$order_file" || die "missing result order"
  fi
  jq -sce --arg menu "$menu" --argjson items "$items" --argjson batch "$((1 + ${#prefixes[@]}))" \
    --argjson resident "$resident" \
    --argjson rounds "$rounds" --slurpfile memory "$HEADLESS_DIR/memory" \
    --argjson ticks "$((end - start))" --argjson hz "$tick" --argjson idle "$idle" --argjson initial "$initial" '
    def stats: sort | {n:length, median:((.[(length-1)/2|floor] + .[length/2|floor])/2), p95:.[(length*0.95|ceil)-1]}
      | with_entries(.value |= (. * 1000 | round) / 1000);
    def times: {openMs:(map(.openMs // empty) | stats), queryMs:(map(.queryMs // empty) | stats)};
    if any(.[]; .error) then error(map(.error // empty) | unique | join(", "))
    elif (.[1].queryMs // 0) <= 0 then error("missing first edit")
    elif length != ($rounds + 1) * $batch or ($memory | length) != $rounds / 20 then error("missing samples") else . end |
    {menu:$menu, apps:.[0].apps, menuItems:$items, firstOpenMs:.[0].openMs, firstQueryMs:.[1].queryMs,
     idleSeconds:5, cpuMs:($ticks*1000/$hz), tickMs:(1000/$hz)} + $idle +
    (.[$batch:] | times) +
    (if $resident then
       def added: {pssKiB:(.pssKiB - $resident.pssKiB), anonKiB:(.anonKiB - $resident.anonKiB)};
       {resident:$resident, beforeOpen:$initial, addedBeforeOpen:($initial|added), addedAfterUse:($idle|added)}
     elif $rounds > 20 then {beforeOpen:$initial, samples:[range(0; $memory | length) as $i |
      {round:(($i+1)*20)} + $memory[$i] + (.[$batch*(1+$i*20):$batch*(21+$i*20)] | times)]}
     else {} end)' "$HEADLESS_DIR/times" || die "incomplete or incorrect results"
)

. "$headless_here/../performance/mixed.sh"

# Replay both revisions with the same harness, applications and installed
# menu. No checkout switches or live shell changes, even in a linked plugin.
compare_release() (
  local revision=fe51254a8577a56318ad13a1f44375c60b284e36  # 0.1.10
  local dir menu side trial source=${HEADLESS_SOURCE:-$headless_repo}
  local -a pair
  umask 077
  dir=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/hatchway-compare.XXXXXXXX") || die "cannot create private cache"
  trap 'rm -rf -- "$dir"' EXIT
  mkdir "$dir/release" || die "cannot prepare comparison"
  GIT_NO_LAZY_FETCH=1 git -C "$headless_repo" archive "$revision" | tar -C "$dir/release" -xf - ||
    die "the 0.1.10 commit is required locally for --check"
  for menu in "Hatchway Memory" Hatchway "Hatchway Applications" "Hatchway Mixed"; do
    for trial in 1 2 3; do
      pair=(baseline current)
      if ((trial == 2)); then pair=(current baseline); fi
      for side in "${pair[@]}"; do
        if [[ $side == baseline ]]; then HEADLESS_SOURCE=$dir/release; else HEADLESS_SOURCE=$source; fi
        echo "$menu ($side, trial $trial)" >&2
        if [[ $menu == "Hatchway Memory" ]]; then
          measure "$menu" 20 profile >"$dir/$side" || die "memory profile failed"
        elif [[ $menu == "Hatchway Mixed" ]]; then
          mixed >"$dir/$side" || die "mixed workload failed"
        else
          measure "$menu" 120 "" "$dir/$side.orders" >"$dir/$side" || die "stress run failed"
        fi
      done
      node "$headless_here/../performance/check.js" "$dir/baseline" "$dir/current" "$trial" && break
      [[ $? == 2 ]] || exit 1
    done
  done
)

if [[ ${1:-} == --check ]] && why=$(headless_missing); then die "$why"; fi
case "${1:-}" in
  "") measure Hatchway 20 && measure Omarchy 20 ;;
  --stress) measure Hatchway 120 ;;
  --stress-apps) measure "Hatchway Applications" 120 ;;
  --memory) measure Hatchway 20 profile ;;
  --omacast)
    omacast=${2:-}
    [[ $# == 2 && -f $omacast/manifest.json ]] && jq -e '.id == "typecraft.omacast"' "$omacast/manifest.json" >/dev/null ||
      die "pass a local OmaCast checkout to --omacast"
    if why=$(headless_missing); then die "$why"; fi
    { measure Hatchway 20 paired && measure OmaCast 20 paired; } | jq -c 'del(.firstQueryMs)' ;;
  --memory-4k) measure "Hatchway Memory 4K" 20 4k ;;
  --emoji) measure Hatchway 0 emoji ;;
  --mixed) mixed ;;
  --sustained) mixed 80 ;;
  --check) compare_release ;;
  *) echo "usage: tests/performance.sh [--stress|--stress-apps|--memory|--memory-4k|--omacast DIR|--emoji|--mixed|--sustained|--check]" >&2; exit 2 ;;
esac
