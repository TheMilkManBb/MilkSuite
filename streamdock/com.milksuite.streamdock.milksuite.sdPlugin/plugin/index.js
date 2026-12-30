// MilkSuite for the Stream Dock (VSDinside / MiraBox N4).
// Info buttons (gold, XP, bags, mail, durability, latency, online) are drawn from the
// MilkSuite Log app's dock.json. Icon buttons (Hearthstone and the game keys) show the
// pictures the app draws with the real game icons, and a press asks the app, through
// dock-request.txt, to press that button's game key. The app presses it only while WoW is in front.
const fs = require('node:fs');
const path = require('node:path');
const { connect } = require('./sd');

const DIR = process.env.MILKSUITE_DOCK_DIR || path.join(process.env.LOCALAPPDATA || '', 'MilkSuite Log');
const DATA = path.join(DIR, 'dock.json');
const REQUEST = path.join(DIR, 'dock-request.txt');
const IMG = path.join(DIR, 'dock-img');
const STALE_MS = 10000;
const PER_HOUR_AFTER = 120;   // seconds of play before per-hour figures mean much

const INFO = ['gold', 'xp', 'bags', 'mail', 'durability', 'net', 'social'];
const KEYS = { hearth: 1, character: 2, interact: 3, map: 4, allbags: 5, screenshot: 6 };
const LABEL = { hearth: 'Hearthstone', character: 'Character', interact: 'Interact', map: 'World map', allbags: 'Bags', screenshot: 'Screenshot', mail: 'Mail' };
const PICTURED = new Set([...Object.keys(KEYS), 'mail']);

const buttons = new Map();   // context -> { kind, controller, w, h, last }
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
        const p = picture(kind);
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

function pressKey(n) {
    try {
        fs.mkdirSync(DIR, { recursive: true });
        const tmp = REQUEST + '.tmp';
        fs.writeFileSync(tmp, 'key ' + n + ' ' + Date.now().toString(36) + '-' + (++requests));
        fs.renameSync(tmp, REQUEST);
    } catch { /* the app's folder isn't there: nothing to tell */ }
}
function press(context) {
    const b = buttons.get(context);
    if (b && KEYS[b.kind]) pressKey(KEYS[b.kind]);
}

sd = connect(m => {
    const kind = (m.action || '').split('.').pop();
    const ctx = m.context, p = m.payload || {};
    switch (m.event) {
        case 'willAppear': {
            if (!INFO.includes(kind) && !KEYS[kind]) return;
            const w = p.width > 0 ? p.width : 144, h = p.height > 0 ? p.height : 144;
            buttons.set(ctx, { kind, controller: p.controller || 'Keypad', w, h, last: null });
            readData();
            render(ctx, true);
            break;
        }
        case 'willDisappear': buttons.delete(ctx); break;
        case 'keyUp': case 'dialUp': case 'touchTap': press(ctx); break;
    }
});

setInterval(() => { readData(); renderAll(); }, 400);
