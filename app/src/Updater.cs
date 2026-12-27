using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.RegularExpressions;

namespace MilkSuiteLog
{
    /// <summary>One WoW install's Interface\AddOns folder.</summary>
    public sealed class AddOnsFolder
    {
        public string Path;       // ...\Interface\AddOns
        public string Label;      // "_retail_" or the WoW folder name
        public string Installed;  // MilkSuite version there, or null
        public string MilkSuite { get { return System.IO.Path.Combine(Path, "MilkSuite"); } }
        public override string ToString() { return Label + (Installed != null ? "  (MilkSuite " + Installed + ")" : "  (no MilkSuite yet)") + "   " + Path; }
    }

    public sealed class UpdateResult
    {
        public bool Ok;
        public string Message;
        public string Backup;
        public int KeptSounds, KeptImages;
        public bool KeptLibrary;
        public int KeptGoldPictures;
    }

    /// <summary>
    /// Installs MilkSuite from a .zip or folder. Your MemeBoard media
    /// (Media\MemeBoard: Sounds, Images, Library.lua) is never deleted or
    /// overwritten, and the old version is backed up first.
    /// </summary>
    public static class Updater
    {
        public const string AddonName = "MilkSuite";
        static readonly string MediaRel = System.IO.Path.Combine("Media", "MemeBoard");
        static readonly string GoldMediaRel = System.IO.Path.Combine("Media", "GoldTrail");

        // ------------------------------------------------------------------
        // Where
        // ------------------------------------------------------------------
        /// <summary>AddOns folders that belong to the SavedVariables folders the app watches.</summary>
        public static List<AddOnsFolder> FindAddOns(IEnumerable<Watched> watched)
        {
            var list = new List<AddOnsFolder>();
            foreach (var w in watched)
            {
                try
                {
                    // ...\<flavor>\WTF\Account\NAME\SavedVariables -> ...\<flavor>
                    var root = Directory.GetParent(w.Folder).Parent.Parent.Parent;
                    if (root == null) continue;
                    string addons = System.IO.Path.Combine(root.FullName, "Interface", "AddOns");
                    if (!Directory.Exists(addons)) continue;
                    if (list.Any(a => string.Equals(a.Path, addons, StringComparison.OrdinalIgnoreCase))) continue;
                    var a2 = new AddOnsFolder { Path = addons, Label = root.Name };
                    a2.Installed = VersionIn(a2.MilkSuite);
                    list.Add(a2);
                }
                catch { }
            }
            return list;
        }

        public static string VersionIn(string addonDir)
        {
            string toc = System.IO.Path.Combine(addonDir, AddonName + ".toc");
            if (!File.Exists(toc)) return null;
            try { return VersionFromToc(File.ReadAllText(toc)) ?? "?"; } catch { return "?"; }
        }

        static string VersionFromToc(string text)
        {
            var m = Regex.Match(text, @"^##\s*Version:\s*(.+?)\s*$", RegexOptions.Multiline);
            return m.Success ? m.Groups[1].Value : null;
        }

        public static string[] WowRunning()
        {
            try
            {
                return Process.GetProcesses()
                    .Select(p => { try { return p.ProcessName; } catch { return ""; } })
                    .Where(n => n.StartsWith("Wow", StringComparison.OrdinalIgnoreCase) ||
                                n.StartsWith("World of Warcraft", StringComparison.OrdinalIgnoreCase))
                    .Distinct().ToArray();
            }
            catch { return new string[0]; }
        }

        // ------------------------------------------------------------------
        // Reading the update
        // ------------------------------------------------------------------
        /// <summary>Unpacks a .zip or copies a folder into a temp folder and returns the MilkSuite folder in it.</summary>
        public static string Stage(string source, string tempRoot, out string error)
        {
            error = null;
            string stage = System.IO.Path.Combine(tempRoot, "stage-" + DateTime.Now.ToString("yyyyMMdd-HHmmss-fff"));
            Directory.CreateDirectory(stage);
            if (File.Exists(source))
            {
                if (!source.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)) { error = "That's not a .zip file."; return null; }
                try { SafeExtract(source, stage); }
                catch (Exception ex) { error = "Couldn't open the zip: " + ex.Message; return null; }
            }
            else if (Directory.Exists(source))
            {
                // the folder itself, or one that holds it
                CopyDir(source, System.IO.Path.Combine(stage, System.IO.Path.GetFileName(source.TrimEnd('\\', '/'))));
            }
            else { error = "Couldn't find " + source; return null; }

