// MilkSuite for the Stream Dock (VSDinside / MiraBox N4).
// Info buttons (gold, XP, bags, mail, durability, latency, online) are drawn from the
// MilkSuite Log app's dock.json. Icon buttons (Hearthstone and the game keys) show the
// pictures the app draws with the real game icons, and a press asks the app, through
// dock-request.txt, to press that button's game key. The app presses it only while WoW is in front.
const fs = require('node:fs');
const path = require('node:path');
const { connect } = require('./sd');
const K = require('../propertyInspector/keys.js');

const DIR = process.env.MILKSUITE_DOCK_DIR || path.join(process.env.LOCALAPPDATA || '', 'MilkSuite Log');
const DATA = path.join(DIR, 'dock.json');
const REQUEST = path.join(DIR, 'dock-request.txt');
const IMG = path.join(DIR, 'dock-img');
// The MilkSuite parts plugin runs this same program in its "parts" role, with its picture list in a file of its own.
const PARTS_ROLE = process.env.MILKSUITE_DOCK_ROLE === 'parts';
const PART_ACTION = 'com.milksuite.streamdock.parts.';
const WANT = path.join(DIR, PARTS_ROLE ? 'dock-want-parts.txt' : 'dock-want.txt');
const BINDS = path.join(DIR, 'dock-binds.json');   // your WoW key bindings, kept by the game at logout or /reload
const STALE_MS = 10000;
const PER_HOUR_AFTER = 120;   // seconds of play before per-hour figures mean much

const INFO = ['gold', 'xp', 'bags', 'mail', 'durability', 'net', 'social'];
const KEYS = { hearth: 1, character: 2, interact: 3, map: 4, allbags: 5, screenshot: 6 };
const LABEL = { page: 'MilkSuite', gamekey: 'Game key', hearth: 'Hearthstone', character: 'Character', interact: 'Interact', map: 'World map', allbags: 'Bags', screenshot: 'Screenshot', mail: 'Mail' };
const PICTURED = new Set([...Object.keys(KEYS), 'mail', 'gamekey', 'page']);

const buttons = new Map();   // context -> { kind, controller, w, h, last, settings }

// A button's own key from its settings: { combo } if set and fine, { why } if refused, {} if not set.
function ownKey(b) {
    const raw = b.settings && b.settings.key;
    if (!raw || !String(raw).trim()) return {};
    const r = K.parse(raw);
    return r.ok ? { combo: r.combo } : { why: r.why };
}
// What a Game key button shows: its icon, name and key, as the line the app draws it from.
function gameLine(b) {
    const s = b.settings || {};
    const icon = K.iconOk(s.icon) ? s.icon : 'inv_misc_questionmark';
    return icon + '|' + K.cleanLabel(s.label) + '|' + (ownKey(b).combo || '');
}
// A MilkSuite page button (one per part, in the MilkSuite parts plugin): that part's key and tab icon.
function pageLine(b) {
    const p = K.part(b.settings && b.settings.part);
    return p.icon + '|' + p.title + '|' + p.combo;
}
const lineOf = b => b.kind === 'page' ? pageLine(b) : gameLine(b);
let wantWritten = null;
function writeWants() {
    const lines = [...new Set([...buttons.values()].filter(b => b.kind === 'gamekey' || b.kind === 'page').map(lineOf))].join('\n');
    if (lines === wantWritten) return;
    try {
        fs.mkdirSync(DIR, { recursive: true });
        fs.writeFileSync(WANT + '.tmp', lines);
        fs.renameSync(WANT + '.tmp', WANT);
        wantWritten = lines;
    } catch { /* the app's folder isn't there */ }
}
let data = null, raw = null, requests = 0;

function readData() {
    let t;
    try { t = fs.readFileSync(DATA, 'utf8'); } catch { t = null; }
    if (t === raw) return;
    raw = t;
    if (t === null) { data = null; return; }
    try { data = JSON.parse(t); } catch { /* half a file or junk: keep what we had */ }
}

function status() {
    if (!data || !(Date.now() - Date.parse(data.updated) < STALE_MS)) return 'app';
    if (!data.live) return data.wow ? 'dots' : 'wow';
    return 'ok';
}

