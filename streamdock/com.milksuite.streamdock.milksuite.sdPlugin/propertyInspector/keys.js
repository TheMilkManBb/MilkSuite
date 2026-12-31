// Reads a key combination for a MilkSuite Stream Dock button ("Shift+M", WoW's "SHIFT-M", "Ctrl+-"),
// writes it one way ("Ctrl+Shift+Alt+key"), and refuses ones that would close WoW or reach Windows.
// Shared by the plugin and its settings panel; the MilkSuite Log app reads keys the same way
// (DockKeys.cs) and checks again before it presses anything.
(function (K) {
    const MODS = { ctrl: 'Ctrl', control: 'Ctrl', shift: 'Shift', alt: 'Alt' };
    const WIN = ['win', 'windows', 'meta', 'cmd', 'super', 'lwin', 'rwin'];
    const NAMED = {
        space: 'Space', tab: 'Tab', enter: 'Enter', return: 'Enter', escape: 'Escape', esc: 'Escape',
        backspace: 'Backspace', up: 'Up', down: 'Down', left: 'Left', right: 'Right',
        home: 'Home', end: 'End', pageup: 'PageUp', pagedown: 'PageDown', insert: 'Insert', delete: 'Delete', del: 'Delete',
        numpadplus: 'NumpadPlus', numpadminus: 'NumpadMinus', numpadmultiply: 'NumpadMultiply',
        numpaddivide: 'NumpadDivide', numpaddecimal: 'NumpadDecimal',
    };
    const PUNCT = '`-=[]\\;\',./';

    function keyName(t) {
        const l = t.toLowerCase();
        if (/^[a-z0-9]$/.test(l)) return l.toUpperCase();
        if (t.length === 1 && PUNCT.includes(t)) return t;
        let m = /^f([1-9]|1[0-9]|2[0-4])$/.exec(l);
        if (m) return 'F' + m[1];
        m = /^numpad([0-9])$/.exec(l);
        if (m) return 'Numpad' + m[1];
        return NAMED[l] || null;
    }

    K.parse = function (text) {
        let t = String(text == null ? '' : text).trim();
        if (!t) return { ok: false, empty: true, why: 'empty: no key set' };
        const mods = { Ctrl: false, Shift: false, Alt: false };
        for (;;) {
            const m = /^([a-z]+)\s*[+-]\s*/i.exec(t);
            if (!m || t.length === m[0].length && !/[+-]\s*$/.test(t)) break;
            const word = m[1].toLowerCase();
            if (WIN.includes(word)) return { ok: false, why: "The Windows key can't be used." };
            if (!MODS[word]) break;
            mods[MODS[word]] = true;
            t = t.slice(m[0].length);
        }
        t = t.trim();
        const lower = t.toLowerCase();
        if (WIN.includes(lower)) return { ok: false, why: "The Windows key can't be used." };
        if (MODS[lower] || t === '') return { ok: false, why: 'Add a key to go with Ctrl, Shift or Alt.' };
        if (/^(button\d+|mouse\w*)$/.test(lower)) return { ok: false, why: "Mouse buttons can't be pressed from the Stream Dock: give that action a keyboard key in WoW." };
        const key = keyName(t);
        if (!key) return { ok: false, why: 'MilkSuite doesn\'t know the key "' + t + '". Click the box and press the key instead.' };
        if (mods.Alt && key === 'F4') return { ok: false, why: 'Alt+F4 closes WoW, so it can\'t be used.' };
        if ((mods.Ctrl && mods.Alt && key === 'Delete') || (mods.Alt && ['Tab', 'Escape', 'Space'].includes(key)) || (mods.Ctrl && key === 'Escape'))
            return { ok: false, why: 'That key is used by Windows, so it can\'t be used.' };
        const combo = ['Ctrl', 'Shift', 'Alt'].filter(x => mods[x]).concat(key).join('+');
        return { ok: true, combo, ctrl: mods.Ctrl, shift: mods.Shift, alt: mods.Alt, key };
    };

    const CODES = {
        Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';', Quote: "'",
        Comma: ',', Period: '.', Slash: '/', Backquote: '`', Space: 'Space', Tab: 'Tab', Enter: 'Enter', NumpadEnter: 'Enter',
        Escape: 'Escape', Backspace: 'Backspace', ArrowUp: 'Up', ArrowDown: 'Down', ArrowLeft: 'Left', ArrowRight: 'Right',
        Home: 'Home', End: 'End', PageUp: 'PageUp', PageDown: 'PageDown', Insert: 'Insert', Delete: 'Delete',
        NumpadAdd: 'NumpadPlus', NumpadSubtract: 'NumpadMinus', NumpadMultiply: 'NumpadMultiply', NumpadDivide: 'NumpadDivide', NumpadDecimal: 'NumpadDecimal',
    };
    // A key pressed in the settings box, as text; null while only Ctrl, Shift or Alt is down.
    K.fromEvent = function (e) {
        const c = e.code || '';
        let key = CODES[c] || null, m;
        if (!key && (m = /^Key([A-Z])$/.exec(c))) key = m[1];
        if (!key && (m = /^Digit([0-9])$/.exec(c))) key = m[1];
        if (!key && (m = /^Numpad([0-9])$/.exec(c))) key = 'Numpad' + m[1];
        if (!key && /^F([1-9]|1[0-9]|2[0-4])$/.test(c)) key = c;
        if (!key) return null;
        return [e.metaKey && 'Win', e.ctrlKey && 'Ctrl', e.shiftKey && 'Shift', e.altKey && 'Alt'].filter(Boolean).concat(key).join('+');
    };

    // FNV-1a, for picture file names the app and the plugin both work out.
    K.hash = function (s) {
        let h = 0x811c9dc5;
        const b = typeof TextEncoder !== 'undefined' ? new TextEncoder().encode(s) : Buffer.from(s, 'utf8');
        for (const x of b) { h ^= x; h = Math.imul(h, 0x01000193) >>> 0; }
        return h.toString(16).padStart(8, '0');
    };

    K.ICONS = [
        ['inv_misc_questionmark', 'Question mark'], ['ability_mount_ridinghorse', 'Mount'], ['inv_potion_54', 'Potion'],
        ['inv_misc_food_15', 'Food'], ['inv_misc_bandage_15', 'Bandage'], ['spell_holy_flashheal', 'Heal'],
        ['spell_nature_lightning', 'Spell'], ['ability_warrior_charge', 'Charge'], ['inv_sword_04', 'Sword'],
        ['inv_shield_06', 'Shield'], ['inv_weapon_bow_02', 'Bow'], ['inv_scroll_03', 'Scroll'],
        ['inv_jewelry_talisman_07', 'Trinket'], ['ability_hunter_beastcall', 'Pet'],
    ];
    // MilkSuite's pages, each with the spare key the game's Stream Dock part binds to open it
    // (addons/MilkSuite_Dock/Keys.lua Keys.PARTS: same order) and the icon of its tab in the game.
    K.PARTS = [
        ['general', 'MilkSuite', 'inv_drink_milk_01'], ['threat', 'Threat', 'ability_defend'],
        ['buffer', 'Buffer', 'ability_warrior_battleshout'], ['manager', 'MilkMan-ager', 'ability_warrior_punishingblow'],
        ['journey', 'Journey', 'inv_misc_map_01'], ['meme', 'MemeBoard', 'inv_misc_drum_01'],
        ['gold', 'GoldTrail', 'inv_misc_coin_01'], ['whatsit', 'Whatsit4', 'inv_misc_note_01'],
        ['frametune', 'FrameTune', 'inv_gizmo_02'], ['bagsort', 'OneBagSort', 'inv_misc_bag_08'],
        ['journal', 'Quest Journal', 'inv_misc_book_09'], ['finder', 'Finder', 'inv_misc_spyglass_03'],
        ['emotes', 'Emote bar', 'spell_holy_silence'], ['screen', 'Mini Screen', 'inv_misc_spyglass_02'],
        ['dock', 'Stream Dock', 'inv_misc_gear_01'], ['milktable', 'MilkTable', 'inv_misc_dice_02'],
        ['consumables', 'Consumables', 'inv_potion_32'],
    ].map(([part, title, icon], i) => ({ part, title, icon, combo: i < 12 ? 'Ctrl+Shift+F' + (13 + i) : 'Shift+F' + (i + 1) }));
    K.part = name => K.PARTS.find(p => p.part === name) || K.PARTS[0];
    K.iconOk = s => /^[a-z0-9_]{1,60}$/.test(String(s || ''));
    K.cleanLabel = s => String(s || '').replace(/[|\r\n\t]/g, ' ').trim().slice(0, 14);
})(typeof module !== 'undefined' ? module.exports : (window.MilkKeys = {}));
