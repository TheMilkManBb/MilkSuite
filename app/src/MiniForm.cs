using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MilkSuiteLog
{
    /// <summary>
    /// The mini screen: a borderless window filling the small monitor the player
    /// chose, showing app\ui\mini\mini.html. It only shows; it takes no clicks.
    /// </summary>
    sealed class MiniForm : Form
    {
        readonly MiniReader reader;
        readonly IconCache icons;
        readonly WebView2 view = new WebView2 { Dock = DockStyle.Fill };
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        bool ready;
        /// <summary>The saved-data file holding GoldTrail's history (the newest MilkSuite.lua).</summary>
        public Func<string> GoldFile;
        string goldFile; DateTime goldWritten, goldSent;

        public MiniForm(MiniReader reader, IconCache icons, Screen screen)
        {
            this.reader = reader;
            this.icons = icons;
            Text = "MilkSuite mini screen";
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.FromArgb(8, 8, 10);
            Bounds = screen.Bounds;
            Controls.Add(view);
            reader.Changed += OnChanged;
            icons.Found += OnIcon;
            reader.MapImage += OnMap;
            Load += async (s, e) =>
            {
                try
                {
                    string loader;
                    string ui = Embedded.Unpack(out loader);
                    try { CoreWebView2Environment.SetLoaderDllFolderPath(loader); } catch { }   // already set by the main window
                    var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Embedded.Root, "WebView2"));
                    await view.EnsureCoreWebView2Async(env);
                    var core = view.CoreWebView2;
                    core.Settings.AreDevToolsEnabled = false;
                    core.Settings.IsStatusBarEnabled = false;
                    core.Settings.AreDefaultContextMenusEnabled = false;
                    core.Settings.IsZoomControlEnabled = false;
                    core.SetVirtualHostNameToFolderMapping(WebUi.Host, ui, CoreWebView2HostResourceAccessKind.Allow);
                    core.NewWindowRequested += (ns, ne) => ne.Handled = true;
                    core.NavigationStarting += (ns, ne) => { if (!ne.Uri.StartsWith("https://" + WebUi.Host + "/")) ne.Cancel = true; };
                    core.WebMessageReceived += (ns, ne) =>
                    {
                        try
                        {
                            var m = json.Deserialize<Dictionary<string, object>>(ne.WebMessageAsJson);
                            if (WebUi.Str(m, "cmd") == "ready") { ready = true; SendState(); }
                        }
                        catch { }
                    };
                    core.Navigate("https://" + WebUi.Host + "/mini/mini.html");
                }
                catch { }
            };
        }

        /// <summary>Moves the window to another monitor.</summary>
        public void MoveTo(Screen screen) { Bounds = screen.Bounds; }

        void Post(object o)
        {
            if (!ready || IsDisposed) return;
            try { view.CoreWebView2.PostWebMessageAsJson(json.Serialize(o)); } catch { }
        }

        void SendState()
        {
            var snap = reader.State.Snapshot();
            var ids = new HashSet<int>();
            foreach (var kv in (Dictionary<string, object>)snap["slots"]) ids.Add((int)((object[])kv.Value)[0]);
            foreach (Dictionary<string, object> b in (IEnumerable<object>)snap["bags"]) ids.Add((int)b["id"]);
            var known = new Dictionary<string, object>();
            foreach (int id in ids)
            {
                if (id <= 0) continue;
                var i = icons.Get(id);
                if (i != null) known[id.ToString()] = new object[] { i.Icon, i.Name };
            }
            Post(new Dictionary<string, object> { { "type", "state" }, { "state", snap }, { "icons", known } });
            if ((int)snap["page"] == 2) SendGold((long)snap["copper"]);
        }

        // GoldTrail's history only changes on /reload or logout: read it again when
        // the file changes, or once a minute.
        void SendGold(long copper)
        {
            try
            {
                string file = GoldFile == null ? null : GoldFile();
                if (file == null) return;
                var written = File.GetLastWriteTimeUtc(file);
                if (file == goldFile && written == goldWritten && (DateTime.UtcNow - goldSent).TotalSeconds < 60) return;
                goldFile = file; goldWritten = written; goldSent = DateTime.UtcNow;
                var g = MiniGold.Read(file, copper, DateTime.Now);
                if (g == null) return;
                g["type"] = "gold";
                Post(g);
            }
            catch { }
        }

        void OnChanged() { Ui(SendState); }
        void OnIcon(int id, IconCache.Info i) { Ui(() => Post(new Dictionary<string, object> { { "type", "icon" }, { "id", id }, { "icon", i.Icon }, { "name", i.Name } })); }
        void OnMap(byte[] jpg) { Ui(() => Post(new Dictionary<string, object> { { "type", "map" }, { "src", "data:image/jpeg;base64," + Convert.ToBase64String(jpg) } })); }

        void Ui(Action a)
        {
            if (IsDisposed || !IsHandleCreated) return;
            try { BeginInvoke(a); } catch { }
        }

        // Never takes the focus away from the game.
        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams
        {
            get { var cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x80; return cp; }   // WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            reader.Changed -= OnChanged;
            icons.Found -= OnIcon;
            reader.MapImage -= OnMap;
            base.OnFormClosed(e);
        }
    }
}
