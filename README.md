<h1 align="center">
  <img src="branding/cover.svg" width="100%" alt="Hatchway for Deck. Your launcher. Everything within reach. Beside the words, the sun rises behind an open deck hatch with the cover raised on the right.">
</h1>

<p align="center">
  <a href="#try-it">Try it</a> &nbsp; ✦ &nbsp;
  <a href="#things-to-type">Things to type</a> &nbsp; ✦ &nbsp;
  <a href="#make-it-yours">Make it yours</a> &nbsp; ✦ &nbsp;
  <a href="#what-leaves-your-computer">What leaves your computer</a> &nbsp; ✦ &nbsp;
  <a href="#guides">Guides</a>
</p>

<p align="center">
  <em>What was it you copied an hour ago?</em>
</p>

**Hatchway for Deck** still has it. It is the optional launcher for
[Deck](https://deck.starbayhq.com/): press a key, type a few letters and press
`↵` to paste something you copied earlier, open an app, find a file, do a sum or
run anything in the Omarchy menu. If the app is already open, you go to its
window.

It runs inside [Omarchy](https://omarchy.org/)’s own shell and follows your
theme. It learns what you pick: type `ff`, choose Firefox, and `ff` keeps
meaning Firefox. Your history and settings are in files on your computer.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="preview.png">
  <img src="docs/screenshots/launcher-day.png" width="100%" alt="Hatchway with an empty search field. Below it are three favorite apps, two suggestions and the start of the commands.">
</picture>

<p align="center">
  <sub>Hatchway in Starship Dawn or Starship Day, with example apps. This page shows the one that matches your GitHub theme.</sub>
</p>

## Try it

You need Omarchy 4, and nothing else.

```sh
omarchy plugin add https://github.com/starbayhq/hatchway --enable
~/.config/omarchy/plugins/starbay.hatchway/bin/hatchway install
hatchway setup hyprland
```

1. Run these in a terminal. The first gets Hatchway, the second adds the `hatchway` command and the third binds the key. Omarchy asks before it adds a plugin, and the third says what it will change and asks too.
2. Press <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>Space</kbd>. Omarchy keeps <kbd>Super</kbd> <kbd>Space</kbd> for its own menu.
3. Type `days until christmas`. `↵` copies the answer.
4. Press <kbd>Ctrl</kbd> <kbd>K</kbd> on any result to see what else you can do with it.

<details>
<summary>Use another key</summary>

Edit `~/.config/hypr/hatchway.lua`. Setup never overwrites it.
[What setup changes](docs/setup.md)

</details>

<details>
<summary>Update it</summary>

```sh
omarchy plugin update starbay.hatchway
omarchy restart shell
```

</details>

<details>
<summary>Remove it</summary>

```sh
hatchway uninstall
```

Your history and settings stay on disk. [What to delete](docs/setup.md#remove)

</details>

## Things to type

| Type this | What happens |
| --- | --- |
| `gc` | Google Chrome is on top, by the starts of its words. `↵` opens it, or goes to its window. |
| `lock` | `↵` locks the screen. Everything in the Omarchy menu is in the same search. |
| `install zed` | You skip two menus and install Zed. |
| `100 usd in eur` | You see the answer as you type. So you do for `3pm london to nyc` and `16px to rem`. |
| `github.com/omarchy` | `↵` opens it in your browser. |
| `clipboard`, then `↵` | You see what you copied this week, with the app it came from. `↵` pastes an entry into the window you were in. |
| `search files`, then `↵` and `proj readme` | You find `~/Projects/hatchway/README.md`, with a preview. |
| `windows`, then `↵` twice | You go back to the window you used before this one. |
| `emoji`, then `↵` and `lol` | You find 😂. `↵` pastes it. |

At most 20 results show, and usually only a few. When nothing fits, your text
can go to Google, DuckDuckGo or a search of your own.
[Everything Hatchway can do →](docs/using-hatchway.md)

## Make it yours

- **Give an app or a command an alias**, or make it a favorite, with <kbd>Ctrl</kbd> <kbd>K</kbd>.
- **Add a quicklink**, such as `https://docs.rs/releases/search?query={crate}`. Hatchway asks for the word in braces when you open it.
- **Save text you use a lot** as a snippet. It can fill in the date, your clipboard or a name it asks for.
- **Turn a script into a command** by putting it in a folder. [Script Commands](docs/script-commands.md) use the same headers as Raycast’s.
- **Open a part directly**, such as Clipboard History, with [a key of its own](docs/keyboard.md#keys-of-your-own).

The rest is in the launcher too: <kbd>Ctrl</kbd> <kbd>,</kbd> opens the
[settings](docs/settings.md).

## What leaves your computer

Hatchway has no account, no telemetry and no AI features. When you open it
and its exchange rates are more than 12 hours old, it checks
[Frankfurter](https://frankfurter.dev/). The request holds nothing you typed.
You can turn off Exchange Rates in Settings.

Web searches and web addresses go to your browser when you open them.
If you enable Logbook, your browser sends the text you choose as a draft.
Checking the connection requests only the server’s public web app manifest.
Other quicklinks go to the app that handles the file or link. Script
commands receive the arguments you enter and can use the network.

It records what you copy from the moment you install it, and keeps it for a
week. Copies that password managers mark as secret are left out. The history is
readable only by you, but not encrypted. You can leave out more apps, or turn
it off. [More about privacy →](docs/settings.md#privacy)

## Guides

| Guide | Read it to |
| --- | --- |
| [Setup](docs/setup.md) | Install and remove Hatchway, and see what it changes |
| [Using Hatchway](docs/using-hatchway.md) | Learn the search, calculator, clipboard, files, windows, quicklinks and snippets |
| [Keyboard](docs/keyboard.md) | Look up every key, or give a part of Hatchway its own |
| [Script commands](docs/script-commands.md) | Turn your scripts into commands |
| [Settings](docs/settings.md) | Edit the settings file, use the command line and read about privacy |
| [Design](docs/design.md) | See why it works this way |
| [Performance and release checks](docs/performance.md) | Compare the menus, profile memory and check for regressions before a release |
| [Development](AGENTS.md) | Run the tests, find your way in the code and add a feature |

## Part of Starbay

Hatchway is part of [**Deck**](https://deck.starbayhq.com/), a personal Linux
workstation built on Omarchy. Deck installs it turned off, and
`./enable.sh hatchway` in the Deck folder turns it on.

[Starbay](https://www.starbayhq.com/) is a home for independent, open-source
projects for personal computing, developer productivity and AI. Its other
projects are [**Outpost**](https://outpost.starbayhq.com/), your always-on
server, [**Pilot**](https://pilot.starbayhq.com/), your AI agent, and
[**Logbook**](https://logbook.starbayhq.com/), your notebook.

## Credits and license

The search is ported from [Flea](https://github.com/thisisgm/flea), which has
[its own MIT license](THIRD-PARTY.md), and the emoji names and keywords come from Unicode. How
Hatchway behaves follows Raycast for
Mac. It contains none of Raycast’s code or assets, never contacts its servers
and isn’t affiliated with or endorsed by Raycast.

Hatchway is available under the [MIT License](LICENSE). It doesn’t cover the
Starbay and Hatchway names and logos.

Ready? [Try it ↑](#try-it)
