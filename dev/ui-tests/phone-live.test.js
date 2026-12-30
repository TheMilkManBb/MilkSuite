// The real MilkSuite Phone program (--demo) serving its page to a phone-sized browser.
// node dev/ui-tests/phone-live.test.js "<path to MilkSuite Phone.exe>" [screenshot folder]
const { chromium, devices } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
let fails = 0;
const check = (ok, what) => { console.log((ok ? 'ok:   ' : 'FAIL: ') + what); if (!ok) fails++; };
const CODE = 'DEMOdemoDEMOdemo2345';

(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'phone-'));
  const slots = {};
  for (let s = 1; s <= 14; s++) slots['0:' + s] = [2287, s === 2 ? 7 : 1, 1];
  for (let s = 1; s <= 4; s++) slots['1:' + s] = [4306, 20, 2];
  fs.writeFileSync(path.join(dir, 'mini-state.json'), JSON.stringify({ page: 2, copper: 9876543, lastSeen: '', bags: [{ bag: 0, slots: 16, id: 0 }, { bag: 1, slots: 6, id: 4238 }], slots }));
  const exe = process.argv[2];
  const prog = spawn(process.platform === 'win32' ? exe : 'mono', process.platform === 'win32' ? ['--demo', dir, '0'] : [exe, '--demo', dir, '0'], { stdio: ['pipe', 'pipe', 'inherit'] });
  const port = await new Promise((ok, bad) => {
    prog.stdout.on('data', d => { const m = /port (\d+)/.exec(String(d)); if (m) ok(+m[1]); });
    setTimeout(() => bad(new Error('the program did not start')), 15000);
  });
  const base = `http://127.0.0.1:${port}`;
  const browser = await chromium.launch();
  try {
    const ctx = await browser.newContext({ ...devices['Pixel 7'] });
    const page = await ctx.newPage();
    const errors = [], outside = [];
    page.on('pageerror', e => errors.push(e.message));
    page.on('request', r => { if (!r.url().startsWith(base)) outside.push(r); });
    let r = await page.goto(base + '/');
    check(r.status() === 403 && /scan/i.test(await page.textContent('body')), 'without the code: only "scan the code"');
    r = await page.goto(base + '/?k=' + CODE);
    check(r.status() === 200, 'the QR link opens the page');
    await page.waitForSelector('.slot');
    check(await page.locator('.slot').count() === 22, 'Bags from the PC: 22 slots');
    check(/18\/22/.test(await page.locator('#top').textContent()), 'used/free count: ' + (await page.locator('#top').textContent()).trim());
    check(await page.locator('.panel[data-bag="1"] .name').textContent() === 'Linen Bag', 'bag names from the PC\'s icon list');
    check(!page.url().includes(CODE), 'the code left the address bar');
    const cookies = await ctx.cookies();
    check(cookies.some(c => c.name === 'mk' && c.httpOnly && c.sameSite === 'Strict'), 'the code is kept in a private cookie');
    check(outside.length > 0 && outside.every(q => /^https:\/\/wow\.zamimg\.com\//.test(q.url()) && !q.url().includes(CODE) && !q.headers()['referer']), 'only icon pictures come from outside, without the code');
    if (process.argv[3]) await page.screenshot({ path: path.join(process.argv[3], 'phone-live-bags.png') });
    await page.click('#tabs button[data-tab="gold"]');
    await page.waitForTimeout(800);
    check(await page.locator('#gold').isVisible(), 'Gold tab');
    if (process.argv[3]) await page.screenshot({ path: path.join(process.argv[3], 'phone-live-gold.png') });
    await page.click('#tabs button[data-tab="map"]');
    await page.waitForTimeout(1500);
    check(await page.locator('#map').isVisible(), 'Minimap tab (waits for a picture)');
    if (process.argv[3]) await page.screenshot({ path: path.join(process.argv[3], 'phone-live-map.png') });
    r = await page.request.get(base + '/manifest.webmanifest');
    check(r.ok() && (await r.json()).start_url === '/?k=' + CODE, 'Add to Home Screen works with the cookie');
    const other = await browser.newContext();
    r = await other.request.get(base + '/api/state');
    check(r.status() === 403, 'another device without the code gets nothing');
    check(errors.length === 0, 'no page errors ' + errors.join('; '));
  } finally {
    await browser.close();
    prog.stdin.end();
  }
  console.log(fails === 0 ? 'ALL GOOD' : fails + ' FAILED');
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
