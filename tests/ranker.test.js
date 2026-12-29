const test = require("node:test")
const assert = require("node:assert/strict")
const M = require("../core/Matcher.js")
const R = require("../core/Ranker.js")

const NOW = 1_800_000_000_000
const DAY_MS = 86_400_000
const rank = (items, query) => R.rank(items, query, { nowMs: NOW, hits: M.hits(items, query) }).map((c) => c.title)
const app = (title, extra = {}) => ({ id: title, type: "application", title, ...extra })

test("discarding a search index releases the old titles", () => {
  const rows = [app("Editor")]
  assert.ok(M.hits(rows, "edit").Editor)
  M.forget(rows)
  rows[0].title = "Writer"
  assert.equal(M.hits(rows, "edit").Editor, undefined)
  assert.ok(M.hits(rows, "write").Editor)
})

test("one-off window and settings lists score like reusable lists, even after a title changes", () => {
  const rows = [app("Text Editor", { keywords: ["write"] }), app("Firefox", { subtitle: "Browser" })]
  for (const query of ["edit", "write", "text editor", "fierfox", "browser"])
    assert.deepEqual(M.hits(rows, query, true), M.hits(rows, query))
  rows[0].title = "New Window"
  assert.deepEqual(M.hits(rows, "window", true), M.hits(rows.slice(), "window"))
})

test("query 'fir' over a realistic app list", () => {
  const apps = ["Firefox", "Files", "Fire Dragon", "Chromium", "Signal", "LibreOffice Writer", "Alacritty", "Font Viewer"].map((t) => app(t))
  assert.deepEqual(rank(apps, "fir"), ["Firefox", "Fire Dragon"])
  apps[2].frecency = 101
  assert.deepEqual(rank(apps, "fir"), ["Fire Dragon", "Firefox"])
})

test("aliases: exact beats everything, prefix beats a better title", () => {
  assert.equal(R.aliasMatch("ff", "ff"), "exact")
  assert.equal(R.aliasMatch("ffx", "ff"), "prefix")
  assert.equal(R.aliasMatch("f", "ff"), "unmatched")
  const items = [
    app("Firefox", { alias: "ff" }),
    { id: "c", type: "command", title: "ff", frecency: 500 },
    app("Fluffy")
  ]
  assert.equal(rank(items, "ff")[0], "Firefox")
  const prefix = [app("Fluffy Forest"), { id: "x", type: "command", title: "Xylophone", alias: "flu" }]
  assert.deepEqual(rank(prefix, "fl"), ["Xylophone", "Fluffy Forest"])
})

test("search terms: exact beats a stronger title, expires after 17 days", () => {
  const terms = [{ term: "browser", at: NOW - DAY_MS }]
  const match = (query, frecency = 101, openedAt = NOW - DAY_MS) => R.searchTermMatch(terms, query, frecency, openedAt, NOW)
  assert.deepEqual(["browser", "brow", "browsers!", "browser1234"].map((q) => match(q)), [30, 20, 12, 0])
  assert.deepEqual([match("browser", 1), match("browser", 101, NOW - 18 * DAY_MS)], [0, 0])

  const items = [
    app("Firefox", { keywords: ["web browser"], frecency: 101, openedAt: NOW - DAY_MS, searchTerms: [{ term: "web" }] }),
    app("Web Builder")
  ]
  assert.deepEqual(rank(items, "web"), ["Firefox", "Web Builder"])
  items[0].openedAt = NOW - 18 * DAY_MS
  assert.deepEqual(rank(items, "web"), ["Web Builder", "Firefox"])
})

test("going on after a text you opened something for keeps it on top for a while", () => {
  const kitty = app("Kitty", { keywords: ["terminal"], frecency: 50, openedAt: NOW - DAY_MS, searchTerms: [{ term: "t" }] })
  assert.deepEqual(rank([app("Termius"), kitty], "term"), ["Kitty", "Termius"])
  assert.deepEqual(rank([app("Tetris"), kitty], "tetr"), ["Tetris"], "but not when it no longer matches")
})

