using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Linq;
using System.Net;
using System.Text.RegularExpressions;
using System.Threading;

namespace MilkSuiteLog
{
    /// <summary>
    /// The Stream Dock's icon buttons (Hearthstone, Mail and the game keys) as 144 x 144 PNGs: the real
    /// game icon, fetched once from Wowhead's icon pictures and kept in dock-icons\, with a label and a
    /// line under it. The plugin shows them as they are (the N4 can't put a picture inside a drawn button).
    /// </summary>
    static class DockIcons
    {
        public sealed class Face { public string Icon, Label, Sub; public bool Lit; public string Sig { get { return Icon + "|" + Label + "|" + Sub + "|" + Lit; } } }

        public static string Url(string icon)
        {
            if (icon == null || !Regex.IsMatch(icon, "^[a-z0-9_]+$")) return null;
            return "https://wow.zamimg.com/images/wow/icons/large/" + icon + ".jpg";
        }

        static string Time(int s) { return s >= 3600 ? (s / 3600) + "h " + (s % 3600 / 60) + "m" : s >= 60 ? (s / 60) + "m" : s + "s"; }

        /// <summary>What each icon button shows now.</summary>
        public static Dictionary<string, Face> Buttons(DockState st, bool wowFound, DateTime nowUtc)
        {
            bool live, keys, mail; int? hearth; string place;
            lock (st.Lock) { live = st.Live; keys = st.KeysReady; mail = st.Mail; hearth = st.Hearth; place = st.HearthPlace ?? ""; }
            string wait = !wowFound ? "WoW not seen" : !live ? "No dots seen" : !keys ? "After combat" : null;
            Func<string, string, string, Face> key = (icon, label, readyText) =>
                new Face { Icon = icon, Label = label, Sub = wait ?? readyText, Lit = wait == null };
            Func<string, string> ready = k => k == "allbags" ? "Open all" : k == "character" || k == "map" ? "Open" : k == "interact" ? "Target" : k == "hearth" ? place : "Take one";
            var d = new Dictionary<string, Face>();
            var h = key("inv_misc_rune_01", "Hearthstone", place);
            if (wait == null && hearth == null) { h.Sub = "Not in bags"; h.Lit = false; }
            else if (wait == null && hearth > 0) { h.Sub = Time(hearth.Value); h.Lit = false; }
            d["hearth"] = h;
            d["mail"] = new Face { Icon = "inv_letter_15", Label = "Mail", Sub = !live ? (wait ?? "") : mail ? "New mail" : "No mail", Lit = live && mail };
            d["character"] = key("inv_misc_head_human_01", "Character", "Open");
            d["interact"] = key("inv_gauntlets_04", "Interact", "Target");
            d["map"] = key("inv_misc_map_01", "World map", "Open");
            d["allbags"] = key("inv_misc_bag_08", "Bags", "Open all");
            d["screenshot"] = key("inv_misc_spyglass_03", "Screenshot", "Take one");
            // The same buttons set to the player's own WoW keys: they need WoW, not MilkSuite's keys or the dots.
            string gone = !wowFound ? "WoW not seen" : null;
            foreach (var k in new[] { "hearth", "character", "interact", "map", "allbags", "screenshot" })
            {
                var f = d[k];
                var own = new Face { Icon = f.Icon, Label = f.Label, Sub = gone ?? ready(k), Lit = gone == null };
                if (k == "hearth" && gone == null)
                {
                    own.Sub = !live ? "" : hearth == null ? "Not in bags" : hearth > 0 ? Time(hearth.Value) : place;
                    if (live && (hearth == null || hearth > 0)) own.Lit = false;
                }
                d[k + "-own"] = own;
            }
            return d;
        }

        /// <summary>A 144 x 144 PNG: the icon (or a plain square), dimmed when not ready, with a label and a line.</summary>
        /// <summary>How many frames the shine takes to sweep across an icon (written as name~1.png .. name~N.png).</summary>
        public const int Frames = 5;

