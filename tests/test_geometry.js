// node test_geometry.js  -- polar hit-testing vs drawn wedges, fixed spans + edge-flip
const fs = require('fs'), path = require('path'), vm = require('vm')
const src = fs.readFileSync(path.join(__dirname, '../Geometry.js'), 'utf8').replace(/^\.pragma.*$/m, '')
// Compile the QML JavaScript in this realm: crossing a vm context boundary for
// every geometry call dominates these millions of assertions in Node.
const g = vm.runInThisContext('(function () {\n' + src + '\n;return {pointerLocal,fullArc,ringScale,ringExtent,hubClamp,area,arcGap,layout,petalAt,drawnIndexAt,petalPath,seamPath,cardPlace,rectClearance,chipSlots,chipHit,wrap,wellRadius,wellAt,itemKind}\n})()')
const T = { innerR: 40, outerR: 92, hoverGrow: 6, maxScale: 1.7, hitSlop: 4, wellGap: 2, minPetalAngle: 0.42, driftMax: 3,
            edgeMargin: 8, chipSize: 34, chipGap: 6, chipMaxSpanDeg: 150, chipRowStep: 44, chipEdgeGap: 7, railWidth: 40 }
const W = 1280, H = 800
const A0 = g.area(W, H)
let fails = 0, checks = 0
const ok = (c, m) => { checks++; if (!c) { fails++; console.log('FAIL', m) } }

const spots = { center: [640, 400], top: [640, 20], bottom: [640, 785], left: [10, 400], right: [1270, 400],
                tl: [12, 12], tr: [1268, 12], bl: [12, 788], br: [1268, 788], nearTop: [300, 120] }
