const fs = require('fs'), vm = require('vm'), assert = require('assert')
function load(f) { const o = {}; vm.createContext(o); vm.runInContext(fs.readFileSync(f, 'utf8').replace('.pragma library', ''), o); return o }
const H = load('HyprLook.js')
const close = (a, b, e = 1e-6) => assert(Math.abs(a - b) <= e, a + ' != ' + b)
const J = v => JSON.parse(JSON.stringify(v))

// Full folds have a 100 ms floor; disabled animations retain the 80 ms fade.
close(H.closeDuration(1.5 / 3.81, false), 100)
close(H.closeDuration(2, false), 240)
close(H.closeDuration(1.5 / 3.81, true), 80)
close(H.foldDuration(1.5 / 3.81, false, 0.2), 100)
close(H.foldDuration(2, false, 0.5), 120)
close(H.foldDuration(1, true, 0.5), 40)

const beziers = [
  { name: 'easeOutQuint', X0: 0.23, Y0: 1, X1: 0.32, Y1: 1 }, { name: 'linear', X0: 0, Y0: 0, X1: 1, Y1: 1 },
  { name: 'default', X0: 0, Y0: 0.75, X1: 0.15, Y1: 1 }, { name: 'spring', X0: 0.3, Y0: 1.6, X1: 0.5, Y1: 1 }
]
const leaf = (name, o) => Object.assign({ name, overridden: true, bezier: 'easeOutQuint', enabled: true, speed: 3.81, style: '' }, o)
const raw = (leaves, opts) => ({ opts: opts || {}, animations: [leaves, beziers] })

// ---- animations: speed ratio, bezier, inheritance, disabled
let r = H.resolve(raw([leaf('layers'), leaf('global', { speed: 10, bezier: 'default' })]))
close(r.scale, 1); assert.equal(r.bezier, 'easeOutQuint'); assert.deepEqual(J(r.curve), [0.23, 1, 0.32, 1, 1, 1]); assert(r.animated)
r = H.resolve(raw([leaf('layers', { speed: 7.62 })]))
close(r.scale, 2); close(r.hoverScale, 2)
r = H.resolve(raw([leaf('layers', { speed: 15.24 })]))
close(r.scale, 4); close(r.hoverScale, 2, 0)          // hover clamps to 2x
r = H.resolve(raw([leaf('layers', { speed: 1.0 })]))
close(r.scale, 1 / 3.81); close(r.hoverScale, 0.5, 0)   // ... and to 0.5x
r = H.resolve(raw([leaf('layers', { overridden: false, speed: 0, bezier: '' }), leaf('global', { speed: 10, bezier: 'default' })]))
close(r.scale, 10 / 3.81); assert.equal(r.bezier, 'default'); assert.deepEqual(J(r.curve), [0, 0.75, 0.15, 1, 1, 1])   // inherited from global
r = H.resolve(raw([leaf('layers', { enabled: false })])); assert(!r.animated)
r = H.resolve(raw([leaf('layers')], { 'animations:enabled': false })); assert(!r.animated)
r = H.resolve(raw([leaf('layers', { overridden: false, speed: 0, bezier: '', enabled: true }), leaf('global', { enabled: false, speed: 10 })]))
assert(!r.animated)   // an un-overridden `layers` inherits everything from global, including `enabled`
r = H.resolve(raw([leaf('layers', { bezier: 'spring' })])); assert.equal(r.curve[3], 1); assert.equal(r.curve[1], 1.6)   // y > 1 passes through
r = H.resolve(raw([leaf('layers', { bezier: 'nope' })])); assert(!r.bezierKnown); assert.deepEqual(J(r.curve), [0.23, 1, 0.32, 1, 1, 1])
r = H.resolve(raw([leaf('layers', { speed: 4000 })])); close(r.scale, 10)
r = H.resolve(raw([leaf('layers', { speed: 0.001, overridden: true })], {}))   // speed 0 with an override falls to global (absent: leaf itself)
assert(r.scale >= 0.1)

