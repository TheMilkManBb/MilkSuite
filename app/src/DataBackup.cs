using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>What one backup holds.</summary>
    public sealed class DataSnapshot
    {
        public string Dir;          // ...\Data backups\<account>\<yyyy-MM-dd HHmmss>
        public DateTime When;
        public string Note;         // "", "before restore", "manual"
        public bool Keep;           // the copy from before data shrank: never pruned
        public override string ToString()
        {
            return When.ToString("yyyy-MM-dd  HH:mm:ss") + (string.IsNullOrEmpty(Note) ? "" : "   (" + Note + ")") + (Keep ? "   [kept: before data shrank]" : "");
        }
    }

    public sealed class BackupResult
    {
        public DataSnapshot Saved;          // null if nothing changed
        public List<string> Shrank = new List<string>();
        public string Error;
    }

    /// <summary>
    /// Copies of MilkSuite's saved-data files (the account's MilkSuite.lua and each
    /// character's MilkSuite.lua) every time WoW writes them, so history can
    /// always be put back. Keeps the last 20 copies, one a day for 30 days, and
    /// every copy taken just before a big drop in records.
    /// </summary>
    public static class DataBackup
    {
        public const int KeepLast = 20, KeepDays = 30;
        const int ShrinkMin = 20;          // same thresholds as the in-game guard
        const double ShrinkDrop = 0.5;
        const string AccountDir = "_Account";

        // ------------------------------------------------------------------
        // Where the files are
        // ------------------------------------------------------------------
        /// <summary>Relative name in a backup -> full path in WTF, for one account.</summary>
        public static Dictionary<string, string> LiveFiles(Watched w)
        {
            var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            map[Path.Combine(AccountDir, "MilkSuite.lua")] = w.File;
            try
            {
                // WTF\Account\NAME\<realm>\<character>\SavedVariables\MilkSuite.lua
                var account = Directory.GetParent(w.Folder);
                foreach (var realm in account.GetDirectories())
                {
                    if (realm.Name.Equals("SavedVariables", StringComparison.OrdinalIgnoreCase)) continue;
                    foreach (var ch in realm.GetDirectories())
                    {
                        string f = Path.Combine(ch.FullName, "SavedVariables", "MilkSuite.lua");
                        if (File.Exists(f)) map[Path.Combine(realm.Name, ch.Name, "MilkSuite.lua")] = f;
                    }
                }
            }
            catch { }
            return map;
        }

        public static string AccountFolder(string root, Watched w)
        {
            var safe = new string(w.Account.Select(c => Path.GetInvalidFileNameChars().Contains(c) || c == '\\' || c == '/' ? '_' : c).ToArray());
            return Path.Combine(root, safe.Trim());
        }

        public static List<DataSnapshot> List(string root, Watched w)
        {
            var list = new List<DataSnapshot>();
            string dir = AccountFolder(root, w);
            if (!Directory.Exists(dir)) return list;
            foreach (var d in Directory.GetDirectories(dir))
            {
                DateTime when;
                string name = Path.GetFileName(d);
                if (!DateTime.TryParseExact(name.Length >= 17 ? name.Substring(0, 17) : name, "yyyy-MM-dd HHmmss",
                        CultureInfo.InvariantCulture, DateTimeStyles.None, out when)) continue;
                string note = "";
                try { var n = Path.Combine(d, "note.txt"); if (File.Exists(n)) note = File.ReadAllText(n).Trim(); } catch { }
                list.Add(new DataSnapshot { Dir = d, When = when, Note = note, Keep = File.Exists(Path.Combine(d, "KEEP.txt")) });
            }
            return list.OrderByDescending(s => s.When).ThenByDescending(s => s.Dir).ToList();
        }

        // ------------------------------------------------------------------
        // Taking a copy
        // ------------------------------------------------------------------
        /// <summary>
        /// Copies the account's MilkSuite files if any changed since the last copy
        /// (or always, with force). Warns when records dropped a lot, and marks the
        /// previous copy so it's never pruned.
        /// </summary>
        public static BackupResult Snapshot(string root, Watched w, bool force = false, string note = null)
        {
            var res = new BackupResult();
            try
            {
                var live = LiveFiles(w).Where(kv => File.Exists(kv.Value)).ToDictionary(kv => kv.Key, kv => kv.Value, StringComparer.OrdinalIgnoreCase);
                if (live.Count == 0) return res;
                var bytes = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
                foreach (var kv in live) bytes[kv.Key] = ReadShared(kv.Value);

                var prev = List(root, w).FirstOrDefault();
                if (!force && prev != null && SameAs(prev, bytes)) return res;

                // counts, for the shrink check and for the restore list
                var counts = new Dictionary<string, long>();
                foreach (var kv in bytes)
                    foreach (var c in Count(Encoding.UTF8.GetString(kv.Value)))
                        counts[kv.Key.StartsWith(AccountDir) ? c.Key : c.Key + "@" + Path.GetDirectoryName(kv.Key)] = c.Value;
                if (counts.Count == 0 && bytes.Values.Any(b => b.Length > 0) && !force)
                {
                    // caught WoW halfway through writing: try again on the next change
                    res.Error = "MilkSuite.lua couldn't be read yet";
                    return res;
                }

                string dir = AccountFolder(root, w);
                string stamp = DateTime.Now.ToString("yyyy-MM-dd HHmmss", CultureInfo.InvariantCulture);
                string snap = Path.Combine(dir, stamp);
                for (int k = 2; Directory.Exists(snap); k++) snap = Path.Combine(dir, stamp + " " + k);
                Directory.CreateDirectory(snap);
                foreach (var kv in bytes)
                {
                    string dest = Path.Combine(snap, kv.Key);
                    Directory.CreateDirectory(Path.GetDirectoryName(dest));
                    File.WriteAllBytes(dest, kv.Value);
                }
                File.WriteAllLines(Path.Combine(snap, "counts.txt"), counts.OrderBy(c => c.Key).Select(c => c.Key + "=" + c.Value));
                if (!string.IsNullOrEmpty(note)) File.WriteAllText(Path.Combine(snap, "note.txt"), note);

                if (prev != null)
                {
                    var before = ReadCounts(prev.Dir);
                    foreach (var b in before)
                    {
                        long now;
                        counts.TryGetValue(b.Key, out now);
                        if (b.Value >= ShrinkMin && now < b.Value * ShrinkDrop)
                            res.Shrank.Add(Describe(b.Key) + ": " + b.Value + " -> " + now);
                    }
                    if (res.Shrank.Count > 0)
                        File.WriteAllText(Path.Combine(prev.Dir, "KEEP.txt"),
                            "Kept because the next save had less data:\r\n" + string.Join("\r\n", res.Shrank));
                }
                res.Saved = new DataSnapshot { Dir = snap, When = DateTime.Now, Note = note ?? "" };
                Prune(root, w);
            }
            catch (Exception ex) { res.Error = ex.Message; }
            return res;
        }

        static bool SameAs(DataSnapshot prev, Dictionary<string, byte[]> bytes)
        {
            foreach (var kv in bytes)
            {
                string f = Path.Combine(prev.Dir, kv.Key);
                if (!File.Exists(f)) return false;
                if (!Hash(File.ReadAllBytes(f)).SequenceEqual(Hash(kv.Value))) return false;
            }
            return true;
        }

        static byte[] Hash(byte[] b) { using (var h = SHA256.Create()) return h.ComputeHash(b); }

        static byte[] ReadShared(string file)
        {
            for (int tries = 0; ; tries++)
            {
                try
                {
                    using (var fs = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                    using (var ms = new MemoryStream()) { fs.CopyTo(ms); return ms.ToArray(); }
                }
                catch (IOException) { if (tries >= 4) throw; System.Threading.Thread.Sleep(300); }
            }
        }

        public static Dictionary<string, long> ReadCounts(string snapDir)
        {
            var d = new Dictionary<string, long>();
            try
            {
                foreach (var line in File.ReadAllLines(Path.Combine(snapDir, "counts.txt")))
                {
                    int i = line.LastIndexOf('=');
                    long n;
                    if (i > 0 && long.TryParse(line.Substring(i + 1), out n)) d[line.Substring(0, i)] = n;
                }
            }
            catch { }
            return d;
        }

        /// <summary>Last 20, the newest of each day for 30 days, and every KEEP copy.</summary>
        static void Prune(string root, Watched w)
        {
            var all = List(root, w);
            var keep = new HashSet<string>(all.Take(KeepLast).Select(s => s.Dir), StringComparer.OrdinalIgnoreCase);
            foreach (var g in all.Where(s => s.When > DateTime.Now.AddDays(-KeepDays)).GroupBy(s => s.When.Date))
                keep.Add(g.First().Dir);
            foreach (var s in all)
                if (!s.Keep && !keep.Contains(s.Dir)) { try { Directory.Delete(s.Dir, true); } catch { } }
        }

        // ------------------------------------------------------------------
        // Counting records (the same counts as Suite.DATA in the addon's Core.lua)
        // ------------------------------------------------------------------
        static readonly Dictionary<string, string> What = new Dictionary<string, string>
        {
            { "MilkSuite_ThreatDB", "Threat Callouts tank list" },
            { "MilkSuite_BufferPlayers", "Buffer's remembered players" },
            { "MilkSuite_JourneyDB", "Journey steps, deaths and icons" },
            { "MilkSuite_MemeDB", "MemeBoard triggers" },
            { "MilkSuite_GoldDB", "GoldTrail history and notes" },
            { "MilkSuite_WhatsitDB", "Whatsit recipes" },
            { "MilkSuite_FrameTuneDB", "FrameTune profiles and change history" },
            { "MilkSuite_JournalDB", "Quest Journal history" },
            { "MilkSuite_FinderDB", "Finder's item names and seen items" },
            { "MilkSuite_EmotesDB", "Emote bar's chosen emotes" },
            { "MilkSuite_ArcadeDB", "Extras high scores" },
            { "MilkSuite_ConsumablesDB", "Consumables prices" },
            { "MilkSuite_PricesDB", "Price Check's auction house prices" },
        };

        static string Describe(string key)
        {
            int at = key.IndexOf('@');
            string v = at < 0 ? key : key.Substring(0, at);
            string who = at < 0 ? "" : " (" + key.Substring(at + 1).Replace('\\', '/') + ")";
            string w;
            return (What.TryGetValue(v, out w) ? w : v) + who;
        }

        static long Keys(object t) { var x = t as LuaTable; return x == null ? 0 : x.Named.Count + x.Indexed.Count; }
        static long Len(object t) { var x = t as LuaTable; return x == null ? 0 : x.Indexed.Count; }

        /// <summary>Record counts per saved table in one MilkSuite.lua.</summary>
        public static Dictionary<string, long> Count(string luaText)
        {
            var res = new Dictionary<string, long>();
            Dictionary<string, object> vars;
            try { vars = LuaReader.ReadFile(luaText); } catch { return res; }
            object v;
            if (vars.TryGetValue("MilkSuite_ThreatDB", out v) && v is LuaTable) res["MilkSuite_ThreatDB"] = Keys(((LuaTable)v).Get("tanks"));
            if (vars.TryGetValue("MilkSuite_BufferPlayers", out v) && v is LuaTable) res["MilkSuite_BufferPlayers"] = Keys(v);
            if (vars.TryGetValue("MilkSuite_JourneyDB", out v) && v is LuaTable)
            {
                var t = (LuaTable)v;
                res["MilkSuite_JourneyDB"] = Len(t.Get("points")) + Len(t.Get("deaths")) + Len(t.Get("markers"));
            }
            if (vars.TryGetValue("MilkSuite_MemeDB", out v) && v is LuaTable) res["MilkSuite_MemeDB"] = Len(((LuaTable)v).Get("triggers"));
            if (vars.TryGetValue("MilkSuite_GoldDB", out v) && v is LuaTable)
            {
                long n = 0;
                var chars = ((LuaTable)v).Table("chars");
                if (chars != null)
                    foreach (var c in chars.Named.Values.Concat(chars.Indexed.Values).OfType<LuaTable>())
                        n += Len(c.Get("events")) + Len(c.Get("notes"));
                res["MilkSuite_GoldDB"] = n;
            }
            if (vars.TryGetValue("MilkSuite_WhatsitDB", out v) && v is LuaTable)
            {
                var t = (LuaTable)v;
                long n = Keys(t.Get("reagents")) + Keys(t.Get("recipes"));
                var known = t.Table("known");
                if (known != null) foreach (var k in known.Named.Values.Concat(known.Indexed.Values)) n += Keys(k);
                res["MilkSuite_WhatsitDB"] = n;
            }
            if (vars.TryGetValue("MilkSuite_ConsumablesDB", out v) && v is LuaTable)
            {
                long n = 0;
                var prices = ((LuaTable)v).Table("prices");
                if (prices != null) foreach (var r in prices.Named.Values.Concat(prices.Indexed.Values)) n += Keys(r);
                res["MilkSuite_ConsumablesDB"] = n;
            }
            if (vars.TryGetValue("MilkSuite_PricesDB", out v) && v is LuaTable)
            {
                long n = 0;
                var realms = ((LuaTable)v).Table("realms");
                if (realms != null) foreach (var r in realms.Named.Values.Concat(realms.Indexed.Values)) { var t = r as LuaTable; if (t != null) n += Keys(t.Get("items")); }
                res["MilkSuite_PricesDB"] = n;
            }
            if (vars.TryGetValue("MilkSuite_FrameTuneDB", out v) && v is LuaTable)
            {
                var t = (LuaTable)v;
                res["MilkSuite_FrameTuneDB"] = Keys(t.Get("profiles")) + Len(t.Get("history"));
            }
            if (vars.TryGetValue("MilkSuite_JournalDB", out v) && v is LuaTable)
            {
                long n = 0;
                var chars = ((LuaTable)v).Table("chars");
                if (chars != null)
                    foreach (var c in chars.Named.Values.Concat(chars.Indexed.Values).OfType<LuaTable>())
                        n += Len(c.Get("history"));
                res["MilkSuite_JournalDB"] = n;
            }
            if (vars.TryGetValue("MilkSuite_FinderDB", out v) && v is LuaTable)
            {
                var t = (LuaTable)v;
                res["MilkSuite_FinderDB"] = Keys(t.Get("names")) + Keys(t.Get("seen"));
            }
            if (vars.TryGetValue("MilkSuite_EmotesDB", out v) && v is LuaTable)
                res["MilkSuite_EmotesDB"] = Len(((LuaTable)v).Get("chosen"));
            if (vars.TryGetValue("MilkSuite_ArcadeDB", out v) && v is LuaTable)
            {
                long n = 0;
                var scores = ((LuaTable)v).Table("scores");
                if (scores != null)
                    foreach (var sc in scores.Named.Values.Concat(scores.Indexed.Values)) n += Len(sc);
                res["MilkSuite_ArcadeDB"] = n;
            }
            return res;
        }

        /// <summary>One line per table, for the restore list.</summary>
        public static string Summary(DataSnapshot s)
        {
            var c = ReadCounts(s.Dir);
            if (c.Count == 0) return "(no counts)";
            return string.Join(", ", c.Where(kv => kv.Value > 0).Select(kv => Describe(kv.Key) + " " + kv.Value));
        }

        // ------------------------------------------------------------------
        // Putting a copy back (WoW must be closed)
        // ------------------------------------------------------------------
        /// <summary>
        /// Saves a copy of what's there now ("before restore"), then puts the
        /// backup's files back. Files that aren't in the backup are left alone.
        /// </summary>
        public static string Restore(string root, Watched w, DataSnapshot s, out bool ok)
        {
            ok = false;
            var before = Snapshot(root, w, true, "before restore");
            if (before.Error != null) return "Didn't restore: couldn't back up the current files first (" + before.Error + ").";
            var live = LiveFiles(w);
            var acctDir = Directory.GetParent(w.Folder).FullName;
            int n = 0;
            foreach (var f in Directory.GetFiles(s.Dir, "MilkSuite.lua", SearchOption.AllDirectories))
            {
                string rel = f.Substring(s.Dir.Length).TrimStart('\\', '/');
                string dest;
                if (!live.TryGetValue(rel, out dest))
                {
                    // a character folder that has no MilkSuite.lua right now
                    var parts = rel.Split('\\', '/');
                    if (parts.Length != 3) continue;
                    dest = Path.Combine(acctDir, parts[0], parts[1], "SavedVariables", "MilkSuite.lua");
                }
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                string tmp = dest + ".restoring";
                File.Copy(f, tmp, true);
                if (File.Exists(dest)) File.Replace(tmp, dest, null); else File.Move(tmp, dest);
                n++;
            }
            ok = n > 0;
            return ok ? "Put back " + n + " file(s) from " + s.When.ToString("yyyy-MM-dd HH:mm") + ". What was there before is saved as a \"before restore\" backup."
                      : "That backup has no MilkSuite files.";
        }
    }
}
