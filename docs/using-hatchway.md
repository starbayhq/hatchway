# Using Hatchway

[Search](#search) · [Calculator](#calculator) · [Switch windows](#switch-windows) · [Search files](#search-files) · [Web searches, addresses and quicklinks](#web-searches-addresses-and-quicklinks) · [Clipboard history](#clipboard-history) · [Emoji and symbols](#emoji-and-symbols) · [Switch theme](#switch-theme) · [Snippets](#snippets)

The keys for all of this are in [Keyboard](keyboard.md), and [Script commands](script-commands.md) have a guide of their own.

## Search

An empty search shows **Favorites**, **Suggestions** (what you use most), **Commands**, the top of **Omarchy**’s menu
and **Applications**. Type and you get **Results**, and below them **Use “…” with…**, which hands your text to a web
search, a quicklink or Search Files. A dot under an app’s icon means it is running.

- **Short lists.** What you opened before for the same text comes first, and what you use a lot moves up. The starts of words
  (`gc` or `gchr` for Google Chrome) and other spaces (`wifi`, `fire fox`) count too. Typos and shortened words
  (`nvim`) only show when nothing matches clearly, and at most 20 results do. A guess at something in
  Omarchy’s menu that acts at once, like installing an app, comes last under **Did you mean…**, so `↵` never runs it by accident.
- **Omarchy’s menu.** Everything in it can be found from here, with where it lives, like *Appearance › Windows*. Add a
  word of that to narrow it down: `install zed`. Submenus open in place, and toggles show a ✓ when they are on.
  The panels on Omarchy’s bar are here too (`wifi`, `sound`, `battery`, `brightness`), as is the system monitor
  (`activity`), and everyday words work: `restart`, `sleep`, `color picker`, `do not disturb`.
  What removes something, resets a configuration or ends your session asks first.
- **Seldom used commands**, like Create Quicklink or Calculator History, show once you type or pick *Commands* with
  `Ctrl+P`.
- **Your own shortcuts.** `Ctrl+K` on a result lists what you can do with it: give it an alias, make it a
  favorite, disable it, reset what Hatchway learned about it.
- **Questions first.** Shutting down, restarting (also into the firmware setup), logging out, closing all of an
  app’s windows and clearing a history ask before they do it. `↵` confirms, `Esc` cancels.
- **Messages** show in the footer. `Ctrl+T` opens what goes with one, like Undo or Copy Error Message.

## Calculator

The answer shows above the results. `↵` copies it.

| Kind | Try |
|---|---|
| Arithmetic and functions | `2^10`, `sqrt(2) * 10`, `sin(30°)` |
| Percentages | `$30 + 20%`, `500 + 18% gst`, `20% off 50`, `50 as a % of 200` |
| Units | `5 ft to cm`, `5'11" to cm`, `500 mb in gb`, `60 mph * 2 h`, `16px to rem` |
| About 150 currencies, by code or name | `100 usd in eur`, `50 shekels to dirhams`, `$2.5m in inr`, `5 lakh inr in usd`, or only `100 usd` for your own currency |
| Dates | `3 days from now`, `days until christmas`, `hours until 6am`, `days between 25 dec and 5 jan` |
| Time zones | `time in tokyo`, `3pm london to nyc` |
| Number bases | `255 to hex` |
| Work time | `40 hours in work days` (a work week is 5 days) |
| Unix time | `unix 1700000000`, `1700000000 to date`, `now to unix` |

Numbers can be written the European way where that can’t be misread: `1.151,92 * 2`, `1,5 kg to lb`. `1,000` is
always one thousand, `1.000` is one, and a comma inside a function separates its arguments: `max(1,5)` is 5.
Angles are in radians unless you add `°` or `deg`. Exchange rates are daily reference rates from
[Frankfurter](https://frankfurter.dev). Your own currency comes from your time zone, or from `LC_MONETARY` if you set
one; pick another under Your Currency in [Settings](settings.md).

What you copy or paste from here is kept in **Calculator History** for 90 days.

## Switch windows

Every open window, the one you used last on top, so opening the list and pressing `↵` takes you back to it. `↵`
goes to the window on its workspace. A minimized one comes back to the workspace you are on.

## Search files

Finds files and folders by name in your home folder. Words can match the folders too: `proj readme` finds
`~/Projects/hatchway/README.md`. An empty search shows files you opened recently. Hatchway forgets one you haven’t opened
for two to three months. The pane on the right shows text, pictures, videos and what is in a folder. PDFs need `pdftoppm`,
from `poppler`.

Type a path to walk through folders: start with `~/` or `/`, and press `Tab` to go into the selected one.

There is no index and nothing runs in the background: `fd` lists the names afresh when you open the view.

**Which files it finds** is up to the `fileSearch` settings, under File Search in [Settings](settings.md) or in
`config.json`. What a Git repository ignores is left out as well, and so is what `.ignore` and `.fdignore` files name.

| In Settings | In `config.json` | Default |
|---|---|---|
| Folders to Search | `fileSearchScopes` | `["~"]` |
| Files to Leave Out | `fileSearchIgnorePatterns` | `["node_modules", ".git"]` (`*` stands for anything, as in `*.log`) |
| Hidden Files | `fileSearchIncludeHiddenFiles` | `false` |

## Web searches, addresses and quicklinks

- **Searches.** Google and DuckDuckGo take what you typed. Under Search Engines in [Settings](settings.md) you can
  add Brave, Kagi, Startpage, Ecosia, Bing, Qwant, Wikipedia, YouTube and GitHub, and choose which one is on top.
- **Addresses.** Type `github.com/omarchy` or `localhost:3000` and `↵` opens it.
- **Quicklinks** are your own links. **Create Quicklink** takes a name and a web address, a file or an app link like
  `mailto:me@example.com`. Put `{query}` or any other word in braces in a web address, such as
  `https://docs.rs/releases/search?query={crate}`, and Hatchway asks for it when you open the link.
  The three of these you use most also take what you typed, below the results.

`Tab` moves from the search into the fields a command or quicklink asks for.

## Clipboard history

Hatchway records the text, links, colors, files and pictures you copy, and the app they came from, **from the moment
it is installed**. It keeps the last 1000 for a week, and pinned ones until you delete them. A deleted one leaves the
disk a minute later, so that Undo can bring it back. `Ctrl+P` shows one type only.

Copies that password managers mark as secret are never recorded, nor is anything from KeePassXC, Bitwarden,
1Password and Seahorse, or within half a second of leaving one. You can add apps to that list, keep copies longer, or
turn recording off in [Settings](settings.md). The history is on your disk, readable only by you, but not encrypted.

## Emoji and symbols

**Search Emoji & Symbols** finds every Unicode 17 emoji by name, or by a word like `lol`, `congrats` or `ship`. The
ones you pinned and used recently come first. The action panel (`Ctrl+K`) sets the skin tone for all of them.

## Switch theme

Your Omarchy themes with a preview. `↵` applies one.

## Snippets

**Create Snippet** saves text you use a lot, and `Ctrl+S` in Clipboard History saves an entry as one. Find it in the
search or in **Search Snippets**: `↵` pastes it, `Ctrl+↵` copies, `Ctrl+E` edits it in your editor.

Placeholders are filled in as you paste: `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, and
`{argument name="Name" default="you"}`, which Hatchway asks for. Dates take a format and an offset:
`{date format="yyyy-MM-dd" offset="+1d"}`.

## Not there yet

- `hatchway://` links
- Commands that arrange windows
- Raycast extensions, built from the open-source [`raycast/extensions`](https://github.com/raycast/extensions)
- Importing a `.rayconfig` from macOS
