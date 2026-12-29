# AGENTS.md

Hatchway is a launcher for **Omarchy** (Arch Linux with Hyprland) and runs as a plugin in its shell. How it behaves follows Raycast for Mac, and it contains none of Raycast's code. [docs/design.md](docs/design.md) says why it works the way it does. Read it before you change how something is found, stored or handed to another program.

## Ground rules

1. **Nothing of Raycast's.** Never copy, bundle or redistribute anything from `Raycast.app` (code, icons, fonts, modules), and don't bring in material taken out of it. Its public documentation is fine, and so are the public npm `@raycast/api` and `@raycast/utils` packages (check the license of the version) and the MIT `raycast/extensions` and `raycast/script-commands` repos.
2. **Never call `*.raycast.com`.** No store, account, sync or currency APIs.
3. **No telemetry.**
4. **No embedded AI features.** No model API or credential handling, and no hand-off to an agent: `omarchy-agent --prompt` would put the question on a command line.
5. **Keep the order of results.** `core/Ranker.js` decides it and `tests/ranker.test.js` holds it in place. Don't replace it with fzf or fuse.js. `core/Matcher.js` is a port of Flea's.
6. **No user text in argv; private files stay private.** Queries, calculator text and anything else the user typed go to other processes on stdin, through a file only the user can read (`services/BrowserOpener.qml`) or over the shell's socket (`services/Hud.qml`), never as arguments. [Privacy](docs/settings.md#privacy) lists the few exceptions. Hatchway dirs are `0700` and store files `0600`. The marketplace review enforces this.

## How to work

- Keep it lean. Add code, a setting or a test only when it earns its place.
- When you finish something, update **Status** below, and `docs/` if people will notice. Don't describe here what the code already says.
- The name is **Hatchway**, *Hatchway for Deck* where the context doesn't make that clear. It is Starbay Deck's optional launcher, with its own mark in the interface and no separate website. Use `starbay.hatchway` for the plugin id and `hatchway` for the CLI, IPC target and layer namespace.

## Commit messages

Write every commit as `type(scope): summary`.

- **Type:** `feat`, `fix`, `docs`, `test`, `perf`, `refactor` or `chore`, for the main purpose of the change.
- **Scope:** the subject the change is about, in lowercase and usually one word. Common ones here are `launcher`, `search`, `clipboard`, `calculator`, `quicklinks`, `scripts`, `windows`, `settings`, `cli` and `agents`. Reuse one before adding another. Don't use file names or issue numbers.
- Leave the scope out only when the change covers the whole repo or no single subject fits.
- **Summary:** start with a lowercase imperative verb, such as `add`, `record` or `remove`. Be specific and concise. Keep the case of names and acronyms, and don't end with a period.
- When the reason isn't obvious, explain it in a body after a blank line.

Examples:

- `feat(clipboard): send copied text to Logbook`
- `fix(launcher): keep the search field focused after reopening Hatchway`
- `test(windows): cover window focus retries`
- `perf(search): reuse the application index across searches`

## Architecture: an Omarchy shell plugin

Hatchway runs **inside `omarchy-shell`**, Omarchy's long-lived Quickshell process, as the plugin `starbay.hatchway`. That is how Omarchy builds its own menu, emoji picker and clipboard overlays. **Keep external dependencies near zero:** QML and plain JS only, using what Omarchy already ships (Quickshell, Qt, Hyprland, bash, and the tools in `install/omarchy-base.packages`). No Node runtime, npm packages or native modules without asking first.

To learn the host, read the shell's own code in `$OMARCHY_PATH/shell/` (`/usr/share/omarchy/shell`):
- `shell.qml`: plugin loading, `summon`/`hide`/`toggle`, and the scoped `shell` API
- `plugins/menu/Menu.qml`: the Omarchy launcher/menu
- `plugins/emojis/Emojis.qml`: a small overlay plugin
- `services/AppLibrary.qml` + `AppSearch.js`: desktop entries, icons, `uwsm-app -- gtk-launch` launching
- `Commons/{Style,Color,Util}.qml` and `Ui/OverlayWindow.qml` where available. Hatchway uses its own `PanelWindow` on `WlrLayer.Overlay` to keep it mapped.
- `default/agents/skills/omarchy/plugins.md`: plugin safety rules

## Repo layout