test("what you use goes before a better match that you don't, up to a point", () => {
  const first = (query, ...items) => rank(items, query)[0], menu = (title, extra) => ({ id: title, type: "command", title, place: "Setup", ...extra })
  const used = { frecency: 101 }
  assert.equal(first("code", app("Codex"), app("Visual Studio Code", used)), "Visual Studio Code")
  assert.equal(first("code", app("Codex"), app("Visual Studio Code", { frecency: 40 })), "Codex", "not lately")
  assert.equal(first("code", app("Code"), app("Visual Studio Code", used)), "Code", "the whole name")
  assert.equal(first("cale", menu("Calendar"), app("Tailscale", used)), "Calendar", "the middle of a word")
  assert.equal(first("dock", app("Docker"), menu("Dock Visibility", used)), "Docker", "Omarchy's menu stays after the apps")
  assert.equal(first("dock", menu("Docker"), menu("Hide Dock", used)), "Hide Dock")
})

test("without a query: what you use, then what has an alias, then apps, by name", () => {
  const items = [
    { id: "1", type: "command", title: "Zeta" }, app("Beta"), app("Alpha"),
    { id: "4", type: "command", title: "Gamma", alias: "g" }, { id: "7", type: "quicklink", title: "Hot", frecency: 300 }
  ]
  assert.deepEqual(rank(items, ""), ["Hot", "Gamma", "Alpha", "Beta", "Zeta"])
})

test("exact titles win over fuzzy ones in a bucket", () => {
  const items = [app("Code Editor"), { id: "c", type: "command", title: "Code" }]
  assert.deepEqual(rank(items, "code"), ["Code", "Code Editor"])
})

test("a title matches by its words, inside them, with other spaces and by the starts of its words", () => {
  const items = ["Google Chrome", "Wi-Fi", "Firefox", "Search Files", "Visual Studio Code"].map((t) => app(t))
  for (const [query, expected] of [["chrome", "Google Chrome"], ["googlechr", "Google Chrome"], ["gc", "Google Chrome"], ["gchr", "Google Chrome"], ["vscode", "Visual Studio Code"],
    ["wifi", "Wi-Fi"], ["fire fox", "Firefox"], ["fox", "Firefox"], ["files search", "Search Files"]])
    assert.deepEqual(rank(items, query), [expected], query)
})

test("a cold word index keeps inside matches, joined names and swapped initials", () => {
  for (const query of ["ire", "ifrefox", "firefox", "fx"]) {
    const rows = [app("Firefox")]
    const cold = M.hits(rows, query)
    M.hits(rows, "fref")
    assert.deepEqual(M.hits(rows, query), cold)
    assert.ok(cold.Firefox, query)
  }
  assert.deepEqual(rank([app("-Wi-Fi")], "wifi"), ["-Wi-Fi"])
})

test("capital and lowercase sharp S have the same spelling in search", () => {
  for (const title of ["Straße", "STRAẞE"])
    for (const query of ["straße", "STRAẞE", "strasse"]) assert.deepEqual(rank([app(title)], query), [title])
})

test("a prefix ending in Greek sigma keeps matching as the word grows", () => {
  const rows = [app("Σύστημα"), app("ΚΟΣΜΟΣ"), app("Εφαρμογές")]
  for (const [a, b] of [["ΣΥΣ", "συσ"], ["κόσμος", "ΚΟΣΜΟΣ"], ["εφαρμογεσ", "ΕΦΑΡΜΟΓΕΣ"]]) {
    assert.deepEqual(M.hits(rows, a), M.hits(rows, b))
    assert.ok(rank(rows, a).length)
  }
})

test("pasted spaces and hyphens match the same names, keywords and initials", () => {
  const rows = [app("text\u202feditor"), app("Wi-Fi"), app("wi‑fi"), app("Firefox", { keywords: ["web browser"] })]
  for (const [a, b] of [["text editor", "text\u00a0editor"], ["text editor", "text\teditor"], ["wi-fi", "wi‑fi"], ["wi-fi", "wi‐fi"], ["web browser", "web\u2009browser"]]) {
    assert.deepEqual(M.hits(rows, a), M.hits(rows, b), b)
    assert.ok(rank(rows, b).length)
  }
  assert.deepEqual(rank([app("general"), app("gtk\u00a0editor")], "ge"), ["general", "gtk\u00a0editor"])
  assert.deepEqual(Object.keys(M.hits(rows, "wifi")), ["Wi-Fi", "wi‑fi"])
})

