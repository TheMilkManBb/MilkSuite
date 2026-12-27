using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;

namespace MilkSuiteLog
{
    // Playing together: one app hosts, up to three friends' apps join it. This side only carries
    // lines of text between the games (the game itself runs in the page) and keeps track of who is
    // here. The host gives each friend an id ("1"-"3"); the host itself is "h".
    //
    // On the wire every line is UTF-8 text ending in "\n". A friend's first line is
    //   hello|<game version>|<name>
    // and the host answers with  welcome|<id>|<roster>  (roster: "id=name" joined by "\t", the host
    // first) or  full  /  old|<version>  and closes. After that a friend's lines go to the host's page,
    // and the host's lines go to one friend or to all of them. "peers|<roster>" tells friends who is here.
    public sealed class CoopNet : IDisposable
    {
        public const int Port = 47815;
        public const int MaxGuests = 3;
        public const int MaxLine = 512 * 1024;
        public const string Version = "1";

        public bool Hosting { get; private set; }
        public string MyId { get; private set; }
        public string HostName { get; private set; }

        /// <summary>A line from another app: who it's from, and the text.</summary>
        public event Action<string, string> Line;
        /// <summary>Who is here changed: the roster, host first, as id=name lines.</summary>
        public event Action<string> Roster;
        /// <summary>Someone left (or, for a friend, the host went away: "h").</summary>
        public event Action<string> Gone;
        /// <summary>Something to tell the person, in plain words.</summary>
        public event Action<string> Note;

        sealed class Peer
        {
            public string Id, Name;
            public TcpClient Tcp;
            public Stream Stream;
            public readonly object WriteLock = new object();
        }

        TcpListener listener;
        readonly List<Peer> peers = new List<Peer>();
        Peer host;                     // when joining: the link to the host
        string myName;
        volatile bool stopped;

        static string Clean(string name)
        {
            name = (name ?? "").Replace("|", " ").Replace("\t", " ").Replace("=", " ").Replace("\n", " ").Replace("\r", " ").Trim();
            if (name.Length > 24) name = name.Substring(0, 24);
            return name.Length == 0 ? "Friend" : name;
        }

        // ---------------------------------------------------------------- hosting

        /// <summary>Start listening for friends. Throws if the port can't be opened.</summary>
        public void Host(string name, int port = Port)
        {
            Hosting = true; MyId = "h"; myName = Clean(name); HostName = myName;
            listener = new TcpListener(IPAddress.Any, port);
            listener.Start();
            new Thread(AcceptLoop) { IsBackground = true, Name = "co-op accept" }.Start();
            RaiseRoster();
        }

        void AcceptLoop()
        {
            while (!stopped)
            {
                TcpClient c;
                try { c = listener.AcceptTcpClient(); } catch { if (stopped) return; continue; }
                new Thread(() => Greet(c)) { IsBackground = true, Name = "co-op friend" }.Start();
            }
        }

        void Greet(TcpClient c)
        {
            try
            {
                c.NoDelay = true;
                var s = c.GetStream();
                c.ReceiveTimeout = 8000;                       // say hello quickly, or go
                var reader = new LineReader(s);
                string hello = reader.Next();
                c.ReceiveTimeout = 0;
                var parts = hello == null ? null : hello.Split(new[] { '|' }, 3);
                if (parts == null || parts.Length < 3 || parts[0] != "hello") { c.Close(); return; }
                var peer = new Peer { Tcp = c, Stream = s, Name = Clean(parts[2]) };
                if (parts[1] != Version) { Write(peer, "old|" + Version); c.Close(); return; }
                lock (peers)
                {
                    if (stopped || peers.Count >= MaxGuests) { Write(peer, "full"); c.Close(); return; }
                    for (int i = 1; i <= MaxGuests; i++)
                        if (!peers.Any(p => p.Id == i.ToString())) { peer.Id = i.ToString(); break; }
                    peers.Add(peer);
                }
                Write(peer, "welcome|" + peer.Id + "|" + RosterText("\t"));
                Tell(peer.Name + " joined.");
                RaiseRoster();
                SendPeers();
                while (!stopped)
                {
                    string line = reader.Next();
                    if (line == null) break;
                    if (line.Length == 0) continue;
                    var h = Line; if (h != null) h(peer.Id, line);
                }
                Drop(peer);
            }
            catch { try { c.Close(); } catch { } }
        }

