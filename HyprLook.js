.pragma library
// Bloom follows the user's Hyprland look (animations layers / layersIn / layersOut speed + bezier, active_opacity, shadow, blur). Pure functions, no QML
// types: unit-testable with node. `raw` is backend.py's `hypr` reply: { opts: { "decoration:blur:size": 5, ... },
// animations: [ [leaf...], [bezier...] ] } (hyprctl -j getoption / animations). Anything missing or malformed falls back to
// the value that reproduces Bloom's own look (scale 1, easeOutQuint, opacity 1, no shadow, strong blur), never an error.

var REF_SPEED = 3.81      // Hyprland's default `layers` speed (ds): scale 1 at this speed, 2 at 7.62 (twice as slow)
var SCALE_MIN = 0.1       // overall duration scale limits (a speed of 0.38 .. 38)
var SCALE_MAX = 10
var HOVER_MIN = 0.5       // hover / press / rim-catch response times follow the speed only within 0.5x .. 2x, so a very slow
var HOVER_MAX = 2         // config does not make the pointer feedback laggy (and a very fast one not twitchy)
var BLUR_REF = 16         // size * passes at which the blur counts as strong: today's glass alphas apply from here up
var DENSE = 0.85          // glass alpha (before active_opacity) the fills approach as the blur weakens to nothing
var FILL_FLOOR = 0.22     // a fill never drops under this: the bloom layer rule's ignore_alpha is 0.2 (below it: no blur)
var SHADOW_CAP = 0.19     // densest shadow alpha: kept under ignore_alpha so the shadow is never blurred into a halo
var FALLBACK_CURVE = [0.23, 1, 0.32, 1]   // easeOutQuint

// Animated folds never take less than 100 ms, even when interrupted while opening.
function closeDuration(scale, reduced) { return reduced ? 80 : Math.max(100, 120 * scale) }
function foldDuration(scale, reduced, fraction) {
    var duration = closeDuration(scale, reduced) * Math.max(0.3, fraction)
    return reduced ? duration : Math.max(100, duration)
}
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
function num(v, d) { return typeof v === "number" && isFinite(v) ? v : d }

// "ff000000 0deg" / "0xff000000" / "rgba(...)"-less hex: Hyprland prints colours as AARRGGBB. -> { r, g, b, a } in 0..1
function parseColor(s) {
    var m = /^\s*(?:0x)?([0-9a-fA-F]{8})\b/.exec(String(s === undefined || s === null ? "" : s))
    if (!m) return null
    var h = m[1]
    return { a: parseInt(h.slice(0, 2), 16) / 255, r: parseInt(h.slice(2, 4), 16) / 255, g: parseInt(h.slice(4, 6), 16) / 255, b: parseInt(h.slice(6, 8), 16) / 255 }
}

function findLeaf(leaves, name) {
    for (var i = 0; i < (leaves || []).length; i++) if (leaves[i] && leaves[i].name === name) return leaves[i]
    return null
}

// Hyprland resolves an animation leaf through its parents: the first leaf in the chain the user overrode wins, with its speed,
// bezier AND enabled flag (an un-overridden leaf reports speed 0 / bezier "" in `hyprctl -j animations`). layersIn -> layers ->
// global, layersOut -> layers -> global. -> { enabled, speed, bezier } or null when no leaf of the chain exists.
function inherit(animations, chain) {
    var leaves = animations && animations[0], first = null
    for (var i = 0; i < chain.length; i++) {
        var l = findLeaf(leaves, chain[i])
        if (!l) continue
        if (!first) first = l
        if (l.overridden && num(l.speed, 0) > 0) return { enabled: l.enabled !== false, speed: num(l.speed, REF_SPEED), bezier: String(l.bezier || "default") }
    }
    return first ? { enabled: first.enabled !== false, speed: num(first.speed, REF_SPEED), bezier: String(first.bezier || "default") } : null
}
function layersLeaf(animations) { return inherit(animations, ["layers", "global"]) }

function bezierPoints(animations, name) {
    var list = (animations && animations[1]) || []
    for (var i = 0; i < list.length; i++) {
        var b = list[i]
        if (b && b.name === name && [b.X0, b.Y0, b.X1, b.Y1].every(function (v) { return typeof v === "number" && isFinite(v) }))
            return [b.X0, b.Y0, b.X1, b.Y1]
    }
    return name === "linear" ? [0, 0, 1, 1] : null
}

// One resolved motion: `chain` of leaf names, `master` = animations:enabled
function motion(animations, chain, master) {
    var leaf = inherit(animations, chain)
    var pts = leaf ? bezierPoints(animations, leaf.bezier) : null
    var speed = leaf ? leaf.speed : REF_SPEED
    var scale = clamp(speed / REF_SPEED, SCALE_MIN, SCALE_MAX)
    var p = pts || FALLBACK_CURVE
    return {
        enabled: master && (!leaf || leaf.enabled), speed: speed, scale: scale,
        bezier: leaf ? leaf.bezier : "easeOutQuint", bezierKnown: pts !== null,
        curve: [clamp(p[0], 0, 1), p[1], clamp(p[2], 0, 1), p[3], 1, 1]
    }
}

// Blur strength 0..1: 0 = off, 1 = at or above BLUR_REF (size * passes)
function blurStrength(enabled, size, passes) {
    if (!enabled) return 0
    return clamp(Math.max(0, size) * Math.max(0, passes) / BLUR_REF, 0, 1)
}

