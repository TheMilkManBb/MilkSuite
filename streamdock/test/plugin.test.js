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

async function start(dir) {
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
    const child = spawn(process.execPath, [ENTRY, '-port', String(port), '-pluginUUID', 'PLUGINID', '-registerEvent', 'registerPlugin', '-info', info],
        { env: { ...process.env, MILKSUITE_DOCK_DIR: dir }, cwd: path.dirname(ENTRY), stdio: ['ignore', 'pipe', 'pipe'] });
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
    const stop = () => { child.kill(); wss.close(); };
    return { got, next, send, image, stop, child };
}

function writeDock(dir, o) {
    const d = { live: true, page: 1, copper: 123456789, today: 34567, free: 24, total: 26, updated: new Date().toISOString(), ...o };
    fs.writeFileSync(path.join(dir, 'dock.json'), JSON.stringify(d));
}
const appear = (action, ctx, controller = 'Keypad', w = 144, h = 144) =>
    ({ event: 'willAppear', action: P + action, context: ctx, device: 'DEV', payload: { settings: {}, controller, width: w, height: h, coordinates: { column: 0, row: 0 } } });
const readRequest = dir => { try { return fs.readFileSync(path.join(dir, 'dock-request.txt'), 'utf8'); } catch { return ''; } };
const waitFor = async (fn, ms = 3000) => { const end = Date.now() + ms; while (Date.now() < end) { if (fn()) return true; await new Promise(r => setTimeout(r, 50)); } return false; };

