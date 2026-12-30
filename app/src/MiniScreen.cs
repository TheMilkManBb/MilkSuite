using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

namespace MilkSuiteLog
{
    /// <summary>What the mini screen knows: bags, gold, the chosen page, and whether it's live.</summary>
    sealed class MiniState
    {
        public sealed class SlotItem { public int Id, Count, Quality; }
        public int Page = 1;
        int gamePage;   // the page the game last sent
        public long Copper = -1;
        public Dictionary<int, int> BagSlots = new Dictionary<int, int>();
        public Dictionary<int, int> BagItem = new Dictionary<int, int>();
        public Dictionary<string, SlotItem> Slots = new Dictionary<string, SlotItem>();
        public bool Live, TestPattern;
        public DateTime LastSeen;
        public readonly object Lock = new object();
        public const double LiveSeconds = 5;

        /// <summary>Takes in one frame's records; true if anything changed.</summary>
        public bool Apply(List<MiniStrip.Record> recs)
        {
            bool changed = false;
            lock (Lock)
            {
                foreach (var r in recs)
                {
                    if (r.Type == 1)
                    {
                        bool test = r.Page == 9;
                        if (test != TestPattern) { TestPattern = test; changed = true; }
                        if (!test && r.Page >= 1 && r.Page <= 3 && r.Page != gamePage)
                        {
                            gamePage = r.Page;
                            if (r.Page != Page) { Page = r.Page; changed = true; }
                        }
                    }
                    else if (r.Type == 2) { if (r.Copper != Copper) { Copper = r.Copper; changed = true; } }
                    else if (r.Type == 3)
                    {
                        int had;
                        bool knew = BagSlots.TryGetValue(r.Bag, out had);
                        int hadItem; BagItem.TryGetValue(r.Bag, out hadItem);
                        if (r.Slots == 0)
                        {
                            if (knew) { BagSlots.Remove(r.Bag); BagItem.Remove(r.Bag); changed = true; }
                        }
                        else if (!knew || had != r.Slots || hadItem != r.ItemId) { BagSlots[r.Bag] = r.Slots; BagItem[r.Bag] = r.ItemId; changed = true; }
                        string pre = r.Bag + ":";
                        foreach (var k in Slots.Keys.Where(k => k.StartsWith(pre) && int.Parse(k.Substring(pre.Length)) > r.Slots).ToList())
                        { Slots.Remove(k); changed = true; }
                    }
                    else if (r.Type == 4)
                    {
                        string key = r.Bag + ":" + r.Slot;
                        int slots;
                        if (BagSlots.TryGetValue(r.Bag, out slots) && r.Slot > slots) continue;
                        SlotItem it;
                        bool had = Slots.TryGetValue(key, out it);
                        if (r.ItemId == 0) { if (had) { Slots.Remove(key); changed = true; } }
                        else if (!had || it.Id != r.ItemId || it.Count != r.Count || it.Quality != r.Quality)
                        { Slots[key] = new SlotItem { Id = r.ItemId, Count = r.Count, Quality = r.Quality }; changed = true; }
                    }
                }
            }
            return changed;
        }

        public void Seen(DateTime now) { lock (Lock) { LastSeen = now; Live = true; } }

        /// <summary>Marks it not live after 5 seconds without a good frame; true if that just happened.</summary>
        public bool CheckLive(DateTime now)
        {
            lock (Lock)
            {
                if (Live && (now - LastSeen).TotalSeconds > LiveSeconds) { Live = false; return true; }
                return false;
            }
        }

        Dictionary<string, object> ToDict()
        {
            var slots = new Dictionary<string, object>();
            foreach (var kv in Slots) slots[kv.Key] = new object[] { kv.Value.Id, kv.Value.Count, kv.Value.Quality };
            return new Dictionary<string, object>
            {
                { "page", Page }, { "copper", Copper }, { "live", Live }, { "test", TestPattern },
                { "lastSeen", LastSeen == default(DateTime) ? "" : LastSeen.ToString("o", CultureInfo.InvariantCulture) },
                { "bags", BagSlots.Keys.OrderBy(b => b).Select(b => new Dictionary<string, object> { { "bag", b }, { "slots", BagSlots[b] }, { "id", BagItem.ContainsKey(b) ? BagItem[b] : 0 } }).ToList() },
                { "slots", slots },
            };
        }
        public Dictionary<string, object> Snapshot() { lock (Lock) return ToDict(); }
        public string ToJson() { lock (Lock) return new JavaScriptSerializer().Serialize(ToDict()); }

        public void Save(string path)
        {
            try
            {
                string tmp = path + ".tmp";
                File.WriteAllText(tmp, ToJson(), new UTF8Encoding(false));
                if (File.Exists(path)) File.Delete(path);
                File.Move(tmp, path);
            }
            catch { }
        }

        static int Int(object o) { try { return Convert.ToInt32(o, CultureInfo.InvariantCulture); } catch { return 0; } }