        /// <summary>The same picture with a shine part way across its icon (shine 1..Frames), or pressed (name~p.png).</summary>
        public static byte[] Draw(Image icon, string label, string sub, bool lit, int shine, bool pressed)
        {
            return DrawFrame(icon, label, sub, lit, shine, pressed);
        }
        public static byte[] Draw(Image icon, string label, string sub, bool lit)
        {
            return DrawFrame(icon, label, sub, lit, 0, false);
        }
        static byte[] DrawFrame(Image icon, string label, string sub, bool lit, int shine, bool pressed)
        {
            using (var bmp = new Bitmap(144, 144, PixelFormat.Format32bppArgb))
            {
                using (var g = Graphics.FromImage(bmp))
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                    g.Clear(Color.FromArgb(20, 17, 13));
                    var box = new Rectangle(28, 8, 88, 88);
                    if (icon != null)
                    {
                        if (lit) g.DrawImage(icon, box);
                        else
                        {
                            var cm = new ColorMatrix(new[] {
                                new float[] { .2f, .2f, .2f, 0, 0 }, new float[] { .4f, .4f, .4f, 0, 0 }, new float[] { .1f, .1f, .1f, 0, 0 },
                                new float[] { 0, 0, 0, 1, 0 }, new float[] { 0, 0, 0, 0, 1 } });
                            using (var ia = new ImageAttributes()) { ia.SetColorMatrix(cm); g.DrawImage(icon, box, 0, 0, icon.Width, icon.Height, GraphicsUnit.Pixel, ia); }
                        }
                    }
                    else using (var b = new SolidBrush(lit ? Color.FromArgb(70, 60, 40) : Color.FromArgb(40, 36, 30))) g.FillRectangle(b, box);
                    if (shine > 0)
                    {
                        var state = g.Save();
                        g.SetClip(box);
                        float x = box.X - 50 + shine * (box.Width + 70f) / (Frames + 1);
                        using (var b = new SolidBrush(Color.FromArgb(lit ? 95 : 45, 255, 255, 240)))
                            g.FillPolygon(b, new[] { new PointF(x, box.Bottom), new PointF(x + 22, box.Bottom), new PointF(x + 52, box.Top), new PointF(x + 30, box.Top) });
                        g.Restore(state);
                    }
                    if (pressed) using (var b = new SolidBrush(Color.FromArgb(80, 255, 255, 255))) g.FillRectangle(b, box);
                    using (var pen = new Pen(pressed ? Color.White : lit ? Color.FromArgb(255, 209, 0) : Color.FromArgb(90, 80, 64), pressed ? 6 : 3)) g.DrawRectangle(pen, box);
                    var center = new StringFormat { Alignment = StringAlignment.Center, Trimming = StringTrimming.EllipsisCharacter, FormatFlags = StringFormatFlags.NoWrap };
                    using (var f1 = new Font("Arial", 15, FontStyle.Bold, GraphicsUnit.Pixel))
                    using (var f2 = new Font("Arial", 14, FontStyle.Regular, GraphicsUnit.Pixel))
                    using (var c1 = new SolidBrush(lit ? Color.FromArgb(255, 209, 0) : Color.FromArgb(184, 168, 136)))
                    using (var c2 = new SolidBrush(Color.FromArgb(220, 210, 190)))
                    {
                        g.DrawString(label ?? "", f1, c1, new RectangleF(2, 100, 140, 20), center);
                        g.DrawString(sub ?? "", f2, c2, new RectangleF(2, 121, 140, 20), center);
                    }
                }
                using (var ms = new MemoryStream()) { bmp.Save(ms, ImageFormat.Png); return ms.ToArray(); }
            }
        }

        public sealed class Want { public string File; public Face Face; }

        /// <summary>The Game key buttons' pictures the plugin asks for (dock-want.txt: "icon|label|key" a line).
        /// Odd lines are refused; at most 40.</summary>
        public static List<Want> ReadWants(IEnumerable<string> lines, bool wowFound = true)
        {
            var list = new List<Want>();
            foreach (var line in lines.Take(40))
            {
                var p = (line ?? "").Split('|');
                if (p.Length != 3 || Url(p[0]) == null || p[1].Length > 14 || p[2].Length > 40) continue;
                string combo = "", why;
                bool hasKey = p[2].Length > 0 && DockKeys.Parse(p[2], out combo, out why);
                list.Add(new Want {
                    File = "g-" + DockKeys.Hash(line),
                    Face = new Face { Icon = p[0], Label = p[1], Sub = !hasKey ? "Set a key" : !wowFound ? "WoW not seen" : combo, Lit = hasKey && wowFound } });
            }
            return list;
        }

