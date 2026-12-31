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
  // One bag at a time, and the reagent bag.
  {
    const page = await browser.newPage({ viewport: { width: 800, height: 480 } });
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.goto(page_url);
    const st = demoState();
    st.bags.push({ bag: 5, slots: 12, id: 0 }); st.slots['5:1'] = [2589, 40, 1];
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), st);
    check(await page.locator('.panel').count() === 4, 'all bags: the reagent bag is one of them');
    check((await page.locator('.panel[data-bag="5"] .name').textContent()) === 'Reagent bag', 'it is called Reagent bag');
    const small = (await page.locator('.slot[data-bag="0"][data-slot="1"]').boundingBox()).width;
    await page.evaluate(() => window.MiniPage.receive({ type: 'view', bags: 'one', every: 0 }));
    check(await page.locator('.panel').count() === 1 && await page.locator('.panel[data-bag="0"]').count() === 1, 'one bag at a time starts with the backpack');
    const big = (await page.locator('.slot[data-bag="0"][data-slot="1"]').boundingBox()).width;
    check(big > small * 1.3, `and shows it bigger (${Math.round(small)} -> ${Math.round(big)})`);
    check(await page.locator('#bagdots i').count() === 4 && await page.locator('#bagdots i.on').count() === 1, 'dots say which bag of how many');
    const box = await page.locator('.panel').boundingBox();
    check(Math.abs(box.x + box.width / 2 - 400) < 2, 'the bag sits in the middle');
    await page.click('#bags');
    check(await page.locator('.panel[data-bag="1"]').count() === 1, 'a click shows the next bag');
    await page.click('#bags'); await page.click('#bags');
    check(await page.locator('.panel[data-bag="5"]').count() === 1, 'the reagent bag comes last');
    await page.click('#bags');
    check(await page.locator('.panel[data-bag="0"]').count() === 1, 'and then back to the backpack');
    await page.evaluate(() => window.MiniPage.receive({ type: 'view', bags: 'one', every: 1 }));
    await page.waitForTimeout(1300);
    check(await page.locator('.panel[data-bag="1"]').count() === 1, 'it can change bags by itself');
    await page.evaluate(() => window.MiniPage.receive({ type: 'view', bags: 'all', every: 0 }));
    await page.waitForTimeout(1200);
    check(await page.locator('.panel').count() === 4 && await page.locator('#bagdots i').count() === 0, 'back to all bags');
    await page.click('#bags');
    check(await page.locator('.panel').count() === 4, 'a click does nothing when all bags show');
    if (shots) {
      await page.evaluate(() => window.MiniPage.receive({ type: 'view', bags: 'one', every: 0 }));
      await page.screenshot({ path: path.join(shots, 'mini-onebag-800x480.png') });
    }
    check(errors.length === 0, 'no page errors ' + errors.join('; '));
    await page.close();
  }
  // Gold and Minimap pages.
  {
    const page = await browser.newPage({ viewport: { width: 800, height: 480 } });
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.goto(page_url);
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ page: 2 }));
    check(await page.locator('#gold').isVisible() && await page.locator('#bags').isHidden(), 'page 2 shows Gold, not Bags');
    check((await page.locator('#title').textContent()) === 'Gold', 'the title says Gold');
    check((await page.locator('#goldnow').textContent()).replace(/\s+/g, ' ').trim() === '123g 45s 56c', 'gold now: 123g 45s 56c');
    const t0 = Date.parse('2026-12-23T12:00:00') / 1000;
    const pts = [0, 1, 2, 3, 4].map(i => [t0 + i * 86400, 1000000 + i * 50000]);
    await page.evaluate(g => window.MiniPage.receive(Object.assign({ type: 'gold' }, g)),
      { name: 'Milkman', points: pts, dayStart: 1200000, now: t0 + 6 * 86400 });
    const n = await page.locator('#goldgraph path.line').getAttribute('data-n');
    check(n === '6', 'the graph has the 5 saved points and now (' + n + ')');
    check(/\+3g 45s 56c/.test(await page.locator('#goldtoday').textContent()), 'today: +3g 45s 56c');
    check(/Milkman/.test(await page.locator('#goldwho').textContent()), "the character's name");
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ page: 2, copper: 1100000 }));
    check(/-10g 0s 0c/.test(await page.locator('#goldtoday').textContent()), 'a loss today shows with a minus');
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ page: 2 }));
    const stats = (await page.locator('#goldstats').textContent()).replace(/\s+/g, ' ');
    check(/per hour today/i.test(stats) && /28s 80c/.test(stats), 'gold per hour today: ' + stats);
    check(/high/i.test(stats) && /123g 45s 56c/.test(stats) && /low/i.test(stats) && /100g 0s 0c/.test(stats), 'the high and low');
    check(/7 days/i.test(stats) && /\+23g 45s 56c/.test(stats), 'the change over the range shown');
    const ys = await page.locator('#goldgraph .ylabel').allTextContents();
    check(ys.length >= 3 && ys.every(t => /\dg$/.test(t)), 'gold amounts up the side: ' + ys.join(', '));
    const xs = await page.locator('#goldgraph .xlabel').allTextContents();
    check(xs.length >= 3, 'days along the bottom: ' + xs.join(', '));
    check(await page.locator('#goldgraph .grid').count() >= 3, 'with lines across');
    check(await page.locator('#goldgraph .hi').count() === 1 && await page.locator('#goldgraph .lo').count() === 1, 'the high and low are marked');
    check(await page.locator('#goldrange button').count() === 3, 'three ranges to pick from');
    await page.click('#goldrange button:has-text("24 hours")');
    check((await page.locator('#goldgraph path.line').getAttribute('data-n')) === '2', 'the last 24 hours: where it started, and now');
    check(/24 hours/i.test(await page.locator('#goldstats').textContent()), 'the change says 24 hours');
    await page.click('#goldrange button:has-text("7 days")');
    check((await page.locator('#goldgraph path.line').getAttribute('data-n')) === '6', 'back to 7 days');
    const fits = await page.evaluate(() => { const r = document.getElementById('goldgraph').getBoundingClientRect(); return r.height > 120 && r.bottom <= innerHeight; });
    check(fits, 'the graph has room and fits');
    if (shots) await page.screenshot({ path: path.join(shots, 'mini-gold-800x480.png') });

    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ page: 3 }));
    check(await page.locator('#map').isVisible() && /waiting/i.test(await page.locator('#map').textContent()), 'page 3 before a picture: waiting');
    const dot = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    await page.evaluate(src => window.MiniPage.receive({ type: 'map', src }), dot);
    check((await page.locator('#mapimg').getAttribute('src')) === dot && await page.locator('#mapimg').isVisible(), 'the minimap picture shows');
    check((await page.locator('#title').textContent()) === 'Minimap', 'the title says Minimap');
    await page.evaluate(s => window.MiniPage.receive({ type: 'state', state: s }), demoState({ page: 1 }));
    check(await page.locator('#bags').isVisible() && await page.locator('#map').isHidden(), 'back to Bags when the page changes');
    check(errors.length === 0, 'no page errors ' + errors.join('; '));
    await page.close();
  }
  await browser.close();
  console.log(fails === 0 ? 'ALL GOOD' : fails + ' FAILED');
  process.exit(fails ? 1 : 0);
})();
