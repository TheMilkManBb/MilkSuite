using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace MilkSuiteLog
{
    // "Report on GitHub": builds a link that opens MilkSuite's Bug report form on
    // GitHub with everything filled in (part, what happened, versions, recent errors
    // and log lines), and a full log file to attach. Character, realm and account
    // names and the Windows user name are replaced before anything leaves the PC.
    public static class Reporter
    {
        public const string Repo = "TheMilkManBb/MilkSuite";
        public const string Template = "bug_report.yml";
        // GitHub refuses very long links, and when the browser isn't signed in it packs the whole link into
        // its sign-in address: measured that way, 3,456 characters arrived intact and 4,446 failed. So 3000.
        public const int MaxUrl = 3000;

        public static readonly string[] Parts =
        {
            "Not sure", "General / the MilkSuite window", "Threat Callouts", "MilkMan's Buffer", "MilkMan-ager",
            "Milkman's Journey", "MemeBoard", "GoldTrail", "Whatsit4", "FrameTune",
            "OneBagSort", "Quest Journal", "Finder", "Emote bar", "Games (the arcade)",
            "MilkSuite Log desktop app", "Installing or updating"
        };

        public sealed class Result
        {
            public string Url;
            public string FullLog;       // names removed; saved as a file to attach
            public int LogLinesInLink;   // how many log lines fit in the link
        }

        // --- removing names ------------------------------------------------------
        public sealed class Scrubber
        {
            readonly List<KeyValuePair<Regex, string>> rules = new List<KeyValuePair<Regex, string>>();

            public Scrubber(Store store, string windowsUser)
            {
                var chars = new List<string>();
                var realms = new List<string>();
                var accounts = new List<string>();
                foreach (var s in store.Data.Sessions)
                {
                    Add(chars, s.Char);
                    Add(realms, s.Realm);
                    Add(accounts, AccountName(s.Account));
                }
                foreach (var e in store.Data.Entries) Add(accounts, AccountName(e.Account));
                // longest first, so "Milkmanjr" goes before "Milkman"
                int i = 0;
                foreach (var c in chars.OrderByDescending(x => x.Length)) Rule(c, "Character" + (++i));
                i = 0;
                foreach (var r in realms.OrderByDescending(x => x.Length)) Rule(r, "Realm" + (++i));
                i = 0;
                foreach (var a in accounts.OrderByDescending(x => x.Length)) Rule(a, "ACCOUNT" + (++i));
                if (!string.IsNullOrEmpty(windowsUser) && windowsUser.Length >= 3) Rule(windowsUser, "USER");
            }

            static void Add(List<string> list, string name)
            {
                if (string.IsNullOrWhiteSpace(name)) return;
                name = name.Trim();
                if (name.Length < 3 || name == "?") return;   // too short to replace safely
                if (!list.Any(x => string.Equals(x, name, StringComparison.OrdinalIgnoreCase))) list.Add(name);
            }

            void Rule(string name, string with)
            {
                // whole words only, any letter case; realm names may contain spaces or dashes
                var rx = new Regex(@"(?<![\p{L}\p{N}])" + Regex.Escape(name) + @"(?![\p{L}\p{N}])",
                    RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
                rules.Add(new KeyValuePair<Regex, string>(rx, with));
            }

            public string Clean(string text)
            {
                if (string.IsNullOrEmpty(text)) return text;
                foreach (var r in rules) text = r.Key.Replace(text, r.Value);
                return text;
            }

            public int Count { get { return rules.Count; } }
        }

        // "_forever_ / NAME", "_classic_\NAME" or "NAME" -> "NAME"
        public static string AccountName(string label)
        {
            if (string.IsNullOrEmpty(label)) return null;
            var parts = label.Split(new[] { '/', '\\', '|' }, StringSplitOptions.RemoveEmptyEntries);
            string last = parts.Length > 0 ? parts[parts.Length - 1].Trim() : label.Trim();
            return last.StartsWith("_") ? null : last;
        }

        // --- the report -----------------------------------------------------------
        public static string LatestAddonVersion(Store store)
        {
            var s = store.Data.Sessions.Where(x => !string.IsNullOrEmpty(x.AddonVersion)).OrderByDescending(x => x.Start).FirstOrDefault();
            return s != null ? s.AddonVersion : "";
        }

        public static Result Build(Store store, string appVersion, string part, string what, string steps,
                                   bool includeLog, string windowsUser, string logFileName)
        {
            var scrub = new Scrubber(store, windowsUser);
            what = scrub.Clean((what ?? "").Trim());
            steps = scrub.Clean((steps ?? "").Trim());
            string first = what.Split('\n')[0].Trim();
            if (first.Length > 70) first = first.Substring(0, 67) + "...";
            string title = "[" + (string.IsNullOrEmpty(part) ? "Not sure" : part) + "] " + (first.Length > 0 ? first : "Problem report from the MilkSuite Log app");

            var res = new Result();
            res.FullLog = includeLog ? scrub.Clean(Exporter.Build(store, ExportKind.Everything, appVersion)) : null;

            var fields = new List<KeyValuePair<string, string>>
            {
                new KeyValuePair<string, string>("title", title),
                new KeyValuePair<string, string>("what", what.Length > 0 ? what : ""),
                new KeyValuePair<string, string>("steps", steps),
                new KeyValuePair<string, string>("version", LatestAddonVersion(store)),
                new KeyValuePair<string, string>("appversion", appVersion),
            };
            if (!string.IsNullOrEmpty(part)) what = what + (what.Length > 0 ? "\n\n" : "") + "Part: " + part;
            fields[1] = new KeyValuePair<string, string>("what", what);

            if (!includeLog)
            {
                res.Url = Link(fields, "(No log included.)");
                return res;
            }
            // as many recent log lines as fit in the link; the full log goes in the file
            var lines = RecentLines(store, scrub);
            string errors = ErrorSummary(store, scrub);
            int keep = lines.Count;
            while (true)
            {
                string log = LogField(errors, lines.Skip(lines.Count - keep).ToList(), keep < lines.Count, logFileName);
                string url = Link(fields, log);
                if (url.Length <= MaxUrl || keep == 0)
                {
                    if (url.Length > MaxUrl)   // even the error summary is too long: shorten it
                    {
                        string shortErr = errors;
                        while (url.Length > MaxUrl && shortErr.Length > 200)
                        {
                            shortErr = shortErr.Substring(0, shortErr.Length * 3 / 4) + "\n...";
                            url = Link(fields, LogField(shortErr, new List<string>(), true, logFileName));
                        }
                    }
                    res.Url = url;
                    res.LogLinesInLink = keep;
                    return res;
                }
                keep = keep > 20 ? keep * 3 / 4 : keep - 1;
            }
        }

        static string LogField(string errors, List<string> lines, bool trimmed, string logFileName)
        {
            var sb = new StringBuilder();
            if (!string.IsNullOrEmpty(logFileName))
                sb.AppendLine("Full log: drag " + logFileName + " (from Documents\\MilkSuite Logs\\Reports) into this box.");
            sb.AppendLine("```");
            if (errors.Length > 0) { sb.AppendLine(errors.TrimEnd()); sb.AppendLine(); }
            if (lines.Count > 0)
            {
                sb.AppendLine(trimmed ? "LAST " + lines.Count + " LINES" : "LOG");
                foreach (var l in lines) sb.AppendLine(l);
            }
            sb.Append("```");
            return sb.ToString();
        }

        static string ErrorSummary(Store store, Scrubber scrub)
        {
            var groups = store.Ordered().Where(e => e.IsError)
                .GroupBy(e => e.Source + "\u0001" + e.Message)
                .Select(g => new { First = g.First(), Count = g.Sum(e => Math.Max(1, e.C)), Last = g.Max(e => Math.Max(e.T, e.T2)) })
                .OrderByDescending(g => g.Last).Take(15).ToList();
            if (groups.Count == 0) return "";
            var sb = new StringBuilder("ERRORS (newest first)\n");
            foreach (var g in groups)
            {
                string msg = g.First.Message.Replace("\r", "").Split('\n')[0];
                if (msg.Length > 220) msg = msg.Substring(0, 217) + "...";
                sb.AppendLine(string.Format("{0,4}x  [{1}] {2}", g.Count, g.First.Source, scrub.Clean(msg)));
            }
            return sb.ToString();
        }

        // The newest lines, oldest first, with session headers, names removed.
        static List<string> RecentLines(Store store, Scrubber scrub)
        {
            var list = store.Ordered().ToList();
            var take = list.Skip(Math.Max(0, list.Count - 300)).ToList();
            var outp = new List<string>();
            string current = null;
            foreach (var e in take)
            {
                if (e.SessionKey != current)
                {
                    current = e.SessionKey;
                    outp.Add("=== " + scrub.Clean(Exporter.SessionTitle(store.GetSession(e))));
                }
                string msg = e.Message.Replace("\r", "").Split('\n')[0];
                if (msg.Length > 300) msg = msg.Substring(0, 297) + "...";
                outp.Add(scrub.Clean(string.Format("{0}  {1,-5}  [{2}] {3}{4}", Exporter.Local(e.T).ToString("HH:mm:ss"),
                    Exporter.LevelText(e), e.Source, msg, e.C > 1 ? "   (" + Exporter.CountText(e) + ")" : "")));
            }
            return outp;
        }

        static string Link(List<KeyValuePair<string, string>> fields, string log)
        {
            var sb = new StringBuilder("https://github.com/" + Repo + "/issues/new?template=" + Template);
            foreach (var f in fields)
                if (!string.IsNullOrEmpty(f.Value)) sb.Append("&" + f.Key + "=" + Escape(f.Value));
            sb.Append("&log=" + Escape(log));
            return sb.ToString();
        }

        static string Escape(string s)
        {
            // EscapeDataString has a length limit on .NET Framework; do it in pieces
            var sb = new StringBuilder();
            for (int i = 0; i < s.Length; i += 20000)
                sb.Append(Uri.EscapeDataString(s.Substring(i, Math.Min(20000, s.Length - i))));
            return sb.ToString();
        }
    }
}
