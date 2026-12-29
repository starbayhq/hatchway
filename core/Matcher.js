// Which candidates a query matches and how well, typos included. The rules are
// ported from Flea (https://github.com/thisisgm/flea), MIT License, Copyright
// (c) 2026 GM; THIRD-PARTY.md has the license text.
//
// A text scores by the best of these: it is the query, starts with it, has a
// word that does, or has a word one or two typos from it. A title may also have
// it in the starts of its words ("gcal"), inside a word, or as some of a word's
// letters ("nvim").
// This runs on the shell's UI thread for every letter typed, in an engine where
// only built-ins like indexOf are fast. So a candidate's texts are kept joined,
// as in "\0One keyword\0Another one\0", and searched together.

var EXACT = 5000000
var PREFIX = 4000000
var WORD = 3500000
var STARTS = 3400000
var INSIDE = 3000000
var SHORTENED = 2500000
var TYPO = 2000000

var TRANSLIT = {
  "ß": "ss", "ẞ": "SS", "æ": "ae", "Æ": "AE", "ø": "o", "Ø": "O", "đ": "d", "Đ": "D",
  "ł": "l", "Ł": "L", "œ": "oe", "Œ": "OE", "þ": "th", "Þ": "Th", "ð": "d", "Ð": "D",
  "ı": "i", "ħ": "h", "Ħ": "H", "ς": "σ", "\u2010": "-", "\u2011": "-"
}

function transliterate(s) {
  var text = String(s === undefined || s === null ? "" : s)
  if (!/[\t-\r]|[^\x00-\x7f]/.test(text)) return text
  return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^\S ]/g, " ")
    .replace(/[^\x00-\x7f]/g, function(ch) { return TRANSLIT[ch] || ch })
}

// Lowercasing a whole string can produce a new final sigma. A query ending
// there may still be the beginning of a longer word, as in ΣΥΣ for Σύστημα.
function lowercase(text) {
  var lower = text.toLowerCase()
  return lower.includes("ς") ? lower.replace(/ς/g, "σ") : lower
}

function isLetter(ch) {
  return (ch >= "a" && ch <= "z") || (ch > "\x7f" && /[\u00c0-\u1fff\u2c00-\u2dff\u3040-\ud7ff\uf900-\ufdff]/.test(ch))
}

// The end of a text, a space, or one of - . / _
function isBreak(code) { return code === 0 || code === 32 || (code >= 45 && code <= 47) || code === 95 }

// ------------------------------------------------------------ the texts

function field(text) {
  var raw = transliterate("\0" + text + "\0")
  return { raw: raw, lower: lowercase(raw), words: null }
}

// A single NUL between fields preserves word boundaries. Reuse the
// transliterations instead of normalizing each name and keyword twice.
function combined(title, subtitle, keyword) {
  if (!subtitle && !keyword) return title
  var raw = title.raw
  if (subtitle) raw += subtitle.raw.slice(1)
  if (keyword) raw += keyword.raw.slice(1)
  return { raw: raw, lower: lowercase(raw) }
}

// c.place, where a menu item is, only helps to tell items apart: it matches
// next to a word of the item itself, as in "install zed", never on its own.
function prepare(c) {
  var title = c.title || "", subtitle = !c.place && c.subtitle, keywords = c.keywords
  // Tags match as ordinary words or with # to distinguish them from names.
  if (c.tags?.length) keywords = (keywords || []).concat(c.tags, c.tags.map(tag => "#" + tag))
  var name = field(title), english = c.englishTitle ? field(c.englishTitle) : null
  var description = subtitle && subtitle.toLowerCase() !== title.toLowerCase() ? field(subtitle) : null
  // Emoji keywords arrive as space-separated words. Give them the same
  // boundaries as an array of keywords without allocating each word.
  var keyword = keywords && keywords.length
    ? field(typeof keywords === "string" ? keywords.replace(/ /g, "\0") : keywords.join("\0")) : null
  var own = combined(name, description, keyword)
  if (english) own = combined(own, english)
  return {
    id: c.id, inMenu: !!c.place, title: name, english: english, subtitle: description, keyword: keyword,
    own: own, all: !c.place && (!subtitle || description) ? own : null
  }
}

// A word starts after a break, or at a capital after anything else.
function isStart(text, at) {
  var before = text.lower.charCodeAt(at - 1)
  return isBreak(before) || (text.raw.charCodeAt(at) !== text.lower.charCodeAt(at) && text.raw.charCodeAt(at - 1) === before)
}

// Where words start, and up to the next break their length and which of a to z
// they have, a bit each. The first word comes last.
function wordsOf(text) {
  if (text.words) return text.words
  text.words = []
  for (var i = text.lower.length - 1, length = 0, letters = 0; i > 0; i--) {
    var code = text.lower.charCodeAt(i)
    if (isBreak(code)) { length = letters = 0; continue }
    length++
    if (code >= 97 && code <= 122) letters |= 1 << code - 97
    if (isStart(text, i)) text.words.push({ at: i, length: length, letters: letters })
  }
  return text.words
}

// ---------------------------------------------------------- the matching

