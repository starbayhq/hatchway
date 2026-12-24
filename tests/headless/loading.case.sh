#!/bin/bash
# Loading the plugin while Qt collects garbage. See Launcher.qml.
# LOADING_ROUNDS=100 is enough to notice: without what Launcher.qml does, about
# one load in 25 is broken.
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
# It ends with the launcher open or half gone, which Qt has something to say about.
HEADLESS_EXPECT='exception occurred during delayed'

before_launch() {
  cp -- "$headless_here/loading.qml" "$HEADLESS_DIR/omarchy/shell/shell.qml"
  sed -i "1i export LOADING_ROUNDS=${LOADING_ROUNDS:-100}" "$HEADLESS_DIR/session.sh"
}
# This shell answers no requests; it logs.
wait_ready() {
  local deadline=$((SECONDS + 90))
  until grep -q 'LOADING done' "$HEADLESS_DIR/logs/shell.log" 2>/dev/null; do
    kill -0 "$headless_sandbox" 2>/dev/null && ((SECONDS < deadline)) || { tail -n 25 "$HEADLESS_DIR"/logs/*.log >&2; die "the loads did not finish"; }
    sleep 0.1
  done
}
start_session 1280x800 1

echo "loading while Qt collects garbage"
result=$(grep -oE 'LOADING .*' "$HEADLESS_DIR/logs/shell.log")
if [[ $result == "LOADING done: 0 broken" ]]; then pass "every load works"
else printf '  FAIL  every load works\n%s\n' "$result"; headless_fail=1; fi

exit $headless_fail
