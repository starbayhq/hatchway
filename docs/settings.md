# Settings

Press `Ctrl+,` or search for **Hatchway Settings**. Aliases and disabled commands are listed there too, so that is
where you turn a disabled command back on. `Ctrl+Shift+R` resets a setting.

Most settings are also in `~/.config/hatchway/config.json`, which holds only what you changed. You can edit it
yourself; Hatchway picks it up when you save. If it has a mistake in it, like a value that can’t be, Hatchway goes by
what it said before and won’t write to it. If the mistake is there when it starts, no copies are recorded or deleted
until you fix it.

| Key | Default | Does |
|---|---|---|
| `webSearches` | `["google", "duckduckgo"]` | Search engines, the first on top |
| `rootFilter` | `true` | Turning off the filter button returns search to All. The Applications and Commands shortcuts still work. |
| `keepVisibleOnFocusLoss` | `false` | Stay open when you click outside |
| `clipboardHistory` | `true` | Record what you copy |
| `clipboardHistoryDuration` | `"P1W"` | `P1D`, `P1W`, `P1M`, `P3M`, `P6M`, `P1Y` or `unlimited` |
| `clipboardDisabledApplications` | password managers | Window classes of apps never to record |
| `fileSearchScopes`, `fileSearchIgnorePatterns`, `fileSearchIncludeHiddenFiles` | | See [Search Files](using-hatchway.md#search-files) |
| `currencyRates` | `true` | Download exchange rates |
| `currency` | `"auto"` | What `100 usd` is converted to: a code like `"INR"`, or `"auto"` for the currency where your time zone is |
| `clockFormat` | `"auto"` | `"auto"`, `"12h"` or `"24h"` in answers |
| `workHoursPerDay` | `8` | For `40 hours in work days` |
| `remToPxRate` | `16` | For `2 rem to px` |

In **Settings** you can also change the window size, zoom (80% to 150%), what `Esc` does, how long a closed launcher
remembers your search and the list keys. Hatchway stores these separately in `settings.json`.
When you remove a list entry, Undo restores it without overwriting other edits you made to the list.

## Command line

```sh
hatchway toggle
hatchway show
hatchway show applications       # only apps for this opening
hatchway show commands           # only commands for this opening
hatchway hide
hatchway run builtin:emoji-picker
hatchway call system.info        # lists the available backend methods
hatchway doctor                  # checks the installation, hotkeys and running plugin
```

About (`Ctrl+Shift+K`) shows the id to use with `hatchway run`. It doesn’t ask first, even for Shut Down.
Use `hatchway call <method> [json]` for a backend method. `hatchway help` lists the rest.

## Privacy

- **Your data stays on your computer.** Searches, copies and calculations are in files only you can read. Hatchway
  has no account, no telemetry and no AI features.
- **One request goes out.** When you open the launcher and its exchange rates are over 12 hours old, it downloads
  new ones from `api.frankfurter.dev`. The request is always the same and holds nothing you typed. Turn Exchange Rates
  off in Settings and there is none.
- **What you type stays out of the process list**, where other users of the computer could read it. That goes for
  searches, sums, web searches and anything you copy or paste. What does show up there is what another program has to be
  handed that way: a script’s arguments, the path of a file or folder you open or trash, an app link, and the folders and
  patterns in the File Search settings.
