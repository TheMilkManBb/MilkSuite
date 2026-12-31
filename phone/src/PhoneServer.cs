using System;
using System.Linq;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace MilkSuitePhone
{
    /// <summary>
    /// The phone page's small web server, on the home network. Only GET, only these paths:
    ///   /?k=CODE                  the page (the code is then kept in a cookie)
    ///   /manifest.webmanifest     for Add to Home Screen (needs the code)
    ///   /api/state, /api/gold, /api/map.jpg   the live data (needs the code)
    ///   /mini.js, /mini.css, /phone.js, /phone.css, /icon.png, /awake.*   the page's files (nothing private)
    /// </summary>
    sealed class PhoneServer
    {
        readonly string code;
        readonly Func<string> state, gold;
        readonly Func<byte[]> map;
        readonly Func<string, byte[]> asset;
        TcpListener listener;
        volatile bool running;
        int open;
        public event Action MapAsked;
        public int Port { get; private set; }

        public PhoneServer(string code, Func<string> state, Func<string> gold, Func<byte[]> map, Func<string, byte[]> asset)
        { this.code = code; this.state = state; this.gold = gold; this.map = map; this.asset = asset; }

        /// <summary>Starts on the port, or the next free one of the 10 after it (0: any). Returns the port.</summary>
        public int Start(int port, IPAddress on = null)
        {
            Exception last = null;
            for (int p = port; p < (port == 0 ? 1 : port + 10); p++)
            {
                try
                {
                    var l = new TcpListener(on ?? IPAddress.Any, p);
                    l.ExclusiveAddressUse = true;
                    l.Start();
                    listener = l; Port = ((IPEndPoint)l.LocalEndpoint).Port; running = true;
                    new Thread(Loop) { IsBackground = true, Name = "phone server" }.Start();
                    return Port;
                }
                catch (SocketException e) { last = e; }
            }
            throw last ?? new IOException("no free port");
        }

        public void Stop() { running = false; try { listener.Stop(); } catch { } }

        void Loop()
        {
            while (running)
            {
                TcpClient c;
                try { c = listener.AcceptTcpClient(); } catch { if (!running) return; continue; }
                if (Interlocked.Increment(ref open) > 32) { Interlocked.Decrement(ref open); c.Close(); continue; }
                ThreadPool.QueueUserWorkItem(_ => { try { Serve(c); } catch { } finally { c.Close(); Interlocked.Decrement(ref open); } });
            }
        }

        static readonly string[] Files = { "mini.js", "mini.css", "phone.js", "phone.css", "icon.png", "awake.mp4", "awake.webm" };

        // One connection, kept open for the next ask (the phone asks twice a second): up to 15 s idle, 2000 asks.
        void Serve(TcpClient c)
        {
            c.ReceiveTimeout = 15000; c.SendTimeout = 5000;
            var st = c.GetStream();
            var buf = new byte[8192]; int len = 0;
            for (int asks = 0; asks < 2000 && running; asks++)
            {
                // The request's head: at most 8 KB.
                int end = -1, scanFrom = 0;
                while (true)
                {
                    for (int i = scanFrom; i + 3 < len; i++)
                        if (buf[i] == 13 && buf[i + 1] == 10 && buf[i + 2] == 13 && buf[i + 3] == 10) { end = i; break; }
                    if (end >= 0 || len >= buf.Length) break;
                    scanFrom = Math.Max(0, len - 3);
                    int n;
                    try { n = st.Read(buf, len, buf.Length - len); } catch (IOException) { return; }
                    if (n <= 0) { if (len > 0) Send(st, "400 Bad Request", "text/plain", "Bad request"); return; }
                    len += n;
                }
                if (end < 0) { Send(st, "414 URI Too Long", "text/plain", "Bad request"); return; }
                string head = Encoding.ASCII.GetString(buf, 0, end);
                // Keep what came after this head (a next request sent early).
                int used = end + 4;
                Buffer.BlockCopy(buf, used, buf, 0, len - used); len -= used;
                if (!Answer(st, head)) return;
            }
        }

        /// <summary>Answers one request. False: close the connection.</summary>
        bool Answer(Stream st, string head)
        {
            string[] lines = head.Split(new[] { "\r\n" }, StringSplitOptions.None);
            string[] first = lines[0].Split(' ');
            if (first.Length != 3 || !first[2].StartsWith("HTTP/1.") || !first[1].StartsWith("/")) { Send(st, "400 Bad Request", "text/plain", "Bad request"); return false; }
            if (first[0] != "GET" && first[0] != "HEAD") { Send(st, "405 Method Not Allowed", "text/plain", "Only looking here", "Allow: GET\r\n"); return false; }
            bool keep = first[2] == "HTTP/1.1" && !lines.Any(l => l.StartsWith("Connection:", StringComparison.OrdinalIgnoreCase) && l.IndexOf("close", StringComparison.OrdinalIgnoreCase) >= 0);
            Keep = keep;
            Serve(st, lines, first);
            return keep;
        }

        [ThreadStatic] static bool Keep;

        void Serve(Stream st, string[] lines, string[] first)
        {
            bool headOnly = first[0] == "HEAD";

            string target = first[1], path = target, query = "";
            int q = target.IndexOf('?');
            if (q >= 0) { path = target.Substring(0, q); query = target.Substring(q + 1); }
            string given = null;
            foreach (var part in query.Split('&')) if (part.StartsWith("k=")) given = Uri.UnescapeDataString(part.Substring(2));
            string cookie = null;
            string sent = null;
            foreach (var l in lines)
            {
                if (l.StartsWith("Cookie:", StringComparison.OrdinalIgnoreCase))
                    foreach (var kv in l.Substring(7).Split(';')) { var t = kv.Trim(); if (t.StartsWith("mk=")) cookie = t.Substring(3); }
                if (l.StartsWith("X-MilkSuite-Code:", StringComparison.OrdinalIgnoreCase)) sent = l.Substring(17).Trim();
            }
            bool ok = SameCode(given, code) || SameCode(cookie, code) || SameCode(sent, code);

            if (path == "/")
            {
                if (!ok) { Send(st, "403 Forbidden", "text/html; charset=utf-8", Denied, Refused, headOnly); return; }
                Send(st, "200 OK", "text/html; charset=utf-8", asset("phone.html"),
                    "Set-Cookie: mk=" + code + "; Path=/; Max-Age=31536000; HttpOnly; SameSite=Strict\r\n", headOnly);
                return;
            }
            if (path == "/manifest.webmanifest")
            {
                if (!ok) { Send(st, "403 Forbidden", "text/plain", "Scan the code again", Refused, headOnly); return; }
                Send(st, "200 OK", "application/manifest+json", "{\"name\":\"MilkSuite Phone\",\"short_name\":\"MilkSuite\",\"start_url\":\"/?k=" + code +
                    "\",\"display\":\"standalone\",\"background_color\":\"#08080a\",\"theme_color\":\"#1d1915\",\"icons\":[{\"src\":\"/icon.png\",\"sizes\":\"192x192\",\"type\":\"image/png\"}]}", null, headOnly);
                return;
            }
            if (path.StartsWith("/api/"))
            {
                if (!ok) { Send(st, "403 Forbidden", "text/plain", "Scan the code again", Refused, headOnly); return; }
                if (path == "/api/state") { Send(st, "200 OK", "application/json", state() ?? "{}", null, headOnly); return; }
                if (path == "/api/gold") { Send(st, "200 OK", "application/json", gold() ?? "{}", null, headOnly); return; }
                if (path == "/api/map.jpg")
                {
                    var a = MapAsked; if (a != null) a();
                    var jpg = map();
                    if (jpg == null) { Send(st, "204 No Content", "text/plain", "", null, headOnly); return; }
                    Send(st, "200 OK", "image/jpeg", jpg, null, headOnly); return;
                }
            }
            string name = path.TrimStart('/');
            if (Array.IndexOf(Files, name) >= 0)
            {
                var bytes = asset(name);
                if (bytes != null)
                {
                    string type = name.EndsWith(".js") ? "text/javascript; charset=utf-8" : name.EndsWith(".css") ? "text/css; charset=utf-8"
                        : name.EndsWith(".mp4") ? "video/mp4" : name.EndsWith(".webm") ? "video/webm" : "image/png";
                    Send(st, "200 OK", type, bytes, null, headOnly); return;
                }
            }
            Send(st, "404 Not Found", "text/plain", "Not found", null, headOnly);
        }

        // Marks MilkSuite Phone's own refusals, so the page can tell them from a router or security app blocking it.
        const string Refused = "X-MilkSuite: code\r\n";
        const string Denied = "<!DOCTYPE html><meta name=viewport content='width=device-width'><body style='font-family:sans-serif;background:#111;color:#eee;padding:2em'>"
            + "<h2>MilkSuite Phone</h2><p>Scan the QR code in MilkSuite Phone on your PC to open this.</p>";

        static void Send(Stream st, string status, string type, string body, string extra = null, bool headOnly = false)
        { Send(st, status, type, Encoding.UTF8.GetBytes(body ?? ""), extra, headOnly); }
        static void Send(Stream st, string status, string type, byte[] body, string extra = null, bool headOnly = false)
        {
            body = body ?? new byte[0];
            string h = "HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.Length + "\r\n"
                + "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nX-Frame-Options: DENY\r\n" + (Keep ? "Connection: keep-alive\r\nKeep-Alive: timeout=15\r\n" : "Connection: close\r\n")
                + (extra ?? "") + "\r\n";
            var hb = Encoding.ASCII.GetBytes(h);
            st.Write(hb, 0, hb.Length);
            if (!headOnly) st.Write(body, 0, body.Length);
            st.Flush();
        }

        /// <summary>Compares codes without giving away how much matched.</summary>
        public static bool SameCode(string a, string b)
        {
            if (a == null || b == null || a.Length != b.Length) return false;
            int d = 0;
            for (int i = 0; i < a.Length; i++) d |= a[i] ^ b[i];
            return d == 0;
        }

        public static string NewCode()
        {
            const string chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
            var b = new byte[24];
            using (var r = RandomNumberGenerator.Create()) r.GetBytes(b);
            var sb = new StringBuilder();
            foreach (byte x in b) sb.Append(chars[x % chars.Length]);
            return sb.ToString();
        }
    }
}
