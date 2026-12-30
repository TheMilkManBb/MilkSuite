using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>Self-tests for the Stream Dock link: MilkSuiteLog.exe --docktest.</summary>
    static class DockTests
    {
        static int fails;
        static void Check(bool ok, string what)
        {
            Console.WriteLine((ok ? "ok:   " : "FAIL: ") + what);
            if (!ok) fails++;
        }
        static List<MiniStrip.Record> Page(int p) { return new List<MiniStrip.Record> { new MiniStrip.Record { Type = 1, Page = p } }; }

        static byte[] Zip(Dictionary<string, string> files)
        {
            using (var ms = new MemoryStream())
            {
                using (var z = new ZipArchive(ms, ZipArchiveMode.Create, true))
                    foreach (var kv in files)
                        using (var w = new StreamWriter(z.CreateEntry(kv.Key).Open())) w.Write(kv.Value);
                return ms.ToArray();
            }
        }

        public static int Run(string sampleOut = null)
        {
            // The knob or button picks a page; the game's page button still wins when pressed.
            var st = new MiniState();
            st.Apply(Page(1));
            st.SetPage(2);
            Check(st.Page == 2, "the Stream Dock can switch the mini screen to Gold");
            st.Apply(Page(1)); st.Apply(Page(1));
            Check(st.Page == 2, "the game repeating its page doesn't undo the Stream Dock's choice");
            st.Apply(Page(3));
            Check(st.Page == 3, "pressing the page button in the game still switches it");
            st.SetPage(7);
            Check(st.Page == 3, "a page that doesn't exist is ignored");

            // What the plugin is told.
            st = new MiniState();
            st.Apply(new List<MiniStrip.Record> {
                new MiniStrip.Record { Type = 1, Page = 1 }, new MiniStrip.Record { Type = 2, Copper = 1234567 },
                new MiniStrip.Record { Type = 3, Bag = 0, Slots = 16 }, new MiniStrip.Record { Type = 3, Bag = 1, Slots = 10, ItemId = 4500 },
                new MiniStrip.Record { Type = 4, Bag = 0, Slot = 1, ItemId = 2287, Count = 3, Quality = 1 },
                new MiniStrip.Record { Type = 4, Bag = 1, Slot = 4, ItemId = 117, Count = 1, Quality = 1 } });
            st.Seen(DateTime.Now);
            var info = DockLink.Info(st, 1200000, new DateTime(2026, 12, 30, 12, 0, 0, DateTimeKind.Utc));
            if (sampleOut != null) DockLink.Write(sampleOut, DockLink.Info(st, 1200000, DateTime.UtcNow));
            Check((long)info["copper"] == 1234567, "gold is shared");
            Check(info["today"] != null && (long)info["today"] == 34567, "today's gold change is shared");
            Check((int)info["free"] == 24 && (int)info["total"] == 26, "free bag slots and total are shared");
            Check((bool)info["live"] && (int)info["page"] == 1, "live and the page are shared");
            Check(!info.ContainsKey("slots") && !info.ContainsKey("bags"), "what's in the bags is not shared");
            Check((bool)DockLink.Info(new MiniState(), null, DateTime.UtcNow, true)["wow"] && !(bool)DockLink.Info(new MiniState(), null, DateTime.UtcNow, false)["wow"], "says whether the WoW window is found");
            Check(DockLink.Info(st, null, DateTime.UtcNow)["today"] == null, "no GoldTrail day start: no today figure");
            var empty = DockLink.Info(new MiniState(), null, DateTime.UtcNow);
            Check((long)empty["copper"] == -1 && (int)empty["total"] == 0 && !(bool)empty["live"], "before WoW is seen: nothing known");

            string dir = Path.Combine(Path.GetTempPath(), "docktest-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(dir);
            try
            {
                string file = Path.Combine(dir, "dock.json");
                DockLink.Write(file, info);
                string text = File.ReadAllText(file);
                Check(text.Contains("\"copper\":1234567") && text.Contains("\"free\":24") && text.Contains("\"updated\""), "dock.json is written");
                Check(!File.Exists(file + ".tmp"), "no half-written file is left behind");

                // Page requests from the plugin.
                string req = Path.Combine(dir, "dock-request.txt");
                string last = null;
                Check(DockLink.ReadRequest(req, ref last) == 0, "no request file: nothing to do");
                File.WriteAllText(req, "2 abc");
                Check(DockLink.ReadRequest(req, ref last) == 2, "a request for the Gold page is read");
                Check(DockLink.ReadRequest(req, ref last) == 0, "the same request is only done once");
                File.WriteAllText(req, "3 abd");
                Check(DockLink.ReadRequest(req, ref last) == 3, "a new request is read");
                File.WriteAllText(req, "junk"); Check(DockLink.ReadRequest(req, ref last) == 0, "junk is ignored");
                File.WriteAllText(req, "8 zzz"); Check(DockLink.ReadRequest(req, ref last) == 0, "a page that doesn't exist is ignored");

                // Installing the plugin.
                string root = Path.Combine(dir, "plugins");
                string name = DockLink.PluginFolder;
                Directory.CreateDirectory(Path.Combine(root, name, "old"));
                File.WriteAllText(Path.Combine(root, name, "old", "stale.txt"), "x");
                string msg = DockLink.Install(Zip(new Dictionary<string, string> { { name + "/manifest.json", "{}" }, { name + "/plugin/index.js", "//" } }), root);
                Check(msg == null, "the plugin installs");
                Check(File.Exists(Path.Combine(root, name, "manifest.json")) && File.Exists(Path.Combine(root, name, "plugin", "index.js")), "its files are in the plugins folder");
                Check(!Directory.Exists(Path.Combine(root, name, "old")), "an older copy is replaced, not mixed in");
                msg = DockLink.Install(Zip(new Dictionary<string, string> { { name + "/../evil.txt", "x" }, { name + "/manifest.json", "{}" } }), root);
                Check(msg != null && !File.Exists(Path.Combine(root, "evil.txt")), "a file aiming outside the plugin's folder is refused");
                Check(File.Exists(Path.Combine(root, name, "manifest.json")), "a refused install leaves the working copy alone");
                Check(DockLink.Install(new byte[] { 1, 2, 3 }, root) != null, "a broken plugin file is refused");
            }
            finally { try { Directory.Delete(dir, true); } catch { } }

            var bundled = DockLink.PluginBytes();
            Check(bundled != null && bundled.Length > 1000, "the Stream Dock plugin is inside the app");
            if (bundled != null)
                using (var z = new ZipArchive(new MemoryStream(bundled)))
                    Check(z.GetEntry(DockLink.PluginFolder + "/manifest.json") != null && z.GetEntry(DockLink.PluginFolder + "/plugin/index.js") != null, "it has its manifest and program");

            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }
    }
}
