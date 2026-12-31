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

const INFO = ['gold', 'xp', 'xptime', 'bags', 'mail', 'durability', 'net', 'social'];
// Animations: a brief idle motion now and then (staggered per button), and a short one when something happens.
const envMs = (name, dflt) => { const v = Number(process.env[name]); return Number.isFinite(v) && process.env[name] !== '' && process.env[name] !== undefined ? v : dflt; };
const IDLE_MS = envMs('MILKSUITE_DOCK_IDLE_MS', 8000);   // 0: no idle motion
const FRAME_MS = envMs('MILKSUITE_DOCK_FRAME_MS', 125);
const MAIL_AGAIN_MS = 15000;
const KEYS = { hearth: 1, character: 2, interact: 3, map: 4, allbags: 5, screenshot: 6 };
const LABEL = { xptime: 'XP to level', page: 'MilkSuite', gamekey: 'Game key', hearth: 'Hearthstone', character: 'Character', interact: 'Interact', map: 'World map', allbags: 'Bags', screenshot: 'Screenshot', mail: 'Mail' };
const PICTURED = new Set([...Object.keys(KEYS), 'gamekey', 'page']);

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
// The animation frame being drawn, if any: { dx, dy, over (extra SVG on top), big (colour of the big figure) }.
let FX = null;
function svg(w, h, body) {
    const fx = FX || {};
    const moved = fx.dx || fx.dy ? `<g transform="translate(${fx.dx || 0},${fx.dy || 0})">${body}</g>` : body;
    const s = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><rect width="${w}" height="${h}" fill="#14110d"/>${moved}${fx.over || ''}</svg>`;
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
    body += text(cx, h * (lines.length > 1 ? 0.44 : 0.5) + f * 0.35, f, (FX && FX.big) || bigColor, big);
    lines.forEach(([s, c], i) => {
        const y = lines.length > 1 ? h * (0.74 + i * 0.17) : h * 0.88;
        body += text(cx, y, fit(w, h, Math.max(s.length, 9), 0.14), c, s);
    });
    return svg(w, h, body);
}

const duration = s => { s = Math.max(0, Math.round(s)); const hh = Math.floor(s / 3600), mm = Math.floor(s / 60) % 60; return hh > 0 ? hh + 'h ' + mm + 'm' : mm > 0 ? mm + 'm' : '<1m'; };

// The mail button: a drawn envelope, always in colour. open (0..1) lifts the flap and pushes the letter up.
function envelope(w, h, mail, open) {
    const x = w * 0.2, y = h * 0.4, ew = w * 0.6, eh = h * 0.36;
    const flapUp = Math.min(1, open * 2), rise = Math.max(0, Math.min(1, open * 2 - 0.4));
    const tip = y + eh * 0.55 * (1 - 2 * flapUp);
    let body = text(w / 2, h * 0.19, fit(w, h, 8, 0.14), mail ? GOLD : DIM, 'Mail', false);
    body += `<g id="envelope">`;
    body += `<path d="M${x} ${y} L${x + ew / 2} ${tip} L${x + ew} ${y} Z" fill="${mail ? '#e0b860' : '#c9a55a'}" stroke="#8a6a2a" stroke-width="2"/>`;
    if (rise > 0) body += `<rect id="letter" x="${x + ew * 0.12}" y="${y + eh * 0.15 - eh * 0.5 * rise}" width="${ew * 0.76}" height="${eh * 0.8}" fill="#fff8e6" stroke="#b8a888" stroke-width="1.5"/>` +
        `<line x1="${x + ew * 0.22}" y1="${y + eh * 0.32 - eh * 0.5 * rise}" x2="${x + ew * 0.78}" y2="${y + eh * 0.32 - eh * 0.5 * rise}" stroke="#b8a888" stroke-width="2"/>`;
    body += `<rect x="${x}" y="${y}" width="${ew}" height="${eh}" fill="${mail ? '#f0d080' : '#d8b870'}" stroke="#8a6a2a" stroke-width="2"/>`;
    body += `<path d="M${x} ${y + eh} L${x + ew / 2} ${y + eh * 0.45} L${x + ew} ${y + eh}" fill="none" stroke="#8a6a2a" stroke-width="2"/>`;
    if (flapUp === 0) body += `<path d="M${x} ${y} L${x + ew / 2} ${y + eh * 0.55} L${x + ew} ${y}" fill="${mail ? '#e0b860' : '#c9a55a'}" stroke="#8a6a2a" stroke-width="2"/>`;
    if (mail) body += `<circle cx="${x + ew}" cy="${y}" r="${w * 0.07}" fill="${DOWN}"/>`;
    body += `</g>`;
    body += text(w / 2, h * 0.9, fit(w, h, 9, 0.14), mail ? GOLD : DIM, mail ? 'New mail' : 'No mail');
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

// The picture file the app draws for an icon button (frames sit beside it as name~1..name~5 and name~p).
function picName(b) {
    if (b.kind === 'page') return 'g-' + K.hash(pageLine(b));
    if (b.kind === 'gamekey') return 'g-' + K.hash(gameLine(b));
    return ownKey(b).combo ? b.kind + '-own' : b.kind;
}
const SHINE = 5;
// Frames of an icon button's picture, if the app has drawn them all.
function picFrames(b, tags) {
    const name = picName(b), list = tags.map(t => picture(name + '~' + t));
    return list.every(Boolean) ? list : null;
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
        case 'xptime': {
            if (!data.xpMax) return card(w, h, 'Level ' + data.level, 'Max level', GOLD, []);
            const ph = perHour(data.sessionXp);
            const when = ph && ph > 0 ? '\u2248 ' + duration(data.xpLeft / ph * 3600) : 'earning...';
            return card(w, h, 'Level ' + data.level, short(data.xpLeft) + ' XP', GOLD, [[when, ph && ph > 0 ? UP : DIM]]);
        }
        case 'mail': return envelope(w, h, !!data.mail, FX && FX.open || 0);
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
    if (!b || b.anim) return;
    let img;
    try { img = draw(b); } catch { return; }   // odd figures in the file: keep the last picture
    if (!force && img === b.last) return;
    b.last = img;
    sd.setImage(context, img);
}
const renderAll = () => { for (const c of buttons.keys()) render(c); };

// ---- Animations ----
const CARDS = new Set(['gold', 'xp', 'xptime', 'bags', 'durability', 'net', 'social']);
const ease = t => 0.5 - Math.cos(Math.PI * t) / 2;
// A shine sweeping across a card.
function shine(w, h, t) {
    const x = -w * 0.5 + t * w * 1.8;
    return `<rect x="${x}" y="${-h * 0.2}" width="${w * 0.22}" height="${h * 1.4}" fill="#ffffff" opacity="0.13" transform="skewX(-18)"/>`;
}
// The animation a button plays: { n frames, fx(step) -> FX for that frame }. null: none.
function idleOf(b) {
    const { w, h, kind } = b;
    if (kind === 'mail') return { n: 6, fx: i => ({ dy: Math.round(Math.sin(i / 5 * Math.PI) * -4) }) };
    if (kind === 'bags' && data.free <= 5) return shake();
    if (kind === 'durability' && data.durability !== null && data.durability !== undefined && data.durability < 25) return pulse();
    if (CARDS.has(kind)) return { n: 8, fx: i => ({ over: shine(w, h, i / 7) }) };
    if (PICTURED.has(kind) && !ownKey(b).why) {
        const list = picFrames(b, Array.from({ length: SHINE }, (_, i) => String(i + 1)));
        return list ? { n: list.length, img: i => list[i] } : null;
    }
    return null;
}
const shake = () => { const X = [5, -5, 4, -4, 3, -3, 1, 0]; return { n: X.length, fx: i => ({ dx: X[i] }) }; };
const pulse = () => ({ n: 8, fx: i => ({ big: i % 2 ? '#ffd0c8' : DOWN }) });
function floatUp(b, label, color) {
    const { w, h } = b;
    return { n: 9, fx: i => {
        const t = i / 8, y = h * (0.4 - 0.22 * t);
        return { over: `<rect x="0" y="0" width="${w}" height="${h * 0.3}" fill="#14110d"/><text x="${w / 2}" y="${y}" font-family="Arial" font-size="${fit(w, h, label.length, 0.16)}" font-weight="bold" fill="${color}" opacity="${(1 - t * 0.7).toFixed(2)}" text-anchor="middle" stroke="#14110d" stroke-width="3" paint-order="stroke">${esc(label)}</text>` };
    } };
}
function ding(b) {
    const { w, h } = b;
    return { n: 10, fx: i => ({ over: `<rect x="0" y="${h * 0.36}" width="${w * Math.min(1, (i + 1) / 5)}" height="${h * 0.28}" fill="#2a2010" opacity="0.9"/>` +
        (i >= 3 && i % 2 === 1 ? '' : text(w / 2, h * 0.56, fit(w, h, 9, 0.17), GOLD, 'Level up!')) }) };
}
const mailOpen = () => ({ n: 12, fx: i => ({ open: ease(i < 6 ? i / 5 : (11 - i) / 5) }) });
// Something that happened since the last look: the animation for it, or null.
function eventOf(b, now) {
    const was = b.seen, kind = b.kind;
    b.seen = { copper: data.copper, level: data.level, mail: !!data.mail };
    if (!was) { if (kind === 'mail' && data.mail) { b.mailAt = now; return mailOpen(); } return null; }
    if (kind === 'gold' && data.copper > was.copper && was.copper >= 0) return floatUp(b, money(data.copper - was.copper, true).replace(/ 0[sc]$/, ''), UP);
    if ((kind === 'xp' || kind === 'xptime') && data.level > was.level) return ding(b);
    if (kind === 'mail' && data.mail && (!was.mail || now - (b.mailAt || 0) >= MAIL_AGAIN_MS)) { b.mailAt = now; return mailOpen(); }
    return null;
}
function stagger(ctx) { let x = 0; for (const c of String(ctx)) x = (x * 31 + c.charCodeAt(0)) >>> 0; return x % Math.max(1, IDLE_MS); }
function animTick() {
    const now = Date.now();
    if (status() !== 'ok') { for (const [c, b] of buttons) if (b.anim) { b.anim = null; render(c, true); } return; }
    for (const [ctx, b] of buttons) {
        if (!b.anim) {
            const ev = INFO.includes(b.kind) ? eventOf(b, now) : null;
            if (b.idleAt === undefined) b.idleAt = now + stagger(ctx);
            const bagsDue = b.kind === 'bags' && data.free <= 5 ? Math.min(IDLE_MS || 3000, 3000) : IDLE_MS;
            if (ev) b.anim = { ...ev, i: 0 };
            else if (bagsDue > 0 && now >= b.idleAt) { const a = idleOf(b); if (a) b.anim = { ...a, i: 0 }; b.idleAt = now + bagsDue; }
            if (!b.anim) continue;
        }
        const a = b.anim;
        if (a.i >= a.n) { b.anim = null; render(ctx, true); continue; }
        let img;
        try { if (a.img) img = a.img(a.i); else { FX = a.fx(a.i); img = draw(b); } } catch { img = null; } finally { FX = null; }
        a.i++;
        if (img) { b.last = img; sd.setImage(ctx, img); }
    }
}

function request(what) {
    try {
        fs.mkdirSync(DIR, { recursive: true });
        const tmp = REQUEST + '.tmp';
        fs.writeFileSync(tmp, what + ' ' + Date.now().toString(36) + '-' + (++requests));
        fs.renameSync(tmp, REQUEST);
    } catch { /* the app's folder isn't there: nothing to tell */ }
}
// A quick flash on an icon button, so you know the press went through.
function flash(context) {
    const b = buttons.get(context);
    if (!b || !PICTURED.has(b.kind)) return;
    const list = picFrames(b, ['p']);
    if (list) b.anim = { n: 2, img: () => list[0], i: 0 };
}
function press(context) {
    flash(context);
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
            const nb = buttons.get(ctx);
            if (data && status() === 'ok') nb.seen = { copper: data.copper, level: data.level, mail: false };   // what it showed first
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
setInterval(() => { readData(); animTick(); }, FRAME_MS);