// ---- layersIn / layersOut: own speed + bezier + enabled, inherited layersIn|Out -> layers -> global
const un = n => leaf(n, { overridden: false, speed: 0, bezier: '', enabled: true })
r = H.resolve(raw([leaf('layers', { speed: 3.81 }), leaf('layersIn', { speed: 4 }), leaf('layersOut', { speed: 1.5, bezier: 'linear' }), leaf('global', { speed: 10, bezier: 'default' })]))
close(r.scale, 1); close(r.inn.scale, 4 / 3.81); close(r.out.scale, 1.5 / 3.81)
assert.equal(r.inn.bezier, 'easeOutQuint'); assert.equal(r.out.bezier, 'linear'); assert.deepEqual(J(r.out.curve), [0, 0, 1, 1, 1, 1])
assert.equal(r.bezier, 'easeOutQuint'); assert(r.animated && r.animatedIn && r.animatedOut)   // hover keeps the `layers` leaf
let sm2 = H.summary(r); close(sm2.layersOut.speed, 1.5); assert.equal(sm2.layersIn.bezier, 'easeOutQuint'); assert.equal(sm2.layersOut.curve.length, 4)
// not overridden: inherit from layers, then from global
r = H.resolve(raw([leaf('layers', { speed: 7.62, bezier: 'default' }), un('layersIn'), un('layersOut'), leaf('global', { speed: 10, bezier: 'linear' })]))
close(r.inn.scale, 2); close(r.out.scale, 2); assert.equal(r.inn.bezier, 'default'); assert.equal(r.out.bezier, 'default')
r = H.resolve(raw([un('layers'), un('layersIn'), leaf('layersOut', { speed: 1.5, bezier: 'linear' }), leaf('global', { speed: 10, bezier: 'default' })]))
close(r.inn.scale, 10 / 3.81); assert.equal(r.inn.bezier, 'default'); close(r.scale, 10 / 3.81); close(r.out.scale, 1.5 / 3.81)
// missing leaves entirely behave like `layers`
r = H.resolve(raw([leaf('layers', { speed: 7.62 })])); close(r.inn.scale, 2); close(r.out.scale, 2)
// own enabled flag: a disabled layersOut = reduced close only; disabled layersIn = reduced open only; `layers` stays animated
r = H.resolve(raw([leaf('layers'), leaf('layersIn'), leaf('layersOut', { enabled: false })]))
assert(r.animated && r.animatedIn && !r.animatedOut)
r = H.resolve(raw([leaf('layers'), leaf('layersIn', { enabled: false }), leaf('layersOut')]))
assert(r.animated && !r.animatedIn && r.animatedOut)
// a disabled un-overridden layersOut inherits `enabled` from the chain (layers disabled -> all three off)
r = H.resolve(raw([leaf('layers', { enabled: false }), un('layersIn'), un('layersOut')])); assert(!r.animated && !r.animatedIn && !r.animatedOut)
// ... and an overridden, enabled layersIn beats a disabled layers
r = H.resolve(raw([leaf('layers', { enabled: false }), leaf('layersIn', { speed: 4 }), un('layersOut')])); assert(!r.animated && r.animatedIn && !r.animatedOut)
// animations:enabled false turns all three off
r = H.resolve(raw([leaf('layers'), leaf('layersIn'), leaf('layersOut')], { 'animations:enabled': false })); assert(!r.animated && !r.animatedIn && !r.animatedOut)
// bad bezier / garbage fall back to easeOutQuint per direction
r = H.resolve(raw([leaf('layers'), leaf('layersOut', { bezier: 'nope' })])); assert(!r.out.bezierKnown); assert.deepEqual(J(r.out.curve), [0.23, 1, 0.32, 1, 1, 1])
for (const bad of [null, {}, { animations: [[], []] }]) { r = H.resolve(bad); close(r.inn.scale, 1); close(r.out.scale, 1); assert(r.animatedIn && r.animatedOut); assert.deepEqual(J(r.out.curve), [0.23, 1, 0.32, 1, 1, 1]) }

// ---- defaults on garbage keep today's look
for (const bad of [null, undefined, {}, { opts: 5 }, { animations: 'x' }, { opts: {}, animations: [[], []] }]) {
  r = H.resolve(bad)
  assert(r.animated); close(r.scale, 1); close(r.opacity, 1); assert(!r.shadow.enabled); close(r.blurStrength, 1)
  assert.deepEqual(J(r.curve), [0.23, 1, 0.32, 1, 1, 1])
  for (const base of [0.32, 0.54, 0.66, 0.86]) close(H.fill(r, base), base)   // unchanged
}

// ---- ease
for (const c of [[0.23, 1, 0.32, 1], [0, 0, 1, 1], [0.3, 1.6, 0.5, 1]]) { close(H.ease(c, 0), 0); close(H.ease(c, 1), 1) }
close(H.ease([0, 0, 1, 1], 0.37), 0.37, 1e-4)
assert(H.ease([0.23, 1, 0.32, 1], 0.2) > 0.6)            // easeOutQuint is front-loaded
let prev = -1; for (let t = 0; t <= 1; t += 0.05) { const v = H.ease([0.23, 1, 0.32, 1], t); assert(v >= prev - 1e-9); prev = v }
let peak = 0; for (let t = 0; t <= 1; t += 0.01) peak = Math.max(peak, H.ease([0.3, 1.6, 0.5, 1], t)); assert(peak > 1.05)   // own overshoot

