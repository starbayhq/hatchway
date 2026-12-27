#!/bin/bash
# Local preflight for a checkout with Omarchy installed. No live desktop
# checks, Git writes, network fetches or publication.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
umask 077
unset HEADLESS_SOURCE HEADLESS_KEEP
export GIT_NO_LAZY_FETCH=1
export HATCHWAY_RELEASE_BASE=${HATCHWAY_RELEASE_BASE:-origin/main}
base=$(git rev-parse --verify --end-of-options "$HATCHWAY_RELEASE_BASE^{commit}")
git diff --check "$base" --
shopt -s globstar
for script in bin/hatchway tests/**/*.sh; do bash -n "$script"; done

private=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/hatchway-release.XXXXXXXX")
export TMPDIR=$private HEADLESS_SHOTS=$private/shots HEADLESS_JOBS=1
HATCHWAY_QML_RUNNER=$(command -v qs)
export HATCHWAY_QML_RUNNER
echo "Private release reports in $private"

check() {
  local name=$1 seconds=$2 log=$private/$1.log
  shift 2
  echo "Checking $name"
  if ! timeout -k 5s "$seconds" "$@" >"$log" 2>&1; then
    tail -20 "$log" >&2
    exit 1
  fi
}

check plugin 20 omarchy plugin validate .
check unit 90 node --test --test-reporter=tap --test-concurrency=1 tests/*.test.js
grep -qx '# skipped 0' "$private/unit.log" || { echo "Incomplete unit or QML coverage" >&2; exit 1; }
check headless 300 tests/headless.sh
if ! grep -Eq '^all [1-9][0-9]* cases passed$' "$private/headless.log" || grep -q '^  skip ' "$private/headless.log"; then
  echo "Incomplete headless coverage" >&2
  exit 1
fi
check performance 600 tests/performance.sh --check
# Keep the accepted profile separately, without measuring the same checkout twice.
jq -Rce 'fromjson? | select(.result == "pass" and .current.menu == "Hatchway Memory") |
  .current | select(.addedBeforeOpen.anonKiB and .addedAfterUse.anonKiB)' \
  "$private/performance.log" >"$private/memory.log"
echo "Release checks passed"
