// MilkSuite Phone: feeds the mini screen's own page (mini.js) from the PC program's web server,
// with tabs on the phone that don't change anything in the game.
(function () {
  'use strict';
  const TABS = ['bags', 'gold', 'map'];
  let tab = TABS.includes(localStorage.getItem('milksuite-tab')) ? localStorage.getItem('milksuite-tab') : 'bags';
  let last = null, goldAt = 0, mapUrl = null, misses = 0;
  const $ = id => document.getElementById(id);

  // The private code stays in a cookie; take it out of the address bar.
  if (location.search.includes('k=')) history.replaceState(null, '', location.pathname);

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

  async function get(url, as) {
    const r = await fetch(url, { cache: 'no-store', credentials: 'same-origin' });
    if (r.status === 403) throw Object.assign(new Error('code'), { code: true });
    if (!r.ok) throw new Error('http ' + r.status);
    return r.status === 204 ? null : as === 'blob' ? r.blob() : r.json();
  }

  let busy = false;
  async function tick() {
    if (busy) return;
    busy = true;
    try {
      last = await get('api/state');
      misses = 0;
      feed();
      if (tab === 'gold' && Date.now() - goldAt > 30000) {
        goldAt = Date.now();
        const g = await get('api/gold');
        if (g && g.points) { window.MiniPage.receive(Object.assign({ type: 'gold' }, g)); feed(); }
      }
    } catch (e) {
      if (e.code) say('<b>Scan the QR code again</b> · the code on your PC changed. Open MilkSuite Phone on your PC and scan its code.');
      else if (++misses >= 3) say('<b>Can\'t reach your PC</b> · is MilkSuite Phone open on it, and is this phone on the same Wi-Fi?');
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
  setInterval(tick, 500);
  setInterval(mapTick, 1000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { goldAt = 0; tick(); } });
})();