        // ---- Fetching and keeping the game icons, and writing the pictures for the plugin.
        static readonly Dictionary<string, DateTime> tried = new Dictionary<string, DateTime>();
        static readonly Dictionary<string, string> written = new Dictionary<string, string>();

        static Image Load(string dir, string icon)
        {
            string file = Path.Combine(dir, icon + ".jpg");
            try
            {
                if (File.Exists(file)) using (var s = new MemoryStream(File.ReadAllBytes(file))) return new Bitmap(Image.FromStream(s));
            }
            catch { }
            lock (tried)
            {
                DateTime t;
                if (tried.TryGetValue(icon, out t) && (DateTime.UtcNow - t).TotalMinutes < 10) return null;
                tried[icon] = DateTime.UtcNow;
            }
            string url = Url(icon);
            if (url != null)
                ThreadPool.QueueUserWorkItem(_ =>
                {
                    try
                    {
                        using (var wc = new WebClient())
                        {
                            var bytes = wc.DownloadData(url);
                            if (bytes.Length > 200 && bytes.Length < 200000) { Directory.CreateDirectory(dir); File.WriteAllBytes(file, bytes); lock (written) written.Clear(); }
                        }
                    }
                    catch { }
                });
            return null;
        }

        /// <summary>The pictures both plugins ask for: the main one's (dock-want.txt) and MilkSuite parts' (dock-want-parts.txt).</summary>
        public static List<string> WantLines(string root)
        {
            var lines = new List<string>();
            foreach (var f in new[] { "dock-want.txt", "dock-want-parts.txt" })
                try { string p = Path.Combine(root, f); if (File.Exists(p)) lines.AddRange(File.ReadAllLines(p)); } catch { }
            return lines;
        }

        /// <summary>Writes dock-img\&lt;button&gt;.png for each icon button whose look changed.</summary>
        public static void WriteAll(string root, DockState st, bool wowFound)
        {
            string icons = Path.Combine(root, "dock-icons"), imgs = Path.Combine(root, "dock-img");
            Directory.CreateDirectory(imgs);
            var faces = Buttons(st, wowFound, DateTime.UtcNow);
            try
            {
                foreach (var w in ReadWants(WantLines(root), wowFound)) faces[w.File] = w.Face;
            }
            catch { }
            foreach (var kv in faces)
            {
                string sig = kv.Value.Sig + (File.Exists(Path.Combine(icons, kv.Value.Icon + ".jpg")) ? "+" : "-"), had;
                lock (written) if (written.TryGetValue(kv.Key, out had) && had == sig) continue;
                var img = Load(icons, kv.Value.Icon);
                try
                {
                    Action<string, byte[]> put = (name, png) =>
                    {
                        string file = Path.Combine(imgs, name + ".png"), tmp = file + ".tmp";
                        File.WriteAllBytes(tmp, png);
                        if (File.Exists(file)) File.Replace(tmp, file, null); else File.Move(tmp, file);
                    };
                    // The shine and pressed frames first, so the plugin never plays frames of an older picture.
                    for (int i = 1; i <= Frames; i++) put(kv.Key + "~" + i, Draw(img, kv.Value.Label, kv.Value.Sub, kv.Value.Lit, i, false));
                    put(kv.Key + "~p", Draw(img, kv.Value.Label, kv.Value.Sub, kv.Value.Lit, 0, true));
                    put(kv.Key, Draw(img, kv.Value.Label, kv.Value.Sub, kv.Value.Lit));
                    lock (written) written[kv.Key] = sig;
                }
                catch { }
                finally { if (img != null) img.Dispose(); }
            }
            // Pictures of Game key buttons no longer on the Stream Dock.
            try
            {
                foreach (var file in Directory.GetFiles(imgs, "g-*.png"))
                {
                    string name = Path.GetFileNameWithoutExtension(file), owner = name.Split('~')[0];
                    if (!faces.ContainsKey(owner)) { File.Delete(file); lock (written) written.Remove(owner); }
                }
            }
            catch { }
        }
    }
}
