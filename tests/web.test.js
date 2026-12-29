const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const Web = require("../core/Web.js")

// Logbook opens this file in its browser tests. Compare when both projects are present.
const fixture = process.env.LOGBOOK_FIXTURE || path.join(__dirname, "../../logbook/web/e2e/hatchway.html")
if (process.env.LOGBOOK_FIXTURE || fs.existsSync(fixture)) test("Logbook exercises the current Hatchway handoff", () => {
  const text = '  - [ ] Café ⛵ & "tea"\nRead https://example.com/a?b=1&c=2'
  assert.equal(Web.logbookPage("https://notes.example.test", text), fs.readFileSync(fixture, "utf8"))
})

test("Logbook gets the exact text in a form field, never in the address or script", () => {
  const page = (text) => Web.logbookPage("https://notes.example.test", text)
  const html = page('  € &amp; "\n<script>alert(1)</script>  ')
  assert.match(html, /method="post".*action="https:\/\/notes.example.test\/share"/)
  assert.ok(html.includes('name="mode" value="draft"'))
  assert.ok(html.includes('name="text" value="  € &amp;amp; &quot;\n&lt;script&gt;alert(1)&lt;/script&gt;  "'))
  assert.equal(html.match(/<script>/g).length, 1)
  assert.throws(() => page("   "), /Type something/)
  assert.throws(() => page("a\n".repeat(110000)), /too long/)
})

test("web addresses are told from words, files and sums", () => {
  const url = (text) => { const a = Web.parseAddress(text); return a && (a.sure ? "" : "? ") + a.url }
  for (const [text, want] of [
    ["https://example.com/a?b=c#d", "https://example.com/a?b=c#d"], ["  news.ycombinator.com/item?id=1  ", "https://news.ycombinator.com/item?id=1"], ["localhost:8080/admin", "http://localhost:8080/admin"],
    ["192.168.1.1", "http://192.168.1.1"], ["bücher.de", "https://bücher.de"], ["docs.rs/serde", "https://docs.rs/serde"], ["docs.rs", "? https://docs.rs"]
  ]) assert.equal(url(text), want, text)
  for (const text of ["", "firefox", "readme.txt", "script.js", "main.go", "hello world.com", "3.14", "1.2.3", "256.1.1.1", "localhost", "e.g.", "user@example.com", "https://", "example.com:99999", "javascript:alert(1)", "\"x\".com"])
    assert.equal(url(text), null, text)
})

test("a quicklink takes a web address, a path or an app link, and only the first may ask for text", () => {
  for (const [text, link] of [["github.com/{user}/{repo}", "https://github.com/{user}/{repo}"], ["localhost:3000", "http://localhost:3000"], ["~/Projects", "~/Projects"], ["obsidian://open?vault=x", "obsidian://open?vault=x"], ["https://a.com/a b", "https://a.com/a%20b"]])
    assert.deepEqual(Web.parseTarget(text), { link }, text)
  for (const text of ["", "hello", "~/{query}", "obsidian://open?vault={query}", "javascript:alert(1)", "data:text/html,x", "file:///etc/passwd"]) assert.ok(Web.parseTarget(text).error, text)
})

test("HTTP links need a host and a valid port before they can take Enter or be saved", () => {
  for (const text of ["https://", "https:/docs", "http:///docs", "http://?q=1", "http://#top", "https://:80", "https://a b/",
    "https://host:bad", "http://localhost:65536", "http://[::1]:90000", "localhost:65536?q=x"]) {
    assert.equal(Web.parseAddress(text), null, text)
    assert.ok(Web.parseTarget(text).error, text)
  }
  for (const text of ["https://intranet", "http://[::1]:8080/admin", "HTTPS://example.org:65535?q=a:b"]) {
    assert.deepEqual(Web.parseAddress(text), { url: text, sure: true })
    assert.deepEqual(Web.parseTarget(text), { link: text })
  }
})

test("a query or fragment after a port still makes a web quicklink", () => {
  assert.deepEqual(Web.parseTarget("localhost:3000?find={query}"), { link: "http://localhost:3000?find={query}" })
  assert.deepEqual(Web.parseTarget("example.com:8443#section"), { link: "https://example.com:8443#section" })
  assert.deepEqual(Web.parseTarget("tel:1234"), { link: "tel:1234" })
  assert.deepEqual(Web.parseTarget("org.example.app://project"), { link: "org.example.app://project" })
  for (const link of ["org.example.notes:/note/123", "com.example.launcher:open?file=guide"])
    assert.deepEqual(Web.parseTarget(link), { link })
  assert.deepEqual(Web.parseTarget("example.org/help pages/{topic}"), { link: "https://example.org/help%20pages/{topic}" })
  assert.deepEqual(Web.parseTarget("localhost:{port}/docs"), { link: "http://localhost:{port}/docs" })
  for (const link of ["localhost:bad", "example.org:80oops/docs", "example.org:-1", "example .org/docs", "https://a\\b@c.org"])
    assert.ok(Web.parseTarget(link).error, link)
})