```
# The repo root is the plugin: `omarchy plugin add` clones it into ~/.config/omarchy/plugins/starbay.hatchway/
manifest.json       # kind "menu", so the shell passes shell.appLibrary; keepLoaded
Launcher.qml        # entry point: finishes any garbage collection, then builds Hatchway.qml in one go
Hatchway.qml        # open()/close() from the shell, the IPC target, the global shortcuts
Backend.qml         # routes each request to the feature that owns it; holds what the features share
features/           # one file per part of Hatchway, all built on Feature.qml, which documents the contract
services/           # QML that does I/O: processes, files, the clipboard, sockets
core/*.js           # pure logic without Qt, shared by QML and the node tests
  Keymap.js         #   every key of the launcher, by the name the interface shows
  Icons.js          #   the glyph of every action
  Schema.js         #   stored documents, the settings and what they may be
  Rows.js           #   sections of candidates → the rows on screen
  Contrast.js       #   colors that stay readable on any theme
ui/Session.qml      # what the launcher is doing: views, search, selection, popups, keys
ui/LauncherWindow.qml, Header.qml, …   # what it looks like
data/emoji.json     # built by bin/build-emoji from Unicode's emoji names and keywords
bin/hatchway        # the CLI, plain bash
docs/, branding/    # the manual, the design and the README's pictures
assets/             # project logo and icon, exported by starbay-branding for hatchway
preview.png         # the marketplace's picture, also in the README
tests/              # see Commands
```

The shell loads only the manifest's entry point, so everything else rides along harmlessly. Every push to the default branch reaches marketplace users on their next `omarchy plugin update`. `omarchy plugin validate .` must pass, the tree may hold no symlinks, and the copyright notices in `LICENSE` and `THIRD-PARTY.md` stay.

**Releasing.** Raise `version` in `manifest.json` and in `Backend.qml` together, for every push that changes code. Omarchy keeps running the old code after an update, and the two numbers are how Hatchway notices and asks for a restart of the shell.

A `core/*.js` file never imports another one: QML's `import "x.js"` and node's `require` must both load it. Export through the `if (typeof module !== "undefined") module.exports = …` guard; QML passes one module to another where they meet.

## How to add a feature

`features/ThemesFeature.qml` is a small complete example. Read `features/Feature.qml` first: it is the contract.

1. Write `features/<Name>Feature.qml` as a `Feature { … }`. Set `candidates` for its commands in root search, `kinds` and `view` if it opens a view, `prefixes` for the ids of its rows, and `hotkey` if it deserves a global shortcut. Override only the functions it needs.
2. In `Backend.qml`, add the instance and its id in `features`. The order there decides between equally good results. Every new `.qml` file also goes in its folder's `qmldir`: Omarchy's loader finds only what is listed there.
3. Put the logic in `core/<Name>.js` with a `tests/<name>.test.js`, and I/O in `services/`. Use what `host` shares (clipboard, browser, windows, settings, `openTarget`, `runWhenHidden`) before starting a process of your own, and `services/Script.qml` where only the newest answer counts.
4. To keep data, add a document to `Schema.documents` and open it with `Store`. A new setting goes in `Schema.configDefaults`, in `core/Settings.js` and in `docs/settings.md`; a test fails when Settings can't change it.
5. Add a `tests/headless/<name>.case.sh` and describe the feature in `docs/`.

What is easy to miss:

- `sections(request)` runs on every key typed, so it must be quick. When the answer takes a process, override `search` instead, as `FilesFeature.qml` does.
- Shortcuts go on the action itself, not in `Keymap.js`. `tests/headless/features.case.sh` checks the actions of the rows it searches for, for clashes and icons; add a search that finds yours.
- Call `host.rowsChanged(kind)` when what a view shows has changed.
- `store.update` throws when the file can't be changed, so that a failed save never looks done. Use `store.note` for what nobody asked to save, like a visit.
- An action that loses data gets `destructive`, and a question first (`confirmation`) unless its toast offers Undo.

## Commands

