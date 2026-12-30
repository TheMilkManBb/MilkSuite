using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    public sealed partial class MainForm : Form
    {
        public const string AppName = "MilkSuite Log";
        public static readonly string AppVersion = "2.5.8.1";
        public static string OnlyWow;

        readonly string logsDir, dataDir, archiveDir, backupDir, settingsFile;
        readonly Store store;
        readonly Settings settings;
        readonly bool startHidden;
        bool reallyExit;
        Converter converter;

        string dataBackupDir;
        List<Watched> watched = new List<Watched>();
        readonly List<FileSystemWatcher> fsws = new List<FileSystemWatcher>();
        readonly System.Windows.Forms.Timer debounce = new System.Windows.Forms.Timer { Interval = 2000 };
        readonly System.Windows.Forms.Timer poll = new System.Windows.Forms.Timer { Interval = 15000 };

        // UI
        readonly NotifyIcon tray = new NotifyIcon();
        readonly ListView list = new ListView();
        readonly ComboBox filter = new ComboBox();
        readonly TextBox search = new TextBox();
        readonly Label watchLabel = new Label();
        readonly Label emptyLabel = new Label();
        readonly ToolStripStatusLabel status = new ToolStripStatusLabel();
        readonly ToolStripStatusLabel counts = new ToolStripStatusLabel();
        readonly ToolTip tips = new ToolTip();
        readonly ToolStripMenuItem startupItem = new ToolStripMenuItem("Start with Windows");
        readonly CheckBox notifyBox = new CheckBox();
        List<Entry> view = new List<Entry>();
        string lastCollected = "";

        static readonly Color ErrorBack = Color.FromArgb(255, 232, 232);
        static readonly Color ErrorFore = Color.FromArgb(150, 0, 0);
        static readonly Color GapBack = Color.FromArgb(255, 243, 214);
        static readonly Color DebugFore = Color.FromArgb(120, 120, 120);

        public static Icon AppIcon()
        {
            try
            {
                using (var s = typeof(MainForm).Assembly.GetManifestResourceStream("hearthstone.ico"))
                    if (s != null) return new Icon(s);
            }
            catch { }
            return SystemIcons.Application;
        }

        public MainForm(bool startHidden, string dataRoot = null)
        {
            this.startHidden = startHidden;
            logsDir = dataRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "MilkSuite Logs");
            dataDir = Path.Combine(logsDir, "App data");
            archiveDir = Path.Combine(logsDir, "Archive");
            backupDir = Path.Combine(logsDir, "Addon backups");
            dataBackupDir = Path.Combine(logsDir, "Data backups");
            settingsFile = Path.Combine(dataDir, "settings.json");
            Directory.CreateDirectory(dataDir);
            settings = Settings.Load(settingsFile);
            store = new Store(Path.Combine(dataDir, "collected.json"));

            BuildUi();
            debounce.Tick += (s, e) => { debounce.Stop(); Collect(false); };
            poll.Tick += (s, e) => Collect(false);
        }

        // ------------------------------------------------------------------
        // Window
        // ------------------------------------------------------------------
        void BuildUi()
        {
            Text = AppName + " " + AppVersion;
            Icon = AppIcon();
            Font = new Font("Segoe UI", 9f);
            AutoScaleMode = AutoScaleMode.Font;
            ClientSize = new Size(1270, 640);
            MinimumSize = new Size(800, 420);
            StartPosition = FormStartPosition.CenterScreen;

            // --- header ---------------------------------------------------
            var header = new Panel { Dock = DockStyle.Top, Height = 46, Padding = new Padding(10, 8, 10, 4) };
            var logo = new PictureBox { Image = new Icon(Icon, 32, 32).ToBitmap(), SizeMode = PictureBoxSizeMode.Zoom, Size = new Size(32, 32), Location = new Point(10, 7) };
            var title = new Label { Text = AppName, AutoSize = true, Font = new Font("Segoe UI", 13f, FontStyle.Bold), Location = new Point(48, 10) };
            var pick = new Button { Text = "WoW folder...", AutoSize = true, Anchor = AnchorStyles.Top | AnchorStyles.Right };
            pick.Click += (s, e) => PickFolder();
            tips.SetToolTip(pick, "Pick your World of Warcraft folder if it wasn't found, or to add another one.");
            watchLabel.AutoSize = false;
            watchLabel.AutoEllipsis = true;
            watchLabel.TextAlign = ContentAlignment.MiddleLeft;
            watchLabel.ForeColor = Color.FromArgb(70, 70, 70);
            watchLabel.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            header.Controls.AddRange(new Control[] { logo, title, watchLabel, pick });
            header.Layout += (s, e) =>
            {
                pick.Location = new Point(header.ClientSize.Width - pick.Width - 10, 10);
                int x = title.Right + 16;
                watchLabel.SetBounds(x, 12, Math.Max(50, pick.Left - x - 10), 22);
            };

            // --- toolbar --------------------------------------------------
            // moves to a second row when the window is too narrow for one
            var bar = new FlowLayoutPanel { Dock = DockStyle.Top, AutoSize = true, Padding = new Padding(8, 4, 8, 2), WrapContents = true };
            filter.DropDownStyle = ComboBoxStyle.DropDownList;
            filter.Items.AddRange(new object[] { "Everything", "Errors only", "Errors and debug", "Hide debug lines" });
            filter.SelectedIndex = Math.Max(0, Math.Min(3, settings.Filter));
            filter.Width = 140;
            filter.SelectedIndexChanged += (s, e) => { settings.Filter = filter.SelectedIndex; settings.Save(settingsFile); RefreshView(false); };
            search.Width = 220;
            search.TextChanged += (s, e) => RefreshView(false);
            tips.SetToolTip(search, "Search messages, sources, characters and zones.");

            var export = new Button { Text = "Export \u25BE", AutoSize = true };
            var exportMenu = new ContextMenuStrip();
            exportMenu.Items.Add("Everything", null, (s, e) => Export(ExportKind.Everything, false));
            exportMenu.Items.Add("Errors only", null, (s, e) => Export(ExportKind.ErrorsOnly, false));
            exportMenu.Items.Add("New since the last export", null, (s, e) => Export(ExportKind.SinceLastExport, false));
            exportMenu.Items.Add(new ToolStripSeparator());
            exportMenu.Items.Add("Copy everything to the clipboard", null, (s, e) => Export(ExportKind.Everything, true));
            exportMenu.Items.Add("Copy errors to the clipboard", null, (s, e) => Export(ExportKind.ErrorsOnly, true));
            export.Click += (s, e) => exportMenu.Show(export, new Point(0, export.Height));
            tips.SetToolTip(export, "Save everything collected so far into one text file you can share.");

            var open = new Button { Text = "Open logs folder", AutoSize = true };
            open.Click += (s, e) => OpenFolder(logsDir);
            var fresh = new Button { Text = "Start fresh", AutoSize = true };
            fresh.Click += (s, e) => StartFresh();
            tips.SetToolTip(fresh, "Put what's collected in the Archive folder and start an empty collection.");

            var update = new Button { Text = "Update addon \u25BE", AutoSize = true };
            var updateMenu = new ContextMenuStrip();
            if (Bundle.AddOns != null)
                updateMenu.Items.Add("Install the addons that came with this app (" + Bundle.AddOnsVersion + ")", null, (s, e) => InstallFrom(Bundle.AddOns));
            updateMenu.Items.Add("Choose which parts to install...", null, (s, e) => ChooseParts());
            updateMenu.Items.Add("Install from a .zip...", null, (s, e) => PickAndInstall(false));
            updateMenu.Items.Add("Install from a folder...", null, (s, e) => PickAndInstall(true));
            updateMenu.Items.Add(new ToolStripSeparator());
            updateMenu.Items.Add("Install another addon (.zip)...", null, (s, e) => PickAndInstallOther(false));
            updateMenu.Items.Add("Install another addon from a folder...", null, (s, e) => PickAndInstallOther(true));
            updateMenu.Items.Add(new ToolStripSeparator());
            updateMenu.Items.Add("Go back to a backup...", null, (s, e) => RollBack());
            updateMenu.Items.Add(new ToolStripSeparator());
            updateMenu.Items.Add("Check for a newer MilkSuite Log...", null, (s, e) => CheckAppUpdate(true));
            if (!Installer.RunningInstalled)
                updateMenu.Items.Add("Install this app on this PC (shortcuts)...", null, (s, e) => InstallThisApp());
            updateMenu.Items.Add("Open backups folder", null, (s, e) => OpenFolder(backupDir));
            updateMenu.Items.Add(new ToolStripSeparator());
            updateMenu.Items.Add("Copy my files from the old MemeBoard / GoldTrail addons", null, (s, e) => CopyOldMemeBoard(true));
            updateMenu.Items.Add("Remove the old separate addons MilkSuite replaced...", null, (s, e) => RemoveOldAddons(true));
            update.Click += (s, e) => updateMenu.Show(update, new Point(0, update.Height));

            var dataBtn = new Button { Text = "Data backups \u25BE", AutoSize = true };
            var dataMenu = new ContextMenuStrip();
            dataMenu.Items.Add("Back up now", null, (s, e) => BackUpDataNow());
            dataMenu.Items.Add("Restore a backup...", null, (s, e) => RestoreData());
            dataMenu.Items.Add("Open data backups folder", null, (s, e) => OpenFolder(dataBackupDir));
            dataBtn.Click += (s, e) => dataMenu.Show(dataBtn, new Point(0, dataBtn.Height));
            tips.SetToolTip(update, "Install a new MilkSuite .zip (or drop it on this window). " +
                "Your MemeBoard sounds and pictures and your GoldTrail pictures are kept, and the old version is backed up first.\n" +
                "It also installs other addons: Update addon > Install another addon, or drop their .zip here.");

            notifyBox.Text = "Pop up on new errors";
            notifyBox.AutoSize = true;
            notifyBox.Checked = settings.NotifyErrors;
            notifyBox.Margin = new Padding(12, 6, 3, 3);
            notifyBox.CheckedChanged += (s, e) => { settings.NotifyErrors = notifyBox.Checked; settings.Save(settingsFile); };

            bar.Controls.Add(new Label { Text = "Show", AutoSize = true, Margin = new Padding(3, 7, 3, 3) });
            bar.Controls.Add(filter);
            bar.Controls.Add(new Label { Text = "Search", AutoSize = true, Margin = new Padding(12, 7, 3, 3) });
            bar.Controls.Add(search);
            bar.Controls.Add(new Label { Width = 8 });
            bar.Controls.Add(export);
            bar.Controls.Add(open);
            bar.Controls.Add(fresh);
            bar.Controls.Add(update);
            bar.Controls.Add(dataBtn);
            var conv = new Button { Text = "MemeBoard Converter", AutoSize = true };
            conv.Click += (s, e) => OpenConverter();
            tips.SetToolTip(conv, "Turn any sound, video or picture into a file MemeBoard can use. It saves straight into the addon.");
            bar.Controls.Add(conv);
            var report = new Button { Text = "Report on GitHub", AutoSize = true };
            report.Click += (s, e) => ReportOnGitHub();
            tips.SetToolTip(report, "Open a bug report on MilkSuite's GitHub page with your versions, recent errors and log filled in. " +
                "Character, realm and account names are removed first.");
            bar.Controls.Add(report);
            var shareRecipes = new Button { Text = "Share recipes", AutoSize = true };
            shareRecipes.Click += (s, e) => ShareRecipes();
            tips.SetToolTip(shareRecipes, "Send the recipes Whatsit4 discovered (ones its built-in list doesn't have) to MilkSuite's GitHub, " +
                "so they're added for everyone. Only item names and amounts are sent.");
            bar.Controls.Add(shareRecipes);
            bar.Controls.Add(notifyBox);

            // --- list -----------------------------------------------------
            list.Dock = DockStyle.Fill;
            list.View = View.Details;
            list.FullRowSelect = true;
            list.HideSelection = false;
            list.VirtualMode = true;
            list.Columns.Add("Time", 130);
            list.Columns.Add("Character", 140);
            list.Columns.Add("Level", 56);
            list.Columns.Add("Source", 110);
            list.Columns.Add("Message", 470);
            list.Columns.Add("Repeats", 120);
            list.RetrieveVirtualItem += (s, e) => e.Item = MakeItem(e.ItemIndex);
            list.DoubleClick += (s, e) => ShowDetails();
            list.KeyDown += (s, e) =>
            {
                if (e.Control && e.KeyCode == Keys.C) { CopySelected(); e.Handled = true; }
                if (e.KeyCode == Keys.Enter) { ShowDetails(); e.Handled = true; }
            };
            var listMenu = new ContextMenuStrip();
            listMenu.Items.Add("Details...", null, (s, e) => ShowDetails());
            listMenu.Items.Add("Copy line(s)", null, (s, e) => CopySelected());
            list.ContextMenuStrip = listMenu;

            emptyLabel.Text = "Nothing collected yet.\n\nIn WoW, type /reload (or /milk sendlog, or click \"Send to app\" on MilkSuite's Debug tab).\n" +
                              "WoW saves the log when you reload, log out or exit, and it shows up here.\n\n" +
                              "Tip: drop a MilkSuite .zip on this window to install or update the addon.";
            emptyLabel.TextAlign = ContentAlignment.MiddleCenter;
            emptyLabel.ForeColor = Color.Gray;
            emptyLabel.BackColor = SystemColors.Window;
            emptyLabel.Dock = DockStyle.Fill;
            emptyLabel.Font = new Font("Segoe UI", 10.5f);

            var listHost = new Panel { Dock = DockStyle.Fill };
            listHost.Controls.Add(list);
            listHost.Controls.Add(emptyLabel);
            emptyLabel.BringToFront();

            // --- status ---------------------------------------------------
            var strip = new StatusStrip();
            status.Spring = true;
            status.TextAlign = ContentAlignment.MiddleLeft;
            strip.Items.Add(status);
            strip.Items.Add(counts);

            Controls.Add(listHost);
            Controls.Add(bar);
            Controls.Add(header);
            Controls.Add(strip);

            // --- tray -----------------------------------------------------
            tray.Icon = Icon;
            tray.Text = AppName;
            var menu = new ContextMenuStrip();
            menu.Items.Add("Open " + AppName, null, (s, e) => ShowMain());
            menu.Items.Add("Export everything", null, (s, e) => Export(ExportKind.Everything, false));
            menu.Items.Add("Export errors only", null, (s, e) => Export(ExportKind.ErrorsOnly, false));
            menu.Items.Add("MemeBoard Converter", null, (s, e) => OpenConverter());
            classicItem.Checked = settings.ClassicLook;
            classicItem.Click += (s, e) => SetClassic(!settings.ClassicLook);
            menu.Items.Add(classicItem);
            menu.Items.Add("Open logs folder", null, (s, e) => OpenFolder(logsDir));
            menu.Items.Add("Report a problem on GitHub...", null, (s, e) => { ShowMain(); ReportOnGitHub(); });
            menu.Items.Add("Share Whatsit4 recipes on GitHub...", null, (s, e) => { ShowMain(); ShareRecipes(); });
            menu.Items.Add("Save my Finder list...", null, (s, e) => { ShowMain(); SaveFinderList(); });
            menu.Items.Add(new ToolStripSeparator());
            startupItem.Checked = Startup.IsOn();
            startupItem.Click += (s, e) => { Startup.Set(!Startup.IsOn()); startupItem.Checked = Startup.IsOn(); };
            menu.Items.Add(startupItem);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Exit", null, (s, e) => ExitApp());
            tray.ContextMenuStrip = menu;
            tray.DoubleClick += (s, e) => ShowMain();
            tray.BalloonTipClicked += (s, e) => ShowMain();
            tray.Visible = true;

            // drop a .zip or folder anywhere on the window to install it
            AllowDrop = true;
            foreach (Control c in new Control[] { this, list, emptyLabel, listHost })
            {
                c.AllowDrop = true;
                c.DragEnter += (s, e) => { e.Effect = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Copy : DragDropEffects.None; };
                c.DragDrop += (s, e) =>
                {
                    var files = e.Data.GetData(DataFormats.FileDrop) as string[];
                    if (files != null && files.Length > 0) BeginInvoke((Action)(() => InstallFrom(files[0])));
                };
            }

            Shown += (s, e) => Begin();
            if (startHidden) Load += (s, e) => Begin();
        }

        bool begun;
        void Begin()
        {
            if (begun) return;
            begun = true;
            RefreshView(true);
            StartWeb();
            if (settings.MiniOn) StartMini(settings.MiniScreen);
            if (settings.DockOn) StartDock();
            SetStatus("Looking for your WoW folder...");
            FindAndWatch();
            poll.Start();
        }

        protected override void SetVisibleCore(bool value)
        {
            if (startHidden && !IsHandleCreated)
            {
                CreateHandle();
                value = false;
                Begin();
            }
            base.SetVisibleCore(value);
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (!reallyExit && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true;
                Hide();
                if (!settings.ToldAboutTray)
                {
                    settings.ToldAboutTray = true;
                    settings.Save(settingsFile);
                    tray.ShowBalloonTip(6000, AppName + " is still running",
                        "It keeps collecting in the background. Right-click the hearthstone by the clock to export or exit.", ToolTipIcon.Info);
                }
                return;
            }
            tray.Visible = false;
            if (converter != null) converter.Quit();
            if (embedded != null) embedded.Quit();
            StopMini();
            if (dockTimer != null) dockTimer.Stop();
            if (miniReader != null) miniReader.Stop();
            try { if (File.Exists(DockFile)) File.Delete(DockFile); } catch { }
            CoopLeave();
            try { store.Save(); } catch { }
            base.OnFormClosing(e);
        }

        // The converter page, in its own window. Its files go straight into MemeBoard.
        void OpenConverter()
        {
            if (web != null && web.Showing) { ShowMain(); WebPost("page", new { name = "meme" }); return; }
            try
            {
                if (converter != null && !converter.IsDone) { converter.OpenWindow(); return; }
                converter = new Converter(() => Finder.GuessWowFolders().Concat(settings.ExtraFolders), Path.Combine(dataDir, "converter folder.txt"));
                SetStatus("MemeBoard Converter is open.");
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "Couldn't open the MemeBoard Converter:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        public void ShowMain()
        {
            Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate();
            BringToFront();
        }

        public void ExitApp()
        {
            reallyExit = true;
            Close();
            Application.Exit();
        }

        void SetStatus(string text) { status.Text = text; WebPost("status", new { text }); }

        // ------------------------------------------------------------------
        // Finding and watching MilkSuite.lua
        // ------------------------------------------------------------------
        void FindAndWatch()
        {
            var extra = settings.ExtraFolders.ToList();
            ThreadPool.QueueUserWorkItem(_ =>
            {
                List<Watched> found;
                try { found = OnlyWow != null ? Finder.FindUnder(OnlyWow) : Finder.FindAll(extra); } catch { found = new List<Watched>(); }
                try { BeginInvoke((Action)(() => Watch(found))); } catch { }
            });
        }

        void Watch(List<Watched> found)
        {
            foreach (var f in fsws) { f.EnableRaisingEvents = false; f.Dispose(); }
            fsws.Clear();
            watched = found;
            foreach (var w in watched)
            {
                try
                {
                    var fsw = new FileSystemWatcher(w.Folder, "MilkSuite.lua")
                    {
                        NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size | NotifyFilters.CreationTime,
                        SynchronizingObject = this,
                    };
                    fsw.Changed += (s, e) => Poke();
                    fsw.Created += (s, e) => Poke();
                    fsw.Renamed += (s, e) => Poke();
                    fsw.EnableRaisingEvents = true;
                    fsws.Add(fsw);
                }
                catch { }
            }
            UpdateWatchLabel();
            WebWatch();
            Collect(true);
            OfferBundled();
            StartAppCheck();
        }

        void Poke() { debounce.Stop(); debounce.Start(); }

        void UpdateWatchLabel()
        {
            if (watched.Count == 0)
            {
                watchLabel.Text = "Couldn't find your WoW folder. Click \"WoW folder...\" and pick it.";
                watchLabel.ForeColor = Color.FromArgb(170, 60, 0);
                tips.SetToolTip(watchLabel, null);
                SetStatus("Not watching anything yet.");
                return;
            }
            int withFile = watched.Count(w => File.Exists(w.File));
            watchLabel.ForeColor = Color.FromArgb(70, 70, 70);
            string names = string.Join(", ", watched.Select(w => w.Account));
            watchLabel.Text = withFile == 0
                ? "Watching " + names + "  (waiting for MilkSuite.lua: /reload in game once)"
                : "Watching " + names;
            tips.SetToolTip(watchLabel, string.Join("\n", watched.Select(w => w.File)));
        }

        static string ReadShared(string file)
        {
            for (int tries = 0; ; tries++)
            {
                try
                {
                    using (var fs = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                    using (var r = new StreamReader(fs, new UTF8Encoding(false)))
                        return r.ReadToEnd();
                }
                catch (IOException)
                {
                    if (tries >= 4) throw;
                    Thread.Sleep(300);
                }
            }
        }

        /// <summary>Reads every watched MilkSuite.lua that changed and adds the new lines.</summary>
        void Collect(bool force)
        {
            int added = 0, updated = 0, newErrors = 0, lost = 0;
            string problem = null, from = null;
            Entry firstError = null;
            foreach (var w in watched)
            {
                FileInfo fi;
                try { fi = new FileInfo(w.File); if (!fi.Exists) continue; } catch { continue; }
                if (!force && fi.LastWriteTimeUtc == w.LastWrite && fi.Length == w.LastSize) continue;
                string text;
                try { text = ReadShared(w.File); }
                catch (Exception ex) { problem = "Couldn't open " + w.Account + "'s MilkSuite.lua yet (" + ex.Message + "). Trying again soon."; continue; }
                long before = store.Data.AddedCounter;
                var res = store.Import(text, w.Account);
                if (res.Error != null)
                {
                    // probably caught WoW halfway through writing it; the next poll tries again
                    problem = "Couldn't read " + w.Account + "'s MilkSuite.lua yet (" + res.Error + "). Trying again soon.";
                    continue;
                }
                w.LastWrite = fi.LastWriteTimeUtc;
                w.LastSize = fi.Length;
                BackUpData(w);
                if (!res.Found) continue;
                added += res.Added; updated += res.Updated; newErrors += res.NewErrors; lost += res.Lost;
                if (res.Changed) from = w.Account;
                if (res.NewErrors > 0 && firstError == null)
                    firstError = store.Data.Entries.Where(e => e.Added > before && e.IsError).OrderBy(e => e.Added).FirstOrDefault();
            }

            if (added > 0 || updated > 0)
            {
                try { store.Save(); }
                catch (Exception ex) { problem = "Couldn't save the collection: " + ex.Message; }
                lastCollected = DateTime.Now.ToString("HH:mm:ss");
                RefreshView(true);
                if (newErrors > 0 && settings.NotifyErrors && (!Visible || !ContainsFocus))
                {
                    tray.ShowBalloonTip(6000, "MilkSuite: " + newErrors + " new error" + (newErrors == 1 ? "" : "s"),
                        firstError != null ? Exporter.OneLine("[" + firstError.Source + "] " + firstError.Message) : "Open MilkSuite Log to see them.",
                        ToolTipIcon.Warning);
                }
            }
            UpdateWatchLabel();
            WebWatch();
            if (problem != null) SetStatus(problem);
            else if (added > 0 || updated > 0)
                SetStatus("Collected " + added + " new line" + (added == 1 ? "" : "s") +
                          (updated > 0 ? ", " + updated + " updated" : "") + (lost > 0 ? ", " + lost + " lost (see GAP line)" : "") +
                          " at " + lastCollected + " from " + from + ".");
            else if (watched.Count > 0)
                SetStatus(lastCollected == "" ? "Watching. Waiting for WoW to save (reload, log out or exit)." : "Up to date. Last collected at " + lastCollected + ".");
        }

        void PickFolder()
        {
            using (var dlg = new FolderBrowserDialog())
            {
                dlg.Description = "Pick your World of Warcraft folder (the one that has _retail_, _classic_ or WTF in it).";
                dlg.ShowNewFolderButton = false;
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                var found = Finder.FindUnder(dlg.SelectedPath);
                if (found.Count == 0)
                {
                    MessageBox.Show(this, "No WTF\\Account folders were found in:\n" + dlg.SelectedPath +
                        "\n\nPick the folder that holds WoW itself (it has a WTF folder, or _retail_ / _classic_ folders).",
                        AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                if (!settings.ExtraFolders.Contains(dlg.SelectedPath, StringComparer.OrdinalIgnoreCase))
                    settings.ExtraFolders.Add(dlg.SelectedPath);
                settings.Save(settingsFile);
                SetStatus("Found " + found.Count + " account folder(s). Watching them now.");
                FindAndWatch();
            }
        }

        // ------------------------------------------------------------------
        // List
        // ------------------------------------------------------------------
        bool Matches(Entry e)
        {
            switch (filter.SelectedIndex)
            {
                case 1: if (!e.IsError && !e.IsGap) return false; break;
                case 2: if (!e.IsError && !e.IsGap && e.Level != "debug") return false; break;
                case 3: if (e.Level == "debug") return false; break;
            }
            string q = search.Text.Trim();
            if (q.Length == 0) return true;
            var s = store.GetSession(e);
            return Has(e.Message, q) || Has(e.Source, q) || Has(e.Stack, q) ||
                   (s != null && (Has(s.Who, q) || Has(s.Zone, q)));
        }

        static bool Has(string hay, string q) { return hay != null && hay.IndexOf(q, StringComparison.OrdinalIgnoreCase) >= 0; }

        void RefreshView(bool scrollToEnd)
        {
            view = store.Ordered().Where(Matches).ToList();
            list.VirtualListSize = view.Count;
            list.Invalidate();
            bool empty = store.Data.Entries.Count == 0;
            emptyLabel.Visible = empty;
            if (scrollToEnd && view.Count > 0) { try { list.EnsureVisible(view.Count - 1); } catch { } }
            int errors = store.Data.Entries.Where(e => e.IsError).Sum(e => Math.Max(1, e.C));
            int sessions = store.Data.Entries.Select(e => e.SessionKey).Distinct().Count();
            counts.Text = store.Data.Entries.Count + " lines  |  " + errors + " error" + (errors == 1 ? "" : "s") +
                          "  |  " + sessions + " session" + (sessions == 1 ? "" : "s") +
                          (view.Count != store.Data.Entries.Count ? "  |  showing " + view.Count : "");
            tray.Text = errors > 0 ? AppName + " (" + errors + " errors)" : AppName;
            WebLog(!scrollToEnd);
        }

        ListViewItem MakeItem(int index)
        {
            if (index < 0 || index >= view.Count) return new ListViewItem("");
            var e = view[index];
            var s = store.GetSession(e);
            var item = new ListViewItem(Exporter.Local(e.T).ToString("MMM dd  HH:mm:ss"));
            item.SubItems.Add(s != null ? s.Who : "");
            item.SubItems.Add(Exporter.LevelText(e));
            item.SubItems.Add(e.Source);
            item.SubItems.Add(Exporter.OneLine(e.Message));
            item.SubItems.Add(Exporter.CountText(e));
            if (e.IsError) { item.BackColor = ErrorBack; item.ForeColor = ErrorFore; }
            else if (e.IsGap) item.BackColor = GapBack;
            else if (e.Level == "debug") item.ForeColor = DebugFore;
            return item;
        }

        IEnumerable<Entry> Selected()
        {
            foreach (int i in list.SelectedIndices) if (i >= 0 && i < view.Count) yield return view[i];
        }

        string Describe(Entry e, bool full)
        {
            var sb = new StringBuilder();
            sb.Append(Exporter.Local(e.T).ToString("yyyy-MM-dd HH:mm:ss")).Append("  ").Append(Exporter.LevelText(e))
              .Append("  [").Append(e.Source).Append("] ").Append(e.Message.Replace("\r", ""));
            if (e.C > 1) sb.Append("   (").Append(Exporter.CountText(e)).Append(")");
            if (full)
            {
                sb.AppendLine();
                if (!string.IsNullOrEmpty(e.Stack)) sb.AppendLine().AppendLine("Stack:").AppendLine(e.Stack.Replace("\r", ""));
                sb.AppendLine().AppendLine(Exporter.SessionTitle(store.GetSession(e)));
            }
            return sb.ToString().Replace("\n", Environment.NewLine);
        }

        void CopySelected()
        {
            var lines = Selected().Select(e => Describe(e, false)).ToList();
            if (lines.Count == 0) return;
            try { Clipboard.SetText(string.Join(Environment.NewLine, lines)); SetStatus("Copied " + lines.Count + " line(s)."); } catch { }
        }

        void ShowDetails()
        {
            var e = Selected().FirstOrDefault();
            if (e == null) return;
            using (var f = new Form())
            {
                f.Text = "Line details";
                f.Icon = Icon;
                f.Font = Font;
                f.StartPosition = FormStartPosition.CenterParent;
                f.ClientSize = new Size(720, 380);
                f.MinimizeBox = false;
                var box = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Both, WordWrap = true, Dock = DockStyle.Fill,
                                        Font = new Font("Consolas", 9.5f), Text = Describe(e, true), BackColor = SystemColors.Window };
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(6) };
                var close = new Button { Text = "Close", DialogResult = DialogResult.OK, AutoSize = true };
                var copy = new Button { Text = "Copy", AutoSize = true };
                copy.Click += (s, a) => { try { Clipboard.SetText(box.Text); } catch { } };
                buttons.Controls.Add(close);
                buttons.Controls.Add(copy);
                f.Controls.Add(box);
                f.Controls.Add(buttons);
                f.AcceptButton = close;
                box.Select(0, 0);
                f.ShowDialog(this);
            }
        }

        // ------------------------------------------------------------------
        // Export / start fresh
        // ------------------------------------------------------------------
        void Export(ExportKind kind, bool toClipboard)
        {
            Collect(false);
            if (store.Data.Entries.Count == 0)
            {
                MessageBox.Show(this, "Nothing has been collected yet. Reload in WoW first (/reload).", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            string text = Exporter.Build(store, kind, AppVersion).Replace("\r\n", "\n").Replace("\n", "\r\n");
            if (toClipboard)
            {
                try { Clipboard.SetText(text); SetStatus("Copied the export to the clipboard."); } catch (Exception ex) { SetStatus("Couldn't copy: " + ex.Message); }
            }
            else
            {
                string suffix = kind == ExportKind.ErrorsOnly ? " (errors)" : kind == ExportKind.SinceLastExport ? " (new)" : "";
                string file = Path.Combine(logsDir, "MilkSuite log " + DateTime.Now.ToString("yyyy-MM-dd HHmm") + suffix + ".txt");
                try
                {
                    Directory.CreateDirectory(logsDir);
                    File.WriteAllText(file, text, new UTF8Encoding(true));
                }
                catch (Exception ex)
                {
                    MessageBox.Show(this, "Couldn't save the export:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                SetStatus("Exported to " + file);
                try { Process.Start("explorer.exe", "/select,\"" + file + "\""); } catch { }
            }
            store.Data.LastExportAdded = store.Data.AddedCounter;
            store.Data.LastExportAt = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            try { store.Save(); } catch { }
        }

        // "Report on GitHub": a short form, then MilkSuite's Bug report opens in the
        // browser with everything filled in, and the full log (names removed) is
        // saved as a file to drag into it.
        void ReportOnGitHub()
        {
            Collect(false);
            using (var f = new Form())
            {
                f.Text = "Report a problem on GitHub";
                f.StartPosition = FormStartPosition.CenterParent;
                f.Size = new Size(560, 520);
                f.MinimumSize = new Size(480, 460);
                f.Font = Font;
                var intro = new Label
                {
                    Text = "This opens MilkSuite's bug report form on GitHub in your browser, already filled in. " +
                           "You need a free GitHub account. Check the form there, then click Create.",
                    Dock = DockStyle.Top, Height = 40, Padding = new Padding(10, 8, 10, 0)
                };
                var body = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, Padding = new Padding(10, 4, 10, 4) };
                body.RowStyles.Add(new RowStyle(SizeType.AutoSize));
                body.RowStyles.Add(new RowStyle(SizeType.AutoSize));
                body.RowStyles.Add(new RowStyle(SizeType.AutoSize));
                body.RowStyles.Add(new RowStyle(SizeType.Percent, 60));
                body.RowStyles.Add(new RowStyle(SizeType.AutoSize));
                body.RowStyles.Add(new RowStyle(SizeType.Percent, 40));
                body.RowStyles.Add(new RowStyle(SizeType.AutoSize));
                var partBox = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 260 };
                partBox.Items.AddRange(Reporter.Parts);
                partBox.SelectedIndex = 0;
                var what = new TextBox { Multiline = true, ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill, AcceptsReturn = true };
                var steps = new TextBox { Multiline = true, ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill, AcceptsReturn = true };
                var withLog = new CheckBox { Text = "Include my log (character, realm and account names are removed)", AutoSize = true, Checked = store.Data.Entries.Count > 0, Enabled = store.Data.Entries.Count > 0 };
                body.Controls.Add(new Label { Text = "Which part?", AutoSize = true, Margin = new Padding(0, 6, 0, 2) });
                body.Controls.Add(partBox);
                body.Controls.Add(new Label { Text = "What happened, and what did you expect?", AutoSize = true, Margin = new Padding(0, 10, 0, 2) });
                body.Controls.Add(what);
                body.Controls.Add(new Label { Text = "Steps to make it happen (optional)", AutoSize = true, Margin = new Padding(0, 10, 0, 2) });
                body.Controls.Add(steps);
                body.Controls.Add(withLog);
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, FlowDirection = FlowDirection.RightToLeft, Height = 40, Padding = new Padding(8, 4, 8, 4) };
                var go = new Button { Text = "Open GitHub", AutoSize = true };
                var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
                buttons.Controls.Add(cancel);
                buttons.Controls.Add(go);
                f.Controls.Add(body);
                f.Controls.Add(buttons);
                f.Controls.Add(intro);
                f.CancelButton = cancel;
                go.Click += (s, e) =>
                {
                    if (what.Text.Trim().Length == 0)
                    {
                        MessageBox.Show(f, "Please say what happened first.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                        what.Focus();
                        return;
                    }
                    string file = null;
                    string fileName = withLog.Checked ? "MilkSuite report " + DateTime.Now.ToString("yyyy-MM-dd HHmm") + ".txt" : null;
                    Reporter.Result r;
                    try
                    {
                        r = Reporter.Build(store, AppVersion, (string)partBox.SelectedItem, what.Text, steps.Text, withLog.Checked,
                            Environment.UserName, fileName);
                        if (r.FullLog != null)
                        {
                            string dir = Path.Combine(logsDir, "Reports");
                            Directory.CreateDirectory(dir);
                            file = Path.Combine(dir, fileName);
                            File.WriteAllText(file, r.FullLog.Replace("\r\n", "\n").Replace("\n", "\r\n"), new UTF8Encoding(true));
                        }
                    }
                    catch (Exception ex)
                    {
                        MessageBox.Show(f, "Couldn't make the report:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                        return;
                    }
                    try { Process.Start(r.Url); }
                    catch (Exception ex)
                    {
                        try { Clipboard.SetText(r.Url); } catch { }
                        MessageBox.Show(f, "Couldn't open your browser (" + ex.Message + "). The link is copied: paste it into your browser's address bar.",
                            AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    }
                    if (file != null)
                    {
                        try { Process.Start("explorer.exe", "/select,\"" + file + "\""); } catch { }
                        MessageBox.Show(f, "GitHub is opening with your report filled in.\n\n" +
                            "Your full log (names removed) is saved as:\n" + file + "\n\n" +
                            "Drag that file into the \"Debug log\" box on GitHub, check everything, then click Create.",
                            AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    }
                    SetStatus("Opened a GitHub report" + (file != null ? "; log saved to " + file : "") + ".");
                    f.DialogResult = DialogResult.OK;
                };
                f.ShowDialog(this);
            }
        }

        // "Share recipes": discovered Whatsit4 recipes go into MilkSuite's "Share recipes"
        // issue form; a GitHub workflow adds them to the addon in a pull request.
        /// <summary>Saves the item names Finder collected to a text file (nothing else from the saved data).</summary>
        void SaveFinderList()
        {
            List<string> errors;
            var items = FinderShare.Collect(watched.Select(w => w.File), out errors);
            if (items.Count == 0)
            {
                MessageBox.Show(this, "Finder hasn't saved any item names yet." + (errors.Count > 0 ? "\n\n" + string.Join("\n", errors) : "") +
                    "\n\nLet Finder fill its list in game (open it with /find), then /reload or log out so WoW saves it, and try again.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            string file;
            try
            {
                string dir = Path.Combine(logsDir, "Reports");
                Directory.CreateDirectory(dir);
                file = Path.Combine(dir, "MilkSuite Finder list " + DateTime.Now.ToString("yyyy-MM-dd HHmm") + ".txt");
                File.WriteAllText(file, FinderShare.Build(items, AppVersion).Replace("\n", "\r\n"), new UTF8Encoding(false));
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "Couldn't save the Finder list:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            try { Process.Start("explorer.exe", "/select,\"" + file + "\""); } catch { }
            SetStatus("Saved the Finder list: " + items.Count + " items.");
            MessageBox.Show(this, "Saved Finder's list of " + items.Count.ToString("N0") + " items:\n" + Path.GetFileName(file) + "\n\n" +
                "It has only item numbers, kinds and names: no character names or anything else from your saved data.\n\n" +
                "Send this file to MilkSuite's maker to have it built into Finder, so everyone's list starts already filled in." +
                (errors.Count > 0 ? "\n\n" + string.Join("\n", errors) : ""), AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        void ShareRecipes()
        {
            List<string> errors;
            var all = RecipeShare.Collect(watched.Select(w => w.File), out errors);
            if (all.Count == 0)
            {
                MessageBox.Show(this, "Whatsit4 hasn't discovered any recipes yet." + (errors.Count > 0 ? "\n\n" + string.Join("\n", errors) : "") +
                    "\n\nIt learns them when you open profession windows and point at recipe items in game. " +
                    "Then /reload or log out so WoW saves them, and try again.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            var fresh = all.Where(r => !settings.SharedRecipes.Contains(r.Line)).ToList();
            var pick = fresh;
            if (fresh.Count == 0)
            {
                if (MessageBox.Show(this, "All " + all.Count + " discovered recipe(s) were shared before.\n\nShare them all again?",
                        AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
                pick = all;
            }
            string names = string.Join("\n", pick.Take(12).Select(r => "  " + r.Name + (string.IsNullOrEmpty(r.Prof) ? "" : "  (" + r.Prof + ")"))) +
                           (pick.Count > 12 ? "\n  ...and " + (pick.Count - 12) + " more" : "");
            if (MessageBox.Show(this, "Share " + pick.Count + " discovered recipe(s) on GitHub?\n\n" + names + "\n\n" +
                    "Your browser opens MilkSuite's \"Share recipes\" form with them filled in. You need a free GitHub account; " +
                    "click Create there. Only item names, professions and amounts are sent, no character names.",
                    AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
            string fileName = "MilkSuite recipes " + DateTime.Now.ToString("yyyy-MM-dd HHmm") + ".txt";
            var r2 = RecipeShare.Build(pick, AppVersion, Reporter.LatestAddonVersion(store), fileName);
            string file = null;
            if (r2.InLink < pick.Count)
            {
                try
                {
                    string dir = Path.Combine(logsDir, "Reports");
                    Directory.CreateDirectory(dir);
                    file = Path.Combine(dir, fileName);
                    File.WriteAllText(file, r2.FullText.Replace("\n", "\r\n"), new UTF8Encoding(false));
                }
                catch (Exception ex)
                {
                    MessageBox.Show(this, "Couldn't save the recipe file:\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
            }
            try { Process.Start(r2.Url); }
            catch (Exception ex)
            {
                try { Clipboard.SetText(r2.Url); } catch { }
                MessageBox.Show(this, "Couldn't open your browser (" + ex.Message + "). The link is copied: paste it into your browser's address bar.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            if (file != null)
            {
                try { Process.Start("explorer.exe", "/select,\"" + file + "\""); } catch { }
                MessageBox.Show(this, r2.InLink + " of " + pick.Count + " recipes fit in the form. The full list is saved as:\n" + file +
                    "\n\nDrag that file into the \"Recipes\" box on GitHub, then click Create.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            foreach (var r in pick) if (!settings.SharedRecipes.Contains(r.Line)) settings.SharedRecipes.Add(r.Line);
            settings.Save(settingsFile);
            SetStatus("Opened GitHub with " + pick.Count + " recipe(s) to share.");
        }

        void StartFresh()
        {
            if (MessageBox.Show(this, "Start a fresh collection?\n\nWhat's collected now is saved in the Archive folder first, " +
                "and lines already collected won't come back in.", AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            try
            {
                string archive = store.StartFresh(archiveDir);
                SetStatus("Started fresh. The old collection is in " + archive);
            }
            catch (Exception ex) { SetStatus("Couldn't start fresh: " + ex.Message); }
            RefreshView(true);
        }

        // ------------------------------------------------------------------
        // Installing / updating the addon
        // ------------------------------------------------------------------
        void PickAndInstall(bool folder)
        {
            if (folder)
            {
                using (var dlg = new FolderBrowserDialog { Description = "Pick the unzipped MilkSuite folder (or the folder that holds it).", ShowNewFolderButton = false })
                    if (dlg.ShowDialog(this) == DialogResult.OK) InstallFrom(dlg.SelectedPath);
            }
            else
            {
                using (var dlg = new OpenFileDialog { Filter = "MilkSuite zip (*.zip)|*.zip", Title = "Pick the MilkSuite .zip" })
                {
                    try { dlg.InitialDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); } catch { }
                    if (dlg.ShowDialog(this) == DialogResult.OK) InstallFrom(dlg.FileName);
                }
            }
        }

        void PickAndInstallOther(bool folder)
        {
            if (folder)
            {
                using (var dlg = new FolderBrowserDialog { Description = "Pick the unzipped addon's folder (the one with its .toc file), or the folder that holds it.", ShowNewFolderButton = false })
                    if (dlg.ShowDialog(this) == DialogResult.OK) InstallOtherFrom(dlg.SelectedPath);
            }
            else
            {
                using (var dlg = new OpenFileDialog { Filter = "Addon zip (*.zip)|*.zip", Title = "Pick the addon's .zip" })
                {
                    try { dlg.InitialDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); } catch { }
                    if (dlg.ShowDialog(this) == DialogResult.OK) InstallOtherFrom(dlg.FileName);
                }
            }
        }

        public void InstallOtherFrom(string source)
        {
            ShowMain();
            var addons = AddOnsOrComplain();
            if (addons.Count == 0) return;
            string temp = Path.Combine(Path.GetTempPath(), "MilkSuiteLog");
            try { InstallOther(source, temp, addons, false); }
            finally { try { Directory.Delete(temp, true); } catch { } }
        }

        /// <summary>Installs addons that aren't MilkSuite. fromDrop: the MilkSuite update found no MilkSuite in it.</summary>
        void InstallOther(string source, string temp, List<AddOnsFolder> addons, bool fromDrop)
        {
            string error;
            bool milk;
            List<OtherAddons.Found> found;
            Cursor = Cursors.WaitCursor;
            try { found = OtherAddons.Stage(source, temp, out error, out milk); }
            finally { Cursor = Cursors.Default; }
            if (found == null)
            {
                if (milk && !fromDrop) { InstallFrom(source); return; }
                MessageBox.Show(this, "Couldn't use " + Path.GetFileName(source) + ":\n\n" + error, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            string names = string.Join(", ", found.Select(f => f.Title));
            var targets = ChooseTargets(addons, "Install " + names, a =>
                a.Label + "   " + string.Join(", ", found.Select(f => { var v = OtherAddons.VersionIn(Path.Combine(a.Path, f.Name)); return f.Name + (v != null ? " " + v + " now" : " not installed yet"); })) + "   " + a.Path,
                a => found.Any(f => Directory.Exists(Path.Combine(a.Path, f.Name))));
            if (targets.Count == 0) return;
            string what = string.Join("\n", found.Select(f => "  " + f.Title + (f.Version != null ? " " + f.Version : "") + "   (folder " + f.Name + ")"));
            string where = string.Join("\n", targets.Select(a => "  " + a.Label));
            if (MessageBox.Show(this, "Install:\n" + what + "\n\ninto:\n" + where + "\n\n" +
                    "If one is already there, that copy is backed up first (Update addon > Go back to a backup... brings it back). " +
                    "Saved settings aren't touched. Only install addons you trust.",
                    AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
            if (!WaitForWowToClose()) return;
            var lines = new List<string>();
            bool allOk = true;
            Cursor = Cursors.WaitCursor;
            try
            {
                foreach (var a in targets)
                    foreach (var f in found)
                    {
                        var r = OtherAddons.Install(f, a, backupDir);
                        allOk &= r.Ok;
                        lines.Add(r.Message);
                        if (r.Backup != null) lines.Add("   Backup of the old copy: " + Path.GetFileName(r.Backup));
                    }
            }
            finally { Cursor = Cursors.Default; }
            PruneBackups();
            SetStatus(lines[0]);
            MessageBox.Show(this, string.Join("\n", lines) + (allOk ? "\n\nStart WoW. If it's not on, turn it on in the AddOns list on the character screen." : ""),
                AppName, MessageBoxButtons.OK, allOk ? MessageBoxIcon.Information : MessageBoxIcon.Warning);
        }

        void RollBack()
        {
            Directory.CreateDirectory(backupDir);
            using (var dlg = new OpenFileDialog { Filter = "Addon backup (*.zip)|*.zip", Title = "Pick the backup to go back to", InitialDirectory = backupDir })
                if (dlg.ShowDialog(this) == DialogResult.OK) InstallFrom(dlg.FileName);
        }

        List<AddOnsFolder> AddOnsOrComplain()
        {
            var addons = Updater.FindAddOns(watched);
            if (addons.Count == 0)
                MessageBox.Show(this, "Couldn't find your WoW AddOns folder.\n\nClick \"WoW folder...\" at the top right and pick your WoW folder first.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
            return addons;
        }

        bool WaitForWowToClose()
        {
            while (true)
            {
                var running = Updater.WowRunning();
                if (running.Length == 0) return true;
                var r = MessageBox.Show(this, "WoW is running (" + string.Join(", ", running) + ").\n\n" +
                    "Exit WoW first: swapping the addon's files while the game has them loaded can break it.\n\nClick Retry once WoW is closed.",
                    AppName, MessageBoxButtons.RetryCancel, MessageBoxIcon.Warning);
                if (r != DialogResult.Retry) return false;
            }
        }

        List<AddOnsFolder> ChooseTargets(List<AddOnsFolder> addons, string newVersion)
        {
            return ChooseTargets(addons, "Install MilkSuite " + newVersion, null, a => a.Installed != null);
        }

        sealed class TargetItem
        {
            public AddOnsFolder A; public string Text;
            public override string ToString() { return Text; }
        }

        List<AddOnsFolder> ChooseTargets(List<AddOnsFolder> addons, string title, Func<AddOnsFolder, string> itemText, Func<AddOnsFolder, bool> has)
        {
            if (addons.Count == 1) return addons;
            using (var f = new Form())
            {
                f.Text = title.Length > 90 ? title.Substring(0, 87) + "..." : title;
                f.Icon = Icon; f.Font = Font;
                f.StartPosition = FormStartPosition.CenterParent;
                f.ClientSize = new Size(640, 260);
                f.MinimizeBox = false; f.MaximizeBox = false;
                var label = new Label { Text = "Install into which WoW install(s)?", Dock = DockStyle.Top, Height = 28, Padding = new Padding(8, 8, 8, 0) };
                var box = new CheckedListBox { Dock = DockStyle.Fill, CheckOnClick = true, IntegralHeight = false };
                bool any = addons.Any(has);
                foreach (var a in addons) box.Items.Add(new TargetItem { A = a, Text = itemText != null ? itemText(a) : a.ToString() }, any ? has(a) : true);
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(6) };
                var ok = new Button { Text = "Install", DialogResult = DialogResult.OK, AutoSize = true };
                var cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, AutoSize = true };
                buttons.Controls.Add(cancel); buttons.Controls.Add(ok);
                f.Controls.Add(box); f.Controls.Add(label); f.Controls.Add(buttons);
                f.AcceptButton = ok; f.CancelButton = cancel;
                if (f.ShowDialog(this) != DialogResult.OK) return new List<AddOnsFolder>();
                return box.CheckedItems.Cast<TargetItem>().Select(t => t.A).ToList();
            }
        }

        bool offeredBundled;
        /// <summary>First start of a new download: offer the addons that came with it.</summary>
        void OfferBundled()
        {
            string v = Bundle.AddOnsVersion;
            if (v == null || startHidden || offeredBundled || settings.SkippedAddon == v) return;
            var addons = Updater.FindAddOns(watched);
            if (!addons.Any(a => Bundle.Newer(v, a.Installed))) return;
            offeredBundled = true;
            BeginInvoke((Action)(() => InstallFrom(Bundle.AddOns)));
        }

        void SkipBundled(string source, string version)
        {
            if (source != Bundle.AddOns) return;
            settings.SkippedAddon = version;
            settings.Save(settingsFile);
            SetStatus("Not installed. You can do it any time: Update addon > Install the addons that came with this app.");
        }

        /// <summary>The package also had a newer version of this app: swap it in and restart.</summary>
        void OfferAppUpdate(string staged)
        {
            string exe = Bundle.NewerApp(staged);
            if (exe == null) return;
            if (MessageBox.Show(this, "This download also has MilkSuite Log " + Bundle.FileVersion(exe) + " (you have " + AppVersion + ").\n\n" +
                    "Update the app too? It restarts by itself.", AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            try
            {
                Bundle.ReplaceApp(exe, Application.ExecutablePath);
                var args = Environment.GetCommandLineArgs().Skip(1).Where(a => a != "--tray" && a != "--updated").Select(a => "\"" + a + "\"");
                Process.Start(Application.ExecutablePath, string.Join(" ", args.Concat(new[] { "--updated" })));
                ExitApp();
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "Couldn't update the app: " + ex.Message + "\n\nUnzip the download and run MilkSuiteLog.exe from there instead.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        public void InstallFrom(string source)
        {
            ShowMain();
            var addons = AddOnsOrComplain();
            if (addons.Count == 0) return;

            string temp = Path.Combine(Path.GetTempPath(), "MilkSuiteLog");
            string error;
            string staged;
            Cursor = Cursors.WaitCursor;
            try { staged = Updater.Stage(source, temp, out error); }
            finally { Cursor = Cursors.Default; }
            try
            {
                if (staged == null && error != null && error.Contains("no MilkSuite.toc"))
                {
                    // not MilkSuite: maybe another addon (dropped on the window, or a backup of one)
                    InstallOther(source, temp, addons, true);
                    return;
                }
                if (staged == null)
                {
                    MessageBox.Show(this, "Couldn't use " + Path.GetFileName(source) + ":\n\n" + error, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                string version = Updater.StagedVersion(staged);
                var targets = ChooseTargets(addons, version);
                if (targets.Count == 0) { SkipBundled(source, version); return; }
                // never go backwards without asking: an older copy would undo fixes made since
                var newer = targets.Where(a => Bundle.Newer(a.Installed, version)).ToList();
                if (newer.Count > 0)
                {
                    string list = string.Join("\n", newer.Select(a => "  " + a.Label + ": MilkSuite " + a.Installed));
                    if (MessageBox.Show(this, "That's MilkSuite " + version + ", older than what you have:\n" + list + "\n\n" +
                            "Installing it would go back to the older version and undo the fixes made since.\n\n" +
                            "Go back to " + version + " anyway?", AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes)
                    {
                        SetStatus("Not installed: you already have a newer MilkSuite than " + version + ".");
                        if (source == Bundle.AddOns) { settings.SkippedAddon = version; settings.Save(settingsFile); }
                        return;
                    }
                }

                string where = string.Join("\n", targets.Select(a => "  " + a.Label + (a.Installed != null ? "  (now " + a.Installed + ")" : "  (not installed yet)")));
                if (MessageBox.Show(this, "Install MilkSuite " + version + " into:\n" + where + "\n\n" +
                        "Your MemeBoard sounds, pictures and converter list, and your GoldTrail pictures, are kept as they are, and the current version is backed up first.",
                        AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) { SkipBundled(source, version); return; }
                if (!WaitForWowToClose()) return;
                foreach (var w in watched) DataBackup.Snapshot(dataBackupDir, w, true, "before update to " + version);

                var lines = new List<string>();
                bool allOk = true;
                Cursor = Cursors.WaitCursor;
                try
                {
                    foreach (var a in targets)
                    {
                        var r = Updater.Install(staged, a, backupDir, settings.SkippedParts);
                        allOk &= r.Ok;
                        lines.Add(r.Message);
                        if (r.Ok) lines.AddRange(Updater.InstallExtras(staged, a, backupDir, settings.SkippedParts));
                        if (r.Ok && (r.KeptSounds > 0 || r.KeptImages > 0 || r.KeptLibrary))
                            lines.Add("   Kept your MemeBoard files: " + r.KeptSounds + " sound(s), " + r.KeptImages + " picture(s)" +
                                      (r.KeptLibrary ? " and your converter list" : "") + ".");
                        if (r.Ok && r.KeptGoldPictures > 0)
                            lines.Add("   Kept your GoldTrail picture(s): " + r.KeptGoldPictures + ".");
                        if (r.Backup != null) lines.Add("   Backup of the old version: " + Path.GetFileName(r.Backup));
                    }
                }
                finally { Cursor = Cursors.Default; }
                PruneBackups();
                SetStatus(lines[0]);
                MessageBox.Show(this, string.Join("\n", lines) + (allOk ? "\n\nStart WoW and you're on the new version." : ""),
                    AppName, MessageBoxButtons.OK, allOk ? MessageBoxIcon.Information : MessageBoxIcon.Warning);
                WebParts();
                if (allOk && source != Bundle.AddOns) RefreshBundled(staged, version);
                if (allOk) CopyOldMemeBoard(false, targets);
                if (allOk) RemoveOldAddons(false, targets);
                if (allOk) OfferAppUpdate(staged);
            }
            finally
            {
                try { Directory.Delete(temp, true); } catch { }
            }
        }

        /// <summary>
        /// Offers to remove the old separate addons (GoldTrail, MemeBoard, MilkArcade...) that MilkSuite's
        /// parts now do the job of. "No" keeps them. They're moved to the backups folder, not deleted.
        /// </summary>
        void RemoveOldAddons(bool asked, List<AddOnsFolder> only = null)
        {
            var addons = only ?? AddOnsOrComplain();
            var found = addons.Select(a => new { a, old = Updater.FindOldStandalone(a) }).Where(x => x.old.Count > 0).ToList();
            if (found.Count == 0)
            {
                if (asked) MessageBox.Show(this, "There are no old separate MilkSuite addons next to MilkSuite, so there's nothing to remove.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (!asked)
            {
                // after an update, ask only once for the same set of old addons
                var key = string.Join("|", found.Select(x => x.a.Path + ":" + string.Join(",", x.old.Select(o => o[0]))));
                if (settings.OfferedOldRemove.Contains(key)) return;
                settings.OfferedOldRemove.Add(key);
                settings.Save(settingsFile);
            }
            string list = string.Join("\n", found.Select(x => "  " + x.a.Label + ":  " + string.Join(", ", x.old.Select(o => o[1]))));
            if (MessageBox.Show(this, "These old separate addons are still in your AddOns folder:\n" + list + "\n\n" +
                    "MilkSuite does their job now, so if they're turned on, things can happen twice.\n\n" +
                    "Remove them? They're moved into the app's backups folder first, so nothing is lost, and your saved settings stay.\n\n" +
                    "Yes: remove them.    No: keep them (you can remove them later on the Updates page).",
                    AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button1) != DialogResult.Yes)
            {
                SetStatus("Kept the old addons.");
                return;
            }
            if (!WaitForWowToClose()) return;
            var lines = new List<string>();
            foreach (var x in found) lines.AddRange(Updater.RemoveOldStandalone(x.a, x.old, backupDir));
            SetStatus(lines.Count > 0 ? lines[lines.Count - 1] : "Done.");
            MessageBox.Show(this, string.Join("\n", lines) + "\n\nThe copies are in the app's backups folder (Updates page > Open folder) if you ever want one back.",
                AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        /// <summary>Offers to bring sounds and pictures over from the old MemeBoard and GoldTrail addon folders.</summary>
        void CopyOldMemeBoard(bool asked, List<AddOnsFolder> only = null)
        {
            var addons = only ?? AddOnsOrComplain();
            var withOld = addons.Where(a => (Updater.OldMemeBoardMedia(a) != null || Updater.OldGoldTrailMedia(a) != null)
                                            && Directory.Exists(a.MilkSuite)).ToList();
            if (withOld.Count == 0)
            {
                if (asked) MessageBox.Show(this, "There's no old MemeBoard or GoldTrail addon folder next to MilkSuite, so there's nothing to copy.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (!asked)
            {
                // only offer once per install (and set of old addons), and only if it would copy something
                var key = string.Join("|", withOld.Select(a => a.Path +
                    (Updater.OldMemeBoardMedia(a) != null ? "+meme" : "") + (Updater.OldGoldTrailMedia(a) != null ? "+gold" : "")));
                if (settings.OfferedMemeCopy.Contains(key)) return;
                settings.OfferedMemeCopy.Add(key);
                settings.Save(settingsFile);
            }
            bool meme = withOld.Any(a => Updater.OldMemeBoardMedia(a) != null);
            bool gold = withOld.Any(a => Updater.OldGoldTrailMedia(a) != null);
            string which = meme && gold ? "MemeBoard and GoldTrail addon folders are" : (meme ? "MemeBoard addon folder is" : "GoldTrail addon folder is");
            if (MessageBox.Show(this, "Your old " + which + " still there.\n\n" +
                    "Copy " + (meme ? "the sounds and pictures" : "the pictures") + " into MilkSuite now? Files MilkSuite already has are left alone, " +
                    "and nothing in the old folder is changed.", AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            var lines = new List<string>();
            foreach (var a in withOld)
            {
                int n;
                if (Updater.OldMemeBoardMedia(a) != null) lines.Add(a.Label + ": " + Updater.CopyOldMemeBoard(a, out n));
                if (Updater.OldGoldTrailMedia(a) != null) lines.Add(a.Label + ": " + Updater.CopyOldGoldTrail(a, out n));
            }
            MessageBox.Show(this, string.Join("\n\n", lines), AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        // ------------------------------------------------------------------
        // Saved-data backups (gold history, journey, MemeBoard triggers ...)
        // ------------------------------------------------------------------
        /// <summary>Copies the account's MilkSuite saved files if they changed, and warns if records vanished.</summary>
        void BackUpData(Watched w)
        {
            var r = DataBackup.Snapshot(dataBackupDir, w);
            if (r.Shrank.Count == 0) return;
            string text = "Less MilkSuite data was saved than last time (" + w.Account + "):\n" + string.Join("\n", r.Shrank.Select(x => "  " + x)) +
                          "\n\nIf you didn't clear this yourself, close WoW and use Data backups > Restore. The copy from before is kept.";
            SetStatus("Warning: less MilkSuite data than last time (" + string.Join("; ", r.Shrank) + "). See Data backups.");
            if (!Visible || !ContainsFocus)
                tray.ShowBalloonTip(10000, "MilkSuite: saved data got smaller", string.Join("; ", r.Shrank), ToolTipIcon.Warning);
            BeginInvoke((Action)(() => MessageBox.Show(this, text, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning)));
        }

        void BackUpDataNow()
        {
            if (watched.Count == 0) { AddOnsOrComplain(); return; }
            var lines = new List<string>();
            foreach (var w in watched)
            {
                var r = DataBackup.Snapshot(dataBackupDir, w, true, "manual");
                lines.Add(w.Account + ": " + (r.Error != null ? "couldn't back up (" + r.Error + ")" :
                          r.Saved != null ? "saved " + r.Saved.When.ToString("HH:mm:ss") : "no MilkSuite files yet"));
            }
            MessageBox.Show(this, string.Join("\n", lines), AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        void RestoreData()
        {
            if (watched.Count == 0) { AddOnsOrComplain(); return; }
            using (var f = new Form())
            {
                f.Text = "Restore MilkSuite saved data";
                f.Icon = Icon; f.Font = Font;
                f.StartPosition = FormStartPosition.CenterParent;
                f.ClientSize = new Size(760, 420);
                f.MinimizeBox = false; f.MaximizeBox = false;
                var top = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 36, Padding = new Padding(6) };
                var acct = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 300 };
                foreach (var w in watched) acct.Items.Add(w.Account);
                top.Controls.Add(new Label { Text = "Account", AutoSize = true, Margin = new Padding(3, 7, 3, 3) });
                top.Controls.Add(acct);
                var list = new ListBox { Dock = DockStyle.Fill, IntegralHeight = false };
                var info = new Label { Dock = DockStyle.Bottom, Height = 54, Padding = new Padding(8, 4, 8, 4) };
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(6) };
                var ok = new Button { Text = "Restore this one", AutoSize = true, Enabled = false };
                var cancel = new Button { Text = "Close", DialogResult = DialogResult.Cancel, AutoSize = true };
                buttons.Controls.Add(cancel); buttons.Controls.Add(ok);
                acct.SelectedIndexChanged += (s, e) =>
                {
                    list.Items.Clear();
                    foreach (var snap in DataBackup.List(dataBackupDir, watched[acct.SelectedIndex])) list.Items.Add(snap);
                    info.Text = list.Items.Count == 0 ? "No backups for this account yet. They're made each time WoW saves (log out or /reload)." : "";
                };
                list.SelectedIndexChanged += (s, e) =>
                {
                    var snap = list.SelectedItem as DataSnapshot;
                    ok.Enabled = snap != null;
                    info.Text = snap == null ? "" : "In this backup: " + DataBackup.Summary(snap);
                };
                ok.Click += (s, e) =>
                {
                    var snap = list.SelectedItem as DataSnapshot;
                    if (snap == null) return;
                    var w = watched[acct.SelectedIndex];
                    if (MessageBox.Show(f, "Put back MilkSuite's saved data from " + snap.When.ToString("yyyy-MM-dd HH:mm") + " for " + w.Account + "?\n\n" +
                            "What's there now is backed up first, so you can undo this.", AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK) return;
                    if (!WaitForWowToClose()) return;
                    bool done;
                    string msg = DataBackup.Restore(dataBackupDir, w, snap, out done);
                    MessageBox.Show(f, msg, AppName, MessageBoxButtons.OK, done ? MessageBoxIcon.Information : MessageBoxIcon.Warning);
                    acct.SelectedIndex = acct.SelectedIndex; // refresh the list
                    list.Items.Clear();
                    foreach (var x in DataBackup.List(dataBackupDir, w)) list.Items.Add(x);
                };
                f.Controls.Add(list); f.Controls.Add(top); f.Controls.Add(info); f.Controls.Add(buttons);
                f.CancelButton = cancel;
                acct.SelectedIndex = 0;
                f.ShowDialog(this);
            }
        }

        void PruneBackups()
        {
            try
            {
                foreach (var f in new DirectoryInfo(backupDir).GetFiles("*.zip").OrderByDescending(f => f.CreationTimeUtc).Skip(10))
                    f.Delete();
            }
            catch { }
        }

        static void OpenFolder(string dir)
        {
            try { Directory.CreateDirectory(dir); Process.Start("explorer.exe", "\"" + dir + "\""); } catch { }
        }
    }

    /// <summary>"Start with Windows" (HKCU Run key, starts in the tray).</summary>
    public static class Startup
    {
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

        public static bool IsOn()
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(RunKey))
                    return k != null && k.GetValue(MainForm.AppName) != null;
            }
            catch { return false; }
        }

        public static void Set(bool on) { Set(on, Application.ExecutablePath); }

        public static void Set(bool on, string exe)
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (on) k.SetValue(MainForm.AppName, "\"" + exe + "\" --tray");
                    else k.DeleteValue(MainForm.AppName, false);
                }
            }
            catch { }
        }
    }
}