const hubFor = (x, y, n) => { const h = g.hubClamp(Math.max(28, Math.min(W - 28, x)), Math.max(28, Math.min(H - 28, y)), g.ringExtent(n, T), A0, T.edgeMargin); return [h.x, h.y] }
// the ring is a full circle at every pointer position; the whole bloom (every petal incl. hover growth, and the well) is on screen
for (const n of [4, 5, 6, 7, 8, 9, 11, 12, 14, 16]) for (const [name, [x, y]] of Object.entries(spots)) {
  const [hx, hy] = hubFor(x, y, n), K = g.ringScale(n, T)
  const arc = g.fullArc(0), lay = g.layout(n, arc, T, K)
  ok(arc.full && Math.abs(arc.span - 2 * Math.PI) < 1e-12, `${name} n=${n} ring is a full circle`)
  const ext = T.outerR * K + T.hoverGrow
  ok(hx - ext >= T.edgeMargin - 1e-9 && hx + ext <= W - T.edgeMargin + 1e-9 && hy - ext >= T.edgeMargin - 1e-9 && hy + ext <= H - T.edgeMargin + 1e-9, `${name} n=${n} bloom bounding circle on screen`)
  // every petal's bounding box (sampled outline, hovered radius) and the well on screen
  for (const [pi, p] of lay.entries()) for (const rr of [p.ro, p.roH]) {
    for (let k = 0; k <= 24; k++) {
      const a = p.a0 + (p.a1 - p.a0) * k / 24, px = hx + rr * Math.cos(a), py = hy + rr * Math.sin(a)
      ok(px >= T.edgeMargin - 1e-6 && px <= W - T.edgeMargin + 1e-6 && py >= T.edgeMargin - 1e-6 && py <= H - T.edgeMargin + 1e-6, `${name} n=${n} petal ${pi} r=${rr} off screen at ${px.toFixed(1)},${py.toFixed(1)}`)
    }
  }
  ok(hx - T.innerR * K >= 0 && hy - T.innerR * K >= 0 && hx + T.innerR * K <= W && hy + T.innerR * K <= H, `${name} n=${n} well on screen`)
  // pointer stays within the bloom's reach of the hub (the hub only slides inward)
  const px0 = Math.max(28, Math.min(W - 28, x)), py0 = Math.max(28, Math.min(H - 28, y))
  ok(Math.abs(hx - px0) <= ext + T.edgeMargin && Math.abs(hy - py0) <= ext + T.edgeMargin, `${name} n=${n} hub moved too far`)
  if (px0 >= ext + T.edgeMargin && px0 <= W - ext - T.edgeMargin && py0 >= ext + T.edgeMargin && py0 <= H - ext - T.edgeMargin) ok(hx === px0 && hy === py0, `${name} n=${n} interior pointer must stay the hub`)
  for (const strength of [0, 1]) for (let i = 0; i < n; i++) {
    const b = arc.span / n, aim = arc.start + arc.dir * (i + 0.5) * b
    let total = 0
    for (let k = 0; k < n; k++) { ok(lay[k].a1 > lay[k].a0, `${name} n=${n} s=${strength} petal ${k} degenerate`); total += lay[k].a1 - lay[k].a0 }
    ok(Math.abs(total - arc.span) < 1e-6, `${name} n=${n} total span ${total} != ${arc.span}`)
    for (let k = 0; k < n; k++) {
      ok(Math.abs((lay[k].a1 - lay[k].a0) - b) < 1e-9, `${name} n=${n} petal ${k} span changed`)
      ok(Math.abs(lay[k].ro - T.outerR * K) < 1e-9 && Math.abs(lay[k].roH - (T.outerR * K + 6)) < 1e-9, `${name} n=${n} petal ${k} radii`)
      ok(Math.abs(lay[k].mid - (arc.start + arc.dir * (k + 0.5) * b)) < 1e-9, `${name} n=${n} petal ${k} mid`)
    }
    const r = (T.innerR + T.outerR) / 2 * K
    ok(g.petalAt(r, aim, n, arc, T, K) === i, `${name} n=${n} petalAt centre ${i}`)
    ok(g.drawnIndexAt(r, aim, lay, T) === i, `${name} n=${n} s=${strength} drawn wedge at centre ${i}`)
  }
  // hit testing follows the clamped hub: a pointer placed on petal i's centre (relative to the hub) hits i; the orientation is fixed
  { const a2 = g.fullArc(), l2 = g.layout(n, a2, T, K)
    ok(a2.start === -Math.PI / 2 && a2.span === Math.PI * 2 && a2.dir === 1, 'ring orientation fixed: workspace 1 at 12 o\'clock')
    for (let i = 0; i < n; i++) {
      const r = (T.innerR + T.outerR) / 2 * K, mid = l2[i].mid, ptx = hx + r * Math.cos(mid), pty = hy + r * Math.sin(mid)
      ok(Math.abs(mid - (-Math.PI / 2 + (i + 0.5) * Math.PI * 2 / n)) < 1e-9, `${name} n=${n} petal ${i} at its fixed angle`)
      ok(g.petalAt(Math.hypot(ptx - hx, pty - hy), Math.atan2(pty - hy, ptx - hx), n, a2, T, K) === i, `${name} n=${n} hit petal ${i}`)
    }
  }
}
console.log('bloom stays whole and on screen: ' + Object.keys(spots).length + ' pointer positions x 6 ring sizes')
// dense sweep of pointer positions (incl. every pixel row/col along the borders)
{
  let bad = 0, cnt = 0
  for (const n of [7, 9]) {
    const ext = T.outerR * g.ringScale(n, T) + T.hoverGrow
    for (let x = 0; x <= W; x += 16) for (let y = 0; y <= H; y += 16) {
      const [hx, hy] = hubFor(x, y, n); cnt++
      if (hx - ext < T.edgeMargin - 1e-9 || hx + ext > W - T.edgeMargin + 1e-9 || hy - ext < T.edgeMargin - 1e-9 || hy + ext > H - T.edgeMargin + 1e-9) bad++
    }
  }
  ok(bad === 0, `dense sweep: ${bad} of ${cnt} hubs leave the bloom off screen`)
}
// tiny screen: hub is centred rather than leaving an edge
{ const h = g.hubClamp(5, 5, 98, g.area(150, 150), 8); ok(h.x === 75 && h.y === 75, 'screen smaller than the bloom: centred') }
// path strings are well formed
const lay = g.layout(7, { full: true, start: -Math.PI/2, span: 2*Math.PI, dir: 1 }, T, 1)
for (const p of lay) { const d = g.petalPath(100, 100, p.ri, p.ro, p.a0, p.a1, 2, 7); ok(/^M[\d. -]+A/.test(d) && !/NaN/.test(d), 'petalPath ' + d.slice(0, 40)) }

