.pragma library
// Pure screen-coordinate geometry of the vertical layout (workspace column) and the horizontal one (workspace row). No QML types: node-testable.
// A row is the column mirrored on the diagonal: its layout has `horizontal` set, and the functions below flip it, work on the
// column and swap x / y in the answer. Only the chips differ: both layouts wrap them in horizontal rows.
// The caller owns lifecycle, interpolation and interaction state. All coordinates are screen px.
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
function flipArea(A) { return { x0: A.y0, y0: A.x0, x1: A.y1, y1: A.x1 } }
function flip(L) {
    return { x: L.y, y: L.x, width: L.height, height: L.width, offsets: L.offsets, isBreak: L.isBreak, count: L.count, size: L.size,
             direction: L.direction, anchor: L.anchor, horizontal: !L.horizontal }
}

// Column of `count` slots (workspaces, then '+', then the gear). `breaks` lists the item indices that start a
// new group (an 8 px separator before them instead of the slot gap). The column is placed so the centre of
// the full rail is centred on (px, py) when unclamped, and slides only as far as needed to stay inside the usable area A (screen minus reserved bars).
// direction: which way the screen centre lies (column: 1 = right, -1 = left; row: 1 = down, -1 = up). Chips and the card go there.
function row(px, py, count, anchor, A, T, breaks) { return flip(column(py, px, count, anchor, flipArea(A), T, breaks)) }
function column(px, py, count, anchor, A, T, breaks) {
    var size = T.slotSize, gap = T.slotGap, sep = T.separator
    var offsets = [], isBreak = [], offset = 0
    for (var i = 0; i < count; i++) {
        var brk = i > 0 && breaks && breaks.indexOf(i) >= 0
        if (i > 0) offset += brk ? sep : gap
        isBreak.push(brk)
        offsets.push(offset); offset += size
    }
    anchor = clamp(anchor, 0, Math.max(0, count - 1))
    var m = T.edgeMargin
    var y = clamp(py - offset / 2, A.y0 + m, Math.max(A.y0 + m, A.y1 - m - offset))
    var x = clamp(px - size / 2, A.x0 + m, Math.max(A.x0 + m, A.x1 - m - size))
    return { x: x, y: y, width: size, height: offset, offsets: offsets, isBreak: isBreak, count: count, size: size,
             direction: (x + size / 2 <= (A.x0 + A.x1) / 2) ? 1 : -1, anchor: anchor }
}
function itemCenter(L, i) {
    if (i < 0 || i >= L.count) return null
    var along = L.offsets[i] + L.size / 2, across = L.size / 2
    return L.horizontal ? { x: L.x + along, y: L.y + across } : { x: L.x + across, y: L.y + along }
}
// Drawn rect of slot i (before hover widening): hairline (T.slotHair) gaps between neighbours in a group.
// topInner / botInner: the slot has a neighbour in its group before / after it (above / below, or left / right in a row).
function slotRect(L, i, T) {
    if (L.horizontal) { var r = slotRect(flip(L), i, T); return { x: r.y, y: r.x, w: r.h, h: r.w, topInner: r.topInner, botInner: r.botInner } }
    var ext = (T.slotGap - T.slotHair) / 2
    var top = L.y + L.offsets[i], bot = top + L.size
    var topInner = i > 0 && !L.isBreak[i], botInner = i < L.count - 1 && !L.isBreak[i + 1]
    if (topInner) top -= ext
    if (botInner) bot += ext
    return { x: L.x, y: top, w: L.size, h: bot - top, topInner: topInner, botInner: botInner }
}
// Hit test. Vertical extents meet halfway across gaps/separators (no dead strips); the hovered slot is
// widened by T.hoverGrow toward the screen centre. Returns the item index or -1.
function hitTest(L, x, y, hovered, T) {
    if (L.horizontal) return hitTest(flip(L), y, x, hovered, T)
    for (var i = 0; i < L.count; i++) {
        var top = L.y + L.offsets[i], bot = top + L.size
        var yTop = i === 0 ? top : top - (L.offsets[i] - L.offsets[i - 1] - L.size) / 2
        var yBot = i === L.count - 1 ? bot : bot + (L.offsets[i + 1] - L.offsets[i] - L.size) / 2
        var extra = i === hovered ? T.hoverGrow : 0
        var left = L.x - (L.direction < 0 ? extra : 0)
        var right = L.x + L.width + (L.direction > 0 ? extra : 0)
        if (x >= left && x <= right && y >= yTop && y <= yBot) return i
    }
    return -1
}
// Outer (screen-centre-facing) edge of the fully widened slot: an x, or a y in a row.
function edgeX(L, T) {
    if (L.horizontal) L = flip(L)
    return L.direction > 0 ? L.x + L.width + T.hoverGrow : L.x - T.hoverGrow
}
// Where chips and their band spawn from: just inside the widened slot's centre-facing edge, at the slot's centre.
function spawnPoint(L, i, T) {
    var c = itemCenter(L, i)
    if (!c) return null
    var across = edgeX(L, T) - L.direction * T.chipSpawnInset
    return L.horizontal ? { x: c.x, y: across } : { x: across, y: c.y }
}
// Chip slots of item `index`: rows run horizontally from the slot toward the screen centre, centred on the
// slot, `T.chipRowPitch` apart. A row holds as many chips as fit between the slot and the far screen margin
// (capped at T.chipMaxCols); extra chips wrap to more rows, and the block of rows is shifted vertically to stay
// on screen. Returns [{x, y, row, inRow, amount}] (+ .rows = [{y, x0, x1, n}] band extents, .overflow).
// In a row layout the chip rows are centred on the slot (shifted to stay on screen) and stack away from it.
function chipSlots(L, index, count, A, T) {
    if (L.horizontal) return rowChipSlots(L, index, count, A, T)
    var out = [], c = itemCenter(L, index)
    out.rows = []; out.overflow = false
    if (!c || count <= 0) return out
    var rad = T.chipSize / 2, pitch = T.chipSize + T.chipGap, dir = L.direction
    var mx = T.edgeMargin + rad, my = T.edgeMargin + T.railWidth / 2
    var first = edgeX(L, T) + dir * (T.chipEdgeGap + rad)
    var avail = dir > 0 ? (A.x1 - mx) - first : first - (A.x0 + mx)
    var cols = clamp(Math.floor(avail / pitch + 1e-9) + 1, 1, T.chipMaxCols)
    var rowsFit = Math.max(1, Math.floor((A.y1 - A.y0 - 2 * my) / T.chipRowPitch + 1e-9) + 1)
    var rows = Math.min(rowsFit, Math.ceil(count / cols))
    var span = (rows - 1) * T.chipRowPitch
    var y0 = clamp(c.y - span / 2, A.y0 + my, Math.max(A.y0 + my, A.y1 - my - span))
    var k = 0
    for (var r = 0; r < rows; r++) {
        var n = Math.min(cols, count - k), y = y0 + r * T.chipRowPitch
        for (var j = 0; j < n; j++, k++) out.push({ x: first + dir * j * pitch, y: y, ang: 0, r: 0, row: r, inRow: j, amount: n })
        var xa = first - dir * (rad + T.bandPad), xb = first + dir * (n - 1) * pitch + dir * (rad + T.bandPad)
        out.rows.push({ y: y, x0: Math.min(xa, xb), x1: Math.max(xa, xb), n: n })
    }
    out.overflow = k < count
    return out
}
function rowChipSlots(L, index, count, A, T) {
    var out = [], c = itemCenter(L, index)
    out.rows = []; out.overflow = false
    if (!c || count <= 0) return out
    var rad = T.chipSize / 2, pitch = T.chipSize + T.chipGap, dir = L.direction
    var mx = T.edgeMargin + rad + T.bandPad, my = T.edgeMargin + T.railWidth / 2
    var first = edgeX(L, T) + dir * (T.chipEdgeGap + rad)
    var cols = clamp(Math.floor((A.x1 - A.x0 - 2 * mx) / pitch + 1e-9) + 1, 1, T.chipMaxCols)
    var deep = dir > 0 ? (A.y1 - my) - first : first - (A.y0 + my)
    var rows = Math.min(Math.max(1, Math.floor(deep / T.chipRowPitch + 1e-9) + 1), Math.ceil(count / cols))
    var span = (Math.min(cols, count) - 1) * pitch
    var x0 = clamp(c.x - span / 2, A.x0 + mx, Math.max(A.x0 + mx, A.x1 - mx - span)), k = 0
    for (var r = 0; r < rows; r++) {
        var n = Math.min(cols, count - k), y = first + dir * r * T.chipRowPitch
        for (var j = 0; j < n; j++, k++) out.push({ x: x0 + j * pitch, y: y, ang: 0, r: 0, row: r, inRow: j, amount: n })
        out.rows.push({ y: y, x0: x0 - rad - T.bandPad, x1: x0 + (n - 1) * pitch + rad + T.bandPad, n: n })
    }
    out.overflow = k < count
    return out
}
// Nearest chip centre within `radius`, or -1. `allowed` (optional) excludes chips not hittable yet.
function chipHit(x, y, slots, radius, allowed) {
    var best = -1, bd = radius
    for (var i = 0; i < slots.length; i++) {
        if (allowed && !allowed[i]) continue
        var d = Math.hypot(x - slots[i].x, y - slots[i].y)
        if (d <= bd) { best = i; bd = d }
    }
    return best
}
// Pointer on the chips' band rows or the corridor between the slot's edge and the first band (padding `pad`).
function inReveal(L, index, slots, x, y, pad, T) {
    var c = itemCenter(L, index)
    if (!c || !slots.rows || slots.rows.length === 0) return false
    var e = edgeX(L, T), b0 = slots.rows[0], dir = L.direction
    if (L.horizontal) {
        if (Math.abs(x - c.x) <= T.slotSize / 2 && y >= Math.min(e, b0.y) && y <= Math.max(e, b0.y)) return true
        return onBand(slots.rows, x, y, pad, T)
    }
    var cx0 = Math.min(e, dir > 0 ? b0.x0 : b0.x1), cx1 = Math.max(e, dir > 0 ? b0.x0 : b0.x1)
    if (x >= cx0 && x <= cx1 && Math.abs(y - c.y) <= T.slotSize / 2) return true
    return onBand(slots.rows, x, y, pad, T)
}
function onBand(rows, x, y, pad, T) {
    for (var i = 0; i < rows.length; i++) {
        var R = rows[i]
        if (x >= R.x0 - pad && x <= R.x1 + pad && Math.abs(y - R.y) <= T.railWidth / 2 + pad) return true
    }
    return false
}
// Settings card placement: beside item i on the screen-centre side, `gap` from the slot's resting edge,
// centred on the slot and slid to stay inside margin `m`. If it does not fit there it goes to the other side of the
// column (never over the column).
function cardPlace(L, i, w, h, gap, A, m) {
    if (L.horizontal) { var p = cardPlace(flip(L), i, h, w, gap, flipArea(A), m); return { x: p.y, y: p.x, side: p.side } }
    var c = itemCenter(L, i)
    if (!c) return { x: A.x0 + m, y: A.y0 + m, side: 0 }
    var dir = L.direction
    var xs = dir > 0 ? L.x + L.width + gap : L.x - gap - w
    var xo = dir > 0 ? L.x - gap - w : L.x + L.width + gap
    var fits = function (x) { return x >= A.x0 + m && x + w <= A.x1 - m }
    var x = fits(xs) ? xs : (fits(xo) ? xo : clamp(xs, A.x0 + m, Math.max(A.x0 + m, A.x1 - w - m)))
    var y = clamp(c.y - h / 2, A.y0 + m, Math.max(A.y0 + m, A.y1 - h - m))
    return { x: x, y: y, side: x === xs ? dir : -dir }
}
