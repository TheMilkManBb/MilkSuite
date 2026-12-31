using System;
using System.Windows.Forms;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;

namespace MilkSuitePhone
{
    /// <summary>Self-tests: "MilkSuite Phone.exe" --test &lt;empty folder&gt;. Writes QR pictures there for a reader to check.</summary>
    static class Tests
    {
        static int fails;
        static void Check(bool ok, string what) { Console.WriteLine((ok ? "ok:   " : "FAIL: ") + what); if (!ok) fails++; }

        public static int Run(string dir)
        {
            Directory.CreateDirectory(dir);
            var texts = new[] { "http://192.168.1.23:47853/?k=AbCdEfGhIjKlMnOpQrStUv", "hi", new string('x', 120), new string('y', 210) };
            for (int i = 0; i < texts.Length; i++)
                using (var b = Qr.Picture(texts[i], 6)) b.Save(Path.Combine(dir, "qr" + i + ".png"), System.Drawing.Imaging.ImageFormat.Png);
            File.WriteAllLines(Path.Combine(dir, "qr.txt"), texts);
            Check(Qr.Encode("hi").GetLength(0) == 21, "a short link makes the smallest code");
            Check(Qr.Encode(texts[0]).GetLength(0) == 33, "the phone link fits version 4");
            bool threw = false; try { Qr.Encode(new string('z', 300)); } catch (ArgumentException) { threw = true; }
            Check(threw, "too long is refused, not garbled");
            // Item pictures and names: looked up in the background once asked for.
            var iconFile = Path.Combine(dir, "icons.json");
            var cache = PhoneForm.MakeIcons(iconFile, id => new MilkSuiteLog.IconCache.Info { Icon = "inv_misc_bag_10", Name = "Linen Bag" });
            Check(cache.Get(4238) == null, "an item not known yet: looked up");
            var until = DateTime.UtcNow.AddSeconds(5);
            while (cache.Get(4238) == null && DateTime.UtcNow < until) System.Threading.Thread.Sleep(100);
            var got = cache.Get(4238);
            Check(got != null && got.Icon == "inv_misc_bag_10" && got.Name == "Linen Bag", "and its picture and name arrive on their own (the lookup runs)");
            // Closing the window keeps the phone side running (in the tray); only Quit, or Windows shutting down, ends it.
            Check(PhoneForm.KeepRunning(CloseReason.UserClosing, false), "closing the window: keeps running in the tray");
            Check(!PhoneForm.KeepRunning(CloseReason.UserClosing, true), "Quit from the tray: ends it");
            Check(!PhoneForm.KeepRunning(CloseReason.WindowsShutDown, false) && !PhoneForm.KeepRunning(CloseReason.TaskManagerClosing, false), "Windows shutting down: ends it");
            ServerTests();
            FileTests(dir);
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }

        // A raw request, so odd ones can be sent too: (status line, headers, body).
        static string[] Ask(int port, string request)
        {
            using (var c = new TcpClient("127.0.0.1", port))
            {
                c.ReceiveTimeout = 5000;
                var st = c.GetStream();
                var b = Encoding.ASCII.GetBytes(request);
                st.Write(b, 0, b.Length);
                var ms = new MemoryStream();
                var buf = new byte[8192]; int n;
                try { while ((n = st.Read(buf, 0, buf.Length)) > 0) ms.Write(buf, 0, n); } catch (IOException) { }
                string all = Encoding.UTF8.GetString(ms.ToArray());
                int split = all.IndexOf("\r\n\r\n");
                if (split < 0) return new[] { all, "", "" };
                string head = all.Substring(0, split);
                return new[] { head.Split('\n')[0].Trim(), head, all.Substring(split + 4) };
            }
        }
        /// <summary>One whole response (head and body, by its length) from a connection kept open.</summary>
        static string ReadOne(Stream st)
        {
            var ms = new MemoryStream(); var one = new byte[1];
            while (!Encoding.ASCII.GetString(ms.ToArray()).EndsWith("\r\n\r\n")) { if (st.Read(one, 0, 1) <= 0) return Encoding.ASCII.GetString(ms.ToArray()); ms.WriteByte(one[0]); }
            string head = Encoding.ASCII.GetString(ms.ToArray());
            var m = System.Text.RegularExpressions.Regex.Match(head, "Content-Length: (\\d+)");
            int len = m.Success ? int.Parse(m.Groups[1].Value) : 0;
            var body = new byte[len]; int at = 0;
            while (at < len) { int n = st.Read(body, at, len - at); if (n <= 0) break; at += n; }
            return head + Encoding.UTF8.GetString(body, 0, at);
        }
        static string[] Get(int port, string path, string cookie = null)
        {
            return Ask(port, "GET " + path + " HTTP/1.1\r\nHost: x\r\nConnection: close\r\n" + (cookie != null ? "Cookie: " + cookie + "\r\n" : "") + "\r\n");
        }

