using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace MilkSuiteLog
{
    /// <summary>
    /// Everything the new look needs is inside MilkSuiteLog.exe, so updating the
    /// app is still one file: the Edge viewer's two .dll files are loaded from the
    /// exe, and its loader and the page (app\ui) are unpacked to
    /// %LocalAppData%\MilkSuite Log\ui on start.
    /// </summary>
    static class Embedded
    {
        public static void Hook()
        {
            AppDomain.CurrentDomain.AssemblyResolve += (s, e) =>
            {
                string name = new AssemblyName(e.Name).Name + ".dll";
                using (var st = typeof(Embedded).Assembly.GetManifestResourceStream("lib/" + name))
                {
                    if (st == null) return null;
                    var b = new byte[st.Length];
                    st.Read(b, 0, b.Length);
                    return Assembly.Load(b);
                }
            };
        }

        public static string Root
        {
            get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MilkSuite Log"); }
        }

        /// <summary>Unpacks the page and the loader for this computer. Returns the page folder.</summary>
        public static string Unpack(out string loaderDir)
        {
            string ui = Path.Combine(Root, "ui"), native = Path.Combine(Root, "native");
            string arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "arm64" : IntPtr.Size == 8 ? "x64" : "x86";
            loaderDir = Path.Combine(native, arch);
            var asm = typeof(Embedded).Assembly;
            foreach (string res in asm.GetManifestResourceNames())
            {
                string name = res.Replace('\\', '/');
                string dest;
                if (name.StartsWith("ui/")) dest = Path.Combine(ui, name.Substring(3).Replace('/', Path.DirectorySeparatorChar));
                else if (name.StartsWith("native/" + arch + "/")) dest = Path.Combine(loaderDir, Path.GetFileName(name));
                else continue;
                using (var st = asm.GetManifestResourceStream(res))
                {
                    var b = new byte[st.Length];
                    st.Read(b, 0, b.Length);
                    try
                    {
                        if (File.Exists(dest) && new FileInfo(dest).Length == b.Length && File.ReadAllBytes(dest).SequenceEqual(b)) continue;
                        Directory.CreateDirectory(Path.GetDirectoryName(dest));
                        File.WriteAllBytes(dest, b);
                    }
                    catch (IOException) { }   // in use by another copy: it's the same file
                }
            }
            return ui;
        }
    }

    /// <summary>The new look: app\ui shown in an Edge view on top of the classic window.</summary>
    sealed class WebUi
    {
        public const string Host = "milksuite.ui";
        /// <summary>
        /// The MemeBoard page shows the converter from here. The app passes its
        /// requests on to the converter's own address (http://localhost:...),
        /// because the viewer won't show a local address inside the app's page.
        /// </summary>
        public const string ConverterHost = "converter.milksuite.ui";
        public Func<string> ConverterUrl;   // http://localhost:port/, or null when it isn't running
        CoreWebView2Environment env;
        static readonly HttpClient http = new HttpClient(new HttpClientHandler { UseProxy = false, AllowAutoRedirect = false }) { Timeout = TimeSpan.FromMinutes(10) };
        readonly Control parent;
        // not docked: docked to fill, it would only get what the classic toolbars leave, and they'd show
        // above it. It covers the whole window inside the frame's edge instead.
        readonly WebView2 view = new WebView2 { Dock = DockStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left, Visible = false };
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        public bool Ready { get; private set; }
        public string Error { get; private set; }
        public event Action<Dictionary<string, object>, string[]> Command;

        public WebUi(Control parent) { this.parent = parent; }

        public async Task<bool> Start()
        {
            try
            {
                string loader;
                string ui = Embedded.Unpack(out loader);
                CoreWebView2Environment.SetLoaderDllFolderPath(loader);
                env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Embedded.Root, "WebView2"));
                parent.Controls.Add(view);
                Fit();
                parent.Layout += (ls, le) => Fit();
                parent.Resize += (ls, le) => Fit();
                view.BringToFront();
                await view.EnsureCoreWebView2Async(env);
                var core = view.CoreWebView2;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.IsStatusBarEnabled = false;
                core.Settings.AreBrowserAcceleratorKeysEnabled = false;
                core.Settings.IsZoomControlEnabled = false;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.SetVirtualHostNameToFolderMapping(Host, ui, CoreWebView2HostResourceAccessKind.Allow);
                core.WebMessageReceived += OnMessage;
                core.AddWebResourceRequestedFilter("https://" + ConverterHost + "/*", CoreWebView2WebResourceContext.All);
                core.WebResourceRequested += PassToConverter;
                core.WebResourceRequested += ServeFile;
                // links open in the real browser
                core.NewWindowRequested += (s, e) => { e.Handled = true; Open(e.Uri); };
                core.NavigationStarting += (s, e) =>
                {
                    if (!e.Uri.StartsWith("https://" + Host + "/")) { e.Cancel = true; Open(e.Uri); }
                };
                core.ProcessFailed += (s, e) => { if (e.ProcessFailedKind == CoreWebView2ProcessFailedKind.BrowserProcessExited) Hide(); };
                core.Navigate("https://" + Host + "/index.html");
                Ready = true;
                return true;
            }
            catch (Exception ex)
            {
                // No Edge viewer on this PC (or it failed): the classic look stays.
                Error = ex.Message;
                try { parent.Controls.Remove(view); view.Dispose(); } catch { }
                return false;
            }
        }

        async void PassToConverter(object s, CoreWebView2WebResourceRequestedEventArgs e)
        {
            Uri asked;
            if (!Uri.TryCreate(e.Request.Uri, UriKind.Absolute, out asked) || !asked.Host.Equals(ConverterHost, StringComparison.OrdinalIgnoreCase)) return;
            string target = ConverterUrl == null ? null : ConverterUrl();
            if (target == null) { e.Response = env.CreateWebResourceResponse(null, 503, "Not running", ""); return; }
            var deferral = e.GetDeferral();
            try
            {
                var req = new HttpRequestMessage(new HttpMethod(e.Request.Method), target.TrimEnd('/') + new Uri(e.Request.Uri).PathAndQuery);
                if (e.Request.Content != null)
                {
                    var body = new MemoryStream();
                    e.Request.Content.CopyTo(body);
                    body.Position = 0;
                    req.Content = new StreamContent(body);
                }
                foreach (var h in e.Request.Headers)
                {
                    if (h.Key.Equals("Content-Type", StringComparison.OrdinalIgnoreCase) && req.Content != null) req.Content.Headers.TryAddWithoutValidation(h.Key, h.Value);
                    else if (h.Key.StartsWith("X-", StringComparison.OrdinalIgnoreCase) || h.Key.Equals("Range", StringComparison.OrdinalIgnoreCase)) req.Headers.TryAddWithoutValidation(h.Key, h.Value);
                }
                using (var res = await http.SendAsync(req))
                {
                    var data = await res.Content.ReadAsByteArrayAsync();
                    var head = new StringBuilder();
                    foreach (var h in res.Headers.Concat(res.Content.Headers))
                        if (!h.Key.Equals("Transfer-Encoding", StringComparison.OrdinalIgnoreCase))
                            head.Append(h.Key).Append(": ").Append(string.Join(", ", h.Value)).Append("\r\n");
                    e.Response = env.CreateWebResourceResponse(new MemoryStream(data), (int)res.StatusCode, res.ReasonPhrase ?? "OK", head.ToString());
                }
            }
            catch (Exception ex)
            {
                e.Response = env.CreateWebResourceResponse(new MemoryStream(Encoding.UTF8.GetBytes(ex.Message)), 502, "Converter error", "Content-Type: text/plain");
            }
            finally { deferral.Complete(); }
        }

        static void Open(string url)
        {
            if (url.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || url.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
                try { System.Diagnostics.Process.Start(url); } catch { }
        }

        // the visible inside of the window, less its edge (not DisplayRectangle: with the classic
        // toolbars underneath, that can be wider than the window and push the page off the right)
        void Fit()
        {
            var pad = parent.Padding;
            var size = parent.ClientSize;
            view.Bounds = new System.Drawing.Rectangle(pad.Left, pad.Top, Math.Max(0, size.Width - pad.Horizontal), Math.Max(0, size.Height - pad.Vertical));
        }

        public bool Showing { get { return Ready && view.Visible; } }
        public void Show() { if (!Ready) return; view.Visible = true; view.BringToFront(); }
        public void Hide() { view.Visible = false; }

        void OnMessage(object s, CoreWebView2WebMessageReceivedEventArgs e)
        {
            Dictionary<string, object> m;
            try { m = json.Deserialize<Dictionary<string, object>>(e.WebMessageAsJson); }
            catch { return; }
            if (m == null || !m.ContainsKey("cmd")) return;
            var files = new List<string>();
            try
            {
                if (e.AdditionalObjects != null)
                    foreach (var o in e.AdditionalObjects) { var f = o as CoreWebView2File; if (f != null) files.Add(f.Path); }
            }
            catch { }
            var h = Command;
            if (h != null) h(m, files.ToArray());
        }

        /// <summary>Sends { type, ...fields } to the page.</summary>
        /// <summary>Serves a folder at https://host/ (the arcade's files on the Games tab). The app answers
        /// these itself, rather than with a folder mapping, so it can say the page may read them: a
        /// mapped folder on another address sends no such header and the page's reads fail.</summary>
        public void ServeFolder(string host, string folder)
        {
            if (!Ready || view.CoreWebView2 == null) return;
            bool first;
            lock (served) { first = !served.ContainsKey(host); served[host] = Path.GetFullPath(folder); }
            if (!first) return;
            view.CoreWebView2.AddWebResourceRequestedFilter("https://" + host + "/*", CoreWebView2WebResourceContext.All);
        }

        readonly Dictionary<string, string> served = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

        static readonly Dictionary<string, string> FileTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase) {
            { ".lua", "text/plain; charset=utf-8" }, { ".toc", "text/plain; charset=utf-8" }, { ".txt", "text/plain; charset=utf-8" },
            { ".xml", "text/xml" }, { ".mp3", "audio/mpeg" }, { ".ogg", "audio/ogg" }, { ".wav", "audio/wav" },
            { ".png", "image/png" }, { ".jpg", "image/jpeg" }, { ".tga", "application/octet-stream" }, { ".blp", "application/octet-stream" } };

        void ServeFile(object s, CoreWebView2WebResourceRequestedEventArgs e)
        {
            Uri uri;
            if (!Uri.TryCreate(e.Request.Uri, UriKind.Absolute, out uri)) return;
            string root;
            lock (served) { if (!served.TryGetValue(uri.Host, out root)) return; }
            const string allow = "Access-Control-Allow-Origin: *\r\nCache-Control: no-cache\r\n";
            try
            {
                string rel = Uri.UnescapeDataString(uri.AbsolutePath).TrimStart('/').Replace('/', Path.DirectorySeparatorChar);
                string file = Path.GetFullPath(Path.Combine(root, rel));
                string inside = root.EndsWith(Path.DirectorySeparatorChar.ToString()) ? root : root + Path.DirectorySeparatorChar;
                if (!file.StartsWith(inside, StringComparison.OrdinalIgnoreCase) || !File.Exists(file))
                {
                    e.Response = env.CreateWebResourceResponse(null, 404, "Not found", allow);
                    return;
                }
                string type;
                if (!FileTypes.TryGetValue(Path.GetExtension(file), out type)) type = "application/octet-stream";
                e.Response = env.CreateWebResourceResponse(new MemoryStream(File.ReadAllBytes(file)), 200, "OK", allow + "Content-Type: " + type);
            }
            catch (Exception ex)
            {
                e.Response = env.CreateWebResourceResponse(new MemoryStream(Encoding.UTF8.GetBytes(ex.Message)), 500, "Error", allow + "Content-Type: text/plain");
            }
        }

        public void Post(string type, object fields = null)
        {
            if (!Ready || view.CoreWebView2 == null) return;
            var d = new Dictionary<string, object> { { "type", type } };
            if (fields != null)
            {
                var dict = fields as IDictionary<string, object>;
                if (dict != null) foreach (var kv in dict) d[kv.Key] = kv.Value;
                else foreach (var p in fields.GetType().GetProperties()) d[p.Name] = p.GetValue(fields, null);
            }
            try { view.CoreWebView2.PostWebMessageAsJson(json.Serialize(d)); } catch { }
        }

        public static string Str(Dictionary<string, object> m, string key)
        {
            object v; return m.TryGetValue(key, out v) && v != null ? Convert.ToString(v) : null;
        }
        public static bool Bool(Dictionary<string, object> m, string key)
        {
            object v; return m.TryGetValue(key, out v) && v is bool && (bool)v;
        }
        public static int Int(Dictionary<string, object> m, string key)
        {
            object v; try { return m.TryGetValue(key, out v) && v != null ? Convert.ToInt32(v) : 0; } catch { return 0; }
        }
        public static List<string> List(Dictionary<string, object> m, string key)
        {
            object v; var a = m.TryGetValue(key, out v) ? v as System.Collections.IEnumerable : null;
            return a == null || v is string ? new List<string>() : a.Cast<object>().Select(Convert.ToString).ToList();
        }
    }
}