function money(c, sign) {
    const neg = c < 0; c = Math.abs(Math.round(c));
    const g = Math.floor(c / 10000), s = Math.floor(c / 100) % 100, cc = c % 100;
    let t;
    if (g >= 100) t = g.toLocaleString('en-US') + 'g';
    else if (g >= 1) t = g + 'g ' + s + 's';
    else t = s + 's ' + cc + 'c';
    return (neg ? '-' : sign ? '+' : '') + t;
}
const short = n => n >= 1e6 ? (n / 1e6).toFixed(1) + 'm' : n >= 1000 ? (n / 1000).toFixed(1) + 'k' : String(Math.round(n));
const perHour = v => data.sessionSecs >= PER_HOUR_AFTER ? v * 3600 / data.sessionSecs : null;

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
function text(x, y, size, color, s, bold = true) {
    return `<text x="${x}" y="${y}" font-family="Arial" font-size="${size}"${bold ? ' font-weight="bold"' : ''} fill="${color}" text-anchor="middle">${esc(s)}</text>`;
}
function svg(w, h, body) {
    const s = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><rect width="${w}" height="${h}" fill="#14110d"/>${body}</svg>`;
    return 'data:image/svg+xml;charset=utf8,' + encodeURIComponent(s);
}
// Fits text of n characters across the width.
const fit = (w, h, n, most) => Math.max(8, Math.min(most * h, (w * 0.92) / (Math.max(n, 1) * 0.58)));

const GOLD = '#ffd100', DIM = '#b8a888', UP = '#5ad35a', DOWN = '#ff5a4a', WARN = '#ffa040';

// Label on top, a big figure, then up to two small lines.
function card(w, h, label, big, bigColor, lines) {
    const cx = w / 2;
    let body = text(cx, h * 0.19, fit(w, h, Math.max(label.length, 8), 0.14), DIM, label, false);
    const f = fit(w, h, String(big).length, lines.length > 1 ? 0.27 : 0.32);
    body += text(cx, h * (lines.length > 1 ? 0.44 : 0.5) + f * 0.35, f, bigColor, big);
    lines.forEach(([s, c], i) => {
        const y = lines.length > 1 ? h * (0.74 + i * 0.17) : h * 0.88;
        body += text(cx, y, fit(w, h, Math.max(s.length, 9), 0.14), c, s);
    });
    return svg(w, h, body);
}

let pictures = new Map();   // kind -> { mtime, url }
function picture(kind) {
    const file = path.join(IMG, kind + '.png');
    let st;
    try { st = fs.statSync(file); } catch { pictures.delete(kind); return null; }
    const had = pictures.get(kind);
    if (had && had.mtime === st.mtimeMs) return had.url;
    try {
        const url = 'data:image/png;base64,' + fs.readFileSync(file).toString('base64');
        pictures.set(kind, { mtime: st.mtimeMs, url });
        return url;
    } catch { return had ? had.url : null; }
}

function draw(b) {
    const { w, h, kind } = b, st = status();
    if (st === 'app' || (st !== 'ok' && !PICTURED.has(kind))) {
        const lines = st === 'app' ? ['Open MilkSuite', 'Log'] : st === 'dots' ? ['No dots seen', '/milk dock'] : ['WoW not seen', ''];
        const top = LABEL[kind] || '';
        const f = fit(w, h, 14, 0.15);
        return svg(w, h, (top ? text(w / 2, h * 0.22, fit(w, h, 12, 0.13), DIM, top, false) : '') +
            text(w / 2, h * 0.5, f, DIM, lines[0]) + text(w / 2, h * 0.5 + f * 1.25, f, DIM, lines[1]));
    }
    if (PICTURED.has(kind)) {
        const own = ownKey(b);
        if (own.why) return card(w, h, LABEL[kind], 'Key refused', DOWN, [['set another', DIM]]);
        if (kind === 'page') {
            const line = pageLine(b), p = picture('g-' + K.hash(line));
            if (p) return p;
            return card(w, h, 'MilkSuite', line.split('|')[1], GOLD, []);
        }
        if (kind === 'gamekey') {
            const line = gameLine(b), label = line.split('|')[1] || 'Game key';
            const p = picture('g-' + K.hash(line));
            if (p) return p;
            return card(w, h, label, own.combo || 'Set a key', own.combo ? GOLD : DIM, []);
        }
        const p = picture(own.combo ? kind + '-own' : kind) || picture(kind);
        if (p) return p;
        // Before the app has drawn it: a plain button.
        if (kind === 'mail') return card(w, h, 'Mail', data.mail ? 'New mail' : 'No mail', data.mail ? GOLD : DIM, []);
        return card(w, h, '', LABEL[kind], st === 'ok' ? GOLD : DIM, []);
    }
    switch (kind) {
        case 'gold': {
            const lines = [];
            if (data.today !== null && data.today !== undefined) lines.push([money(data.today, true) + ' today', data.today < 0 ? DOWN : UP]);
            const ph = perHour(data.sessionGold);
            if (ph !== null) lines.push([money(ph, true).replace(/ \d+[sc]$/, '') + '/hr', ph < 0 ? DOWN : UP]);
            return card(w, h, 'Gold', data.copper >= 0 ? money(data.copper) : '?', GOLD, lines);
        }
        case 'xp': {
            if (!data.xpMax) return card(w, h, 'Level ' + data.level, 'Max level', GOLD, []);
            const lines = [];
            const ph = perHour(data.sessionXp);
            if (ph !== null) lines.push(['+' + short(ph) + '/hr', UP]);
            lines.push(data.rested > 0 ? ['Rested ' + short(data.rested), '#6aa8ff'] : ['to level', DIM]);
            return card(w, h, 'Level ' + data.level, data.xpLeft.toLocaleString('en-US'), GOLD, lines);
        }
        case 'bags':
            return card(w, h, 'Bags free', data.free, data.free <= 5 ? DOWN : GOLD, [['of ' + data.total, DIM]]);
        case 'durability':
            if (data.durability === null || data.durability === undefined) return card(w, h, 'Durability', 'No wear', DIM, []);
            return card(w, h, 'Durability', data.durability + '%', data.durability < 25 ? DOWN : data.durability < 50 ? WARN : GOLD, [['lowest item', DIM]]);
        case 'net':
            return card(w, h, 'Latency', data.ms + ' ms', data.ms > 300 ? DOWN : data.ms > 150 ? WARN : GOLD, [[data.fps + ' fps', DIM]]);
        case 'social':
            return card(w, h, 'Online', data.friends + data.guild, GOLD, [['Friends ' + data.friends, DIM], ['Guild ' + data.guild, DIM]]);
    }
    return svg(w, h, '');
}

let sd;
function render(context, force) {
    const b = buttons.get(context);
    if (!b) return;
    let img;
    try { img = draw(b); } catch { return; }   // odd figures in the file: keep the last picture
    if (!force && img === b.last) return;
    b.last = img;
    sd.setImage(context, img);
}
const renderAll = () => { for (const c of buttons.keys()) render(c); };

function request(what) {
    try {
        fs.mkdirSync(DIR, { recursive: true });
        const tmp = REQUEST + '.tmp';
        fs.writeFileSync(tmp, what + ' ' + Date.now().toString(36) + '-' + (++requests));
        fs.renameSync(tmp, REQUEST);
    } catch { /* the app's folder isn't there: nothing to tell */ }
}
function press(context) {
    const b = buttons.get(context);
    if (b && b.kind === 'page') { request('press ' + K.part(b.settings && b.settings.part).combo); return; }
    if (!b || !(KEYS[b.kind] || b.kind === 'gamekey')) return;
    const own = ownKey(b);
    if (own.why) return;                                   // refused: press nothing
    if (own.combo) request('press ' + own.combo);
    else if (KEYS[b.kind]) request('key ' + KEYS[b.kind]);  // MilkSuite's own key
}

sd = connect(m => {
    const ctx = m.context, p = m.payload || {};
    // A part's own button (MilkSuite parts): a page button for that part, with nothing to set.
    const partButton = (m.action || '').startsWith(PART_ACTION);
    const kind = partButton ? 'page' : (m.action || '').split('.').pop();
    if (partButton) p.settings = { part: m.action.slice(PART_ACTION.length) };
    switch (m.event) {
        case 'willAppear': {
            if (!INFO.includes(kind) && !KEYS[kind] && kind !== 'gamekey' && kind !== 'page') return;
            const w = p.width > 0 ? p.width : 144, h = p.height > 0 ? p.height : 144;
            buttons.set(ctx, { kind, controller: p.controller || 'Keypad', w, h, last: null, settings: p.settings || {} });
            readData();
            writeWants();
            render(ctx, true);
            break;
        }
        case 'didReceiveSettings': {
            const b = buttons.get(ctx);
            if (!b) return;
            b.settings = p.settings || {};
            writeWants();
            render(ctx, true);
            break;
        }
        case 'willDisappear': buttons.delete(ctx); writeWants(); break;
        case 'propertyInspectorDidAppear': case 'sendToPlugin': {
            if (kind !== 'gamekey') return;
            let b = null;
            try { const d = JSON.parse(fs.readFileSync(BINDS, 'utf8')); b = d && d.keys ? { binds: d.keys, at: d.at || 0 } : null; } catch { b = null; }
            sd.toPanel(m.action, ctx, b || { binds: null });
            break;
        }
        case 'keyUp': case 'dialUp': case 'touchTap': press(ctx); break;
    }
});

setInterval(() => { readData(); renderAll(); }, 400);
