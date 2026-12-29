# Script commands

Every executable script in `~/.config/hatchway/script-commands/` becomes a command, with the same headers as
[Raycast’s Script Commands](https://github.com/raycast/script-commands):

```bash
#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Switch Display
# @raycast.mode silent
# @raycast.icon 🖥️
# @raycast.argument1 { "type": "dropdown", "placeholder": "Input", "data": [{"title": "Mac mini", "value": "x0091"}, {"title": "MacBook Pro", "value": "x00d0"}] }

monitor-input-cycle "$1" && echo "Switching display"
```

- Up to three arguments (`text`, `password` or `dropdown`) show as fields next to the search. `Tab` moves into them, and
  `←`/`→` choose from a dropdown. Each argument keeps its number. If only `argument2` is defined, `$1` is empty
  and `$2` holds the answer.
- Hatchway checks the headers each time you open it. If you press `↵` during that check, your answers stay
  in place and you can try again. If the command changed while you were typing, press `Esc` to leave the
  field and review the updated result. The replacement starts with empty fields.
- `compact` shows the last line the script prints in the footer, `silent` the same after closing the launcher.
- `inline` shows the first line beside the title and renews it every `refreshTime` (such as `5m`) while Hatchway is open.
  Automatic refresh waits for Hatchway to reread the script headers on opening. Press `↵` to refresh it yourself.
  If an earlier run finishes later, the newer result stays.
- `fullOutput` shows everything as it arrives. `↵` copies it, `Ctrl+S` stops the script and `Ctrl+R` runs it again.
  Run Again checks the script header before reusing your answers. If the header changed, find the script again
  in search. Going back stops a running script. Closing Hatchway lets it finish.
- `needsConfirmation` asks first, and `currentDirectoryPath` sets the folder the script runs in.
- Scripts need `chmod +x` and a `#!` line. New ones show up the next time you open Hatchway. A malformed argument
  header skips just that script.

**Create Script Command** writes one to start from and opens it in your editor.

Only add scripts you trust. Inline scripts run automatically. Arguments, including those from password fields,
are visible in the process list while the script runs.
