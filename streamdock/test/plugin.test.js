// Runs the plugin against a stand-in for VSD Craft / Stream Dock: the same command line,
// registration and JSON events over a local WebSocket.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { WebSocketServer } = require('ws');

const ENTRY = process.env.PLUGIN_ENTRY || path.join(__dirname, '..', 'com.milksuite.streamdock.milksuite.sdPlugin', 'plugin', 'index.js');
const P = 'com.milksuite.streamdock.milksuite.';

function svgOf(msg) {
    const url = msg.payload.image;
    assert.ok(url.startsWith('data:image/svg+xml;charset=utf8,'), 'an SVG picture');
    return decodeURIComponent(url.slice(url.indexOf(',') + 1));
}
const isSvg = m => m.payload.image.startsWith('data:image/svg+xml');
const text = m => isSvg(m) ? svgOf(m) : '';

async function start(dir, entry = ENTRY, extraEnv = { MILKSUITE_DOCK_IDLE_MS: '0' }) {
    const wss = new WebSocketServer({ port: 0, host: '127.0.0.1' });
    await new Promise(r => wss.on('listening', r));
    const port = wss.address().port;
    const got = [];
    let waiters = [];
    let sock;
    const connected = new Promise(r => wss.on('connection', s => {
        sock = s;
        s.on('message', d => {
            const m = JSON.parse(d.toString());
            got.push(m);
            waiters = waiters.filter(w => !(w.test(m) && (w.resolve(m), true)));
        });
        r();
    }));
    const info = JSON.stringify({ application: { language: 'en', platform: 'windows', version: '3.10.200' }, devices: [] });
    const child = spawn(process.execPath, [entry, '-port', String(port), '-pluginUUID', 'PLUGINID', '-registerEvent', 'registerPlugin', '-info', info],
        { env: { ...process.env, MILKSUITE_DOCK_DIR: dir, ...extraEnv }, cwd: path.dirname(entry), stdio: ['ignore', 'pipe', 'pipe'] });
    let stderr = '';
    child.stderr.on('data', d => stderr += d);
    await connected;
    const next = (testFn, ms = 3000) => {
        const found = got.find(testFn);
        if (found) { got.splice(got.indexOf(found), 1); return Promise.resolve(found); }
        return new Promise((resolve, reject) => {
            const w = { test: testFn, resolve: m => { got.splice(got.indexOf(m), 1); clearTimeout(t); resolve(m); } };
            const t = setTimeout(() => { waiters = waiters.filter(x => x !== w); reject(new Error('timed out; stderr: ' + stderr)); }, ms);
            waiters.push(w);
        });
    };
    const send = m => sock.send(JSON.stringify(m));
    const image = ctx => next(m => m.event === 'setImage' && m.context === ctx).then(svgOf);
    const raw = ctx => next(m => m.event === 'setImage' && m.context === ctx);
    const stop = () => { child.kill(); wss.close(); };
    return { got, next, send, image, raw, stop, child };
}

function writeDock(dir, o) {
    const d = { live: true, wow: true, keys: true, copper: 123456789, today: 34567, sessionSecs: 3600, sessionGold: 250000, sessionXp: 12000,
        level: 20, xp: 1000, xpMax: 4000, xpLeft: 3000, rested: 2500, free: 24, total: 26, mail: true, hearth: 0, hearthPlace: 'Goldshire',
        durability: 13, ms: 61, fps: 60, friends: 3, guild: 7, updated: new Date().toISOString(), ...o };
    fs.writeFileSync(path.join(dir, 'dock.json'), JSON.stringify(d));
}
const appear = (action, ctx, controller = 'Keypad', w = 144, h = 144, settings = {}) =>
    ({ event: 'willAppear', action: P + action, context: ctx, device: 'DEV', payload: { settings, controller, width: w, height: h, coordinates: { column: 0, row: 0 } } });
