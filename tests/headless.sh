#!/bin/bash
# End-to-end tests: the real launcher in a private headless sway session, with
# real keys, pointer events and screenshots. Never touches your desktop.
#   tests/headless.sh             every tests/headless/*.case.sh
#   tests/headless.sh basics …    only the named cases
# Several run at once, each in a session of its own; HEADLESS_JOBS sets how many.
# tests/headless/lib.sh lists the helpers and settings.
set -uo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/headless" && pwd -P)
. "$here/lib.sh"
if why=$(headless_missing); then echo "skipping the headless tests: $why"; exit 0; fi

cases=()
if (($#)); then
  for name; do
    [[ -f $here/$name.case.sh ]] || { echo "no such case: $name" >&2; exit 2; }
    cases+=("$here/$name.case.sh")
  done
else
  cases=("$here"/*.case.sh)
fi

# A quarter of the cores leaves the timing in the cases alone.
jobs=${HEADLESS_JOBS:-$(($(nproc) / 4))}
((jobs > 0)) || jobs=1
output=$(mktemp -d) || exit 1
trap 'rm -rf -- "$output"' EXIT
trap 'trap - INT TERM; kill $(jobs -p) 2>/dev/null; wait; exit 130' INT TERM

pids=()
for i in "${!cases[@]}"; do
  while (($(jobs -rp | wc -l) >= jobs)); do wait -n; done
  bash "${cases[i]}" &>"$output/$i" &
  pids[i]=$!
done
failed=()
for i in "${!cases[@]}"; do
  wait "${pids[i]}"
  status=$?
  name=$(basename -- "${cases[i]}" .case.sh)
  echo "$name"
  cat -- "$output/$i"
  ((status == 0)) || failed+=("$name")
done
((${#failed[@]} == 0)) && { echo "all ${#cases[@]} cases passed"; exit 0; }
echo "failed: ${failed[*]}"
exit 1
