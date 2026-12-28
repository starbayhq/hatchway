# Setup

You need Omarchy 4 (Hyprland 0.56 or later). Everything else Hatchway uses comes with it.

```sh
omarchy plugin add https://github.com/starbayhq/hatchway --enable     # get it and turn it on
~/.config/omarchy/plugins/starbay.hatchway/bin/hatchway install       # put the hatchway command into ~/.local/bin
hatchway setup hyprland                                               # bind Ctrl+Alt+Space
hatchway doctor                                                       # check that everything is in place
```

Press **Ctrl+Alt+Space**. Omarchy keeps Super+Space for its own menu. If `~/.local/bin/hatchway` is already something of
your own, it stays, and the install says how to run this one.

`hatchway setup hyprland` says what it will change and asks first. It writes `~/.config/hypr/hatchway.lua` and
adds one `require("hypr.hatchway")` line to `~/.config/hypr/hyprland.lua`. Its layer rule keeps Hatchway
in place when it opens and leaves other desktop animations alone.

To use another key, edit `hatchway.lua`. Setup never overwrites it. Run `hatchway setup hyprland --print`
to see the file without changing anything.

## Update

```sh
omarchy plugin update starbay.hatchway
omarchy restart shell
```

Until the restart the old version keeps running. If you update all plugins at once, a notification reminds you, and a
click on it restarts the shell. Run `hatchway doctor` to check which version is running. If it differs from the
installed version, the command shows both versions and tells you how to load the installed one.

## Remove

```sh
hatchway uninstall      # removes the plugin and the command, and asks to remove hatchway.lua
```

Cancelling Omarchy’s removal prompt keeps the command and hotkey in place. If something in your Hyprland config
still loads `hatchway.lua`, the file stays and the command says where. Hatchway also keeps the file if it
can’t read part of the Lua configuration.

Remove any [hotkeys](keyboard.md#keys-of-your-own) you added yourself. Your data stays until you delete `~/.config/hatchway`,
`~/.local/share/hatchway` and `~/.cache/hatchway`.

## From a checkout

To work on Hatchway, clone the repository anywhere and run `bin/hatchway install` in it. That links the checkout into
Omarchy's shell, so keep it in place. `hatchway reload` picks up your edits.

If a reload fails, the previous copy may still answer. Run `hatchway doctor` to see which copy is running
and check for QML errors. Fix the errors and retry `hatchway reload`. It removes the older links once
the new copy answers. [More for developers](../AGENTS.md)
