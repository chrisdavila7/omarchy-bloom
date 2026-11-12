.pragma library
// Cross-monitor geometry. Inputs are Hyprland monitor IPC objects; coordinates are global logical pixels.
function rect(m) {
    var s = Number(m.scale) || 1, t = Number(m.transform) || 0
    var swap = t % 2 === 1
    var w = (swap ? m.height : m.width) / s, h = (swap ? m.width : m.height) / s
    return { x: m.x, y: m.y, w: w, h: h }
}
function segments(source, monitors) {
    var a = rect(source), result = [], eps = 0.01
    function add(side, edge, start, end, m) {
        if (end - start > eps) result.push({ side: side, edge: edge, start: start, end: end, monitor: m.name })
    }
    monitors.forEach(function(m) {
        if (!m || m.name === source.name || m.disabled || (m.mirrorOf && m.mirrorOf !== 'none')) return
        var b = rect(m)
        var y0 = Math.max(a.y, b.y), y1 = Math.min(a.y + a.h, b.y + b.h)
        var x0 = Math.max(a.x, b.x), x1 = Math.min(a.x + a.w, b.x + b.w)
        if (Math.abs(a.x + a.w - b.x) < eps) add('right', a.x + a.w, y0, y1, m)
        if (Math.abs(a.x - b.x - b.w) < eps) add('left', a.x, y0, y1, m)
        if (Math.abs(a.y + a.h - b.y) < eps) add('bottom', a.y + a.h, x0, x1, m)
        if (Math.abs(a.y - b.y - b.h) < eps) add('top', a.y, x0, x1, m)
    })
    return result
}
// Constrain a segment to the source monitor's usable area. Insets are logical pixels.
function usableSegment(seg, source) {
    var a = rect(source), r = source.reserved || [0, 0, 0, 0]
    var vertical = seg.side === 'left' || seg.side === 'right'
    var lo = vertical ? a.y + r[1] : a.x + r[0]
    var hi = vertical ? a.y + a.h - r[3] : a.x + a.w - r[2]
    return { side: seg.side, edge: seg.edge, start: Math.max(seg.start, lo), end: Math.min(seg.end, hi), monitor: seg.monitor }
}
// Distance to the finite shared segment, not to its infinitely extended line.
function distance(seg, x, y) {
    var v = seg.side === 'left' || seg.side === 'right'
    var along = v ? y : x, across = v ? x : y
    return Math.hypot(across - seg.edge, along - Math.max(seg.start, Math.min(seg.end, along)))
}
function near(seg, x, y, wasOpen, enter, exit) {
    return seg.end > seg.start && distance(seg, x, y) <= (wasOpen ? exit : enter)
}
// Which shared edge the pointer is near (index into segs, -1 = none). An open strip keeps its edge until the pointer is
// beyond `exit`, so the strip does not flicker at the threshold. Otherwise the nearest edge within `enter` wins.
function nearest(segs, x, y, open, enter, exit) {
    if (open >= 0 && segs[open] && near(segs[open], x, y, true, enter, exit)) return open
    var best = -1, bestD = Infinity
    for (var i = 0; i < segs.length; i++) {
        var d = distance(segs[i], x, y)
        if (near(segs[i], x, y, false, enter, exit) && d < bestD) { best = i; bestD = d }
    }
    return best
}
// The side of a strip that faces the screen centre: the opposite of the neighbour's side.
function inward(side) { return side === 'left' ? 'right' : side === 'right' ? 'left' : side === 'top' ? 'bottom' : 'top' }
// Strip beside a shared edge: slots flush with this monitor's edge, centred on the shared segment, shrunk only if the edge
// is too short. `caption` is empty space before the first slot (not a drop target); the current design uses 0.
function strip(seg, source, count, opts) {
    var a = rect(source), r = source.reserved || [0, 0, 0, 0], q = usableSegment(seg, source)
    var v = q.side === 'left' || q.side === 'right', len = Math.max(0, q.end - q.start)
    var caption = Math.min(opts.caption, len), size = Math.max(0, Math.min(opts.slot, (len - caption) / Math.max(1, count)))
    var length = caption + size * count, start = q.start + (len - length) / 2
    var width = opts.width, x, y
    if (v) { x = q.side === 'left' ? a.x + r[0] : a.x + a.w - r[2] - width; y = start }
    else { x = start; y = q.side === 'top' ? a.y + r[1] : a.y + a.h - r[3] - width }
    var slots = []
    for (var i = 0; i < count; i++) slots.push(v ? { x: x, y: y + caption + i * size, w: width, h: size } : { x: x + caption + i * size, y: y, w: size, h: width })
    return { x: x, y: y, w: v ? width : length, h: v ? length : width, slots: slots, side: q.side }
}
function hit(layout, x, y, hovered, grow) {
    for (var i = 0; i < layout.slots.length; i++) {
        var s = layout.slots[i], g = i === hovered ? grow : 0
        var x0 = s.x - (layout.side === 'right' ? g : 0), x1 = s.x + s.w + (layout.side === 'left' ? g : 0)
        var y0 = s.y - (layout.side === 'bottom' ? g : 0), y1 = s.y + s.h + (layout.side === 'top' ? g : 0)
        if (x >= x0 && x < x1 && y >= y0 && y < y1) return i
    }
    return -1
}