const settingsFor = (action, ctx, settings) => ({ event: 'didReceiveSettings', action: P + action, context: ctx, device: 'DEV', payload: { settings, coordinates: { column: 0, row: 0 } } });
const K = require('../com.milksuite.streamdock.milksuite.sdPlugin/propertyInspector/keys.js');
const readWant = dir => { try { return fs.readFileSync(path.join(dir, 'dock-want.txt'), 'utf8').split('\n').filter(Boolean); } catch { return []; } };
const keyUp = (action, ctx) => ({ event: 'keyUp', action: P + action, context: ctx, payload: { settings: {}, coordinates: { column: 0, row: 0 } } });
const readRequest = dir => { try { return fs.readFileSync(path.join(dir, 'dock-request.txt'), 'utf8'); } catch { return ''; } };
const waitFor = async (fn, ms = 3000) => { const end = Date.now() + ms; while (Date.now() < end) { if (fn()) return true; await new Promise(r => setTimeout(r, 50)); } return false; };
// A tiny real PNG (1 x 1), as the app's pictures would be.
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64');

test('the MilkSuite Stream Dock plugin', async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dock-'));
    writeDock(dir, {});
    const sd = await start(dir);
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });

    await t.test('registers with VSD Craft the usual way', async () => {
        const m = await sd.next(m => m.event === 'registerPlugin');
        assert.strictEqual(m.uuid, 'PLUGINID');
    });

    await t.test('Gold: gold, today\'s change and gold per hour', async () => {
        sd.send(appear('gold', 'G1'));
        const svg = await sd.image('G1');
        assert.match(svg, /12,345g/);
        assert.match(svg, /\+3g 45s/);
        assert.match(svg, /\+25g\/hr/, '25g made in an hour');
        assert.match(svg, /width="144" height="144"/);
        assert.doesNotMatch(svg, /filter|<style|<image/, 'plain SVG the device can draw');
    });

    await t.test('XP: to level up, XP per hour, rested', async () => {
        sd.send(appear('xp', 'X1'));
        const svg = await sd.image('X1');
        assert.match(svg, /Level 20/);
        assert.match(svg, />3,000</);
        assert.match(svg, /\+12\.0k\/hr/);
        assert.match(svg, /Rested 2\.5k/);
    });

    await t.test('Bags, Durability, Latency and Online', async () => {
        sd.send(appear('bags', 'B1'));
        let svg = await sd.image('B1');
        assert.match(svg, />24</); assert.match(svg, /of 26/);
        sd.send(appear('durability', 'D1'));
        svg = await sd.image('D1');
        assert.match(svg, />13%</); assert.match(svg, /#ff5a4a/, 'badly worn gear is red');
        sd.send(appear('net', 'N1'));
        svg = await sd.image('N1');
        assert.match(svg, />61 ms</); assert.match(svg, /60 fps/);
        sd.send(appear('social', 'S1'));
        svg = await sd.image('S1');
        assert.match(svg, /Friends 3/); assert.match(svg, /Guild 7/);
    });

    await t.test('icon buttons show the app\'s pictures with the real game icons', async () => {
        fs.mkdirSync(path.join(dir, 'dock-img'), { recursive: true });
        fs.writeFileSync(path.join(dir, 'dock-img', 'hearth.png'), PNG);
        sd.send(appear('hearth', 'H1'));
        const m = await sd.raw('H1');
        assert.strictEqual(m.payload.image, 'data:image/png;base64,' + PNG.toString('base64'));
        sd.send(appear('character', 'C1'));
        const c = await sd.image('C1');
        assert.match(c, /Character/, 'without the app\'s picture yet, a plain one');
        fs.writeFileSync(path.join(dir, 'dock-img', 'character.png'), PNG);
        await sd.next(m => m.event === 'setImage' && m.context === 'C1' && !isSvg(m));
    });

    await t.test('pressing a key button asks the app to press its game key', async () => {
        const keys = { hearth: 1, character: 2, interact: 3, map: 4, allbags: 5, screenshot: 6 };
        for (const [action, n] of Object.entries(keys)) {
            const before = readRequest(dir);
            sd.send(appear(action, 'K' + n));
            sd.send(keyUp(action, 'K' + n));
            assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('key ' + n + ' ')), action + ' asks for key ' + n);
        }
        const before = readRequest(dir);
        sd.send(keyUp('gold', 'G1'));
        sd.send(keyUp('mail', 'M1'));
        await new Promise(r => setTimeout(r, 300));
        assert.strictEqual(readRequest(dir), before, 'info buttons press nothing');
    });

    await t.test('a key button set to your own WoW key presses that key', async () => {
        sd.send(appear('character', 'OWN', 'Keypad', 144, 144, { key: 'shift-c' }));
        await sd.raw('OWN');
        let before = readRequest(dir);
        sd.send(keyUp('character', 'OWN'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Shift+C ')), 'asks for Shift+C');
        fs.writeFileSync(path.join(dir, 'dock-img', 'character-own.png'), Buffer.concat([PNG, Buffer.from([0])]));
        await sd.next(m => m.event === 'setImage' && m.context === 'OWN' && m.payload.image.endsWith(Buffer.concat([PNG, Buffer.from([0])]).toString('base64')), 3000);
        sd.send(settingsFor('character', 'OWN', { key: 'C' }));
        before = readRequest(dir);
        await new Promise(r => setTimeout(r, 50));
        sd.send(keyUp('character', 'OWN'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press C ')), 'a changed setting is used at once');
        sd.send(settingsFor('character', 'OWN', { key: 'Alt+F4' }));
        await sd.next(m => m.event === 'setImage' && m.context === 'OWN' && /can.t be used/i.test(text(m)) || false, 3000).catch(() => null);
        before = readRequest(dir);
        sd.send(keyUp('character', 'OWN'));
        await new Promise(r => setTimeout(r, 300));
        assert.strictEqual(readRequest(dir), before, 'a refused key presses nothing');
        sd.send(settingsFor('character', 'OWN', { key: '' }));
        before = readRequest(dir);
        await new Promise(r => setTimeout(r, 50));
        sd.send(keyUp('character', 'OWN'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('key 2 ')), 'left empty, it uses MilkSuite\'s own key again');
    });

    await t.test('Game key: any key, with an icon and a name you pick', async () => {
        const set = { key: 'Shift+M', icon: 'ability_mount_ridinghorse', label: 'Mount' };
        sd.send(appear('gamekey', 'GK', 'Keypad', 144, 144, set));
        const first = await sd.image('GK');
        assert.match(first, /Mount/, 'a plain picture until the app draws it');
        assert.ok(await waitFor(() => readWant(dir).includes('ability_mount_ridinghorse|Mount|Shift+M')), 'asks the app for its picture');
        const file = 'g-' + K.hash('ability_mount_ridinghorse|Mount|Shift+M') + '.png';
        fs.writeFileSync(path.join(dir, 'dock-img', file), PNG);
        await sd.next(m => m.event === 'setImage' && m.context === 'GK' && !isSvg(m));
        const before = readRequest(dir);
        sd.send(keyUp('gamekey', 'GK'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Shift+M ')));
        sd.send(appear('gamekey', 'GK2', 'Keypad', 144, 144, { icon: '../../evil', label: 'x|y\nz' }));
        assert.match(await sd.image('GK2'), /Set a key/, 'no key yet: says so');
        assert.ok(await waitFor(() => readWant(dir).includes('inv_misc_questionmark|x y z|')), 'an odd icon name falls back; the name is cleaned');
        const b2 = readRequest(dir);
        sd.send(keyUp('gamekey', 'GK2'));
        await new Promise(r => setTimeout(r, 300));
        assert.strictEqual(readRequest(dir), b2, 'with no key, pressing does nothing');
        sd.send({ event: 'willDisappear', action: P + 'gamekey', context: 'GK2', payload: { settings: {} } });
        assert.ok(await waitFor(() => !readWant(dir).some(l => l.includes('x y z'))), 'a removed button\'s picture is no longer asked for');
    });

    await t.test('Game key: hands your WoW key bindings to its settings panel', async () => {
        sd.send(appear('gamekey', 'GKB', 'Keypad', 144, 144, {}));
        await sd.image('GKB');
        fs.writeFileSync(path.join(dir, 'dock-binds.json'), JSON.stringify({ who: 'x', at: 1767100000, keys: { 'Shift+M': { label: 'Swift Brown Horse', icon: 'ability_mount_ridinghorse' } } }));
        sd.send({ event: 'sendToPlugin', action: P + 'gamekey', context: 'GKB', payload: { want: 'binds' } });
        const m = await sd.next(m => m.event === 'sendToPropertyInspector' && m.context === 'GKB');
        assert.strictEqual(m.action, P + 'gamekey');
        assert.strictEqual(m.payload.binds['Shift+M'].label, 'Swift Brown Horse');
        fs.rmSync(path.join(dir, 'dock-binds.json'));
        sd.send({ event: 'propertyInspectorDidAppear', action: P + 'gamekey', context: 'GKB', payload: {} });
        const m2 = await sd.next(m => m.event === 'sendToPropertyInspector' && m.context === 'GKB');
        assert.strictEqual(m2.payload.binds, null, 'none kept yet: says so');
        sd.send({ event: 'willDisappear', action: P + 'gamekey', context: 'GKB', payload: { settings: {} } });
    });

    await t.test('MilkSuite page: opens a part\'s page in the game, with its name and icon', async () => {
        sd.send(appear('page', 'PG', 'Keypad', 144, 144, { part: 'gold' }));
        assert.match(await sd.image('PG'), /GoldTrail/, 'a plain picture until the app draws it');
        assert.ok(await waitFor(() => readWant(dir).includes('inv_misc_coin_01|GoldTrail|Ctrl+Shift+F19')), 'asks the app for its picture, with GoldTrail\'s icon');
        let before = readRequest(dir);
        sd.send(keyUp('page', 'PG'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Ctrl+Shift+F19 ')), 'pressing it presses GoldTrail\'s key');
        sd.send(appear('page', 'PG2', 'Keypad', 144, 144, {}));
        assert.ok(await waitFor(() => readWant(dir).includes('inv_drink_milk_01|MilkSuite|Ctrl+Shift+F13')), 'not chosen yet: the main MilkSuite page');
        sd.send(settingsFor('page', 'PG2', { part: 'milktable' }));
        assert.ok(await waitFor(() => readWant(dir).includes('inv_misc_dice_02|MilkTable|Shift+F16')), 'a new choice is used at once');
        before = readRequest(dir);
        sd.send(keyUp('page', 'PG2'));
        assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Shift+F16 ')));
        sd.send(settingsFor('page', 'PG2', { part: '../junk' }));
        assert.ok(await waitFor(() => readWant(dir).includes('inv_drink_milk_01|MilkSuite|Ctrl+Shift+F13')), 'an unknown choice falls back to the main page');
        sd.send({ event: 'willDisappear', action: P + 'page', context: 'PG2', payload: { settings: {} } });
        sd.send({ event: 'willDisappear', action: P + 'page', context: 'PG', payload: { settings: {} } });
    });

    await t.test('Mail: lit with new mail', async () => {
        sd.send(appear('mail', 'M1'));
        assert.match(await sd.image('M1'), /New mail/);
        writeDock(dir, { mail: false });
        await sd.next(m => m.event === 'setImage' && m.context === 'M1' && /No mail/.test(text(m)));
    });

    await t.test('updates by itself when the game changes', async () => {
        writeDock(dir, { free: 3, total: 26, copper: 5000, today: -120000, sessionGold: -50000 });
        const svg = await sd.next(m => m.event === 'setImage' && m.context === 'B1' && />3</.test(text(m))).then(svgOf);
        assert.match(svg, /#ff5a4a/, 'nearly full bags turn red');
        const g = await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /50s/.test(text(m))).then(svgOf);
        assert.match(g, /-12g/);
        assert.match(g, /-5g\/hr/);
    });

    await t.test('per hour waits for two minutes of play; max level, no hearthstone, nothing to repair', async () => {
        writeDock(dir, { sessionSecs: 60, xpMax: 0, xp: 0, xpLeft: 0, durability: null });
        const g = await sd.next(m => m.event === 'setImage' && m.context === 'G1' && !/\/hr/.test(text(m)) && /12,345g/.test(text(m))).then(svgOf);
        assert.doesNotMatch(g, /\/hr/);
        await sd.next(m => m.event === 'setImage' && m.context === 'X1' && /Max level/.test(text(m)));
        await sd.next(m => m.event === 'setImage' && m.context === 'D1' && /No wear/.test(text(m)));
    });

    await t.test('WoW not seen, or the app closed, is said plainly', async () => {
        writeDock(dir, { live: false, wow: true });
        await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /No dots seen/.test(text(m)) && /milk dock/.test(text(m)));
        writeDock(dir, { live: false, wow: false });
        await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /WoW not seen/.test(text(m)));
        writeDock(dir, { updated: new Date(Date.now() - 60000).toISOString() });
        await sd.next(m => m.event === 'setImage' && m.context === 'B1' && /Open MilkSuite/.test(text(m)));
        await sd.next(m => m.event === 'setImage' && m.context === 'H1' && /Open MilkSuite/.test(text(m)), 3000);
        fs.writeFileSync(path.join(dir, 'dock.json'), '{not json');
        await new Promise(r => setTimeout(r, 800));
        assert.strictEqual(sd.child.exitCode, null, 'a broken file doesn\'t stop the plugin');
    });

    await t.test('removing a button and odd events don\'t stop it', async () => {
        sd.send({ event: 'willDisappear', action: P + 'gold', context: 'G1', payload: { settings: {} } });
        sd.send({ event: 'touchTap', action: P + 'xp', context: 'X1', payload: { controller: 'Knob', tapPos: [10, 10], hold: false } });
        sd.send({ event: 'dialRotate', action: P + 'gold', context: 'G1', payload: { ticks: 3 } });
        sd.send({ event: 'deviceDidConnect', device: 'DEV' });
        sd.send({ event: 'keyUp', action: P + 'nothing', context: 'X', payload: {} });
        sd.send(appear('page', 'OLD'));
        await new Promise(r => setTimeout(r, 500));
        assert.strictEqual(sd.child.exitCode, null);
    });
});

// With DOCK_SAMPLE set to a dock.json the app itself wrote (MilkSuiteLog.exe --docktest <strip> <file>),
// the plugin reads it as the app means it.
// MilkSuite's own pages, in their own group in VSD Craft ("MilkSuite parts"): one button per part.
const PARTS_ENTRY = process.env.PARTS_ENTRY || path.join(__dirname, '..', 'com.milksuite.streamdock.parts.sdPlugin', 'plugin', 'index.js');
test('the MilkSuite parts plugin', async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'msparts-'));
    writeDock(dir, { live: true, wow: true });
    const sd = await start(dir, PARTS_ENTRY);
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
    const Q = 'com.milksuite.streamdock.parts.';
    const wantParts = () => { try { return fs.readFileSync(path.join(dir, 'dock-want-parts.txt'), 'utf8').split('\n').filter(Boolean); } catch { return []; } };
    sd.send({ event: 'willAppear', action: Q + 'gold', context: 'G', payload: { settings: {}, controller: 'Keypad', coordinates: { column: 0, row: 0 } } });
    assert.match(await sd.image('G'), /GoldTrail/, 'the GoldTrail button, with no settings to fill in');
    assert.ok(await waitFor(() => wantParts().includes('inv_misc_coin_01|GoldTrail|Ctrl+Shift+F19')), 'asks the app for its picture in its own file');
    assert.deepStrictEqual(readWant(dir), [], 'and leaves the main plugin\'s file alone');
    let before = readRequest(dir);
    sd.send({ event: 'keyUp', action: Q + 'gold', context: 'G', payload: { settings: {}, coordinates: { column: 0, row: 0 } } });
    assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Ctrl+Shift+F19 ')), 'pressing it presses GoldTrail\'s key');
    sd.send({ event: 'willAppear', action: Q + 'consumables', context: 'C', payload: { settings: {}, controller: 'Keypad', coordinates: { column: 1, row: 0 } } });
    assert.ok(await waitFor(() => wantParts().includes('inv_potion_32|Consumables|Shift+F17')));
    before = readRequest(dir);
    sd.send({ event: 'keyUp', action: Q + 'consumables', context: 'C', payload: { settings: {}, coordinates: { column: 1, row: 0 } } });
    assert.ok(await waitFor(() => readRequest(dir) !== before && readRequest(dir).startsWith('press Shift+F17 ')));
});

