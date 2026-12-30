// MilkSuite for the Stream Dock (VSDinside / MiraBox N4).
// Shows gold, free bag slots and the mini screen's page, read from the MilkSuite Log app's
// dock.json; a press or a turn asks the app for a mini screen page through dock-request.txt.
// It only reads what the app shares and never touches the game.
const fs = require('node:fs');
const path = require('node:path');
const { connect } = require('./sd');

const DIR = process.env.MILKSUITE_DOCK_DIR || path.join(process.env.LOCALAPPDATA || '', 'MilkSuite Log');
const DATA = path.join(DIR, 'dock.json');
const REQUEST = path.join(DIR, 'dock-request.txt');
const STALE_MS = 10000;
const PAGES = { 1: 'Bags', 2: 'Gold', 3: 'Minimap' };

const buttons = new Map();   // context -> { kind, controller, w, h, last }
let data = null, raw = null, filePage = 0, page = 1, requests = 0;

function readData() {
    let text;
    try { text = fs.readFileSync(DATA, 'utf8'); } catch { text = null; }
    if (text === raw) return;
    raw = text;
    if (text === null) { data = null; return; }
    try {
        const d = JSON.parse(text);
        data = d;
        if (d.page !== filePage) { filePage = d.page; if (PAGES[d.page]) page = d.page; }
    } catch { /* half a file or junk: keep what we had */ }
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

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
function text(x, y, size, color, s, bold = true) {
    return `<text x="${x}" y="${y}" font-family="Arial" font-size="${size}"${bold ? ' font-weight="bold"' : ''} fill="${color}" text-anchor="middle">${esc(s)}</text>`;
}
function picture(w, h, body) {
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><rect width="${w}" height="${h}" fill="#14110d"/>${body}</svg>`;
    return 'data:image/svg+xml;charset=utf8,' + encodeURIComponent(svg);
}
// Fits text of n characters across the width.
const fit = (w, h, n, most) => Math.max(8, Math.min(most * h, (w * 0.92) / (Math.max(n, 1) * 0.58)));

const GOLD = '#ffd100', DIM = '#b8a888', UP = '#5ad35a', DOWN = '#ff5a4a';

function draw(b) {
    const { w, h } = b, cx = w / 2, st = status();
    const wide = w > h * 1.3;  // the strip above a knob
    if (st !== 'ok' && b.kind !== 'page') {
        const lines = st === 'app' ? ['Open MilkSuite', 'Log'] : st === 'dots' ? ['No dots seen', '/milk screen'] : ['WoW not seen', ''];
        const f = fit(w, h, 14, 0.16);
        return picture(w, h, text(cx, h * 0.46, f, DIM, lines[0]) + text(cx, h * 0.46 + f * 1.2, f, DIM, lines[1]));
    }
    if (b.kind === 'gold') {
        const now = data.copper >= 0 ? money(data.copper) : '?';
        let body = text(cx, h * 0.24, fit(w, h, 6, 0.14), DIM, 'Gold', false);
        const f = fit(w, h, now.length, 0.3);
        body += text(cx, h * 0.52 + f * 0.35, f, GOLD, now);
        if (data.today !== null && data.today !== undefined) {
            const t = money(data.today, true) + (wide ? ' today' : '');
            body += text(cx, h * 0.88, fit(w, h, t.length, 0.15), data.today < 0 ? DOWN : UP, t);
        }
        return picture(w, h, body);
    }
    if (b.kind === 'bags') {
        const low = data.free <= 5;
        const f = Math.min(0.42 * h, w * 0.5);
        let body = text(cx, h * 0.24, fit(w, h, 10, 0.14), DIM, 'Bags free', false);
        body += text(cx, h * 0.55 + f * 0.35, f, low ? DOWN : GOLD, data.free);
        body += text(cx, h * 0.9, fit(w, h, 8, 0.13), DIM, 'of ' + data.total, false);
        return picture(w, h, body);
    }
    // page
    const name = PAGES[page];
    const f = fit(w, h, name.length, 0.26);
    let body = text(cx, h * 0.24, fit(w, h, 11, 0.13), DIM, 'Mini screen', false);
    body += text(cx, h * 0.55 + f * 0.35, f, GOLD, name);
    if (b.controller === 'Knob') body += text(w * 0.08, h * 0.62, h * 0.3, DIM, '\u2039') + text(w * 0.92, h * 0.62, h * 0.3, DIM, '\u203a');
    if (st !== 'ok') body += text(cx, h * 0.9, fit(w, h, 14, 0.12), DIM, st === 'app' ? 'Open MilkSuite Log' : st === 'dots' ? 'No dots seen' : 'WoW not seen', false);
    else body += text(cx, h * 0.9, fit(w, h, 8, 0.12), DIM, [1, 2, 3].map(p => p === page ? '\u25cf' : '\u25cb').join(' '), false);
    return picture(w, h, body);
}

let sd;
function render(context, force) {
    const b = buttons.get(context);
    if (!b) return;
    const img = draw(b);
    if (!force && img === b.last) return;
    b.last = img;
    sd.setImage(context, img);
}
const renderAll = () => { for (const c of buttons.keys()) render(c); };

function ask(p) {
    page = p;
    try {
        fs.mkdirSync(DIR, { recursive: true });
        const tmp = REQUEST + '.tmp';
        fs.writeFileSync(tmp, p + ' ' + Date.now().toString(36) + '-' + (++requests));
        fs.renameSync(tmp, REQUEST);
    } catch { /* the app's folder isn't there: nothing to tell */ }
    renderAll();
}
const step = n => ((page - 1 + n) % 3 + 3) % 3 + 1;
function press(context) {
    const b = buttons.get(context);
    if (!b) return;
    if (b.kind === 'gold') ask(2);
    else if (b.kind === 'bags') ask(1);
    else ask(step(1));
}

sd = connect(m => {
    const kind = (m.action || '').split('.').pop();
    const ctx = m.context, p = m.payload || {};
    switch (m.event) {
        case 'willAppear': {
            if (!['gold', 'bags', 'page'].includes(kind)) return;
            const w = p.width > 0 ? p.width : 144, h = p.height > 0 ? p.height : 144;
            buttons.set(ctx, { kind, controller: p.controller || 'Keypad', w, h, last: null });
            readData();
            render(ctx, true);
            break;
        }
        case 'willDisappear': buttons.delete(ctx); break;
        case 'keyUp': case 'dialUp': press(ctx); break;
        case 'touchTap': if (buttons.has(ctx)) press(ctx); break;
        case 'dialRotate': {
            const b = buttons.get(ctx);
            if (!b || !p.ticks) return;
            if (b.kind === 'page') ask(step(p.ticks));
            break;
        }
    }
});

setInterval(() => { readData(); renderAll(); }, 400);
