using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MilkSuiteLog
{
    // One installed copy per Windows user, in %LocalAppData%\Programs\MilkSuite Log (no admin needed),
    // with desktop and Start menu shortcuts and an entry in Windows' installed apps list.
    // A newly unzipped version, run once, offers to put itself there in place of the older one.
    // Settings, logs and backups live in Documents\MilkSuite Logs and WoW's files stay in WoW,
    // so neither installing nor removing touches them.
    public static class Installer
    {
        public const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\MilkSuiteLog";
        const string PrefKey = @"Software\MilkSuite Log";
        const string ExeName = "MilkSuiteLog.exe";
        public const string ChannelFile = "MilkSuite channel.txt";   // says "private" in copies made for friends
        static readonly string[] Files = { ExeName, ExeName + ".config", "README.txt", "START HERE.txt", ChannelFile };

        public enum Outcome { NotNeeded, Started }

        public static string Dir
        {
            get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "MilkSuite Log"); }
        }
        public static string Exe { get { return Path.Combine(Dir, ExeName); } }
        static string Here { get { return Path.GetDirectoryName(Application.ExecutablePath); } }

        static bool SameDir(string a, string b)
        {
            try { return string.Equals(Path.GetFullPath(a).TrimEnd('\\'), Path.GetFullPath(b).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase); }
            catch { return false; }
        }

        public static bool RunningInstalled { get { return SameDir(Here, Dir); } }
        public static string InstalledVersion { get { return File.Exists(Exe) ? Bundle.FileVersion(Exe) : null; } }

        /// <summary>A copy made for friends (its channel file says "private"): it updates by zip, never from the public releases.</summary>
        public static bool IsPrivate(string dir)
        {
            try
            {
                string f = Path.Combine(dir, ChannelFile);
                return File.Exists(f) && File.ReadAllText(f).IndexOf("private", StringComparison.OrdinalIgnoreCase) >= 0;
            }
            catch { return false; }
        }
        public static bool ThisIsPrivate { get { return IsPrivate(Here); } }

        static string Pref(string name)
        {
            try { using (var k = Registry.CurrentUser.OpenSubKey(PrefKey)) return k == null ? null : k.GetValue(name) as string; }
            catch { return null; }
        }
        static void SetPref(string name, string value)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(PrefKey))
                    if (value == null) k.DeleteValue(name, false); else k.SetValue(name, value);
            }
            catch { }
        }

        /// <summary>At start: run from anywhere but the install folder, offer to install this copy there.</summary>
        public static Outcome Offer(Mutex running, EventWaitHandle quit)
        {
            if (RunningInstalled) return Outcome.NotNeeded;
            string me = MainForm.AppVersion, there = InstalledVersion;
            if (Bundle.Newer(there, me))
            {
                if (MessageBox.Show("MilkSuite Log " + there + " is installed on this PC, and this copy is the older " + me + ".\n\n" +
                        "Open the installed " + there + " instead?", MainForm.AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                {
                    try { Process.Start(Exe); return Outcome.Started; } catch { }
                }
                return Outcome.NotNeeded;
            }
            if (Pref("NoInstall") == Application.ExecutablePath + "|" + me) return Outcome.NotNeeded;   // said no to this copy before

            string replaces = there == null ? "" :
                there == me ? "\n\nIt replaces the installed copy of the same version." : "\n\nIt replaces the installed MilkSuite Log " + there + ".";
            if (there != null && IsPrivate(Dir) && !ThisIsPrivate)
                replaces += "\n\nNote: the installed copy is a private one that updates by zip. This is the public version, " +
                            "so parts made only for that copy may go. Say No to keep it.";
            var answer = MessageBox.Show("Install MilkSuite Log " + me + " on this PC?\n\n" +
                    "It goes in your own Programs folder (no admin needed), with shortcuts on the desktop and in the Start menu, " +
                    "and shows up in Windows' installed apps list so it can be removed like any other app." + replaces + "\n\n" +
                    "Your settings, logs, backups and WoW saved data are kept as they are.\n\n" +
                    "Yes: install it.   No: just run it from this folder.", MainForm.AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question);
            if (answer != DialogResult.Yes)
            {
                SetPref("NoInstall", Application.ExecutablePath + "|" + me);
                return Outcome.NotNeeded;
            }
            return InstallAndStart(running, quit, false);
        }

        /// <summary>Closes the running copy, installs this one and starts it. quiet: the user already said yes (an update).</summary>
        public static Outcome InstallAndStart(Mutex running, EventWaitHandle quit, bool quiet)
        {
            if (!CloseRunning(running, quit)) return Outcome.NotNeeded;
            string error;
            bool ok;
            try { ok = Install(Here, out error); }
            finally { try { running.ReleaseMutex(); } catch { } }
            if (!ok)
            {
                MessageBox.Show("Couldn't install MilkSuite Log: " + error + "\n\nThe copy you had installed is unchanged" +
                    (quiet ? "." : ", and this one will run from where it is.") +
                    "\n\nIf a file is \"being used by another process\": close MilkSuite Log (right-click the hearthstone by the clock, Exit), " +
                    "check Task Manager for any MilkSuiteLog left running, wait a few seconds and try again. " +
                    "If Windows Security just warned about MilkSuite Log, it may still be holding the file: see its Protection history.",
                    MainForm.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return Outcome.NotNeeded;
            }
            SetPref("NoInstall", null);
            try { Process.Start(Exe, "--installed"); return Outcome.Started; }
            catch (Exception ex)
            {
                MessageBox.Show("Installed, but couldn't start it: " + ex.Message + "\n\nUse the MilkSuite Log shortcut on your desktop.",
                    MainForm.AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return Outcome.Started;
            }
        }

        /// <summary>Asks the running app to close (2.0 and newer close by themselves) and waits for it. Holds the mutex after.</summary>
        static bool CloseRunning(Mutex running, EventWaitHandle quit)
        {
            bool mine = Own(running, 0);
            if (mine && !RunningFrom(Dir)) return true;
            if (!mine)
            {
                quit.Set();
                mine = Own(running, 10000);
                quit.Reset();
            }
            while (!mine || RunningFrom(Dir))
            {
                if (MessageBox.Show("MilkSuite Log is still running.\n\nRight-click its hearthstone icon by the clock and choose Exit, then click Retry.",
                        MainForm.AppName, MessageBoxButtons.RetryCancel, MessageBoxIcon.Information) != DialogResult.Retry)
                {
                    if (mine) try { running.ReleaseMutex(); } catch { }
                    return false;
                }
                mine = mine || Own(running, 3000);
                for (int i = 0; i < 6 && RunningFrom(Dir); i++) Thread.Sleep(500);
            }
            return true;
        }

        static bool Own(Mutex m, int ms)
        {
            try { return m.WaitOne(ms); }
            catch (AbandonedMutexException) { return true; }
        }

        /// <summary>Another process running from that folder (not this one).</summary>
        static bool RunningFrom(string dir)
        {
            int me = Process.GetCurrentProcess().Id;
            foreach (var p in Process.GetProcessesByName("MilkSuiteLog").Where(p => p.Id != me))
                try { if (SameDir(Path.GetDirectoryName(p.MainModule.FileName), dir)) return true; }
                catch { return true; }   // can't tell where it runs from: assume it's the installed one and ask

            return false;
        }

        /// <summary>
        /// Copies the app (and the addons that came with it) from source into the install folder.
        /// The new copy is put together beside it first; the old one is only moved aside once that worked,
        /// and is put back if the swap fails, so there's never no app at all.
        /// </summary>
        public static bool Install(string source, out string error)
        {
            error = null;
            string dir = Dir, staging = dir + ".new", old = dir + ".old";
            try
            {
                string exe = Path.Combine(source, ExeName);
                if (!File.Exists(exe)) { error = "there's no " + ExeName + " in " + source; return false; }
                string version = Bundle.FileVersion(exe);
                Directory.CreateDirectory(Path.GetDirectoryName(dir));
                if (Directory.Exists(staging)) Directory.Delete(staging, true);
                Directory.CreateDirectory(staging);
                foreach (var f in Files)
                {
                    string from = Path.Combine(source, f);
                    if (File.Exists(from)) File.Copy(from, Path.Combine(staging, f));
                }
                string addons = Path.Combine(source, "AddOns");
                if (Directory.Exists(addons)) Updater.CopyDir(addons, Path.Combine(staging, "AddOns"));
                if (Bundle.FileVersion(Path.Combine(staging, ExeName)) != version) { error = "the copied app doesn't match"; return false; }

                if (Directory.Exists(old)) Directory.Delete(old, true);
                bool moved = false;
                if (Directory.Exists(dir)) { Retry(() => Directory.Move(dir, old)); moved = true; }
                try { Retry(() => Directory.Move(staging, dir)); }
                catch
                {
                    if (moved && !Directory.Exists(dir)) Directory.Move(old, dir);
                    throw;
                }
                try { Directory.Delete(old, true); } catch { }

                Shortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "MilkSuite Log.lnk"));
                Shortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "MilkSuite Log.lnk"));
                Register(version);
                if (Startup.IsOn()) Startup.Set(true, Exe);
                return true;
            }
            catch (Exception ex)
            {
                error = ex.Message;
                try { if (Directory.Exists(staging)) Directory.Delete(staging, true); } catch { }
                return false;
            }
        }

        static void Retry(Action a)
        {
            for (int i = 0; ; i++)
                try { a(); return; }
                // a closing app or a virus scanner may hold it for a while: up to 20 seconds
                catch (IOException) { if (i >= 40) throw; Thread.Sleep(500); }
                catch (UnauthorizedAccessException) { if (i >= 40) throw; Thread.Sleep(500); }
        }

        static void Shortcut(string lnk)
        {
            try
            {
                var t = Type.GetTypeFromProgID("WScript.Shell");
                object shell = Activator.CreateInstance(t);
                object s = t.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, shell, new object[] { lnk });
                var st = s.GetType();
                st.InvokeMember("TargetPath", System.Reflection.BindingFlags.SetProperty, null, s, new object[] { Exe });
                st.InvokeMember("WorkingDirectory", System.Reflection.BindingFlags.SetProperty, null, s, new object[] { Dir });
                st.InvokeMember("Description", System.Reflection.BindingFlags.SetProperty, null, s, new object[] { "MilkSuite Log: your MilkSuite addons' log, updates and games" });
                st.InvokeMember("IconLocation", System.Reflection.BindingFlags.SetProperty, null, s, new object[] { Exe + ",0" });
                st.InvokeMember("Save", System.Reflection.BindingFlags.InvokeMethod, null, s, null);
            }
            catch { }
        }

        static void Register(string version)
        {
            using (var k = Registry.CurrentUser.CreateSubKey(UninstallKey))
            {
                k.SetValue("DisplayName", "MilkSuite Log");
                k.SetValue("DisplayVersion", version ?? MainForm.AppVersion);
                k.SetValue("Publisher", "MilkSuite");
                k.SetValue("DisplayIcon", Exe + ",0");
                k.SetValue("InstallLocation", Dir);
                k.SetValue("UninstallString", "\"" + Exe + "\" --uninstall");
                k.SetValue("URLInfoAbout", "https://github.com/" + Reporter.Repo);
                k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"));
                try
                {
                    long bytes = new DirectoryInfo(Dir).GetFiles("*", SearchOption.AllDirectories).Sum(f => f.Length);
                    k.SetValue("EstimatedSize", (int)(bytes / 1024), RegistryValueKind.DWord);
                }
                catch { }
            }
        }

        /// <summary>From Windows' installed apps list. Takes away the app and its shortcuts, keeps every bit of your data.</summary>
        public static int Uninstall(Mutex running, EventWaitHandle quit)
        {
            if (MessageBox.Show("Remove MilkSuite Log from this PC?\n\n" +
                    "Your MilkSuite addons in WoW, your saved data, and the app's settings, logs and backups (Documents\\MilkSuite Logs) are all kept.",
                    MainForm.AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return 0;
            if (!CloseRunning(running, quit)) return 1;
            foreach (var lnk in new[] {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "MilkSuite Log.lnk"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "MilkSuite Log.lnk") })
                try { if (File.Exists(lnk)) File.Delete(lnk); } catch { }
            if (Startup.IsOn()) Startup.Set(false);
            try { Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false); } catch { }
            try { Registry.CurrentUser.DeleteSubKeyTree(PrefKey, false); } catch { }
            try { running.ReleaseMutex(); } catch { }
            // this program is inside the folder: Windows lets a running program be moved (not deleted),
            // so it steps out into the temp folder, which Windows tidies itself, and the folder goes now
            if (RunningInstalled) RemoveOwnFolder();
            MessageBox.Show("MilkSuite Log is removed. Your data is still in Documents\\MilkSuite Logs.", MainForm.AppName,
                MessageBoxButtons.OK, MessageBoxIcon.Information);
            return 0;
        }

        static void RemoveOwnFolder()
        {
            try
            {
                string exe = Application.ExecutablePath;
                if (exe.StartsWith(Dir, StringComparison.OrdinalIgnoreCase))
                    File.Move(exe, Path.Combine(Path.GetTempPath(), "MilkSuiteLog-removed-" + Guid.NewGuid().ToString("N") + ".old"));
            }
            catch { }
            try { Directory.Delete(Dir, true); } catch { }
        }

        /// <summary>For the "Install on this PC" button of a copy you said no to.</summary>
        public static void ForgetNo() { SetPref("NoInstall", null); }
    }
}