        static void ServerTests()
        {
            const string key = "TESTKEY1234567890abcdEF";
            int mapAsks = 0;
            var srv = new PhoneServer(key, () => "{\"state\":1}", () => "{\"gold\":2}", () => new byte[] { 0xFF, 0xD8, 1, 2 }, name => name == "phone.html" ? Encoding.UTF8.GetBytes("<html>PHONE</html>") : name == "mini.js" ? Encoding.UTF8.GetBytes("//mini") : name.StartsWith("awake.") ? new byte[] { 0, 0, 0, 1 } : null);
            srv.MapAsked += () => mapAsks++;
            int port = srv.Start(0, IPAddress.Loopback);
            try
            {
                var r = Get(port, "/?k=" + key);
                Check(r[0].Contains("200") && r[2].Contains("PHONE"), "the link with the code opens the page");
                Check(r[1].Contains("Set-Cookie: mk=" + key) && r[1].Contains("HttpOnly") && r[1].Contains("SameSite=Strict"), "and remembers the code in a cookie");
                Check(r[1].Contains("Referrer-Policy: no-referrer"), "the code isn't sent to other sites with icon pictures");
                r = Get(port, "/");
                Check(r[0].Contains("403") && !r[2].Contains("PHONE"), "without the code: no page");
                r = Get(port, "/?k=wrong");
                Check(r[0].Contains("403"), "a wrong code: no page");
                Check(Get(port, "/api/state")[0].Contains("403"), "without the code: no bags or gold");
                r = Get(port, "/api/state", "mk=" + key);
                Check(r[0].Contains("200") && r[2] == "{\"state\":1}" && r[1].Contains("no-store"), "with the cookie: the live state, never kept by the browser");
                r = Get(port, "/api/gold?k=" + key);
                Check(r[0].Contains("200") && r[2] == "{\"gold\":2}", "the gold graph");
                r = Get(port, "/api/map.jpg", "other=1; mk=" + key);
                Check(r[0].Contains("200") && r[1].Contains("image/jpeg") && mapAsks == 1, "the minimap picture, which tells the reader the phone wants it");
                Check(Get(port, "/mini.js")[2] == "//mini", "the page's own files need no code (nothing private in them)");
                r = Get(port, "/awake.mp4");
                Check(r[0].Contains("200") && r[1].Contains("video/mp4") && Get(port, "/awake.webm")[1].Contains("video/webm"), "the keep-the-screen-on video");
                r = Get(port, "/manifest.webmanifest?k=" + key);
                Check(r[0].Contains("200") && r[2].Contains("\"start_url\":\"/?k=" + key + "\""), "Add to Home Screen opens it with the code");
                Check(Get(port, "/manifest.webmanifest")[0].Contains("403"), "but not without the code");
                Check(Get(port, "/../secret.txt")[0].Contains("404") && Get(port, "/nothing")[0].Contains("404"), "anything else: not found");
                Check(Ask(port, "POST /api/state HTTP/1.1\r\nHost: x\r\nCookie: mk=" + key + "\r\nContent-Length: 0\r\n\r\n")[0].Contains("405"), "only looking: nothing can be sent to it");
                Check(Ask(port, "GET /" + new string('a', 9000) + " HTTP/1.1\r\n\r\n")[0].Contains("414") || Ask(port, "GET /" + new string('a', 9000) + " HTTP/1.1\r\n\r\n")[0].Contains("400"), "an oversized request is refused");
                Check(Ask(port, "junk\r\n\r\n")[0].Contains("400"), "junk is refused");
                Check(Get(port, "/?k=" + key)[0].Contains("200"), "and it keeps working after odd requests");
                // The phone asks twice a second: over one connection kept open, not a new one each time
                // (a stream of new connections is what home routers' security apps call an attack).
                using (var c = new TcpClient("127.0.0.1", port))
                {
                    c.ReceiveTimeout = 5000;
                    var st = c.GetStream();
                    var got = new List<string>();
                    for (int i = 0; i < 3; i++)
                    {
                        var b = Encoding.ASCII.GetBytes("GET /api/state HTTP/1.1\r\nHost: x\r\nCookie: mk=" + key + "\r\n\r\n");
                        st.Write(b, 0, b.Length);
                        got.Add(ReadOne(st));
                    }
                    Check(got.All(x => x.StartsWith("HTTP/1.1 200") && x.Contains("Connection: keep-alive") && x.EndsWith("{\"state\":1}")), "three asks over one connection");
                }
                r = Ask(port, "GET /api/state HTTP/1.1\r\nHost: x\r\nConnection: close\r\nX-MilkSuite-Code: " + key + "\r\n\r\n");
                Check(r[0].Contains("200"), "the page can also send the code itself, if the phone drops the cookie");
                r = Get(port, "/api/state");
                Check(r[1].Contains("X-MilkSuite: code"), "a refusal says it's about the code (so the page can tell it from a router blocking it)");
                Check(PhoneServer.SameCode("abc", "abc") && !PhoneServer.SameCode("abc", "abd") && !PhoneServer.SameCode("abc", "ab") && !PhoneServer.SameCode(null, "a"), "codes are compared safely");
                Check(PhoneServer.NewCode().Length >= 22 && PhoneServer.NewCode() != PhoneServer.NewCode() && PhoneServer.NewCode().All(ch => char.IsLetterOrDigit(ch)), "new codes are long, random and safe in a link");
            }
            finally { srv.Stop(); }
            var a = new PhoneServer(key, null, null, null, n => null); int pa = a.Start(47990, IPAddress.Loopback);
            var b2 = new PhoneServer(key, null, null, null, n => null); int pb = b2.Start(47990, IPAddress.Loopback);
            Check(pa == 47990 && pb != pa, "if its port is taken, it takes the next one");
            a.Stop(); b2.Stop();
        }

