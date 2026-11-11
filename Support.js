.pragma library
// Is this a supported Hyprland? Bloom needs Hyprland >= 0.55 running a Lua config (hl.dsp.* dispatch strings and `hyprctl eval`).
// Signal: `hyprctl -j version` gives the version, and `hyprctl eval "return 1"` (a no-op) answers "ok" only when the Lua
// config engine is active; a hyprlang session or an older build answers with an error or does not know the request.
var TITLE = "Bloom needs Hyprland 0.55+ with a Lua config"
var HELP = {
    nohyprctl: "hyprctl was not found. Bloom runs only inside a Hyprland session.",
    version: "Update Hyprland to 0.55 or newer, then switch to a Lua config (~/.config/hypr/hyprland.lua).",
    lua: "Switch Hyprland to a Lua config (~/.config/hypr/hyprland.lua), then restart the shell."
}
function parseVersion(s) {
    var m = /^v?(\d+)\.(\d+)(?:\.(\d+))?/.exec(String(s || '').trim())
    return m ? [Number(m[1]), Number(m[2]), Number(m[3] || 0)] : null
}
function atLeast(v, major, minor) { return v[0] > major || (v[0] === major && v[1] >= minor) }
// probe output (see Service): "<version json>\n---\n<eval output>"; the first line "nohyprctl" = no hyprctl on PATH.
// -> { state: 'ok' | 'unsupported' | 'unknown', reason: 'nohyprctl'|'version'|'lua'|'' }
// 'unknown' (hyprctl cannot be queried) never raises the notice: a false alarm is worse than silence.
function check(output) {
    var text = String(output || '')
    if (/^\s*nohyprctl/.test(text)) return { state: 'unsupported', reason: 'nohyprctl' }
    var parts = text.split('\n---\n'), v = null
    try { var o = JSON.parse(parts[0]); v = parseVersion(o.version || o.tag) } catch (e) {}
    if (!v) return { state: 'unknown', reason: '' }
    if (!atLeast(v, 0, 55)) return { state: 'unsupported', reason: 'version' }
    return String(parts[1] || '').trim() === 'ok' ? { state: 'ok', reason: '' } : { state: 'unsupported', reason: 'lua' }
}
function message(reason) { return HELP[reason] || HELP.lua }
function shouldNotify(shownFor, version) { return String(shownFor || '') !== String(version || 'unknown') }
