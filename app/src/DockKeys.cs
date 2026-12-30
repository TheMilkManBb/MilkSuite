using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace MilkSuiteLog
{
    /// <summary>
    /// Key combinations the player sets on a Stream Dock button ("Shift+M", WoW's "SHIFT-M"), read exactly as
    /// the plugin's propertyInspector/keys.js reads them (both are checked on dev/fixtures/key_cases.txt).
    /// The app checks again before pressing: Alt+F4, the Windows key and Windows' own shortcuts are refused.
    /// </summary>
    static class DockKeys
    {
        public struct Key { public byte Vk; public bool Extended; }

        static readonly Dictionary<string, string> Mods = new Dictionary<string, string> { { "ctrl", "Ctrl" }, { "control", "Ctrl" }, { "shift", "Shift" }, { "alt", "Alt" } };
        static readonly string[] Win = { "win", "windows", "meta", "cmd", "super", "lwin", "rwin" };
        static readonly Dictionary<string, string> Named = new Dictionary<string, string> {
            { "space", "Space" }, { "tab", "Tab" }, { "enter", "Enter" }, { "return", "Enter" }, { "escape", "Escape" }, { "esc", "Escape" },
            { "backspace", "Backspace" }, { "up", "Up" }, { "down", "Down" }, { "left", "Left" }, { "right", "Right" },
            { "home", "Home" }, { "end", "End" }, { "pageup", "PageUp" }, { "pagedown", "PageDown" }, { "insert", "Insert" }, { "delete", "Delete" }, { "del", "Delete" },
            { "numpadplus", "NumpadPlus" }, { "numpadminus", "NumpadMinus" }, { "numpadmultiply", "NumpadMultiply" }, { "numpaddivide", "NumpadDivide" }, { "numpaddecimal", "NumpadDecimal" } };
        const string Punct = "`-=[]\\;',./";

        static string KeyName(string t)
        {
            string l = t.ToLowerInvariant();
            if (Regex.IsMatch(l, "^[a-z0-9]$")) return l.ToUpperInvariant();
            if (t.Length == 1 && Punct.IndexOf(t[0]) >= 0) return t;
            var m = Regex.Match(l, "^f([1-9]|1[0-9]|2[0-4])$");
            if (m.Success) return "F" + m.Groups[1].Value;
            m = Regex.Match(l, "^numpad([0-9])$");
            if (m.Success) return "Numpad" + m.Groups[1].Value;
            string n;
            return Named.TryGetValue(l, out n) ? n : null;
        }

        public static bool Parse(string text, out string combo, out string why)
        {
            combo = ""; why = "";
            string t = (text ?? "").Trim();
            if (t.Length == 0) { why = "empty: no key set"; return false; }
            bool ctrl = false, shift = false, alt = false;
            for (;;)
            {
                var m = Regex.Match(t, @"^([a-zA-Z]+)\s*[+-]\s*");
                if (!m.Success || (t.Length == m.Length && !Regex.IsMatch(t, @"[+-]\s*$"))) break;
                string word = m.Groups[1].Value.ToLowerInvariant();
                if (Win.Contains(word)) { why = "The Windows key can't be used."; return false; }
                string mod;
                if (!Mods.TryGetValue(word, out mod)) break;
                if (mod == "Ctrl") ctrl = true; else if (mod == "Shift") shift = true; else alt = true;
                t = t.Substring(m.Length);
            }
            t = t.Trim();
            string lower = t.ToLowerInvariant();
            if (Win.Contains(lower)) { why = "The Windows key can't be used."; return false; }
            if (Mods.ContainsKey(lower) || t.Length == 0) { why = "Add a key to go with Ctrl, Shift or Alt."; return false; }
            if (Regex.IsMatch(lower, @"^(button\d+|mouse\w*)$")) { why = "Mouse buttons can't be pressed from the Stream Dock."; return false; }
            string key = KeyName(t);
            if (key == null) { why = "Unknown key: I don't know the key \"" + t + "\"."; return false; }
            if (alt && key == "F4") { why = "Alt+F4 closes WoW, so it can't be used."; return false; }
            if ((ctrl && alt && key == "Delete") || (alt && (key == "Tab" || key == "Escape" || key == "Space")) || (ctrl && key == "Escape"))
            { why = "That key is used by Windows, so it can't be used."; return false; }
            var parts = new List<string>();
            if (ctrl) parts.Add("Ctrl"); if (shift) parts.Add("Shift"); if (alt) parts.Add("Alt");
            parts.Add(key);
            combo = string.Join("+", parts);
            return true;
        }

        static readonly Dictionary<string, byte> Vks = new Dictionary<string, byte> {
            { "Space", 0x20 }, { "Tab", 0x09 }, { "Enter", 0x0D }, { "Escape", 0x1B }, { "Backspace", 0x08 },
            { "Left", 0x25 }, { "Up", 0x26 }, { "Right", 0x27 }, { "Down", 0x28 }, { "Home", 0x24 }, { "End", 0x23 },
            { "PageUp", 0x21 }, { "PageDown", 0x22 }, { "Insert", 0x2D }, { "Delete", 0x2E },
            { "NumpadMultiply", 0x6A }, { "NumpadPlus", 0x6B }, { "NumpadMinus", 0x6D }, { "NumpadDecimal", 0x6E }, { "NumpadDivide", 0x6F },
            { ";", 0xBA }, { "=", 0xBB }, { ",", 0xBC }, { "-", 0xBD }, { ".", 0xBE }, { "/", 0xBF }, { "`", 0xC0 },
            { "[", 0xDB }, { "\\", 0xDC }, { "]", 0xDD }, { "'", 0xDE } };
        static readonly HashSet<string> Extended = new HashSet<string> { "Left", "Up", "Right", "Down", "Home", "End", "PageUp", "PageDown", "Insert", "Delete", "NumpadDivide" };

        /// <summary>The keys to hold, in order, for a combination; null if it's refused or unknown.</summary>
        public static Key[] Keys(string text)
        {
            string combo, why;
            if (!Parse(text, out combo, out why)) return null;
            var list = new List<Key>();
            var parts = combo.Split('+').ToList();
            string key = parts.Last();
            if (combo.StartsWith("Ctrl+") ) list.Add(new Key { Vk = 0x11 });
            if (combo.Contains("Shift+")) list.Add(new Key { Vk = 0x10 });
            if (combo.Contains("Alt+")) list.Add(new Key { Vk = 0x12 });
            byte vk;
            if (key.Length == 1 && char.IsLetterOrDigit(key[0])) vk = (byte)key[0];
            else if (key.StartsWith("F") && key.Length > 1 && char.IsDigit(key[1])) vk = (byte)(0x70 + int.Parse(key.Substring(1)) - 1);
            else if (key.StartsWith("Numpad") && key.Length == 7) vk = (byte)(0x60 + (key[6] - '0'));
            else if (!Vks.TryGetValue(key, out vk)) return null;
            list.Add(new Key { Vk = vk, Extended = Extended.Contains(key) });
            return list.ToArray();
        }

        /// <summary>FNV-1a, for picture names the plugin works out too.</summary>
        public static string Hash(string s)
        {
            uint h = 0x811c9dc5;
            foreach (byte b in Encoding.UTF8.GetBytes(s ?? "")) { h ^= b; h = unchecked(h * 0x01000193); }
            return h.ToString("x8");
        }
    }
}