```sh
node --test tests/*.test.js   # unit tests (node's built-in runner; no npm install)
HATCHWAY_QML_RUNNER=/usr/bin/qs node --test tests/*.test.js  # with the offscreen QML tests in tests/qml
tests/headless.sh [case…]     # the real launcher with real keys, mouse and clipboard in a sandboxed sway, away from the desktop
                              # (needs sway, wtype, grim, bubblewrap and node)
tests/performance.sh          # same sandbox, Hatchway and Omarchy's menu, see docs/performance.md
tests/performance.sh --stress # 120 reopenings with the same searches and checks on result order
tests/performance.sh --stress-apps # repeat through the Applications shortcut
tests/performance.sh --mixed  # 20 rounds through six features in a single shell
tests/performance.sh --memory # measure the cost of loading Hatchway alongside Omarchy’s menu
tests/performance.sh --memory-4k # same measurement at 3840×2160 and 1.6×
tests/performance.sh --omacast DIR # compare built-in matchers with a trusted local OmaCast checkout
tests/performance.sh --emoji  # time a direct first opening of the picker
tests/performance.sh --sustained # 80 rounds through six features with the full test catalog
tests/performance.sh --check  # compare search, latency and memory with 0.1.10 from local Git history
tests/release.sh              # local preflight against origin/main, including the headless and performance checks
mise x act@latest -- act push # run .github/workflows/ci.yml locally in Docker (.actrc picks the image)
omarchy plugin validate .

bin/hatchway install          # link this checkout into ~/.config/omarchy/plugins, enable it, link the CLI into ~/.local/bin
hatchway reload               # pick up QML/JS edits
hatchway dev                  # reload on every save (needs inotifywait)
tests/smoke.sh --status       # read the live layer, monitor scale, power, keyboard request and submap without opening
tests/smoke.sh                # live doctor, IPC, toggles (<100 ms) and focus return. Start with Hatchway closed and the display awake. Never types.
hatchway call <method> [json] # any backend method; system.info lists them
qs log -n -p "$OMARCHY_PATH/shell" -t 50    # shell log; our lines start with [hatchway]
```

**Reloading.** Quickshell caches QML and JS by path, and the shell's file watcher doesn't follow the symlink into this checkout. Run `hatchway reload` after edits, then check `qs log`. A message like "Type X unavailable" often gives the cause on the next line.

The test session loads the plugin with Omarchy's own loader patch (`OmarchyLoadPatch` in `harness.qml`), so a type that `qmldir` lacks fails every case.

The CLI links a fresh `starbay.hatchway.dev-<ns>` path and asks Omarchy to rescan, because Omarchy keeps the last directory for each plugin id. It waits for the replacement's `pluginDirectory` reply before removing old links: a ping can come from the old instance, and removing the active link reloads the entire bar. If a load fails, fix the error and reload again to clear stale links.

**Testing.** Anything that needs keys, the mouse or a screenshot goes in `tests/headless.sh`; the top of `tests/headless/lib.sh` lists the helpers. It skips itself when a tool is missing. Don't send keys to the live desktop: for about 25 ms after `show` they reach the window underneath, usually the terminal running the test, and the old query is still there until pop-to-root, so ↵ once opened real browser tabs.

## Running on Omarchy

Check each of these on the machine instead of assuming it; Omarchy changes often.

- **Hyprland config is Lua.** `~/.config/hypr/hyprland.lua` `require`s `default.hypr.omarchy` and the user's `hypr.bindings` etc. `hatchway setup hyprland` writes only `~/.config/hypr/hatchway.lua` and appends one `require("hypr.hatchway")`. An existing `hatchway.lua` is never rewritten, so `hatchway doctor` checks the live binds and says what an older one lacks. Never edit Omarchy's files.
- **Loading.** Qt 6.12.1 can break objects that are made while it collects garbage in steps: they lose functions and bindings, and nothing is logged. A busy shell can be collecting at any moment. `Launcher.qml` works around it, so keep it small and build nothing else there. `tests/headless/loading.case.sh` fails without it.
- **Hotkey.** Omarchy uses Super+Space for its menu, Super+Alt+Space for the dock's app grid and Alt+Space for dictation when installed. Hatchway defaults to **Ctrl+Alt+Space** through `hl.dsp.global("hatchway:toggle")`, which starts no process. Never force a Super+Space swap.
- **The submap.** While it holds the keyboard, Hatchway switches Hyprland to the `hatchway` submap, or Super+J would be Hyprland's split. The submap hides every other bind too, so `hatchway.lua` copies the hardware keys into it by running the binding files again with a stand-in `hl`. Don't run them with the real one: `hl.unbind` clears a chord from every submap, and `hl.on` and `hl.exec_cmd` would run twice.
- **IPC.** `omarchy-shell <target> <fn> args…` answers over the shell's socket, falling back to `qs ipc`. `IpcHandler` functions must have typed params and return a string.
- **Theme.** Take colors, the font and sizes in `ui/` from `Look`, and draw text with `Label`. They bind to `Commons.Color.menu.*` and `Style.*`, which follow `omarchy theme set` live; no theme parsing.
- **App launching.** Use `shell.appLibrary.launch(id, name)`: it sends terminal apps to `omarchy-launch-tui` and shows Omarchy's launch OSD.
- **Focus.** The surface stays mapped while hidden, so nothing unmaps to wait for. Hyprland refuses to focus a window while our layer holds the keyboard. Go through `host.windows.switchTo` and `host.runWhenHidden`, which wait for the handoff.
- **Paste.** Terminals need Ctrl+Shift+V, everything else Shift+Insert (`services/ClipboardWriter.qml`). It waits until the launcher lets go of the keyboard, and doesn't happen when the launcher opens again, another window took over or something else was copied.
- **Snippet expansion** needs the `input` group or a uinput udev rule. Keep it opt-in.

