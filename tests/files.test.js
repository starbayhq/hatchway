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
  const [pattern, exact, ...words] = Files.searchLines("Read a.b(1)[x]*$^|\\").split("\n"), last = new RegExp(pattern, "i")
  assert.ok(new RegExp(exact, "i").test("docs/read a.b(1)[x]*$^|\\.txt"))
  assert.ok(last.test("dir/A.b(1)[x]*$^|\\ copy") && !last.test("a.b(1)[x]*$^|\\/dir") && !last.test("dir/aXb1x"))
  assert.deepEqual(words, ["read", "a.b(1)[x]*$^|\\", ""])
})

test("a path walks folders", () => {
  assert.deepEqual(["~/Pro", "~", "/etc/", "/et", "src/main", "~user"].map((q) => { const p = Files.pathQuery(q, HOME); return p && [p.folder, p.name].join("|") }), [HOME + "|pro", HOME + "|", "/etc|", "/|et", null, null])
  const list = [file("/a/b.txt"), file("/a/Zed", 0, true), file("/a/.hidden"), file("/a/bin", 0, true)]
  assert.deepEqual(["", "b", "."].map((q) => Files.inFolder(list, q).map((f) => f.name).join()), ["bin,Zed,b.txt", "bin,b.txt", ".hidden"])
  const prefix = (q) => new RegExp(Files.folderLines(Files.pathQuery(q, HOME)).split("\n")[1], "i")
  assert.ok(prefix("~/").test("a.txt") && !prefix("~/").test(".hidden"))
  assert.ok(prefix("~/.B[").test(".b[1]") && !prefix("~/.B[").test("ab[1]"))
})

test("the closest name wins, then what you open, then the newest, unless it is deep in some folder", () => {
  const list = [file("/home/me/go/pkg/mod/some/library/docs/report.md", 9), file("/a/my-report.md", 9), file("/a/report-old.md", 1), file("/a/report.md", 1), file("/report/x.md", 9), file("/a/report-new.md", 5), file("/a/misreported.md", 9)]
  const names = (score) => Files.rank(list, "report", score).map((f) => f.name)
  assert.deepEqual(names(() => 0), ["report.md", "report.md", "report-new.md", "report-old.md", "my-report.md", "misreported.md", "x.md"])
  assert.equal(Files.rank(list, "report", () => 0)[0].path, "/a/report.md")
  assert.equal(names((p) => (p.endsWith("report-old.md") ? 100 : 0))[2], "report-old.md")
})

test("odd names survive stat, recently-used.xbel and file addresses", () => {
  assert.equal(Files.parse("-1.0000000000\t0\tf\tarchive.txt\n", HOME)[0].modified, -1000)
  assert.deepEqual(Files.parse("1700000000\t512\tf\tdocs/a b.txt\n1700000000\t4096\td\t/mnt/data/\nstat: oops\n\n", HOME).map((f) => [f.path, f.folder]), [["/home/me/docs/a b.txt", false], ["/mnt/data", true]])
  assert.deepEqual(Files.recentPaths(`<bookmark href="file:///home/me/a%20b%26c.txt" visited="2026-01-03T00:00:00Z">
    <bookmark href="file:///home/me/x&amp;y.txt" modified="2026-02-01T00:00:00Z" visited="1969-12-31T23:59:59Z"><bookmark href="https://example.com" visited="2026-03-01T00:00:00Z"><bookmark href="file:///bad%ZZ" visited="2026-03-01T00:00:00Z">`), ["/home/me/x&y.txt", "/home/me/a b&c.txt"])
  assert.equal(Files.fileUri("/a b/c#d?.txt"), "file:///a%20b/c%23d%3F.txt")
})
