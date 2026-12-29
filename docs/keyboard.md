# Keyboard

Press `F1` inside Hatchway to see the keys that work where you are. On a result, the guide names the
actions that `↵`, `Ctrl+↵` and `Ctrl+Shift+↵` run. In a field it shows how to finish the edit.
Press `F1` or `Esc` to get back to the same field or action. You can also open the guide with **Keys**
in the actions panel.

| Key | Does |
|---|---|
| `↵`, `Ctrl+↵`, `Ctrl+Shift+↵` | Run the first, second or third action of the result |
| `Ctrl+K` | Show all its actions, with their shortcuts |
| `Ctrl+1` … `Ctrl+9` | Open a numbered result while searching a list (hold `Ctrl` to see the numbers) |
| `↑` `↓`, `Super+K` `Super+J` | Move |
| `Ctrl+N` | Move down |
| `Ctrl+↑` `Ctrl+↓` | Previous or next section of results or actions |
| `PageUp` `PageDown` | Move eight results or actions, stopping at either end |
| `↑` in an empty search | Recall earlier searches. `↓` moves forward until you start navigating results, changing filters or filling in a field |
| `Tab`, `Shift+Tab` | Move to the next or previous field. In Search Files, enter a folder or go up one level. |
| `Alt+PageUp` `Alt+PageDown`, `Alt+Home` `Alt+End` | Scroll a file or folder preview, or jump to its start or end |
| `Ctrl+P` | Choose All, Applications or Commands. In Clipboard History, choose a type or Pinned Entries. |
| `Ctrl+Shift+F` | Add to or remove from favorites |
| `Ctrl+Alt+↑` `Ctrl+Alt+↓` | Move a favorite, pinned copy or pinned emoji earlier or later |
| `Ctrl+R` | Rename a clipboard entry, snippet or quicklink. In script output, run the script again. |
| `Alt+Shift+D` | Disable a command or app |
| `Ctrl+Shift+C` | Copy what the result stands for: a command, an answer, a link, a path, a name |
| `Ctrl+C` | Copy the selected text, or the result when none is selected |
| `Ctrl+Shift+K` | About the result |
| `Ctrl+T` | What goes with the message in the footer, like Undo |
| `Ctrl+,` | Settings |
| `Ctrl++` `Ctrl+-` `Ctrl+0` | Zoom |
| `Esc` | Close what is open, clear the search, go back, then close Hatchway |
| `Ctrl+[`, or `Backspace` in an empty search | Go back |
| `Shift+Esc` | Go back to the search |

In the actions panel, `↵` runs the highlighted action. Hatchway looks for the whole phrase first, then the words
in any order. For example, `copy name` finds **Copy File Name**. You can also type a shortcut like `Ctrl+Shift+C`
or `shift enter`. Type just `ctrl shift` to see actions that use both modifiers. Once you include a key,
the modifiers must match exactly. The shortcuts beside other actions still work while you filter the list.

In About, the keyboard guide and long confirmation prompts, scroll with the arrow or page keys.
`Home` and `End` jump to the top and bottom. `Esc` or `Ctrl+[` cancels a confirmation. To guard against
double clicks and double presses, Hatchway ignores attempts to confirm during the first quarter second.

When you go back to the main list, the command you opened stays selected even if it moved into Suggestions.
Back also follows the selected command when items move in an Omarchy submenu.
On a narrow screen, **Private**, **Template** and **Copy Link** are short labels.
You can still search for the full action names.
Row numbers are inactive in the emoji grid and while you fill in command arguments.
From search, `Tab` enters the first field and `Shift+Tab` enters the last. While you fill in a field,
movement keys leave the result in place. Arrows still change a dropdown option. Press `Esc` to move
through results again.

If you open Settings with `Ctrl+,` while filling in a command, `Esc` takes you back to your answers
and chosen action. Passwords stay blank. Hatchway drops the draft if you hide the launcher in Settings
or the command, destination or fields change.

With List Keys set to `Ctrl J and Ctrl K` in [Settings](settings.md), those two move, and the actions are on `Alt+K`.

Holding a movement key keeps moving. Holding `Esc` or `Ctrl+[` goes back only one step. In a popup over an edit,
that first step closes the popup and keeps your draft. Hold `Ctrl+1` and only the first result opens, even if it leads to another list.
Press `Ctrl+D` once for each item you want to remove.