// ---- chip arc layout ------------------------------------------------------------------------------
{
  const pitch = T.chipSize + T.chipGap, margin = T.edgeMargin + T.railWidth / 2
  const clampHub = (x, y) => [Math.max(28, Math.min(W - 28, x)), Math.max(28, Math.min(H - 28, y))]
  const maxSpan = T.chipMaxSpanDeg * Math.PI / 180
  let nOff = 0, nTot = 0, nShift = 0
  for (const [name, [x0, y0]] of Object.entries(spots)) {
    for (const n of [4, 6, 7, 11]) {
      const [hx, hy] = hubFor(x0, y0, n)
      const arc = g.fullArc(0)
      const K = g.ringScale(n, T)
      const rc = (T.outerR * K + T.hoverGrow) + T.chipEdgeGap + T.chipSize / 2
      for (let pi = 0; pi < n; pi++) {
        const mid = arc.start + arc.dir * (pi + 0.5) * arc.span / n
        for (let cnt = 1; cnt <= 14; cnt++) {
          const s = g.chipSlots(cnt, mid, rc, hx, hy, A0, T), tag = `${name} n=${n} petal ${pi} cnt=${cnt}`
          ok(s.length === cnt, `${tag} slot count ${s.length}`)
          nTot++
          // concentric: every chip on a circle around the hub, radius rc + row*step; row 0 is the petal arc
          for (const c of s) {
            ok(Math.abs(Math.hypot(c.x, c.y) - c.r) < 1e-6, `${tag} chip not at its radius`)
            ok(Math.abs(c.r - (rc + c.row * T.chipRowStep)) < 1e-6, `${tag} chip radius`)
            // clear of the swollen petal: inner chip edge beyond outer edge by ~chipEdgeGap
            const edge = (T.outerR * K + T.hoverGrow)
            ok(c.r - T.chipSize / 2 >= edge + T.chipEdgeGap - 1e-6 && c.r - T.chipSize / 2 <= edge + T.chipEdgeGap + T.chipRowStep * 14, `${tag} chip overlaps petal`)
          }
          ok(Math.abs(s[0].r - T.chipSize / 2 - (T.outerR * K + T.hoverGrow) - T.chipEdgeGap) < 1e-6, `${tag} edge gap not 7px`)
          // no overlaps; constant arc pitch between neighbours in a row; fan <= max span
          for (let a = 0; a < cnt; a++) for (let b = a + 1; b < cnt; b++)
            ok(Math.hypot(s[a].x - s[b].x, s[a].y - s[b].y) >= T.chipSize + 2, `${tag} chips ${a},${b} overlap`)
          for (let a = 1; a < cnt; a++) if (s[a].row === s[a - 1].row)
            ok(Math.abs(Math.abs(g.wrap(s[a].ang - s[a - 1].ang)) * s[a].r - pitch) < 1e-6, `${tag} pitch not constant`)
          const row0 = s.filter(c => c.row === 0)
          ok((row0.length - 1) * pitch / rc <= maxSpan + 1e-9, `${tag} row 0 fans beyond max span`)
          // symmetric around the petal centre when the fan was not shifted
          if (Math.abs(s.shift) < 1e-12) for (const row of new Set(s.map(c => c.row))) {
            const rr = s.filter(c => c.row === row), c0 = rr.reduce((p, c) => p + c.ang, 0) / rr.length
            ok(Math.abs(g.wrap(c0 - mid)) < 1e-9, `${tag} row ${row} not symmetric about petal centre`)
          }
          // on screen (center fan within the edge margin) -- required whenever the unshifted fan fits at all
          const offs = s.map(c => { const px = hx + c.x, py = hy + c.y; return Math.max(0, margin - px, px - (W - margin), margin - py, py - (H - margin)) })
          const worst = Math.max(...offs)
          if (cnt <= 4 || name === 'center') ok(worst <= 1.0, `${tag} chip off screen by ${worst.toFixed(1)}px (shift ${(s.shift*180/Math.PI).toFixed(1)}deg)`)
          if (worst > 1.0) nOff++
          if (Math.abs(s.shift) > 1e-9) nShift++
          // shifted fan stays as close to centred as possible: backing off 1 deg toward the petal centre puts a chip off screen
          if (Math.abs(s.shift) > 2 * Math.PI / 180 && worst <= 1.0) {
            const d = -Math.sign(s.shift) * Math.PI / 180
            const back = s.map(c => { const a2 = c.ang + d, px = hx + c.r * Math.cos(a2), py = hy + c.r * Math.sin(a2); return Math.max(0, margin - px, px - (W - margin), margin - py, py - (H - margin)) })
            ok(Math.max(...back) > 0.5, `${tag} shift ${(s.shift*180/Math.PI).toFixed(1)}deg is larger than needed`)
          }
          // hit test: every chip centre (and its rim) resolves to itself; empty space does not
          for (let a = 0; a < cnt; a++) {
            ok(g.chipHit(s[a].r, s[a].ang, s, T.chipSize / 2 + 2) === a, `${tag} chipHit centre ${a}`)
            ok(g.chipHit(s[a].r + T.chipSize / 2 - 1, s[a].ang, s, T.chipSize / 2 + 2) === a, `${tag} chipHit rim ${a}`)
            ok(g.chipHit(s[a].r, s[a].ang, s, T.chipSize / 2 + 2, s.map((_, i) => i !== a)) !== a, `${tag} chipHit allowed mask ${a}`)
          }
          ok(g.chipHit(rc - T.chipSize - 10, mid, s, T.chipSize / 2 + 2) === -1, `${tag} chipHit inside petal area`)
        }
      }
    }
  }
  console.log(`chip arcs: ${nTot} layouts, ${nShift} shifted, ${nOff} still partly off screen (overflow counts at screen edges)`)
  // explicit: centre hub, 5 chips -> single arc centred on the petal, wider than the petal when many
  {
    const mid = -Math.PI / 2, rc = 110, s = g.chipSlots(5, mid, rc, 640, 400, A0, T)
    ok(Math.abs(s.shift) < 1e-12 && s.every(c => c.row === 0), 'centre 5 chips single unshifted arc')
    ok(Math.abs(s[2].ang - mid) < 1e-9 && Math.abs(s[0].ang + s[4].ang - 2 * mid) < 1e-9, 'centre 5 chips symmetric')
    const m8 = g.chipSlots(9, mid, rc, 640, 400, A0, T)
    ok(Math.max(...m8.map(c => c.row)) === 1 && m8.filter(c => c.row === 0).length === 8, 'overflow: 9 chips -> 8 on the arc + 1 on the next arc')
    // near the right edge the fan shifts toward the screen and stays on screen
    const e = g.chipSlots(5, 0, rc, 1270, 400, A0, T)
    ok(e.shift !== 0 && e.every(c => 1270 + c.x <= W - margin + 1), 'right-edge fan shifts on screen')
    ok(Math.abs(g.wrap(e[2].ang - 0)) > 0.3, 'right-edge fan moved off the offscreen side')
  }
}

