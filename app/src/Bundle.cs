using System;
using System.Diagnostics;
using System.IO;
using System.Linq;

namespace MilkSuiteLog
{
    /// <summary>
    /// The all-in-one download: this app with an AddOns folder beside it.
    ///   MilkSuiteLog.exe, START HERE.txt, AddOns\MilkSuite, AddOns\MilkSuite_*
    /// </summary>
    public static class Bundle
    {
        const string ExeName = "MilkSuiteLog.exe";

        /// <summary>The AddOns folder that came with this app, or null.</summary>
        public static string AddOns
        {
            get
            {
                string dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "AddOns");
                return Updater.VersionIn(Path.Combine(dir, "MilkSuite")) != null ? dir : null;
            }
        }

        public static string AddOnsVersion
        {
            get { return AddOns == null ? null : Updater.VersionIn(Path.Combine(AddOns, "MilkSuite")); }
        }

        /// <summary>True if version a is newer than b. No b (not installed) counts as older.</summary>
        public static bool Newer(string a, string b)
        {
            Version x, y;
            if (!Version.TryParse(a ?? "", out x)) return false;
            return !Version.TryParse(b ?? "", out y) || x > y;
        }

        public static string FileVersion(string exe)
        {
            try
            {
                var v = FileVersionInfo.GetVersionInfo(exe);
                return v.FileMajorPart + "." + v.FileMinorPart + "." + v.FileBuildPart + (v.FilePrivatePart > 0 ? "." + v.FilePrivatePart : "");
            }
            catch { return null; }
        }

        /// <summary>The app that came in the same package as a staged MilkSuite folder, if it's newer than this one.</summary>
        public static string NewerApp(string stagedAddon)
        {
            try
            {
                string exe = Path.Combine(Path.GetDirectoryName(Path.GetDirectoryName(stagedAddon)), ExeName);
                return File.Exists(exe) && Newer(FileVersion(exe), MainForm.AppVersion) ? exe : null;
            }
            catch { return null; }
        }

        /// <summary>Puts the new app in place of this one. Windows lets a running .exe be renamed, not overwritten.</summary>
        public static void ReplaceApp(string newExe, string currentExe)
        {
            string old = currentExe + ".old";
            if (File.Exists(old)) File.Delete(old);
            File.Move(currentExe, old);
            try { File.Copy(newExe, currentExe); }
            catch
            {
                if (File.Exists(currentExe)) File.Delete(currentExe);
                File.Move(old, currentExe);
                throw;
            }
            foreach (var f in new[] { ExeName + ".config", "README.txt", "START HERE.txt" })
                try
                {
                    string from = Path.Combine(Path.GetDirectoryName(newExe), f);
                    if (File.Exists(from)) File.Copy(from, Path.Combine(Path.GetDirectoryName(currentExe), f), true);
                }
                catch { }
        }

        /// <summary>Puts a staged MilkSuite (and the addons beside it) in place of the AddOns folder kept with this app.
        /// The new folder is copied in full first, so a failure leaves the old one.</summary>
        public static void Refresh(string stagedAddon)
        {
            string holder = Path.GetDirectoryName(stagedAddon);
            string dest = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "AddOns"), tmp = dest + ".new", old = dest + ".old";
            if (Directory.Exists(tmp)) Directory.Delete(tmp, true);
            Updater.CopyDir(holder, tmp);
            if (Updater.VersionIn(Path.Combine(tmp, Updater.AddonName)) == null) { Directory.Delete(tmp, true); return; }
            if (Directory.Exists(old)) Directory.Delete(old, true);
            if (Directory.Exists(dest)) Directory.Move(dest, old);
            try { Directory.Move(tmp, dest); }
            catch { if (!Directory.Exists(dest) && Directory.Exists(old)) Directory.Move(old, dest); throw; }
            try { Directory.Delete(old, true); } catch { }
        }

        public static void CleanUp(string currentExe)
        {
            // the old copy may need a moment to finish closing
            System.Threading.ThreadPool.QueueUserWorkItem(_ =>
            {
                for (int i = 0; i < 20 && File.Exists(currentExe + ".old"); i++)
                    try { File.Delete(currentExe + ".old"); } catch { System.Threading.Thread.Sleep(500); }
            });
        }

        /// <summary>The version of another copy of this app that's running, if it's older than this one.</summary>
        public static string OlderRunning()
        {
            int me = Process.GetCurrentProcess().Id;
            foreach (var p in Process.GetProcessesByName("MilkSuiteLog").Where(p => p.Id != me))
                try
                {
                    string v = FileVersion(p.MainModule.FileName);
                    if (v != null && Newer(MainForm.AppVersion, v)) return v;
                }
                catch { }
            return null;
        }
    }
}
