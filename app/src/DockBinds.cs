using System;
using System.Linq;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace MilkSuiteLog
{
    /// <summary>
    /// Your WoW key bindings, as the game's Stream Dock part keeps them at logout or /reload
    /// (MilkSuite_DockDB.binds), passed to the plugin in dock-binds.json so a Game key button can fill in a
    /// name and an icon: { who, at, keys: { "Shift+M": { label, icon } } }.
    /// Icons the game gave only as a number are looked up on Wowhead by spell or item.
    /// </summary>
    static class DockBinds
    {
        static readonly Regex IconName = new Regex("^[a-z0-9_]{1,60}$");

        public static Dictionary<string, object> Read(string luaText, Func<int, string> spellIcon, Func<int, string> itemIcon)
        {
            try
            {
                var vars = LuaReader.ReadFile(luaText);
                object v;
                if (!vars.TryGetValue("MilkSuite_DockDB", out v) || !(v is LuaTable)) return null;
                var b = ((LuaTable)v).Table("binds");
                var keys = b == null ? null : b.Table("keys");
                var outKeys = new Dictionary<string, object>();
                if (keys != null)
                    foreach (var kv in keys.Named)
                    {
                        try
                        {
                            var e = kv.Value as LuaTable;
                            string combo, why;
                            if (e == null || !DockKeys.Parse(kv.Key, out combo, out why) || combo == null) continue;
                            string label = (e.Str("n") ?? "").Trim();
                            string icon = (e.Str("i") ?? "").ToLowerInvariant();
                            if (!IconName.IsMatch(icon)) icon = null;
                            long s = e.Long("s"), t = e.Long("t"), f = e.Long("f");
                            if (icon == null && f > 0 && f < int.MaxValue) icon = Ok(IconFiles.Name((int)f));   // the very icon the game shows
                            if (icon == null && s > 0 && spellIcon != null) icon = Ok(spellIcon((int)s));
                            if (icon == null && t > 0 && itemIcon != null) icon = Ok(itemIcon((int)t));
                            if (label.Length == 0 && icon == null) continue;
                            outKeys[combo] = new Dictionary<string, object> { { "label", label }, { "icon", icon } };
                        }
                        catch { }   // one odd entry: skip it, keep the rest
                    }
                return new Dictionary<string, object> { { "who", b == null ? "" : b.Str("who") ?? "" }, { "at", b == null ? 0 : b.Long("at") }, { "keys", outKeys } };
            }
            catch { return null; }
        }
        /// <summary>For the app's Stream Dock page: how many bindings it read from WoW, or how to get them.</summary>
        public static string Summary(Dictionary<string, object> d)
        {
            var keys = d == null ? null : d["keys"] as Dictionary<string, object>;
            if (keys == null || keys.Count == 0)
                return "No WoW key bindings read yet. With the Stream Dock part on, /reload or log out in WoW once.";
            long at = d["at"] is long ? (long)d["at"] : 0;
            string when = at > 0 ? DateTimeOffset.FromUnixTimeSeconds(at).ToLocalTime().ToString("MMM d, h:mm tt") : "";
            return keys.Count + " key bindings read from WoW" + (when.Length > 0 ? " (saved " + when + ")" : "") + ".";
        }
        public static string LastSummary = Summary(null);

        /// <summary>The newest saved bindings among several saved files (one per WoW account), and a line for the
        /// app's page saying how many, or exactly why there are none.</summary>
        public static Dictionary<string, object> Best(IList<string> texts, Func<int, string> spellIcon, Func<int, string> itemIcon, out string summary)
        {
            string bestText = null; long bestAt = -1;
            bool any = false, unreadable = false, noDock = false, noBinds = false;
            foreach (var text in texts ?? new string[0])
            {
                any = true;
                Dictionary<string, object> vars;
                try { vars = LuaReader.ReadFile(text ?? ""); } catch { unreadable = true; continue; }
                object v;
                if (!vars.TryGetValue("MilkSuite_DockDB", out v) || !(v is LuaTable)) { noDock = true; continue; }
                var b = ((LuaTable)v).Table("binds");
                if (b == null || b.Table("keys") == null) { noBinds = true; continue; }
                long at = b.Long("at");
                if (at > bestAt) { bestAt = at; bestText = text; }
            }
            if (bestText != null)
            {
                var d = Read(bestText, spellIcon, itemIcon);
                var keys = d == null ? null : d["keys"] as Dictionary<string, object>;
                summary = keys != null && keys.Count > 0 ? Summary(d)
                    : "WoW saved your key bindings, but none are on keys the Stream Dock can press (mouse buttons and Alt+F4 can't be).";
                return d;
            }
            if (noBinds) summary = "The Stream Dock part hasn't saved your key bindings yet. In WoW, type /streamdock binds and then /reload.";
            else if (noDock) summary = "MilkSuite's saved file has no Stream Dock settings yet. In WoW, turn on the Stream Dock part (/milk dock), then /reload.";
            else if (unreadable) summary = "Couldn't read MilkSuite's saved file. Log out of WoW once so the game writes it again.";
            else if (!any) summary = "MilkSuite's saved file wasn't found. Check the WoW folder at the bottom left of the app.";
            else summary = Summary(null);
            return null;
        }

        static string Ok(string icon) { icon = (icon ?? "").ToLowerInvariant(); return IconName.IsMatch(icon) ? icon : null; }

        // ---- In the app: read the saved file again when it changes, in the background ----
        static string lastStamp = ""; static int busy;
        static readonly HttpClient http = new HttpClient { Timeout = TimeSpan.FromSeconds(8) };

        /// <summary>Writes dock-binds.json from the newest bindings among the saved files (one per WoW account),
        /// when any of them changed since last time. The page's line is set before icons are looked up.</summary>
        public static void Update(string root, IList<string> savedFiles)
        {
            try
            {
                var files = (savedFiles ?? new string[0]).Where(f => f != null && File.Exists(f)).ToList();
                string stamp = string.Join("|", files.Select(f => f + "@" + File.GetLastWriteTimeUtc(f).Ticks));
                if (stamp == lastStamp && stamp.Length > 0) return;
                if (Interlocked.Exchange(ref busy, 1) == 1) return;
                lastStamp = stamp;
                ThreadPool.QueueUserWorkItem(_ =>
                {
                    try
                    {
                        var texts = new List<string>();
                        foreach (var f in files) { try { texts.Add(File.ReadAllText(f)); } catch { texts.Add(null); } }
                        string sum;
                        if (Best(texts, null, null, out sum) == null) { LastSummary = sum; return; }
                        LastSummary = sum;
                        var cache = LoadCache(root);
                        Func<string, int, string> look = (kind, id) =>
                        {
                            string k = kind + id, icon;
                            lock (cache) if (cache.TryGetValue(k, out icon)) return icon;
                            icon = Wowhead(kind, id);
                            lock (cache) cache[k] = icon ?? "";
                            return icon;
                        };
                        var d = Best(texts, id => look("spell", id), id => look("item", id), out sum);
                        LastSummary = sum;
                        if (d == null) return;
                        SaveCache(root, cache);
                        string json = new JavaScriptSerializer().Serialize(d), file = Path.Combine(root, "dock-binds.json");
                        File.WriteAllText(file + ".tmp", json, new UTF8Encoding(false));
                        if (File.Exists(file)) File.Delete(file);
                        File.Move(file + ".tmp", file);
                    }
                    catch { }
                    finally { Interlocked.Exchange(ref busy, 0); }
                });
            }
            catch { }
        }

        static Dictionary<string, string> LoadCache(string root)
        {
            try { return new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(File.ReadAllText(Path.Combine(root, "dock-bind-icons.json"))) ?? new Dictionary<string, string>(); }
            catch { return new Dictionary<string, string>(); }
        }
        static void SaveCache(string root, Dictionary<string, string> c)
        {
            try { lock (c) File.WriteAllText(Path.Combine(root, "dock-bind-icons.json"), new JavaScriptSerializer().Serialize(c)); } catch { }
        }

        static string Wowhead(string kind, int id)
        {
            foreach (string env in new[] { "?dataEnv=4", "" })
            {
                try
                {
                    string s = http.GetStringAsync("https://nether.wowhead.com/tooltip/" + kind + "/" + id + env).Result;
                    var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(s);
                    object icon;
                    if (d.TryGetValue("icon", out icon) && icon is string && ((string)icon).Length > 0) return ((string)icon).ToLowerInvariant();
                }
                catch { }
            }
            return null;
        }
    }
}
