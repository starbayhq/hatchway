# Design

Why Hatchway works the way it does. [AGENTS.md](../AGENTS.md) is about working on the code.

## Inside Omarchy’s shell

Omarchy’s bar, menus and notifications run in one process, `omarchy-shell`, and each is a plugin there. Hatchway is one
more. It needs nothing that Omarchy doesn’t already install, it takes its colors and font from your theme as that
changes, and a key reaches it without starting a program.

Its window stays mapped, transparent and without the keyboard while hidden. It needs only enough space
for the card until you open it. Then it covers the monitor so a click anywhere outside the card closes it.
It shrinks after giving back the keyboard. An immediate reopen can reuse the full window.
Hatchway checks Omarchy’s menu again on each opening. If the answers are the same, it can reuse the list it drew
before you opened it. A new clipboard entry leaves that list alone too.

The first hidden draw needs only enough height for the header, the first rows and the footer.
It prepares the list and one color glyph. The first emoji lookup or visit to the
picker loads the full catalog. The grid draws symbols and looks up the title of the selected tile.
If Hatchway stays hidden through the draw, it asks Qt to collect temporary
objects once. Opening early cancels the rest of that work.

The card waits for the monitor’s size and scale so the first frame is sharp. Hyprland’s shortcuts stay available
until the card is visible and has the keyboard. If either takes more than half a second, Hatchway closes.

## Finding things

One matcher (`core/Matcher.js`) serves the search, the Omarchy menu, emoji, windows and settings. From best to worst it
knows the whole text, its beginning, a word, the starts of words (`gcal`), the inside of a word, some letters of a word
(`nvim`) and typos. `core/Ranker.js` then puts what matches in order: your alias, what you opened for the same text
before, how well it matches, and what you use most. Each use counts half as much after ten days. What you used lately
gets a head start: `code` finds the Visual Studio Code you use before a Codex you never open, though only that one starts with it.

Omarchy’s menu alone has almost 500 items, so most of the work is leaving things out:

- At most 20 results show. From three letters on there are usually three.
- Keywords and subtitles match by whole words, and letters scattered over several words match nothing.
- Guesses, such as typos and loose letters, show only when nothing matches clearly.
- A guess at an Omarchy command that acts at once is never under `↵`. It comes last, as “Did you mean…”. `mouse` must
  not install Muse.

The matcher prepares search text as it needs it. It waits for a second word before searching menu paths.
Starting in Applications skips the menu and other commands.
Switching to All fills in the missing entries, and replacing the list discards its old index. The
[performance tests](performance.md) check both paths over repeated openings.

Root results update as you type. If a file search is still running, `↵` waits for that search. Typing again,
clicking or leaving the view cancels the pending action.

## Files without an index

Search Files lists every name with `fd` when you open it and searches that list with `rg`. Closing Hatchway removes the
temporary list after any scan in progress finishes. Even for a large home folder a scan takes a fraction of a second.
So there is no index to build, watch or repair, and all that stays on disk is which
files you opened there, for the recent ones and the order of results. Each is forgotten once it no longer counts, about
two months after you last opened it, or three if you opened it often. What it can’t do is search inside files.

## What it stores

Your history and settings are JSON files in `~/.local/share/hatchway` and `~/.config/hatchway`, one for each kind, that
only you can read. Writes are atomic. A file that Hatchway can’t read, or that a newer version wrote, is left as it is.
If a list or one of its entries has the wrong format, Hatchway keeps the last usable copy in memory, or starts
that list empty. The same applies to duplicate IDs within snippets, quicklinks, Calculator History or
Clipboard History, since deleting one entry could otherwise remove both. Once you repair the file, saving resumes.
Nothing is encrypted: Omarchy encrypts the whole disk by default, and a key beside the files would add little.

Other users of a computer can see every program’s arguments. That is why what you type or copy goes to other programs on
stdin, through a private file or over the shell’s socket. [Settings](settings.md#privacy) lists the exceptions.

Add to Logbook uses the same private page as web searches. The browser posts the text to Logbook’s share
handler as a draft and handles sign-in. Hatchway needs no access to the notebook. Only an explicit choice
opens a draft, even when every other destination is off. Clipboard History uses the same handoff.
The optional connection check reads the server’s public sharing settings only on request.

## Its own calculator

The calculator is plain JavaScript, so it answers as you type, reads questions such as `3 days from now` and
`$30 + 20%`, and starts no program for it. It stays quiet unless the text can only be a calculation, because its answer takes
`↵`. Exchange rates come from [Frankfurter](https://frankfurter.dev/), which combines those of many central banks.
The request is always the same.
