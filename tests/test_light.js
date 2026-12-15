// Light Omarchy themes (Light.js) + the settings card's segment widths. Run from the plugin root: node tests/test_light.js
const fs = require('fs'), vm = require('vm'), assert = require('assert')
const load = f => { const o = {}; vm.createContext(o); vm.runInContext(fs.readFileSync(f, 'utf8').replace('.pragma library', ''), o); return o }
const L = load('Light.js'), TR = load('Triggers.js')
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255)
const close = (a, b, e = 1e-9) => assert(Math.abs(a - b) <= e, a + ' != ' + b)

// mode parsing
assert.equal(L.parseMode('mode = "light"\n\naccent = "#1e66f5"'), 'light')
assert.equal(L.parseMode('  mode="dark"  # comment\n'), 'dark')
assert.equal(L.parseMode('accent = "#fff"'), '')
assert.equal(L.parseMode(null), '')
assert.equal(L.isLight('light', 0, 0, 0), true)
assert.equal(L.isLight('dark', 1, 1, 1), false)
assert.equal(L.isLight('', ...hex('#fafafa')), true)
assert.equal(L.isLight('', ...hex('#101315')), false)

// k <= 0 returns the very same array: dark themes stay bit-identical
const a = [0.1, 0.2, 0.3]
assert.strictEqual(L.mix(a, [1, 1, 1], 0), a)
assert.deepEqual(L.mix(a, [1, 1, 1], 1), [1, 1, 1])

// every real Omarchy theme: the colors.toml mode and the background-luminance fallback agree
const dir = '/usr/share/omarchy/themes'
let n = 0, lightN = 0, worstAccent = 99
const REF = 0.60, WANT = 4.5, INK = hex('#1c2026'), GLASS = hex('#eceef1')
const comp = (alpha, bg) => GLASS.map((c, i) => c * alpha + bg * (1 - alpha))   // light glass over a backdrop of channel value bg
for (const t of fs.existsSync(dir) ? fs.readdirSync(dir) : []) {
  const f = `${dir}/${t}/colors.toml`
  if (!fs.existsSync(f)) continue
  const txt = fs.readFileSync(f, 'utf8'), mode = L.parseMode(txt), g = k => hex(new RegExp('^' + k + '\\s*=\\s*"([^"]+)"', 'm').exec(txt)[1])
  const bg = g('background'), ac = g('accent')
  n++
  assert(mode, t + ' has a mode')
  assert.equal(L.isLight('', ...bg), mode === 'light', `${t}: luminance fallback agrees with mode`)
  if (mode !== 'light') continue
  lightN++
  // accent as the card derives it: hue kept, lightness lowered until 4.5:1 against the reference glass (or the 0.18 floor)
  const mx = Math.max(...ac), mn = Math.min(...ac), l = (mx + mn) / 2, d = mx - mn
  const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1))
  let h = 0
  if (d) { h = mx === ac[0] ? ((ac[1] - ac[2]) / d) % 6 : mx === ac[1] ? (ac[2] - ac[0]) / d + 2 : (ac[0] - ac[1]) / d + 4; h = (h < 0 ? h + 6 : h) / 6 }
  const rgb = L.accentOnLight(h, s, l, REF, WANT), cr = L.contrast(L.lum(...rgb), REF)
  assert(cr >= WANT - 0.05 || rgb.every(v => v < 0.35), `${t}: accent contrast ${cr.toFixed(2)}`)
  worstAccent = Math.min(worstAccent, cr)
  // ink on the light glass over the darkest and brightest backdrops (alpha 0.76 = 0.66 raised for light glass)
  for (const bgc of [0, 0.5, 1]) { const c = comp(0.76, bgc); assert(L.contrast(L.lum(...INK), L.lum(...c)) >= 7, `${t}: ink on glass over ${bgc}`) }
}
assert(n >= 10 && lightN >= 3, `themes seen ${n}, light ${lightN}`)

// settings card: every row's segments share segW * 2 px; each label fits its segment with >= 6 px either side at 12 px Inter Medium
// segW lives in Theme.qml (the theme block moved out of Service.qml)
const svc = fs.readFileSync('Theme.qml', 'utf8'), segW = +/readonly property real segW: (\d+)/.exec(svc)[1], total = segW * 2
const px = { 'Off': 16.0, 'Super+Mid': 57.6, 'Super+Alt+Mid': 78.6, 'Bloom': 35.6, 'Vertical': 42.8, 'Horizontal': 58.0, 'Neutral': 37.6, 'Omarchy': 47.7, 'Auto': 24.6, '3': 7.2, '5': 7.2, '10': 14.4, '3\u2191': 16.8, '4\u2191': 16.8 }
const rows = { mouse: TR.mice, gesture: TR.gestures, layout: [{ label: 'Bloom', w: 58 }, { label: 'Vertical', w: 65 }, { label: 'Horizontal', w: 81 }], theme: [{ label: 'Neutral', w: 1 }, { label: 'Omarchy', w: 1 }], pinned: ['Auto', '3', '5', '10'].map(l => ({ label: l, w: 1 })) }
for (const [k, opts] of Object.entries(rows)) {
  const sum = opts.reduce((x, o) => x + (o.w || 1), 0)
  if (k === 'mouse') assert.equal(sum, total, 'mouse weights fill the control exactly')
  for (const o of opts) {
    const w = (o.w || 1) / sum * total
    assert(px[o.label] !== undefined, 'width known for ' + o.label)
    assert(w - px[o.label] >= 12, `${k}/${o.label}: segment ${w.toFixed(1)} px for a ${px[o.label]} px label`)
  }
}
assert(!/fontSizeMode:\s*Text\.HorizontalFit;\s*minimumPixelSize:\s*8\s*\n\s*text: segItem/.test(svc), 'segment labels never shrink to fit')
assert(!/key: "hints"/.test(svc), 'no Hints row in the card')
console.log(`light: ${n} themes (${lightN} light), worst accent contrast ${worstAccent.toFixed(2)}:1 vs reference glass`)
