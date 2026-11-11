.pragma library
// Pinned workspaces: how many of workspaces 1..N the ring always shows (occupied / current ones beyond N are added).
// Setting: 'auto' | 3 | 5 | 10. 'auto' follows the Omarchy bar's Workspaces widget.
// Omarchy's Workspaces widget has NO count setting: it always lists the first five slots of the monitor's block plus any
// that exist (shell/plugins/bar/widgets/Workspaces.qml, workspaceIds()). So 'auto' resolves to DEFAULT (5) unless the
// widget's shell.json entry carries a numeric `count` (1..10), which is read live in case Omarchy ever adds one.
var DEFAULT = 5
var CHOICES = [3, 5, 10]
function valid(v) {
    if (v === 'auto') return 'auto'
    var n = typeof v === 'string' && /^\d+$/.test(v) ? Number(v) : v
    return CHOICES.indexOf(n) >= 0 ? n : null
}
function barCount(text) {
    try {
        var layout = JSON.parse(text).bar.layout, found = null
        Object.keys(layout).forEach(function(section) {
            if (!Array.isArray(layout[section])) return
            layout[section].forEach(function(e) {
                if (found === null && e && e.id === 'omarchy.workspaces' && Number.isInteger(e.count) && e.count >= 1 && e.count <= 10) found = e.count
            })
        })
        return found
    } catch (e) { return null }
}
function resolve(setting, bar) { return setting === 'auto' || valid(setting) === null ? (bar || DEFAULT) : valid(setting) }
function ids(n) { var out = []; for (var i = 1; i <= n; i++) out.push(i); return out }

// Which workspaces a monitor's ring starts with. `workspaces` = [{id, monitor}] as Hyprland reports them. Pinned slots that Hyprland
// already placed on ANOTHER monitor are left out (they belong to that monitor's ring: their windows are not on this one, so they
// would read as empty and a click would pull the pointer's focus across); with more than one monitor, this monitor's own
// workspaces beyond the pinned range are included. A single-monitor setup gets exactly 1..N.
function ringIds(n, workspaces, monitor) {
    var ws = workspaces || [], owner = {}, mons = {}, out = []
    ws.forEach(function(w) { if (w && w.id > 0) { owner[w.id] = w.monitor; mons[w.monitor] = true } })
    var multi = Object.keys(mons).length > 1
    for (var i = 1; i <= n; i++) if (!owner[i] || owner[i] === monitor || !monitor) out.push(i)
    if (multi) Object.keys(owner).forEach(function(k) { var id = Number(k); if (id > n && owner[k] === monitor && out.indexOf(id) < 0) out.push(id) })
    return out.sort(function(a, b) { return a - b })
}
