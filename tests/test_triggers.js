const fs = require('fs'), vm = require('vm'), assert = require('assert'), cp = require('child_process'), os = require('os'), path = require('path');
const t = {}; vm.createContext(t); vm.runInContext(fs.readFileSync('Triggers.js', 'utf8').replace('.pragma library', ''), t);
const TOG = 'omarchy-shell io.github.chrisdavila7.bloom toggle';
const J = (v) => JSON.parse(JSON.stringify(v));
const tmp = (p) => fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), p));
const body = (s) => s.replace(/^\(function\(\)\n|\nend\)\(\)$/g, '');

// validation: independent, strict
for (const g of ['off', '3up', '4up']) assert.equal(t.validGesture(g), g);
for (const m of ['off', 'super-middle', 'super-alt-middle']) assert.equal(t.validMouse(m), m);
for (const bad of ['', 'on', '3UP', '5up', '3down', 'super-back', null, undefined, 3, 'super-left']) { assert.equal(t.validGesture(bad), null); assert.equal(t.validMouse(bad), null); }

// generated file
const f = t.fileText('3up', 'super-middle');
assert(f.startsWith('-- Managed by Bloom'));
assert(f.includes('hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("' + TOG + '") end }); BLOOM_GESTURE = "3up"'));
assert(f.includes('hl.bind("SUPER + mouse:274", hl.dsp.exec_cmd("' + TOG + '"), { description = "Bloom (managed)" })') && !f.includes('BLOOM_BIND') && !f.includes('remove'));
assert(f.includes('namespace = "^bloom$" }, blur = true, ignore_alpha = 0.2') && f.includes('namespace = "^bloom-veil$"'));
assert(f.includes(t.INCLUDE_LINE) && f.endsWith('\n') && f.includes('BLOOM_GESTURE = nil'));
assert(!/^hl\.(gesture|bind)/m.test(t.fileText('off', 'off')) && t.fileText('off', 'off').includes('-- gesture: off'));
assert(t.fileText('4up', 'off').includes('fingers = 4, direction = "up"') && t.fileText('off', 'super-alt-middle').includes('hl.bind("SUPER + ALT + mouse:274"'));
assert.equal(t.fileText('3up', 'super-middle'), t.fileText('3up', 'super-middle'));   // deterministic
assert(!f.includes('o.bind'));   // `o` is local to Omarchy's bindings.lua: the file must only use the hl API
assert(t.INCLUDE_TEXT.startsWith('--') && t.INCLUDE_TEXT.endsWith(t.INCLUDE_LINE));