        public static MiniState Load(string path)
        {
            var st = new MiniState();
            try
            {
                if (!File.Exists(path)) return st;
                var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(path));
                st.Page = Math.Max(1, Math.Min(3, Int(d["page"])));
                st.Copper = Convert.ToInt64(d["copper"], CultureInfo.InvariantCulture);
                string ls = d["lastSeen"] as string;
                if (!string.IsNullOrEmpty(ls)) st.LastSeen = DateTime.Parse(ls, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind);
                foreach (var o in (System.Collections.ArrayList)d["bags"])
                {
                    var b = (Dictionary<string, object>)o;
                    st.BagSlots[Int(b["bag"])] = Int(b["slots"]);
                    st.BagItem[Int(b["bag"])] = Int(b["id"]);
                }
                foreach (var kv in (Dictionary<string, object>)d["slots"])
                {
                    var a = (System.Collections.ArrayList)kv.Value;
                    st.Slots[kv.Key] = new SlotItem { Id = Int(a[0]), Count = Int(a[1]), Quality = Int(a[2]) };
                }
            }
            catch { return new MiniState(); }
            return st;
        }
    }

    /// <summary>
    /// Looks at the corners of the WoW window ten times a second for the Mini Screen
    /// strip and keeps a MiniState from it. It only copies pixels from the screen;
    /// it never sends anything to the game.
    /// </summary>
    sealed class MiniReader : IDisposable
    {
        [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left, Top, Right, Bottom; }
        [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
        [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref POINT p);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder name, int max);

        /// <summary>WoW's game window has the class GxWindowClass; other "Wow..." programs (WowUp, the voice helper) don't.</summary>
        public static bool LooksLikeWow(string processName, string windowClass)
        {
            if ((windowClass ?? "").StartsWith("GxWindowClass", StringComparison.Ordinal)) return true;   // GxWindowClass, ...D3d, ...OpenGl
            string n = processName ?? "";
            if (!n.StartsWith("Wow", StringComparison.OrdinalIgnoreCase)) return false;
            foreach (var not in NotWow) if (n.StartsWith(not, StringComparison.OrdinalIgnoreCase)) return false;
            return true;
        }
        static readonly string[] NotWow = { "WowUp", "WowVoiceProxy", "WowLauncher", "WowError", "WowMatrix" };

        /// <summary>True while the WoW window is found (whether or not the strip is).</summary>
        public bool WowFound { get; private set; }

        public const int CornerW = 260, CornerH = 48;   // room for both strips in one corner
        public readonly MiniState State;
        public readonly DockState Dock = new DockState();
        /// <summary>Copy the minimap (only while the mini screen window shows it).</summary>
        public volatile bool MapWanted;
        /// <summary>Copy it whatever page the game shows (MilkSuite Phone's own Minimap tab).</summary>
        public volatile bool MapAnyPage;
        /// <summary>WoW's window, while found.</summary>
        public IntPtr WowWindow { get { return WowFound ? wow : IntPtr.Zero; } }
        readonly string statePath;
        public event Action Changed;
        /// <summary>The minimap's box in the WoW window's client area, as fractions (left, top, width, height); null = top right default.</summary>
        public RectangleF? MapBox;
        public event Action<byte[]> MapImage;
        System.Threading.Timer timer;
        int busy, lastSeq = -1, lastDockSeq = -1, cornerFirst;
        IntPtr wow; DateTime wowChecked, lastRaise, lastSaved, lastMap;
        bool pending, unsaved;
        public Rectangle Client { get; private set; }

        public MiniReader(string statePath) : this(statePath, true) { }
        MiniReader(string statePath, bool load)
        {
            this.statePath = statePath;
            State = load ? MiniState.Load(statePath) : new MiniState();
        }

        public void Start() { if (timer == null) timer = new System.Threading.Timer(_ => Tick(), null, 0, 100); }
        public void Stop()
        {
            if (timer != null) { timer.Dispose(); timer = null; }
            if (unsaved) { State.Save(statePath); unsaved = false; }
        }
        public void Dispose() { Stop(); }

        /// <summary>The WoW window's client area on screen right now, if WoW is open and not minimised.</summary>
        public static Rectangle? FindWowClient()
        {
            var r = new MiniReader(null, false);
            IntPtr h = r.FindWow();
            if (h == IntPtr.Zero || IsIconic(h)) return null;
            RECT rc; var p = new POINT();
            if (!GetClientRect(h, out rc) || !ClientToScreen(h, ref p)) return null;
            return new Rectangle(p.X, p.Y, rc.Right - rc.Left, rc.Bottom - rc.Top);
        }

        IntPtr FindWow()
        {
            if (wow != IntPtr.Zero && IsWindow(wow) && (DateTime.UtcNow - wowChecked).TotalSeconds < 3) return wow;
            wowChecked = DateTime.UtcNow;
            wow = IntPtr.Zero;
            foreach (var p in Process.GetProcesses())
            {
                try
                {
                    IntPtr hw = p.MainWindowHandle;
                    if (hw == IntPtr.Zero) continue;
                    var cls = new StringBuilder(64);
                    GetClassName(hw, cls, cls.Capacity);
                    if (LooksLikeWow(p.ProcessName, cls.ToString())) { wow = hw; break; }
                }
                catch { }
                finally { p.Dispose(); }
            }
            return wow;
        }

        static int[] Grab(Rectangle r)
        {
            using (var bmp = new Bitmap(r.Width, r.Height, PixelFormat.Format32bppArgb))
            {
                using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(r.X, r.Y, 0, 0, r.Size);
                var data = bmp.LockBits(new Rectangle(0, 0, r.Width, r.Height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                var px = new int[r.Width * r.Height];
                Marshal.Copy(data.Scan0, px, 0, px.Length);
                bmp.UnlockBits(data);
                return px;
            }
        }

        /// <summary>Looks in the four corners for the mini screen's strip and the Stream Dock's.</summary>
        void Look(Rectangle client, out MiniStrip.Frame mini, out MiniStrip.Frame dock)
        {
            mini = null; dock = null;
            int w = Math.Min(CornerW, client.Width), h = Math.Min(CornerH, client.Height);
            if (w < 150 || h < 12) return;
            var corners = new[] {
                new Rectangle(client.Left, client.Top, w, h), new Rectangle(client.Right - w, client.Top, w, h),
                new Rectangle(client.Left, client.Bottom - h, w, h), new Rectangle(client.Right - w, client.Bottom - h, w, h) };
            for (int k = 0; k < 4 && (mini == null || dock == null); k++)
            {
                int i = (cornerFirst + k) % 4;
                var px = Grab(corners[i]);
                if (mini == null) { var f = MiniStrip.Decode(px, w, h); if (f.Ok) { mini = f; cornerFirst = i; } }
                if (dock == null) { var f = MiniStrip.Decode(px, w, h, MiniStrip.DockSync); if (f.Ok) dock = f; }
            }
        }

        void Tick()
        {
            if (Interlocked.Exchange(ref busy, 1) == 1) return;
            try
            {
                var now = DateTime.Now;
                MiniStrip.Frame f = null, d = null;
                IntPtr h = FindWow();
                bool found = h != IntPtr.Zero && !IsIconic(h);
                if (found != WowFound) { WowFound = found; pending = true; }
                if (WowFound)
                {
                    RECT r; var p = new POINT();
                    if (GetClientRect(h, out r) && ClientToScreen(h, ref p))
                    {
                        Client = new Rectangle(p.X, p.Y, r.Right - r.Left, r.Bottom - r.Top);
                        try { Look(Client, out f, out d); } catch { f = null; d = null; }
                    }
                }
                if (f != null)
                {
                    bool wasLive = State.Live;
                    State.Seen(now);
                    if (!wasLive) pending = true;
                    if (f.Seq != lastSeq)
                    {
                        lastSeq = f.Seq;
                        if (State.Apply(MiniStrip.Parse(f.Payload))) { pending = true; unsaved = true; }
                    }
                }
                else if (State.CheckLive(now)) pending = true;
                if (d != null)
                {
                    bool was = Dock.Live;
                    Dock.Seen(now);
                    if (!was) pending = true;
                    if (d.Seq != lastDockSeq) { lastDockSeq = d.Seq; if (Dock.Apply(d.Payload)) pending = true; }
                }
                else if (Dock.CheckLive(now)) pending = true;

                if (pending && (now - lastRaise).TotalMilliseconds >= 200)
                {
                    pending = false; lastRaise = now;
                    var c = Changed; if (c != null) c();
                }
                if (unsaved && (now - lastSaved).TotalSeconds >= 10) { lastSaved = now; unsaved = false; State.Save(statePath); }
                if (MapWanted && (State.Page == 3 || MapAnyPage) && f != null && (now - lastMap).TotalMilliseconds >= 250) { lastMap = now; GrabMap(); }
            }
            catch { }
            finally { Interlocked.Exchange(ref busy, 0); }
        }

        /// <summary>The minimap's place on screen: the chosen box, or the default top-right square.</summary>
        public Rectangle MapRect() { return MapRect(Client); }
        public Rectangle MapRect(Rectangle c)
        {
            if (MapBox.HasValue)
            {
                var b = MapBox.Value;
                return new Rectangle(c.Left + (int)(b.X * c.Width), c.Top + (int)(b.Y * c.Height), Math.Max(20, (int)(b.Width * c.Width)), Math.Max(20, (int)(b.Height * c.Height)));
            }
            int size = (int)Math.Round(190 * c.Height / 1080.0 * 1.0);
            size = Math.Max(80, size);
            return new Rectangle(c.Right - size - (int)(20 * c.Height / 1080.0), c.Top + (int)(20 * c.Height / 1080.0), size, size);
        }

        void GrabMap()
        {
            var r = MapRect();
            if (r.Width <= 0 || r.Height <= 0) return;
            using (var bmp = new Bitmap(r.Width, r.Height, PixelFormat.Format24bppRgb))
            {
                using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(r.X, r.Y, 0, 0, r.Size);
                using (var ms = new MemoryStream())
                {
                    bmp.Save(ms, ImageFormat.Jpeg);
                    var m = MapImage; if (m != null) m(ms.ToArray());
                }
            }
        }
    }
}
