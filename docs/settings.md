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
| `rootFilter` | `true` | The All / Applications / Commands filter |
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

Window size, zoom, what `Esc` does, how long a closed launcher remembers your search and the list keys aren’t in this
file; change them in the Settings view.

## Command line

```sh
hatchway toggle | show | hide
hatchway run <commandId>         # builtin:emoji-picker, app:firefox, omarchy:system.lock …
hatchway call <method> [json]    # any method of the backend; `hatchway call system.info` lists them
hatchway doctor                  # what is installed, bound and running, and what isn't
```

About (`Ctrl+Shift+K`) shows the id of a command. `hatchway run` doesn’t ask first, even for Shut Down.
`hatchway help` lists the rest.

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
