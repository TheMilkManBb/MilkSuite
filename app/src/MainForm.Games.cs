using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

namespace MilkSuiteLog
{
    // The Games tab. The page runs the arcade's own files (MilkSuite_Arcade) itself; this side
    // finds them, keeps the app's copy of the arcade's saved data (high scores), and hands the
    // page WoW's saved files so the scores are shared. The page merges them and asks for WoW's
    // files to be written back only while WoW is closed: WoW reads them at the next login.
    public sealed partial class MainForm
    {
        public const string ArcadeHost = "arcade.milksuite.ui";
        readonly System.Windows.Forms.Timer gamesTimer = new System.Windows.Forms.Timer { Interval = 4000 };
        bool gamesHooked, gamesWowWasRunning;
        readonly Dictionary<string, DateTime> gamesSeen = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
        readonly Dictionary<string, string> gamesSent = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

        string ArcadeDataFile { get { return Path.Combine(dataDir, "Arcade.lua"); } }

        /// <summary>The arcade's folder: the one that came with the app, else an installed one.</summary>
        string ArcadeFolder()
        {
            var places = new List<string>();
            if (Bundle.AddOns != null) places.Add(Path.Combine(Bundle.AddOns, Updater.SecretPart));
            foreach (var a in Updater.FindAddOns(watched)) places.Add(Path.Combine(a.Path, Updater.SecretPart));
            return places.FirstOrDefault(p => File.Exists(Path.Combine(p, Updater.SecretPart + ".toc")));
        }

        static bool WowIsRunning() { return Updater.WowRunning().Length > 0; }

        static string ReadText(string file)
        {
            try { return File.Exists(file) ? File.ReadAllText(file, Encoding.UTF8) : null; } catch { return null; }
        }

        /// <summary>Every account's MilkSuite.lua that exists, as { key, text } for the page.</summary>
        List<Dictionary<string, object>> GamesWowFiles()
        {
            var list = new List<Dictionary<string, object>>();
            foreach (var w in watched)
            {
                string text = ReadText(w.File);
                if (text == null) continue;
                gamesSent[w.File] = text;
                try { gamesSeen[w.File] = File.GetLastWriteTimeUtc(w.File); } catch { }
                list.Add(new Dictionary<string, object> { { "key", w.File }, { "text", text } });
            }
            return list;
        }

        /// <summary>The character played last (its saved files are newest): name and realm.</summary>
        void LastCharacter(out string name, out string realm)
        {
            name = "You"; realm = "";
            DateTime best = DateTime.MinValue;
            foreach (var w in watched)
            {
                try
                {
                    var account = Directory.GetParent(w.Folder);
                    foreach (var r in account.GetDirectories())
                    {
                        if (r.Name.Equals("SavedVariables", StringComparison.OrdinalIgnoreCase)) continue;
                        foreach (var c in r.GetDirectories())
                        {
                            var sv = new DirectoryInfo(Path.Combine(c.FullName, "SavedVariables"));
                            if (!sv.Exists) continue;
                            var t = sv.GetFiles().Select(f => f.LastWriteTimeUtc).DefaultIfEmpty(sv.LastWriteTimeUtc).Max();
                            if (t > best) { best = t; name = c.Name; realm = r.Name; }
                        }
                    }
                }
                catch { }
            }
        }

        void GamesOpen()
        {
            if (web == null) return;
            string folder = ArcadeFolder();
            if (folder == null)
            {
                WebPost("games", new { error = "The arcade's files weren't found. Keep the AddOns folder next to MilkSuiteLog.exe, or install MilkSuite in WoW." });
                return;
            }
            web.ServeFolder(ArcadeHost, folder);
            string name, realm;
            LastCharacter(out name, out realm);
            if (!string.IsNullOrEmpty(settings.GamesName)) { name = settings.GamesName; realm = settings.GamesRealm ?? ""; }
            gamesWowWasRunning = WowIsRunning();
            WebPost("games", new Dictionary<string, object> {
                { "base", "https://" + ArcadeHost + "/" },
                { "app", ReadText(ArcadeDataFile) ?? "" },
                { "files", GamesWowFiles() },
                { "wowRunning", gamesWowWasRunning },
                { "name", name }, { "realm", realm },
            });
            if (!gamesHooked) { gamesHooked = true; gamesTimer.Tick += (s, e) => GamesCheckWow(); }
            gamesTimer.Start();
        }

