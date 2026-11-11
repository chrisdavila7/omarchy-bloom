const fs = require('fs'), vm = require('vm'), assert = require('assert');
const o = {}; vm.createContext(o); vm.runInContext(fs.readFileSync('Onboarding.js','utf8').replace('.pragma library',''), o);
assert.equal(o.progress(null, true, false).place, true);
assert.equal(o.progress(null, false, false).place, false);
assert.equal(o.progress({move:false, switch:'bad'}, true, false).move, false);
assert.equal(o.progress({move:-1, place:3}, true, true).move, 8);
assert.equal(o.progress({move:-1, place:3}, true, true).place, 3);
assert(o.touchpad({mice:[{name:'elan-touchpad'}]}));
assert(!o.touchpad({mice:[{name:'mouse'}]}));
let b = o.inspect([{modmask:64,key:'mouse:274',dispatcher:'__lua',arg:'123'}]);
assert.equal(b.confirmed,''); assert.equal(b.labeled,''); assert.equal(b.free,72);   // bound to something not Bloom
b = o.inspect([{modmask:64,key:'mouse:274',dispatcher:'__lua',arg:'123',description:'Bloom'}]);
assert.equal(b.labeled,'Super + Middle'); assert.equal(b.confirmed,''); assert.equal(b.free,64);
assert.equal(o.inspect([{modmask:64,key:'mouse:274',dispatcher:'__lua',arg:'1',description:'bloom'}]).labeled,'');  // case-sensitive
assert.equal(o.inspect([]).free,64);
assert.equal(o.inspect([{modmask:64,key:'mouse:274',dispatcher:'__lua',arg:'1',description:'Other'},{modmask:72,key:'mouse:274'}]).free,68);
assert.equal(o.inspect([{modmask:64,key:'mouse:274',description:'Other'},{modmask:72,key:'mouse:274'},{modmask:68,key:'mouse:274'}]).free,undefined);
assert(o.inspect([{modmask:64,key:'mouse:274',dispatcher:'exec',arg:'omarchy-shell io.github.chrisdavila7.bloom toggle'}]).confirmed);
assert(!o.inspect([{arg:'echo omarchy-shell io.github.chrisdavila7.bloom toggle-other'}]).confirmed);
const free = o.inspect([]);
const withPad = o.setup(true, free), noPad = o.setup(false, free);
assert(withPad.includes('\nhl.gesture({ fingers = 3, direction = "up"'));            // active, not commented out
assert(!/^--\s*hl\.gesture/m.test(withPad));
assert(withPad.includes('-- remove if 3-finger swipe up is already used'));
assert(withPad.includes('hl.exec_cmd("omarchy-shell io.github.chrisdavila7.bloom toggle")'));
assert(withPad.includes('o.bind("SUPER + mouse:274", "Bloom"'));
assert(!noPad.includes('hl.gesture'));
assert(!noPad.includes('3-finger'));
assert(noPad.includes('o.bind("SUPER + mouse:274", "Bloom"'));
assert(o.setup(true, o.inspect([{modmask:64,key:'mouse:274',description:'x'}])).includes('o.bind("SUPER + ALT + mouse:274"'));
assert(o.setup(false, o.inspect([{modmask:64,key:'mouse:274'},{modmask:72,key:'mouse:274'}])).includes('o.bind("SUPER + CTRL + mouse:274"'));
assert(!o.setup(false,null).includes('o.bind('));
assert.equal((noPad.match(/hl.layer_rule/g)||[]).length,2);
// the README example is the generator's output
const readme = fs.readFileSync('README.md','utf8');
const m = readme.match(/```lua\n(-- Bloom setup[\s\S]*?)\n```/);
assert(m && m[1] === withPad, 'README setup example must equal the generator output');
const learned=o.progress(null,false,false), shows=o.progress(null,false,true);
const hint=(hover,occ,vert=false,drag=false,seen={},place=false)=>o.hint(true,learned,shows,seen,hover,occ,false,false,vert,drag,place);
assert.equal(hint(false,false),'switch'); assert.equal(hint(true,true),'move');
assert.equal(hint(true,true,false,false,{},true),'move');            // eligibility alone (no drag) never shows place
assert.equal(hint(true,true,false,true),'');                         // dragging, not eligible
assert.equal(hint(true,true,false,true,{},true),'place');            // dragging over an eligible petal
assert.equal(hint(false,false,false,true,{},true),'place');          // in the chip corridor
learned.move=true; assert.equal(hint(true,true),'');
learned.place=true; assert.equal(hint(true,true,false,true,{},true),'');
learned.switch=true; assert.equal(hint(false,false),'well'); assert.equal(hint(false,false,true),'');
shows.well=8; assert.equal(hint(false,false),''); assert.equal(hint(false,false,false,false,{well:true}),'well');
assert.equal(o.hint(false,learned,shows,{},true,true,false,false,false,false,false),'');
assert.equal(o.hint(true,o.progress(null,false,false),o.progress(null,false,true),{},false,false,true,false,false,false,false),'');   // well hover

assert(!o.inspect([{dispatcher:'exec',arg:'echo omarchy-shell io.github.chrisdavila7.bloom toggle'}]).confirmed);
assert(!o.inspect([{dispatcher:'__lua',arg:'omarchy-shell io.github.chrisdavila7.bloom toggle'}]).confirmed);
assert(o.inspect([{dispatcher:'__lua',arg:'242'}]).opaque);
console.log('Onboarding tests passed');
