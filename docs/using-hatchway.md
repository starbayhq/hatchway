# Using Hatchway

[Search](#search) · [Calculator](#calculator) · [Switch windows](#switch-windows) · [Search files](#search-files) · [Web searches, addresses and quicklinks](#web-searches-addresses-and-quicklinks) · [Logbook](#add-to-logbook) · [Clipboard history](#clipboard-history) · [Emoji and symbols](#emoji-and-symbols) · [Switch theme](#switch-theme) · [Snippets](#snippets)

Press `F1` for shortcuts in the current view or field. See [Keyboard](keyboard.md) for the full list.
[Script commands](script-commands.md) have a guide of their own.

## Search

An empty search shows **Favorites**, **Suggestions** (what you use most), **Commands**, the top of **Omarchy**’s menu
and **Applications**. Type and you get **Results**, and below them **Use “…” with…**, which hands your text to a web
search, a quicklink, Search Files or [Logbook](#add-to-logbook). A dot under an app’s icon means it is running.

- **Applications.** Press `↵` to switch to the app’s most recently used window or start it if none is open.
  `Shift+↵` asks for a new window. Hatchway recognizes terminal apps that Omarchy names after their command
  and web apps that specify a browser profile. Desktop shortcuts appear on the right. Hold `Ctrl` to see
  the result numbers beside them. Apps with the same name show their desktop IDs beside it.
  `Ctrl+Shift+C` copies the ID of any app. Paste the full name back into search, including `.desktop`
  and the original capitalization, to find that entry.
- **Short lists.** What you opened before for the same text comes first, and what you use a lot moves up. The starts of words
  (`gc` or `gchr` for Google Chrome) and other spaces (`wifi`, `fire fox`) count too. Try `files search` for
  **Search Files**. The matching words light up in the title even when you type them in reverse order.
  Pasted spaces and hyphens can be nonbreaking. The search field keeps the text you pasted. Typos and shortened words
  (`nvim`) only show when nothing matches clearly, and at most 20 results do. A guess at something in
  Omarchy’s menu that acts at once, like installing an app, comes last under **Did you mean…**, so `↵` never runs it by accident.
  If you remove an alias and the command becomes a guess, select it again to run it.
- **Omarchy’s menu.** Everything in it can be found from here, with where it lives, like *Appearance › Windows*. Add a
  word of that to narrow it down: `install zed`. Submenus open in place and follow the parents set by your menu
  extensions. Menu items follow Omarchy’s display language. Search in that language, in English or in
  both, like `system sperren` for Lock in German. Your own labels take precedence.
  If an edit leaves invalid JSON in your menu file, Hatchway keeps the last valid menu until you fix it.
  Toggles show a ✓ when they are on.
  If Omarchy is still checking whether a command is available, Hatchway asks you to try again.
  Changing or disabling a command while its actions or confirmation are open stops that choice from running.
  The panels on Omarchy’s bar are here too (`wifi`, `sound`, `battery`, `brightness`), as is the system monitor
  (`activity`), and everyday words work: `restart`, `sleep`, `color picker`, `do not disturb`.
  What removes something, resets a configuration or ends your session asks first.
- **Seldom used commands**, like Create Quicklink or Calculator History, show once you type or pick *Commands* with
  `Ctrl+P`.
- **Your own shortcuts.** `Ctrl+K` on a result lists what you can do with it: give it an alias, make it a
  favorite, disable it, reset what Hatchway learned about it. Aliases ignore case, so `FM` and `fm` are the
  same shortcut. If an alias changes elsewhere, Hatchway keeps your draft open and leaves the newer alias alone.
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

When the clocks change, a calendar day still counts as one day. Ask for hours to see the elapsed time.
In `days between 2028-12-25 and 5 jan`, the second date means the next January 5 after the first date.

What you copy or paste from here is kept in **Calculator History** for 90 days.
To reuse a calculation, select it there and press `Ctrl+K` → **Edit Calculation**. The original expression
returns to the main search. Your clipboard and the saved calculation stay as they were.

## Switch windows

Open **Switch Windows** and press `↵` to return to the previous window. Search by title, app or workspace.
Try `firefox 2` or `minimized`. Titles and workspace labels update while you search.

`↵` goes to a window on its workspace. A minimized window comes back to your current workspace.
When Omarchy remembers where it came from, you’ll see **Minimized from 7**, for example.
Search for it by that workspace number and press `Ctrl+Shift+R` to restore it there.

`Ctrl+↵` brings any window here. `Ctrl+Shift+↵` enters or leaves fullscreen.
`Ctrl+Shift+C` copies the window title. If a tab changes while the action panel is open,
**Copy Window Title** copies the title you saw.

`Ctrl+D` asks one window to close. You can move down and press it again for the next window.
Leaving the list cancels individual requests still waiting their turn.
`Ctrl+Shift+D` asks before closing all the windows of that app.
Any window opened while the question is on screen stays open. If the selected window has closed,
Hatchway tells you. Reopening Hatchway cancels a pending app lookup or focus retry.

If Hyprland can’t supply the window list, press `↵` to retry. Your search and any action filter stay in place.

## Search files

Search by name in your home folder. Words can match folders too, so `proj readme` finds
`~/Projects/hatchway/README.md`. A complete name such as `report.pdf` comes before `report.pdf.txt`.
An empty search shows files you opened recently. Hatchway forgets one you haven’t opened for two to three months.

Start a path with `~/` or `/`. Press `Tab` to go into a folder and `Shift+Tab` to go up one level, even
from an empty folder. `Ctrl+Z` undoes either step. Type a dot after the slash to see hidden names.
You can also paste a single local `file://` address, including one from **Copy File**. If the file is gone,
Hatchway leaves the address in place so you can edit it.

The preview shows up to 12 KB of text, a picture, a video thumbnail, the first page of a PDF or up to 60 names
in a folder. A note at the end tells you when there’s more. PDFs need `pdftoppm` from `poppler`.
Use `Alt+PageUp` and `Alt+PageDown` to read the excerpt
without changing the selection. `Alt+Home` and `Alt+End` jump to its start and end. On a small screen,
`Ctrl+Shift+K` shows all the file details. Moving to another result cancels a slow preview.

Use `Ctrl+K` → **Copy File Name** or **Copy Folder Name** for just the name, including any extension.
You can press `Ctrl+K` and type `copy name` while the search is still running. The panel takes your typing
right away. `↵` waits for the result. Changing the action filter or closing the panel cancels that request.
`Ctrl+D` moves the selected item to the Trash. Hatchway checks the file again just before the move.
If it changed or was replaced, Hatchway refreshes the list so you can check the selection.

`fd` lists the names afresh when you open the view. Leaving Search Files stops the scan and removes the list.
Remove every entry under **Folders to Search** to stop scanning. You can still browse by path and open recent files.
Changes to the folders and exclusions take effect when you return from Settings.
If listing files takes over 15 seconds, a search takes over 5 seconds or a lookup fails, Hatchway keeps your
query and cancels any waiting keystrokes. Reopen **Search Files** to retry, or type a path to browse directly.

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
- **Addresses.** Type `github.com/omarchy`, `localhost:3000` or `[::1]:8080` and `↵` opens it.
- **Open in Private Window.** Press `Ctrl+Shift+N` on an address, web search or web quicklink. Hatchway asks
  Omarchy to open it in your default browser’s private mode and leaves it out of search history and suggestions.
- **Copy Search Link.** Press `Ctrl+Alt+C` on a search or a quicklink that asks for text. You get the URL
  with your answers filled in, ready to share. The browser stays closed. **Copy Template** (`Ctrl+Shift+C`)
  copies the saved quicklink with its placeholders intact.
- **Save as Quicklink.** Select a web address in search or Clipboard History and press `Ctrl+Shift+S`.
  Give it a name and press `↵`. The address stays unopened and the clipboard stays as it was.
- **Quicklinks** are your own links. **Create Quicklink** takes a name and a web address, a file or an app link like
  `mailto:me@example.com`. Put `{query}` or any other word in braces in a web address, such as
  `https://docs.rs/releases/search?query={crate}` or `localhost:3030?find={query}`, and Hatchway asks for it when you open the link.
  If you enter `[::1]:{port}/help pages/{topic}`, Hatchway asks for the port and topic and encodes the spaces.
  Below the results, **Use … with** offers up to three of your most used links with one field.
  A link like `localhost:{port}` appears there only when you type a valid port number.
  The host and port appear beside the name so you can check where a search will go.
  Press `Ctrl+R` to rename a quicklink or `Ctrl+E` to edit its address.
  To reuse it, press `Ctrl+K` → **Duplicate Quicklink** and give the copy a new name.
  It keeps the address, placeholders and tags, and you can edit it independently.
  If the address changes while you fill in a field or use the actions panel, Hatchway asks you to
  select the quicklink again before sending any text. If the field you’re editing changes elsewhere, your draft
  stays open and the newer value is preserved.
- **Tags.** Press `Ctrl+Shift+T` on a saved quicklink, type a list such as `work, reference` and press `↵`.
  Find it by typing `reference`, `#work` or a tag and part of its name, like `#work issue`.
  To remove all its tags, clear the field and press `↵`.

From search, `Tab` takes you to the first field of a command or quicklink and `Shift+Tab` to the last. You can also choose
**Copy Search Link** or **Open in Private Window** first. Fill in the fields and press `↵` to finish that
action. If an answer needs correcting, `↵` retries the action you chose.
`Esc` cancels it and clears the answers. If the command disappears,
your answer stays in the field. Press `Esc` to leave it and return to your original search.

## Add to Logbook

Press `Ctrl+,` in Hatchway and open **Logbook Address**. Check the suggested Quick Log address or paste your own, such as
`https://notes.example.com/log` or `http://127.0.0.1:1248`. Press `↵` to save the server address, or `Esc` to cancel.
Clear the setting to turn it off.

On the saved setting, press `Ctrl+K` → **Open Logbook** to sign in to [Logbook](https://github.com/starbayhq/logbook)
in your default browser. **Check Logbook Connection** checks whether the server advertises draft support.
Older servers may support drafts without saying so. The check can’t tell whether you’re signed in.

- In **All**, type something and choose **Add to Logbook** under **Use “…” with…**.
- In **Clipboard History**, select text or a link and press `Ctrl+K`. Check the server shown under **Add to Logbook**
  before choosing it. The clipboard stays untouched. Images, file lists and copies over 8 KiB are left out.

Press **Save** or start editing the new draft to keep it. An open Quick Log stays as you left it.

If the browser wasn’t ready, open Logbook there first. Within a minute, select **Logbook Address** in Settings
or **Add to Logbook** in All and press `Ctrl+K` → **Reopen Last Draft**.

## Clipboard history

Type `clipboard settings` in the main search, or press `Ctrl+K` on a copy and choose **Clipboard Settings**.
There you can change **Record Copies**, **Keep Copies For** and **Private Apps**.

**Copied to Clipboard** appears once the copy succeeds. If Hatchway can’t send the paste shortcut, you can
still paste the copy yourself.

Hatchway records the text, links, colors, files and pictures you copy, and the app they came from, **from the moment
it is installed**. It keeps the last 1000 for a week, and pinned ones until you delete them. A deleted one leaves the
disk a minute later, so that Undo can bring it back. Press `Ctrl+P` to filter by type or choose **Pinned Entries**.

Press `Ctrl+R` to name an entry, including an image. You can search for the name, the original text or the source app.
Copying the same thing again keeps its name. To restore the original title, press `Ctrl+R`, clear the field and press `↵`.
Naming an entry leaves its contents and expiration date alone.

Press `Ctrl+Shift+P` to pin a copy. Use `Ctrl+Alt+↑` or `Ctrl+Alt+↓` to move it earlier or later in Pinned.

On a web address, `Ctrl+O` opens the browser and `Ctrl+Shift+N` asks for a private window. Both work on
addresses like `example.org/guide` and `localhost:3000` too. New copies of these addresses appear in **Links**.

Search for a copied file by the path in the preview, including spaces and accents. On a file or a list of files,
`Ctrl+Shift+C` copies the paths as text, one per line. `Ctrl+↵` copies the files.

When Hatchway knows which app made a copy, `Ctrl+K` → **Exclude App from Clipboard History** adds it to
**Private Apps**. Future copies from that app stay out of history. Earlier entries stay put.
Press `Ctrl+T` and choose **Undo** to start recording from that app again.

If you unpin or restore a copy that would immediately expire, its retention period starts again. Its last copied
time stays the same. **Delete All Entries** keeps pins and anything you copy while the question is open.

Copies that password managers mark as secret are never recorded, nor is anything from KeePassXC, Bitwarden,
1Password and Seahorse, or within half a second of leaving one. You can add apps to that list, keep copies longer, or
turn recording off in [Settings](settings.md). The history is on your disk, readable only by you, but not encrypted.

## Emoji and symbols

**Search Emoji & Symbols** finds every Unicode 17 emoji by name, or by a word like `lol`, `congrats` or `ship`. The
ones you pinned and used recently come first. Move a pin with `Ctrl+Alt+↑` or `Ctrl+Alt+↓`, or press `Ctrl+K` and
choose **Move Pin Earlier** or **Move Pin Later**. The same panel sets the skin tone for all emoji.

## Switch theme

Your Omarchy themes with a preview. `↵` applies one.

## Snippets

**Create Snippet** saves text you use a lot, and `Ctrl+S` in Clipboard History saves an entry as one. Find it in the
search or in **Search Snippets**: `↵` pastes it, `Ctrl+↵` copies, `Ctrl+E` edits it in your editor.
If you choose Copy first and Hatchway asks for an argument, `↵` finishes the copy without pasting.

Press `Ctrl+R` to rename a snippet. It stays selected if it moves in the list and still matches your search.
Press `Ctrl+K` → **Duplicate Snippet** to save an independent copy under a new name. **Copy Snippet Template**
puts the original text on the clipboard. Both keep placeholders exactly as written.

Placeholders are filled in as you paste: `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, and
`{argument name="Name" default="you"}`, which Hatchway asks for. Dates take a format and an offset:
`{date format="yyyy-MM-dd" offset="+1d"}`.

If the template changes while you’re filling in an argument, Hatchway keeps the field open and stops the copy
or paste. Press `Esc` to drop the old value and review the updated snippet.

`{clipboard}` needs readable text. If the read fails or you reopen Hatchway while it waits, the snippet leaves
your clipboard alone. If Hatchway can’t save an edit from your editor, fix the storage problem and press
`Ctrl+E` on that snippet again before restarting the shell. Hatchway retries the draft first.

## Not there yet

- `hatchway://` links
- Commands that arrange windows
- Raycast extensions, built from the open-source [`raycast/extensions`](https://github.com/raycast/extensions)
- Importing a `.rayconfig` from macOS
