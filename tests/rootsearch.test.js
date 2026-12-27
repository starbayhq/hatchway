const test = require("node:test")
const assert = require("node:assert/strict")
const Matcher = require("../core/Matcher.js")
const Ranker = require("../core/Ranker.js")
const Frecency = require("../core/Frecency.js")
const Apps = require("../core/Apps.js")
const Menu = require("../core/OmarchyMenu.js")
const RS = require("../core/RootSearch.js")

test("an argument named like an inherited property still needs a value", () => {
  const defs = [{ name: "constructor", required: true }]
  assert.equal(RS.missingArgument(defs, {}), 0)
  assert.equal(RS.missingArgument(defs, { constructor: "thing" }), -1)
})

const deps = { Matcher, Ranker, Frecency }
const NOW = Date.UTC(2026, 9, 19, 12)
const menu = (items) => Menu.candidates(Menu.buildTree(Menu.parse(JSON.stringify(items)).items, []))
const candidates = [["firefox", "Firefox", "Web Browser"], ["chromium", "Chromium", "Web Browser"], ["signal-desktop", "Signal", ""]].map(([id, name, genericName]) => Apps.appCandidate({ id, name, genericName, keywords: [], icon: id }))
  .concat(menu({
    trigger: { label: "Trigger" }, "trigger.toggle": { label: "Toggle" }, "trigger.toggle.nightlight": { label: "Nightlight", action: "toggle" },
    system: { label: "System" }, "system.lock": { label: "Lock", action: "lock" }
  }),
    RS.command({ id: "builtin:settings", title: "Settings" }), RS.command({ id: "builtin:create-snippet", title: "Create Snippet", browsable: false }))
const ctx = (extra) => ({ commands: {}, frecency: {}, nowMs: NOW, ...extra })
const shown = (sections) => Object.fromEntries(sections.map((s) => [s.id, s.rows.map((r) => r.title)]))
const muse = menu({ install: { label: "Install" }, "install.ai": { label: "AI" }, "install.ai.muse": { label: "Muse", action: "install" } }).pop()
const root = (query, extra) => shown(RS.rootSections(candidates, query, ctx(extra), deps))

test("your alias, then what you opened for the same text, comes first", () => {
  assert.equal(root("fir").results[0], "Firefox")
  assert.equal(root("fir", { commands: { "app:chromium": { alias: "fir" } } }).results[0], "Chromium")
  assert.equal(root("fir", { commands: { "app:chromium": { alias: "firs" } } }).results[0], "Chromium", "also while typing it")
  assert.deepEqual(root("web").results, ["Firefox", "Chromium"])
  assert.deepEqual(root("web", { frecency: { "app:chromium": Frecency.recordVisit(null, NOW - 1000, "web") } }).results, ["Chromium", "Firefox"])
})

test("Applications skips indexing commands until the filter changes, including aliases", () => {
  let reads = 0
  const command = { id: "cmd", type: "command", title: "Open Document", get keywords() { reads++; return ["browse"] } }
  const list = [candidates[0], command, candidates[1]]
  const commands = { cmd: { alias: "fir" }, "app:chromium": { alias: "files" } }
  const find = (filter, query) => shown(RS.rootSections(list, query, ctx({ filter, commands }), deps)).results
  assert.deepEqual(find("applications", "fir"), ["Firefox"])
  assert.equal(reads, 0)
  assert.equal(find("commands", "files"), undefined)
  assert.deepEqual(find("all", "browse"), ["Open Document", "Firefox", "Chromium"])
  assert.deepEqual(find("applications", "files"), ["Chromium"])
  assert.deepEqual(find("commands", "fir"), ["Open Document"])
})

