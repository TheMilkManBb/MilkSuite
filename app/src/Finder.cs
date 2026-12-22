using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace MilkSuiteLog
{
    /// <summary>A WTF\Account\NAME\SavedVariables folder that may hold MilkSuite.lua.</summary>
    public sealed class Watched
    {
        public string Folder;   // ...\SavedVariables
        public string Account;  // short label, e.g. "_retail_ / NAME" or "NAME"
        public string File { get { return Path.Combine(Folder, "MilkSuite.lua"); } }
        public DateTime LastWrite;
        public long LastSize = -1;
    }

    public static class Finder
    {
        /// <summary>Common WoW install places, on every fixed drive.</summary>
        public static List<string> GuessWowFolders()
        {
            var bases = new List<string>();
            foreach (var key in new[] {
                @"SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft",
                @"SOFTWARE\Blizzard Entertainment\World of Warcraft" })
            {
                try
                {
                    using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(key))
                    {
                        var p = k == null ? null : k.GetValue("InstallPath") as string;
                        if (!string.IsNullOrEmpty(p)) { bases.Add(p); var up = Directory.GetParent(p.TrimEnd('\\', '/')); if (up != null) bases.Add(up.FullName); }
                    }
                }
                catch { }
            }
            DriveInfo[] drives;
            try { drives = DriveInfo.GetDrives(); } catch { drives = new DriveInfo[0]; }
            foreach (var d in drives)
            {
                try { if (d.DriveType != DriveType.Fixed || !d.IsReady) continue; } catch { continue; }
                string r = d.RootDirectory.FullName;
                foreach (var rel in new[] {
                    "World of Warcraft", @"Program Files (x86)\World of Warcraft", @"Program Files\World of Warcraft",
                    @"Games\World of Warcraft", @"Blizzard\World of Warcraft", @"Program Files (x86)\Blizzard\World of Warcraft",
                    "WoW", @"Games\WoW" })
                    bases.Add(Path.Combine(r, rel));
            }
            return bases.Where(Directory.Exists).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }

        /// <summary>SavedVariables folders under a WoW (or WTF) folder.</summary>
        public static List<Watched> FindUnder(string root)
        {
            var found = new List<Watched>();
            Search(root, 0, found);
            return found;
        }

        static void Search(string dir, int depth, List<Watched> found)
        {
            if (depth > 5) return;
            string name = Path.GetFileName(dir.TrimEnd('\\', '/'));
            // picked a SavedVariables folder itself
            if (string.Equals(name, "SavedVariables", StringComparison.OrdinalIgnoreCase))
            {
                var acc = Directory.GetParent(dir);
                if (acc != null) found.Add(new Watched { Folder = dir, Account = Label(acc.FullName) });
                return;
            }
            if (string.Equals(name, "Account", StringComparison.OrdinalIgnoreCase) &&
                Directory.GetParent(dir) != null &&
                string.Equals(Path.GetFileName(Directory.GetParent(dir).FullName), "WTF", StringComparison.OrdinalIgnoreCase))
            {
                string[] accounts;
                try { accounts = Directory.GetDirectories(dir); } catch { return; }
                foreach (var acc in accounts)
                {
                    string sv = Path.Combine(acc, "SavedVariables");
                    if (!Directory.Exists(sv)) continue;
                    found.Add(new Watched { Folder = sv, Account = Label(acc) });
                }
                return;
            }
            string[] subs;
            try { subs = Directory.GetDirectories(dir); } catch { return; }
            foreach (var sub in subs)
            {
                string n = Path.GetFileName(sub);
                // skip big folders that never hold settings
                if (n.Equals("Data", StringComparison.OrdinalIgnoreCase) || n.Equals("Interface", StringComparison.OrdinalIgnoreCase) ||
                    n.Equals("Logs", StringComparison.OrdinalIgnoreCase) || n.Equals("Cache", StringComparison.OrdinalIgnoreCase) ||
                    n.Equals("Screenshots", StringComparison.OrdinalIgnoreCase) || n.Equals("Errors", StringComparison.OrdinalIgnoreCase) ||
                    n.StartsWith("$")) continue;
                if (depth == 0 || n.StartsWith("_") || n.Equals("WTF", StringComparison.OrdinalIgnoreCase) ||
                    n.Equals("Account", StringComparison.OrdinalIgnoreCase) || n.IndexOf("warcraft", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    n.IndexOf("wow", StringComparison.OrdinalIgnoreCase) >= 0 || depth < 2)
                    Search(sub, depth + 1, found);
            }
        }

        // "...\_retail_\WTF\Account\NAME" -> "_retail_ / NAME"
        static string Label(string accountDir)
        {
            string acc = Path.GetFileName(accountDir);
            try
            {
                var wtf = Directory.GetParent(Directory.GetParent(accountDir).FullName);
                var flavor = wtf == null ? null : wtf.Parent;
                if (flavor != null && flavor.Name.StartsWith("_")) return flavor.Name + " / " + acc;
            }
            catch { }
            return acc;
        }

        public static List<Watched> FindAll(IEnumerable<string> extraRoots)
        {
            var all = new List<Watched>();
            foreach (var root in GuessWowFolders().Concat(extraRoots ?? new string[0]))
            {
                if (!Directory.Exists(root)) continue;
                foreach (var w in FindUnder(root))
                    if (!all.Any(x => string.Equals(x.Folder, w.Folder, StringComparison.OrdinalIgnoreCase))) all.Add(w);
            }
            return all;
        }
    }
}
