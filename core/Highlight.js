// How a result row draws its title and subtitle: which characters of the
// title the query matched, and the text that marks them.

// The same folding as Matcher.transliterate (a core module never imports another).
var TRANSLIT = {
  "ß": "ss", "ẞ": "SS", "æ": "ae", "Æ": "AE", "ø": "o", "Ø": "O", "đ": "d", "Đ": "D",
  "ł": "l", "Ł": "L", "œ": "oe", "Œ": "OE", "þ": "th", "Þ": "Th", "ð": "d", "Ð": "D",
  "ı": "i", "ħ": "h", "Ħ": "H", "ς": "σ", "\u2010": "-", "\u2011": "-"
}
var SEPARATORS = /[\s\-_.\/()\[\]]+/g
var BREAK = /[\s!-\/:-@\[-`{-~\u2000-\u200c\u200e-\u206f]/
// Marks, joiners and skin tones belong to the character before them.
var JOINS = /^(?:[\u0300-\u036f\u200d\ufe00-\ufe0f]|\ud83c[\udffb-\udfff])$/
// Scripts whose letters change shape or carry marks: a colour change inside a
// word breaks them (Qt draws dotted circles), so the whole word is marked.
var SHAPED = /[\u0590-\u109f\u1780-\u18af\ua800-\uabff]/
// Letters further along are past any title's ellipsis.
var MAX_SCANNED = 256

function fold(ch) {
  if (ch.charCodeAt(0) < 128) return ch.toLowerCase()
  const text = ch.normalize("NFD").replace(/[\u0300-\u036f]/g, "")
  return (TRANSLIT[text] || text).toLowerCase()
}

// The folded text, with the slice of the original each folded unit came from:
// folding can drop characters (é as e + accent) or add them (ß → ss).
function folded(text) {
  // ASCII folds one to one. Its indices already point into the original.
  if (!/[\t-\r]|[^\x00-\x7f]/.test(text)) return { text: text.toLowerCase() }
  text = text.replace(/[^\S ]/g, " ")
  var out = "", from = [], to = []
  var cluster = 0, previous = ""
  for (var i = 0; i < text.length;) {
    var code = text.charCodeAt(i)
    var pair = code >= 0xd800 && code < 0xdc00 && (text.charCodeAt(i + 1) & 0xfc00) === 0xdc00
    var ch = pair ? text.slice(i, i + 2) : text.charAt(i)
    if (!(code >= 0x300 && (previous === "\u200d" || JOINS.test(ch)))) cluster = from.length
    var start = cluster < from.length ? from[cluster] : i
    var low = fold(ch)
    out += low
    i += ch.length
    for (var k = 0; k < low.length; k++) from.push(start)
    for (var u = cluster; u < from.length; u++) to[u] = i
    previous = ch
  }
  return { text: out, from: from, to: to }
}

function span(t, from, to) {
  return t.from ? [t.from[from], t.to[to - 1]] : [from, to]
}

function startsWord(title, t, index) {
  const at = t.from ? t.from[index] : index
  if (at === 0) return true
  var before = title.charAt(at - 1)
  return BREAK.test(before) || (/[a-z0-9]/.test(before) && /[A-Z]/.test(title.charAt(at)))
}

// Where the query appears whole: at a word start if it does anywhere.
function findWhole(title, t, q) {
  var first = t.text.indexOf(q)
  for (var at = first; at >= 0; at = t.text.indexOf(q, at + 1)) if (startsWord(title, t, at)) return at
  return first
}

// The best way to spell the letters in order: 4 for the first character, 3 for
// a word start, 2 otherwise, less 1 after a gap. Null for letters so loose that
// they are a coincidence, and the row is there for an alias or a keyword.
function spell(title, t, letters) {
  var n = Math.min(t.text.length, MAX_SCANNED), m = letters.length
  if (!m || m > n) return null
  for (var g = 0, at = -1; g < m; g++) if ((at = t.text.indexOf(letters.charAt(g), at + 1)) < 0) return null

  var previous = null, back = []
  for (var row = 0; row < m; row++) {
    var ch = letters.charAt(row), scores = [], links = []
    var gapScore = -Infinity, gapAt = -1
    for (var e = 0; e < n; e++) {
      if (previous && e > 1 && previous[e - 2] - 1 > gapScore) { gapScore = previous[e - 2] - 1; gapAt = e - 2 }
      scores.push(-Infinity)
      links.push(-1)
      if (t.text.charAt(e) !== ch) continue
      var own = row === 0 && e === 0 ? 4 : startsWord(title, t, e) ? 3 : 2
      if (!previous) { scores[e] = own; continue }
      var run = e > 0 ? previous[e - 1] : -Infinity
      scores[e] = own + Math.max(run, gapScore)
      links[e] = run >= gapScore ? e - 1 : gapAt
    }
    previous = scores
    back.push(links)
  }

  var end = 0
  for (var c = 1; c < n; c++) if (previous[c] > previous[end]) end = c
  if (previous[end] < 1.5 * (m - 2) + 4) return null
  var hits = []
  for (var r = m - 1; r >= 0; r--) { hits.unshift(end); end = back[r][end] }
  return hits
}

function wholeWords(title, spans) {
  return spans.map(([from, to]) => {
    while (from > 0 && !/\s/.test(title.charAt(from - 1))) from--
    while (to < title.length && !/\s/.test(title.charAt(to))) to++
    return [from, to]
  })
}

// [[from, to], …] into title, in order and apart; [] when the title isn't
// what matched.
function ranges(title, query) {
  const q = folded(query.trim()).text, t = folded(title)
  if (!q) return []
  const whole = findWhole(title, t, q)
  let spans = whole >= 0 ? [span(t, whole, whole + q.length)]
    : (spell(title, t, q.replace(SEPARATORS, "")) || []).map((h) => span(t, h, h + 1))
  // Search also accepts word starts in any order, some of which may be
  // in the subtitle or keywords. Only mark the ones in this title.
  if (!spans.length && /\s/.test(q)) {
    for (const word of new Set(q.split(/\s+/))) {
      if (!word) continue
      const at = findWhole(title, t, word)
      if (at >= 0 && startsWord(title, t, at)) spans.push(span(t, at, at + word.length))
    }
    spans.sort((a, b) => a[0] - b[0])
  }
  if (SHAPED.test(title)) spans = wholeWords(title, spans)
  if (spans.length < 2) return spans
  return spans.reduce((out, span) => {
    const last = out[out.length - 1]
    if (last && span[0] <= last[1]) last[1] = Math.max(last[1], span[1])
    else out.push(span)
    return out
  }, [])
}

// Text.StyledText would act on tags and entities, end at a NUL and collapse
// runs of spaces.
function escape(text) {
  // Ordinary words with single spaces need none of the replacements below.
  if (!/^ | {2}|[\x00-\x1f&<>"]|[^\S ]/.test(text)) return text
  return text.replace(/[\u0000-\u0008\u000e-\u001f]/g, "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
    .replace(/\s/g, (space, at, all) => (at === 0 || /\s/.test(all.charAt(at - 1)) ? "&nbsp;" : " "))
}

// The title as StyledText with its ranges in color ("#rrggbb" or "#aarrggbb").
function markup(title, spans, color) {
  let out = "", at = 0
  spans.forEach(([from, to]) => {
    out += escape(title.slice(at, from)) + '<font color="' + color + '">' + escape(title.slice(from, to)) + "</font>"
    at = to
  })
  return out + escape(title.slice(at))
}

// "Style › Theme › Night", then the same with leading crumbs dropped, split by
// U+009C: Text draws the first version that fits, so the end stays readable.
function crumbs(subtitle) {
  if (!subtitle.includes(" › ")) return subtitle
  const parts = subtitle.split(" › ")
  return parts.map((_, i) => (i ? "… › " : "") + parts.slice(i).join(" › ")).join("\u009c")
}

if (typeof module !== "undefined") module.exports = { ranges, markup, crumbs }
