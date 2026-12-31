// The settings panel VSD Craft shows for a key button or a Game key button (propertyInspector/*/index.html),
// in a real browser with a stand-in for VSD Craft's connection. Needs Playwright.
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');
let chromium;
try { ({ chromium } = require('playwright')); } catch { chromium = null; }
const PI = path.join(__dirname, '..', 'com.milksuite.streamdock.milksuite.sdPlugin', 'propertyInspector');

async function open(browser, which, action, settings) {
    const page = await browser.newPage();
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.addInitScript(() => {
        window.sent = [];
        window.WebSocket = class { constructor() { window.lastWs = this; setTimeout(() => this.onopen && this.onopen(), 0); } send(d) { window.sent.push(JSON.parse(d)); } };
    });
    await page.goto('file://' + path.join(PI, which, 'index.html'));
    await page.evaluate(([action, settings]) => window.connectElgatoStreamDeckSocket(1234, 'PIUUID', 'registerPropertyInspector',
        JSON.stringify({ application: { language: 'en' } }), JSON.stringify({ action, context: 'CTX', payload: { settings } })), [action, settings]);
    await page.waitForTimeout(50);
    const saved = () => page.evaluate(() => window.sent.filter(m => m.event === 'setSettings').map(m => m.payload));
    return { page, errors, saved };
}

