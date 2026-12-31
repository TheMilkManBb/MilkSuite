// MilkSuite Phone's page on a phone-sized screen, with a stand-in for the PC program's web server.
// node dev/ui-tests/phone.test.js [screenshot folder]
const { chromium, devices } = require('playwright');
const fs = require('fs');
const path = require('path');
let fails = 0;
const check = (ok, what) => { console.log((ok ? 'ok:   ' : 'FAIL: ') + what); if (!ok) fails++; };
const FILES = { '/awake.webm': '../../phone/ui/awake.webm', '/awake.mp4': '../../phone/ui/awake.mp4', '/phone.js': '../../phone/ui/phone.js', '/phone.css': '../../phone/ui/phone.css', '/mini.js': '../../app/ui/mini/mini.js', '/mini.css': '../../app/ui/mini/mini.css' };

function demoState(over) {
  const slots = {};
  for (let s = 1; s <= 10; s++) slots['0:' + s] = [2287, s === 3 ? 12 : 1, 1];
  slots['1:1'] = [4306, 20, 1]; slots['1:2'] = [9999, 1, 3];
  return Object.assign({ page: 1, copper: 1234556, live: true, test: false, lastSeen: '2026-12-29T12:03:00',
    bags: [{ bag: 0, slots: 16, id: 0 }, { bag: 1, slots: 6, id: 4238 }], slots }, over || {});
}