            string found = FindAddonRoot(stage);
            if (found == null)
            {
                // a zip inside the zip?
                foreach (var inner in Directory.GetFiles(stage, "*.zip", SearchOption.AllDirectories).Take(3))
                {
                    string sub = System.IO.Path.Combine(stage, "inner-" + System.IO.Path.GetFileNameWithoutExtension(inner));
                    try { SafeExtract(inner, sub); found = FindAddonRoot(sub); } catch { }
                    if (found != null) break;
                }
            }
            if (found == null) { error = "There's no MilkSuite addon in there (no MilkSuite.toc)."; return null; }
            if (!File.Exists(System.IO.Path.Combine(found, "Core.lua"))) { error = "That MilkSuite folder looks incomplete (no Core.lua)."; return null; }
            // From 1.5 MilkSuite comes as several addon folders; all of them must be there.
            var need = PartsListed(found);
            if (need.Count > 0)
            {
                string holder = System.IO.Path.GetDirectoryName(found);
                // picked just the MilkSuite folder: take its parts from beside it
                if (Directory.Exists(source) && !File.Exists(source))
                {
                    string srcParent = System.IO.Path.GetDirectoryName(System.IO.Path.GetFullPath(source).TrimEnd('\\', '/'));
                    if (System.IO.Path.GetFileName(source.TrimEnd('\\', '/')).Equals(AddonName, StringComparison.OrdinalIgnoreCase) && srcParent != null)
                        foreach (var part in need)
                        {
                            string from = System.IO.Path.Combine(srcParent, part);
                            string to = System.IO.Path.Combine(holder, part);
                            if (Directory.Exists(from) && !Directory.Exists(to)) CopyDir(from, to);
                        }
                }
                var have = PartsIn(holder);
                var missing = need.Where(p => !have.Contains(p, StringComparer.OrdinalIgnoreCase)).ToList();
                if (missing.Count > 0)
                {
                    error = "That update is missing part of MilkSuite: " + string.Join(", ", missing) +
                            ". Use the whole MilkSuite .zip (it has a MilkSuite folder and " + need.Count + " MilkSuite_ folders).";
                    return null;
                }
            }
            return found;
        }

        /// <summary>The part folders a core MilkSuite.toc says belong with it (## X-MilkSuite-Parts).</summary>
        public static List<string> PartsListed(string coreDir)
        {
            var list = new List<string>();
            try
            {
                var m = Regex.Match(File.ReadAllText(System.IO.Path.Combine(coreDir, AddonName + ".toc")),
                                    @"^##\s*X-MilkSuite-Parts:\s*(.+?)\s*$", RegexOptions.Multiline);
                if (m.Success)
                    list.AddRange(m.Groups[1].Value.Split(',').Select(x => x.Trim()).Where(x => x.Length > 0));
            }
            catch { }
            return list;
        }

        static string FindAddonRoot(string dir)
        {
            return Directory.GetFiles(dir, AddonName + ".toc", SearchOption.AllDirectories)
                .Select(System.IO.Path.GetDirectoryName)
                .OrderBy(d => d.Length).FirstOrDefault();
        }