        /// <summary>For the page test: serves the real page on this PC only, with a saved mini-state.json from the folder
        /// and a fixed code, until its input closes.</summary>
        public static int Demo(string dir, int port)
        {
            var st = MilkSuiteLog.MiniState.Load(Path.Combine(dir, "mini-state.json"));
            st.Seen(DateTime.Now);
            var icons = new System.Collections.Generic.Dictionary<int, MilkSuiteLog.IconCache.Info> {
                { 4238, new MilkSuiteLog.IconCache.Info { Icon = "inv_misc_bag_10", Name = "Linen Bag" } } };
            var srv = new PhoneServer("DEMOdemoDEMOdemo2345", () => PhoneForm.StateJson(st, id => icons.ContainsKey(id) ? icons[id] : null, true),
                () => "{}", () => null, PhoneForm.Asset);
            Console.WriteLine("port " + srv.Start(port, IPAddress.Loopback));
            Console.In.ReadLine();
            srv.Stop();
            return 0;
        }

        static void FileTests(string dir)
        {
            string root = Path.Combine(dir, "WoW Forever"), exe = Path.Combine(root, "_classic_", "WowClassic.exe");
            Directory.CreateDirectory(Path.GetDirectoryName(exe)); File.WriteAllText(exe, "");
            Check(WowFiles.Newest(exe) == null, "no saved data yet: nothing");
            string a = Path.Combine(root, "_classic_", "WTF", "Account", "ONE", "SavedVariables"), b = Path.Combine(root, "WTF", "Account", "TWO", "SavedVariables");
            Directory.CreateDirectory(a); Directory.CreateDirectory(b);
            File.WriteAllText(Path.Combine(a, "MilkSuite.lua"), "x"); File.SetLastWriteTimeUtc(Path.Combine(a, "MilkSuite.lua"), DateTime.UtcNow.AddHours(-1));
            File.WriteAllText(Path.Combine(b, "MilkSuite.lua"), "y");
            Check(WowFiles.Newest(exe) == Path.Combine(b, "MilkSuite.lua"), "finds the newest MilkSuite saved data next to WoW (or a folder up)");
            Check(WowFiles.Newest(null) == null && WowFiles.Newest(Path.Combine(dir, "nope", "x.exe")) == null, "no WoW: nothing, no error");
            string lan = PhoneSettings.LanAddress();
            foreach (var name in new[] { "phone.html", "phone.js", "phone.css", "mini.js", "mini.css", "awake.mp4", "awake.webm" })
                Check(PhoneForm.Asset(name) != null && PhoneForm.Asset(name).Length > 100, "the page's " + name + " is inside the program");
            var icon = PhoneForm.Asset("icon.png");
            Check(icon != null && icon[1] == (byte)'P' && icon[2] == (byte)'N', "a home-screen icon");
            Check(lan == null || IPAddress.Parse(lan).AddressFamily == AddressFamily.InterNetwork, "finds this PC's home network address, or says it has none: " + lan);
        }
    }
}
