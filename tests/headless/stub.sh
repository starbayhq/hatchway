#!/bin/bash
# Every command with an effect outside the session is a copy of this file, first
# in PATH. It logs {"command":…,"args":[…]} in calls.log and prints what
# stub_output set. Its own tools need their full path: spying on one by name
# would have the stub start itself without end.
name=${0##*/}
/usr/bin/jq -cn --arg command "$name" '{command: $command, args: $ARGS.positional}' --args -- "$@" >>"$HEADLESS_DIR/calls.log"
for reply in "$HEADLESS_DIR/stub-output/$name.${1:-}" "$HEADLESS_DIR/stub-output/$name"; do
  [[ -f $reply ]] && exec /usr/bin/cat -- "$reply"
done
exit 0
