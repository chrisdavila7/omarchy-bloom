.pragma library
// Bloom-owned trigger file: $XDG_CONFIG_HOME/hypr/bloom-triggers.lua (fallback $HOME/.config/hypr).
// Bloom writes ONLY that file (atomically, and only after the user picked something). The user includes it once from their
// own bindings.lua with INCLUDE_LINE (a no-op when the file is missing or broken: pcall). Bloom never edits the user's files.
//
// Ownership and safety (Hyprland 0.56 Lua). Bloom NEVER keeps or reuses a Lua bind handle and never calls :remove(): a handle
// whose bind was already removed by another call (hl.unbind or another handle on the same combo removes EVERY bind on it) is
// dangling, and :remove() on it segfaults Hyprland (CLuaKeybind::push). The only removal Bloom performs is hl.unbind(<combo>),
// and only right after a fresh `hyprctl -j binds` read proved that exactly ONE bind is on that combo and its description is
// exactly DESC. Otherwise nothing is removed live and the change waits for the next Hyprland reload. Residual race: the user (or
// a reload) can add/remove a bind on that combo in the few milliseconds between the read and the unbind eval; there is no
// atomic check-and-unbind in the Lua API. hl.gesture() returns nothing and has no description; a gesture is removed by
// repeating all its parameters with action = "unset", only when the Lua global BLOOM_GESTURE (set by this file or by Bloom's own
// eval) proves Bloom registered it. Every eval body is wrapped in pcall. A reload is never run from the plugin.
var TOGGLE = 'omarchy-shell io.github.chrisdavila7.bloom toggle'
var FILE = 'bloom-triggers.lua'
var DESC = 'Bloom (managed)'    // description of the bind this file creates (isBloomBind matches the word "Bloom")
var NOT_OWNED = 'bloom-not-owned'
var INCLUDE_LINE = 'pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/' + FILE + '")'
var INCLUDE_TEXT = '-- Bloom: trigger gesture/mouse button chosen in Bloom Settings (a no-op if the file is missing)\n' + INCLUDE_LINE
var RULES = [
    'hl.layer_rule({ match = { namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2, no_anim = true, animation = "none" })',
    'hl.layer_rule({ match = { namespace = "^bloom-veil$" }, no_anim = true, animation = "none" })'
]
// w = relative segment width in the Settings card
var gestures = [
    { name: 'off', label: 'Off', w: 1 },
    { name: '3up', label: '3\u2191', w: 1, fingers: 3, direction: 'up' },
    { name: '4up', label: '4\u2191', w: 1, fingers: 4, direction: 'up' }
]
var mice = [
    { name: 'off', label: 'Off', w: 28, mods: '', mask: 0, key: '' },
    { name: 'super-middle', label: 'Super+Mid', w: 54, mods: 'SUPER', mask: 64, key: 'mouse:274' },
    { name: 'super-alt-middle', label: 'Super+Alt+Mid', w: 66, mods: 'SUPER + ALT', mask: 72, key: 'mouse:274' }
]
function find(list, name) { for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i]; return null }
function validGesture(v) { var g = find(gestures, v); return g ? g.name : null }
function validMouse(v) { var m = find(mice, v); return m ? m.name : null }
function bindKey(m) { return m.mods + ' + ' + m.key }
function gestureSpec(g, action) { return '{ fingers = ' + g.fingers + ', direction = "' + g.direction + '", action = ' + action + ' }' }

// Lua fragments. add* register; unset* remove only what Bloom registered (gestures) or fresh-verified (binds: see APPLY).
function addGestureLua(name) {
    var g = find(gestures, name)
    return g && g.fingers ? 'hl.gesture(' + gestureSpec(g, 'function() hl.exec_cmd("' + TOGGLE + '") end') + '); BLOOM_GESTURE = "' + g.name + '"' : ''
}
function addBindLua(name) {
    var m = find(mice, name)
    return m && m.key ? 'hl.bind("' + bindKey(m) + '", hl.dsp.exec_cmd("' + TOGGLE + '"), { description = "' + DESC + '" })' : ''
}
function unsetGestureLua(name) {
    var g = find(gestures, name)
    return g && g.fingers ? 'if BLOOM_GESTURE == "' + g.name + '" then hl.gesture(' + gestureSpec(g, '"unset"') + '); BLOOM_GESTURE = nil else error("' + NOT_OWNED + '") end' : ''
}
// hl.unbind removes every bind on the combo: APPLY runs it only after the exactly-one-managed-bind check
function unbindLua(name) { var m = find(mice, name); return m && m.key ? 'hl.unbind("' + bindKey(m) + '")' : '' }
function tagOf(name) { var m = find(mice, name); return m && m.key ? m.mask + ':' + m.key : '' }

