// The mini screen: what the MilkSuite Log app shows on the small second monitor.
// The app sends {type:'state'|'icon'|'map'|'gold', ...}; nothing here talks to the game.
(function () {
  'use strict';
  const ICONS = 'https://wow.zamimg.com/images/wow/icons/large/';
  const PAGES = ['bags', 'gold', 'map'];
  const TITLES = { bags: 'Bags', gold: 'Gold', map: 'Minimap' };
  let state = null;
  const icons = {};           // item id -> [icon name, item name]
  let layoutSig = '';
  // How the bags show: all together, or one at a time (a click shows the next; it can also change by itself).
  const view = { bags: 'all', every: 0, at: 0 };
  let viewTimer = null;
  const $ = id => document.getElementById(id);

  function money(c) {
    if (c == null || c < 0) return '';
    const g = Math.floor(c / 10000), s = Math.floor(c / 100) % 100, k = c % 100;
    return (g ? `${g.toLocaleString()}<i class="coin g"></i>` : '') + (g || s ? `${s}<i class="coin s"></i>` : '') + `${k}<i class="coin c"></i>`;
  }
  function moneyText(c) {
    const g = Math.floor(c / 10000), s = Math.floor(c / 100) % 100, k = c % 100;
    return `${g}g ${s}s ${k}c`;
  }
  function timeOf(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    return isNaN(d) ? '' : d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  }

  // ---- Bags, laid out the way the game lays out its open bags (Shift+B) ----
  // 4 slots a row; a bag whose size isn't a multiple of 4 has its short row on
  // top, pushed to the right; slots count left to right, top to bottom. The
  // backpack sits bottom right, the other bags stack upward above it and start
  // a new column to the left when there's no more room.
  function bagList() {
    return (state.bags || []).filter(b => b.slots > 0).sort((a, b) => a.bag - b.bag);
  }
  function panelSize(slots, S) {
    const g = S * 0.08, p = S * 0.16, head = S * 0.74, rows = Math.ceil(slots / 4);
    return { w: 4 * S + 3 * g + 2 * p + 4, h: head + rows * S + (rows - 1) * g + 2 * p + 4, g, p, head, rows };
  }
  function pack(bags, S, W, H) {
    const G = S * 0.25, edge = S * 0.2;
    let col = 0, used = 0, out = [];
    for (const b of bags) {
      const z = panelSize(b.slots, S);
      if (z.h > H - 2 * edge) return null;
      if (used > 0 && used + G + z.h > H - 2 * edge) { col++; used = 0; }
      used += (used > 0 ? G : 0) + z.h;
      out.push({ b, z, col, bottom: used });
    }
    const pw = panelSize(4, S).w;
    const width = (col + 1) * pw + col * G + 2 * edge;
    if (width > W) return null;
    return out.map(o => ({ b: o.b, z: o.z, x: W - edge - (o.col + 1) * pw - o.col * G, y: H - edge - o.bottom }));
  }
  function shownBags() {
    const all = bagList();
    if (view.bags !== 'one' || !all.length) return all;
    view.at = ((view.at % all.length) + all.length) % all.length;
    return [all[view.at]];
  }
  function nextBag() {
    if (view.bags !== 'one') return;
    view.at++;
    draw();
  }
  function setView(m) {
    view.bags = m.bags === 'one' ? 'one' : 'all';
    view.every = Math.max(0, Math.min(3600, +m.every || 0));
    if (viewTimer) clearInterval(viewTimer);
    viewTimer = view.bags === 'one' && view.every ? setInterval(nextBag, view.every * 1000) : null;
    draw();
  }
  function layout() {
    const box = $('bags').getBoundingClientRect();
    const bags = shownBags();
    const room = view.bags === 'one' ? Math.min(40, box.height * 0.08) : 0;
    for (let S = 140; S >= 12; S--) {
      const placed = pack(bags, S, box.width, box.height - room);
      if (placed) return { S, placed };
    }
    return { S: 12, placed: pack(bags, 12, 1e6, 1e6) || [] };
  }
  function bagName(b) {
    if (b.bag === 0) return 'Backpack';
    const i = icons[b.id];
    return i && i[1] ? i[1] : b.bag >= 5 ? 'Reagent bag' : 'Bag ' + b.bag;
  }
  function bagIcon(b) {
    if (b.bag === 0) return 'inv_misc_bag_08';
    const i = icons[b.id];
    return i && i[0] ? i[0] : '';
  }
  function img(name) {
    if (!name) { const d = document.createElement('div'); d.className = 'ph'; return d; }
    const im = new Image();
    im.src = ICONS + name + '.jpg';
    im.alt = '';
    im.onerror = () => { const d = document.createElement('div'); d.className = 'ph'; im.replaceWith(d); };
    return im;
  }
  function fillSlot(el, item) {
    const ic = item ? (icons[item[0]] || null) : null;
    const sig = item ? item.join(',') + '|' + (ic ? ic[0] : '') : '';
    if (el.dataset.sig === sig) return;
    el.dataset.sig = sig;
    el.textContent = '';
    el.className = 'slot' + (item ? ' q' + item[2] : ' empty');
    if (!item) return;
    el.appendChild(img(ic ? ic[0] : ''));
    if (item[1] > 1) { const c = document.createElement('span'); c.className = 'count'; c.textContent = item[1]; el.appendChild(c); }
    if (ic && ic[1]) el.title = ic[1];
  }
  function drawBags() {
    const root = $('bags');
    const bags = shownBags();
    const box = root.getBoundingClientRect();
    const one = view.bags === 'one';
    const sig = bags.map(b => b.bag + ':' + b.slots + ':' + bagName(b) + ':' + bagIcon(b)).join(',') + '@' + box.width + 'x' + box.height
      + (one ? '|one' + view.at + '/' + bagList().length : '');
    if (sig !== layoutSig) {
      layoutSig = sig;
      root.textContent = '';
      const { S, placed } = layout();
      root.style.setProperty('--s', S + 'px');
      root.classList.toggle('one', one);
      if (one && placed.length) {   // one bag: in the middle, with dots saying which of how many
        const p = placed[0];
        p.x = (box.width - p.z.w) / 2; p.y = (box.height - p.z.h) / 2 - S * 0.2;
        const dots = document.createElement('div');
        dots.id = 'bagdots';
        bagList().forEach((b, i) => { const d = document.createElement('i'); if (i === view.at) d.className = 'on'; dots.appendChild(d); });
        root.appendChild(dots);
      }
      for (const p of placed) {
        const panel = document.createElement('div');
        panel.className = 'panel';
        panel.dataset.bag = p.b.bag;
        Object.assign(panel.style, { left: p.x + 'px', top: p.y + 'px', width: p.z.w + 'px', height: p.z.h + 'px' });
        const head = document.createElement('div');
        head.className = 'head';
        head.appendChild(img(bagIcon(p.b)));
        const name = document.createElement('span');
        name.className = 'name';
        name.textContent = bagName(p.b);
        head.appendChild(name);
        panel.appendChild(head);
        const n = p.b.slots, short = n % 4;
        for (let s = 1; s <= n; s++) {
          // position in a grid of 4, with the short row first and pushed right
          const k = short ? s - 1 + (4 - short) : s - 1;
          const row = Math.floor(k / 4), col = k % 4;
          const el = document.createElement('div');
          el.className = 'slot';
          el.dataset.bag = p.b.bag; el.dataset.slot = s;
          el.style.left = (p.z.p + col * (S + p.z.g)) + 'px';
          el.style.top = (p.z.p + p.z.head + row * (S + p.z.g)) + 'px';
          panel.appendChild(el);
        }
        root.appendChild(panel);
      }
    }
    for (const el of root.querySelectorAll('.slot')) fillSlot(el, state.slots[el.dataset.bag + ':' + el.dataset.slot]);
  }
  function counts() {
    let total = 0, used = 0;
    for (const b of bagList()) {
      total += b.slots;
      for (let s = 1; s <= b.slots; s++) if (state.slots[b.bag + ':' + s]) used++;
    }
    return { total, used };
  }

  // ---- Gold: now (live), today's change, and the GoldTrail graph from saved history ----
  let gold = null;            // { name, points: [[unix time, copper]], dayStart, now }
  function signed(c) {
    const a = Math.abs(c);
    return (c < 0 ? '-' : '+') + moneyText(a);
  }
  const RANGES = [[1, '24 hours'], [3, '3 days'], [7, '7 days']];
  let goldDays = 7;
  try { goldDays = +localStorage.getItem('goldDays') || 7; } catch (e) { }
  function goldLabel(v, step) {
    const g = v / 10000, d = step >= 10000 ? 0 : step >= 1000 ? 1 : 2;
    return (d ? g.toFixed(d) : Math.round(g).toLocaleString()) + 'g';
  }
  function niceStep(span, n) {
    const raw = Math.max(1, span / n), p = Math.pow(10, Math.floor(Math.log10(raw)));
    for (const m of [1, 2, 2.5, 5, 10]) if (m * p >= raw) return m * p;
    return 10 * p;
  }
  function midnight(t) { const d = new Date(t * 1000); d.setHours(0, 0, 0, 0); return d.getTime() / 1000; }
  function svgEl(name, attrs, text) {
    const e = document.createElementNS('http://www.w3.org/2000/svg', name);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    if (text != null) e.textContent = text;
    return e;
  }
  function drawGold() {
    const root = $('gold');
    if (!root.firstChild) {
      root.innerHTML = '<div id="goldwho"></div><div id="goldnow"></div><div id="goldtoday"></div><div id="goldstats"></div><div id="goldrange"></div>'
        + '<svg id="goldgraph" preserveAspectRatio="none"><g class="axes"></g><path class="area"></path><path class="line"></path><g class="marks"></g></svg><div id="goldnote"></div>';
      for (const [d, label] of RANGES) {
        const b = document.createElement('button');
        b.textContent = label; b.dataset.days = d;
        b.addEventListener('click', e => { e.stopPropagation(); goldDays = d; try { localStorage.setItem('goldDays', d); } catch (x) { } draw(); });
        $('goldrange').appendChild(b);
      }
    }
    for (const b of $('goldrange').children) b.classList.toggle('on', +b.dataset.days === goldDays);
    const c = state.copper;
    const g = Math.floor(Math.max(c, 0) / 10000), sv = Math.floor(Math.max(c, 0) / 100) % 100, k = Math.max(c, 0) % 100;
    $('goldnow').innerHTML = c < 0 ? '' : `<b class="g">${g.toLocaleString()}g</b> <b class="s">${sv}s</b> <b class="c">${k}c</b>`;
    $('goldwho').textContent = gold && gold.name ? gold.name : '';
    $('goldtoday').textContent = gold && gold.dayStart != null && c >= 0 ? 'Today: ' + signed(c - gold.dayStart) : '';
    $('goldtoday').className = gold && c - gold.dayStart < 0 ? 'down' : 'up';
    const now = gold && gold.now ? gold.now : Date.now() / 1000;

    // The points in the range picked: where it stood when the range starts, every change since, and now.
    const all = (gold && gold.points ? gold.points.slice() : []);
    if (c >= 0 && all.length) all.push([now, c]);
    const from = now - goldDays * 86400;
    let pts = all.filter(p => p[0] >= from);
    const before = all.filter(p => p[0] < from).pop();
    if (before) pts.unshift([from, before[1]]);
    const svg = $('goldgraph'), line = svg.querySelector('.line'), area = svg.querySelector('.area');
    const axes = svg.querySelector('.axes'), marks = svg.querySelector('.marks');
    axes.textContent = ''; marks.textContent = '';
    line.dataset.n = pts.length;
    $('goldnote').textContent = all.length ? '' : 'The graph fills in from GoldTrail after a /reload or logout.';

    // The numbers: per hour today, the change over the range, the high and the low.
    const stats = [];
    if (gold && gold.dayStart != null && c >= 0) {
      const hours = Math.max(0.25, (now - midnight(now)) / 3600);
      stats.push(['Per hour today', signed(Math.round((c - gold.dayStart) / hours))]);
    }
    if (pts.length >= 2) {
      let hi = pts[0], lo = pts[0];
      for (const p of pts) { if (p[1] > hi[1]) hi = p; if (p[1] < lo[1]) lo = p; }
      stats.push([RANGES.find(r => r[0] === goldDays)[1], signed(pts[pts.length - 1][1] - pts[0][1])]);
      stats.push(['High', moneyText(hi[1])], ['Low', moneyText(lo[1])]);
    }
    $('goldstats').innerHTML = stats.map(([k, v]) => `<span><em>${k}</em> <b class="${v[0] === '-' ? 'down' : v[0] === '+' ? 'up' : ''}">${v}</b></span>`).join('');
    if (pts.length < 2) { line.setAttribute('d', ''); area.setAttribute('d', ''); return; }

    // The graph, drawn at the size it shows, so its words are sharp.
    const box = svg.getBoundingClientRect();
    const W = Math.max(200, Math.round(box.width)), H = Math.max(100, Math.round(box.height));
    svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    const fs = Math.max(11, Math.min(20, H * 0.075));
    const t0 = pts[0][0], t1 = Math.max(pts[pts.length - 1][0], t0 + 1);
    let lo = Infinity, hi = -Infinity;
    for (const p of pts) { lo = Math.min(lo, p[1]); hi = Math.max(hi, p[1]); }
    const step = niceStep(hi - lo || Math.max(100, hi * 0.02), 4);
    let ylo = Math.floor(lo / step) * step, yhi = Math.ceil(hi / step) * step;
    if (yhi === ylo) { yhi += step; ylo = Math.max(0, ylo - step); }
    const labels = [];
    for (let v = ylo; v <= yhi + 0.5; v += step) labels.push(goldLabel(v, step));
    const pl = Math.max(...labels.map(l => l.length)) * fs * 0.62 + fs * 0.8, pr = fs * 0.9, pt = fs * 0.7, pb = fs * 1.9;
    const X = t => pl + (t - t0) / (t1 - t0) * (W - pl - pr), Y = v => H - pb - (v - ylo) / (yhi - ylo) * (H - pb - pt);
    let i = 0;
    for (let v = ylo; v <= yhi + 0.5; v += step, i++) {
      axes.appendChild(svgEl('line', { class: 'grid', x1: pl, x2: W - pr, y1: Y(v), y2: Y(v) }));
      axes.appendChild(svgEl('text', { class: 'ylabel', x: pl - fs * 0.4, y: Y(v) + fs * 0.35, 'font-size': fs, 'text-anchor': 'end' }, labels[i]));
    }
    // Along the bottom: each day at midnight, or every few hours over a short range.
    const ticks = [];
    if (t1 - t0 > 1.5 * 86400) {
      for (let m = midnight(t0) + 86400; m < t1; m = midnight(m + 86400 + 7200)) ticks.push([m, new Date(m * 1000).toLocaleDateString([], { weekday: 'short', day: 'numeric' })]);
    } else {
      const every = (t1 - t0) > 12 * 3600 ? 6 : 3;
      for (let h = Math.ceil(t0 / 3600); h * 3600 < t1; h++) {
        const d = new Date(h * 3600 * 1000);
        if (d.getHours() % every === 0) ticks.push([h * 3600, d.toLocaleTimeString([], { hour: 'numeric' })]);
      }
    }
    const room = fs * 4.5;
    const keep = ticks.filter(([t]) => X(t) > pl + room / 2 && X(t) < W - pr - room / 2);
    const skip = Math.max(1, Math.ceil(keep.length * room / (W - pl - pr)));
    keep.forEach(([t, label], j) => {
      axes.appendChild(svgEl('line', { class: 'vgrid', x1: X(t), x2: X(t), y1: pt, y2: H - pb }));
      if (j % skip === 0) axes.appendChild(svgEl('text', { class: 'xlabel', x: X(t), y: H - pb + fs * 1.25, 'font-size': fs, 'text-anchor': 'middle' }, label));
    });
    // Gold stays put between changes, so the line steps.
    let d = `M${X(pts[0][0]).toFixed(1)} ${Y(pts[0][1]).toFixed(1)}`;
    for (let j = 1; j < pts.length; j++) d += ` H${X(pts[j][0]).toFixed(1)} V${Y(pts[j][1]).toFixed(1)}`;
    line.setAttribute('d', d);
    area.setAttribute('d', d + ` V${H - pb} H${X(pts[0][0]).toFixed(1)} Z`);
    if (hi > lo) {
      const hp = pts.reduce((a, p) => p[1] > a[1] ? p : a), lp = pts.reduce((a, p) => p[1] < a[1] ? p : a);
      marks.appendChild(svgEl('circle', { class: 'hi', cx: X(hp[0]), cy: Y(hp[1]), r: fs * 0.32 }));
      marks.appendChild(svgEl('circle', { class: 'lo', cx: X(lp[0]), cy: Y(lp[1]), r: fs * 0.32 }));
    }
    const last = pts[pts.length - 1];
    marks.appendChild(svgEl('circle', { class: 'now', cx: X(last[0]), cy: Y(last[1]), r: fs * 0.25 }));
  }

  // ---- Minimap: a live copy of the game's minimap, sent by the app ----
  function drawMap() {
    const root = $('map');
    if (!root.firstChild) root.innerHTML = '<img id="mapimg" alt="" hidden><div id="mapwait">Waiting for the minimap…</div>';
  }
  function showMap(src) {
    drawMap();
    const im = $('mapimg');
    im.src = src; im.hidden = false;
    $('mapwait').hidden = true;
  }

  // ---- The frame around every page ----
  function draw() {
    if (!state) return;
    document.documentElement.style.setProperty('--top', Math.max(22, Math.round(innerHeight * 0.065)) + 'px');
    const page = PAGES[(state.page || 1) - 1] || 'bags';
    for (const p of PAGES) $(p).hidden = p !== page;
    $('title').textContent = TITLES[page];
    const c = counts();
    $('info').textContent = page === 'bags' && c.total ? `${c.used}/${c.total} used · ${c.total - c.used} free` : '';
    $('money').innerHTML = page === 'gold' ? '' : money(state.copper);
    if (page === 'bags') drawBags();
    else if (page === 'gold') drawGold();
    else drawMap();
    const banner = $('banner');
    banner.hidden = !!state.live;
    if (!state.live) {
      const t = timeOf(state.lastSeen);
      banner.innerHTML = (t ? `<b>Not live</b> · last seen ${t}. ` : '<b>Not live</b> · waiting for WoW. ')
        + 'WoW must be in a window or Windowed (Fullscreen), with Mini Screen on (/milk screen) and nothing over its corner.';
    }
    $('found').hidden = !(state.live && state.test);
  }

  function receive(m) {
    if (!m) return;
    if (m.type === 'state') {
      state = m.state;
      if (m.icons) for (const k in m.icons) icons[k] = m.icons[k];
      draw();
    } else if (m.type === 'icon') {
      icons[m.id] = [m.icon, m.name];
      draw();
    } else if (m.type === 'gold') {
      gold = m;
      if (state) draw();
    } else if (m.type === 'map') showMap(m.src);
    else if (m.type === 'view') setView(m);
  }
  window.MiniPage = { receive, money, moneyText, state: () => state };
  $('bags').addEventListener('click', nextBag);
  addEventListener('resize', () => { layoutSig = ''; draw(); });
  if (window.chrome && window.chrome.webview) {
    window.chrome.webview.addEventListener('message', e => receive(e.data));
    window.chrome.webview.postMessage({ cmd: 'ready' });
  }
})();
