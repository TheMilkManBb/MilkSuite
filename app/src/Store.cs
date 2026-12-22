using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace MilkSuiteLog
{
    [DataContract]
    public sealed class Entry
    {
        [DataMember] public string Key;      // stream#n
        [DataMember] public string Stream;   // account|log id
        [DataMember] public string Account;  // e.g. _classic_\ACCOUNTNAME
        [DataMember] public long N;          // the line's number in the in-game log
        [DataMember] public long S;          // session number
        [DataMember] public long T;          // unix time
        [DataMember] public long T2;         // last time, for repeated errors
        [DataMember] public int C = 1;       // how many times
        [DataMember] public string Level;    // info, debug, error, gap
        [DataMember] public string Source;
        [DataMember] public string Message;
        [DataMember] public string Stack;
        [DataMember] public long Added;      // order the app collected it in

        public bool IsError { get { return Level == "error"; } }
        public bool IsGap { get { return Level == "gap"; } }
        public string SessionKey { get { return Stream + "#" + S; } }
    }

    [DataContract]
    public sealed class Session
    {
        [DataMember] public string Key;
        [DataMember] public string Stream;
        [DataMember] public string Account;
        [DataMember] public long S;
        [DataMember] public long Start;
        [DataMember] public string Char, Realm, Class, Zone, How, AddonVersion, Game, Build;
        [DataMember] public long Level;
        [DataMember] public long Toc;

        public string Who
        {
            get
            {
                if (string.IsNullOrEmpty(Char)) return "";
                var sb = new StringBuilder(Char);
                if (!string.IsNullOrEmpty(Realm)) sb.Append("-").Append(Realm);
                return sb.ToString();
            }
        }
    }

    [DataContract]
    public sealed class StoreData
    {
        [DataMember] public List<Entry> Entries = new List<Entry>();
        [DataMember] public List<Session> Sessions = new List<Session>();
        [DataMember] public Dictionary<string, long> MaxSeq = new Dictionary<string, long>();
        [DataMember] public Dictionary<string, long> IgnoreUpTo = new Dictionary<string, long>();
        [DataMember] public long AddedCounter;
        [DataMember] public long LastExportAdded;
        [DataMember] public long StartedAt;
        [DataMember] public long LastExportAt;
    }

    public sealed class ImportResult
    {
        public int Added, Updated, NewErrors, Lost;
        public bool Found;
        public string Error;
        public bool Changed { get { return Added > 0 || Updated > 0; } }
    }

    /// <summary>Everything collected so far, saved as JSON next to the exports.</summary>
    public sealed class Store
    {
        public StoreData Data { get; private set; }
        readonly string path;
        Dictionary<string, Entry> byKey;
        Dictionary<string, Session> sessions;

        public Store(string path)
        {
            this.path = path;
            Data = Load(path) ?? new StoreData { StartedAt = Now() };
            Index();
        }

        static long Now() { return DateTimeOffset.UtcNow.ToUnixTimeSeconds(); }

        void Index()
        {
            if (Data.Entries == null) Data.Entries = new List<Entry>();
            if (Data.Sessions == null) Data.Sessions = new List<Session>();
            if (Data.MaxSeq == null) Data.MaxSeq = new Dictionary<string, long>();
            if (Data.IgnoreUpTo == null) Data.IgnoreUpTo = new Dictionary<string, long>();
            byKey = new Dictionary<string, Entry>();
            foreach (var e in Data.Entries) byKey[e.Key] = e;
            sessions = new Dictionary<string, Session>();
            foreach (var s in Data.Sessions) sessions[s.Key] = s;
        }

        static StoreData Load(string file)
        {
            if (!File.Exists(file)) return null;
            try
            {
                using (var fs = File.OpenRead(file))
                    return (StoreData)new DataContractJsonSerializer(typeof(StoreData)).ReadObject(fs);
            }
            catch
            {
                // keep the unreadable file aside rather than lose it
                try { File.Copy(file, file + ".unreadable-" + DateTime.Now.ToString("yyyyMMdd-HHmmss"), true); } catch { }
                return null;
            }
        }

        public void Save()
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            string tmp = path + ".tmp";
            using (var fs = File.Create(tmp))
                new DataContractJsonSerializer(typeof(StoreData)).WriteObject(fs, Data);
            if (File.Exists(path)) File.Replace(tmp, path, null);
            else File.Move(tmp, path);
        }

        public Session GetSession(Entry e)
        {
            Session s;
            return sessions.TryGetValue(e.SessionKey, out s) ? s : null;
        }

        public IEnumerable<Session> AllSessions { get { return Data.Sessions; } }

        /// <summary>Reads one MilkSuite.lua and adds whatever is new.</summary>
        public ImportResult Import(string text, string account)
        {
            var res = new ImportResult();
            Dictionary<string, object> vars;
            try { vars = LuaReader.ReadFile(text); }
            catch (Exception ex) { res.Error = ex.Message; return res; }

            object o;
            var log = vars.TryGetValue("MilkSuite_Log", out o) ? o as LuaTable : null;
            if (log == null || log.Table("entries") == null) return res;
            res.Found = true;

            string id = log.Str("id") ?? "old";
            string stream = account + "|" + id;

            // sessions
            var sess = log.Table("sessions");
            if (sess != null)
            {
                foreach (var kv in sess.Indexed)
                {
                    var h = kv.Value as LuaTable;
                    if (h == null) continue;
                    string key = stream + "#" + kv.Key;
                    Session s;
                    if (!sessions.TryGetValue(key, out s))
                    {
                        s = new Session { Key = key, Stream = stream, Account = account, S = kv.Key };
                        sessions[key] = s;
                        Data.Sessions.Add(s);
                    }
                    s.Start = h.Long("start", s.Start);
                    s.Char = h.Str("char") ?? s.Char;
                    s.Realm = h.Str("realm") ?? s.Realm;
                    s.Class = h.Str("class") ?? s.Class;
                    s.Level = h.Long("level", s.Level);
                    s.Zone = h.Str("zone") ?? s.Zone;
                    s.How = h.Str("how") ?? s.How;
                    s.AddonVersion = h.Str("ver") ?? s.AddonVersion;
                    s.Game = h.Str("game") ?? s.Game;
                    s.Build = h.Str("build") ?? s.Build;
                    s.Toc = h.Long("toc", s.Toc);
                }
            }

            long maxSeen;
            bool hadStream = Data.MaxSeq.TryGetValue(stream, out maxSeen);
            long ignore;
            Data.IgnoreUpTo.TryGetValue(stream, out ignore);

            var rows = new List<LuaTable>();
            foreach (var kv in log.Table("entries").Indexed)
            {
                var t = kv.Value as LuaTable;
                if (t != null && t.Has("n")) rows.Add(t);
            }
            rows.Sort((a, b) => a.Long("n").CompareTo(b.Long("n")));

            // lines pushed out of the in-game log before WoW saved it
            long firstNew = 0;
            foreach (var t in rows) { long n = t.Long("n"); if (n > maxSeen) { firstNew = n; break; } }
            if (hadStream && firstNew > maxSeen + 1)
            {
                long lost = firstNew - maxSeen - 1;
                var first = rows.First(r => r.Long("n") == firstNew);
                var gap = new Entry
                {
                    Key = stream + "#gap" + maxSeen, Stream = stream, Account = account, N = maxSeen,
                    S = first.Long("s"), T = first.Long("t"), Level = "gap", Source = "MilkSuite Log",
                    Message = lost + " line(s) were pushed out of the in-game log before WoW saved it. " +
                              "Reload more often (or /milk sendlog) to keep everything.",
                    Added = ++Data.AddedCounter,
                };
                if (!byKey.ContainsKey(gap.Key)) { Data.Entries.Add(gap); byKey[gap.Key] = gap; res.Lost += (int)lost; }
            }

            foreach (var t in rows)
            {
                long n = t.Long("n");
                string key = stream + "#" + n;
                Entry e;
                if (byKey.TryGetValue(key, out e) && (e.Message != (t.Str("msg") ?? "") || e.Source != (t.Str("src") ?? "")))
                {
                    // same number but a different line: a different log that got the same id
                    key = key + "~" + (t.Long("t")).ToString();
                    byKey.TryGetValue(key, out e);
                }
                if (e != null)
                {
                    int c = (int)t.Long("c", 1);
                    long t2 = t.Long("t2");
                    if (c != e.C || t2 != e.T2) { e.C = c; e.T2 = t2; res.Updated++; }
                    continue;
                }
                if (n <= ignore) continue;   // collected before "Start fresh"
                e = new Entry
                {
                    Key = key, Stream = stream, Account = account, N = n,
                    S = t.Long("s"), T = t.Long("t"), T2 = t.Long("t2"), C = (int)t.Long("c", 1),
                    Level = t.Str("lv") ?? "info", Source = t.Str("src") ?? "", Message = t.Str("msg") ?? "",
                    Stack = t.Str("st"), Added = ++Data.AddedCounter,
                };
                Data.Entries.Add(e);
                byKey[key] = e;
                res.Added++;
                if (e.IsError) res.NewErrors++;
                if (n > maxSeen) maxSeen = n;
            }
            if (rows.Count > 0) Data.MaxSeq[stream] = Math.Max(maxSeen, rows[rows.Count - 1].Long("n"));
            return res;
        }

        /// <summary>Archives what's collected and starts an empty collection.</summary>
        public string StartFresh(string archiveDir)
        {
            Directory.CreateDirectory(archiveDir);
            string archive = Path.Combine(archiveDir, "collected-" + DateTime.Now.ToString("yyyy-MM-dd_HHmmss") + ".json");
            Save();
            File.Copy(path, archive, true);
            foreach (var kv in Data.MaxSeq) Data.IgnoreUpTo[kv.Key] = kv.Value;
            Data.Entries.Clear();
            Data.Sessions.Clear();
            Data.LastExportAdded = Data.AddedCounter;
            Data.StartedAt = Now();
            Index();
            Save();
            return archive;
        }

        /// <summary>Session by session (oldest first), then in the order they were logged.</summary>
        public IEnumerable<Entry> Ordered()
        {
            return Data.Entries
                .OrderBy(e => { var s = GetSession(e); return s != null && s.Start > 0 ? s.Start : e.T; })
                .ThenBy(e => e.Stream).ThenBy(e => e.S).ThenBy(e => e.N).ThenBy(e => e.IsGap ? 0 : 1);
        }
    }
}
