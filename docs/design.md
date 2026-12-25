# Design

Why Hatchway works the way it does. [AGENTS.md](../AGENTS.md) is about working on the code.

## Inside Omarchy’s shell

Omarchy’s bar, menus and notifications run in one process, `omarchy-shell`, and each is a plugin there. Hatchway is one
more. It needs nothing that Omarchy doesn’t already install, it takes its colors and font from your theme as that
changes, and a key reaches it without starting a program.

Its window is there from the start, transparent and without the keyboard, so opening it only means showing it.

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

Results arrive a few milliseconds after a letter. `↵` in between is answered on the spot, so it never opens the result
of the letter before.

## Files without an index

Search Files lists every name with `fd` when you open it and searches that list with `rg`. Even for a large home folder
that takes a fraction of a second. So there is no index to build, watch or repair, and all that stays on disk is which
files you opened there, for the recent ones and the order of results. Each is forgotten once it no longer counts, about
two months after you last opened it, or three if you opened it often. What it can’t do is search inside files.

## What it stores

Your history and settings are JSON files in `~/.local/share/hatchway` and `~/.config/hatchway`, one for each kind, that
only you can read. Writes are atomic. A file that Hatchway can’t read, or that a newer version wrote, is left as it is.
Nothing is encrypted: Omarchy encrypts the whole disk by default, and a key beside the files would add little.

Other users of a computer can see every program’s arguments. That is why what you type or copy goes to other programs on
stdin, through a private file or over the shell’s socket. [Settings](settings.md#privacy) lists the exceptions.

## Its own calculator

The calculator is plain JavaScript, so it answers as you type, reads questions such as `3 days from now` and
`$30 + 20%`, and starts no program for it. It stays quiet unless the text can only be a calculation, because its answer takes
`↵`. Exchange rates come from [Frankfurter](https://frankfurter.dev/), which combines those of many central banks.
The request is always the same.