// ---- seam wedge paths ------------------------------------------------------------------------------
{
  const lay2 = g.layout(7, { full: true, start: -Math.PI / 2, span: 2 * Math.PI, dir: 1 }, T, 1)
  for (const p of lay2) {
    for (const roExtra of [0, 6]) {
      const d = g.seamPath(100, 100, p.ri, p.ro + roExtra, p.a0, p.a1, 8)
      ok(/^M[\d. -]+A/.test(d) && !/NaN/.test(d) && /Z$/.test(d), 'seamPath well formed ' + d.slice(0, 40))
    }
  }
  ok(g.seamPath(0, 0, 40, 41, 0, 1, 8) === '', 'seamPath degenerate -> empty')
  ok(g.seamPath(0, 0, 40, 90, 1, 1, 8) === '', 'seamPath zero span -> empty')
}

// ---- settings card placement (ring never rotates) -------------------------------------------------------
{
  const cw = [286, 300], ch = 252, GAP = 10, M = 12
  const spots2 = Object.assign({}, spots, { edgeTop: [640, 30], edgeLeft: [30, 400], edgeRight: [1250, 400], edgeBottom: [640, 770], nearTL: [60, 60], nearBR: [1220, 740], nearTR: [1210, 90], nearBL: [80, 720] })
  const pos = Object.entries(spots2).map(([k, v]) => [k, v[0], v[1]])
  for (let x = 4; x <= 1276; x += 64) for (let y = 4; y <= 796; y += 64) pos.push([`grid${x},${y}`, x, y])
  for (const x of [0, 2, 1278, 1280]) for (const y of [0, 2, 400, 798, 800]) pos.push([`border${x},${y}`, x, y])
  let n = 0, onAxis = 0, off = 0, worstAng = 0, minGap = 1e9, maxGap = 0, fb = 0
  const mids = new Set()
  for (const w of cw) for (const [name, x0, y0] of pos) for (const cnt of [4, 5, 6, 7, 8, 9, 11, 14]) {
    const [hx, hy] = hubFor(x0, y0, cnt), K = g.ringScale(cnt, T), R = T.outerR * K + T.hoverGrow
    const lay = g.layout(cnt, g.fullArc(), T, K), sp = lay[cnt - 1]
    mids.add(cnt + ':' + sp.mid.toFixed(9))
    const p = g.cardPlace(hx, hy, R, sp.mid, w, ch, GAP, A0, M)
    const tag = `${name} n=${cnt} w=${w}`
    n++
    if (!p.fits) { fb++; continue }
    ok(p.x >= M - 1e-9 && p.y >= M - 1e-9 && p.x + w <= W - M + 1e-9 && p.y + ch <= H - M + 1e-9, `card on screen ${tag}`)
    const clr = g.rectClearance(hx, hy, p.x, p.y, w, ch)
    ok(clr >= R + GAP - 1e-6 && clr <= R + GAP + 1e-6, `card exactly cardGap from the ring incl. hover growth ${tag} (${clr})`)
    minGap = Math.min(minGap, clr - R); maxGap = Math.max(maxGap, clr - R)
    ok(g.rectClearance(hx + 3, hy + 3, p.x, p.y, w, ch) >= R + GAP - 4.3, `card clear under drift ${tag}`)
    // angle: the gear's own axis when it fits there; always the closest fitting angle (1 deg resolution)
    const dA = Math.abs(Math.atan2(Math.sin(p.ang - sp.mid), Math.cos(p.ang - sp.mid)))
    worstAng = Math.max(worstAng, dA)
    if (dA < 1e-9) onAxis++; else off++
    // independent check: no closer angle (1 deg steps) has a fully on-screen card at cardGap from the ring
    for (let k = 0; k * Math.PI / 180 < dA - 1.01 * Math.PI / 180; k++) for (const sg of [-1, 1]) {
      const a = sp.mid + sg * k * Math.PI / 180, ux = Math.cos(a), uy = Math.sin(a)
      let lo = 0, hi = R + GAP + 300; for (let i = 0; i < 50; i++) { const m = (lo + hi) / 2; if (g.rectClearance(hx, hy, hx + ux * m - w / 2, hy + uy * m - ch / 2, w, ch) >= R + GAP) hi = m; else lo = m }
      const x = hx + ux * hi - w / 2, y = hy + uy * hi - ch / 2
      ok(!(x >= M && y >= M && x + w <= W - M && y + ch <= H - M), `a closer angle fits but was not chosen ${tag}`)
    }
  }
  ok(mids.size === 8, 'gear petal angle identical in every position (one per ring size)')
  { // open centre: the card sits on the gear's own axis, cardGap beyond the grown petal, centred on it
    const [hx, hy] = [640, 400], K = g.ringScale(6, T), R = T.outerR * K + T.hoverGrow, mid = -Math.PI / 2 + 5.5 * Math.PI * 2 / 6
    const p = g.cardPlace(hx, hy, R, mid, 286, ch, GAP, A0, M)
    ok(Math.abs(p.ang - mid) < 1e-9 && Math.abs(g.rectClearance(hx, hy, p.x, p.y, 286, ch) - (R + GAP)) < 1e-6, 'centre: gear axis, cardGap')
    ok(Math.abs((p.x + 286 / 2 - hx) * Math.sin(mid) - (p.y + ch / 2 - hy) * Math.cos(mid)) < 1e-6, 'centre: card centred on the gear axis') }
  { // tie: a gear straight up at the top edge has equal angles either side; the card goes to the side nearer the screen centre
    const hx = 300, hy = 110, R = 98 + 6
    const pl = g.cardPlace(hx, hy, R, -Math.PI / 2, 286, ch, GAP, A0, M), pr = g.cardPlace(1280 - hx, hy, R, -Math.PI / 2, 286, ch, GAP, A0, M)
    ok(pl.x + 103 > hx && pr.x + 103 < 1280 - hx, 'tie goes toward the screen centre (mirror symmetric)') }
  console.log(`card placement: ${n} cases (${n - fb} placed, ${fb} fallback), ${onAxis} on the gear's axis, ${off} moved around the ring (max ${(worstAng * 180 / Math.PI).toFixed(0)} deg), gap to ring ${minGap.toFixed(3)}..${maxGap.toFixed(3)} (want ${GAP})`)
}