test("without text: favorites, what you use, commands and apps, each once", () => {
  const extra = { commands: { "omarchy:system.lock": { favoriteOrder: 0 }, "app:chromium": { enabled: false } }, frecency: { "app:signal-desktop": Frecency.recordVisit(null, NOW - 1000, "") } }
  assert.deepEqual(root("", extra), { favorites: ["Lock"], suggestions: ["Signal"], commands: ["Settings"], omarchy: ["Trigger", "System"], apps: ["Firefox"] },
    "deeper menu items and seldom used commands wait for a search")
  assert.deepEqual(Object.keys(root("", { filter: "applications" })), ["apps"])
  assert.deepEqual(root("", { filter: "commands" }).commands, ["Create Snippet", "Settings"], "the filter lists all commands")
  assert.ok(!(root("chromium", extra).results || []).includes("Chromium"), "a disabled app isn't found either")
})

test("what a feature makes of the text goes above the results, its searches below; a filter hides both", () => {
  const extra = { instant: [{ id: "calculator", title: "Calculator", rows: [{ title: "4" }] }], fallbacks: [{ title: "Search Google" }] }
  assert.deepEqual(Object.keys(root("lock", extra)), ["calculator", "results", "fallback-commands"])
  assert.deepEqual(Object.keys(root("zzzz", { fallbacks: extra.fallbacks })), ["fallback-commands"])
  assert.deepEqual(Object.keys(root("lock", { ...extra, filter: "commands" })), ["results"])
})

test("a guess at something in Omarchy's menu that acts at once is never under ↵", () => {
  const search = (extra) => Object.keys(shown(RS.rootSections([muse], "mouse", ctx(extra), deps)))
  const google = { fallbacks: [{ title: "Search Google" }] }
  assert.deepEqual([search(google), search({}), search({ filter: "commands" })], [["fallback-commands", "guesses"], [], []])
  const draft = { title: "Add to Logbook", manual: true }
  assert.deepEqual(search({ fallbacks: [draft] }), ["fallback-commands"])
  assert.deepEqual(search({ fallbacks: [...google.fallbacks, draft] }), search(google))
  // Not even once you have picked it there.
  const frecency = { [muse.id]: Frecency.recordVisit(null, ctx().nowMs, "mouse") }
  assert.deepEqual(search({ ...google, frecency }), ["fallback-commands", "guesses"])
  assert.deepEqual(RS.submenuSections([muse], "install", "mouse", ctx(), deps), [])
})

test("a submenu lists its children, and searches all below them", () => {
  const submenu = (query) => shown(RS.submenuSections(candidates, "trigger", query, ctx(), deps))
  assert.deepEqual([submenu(""), submenu("night")], [{ menu: ["Toggle"] }, { results: ["Nightlight"] }])
})

test("browsing and searching a submenu follow its declared parents even when the ids say otherwise", () => {
  const items = menu({
    tools: { label: "Tools" }, system: { label: "System" },
    "tools.audio": { label: "Audio", parent: "system", action: "audio" },
    personal: { label: "Personal", parent: "tools" }, "my.notes": { label: "Notes", parent: "personal", action: "notes" }
  })
  const submenu = (id, query = "") => shown(RS.submenuSections(items, id, query, ctx(), deps))
  assert.deepEqual(submenu("tools"), { menu: ["Personal"] })
  assert.deepEqual(submenu("system"), { menu: ["Audio"] })
  assert.deepEqual(submenu("tools", "notes"), { results: ["Notes"] })
  assert.deepEqual(submenu("tools", "audio"), {})
})

test("a day ago goes by the calendar, as the lists are split", () => {
  const at = (day, hour) => new Date(2026, 11, day, hour).getTime()
  assert.deepEqual([at(24, 23), at(24, 3), at(23, 23), at(22, 1)].map((ms) => RS.relativeTime(ms, at(25, 4))), ["5 h ago", "Yesterday", "2 days ago", "3 days ago"])
})

test("favorites keep their order as they are added, moved and removed", () => {
  const commands = { a: { favoriteOrder: 0 }, b: { favoriteOrder: 1 }, c: {} }
  assert.deepEqual(RS.reorderFavorites(commands, "c", "favorite-add"), { a: 0, b: 1, c: 2 })
  assert.deepEqual(RS.reorderFavorites(commands, "b", "favorite-up"), { b: 0, a: 1 })
  assert.deepEqual(RS.reorderFavorites(commands, "a", "favorite-remove"), { a: null, b: 0 })
})