function resolve(raw) {
    var o = (raw && raw.opts) || {}
    var master = o["animations:enabled"] !== false
    var an = raw && raw.animations
    // `layers` drives hover / press / rim / aim / chip reveal / settings card (and is the fallback of the two below); layersIn
    // drives the unfold (open), layersOut the fold (close)
    var m = motion(an, ["layers", "global"], master)
    var mIn = motion(an, ["layersIn", "layers", "global"], master)
    var mOut = motion(an, ["layersOut", "layers", "global"], master)
    var animated = m.enabled, speed = m.speed, scale = m.scale, p = m.curve
    var enabled = o["decoration:blur:enabled"] !== false
    var size = num(o["decoration:blur:size"], 8), passes = num(o["decoration:blur:passes"], 2)
    // blur: the default (size 8, passes 2 = 16) already counts as strong
    var strength = blurStrength(enabled, size, passes)
    var col = parseColor(o["decoration:shadow:color"])
    var range = Math.max(0, num(o["decoration:shadow:range"], 4))
    var off = o["decoration:shadow:offset"]
    return {
        animated: animated, animatedIn: mIn.enabled, animatedOut: mOut.enabled,
        speed: speed, scale: scale, hoverScale: clamp(scale, HOVER_MIN, HOVER_MAX),
        bezier: m.bezier, bezierKnown: m.bezierKnown, curve: m.curve,
        inn: mIn, out: mOut,
        opacity: clamp(num(o["decoration:active_opacity"], 1), 0, 1),
        blurEnabled: enabled, blurSize: size, blurPasses: passes, blurStrength: strength,
        shadow: {
            enabled: o["decoration:shadow:enabled"] === true && range > 0,
            range: range, power: clamp(num(o["decoration:shadow:render_power"], 3), 1, 4),
            color: col ? { r: col.r, g: col.g, b: col.b } : { r: 0, g: 0, b: 0 },
            colorAlpha: col ? col.a : 0.93,
            alpha: Math.min(SHADOW_CAP, col ? col.a : 0.93),
            ox: off && off.length === 2 ? num(off[0], 0) : 0, oy: off && off.length === 2 ? num(off[1], 0) : 0
        }
    }
}

// Cubic-bezier easing: c = [x1, y1, x2, y2] (endpoints (0,0) and (1,1)); y may leave 0..1 (the curve then carries its own overshoot)
function ease(c, t) {
    if (t <= 0) return 0
    if (t >= 1) return 1
    var x1 = c[0], y1 = c[1], x2 = c[2], y2 = c[3]
    var lo = 0, hi = 1, s = t
    for (var i = 0; i < 24; i++) {
        s = (lo + hi) / 2
        var u = 1 - s, x = 3 * u * u * s * x1 + 3 * u * s * s * x2 + s * s * s
        if (x < t) lo = s; else hi = s
    }
    var v = 1 - s
    return 3 * v * v * s * y1 + 3 * v * s * s * y2 + s * s * s
}

// Glass fill alpha: `base` (Bloom's own value) -> blur density boost (skipped when noBoost) -> active_opacity -> never under
// FILL_FLOOR. Text, icons, ticks and pips are not fills and never go through this.
function fill(look, base, noBoost) {
    var a = noBoost ? base : base + Math.max(0, DENSE - base) * (1 - look.blurStrength)
    return clamp(Math.max(FILL_FLOOR, a * look.opacity), 0, 1)
}

// Soft outer shadow as n nested outline rings beyond the silhouette (ring i covers `range * (i-1) / n` .. `range * i / n` px
// away, i = 1..n; the caller draws ring 1 a pixel under the glass edge so no seam shows). The alpha of ring i follows Hyprland's
// render_power falloff at its middle, colour alpha * (1 - t) ^ power. Outlines, not filled shapes: nothing is drawn under the
// glass (Hyprland's shadow:ignore_window). Every value is < ignore_alpha (SHADOW_CAP), so the shadow is never blurred.
function shadowAlphas(alpha, power, n) {
    var out = []
    for (var i = 1; i <= n; i++) out.push(alpha * Math.pow(1 - (i - 0.5) / n, power))
    return out
}
function shadowCount(range) { return Math.max(3, Math.min(14, Math.ceil(range / 1.5))) }

// What `status` reports (and the tests read)
function summary(look) {
    var s = look.shadow
    return {
        animated: look.animated, animatedIn: look.animatedIn, animatedOut: look.animatedOut,
        layersIn: { enabled: look.inn.enabled, speed: look.inn.speed, scale: look.inn.scale, bezier: look.inn.bezier, curve: look.inn.curve.slice(0, 4) },
        layersOut: { enabled: look.out.enabled, speed: look.out.speed, scale: look.out.scale, bezier: look.out.bezier, curve: look.out.curve.slice(0, 4) },
        speed: look.speed, scale: look.scale, hoverScale: look.hoverScale, bezier: look.bezier, curve: look.curve.slice(0, 4),
        activeOpacity: look.opacity,
        blur: { enabled: look.blurEnabled, size: look.blurSize, passes: look.blurPasses, strength: look.blurStrength },
        shadow: { enabled: s.enabled, range: s.range, power: s.power, color: [s.color.r, s.color.g, s.color.b], colorAlpha: s.colorAlpha, alpha: s.alpha, offset: [s.ox, s.oy] }
    }
}