// ---- reserved areas (Omarchy's bar): everything stays inside the USABLE area (screen minus reserved insets), margin inside it
{
  const insets = { 'left bar 48': [48, 0, 0, 0], 'left 36': [36, 0, 0, 0], 'top bar 30': [0, 30, 0, 0], 'left+top': [48, 30, 0, 0], 'right+bottom': [0, 0, 40, 28], 'all four': [36, 24, 36, 24] }
  const M = T.edgeMargin, cw = [286, 300], ch = 252, GAP = 10, CM = 12
  let n = 0, bad = 0
  const chk = (c, msg) => { n++; ok(c, msg) }
  for (const [iname, res] of Object.entries(insets)) {
    const A = g.area(W, H, res)
    chk(A.x0 === res[0] && A.y0 === res[1] && A.x1 === W - res[2] && A.y1 === H - res[3], `${iname} area rect`)
    const pts = [[640, 400], [4, 4], [4, 400], [4, 796], [1276, 4], [1276, 796], [640, 4], [640, 796], [1276, 400], [60, 60], [100, 700], [40, 300]]
    for (const cnt of [4, 6, 9, 11, 14]) for (const [x, y] of pts) {
      const K = g.ringScale(cnt, T), ext = g.ringExtent(cnt, T)
      const h = g.hubClamp(Math.max(28, Math.min(W - 28, x)), Math.max(28, Math.min(H - 28, y)), ext, A, M)
      const tag = `${iname} n=${cnt} @${x},${y}`
      chk(h.x - ext >= A.x0 + M - 1e-9 && h.x + ext <= A.x1 - M + 1e-9 && h.y - ext >= A.y0 + M - 1e-9 && h.y + ext <= A.y1 - M + 1e-9, `${tag} bloom inside usable area`)
      const lay = g.layout(cnt, g.fullArc(), T, K)
      for (const p of lay) for (const rr of [p.ro, p.roH]) for (let k = 0; k <= 12; k++) {
        const a = p.a0 + (p.a1 - p.a0) * k / 12, px = h.x + rr * Math.cos(a), py = h.y + rr * Math.sin(a)
        chk(px >= A.x0 + M - 1e-6 && px <= A.x1 - M + 1e-6 && py >= A.y0 + M - 1e-6 && py <= A.y1 - M + 1e-6, `${tag} petal outline inside`)
      }
      // chips (every petal, several counts): centres and the glass rail edge (railWidth/2) inside the usable area
      for (const [pi, p] of lay.entries()) if (pi % 2 === 0 || pi === cnt - 1) for (const c of [1, 6]) {
        const rc = p.roH + T.chipEdgeGap + T.chipSize / 2, s = g.chipSlots(c, p.mid, rc, h.x, h.y, A, T)
        for (const q of s) {
          const sx = h.x + q.x, sy = h.y + q.y, m = T.edgeMargin + T.railWidth / 2
          if (!(sx >= A.x0 + m - 1 && sx <= A.x1 - m + 1 && sy >= A.y0 + m - 1 && sy <= A.y1 - m + 1)) bad++
        }
      }
      // settings card (gear = last petal)
      const R = T.outerR * K + T.hoverGrow, sp = lay[cnt - 1]
      for (const w of cw) {
        const p = g.cardPlace(h.x, h.y, R, sp.mid, w, ch, GAP, A, CM)
        chk(p.fits, `${tag} card fits`)
        chk(p.x >= A.x0 + CM - 1e-9 && p.y >= A.y0 + CM - 1e-9 && p.x + w <= A.x1 - CM + 1e-9 && p.y + ch <= A.y1 - CM + 1e-9, `${tag} card inside usable area`)
        chk(Math.abs(g.rectClearance(h.x, h.y, p.x, p.y, w, ch) - (R + GAP)) < 1e-6, `${tag} card exactly cardGap from the ring`)
      }
    }
  }
  ok(bad === 0, `chips partly outside the usable area: ${bad}`)
  { const A = g.area(W, H, [48, 0, 0, 0]), h = g.hubClamp(4, 400, g.ringExtent(6, T), A, M)
    ok(h.x === 48 + g.ringExtent(6, T) + M, 'left bar: hub x = bar + ring + margin') }
  { const A = g.area(W, H, [0, 30, 0, 0]), h = g.hubClamp(640, 4, g.ringExtent(6, T), A, M)
    ok(h.y === 30 + g.ringExtent(6, T) + M, 'top bar: hub y = bar + ring + margin') }
  { const A = g.area(W, H, null); ok(A.x0 === 0 && A.y1 === H, 'no reserved info = full screen')
    const B = g.area(W, H, [-5, 'x', undefined, NaN]); ok(B.x0 === 0 && B.y0 === 0 && B.x1 === W && B.y1 === H, 'invalid insets ignored') }
  console.log(`reserved areas: ${n} checks over ${Object.keys(insets).length} inset sets, ${fails} total failures`)
}