## Rules for the interface

- **Text fields** (`ui/LineInput.qml`). Text always edits the field natively and at once, also while a search runs and while an input method composes. The owner holds the text (`value` in, `edited()` out). Change it in code with `insertText` and `removeRange`, or Ctrl+Z also undoes the typing before it. Lock a field that has the keyboard with `locked`; `readOnly` moves the caret to the end.
- **Keys.** `Session.handleKey` sees every key first and returns true for the ones it handled. A key that acts on a result goes through `act(…)` or `session.withResults(…)`. While a search through files is still running it waits for the answer, unless the user typed, clicked, pressed Esc or left the view since.
- **Clicks** act on exactly the row that was pressed, since rows change under the pointer. A click beside a popup only closes it.
- **Rows hold still** while a panel, an alert or an argument being typed is about the selected one (`holdingRow`).
- **Motion.** Only pushing and popping a view animates. Opening, typing, moving the selection and the action panel are immediate; keep them so.
- **Latency.** The surface is mapped at startup, transparent, with an empty input mask and no keyboard request, and draws the list once, too faint to see. Keep the first open and later ones under 100 ms.
- **Dynamic text** needs `textFormat: Text.PlainText`. Row titles are the one exception, because `Highlight.markup` escapes them.
- **Calculator.** Its row takes ↵, so a bare number, word or quantity (`42`, `firefox`, `5 kg`) and names like `php-8` or `CVE-2026` must never make one. An amount in another currency than yours does (`100 usd`). A currency code that is also a word goes in the second line of `AFTER_NUMBER`, and in `NOT_MONEY` when people type it after a number too (`7800 amd`).
- **The mark** (`ui/Logo.qml`). Copy the four `ui/hatchway-*.svg` files unchanged from `starbay-branding/hatchway/`: the small drawing below 20 px, the full one from 20 px up, each for light and dark backgrounds. Leave the unused `ui/deck-*.svg` copies untouched. Omarchy's own logo marks only Omarchy's menu.
- **README.** It follows step 9 of `starbay-branding/NEW-PRODUCT.md`; the manual goes in `docs/`. `branding/cover.svg` is a copy of the brand repo's `hatchway/cover.svg`, never edited here. Take `docs/screenshots/` and `preview.png` again when the look changes: the real launcher in the private session at 2×, in Starship Dawn and Starship Day, with stock apps and nothing personal.

## Status

The headless cases use Omarchy 4.6.3’s shell on Quickshell 0.3.2 with a simulated Hyprland. Check compositor behavior on a real desktop too.

