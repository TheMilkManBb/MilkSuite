using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace MilkSuiteLog
{
    /// <summary>
    /// The Gold page's history: GoldTrail's saved events (MilkSuite_GoldDB), for the
    /// character being played. Saved data only changes on /reload or logout; the
    /// live gold comes from the strip.
    /// </summary>
    static class MiniGold
    {
        static readonly DateTime Epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        static long Unix(DateTime d) { return (long)(d.ToUniversalTime() - Epoch).TotalSeconds; }
        static long Num(object o) { return o is double ? (long)(double)o : 0; }

        /// <summary>{ name, points: [[unix, copper]...] over the last 7 days, dayStart, now } or null.</summary>
        public static Dictionary<string, object> Read(string file, long liveCopper, DateTime now)
        {
            try
            {
                if (file == null || !File.Exists(file)) return null;
                var vars = LuaReader.ReadFile(File.ReadAllText(file));
                object v;
                if (!vars.TryGetValue("MilkSuite_GoldDB", out v) || !(v is LuaTable)) return null;
                var chars = ((LuaTable)v).Table("chars");
                if (chars == null) return null;

                // The character being played: the one whose saved gold is the live gold,
                // or the nearest to it (the strip doesn't say who's playing).
                LuaTable best = null;
                long bestGap = long.MaxValue, bestT = long.MinValue;
                foreach (var kv in chars.Named)
                {
                    var c = kv.Value as LuaTable;
                    if (c == null) continue;
                    var ev = c.Table("events");
                    long lastT = long.MinValue;
                    if (ev != null && ev.Indexed.Count > 0)
                    {
                        var last = ev.Indexed.Values.Last() as LuaTable;
                        if (last != null && last.Indexed.ContainsKey(1)) lastT = Num(last.Indexed[1]);
                    }
                    long gap = liveCopper >= 0 ? Math.Abs(c.Long("money", long.MinValue / 4) - liveCopper) : 0;
                    if (gap < bestGap || (gap == bestGap && lastT > bestT)) { best = c; bestGap = gap; bestT = lastT; }
                }
                var ch = best;
                if (ch == null) return null;

                long nowT = Unix(now), from = Unix(now.AddDays(-7)), midnight = Unix(now.Date);
                var points = new List<object[]>();
                long? before = null, dayStart = null;
                var evs = ch.Table("events");
                if (evs != null)
                    foreach (var o in evs.Indexed.Values)
                    {
                        var e = o as LuaTable;
                        if (e == null || !e.Indexed.ContainsKey(1) || !e.Indexed.ContainsKey(2)) continue;
                        long t = Num(e.Indexed[1]), bal = Num(e.Indexed[2]);
                        if (t < midnight) dayStart = bal;
                        if (t < from) { before = bal; continue; }
                        if (before.HasValue && points.Count == 0) points.Add(new object[] { from, before.Value });
                        points.Add(new object[] { t, bal });
                    }
                if (points.Count == 0 && before.HasValue) points.Add(new object[] { from, before.Value });
                if (points.Count > 400)
                {
                    int step = (int)Math.Ceiling(points.Count / 400.0);
                    points = points.Where((p, i) => i % step == 0 || i == points.Count - 1).ToList();
                }
                return new Dictionary<string, object>
                {
                    { "name", ch.Str("name") ?? "" }, { "points", points },
                    { "dayStart", dayStart.HasValue ? (object)dayStart.Value : null }, { "now", nowT },
                };
            }
            catch { return null; }
        }
    }
}
