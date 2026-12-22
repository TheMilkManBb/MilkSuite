// The MemeBoard Converter: shows the converter page in an app window and saves the
// converted sounds and pictures straight into the MemeBoard addon.
//
// Why the app does the saving: Chrome and Edge never let a page save under Program
// Files, which is where WoW normally is. It listens on this PC only (localhost),
// only while the converter is open, and every request needs a key made at start-up.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace MilkSuiteLog
{
    /// <summary>A place MemeBoard reads its media from.</summary>
    public sealed class Target
    {
        public string Media;   // holds Sounds, Images and Library.lua
        public string Label;   // shown to the user
        public string Short;   // path from AddOns, for messages
        public string Toc;     // the addon is installed while this exists
        public bool Suite;
    }

    public static class Targets
    {
        /// <summary>Every MemeBoard under a folder. Works for the WoW folder, _forever_, Interface, AddOns, MilkSuite, Media or MemeBoard.</summary>
        public static List<Target> Under(string picked)
        {
            var found = new List<Target>();
            if (string.IsNullOrEmpty(picked) || !Directory.Exists(picked)) return found;
            var addOns = new List<string>();
            // the folder itself or one of its parents may be AddOns
            for (var d = new DirectoryInfo(picked); d != null; d = d.Parent)
                if (d.Name.Equals("AddOns", StringComparison.OrdinalIgnoreCase)) { addOns.Add(d.FullName); break; }
            if (addOns.Count == 0)
            {
                addOns.Add(Path.Combine(picked, "AddOns"));
                addOns.Add(Path.Combine(picked, @"Interface\AddOns"));
                try
                {
                    foreach (var sub in Directory.GetDirectories(picked, "_*_"))
                        addOns.Add(Path.Combine(sub, @"Interface\AddOns"));
                }
                catch { }
            }
            foreach (var a in addOns)
            {
                if (!Directory.Exists(a)) continue;
                string flavor = "";
                try { flavor = new DirectoryInfo(a).Parent.Parent.Name; } catch { }
                string tail = flavor.StartsWith("_") ? " (" + flavor + ")" : "";
                if (File.Exists(Path.Combine(a, @"MilkSuite\MilkSuite.toc")))
                    found.Add(new Target { Media = Path.Combine(a, @"MilkSuite\Media\MemeBoard"), Label = "MilkSuite" + tail, Short = @"MilkSuite\Media\MemeBoard", Toc = Path.Combine(a, @"MilkSuite\MilkSuite.toc"), Suite = true });
                if (File.Exists(Path.Combine(a, @"MemeBoard\MemeBoard.toc")))
                    found.Add(new Target { Media = Path.Combine(a, @"MemeBoard\Media"), Label = "MemeBoard on its own" + tail, Short = @"MemeBoard\Media", Toc = Path.Combine(a, @"MemeBoard\MemeBoard.toc"), Suite = false });
            }
            return found;
        }

        public static List<Target> All(IEnumerable<string> roots)
        {
            var all = new List<Target>();
            foreach (var r in roots)
                foreach (var t in Under(r))
                    if (!all.Any(x => Same(x.Media, t.Media))) all.Add(t);
            // MilkSuite before the old addon, WoW: Forever before other versions
            return all.OrderBy(t => t.Suite ? 0 : 1)
                      .ThenBy(t => t.Media.IndexOf(@"\_forever_\", StringComparison.OrdinalIgnoreCase) >= 0 ? 0 : 1).ToList();
        }

        public static bool Same(string a, string b) { return string.Equals(a, b, StringComparison.OrdinalIgnoreCase); }
    }

    /// <summary>Reads and writes the files of one target.</summary>
    public static class Media
    {
        static readonly Regex Reserved = new Regex(@"^(con|prn|aux|nul|com\d|lpt\d)(\.|$)", RegexOptions.IgnoreCase);

        public static string Dir(Target t, string kind)
        {
            if (kind == "img") return Path.Combine(t.Media, "Images");
            if (kind == "aud") return Path.Combine(t.Media, "Sounds");
            throw new ArgumentException("Unknown kind of file.");
        }

        static bool Allowed(string kind, string name)
        {
            string e = Path.GetExtension(name).ToLowerInvariant();
            return kind == "img" ? (e == ".tga" || e == ".blp") : (e == ".ogg" || e == ".mp3" || e == ".wav");
        }

        public static string Check(string kind, string name)
        {
            if (string.IsNullOrEmpty(name) || name.Length > 120 || name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 ||
                name.StartsWith(".") || Reserved.IsMatch(name)) throw new ArgumentException("That file name can't be used.");
            if (!Allowed(kind, name)) throw new ArgumentException("MemeBoard can't use that type of file.");
            return name;
        }

        /// <summary>The pictures that come with MilkSuite; its window uses them.</summary>
        public static bool BuiltIn(string kind, string name)
        {
            return kind == "img" && (name.StartsWith("pop_", StringComparison.OrdinalIgnoreCase) || name.Equals("smiley.tga", StringComparison.OrdinalIgnoreCase));
        }

        public static List<string> List(Target t, string kind)
        {
            string d = Dir(t, kind);
            if (!Directory.Exists(d)) return new List<string>();
            return Directory.GetFiles(d).Select(Path.GetFileName).Where(n => Allowed(kind, n))
                .OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToList();
        }

        public static string Save(Target t, string kind, string name, bool replace, byte[] data)
        {
            Check(kind, name);
            if (data.Length == 0) throw new ArgumentException("The file is empty.");
            string d = Dir(t, kind);
            Directory.CreateDirectory(d);
            if (!replace || BuiltIn(kind, name))
            {
                string b = Path.GetFileNameWithoutExtension(name), e = Path.GetExtension(name);
                for (int i = 2; File.Exists(Path.Combine(d, name)); i++) name = b + "_" + i + e;
            }
            WriteSafely(Path.Combine(d, name), data);
            WriteLibrary(t);
            return name;
        }

        public static void Delete(Target t, string kind, string name)
        {
            Check(kind, name);
            if (BuiltIn(kind, name)) throw new ArgumentException("That picture comes with the addon, so it stays.");
            string f = Path.Combine(Dir(t, kind), name);
            if (File.Exists(f))
                Microsoft.VisualBasic.FileIO.FileSystem.DeleteFile(f, Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs,
                    Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin);
            WriteLibrary(t);
        }

        // Write next to the real file, then swap, so a crash never leaves half a file.
        static void WriteSafely(string path, byte[] data)
        {
            string tmp = path + ".tmp";
            File.WriteAllBytes(tmp, data);
            try
            {
                if (File.Exists(path)) File.Delete(path);
                File.Move(tmp, path);
            }
            catch { try { File.Delete(tmp); } catch { } throw; }
        }

        static string Lua(string s) { return "\"" + s.Replace("\\", "\\\\").Replace("\"", "\\\"") + "\""; }

        /// <summary>Library.lua is how MemeBoard learns which files exist.</summary>
        public static void WriteLibrary(Target t)
        {
            var sb = new StringBuilder();
            sb.Append("-- Generated by MemeBoard Converter. Rewritten every time it saves.\n");
            sb.Append("-- Lists every file in Sounds and Images so MemeBoard can offer them automatically.\n");
            sb.Append("MemeBoard_MediaManifest = {\n  sounds = {\n");
            foreach (var n in List(t, "aud")) sb.Append("    ").Append(Lua(n)).Append(",\n");
            sb.Append("  },\n  images = {\n");
            foreach (var n in List(t, "img")) sb.Append("    ").Append(Lua(n)).Append(",\n");
            sb.Append("  },\n}\n");
            Directory.CreateDirectory(t.Media);
            WriteSafely(Path.Combine(t.Media, "Library.lua"), new UTF8Encoding(false).GetBytes(sb.ToString()));
        }
    }

    public sealed class Converter : Form
    {
        readonly string token;
        readonly HttpListener http = new HttpListener();
        readonly object gate = new object();
        readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
        readonly string folderFile;                 // remembers which addon folder was picked
        readonly Func<IEnumerable<string>> roots;   // where to look for WoW
        readonly bool noBrowser;
        readonly int port;
        List<Target> targets = new List<Target>();
        Target current;
        DateTime? leaving;
        volatile bool closing;
        bool picking;

        public bool IsDone { get { return closing; } }

        public Converter(Func<IEnumerable<string>> roots, string folderFile, int startPort = 47813, bool noBrowser = false)
        {
            this.roots = roots; this.folderFile = folderFile; this.noBrowser = noBrowser;
            var b = new byte[24];
            using (var r = RandomNumberGenerator.Create()) r.GetBytes(b);
            token = BitConverter.ToString(b).Replace("-", "").ToLowerInvariant();

            // Same port every time, so the page keeps its settings. Others only if it's taken.
            for (int i = 0; ; i++)
            {
                port = startPort + i;
                try { http.Prefixes.Clear(); http.Prefixes.Add("http://localhost:" + port + "/"); http.Start(); break; }
                catch (HttpListenerException) { if (i >= 20) throw; }
            }

            FindTargets();

            ShowInTaskbar = false; WindowState = FormWindowState.Minimized; FormBorderStyle = FormBorderStyle.None; Opacity = 0;
            Text = "MemeBoard Converter"; Icon = MainForm.AppIcon();
            timer.Interval = 1000; timer.Tick += Tick; timer.Start();
            var unused = Handle;   // make the window handle now so Invoke works
            new Thread(Listen) { IsBackground = true }.Start();
            OpenWindow();
        }

        protected override void SetVisibleCore(bool value) { base.SetVisibleCore(false); }

        void Tick(object s, EventArgs e)
        {
            // The page says goodbye when its window closes; a reload says hello again right after.
            if (!picking && leaving != null && (DateTime.UtcNow - leaving.Value).TotalSeconds > 6) Quit();
        }

        /// <summary>Stops listening. The Log app keeps running.</summary>
        public void Quit()
        {
            if (closing) return;
            closing = true; timer.Stop();
            try { http.Close(); } catch { }
        }

        // ---- the window -------------------------------------------------

        static string AppPath(string exe)
        {
            foreach (var hive in new[] { Registry.CurrentUser, Registry.LocalMachine })
                try
                {
                    using (var k = hive.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exe))
                    {
                        var p = k == null ? null : k.GetValue("") as string;
                        if (!string.IsNullOrEmpty(p) && File.Exists(p.Trim('"'))) return p.Trim('"');
                    }
                }
                catch { }
            return null;
        }

        public void OpenWindow()
        {
            leaving = null;
            if (noBrowser) return;
            string url = "http://localhost:" + port + "/";
            string def = "";
            try
            {
                using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice"))
                    def = k == null ? "" : (k.GetValue("ProgId") as string ?? "");
            }
            catch { }
            string chrome = AppPath("chrome.exe"), edge = AppPath("msedge.exe");
            string exe = def.StartsWith("Chrome", StringComparison.OrdinalIgnoreCase) && chrome != null ? chrome : (edge ?? chrome);
            try
            {
                if (exe != null) { Process.Start(new ProcessStartInfo(exe, "--app=" + url) { UseShellExecute = false }); return; }
            }
            catch { }
            try { Process.Start(url); }
            catch { MessageBox.Show("Open this address in your browser:\n\n" + url, "MemeBoard Converter"); }
        }

        // ---- where to save ----------------------------------------------

        void FindTargets()
        {
            var look = roots().ToList();
            string saved = null;
            try { if (folderFile != null) saved = File.ReadAllText(folderFile).Trim(); } catch { }
            if (!string.IsNullOrEmpty(saved) && Directory.Exists(saved)) look.Add(saved);
            targets = Targets.All(look);
            var keep = current == null ? saved : current.Media;
            current = targets.FirstOrDefault(t => Targets.Same(t.Media, keep)) ?? targets.FirstOrDefault();
        }

        void Use(Target t)
        {
            current = t;
            if (folderFile == null) return;
            try { Directory.CreateDirectory(Path.GetDirectoryName(folderFile)); File.WriteAllText(folderFile, t.Media); } catch { }
        }

        string Pick()
        {
            picking = true;
            try
            {
                using (var top = new Form { TopMost = true, ShowInTaskbar = false, Opacity = 0, StartPosition = FormStartPosition.CenterScreen, Size = new Size(1, 1), FormBorderStyle = FormBorderStyle.None })
                using (var d = new FolderBrowserDialog { ShowNewFolderButton = false, Description = "Pick your World of Warcraft folder (the one with _forever_ in it)." })
                {
                    top.Show(); top.Activate();
                    if (d.ShowDialog(top) != DialogResult.OK) return null;
                    var found = Targets.All(new[] { d.SelectedPath });
                    if (found.Count == 0) return "MilkSuite isn't in that folder. Pick your World of Warcraft folder, and install MilkSuite first if you haven't.";
                    lock (gate)
                    {
                        foreach (var t in found) if (!targets.Any(x => Targets.Same(x.Media, t.Media))) targets.Add(t);
                        Use(targets.First(x => Targets.Same(x.Media, found[0].Media)));
                    }
                    return null;
                }
            }
            finally { picking = false; }
        }

        // ---- requests ---------------------------------------------------

        void Listen()
        {
            while (!closing)
            {
                HttpListenerContext c;
                try { c = http.GetContext(); } catch { return; }
                ThreadPool.QueueUserWorkItem(delegate { Handle_(c); });
            }
        }

        static string Q(string s)
        {
            var sb = new StringBuilder("\"");
            foreach (char ch in s ?? "")
                if (ch == '"' || ch == '\\') sb.Append('\\').Append(ch);
                else if (ch < ' ' || ch == '<' || ch > '~') sb.Append("\\u").Append(((int)ch).ToString("x4"));
                else sb.Append(ch);
            return sb.Append('"').ToString();
        }

        string State(string extra)
        {
            var sb = new StringBuilder("{\"ok\":true");
            if (extra != null) sb.Append(",").Append(extra);
            sb.Append(",\"targets\":[").Append(string.Join(",", targets.Select(t => "{\"media\":" + Q(t.Media) + ",\"label\":" + Q(t.Label) + "}"))).Append("]");
            if (current != null)
            {
                sb.Append(",\"media\":").Append(Q(current.Media)).Append(",\"label\":").Append(Q(current.Label)).Append(",\"short\":").Append(Q(current.Short));
                foreach (var kind in new[] { "aud", "img" })
                    sb.Append(kind == "aud" ? ",\"sounds\":[" : ",\"images\":[")
                      .Append(string.Join(",", Media.List(current, kind).Select(n => "{\"n\":" + Q(n) + ",\"own\":" + (Media.BuiltIn(kind, n) ? "false" : "true") + "}"))).Append("]");
            }
            return sb.Append("}").ToString();
        }

        // HttpListener's own QueryString guesses the text encoding and garbles accents.
        static System.Collections.Specialized.NameValueCollection Query(string rawUrl)
        {
            var q = new System.Collections.Specialized.NameValueCollection();
            int i = rawUrl.IndexOf('?');
            if (i >= 0)
                foreach (var part in rawUrl.Substring(i + 1).Split('&'))
                {
                    int e = part.IndexOf('=');
                    if (e > 0) q[part.Substring(0, e)] = Uri.UnescapeDataString(part.Substring(e + 1).Replace('+', ' '));
                }
            return q;
        }

        static byte[] Body(HttpListenerRequest r)
        {
            const int max = 64 * 1024 * 1024;
            using (var ms = new MemoryStream())
            {
                var buf = new byte[81920]; int n;
                while ((n = r.InputStream.Read(buf, 0, buf.Length)) > 0)
                {
                    ms.Write(buf, 0, n);
                    if (ms.Length > max) throw new ArgumentException("That file is too big.");
                }
                return ms.ToArray();
            }
        }

        static void Send(HttpListenerContext c, int code, string type, byte[] data)
        {
            c.Response.StatusCode = code; c.Response.ContentType = type;
            c.Response.Headers["Cache-Control"] = "no-store";
            c.Response.Headers["X-Content-Type-Options"] = "nosniff";
            c.Response.Headers["X-Frame-Options"] = "DENY";
            c.Response.ContentLength64 = data.Length;
            c.Response.OutputStream.Write(data, 0, data.Length);
            c.Response.Close();
        }

        static string Resource(string name)
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            using (var r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd();
        }

        void Handle_(HttpListenerContext c)
        {
            try
            {
                string path = c.Request.Url.AbsolutePath;
                if (path == "/" && c.Request.HttpMethod == "GET")
                {
                    leaving = null;
                    Send(c, 200, "text/html; charset=utf-8", Encoding.UTF8.GetBytes(Resource("converter.html").Replace("%%APP_KEY%%", token)));
                    return;
                }
                if (!path.StartsWith("/api/")) { Send(c, 404, "text/plain", new byte[0]); return; }
                var q = Query(c.Request.RawUrl);
                string key = c.Request.Headers["X-MemeBoard-Key"] ?? (path == "/api/bye" ? q["key"] : null);
                if (key != token || c.Request.HttpMethod != "POST") { Send(c, 403, "text/plain", new byte[0]); return; }
                string json;
                try { json = Api(path.Substring(5), q, c.Request); }
                catch (UnauthorizedAccessException) { json = Fail("Windows didn't allow saving in the addon folder."); }
                catch (Exception e) { json = Fail(e.Message); }
                Send(c, 200, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(json));
            }
            catch { try { c.Response.Abort(); } catch { } }
        }

        static string Fail(string why) { return "{\"ok\":false,\"error\":" + Q(why) + "}"; }

        string Api(string what, System.Collections.Specialized.NameValueCollection q, HttpListenerRequest r)
        {
            if (what == "bye") { leaving = DateTime.UtcNow; return "{\"ok\":true}"; }
            leaving = null;
            if (what == "ping") return "{\"ok\":true}";
            if (what == "pick")
            {
                if (picking) return Fail("The folder window is already open.");
                string err = (string)Invoke((Func<string>)Pick);
                if (err != null) return Fail(err);
                lock (gate) return State(null);
            }
            byte[] data = what == "save" ? Body(r) : null;
            lock (gate)
            {
                if (what == "state") { FindTargets(); return State(null); }
                if (what == "use")
                {
                    var t = targets.FirstOrDefault(x => Targets.Same(x.Media, q["media"]));
                    if (t == null) return Fail("That folder is gone.");
                    Use(t); return State(null);
                }
                if (current == null) return Fail("MilkSuite wasn't found on this PC.");
                // Never recreate an addon folder that has been removed.
                if (!File.Exists(current.Toc))
                    return Fail("The addon folder is gone. Is MilkSuite still installed?");
                if (what == "save") return State("\"name\":" + Q(Media.Save(current, q["kind"], q["name"], q["replace"] == "1", data)));
                if (what == "delete") { Media.Delete(current, q["kind"], q["name"]); return State(null); }
                if (what == "rebuild") { Media.WriteLibrary(current); return State(null); }
                if (what == "open") { Process.Start("explorer.exe", "\"" + current.Media + "\""); return State(null); }
            }
            return Fail("Unknown request.");
        }
    }
}