test("a guess shows only when nothing matches clearly", () => {
  const items = [app("Files"), app("Firmware"), app("Editor", { keywords: ["files"] }), app("Zed", { disabled: true })]
  assert.deepEqual(rank(items, "fi"), ["Files", "Firmware"], "two letters are too few for a keyword")
  assert.deepEqual([rank(items, "fwre"), rank(items, "flies"), rank(items, "zed")], [["Firmware"], ["Files", "Editor"], ["Zed"]])
  assert.deepEqual([rank([app("Toggle Laptop Display")], "today"), rank([app("Rounded Corners")], "sound")], [[], []], "some letters are not enough")
})

test("a typo can swap the first letter but cannot omit it", () => {
  const items = [app("Firefox"), app("Mail", { keywords: ["firefox"] })]
  assert.deepEqual(rank(items, "ifrefox"), ["Firefox", "Mail"])
  assert.deepEqual(rank(items, "zirefox"), [])
})

test("a query can span a title, subtitle and keywords, but a menu path alone is never enough", () => {
  const items = [app("Reader", { subtitle: "Book Viewer", keywords: ["library"] }),
    { id: "install.reader", title: "Reader", place: "Install › Tools", subtitle: "Install › Tools", keywords: ["library"] }]
  const matched = (query) => Object.keys(M.hits(items, query))
  assert.deepEqual(matched("library book read"), ["Reader"])
  assert.deepEqual(matched("install tools"), [])
  assert.deepEqual(matched("install \u0301"), [], "a lone accent is not a second word")
  assert.deepEqual(matched("\u0301 install"), [])
  assert.deepEqual(matched("install library"), ["install.reader"])
})

test("long queries still allow legitimate typos and repeated word starts", () => {
  const items = [app("Firefox"), app("Git"), app("Terminal")]
  assert.deepEqual(rank(items, "firefoxx"), ["Firefox"])
  assert.deepEqual(rank(items, "terminalll"), ["Terminal"])
  assert.deepEqual(rank(items, "git ".repeat(250)), ["Git"])
  assert.deepEqual(rank(items, "git ".repeat(250) + "fox"), [])
  assert.deepEqual(rank(items, "f".repeat(1500)), [])
})

test("only a second word needs the menu path, including after a single-word search", () => {
  let reads = 0
  const rows = [
    { id: "install", title: "Éditeur", place: "Setup › Outils", get subtitle() { reads++; return this.place }, keywords: ["écrire"] },
    app("mytool", { subtitle: "MyTool" })
  ]
  const matches = query => Object.keys(M.hits(rows, query))
  assert.deepEqual(matches("e"), ["install"])
  assert.deepEqual(matches("outils"), [])
  assert.equal(reads, 0)
  assert.deepEqual(matches("outils ecrire"), ["install"])
  assert.deepEqual(matches("setup outils"), [])
  assert.deepEqual(matches("my tool"), ["mytool"])
  assert.deepEqual(matches("outils"), [])
  assert.equal(reads, 1)
})

test("a menu's name only narrows down what is in it, and an app goes before the entries about it", () => {
  const entry = (title, place) => ({ id: place + title, type: "command", title, subtitle: place, place })
  const items = [entry("Chrome", "Install › Browser"), entry("DNS", "Setup › Network"), entry("Setup", ""), app("Google Chrome")]
  assert.deepEqual(rank(items, "chrome"), ["Google Chrome", "Chrome"])
  assert.deepEqual([rank(items, "setup"), rank(items, "setup dns"), rank(items, "browser")], [["Setup"], ["DNS"], []])
  assert.deepEqual([rank(items, "chr"), rank(items, "chorme")], [["Google Chrome", "Chrome"], ["Google Chrome", "Chrome"]], "nor does a menu item win a guess")
  assert.deepEqual([rank([entry("Muse", "Install › AI")], "mute"), rank([entry("Sudoless Docker", "Setup")], "sss"), rank([entry("Screenshot", "Capture")], "screenshto")],
    [[], [], ["Screenshot"]], "a guess at one needs a typo in a longer word")
  assert.equal(rank([entry("VSCode", "Setup › Editor"), app("Visual Studio Code")], "vscode")[0], "Visual Studio Code")
})