// ---- opacity + blur -> fill alpha
const strong = { opts: { 'decoration:active_opacity': 0.85, 'decoration:blur:enabled': true, 'decoration:blur:size': 5, 'decoration:blur:passes': 4 }, animations: [[], []] }
r = H.resolve(strong); close(r.blurStrength, 1)
close(H.fill(r, 0.66), 0.66 * 0.85); close(H.fill(r, 0.86), 0.86 * 0.85)
close(H.fill(r, 0.32), 0.32 * 0.85)                       // seams 0.272
close(H.fill(r, 0.54), 0.54 * 0.85)                       // well centre
// floor: nothing that must be blurred falls under ignore_alpha (0.2)
r = H.resolve({ opts: { 'decoration:active_opacity': 0.3, 'decoration:blur:size': 5, 'decoration:blur:passes': 4 } })
close(H.fill(r, 0.32), 0.22); close(H.fill(r, 0.66), 0.22 > 0.66 * 0.3 ? 0.22 : 0.66 * 0.3)
// blur off: denser, towards DENSE, then x opacity
r = H.resolve({ opts: { 'decoration:active_opacity': 1, 'decoration:blur:enabled': false } }); close(r.blurStrength, 0)
close(H.fill(r, 0.66), 0.85); close(H.fill(r, 0.32), 0.85); close(H.fill(r, 0.9), 0.9)   // never lowered
close(H.fill(r, 0.32, true), 0.32)                        // seams: no density boost
r = H.resolve({ opts: { 'decoration:active_opacity': 0.85, 'decoration:blur:enabled': false } }); close(H.fill(r, 0.66), 0.85 * 0.85)
// weak blur: proportional
r = H.resolve({ opts: { 'decoration:blur:size': 2, 'decoration:blur:passes': 4 } }); close(r.blurStrength, 0.5)
close(H.fill(r, 0.66), 0.66 + (0.85 - 0.66) * 0.5)
r = H.resolve({ opts: { 'decoration:blur:size': 4, 'decoration:blur:passes': 4 } }); close(r.blurStrength, 1); close(H.fill(r, 0.66), 0.66)
// monotonic: weaker blur never makes a fill thinner
let last = 0; for (let s = 16; s >= 0; s -= 2) { const a = H.fill(H.resolve({ opts: { 'decoration:blur:size': s, 'decoration:blur:passes': 1 } }), 0.54); assert(a >= last - 1e-9); last = a }

// ---- shadow
r = H.resolve({ opts: { 'decoration:shadow:enabled': true, 'decoration:shadow:range': 10, 'decoration:shadow:render_power': 2, 'decoration:shadow:color': 'ff000000 0deg', 'decoration:shadow:offset': [0, 4] } })
assert(r.shadow.enabled); close(r.shadow.range, 10); close(r.shadow.power, 2); close(r.shadow.colorAlpha, 1); close(r.shadow.alpha, 0.19); close(r.shadow.oy, 4)
r = H.resolve({ opts: { 'decoration:shadow:enabled': true, 'decoration:shadow:range': 3, 'decoration:shadow:color': '25ff8000 0deg' } })
close(r.shadow.alpha, 0x25 / 255); close(r.shadow.color.r, 1); close(r.shadow.color.g, 128 / 255); close(r.shadow.color.b, 0)
r = H.resolve({ opts: { 'decoration:shadow:enabled': false, 'decoration:shadow:range': 10 } }); assert(!r.shadow.enabled)
r = H.resolve({ opts: { 'decoration:shadow:enabled': true, 'decoration:shadow:range': 0 } }); assert(!r.shadow.enabled)
assert.equal(H.parseColor('zz'), null); close(H.parseColor('0xee1a1a1a').a, 0xee / 255)
// ring alphas follow the falloff, strictly decreasing outward, all under ignore_alpha
for (const [a, p, rng] of [[0.19, 2, 10], [0.145, 2, 3], [0.19, 4, 30], [0.19, 1, 2]]) {
  const n = H.shadowCount(rng), al = H.shadowAlphas(a, p, n)
  assert.equal(al.length, n)
  for (let k = 0; k < n; k++) { assert(al[k] < 0.2); if (k) assert(al[k] < al[k - 1]) }
  close(al[0], a * Math.pow(1 - 0.5 / n, p)); assert(al[n - 1] > 0)
}
assert.equal(H.shadowCount(1), 3); assert.equal(H.shadowCount(100), 14)
const sm = H.summary(H.resolve(strong)); assert.equal(sm.blur.size, 5); close(sm.activeOpacity, 0.85); assert(!sm.shadow.enabled); assert.equal(sm.curve.length, 4)
console.log('hyprlook ok')