        public static void SafeExtract(string zip, string dest)
        {
            string full = System.IO.Path.GetFullPath(dest) + System.IO.Path.DirectorySeparatorChar;
            using (var z = ZipFile.OpenRead(zip))
            {
                foreach (var e in z.Entries)
                {
                    string name = e.FullName.Replace('\\', '/');
                    if (name.StartsWith("__MACOSX/")) continue;
                    string target = System.IO.Path.GetFullPath(System.IO.Path.Combine(dest, name.Replace('/', System.IO.Path.DirectorySeparatorChar)));
                    if (!target.StartsWith(full, StringComparison.OrdinalIgnoreCase)) throw new IOException("unsafe path in zip: " + e.FullName);
                    if (name.EndsWith("/")) { Directory.CreateDirectory(target); continue; }
                    Directory.CreateDirectory(System.IO.Path.GetDirectoryName(target));
                    e.ExtractToFile(target, true);
                }
            }
        }

        public static void CopyDir(string from, string to)
        {
            Directory.CreateDirectory(to);
            foreach (var f in Directory.GetFiles(from)) File.Copy(f, System.IO.Path.Combine(to, System.IO.Path.GetFileName(f)), true);
            foreach (var d in Directory.GetDirectories(from)) CopyDir(d, System.IO.Path.Combine(to, System.IO.Path.GetFileName(d)));
        }

        public static string StagedVersion(string stagedAddon)
        {
            return VersionIn(stagedAddon) ?? "?";
        }

        // ------------------------------------------------------------------
        // Installing
        // ------------------------------------------------------------------
        /// <summary>
        /// The addon folders in a package or an AddOns folder: MilkSuite (the core)
        /// and every MilkSuite_* part next to it that has its own .toc.
        /// </summary>
        public static List<string> PartsIn(string dir)
        {
            var list = new List<string>();
            if (!Directory.Exists(dir)) return list;
            foreach (var d in Directory.GetDirectories(dir))
            {
                string name = System.IO.Path.GetFileName(d);
                bool ours = name.Equals(AddonName, StringComparison.OrdinalIgnoreCase) ||
                            name.StartsWith(AddonName + "_", StringComparison.OrdinalIgnoreCase);
                if (ours && File.Exists(System.IO.Path.Combine(d, name + ".toc"))) list.Add(name);
            }
            list.Sort(StringComparer.OrdinalIgnoreCase);
            return list;
        }

        /// <summary>The parts that come with a staged core folder (core first).</summary>
        public static List<string> StagedParts(string stagedAddon)
        {
            var parts = PartsIn(System.IO.Path.GetDirectoryName(stagedAddon));
            if (!parts.Any(p => p.Equals(AddonName, StringComparison.OrdinalIgnoreCase))) parts.Add(AddonName);
            parts.Sort((x, y) => x.Equals(AddonName, StringComparison.OrdinalIgnoreCase) ? -1 :
                                 y.Equals(AddonName, StringComparison.OrdinalIgnoreCase) ? 1 : string.Compare(x, y, StringComparison.OrdinalIgnoreCase));
            return parts;
        }

        /// <summary>The part that's only installed along with MemeBoard (it isn't listed anywhere).</summary>
        public const string SecretPart = "MilkSuite_Arcade";
        /// <summary>Separate addons that come in MilkSuite's zip and are installed with it (unless unticked on the Parts page).</summary>
        public static readonly string[] Extras = { "MilkTable" };

        /// <summary>
        /// Installs the extras that came beside a staged MilkSuite, with the same care as "Install another addon"
        /// (backed up first, put back if anything fails). Never over a newer copy; unticked ones are left as they are.
        /// </summary>
        public static List<string> InstallExtras(string stagedAddon, AddOnsFolder target, string backupDir, ICollection<string> skipped)
        {
            var lines = new List<string>();
            string holder = System.IO.Path.GetDirectoryName(stagedAddon);
            foreach (var name in Extras)
            {
                string dir = System.IO.Path.Combine(holder, name);
                if (!Directory.Exists(dir) || (skipped != null && skipped.Any(x => x.Equals(name, StringComparison.OrdinalIgnoreCase)))) continue;
                string now = OtherAddons.VersionIn(System.IO.Path.Combine(target.Path, name)), comes = OtherAddons.VersionIn(dir);
                if (Bundle.Newer(now, comes)) { lines.Add("   " + name + " " + now + " kept (newer than the " + comes + " in this download)."); continue; }
                var r = OtherAddons.Install(new OtherAddons.Found { Name = name, Dir = dir, Version = comes, Title = name }, target, backupDir);
                lines.Add("   " + r.Message);
            }
            return lines;
        }
        public const string SecretNeeds = "MilkSuite_MemeBoard";