The search field edits like any other. Words also move and delete with `Alt` (`Alt+←`, `Alt+Backspace`), `Ctrl+W`
deletes back to a space, `Ctrl+U` clears it, and `Super+A`, `C`, `X` and `V` work.
The search field, prompts and command arguments accept up to 2,000 characters. If a paste won’t fit, your existing text stays
in place. Hatchway leaves a saved value alone if it’s too long for the editor and skips oversized
entries when you browse earlier searches.

## For each kind of result

| Result | Keys |
|---|---|
| App | `↵` open or switch to it, `Shift+↵` new window, `Ctrl+Shift+C` copy desktop ID |
| Omarchy menu item | `↵` run, `Ctrl+↵` show in Omarchy’s menu |
| Calculator | `↵` copy the answer, `Ctrl+↵` paste it, `Ctrl+Shift+C` copy the question too |
| Window | `↵` go to it, `Ctrl+↵` bring it here, `Ctrl+Shift+↵` toggle fullscreen, `Ctrl+Shift+C` copy its title, `Ctrl+D` close, `Ctrl+Shift+D` close all of that app’s |
| Minimized window | `↵` restore here, `Ctrl+Shift+R` restore on its original workspace when known |
| File | `↵` open, `Ctrl+↵` show in the file manager, `Ctrl+Shift+T` terminal there, `Ctrl+Shift+C` copy the path, `Ctrl+Alt+C` copy the file, `Ctrl+D` move to the trash |
| Web address or search | `Ctrl+Shift+N` open in a private window, `Ctrl+Alt+C` copy a search link with your query filled in, `Ctrl+Shift+S` save an address as a quicklink |
| Quicklink | `↵` open, `Ctrl+E` edit the link, `Ctrl+Shift+T` edit tags, `Ctrl+Shift+C` copy the saved link or template, `Ctrl+D` delete |
| Copied item | `↵` paste, `Ctrl+↵` copy, `Ctrl+O` open the link or file, `Ctrl+Shift+C` copy file paths, `Ctrl+Shift+P` pin, `Ctrl+D` delete, `Ctrl+Shift+D` delete all but pinned |
| Emoji | `↵` paste, `Ctrl+↵` copy, `Ctrl+Shift+C` copy the name, `Ctrl+Shift+P` pin, `Ctrl+D` remove from recent, `Ctrl+Shift+D` clear recent |
| Calculator History entry | `Ctrl+D` delete, `Ctrl+Shift+D` delete all |

The mouse works for all of it, including the key hints in the footer.

## Keys of your own

These open directly on a key of their own. Pressing it again closes the launcher.

| Global shortcut | Opens |
|---|---|
| `hatchway:toggle` | The search (`setup hyprland` binds it) |
| `hatchway:clipboard` | Clipboard History |
| `hatchway:emoji` | Search Emoji & Symbols |
| `hatchway:files` | Search Files |
| `hatchway:snippets` | Search Snippets |
| `hatchway:theme` | Switch Theme |
| `hatchway:windows` | Switch Windows |
| `hatchway:applications` | The search, with applications only |
| `hatchway:commands` | The search, with commands only |

Bind one in `~/.config/hypr/bindings.lua`. `o.rebind` takes over a key that Omarchy already uses, as Super+Ctrl+V,
Super+Ctrl+Space (backgrounds) and Super+Ctrl+T (themes) are; for a free key use `o.bind`:

```lua
o.rebind("SUPER + CTRL + V", "Clipboard history", hl.dsp.global("hatchway:clipboard"), { submap_universal = true })
```

`submap_universal` lets the key work while Hatchway is open too. Hatchway pauses your other Hyprland shortcuts only
while it has the keyboard, so Super+J and Super+K can move through the list. Volume, brightness, media, screenshot,
power and lid keys still work. A screenshot or recording key of your own counts when its description is “Screenshot”
or “Screen recording”.

Hatchway gives itself half a second to show the launcher and get the keyboard. If a sleeping display prevents
this or the monitor scale stays out of sync, Hatchway closes and leaves your shortcuts available.
If another overlay takes the keyboard, Hatchway drops keys waiting on a search. Your search stays open
if the keyboard returns within half a second. Unplugging the monitor closes the launcher.
Open it again on the remaining display. If shortcuts ever stay off after Hatchway has closed, press Super+Esc.

Apps and Omarchy commands that already have a hotkey on your desktop show it in their row.
Hatchway updates these hints while closed. It watches for Hyprland reloads and changes to your keyboard layout,
installed apps, default browser and terminal. It also checks once just after you close it, so a binding changed
without a desktop notification shows up after the next close. If a shortcut lookup stalls, Hatchway keeps
the last hints and tries again after the next close. It doesn’t poll while idle.
