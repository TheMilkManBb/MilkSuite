using System;
using System.Linq;
using System.Collections.Generic;
using System.IO;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    // The Stream Dock (VSDinside / MiraBox N4): shares what the game's Stream Dock part sends
    // (gold, XP, mail and more) with the MilkSuite plugin in VSD Craft, draws its icon buttons,
    // and presses the game keys its buttons ask for, only while WoW is in front.
    public sealed partial class MainForm
    {
        Timer dockTimer;
        string dockLastRequest, dockNote = "";
        long? dockDayStart;
        DateTime dockGoldRead;

        string DockFile { get { return Path.Combine(Embedded.Root, "dock.json"); } }
        string DockRequestFile { get { return Path.Combine(Embedded.Root, "dock-request.txt"); } }

        void StartDock()
        {
            try
            {
                EnsureMiniReader();
                miniReader.Start();
                if (dockTimer == null)
                {
                    // A request left from before doesn't count.
                    DockLink.ReadRequest(DockRequestFile, ref dockLastRequest);
                    dockTimer = new Timer { Interval = 250 };
                    dockTimer.Tick += (s, e) => DockTick();
                }
                dockTimer.Start();
            }
            catch { }
        }

        void StopDock()
        {
            try
            {
                if (dockTimer != null) dockTimer.Stop();
                if (miniReader != null && !settings.MiniOn) miniReader.Stop();
                if (File.Exists(DockFile)) File.Delete(DockFile);
            }
            catch { }
        }

        int dockTicks;
        void DockTick()
        {
            if (miniReader == null) return;
            var keys = DockLink.ReadRequest(DockRequestFile, ref dockLastRequest);
            if (keys != null) DockLink.Press(keys, miniReader.WowWindow);
            if (keys == null && ++dockTicks % 4 != 0) return;   // otherwise once a second
            var now = DateTime.Now;
            var st = miniReader.Dock;
            long copper;
            lock (st.Lock) copper = st.Copper;
            if (copper >= 0 && (now - dockGoldRead).TotalSeconds >= 60)
            {
                dockGoldRead = now;
                try
                {
                    string file = NewestSavedData();
                    var g = file == null ? null : MiniGold.Read(file, copper, now);
                    dockDayStart = g != null && g["dayStart"] != null ? (long?)Convert.ToInt64(g["dayStart"]) : null;
                }
                catch { dockDayStart = null; }
            }
            DockLink.Write(DockFile, DockLink.Info(st, dockDayStart, miniReader.WowFound, DateTime.UtcNow));
            try { DockIcons.WriteAll(Embedded.Root, st, miniReader.WowFound); } catch { }
            // Your WoW key bindings, kept by the game at logout or /reload, for the Game key buttons' names and icons.
            if (dockTicks % 20 == 0) { try { DockBinds.Update(Embedded.Root, watched.Select(w => w.File).ToList()); } catch { } }
        }

        Dictionary<string, object> DockInfo()
        {
            string root = DockLink.PluginsRoot();
            return new Dictionary<string, object> {
                { "on", settings.DockOn },
                { "craft", Directory.Exists(Path.GetDirectoryName(root)) },
                { "installed", File.Exists(Path.Combine(root, DockLink.PluginFolder, "manifest.json")) },
                { "note", dockNote },
                { "binds", DockBinds.LastSummary } };
        }

        void DockSet(Dictionary<string, object> m)
        {
            if (m.ContainsKey("on")) settings.DockOn = WebUi.Bool(m, "on");
            settings.Save(settingsFile);
            dockNote = "";
            if (settings.DockOn) StartDock(); else StopDock();
            WebDock();
        }

        bool dockLiveShown, dockWowShown;
        void WebDock()
        {
            var info = DockInfo();
            dockLiveShown = miniReader != null && settings.DockOn && miniReader.Dock.Live;
            dockWowShown = miniReader != null && miniReader.WowFound;
            info["live"] = dockLiveShown;
            info["wow"] = dockWowShown;
            WebPost("dock", info);
        }

        void DockInstall()
        {
            string root = DockLink.PluginsRoot();
            var bytes = DockLink.PluginBytes();
            var parts = DockLink.PluginBytes(DockLink.PartsFolder);
            if (bytes == null) dockNote = "This copy of the app has no Stream Dock plugin inside.";
            else if (!Directory.Exists(Path.GetDirectoryName(root))) dockNote = "VSD Craft isn't installed on this PC (or hasn't been opened yet). Install it from VSDinside, open it once, then try again.";
            else
            {
                Directory.CreateDirectory(root);
                string err = DockLink.Install(bytes, root);
                if (err == null && parts != null) err = DockLink.Install(parts, root, DockLink.PartsFolder);
                dockNote = err ?? "Installed. Close and reopen VSD Craft to see MilkSuite (the in-game buttons) and MilkSuite parts (a button for each page) in its list.";
                if (err == null && !settings.DockOn) { settings.DockOn = true; settings.Save(settingsFile); StartDock(); }
            }
            WebDock();
        }
    }
}