(async () => {
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ ...devices['Pixel 7'] });
  const page = await ctx.newPage();
  const errors = [], asked = [], sentCodes = [];
  page.on('pageerror', e => errors.push(e.message));
  let api = { state: demoState(), allowed: true, up: true, map: true };
  await page.route('http://phone.test/**', async route => {
    const u = new URL(route.request().url());
    asked.push(u.pathname);
    if (u.pathname.startsWith('/api/')) sentCodes.push(route.request().headers()['x-milksuite-code']);
    if (!api.up) return route.abort();
    if (api.hang && u.pathname === '/api/state') { api.hang = false; return; }   // the phone slept mid-request: no answer, ever
    if (u.pathname === '/') return route.fulfill({ contentType: 'text/html', body: fs.readFileSync(path.join(__dirname, '../../phone/ui/phone.html')) });
    if (FILES[u.pathname]) return route.fulfill({ contentType: u.pathname.endsWith('.js') ? 'text/javascript' : u.pathname.endsWith('.css') ? 'text/css' : u.pathname.endsWith('.webm') ? 'video/webm' : 'video/mp4', body: fs.readFileSync(path.join(__dirname, FILES[u.pathname])) });
    if (api.blocked && u.pathname.startsWith('/api/')) return route.fulfill({ status: 403, contentType: 'text/html', body: '<h1>Blocked by network security</h1>' });
    if (!api.allowed && u.pathname.startsWith('/api/')) return route.fulfill({ status: 403, headers: { 'X-MilkSuite': 'code' }, body: 'Scan the code again' });
    if (u.pathname === '/api/state') return route.fulfill({ contentType: 'application/json', body: JSON.stringify({ state: api.state, icons: { 4238: ['inv_misc_bag_10', 'Linen Bag'] }, wow: true }) });
    if (u.pathname === '/api/gold') return route.fulfill({ contentType: 'application/json', body: JSON.stringify({ name: 'Milkman', now: 1767096000, dayStart: 1200000, points: [[1767000000, 1000000], [1767050000, 1100000], [1767090000, 1234556]] }) });
    if (u.pathname === '/api/map.jpg') return api.map ? route.fulfill({ contentType: 'image/jpeg', body: Buffer.from('/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=', 'base64') }) : route.fulfill({ status: 204 });
    return route.fulfill({ status: 404, body: 'no' });
  });
  await page.goto('http://phone.test/?k=SECRET');
  await page.waitForSelector('.slot');
  check(!page.url().includes('SECRET'), 'the private code is taken out of the address bar (the cookie keeps it)');
  check(await page.locator('.slot').count() === 22, 'Bags: every slot of every bag');
  check(await page.locator('#tabs button.on').textContent() === 'Bags', 'opens on Bags');
  const fits = await page.evaluate(() => [...document.querySelectorAll('.panel')].every(p => {
    const r = p.getBoundingClientRect(), t = document.getElementById('tabs').getBoundingClientRect();
    return r.left >= 0 && r.top >= 0 && r.right <= innerWidth + 0.5 && r.bottom <= t.top + 0.5; }));
  check(fits, 'every bag fits on a phone held upright, above the tabs');
  check(/12/.test(await page.locator('.slot[data-bag="0"][data-slot="3"]').textContent()), 'stacks show their count');
  if (process.argv[2]) await page.screenshot({ path: path.join(process.argv[2], 'phone-bags.png') });

  await page.click('#tabs button[data-tab="gold"]');
  await page.waitForTimeout(700);
  check(await page.locator('#gold').isVisible() && await page.locator('#goldgraph').count() === 1, 'Gold: the gold graph');
  check(asked.includes('/api/gold'), 'it asks the PC for the gold history');
  const oneLine = await page.evaluate(() => { const r = document.getElementById('goldnow'), t = document.getElementById('goldtoday');
    const lh = parseFloat(getComputedStyle(r).fontSize) * 1.6; return r.getBoundingClientRect().height < lh && r.getBoundingClientRect().right <= innerWidth && t.getBoundingClientRect().right <= innerWidth; });
  check(oneLine, 'the gold amount and today\'s change each fit on one line');
  check(await page.locator('#bags').isHidden(), 'only one page at a time');
  await page.evaluate(() => {});
  api.state = demoState({ page: 1 });
  await page.waitForTimeout(700);
  check(await page.locator('#gold').isVisible(), 'the game\'s own page doesn\'t switch the phone away from Gold');
  if (process.argv[2]) await page.screenshot({ path: path.join(process.argv[2], 'phone-gold.png') });

  const mapBefore = asked.filter(p => p === '/api/map.jpg').length;
  check(mapBefore === 0, 'the minimap isn\'t fetched until its tab is open');
  await page.click('#tabs button[data-tab="map"]');
  await page.waitForTimeout(3400);
  check(asked.filter(p => p === '/api/map.jpg').length >= 2, 'Minimap: a fresh picture every second or two');
  check(await page.locator('#mapimg').isVisible(), 'and it shows');
  await page.click('#tabs button[data-tab="bags"]');
  const n = asked.filter(p => p === '/api/map.jpg').length;
  await page.waitForTimeout(1500);
  check(asked.filter(p => p === '/api/map.jpg').length === n, 'leaving the tab stops the minimap');

  await page.reload();
  await page.waitForSelector('#tabs button.on');
  check(await page.locator('#tabs button.on').textContent() === 'Bags', 'it remembers the last tab');

  api.state = demoState({ live: false });
  await page.waitForTimeout(1500);
  check(/not live/i.test(await page.locator('#banner').textContent()) && await page.locator('#banner').isVisible(), 'WoW not live: says so');
  check(sentCodes.length > 0 && sentCodes.every(c => c === 'SECRET'), 'it sends the code with each ask too, in case the phone drops the cookie');
  const before = asked.filter(p => p === '/api/state').length;
  await page.waitForTimeout(3000);
  const per3s = asked.filter(p => p === '/api/state').length - before;
  check(per3s >= 2 && per3s <= 4, 'it asks about once a second, not more (' + per3s + ' in 3 s)');
  api.up = false;
  await page.waitForTimeout(4000);
  check(/can.t reach/i.test(await page.locator('#banner').textContent()), 'PC program closed or Wi-Fi off: says it can\'t reach the PC');
  const tries = asked.length;
  await page.waitForTimeout(4000);
  check(asked.length - tries <= 3, 'and asks less often while it can\'t (' + (asked.length - tries) + ' in 4 s)');
  api.up = true; api.state = demoState();
  await page.waitForTimeout(3500);
  check(await page.locator('#banner').isHidden(), 'and recovers by itself');
  // The phone's screen went off mid-request: that request never answers. The page mustn't wait on it forever.
  api.hang = true;
  await page.waitForTimeout(1200);
  api.state = demoState({ copper: 5550000 });
  await page.waitForTimeout(6500);
  check(/555/.test(await page.locator('#money').textContent()), 'a request lost while the screen was off doesn\'t stop the updates');
  // Screen back on: it catches up straight away, not on the next round.
  api.state = demoState({ copper: 7770000 });
  await page.evaluate(() => { Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); });
  await page.waitForTimeout(150);
  const t0 = Date.now();
  await page.evaluate(() => { Object.defineProperty(document, 'hidden', { value: false, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); });
  await page.waitForFunction(() => /777/.test(document.getElementById('money').textContent), null, { timeout: 3000 }).catch(() => {});
  check(/777/.test(await page.locator('#money').textContent()) && Date.now() - t0 < 1500, 'screen back on: up to date at once');
  // Keep the screen on: phones only allow that over home Wi-Fi by playing a blank, silent video, started by a tap.
  const v = page.locator('video#awake');
  check(await v.count() === 1 && await v.evaluate(e => e.loop && e.muted && e.playsInline && e.querySelectorAll('source').length === 2), 'a blank, silent looping video for keeping the screen on');
  await page.click('#tabs button[data-tab="bags"]');
  await page.waitForTimeout(800);
  check(await v.evaluate(e => !e.paused), 'a tap starts it, so the screen stays on while the page is open');
  check(await v.evaluate(e => getComputedStyle(e).opacity === '0' || e.offsetWidth <= 1), 'and it can\'t be seen');

  // A router or security app answering instead of the PC is not a new code.
  api.blocked = true;
  await page.waitForTimeout(4000);
  const said = await page.locator('#banner').textContent();
  check(!/scan/i.test(said) && /blocked/i.test(said) && /router|security/i.test(said), 'something on the network blocking it: says so, not "scan again": ' + said);
  api.blocked = false;
  await page.waitForTimeout(3500);
  check(await page.locator('#banner').isHidden(), 'and recovers once it is allowed');
  api.allowed = false;
  await page.waitForTimeout(1500);
  check(/scan/i.test(await page.locator('#banner').textContent()), 'a new code on the PC: asks to scan again');

  const html = fs.readFileSync(path.join(__dirname, '../../phone/ui/phone.html'), 'utf8');
  check(/name="referrer" content="no-referrer"/.test(html) && /manifest\.webmanifest/.test(html) && /viewport/.test(html), 'no code sent to other sites; can be added to the home screen; phone sized');
  check(errors.length === 0, 'no page errors ' + errors.join('; '));
  await browser.close();
  console.log(fails === 0 ? 'ALL GOOD' : fails + ' FAILED');
  process.exit(fails ? 1 : 0);
})();
