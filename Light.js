.pragma library
// Light Omarchy themes: pure helpers (no QML types, node-testable). A light theme gets light frosted glass with dark text, icons,
// pips and seams; dark themes never go through any of this (lk === 0 keeps every colour bit-identical).

// Is the host theme light? colors.toml's `mode = "light"|"dark"` wins; without it the background's relative luminance decides.
function parseMode(text) {
    var m = /^\s*mode\s*=\s*["']?(light|dark)["']?\s*(#.*)?$/mi.exec(String(text || ""))
    return m ? m[1].toLowerCase() : ""
}
function channel(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
function lum(r, g, b) { return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b) }
function contrast(l1, l2) { var a = Math.max(l1, l2), b = Math.min(l1, l2); return (a + 0.05) / (b + 0.05) }
function isLight(mode, bgR, bgG, bgB) {
    if (mode === "light") return true
    if (mode === "dark") return false
    return lum(bgR, bgG, bgB) > 0.4
}
function hue2(p, q, t) {
    if (t < 0) t += 1
    if (t > 1) t -= 1
    if (t < 1 / 6) return p + (q - p) * 6 * t
    if (t < 1 / 2) return q
    if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6
    return p
}
function hsl2rgb(h, s, l) {
    if (s <= 0) return [l, l, l]
    var q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
    return [hue2(p, q, h + 1 / 3), hue2(p, q, h), hue2(p, q, h - 1 / 3)]
}
// Accent for light glass: keep the theme's hue, saturation capped at 0.65, then lower the lightness (never above 0.45) until the
// accent reaches `want`:1 contrast against the reference glass luminance `refLum` (or lightness 0.18). Returns [r, g, b].
function accentOnLight(h, s, l, refLum, want) {
    var sat = Math.max(0, Math.min(s, 0.65)), L = Math.min(Math.max(l, 0), 0.45), rgb = hsl2rgb(h < 0 ? 0 : h, sat, L)
    while (L > 0.18 && contrast(lum(rgb[0], rgb[1], rgb[2]), refLum) < want) { L = Math.max(0.18, L - 0.01); rgb = hsl2rgb(h < 0 ? 0 : h, sat, L) }
    return rgb
}
// colour mix; exactly `a` at k <= 0 so a dark theme is untouched
function mix(a, b, k) {
    if (!(k > 0)) return a
    return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k]
}
