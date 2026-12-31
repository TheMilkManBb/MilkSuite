using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    static class Program
    {
        static bool Own(Mutex m, int ms)
        {
            try { return m.WaitOne(ms); }
            catch (AbandonedMutexException) { return true; }   // the other copy was ended by force
        }

        [STAThread]
        static int Main(string[] args)
        {
            Embedded.Hook();   // the Edge viewer's .dll files are inside the exe
            if (args.Length > 0 && args[0] == "--selftest") return SelfTest(args);
            if (args.Length > 0 && args[0] == "--updatetest") return UpdateTest(args);
            if (args.Length > 0 && args[0] == "--datatest") return DataTest(args);
            if (args.Length > 0 && args[0] == "--nettest") return CoopNet.SelfTest(Console.Out) == 0 ? 0 : 1;
            if (args.Length > 0 && args[0] == "--reporttest") return ReportTest(args);
            if (args.Length > 0 && args[0] == "--othertest") return OtherTest(args);
            if (args.Length > 0 && args[0] == "--recipetest") return RecipeTest(args);
            if (args.Length > 0 && args[0] == "--findertest") return FinderTest(args);
            if (args.Length > 0 && args[0] == "--convertertest") return ConverterTest(args);
            if (args.Length > 0 && args[0] == "--uitest") return UiTest(args);
            if (args.Length > 0 && args[0] == "--apptest") return AppTest(args);
            if (args.Length > 1 && args[0] == "--striptest") return MiniTests.StripTest(args[1]);
            if (args.Length > 1 && args[0] == "--docktest") return DockTests.Run(args[1], args.Length > 2 ? args[2] : null);
            if (args.Length > 1 && args[0] == "--minitest") return MiniTests.MiniTest(args[1]);
            if (args.Length > 0 && args[0] == "--icontest") return MiniTests.IconTest();
            if (args.Length > 0 && args[0] == "--goldtest") return MiniTests.GoldTest();

            bool tray = args.Any(a => a == "--tray");
            string dataRoot = null;
            int d = Array.IndexOf(args, "--data");
            if (d >= 0 && d + 1 < args.Length) dataRoot = args[d + 1];
            int o = Array.IndexOf(args, "--wow");   // testing: only look in this WoW folder
            if (o >= 0 && o + 1 < args.Length) MainForm.OnlyWow = args[o + 1];
            string tag = dataRoot == null ? "" : "." + (uint)dataRoot.ToLowerInvariant().GetHashCode();

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            using (var mutex = new Mutex(false, @"Local\MilkSuiteLog.Running" + tag))
            using (var show = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\MilkSuiteLog.Show" + tag))
            using (var quit = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\MilkSuiteLog.Quit" + tag))
            {
                if (args.Contains("--uninstall")) return Installer.Uninstall(mutex, quit);
                if (args.Contains("--install-now")) { Installer.InstallAndStart(mutex, quit, true); return 0; }   // an update the user said yes to
                if (dataRoot == null && !tray && MainForm.OnlyWow == null && !args.Contains("--updated") && !args.Contains("--installed") &&
                    Installer.Offer(mutex, quit) == Installer.Outcome.Started) return 0;
                bool first = Own(mutex, args.Contains("--updated") || args.Contains("--installed") ? 15000 : 0);
                if (!first)
                {
                    string older = Bundle.OlderRunning();
                    if (older != null && !Bundle.Newer("2.0.0", older))
                    {
                        // 2.0 and newer close by themselves for a newer version
                        quit.Set();
                        first = Own(mutex, 10000);
                        if (!first) quit.Reset();
                    }
                    while (!first && older != null)
                    {
                        if (MessageBox.Show("The older MilkSuite Log " + older + " is still running.\n\n" +
                                "Right-click its hearthstone icon by the clock and choose Exit, then click Retry to start " + MainForm.AppVersion + ".",
                                MainForm.AppName, MessageBoxButtons.RetryCancel, MessageBoxIcon.Information) != DialogResult.Retry) return 0;
                        first = Own(mutex, 3000);
                    }
                    if (!first)
                    {
                        // already running: bring that one up
                        show.Set();
                        return 0;
                    }
                }
                Bundle.CleanUp(Application.ExecutablePath);
                if (dataRoot == null && Startup.IsOn()) Startup.Set(true);   // start this copy with Windows from now on
                var form = new MainForm(tray, dataRoot);
                var waiter = new Thread(() =>
                {
                    while (true)
                    {
                        bool leave = WaitHandle.WaitAny(new WaitHandle[] { show, quit }) == 1;
                        try { form.BeginInvoke(leave ? (Action)form.ExitApp : form.ShowMain); } catch { return; }
                    }
                }) { IsBackground = true };
                waiter.Start();
                Application.Run(form);
                GC.KeepAlive(mutex);
            }
            return 0;
        }

        // MilkSuiteLog.exe --convertertest <WoW folder> <port>   (no window; ends when the page closes)
        static int ConverterTest(string[] args)
        {
            var c = new Converter(() => new[] { args[1] }, null, int.Parse(args[2]), true);
            while (!c.IsDone) { Application.DoEvents(); Thread.Sleep(20); }
            return 0;
        }

        // MilkSuiteLog.exe --updatetest <AddOns dir> <backup dir> <zip or folder>
        static int UpdateTest(string[] args)
        {
            var a = new AddOnsFolder { Path = args[1], Label = "test" };
            a.Installed = Updater.VersionIn(a.MilkSuite);
            string error;
            string staged = Updater.Stage(args[3], Path.Combine(Path.GetTempPath(), "MilkSuiteLog-test"), out error);
            if (staged == null) { Console.WriteLine("stage failed: " + error); return 1; }
            Console.WriteLine("staged version " + Updater.StagedVersion(staged) + " from " + staged);
            var skipped = args.Length > 4 ? args[4].Split(',').Where(x => x.Length > 0).ToList() : null;   // parts you unticked
            var r = Updater.Install(staged, a, args[2], skipped);
            Console.WriteLine((r.Ok ? "OK: " : "FAILED: ") + r.Message);
            if (r.Ok) foreach (var l in Updater.InstallExtras(staged, a, args[2], skipped)) Console.WriteLine(l.Trim());
            Console.WriteLine("kept sounds=" + r.KeptSounds + " images=" + r.KeptImages + " library=" + r.KeptLibrary + " gold=" + r.KeptGoldPictures + " backup=" + (r.Backup ?? "-"));
            int n;
            Console.WriteLine(Updater.CopyOldMemeBoard(a, out n));
            Console.WriteLine(Updater.CopyOldGoldTrail(a, out n));
            var old = Updater.FindOldStandalone(a);
            Console.WriteLine("old addons: " + (old.Count == 0 ? "-" : string.Join(",", old.Select(o => o[0]))));
            if (Environment.GetEnvironmentVariable("REMOVE_OLD") == "1")
                foreach (var l in Updater.RemoveOldStandalone(a, old, args[2])) Console.WriteLine(l);
            return r.Ok ? 0 : 1;
        }

        // MilkSuiteLog.exe --uitest <addon dir>: unpacks the new look's files and lists the parts and what they do
        static int UiTest(string[] args)
        {
            string loader;
            string ui = Embedded.Unpack(out loader);
            int files = Directory.GetFiles(ui, "*", SearchOption.AllDirectories).Length;
            Console.WriteLine("ui files=" + files + " index=" + File.Exists(Path.Combine(ui, "index.html")) + " loader=" + File.Exists(Path.Combine(loader, "WebView2Loader.dll")));
            foreach (var p in Updater.PartsIn(args[1]))
            {
                var about = Updater.About(Path.Combine(args[1], p));
                Console.WriteLine(p + " | " + about.Key + " | " + about.Value);
            }
            return files > 20 ? 0 : 1;
        }

        // MilkSuiteLog.exe --datatest <SavedVariables dir> <backup root> backup|list|restore <n>
        static int DataTest(string[] args)
        {
            var w = new Watched { Folder = args[1], Account = "test/ACCT" };
            switch (args[3])
            {
                case "backup":
                    var r = DataBackup.Snapshot(args[2], w);
                    Console.WriteLine("saved=" + (r.Saved != null ? Path.GetFileName(r.Saved.Dir) : "-") + " error=" + (r.Error ?? "-") +
                                      " shrank=" + (r.Shrank.Count == 0 ? "-" : string.Join(" | ", r.Shrank)));
                    return 0;
                case "list":
                    foreach (var s in DataBackup.List(args[2], w)) Console.WriteLine(s + "  :: " + DataBackup.Summary(s));
                    return 0;
                case "restore":
                    var snap = DataBackup.List(args[2], w)[int.Parse(args[4])];
                    bool ok;
                    Console.WriteLine(DataBackup.Restore(args[2], w, snap, out ok));
                    return ok ? 0 : 1;
            }
            return 2;
        }

        // MilkSuiteLog.exe --findertest <out file> <MilkSuite.lua> [...]: writes the Finder list like "Save my Finder list"
        static int FinderTest(string[] args)
        {
            List<string> errors;
            var items = FinderShare.Collect(args.Skip(2), out errors);
            foreach (var e in errors) Console.WriteLine("error: " + e);
            File.WriteAllText(args[1], FinderShare.Build(items, MainForm.AppVersion));
            Console.WriteLine("finder items " + items.Count);
            return items.Count > 0 ? 0 : 1;
        }

        // MilkSuiteLog.exe --recipetest <out dir> <MilkSuite.lua> [<MilkSuite.lua> ...]
        // Collects discovered Whatsit4 recipes like "Share recipes" and writes the link and file.
        static int RecipeTest(string[] args)
        {
            List<string> errors;
            var recs = RecipeShare.Collect(args.Skip(2), out errors);
            foreach (var e in errors) Console.WriteLine("error: " + e);
            var r = RecipeShare.Build(recs, MainForm.AppVersion, "2.1.1", "MilkSuite recipes test.txt");
            File.WriteAllText(Path.Combine(args[1], "recipes-url.txt"), r.Url ?? "");
            File.WriteAllText(Path.Combine(args[1], "recipes.txt"), r.FullText);
            Console.WriteLine("recipes " + recs.Count + ", in link " + r.InLink + ", url length " + (r.Url ?? "").Length);
            return 0;
        }

        // MilkSuiteLog.exe --othertest <AddOns dir> <backup dir> <zip or folder>
        // Installs the non-MilkSuite addons in it, like Update addon > Install another addon.
        static int OtherTest(string[] args)
        {
            var a = new AddOnsFolder { Path = args[1], Label = "test" };
            string error; bool milk;
            var found = OtherAddons.Stage(args[3], Path.Combine(Path.GetTempPath(), "MilkSuiteLog-othertest"), out error, out milk);
            if (found == null) { Console.WriteLine("stage failed: " + error + (milk ? " (has MilkSuite)" : "")); return 1; }
            bool ok = true;
            foreach (var f in found)
            {
                Console.WriteLine("found " + f.Name + " \"" + f.Title + "\" " + (f.Version ?? "-"));
                var r = OtherAddons.Install(f, a, args[2]);
                ok &= r.Ok;
                Console.WriteLine((r.Ok ? "OK: " : "FAILED: ") + r.Message + " backup=" + (r.Backup != null ? Path.GetFileName(r.Backup) : "-"));
            }
            return ok ? 0 : 1;
        }

        // MilkSuiteLog.exe --reporttest <data dir> <account> <windows user> <MilkSuite.lua> [...]
        // Imports the files, then builds a "Report on GitHub" link and report file.
        // --apptest <empty folder> [online]: the self-update checks and the installer's swap.
        static int AppTest(string[] args)
        {
            string tmp = args[1];
            int fails = 0;
            Action<bool, string> check = (c, w) => { Console.WriteLine((c ? "ok:   " : "FAIL: ") + w); if (!c) fails++; };
            // When to look for a newer app: a few minutes after starting, then every 3 hours while it runs.
            var t0 = new DateTime(2026, 12, 31, 12, 0, 0);
            check(SelfUpdate.Due(DateTime.MinValue, t0), "never checked: check");
            check(!SelfUpdate.Due(t0.AddHours(-1), t0), "checked an hour ago: wait");
            check(SelfUpdate.Due(t0.AddHours(-3), t0), "checked 3 hours ago: check again");
            check(SelfUpdate.Due(t0.AddHours(1), t0), "a check 'in the future' (clock changed): check");
            string pre = SelfUpdate.DownloadPrefix + "v2.5.0/";
            Func<string, string, string, string> json = (tag, zipUrl, extra) =>
                "{\"tag_name\":\"" + tag + "\",\"body\":\"**New** stuff\",\"html_url\":\"https://github.com/x\",\"draft\":false,\"prerelease\":false" + extra +
                ",\"assets\":[{\"name\":\"MilkSuite-2.5.0.zip\",\"browser_download_url\":\"" + zipUrl + "\",\"size\":1000}," +
                "{\"name\":\"SHA256SUMS.txt\",\"browser_download_url\":\"" + pre + "SHA256SUMS.txt\",\"size\":90}]}";
            var r = SelfUpdate.Parse(json("v2.5.0", pre + "MilkSuite-2.5.0.zip", ""));
            check(r != null && r.Version == "2.5.0" && r.ZipUrl == pre + "MilkSuite-2.5.0.zip" && r.Notes == "**New** stuff", "a good release is read");
            check(SelfUpdate.Parse(json("v2.5.0", "https://github.com/someone/else/releases/download/v2.5.0/MilkSuite-2.5.0.zip", "")) == null, "a zip from another repo is refused");
            check(SelfUpdate.Parse(json("v2.5.0", "http://github.com/TheMilkManBb/MilkSuite/releases/download/v2.5.0/MilkSuite-2.5.0.zip", "")) == null, "a plain http link is refused");
            check(SelfUpdate.Parse(json("v2.5.0", pre + "../../x/MilkSuite-2.5.0.zip", "")) == null, "a link that climbs out is refused");
            check(SelfUpdate.Parse(json("v2.5", pre + "MilkSuite-2.5.0.zip", "")) == null, "a tag that isn't a version is refused");
            var four = SelfUpdate.Parse(json("v2.5.8.1", SelfUpdate.DownloadPrefix + "v2.5.8.1/MilkSuite-2.5.8.1.zip", "").Replace("\"MilkSuite-2.5.0.zip\"", "\"MilkSuite-2.5.8.1.zip\"").Replace("v2.5.0/SHA", "v2.5.8.1/SHA"));
            check(four != null && four.Version == "2.5.8.1", "a four-part version (2.5.8.1) is a release too");
            check(SelfUpdate.Parse(json("v2.5.8.1.2", SelfUpdate.DownloadPrefix + "v2.5.8.1.2/MilkSuite-2.5.8.1.2.zip", "").Replace("\"MilkSuite-2.5.0.zip\"", "\"MilkSuite-2.5.8.1.2.zip\"")) == null, "five parts is not a version");
            check(SelfUpdate.Parse(json("v2.5.0", pre + "MilkSuite-2.5.0.zip", "").Replace("\"draft\":false", "\"draft\":true")) == null, "a draft is ignored");
            check(SelfUpdate.Parse(json("v2.5.0", pre + "MilkSuite-2.5.0.zip", "").Replace("SHA256SUMS.txt", "sums.txt")) == null, "no fingerprint file: refused");
            string sums = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad  MilkSuite-2.5.0.zip\n" +
                          "0000000000000000000000000000000000000000000000000000000000000000 *Other.zip\n";
            check(SelfUpdate.SumFor(sums, "MilkSuite-2.5.0.zip") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "the fingerprint is found");
            check(SelfUpdate.SumFor(sums, "MilkSuite-2.4.0.zip") == null, "no fingerprint for another file");
            File.WriteAllText(Path.Combine(tmp, "abc.txt"), "abc");
            check(SelfUpdate.Sha256(Path.Combine(tmp, "abc.txt")) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "SHA-256 is right");
            check(!Bundle.Newer("2.4.2", MainForm.AppVersion) && Bundle.Newer("2.10.0", "2.9.9"), "older versions never count as newer");

            // the installer: a fake download folder, installed twice; the second replaces the first
            string src = Path.Combine(tmp, "download");
            Directory.CreateDirectory(Path.Combine(src, "AddOns", "MilkSuite"));
            File.Copy(Application.ExecutablePath, Path.Combine(src, "MilkSuiteLog.exe"));
            File.WriteAllText(Path.Combine(src, "README.txt"), "readme");
            File.WriteAllText(Path.Combine(src, "AddOns", "MilkSuite", "MilkSuite.toc"), "## Version: " + MainForm.AppVersion + "\n");
            File.WriteAllText(Path.Combine(src, "stray.txt"), "not part of the app");
            string err;
            check(Installer.Install(src, out err), "installs (" + err + ")");
            check(File.Exists(Installer.Exe) && File.Exists(Path.Combine(Installer.Dir, "AddOns", "MilkSuite", "MilkSuite.toc")) &&
                  File.Exists(Path.Combine(Installer.Dir, "README.txt")) && !File.Exists(Path.Combine(Installer.Dir, "stray.txt")), "the app, its addons and readme went in; nothing else");
            check(Installer.InstalledVersion == MainForm.AppVersion, "the installed version reads back");
            File.WriteAllText(Path.Combine(Installer.Dir, "left-from-old.txt"), "x");
            check(Installer.Install(src, out err) && !File.Exists(Path.Combine(Installer.Dir, "left-from-old.txt")), "a second install replaces the first (" + err + ")");
            check(!Directory.Exists(Installer.Dir + ".old") && !Directory.Exists(Installer.Dir + ".new"), "no leftovers beside it");
            File.WriteAllText(Path.Combine(Installer.Dir, "keep-me.txt"), "x");
            string bad = Path.Combine(tmp, "bad");
            Directory.CreateDirectory(bad);
            check(!Installer.Install(bad, out err) && File.Exists(Path.Combine(Installer.Dir, "keep-me.txt")) && File.Exists(Installer.Exe),
                "a broken download changes nothing: " + err);
            check(!Installer.IsPrivate(Installer.Dir), "a public copy isn't private");
            File.WriteAllText(Path.Combine(src, Installer.ChannelFile), "private copy for friends\n");
            check(Installer.IsPrivate(src), "a copy marked private is private");

            if (args.Length > 3 && File.Exists(args[3]))   // a real "latest release" answer from GitHub, with the repo name swapped in
            {
                try
                {
                    var real = SelfUpdate.Parse(File.ReadAllText(args[3]));
                    check(real != null && real.Notes.Length > 0, "a real GitHub answer is read: " + (real == null ? "nothing" : real.Version + ", " + real.ZipName));
                }
                catch (Exception ex) { check(false, "a real GitHub answer: " + ex.Message); }
            }
            if (args.Length > 2 && args[2] == "online")
            {
                try
                {
                    var live = SelfUpdate.Check();
                    check(live == null || Bundle.Newer(live.Version, MainForm.AppVersion), "GitHub answers: " + (live == null ? "nothing newer" : live.Version));
                }
                catch (Exception ex) { check(false, "GitHub check: " + ex.Message); }
            }
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }

        static int ReportTest(string[] args)
        {
            string dir = args[1], account = args[2], user = args[3];
            var store = new Store(Path.Combine(dir, "collected.json"));
            for (int k = 4; k < args.Length; k++) store.Import(File.ReadAllText(args[k], new UTF8Encoding(false)), account);
            var r = Reporter.Build(store, MainForm.AppVersion, "GoldTrail", "Gold summary is way off for " + user + "'s Milkman\nsecond line",
                "1. Log in\n2. Open /gold", true, user, "MilkSuite report test.txt");
            File.WriteAllText(Path.Combine(dir, "report-url.txt"), r.Url);
            File.WriteAllText(Path.Combine(dir, "report-log.txt"), r.FullLog ?? "");
            Console.WriteLine("url length " + r.Url.Length + ", log lines in link " + r.LogLinesInLink);
            return 0;
        }

        // MilkSuiteLog.exe --selftest <data dir> <account> <MilkSuite.lua> [<MilkSuite.lua> ...]
        // Imports each file in turn (like a reload each) and prints the results and exports.
        static int SelfTest(string[] args)
        {
            string dir = args[1], account = args[2];
            var store = new Store(Path.Combine(dir, "collected.json"));
            for (int k = 3; k < args.Length; k++)
            {
                if (args[k] == "--fresh") { Console.WriteLine("start fresh -> " + Path.GetFileName(store.StartFresh(Path.Combine(dir, "Archive")))); continue; }
                if (args[k] == "--markexport") { store.Data.LastExportAdded = store.Data.AddedCounter; Console.WriteLine("marked export"); continue; }
                var res = store.Import(File.ReadAllText(args[k], new UTF8Encoding(false)), account);
                Console.WriteLine(string.Format("{0}: found={1} added={2} updated={3} newErrors={4} lost={5} error={6}",
                    Path.GetFileName(args[k]), res.Found, res.Added, res.Updated, res.NewErrors, res.Lost, res.Error ?? "-"));
                store.Save();
            }
            // reload from disk to prove the saved collection round-trips
            store = new Store(Path.Combine(dir, "collected.json"));
            Console.WriteLine("total lines: " + store.Data.Entries.Count + ", sessions: " + store.Data.Sessions.Count);
            File.WriteAllText(Path.Combine(dir, "export-all.txt"), Exporter.Build(store, ExportKind.Everything, "test"));
            File.WriteAllText(Path.Combine(dir, "export-errors.txt"), Exporter.Build(store, ExportKind.ErrorsOnly, "test"));
            File.WriteAllText(Path.Combine(dir, "export-new.txt"), Exporter.Build(store, ExportKind.SinceLastExport, "test"));
            return 0;
        }
    }
}
