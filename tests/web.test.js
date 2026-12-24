const test = require("node:test")
const assert = require("node:assert/strict")
const Web = require("../core/Web.js")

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

test("placeholders are asked for once each and filled in encoded", () => {
  assert.deepEqual(Web.placeholders("https://a.com/{repo}/{query}/{repo}"), ["repo", "query"])
  assert.equal(Web.fill("https://a.com/{a}?q={b}&{c}", { a: " x/y ", b: "1&2" }), "https://a.com/x%2Fy?q=1%262&")
  assert.equal(Web.fill("{a}", { a: "x" + "🔥".slice(0, 1) }), "x", "text cut in the middle of an emoji must not throw")
})

test("config.json picks the searches; unknown and repeated names are ignored", () => {
  assert.deepEqual(Web.engines(["kagi", "nope", "google", "kagi", "constructor"]).map((e) => e.title), ["Search Kagi", "Search Google"])
  for (const [id, e] of Object.entries(Web.ENGINES)) assert.match(e.url, /^https:\/\/[^{]+\{query\}$/, id)
})