test('the two plugins\' button lists', () => {
    const K = require('../com.milksuite.streamdock.milksuite.sdPlugin/propertyInspector/keys.js');
    const main = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'com.milksuite.streamdock.milksuite.sdPlugin', 'manifest.json'), 'utf8'));
    const parts = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'com.milksuite.streamdock.parts.sdPlugin', 'manifest.json'), 'utf8'));
    assert.ok(!main.Actions.some(a => a.UUID.endsWith('.page')), 'the in-game buttons no longer hold the MilkSuite pages');
    assert.notStrictEqual(parts.Category, main.Category, 'the pages are a group of their own');
    assert.deepStrictEqual(parts.Actions.map(a => [a.UUID, a.Name]), K.PARTS.map(p => ['com.milksuite.streamdock.parts.' + p.part, p.title]), 'one button per part, in the parts list\'s order');
    assert.strictEqual(parts.Version, main.Version);
});

// Animations: a brief idle motion now and then, and a short one when something happens.
async function collect(sd, ctx, ms) {
    const seen = [], end = Date.now() + ms;
    for (;;) {
        const left = end - Date.now();
        if (left <= 0) return seen;
        try { const m = await sd.next(m => m.event === 'setImage' && m.context === ctx, left); seen.push(m.payload.image.startsWith('data:image/svg') ? svgOf(m) : m.payload.image); }
        catch { return seen; }
    }
}
test('animated buttons', async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dockanim-'));
    writeDock(dir, { mail: false });
    const sd = await start(dir, ENTRY, { MILKSUITE_DOCK_IDLE_MS: '600', MILKSUITE_DOCK_FRAME_MS: '40' });
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });

    await t.test('idle: a card moves now and then, then settles', async () => {
        sd.send(appear('xp', 'X'));
        const first = await sd.image('X');
        const seen = await collect(sd, 'X', 1500);
        assert.ok(new Set(seen).size >= 3, 'several different frames: ' + new Set(seen).size);
        const moved = seen.findIndex(x => x !== first);
        assert.ok(moved >= 0 && seen.indexOf(first, moved) > moved, 'back to the figures afterwards');
    });
    await t.test('mail: in colour with no mail, and the envelope opens when mail comes', async () => {
        sd.send(appear('mail', 'M'));
        const calm = await sd.image('M');
        assert.match(calm, /envelope/, 'a drawn envelope');
        assert.doesNotMatch(calm, /#3a352c/, 'never the grey "off" envelope');
        writeDock(dir, { mail: true });
        const seen = await collect(sd, 'M', 1000);
        assert.ok(new Set(seen).size >= 4, 'it animates: ' + new Set(seen).size);
        assert.ok(seen.some(s => /id="letter"/.test(s)), 'a letter pops out');
        assert.ok(seen.some(s => /New mail/.test(s)));
    });
    await t.test('gold up: the amount floats up; gold down: nothing', async () => {
        sd.send(appear('gold', 'G'));
        await sd.image('G');
        writeDock(dir, { mail: true, copper: 123456789 + 1200 });
        const up = await collect(sd, 'G', 900);
        assert.ok(up.some(s => s.includes('+12s')), 'shows +12s: ' + up.length + ' ' + (up[0] || '').slice(0, 900));
        writeDock(dir, { mail: true, copper: 123000000 });
        assert.ok(!(await collect(sd, 'G', 700)).some(s => /\+\d/.test(s.replace(/\+[^<]*?(today|\/hr)/g, ''))), 'no + when it goes down');
    });
    await t.test('bags shake at 5 free or fewer; durability under 25% pulses red', async () => {
        writeDock(dir, { mail: true, free: 4, durability: 13 });
        sd.send(appear('bags', 'B'));
        sd.send(appear('durability', 'D'));
        const bags = await collect(sd, 'B', 1300);
        assert.ok(bags.some(s => /translate\((-?[1-9])/.test(s)), 'the bag card shakes');
        const dur = await collect(sd, 'D', 1300);
        assert.ok(dur.filter(s => s.includes('#ff5a4a')).length >= 1 && new Set(dur).size >= 2, 'the number pulses red');
    });
    await t.test('ding: Level up!', async () => {
        writeDock(dir, { mail: true, level: 21 });
        assert.ok((await collect(sd, 'X', 900)).some(s => s.includes('Level up!')));
    });
    await t.test('XP to level, with how long at this session\'s rate', async () => {
        writeDock(dir, { mail: true, xpLeft: 18200, sessionXp: 7000, sessionSecs: 3600 });
        sd.send(appear('xptime', 'XT'));
        const img = await sd.image('XT');
        assert.match(img, /18\.2k/); assert.match(img, /2h 36m/);
        writeDock(dir, { mail: true, xpLeft: 18200, sessionXp: 0, sessionSecs: 30 });
        assert.ok((await collect(sd, 'XT', 900)).some(s => /earning/.test(s)), 'too early: earning...');
        assert.ok(!(await collect(sd, 'XT', 300)).some(s => /NaN|Infinity/.test(s)));
    });
    await t.test('icon buttons: a shine sweeps across now and then, and a flash when pressed', async () => {
        const img = path.join(dir, 'dock-img');
        fs.mkdirSync(img, { recursive: true });
        const frame = tag => Buffer.concat([PNG, Buffer.from(tag)]);
        const url = tag => 'data:image/png;base64,' + frame(tag).toString('base64');
        fs.writeFileSync(path.join(img, 'hearth.png'), frame('base'));
        for (const t of ['1', '2', '3', '4', '5', 'p']) fs.writeFileSync(path.join(img, 'hearth~' + t + '.png'), frame(t));
        sd.send(appear('hearth', 'H'));
        const seen = await collect(sd, 'H', 1500);
        assert.ok(seen.includes(url('3')) && seen.includes(url('base')), 'the shine frames play, then the picture comes back');
        sd.got.splice(0, sd.got.length);
        sd.send(keyUp('hearth', 'H'));
        assert.ok((await collect(sd, 'H', 400)).includes(url('p')), 'pressing it flashes');
        sd.send({ event: 'willDisappear', action: P + 'hearth', context: 'H', payload: { settings: {} } });
    });
    await t.test('a removed button stops animating', async () => {
        sd.send({ event: 'willDisappear', action: P + 'bags', context: 'B', payload: { settings: {} } });
        await new Promise(r => setTimeout(r, 100));
        sd.got.splice(0, sd.got.length);
        assert.strictEqual((await collect(sd, 'B', 1300)).length, 0);
    });
});

test('reads the file the app writes', { skip: !process.env.DOCK_SAMPLE }, async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dock-'));
    const d = JSON.parse(fs.readFileSync(process.env.DOCK_SAMPLE, 'utf8'));
    d.updated = new Date().toISOString();   // the app wrote it a moment ago
    fs.writeFileSync(path.join(dir, 'dock.json'), JSON.stringify(d));
    const sd = await start(dir);
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
    sd.send(appear('gold', 'G'));
    const g = await sd.image('G');
    assert.match(g, />5g 0s</);
    assert.match(g, /\+3g\/hr/);
    sd.send(appear('xp', 'X'));
    const x = await sd.image('X');
    assert.match(x, /Level 20/); assert.match(x, />3,000</); assert.match(x, /\+10\.0k\/hr/);
    sd.send(appear('bags', 'B'));
    assert.match(await sd.image('B'), />22</);
    sd.send(appear('net', 'N'));
    assert.match(await sd.image('N'), />61 ms</);
});
