.pragma library
var actions = ['switch', 'move', 'place', 'well']
function progress(value, existing, counts) {
    var out = {}
    actions.forEach(function(k) {
        var v = value && value[k]
        out[k] = counts ? (Number.isInteger(v) && v >= 0 ? Math.min(8, v) : existing ? 8 : 0)
                        : (typeof v === 'boolean' ? v : existing)
    })
    return out
}
function touchpad(devices) {
    return Array.isArray(devices.mice) && devices.mice.some(function(d) { return /touchpad|trackpad/i.test(d.name || '') })
}
function combo(b) { return Number(b.modmask) + ':' + String(b.key).toLowerCase() }
var TOGGLE = 'omarchy-shell io.github.chrisdavila7.bloom toggle'
// Detection limitation: Hyprland reports Lua binds (o.bind / hl.bind) as dispatcher "__lua" with an opaque numeric
// arg, so their command cannot be read. A bind is attributed to Bloom only when its description starts with the
// exact, case-sensitive word "Bloom" (the description the generated setup uses). A differently labelled bind to
// the same toggle command, or a gesture (not queryable at all), is not recognised.
function isBloom(b) { return typeof b.description === 'string' && b.description.indexOf('Bloom') === 0 }
function inspect(binds) {
    if (!Array.isArray(binds)) throw new Error('Invalid binds')
    var confirmed = binds.find(function(b) { return (b.dispatcher === "exec" || b.dispatcher === "execr") && /^\s*omarchy-shell\s+io\.github\.chrisdavila7\.bloom\s+toggle\s*$/.test(b.arg || '') })
    var labeled = binds.find(function(b) { return b.dispatcher === '__lua' && isBloom(b) })
    var bloomCombos = binds.filter(function(b) { return isBloom(b) || b === confirmed }).map(combo)
    // SUPER + mouse:274 stays the choice when free or already Bloom's; otherwise first free of SUPER+ALT, SUPER+CTRL.
    var free = [64, 72, 68].find(function(mask) {
        var c = mask + ':mouse:274'
        return bloomCombos.indexOf(c) >= 0 || !binds.some(function(b) { return combo(b) === c })
    })
    return { confirmed: confirmed ? label(confirmed) : '', labeled: labeled ? label(labeled) : '', opaque: binds.some(function(b) { return b.dispatcher === "__lua" }), free: free }
}
function label(b) {
    var m = Number(b.modmask), s = []
    if (m & 64) s.push('Super'); if (m & 1) s.push('Shift'); if (m & 4) s.push('Ctrl'); if (m & 8) s.push('Alt')
    var k = String(b.key || b.keycode)
    s.push(k === 'mouse:274' ? 'Middle' : k === 'mouse:272' ? 'Left' : k === 'mouse:273' ? 'Right' : k); return s.join(' + ')
}
// The one generator behind Copy setup (welcome action, Settings Trigger button, README example).
function setup(hasTouchpad, binds) {
    var lines = ['-- Bloom setup: paste into ~/.config/hypr/bindings.lua, then run hyprctl reload.']
    if (hasTouchpad) lines.push('-- remove if 3-finger swipe up is already used', 'hl.gesture({ fingers = 3, direction = "up", action = function()', '  hl.exec_cmd("' + TOGGLE + '")', 'end })')
    var mods = { 64: 'SUPER', 72: 'SUPER + ALT', 68: 'SUPER + CTRL' }
    if (binds && mods[binds.free]) lines.push('o.bind("' + mods[binds.free] + ' + mouse:274", "Bloom", "' + TOGGLE + '")')
    else lines.push('-- No free SUPER / SUPER + ALT / SUPER + CTRL + mouse:274 found (or bindings could not be read): choose your own binding.')
    lines.push('hl.layer_rule({ match = { namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2, no_anim = true, animation = "none" })', 'hl.layer_rule({ match = { namespace = "^bloom-veil$" }, no_anim = true, animation = "none" })')
    return lines.join('\n')
}
// placeEligible: a drag is in progress, the pointer is over/near the revealed petal and not yet over a chip, and
// some chip there accepts side-by-side placement. A completed drag-move needs no hint, so this is checked
// independently of 'move'.
function hint(hints, learned, shows, seen, hovered, occupied, wellHover, settings, vertical, dragging, placeEligible) {
    function can(k) { return hints && !learned[k] && (shows[k] < 8 || seen[k]) }
    if (settings || wellHover) return ''
    if (dragging) return placeEligible && can('place') ? 'place' : ''
    if (hovered && occupied) return can('move') ? 'move' : ''
    if (!hovered) return can('switch') ? 'switch' : !vertical && learned.switch && can('well') ? 'well' : ''
    return ''
}
