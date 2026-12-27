#!/bin/bash
# Compare both keep-loaded menus in separate copies of the headless shell.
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
  fi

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
  local -a prefixes=()
  start_session
  if [[ $menu == "Hatchway Applications" ]]; then
    request '{"op":"applicationsOnly"}' | jq -e '. == true' >/dev/null || die "could not select Applications"
    last=terminal
  fi
  items=$(jq '(.items // .) | length' "$HEADLESS_DIR/omarchy/default/omarchy/omarchy-menu.jsonc") || die "missing menu"
  pid=$(session_shell_pid) || die "could not find the private shell"
  proc=/proc/$pid
  if ((rounds > 20)); then
    # Let the hidden window finish its first draw before sampling.
    sleep 1
    initial=$(memory "$proc") || die "missing memory counters"
  fi

  # Each request gives Qt a turn to process the previous edit. The probe
  # records only the work in the shell, excluding the socket round trip.
  for word in firefox network "$last"; do
    for ((i = 1; i <= ${#word}; i++)); do prefixes+=("${word:0:i}"); done
    prefixes+=("") # clear the field between words
  done
  for ((i = 0; i <= rounds; i++)); do
    open_launcher
    state -ce 'select(.openMs > 0 and .rows > 0 and .scaleReady) | {openMs, apps}' >>"$HEADLESS_DIR/times" ||
      die "$menu did not open on the configured output"
    if ((rounds > 20 && i > 0)); then check=true; fi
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
  jq -sce --arg menu "$menu" --argjson items "$items" --argjson batch "$((1 + ${#prefixes[@]}))" \
    --argjson rounds "$rounds" --slurpfile memory "$HEADLESS_DIR/memory" \
    --argjson ticks "$((end - start))" --argjson hz "$tick" --argjson idle "$idle" --argjson initial "$initial" '
    def stats: sort | {n:length, median:((.[(length-1)/2|floor] + .[length/2|floor])/2), p95:.[(length*0.95|ceil)-1]}
      | with_entries(.value |= (. * 1000 | round) / 1000);
    def times: {openMs:(map(.openMs // empty) | stats), queryMs:(map(.queryMs // empty) | stats)};
    if any(.[]; .error) then error(map(.error // empty) | unique | join(", "))
    elif length != ($rounds + 1) * $batch or ($memory | length) != $rounds / 20 then error("missing samples") else . end |
    {menu:$menu, apps:.[0].apps, menuItems:$items, firstOpenMs:.[0].openMs,
     idleSeconds:5, cpuMs:($ticks*1000/$hz), tickMs:(1000/$hz)} + $idle +
    (.[$batch:] | times) +
    (if $rounds > 20 then {beforeOpen:$initial, samples:[range(0; $memory | length) as $i |
      {round:(($i+1)*20)} + $memory[$i] + (.[$batch*(1+$i*20):$batch*(21+$i*20)] | times)]}
     else {} end)' "$HEADLESS_DIR/times" || die "incomplete or incorrect results"
)

case "${1:-}" in
  "") measure Hatchway 20 && measure Omarchy 20 ;;
  --stress) measure Hatchway 120 ;;
  --stress-apps) measure "Hatchway Applications" 120 ;;
  *) echo "usage: tests/performance.sh [--stress|--stress-apps]" >&2; exit 2 ;;
esac
