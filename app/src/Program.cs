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
            if (args.Length > 0 && args[0] == "--reporttest") return ReportTest(args);
            if (args.Length > 0 && args[0] == "--othertest") return OtherTest(args);
            if (args.Length > 0 && args[0] == "--recipetest") return RecipeTest(args);
            if (args.Length > 0 && args[0] == "--convertertest") return ConverterTest(args);
            if (args.Length > 0 && args[0] == "--uitest") return UiTest(args);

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
                bool first = Own(mutex, args.Contains("--updated") ? 15000 : 0);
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
            Console.WriteLine("kept sounds=" + r.KeptSounds + " images=" + r.KeptImages + " library=" + r.KeptLibrary + " gold=" + r.KeptGoldPictures + " backup=" + (r.Backup ?? "-"));
            int n;
            Console.WriteLine(Updater.CopyOldMemeBoard(a, out n));
            Console.WriteLine(Updater.CopyOldGoldTrail(a, out n));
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
