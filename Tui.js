.pragma library
// Text-grid helpers for the terminal look. Pure logic, tested in tests/tui.test.js.

function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

function repeat(s, n) { return n > 0 ? s.repeat(Math.floor(n)) : "" }

// How many of `cols` cells a gauge fills. Any progress shows at least one
// cell, and it only looks full when it is.
function filled(fraction, cols) {
  var f = clamp(Number(fraction) || 0, 0, 1)
  if (f <= 0 || cols <= 0) return 0
  if (f >= 1) return cols
  return clamp(Math.round(f * cols), 1, cols - 1)
}

// Terminal cells a character takes: 2 for CJK, Hangul, fullwidth and emoji.
function charCells(ch) {
  var c = ch.codePointAt(0)
  return (c >= 0x1100 && c <= 0x115f) || (c >= 0x2e80 && c <= 0xa4cf) || (c >= 0xac00 && c <= 0xd7a3)
    || (c >= 0xf900 && c <= 0xfaff) || (c >= 0xfe30 && c <= 0xfe6f) || (c >= 0xff00 && c <= 0xff60)
    || (c >= 0xffe0 && c <= 0xffe6) || (c >= 0x1f300 && c <= 0x1faff) || (c >= 0x20000 && c <= 0x3fffd) ? 2 : 1
}

function textCells(text) {
  var n = 0
  for (var ch of String(text)) n += charCells(ch)
  return n
}

// Word-wrap to `cols` cells, breaking words that are longer than a row.
function wrap(text, cols) {
  cols = Math.max(2, Math.floor(cols))
  var rows = [], row = "", used = 0
  var words = String(text || "").split(/\s+/).filter(function(w) { return w !== "" })
  for (var i = 0; i < words.length; i++) {
    var word = words[i], size = textCells(word)
    if (used > 0 && used + 1 + size > cols) { rows.push(row); row = ""; used = 0 }
    if (used > 0) { row += " "; used++ }
    if (used + size <= cols) { row += word; used += size; continue }
    for (var ch of word) {
      var w = charCells(ch)
      if (used + w > cols) { rows.push(row); row = ""; used = 0 }
      row += ch
      used += w
    }
  }
  if (row !== "" || rows.length === 0) rows.push(row)
  return rows
}

// Split wrapped rows into the part already sung and the rest.
function sing(rows, fraction) {
  var total = 0, i
  for (i = 0; i < rows.length; i++) total += Array.from(rows[i]).length
  var left = Math.round(clamp(fraction, 0, 1) * total), out = []
  for (i = 0; i < rows.length; i++) {
    var chars = Array.from(rows[i]), n = Math.min(left, chars.length)
    out.push({ sung: chars.slice(0, n).join(""), rest: chars.slice(n).join("") })
    left -= n
  }
  return out
}

// Stretch or shrink audio levels to `n` columns.
function resample(levels, n) {
  var out = []
  for (var i = 0; i < n; i++) {
    if (!levels || levels.length === 0) { out.push(0); continue }
    var p = n > 1 ? i * (levels.length - 1) / (n - 1) : 0
    var a = Math.floor(p), b = Math.min(levels.length - 1, a + 1)
    out.push(levels[a] + (levels[b] - levels[a]) * (p - a))
  }
  return out
}

// A made-up spectrum for when cava isn't installed: a few drifting waves.
function idleLevels(n, t) {
  var out = []
  for (var i = 0; i < n; i++) {
    var v = 0.42 + 0.26 * Math.sin(i * 0.55 + t * 2.1) + 0.2 * Math.sin(i * 1.3 - t * 3.2) + 0.12 * Math.sin(i * 2.9 + t * 5)
    out.push(clamp(v * (1 - 0.35 * i / Math.max(1, n)), 0.05, 1))
  }
  return out
}

function luminance(r, g, b) { return 0.299 * r + 0.587 * g + 0.114 * b }

// Average RGBA pixels (srcW x srcH) into n x n cells of [r, g, b] in 0..255.
function average(data, srcW, srcH, n) {
  var out = []
  for (var y = 0; y < n; y++) {
    var y0 = Math.floor(y * srcH / n), y1 = Math.max(y0 + 1, Math.floor((y + 1) * srcH / n))
    for (var x = 0; x < n; x++) {
      var x0 = Math.floor(x * srcW / n), x1 = Math.max(x0 + 1, Math.floor((x + 1) * srcW / n))
      var r = 0, g = 0, b = 0, c = 0
      for (var j = y0; j < y1; j++) for (var i = x0; i < x1; i++) {
        var k = (j * srcW + i) * 4
        r += data[k]; g += data[k + 1]; b += data[k + 2]; c++
      }
      out.push([r / c, g / c, b / c])
    }
  }
  return out
}

var BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

// Map cells to steps 0..steps-1 of a dark-to-light ramp with ordered
// dithering, after stretching the contrast so murky covers stay readable.
function dither(cells, n, steps) {
  var lum = cells.map(function(c) { return luminance(c[0], c[1], c[2]) })
  var sorted = lum.slice().sort(function(a, b) { return a - b })
  var lo = sorted[Math.floor(sorted.length * 0.02)], hi = sorted[Math.floor((sorted.length - 1) * 0.98)]
  var span = hi - lo
  return lum.map(function(l, i) {
    var v = span > 8 ? clamp((l - lo) / span, 0, 1) : l / 255
    var threshold = (BAYER[(Math.floor(i / n) % 4) * 4 + (i % n) % 4] + 0.5) / 16
    return clamp(Math.floor(v * (steps - 1) + threshold), 0, steps - 1)
  })
}

// Keyboard cursor in a list of `count`; -1 when it's empty.
function moveCursor(index, delta, count) {
  return count > 0 ? clamp(index + delta, 0, count - 1) : -1
}
