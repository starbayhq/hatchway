# Keyboard

| Key | Does |
|---|---|
| `↵`, `Ctrl+↵`, `Ctrl+Shift+↵` | Run the first, second or third action of the result |
| `Ctrl+K` | Show all its actions, with their shortcuts |
| `Ctrl+1` … `Ctrl+9` | Open that result (hold `Ctrl` to see the numbers) |
| `↑` `↓`, `Super+K` `Super+J` | Move |
| `Ctrl+N` | Move down |
| `Ctrl+↑` `Ctrl+↓` | Previous or next section |
| `PageUp` `PageDown` | Move eight results |
| `↑` in an empty search | Earlier searches |
| `Tab`, `Shift+Tab` | Into the next or previous field; in Search Files, `Tab` goes into a folder |
| `Ctrl+P` | Choose All, Applications or Commands. In Clipboard History, choose a type or Pinned Entries. |
| `Ctrl+Shift+F` | Add to or remove from favorites |
| `Ctrl+Alt+↑` `Ctrl+Alt+↓` | Move a favorite |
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

In the actions panel, `↵` runs the highlighted action. The shortcuts beside other actions still work while you filter
the list. When you go back to the main list, the command you opened stays selected even if it moved into Suggestions.

With List Keys set to `Ctrl J and Ctrl K` in [Settings](settings.md), those two move, and the actions are on `Alt+K`.

Holding a movement key keeps moving. Hold `Ctrl+1` and only the first result opens, even if it leads to another list.
Press `Ctrl+D` once for each item you want to remove.

The search field edits like any other. Words also move and delete with `Alt` (`Alt+←`, `Alt+Backspace`), `Ctrl+W`
deletes back to a space, `Ctrl+U` clears it, and `Super+A`, `C`, `X` and `V` work.

## For each kind of result

| Result | Keys |
|---|---|
| App | `↵` open or switch to it, `Shift+↵` new window |
| Omarchy menu item | `↵` run, `Ctrl+↵` show in Omarchy’s menu |
| Calculator | `↵` copy the answer, `Ctrl+↵` paste it, `Ctrl+Shift+C` copy the question too |
| Window | `↵` go to it, `Ctrl+↵` bring it here, `Ctrl+Shift+↵` full screen, `Ctrl+D` close, `Ctrl+Shift+D` close all of that app’s |
| File | `↵` open, `Ctrl+↵` show in the file manager, `Ctrl+Shift+T` terminal there, `Ctrl+Shift+C` copy the path, `Ctrl+Alt+C` copy the file, `Ctrl+D` move to the trash |
| Quicklink | `↵` open, `Ctrl+D` delete |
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
this or the monitor scale stays out of sync, Hatchway closes and leaves your shortcuts available. Unplugging
the monitor also closes the launcher. Open it again on the remaining display. If shortcuts ever stay off
after Hatchway has closed, press Super+Esc.

Apps and Omarchy commands that already have a hotkey on your desktop show it in their row.
Hatchway updates these hints while closed. It watches for Hyprland reloads and changes to your keyboard layout,
installed apps, default browser and terminal. It also checks once just after you close it, so a binding changed
without a desktop notification shows up after the next close. It doesn’t poll while idle.
