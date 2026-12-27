# Reuse one shell across searches, file scans, script runs and clipboard updates.
# Sourced by tests/performance.sh, with the regular headless harness.
mixed() (
  local rounds=${1:-20} i turn pid proc initial idle deadline characters=0
  before_launch() {
    if ((rounds > 20)); then prepare_catalog; fi
    local scripts=$HEADLESS_DIR/home/.config/hatchway/script-commands db=$HEADLESS_DIR/home/.local/share/hatchway/db
    mkdir -p "$scripts" "$db"
    echo '{"snippets":[{"id":"note","title":"Note","text":"meeting agenda"}]}' >"$db/snippets.json"
    cat >"$scripts/report.sh" <<'SCRIPT'
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Mixed Report
# @raycast.mode fullOutput
cat "$HEADLESS_DIR"/home/round*.txt
SCRIPT
    chmod +x "$scripts/report.sh"
  }

  search() {
    type_text "$2" || die "could not type in $1"
    wait_for '[.view,.query,.selected.title,.searchPending] | join("|")' "$1|$2|$3|false" ||
      die "$turn: expected $3 in $1, got $got"
    ((characters += ${#2}))
  }

  start_session
  pid=$(session_shell_pid) || die "could not find the private shell"
  proc=/proc/$pid
  sleep 1
  initial=$(memory "$proc") || die "missing memory counters"
  for ((i = 1; i <= rounds; i++)); do
    # A different file each round exposes stale results at every handoff.
    printf -v turn 'round%02d' "$i"
    printf %s "$turn" >"$HEADLESS_DIR/home/$turn.txt" || die "$turn: could not create fixture"
    open_launcher
    search root firefox Firefox
    open_view builtin:emoji-picker
    search emoji avocado Avocado
    open_view builtin:search-snippets
    search snippets agenda Note
    open_view builtin:search-files
    search files "$turn" "$turn.txt"
    key shift+Escape
    search root "mixed report" "Mixed Report"
    key Return
    wait_for .view script-output || die "$turn: no script output view"
    deadline=$((SECONDS + 5))
    until items queryInput placeholder | jq -e '.[0].placeholder | startswith("Finished in ")' >/dev/null; do
      ((SECONDS < deadline)) || die "$turn: script did not finish successfully"
      sleep 0.02
    done
    key Return
    open_view builtin:clipboard-history
    search clipboard "$turn" "$turn"
    key shift+Escape
    wait_for .view root || die "$turn: could not return to root"
    close_launcher
    rm -- "$HEADLESS_DIR/home/$turn.txt" || die "$turn: could not remove fixture"
    if ((i % 4 == 0)); then
      memory "$proc" | jq -ce --argjson round "$i" '. + {round:$round}' >>"$HEADLESS_DIR/memory" || die "missing memory counters"
    fi
  done
  sleep 1
  [[ $(session_shell_pid) == "$pid" ]] || die "shell restarted during mixed use"
  idle=$(memory "$proc") || die "missing memory counters"
  jq -sce --argjson rounds "$rounds" --argjson characters "$characters" --argjson initial "$initial" --argjson idle "$idle" '
    if length != $rounds / 4 then error("missing samples") else
      {menu:"Hatchway Mixed", rounds:$rounds, characters:$characters, beforeOpen:$initial, samples:.} + $idle end' "$HEADLESS_DIR/memory" ||
    die "incomplete mixed workload"
)