function parse(query) {
  function counts(ch) { return isLetter(ch) || (ch >= "0" && ch <= "9") }
  var text = lowercase(transliterate(query).trim()), chars = text.split(""), count = 0
  for (var i = 0; i < chars.length && count < 8; i++) if (counts(chars[i])) count++
  var typos = !chars.length || !counts(chars[0]) || count < 4 ? 0 : count < 8 ? 1 : 2
  var tight = tighten(text)
  return {
    text: text, tight: tight, prefix: "\0" + text, exact: "\0" + text + "\0", tightPrefix: "\0" + tight,
    words: text.includes(" ") ? Array.from(new Set(text.split(/ +/))) : null,
    chars: chars, needed: tight.split(""), typos: typos, firstWord: null
  }
}

// How many of the query's letters are nowhere in there, each of them a typo, or
// Infinity when that rules a match out. "Shutdown" lacks nothing of "shut down".
// Even a typo has to keep the first letter, though it can trade places.
function missing(lower, query) {
  for (var i = 0, count = 0; i < query.needed.length; i++)
    if (lower.indexOf(query.needed[i]) < 0 && (i === 0 || ++count > query.typos || !isLetter(query.needed[i]))) return Infinity
  return count
}

// Whether one of its words starts with this.
function startsWord(text, start) {
  for (var at = text.lower.indexOf(start); at >= 0; at = text.lower.indexOf(start, at + 1)) if (isStart(text, at)) return true
  return false
}

// Without what separates words: "Wi-Fi" as "wifi".
function tighten(text) { return text.replace(/[ _./-]/g, "") }

// Whether the letters are starts of words that follow each other: "gc" and
// "gcal" for Google Calendar, "vscode" for Visual Studio Code. Goes through the
// words once, with every number of letters the ones so far can stand for.
function areStarts(text, letters) {
  for (var words = wordsOf(text), w = words.length - 1, reached = [0], seen = []; w >= 0; w--) {
    // A capital starts the next word even without a space. Stop before it
    // so “githhub” can't use the H of GitHub twice.
    var next = [0], end = w ? words[w - 1].at : text.lower.length
    for (var r = 0; r < reached.length; r++)
      for (var n = reached[r], at = words[w].at; at < end && text.lower[at] === letters[n]; at++) {
        if (++n === letters.length) return true
        if (seen[n] !== w) next.push(n)
        seen[n] = w
      }
    reached = next
  }
  return false
}

// How many letters of a word were left out to get the query, which starts like
// it, or Infinity.
function leftOut(lower, word, chars) {
  for (var i = 1, at = word.at; i < chars.length; i++) {
    at = lower.indexOf(chars[i], at + 1)
    if (at < 0 || at >= word.at + word.length) return Infinity
  }
  return at - word.at + 1 - chars.length
}

// The fewest typos that make the query from its i-th letter on the start of what
// is at `at`, up to `left`: a wrong, extra, dropped or swapped letter each. Only
// letters are ever typos, and with one dropped the match must end a word.
function countTypos(text, at, query, i, left, dropped) {
  var lower = text.lower, chars = query.chars, best = Infinity
  while (true) {
    var rest = chars.length - i
    if (!rest && !dropped) return 0
    if (rest <= left && (!isLetter(lower[at]) || isStart(text, at)) && chars.slice(i).every(isLetter)) best = Math.min(best, rest)
    if (!rest || lower[at] !== chars[i]) break
    i++
    at++
  }
  if (!left || !best) return best
  var here = isLetter(lower[at]), typed = rest > 0 && isLetter(chars[i])
  if (here) best = Math.min(best, 1 + countTypos(text, at + 1, query, i, left - 1, dropped))
  if (typed) best = Math.min(best, 1 + countTypos(text, at, query, i + 1, left - 1, true))
  if (here && typed) best = Math.min(best, 1 + countTypos(text, at + 1, query, i + 1, left - 1, dropped))
  if (here && typed && lower[at] === chars[i + 1] && lower[at + 1] === chars[i])
    best = Math.min(best, 1 + countTypos(text, at + 2, query, i + 2, left - 1, dropped))
  return best
}

function score(text, query, isTitle, lacking) {
  if (!text) return null
  var lower = text.lower, letters = query.needed.length
  if (lacking === undefined) lacking = missing(lower, query)
  if (lacking === 0) {
    if (lower.indexOf(query.prefix) >= 0) return lower.indexOf(query.exact) >= 0 ? EXACT : PREFIX
    if (startsWord(text, query.text)) return WORD
    if (isTitle && letters > 1) {
      // Initials and skipped letters must start at a word boundary.
      // An inside match or transposed first pair can still win without one.
      var start = startsWord(text, query.needed[0])
      if (start) {
        if (!text.tight) text.tight = tighten(lower)
        if (text.tight.indexOf(query.tightPrefix) >= 0 || areStarts(text, query.tight)) return STARTS
      }
      if (letters > 2 && lower.indexOf(query.text) >= 0) return INSIDE
      if (start) {
        for (var w = 0, words = wordsOf(text), left = Infinity; w < words.length; w++) {
          if (lower[words[w].at] === query.needed[0]) left = Math.min(left, leftOut(lower, words[w], query.needed))
        }
        if (left < Infinity) return SHORTENED - left * 1000
      }
    }
  }
  if (query.typos && lacking < Infinity) {
    var typos = fewestTypos(text, query)
    if (typos < Infinity) return TYPO - typos * 1000
  }
  return null
}