        void Drop(Peer peer)
        {
            bool was;
            lock (peers) was = peers.Remove(peer);
            try { peer.Tcp.Close(); } catch { }
            if (!was || stopped) return;
            Tell(peer.Name + " left.");
            var g = Gone; if (g != null) g(peer.Id);
            RaiseRoster();
            SendPeers();
        }

        void SendPeers() { Send("*", "peers|" + RosterText("\t")); }

        /// <summary>Everyone here, host first, as "id=name" joined by sep.</summary>
        public string RosterText(string sep = "\n")
        {
            var list = new List<string>();
            if (Hosting)
            {
                list.Add("h=" + myName);
                lock (peers) foreach (var p in peers.OrderBy(p => p.Id)) list.Add(p.Id + "=" + p.Name);
            }
            else list.AddRange(lastRoster);
            return string.Join(sep, list);
        }
        List<string> lastRoster = new List<string>();

        /// <summary>How many friends have joined (host only).</summary>
        public int Guests { get { lock (peers) return peers.Count; } }

        /// <summary>Close a friend's link (host only).</summary>
        public void Kick(string id)
        {
            Peer p;
            lock (peers) p = peers.FirstOrDefault(x => x.Id == id);
            if (p != null) Drop(p);
        }

        // ---------------------------------------------------------------- joining

        /// <summary>Connect to a host ("1.2.3.4" or "1.2.3.4:port" or a name). Returns null when in, else what went wrong.</summary>
        public string Join(string address, string name, int timeoutMs = 8000)
        {
            Hosting = false; myName = Clean(name);
            string where = (address ?? "").Trim();
            int port = Port;
            int colon = where.LastIndexOf(':');
            if (colon > 0 && where.IndexOf(':') == colon)
            {
                int p;
                if (int.TryParse(where.Substring(colon + 1), out p) && p > 0 && p < 65536) port = p;
                where = where.Substring(0, colon);
            }
            if (where.Length == 0) return "Type the host's address first.";
            var c = new TcpClient();
            try
            {
                var wait = c.BeginConnect(where, port, null, null);
                if (!wait.AsyncWaitHandle.WaitOne(timeoutMs)) { c.Close(); return "Couldn't reach " + address + ". Check the address, and that the host's app is hosting."; }
                c.EndConnect(wait);
            }
            catch (Exception ex) { try { c.Close(); } catch { } return "Couldn't reach " + address + " (" + ex.Message + ")."; }
            c.NoDelay = true;
            var s = c.GetStream();
            host = new Peer { Id = "h", Tcp = c, Stream = s };
            Write(host, "hello|" + Version + "|" + myName);
            var reader = new LineReader(s);
            c.ReceiveTimeout = timeoutMs;
            string answer;
            try { answer = reader.Next(); } catch { answer = null; }
            c.ReceiveTimeout = 0;
            if (answer == null) { c.Close(); return "The host didn't answer."; }
            if (answer == "full") { c.Close(); return "That game is full (4 players at most)."; }
            if (answer.StartsWith("old|")) { c.Close(); return "The host has a different version of MilkSuite. Both of you need the same version."; }
            var w = answer.Split(new[] { '|' }, 3);
            if (w.Length < 3 || w[0] != "welcome") { c.Close(); return "That isn't a MilkSuite game."; }
            MyId = w[1];
            SetRoster(w[2]);
            HostName = lastRoster.Count > 0 ? lastRoster[0].Substring(lastRoster[0].IndexOf('=') + 1) : "Host";
            new Thread(() => HostLoop(reader)) { IsBackground = true, Name = "co-op host link" }.Start();
            return null;
        }

        void SetRoster(string tabbed)
        {
            lastRoster = tabbed.Split('\t').Where(x => x.Contains("=")).ToList();
            RaiseRoster();
        }

        void HostLoop(LineReader reader)
        {
            try
            {
                while (!stopped)
                {
                    string line = reader.Next();
                    if (line == null) break;
                    if (line.StartsWith("peers|")) { SetRoster(line.Substring(6)); continue; }
                    var h = Line; if (h != null) h("h", line);
                }
            }
            catch { }
            if (stopped) return;
            Tell("The host's game closed.");
            var g = Gone; if (g != null) g("h");
        }

