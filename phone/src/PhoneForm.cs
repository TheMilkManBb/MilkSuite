using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using MilkSuiteLog;

namespace MilkSuitePhone
{
    /// <summary>
    /// The PC window: a QR code to scan with the phone, the link, and whether WoW is seen.
    /// It reads the Mini Screen strip itself, so the MilkSuite Log app doesn't need to be open.
    /// </summary>
    sealed class PhoneForm : Form
    {
        readonly PhoneSettings settings = PhoneSettings.Load();
        readonly MiniReader reader;
        readonly IconCache icons;
        readonly object iconLock = new object();
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        PhoneServer server;
        volatile byte[] map;
        DateTime mapAsked = DateTime.MinValue;
        string wowExe, goldFile, goldJson; DateTime goldWritten, goldRead;
        readonly object goldLock = new object();
        readonly PictureBox qr = new PictureBox { SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.White };
        readonly Label status = new Label { AutoSize = false, TextAlign = ContentAlignment.MiddleCenter, Font = new Font("Segoe UI", 12f, FontStyle.Bold) };
        readonly Label help = new Label { AutoSize = false, TextAlign = ContentAlignment.TopCenter, ForeColor = Color.FromArgb(200, 192, 170) };
        readonly TextBox link = new TextBox { ReadOnly = true, TabStop = false, BorderStyle = BorderStyle.FixedSingle, TextAlign = HorizontalAlignment.Center };
        readonly Button copy = new Button { Text = "Copy link", FlatStyle = FlatStyle.Flat };
        readonly Button fresh = new Button { Text = "New code", FlatStyle = FlatStyle.Flat };
        readonly Timer tick = new Timer { Interval = 500 };
        readonly NotifyIcon tray = new NotifyIcon { Text = "MilkSuite Phone (running)" };
        bool quitting, toldTray;
        string address;

        /// <summary>Closing the window hides it to the tray; only Quit, or Windows ending, stops the phone side.</summary>
        internal static bool KeepRunning(CloseReason why, bool quitting)
        {
            return !quitting && why == CloseReason.UserClosing;
        }

        public void ShowWindow()
        {
            Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate();
        }

        public void Quit() { quitting = true; Close(); }

        public PhoneForm()
        {
            Directory.CreateDirectory(PhoneSettings.Folder);
            reader = new MiniReader(Path.Combine(PhoneSettings.Folder, "mini-state.json")) { MapAnyPage = true };
            icons = MakeIcons(Path.Combine(PhoneSettings.Folder, "item-icons.json"), null);
            reader.MapImage += jpg => map = jpg;

            Text = "MilkSuite Phone";
            try { using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("hearthstone.ico")) Icon = new Icon(s); } catch { }
            BackColor = Color.FromArgb(20, 17, 14); ForeColor = Color.FromArgb(232, 226, 208);
            Font = new Font("Segoe UI", 9.5f);
            ClientSize = new Size(380, 524);
            FormBorderStyle = FormBorderStyle.FixedSingle; MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            foreach (var b in new[] { copy, fresh }) { b.ForeColor = Color.FromArgb(255, 209, 0); b.FlatAppearance.BorderColor = Color.FromArgb(110, 90, 58); b.BackColor = Color.FromArgb(36, 30, 23); }
            link.BackColor = Color.FromArgb(36, 30, 23); link.ForeColor = ForeColor;
            Controls.AddRange(new Control[] { status, qr, help, link, copy, fresh });
            Resize += (s, e) => Place(); Place();
            copy.Click += (s, e) => { try { Clipboard.SetText(link.Text); } catch { } };
            fresh.Click += (s, e) =>
            {
                if (MessageBox.Show(this, "Make a new code? Phones using the old one will need to scan again.", "MilkSuite Phone", MessageBoxButtons.OKCancel) != DialogResult.OK) return;
                settings.Code = PhoneServer.NewCode(); settings.Save(); Restart();
            };
            tick.Tick += (s, e) => Refresh2();
            Load += (s, e) => { Restart(); reader.Start(); tick.Start(); };
            Shown += (s, e) => { ActiveControl = null; link.SelectionLength = 0; };
            // In the tray: keeps sending to the phone with the window closed.
            tray.Icon = Icon ?? SystemIcons.Application;
            tray.ContextMenuStrip = new ContextMenuStrip();
            tray.ContextMenuStrip.Items.Add("Show the QR code", null, (s, e) => ShowWindow());
            tray.ContextMenuStrip.Items.Add("Quit MilkSuite Phone", null, (s, e) => Quit());
            tray.DoubleClick += (s, e) => ShowWindow();
            tray.Visible = true;
            FormClosing += (s, e) =>
            {
                if (!KeepRunning(e.CloseReason, quitting)) return;
                e.Cancel = true;
                Hide();
                if (!toldTray)
                {
                    toldTray = true;
                    try { tray.ShowBalloonTip(4000, "MilkSuite Phone is still running", "Your phone keeps updating. Right-click the hearthstone by the clock to show the code or quit.", ToolTipIcon.Info); } catch { }
                }
            };
            FormClosed += (s, e) => { tray.Visible = false; tray.Dispose(); tick.Stop(); reader.Stop(); if (server != null) server.Stop(); };
        }

        /// <summary>The item picture and name list, with its background lookup running (Wowhead unless told otherwise).</summary>
        internal static IconCache MakeIcons(string file, Func<int, IconCache.Info> lookup)
        {
            var c = new IconCache(file, lookup);
            c.Start();
            return c;
        }