test('the settings panels', { skip: !chromium }, async (t) => {
    const browser = await chromium.launch();
    t.after(() => browser.close());

    await t.test('a key button: press your WoW key in the box', async () => {
        const { page, errors, saved } = await open(browser, 'key', 'com.milksuite.streamdock.milksuite.character', {});
        const sent = await page.evaluate(() => window.sent);
        assert.ok(sent.some(m => m.event === 'registerPropertyInspector' && m.uuid === 'PIUUID'), 'registers');
        assert.match(await page.textContent('#note'), /Ctrl\+Shift\+F2/, 'empty: says it uses MilkSuite\'s own key');
        await page.click('#record');
        await page.keyboard.down('Shift'); await page.keyboard.press('KeyC'); await page.keyboard.up('Shift');
        assert.strictEqual(await page.inputValue('#record'), 'Shift+C');
        assert.deepStrictEqual((await saved()).pop(), { key: 'Shift+C' });
        assert.match(await page.textContent('#note'), /Shift\+C/);
        await page.fill('#typed', 'ALT-F4');
        await page.dispatchEvent('#typed', 'change');
        assert.match(await page.textContent('#note'), /closes WoW/, 'a refused key says why');
        assert.notDeepStrictEqual((await saved()).pop(), { key: 'ALT-F4' }, 'and isn\'t saved');
        await page.fill('#typed', 'CTRL-SHIFT-X');
        await page.dispatchEvent('#typed', 'change');
        assert.deepStrictEqual((await saved()).pop(), { key: 'Ctrl+Shift+X' }, 'typed as WoW writes it');
        await page.click('#clear');
        assert.deepStrictEqual((await saved()).pop(), { key: '' }, 'Clear goes back to MilkSuite\'s own key');
        assert.deepStrictEqual(errors, []);
    });

    await t.test('it shows a key set before', async () => {
        const { page } = await open(browser, 'key', 'com.milksuite.streamdock.milksuite.hearth', { key: 'Shift+H' });
        assert.strictEqual(await page.inputValue('#record'), 'Shift+H');
    });

    await t.test('a Game key button: key, name and icon', async () => {
        const { page, errors, saved } = await open(browser, 'gamekey', 'com.milksuite.streamdock.milksuite.gamekey', {});
        assert.match(await page.textContent('#note'), /Set a key/);
        await page.click('#record');
        await page.keyboard.press('KeyM');
        await page.fill('#label', 'Mount');
        await page.dispatchEvent('#label', 'input');
        await page.selectOption('#icon', 'ability_mount_ridinghorse');
        const last = (await saved()).pop();
        assert.deepStrictEqual(last, { key: 'M', label: 'Mount', icon: 'ability_mount_ridinghorse' });
        await page.selectOption('#icon', '');
        await page.fill('#iconName', 'spell_nature_swiftness');
        await page.dispatchEvent('#iconName', 'change');
        assert.strictEqual((await saved()).pop().icon, 'spell_nature_swiftness', 'any game icon by name');
        await page.fill('#iconName', '../x');
        await page.dispatchEvent('#iconName', 'change');
        assert.strictEqual((await saved()).pop().icon, 'spell_nature_swiftness', 'an odd icon name isn\'t saved');
        assert.deepStrictEqual(errors, []);
    });

    await t.test('a Game key button: a key bound in WoW fills in its name and icon', async () => {
        const { page, errors, saved } = await open(browser, 'gamekey', 'com.milksuite.streamdock.milksuite.gamekey', {});
        const sent = await page.evaluate(() => window.sent);
        assert.ok(sent.some(m => m.event === 'sendToPlugin' && m.payload && m.payload.want === 'binds'), 'asks the plugin for your WoW key bindings');
        await page.evaluate(() => window.lastWs.onmessage({ data: JSON.stringify({ event: 'sendToPropertyInspector', payload: { at: 1767100000, binds: {
            'Shift+M': { label: 'Swift Brown Horse', icon: 'ability_mount_ridinghorse' }, 'F': { label: 'Pull', icon: null },
            '3': { label: 'Fireball', icon: 'spell_fire_flamebolt' } } } }) }));
        await page.click('#record');
        await page.keyboard.down('Shift'); await page.keyboard.press('KeyM'); await page.keyboard.up('Shift');
        let last = (await saved()).pop();
        assert.strictEqual(last.key, 'Shift+M');
        assert.strictEqual(last.label, 'Swift Brown Ho', 'the name of what\'s on that key, cut to fit the button: ' + last.label);
        assert.strictEqual(last.icon, 'ability_mount_ridinghorse', 'and its icon');
        assert.strictEqual(await page.inputValue('#label'), 'Swift Brown Ho');
        assert.match(await page.textContent('#note'), /from your WoW key bindings/i, 'says where it came from');
        await page.click('#record'); await page.keyboard.press('Digit3');
        last = (await saved()).pop();
        assert.ok(last.label === 'Fireball' && last.icon === 'spell_fire_flamebolt', 'picking another bound key fills in again');
        await page.fill('#label', 'Nuke'); await page.dispatchEvent('#label', 'input');
        await page.click('#record'); await page.keyboard.press('KeyF');
        last = (await saved()).pop();
        assert.strictEqual(last.label, 'Nuke', 'a name you typed yourself is kept');
        assert.strictEqual(last.icon, 'spell_fire_flamebolt', 'no icon known for that key: the icon stays');
        await page.click('#record'); await page.keyboard.press('KeyZ');
        assert.strictEqual((await saved()).pop().label, 'Nuke', 'a key not bound in WoW changes nothing else');
        assert.deepStrictEqual(errors, []);
    });

    await t.test('a Game key button set up before the bindings arrived fills in when they do', async () => {
        const { page, errors, saved } = await open(browser, 'gamekey', 'com.milksuite.streamdock.milksuite.gamekey', { key: 'Q' });
        await page.evaluate(() => window.lastWs.onmessage({ data: JSON.stringify({ event: 'sendToPropertyInspector', payload: { binds: {
            'Q': { label: 'Blood Fury', icon: 'racial_orc_berserkerstrength' } } } }) }));
        const last = (await saved()).pop();
        assert.ok(last && last.key === 'Q' && last.label === 'Blood Fury' && last.icon === 'racial_orc_berserkerstrength', 'Q fills in as Blood Fury: ' + JSON.stringify(last));
        assert.deepStrictEqual(errors, []);
        const kept = await open(browser, 'gamekey', 'com.milksuite.streamdock.milksuite.gamekey', { key: 'Q', label: 'Rage', icon: 'inv_sword_04' });
        await kept.page.evaluate(() => window.lastWs.onmessage({ data: JSON.stringify({ event: 'sendToPropertyInspector', payload: { binds: {
            'Q': { label: 'Blood Fury', icon: 'racial_orc_berserkerstrength' } } } }) }));
        assert.strictEqual((await kept.saved()).length, 0, 'but one you named yourself is left alone');
    });

    await t.test('a Game key button: no bindings known yet says how to get them', async () => {
        const { page } = await open(browser, 'gamekey', 'com.milksuite.streamdock.milksuite.gamekey', {});
        await page.evaluate(() => window.lastWs.onmessage({ data: JSON.stringify({ event: 'sendToPropertyInspector', payload: { binds: null } }) }));
        assert.match(await page.textContent('#binds'), /\/reload/, 'tells you to /reload once');
    });

    await t.test('a MilkSuite page button: pick the part', async () => {
        const { page, errors, saved } = await open(browser, 'page', 'com.milksuite.streamdock.milksuite.page', {});
        const opts = await page.$$eval('#part option', o => o.map(x => x.textContent));
        assert.strictEqual(opts.length, 16, 'every part, and MilkTable: ' + opts.join(', '));
        assert.strictEqual(await page.inputValue('#part'), 'general', 'not chosen yet: the main MilkSuite page');
        await page.selectOption('#part', 'gold');
        assert.deepStrictEqual((await saved()).pop(), { part: 'gold' });
        assert.match(await page.textContent('#note'), /GoldTrail/, 'says what it opens');
        assert.match(await page.textContent('#note'), /Stream Dock part/i, 'and that the Stream Dock part must be on');
        const again = await open(browser, 'page', 'com.milksuite.streamdock.milksuite.page', { part: 'finder' });
        assert.strictEqual(await again.page.inputValue('#part'), 'finder', 'shows the saved choice');
        assert.deepStrictEqual(errors.concat(again.errors), []);
    });
});
