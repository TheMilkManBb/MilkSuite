using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    // The new look (app\ui in an Edge view) and the Parts page. The classic
    // controls stay underneath: they hold the filter and search, and they're
    // what you see if this PC has no Edge viewer or you pick the classic look.
    public sealed partial class MainForm
    {
        WebUi web;
        Converter embedded;   // the converter shown on the MemeBoard page
        readonly ToolStripMenuItem classicItem = new ToolStripMenuItem("Classic look");

        async void StartWeb()
        {
            if (settings.ClassicLook || web != null) return;
            web = new WebUi(this);
            web.Command += OnWebCommand;
            web.ConverterUrl = () => embedded != null && !embedded.IsDone ? embedded.Url : null;
            if (!await web.Start()) { web = null; return; }
            web.Show();
            SetFrame(true);
        }

        // ------------------------------------------------------------------
        // The window's frame. The new look draws its own top bar (app\ui), so the
        // plain Windows one is hidden; a thin gold edge is left round the page so
        // the window can still be resized from its sides and corners.
        // ------------------------------------------------------------------
        const int Edge = 4;
        bool themedFrame;

        void SetFrame(bool themed)
        {
            if (themed == themedFrame) return;
            themedFrame = themed;
            SuspendLayout();
            FormBorderStyle = themed ? FormBorderStyle.None : FormBorderStyle.Sizable;
            BackColor = themed ? Color.FromArgb(138, 106, 42) : SystemColors.Control;
            FitFrame();
            ResumeLayout();
        }

        void FitFrame()
        {
            if (!themedFrame) { Padding = new Padding(0); return; }
            // maximised: fill the screen but leave the taskbar showing, with no edge
            MaximizedBounds = Screen.FromHandle(Handle).WorkingArea;
            Padding = WindowState == FormWindowState.Maximized ? new Padding(0) : new Padding(Edge);
            WebPost("win", new Dictionary<string, object> { { "max", WindowState == FormWindowState.Maximized } });
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (themedFrame) FitFrame();
        }

        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ReleaseCapture();
        [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        const int WM_NCHITTEST = 0x84, WM_NCLBUTTONDOWN = 0xA1, HTCAPTION = 2;

        // Drag the window by the page's top bar: hand the mouse to Windows as if the
        // press were on a normal title bar (so snapping to screen edges still works).
        void DragWindow()
        {
            try { ReleaseCapture(); SendMessage(Handle, WM_NCLBUTTONDOWN, (IntPtr)HTCAPTION, IntPtr.Zero); } catch { }
        }

        // Resize from the gold edge round the page: tell Windows which side the mouse is on.
        protected override void WndProc(ref Message m)
        {
            base.WndProc(ref m);
            if (m.Msg != WM_NCHITTEST || !themedFrame || WindowState != FormWindowState.Normal) return;
            long lp = m.LParam.ToInt64();
            var p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
            int g = Edge + 2;
            bool l = p.X < g, r = p.X >= ClientSize.Width - g, t = p.Y < g, b = p.Y >= ClientSize.Height - g;
            int hit = t && l ? 13 : t && r ? 14 : b && l ? 16 : b && r ? 17 : l ? 10 : r ? 11 : t ? 12 : b ? 15 : 0;
            if (hit != 0) m.Result = (IntPtr)hit;
        }

        void SetClassic(bool classic)
        {
            settings.ClassicLook = classic;
            settings.Save(settingsFile);
            classicItem.Checked = classic;
            if (classic) { if (web != null) web.Hide(); SetFrame(false); return; }
            if (web != null) { web.Show(); SetFrame(true); }
            else
            {
                StartWeb();
                Timer t = new Timer { Interval = 8000 };
                t.Tick += (s, e) =>
                {
                    t.Stop(); t.Dispose();
                    if (web == null && !settings.ClassicLook)
                        MessageBox.Show(this, "The new look needs Microsoft Edge WebView2, which isn't on this PC.\n\n" +
                            "Get the \"Evergreen Bootstrapper\" from Microsoft's WebView2 page, then pick this again.", AppName,
                            MessageBoxButtons.OK, MessageBoxIcon.Information);
                };
                t.Start();
            }
        }

        void WebPost(string type, object fields = null)
        {
            if (web != null) web.Post(type, fields);
        }

        // ------------------------------------------------------------------
        // What the page shows
        // ------------------------------------------------------------------
        const int WebRows = 3000;

        void WebLog(bool atTop)
        {
            if (web == null || !web.Ready) return;
            var rows = new List<object>();
            for (int i = view.Count - 1; i >= 0 && rows.Count < WebRows; i--)
            {
                var e = view[i];
                var s = store.GetSession(e);
                rows.Add(new Dictionary<string, object> {
                    { "id", i },
                    { "time", Exporter.Local(e.T).ToString("MMM dd  HH:mm:ss") },
                    { "ch", s != null ? s.Who : "" },
                    { "level", Exporter.LevelText(e) },
                    { "source", e.Source },
                    { "msg", Exporter.OneLine(e.Message) },
                    { "rep", Exporter.CountText(e) },
                    { "kind", e.IsError ? "error" : e.IsGap ? "gap" : e.Level == "debug" ? "debug" : "" },
                });
            }
            web.Post("log", new Dictionary<string, object> { { "rows", rows }, { "total", store.Data.Entries.Count }, { "atTop", atTop } });
            web.Post("counts", new { text = counts.Text });
        }

        void WebWatch()
        {
            WebPost("watch", new { text = watchLabel.Text });
            WebInstalls();
        }

        void WebInstalls()
        {
            if (web == null) return;
            var addons = Updater.FindAddOns(watched);
            string text = addons.Count == 0 ? "Couldn't find your WoW AddOns folder yet. Use \"WoW folder...\" at the bottom left." :
                string.Join("\n", addons.Select(a => a.Label + ": " + (a.Installed != null ? "MilkSuite " + a.Installed : "no MilkSuite yet")));
            web.Post("installs", new { text, bundled = Bundle.AddOnsVersion, app = AppVersion, installed = Installer.RunningInstalled, privateCopy = Installer.ThisIsPrivate });
            string data = string.Join("\n", watched.Select(w =>
            {
                var last = DataBackup.List(dataBackupDir, w).FirstOrDefault();
                return w.Account + ": " + (last == null ? "no backups yet" : "last backup " + last.When.ToString("MMM dd HH:mm"));
            }));
            web.Post("data", new { text = data.Length > 0 ? data : "No WoW accounts found yet." });
        }

        void WebSync()
        {
            WebPost("init", new { version = AppVersion, filter = filter.SelectedIndex, notify = notifyBox.Checked });
            WebPost("status", new { text = status.Text });
            WebWatch();
            WebLog(false);
            WebParts();
        }

        // ------------------------------------------------------------------
        // Parts
        // ------------------------------------------------------------------
        static readonly string[] PartOrder = {
            "MilkSuite", "MilkSuite_Threat", "MilkSuite_Buffer", "MilkSuite_Manager", "MilkSuite_Journey", "MilkSuite_MemeBoard",
            "MilkSuite_GoldTrail", "MilkSuite_Whatsit", "MilkSuite_FrameTune", "MilkSuite_BagSort", "MilkSuite_Journal", "MilkSuite_Finder", "MilkSuite_Emotes", "MilkSuite_MiniScreen", "MilkSuite_Dock", "MilkSuite_Consumables", "MilkSuite_Prices", "MilkTable" };

        sealed class PartInfo
        {
            public string Folder, Name, About;
            public bool Core, On;
            public List<string> InstalledIn = new List<string>();
        }

        /// <summary>Every part you can choose: from the addons that came with the app, else from what's installed.</summary>
        List<PartInfo> Parts(List<AddOnsFolder> addons)
        {
            string from = Bundle.AddOns ?? addons.Where(a => a.Installed != null).Select(a => a.Path).FirstOrDefault();
            var names = from == null ? new List<string> { Updater.AddonName } : Updater.PartsIn(from);
            names = names.Where(n => !n.Equals(Updater.SecretPart, StringComparison.OrdinalIgnoreCase)).ToList();
            if (from != null) names.AddRange(Updater.Extras.Where(x => Directory.Exists(Path.Combine(from, x))));
            names = names.OrderBy(n => { int i = Array.FindIndex(PartOrder, p => p.Equals(n, StringComparison.OrdinalIgnoreCase)); return i < 0 ? 99 : i; })
                         .ThenBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
            var list = new List<PartInfo>();
            foreach (var n in names)
            {
                var about = from == null ? new KeyValuePair<string, string>("MilkSuite core", "") : Updater.About(Path.Combine(from, n));
                bool core = n.Equals(Updater.AddonName, StringComparison.OrdinalIgnoreCase);
                var p = new PartInfo
                {
                    Folder = n, Core = core,
                    Name = core ? "MilkSuite core" : about.Key,
                    About = core ? "The window, saved data and its safeguards. Always installed." : about.Value,
                    On = core || !settings.SkippedParts.Any(x => x.Equals(n, StringComparison.OrdinalIgnoreCase)),
                };
                foreach (var a in addons) if (Directory.Exists(Path.Combine(a.Path, n))) p.InstalledIn.Add(a.Label);
                list.Add(p);
            }
            return list;
        }

        void WebParts()
        {
            if (web == null) return;
            var addons = Updater.FindAddOns(watched);
            var list = Parts(addons).Select(p => new Dictionary<string, object> {
                { "folder", p.Folder }, { "name", p.Name }, { "about", p.About }, { "core", p.Core }, { "on", p.On }, { "installedIn", p.InstalledIn } }).ToList();
            web.Post("parts", new Dictionary<string, object> { { "list", list }, { "many", addons.Count > 1 }, { "canInstall", true } });
        }

        /// <summary>Saves which parts you unticked, then puts in (or takes out) parts to match.</summary>
        void ApplyParts(List<string> skipped)
        {
            settings.SkippedParts = skipped.Where(x => !x.Equals(Updater.AddonName, StringComparison.OrdinalIgnoreCase)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            settings.Save(settingsFile);
            if (Bundle.AddOns != null) { InstallFrom(Bundle.AddOns); WebParts(); return; }
            SetStatus("Saved your choice. It's used the next time you install or update MilkSuite.");
            MessageBox.Show(this, "Saved your choice of parts.\n\nThis copy of the app didn't come with the addons, so nothing changes yet: " +
                "the next time you install or update MilkSuite (drop the .zip on this window), only the parts you ticked go in, and unticked ones are taken out.\n" +
                "Their saved data is kept either way.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
            WebParts();
        }

        /// <summary>The classic look's version of the Parts page.</summary>
        void ChooseParts()
        {
            var parts = Parts(Updater.FindAddOns(watched)).Where(p => !p.Core).ToList();
            using (var f = new Form())
            {
                f.Text = "Choose which parts to install";
                f.Icon = Icon; f.Font = Font;
                f.StartPosition = FormStartPosition.CenterParent;
                f.ClientSize = new Size(640, 380);
                f.MinimizeBox = false; f.MaximizeBox = false;
                var label = new Label { Dock = DockStyle.Top, Height = 48, Padding = new Padding(8, 8, 8, 0),
                    Text = "Only ticked parts go in your AddOns folder, so the others never show up in the game. Unticking one removes it; its saved data is kept." };
                var box = new CheckedListBox { Dock = DockStyle.Fill, CheckOnClick = true, IntegralHeight = false };
                foreach (var p in parts) box.Items.Add(p.Name + "  -  " + p.About, p.On);
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(6) };
                var ok = new Button { Text = "Install chosen parts", DialogResult = DialogResult.OK, AutoSize = true };
                var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
                buttons.Controls.Add(cancel); buttons.Controls.Add(ok);
                f.Controls.Add(box); f.Controls.Add(label); f.Controls.Add(buttons);
                f.AcceptButton = ok; f.CancelButton = cancel;
                if (f.ShowDialog(this) != DialogResult.OK) return;
                ApplyParts(parts.Where((p, i) => !box.GetItemChecked(i)).Select(p => p.Folder).ToList());
            }
        }

        // ------------------------------------------------------------------
        // MemeBoard page: the converter, inside the window
        // ------------------------------------------------------------------
        void WebConverter()
        {
            try
            {
                if (embedded == null || embedded.IsDone)
                    embedded = new Converter(() => Finder.GuessWowFolders().Concat(settings.ExtraFolders), Path.Combine(dataDir, "converter folder.txt"), 47813, true);
                WebPost("converter", new { url = "https://" + WebUi.ConverterHost + "/" });
            }
            catch (Exception ex)
            {
                WebPost("converter", new { url = (string)null, error = "Couldn't start the converter: " + ex.Message });
            }
        }

        // ------------------------------------------------------------------
        // Buttons on the page
        // ------------------------------------------------------------------
        void OnWebCommand(Dictionary<string, object> m, string[] files)
        {
            string cmd = WebUi.Str(m, "cmd");
            switch (cmd)
            {
                case "ready": WebSync(); if (themedFrame) FitFrame(); break;
                case "page":
                    string page = WebUi.Str(m, "name");
                    if (page == "meme") WebConverter();
                    else if (page == "parts") WebParts();
                    else if (page == "backups" || page == "updates") WebInstalls();
                    else if (page == "mini") WebMini();
                    else if (page == "dock") WebDock();
                    break;
                case "refresh": Collect(false); RefreshView(false); WebInstalls(); break;
                case "parts": WebParts(); break;
                case "miniSet": MiniSet(m); break;
                case "miniIdentify": MiniIdentify(); break;
                case "miniShot": MiniShot(); break;
                case "dockSet": DockSet(m); break;
                case "dockInstall": DockInstall(); break;
                case "applyParts": ApplyParts(WebUi.List(m, "skipped")); break;
                case "filter": int fv = WebUi.Int(m, "value"); if (fv >= 0 && fv < filter.Items.Count) filter.SelectedIndex = fv; break;
                case "search": search.Text = WebUi.Str(m, "value") ?? ""; break;
                case "notify": notifyBox.Checked = WebUi.Bool(m, "on"); break;
                case "details":
                    int i = WebUi.Int(m, "index");
                    if (i >= 0 && i < view.Count) WebPost("details", new { text = Describe(view[i], true).Replace("\r\n", "\n") });
                    break;
                case "copyText": try { Clipboard.SetText(WebUi.Str(m, "text") ?? ""); SetStatus("Copied."); } catch { } break;
                case "export":
                    string kind = WebUi.Str(m, "kind");
                    Export(kind == "errors" ? ExportKind.ErrorsOnly : kind == "since" ? ExportKind.SinceLastExport : ExportKind.Everything, WebUi.Str(m, "copy") == "1");
                    break;
                case "openLogs": OpenFolder(logsDir); break;
                case "startFresh": StartFresh(); break;
                case "pickFolder": PickFolder(); break;
                case "classic": SetClassic(true); break;
                case "winDrag": DragWindow(); break;
                case "winMin": WindowState = FormWindowState.Minimized; break;
                case "winMax": WindowState = WindowState == FormWindowState.Maximized ? FormWindowState.Normal : FormWindowState.Maximized; break;
                case "winClose": Close(); break;
                case "backupNow": BackUpDataNow(); WebInstalls(); break;
                case "restoreData": RestoreData(); WebInstalls(); break;
                case "openDataBackups": OpenFolder(dataBackupDir); break;
                case "rollBack": RollBack(); WebParts(); break;
                case "openAddonBackups": OpenFolder(backupDir); break;
                case "installBundled": if (Bundle.AddOns != null) InstallFrom(Bundle.AddOns); break;
                case "appUpdate": CheckAppUpdate(true); break;
                case "appInstall": InstallThisApp(); break;
                case "installZip": PickAndInstall(false); WebParts(); break;
                case "installFolder": PickAndInstall(true); WebParts(); break;
                case "otherZip": PickAndInstallOther(false); break;
                case "otherFolder": PickAndInstallOther(true); break;
                case "copyOldMeme": CopyOldMemeBoard(true); break;
                case "removeOld": RemoveOldAddons(true); break;
                case "report": ReportOnGitHub(); break;
                case "shareRecipes": ShareRecipes(); break;
                case "saveFinder": SaveFinderList(); break;
                case "gamesOpen": GamesOpen(); break;
                case "gamesSave": GamesSave(WebUi.Str(m, "text")); break;
                case "gamesWrite": GamesWrite(WebUi.List(m, "keys"), WebUi.List(m, "texts")); break;
                case "gamesName": GamesName(WebUi.Str(m, "name")); break;
                case "coopHost": CoopHost(WebUi.Str(m, "name")); break;
                case "coopOutside": CoopOutside(); break;
                case "coopJoin": CoopJoin(WebUi.Str(m, "address"), WebUi.Str(m, "name")); break;
                case "coopSend": CoopSend(WebUi.Str(m, "to"), WebUi.Str(m, "text")); break;
                case "coopLeave": CoopLeave(); WebPost("coop", new Dictionary<string, object> { { "state", "off" } }); break;
                case "coopKick": if (coop != null && coop.Hosting) coop.Kick(WebUi.Str(m, "id")); break;
                case "drop": if (files.Length > 0) BeginInvoke((Action)(() => InstallFrom(files[0]))); break;
            }
        }
    }
}