test("local addresses accept bracketed IPv6 and check IP literals with or without a scheme", () => {
  for (const host of ["[::1]", "[2001:db8:2::]", "[::ffff:127.0.0.1]", "[1:2:3:4:5:6:7:8]", "127.0.0.1"]) {
    const link = host + ":8080/docs"
    assert.deepEqual(Web.parseAddress(link), { url: "http://" + link, sure: true })
    assert.deepEqual(Web.parseTarget(link), { link: "http://" + link })
    assert.deepEqual(Web.parseAddress("https://" + link), { url: "https://" + link, sure: true })
  }
  for (const host of ["[::a::b]", "[::1", "[abcd]", "[:::]", "[::999.0.0.1]", "[::ffff:010.1.0.1]", "[12345::1]", "[1:2:3:4:5:6:7:8::]", "256.0.0.1"]) {
    for (const link of [host, "https://" + host + "/test"]) {
      assert.equal(Web.parseAddress(link), null, link)
      assert.ok(Web.parseTarget(link).error, link)
    }
  }
})

test("quicklinks show the host and port without making paths, queries or user info searchable", () => {
  for (const [link, host, keyword] of [
    ["https://www.example.org/docs/{query}?from=work", "www.example.org", "example.org"],
    ["https://someone@example.org:8443/{project}", "example.org:8443", "example.org"],
    ["http://[::1]:8080/{query}", "[::1]:8080", "[::1]"]
  ]) {
    const q = { id: "a", title: "Docs", link }
    const row = Web.quicklinkCandidate(q)
    assert.equal(row.displaySubtitle, host)
    assert.equal(Web.quicklinkFallback(q).subtitle, host)
    assert.equal(row.subtitle, "Quicklink")
    assert.deepEqual(row.keywords, [keyword])
  }
  assert.equal(Web.quicklinkCandidate({ link: "~/Documents" }).displaySubtitle, "")
})

test("quicklink tags preserve the first spelling and narrow a search alone or with a title", () => {
  const Matcher = require("../core/Matcher.js")
  const tags = Web.parseTags(" Work, #work, , Store,   Read   Later, #, STORE ")
  assert.deepEqual(tags, ["Work", "Store", "Read Later"])
  assert.deepEqual(Web.parseTags(" , "), [])
  const q = { title: "Issues", link: "https://example.org/{id}", tags }
  const items = [Web.quicklinkCandidate({ ...q, id: "a" }), Web.quicklinkCandidate({ ...q, id: "b", tags: ["Home"] })]
  assert.equal(items[0].displaySubtitle, "example.org · #Work #Store #Read Later")
  assert.equal(Web.quicklinkFallback(q).subtitle, items[0].displaySubtitle)
  const found = query => Object.keys(Matcher.hits(items, query))
  for (const query of ["store", "#STORE", "#Work issues", "issues #read later", "#store #work"])
    assert.deepEqual(found(query), ["quicklink:a"], query)
  assert.deepEqual(found("#home"), ["quicklink:b"])
  assert.deepEqual(found("#store #home"), [])
})

test("placeholders are asked for once each and filled in encoded", () => {
  assert.deepEqual(Web.placeholders("https://a.com/{repo}/{query}/{repo}"), ["repo", "query"])
  assert.equal(Web.fill("https://a.com/{a}?q={b}&{c}", { a: " x/y ", b: "1&2" }), "https://a.com/x%2Fy?q=1%262&")
  assert.equal(Web.fill("{a}", { a: "x" + "🔥".slice(0, 1) }), "x", "text cut in the middle of an emoji must not throw")
  assert.equal(Web.fill("{constructor}/{toString}", { constructor: "my project" }), "my%20project/")
})

test("config.json picks the searches; unknown and repeated names are ignored", () => {
  assert.deepEqual(Web.engines(["kagi", "nope", "google", "kagi", "constructor"]).map((e) => e.title), ["Search Kagi", "Search Google"])
  for (const [id, e] of Object.entries(Web.ENGINES)) assert.match(e.url, /^https:\/\/[^{]+\{query\}$/, id)
})
