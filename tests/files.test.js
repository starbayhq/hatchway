const test = require("node:test")
const assert = require("node:assert/strict")
const Files = require("../core/Files.js")

const HOME = "/home/me"
const file = (path, modified = 0, folder = false) => ({ path, name: path.split("/").pop(), folder, modified, size: 10 })

test("searches only the folders requested, even when the last one is removed", () => {
  assert.deepEqual(Files.searchFolders([], HOME), [])
  assert.deepEqual(Files.searchFolders(["", " ", "invalid", "~other"], HOME), [])
  assert.deepEqual(Files.searchFolders(["~", "~/One/", HOME + "/Two/", "/mnt/", "/"], HOME), [".", "./One", "./Two", "/mnt", "/"])
})

test("what was typed is text to ripgrep, not a pattern", () => {
  const [pattern, exact, literal, ...words] = Files.searchLines("Read a.b(1)[x]*$^|\\").split("\n"), last = new RegExp(pattern, "i")
  assert.ok(new RegExp(exact, "i").test("docs/read a.b(1)[x]*$^|\\.txt"))
  assert.ok(new RegExp(literal, "i").test("docs/read a.b(1)[x]*$^|\\"))
  assert.ok(!new RegExp(literal, "i").test("docs/read a.b(1)[x]*$^|\\.txt"))
  assert.ok(last.test("dir/A.b(1)[x]*$^|\\ copy") && !last.test("a.b(1)[x]*$^|\\/dir") && !last.test("dir/aXb1x"))
  assert.deepEqual(words, ["read", "a.b(1)[x]*$^|\\", ""])
})

test("a path walks folders", () => {
  assert.deepEqual(["~/Pro", "~", "/etc/", "/et", "src/main", "~user"].map((q) => { const p = Files.pathQuery(q, HOME); return p && [p.folder, p.name].join("|") }), [HOME + "|Pro", HOME + "|", "/etc|", "/|et", null, null])
  const list = [file("/a/b.txt"), file("/a/Zed", 0, true), file("/a/.hidden"), file("/a/bin", 0, true)]
  assert.deepEqual(["", "b", "."].map((q) => Files.inFolder(list, q).map((f) => f.name).join()), ["bin,Zed,b.txt", "bin,b.txt", ".hidden"])
  assert.deepEqual(Files.inFolder(list, "", true).map((f) => f.name), ["bin", "Zed", ".hidden", "b.txt"])
  const prefix = (q, hidden) => new RegExp(Files.folderLines(Files.pathQuery(q, HOME), hidden).split("\n")[2], "i")
  assert.ok(prefix("~/", true).test(".hidden"))
  assert.ok(prefix("~/").test("a.txt") && !prefix("~/").test(".hidden"))
  assert.ok(prefix("~/.B[").test(".b[1]") && !prefix("~/.B[").test("ab[1]"))
  assert.deepEqual(Files.enclosingFolder("~/Work/rep", HOME), { query: "~/", id: "file:" + HOME + "/Work" })
  assert.deepEqual(Files.enclosingFolder("/etc/", HOME), { query: "/", id: "file:/etc" })
  assert.equal(Files.enclosingFolder("/", HOME), null)
  assert.equal(Files.enclosingFolder("report", HOME), null)
})

test("a complete name beats an extra extension, a folder prefix and a different case", () => {
  const exact = file("/a/report.pdf")
  const list = [file("/a/report.pdf-backup", 3, true), file("/a/report.pdf.txt", 4), file("/a/Report.pdf", 5), exact]
  assert.deepEqual(Files.inFolder([exact, ...list], "report.pdf").map((f) => f.name),
    ["report.pdf", "Report.pdf", "report.pdf-backup", "report.pdf.txt"])
  assert.deepEqual(Files.rank(list, "report.pdf", () => 0).map((f) => f.name),
    ["report.pdf", "Report.pdf", "report.pdf.txt", "report.pdf-backup"])
})

test("cutting off a large folder keeps the same rows as sorting the full list first", () => {
  const entries = Array.from({ length: 5000 }, (_, i) => file("/a/Item" + (i * 3917 % 5000), i, i % 9 === 0))
  entries.push(file("/a/item"), file("/a/item"), file("/a/ITEM"))
  const sorted = entries.slice(0, 5000).sort((a, b) => b.folder - a.folder || a.name.toLowerCase().localeCompare(b.name.toLowerCase()))
  const all = [entries[5000], entries[5002], ...sorted]
  for (const limit of [1, 48, 49, 500]) assert.deepEqual(Files.inFolder(entries, "item", false, limit), all.slice(0, limit))
})

test("the closest name wins, then what you open, then the newest, unless it is deep in some folder", () => {
  const list = [file("/home/me/go/pkg/mod/some/library/docs/report.md", 9), file("/a/my-report.md", 9), file("/a/report-old.md", 1), file("/a/report.md", 1), file("/report/x.md", 9), file("/a/report-new.md", 5), file("/a/misreported.md", 9)]
  const names = (score) => Files.rank(list, "report", score).map((f) => f.name)
  assert.deepEqual(names(() => 0), ["report.md", "report.md", "report-new.md", "report-old.md", "my-report.md", "misreported.md", "x.md"])
  assert.equal(Files.rank(list, "report", () => 0)[0].path, "/a/report.md")
  assert.equal(names((p) => (p.endsWith("report-old.md") ? 100 : 0))[2], "report-old.md")
})

test("odd names survive stat, recently-used.xbel and file addresses", () => {
  const revision = "12:18446744073709551613:1700000000.0012345670"
  const [old] = Files.parse(`-1.0000000000\t0\tf\t${revision}\tarchive\t1.txt\n`, HOME)
  assert.equal(old.modified, -1000)
  assert.equal(old.revision, revision)
  assert.equal(old.name, "archive\t1.txt")
  assert.deepEqual(Files.parse("1700000000\t512\tf\t1:1:1\tdocs/a b.txt\n1700000000\t4096\td\t1:2:1\t/mnt/data/\nstat: oops\n\n", HOME).map((f) => [f.path, f.folder]), [["/home/me/docs/a b.txt", false], ["/mnt/data", true]])
  assert.deepEqual(Files.recentPaths(`<bookmark href="file:///home/me/a%20b%26c.txt" visited="2026-01-03T00:00:00Z">
    <bookmark href="file:///home/me/x&amp;y.txt" modified="2026-02-01T00:00:00Z" visited="1969-12-31T23:59:59Z"><bookmark href="https://example.com" visited="2026-03-01T00:00:00Z"><bookmark href="file:///bad%ZZ" visited="2026-03-01T00:00:00Z">`), ["/home/me/x&y.txt", "/home/me/a b&c.txt"])
  assert.equal(Files.fileUri("/a b/c#d?.txt"), "file:///a%20b/c%23d%3F.txt")
})

test("a local address names just one file and decodes it once", () => {
  const path = "/docs/20%20 #1?.md"
  assert.equal(Files.localPath(Files.fileUri(path)), path)
  assert.equal(Files.localPath("file://localhost/docs/home"), "/docs/home")
  const invalid = ["file://remote/mnt", "file:///bad%ZZ", "file:///a%00/b", "file:///a%0a/b", "file:///a%0d/b",
    "file:///dir%2Ffile", "file:///a?query", "file:///a#section"]
  assert.deepEqual(invalid.filter(Files.localPath), [])
  assert.deepEqual(Files.recentPaths(invalid.map((uri) => `<bookmark href="${uri}"/>`).join("")), [])
})
