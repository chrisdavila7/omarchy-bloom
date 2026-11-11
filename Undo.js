.pragma library
// Undo helpers. A window is {x, y, w, h}. tol = largest gap between two tiles that still counts as "adjacent"
// (Hyprland gaps_in/out plus borders are well below 40 px).
var TOL = 40
function overlap(a0, a1, b0, b1) { return Math.min(a1, b1) - Math.max(a0, b0) }
// The tiled neighbour the moved window `a` shared an edge with in its source workspace, and the preselect direction
// from the neighbour's point of view (a was LEFT of it -> 'l'). Longest shared edge wins. null when none.
function neighbor(a, others) {
    var best = null
    ;(others || []).forEach(function(o) {
        if (!o || o.floating || !(o.w > 0) || !(o.h > 0)) return
        var oy = overlap(a.y, a.y + a.h, o.y, o.y + o.h), ox = overlap(a.x, a.x + a.w, o.x, o.x + o.w)
        var cand = []
        if (oy > 0 && Math.abs(a.x + a.w - o.x) <= TOL) cand.push({ dir: 'l', len: oy })
        if (oy > 0 && Math.abs(o.x + o.w - a.x) <= TOL) cand.push({ dir: 'r', len: oy })
        if (ox > 0 && Math.abs(a.y + a.h - o.y) <= TOL) cand.push({ dir: 'u', len: ox })
        if (ox > 0 && Math.abs(o.y + o.h - a.y) <= TOL) cand.push({ dir: 'd', len: ox })
        cand.forEach(function(c) { if (!best || c.len > best.len) best = { address: o.address, dir: c.dir, len: c.len } })
    })
    return best ? { address: best.address, dir: best.dir } : null
}
function movedText(app, ws, reason) { return 'Moved ' + app + ' \u2192 ' + ws + (reason ? ' (' + reason + ')' : '') }
function validArgs(a, src, dest, prev, nb, dir) {
    return /^0x[0-9a-fA-F]+$/.test(a) && src > 0 && dest > 0 && prev >= 0 && (nb === '' || /^0x[0-9a-fA-F]+$/.test(nb)) && (nb === '' || 'lrud'.indexOf(dir) >= 0)
}