        // WoW started or stopped, or wrote its files (at logout): give the page the new copies
        void GamesCheckWow()
        {
            if (web == null) return;
            bool running = WowIsRunning();
            bool changed = running != gamesWowWasRunning;
            foreach (var w in watched)
            {
                try
                {
                    if (!File.Exists(w.File)) continue;
                    DateTime t = File.GetLastWriteTimeUtc(w.File), seen;
                    if (!gamesSeen.TryGetValue(w.File, out seen) || seen != t) changed = true;
                }
                catch { }
            }
            gamesWowWasRunning = running;
            if (changed) WebPost("gamesWow", new Dictionary<string, object> { { "files", GamesWowFiles() }, { "running", running } });
        }

        // the app's own copy of the arcade's data, written whole each time (never half a file)
        void GamesSave(string text)
        {
            if (string.IsNullOrEmpty(text) || !text.StartsWith("MilkSuite_ArcadeDB = ") || text.Length > 4 * 1024 * 1024) return;
            try
            {
                Directory.CreateDirectory(dataDir);
                WriteWhole(ArcadeDataFile, text);
            }
            catch (Exception ex) { SetStatus("Couldn't save the arcade's scores: " + ex.Message); }
        }

        static void WriteWhole(string file, string text)
        {
            string tmp = file + ".new";
            File.WriteAllText(tmp, text, new UTF8Encoding(false));
            if (File.Exists(file)) File.Replace(tmp, file, null);
            else File.Move(tmp, file);
        }

        // Scores into WoW's files. Only while WoW is closed (WoW writes over them at logout), only to
        // the account files we read, only if nobody changed them since, and after a data backup.
        void GamesWrite(List<string> keys, List<string> texts)
        {
            if (keys.Count != texts.Count || keys.Count == 0) return;
            if (WowIsRunning()) { SetStatus("Arcade scores will go into WoW once WoW is closed."); return; }
            int done = 0;
            for (int i = 0; i < keys.Count; i++)
            {
                var w = watched.FirstOrDefault(x => x.File.Equals(keys[i], StringComparison.OrdinalIgnoreCase));
                string sent;
                if (w == null || !gamesSent.TryGetValue(w.File, out sent)) continue;
                string now = ReadText(w.File);
                if (now == null || now != sent) continue;          // changed since the page saw it: it gets the new copy next
                if (!texts[i].Contains("MilkSuite_ArcadeDB = ")) continue;
                var b = DataBackup.Snapshot(dataBackupDir, w, true, "before arcade scores from the app");
                if (b.Error != null) { SetStatus("Didn't add arcade scores to WoW: the backup failed (" + b.Error + ")."); continue; }
                try
                {
                    WriteWhole(w.File, texts[i]);
                    gamesSent[w.File] = texts[i];
                    gamesSeen[w.File] = File.GetLastWriteTimeUtc(w.File);
                    done++;
                }
                catch (Exception ex) { SetStatus("Couldn't add arcade scores to WoW: " + ex.Message); }
            }
            if (done > 0) SetStatus("Arcade scores added to WoW: you'll see them at your next login.");
        }

        void GamesName(string full)
        {
            full = (full ?? "").Trim();
            int dash = full.IndexOf('-');
            settings.GamesName = dash < 0 ? full : full.Substring(0, dash).Trim();
            settings.GamesRealm = dash < 0 ? "" : full.Substring(dash + 1).Trim();
            if (settings.GamesName.Length == 0) { settings.GamesName = null; settings.GamesRealm = null; }
            settings.Save(settingsFile);
        }
    }
}
