// The Stream Dock (N4) part of the app's "Mini screen" page (plain-browser preview of app/ui/index.html).
// node dev/ui-tests/dock-settings.test.js [screenshot folder]
const { chromium } = require('playwright');
const path = require('path');
let fails = 0;
const check = (ok, what) => { console.log((ok ? 'ok:   ' : 'FAIL: ') + what); if (!ok) fails++; };

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1100, height: 900 } });
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.goto('file://' + path.resolve(__dirname, '../../app/ui/index.html'));
  await page.evaluate(() => { window.demoLog = []; });
  await page.click('#nav button[data-page="mini"]');
  check(await page.locator('#dockPanel').isVisible(), 'the Stream Dock section is on the Mini screen page');
  check(!(await page.locator('#dockOn').isChecked()), 'sharing starts off');
  await page.click('.dock-on b');
  let log = await page.evaluate(() => window.demoLog);
  check(log.some(m => m.cmd === 'dockSet' && m.on === true), 'turning it on tells the app');
  await page.click('#dockInstall');
  log = await page.evaluate(() => window.demoLog);
  check(log.some(m => m.cmd === 'dockInstall'), 'Install asks the app to install the plugin');
  await page.evaluate(() => window.onMessage({ type: 'mini', on: false, live: false, screen: '', screens: [], map: false,
    dock: { on: true, installed: true, craft: true, note: 'Installed. Restart VSD Craft to see MilkSuite in its list.' } }));
  check(await page.locator('#dockOn').isChecked(), 'shows that sharing is on');
  check(/Restart VSD Craft/.test(await page.locator('#dockStatus').textContent()), 'says what to do after installing');
  check(/Reinstall/.test(await page.locator('#dockInstall').textContent()), 'the button says Reinstall once it is installed');
  await page.evaluate(() => window.onMessage({ type: 'mini', on: false, live: false, screen: '', screens: [], map: false,
    dock: { on: false, installed: false, craft: false, note: '' } }));
  check(/VSD Craft isn't installed/.test(await page.locator('#dockStatus').textContent()), 'says when VSD Craft is not found');
  if (process.argv[2]) await page.screenshot({ path: path.join(process.argv[2], 'dock-settings.png'), fullPage: true });
  check(errors.length === 0, 'no page errors ' + errors.join('; '));
  await browser.close();
  console.log(fails === 0 ? 'ALL GOOD' : fails + ' FAILED');
  process.exit(fails ? 1 : 0);
})();