// The whole file. Same text for the same choice, so rewrites are idempotent. BLOOM_GESTURE is reset first so a stale value
// from before a reload never survives.
function fileText(gesture, mouse) {
    var out = ['-- Managed by Bloom (io.github.chrisdavila7.bloom). Do not edit: choose the triggers in Bloom\'s Settings card.',
               '-- Include it once from ~/.config/hypr/bindings.lua:',
               '--   ' + INCLUDE_LINE,
               'BLOOM_GESTURE = nil']
    out.push(addGestureLua(gesture) || '-- gesture: off')
    out.push(addBindLua(mouse) || '-- mouse: off')
    return out.concat(RULES).join('\n') + '\n'
}

// Live apply, run by APPLY through `hyprctl eval` (which evaluates `return <code>`: statements need a function wrapper; a Lua
// error makes hyprctl exit non-zero and print the reason). Every body runs inside pcall and rethrows, so a Lua error can only
// surface as the eval's error message.
function wrap(stmts) { return stmts.length ? '(function()\nlocal ok, err = pcall(function()\n' + stmts.join('\n') + '\nend)\nif not ok then error(err, 0) end\nend)()' : '' }
// p = {oldG, oldM, newG, newM, first}: the MANAGED values (a trigger the user's own lines provide is mapped to 'off' by the caller)
function plan(p) {
    var gch = p.oldG !== p.newG, mch = p.oldM !== p.newM
    return {
        gUnset: gch && unsetGestureLua(p.oldG) ? wrap([unsetGestureLua(p.oldG)]) : '',
        gAdd: gch && addGestureLua(p.newG) ? wrap([addGestureLua(p.newG)]) : '',
        restore: gch && unsetGestureLua(p.oldG) ? wrap([addGestureLua(p.oldG)]) : '',
        mUnset: mch && unbindLua(p.oldM) ? wrap([unbindLua(p.oldM)]) : '', mUnsetTag: mch ? tagOf(p.oldM) : '',
        mAdd: mch && addBindLua(p.newM) ? wrap([addBindLua(p.newM)]) : '', mAddTag: mch ? tagOf(p.newM) : '',
        rules: p.first ? wrap(RULES) : ''      // layer rules are additive and cannot be removed: first write only
    }
}
// $1 gesture unset, $2 gesture add, $3 gesture restore, $4 bind unbind, $5 old combo tag, $6 bind add, $7 new combo tag,
// $8 rules, $9 dir, ${10} file text, ${11} file path.
// chk "<mask>:<key>" reads `hyprctl -j binds` fresh and prints none | managed (exactly one bind, description exactly DESC) |
// other (anything else, or the read failed: refuse to touch it). The combo of a new bind is pre-checked before ANY change.
// Order: gesture first (the only step Hyprland can refuse, e.g. shadowed by another gesture: the old one is put back), then the
// bind, then the file. Prints "g=<ok|no|-> m=<ok|no|->" where no = the old one could not be removed live (not provably
// Bloom's; it stays until the next reload). Exit 3 = refused (message on stdout), 4 = the file could not be written.
var APPLY = 'ev() { timeout 5s hyprctl eval "$1" 2>&1; }; ' +
    'chk() { timeout 5s hyprctl -j binds 2>/dev/null | timeout 5s python3 -I -c \'import sys,json\nm,k=sys.argv[1].split(":",1)\ntry:\n b=[x for x in json.load(sys.stdin) if str(x.get("modmask"))==m and str(x.get("key")).lower()==k]\nexcept Exception:\n print("other"); sys.exit()\nprint("none" if not b else "managed" if len(b)==1 and b[0].get("description")=="' + DESC + '" else "other")\' "$1" || echo other; }; ' +
    'g=-; m=-; ' +
    'if [ -n "$6" ] && [ "$(chk "$7")" = other ]; then printf "that mouse combo is in use"; exit 3; fi; ' +
    'if [ -n "$1" ]; then if ev "$1" >/dev/null; then g=ok; else g=no; fi; fi; ' +
    'if [ -n "$2" ] && [ "$g" != no ]; then out=$(ev "$2") || { [ "$g" = ok ] && [ -n "$3" ] && ev "$3" >/dev/null; printf "%s" "$out"; exit 3; }; fi; ' +
    'if [ -n "$4" ]; then case "$(chk "$5")" in none) m=ok;; managed) if ev "$4" >/dev/null; then m=ok; else m=no; fi;; *) m=no;; esac; fi; ' +
    'if [ -n "$6" ]; then case "$(chk "$7")" in none) out=$(ev "$6") || { printf "%s" "$out"; exit 3; };; managed) :;; *) printf "that mouse combo is in use"; exit 3;; esac; fi; ' +
    'if [ -n "$8" ]; then out=$(ev "$8") || { printf "%s" "$out"; exit 3; }; fi; ' +
    'mkdir -p "$9" && printf "%s" "${10}" > "${11}.tmp" && mv "${11}.tmp" "${11}" || exit 4; echo "g=$g m=$m"'