function fewestTypos(text, query) {
  var best = Infinity, lower = text.lower, chars = query.chars
  if (!text.words && !startsWord(text, chars[0]) && !startsWord(text, chars[1] + chars[0])) return Infinity
  for (var w = 0, words = wordsOf(text); w < words.length; w++) {
    // Hardly anyone gets the first letter wrong, but it may trade places.
    var at = words[w].at
    if (lower[at] !== chars[0] && (lower[at] !== chars[1] || lower[at + 1] !== chars[0])) continue
    // Quick to see: more letters lacking than typos allowed, or a wrong length.
    if (!query.firstWord) query.firstWord = wordsOf(field(query.text)).pop()
    var lacks = query.firstWord.letters & ~words[w].letters, longer = words[w].length - query.firstWord.length
    for (var n = 0; n < query.typos; n++) lacks &= lacks - 1
    if (lacks || longer < -query.typos || (longer > query.typos && query.firstWord.length < chars.length)) continue
    best = Math.min(best, countTypos(text, at, query, 0, query.typos, false))
  }
  return best
}

// Omarchy's menus name an app several times ("Chrome" to install, remove or make
// the default), so the app itself goes before all of those. And most items do
// something at once, so a guess at one takes a longer word with a typo in it:
// "mute" must not install Muse.
function forMenu(score, query) {
  if (score >= INSIDE) return INSIDE + (score - INSIDE) * 0.15
  return score < TYPO && query.needed.length > 4 ? score / 10 : 0
}

// The last list searched, prepared: the next letter searches it again.
var known = {}
function forget(list) { if (known.list === list) known = {} }

// {candidate id: {title, subtitle, keyword}} for the candidates that match, each
// its score or null. Keep a list unchanged once searched. Pass once for
// lists rebuilt on every key so their rows and search texts can be freed.
// With a filter, leave the other slots empty until a search needs them.
function hits(candidates, query, once, include) {
  var out = Object.create(null), q = parse(query || "")
  if (!q.text) return out
  if (!once && known.list !== candidates) known = { list: candidates, prepared: new Array(candidates.length) }
  // A match in order can't reuse letters. Allow for typos and the two NULs
  // around the fields. Separate words can match the same prefix.
  var minimum = q.needed.length - q.typos + 2
  // Copy Desktop ID gives the whole, case-sensitive filename. Match it
  // exactly without making its parts keywords for every application.
  var desktop = q.text.endsWith(".desktop") ? String(query).trim() : ""
  for (var i = 0; i < candidates.length; i++) {
    if (include && !include(candidates[i])) continue
    if (desktop && candidates[i].appId && candidates[i].appId + ".desktop" === desktop) {
      out[candidates[i].id] = { title: null, subtitle: EXACT, keyword: null }
      continue
    }
    var c = !once && known.prepared[i]
    if (!c) {
      c = prepare(candidates[i])
      if (!once) known.prepared[i] = c
    }
    // A menu path can only help with several words. Defer it until then,
    // along with any subtitle that differs from the title only in case.
    if (q.words && !c.all) {
      var subtitle = candidates[i].subtitle
      // The English menu path still narrows a translated result. Neither
      // path should ever match every command below it on its own.
      if (candidates[i].englishPlace) subtitle += "\0" + candidates[i].englishPlace
      c.all = subtitle ? combined(c.own, field(subtitle)) : c.own
    }
    var fields = q.words ? c.all : c.own, hit = null
    if (fields.lower.length >= minimum) {
      var lacking = missing(fields.lower, q)
      if (lacking === Infinity) continue
      var title = score(c.title, q, true, fields === c.title ? lacking : undefined)
      // Search the titles separately so initials cannot jump languages.
      if (c.english) title = Math.max(title, score(c.english, q, true))
      hit = { title: title, subtitle: score(c.subtitle, q), keyword: score(c.keyword, q) }
    }
    // Several words each start one of the candidate's, in any order.
    if (q.words && q.words.every(function(w) { return startsWord(c.all, w) }) && (c.all === c.own || q.words.some(function(w) { return startsWord(c.own, w) }))) {
      if (hit) hit.keyword = Math.max(hit.keyword, WORD)
      else hit = { title: null, subtitle: null, keyword: WORD }
    }
    if (!hit) continue
    if (c.inMenu) {
      hit.title = forMenu(hit.title, q)
      if (hit.keyword < INSIDE) hit.keyword = forMenu(hit.keyword, q)
    }
    if (hit.title || hit.subtitle || hit.keyword) out[c.id] = hit
  }
  return out
}

if (typeof module !== "undefined") module.exports = { transliterate: transliterate, hits: hits, forget: forget }
