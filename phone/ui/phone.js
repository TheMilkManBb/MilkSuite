// MilkSuite Phone: feeds the mini screen's own page (mini.js) from the PC program's web server,
// with tabs on the phone that don't change anything in the game.
(function () {
  'use strict';
  const TABS = ['bags', 'gold', 'map'];
  let tab = TABS.includes(localStorage.getItem('milksuite-tab')) ? localStorage.getItem('milksuite-tab') : 'bags';
  let last = null, goldAt = 0, mapUrl = null, misses = 0;
  const $ = id => document.getElementById(id);

  // The private code stays in a cookie, and on this phone (sent with each ask, in case the phone drops the cookie);
  // take it out of the address bar.
  const given = new URLSearchParams(location.search).get('k');
  if (given) { try { localStorage.setItem('milksuite-code', given); } catch (e) { } }
  let code = given;
  try { code = code || localStorage.getItem('milksuite-code'); } catch (e) { }
  if (location.search.includes('k=')) history.replaceState(null, '', location.pathname);
  let nextAt = 0, blockedMisses = 0;

  function say(html) { const b = $('banner'); b.innerHTML = html; b.hidden = false; }
  function feed() {
    if (!last) return;
    const s = Object.assign({}, last.state, { page: TABS.indexOf(tab) + 1 });
    window.MiniPage.receive({ type: 'state', state: s, icons: last.icons });
  }
  function choose(t) {
    tab = t;
    localStorage.setItem('milksuite-tab', t);
    for (const b of document.querySelectorAll('#tabs button')) b.classList.toggle('on', b.dataset.tab === t);
    if (t === 'gold') goldAt = 0;
    feed();
    tick();
  }
  for (const b of document.querySelectorAll('#tabs button')) b.addEventListener('click', () => choose(b.dataset.tab));

  // Every request gives up after 4 s: one lost while the phone's screen was off must never hold up the rest.
  const pending = new Set();
  async function get(url, as) {
    const ctl = new AbortController();
    pending.add(ctl);
    const timer = setTimeout(() => ctl.abort(), 4000);
    try {
      const r = await fetch(url, { cache: 'no-store', credentials: 'same-origin', signal: ctl.signal, headers: code ? { 'X-MilkSuite-Code': code } : {} });
      // Only MilkSuite Phone's own refusal means the code changed; anything else answering is the network blocking it.
      if (r.status === 403 && r.headers.get('X-MilkSuite') === 'code') throw Object.assign(new Error('code'), { code: true });
      if (r.status === 403) throw Object.assign(new Error('blocked'), { blocked: true });
      if (!r.ok) throw new Error('http ' + r.status);
      return r.status === 204 ? null : as === 'blob' ? await r.blob() : await r.json();
    } finally { clearTimeout(timer); pending.delete(ctl); }
  }

  let busy = false;
  async function tick() {
    if (busy || Date.now() < nextAt) return;
    busy = true;
    try {
      last = await get('api/state');
      misses = 0; blockedMisses = 0; nextAt = 0;
      feed();
      if (tab === 'gold' && Date.now() - goldAt > 30000) {
        goldAt = Date.now();
        const g = await get('api/gold');
        if (g && g.points) { window.MiniPage.receive(Object.assign({ type: 'gold' }, g)); feed(); }
      }
    } catch (e) {
      if (e.code) say('<b>Scan the QR code again</b> · the code on your PC changed. Open MilkSuite Phone on your PC and scan its code.');
      else {
        // Can't get through: ask less and less often (up to every 10 s), so it never looks like a flood.
        misses++;
        if (e.blocked) blockedMisses++;
        if (misses >= 3) nextAt = Date.now() + Math.min(10000, 1000 * Math.pow(2, misses - 2));
        if (blockedMisses >= 2) say('<b>Something blocked the phone</b> · your router or a security app on your network may be stopping it. In that app, allow this phone and your PC.');
        else if (misses >= 3) say('<b>Can\'t reach your PC</b> · is MilkSuite Phone open on it, and is this phone on the same Wi-Fi?');
      }
    } finally { busy = false; }
  }

  let mapBusy = false;
  async function mapTick() {
    if (tab !== 'map' || mapBusy) return;
    mapBusy = true;
    try {
      const blob = await get('api/map.jpg', 'blob');
      if (blob && tab === 'map') {
        const url = URL.createObjectURL(blob);
        window.MiniPage.receive({ type: 'map', src: url });
        if (mapUrl) URL.revokeObjectURL(mapUrl);
        mapUrl = url;
      }
    } catch { /* the state poll says what's wrong */ } finally { mapBusy = false; }
  }

  choose(tab);
  setInterval(tick, 1000);
  setInterval(mapTick, 1500);
  // Screen back on: drop whatever was waiting from before and catch up at once.
  function wake() {
    if (document.hidden) return;
    for (const c of pending) c.abort();
    busy = false; mapBusy = false; goldAt = 0; nextAt = 0;
    tick(); mapTick(); stayAwake();
  }
  document.addEventListener('visibilitychange', wake);
  addEventListener('pageshow', wake);
  addEventListener('focus', wake);
  addEventListener('online', wake);

  // Keep the screen on while the page is open. Phones only allow that over home Wi-Fi (no https) by playing
  // a blank, silent video, and only after a tap; where the proper way exists, use that too.
  let tapped = false, lock = null;
  async function stayAwake() {
    if (!tapped || document.hidden) return;
    const v = $('awake');
    if (v && v.paused) v.play().catch(() => {});
    try { if (navigator.wakeLock && !lock) { lock = await navigator.wakeLock.request('screen'); lock.addEventListener('release', () => { lock = null; }); } } catch { lock = null; }
  }
  for (const ev of ['pointerdown', 'click', 'touchend']) addEventListener(ev, () => { tapped = true; stayAwake(); }, { capture: true, passive: true });
})();