test('the MilkSuite Stream Dock plugin', async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dock-'));
    writeDock(dir, {});
    const sd = await start(dir);
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });

    await t.test('registers with VSD Craft the usual way', async () => {
        const m = await sd.next(m => m.event === 'registerPlugin');
        assert.strictEqual(m.uuid, 'PLUGINID');
    });

    await t.test('Gold button: gold and today\'s change', async () => {
        sd.send(appear('gold', 'G1'));
        const svg = await sd.image('G1');
        assert.match(svg, /12,345g/);
        assert.match(svg, /\+3g 45s/);
        assert.match(svg, /width="144" height="144"/);
        assert.doesNotMatch(svg, /filter|<style/, 'plain SVG the device can draw');
    });

    await t.test('Free bag slots button', async () => {
        sd.send(appear('bags', 'B1'));
        const svg = await sd.image('B1');
        assert.match(svg, />24</);
        assert.match(svg, /of 26/);
    });

    await t.test('Mini screen page on a knob: the strip above it shows the page, turning picks', async () => {
        sd.send(appear('page', 'K1', 'Knob', 200, 100));
        let svg = await sd.image('K1');
        assert.match(svg, /Bags/);
        assert.match(svg, /width="200" height="100"/);
        sd.send({ event: 'dialRotate', action: P + 'page', context: 'K1', payload: { ticks: 1, pressed: false, settings: {}, controller: 'Knob' } });
        svg = await sd.image('K1');
        assert.match(svg, /Gold/);
        assert.ok(await waitFor(() => readRequest(dir).startsWith('2 ')), 'asks the app for the Gold page');
        sd.send({ event: 'dialRotate', action: P + 'page', context: 'K1', payload: { ticks: -2, pressed: false, settings: {}, controller: 'Knob' } });
        svg = await sd.image('K1');
        assert.match(svg, /Minimap/, 'turning back past Bags wraps to Minimap');
        assert.ok(await waitFor(() => readRequest(dir).startsWith('3 ')));
        sd.send({ event: 'dialUp', action: P + 'page', context: 'K1', payload: { settings: {}, controller: 'Knob' } });
        assert.match(await sd.image('K1'), /Bags/, 'pressing the knob goes to the next page');
    });

    await t.test('Mini screen page on a button: press for the next page', async () => {
        sd.send(appear('page', 'P1'));
        await sd.image('P1');
        const before = readRequest(dir);
        sd.send({ event: 'keyUp', action: P + 'page', context: 'P1', payload: { settings: {}, coordinates: { column: 1, row: 0 } } });
        await sd.image('P1');
        assert.ok(await waitFor(() => readRequest(dir) !== before && /^[123] /.test(readRequest(dir))));
    });

    await t.test('pressing Gold shows Gold on the mini screen, Bags shows Bags', async () => {
        sd.send({ event: 'keyUp', action: P + 'gold', context: 'G1', payload: { settings: {} } });
        assert.ok(await waitFor(() => readRequest(dir).startsWith('2 ')));
        sd.send({ event: 'keyUp', action: P + 'bags', context: 'B1', payload: { settings: {} } });
        assert.ok(await waitFor(() => readRequest(dir).startsWith('1 ')));
    });

    await t.test('updates by itself when the game changes', async () => {
        writeDock(dir, { free: 3, total: 26, copper: 5000, today: -120000 });
        const svg = await sd.next(m => m.event === 'setImage' && m.context === 'B1' && />3</.test(svgOf(m))).then(svgOf);
        assert.match(svg, /#ff5a4a/, 'nearly full bags turn red');
        const g = await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /50s/.test(svgOf(m))).then(svgOf);
        assert.match(g, /-12g/);
    });

    await t.test('the game page button\'s choice shows on the Stream Dock', async () => {
        writeDock(dir, { page: 3 });
        await sd.next(m => m.event === 'setImage' && m.context === 'P1' && /Minimap/.test(svgOf(m)));
    });

    await t.test('WoW not seen, or the app closed, is said plainly', async () => {
        writeDock(dir, { live: false, wow: true });
        await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /No dots seen/.test(svgOf(m)) && /milk screen/.test(svgOf(m)));
        writeDock(dir, { live: false, wow: false });
        await sd.next(m => m.event === 'setImage' && m.context === 'G1' && /WoW not seen/.test(svgOf(m)));
        writeDock(dir, { updated: new Date(Date.now() - 60000).toISOString() });
        await sd.next(m => m.event === 'setImage' && m.context === 'B1' && /Open MilkSuite/.test(svgOf(m)));
        fs.rmSync(path.join(dir, 'dock.json'));
        writeDock(dir, {}); fs.writeFileSync(path.join(dir, 'dock.json'), '{not json');
        await new Promise(r => setTimeout(r, 800));
        assert.strictEqual(sd.child.exitCode, null, 'a broken file doesn\'t stop the plugin');
    });

    await t.test('removing a button and odd events don\'t stop it', async () => {
        sd.send({ event: 'willDisappear', action: P + 'gold', context: 'G1', payload: { settings: {} } });
        sd.send({ event: 'touchTap', action: P + 'page', context: 'K1', payload: { controller: 'Knob', tapPos: [10, 10], hold: false } });
        sd.send({ event: 'deviceDidConnect', device: 'DEV' });
        sd.send({ event: 'keyUp', action: P + 'nothing', context: 'X', payload: {} });
        await new Promise(r => setTimeout(r, 500));
        assert.strictEqual(sd.child.exitCode, null);
    });
});

// With DOCK_SAMPLE set to a dock.json the app itself wrote (MilkSuiteLog.exe --docktest <file>),
// the plugin reads it as the app means it.
test('reads the file the app writes', { skip: !process.env.DOCK_SAMPLE }, async (t) => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dock-'));
    fs.copyFileSync(process.env.DOCK_SAMPLE, path.join(dir, 'dock.json'));
    const sd = await start(dir);
    t.after(() => { sd.stop(); fs.rmSync(dir, { recursive: true, force: true }); });
    sd.send(appear('gold', 'G'));
    const g = await sd.image('G');
    assert.match(g, />123g</);
    assert.match(g, /\+3g 45s/);
    sd.send(appear('bags', 'B'));
    assert.match(await sd.image('B'), />24</);
});
