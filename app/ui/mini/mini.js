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
  function layout() {
    const box = $('bags').getBoundingClientRect();
    const bags = bagList();
    for (let S = 140; S >= 12; S--) {
      const placed = pack(bags, S, box.width, box.height);
      if (placed) return { S, placed };
    }
    return { S: 12, placed: pack(bags, 12, 1e6, 1e6) || [] };
  }
  function bagName(b) {
    if (b.bag === 0) return 'Backpack';
    const i = icons[b.id];
    return i && i[1] ? i[1] : 'Bag ' + b.bag;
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
    const bags = bagList();
    const box = root.getBoundingClientRect();
    const sig = bags.map(b => b.bag + ':' + b.slots + ':' + bagName(b) + ':' + bagIcon(b)).join(',') + '@' + box.width + 'x' + box.height;
    if (sig !== layoutSig) {
      layoutSig = sig;
      root.textContent = '';
      const { S, placed } = layout();
      root.style.setProperty('--s', S + 'px');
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

  // ---- The frame around every page ----
  function draw() {
    if (!state) return;
    document.documentElement.style.setProperty('--top', Math.max(22, Math.round(innerHeight * 0.065)) + 'px');
    const page = PAGES[(state.page || 1) - 1] || 'bags';
    for (const p of PAGES) $(p).hidden = p !== page;
    $('title').textContent = TITLES[page];
    const c = counts();
    $('info').textContent = page === 'bags' && c.total ? `${c.used}/${c.total} used · ${c.total - c.used} free` : '';
    $('money').innerHTML = money(state.copper);
    if (page === 'bags') drawBags();
    if (window.MiniPage.drawPage) window.MiniPage.drawPage(page, state);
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
    } else if (window.MiniPage.other) window.MiniPage.other(m, state);
  }
  window.MiniPage = { receive, money, moneyText, state: () => state };
  addEventListener('resize', () => { layoutSig = ''; draw(); });
  if (window.chrome && window.chrome.webview) {
    window.chrome.webview.addEventListener('message', e => receive(e.data));
    window.chrome.webview.postMessage({ cmd: 'ready' });
  }
})();
