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

test('MilkSuite pages: the same parts, keys and icons as the game', () => {
    const fs = require('node:fs'), path = require('node:path');
    const root = path.join(__dirname, '..', '..');
    const lua = fs.readFileSync(path.join(root, 'addons/MilkSuite_Dock/Keys.lua'), 'utf8');
    const order = /Keys\.PARTS = \{([^}]*)\}/.exec(lua)[1].match(/"([a-z]+)"/g).map(x => x.slice(1, -1));
    assert.deepStrictEqual(K.PARTS.map(p => p.part), order, 'same parts in the same order as the game part');
    K.PARTS.forEach((p, i) => {
        const want = i < 12 ? 'Ctrl+Shift+F' + (13 + i) : 'Shift+F' + (i + 1);
        assert.strictEqual(p.combo, want, p.part + ': ' + p.combo);
        assert.ok(K.parse(p.combo).ok && !p.combo.includes('Alt'), p.part + ' key is allowed');
        assert.strictEqual(K.cleanLabel(p.title), p.title, p.part + ' name fits on the button');
        assert.ok(K.iconOk(p.icon));
    });
    const core = fs.readFileSync(path.join(root, 'addons/MilkSuite/Core.lua'), 'utf8');
    for (const p of K.PARTS.filter(p => p.part !== 'general')) {
        const m = new RegExp('(?:^|\\s)' + p.part + '\\s*=\\s*\\{[^\\n]*icon = "Interface\\\\\\\\Icons\\\\\\\\([A-Za-z0-9_]+)"', 'm').exec(core)
            || (p.part === 'milktable' && /MilkTable[^\n]*Icons\\\\([A-Za-z0-9_]+)/.exec(core));
        assert.ok(m, 'found ' + p.part + ' in Core.lua');
        assert.strictEqual(p.icon, m[1].toLowerCase(), p.part + ' uses its tab icon');
    }
});