        /// <summary>
        /// The parts to install: everything except the ones you unticked. The core
        /// always goes in. New parts in a later version go in too, until you untick them.
        /// </summary>
        public static List<string> Chosen(List<string> parts, ICollection<string> skipped)
        {
            if (skipped == null || skipped.Count == 0)
                return parts.ToList();
            Func<string, bool> skip = p => skipped.Any(s => s.Equals(p, StringComparison.OrdinalIgnoreCase));
            return parts.Where(p => p.Equals(AddonName, StringComparison.OrdinalIgnoreCase)
                                    || (p.Equals(SecretPart, StringComparison.OrdinalIgnoreCase) ? !skip(SecretNeeds) : !skip(p))).ToList();
        }

        /// <summary>A part's name and what it does, from its .toc (Title and Notes).</summary>
        public static KeyValuePair<string, string> About(string partDir)
        {
            string name = System.IO.Path.GetFileName(partDir), about = "";
            try
            {
                string toc = File.ReadAllText(System.IO.Path.Combine(partDir, name + ".toc"));
                var t = Regex.Match(toc, @"^##\s*Title:\s*(.+?)\s*$", RegexOptions.Multiline);
                var n = Regex.Match(toc, @"^##\s*X-MilkSuite-About:\s*(.+?)\s*$", RegexOptions.Multiline);   // the short line the game's All addons tab shows
                if (!n.Success) n = Regex.Match(toc, @"^##\s*Notes:\s*(.+?)\s*$", RegexOptions.Multiline);
                if (t.Success) name = Regex.Replace(t.Groups[1].Value, @"\|c[0-9a-fA-F]{8}|\|r", "").Replace("MilkSuite ", "").Trim();
                if (n.Success) about = Regex.Replace(n.Groups[1].Value, @"\s*Part of MilkSuite.*$", "").Trim();
            }
            catch { }
            return new KeyValuePair<string, string>(name, about);
        }