        // ---------------------------------------------------------------- both

        /// <summary>Send a line: the host to "*" (every friend) or one friend's id; a friend only to "h".</summary>
        public void Send(string to, string text)
        {
            if (text == null || text.Length > MaxLine) return;
            text = text.Replace("\n", " ");
            if (!Hosting) { if (host != null) Write(host, text); return; }
            List<Peer> list;
            lock (peers) list = peers.Where(p => to == "*" || p.Id == to).ToList();
            foreach (var p in list) if (!Write(p, text)) ThreadPool.QueueUserWorkItem(_ => Drop(p));
        }

        static bool Write(Peer p, string text)
        {
            var bytes = Encoding.UTF8.GetBytes(text + "\n");
            try { lock (p.WriteLock) p.Stream.Write(bytes, 0, bytes.Length); return true; }
            catch { return false; }
        }

        void RaiseRoster() { var r = Roster; if (r != null) r(RosterText("\n")); }
        void Tell(string what) { var n = Note; if (n != null) n(what); }

        public void Dispose()
        {
            stopped = true;
            try { if (listener != null) listener.Stop(); } catch { }
            lock (peers) { foreach (var p in peers) try { p.Tcp.Close(); } catch { } peers.Clear(); }
            if (host != null) try { host.Tcp.Close(); } catch { }
        }

        // ---------------------------------------------------------------- addresses

        /// <summary>This computer's addresses on the home network (what a friend in the same house types).</summary>
        public static List<string> LocalAddresses()
        {
            var list = new List<string>();
            try
            {
                foreach (var a in Dns.GetHostAddresses(Dns.GetHostName()))
                    if (a.AddressFamily == AddressFamily.InterNetwork && !IPAddress.IsLoopback(a)) list.Add(a.ToString());
            }
            catch { }
            return list.Distinct().ToList();
        }

        /// <summary>
        /// Ask the router to pass the co-op port to this computer (UPnP), so friends elsewhere can reach it.
        /// Returns the internet address the router reports, or null. Windows only; quietly does nothing elsewhere.
        /// </summary>
        public static string OpenRouterPort(int port, out string problem)
        {
            problem = null;
            try
            {
                var type = Type.GetTypeFromProgID("HNetCfg.NATUPnP");
                if (type == null) { problem = "no UPnP on this computer"; return null; }
                object nat = Activator.CreateInstance(type);
                object maps = Get(nat, "StaticPortMappingCollection");
                if (maps == null) { problem = "the router didn't answer (UPnP may be off)"; return null; }
                string local = LocalAddresses().FirstOrDefault();
                if (local == null) { problem = "no home network address"; return null; }
                try { Call(maps, "Remove", port, "TCP"); } catch { }
                object map = Call(maps, "Add", port, "TCP", port, local, true, "MilkSuite co-op");
                return map == null ? null : Get(map, "ExternalIPAddress") as string;
            }
            catch (Exception ex) { problem = ex.Message; return null; }
        }

        public static void CloseRouterPort(int port)
        {
            try
            {
                var type = Type.GetTypeFromProgID("HNetCfg.NATUPnP");
                if (type == null) return;
                object maps = Get(Activator.CreateInstance(type), "StaticPortMappingCollection");
                if (maps != null) Call(maps, "Remove", port, "TCP");
            }
            catch { }
        }

        static object Get(object o, string name) { return o.GetType().InvokeMember(name, System.Reflection.BindingFlags.GetProperty, null, o, null); }
        static object Call(object o, string name, params object[] args) { return o.GetType().InvokeMember(name, System.Reflection.BindingFlags.InvokeMethod, null, o, args); }

