// The key reader the plugin and its settings panel share (propertyInspector/keys.js), on the cases in
// dev/fixtures/key_cases.txt that the app checks too.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const K = require('../com.milksuite.streamdock.milksuite.sdPlugin/propertyInspector/keys.js');

const cases = fs.readFileSync(path.join(__dirname, '..', '..', 'dev', 'fixtures', 'key_cases.txt'), 'utf8')
    .split('\n').filter(l => l.includes('\t') && !l.startsWith('#')).map(l => l.split('\t'));

test('reads every case as the app does', () => {
    assert.ok(cases.length > 40);
    for (const [input, want] of cases) {
        const r = K.parse(input);
        if (want.startsWith('!')) {
            assert.strictEqual(r.ok, false, JSON.stringify(input) + ' is refused');
            assert.match(r.why, new RegExp(want.slice(1), 'i'), JSON.stringify(input) + ': ' + r.why);
        } else {
            assert.strictEqual(r.ok, true, JSON.stringify(input) + ': ' + r.why);
            assert.strictEqual(r.combo, want, JSON.stringify(input));
            assert.deepStrictEqual(K.parse(r.combo), r, 'reading its own answer again gives the same');
        }
    }
});

test('records a key pressed in the settings box', () => {
    const ev = (code, o = {}) => ({ code, ctrlKey: false, shiftKey: false, altKey: false, metaKey: false, ...o });
    assert.strictEqual(K.fromEvent(ev('KeyM', { shiftKey: true })), 'Shift+M');
    assert.strictEqual(K.fromEvent(ev('Digit3', { ctrlKey: true, altKey: true })), 'Ctrl+Alt+3');
    assert.strictEqual(K.fromEvent(ev('F7')), 'F7');
    assert.strictEqual(K.fromEvent(ev('Numpad4')), 'Numpad4');
    assert.strictEqual(K.fromEvent(ev('NumpadAdd')), 'NumpadPlus');
    assert.strictEqual(K.fromEvent(ev('BracketLeft')), '[');
    assert.strictEqual(K.fromEvent(ev('Quote')), "'");
    assert.strictEqual(K.fromEvent(ev('ArrowUp')), 'Up');
    assert.strictEqual(K.fromEvent(ev('ShiftLeft', { shiftKey: true })), null, 'a modifier alone is not finished yet');
    assert.strictEqual(K.fromEvent(ev('KeyR', { metaKey: true })), 'Win+R', 'the Windows key is recorded, then refused');
    assert.strictEqual(K.parse(K.fromEvent(ev('KeyR', { metaKey: true }))).ok, false);
});

test('picture names match the app\'s', () => {
    assert.strictEqual(K.hash(''), '811c9dc5');
    assert.strictEqual(K.hash('a'), 'e40c292c');
    assert.strictEqual(K.hash('ability_mount_ridinghorse|Mount|Shift+M'), K.hash('ability_mount_ridinghorse|Mount|Shift+M'));
    assert.match(K.hash('ability_mount_ridinghorse|Mount|Shift+M'), /^[0-9a-f]{8}$/);
});