        /// <summary>
        /// Replaces AddOns\MilkSuite and its MilkSuite_* parts with the staged ones.
        /// Everything in the old Media\MemeBoard and Media\GoldTrail is carried over
        /// and wins over the update's copy. Parts the update no longer has are
        /// removed (they're in the backup). If anything fails, every folder is put
        /// back the way it was. Saved data (WTF) is never touched.
        /// </summary>
        public static UpdateResult Install(string stagedAddon, AddOnsFolder target, string backupDir, ICollection<string> skipped = null)
        {
            var res = new UpdateResult();
            string stamp = DateTime.Now.ToString("yyyyMMddHHmmss");
            string stagedRoot = System.IO.Path.GetDirectoryName(stagedAddon);
            var newParts = Chosen(StagedParts(stagedAddon), skipped);
            var oldParts = PartsIn(target.Path);
            var swapped = new List<KeyValuePair<string, string>>();   // live -> old
            var placed = new List<string>();                          // live folders we put in
            var fresh = new List<string>();
            try
            {
                // 1. back up what's there now (code and media, every part) in one zip
                if (oldParts.Count > 0)
                {
                    Directory.CreateDirectory(backupDir);
                    string ver = VersionIn(target.MilkSuite) ?? "unknown";
                    string stem = string.Format("MilkSuite {0} ({1}) {2}", ver, target.Label, DateTime.Now.ToString("yyyy-MM-dd HHmmss"));
                    res.Backup = System.IO.Path.Combine(backupDir, stem + ".zip");
                    for (int k = 2; File.Exists(res.Backup); k++) res.Backup = System.IO.Path.Combine(backupDir, stem + " (" + k + ").zip");
                    using (var z = ZipFile.Open(res.Backup, ZipArchiveMode.Create))
                    {
                        foreach (var part in oldParts)
                        {
                            string dir = System.IO.Path.Combine(target.Path, part);
                            foreach (var f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                                z.CreateEntryFromFile(f, part + "/" + f.Substring(dir.Length).TrimStart('\\', '/').Replace('\\', '/'), CompressionLevel.Optimal);
                        }
                    }
                }

                // 2. new copies next to the old ones
                foreach (var part in newParts)
                {
                    string f = System.IO.Path.Combine(target.Path, part + ".installing");
                    if (Directory.Exists(f)) Directory.Delete(f, true);
                    CopyDir(System.IO.Path.Combine(stagedRoot, part), f);
                    fresh.Add(f);
                }
                string live = target.MilkSuite;
                string freshCore = live + ".installing";

                // 3. carry your MemeBoard media over (yours wins)
                string oldMedia = System.IO.Path.Combine(live, MediaRel);
                string newMedia = System.IO.Path.Combine(freshCore, MediaRel);
                if (Directory.Exists(oldMedia))
                {
                    foreach (var f in Directory.GetFiles(oldMedia, "*", SearchOption.AllDirectories))
                    {
                        string rel = f.Substring(oldMedia.Length).TrimStart('\\', '/');
                        string dest = System.IO.Path.Combine(newMedia, rel);
                        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(dest));
                        File.Copy(f, dest, true);
                        string top = rel.Split('\\', '/')[0];
                        if (rel.EndsWith(".txt", StringComparison.OrdinalIgnoreCase)) continue;
                        if (top.Equals("Sounds", StringComparison.OrdinalIgnoreCase)) res.KeptSounds++;
                        else if (top.Equals("Images", StringComparison.OrdinalIgnoreCase)) res.KeptImages++;
                        else if (rel.Equals("Library.lua", StringComparison.OrdinalIgnoreCase)) res.KeptLibrary = true;
                    }
                }

                // 3b. and your GoldTrail pictures (yours wins)
                string oldGold = System.IO.Path.Combine(live, GoldMediaRel);
                string newGold = System.IO.Path.Combine(freshCore, GoldMediaRel);
                if (Directory.Exists(oldGold))
                {
                    foreach (var f in Directory.GetFiles(oldGold, "*", SearchOption.AllDirectories))
                    {
                        string rel = f.Substring(oldGold.Length).TrimStart('\\', '/');
                        string dest = System.IO.Path.Combine(newGold, rel);
                        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(dest));
                        File.Copy(f, dest, true);
                        if (!rel.EndsWith(".txt", StringComparison.OrdinalIgnoreCase)) res.KeptGoldPictures++;
                    }
                }

                // 4. move every old part aside (also ones the update dropped), then put the new ones in
                foreach (var part in oldParts.Union(newParts, StringComparer.OrdinalIgnoreCase))
                {
                    string l = System.IO.Path.Combine(target.Path, part);
                    if (!Directory.Exists(l)) continue;
                    string o = l + ".old-" + stamp;
                    Directory.Move(l, o);
                    swapped.Add(new KeyValuePair<string, string>(l, o));
                }
                foreach (var part in newParts)
                {
                    string l = System.IO.Path.Combine(target.Path, part);
                    Directory.Move(l + ".installing", l);
                    placed.Add(l);
                }
                foreach (var kv in swapped) { try { Directory.Delete(kv.Value, true); } catch { } }

                res.Ok = true;
                string nv = VersionIn(live) ?? "?";
                var removed = oldParts.Where(p => !newParts.Contains(p, StringComparer.OrdinalIgnoreCase)).ToList();
                res.Message = (target.Installed != null ? "Updated MilkSuite " + target.Installed + " to " + nv : "Installed MilkSuite " + nv) +
                              " in " + target.Label + " (" + newParts.Count + " addon folders)" +
                              (removed.Count > 0 ? "; removed: " + string.Join(", ", removed) + " (their saved data is kept)" : "") + ".";
                target.Installed = nv;
            }
            catch (Exception ex)
            {
                // put everything back the way it was
                foreach (var l in placed) { try { Directory.Delete(l, true); } catch { } }
                foreach (var kv in swapped) { try { if (!Directory.Exists(kv.Key)) Directory.Move(kv.Value, kv.Key); } catch { } }
                foreach (var f in fresh) { try { if (Directory.Exists(f)) Directory.Delete(f, true); } catch { } }
                res.Ok = false;
                res.Message = "The update didn't finish, and your MilkSuite folders weren't changed: " + ex.Message;
            }
            return res;
        }

        // ------------------------------------------------------------------
        // The old separate addons that a MilkSuite part now does the job of
        // ------------------------------------------------------------------
        /// <summary>Old addon folder, its name, and the MilkSuite part that replaced it.</summary>
        public static readonly string[][] OldStandalone = {
            new[] { "ThreatCallouts",  "Threat Callouts",   "MilkSuite_Threat" },
            new[] { "MilkMansBuffer",  "MilkMans Buffer",   "MilkSuite_Buffer" },
            new[] { "MilkMan-ager",    "MilkMan-ager",      "MilkSuite_Manager" },
            new[] { "MilkMansJourney", "MilkMan's Journey", "MilkSuite_Journey" },
            new[] { "MemeBoard",       "MemeBoard",         "MilkSuite_MemeBoard" },
            new[] { "GoldTrail",       "GoldTrail",         "MilkSuite_GoldTrail" },
            new[] { "Whatsit4",        "Whatsit4",          "MilkSuite_Whatsit" },
            new[] { "FrameTune",       "FrameTune",         "MilkSuite_FrameTune" },
            new[] { "OneBagSort",      "OneBagSort",        "MilkSuite_BagSort" },
            new[] { "MilkJournal",     "MilkJournal",       "MilkSuite_Journal" },
            new[] { "MilkArcade",      "MilkArcade",        "MilkSuite_Arcade" },
            new[] { "MilkEmotes",      "MilkEmotes",        "MilkSuite_Emotes" },
        };

        /// <summary>Old separate addons in this AddOns folder whose MilkSuite part is installed there too.</summary>
        public static List<string[]> FindOldStandalone(AddOnsFolder a)
        {
            var found = new List<string[]>();
            foreach (var o in OldStandalone)
            {
                string dir = System.IO.Path.Combine(a.Path, o[0]);
                if (!Directory.Exists(dir) || !Directory.Exists(System.IO.Path.Combine(a.Path, o[2]))) continue;
                if (Directory.GetFiles(dir, "*.toc").Length == 0) continue;   // not an addon (or already emptied)
                found.Add(o);
            }
            return found;
        }

        /// <summary>
        /// Moves the old addons into the backups folder (copied, then removed), so nothing is lost and
        /// they can be put back by hand. Their saved settings in WTF are not touched.
        /// </summary>
        public static List<string> RemoveOldStandalone(AddOnsFolder a, IEnumerable<string[]> which, string backupDir)
        {
            var lines = new List<string>();
            string keep = System.IO.Path.Combine(backupDir, "Old addons " + DateTime.Now.ToString("yyyy-MM-dd HHmmss"), Safe(a.Label));
            foreach (var o in which)
            {
                string dir = System.IO.Path.Combine(a.Path, o[0]);
                if (!Directory.Exists(dir)) continue;
                string to = System.IO.Path.Combine(keep, o[0]);
                try
                {
                    CopyDir(dir, to);
                    Directory.Delete(dir, true);
                    lines.Add("Removed " + o[1] + " from " + a.Label + " (a copy is in the backups folder).");
                }
                catch (Exception ex)
                {
                    lines.Add("Couldn't remove " + o[1] + " from " + a.Label + ": " + ex.Message);
                }
            }
            return lines;
        }

        static string Safe(string s)
        {
            foreach (var c in System.IO.Path.GetInvalidFileNameChars()) s = (s ?? "").Replace(c, '_');
            return string.IsNullOrEmpty(s) ? "AddOns" : s;
        }

        // ------------------------------------------------------------------
        // The old GoldTrail addon's pictures (AddOns\GoldTrail\Media)
        // ------------------------------------------------------------------
        public static string OldGoldTrailMedia(AddOnsFolder a)
        {
            string p = System.IO.Path.Combine(a.Path, "GoldTrail", "Media");
            return Directory.Exists(p) ? p : null;
        }

        /// <summary>Copies pictures MilkSuite doesn't have yet into Media\GoldTrail.</summary>
        public static string CopyOldGoldTrail(AddOnsFolder a, out int copied)
        {
            copied = 0;
            string from = OldGoldTrailMedia(a);
            if (from == null) return "There's no old GoldTrail folder in " + a.Label + ".";
            if (!Directory.Exists(a.MilkSuite)) return "MilkSuite isn't installed in " + a.Label + " yet.";
            string to = System.IO.Path.Combine(a.MilkSuite, GoldMediaRel);
            int skipped = 0;
            foreach (var f in Directory.GetFiles(from, "*", SearchOption.AllDirectories))
            {
                if (f.EndsWith(".txt", StringComparison.OrdinalIgnoreCase)) continue;
                string dest = System.IO.Path.Combine(to, f.Substring(from.Length).TrimStart('\\', '/'));
                if (File.Exists(dest)) { skipped++; continue; }
                Directory.CreateDirectory(System.IO.Path.GetDirectoryName(dest));
                File.Copy(f, dest);
                copied++;
            }
            return "Copied " + copied + " picture(s) from the old GoldTrail folder" +
                   (skipped > 0 ? " (" + skipped + " were already there and were left alone)" : "") +
                   ". Fully restart WoW so it sees them.";
        }

        // ------------------------------------------------------------------
        // The old MemeBoard addon's files
        // ------------------------------------------------------------------
        public static string OldMemeBoardMedia(AddOnsFolder a)
        {
            string p = System.IO.Path.Combine(a.Path, "MemeBoard", "Media");
            return Directory.Exists(p) ? p : null;
        }

        /// <summary>
        /// Copies sounds and pictures from AddOns\MemeBoard\Media that MilkSuite
        /// doesn't have yet. Library.lua is copied only over MilkSuite's starter one.
        /// </summary>
        public static string CopyOldMemeBoard(AddOnsFolder a, out int copied)
        {
            copied = 0;
            string from = OldMemeBoardMedia(a);
            if (from == null) return "There's no old MemeBoard folder in " + a.Label + ".";
            if (!Directory.Exists(a.MilkSuite)) return "MilkSuite isn't installed in " + a.Label + " yet.";
            string to = System.IO.Path.Combine(a.MilkSuite, MediaRel);
            int skipped = 0;
            foreach (var kind in new[] { "Sounds", "Images" })
            {
                string src = System.IO.Path.Combine(from, kind);
                if (!Directory.Exists(src)) continue;
                foreach (var f in Directory.GetFiles(src, "*", SearchOption.AllDirectories))
                {
                    if (f.EndsWith(".txt", StringComparison.OrdinalIgnoreCase)) continue;
                    string dest = System.IO.Path.Combine(to, kind, f.Substring(src.Length).TrimStart('\\', '/'));
                    if (File.Exists(dest)) { skipped++; continue; }
                    Directory.CreateDirectory(System.IO.Path.GetDirectoryName(dest));
                    File.Copy(f, dest);
                    copied++;
                }
            }
            string lib = System.IO.Path.Combine(from, "Library.lua");
            string myLib = System.IO.Path.Combine(to, "Library.lua");
            bool libCopied = false;
            if (File.Exists(lib) && (!File.Exists(myLib) || File.ReadAllText(myLib).Contains("starter = true")))
            {
                Directory.CreateDirectory(to);
                File.Copy(lib, myLib, true);
                libCopied = true;
            }
            return "Copied " + copied + " file(s) from the old MemeBoard folder" +
                   (skipped > 0 ? " (" + skipped + " were already there and were left alone)" : "") +
                   (libCopied ? ", and its converter list" : "") +
                   ". Fully restart WoW so it sees them.";
        }
    }
}