// the plugin never uses a Lua handle: no :remove( anywhere in generated Lua, the apply script or the plugin source
{
    const all = [t.APPLY, t.fileText('3up', 'super-middle'), JSON.stringify(t.plan({ oldG: '3up', oldM: 'super-middle', newG: '4up', newM: 'super-alt-middle', first: true }))].join('\n');
    assert(!/:\s*remove\s*\(/.test(all) && !all.includes('BLOOM_BIND'));
    // every QML / JS file of the plugin (Service.qml was split into sibling files)
    for (const f of fs.readdirSync('.').filter(n => /\.(qml|js)$/.test(n))) {
        const code = fs.readFileSync(f, 'utf8').split('\n').filter(l => !l.trim().startsWith('//')).join('\n').replace(/\/\/.*$/gm, '');
        assert(!/:remove\s*\(/.test(code) && !code.includes('BLOOM_BIND'), f + ' uses a Lua handle');
    }
}

// every generated file and apply fragment is valid Lua
const luac = cp.spawnSync('luac', ['-v']).status === 0, lua = cp.spawnSync('lua', ['-v']).status === 0;
function lint(src, tag) {
    if (!luac) return;
    const d = tmp('bloomlua-'), p = path.join(d, 'x.lua');
    fs.writeFileSync(p, src); const r = cp.spawnSync('luac', ['-p', p]); assert.equal(r.status, 0, tag + ': ' + r.stderr); fs.rmSync(d, { recursive: true });
}
lint(t.INCLUDE_LINE, 'include line');
const G = ['off', '3up', '4up'], M = ['off', 'super-middle', 'super-alt-middle'];
let linted = 0;
for (const g of G) for (const m of M) {
    lint(t.fileText(g, m), 'file ' + g + m); linted++
    for (const og of G) for (const om of M) for (const first of [false, true]) {
        const pl = t.plan({ oldG: og, oldM: om, newG: g, newM: m, first });
        for (const k of Object.keys(pl)) if (pl[k] && !/Tag$/.test(k)) { lint('return ' + pl[k], 'plan ' + k); linted++ }
    }
}

// plan: only what changed; the only bind removal is a guarded hl.unbind
{
    const pl = t.plan({ oldG: '3up', oldM: 'super-middle', newG: '4up', newM: 'super-alt-middle', first: false });
    assert(pl.gUnset.includes('BLOOM_GESTURE == "3up"') && pl.gUnset.includes('action = "unset"') && pl.gUnset.includes('bloom-not-owned') && pl.gUnset.includes('pcall('));
    assert(pl.gAdd.includes('fingers = 4') && pl.mAdd.includes('SUPER + ALT + mouse:274') && pl.mAddTag === '72:mouse:274');
    assert(pl.mUnset.includes('hl.unbind("SUPER + mouse:274")') && pl.mUnsetTag === '64:mouse:274');
    assert(pl.restore.includes('fingers = 3') && !pl.restore.includes('unset') && pl.rules === '');
    assert(!JSON.stringify(pl).includes('remove') && !JSON.stringify(pl).includes('BLOOM_BIND'));
    const same = t.plan({ oldG: '3up', oldM: 'super-middle', newG: '3up', newM: 'super-middle', first: false });
    for (const k of Object.keys(same)) assert.equal(same[k], '', k);
    const add = t.plan({ oldG: 'off', oldM: 'off', newG: '3up', newM: 'off', first: true });
    assert.equal(add.gUnset, ''); assert.equal(add.mUnset, ''); assert(add.gAdd && add.rules.includes('layer_rule') && add.mAdd === '');
    const rm = t.plan({ oldG: '3up', oldM: 'off', newG: 'off', newM: 'off', first: false });
    assert(rm.gUnset && !rm.gAdd && rm.restore && !rm.restore.includes('unset'));
    assert.equal(t.applyArgs(pl, 'D', 'T', 'F').length, 11);
}

// Lua semantics against a fake `hl`: the gesture marker gates removal; errors surface only as the eval error
if (lua) {
    const out = (code) => {
        const r = cp.spawnSync('lua', ['-e', 'LOG = {}\nlocal function log(s) LOG[#LOG+1] = s end\n' +
            'hl = { gesture = function(o) log("gesture:" .. o.fingers .. ":" .. (o.action == "unset" and "unset" or "set")) end,\n' +
            '  bind = function(k, d, o) log("bind:" .. k) end, unbind = function(k) log("unbind:" .. k) end,\n' +
            '  dsp = { exec_cmd = function() end }, exec_cmd = function() end, layer_rule = function() log("rule") end }\n' + code + '\nprint(table.concat(LOG, ","))'], { env: { PATH: process.env.PATH } });
        return { ok: r.status === 0, out: r.stdout.toString().trim(), err: r.stderr.toString() };
    };
    const pl = t.plan({ oldG: '3up', oldM: 'super-middle', newG: '4up', newM: 'super-alt-middle', first: true });
    let r = out(body(pl.gUnset)); assert(!r.ok && r.err.includes('bloom-not-owned'), 'gesture removal refused'); assert.equal(r.out, '');
    r = out(t.fileText('3up', 'super-middle') + '\n' + body(pl.gUnset)); assert(r.ok, r.err);
    assert.equal(r.out, 'gesture:3:set,bind:SUPER + mouse:274,rule,rule,gesture:3:unset');
    r = out(body(pl.mUnset)); assert(r.ok && r.out === 'unbind:SUPER + mouse:274');
    r = out(t.fileText('3up', 'off') + '\n' + body(t.plan({ oldG: '4up', oldM: 'off', newG: 'off', newM: 'off' }).gUnset));
    assert(!r.ok && r.err.includes('bloom-not-owned'));
    const u3 = body(t.plan({ oldG: '3up', oldM: 'off', newG: 'off', newM: 'off' }).gUnset);
    r = out(t.fileText('3up', 'off') + '\n' + u3 + '\n' + u3); assert(!r.ok && r.err.includes('bloom-not-owned'));
    r = out('BLOOM_GESTURE = "3up"\n' + t.fileText('off', 'off') + '\nprint(tostring(BLOOM_GESTURE))'); assert(r.out.startsWith('nil'));
}
// the include line is a no-op for a missing file (pcall) and loads a valid one
if (lua) {
    const d = tmp('bloomlua-'); fs.mkdirSync(path.join(d, 'hypr'));
    const run = () => cp.spawnSync('lua', ['-e', 'hl = { gesture = function() G = (G or 0) + 1 end, bind = function() B = (B or 0) + 1 return {} end, dsp = { exec_cmd = function() end }, layer_rule = function() end, exec_cmd = function() end }\n' + t.INCLUDE_LINE + '\nprint((G or 0) .. "," .. (B or 0))'], { env: { PATH: process.env.PATH, XDG_CONFIG_HOME: d, HOME: '/nonexistent' } });
    assert.equal(run().stdout.toString().trim(), '0,0');
    fs.writeFileSync(path.join(d, 'hypr', 'bloom-triggers.lua'), t.fileText('3up', 'super-middle'));
    assert.equal(run().stdout.toString().trim(), '1,1');
    fs.writeFileSync(path.join(d, 'hypr', 'bloom-triggers.lua'), 'this is ( not lua');
    assert.equal(run().stdout.toString().trim(), '0,0');
    fs.rmSync(d, { recursive: true });
}

// APPLY against a fake hyprctl: order, fresh bind checks before every bind change, restore on refusal, file last
{
    const d = tmp('bloomapply-'), bin = path.join(d, 'bin'); fs.mkdirSync(bin);
    // fake: `-j binds` prints $FAKE_BINDS; evals are logged, FAIL are refused, NOTOWNED fail with the marker message
    fs.writeFileSync(path.join(bin, 'hyprctl'), '#!/bin/sh\nif [ "$1" = "-j" ]; then echo "binds" >> "$FAKE_LOG"; cat "$FAKE_BINDS"; exit 0; fi\nprintf "%s\\n" "$2" | head -1 >> "$FAKE_LOG"\ncase "$2" in *FAIL*) echo "error: hl.gesture: Gesture will be overshadowed"; exit 7;; *NOTOWNED*) echo "error: bloom-not-owned"; exit 7;; esac\necho ok\n');
    fs.chmodSync(path.join(bin, 'hyprctl'), 0o755);
    const B = (...l) => JSON.stringify(l.map(([mask, key, description]) => ({ modmask: mask, key, description })));
    const MAN = [72, 'mouse:274', 'Bloom (managed)'], USER = [72, 'mouse:274', 'Bloom'], OTHER = [72, 'mouse:274', 'Next window'], U64 = [64, 'mouse:274', 'Bloom'];
    const go = (a, binds, tag) => {
        const log = path.join(d, tag + '.log'), dir = path.join(d, tag), file = path.join(dir, 'bloom-triggers.lua'), bf = path.join(d, tag + '.binds');
        fs.writeFileSync(log, ''); fs.writeFileSync(bf, binds);
        const r = cp.spawnSync('sh', ['-c', t.APPLY, 'sh', ...a, dir, 'FILE-TEXT', file], { env: { PATH: bin + ':' + process.env.PATH, FAKE_LOG: log, FAKE_BINDS: bf } });
        return { code: r.status, out: r.stdout.toString(), log: fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean), file: fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null };
    };
    // args: [gUnset, gAdd, restore, mUnset, mUnsetTag, mAdd, mAddTag, rules]
    let r = go(['gU', 'gA', 'RESTORE', 'mU', '72:mouse:274', 'mA', '64:mouse:274', 'R'], B(MAN), 'ok');   // old managed bind is the only one on its combo; new combo free
    assert.equal(r.code, 0); assert.deepEqual(r.log, ['binds', 'gU', 'gA', 'binds', 'mU', 'binds', 'mA', 'R']); assert.equal(r.file, 'FILE-TEXT'); assert.deepEqual(J(t.parseApply(r.out)), { gesture: 'ok', mouse: 'ok', deferred: false });
    r = go(['', 'gA', '', '', '', '', '', ''], B(), 'add'); assert.equal(r.code, 0); assert.deepEqual(r.log, ['gA']); assert.deepEqual(J(t.parseApply(r.out)), { gesture: '-', mouse: '-', deferred: false });
    // guarded removal: never unbind when the combo holds the user's bind, a duplicate, or an unreadable list
    for (const [tag, binds] of [['user', B(USER)], ['dup', B(MAN, MAN)], ['mixed', B(MAN, USER)], ['other', B(OTHER)], ['garbage', 'not json']]) {
        r = go(['', '', '', 'mU', '72:mouse:274', '', '', ''], binds, 'rm-' + tag);
        assert.equal(r.code, 0, tag); assert(!r.log.includes('mU'), tag + ' must not unbind'); assert.deepEqual(J(t.parseApply(r.out)), { gesture: '-', mouse: 'no', deferred: true }, tag); assert.equal(r.file, 'FILE-TEXT');
    }
    r = go(['', '', '', 'mU', '72:mouse:274', '', '', ''], B(), 'rm-none'); assert(!r.log.includes('mU') && t.parseApply(r.out).mouse === 'ok');   // already gone: nothing to remove
    r = go(['', '', '', 'mU', '72:mouse:274', '', '', ''], B(MAN, U64), 'rm-others-elsewhere'); assert(r.log.includes('mU'));        // a bind on a different combo does not matter
    // add refuses when the combo has any bind that is not exactly our managed one, before ANY change (gesture included)
    for (const [tag, binds] of [['user', B(USER)], ['other', B(OTHER)], ['dup', B(MAN, MAN)], ['garbage', 'x']]) {
        r = go(['gU', 'gA', 'RESTORE', '', '', 'mA', '72:mouse:274', 'R'], binds, 'add-' + tag);
        assert.equal(r.code, 3, tag); assert.deepEqual(r.log, ['binds'], tag); assert.equal(r.file, null); assert(r.out.includes('in use'));
    }
    r = go(['', '', '', '', '', 'mA', '72:mouse:274', ''], B(MAN), 'add-managed'); assert.equal(r.code, 0); assert(!r.log.includes('mA'));   // already ours: no second bind
    r = go(['gU', 'gA FAIL', 'RESTORE', 'mU', '72:mouse:274', 'mA', '64:mouse:274', 'R'], B(MAN), 'refuse');      // gesture refused: old gesture put back, bind untouched, no file
    assert.equal(r.code, 3); assert.deepEqual(r.log, ['binds', 'gU', 'gA FAIL', 'RESTORE']); assert.equal(r.file, null); assert(r.out.includes('overshadowed'));
    r = go(['gU NOTOWNED', 'gA', 'RESTORE', 'mU', '72:mouse:274', 'mA', '64:mouse:274', 'R'], B(MAN), 'notowned');   // old gesture not provably Bloom's: stays; file still written
    assert.equal(r.code, 0); assert.deepEqual(r.log, ['binds', 'gU NOTOWNED', 'binds', 'mU', 'binds', 'mA', 'R']); assert.equal(r.file, 'FILE-TEXT'); assert.deepEqual(J(t.parseApply(r.out)), { gesture: 'no', mouse: 'ok', deferred: true });
    r = go(['', '', '', 'mU NOTOWNED', '72:mouse:274', '', '', ''], B(MAN), 'mfail'); assert.equal(r.code, 0); assert(t.parseApply(r.out).deferred);
    fs.rmSync(d, { recursive: true });
}

// scan output + states
assert.deepEqual(J(t.parseScan('1 0 1 0\n')), { include: true, manual: false, file: true, fingers: 0 });
assert.deepEqual(J(t.parseScan('0 1 0 3\n')), { include: false, manual: true, file: false, fingers: 3 });
assert.equal(t.parseScan('garbage'), null); assert.equal(t.parseScan(''), null); assert.equal(t.parseScan('1 0 1 5'), null);
const S = (i, m, fl, n) => ({ include: !!i, manual: !!m, file: !!fl, fingers: n || 0 });
assert.equal(t.state(null), 'unknown'); assert.equal(t.state(S(0, 0, 0)), 'fresh'); assert.equal(t.state(S(0, 1, 1)), 'fresh'); assert.equal(t.state(S(1, 1, 1)), 'included');
const live = (d, mask = 64) => [{ modmask: mask, key: 'mouse:274', dispatcher: '__lua', arg: '1', description: d }];
assert(t.manual(S(0, 1, 0), [])); assert(!t.manual(S(1, 0, 1), live('Bloom (managed)'))); assert(t.manual(S(0, 0, 0), live('Bloom'))); assert(t.manual(null, live('Bloom'))); assert(!t.manual(null, []));
assert.equal(t.manualGesture(S(0, 1, 0, 3)), '3up'); assert.equal(t.manualGesture(S(0, 1, 0, 4)), '4up'); assert.equal(t.manualGesture(S(0, 1, 0, 0)), ''); assert.equal(t.manualGesture(null), '');
assert.equal(t.manualMouse(live('Bloom')), 'super-middle'); assert.equal(t.manualMouse(live('Bloom', 72)), 'super-alt-middle');
assert.equal(t.manualMouse(live('Bloom (managed)')), ''); assert.equal(t.manualMouse(live('Other')), ''); assert.equal(t.manualMouse([]), '');

// scan script against a scratch config dir (read-only), including the user's real bindings.lua shape
{
    const d = tmp('bloomscan-');
    const scan = () => J(t.parseScan(cp.spawnSync('sh', ['-c', t.SCAN, 'sh', d]).stdout.toString()));
    const TL = '/usr/share/omarchy/bin/omarchy-shell io.github.chrisdavila7.bloom toggle';
    assert.deepEqual(scan(), S(0, 0, 0));
    fs.writeFileSync(path.join(d, 'bindings.lua'), '-- pcall(dofile, ".../bloom-triggers.lua")\n-- hl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("' + TL + '") end })\no.bind("SUPER + X", "x", "y")\n');
    assert.deepEqual(scan(), S(0, 0, 0));   // comments never count
    fs.writeFileSync(path.join(d, 'bindings.lua'), 'o.bind("SUPER + mouse:274", "Bloom", "' + TL + '")\nhl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("' + TL + '") end })\n');
    assert.deepEqual(scan(), S(0, 1, 0, 3));
    fs.writeFileSync(path.join(d, 'bindings.lua'), 'hl.gesture({ fingers = 4, direction = "up", action = function() hl.exec_cmd("' + TL + '") end })\n');
    assert.deepEqual(scan(), S(0, 1, 0, 4));
    fs.writeFileSync(path.join(d, 'bindings.lua'), 'hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })\nhl.gesture({ fingers = 3, direction = "up", action = function() hl.exec_cmd("other") end })\n');
    assert.deepEqual(scan(), S(0, 0, 0));   // someone else's gestures are not Bloom's
    fs.writeFileSync(path.join(d, 'bindings.lua'), 'pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/bloom-triggers.lua")\n');
    assert.deepEqual(scan(), S(1, 0, 0));
    fs.writeFileSync(path.join(d, 'bloom-triggers.lua'), t.fileText('3up', 'super-middle'));
    assert.deepEqual(scan(), S(1, 0, 1));   // our own file never counts as the user's lines
    fs.rmSync(d, { recursive: true });
}

// "In use": bound to anything that is not Bloom; Bloom's own combos never block themselves
const binds = [{ modmask: 64, key: 'mouse:274', description: 'Bloom' }, { modmask: 72, key: 'MOUSE:274', description: 'Next window' }];
assert(!t.inUse(binds, 'super-middle')); assert(t.inUse(binds, 'super-alt-middle')); assert(!t.inUse(binds, 'off'));
assert.equal(t.useLabel(binds, 'super-alt-middle'), 'Next window');
assert(!t.inUse([{ modmask: 64, key: 'mouse:274', description: 'Bloom (managed)' }], 'super-middle'));
assert(!t.inUse([{ modmask: 72, key: 'mouse:272' }, { modmask: 64, key: 'mouse:273' }], 'super-middle'));    // different keys do not collide

assert.equal(t.errorLine('error: return hl.gesture({});:1: hl.gesture: Gesture will be overshadowed by a previous gesture. Previous SWIPE shadows new UP'), 'Gesture will be overshadowed by a previous gesture. Previous SWIPE shadows new UP');
assert(t.errorLine('x'.repeat(300)).length <= 90);
assert.equal(t.mice.length, 3); assert.equal(t.gestures.length, 3);
console.log('triggers: ok, ' + linted + ' Lua snippets linted' + (luac && lua ? '' : ' (lua/luac missing: Lua checks skipped)'));
