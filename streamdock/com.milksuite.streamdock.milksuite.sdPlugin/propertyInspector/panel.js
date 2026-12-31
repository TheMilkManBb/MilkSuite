// The settings panel for MilkSuite's key buttons, Game key buttons and MilkSuite page buttons in VSD Craft.
// VSD Craft opens this page and calls connectElgatoStreamDeckSocket; settings are saved with setSettings
// and reach the plugin as didReceiveSettings. Keys are checked with keys.js, as the plugin and app check them.
(function () {
    const K = window.MilkKeys;
    const OWN = { hearth: 1, character: 2, interact: 3, map: 4, allbags: 5, screenshot: 6 };
    let ws = null, uuid = '', kind = '', settings = {};
    const $ = id => document.getElementById(id);

    function save() { if (ws) ws.send(JSON.stringify({ event: 'setSettings', context: uuid, payload: settings })); }

    function note(text, bad) { const n = $('note'); n.textContent = text; n.className = bad ? 'bad' : ''; }
    function explain(typed) {
        const raw = typed !== undefined ? typed : settings.key;
        if (!raw) return note(OWN[kind] ? 'Empty: this button uses MilkSuite\'s own key, Ctrl+Shift+F' + OWN[kind] + ', which the Stream Dock part sets up in WoW.'
            : 'Set a key: click the box above and press the key you use for this in WoW.', false);
        const r = K.parse(raw);
        if (!r.ok) return note(r.why, true);
        note('Pressing this button presses ' + r.combo + ' in WoW (only while WoW is the window in front).', false);
    }
    function setKey(raw) {
        const r = K.parse(raw);
        if (raw && !r.ok) { explain(raw); return; }        // refused: say why, keep what was saved
        settings.key = raw ? r.combo : '';
        $('record').value = settings.key;
        $('typed').value = '';
        save(); explain();
    }

    function showPart() {
        const p = K.part(settings.part);
        $('part').value = p.part;
        note('Opens ' + p.title + (p.part === 'general' ? '\'s main page' : '\'s page') + ' in WoW (only while WoW is the window in front), by pressing ' + p.combo +
            ', a spare key the Stream Dock part sets up in WoW. The Stream Dock part must be on (/milk dock).', false);
    }

    function show() {
        if ($('part')) return showPart();
        $('record').value = settings.key || '';
        if ($('label')) $('label').value = settings.label || '';
        if ($('icon')) {
            const known = K.ICONS.some(([n]) => n === settings.icon);
            $('icon').value = known ? settings.icon : (settings.icon ? '' : 'inv_misc_questionmark');
            $('iconName').value = known ? '' : (settings.icon || '');
        }
        explain();
    }

    function wire() {
        if ($('part')) {
            const sel = $('part');
            for (const p of K.PARTS) { const o = document.createElement('option'); o.value = p.part; o.textContent = p.title; sel.appendChild(o); }
            sel.addEventListener('change', () => { settings.part = sel.value; save(); showPart(); });
            return;
        }
        const rec = $('record');
        rec.addEventListener('keydown', e => {
            e.preventDefault();
            const text = K.fromEvent(e);
            if (!text) { rec.value = [e.ctrlKey && 'Ctrl', e.shiftKey && 'Shift', e.altKey && 'Alt'].filter(Boolean).join('+') + '+...'; return; }
            setKey(text);
        });
        rec.addEventListener('blur', () => { rec.value = settings.key || ''; });
        $('typed').addEventListener('change', () => setKey($('typed').value.trim()));
        $('clear').addEventListener('click', () => setKey(''));
        if ($('label')) {
            $('label').addEventListener('input', () => { settings.label = K.cleanLabel($('label').value); save(); });
            const sel = $('icon');
            for (const [name, title] of K.ICONS) { const o = document.createElement('option'); o.value = name; o.textContent = title; sel.appendChild(o); }
            const other = document.createElement('option'); other.value = ''; other.textContent = 'Another icon (type its name below)'; sel.appendChild(other);
            sel.addEventListener('change', () => { if (sel.value) { settings.icon = sel.value; $('iconName').value = ''; save(); } });
            $('iconName').addEventListener('change', () => {
                const v = $('iconName').value.trim().toLowerCase();
                if (K.iconOk(v)) { settings.icon = v; $('icon').value = ''; save(); }
            });
        }
    }

    window.connectElgatoStreamDeckSocket = function (port, inUuid, registerEvent, app, actionInfo) {
        uuid = inUuid;
        let info = {};
        try { info = JSON.parse(actionInfo); } catch { }
        kind = String(info.action || '').split('.').pop();
        settings = Object.assign({}, (info.payload && info.payload.settings) || {});
        ws = new WebSocket('ws://127.0.0.1:' + port);
        ws.onopen = () => ws.send(JSON.stringify({ event: registerEvent, uuid }));
        ws.onmessage = e => {
            let m; try { m = JSON.parse(e.data); } catch { return; }
            if (m.event === 'didReceiveSettings' && m.payload) { settings = Object.assign({}, m.payload.settings || {}); show(); }
        };
        show();
    };
    // Older VSD Craft versions use this name.
    window.connectSocket = window.connectElgatoStreamDeckSocket;
    document.addEventListener('DOMContentLoaded', wire);
})();