function applyArgs(pl, dir, text, file) { return [pl.gUnset, pl.gAdd, pl.restore, pl.mUnset, pl.mUnsetTag, pl.mAdd, pl.mAddTag, pl.rules, dir, text, file] }
function parseApply(text) {
    var m = /g=(ok|no|-) m=(ok|no|-)/.exec(String(text || ''))
    return m ? { gesture: m[1], mouse: m[2], deferred: m[1] === 'no' || m[2] === 'no' } : { gesture: '-', mouse: '-', deferred: false }
}

// Read-only scan of the user's Hyprland Lua files (never writes). Prints "<include> <manual> <file> <fingers>":
// include = a non-comment line mentions bloom-triggers.lua; manual = a non-comment line (outside bloom-triggers.lua) runs
// Bloom's toggle; file = bloom-triggers.lua exists; fingers = 3 or 4 when such a manual line is a one-line swipe-up
// hl.gesture (0 otherwise). Argument 1 = the hypr config dir.
var SCAN = 'd="$1"; inc=0; man=0; fl=0; fing=0; [ -f "$d/' + FILE + '" ] && fl=1; ' +
    'for f in "$d"/*.lua; do [ -f "$f" ] || continue; case "$f" in */' + FILE + ') continue;; esac; ' +
    'c=$(grep -v "^[[:space:]]*--" "$f"); ' +
    'printf "%s\\n" "$c" | grep -q "bloom-triggers\\.lua" && inc=1; ' +
    'printf "%s\\n" "$c" | grep -Eq "chrisdavila7\\.bloom[[:space:]]+toggle|bloom-toggle" && man=1; ' +
    'for n in 3 4; do printf "%s\\n" "$c" | grep -E "hl\\.gesture" | grep -Eq "fingers[[:space:]]*=[[:space:]]*$n[^0-9].*direction[[:space:]]*=[[:space:]]*\\"up\\".*(chrisdavila7\\.bloom[[:space:]]+toggle|bloom-toggle)" && fing=$n; done; done; ' +
    'echo "$inc $man $fl $fing"'
function parseScan(text) {
    var m = /^\s*([01]) ([01]) ([01]) ([034])\s*$/.exec(String(text || ''))
    return m ? { include: m[1] === '1', manual: m[2] === '1', file: m[3] === '1', fingers: Number(m[4]) } : null
}
function isManagedBind(b) { return !!b && b.description === DESC }
function isBloomBind(b) { return !!b && typeof b.description === 'string' && b.description.indexOf('Bloom') === 0 }
// 'unknown' (the scan has not answered) | 'fresh' (bloom-triggers.lua is not included from the user's config) | 'included'
function state(scan) { return !scan ? 'unknown' : scan.include ? 'included' : 'fresh' }
// manual = Bloom lines written by the user (file scan, or a live Bloom bind that is not ours)
function manual(scan, binds) { return !!(scan && scan.manual) || (Array.isArray(binds) && binds.some(function(b) { return isBloomBind(b) && !isManagedBind(b) })) }
// The trigger the user's own lines already provide (what Settings shows until a choice is saved)
function manualGesture(scan) { return scan && scan.fingers ? scan.fingers + 'up' : '' }
function comboOf(b) { return Number(b.modmask) + ':' + String(b.key).toLowerCase() }
function boundTo(binds, name) {
    var m = find(mice, name)
    if (!m || !m.key || !Array.isArray(binds)) return []
    return binds.filter(function(b) { return comboOf(b) === m.mask + ':' + m.key })
}
function manualMouse(binds) {
    for (var i = 1; i < mice.length; i++) if (boundTo(binds, mice[i].name).some(function(b) { return isBloomBind(b) && !isManagedBind(b) })) return mice[i].name
    return ''
}
// In use = bound to something that is not Bloom. Bloom's own binds (ours or the user's) never block their own combo.
function inUse(binds, name) { return boundTo(binds, name).some(function(b) { return !isBloomBind(b) }) }
function useLabel(binds, name) {
    var b = boundTo(binds, name).find(function(x) { return !isBloomBind(x) })
    return b ? (b.description || b.dispatcher || 'another action') : ''
}
function errorLine(text) { var t = String(text || '').trim().split('\n').pop(); return t.replace(/^error:\s*/, '').replace(/^.*?hl\.gesture:\s*/, '').slice(0, 90) }
