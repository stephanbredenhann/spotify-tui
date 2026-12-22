// Unit tests for Tui.js (pure logic, no QML). Run: node tests/tui.test.js
const fs = require('fs'), path = require('path'), assert = require('assert')
const read = f => fs.readFileSync(path.join(__dirname, '..', f), 'utf8')
eval(read('Tui.js').replace(/^\.pragma library\s*$/m, ''))

// gauges: some progress always shows, and full means full
assert.deepEqual([0, 0.001, 0.5, 0.999, 1, 5, NaN].map(f => filled(f, 10)), [0, 1, 5, 9, 10, 10, 0])
assert.equal(filled(0.5, 0), 0)
assert.equal(repeat("x", -3), "")

// wrapping: by cells, wide characters count double, long words break
assert.equal(textCells("ab夜"), 4)
assert.deepEqual(wrap("one two three", 7), ["one two", "three"])
assert.deepEqual(wrap("abcdefgh", 3), ["abc", "def", "gh"])
assert.deepEqual(wrap("夜に駆ける", 4), ["夜に", "駆け", "る"])
assert.deepEqual(wrap("", 10), [""])
for (const row of wrap("a much longer line with 夜に駆ける inside it and more", 9)) assert.ok(textCells(row) <= 9)

// karaoke split runs across rows
assert.deepEqual(sing(["ab", "cd"], 0.75), [{ sung: "ab", rest: "" }, { sung: "c", rest: "d" }])
assert.deepEqual(sing(["ab"], 0), [{ sung: "", rest: "ab" }])

// spectrum
assert.deepEqual(resample([0, 1], 3), [0, 0.5, 1])
assert.deepEqual(resample([], 2), [0, 0])
assert.ok(idleLevels(30, 1.7).every(v => v >= 0.05 && v <= 1))

// cover: averaging and dithering stay in range, contrast is stretched
const px = [0, 0, 0, 255, 0, 0, 0, 255, 200, 200, 200, 255, 200, 200, 200, 255]
assert.deepEqual(average(px, 2, 2, 1), [[100, 100, 100]])
const cells = Array.from({ length: 64 }, (_, i) => [i, i, i]), d = dither(cells, 8, 4)
assert.equal(d[0], 0); assert.equal(d[63], 3)
assert.ok(d.every(v => Number.isInteger(v) && v >= 0 && v <= 3))
assert.ok(dither([[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], 2, 4).every(v => v === 0))

assert.deepEqual([moveCursor(0, -1, 3), moveCursor(2, 1, 3), moveCursor(0, 1, 0)], [0, 2, -1])

// Song data is untrusted: every Text must be plain text.
for (const f of fs.readdirSync(path.join(__dirname, '..')).filter(f => f.endsWith('.qml'))) {
  const bare = read(f).split(/\bText \{/).slice(1)
  for (const block of bare) assert.ok(/^[^}]*textFormat: Text\.PlainText/.test(block), f + ": Text without PlainText")
}
// Every string the QML asks for exists in the catalog.
const en = JSON.parse(read('i18n/en.json'))
for (const f of ['BarWidget.qml', 'TuiCard.qml', 'TuiShareCard.qml'])
  for (const m of read(f).matchAll(/"((?:bar|box|state|like|key|volume|recent|lyrics|toast|share)\.[A-Za-z]+)"/g)) assert.ok(en[m[1]], f + ": " + m[1])
// Colors come only from the theme.
for (const f of fs.readdirSync(path.join(__dirname, '..')).filter(f => /^(Tui|Bar).*\.qml$/.test(f)))
  assert.ok(!/"#[0-9a-fA-F]{3,8}"/.test(read(f)), f + ": hard-coded color")
console.log("all Tui.js tests passed")
