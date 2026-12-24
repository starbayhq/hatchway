#!/bin/bash
# Every command with an effect outside the session is a copy of this file, first
# in PATH. It logs {"command":…,"args":[…]} in calls.log and prints what
# stub_output set.
name=${0##*/}
jq -cn --arg command "$name" '{command: $command, args: $ARGS.positional}' --args -- "$@" >>"$HEADLESS_DIR/calls.log"
for reply in "$HEADLESS_DIR/stub-output/$name.${1:-}" "$HEADLESS_DIR/stub-output/$name"; do
  [[ -f $reply ]] && exec cat -- "$reply"
done
exit 0
