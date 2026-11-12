// Cross-monitor shared edge and drag target geometry.
const fs = require('fs'), vm = require('vm'), path = require('path'), assert = require('assert')
const source = fs.readFileSync(path.join(__dirname, '../XMon.js'), 'utf8').replace(/^\.pragma.*$/m, '')
const ctx = {}; vm.runInNewContext(source + ';this.api={rect,segments,usableSegment,distance,near,nearest,inward,strip,hit}', ctx)
const g = ctx.api
const mon = (name, x, y, width, height, scale = 1, transform = 0, reserved = [0, 0, 0, 0]) => ({ name, x, y, width, height, scale, transform, reserved })
const a = mon('a', 0, 0, 1920, 1200, 1.5, 0, [28, 20, 0, 10])
const b = mon('b', 1280, 100, 800, 600)
const c = mon('c', 1280, 700, 600, 300)
const d = mon('d', -400, 0, 400, 800)
let edges = g.segments(a, [a, b, c, d])
assert.strictEqual(edges.length, 3)
assert.deepStrictEqual(JSON.parse(JSON.stringify(edges.map(e => [e.side, e.start, e.end, e.monitor]))), [['right', 100, 700, 'b'], ['right', 700, 800, 'c'], ['left', 0, 800, 'd']])
assert.strictEqual(g.usableSegment(edges[2], a).start, 20)
assert.strictEqual(g.usableSegment(edges[2], a).end, 790)
assert(g.near(edges[0], 1260, 120, false, 24, 80))
assert(!g.near(edges[0], 1250, 120, false, 24, 80))
assert(g.near(edges[0], 1250, 120, true, 24, 80))
assert(!g.near(edges[0], 1199, 120, true, 24, 80))
assert(!g.near(edges[0], 1279, 50, false, 24, 80))
let l = g.strip(edges[0], a, 5, {caption: 24, slot: 32, width: 32})
assert.strictEqual(g.hit(l, l.slots[2].x + 1, l.slots[2].y + 1, -1, 6), 2)
assert.strictEqual(g.hit(l, l.x + 1, l.y + 1, -1, 6), -1)
assert.strictEqual(g.hit(l, l.slots[0].x - 4, l.slots[0].y + 1, 0, 6), 0)
assert.strictEqual(g.segments(a, [a]).length, 0)
assert.strictEqual(g.segments(a, [a, mon('far', 1300, 0, 200, 200)]).length, 0)
let top = mon('top', 200, -600, 800, 600)
let te = g.segments(a, [top])[0]
assert.strictEqual(te.side, 'top'); assert.strictEqual(te.start, 200); assert.strictEqual(te.end, 1000)
let tl = g.strip(te, a, 3, {caption: 24, slot: 32, width: 32})
assert.strictEqual(tl.y, 20); assert.strictEqual(g.hit(tl, tl.slots[1].x + 1, tl.slots[1].y + 1, -1, 6), 1)
let rotated = mon('r', 1280, 0, 1200, 800, 1, 1)
assert.strictEqual(g.rect(rotated).w, 800); assert.strictEqual(g.rect(rotated).h, 1200)
assert.strictEqual(g.segments(a, [rotated])[0].end, 800)
// hysteresis: an open strip keeps its edge out to `exit`; a closed one opens only inside `enter`
const ed = { side: 'right', edge: 100, start: 0, end: 800, monitor: 'b' }
assert.strictEqual(g.nearest([ed], 90, 400, -1, 24, 80), 0)        // 10 px: opens
assert.strictEqual(g.nearest([ed], 60, 400, -1, 24, 80), -1)       // 40 px: stays closed
assert.strictEqual(g.nearest([ed], 60, 400, 0, 24, 80), 0)         // 40 px: an open strip stays
assert.strictEqual(g.nearest([ed], 10, 400, 0, 24, 80), -1)       // 90 px from the edge: beyond exit, the open strip retracts
assert.strictEqual(g.nearest([ed], 10, 400, -1, 24, 80), -1)
assert.strictEqual(g.nearest([ed], 20, 400, 0, 24, 80), 0)        // exactly 80 px: still open
assert.strictEqual(g.nearest([ed], 20, 400, -1, 24, 80), -1)      // closed: 80 px is outside enter (24)
assert.strictEqual(g.nearest([ed], 19, 900, 0, 24, 80), -1)        // off the shared segment (y beyond end): not near
assert.strictEqual(g.nearest([ed], 20, 900, 0, 24, 80), -1)
assert.strictEqual(g.nearest([ed], 100 - 179, 400, 0, 24, 80), -1) // 179 px to the left: beyond exit
// the nearer of two edges wins; an open one keeps its place
const ed2 = { side: 'bottom', edge: 800, start: 0, end: 1200, monitor: 'c' }
assert.strictEqual(g.nearest([ed, ed2], 99, 790, -1, 24, 80), 0)   // right edge 1 px away, bottom edge 10 px: right wins
assert.strictEqual(g.nearest([ed, ed2], 60, 795, -1, 24, 80), 1)   // bottom edge 5 px away, right edge 40 px: bottom
assert.strictEqual(g.nearest([ed, ed2], 60, 790, 0, 24, 80), 0)    // right stays open (40 px < exit)
assert.strictEqual(g.nearest([ed, ed2], 60, 790, 1, 24, 80), 1)
assert.strictEqual(g.nearest([ed, ed2], 60, 790, -1, 24, 80), 1)
// the inward side is the screen-centre side, opposite the neighbour
assert.deepStrictEqual(['left', 'right', 'top', 'bottom'].map(g.inward), ['right', 'left', 'bottom', 'top'])
// strips on every side: slots flush with the source edge, grown toward the screen centre only
const sA = mon('s', 500, 500, 800, 600)
function stripFor(side) {
    const e = g.segments(sA, [mon('n', side === 'right' ? 1300 : side === 'left' ? 300 : 500, side === 'bottom' ? 1100 : side === 'top' ? 300 : 500, 200, 200)])
        .find(x => x.side === side)
    return g.strip(e, sA, 3, {caption: 0, slot: 30, width: 30})
}
const sr = stripFor('right'), sl = stripFor('left'), sb = stripFor('bottom'), sw = stripFor('top')
assert.strictEqual(sr.x, 500 + 800 - 30); assert.strictEqual(sl.x, 500); assert.strictEqual(sb.y, 500 + 600 - 30); assert.strictEqual(sw.y, 500)
// the hovered slot's growth lands on the centre side: right strip grows left, bottom strip grows up
assert.strictEqual(g.hit(sr, sr.slots[1].x - 4, sr.slots[1].y + 5, 1, 6), 1)     // 4 px left of the slot: grown
assert.strictEqual(g.hit(sr, sr.slots[1].x - 4, sr.slots[1].y + 5, -1, 6), -1)   // not grown when not hovered
assert.strictEqual(g.hit(sr, sr.slots[1].x + sr.slots[1].w + 2, sr.slots[1].y + 5, 1, 6), -1) // never grows over the edge
assert.strictEqual(g.hit(sl, sl.slots[1].x + sl.slots[1].w + 4, sl.slots[1].y + 5, 1, 6), 1)  // left strip grows right
assert.strictEqual(g.hit(sb, sb.slots[2].x + 5, sb.slots[2].y - 4, 2, 6), 2)     // bottom strip grows up
assert.strictEqual(g.hit(sw, sw.slots[0].x + 5, sw.slots[0].y + sw.slots[0].h + 4, 0, 6), 0) // top strip grows down
// a strip that does not fit a short edge shrinks its slots, centred on the segment
const short = g.strip({ side: 'right', edge: 100, start: 0, end: 60, monitor: 'b' }, a, 5, {caption: 0, slot: 30, width: 30})
assert.strictEqual(short.slots.length, 5); assert.ok(Math.abs(short.slots[0].h - 8) < 1e-9)   // 40 px of usable edge / 5
console.log('cross-monitor geometry: passed')
