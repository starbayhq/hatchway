// Everything that opens in the browser: web searches, quicklinks, and a web
// address typed into the search field.

var GLYPHS = { search: "\uf002", link: "\uf0c1", globe: "\uf0ac" }   // nf-fa-search, nf-fa-link, nf-fa-globe

// The engines config.json can name in webSearches. Without a glyph (nf-fa) of
// their own they get a magnifier.
var ENGINES = {
  google: { title: "Google", glyph: "\uf1a0", url: "https://www.google.com/search?q={query}" },
  duckduckgo: { title: "DuckDuckGo", url: "https://duckduckgo.com/?q={query}", keywords: ["ddg"] },
  brave: { title: "Brave", url: "https://search.brave.com/search?q={query}" },
  kagi: { title: "Kagi", url: "https://kagi.com/search?q={query}" },
  startpage: { title: "Startpage", url: "https://www.startpage.com/sp/search?query={query}" },
  ecosia: { title: "Ecosia", url: "https://www.ecosia.org/search?q={query}" },
  bing: { title: "Bing", url: "https://www.bing.com/search?q={query}" },
  qwant: { title: "Qwant", url: "https://www.qwant.com/?q={query}" },
  wikipedia: { title: "Wikipedia", glyph: "\uf266", url: "https://en.wikipedia.org/w/index.php?search={query}", keywords: ["wiki"] },
  youtube: { title: "YouTube", glyph: "\uf16a", url: "https://www.youtube.com/results?search_query={query}", keywords: ["yt", "video"] },
  github: { title: "GitHub", glyph: "\uf09b", url: "https://github.com/search?q={query}", keywords: ["gh", "code"] }
}

function engines(names) {
  return names.filter((id, i) => ENGINES.hasOwnProperty(id) && names.indexOf(id) === i)
    .map((id) => Object.assign({ id: id, glyph: GLYPHS.search, keywords: [] }, ENGINES[id], { title: "Search " + ENGINES[id].title }))
}

// A web search as a root command with an inline argument.
function searchCommand(engine) {
  return {
    id: "builtin:" + engine.id + "-search", title: engine.title, browsable: false, glyph: engine.glyph,
    keywords: engine.keywords, arguments: [{ name: "query", placeholder: "Query", required: true }], url: engine.url
  }
}

// ----------------------------------------------------------- templates

function placeholders(template) { return [...new Set((template.match(/\{\w+\}/g) || []).map((p) => p.slice(1, -1)))] }

// {name} filled in from argument values, URL-encoded. encodeURIComponent
// throws on half of a surrogate pair, which text cut in the middle of an emoji
// can end with.
function fill(template, values) {
  return template.replace(/\{(\w+)\}/g, (_, name) => {
    const value = Object.prototype.hasOwnProperty.call(values, name) ? values[name] : ""
    return encodeURIComponent(String(value ?? "").trim().replace(/([\uD800-\uDBFF][\uDC00-\uDFFF])|[\uD800-\uDFFF]/g, "$1"))
  })
}

// ---------------------------------------------------------- quicklinks

var SAVE_QUICKLINK = { id: "save-quicklink", title: "Save as Quicklink", section: "save", icon: "link" }

// Keep the chosen address with the prompt, even if another copy arrives.
function quicklinkPrompt(text) {
  const address = parseAddress(text)
  if (!address) throw new Error("That doesn’t look like a link")
  return { push: { kind: "quicklink", field: "title", title: SAVE_QUICKLINK.title, link: address.url } }
}

