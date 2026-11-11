const fs = require('fs'), vm = require('vm'), assert = require('assert')
function load(f) { const o = {}; vm.createContext(o); vm.runInContext(fs.readFileSync(f, 'utf8').replace('.pragma library', ''), o); return o }
const P = load('Pinned.js'), U = load('Undo.js'), S = load('Support.js')
// ---- Pinned
assert.equal(P.valid('auto'), 'auto'); assert.equal(P.valid(3), 3); assert.equal(P.valid('10'), 10); assert.equal(P.valid(5), 5)
for (const bad of [4, 0, '4', 'x', null, undefined, 11, 3.5, '3.5', true]) assert.equal(P.valid(bad), null, String(bad))
assert.equal(P.resolve('auto', null), 5); assert.equal(P.resolve('auto', 7), 7); assert.equal(P.resolve(3, 7), 3); assert.equal(P.resolve('bad', null), 5)
assert.deepEqual(Array.from(P.ids(3)), [1, 2, 3]); assert.equal(P.ids(10).length, 10)
const cfg = c => JSON.stringify({ bar: { layout: { left: [{ id: 'omarchy.menu' }, c], right: [] } } })
assert.equal(P.barCount(cfg({ id: 'omarchy.workspaces' })), null)
assert.equal(P.barCount(cfg({ id: 'omarchy.workspaces', count: 8 })), 8)
assert.equal(P.barCount(cfg({ id: 'omarchy.workspaces', count: 0 })), null)
assert.equal(P.barCount(cfg({ id: 'omarchy.workspaces', count: 11 })), null)
assert.equal(P.barCount(cfg({ id: 'omarchy.workspaces', count: '8' })), null)
assert.equal(P.barCount('not json'), null); assert.equal(P.barCount('{}'), null)
// ---- Undo.neighbor
const A = { x: 10, y: 10, w: 500, h: 700 }
assert.deepEqual(JSON.parse(JSON.stringify(U.neighbor(A, [{ address: '0x2', x: 520, y: 10, w: 500, h: 700 }]))), { address: '0x2', dir: 'l' })
assert.deepEqual(JSON.parse(JSON.stringify(U.neighbor({ x: 520, y: 10, w: 500, h: 700 }, [{ address: '0x2', x: 10, y: 10, w: 500, h: 700 }]))), { address: '0x2', dir: 'r' })
assert.equal(U.neighbor({ x: 10, y: 10, w: 1000, h: 300 }, [{ address: '0x3', x: 10, y: 320, w: 1000, h: 300 }]).dir, 'u')
assert.equal(U.neighbor({ x: 10, y: 320, w: 1000, h: 300 }, [{ address: '0x3', x: 10, y: 10, w: 1000, h: 300 }]).dir, 'd')
assert.equal(U.neighbor(A, []), null); assert.equal(U.neighbor(A, [{ address: '0x2', x: 520, y: 10, w: 500, h: 700, floating: true }]), null)
assert.equal(U.neighbor(A, [{ address: '0x2', x: 900, y: 10, w: 100, h: 700 }]), null)     // not adjacent
assert.equal(U.neighbor(A, [{ address: '0x4', x: 520, y: 10, w: 400, h: 100 }, { address: '0x5', x: 520, y: 120, w: 400, h: 590 }]).address, '0x5')  // longest shared edge
assert.equal(U.movedText('Foot', 3), 'Moved Foot \u2192 3'); assert.equal(U.movedText('Foot', 3, 'floating'), 'Moved Foot \u2192 3 (floating)')
assert(U.validArgs('0xab12', 1, 3, 1, '', '')); assert(U.validArgs('0xab12', 1, 3, 0, '0xcd', 'l'))
assert(!U.validArgs('ab12', 1, 3, 1, '', '')); assert(!U.validArgs('0xab12', 0, 3, 1, '', '')); assert(!U.validArgs('0xab12', 1, 3, 1, '0xcd', 'x')); assert(!U.validArgs('0xab12', 1, 3, 1, 'zz', 'l'))
// ---- Support
const ver = v => JSON.stringify({ version: v, tag: 'v' + v })
const sup = (v, e) => JSON.parse(JSON.stringify(S.check(ver(v) + '\n---\n' + e)))
assert.deepEqual(sup('0.56.2', 'ok'), { state: 'ok', reason: '' })
assert.deepEqual(sup('0.55.0', 'ok\n'), { state: 'ok', reason: '' })
assert.deepEqual(sup('0.54.3', 'ok'), { state: 'unsupported', reason: 'version' })
assert.deepEqual(sup('0.9.1', 'ok'), { state: 'unsupported', reason: 'version' })
assert.deepEqual(sup('1.0.0', 'ok'), { state: 'ok', reason: '' })
assert.deepEqual(sup('0.56.2', 'unknown request'), { state: 'unsupported', reason: 'lua' })
assert.deepEqual(sup('0.56.2', ''), { state: 'unsupported', reason: 'lua' })
assert.deepEqual(sup('0.56.2', 'error: lua is not enabled'), { state: 'unsupported', reason: 'lua' })
assert.deepEqual(JSON.parse(JSON.stringify(S.check('nohyprctl\n'))), { state: 'unsupported', reason: 'nohyprctl' })
assert.equal(S.check('').state, 'unknown'); assert.equal(S.check('garbage').state, 'unknown'); assert.equal(S.check('{}\n---\nok').state, 'unknown')
assert.equal(S.parseVersion('v0.56.2')[1], 56); assert.equal(S.parseVersion('nope'), null)
assert(S.message('version').indexOf('0.55') > 0); assert(S.message('nohyprctl').indexOf('hyprctl') >= 0); assert(S.message('lua').indexOf('Lua') >= 0)
assert(S.shouldNotify('', '1.3.0')); assert(S.shouldNotify('1.2.0', '1.3.0')); assert(!S.shouldNotify('1.3.0', '1.3.0')); assert(S.shouldNotify('1.3.0', '')); assert(!S.shouldNotify('unknown', ''))
console.log('pinned/undo/support ok')

// ---- ringIds: the ring of one monitor
{
  const ws = (...a) => a.map(([id, monitor]) => ({ id, monitor }))
  const r = (n, w, m) => Array.from(P.ringIds(n, w, m))
  // single monitor: exactly 1..N (workspaces beyond N come from windows / the current one, not from here)
  assert.deepEqual(r(5, ws([1, 'A'], [2, 'A'], [7, 'A']), 'A'), [1, 2, 3, 4, 5])
  assert.deepEqual(r(3, [], 'A'), [1, 2, 3]); assert.deepEqual(r(5, null, 'A'), [1, 2, 3, 4, 5])
  // two monitors: pinned slots that live on the other monitor are left out; its own beyond N are added
  const two = ws([1, 'A'], [2, 'A'], [3, 'A'], [4, 'B'], [12, 'B'], [11, 'A'])
  assert.deepEqual(r(5, two, 'A'), [1, 2, 3, 5, 11]); assert.deepEqual(r(5, two, 'B'), [4, 5, 12])
  assert.deepEqual(r(10, ws([1, 'A'], [6, 'B'], [20, 'B']), 'B'), [2, 3, 4, 5, 6, 7, 8, 9, 10, 20])
  // unknown monitor name (not yet synced): nothing is excluded
  assert.deepEqual(r(3, two, ''), [1, 2, 3])
  // special / negative ids never count
  assert.deepEqual(r(3, ws([-98, 'B'], [0, 'B'], [1, 'A'], [2, 'B']), 'A'), [1, 3])
  console.log('ringIds ok')
}