// centre well: radius = drawn well (innerR*k - wellGap); the petals win the few px where hit zones overlap
for (const n of [4, 5, 6, 7, 9, 11, 12, 14]) {
  const K = g.ringScale(n, T), arc = g.fullArc(), wr = T.innerR * K - T.wellGap
  ok(Math.abs(g.wellRadius(T, K) - wr) < 1e-12, `n=${n} well radius is the drawn radius`)
  ok(g.itemKind(0, 0, n, arc, T, K).kind === 'well', `n=${n} centre is the well`)
  ok(g.itemKind(wr, 1, n, arc, T, K).kind === 'well' || g.petalAt(wr, 1, n, arc, T, K) >= 0, `n=${n} well edge`)
  ok(g.wellAt(wr, T, K) && !g.wellAt(wr + 0.01, T, K), `n=${n} well hit ends exactly at the well radius`)
  for (let a = -Math.PI; a < Math.PI; a += 0.013) {
    for (let r = 0; r <= T.outerR * K + 10; r += 0.25) {
      const h = g.itemKind(r, a, n, arc, T, K), p = g.petalAt(r, a, n, arc, T, K)
      ok((h.kind === 'petal') === (p >= 0), `n=${n} r=${r} petal wins`)
      ok(!(h.kind === 'well' && p >= 0), `n=${n} r=${r} never both`)
      if (r <= T.innerR * K - T.hitSlop - 1e-9) ok(h.kind === 'well', `n=${n} r=${r} below the petal inner edge is the well`)
      if (r > wr && p < 0) ok(h.kind === 'none', `n=${n} r=${r} gap outside well and petals is none`)
    }
  }
  // the petal inner edge (drawn at innerR*k) is petal territory; just inside the well radius, away from the overlap zone, is well
  ok(g.itemKind(T.innerR * K + 0.5, -Math.PI / 2 + 0.1, n, arc, T, K).kind === 'petal', `n=${n} petal inner edge is a petal`)
  ok(g.itemKind(wr - 3, -Math.PI / 2 + 0.1, n, arc, T, K).kind === 'well', `n=${n} just inside the well is the well`)
  ok(g.itemKind(T.innerR * K - T.hitSlop, -Math.PI / 2 + 0.1, n, arc, T, K).kind === 'petal', `n=${n} overlap px: petal wins`)
}
// ---- monitors: logical size = physical / scale (odd sizes included), non-zero / negative layout origins, per-monitor reserved insets.
// Every drawn thing is screen-local; the origin only enters through pointerLocal (global pointer -> local).
{
  const mons = [ ['1920x1080@1.0', 1920, 1080], ['1920x1080@1.25', 1536, 864], ['1920x1080@2.0', 960, 540], ['1920x1200@1.5', 1280, 800],
                 ['2560x1440@1.0', 2560, 1440], ['2560x1600@1.5 (odd)', 1706.6667, 1066.6667], ['1366x768@1.0', 1366, 768], ['2560x1440@1.25', 2048, 1152],
                 ['3840x2160@2.0', 1920, 1080], ['3840x2160@1.5', 2560, 1440], ['1707x1067 (odd int)', 1707, 1067], ['1001x601 (odd)', 1001, 601] ]
  const origins = [[0, 0], [1280, -140], [-1920, 120], [-2561, -1441]]
  const insets = [[0, 0, 0, 0], [48, 0, 0, 0], [0, 30, 0, 0], [0, 0, 40, 28], [36, 24, 36, 24]]
  let n = 0
  const chk = (c, m) => { n++; ok(c, m) }
  for (const [mname, w, h] of mons) for (const res of insets) {
    const A = g.area(w, h, res), M = T.edgeMargin
    chk(Math.abs(A.x1 - A.x0 - (w - res[0] - res[2])) < 1e-9 && Math.abs(A.y1 - A.y0 - (h - res[1] - res[3])) < 1e-9, `${mname} usable size`)
    for (const cnt of [4, 6, 12]) {
      const K = g.ringScale(cnt, T), ext = g.ringExtent(cnt, T), lay = g.layout(cnt, g.fullArc(), T, K)
      for (const [fx, fy] of [[0, 0], [1, 0], [0, 1], [1, 1], [.5, .5], [.5, 0], [0, .5], [.13, .87]]) for (const [ox, oy] of origins) {
        const scr = { x: ox, y: oy }
        // global pointer anywhere on this monitor (incl. its very corner pixel) -> local -> hub
        const gx = ox + Math.floor(fx * (w - 1)), gy = oy + Math.floor(fy * (h - 1))
        const pl = g.pointerLocal(gx, gy, scr, A, 28)
        chk(pl.x >= A.x0 + 28 - 1e-9 && pl.x <= A.x1 - 28 + 1e-9 && pl.y >= A.y0 + 28 - 1e-9 && pl.y <= A.y1 - 28 + 1e-9, `${mname} origin ${ox},${oy} pointer local inside`)
        // a pointer already inside the safe area maps to exactly global - origin (no shift from the origin)
        if (gx - ox >= A.x0 + 28 && gx - ox <= A.x1 - 28) chk(Math.abs(pl.x - (gx - ox)) < 1e-9, `${mname} origin ${ox},${oy} x = global - origin`)
        if (gy - oy >= A.y0 + 28 && gy - oy <= A.y1 - 28) chk(Math.abs(pl.y - (gy - oy)) < 1e-9, `${mname} origin ${ox},${oy} y = global - origin`)
        const hb = g.hubClamp(pl.x, pl.y, ext, A, M)
        // translating the origin changes nothing local: same hub for the same local pointer
        const hb2 = g.hubClamp(g.pointerLocal(gx + 777, gy - 333, { x: ox + 777, y: oy - 333 }, A, 28).x, g.pointerLocal(gx + 777, gy - 333, { x: ox + 777, y: oy - 333 }, A, 28).y, ext, A, M)
        chk(hb.x === hb2.x && hb.y === hb2.y, `${mname} hub independent of the layout origin`)
        if (A.x1 - A.x0 >= 2 * (ext + M) && A.y1 - A.y0 >= 2 * (ext + M)) {
          chk(hb.x - ext >= A.x0 + M - 1e-9 && hb.x + ext <= A.x1 - M + 1e-9 && hb.y - ext >= A.y0 + M - 1e-9 && hb.y + ext <= A.y1 - M + 1e-9, `${mname} n=${cnt} bloom inside usable area at ${fx},${fy}`)
          for (const p of lay) for (let k = 0; k <= 6; k++) {
            const a = p.a0 + (p.a1 - p.a0) * k / 6, qx = hb.x + p.roH * Math.cos(a), qy = hb.y + p.roH * Math.sin(a)
            chk(qx >= A.x0 + M - 1e-6 && qx <= A.x1 - M + 1e-6 && qy >= A.y0 + M - 1e-6 && qy <= A.y1 - M + 1e-6, `${mname} n=${cnt} petal edge inside`)
          }
          if (cnt === 6 && ox === 1280) { const R = ext - (T.driftMax || 0), cp = g.cardPlace(hb.x, hb.y, R, lay[cnt - 1].mid, 286, 252, 10, A, 12)
          chk(cp.fits && cp.x >= A.x0 + 12 - 1e-9 && cp.y >= A.y0 + 12 - 1e-9 && cp.x + 286 <= A.x1 - 12 + 1e-9 && cp.y + 252 <= A.y1 - 12 + 1e-9, `${mname} n=${cnt} card inside @${fx},${fy}`) }
        }
      }
    }
  }
  // a point outside the monitor (stale cursor read) still maps to a hub inside the usable area
  { const A = g.area(960, 540), pl = g.pointerLocal(5000, -4000, { x: 1280, y: -140 }, A, 28); chk(pl.x === 960 - 28 && pl.y === 28, 'pointer off the monitor clamps inward') }
  console.log(`monitors: ${n} checks over ${mons.length} sizes x ${origins.length} origins x ${insets.length} inset sets`)
}
console.log(`${checks} checks, ${fails} failures`); process.exit(fails ? 1 : 0)
