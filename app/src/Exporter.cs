using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace MilkSuiteLog
{
    public enum ExportKind { Everything, ErrorsOnly, SinceLastExport }

    public static class Exporter
    {
        public static DateTime Local(long unix)
        {
            return DateTimeOffset.FromUnixTimeSeconds(unix).LocalDateTime;
        }

        public static string LevelText(Entry e)
        {
            switch (e.Level) { case "error": return "ERROR"; case "debug": return "debug"; case "gap": return "GAP"; default: return "info"; }
        }

        public static string CountText(Entry e)
        {
            if (e.C <= 1) return "";
            return "x" + e.C + (e.T2 > 0 ? ", until " + Local(e.T2).ToString("HH:mm:ss") : "");
        }

        public static string SessionTitle(Session s)
        {
            if (s == null) return "Unknown session";
            var parts = new List<string>();
            parts.Add("Session " + s.S + "  " + (s.Start > 0 ? Local(s.Start).ToString("ddd yyyy-MM-dd HH:mm") : ""));
            if (!string.IsNullOrEmpty(s.Char))
                parts.Add(s.Who + (s.Class != null ? " (" + Title(s.Class) + (s.Level > 0 ? " " + s.Level : "") + ")" : ""));
            if (!string.IsNullOrEmpty(s.Zone)) parts.Add("zone: " + s.Zone);
            if (!string.IsNullOrEmpty(s.Game)) parts.Add("WoW " + s.Game + " build " + s.Build + " toc " + s.Toc);
            if (!string.IsNullOrEmpty(s.AddonVersion)) parts.Add("MilkSuite " + s.AddonVersion);
            if (!string.IsNullOrEmpty(s.How)) parts.Add(s.How == "reload" ? "after /reload" : "fresh login");
            if (!string.IsNullOrEmpty(s.Account)) parts.Add(s.Account);
            return string.Join("  |  ", parts);
        }

        static string Title(string cls)
        {
            if (string.IsNullOrEmpty(cls)) return cls;
            return CultureInfo.InvariantCulture.TextInfo.ToTitleCase(cls.ToLowerInvariant());
        }

        public static string Build(Store store, ExportKind kind, string appVersion)
        {
            IEnumerable<Entry> pick = store.Ordered();
            if (kind == ExportKind.ErrorsOnly) pick = pick.Where(e => e.IsError || e.IsGap);
            if (kind == ExportKind.SinceLastExport) pick = pick.Where(e => e.Added > store.Data.LastExportAdded);
            var list = pick.ToList();

            var sb = new StringBuilder();
            sb.AppendLine("MilkSuite log export");
            sb.AppendLine("====================");
            sb.AppendLine("Made:      " + DateTime.Now.ToString("ddd yyyy-MM-dd HH:mm") + "  (MilkSuite Log app " + appVersion + ")");
            string what = kind == ExportKind.ErrorsOnly ? "errors only" : kind == ExportKind.SinceLastExport
                ? "new since the last export" + (store.Data.LastExportAt > 0 ? " (" + Local(store.Data.LastExportAt).ToString("yyyy-MM-dd HH:mm") + ")" : "")
                : "everything";
            sb.AppendLine("Showing:   " + what);
            if (list.Count > 0)
                sb.AppendLine("Covers:    " + Local(list.First().T).ToString("yyyy-MM-dd HH:mm") + "  to  " + Local(list.Max(e => Math.Max(e.T, e.T2))).ToString("yyyy-MM-dd HH:mm"));
            int errors = list.Where(e => e.IsError).Sum(e => Math.Max(1, e.C));
            var sessionKeys = list.Select(e => e.SessionKey).Distinct().ToList();
            sb.AppendLine("Lines:     " + list.Count + "   Errors: " + errors + "   Sessions (logins/reloads): " + sessionKeys.Count);
            int lost = list.Count(e => e.IsGap);
            if (lost > 0) sb.AppendLine("Note:      " + lost + " gap(s) where lines were pushed out before WoW saved them.");
            sb.AppendLine();

            // errors at a glance
            var groups = list.Where(e => e.IsError)
                .GroupBy(e => e.Source + "\u0001" + e.Message)
                .Select(g => new { First = g.First(), Count = g.Sum(e => Math.Max(1, e.C)), Sessions = g.Select(e => e.SessionKey).Distinct().Count(), Last = g.Max(e => Math.Max(e.T, e.T2)) })
                .OrderByDescending(g => g.Count).ToList();
            if (groups.Count > 0)
            {
                sb.AppendLine("ERRORS AT A GLANCE");
                sb.AppendLine("------------------");
                foreach (var g in groups)
                {
                    sb.AppendLine(string.Format("{0,5}x  [{1}] {2}", g.Count, g.First.Source, OneLine(g.First.Message)));
                    sb.AppendLine(string.Format("        in {0} session(s), last at {1}", g.Sessions, Local(g.Last).ToString("yyyy-MM-dd HH:mm:ss")));
                }
                sb.AppendLine();
            }

            sb.AppendLine("FULL LOG");
            sb.AppendLine("--------");
            string current = null;
            foreach (var e in list)
            {
                if (e.SessionKey != current)
                {
                    current = e.SessionKey;
                    sb.AppendLine();
                    sb.AppendLine("=== " + SessionTitle(store.GetSession(e)));
                }
                string msg = e.Message.Replace("\r", "");
                var lines = msg.Split('\n');
                sb.AppendLine(string.Format("{0}  {1,-5}  [{2}] {3}{4}", Local(e.T).ToString("HH:mm:ss"), LevelText(e), e.Source, lines[0],
                    e.C > 1 ? "   (" + CountText(e) + ")" : ""));
                for (int k = 1; k < lines.Length; k++) sb.AppendLine("                  " + lines[k]);
                if (!string.IsNullOrEmpty(e.Stack))
                    foreach (var l in e.Stack.Replace("\r", "").Split('\n'))
                        if (l.Trim().Length > 0) sb.AppendLine("                  | " + l);
            }
            if (list.Count == 0) sb.AppendLine("(nothing to show)");
            return sb.ToString();
        }

        public static string OneLine(string s)
        {
            s = (s ?? "").Replace("\r", " ").Replace("\n", " ");
            return s.Length > 220 ? s.Substring(0, 217) + "..." : s;
        }
    }
}
