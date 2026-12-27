# Comparing the launchers

Run `tests/performance.sh` on an idle Omarchy machine with the [headless test tools](../AGENTS.md#commands).
It prints one JSON record per launcher. Record the Omarchy and Quickshell versions alongside the results.
Keep them the same when comparing revisions. Repeat the run to check how much the measurements vary.

Hatchway and Omarchy’s installed menu each run in a fresh headless sway session with a simulated Hyprland monitor.
Both get the same 225 synthetic apps and the installed menu with fixed answers to its shell conditions.
Each keeps its own search, presentation and result limits.

- **Opening** starts at the plugin’s `open` call and ends when the window has the keyboard and reveals its content.
  The shell has already loaded the plugin. The first opening is separate from the next 20.
- **Typing** times synchronous query and row updates for each prefix of `firefox`, `network` and `shutdown`.
  It excludes input delivery, field clearing, deferred painting and the warm-up round. The test checks that
  both launchers find the Firefox app and the Shutdown command.
- **Idle CPU** counts the private shell process’s CPU time during five seconds hidden, starting one second
  after the last close. A zero means no observed CPU ticks. The record includes the tick duration.
- **Memory** is that process’s proportional share of resident memory (`pssKiB`) after the idle interval.
  This includes Qt, Quickshell, the renderer and the test harness. The anonymous part (`anonKiB`) includes
  heap allocations and excludes shared library files.

The timings describe the sandbox with software rendering. They exclude the desktop shortcut, display scanout
and the rest of a running desktop shell.

## Sustained use

Run `tests/performance.sh --stress` to repeat the same workload in one Hatchway process.
After warm-up it checks 120 openings and 3,000 edits, including 360 clears. For each prefix and clear,
the selected item and ordered row IDs must match the first measured round. A mismatch fails the run.

Run `tests/performance.sh --stress-apps` for the same number of openings and edits through the Applications
shortcut. It uses `terminal` in place of `shutdown` and checks that every result is an app.

The stress run waits one second for the hidden window to finish drawing before measuring memory in `beforeOpen`.
The `samples` array reports timing distributions and both memory counters every 20 rounds. Look for sustained growth or a
slowdown across several samples and repeat the run before drawing conclusions. Garbage collection and
memory shared with other processes can move a single sample in either direction.

For a compact view of the Applications run, show the change in anonymous memory since the first hidden draw
alongside the 95th percentile opening and query times. Each row covers 20 openings.

```sh
tests/performance.sh --stress-apps | jq -c '
  .beforeOpen.anonKiB as $start | .samples[] |
  {round, changeMiB: ((.anonKiB - $start) / 1024), openP95ms: .openMs.p95, queryP95ms: .queryMs.p95}'
```

To compare checkouts, run the same benchmark twice, setting `HEADLESS_SOURCE` to each checkout in turn.
Keep the benchmark and the installed menu fixed.
