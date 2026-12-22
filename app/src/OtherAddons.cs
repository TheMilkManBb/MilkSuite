using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.RegularExpressions;

namespace MilkSuiteLog
{
    /// <summary>
    /// Installs addons that aren't MilkSuite (any folder with its own .toc) from a
    /// .zip or a folder. An addon that's already there is backed up to a zip first,
    /// and if anything fails the old folder is put back. MilkSuite's own folders and
    /// Blizzard's are never touched here, and saved data (WTF) never is.
    /// </summary>
    public static class OtherAddons
    {
        public sealed class Found
        {
            public string Name;     // the addon's folder name
            public string Dir;      // where it is in the staging folder
            public string Version;  // from ## Version, or null
            public string Title;    // from ## Title, colour codes removed, or the name
        }

        public sealed class Result
        {
            public bool Ok;
            public string Message;
            public string Backup;
        }

        /// <summary>True for MilkSuite's own folders (MilkSuite, MilkSuite_*).</summary>
        public static bool IsMilkSuite(string name)
        {
            return name.Equals(Updater.AddonName, StringComparison.OrdinalIgnoreCase) ||
                   name.StartsWith(Updater.AddonName + "_", StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>A folder is an addon if it has a .toc named after it (Name.toc, or Name_Mainline.toc and the like).</summary>
        public static bool IsAddonDir(string dir)
        {
            string name = Path.GetFileName(dir.TrimEnd('\\', '/'));
            if (string.IsNullOrEmpty(name)) return false;
            try
            {
                return Directory.GetFiles(dir, "*.toc").Any(f =>
                {
                    string stem = Path.GetFileNameWithoutExtension(f);
                    return stem.Equals(name, StringComparison.OrdinalIgnoreCase) ||
                           stem.StartsWith(name + "_", StringComparison.OrdinalIgnoreCase) ||
                           stem.StartsWith(name + "-", StringComparison.OrdinalIgnoreCase);
                });
            }
            catch { return false; }
        }

        static string TocFile(string dir)
        {
            string name = Path.GetFileName(dir.TrimEnd('\\', '/'));
            string exact = Path.Combine(dir, name + ".toc");
            if (File.Exists(exact)) return exact;
            return Directory.GetFiles(dir, "*.toc").OrderBy(f => f.Length).FirstOrDefault();
        }

        static string TocField(string toc, string field)
        {
            try
            {
                var m = Regex.Match(File.ReadAllText(toc), @"^##\s*" + field + @":\s*(.+?)\s*$", RegexOptions.Multiline);
                return m.Success ? m.Groups[1].Value : null;
            }
            catch { return null; }
        }

        public static string VersionIn(string dir)
        {
            if (!Directory.Exists(dir)) return null;
            string toc = TocFile(dir);
            return toc == null ? null : (TocField(toc, "Version") ?? "?");
        }

        static string CleanTitle(string t)
        {
            if (t == null) return null;
            t = Regex.Replace(t, @"\|c[0-9a-fA-F]{8}|\|r", "");
            return t.Trim().Length > 0 ? t.Trim() : null;
        }

        /// <summary>The top-most addon folders under dir (an addon's own subfolders don't count).</summary>
        public static List<Found> FindIn(string dir)
        {
            var list = new List<Found>();
            Walk(dir, list, 0);
            return list.OrderBy(f => f.Name, StringComparer.OrdinalIgnoreCase).ToList();
        }

        static void Walk(string dir, List<Found> list, int depth)
        {
            if (depth > 6) return;
            string[] subs;
            try { subs = Directory.GetDirectories(dir); } catch { return; }
            foreach (var d in subs)
            {
                string name = Path.GetFileName(d);
                if (name.StartsWith("__MACOSX") || name.StartsWith(".")) continue;
                if (IsAddonDir(d))
                {
                    if (list.Any(f => f.Name.Equals(name, StringComparison.OrdinalIgnoreCase))) continue;
                    string toc = TocFile(d);
                    list.Add(new Found { Name = name, Dir = d, Version = TocField(toc, "Version"), Title = CleanTitle(TocField(toc, "Title")) ?? name });
                }
                else Walk(d, list, depth + 1);
            }
        }

        /// <summary>
        /// Unpacks a .zip (or copies a folder) to a staging folder and lists the addons in it.
        /// milkSuite is set when it has MilkSuite folders (those are for the normal update).
        /// </summary>
        public static List<Found> Stage(string source, string tempRoot, out string error, out bool milkSuite)
        {
            error = null;
            milkSuite = false;
            string stage = Path.Combine(tempRoot, "other-" + DateTime.Now.ToString("yyyyMMdd-HHmmss-fff"));
            Directory.CreateDirectory(stage);
            if (File.Exists(source))
            {
                if (!source.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)) { error = "That's not a .zip file."; return null; }
                try { Updater.SafeExtract(source, stage); }
                catch (Exception ex) { error = "Couldn't open the zip: " + ex.Message; return null; }
            }
            else if (Directory.Exists(source))
            {
                string name = Path.GetFileName(source.TrimEnd('\\', '/'));
                Updater.CopyDir(source, Path.Combine(stage, name));
            }
            else { error = "Couldn't find " + source; return null; }

            var all = FindIn(stage);
            milkSuite = all.Any(f => IsMilkSuite(f.Name));
            var list = all.Where(f => !IsMilkSuite(f.Name)).ToList();
            var blizzard = list.Where(f => f.Name.StartsWith("Blizzard_", StringComparison.OrdinalIgnoreCase)).ToList();
            list = list.Except(blizzard).ToList();
            if (list.Count == 0)
            {
                error = milkSuite ? "That's MilkSuite. Use Update addon > Install from a .zip for it."
                      : blizzard.Count > 0 ? "That has only Blizzard's own folders, which can't be installed as addons."
                      : "There's no addon in there: no folder with a .toc file in it.";
                return null;
            }
            return list;
        }

        /// <summary>Puts one staged addon into an AddOns folder, backing up the old copy first.</summary>
        public static Result Install(Found addon, AddOnsFolder target, string backupDir)
        {
            var res = new Result();
            string live = Path.Combine(target.Path, addon.Name);
            string fresh = live + ".installing";
            string old = live + ".old-" + DateTime.Now.ToString("yyyyMMddHHmmss");
            string was = VersionIn(live);
            bool moved = false, placed = false;
            try
            {
                if (IsMilkSuite(addon.Name)) throw new InvalidOperationException(addon.Name + " is part of MilkSuite");
                if (Directory.Exists(live))
                {
                    Directory.CreateDirectory(backupDir);
                    string stem = string.Format("{0} {1} ({2}) {3}", addon.Name, was ?? "unknown", target.Label, DateTime.Now.ToString("yyyy-MM-dd HHmmss"));
                    foreach (var c in Path.GetInvalidFileNameChars()) stem = stem.Replace(c, '_');
                    res.Backup = Path.Combine(backupDir, stem + ".zip");
                    for (int k = 2; File.Exists(res.Backup); k++) res.Backup = Path.Combine(backupDir, stem + " (" + k + ").zip");
                    using (var z = ZipFile.Open(res.Backup, ZipArchiveMode.Create))
                        foreach (var f in Directory.GetFiles(live, "*", SearchOption.AllDirectories))
                            z.CreateEntryFromFile(f, addon.Name + "/" + f.Substring(live.Length).TrimStart('\\', '/').Replace('\\', '/'), CompressionLevel.Optimal);
                }
                if (Directory.Exists(fresh)) Directory.Delete(fresh, true);
                Updater.CopyDir(addon.Dir, fresh);
                if (Directory.Exists(live)) { Directory.Move(live, old); moved = true; }
                Directory.Move(fresh, live);
                placed = true;
                if (moved) { try { Directory.Delete(old, true); } catch { } }
                res.Ok = true;
                string nv = VersionIn(live);
                res.Message = (was != null ? "Updated " + addon.Title + " " + was + " to " + (nv ?? "?") : "Installed " + addon.Title + (nv != null ? " " + nv : "")) +
                              " in " + target.Label + ".";
            }
            catch (Exception ex)
            {
                try { if (placed && moved && Directory.Exists(live)) Directory.Delete(live, true); } catch { }
                try { if (moved && !Directory.Exists(live)) Directory.Move(old, live); } catch { }
                try { if (Directory.Exists(fresh)) Directory.Delete(fresh, true); } catch { }
                res.Ok = false;
                res.Message = addon.Title + " wasn't installed in " + target.Label + ", and the folder there wasn't changed: " + ex.Message;
            }
            return res;
        }
    }
}