- **Search and memory.** Menu cases cover live language changes, English and translated searches, invalid edits, delayed availability checks, Back after a command moves and commands changed or disabled during confirmation. Search checks cover alias conflicts, filters, guesses staying off Enter, cold and warm indexes, swapped initials, repeated capitals, Greek sigma, pasted spaces and hyphens, long queries and highlighting words in either order. They check that stale indexes, snippet text and image previews are released. The [performance tests](docs/performance.md) compare both menus and check All, Applications and mixed use against 0.1.10, including the first edit. They also compare memory added to a running menu before the first opening and after repeated searches.
- **Windows and keys.** Tests cover telling identically named apps apart, finding one by its copied desktop ID, ambiguous window classes, delayed lookups, reopening during focus retries, exhausted retries and failed restores. Switch Windows checks include changing titles and workspaces, restoring minimized windows here or on their original workspace, copying the displayed title, releasing details, retrying with a filter, successive closes, reused addresses during Close All and focus retries, and losing focus before a classic fullscreen toggle. A second overlay tests brief and persistent keyboard loss, including cancellation of a close lookup and a queued close. Shortcut checks include layout, default app, runtime and Lua changes, stalled and failed reads and reopening during a refresh. Direct hotkeys work across views and after hiding.
- **Interface.** Cases cover the smaller hidden surface, full-screen click handling on open, held row numbers, inactive number shortcuts in grids and argument fields, clicks beside popups and emoji, accessible field names, selection after resizing, sleep and wake, stale display scales and dropping keyboard focus when a monitor disappears. At 2×, holding Ctrl showed row numbers without shifting the shortcuts in Favorites.
- **Keyboard and prompts.** Samples of key events, action filters and F1 guides matched across both refactors. Action checks cover phrase, word and shortcut matches, sections, paging, leaving history, F1 over filters and long About pages, and a filter disappearing behind help. Other cases cover oversized pastes and saved values, replacing a selection in one search, error actions, holding Back and Escape, entering fields in reverse, keeping password input out of search and returning from Settings with a draft. Confirmation checks cover early clicks and double Enter, and scrolling with both buttons visible at 800×450 and 150% zoom.
- **Clipboard, snippets and emoji.** Checks include delayed and failed copies, failed paste shortcuts, interrupted pastes, overlapping Undo deadlines, retention after unpinning, filtering and moving pins, finding and copying decoded file paths, named copies across restarts, stale edits, expiration during a rename, day headings and relative times across clock changes, tracking the source of repeated copies, rejecting an exclusion if the source app changes, long entries, failed pins, new copies during search and phrases spanning a copy and its app name. Others cover copying and duplicating snippet templates, selection after renaming, edits during argument entry, drafts, failed saves, ranking without rereading long text, first emoji lookups, paging through the grid, ties, moving pins past missing symbols, skin tones, keywords and About text.
- **Files.** Cases cover exact names in large folders, copied names and local addresses, leaving empty or stalled folders, moved selections, holding Trash, replacing a file before Trash, changing search folders, typing in the actions panel during a scan, failed searches and reopening during cleanup. Preview checks cover scrolling on small screens, excerpt limits, hidden files, replaced images, interrupted renders and clearing temporary files on exit.
- **Scripts.** Cases cover linked scripts, header limits, invalid headers, failed runs, overlapping inline refreshes and cancelling a rerun. A rescan that finds a changed script blocks both a first run with old answers and Run Again.
- **Web and quicklinks.** Tests cover copied addresses, IPv6, port suggestions, using new fields immediately after an edit, saving from search and clipboard history, changed or missing links, restoration order and reused IDs. Tag checks include search, restart, duplication, invalid lists and conflicting edits. Other cases cover choosing Copy before filling fields in quicklinks and snippets, retaining the chosen action after correcting a port, mixing private and ordinary requests to a slow browser, search history and a failed launch during Undo. Omarchy’s launcher passed private flags to stand-ins for Chromium, Firefox, Edge and Ladybird. Six owner-only handoff pages expired after a minute across a launcher restart. At 150% zoom on a narrow screen the host distinguished two same-name links and the footer and actions panel still showed Private.
- **Calculator and Logbook.** Tests check editing a saved calculation, recovering from a failed history clear, rounding, clock changes, time zones and cached rates. Logbook tests cover setup, draft support, private drafts from search and the clipboard, changed servers, rapid reopen, expired retries and recovery after a failed write. CI compares the handoff page with the one Logbook opens in its browser tests.
- **Settings and CLI.** Tests cover finding settings from search and actions without changing a value, damaged and older files, duplicate IDs in snippets, quicklinks and both histories, Undo across edits, conflicting number, address and folder edits, failed installs and rescans, cancelled removal and unreadable Lua files. Doctor checks cover stale plugin directories after a reload and old versions still running after an in-place update.

Earlier live checks on Hyprland 0.57.2 at 1.6× covered immediate reopen and restoring focus and the default submap.
With the display asleep, an opening without keyboard focus cancelled and left Hyprland's shortcuts available.
A nested Hyprland session covered removing the launcher’s output and reopening on another, including 1.5× and 1.6× scaling.
At 4K and 1.6× with animations on, the first visible frame on opening and reopening was centered at full size.
CI checks version changes across the whole push or pull request. The [local release check](docs/performance.md#before-a-release) also runs the Omarchy-only cases.

T3 Code can pick up Hatchway’s project icon from a fresh checkout in either color scheme.

- **Done:** root search with the Omarchy menu, aliases, favorites and suggestions; the calculator, quicklinks, web searches, script commands and Settings; clipboard history; snippets; file search; Switch Windows, emoji and Switch Theme; desktop hotkeys in the rows, opening on Applications or Commands.
- **Gaps:** snippet expansion while typing; clipboard OCR, Paste Sequentially and rich text; quicklink icons, import and "open with"; theme preview while moving through the list; `hatchway://` links.
- **Not started:** window layouts, Raycast extensions, `.rayconfig` import.

Won't do:

- **Keystroke buffering.** The hidden surface has no keyboard focus, so keys sent before Hyprland transfers it go to the window underneath.
- **Calculator:** color, weather and flight results, crypto, pinned history entries and a history detail pane.
