using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

namespace MilkSuiteLog
{
    /// <summary>
    /// Item number -> icon name and item name, for the mini screen's bag slots.
    /// Each item is looked up once ever, from Wowhead's public tooltip address
    /// (the one its tooltips for other websites use), and remembered in a file.
    /// The picture itself is then shown from wow.zamimg.com, as the Games page does.
    /// </summary>
    sealed class IconCache
    {
        public sealed class Info { public string Icon = "", Name = ""; }
        readonly string file;
        readonly Func<int, Info> lookup;
        readonly Dictionary<int, Info> known = new Dictionary<int, Info>();
        readonly Dictionary<int, int> failed = new Dictionary<int, int>();
        readonly Queue<int> queue = new Queue<int>();
        readonly HashSet<int> queued = new HashSet<int>();
        readonly object gate = new object();
        Thread worker;
        public event Action<int, Info> Found;

        public IconCache(string file, Func<int, Info> lookup = null)
        {
            this.file = file;
            this.lookup = lookup ?? Wowhead;
            try
            {
                if (File.Exists(file))
                {
                    var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object[]>>(File.ReadAllText(file));
                    foreach (var kv in d)
                        known[int.Parse(kv.Key)] = new Info { Icon = kv.Value[0] as string ?? "", Name = kv.Value.Length > 1 ? kv.Value[1] as string ?? "" : "" };
                }
            }
            catch { known.Clear(); }
        }

        /// <summary>What's known about the item, or null (a lookup is then on its way).</summary>
        public Info Get(int id)
        {
            lock (gate)
            {
                Info i;
                if (known.TryGetValue(id, out i)) return i;
                if (id > 0 && queued.Add(id)) queue.Enqueue(id);
                return null;
            }
        }

        public Dictionary<int, Info> All() { lock (gate) return new Dictionary<int, Info>(known); }

        /// <summary>Looks up everything that was waiting, one after another (the background worker uses this, with pauses).</summary>
        public void RunPending(int pauseMs = 0)
        {
            int left;
            lock (gate) left = queue.Count;   // a failure waits for the next pass
            for (; left > 0; left--)
            {
                int id;
                lock (gate) { if (queue.Count == 0) return; id = queue.Peek(); }
                Info info = null;
                try { info = lookup(id); } catch { info = null; }
                bool done = false;
                lock (gate)
                {
                    queue.Dequeue();
                    if (info != null) { known[id] = info; done = true; }
                    else
                    {
                        int n; failed.TryGetValue(id, out n); failed[id] = ++n;
                        if (n >= 2) { info = new Info(); known[id] = info; done = true; }
                        else queue.Enqueue(id);
                    }
                    if (done) queued.Remove(id);
                }
                if (done) { Save(); var f = Found; if (f != null) f(id, info); }
                if (pauseMs > 0) Thread.Sleep(pauseMs);
            }
        }

        /// <summary>Starts a background worker that looks things up, two a second at most.</summary>
        public void Start()
        {
            if (worker != null) return;
            worker = new Thread(() => { while (true) { RunPending(500); Thread.Sleep(2000); } }) { IsBackground = true, Name = "mini icons" };
            worker.Start();
        }

        void Save()
        {
            try
            {
                var d = new Dictionary<string, object[]>();
                lock (gate) foreach (var kv in known) d[kv.Key.ToString()] = new object[] { kv.Value.Icon, kv.Value.Name };
                string tmp = file + ".tmp";
                File.WriteAllText(tmp, new JavaScriptSerializer().Serialize(d), new UTF8Encoding(false));
                if (File.Exists(file)) File.Delete(file);
                File.Move(tmp, file);
            }
            catch { }
        }

        static readonly HttpClient http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        static Info Wowhead(int id)
        {
            foreach (string env in new[] { "?dataEnv=4", "" })
            {
                try
                {
                    string s = http.GetStringAsync("https://nether.wowhead.com/tooltip/item/" + id + env).Result;
                    var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(s);
                    object icon, name;
                    if (d.TryGetValue("icon", out icon) && icon is string && ((string)icon).Length > 0)
                        return new Info { Icon = ((string)icon).ToLowerInvariant(), Name = d.TryGetValue("name", out name) ? name as string ?? "" : "" };
                }
                catch { }
            }
            return null;
        }
    }
}