        void Place()
        {
            int w = ClientSize.Width, m = 20;
            status.SetBounds(m, 12, w - 2 * m, 30);
            qr.SetBounds((w - 280) / 2, 50, 280, 280);
            help.SetBounds(m, 340, w - 2 * m, 92);
            link.SetBounds(m, 440, w - 2 * m, 24);
            copy.SetBounds(m, 476, (w - 2 * m - 10) / 2, 32);
            fresh.SetBounds(m + (w - 2 * m - 10) / 2 + 10, 476, (w - 2 * m - 10) / 2, 32);
        }

        void Restart()
        {
            if (server != null) server.Stop();
            server = new PhoneServer(settings.Code, State, Gold, () => map, Asset);
            server.MapAsked += () => { mapAsked = DateTime.UtcNow; reader.MapWanted = true; };
            try
            {
                int port = server.Start(settings.Port);
                address = PhoneSettings.LanAddress();
                if (address == null)
                {
                    SetQr(null);
                    help.Text = "This PC isn't on a network. Connect it to your home Wi-Fi or router, then reopen MilkSuite Phone.";
                    link.Text = "";
                    return;
                }
                string url = "http://" + address + ":" + port + "/?k=" + settings.Code;
                link.Text = url;
                SetQr(Qr.Picture(url, 8));
                help.Text = "Scan this with your phone's camera. Your phone must be on the same Wi-Fi as this PC.\n"
                    + "If Windows asks, allow MilkSuite Phone on private networks.\n"
                    + "Keep this window open (minimised is fine).";
            }
            catch (Exception ex)
            {
                SetQr(null);
                help.Text = "Couldn't start: " + ex.Message;
                link.Text = "";
            }
        }

        void SetQr(Image img) { var old = qr.Image; qr.Image = img; if (old != null) old.Dispose(); qr.Visible = img != null; }

        void Refresh2()
        {
            bool live = reader.State.Live;
            if (live) { status.Text = "Live"; status.ForeColor = Color.FromArgb(125, 255, 138); }
            else if (reader.WowFound) { status.Text = "WoW seen, Mini Screen not seen"; status.ForeColor = Color.FromArgb(255, 209, 0); }
            else { status.Text = "WoW not seen"; status.ForeColor = Color.FromArgb(230, 120, 100); }
            if (reader.WowWindow != IntPtr.Zero) { var exe = WowFiles.ExeOf(reader.WowWindow); if (exe != null) wowExe = exe; }
            if (reader.MapWanted && (DateTime.UtcNow - mapAsked).TotalSeconds > 4) { reader.MapWanted = false; map = null; }
            // The PC's address can change (Wi-Fi back on, new router address).
            var now = PhoneSettings.LanAddress();
            if (now != address && server != null) Restart();
        }

        // ---- What the phone asks for (called on the web server's threads) ----

        string State()
        {
            lock (iconLock) return StateJson(reader.State, icons.Get, reader.WowFound);
        }

        /// <summary>What /api/state answers: the mini screen's state, the icons known for its items, and whether WoW is seen.</summary>
        internal static string StateJson(MiniState st, Func<int, IconCache.Info> icon, bool wow)
        {
            var snap = st.Snapshot();
            var ids = new HashSet<int>();
            foreach (var kv in (Dictionary<string, object>)snap["slots"]) ids.Add((int)((object[])kv.Value)[0]);
            foreach (Dictionary<string, object> b in (IEnumerable<object>)snap["bags"]) ids.Add((int)b["id"]);
            var known = new Dictionary<string, object>();
            foreach (int id in ids)
            {
                if (id <= 0) continue;
                var i = icon(id);
                if (i != null) known[id.ToString()] = new object[] { i.Icon, i.Name };
            }
            return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Serialize(new Dictionary<string, object> { { "state", snap }, { "icons", known }, { "wow", wow } });
        }

        // GoldTrail's history only changes on /reload or logout: read it again when the file changes, or once a minute.
        string Gold()
        {
            lock (goldLock)
            {
                try
                {
                    string file = WowFiles.Newest(wowExe);
                    if (file == null) return "{}";
                    var written = File.GetLastWriteTimeUtc(file);
                    if (file != goldFile || written != goldWritten || (DateTime.UtcNow - goldRead).TotalSeconds >= 60)
                    {
                        goldFile = file; goldWritten = written; goldRead = DateTime.UtcNow;
                        var g = MiniGold.Read(file, (long)reader.State.Snapshot()["copper"], DateTime.Now);
                        goldJson = g == null ? "{}" : json.Serialize(g);
                    }
                    return goldJson ?? "{}";
                }
                catch { return "{}"; }
            }
        }

        static readonly Dictionary<string, byte[]> assets = new Dictionary<string, byte[]>();
        internal static byte[] Asset(string name)
        {
            lock (assets)
            {
                byte[] b;
                if (assets.TryGetValue(name, out b)) return b;
                if (name == "icon.png") b = HomeIcon();
                else
                    using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("web/" + name))
                        if (s != null) { var ms = new MemoryStream(); s.CopyTo(ms); b = ms.ToArray(); }
                assets[name] = b;
                return b;
            }
        }

        static byte[] HomeIcon()
        {
            try
            {
                using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("hearthstone.ico"))
                using (var ico = new Icon(s, 256, 256))
                using (var src = ico.ToBitmap())
                using (var bmp = new Bitmap(192, 192))
                {
                    using (var g = Graphics.FromImage(bmp))
                    {
                        g.Clear(Color.FromArgb(8, 8, 10));
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        g.DrawImage(src, 16, 16, 160, 160);
                    }
                    var ms = new MemoryStream(); bmp.Save(ms, ImageFormat.Png); return ms.ToArray();
                }
            }
            catch { return null; }
        }
    }
}