        // reads "\n"-ended lines without ever buffering more than MaxLine
        sealed class LineReader
        {
            readonly Stream s;
            readonly byte[] buf = new byte[16384];
            int have, at;
            readonly MemoryStream line = new MemoryStream();
            public LineReader(Stream s) { this.s = s; }
            public string Next()
            {
                line.SetLength(0);
                while (true)
                {
                    if (at >= have)
                    {
                        have = s.Read(buf, 0, buf.Length); at = 0;
                        if (have <= 0) return null;
                    }
                    int nl = Array.IndexOf(buf, (byte)'\n', at, have - at);
                    int end = nl < 0 ? have : nl;
                    line.Write(buf, at, end - at);
                    at = nl < 0 ? have : nl + 1;
                    if (line.Length > MaxLine) return null;      // too long: treat as gone
                    if (nl >= 0) return Encoding.UTF8.GetString(line.GetBuffer(), 0, (int)line.Length).TrimEnd('\r');
                }
            }
        }

        // ---------------------------------------------------------------- self-test (--nettest)

        /// <summary>A host and two friends on this computer: joining, lines both ways, leaving. Returns failures.</summary>
        public static int SelfTest(TextWriter o)
        {
            int fails = 0;
            Action<bool, string> check = (c, w) => { o.WriteLine((c ? "ok:   " : "FAIL: ") + w); if (!c) fails++; };
            int port = 47900 + new Random().Next(90);
            var got = new List<string>();
            var gone = new List<string>();
            Func<string, bool> wait = what => { for (int i = 0; i < 100; i++) { lock (got) if (got.Contains(what)) return true; Thread.Sleep(30); } return false; };
            using (var h = new CoopNet())
            using (var a = new CoopNet())
            using (var b = new CoopNet())
            using (var c4 = new CoopNet())
            using (var c5 = new CoopNet())
            {
                h.Line += (from, t) => { lock (got) got.Add("h<" + from + ":" + t); };
                h.Gone += id => { lock (gone) gone.Add(id); };
                a.Line += (from, t) => { lock (got) got.Add("a<" + from + ":" + t); };
                b.Line += (from, t) => { lock (got) got.Add("b<" + from + ":" + t); };
                a.Gone += id => { lock (got) got.Add("a gone " + id); };
                h.Host("Host|Person", port);
                check(a.Join("127.0.0.1:" + port, "Ann") == null, "a friend joins");
                check(b.Join("127.0.0.1:" + port, "Bo\tb") == null, "a second friend joins");
                check(a.MyId == "1" && b.MyId == "2", "they get ids 1 and 2 (" + a.MyId + ", " + b.MyId + ")");
                Thread.Sleep(200);
                check(h.Guests == 2, "the host sees two friends");
                check(h.RosterText() == "h=Host Person\n1=Ann\n2=Bo b", "names are cleaned up: " + h.RosterText().Replace("\n", " / "));
                check(a.RosterText().Contains("2=Bo b"), "friends hear who else joined: " + a.RosterText().Replace("\n", " / "));
                a.Send("h", "in|1|2|3");
                check(wait("h<1:in|1|2|3"), "a friend's line reaches the host");
                h.Send("*", "snap|{x=1}");
                check(wait("a<h:snap|{x=1}") && wait("b<h:snap|{x=1}"), "the host's line reaches everyone");
                h.Send("2", "say|just you");
                check(wait("b<h:say|just you"), "a line for one friend reaches them");
                Thread.Sleep(100);
                lock (got) check(!got.Contains("a<h:say|just you"), "and nobody else");
                var big = new string('x', 300000);
                h.Send("1", big);
                check(wait("a<h:" + big), "a big line arrives whole");
                c4.Join("127.0.0.1:" + port, "Cy");
                check(c5.Join("127.0.0.1:" + port, "Di") != null, "a fifth player is turned away");
                b.Dispose();
                Thread.Sleep(300);
                lock (gone) check(gone.Contains("2"), "the host hears when a friend leaves");
                check(h.Guests == 2, "and they're off the list (" + h.Guests + ")");
                // something that isn't MilkSuite is shut out
                using (var raw = new TcpClient("127.0.0.1", port))
                {
                    var s = raw.GetStream();
                    var junk = Encoding.UTF8.GetBytes("GET / HTTP/1.1\n");
                    s.Write(junk, 0, junk.Length);
                    raw.ReceiveTimeout = 2000;
                    int r; try { r = s.Read(new byte[10], 0, 10); } catch { r = 0; }
                    check(r == 0, "a stranger that doesn't say hello is closed");
                }
                h.Dispose();
                check(wait("a gone h"), "friends hear when the host closes");
            }
            o.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails;
        }
    }
}
