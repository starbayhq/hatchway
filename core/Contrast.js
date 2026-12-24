// Picks text colors that can be read. A theme may give the selected row a dark
// fill and light text while the rest of the menu is dark on light, so no single
// text color works everywhere. Colors are QML colors: {r, g, b, a} from 0 to 1.

function over(top, bottom) {
  var a = top.a === undefined ? 1 : top.a
  return { r: top.r * a + bottom.r * (1 - a), g: top.g * a + bottom.g * (1 - a), b: top.b * a + bottom.b * (1 - a), a: 1 }
}

function luminance(c) {
  function linear(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
  return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
}

// WCAG contrast ratio, 1 to 21.
function ratio(a, b) {
  var x = luminance(a), y = luminance(b)
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
}

// The first of `colors` that reaches `least` on `background`, else the best one.
function readable(colors, background, least) {
  var best = colors[0], most = 0
  for (var i = 0; i < colors.length; i++) {
    var r = ratio(over(colors[i], background), background)
    if (r >= least) return colors[i]
    if (r > most) { most = r; best = colors[i] }
  }
  return best
}

if (typeof module !== "undefined") module.exports = { over: over, readable: readable }
