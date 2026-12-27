# Performance and release checks

## Before a release

Run `tests/release.sh` from the development checkout on an idle Omarchy machine. It checks the changes since
the local `origin/main`, validates the plugin, runs the unit, offscreen QML and headless suites, profiles memory
and compares performance with 0.1.10. Set `HATCHWAY_RELEASE_BASE` to choose another local commit for the
version check. That setting leaves the performance baseline pinned. Both commits must be available locally.

The script prints the location of its private reports under the user cache. It runs the GUI tests one at
a time, limits each stage and fails on skipped tests. It never opens the desktop launcher or pushes changes.
On GitHub, CI runs the portable tests and checks shell syntax. A push to main or a pull request that changes
the plugin must raise the version in both `manifest.json` and `Backend.qml` relative to its base.

## Comparing the launchers

Run `tests/performance.sh` on an idle Omarchy machine with the [headless test tools](../AGENTS.md#commands).
It prints one JSON record per launcher. Record the Omarchy and Quickshell versions alongside the results.
Keep them the same when comparing revisions. Repeat the run to check how much the measurements vary.

Hatchway and Omarchy’s installed menu each run in a fresh headless sway session with a simulated Hyprland monitor.
Both get the same 225 synthetic apps and the installed menu with fixed answers to its shell conditions.
Each keeps its own search, presentation and result limits.

- **Opening** starts at the plugin’s `open` call and ends when the window has the keyboard and reveals its content.
  The shell has already loaded the plugin. The first opening is separate from the next 20.
- **Typing** times synchronous query and row updates for each prefix of `firefox`, `network` and `shutdown`.
  `firstQueryMs` measures the first `f`, including any search index preparation. The `queryMs` distribution
  excludes the warm-up round. Both exclude input delivery, field clearing and deferred painting. The test
  checks that both launchers find the Firefox app and the Shutdown command.
- **Idle CPU** counts the private shell process’s CPU time during five seconds hidden, starting one second
  after the last close. A zero means no observed CPU ticks. The record includes the tick duration.
- **Memory** is that process’s proportional share of resident memory (`pssKiB`) after the idle interval.
  This includes Qt, Quickshell, the renderer and the test harness. The anonymous part (`anonKiB`) includes
  heap allocations and excludes shared library files.

The timings describe the sandbox with software rendering. They exclude the desktop shortcut, display scanout
and the rest of a running desktop shell.

## What Hatchway adds

`tests/performance.sh --memory` opens Omarchy’s menu, searches for Firefox and closes the menu to warm the
renderer and app library. With that menu still loaded, it measures the private shell (`resident`), loads
Hatchway into the same process and measures again after its hidden draw (`beforeOpen`). It checks that
the launcher prepared rows while staying hidden and leaving the keyboard free. It then runs the opening
and typing test and measures once more after the idle interval.

`addedBeforeOpen` and `addedAfterUse` subtract the resident reading from each of those two measurements.
These are estimates of the extra memory in this shell, including the launcher surface and Qt allocations.
They exclude helper processes. Shared pages and garbage collection can move the readings between runs.

Use `tests/performance.sh --memory-4k` for the same test at 3840×2160 and 1.6× scaling. The hidden layer
needs space for the card, while the open layer covers the output. The software renderer charges buffers
to the shell differently from a desktop GPU.

`tests/performance.sh --emoji` starts with the same resident menu at 1280×800. It opens Hatchway directly
on the emoji picker, timing the first catalog load through to the keyboard and content becoming ready.
It checks that the grid has a selection with a title.

## Comparing with OmaCast

Run `tests/performance.sh --omacast /path/to/oma-cast` with a trusted local checkout (tested with
`2c388c71`). It downloads nothing. Record both revisions and repeat on an idle machine. Each launcher gets
its own resident menu profile with the same catalog, 20 reopens and 440 timed edits. OmaCast prepares its
list on the first opening, Hatchway while hidden. Compare both `addedBeforeOpen` and `addedAfterUse`.

This compares built-in matchers. The test leaves OmaCast’s optional Rust helper out of the sandbox copy
and primes both launchers with `f` and a clear so its asynchronous helper check finishes before timing
edits. The two JSON records omit `firstQueryMs`. The comparison is separate from the release checks.

## Sustained use

Run `tests/performance.sh --stress` to repeat the same workload in one Hatchway process.
After warm-up it checks 120 openings and 3,000 edits, including 360 clears. For each prefix and clear,
the selected item and ordered row IDs must match the initial round, including the first edit. A mismatch fails the run.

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

`tests/performance.sh --mixed` keeps one shell running for 20 rounds. In each round it finds Firefox, an emoji,
a snippet and a new file. A script reads the file, and the test copies its output and finds that round’s text
in Clipboard History. It samples memory every four rounds and again a second after the last close.

`tests/performance.sh --sustained` extends this to 80 rounds with the same 225 apps and installed menu
as the search tests. It types 3,680 characters across six features in one shell. Compare the 20 memory
samples and the final idle reading with the same run on the baseline. This longer workload is optional.

## Regression checks

`tests/performance.sh --check` runs the resident menu profile, All, Applications and the mixed workload
against the local Git archive of 0.1.10 (`fe51254`) and the checkout using the same test harness.
It prints one JSON record per paired trial.
The selected item and ordered row IDs must agree on every search prefix and clear. A wrong result, missing
sample or missed 100 ms limit fails the command immediately.

| Measurement | Budget |
| --- | --- |
| First opening and 95th percentile of reopens (20 in the profile, 120 in each search workload) | Each at most 100 ms |
| Median of six 20-opening batches’ 95th percentiles | Up to 17 ms above baseline, one frame at 60 Hz |
| First query in the resident menu profile, All and Applications | Increase of at most 50% or 2 ms, whichever is larger |
| Median and 95th percentile query time | Increase of at most 25% or 0.25 ms, whichever is larger |
| CPU during five seconds hidden | Up to two additional clock ticks |
| Anonymous memory added to the resident menu before the first opening and at rest after 20 rounds | Up to 16 MiB above baseline at each stage |
| Anonymous memory before opening, during use and after closing | Up to 16 MiB above baseline at each stage |

The resident menu profile checks the hidden list is ready, then compares `addedBeforeOpen` and
`addedAfterUse` from the same measurements as `--memory`. The release check saves the passing checkout
profile in `memory.log`. The mixed workload checks memory and results. The two search workloads also
check query timing and idle CPU.
The measurement during use is the median of the last three samples. If a relative budget is exceeded,
the test repeats that workload in reverse order. Two failing pairs stop the check. If the second pair
passes, a third decides. Each record reports `pass`, `repeat` or `fail` and lists any exceeded budgets.

## On a real desktop

`tests/smoke.sh --status` reads the current state without changing it. It checks the mapped layer against its
monitor’s scale and rotation, the keyboard request and the active submap. Use it with the display awake or
asleep, or after changing monitors. The hidden layer fits the card and must leave the keyboard and
shortcuts available. The open layer must cover the whole monitor.

Run `tests/smoke.sh` without arguments only on an idle, awake desktop with Hatchway closed. It opens and
closes the launcher five times and verifies that focus and the default submap return. It never types,
changes display settings or puts the screen to sleep.