// {link} for what was typed as a quicklink's address, or {error}. A web address
// may have {placeholders}; a file or an app link opens as it is, because it
// travels on a command line, where typed text must not go.
function parseTarget(text) {
  const t = text.trim()
  if (!t) return { error: "Type a link first" }
  if (/^https?:/i.test(t)) return hasHttpHost(t.replace(/\{\w+\}/g, "1"))
    ? { link: t.replace(/\s/g, "%20") } : { error: "That doesn’t look like a link" }
  if (/^(javascript|data|file|vbscript):\S/i.test(t)) return { error: "This kind of link can’t be opened" }
  // A path, or a scheme that isn't really a host and its port.
  const hostPort = /^(?:localhost|[\w.-]+\.[\w-]+):\d+(?:[\/?#]|$)/i.test(t)
  if (/^~?\//.test(t) || (!hostPort && /^[a-z][a-z0-9+.-]*:\S/i.test(t)))
    return placeholders(t).length ? { error: "Only web addresses can have {placeholders}" } : { link: t }
  const bare = parseAddress(t.replace(/\{\w+\}/g, "x"))
  return bare ? { link: bare.url.match(/^https?:\/\//)[0] + t } : { error: "That doesn’t look like a link" }
}

// What a saved link asks for. The file could hold one parseTarget refuses.
function asksFor(link) { return /^https?:/i.test(link) ? placeholders(link) : [] }

function quicklinkCandidate(q) {
  const asks = asksFor(q.link), host = q.link.match(/^https?:\/\/(?:www\.)?([^\/:?#]+)/i)
  return {
    id: "quicklink:" + q.id, title: q.title, subtitle: "Quicklink", glyph: asks.length ? GLYPHS.search : GLYPHS.link,
    keywords: host ? [host[1]] : [], url: q.link,
    arguments: asks.map((name) => ({ name: name, placeholder: name.charAt(0).toUpperCase() + name.slice(1).replace(/_/g, " "), required: true }))
  }
}

// ------------------------------------------------------ typed addresses

// Endings common enough that the text is an address and not a sentence or a
// file name. Two-letter countries are handled below.
var ENDINGS = ("com org net edu gov mil int info biz name pro app dev page web cloud tech online site store shop blog xyz wiki news live "
  + "design art studio agency digital systems software tools world space earth zone link click media video games social chat email team "
  + "work company community foundation academy school church finance capital ventures money bank health care fitness travel hotel cafe "
  + "run codes engineer science top vip club one global network solutions support services center today google new how fun lol ninja "
  + "guru rocks cool moe asia jobs mobi museum security").split(" ")
// File endings that are also countries, or look like one: main.rs, readme.md.
var FILE_ENDINGS = "bz cc cs db go gz hs js kt md mk ml mm pl pm ps py rb rs sh so tf ts vb xz".split(" ")
// Of those, the ones with well-known sites (docs.rs, bun.sh).
var REAL_ENDINGS = "cc md ml mm pl pm ps py rs sh so tf".split(" ")

// An explicit scheme allows intranet names and bracketed IPv6 addresses,
// but a missing host or a malformed port still makes the link unusable.
function hasHttpHost(text) {
  const authority = text.match(/^https?:\/\/([^\/?#]+)/i)?.[1] || ""
  const host = authority.slice(authority.lastIndexOf("@") + 1)
  const m = host.match(/^(?:\[[\da-f:.]+\]|[^\s"<>\\:\[\]]+)(?::(\d{1,5}))?$/i)
  return !!m && (!m[1] || Number(m[1]) <= 65535)
}

// {url, sure} for text that is a web address, else null. `sure` is false for a
// bare name like docs.rs, which could as well be a file.
function parseAddress(text) {
  var t = text.trim()
  if (!t || /[\s"<>\\^`{|}]/.test(t)) return null
  if (/^https?:/i.test(t)) return hasHttpHost(t) ? { url: t, sure: true } : null
  var m = t.match(/^([^\/?#:]+)(:\d{1,5})?([\/?#].*)?$/)
  if (!m || (m[2] && Number(m[2].slice(1)) > 65535)) return null
  var name = m[1].toLowerCase()
  if (name === "localhost") return m[2] || m[3] ? { url: "http://" + t, sure: true } : null
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(name))
    return name.split(".").every((n) => Number(n) < 256) ? { url: "http://" + t, sure: true } : null
  var labels = name.split(".")
  if (labels.length < 2 || !labels.every((l) => /^[a-z0-9\u00a1-\uffff]([a-z0-9\u00a1-\uffff-]{0,61}[a-z0-9\u00a1-\uffff])?$/.test(l))) return null
  var ending = labels[labels.length - 1]
  if (REAL_ENDINGS.includes(ending)) return { url: "https://" + t, sure: labels.length > 2 || !!m[3] || !!m[2] }
  if (FILE_ENDINGS.includes(ending)) return null
  return /^[a-z]{2}$/.test(ending) || ENDINGS.includes(ending) ? { url: "https://" + t, sure: true } : null
}

function addressCandidate(url) {
  return { id: "link:" + url, title: "Open " + url.replace(/^https?:\/\//i, "").replace(/\/$/, ""), typeLabel: "Link", glyph: GLYPHS.globe, url: url }
}

// Whether what was typed can go into a quicklink as it is.
function takesText(q) { return asksFor(q.link).length === 1 }

// "Use “…” with": the searches that take what was typed. `engineList`: from engines().
function fallbacks(engineList, quicklinks) {
  return engineList.map((e) => ({ id: "fallback:" + e.id, title: e.title, glyph: e.glyph, url: e.url }))
    .concat(quicklinks.filter(takesText)
      .map((q) => ({ id: "fallback:quicklink:" + q.id, title: q.title, glyph: GLYPHS.search, url: q.link })))
}

// Private pages handed to the browser by services/BrowserOpener.qml.
var PAGE = '<!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark"><meta name="referrer" content="no-referrer">'

function attribute(text) {
  return text.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

function redirectPage(url) {
  var safe = attribute(url)
  return PAGE
    + '<title>Opening\u2026</title><meta http-equiv="refresh" content="0;url=' + safe + '"><a href="' + safe + '">Continue</a>\n'
}

// Logbook's browser share handler opens a draft for review. Keep the
// original words out of the URL, script and any launcher search history.
function logbookPage(origin, text) {
  if (!text.trim()) throw new Error("Type something to add to Logbook")
  // Browser forms send CRLF. Logbook limits the whole serialized form.
  if (JSON.stringify({ mode: "draft", text: text.replace(/\r\n?|\n/g, "\r\n") }).length > 500000)
    throw new Error("That was too long for one Logbook entry")
  return PAGE + '<title>Opening Logbook</title><form method="post" accept-charset="UTF-8" autocomplete="off" action="'
    + attribute(origin) + '/share"><input type="hidden" name="mode" value="draft"><input type="hidden" name="text" value="'
    + attribute(text) + '"><button>Open draft in Logbook</button></form><script>document.forms[0].submit()</script>\n'
}

if (typeof module !== "undefined") {
  module.exports = { ENGINES, engines, placeholders, fill, parseTarget, parseAddress, SAVE_QUICKLINK, quicklinkPrompt, redirectPage, logbookPage }
}
