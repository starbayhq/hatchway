const test = require("node:test")
const assert = require("node:assert/strict")
const Highlight = require("../core/Highlight.js")

test("titles never reach StyledText as markup", () => {
  const shown = (markup) => markup.replace(/&nbsp;/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&amp;/g, "&")
  for (const title of ["<b>Bold</b>", '<img src="file:///etc/hostname">', "<img src=x onerror='alert(1)'>", "&amp; &lt;b&gt; &#60; &nbsp;", '</font><font color="red">x</font>', "a < b  && c > d", "<", "&"]) {
    for (const query of ["", "b", "img", "font", "&", "<", "amp", title]) {
      const text = Highlight.markup(title, Highlight.ranges(title, query), "#ffffffff").replace(/<font color="#ffffffff">|<\/font>/g, "")
      assert.equal(shown(text), title, `${query} in ${title}`)
      assert.doesNotMatch(text, /[<>"]|&(?!(?:amp|lt|gt|quot|nbsp);)/, "only our own tags and entities")
    }
  }
  assert.equal(Highlight.markup("a\u0000b\nc", [], "#abcdef"), "ab c", "a NUL would end the text")
  assert.equal(Highlight.markup(" File  Name\u2003Here", [], "#abcdef"), "&nbsp;File &nbsp;Name Here")
})

test("the letters that matched are marked, by word and never through a character", () => {
  for (const [query, expected] of [
    ["FIR", "[Fir]efox"], ["se", "Mouse [Se]ttings"], ["lw", "[L]ibreOffice [W]riter"], ["libre writer", "[Libre]Office [Writer]"], ["night light", "[Nightlight]"],
    ["ch", "Archive [Ch]at"], ["Æ", "[Ae]gis"], ["ss", "Stra[ß]e"], ["sf", "[S]traße [F]inder"], ["दी मू", "[हिन्दी मूल]"],
    ["cafe", "[Café] Bar"], ["cafe", "[Cafe\u0301] Bar"], ["stras", "[Straß]e"], ["irefox", "𝔉[irefox]"], ["👩", "[👩‍💻] Coder"], ["ह", "[हिन्दी] मूल"],
    ["files search", "[Search] [Files]"], ["write ed", "Text [Ed]itor"], ["web fire", "[Fire]fox"],
    ["ba   cafe", "[Cafe\u0301] [Ba]r"], ["writer of", "Libre[Of]fice [Writer]"], ["strasse", "[Straẞe]"],
    ["ecl ecl", "[Écl]air"], ["art bar", "[Bar] Cart"], ["web browser", "Firefox"],
    ["ΕΦΑΡΜΟΓΕΣ", "[Εφαρμογές]"], ["κόσμος", "[ΚΟΣΜΟΣ]"],
    ["wi-fi", "[Wi‑Fi]"], ["wi‑fi", "[Wi-Fi]"], ["text\u00a0editor", "[Text Editor]"], ["text editor", "[text\u202feditor]"],
    ["browser", "Firefox"], ["firefoc", "Firefox"], ["rx", "Firefox"], [" ", "Firefox"]
  ]) {
    const title = expected.replace(/[[\]]/g, "")
    let out = "", at = 0
    for (const [from, to] of Highlight.ranges(title, query)) { out += title.slice(at, from) + "[" + title.slice(from, to) + "]"; at = to }
    assert.equal(out + title.slice(at), expected, query)
  }
  const long = "x lorem ipsum dolor ".repeat(1000) + "needle"
  assert.deepEqual(Highlight.ranges(long, "needle"), [[long.length - 6, long.length]])
})

test("only menu paths have shorter subtitle alternatives", () => {
  assert.equal(Highlight.crumbs("Files"), "Files")
  assert.equal(Highlight.crumbs("Style › Theme › Night"), "Style › Theme › Night\u009c… › Theme › Night\u009c… › Night")
})
