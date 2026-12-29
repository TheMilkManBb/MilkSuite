// Mini screen page: bags laid out like the game's open bags.
// node dev/ui-tests/mini.test.js [screenshot folder]
const { chromium } = require('playwright');
const path = require('path');
const page_url = 'file://' + path.resolve(__dirname, '../../app/ui/mini/mini.html');
let fails = 0;
const check = (ok, what) => { console.log((ok ? 'ok:   ' : 'FAIL: ') + what); if (!ok) fails++; };

function demoState(over) {
  const slots = {};
  const put = (b, s, id, count, q) => { slots[b + ':' + s] = [id, count, q]; };
  for (let s = 1; s <= 10; s++) put(0, s, 2287, s === 3 ? 12 : 1, 1);
  put(1, 1, 4306, 20, 1); put(1, 2, 9999, 1, 3); put(1, 6, 2589, 5, 0);
  for (let s = 1; s <= 12; s++) put(2, s, 3000 + s, 1, 2);
  return Object.assign({ page: 1, copper: 1234556, live: true, test: false, lastSeen: '2026-12-29T12:03:00',
    bags: [{ bag: 0, slots: 16, id: 0 }, { bag: 1, slots: 6, id: 4238 }, { bag: 2, slots: 18, id: 4245 }], slots }, over || {});
}

(async () => {
  const browser = await chromium.launch();
  const shots = process.argv[2];
  for (const [w, h] of [[800, 480], [1024, 600]]) {
    const page = await browser.newPage({ viewport: { width: w, height: h } });
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.goto(page_url);
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s, icons: { 4238: ['inv_misc_bag_10', 'Linen Bag'] } }), demoState());
    const n = await page.locator('.slot').count();
    check(n === 40, `${w}x${h}: 40 slots (got ${n})`);
    const rect = sel => page.locator(sel).boundingBox();
    const bp = await rect('.panel[data-bag="0"]'), b1 = await rect('.panel[data-bag="1"]'), b2 = await rect('.panel[data-bag="2"]');
    check(bp && b1 && b2, 'one panel per bag');
    check(bp.x + bp.width >= Math.max(b1.x + b1.width, b2.x + b2.width) - 1 && bp.y + bp.height >= Math.max(b1.y + b1.height, b2.y + b2.height) - 1,
      'the backpack is right-most and lowest');
    check(b1.y + b1.height <= bp.y + 1 || b1.x + b1.width <= bp.x + 1, 'bag 1 sits above the backpack, or in the next column');
    const s1 = await rect('.slot[data-bag="1"][data-slot="1"]'), s2 = await rect('.slot[data-bag="1"][data-slot="2"]');
    const s5 = await rect('.slot[data-bag="1"][data-slot="5"]'), s6 = await rect('.slot[data-bag="1"][data-slot="6"]');
    const s3 = await rect('.slot[data-bag="1"][data-slot="3"]');
    check(Math.abs(s1.x - s5.x) < 1 && Math.abs(s2.x - s6.x) < 1 && s1.y < s3.y - 1, 'a 6-slot bag: the short row is on top, aligned right');
    const r1 = await rect('.slot[data-bag="0"][data-slot="1"]'), r4 = await rect('.slot[data-bag="0"][data-slot="4"]'), r5 = await rect('.slot[data-bag="0"][data-slot="5"]');
    check(r1.x < r4.x && Math.abs(r1.y - r4.y) < 1 && r5.y > r1.y && Math.abs(r5.x - r1.x) < 1, 'slots go left to right, top to bottom');
    check((await page.locator('.slot[data-bag="0"][data-slot="3"] .count').textContent()) === '12', 'a stack of 12 shows 12');
    check(await page.locator('.slot[data-bag="0"][data-slot="4"] .count').count() === 0, 'a single item shows no number');
    const border = await page.locator('.slot[data-bag="1"][data-slot="2"]').evaluate(e => getComputedStyle(e).borderTopColor);
    check(border === 'rgb(0, 112, 221)', 'a rare item has the blue border (' + border + ')');
    check((await page.locator('.slot[data-bag="1"][data-slot="3"].empty').count()) === 1, 'an empty slot looks empty');
    const top = await page.locator('#top').textContent();
    check(/25\/40/.test(top) && /15 free/.test(top), 'used and free at the top: ' + top.trim().replace(/\s+/g, ' '));
    check((await page.locator('.panel[data-bag="1"] .name').textContent()) === 'Linen Bag', "a bag's name from its item");
    check((await page.locator('.panel[data-bag="0"] .name').textContent()) === 'Backpack', 'the backpack is called Backpack');
    const fits = await page.evaluate(() => [...document.querySelectorAll('.panel')].every(p => {
      const r = p.getBoundingClientRect(); return r.left >= 0 && r.top >= 0 && r.right <= innerWidth + 0.5 && r.bottom <= innerHeight + 0.5; }));
    check(fits, 'every bag fits on the screen');
    check(await page.locator('#banner').isHidden(), 'no banner while live');
    if (shots) await page.screenshot({ path: path.join(shots, `mini-bags-${w}x${h}.png`) });

    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ live: false }));
    check(await page.locator('#banner').isVisible() && /not live/i.test(await page.locator('#banner').textContent()), 'not live: a banner says so');
    check(await page.locator('.slot').count() === 40, 'and the last bags stay');
    await page.evaluate(() => window.MiniPage.receive({ type: 'icon', id: 4245, icon: 'inv_misc_bag_09', name: 'Wool Bag' }));
    check((await page.locator('.panel[data-bag="2"] .name').textContent()) === 'Wool Bag', 'a name that arrives later shows up');
    check(errors.length === 0, 'no page errors ' + errors.join('; '));
    await page.close();
  }
  await browser.close();
  console.log(fails === 0 ? 'ALL GOOD' : fails + ' FAILED');
  process.exit(fails ? 1 : 0);
})();
