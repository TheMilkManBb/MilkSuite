using System;
using System.Collections;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    // The mini screen: reads the Mini Screen strip from WoW and shows bags, gold
    // or the minimap on a second monitor.
    public sealed partial class MainForm
    {
        MiniReader miniReader;
        IconCache miniIcons;
        MiniForm miniForm;

        static Screen ScreenNamed(string name)
        {
            var all = Screen.AllScreens;
            return all.FirstOrDefault(s => s.DeviceName == name) ?? all.FirstOrDefault(s => !s.Primary) ?? Screen.PrimaryScreen;
        }

        /// <summary>Starts (or moves) the mini screen on the monitor with this device name.</summary>
        void StartMini(string screenName)
        {
            try
            {
                EnsureMiniReader();
                if (miniIcons == null) { miniIcons = new IconCache(Path.Combine(Embedded.Root, "icon-names.json")); miniIcons.Start(); }
                var screen = ScreenNamed(screenName);
                bool windowed = settings.MiniShow == "window";
                if (miniForm != null && !miniForm.IsDisposed && miniForm.Windowed != windowed) { var old = miniForm; miniForm = null; old.Close(); }
                if (miniForm == null || miniForm.IsDisposed)
                {
                    var f = new MiniForm(miniReader, miniIcons, screen, windowed, settings.MiniPlace);
                    f.GoldFile = NewestSavedData;
                    f.Placed = r => { settings.MiniPlace = new[] { r.X, r.Y, r.Width, r.Height }; settings.Save(settingsFile); };
                    // Closing the window turns the mini screen off (as the switch on the app's page would).
                    f.FormClosed += (s, e) =>
                    {
                        if (miniForm != f || e.CloseReason != CloseReason.UserClosing) return;
                        if (f.WindowState == FormWindowState.Normal) settings.MiniPlace = new[] { f.Left, f.Top, f.Width, f.Height };
                        miniForm = null; settings.MiniOn = false; settings.Save(settingsFile);
                        if (miniReader != null) { miniReader.MapWanted = false; if (!settings.DockOn) miniReader.Stop(); }
                        WebMini();
                    };
                    miniForm = f;
                    miniForm.Show();
                }
                else miniForm.MoveTo(screen);
                miniForm.SetView(settings.MiniBags, settings.MiniEvery);
                miniReader.MapWanted = true;
                miniReader.Start();
            }
            catch { }
        }

        /// <summary>The strip reader, shared by the mini screen and the Stream Dock.</summary>
        void EnsureMiniReader()
        {
            Directory.CreateDirectory(Embedded.Root);
            if (miniReader == null)
            {
                miniReader = new MiniReader(Path.Combine(Embedded.Root, "mini-state.json"));
                miniReader.Changed += () => { try { BeginInvoke((Action)(() => {
                    if (miniLiveShown != (settings.MiniOn && miniReader.State.Live) || miniWowShown != miniReader.WowFound) WebMini();
                    if (dockLiveShown != (settings.DockOn && miniReader.Dock.Live) || dockWowShown != miniReader.WowFound) WebDock();
                })); } catch { } };
            }
            miniReader.MapBox = MapBoxFromSettings();
        }

        string NewestSavedData()
        {
            try
            {
                return watched.Where(w => File.Exists(w.File)).OrderByDescending(w => File.GetLastWriteTimeUtc(w.File)).Select(w => w.File).FirstOrDefault();
            }
            catch { return null; }
        }

        bool miniLiveShown, miniWowShown;

        RectangleF? MapBoxFromSettings()
        {
            var b = settings.MiniMap;
            if (b == null || b.Length != 4) return null;
            return new RectangleF(b[0], b[1], b[2], b[3]);
        }

        /// <summary>The Mini screen page: on or off, the monitors, live or not.</summary>
        void WebMini()
        {
            var screens = Screen.AllScreens.OrderBy(sc => sc.Bounds.X).ThenBy(sc => sc.Bounds.Y)
                .Select(sc => new Dictionary<string, object> { { "name", sc.DeviceName }, { "w", sc.Bounds.Width }, { "h", sc.Bounds.Height }, { "primary", sc.Primary } }).ToList();
            string chosen = ScreenNamed(settings.MiniScreen).DeviceName;
            miniLiveShown = miniReader != null && settings.MiniOn && miniReader.State.Live;
            miniWowShown = miniReader != null && miniReader.WowFound;
            WebPost("mini", new Dictionary<string, object> {
                { "on", settings.MiniOn }, { "live", miniLiveShown }, { "screen", chosen }, { "screens", screens }, { "map", settings.MiniMap != null }, { "wow", miniWowShown },
                { "show", settings.MiniShow == "window" ? "window" : "full" }, { "bags", settings.MiniBags == "one" ? "one" : "all" }, { "every", settings.MiniEvery } });
        }

        void MiniSet(Dictionary<string, object> m)
        {
            if (m.ContainsKey("on")) settings.MiniOn = WebUi.Bool(m, "on");
            if (m.ContainsKey("screen") && WebUi.Str(m, "screen") != null) settings.MiniScreen = WebUi.Str(m, "screen");
            if (m.ContainsKey("show")) settings.MiniShow = WebUi.Str(m, "show") == "window" ? "window" : "full";
            if (m.ContainsKey("bags")) settings.MiniBags = WebUi.Str(m, "bags") == "one" ? "one" : "all";
            if (m.ContainsKey("every")) { int ev; int.TryParse(Convert.ToString(m["every"], System.Globalization.CultureInfo.InvariantCulture), out ev); settings.MiniEvery = Math.Max(0, Math.Min(3600, ev)); }
            if (m.ContainsKey("map"))
            {
                var list = m["map"] as IEnumerable;
                float[] box = null;
                if (list != null && !(m["map"] is string))
                {
                    var nums = list.Cast<object>().Select(o => Convert.ToSingle(o, System.Globalization.CultureInfo.InvariantCulture)).ToArray();
                    if (nums.Length == 4 && nums.All(n => n >= 0 && n <= 1) && nums[2] > 0 && nums[3] > 0) box = nums;
                }
                settings.MiniMap = box;
                if (miniReader != null) miniReader.MapBox = MapBoxFromSettings();
            }
            settings.Save(settingsFile);
            if (settings.MiniOn) StartMini(settings.MiniScreen); else StopMini();
            WebMini();
        }

        /// <summary>A big number on each monitor for two seconds, as on the page's list.</summary>
        void MiniIdentify()
        {
            var screens = Screen.AllScreens.OrderBy(sc => sc.Bounds.X).ThenBy(sc => sc.Bounds.Y).ToList();
            for (int i = 0; i < screens.Count; i++)
            {
                var b = screens[i].Bounds;
                var f = new Form
                {
                    FormBorderStyle = FormBorderStyle.None, StartPosition = FormStartPosition.Manual, ShowInTaskbar = false, TopMost = true,
                    BackColor = Color.FromArgb(20, 16, 12), Bounds = new Rectangle(b.X + b.Width / 2 - 110, b.Y + b.Height / 2 - 110, 220, 220),
                };
                var label = new Label
                {
                    Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleCenter, ForeColor = Color.FromArgb(255, 209, 0),
                    Font = new Font(FontFamily.GenericSansSerif, 96, FontStyle.Bold), Text = (i + 1).ToString(),
                };
                f.Controls.Add(label);
                f.Show();
                var t = new Timer { Interval = 2000 };
                t.Tick += (s, e) => { t.Stop(); t.Dispose(); f.Close(); f.Dispose(); };
                t.Start();
            }
        }

        /// <summary>A picture of the WoW window for the page's "Adjust" box.</summary>
        void MiniShot()
        {
            try
            {
                var c = MiniReader.FindWowClient();
                if (!c.HasValue) { SetStatus("Open WoW (in a window or Windowed (Fullscreen)) to adjust the minimap's place."); return; }
                var r = c.Value;
                using (var full = new Bitmap(r.Width, r.Height, PixelFormat.Format24bppRgb))
                {
                    using (var g = Graphics.FromImage(full)) g.CopyFromScreen(r.X, r.Y, 0, 0, r.Size);
                    int w = Math.Min(720, r.Width), h = (int)Math.Round(r.Height * (w / (double)r.Width));
                    using (var small = new Bitmap(w, h, PixelFormat.Format24bppRgb))
                    {
                        using (var g = Graphics.FromImage(small)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(full, 0, 0, w, h); }
                        using (var ms = new MemoryStream())
                        {
                            small.Save(ms, ImageFormat.Jpeg);
                            var reader = miniReader ?? new MiniReader(Path.Combine(Embedded.Root, "mini-state.json"));
                            reader.MapBox = MapBoxFromSettings();
                            var box = reader.MapRect(r);
                            WebPost("miniShot", new Dictionary<string, object> {
                                { "src", "data:image/jpeg;base64," + Convert.ToBase64String(ms.ToArray()) },
                                { "box", new[] { (box.X - r.X) / (double)r.Width, (box.Y - r.Y) / (double)r.Height, box.Width / (double)r.Width, box.Height / (double)r.Height } } });
                        }
                    }
                }
            }
            catch { }
        }

        void StopMini()
        {
            try
            {
                if (miniReader != null) { miniReader.MapWanted = false; if (!settings.DockOn) miniReader.Stop(); }
                if (miniForm != null && !miniForm.IsDisposed) miniForm.Close();
                miniForm = null;
            }
            catch { }
        }
    }
}
