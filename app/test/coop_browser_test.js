// node app/test/coop_browser_test.js <repo root> [screenshot folder]   (needs Playwright and Chromium)
// Two app pages (host + friend) in Chromium, the real arcade in each; this script stands in for the
// Windows program: it answers the page's commands and passes co-op lines between the two pages.
const { chromium } = require('playwright');
const ROOT = process.argv[2], PORT = 8765, OUT = process.argv[3] || '.';
(async () => {
  const srv = require('child_process').spawn('python3', ['-m', 'http.server', String(PORT), '--bind', '127.0.0.1'], { cwd: ROOT, stdio: 'ignore' });
  await new Promise(r => setTimeout(r, 800));
  const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist'] });
  const pages = {};
  const errors = [];
  const counts = { h: 0, g: 0 };
  async function App(who, name) {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
    const page = await ctx.newPage();
    page.on('pageerror', e => errors.push(who + ': ' + e.message));
    page.on('console', m => { if (m.type() === 'error') errors.push(who + ' console: ' + m.text()); });
    await page.exposeBinding('__toApp', async (_, m) => {
      const other = pages[who === 'h' ? 'g' : 'h'];
      const post = (p, msg) => p.evaluate(x => window.__fromApp(x), msg).catch(() => {});
      if (m.cmd === 'gamesOpen') post(page, { type: 'games', base: '../../addons/MilkSuite_Arcade/', app: '', wowRunning: false, name, realm: '', files: [] });
      if (m.cmd === 'coopHost') post(page, { type: 'coop', state: 'hosting', id: 'h', lan: ['192.168.1.20'], port: 47815, roster: 'h=' + name });
      if (m.cmd === 'coopJoin') {
        const roster = 'h=Hosty\n1=' + name;
        post(page, { type: 'coop', state: 'joined', id: '1', host: 'Hosty', roster });
        post(other, { type: 'coopRoster', roster });
      }
      if (m.cmd === 'coopSend') { counts[who]++; post(other, { type: 'coopLine', from: who === 'h' ? 'h' : '1', text: m.text }); }
    });
    await page.addInitScript(() => {
      const handlers = [];
      window.__fromApp = data => handlers.forEach(h => h({ data }));
      window.chrome = { webview: { postMessage: m => window.__toApp(m), addEventListener: (t, h) => { if (t === 'message') handlers.push(h); } } };
    });
    await page.goto(`http://127.0.0.1:${PORT}/app/ui/index.html#games`);
    await page.waitForFunction(() => window.Games && Games.running(), null, { timeout: 60000 });
    pages[who] = page;
    return page;
  }
  const H = await App('h', 'Hosty'), G = await App('g', 'Friendo');
  const ok = (c, w) => { console.log((c ? 'ok:   ' : 'FAIL: ') + w); if (!c) process.exitCode = 1; };
  await H.click('#coopOpen'); await H.click('#coopHost');
  await G.click('#coopOpen'); await G.fill('#coopAddr', '1.2.3.4'); await G.click('#coopJoin');
  await H.waitForTimeout(300);
  ok(await H.isEnabled('#coopStart'), 'the host can start once a friend has joined');
  ok((await H.textContent('#coopList')).includes('Friendo'), "the host's list shows the friend");
  await H.click('#coopStart');
  await H.waitForTimeout(1500);
  const state = p => p.evaluate(() => Games._lua().doStringSync('local s = __A.games.murloc._State() return s.phase .. "|" .. #(s.mobs or {}) .. "|" .. tostring(__A.State())'));
  ok((await state(H)).startsWith('class'), 'both see the class picker (' + await state(H) + ' / ' + await state(G) + ')');
  ok((await state(G)).startsWith('class'), 'the friend too');
  await H.click('#gameCanvas'); await H.keyboard.press('1');
  await G.click('#gameCanvas'); await G.keyboard.press('4');
  await H.waitForTimeout(2500);
  const hs = await state(H), gs = await state(G);
  ok(hs.startsWith('play') && gs.startsWith('play'), 'both are playing (' + hs + ' / ' + gs + ')');
  ok(hs.split('|')[1] === gs.split('|')[1] && hs.split('|')[1] !== '0', 'and see the same murlocs');
  await G.keyboard.down('ArrowUp'); await G.waitForTimeout(1200); await G.keyboard.up('ArrowUp');
  await G.keyboard.down('Space'); await G.waitForTimeout(800); await G.keyboard.up('Space');
  await H.keyboard.down('ArrowLeft'); await H.waitForTimeout(700); await H.keyboard.up('ArrowLeft');
  await H.waitForTimeout(500);
  await H.screenshot({ path: OUT + '/coop_host.png' });
  await G.screenshot({ path: OUT + '/coop_friend.png' });
  ok(counts.h > 20 && counts.g > 20, `lines flow both ways (${counts.h} from the host, ${counts.g} from the friend)`);
  const lerr = p => p.evaluate(() => Games._lua().doStringSync('return HOST_Errors() or ""'));
  const le = (await lerr(H)) + (await lerr(G));
  ok(le === '', 'no game errors ' + le.split('\n')[0]);
  ok(errors.length === 0, 'no page errors ' + (errors[0] || ''));
  await browser.close(); srv.kill();
})().catch(e => { console.error(e); process.exit(1); });
