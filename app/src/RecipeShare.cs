using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>
    /// "Share recipes on GitHub": reads the recipes Whatsit4 discovered (ones its
    /// built-in list doesn't have) from every watched account's saved data and opens
    /// the repository's "Share recipes" issue form with them filled in. A workflow on
    /// GitHub checks them and adds them to Whatsit_Community.lua in a pull request.
    /// Only item ids, names, professions and amounts are sent: no character names.
    /// </summary>
    public static class RecipeShare
    {
        public const string Template = "recipes.yml";

        public sealed class Rec
        {
            public long Id;
            public string Name, Prof, Src;
            public long Skill, Made;
            public List<long[]> Reagents = new List<long[]>();
            public string Line;
        }

        static IEnumerable<KeyValuePair<long, object>> Entries(LuaTable t)
        {
            foreach (var kv in t.Indexed) yield return new KeyValuePair<long, object>(kv.Key, kv.Value);
            foreach (var kv in t.Named)
            {
                long id;
                if (long.TryParse(kv.Key, NumberStyles.Integer, CultureInfo.InvariantCulture, out id))
                    yield return new KeyValuePair<long, object>(id, kv.Value);
            }
        }

        static long Num(object v) { return v is double ? (long)(double)v : 0; }

        // names may only use what the GitHub side accepts
        static string CleanName(string s)
        {
            if (string.IsNullOrEmpty(s)) return null;
            var sb = new StringBuilder();
            foreach (char c in s)
                if (char.IsLetterOrDigit(c) && c < 128 || " '-:,.()!&".IndexOf(c) >= 0) sb.Append(c);
            string r = sb.ToString().Trim();
            if (r.Length > 80) r = r.Substring(0, 80).Trim();
            return r.Length > 0 ? r : null;
        }

        /// <summary>Discovered recipes in one saved-data file's text.</summary>
        public static List<Rec> FromSavedText(string text)
        {
            var list = new List<Rec>();
            var vars = LuaReader.ReadFile(text);
            object w;
            if (!vars.TryGetValue("MilkSuite_WhatsitDB", out w) || !(w is LuaTable)) return list;
            var recipes = ((LuaTable)w).Table("recipes");
            if (recipes == null) return list;
            foreach (var kv in Entries(recipes))
            {
                var t = kv.Value as LuaTable;
                if (t == null || !(t.Get("d") is bool) || !(bool)t.Get("d")) continue;
                var rec = new Rec { Id = kv.Key, Name = CleanName(t.Str("n")), Prof = t.Str("p"), Src = t.Str("src"),
                                    Skill = Num(t.Get("s")), Made = Num(t.Get("m")) };
                var r = t.Table("r");
                if (rec.Id <= 0 || rec.Name == null || r == null) continue;
                foreach (var rr in r.Indexed.Values.OfType<LuaTable>())
                {
                    object a, b;
                    rr.Indexed.TryGetValue(1, out a);
                    rr.Indexed.TryGetValue(2, out b);
                    long id = Num(a), count = Math.Max(1, Num(b));
                    if (id > 0 && !rec.Reagents.Any(x => x[0] == id)) rec.Reagents.Add(new[] { id, count });
                }
                if (rec.Reagents.Count == 0 || rec.Reagents.Count > 12) continue;
                rec.Line = string.Format(CultureInfo.InvariantCulture, "R {0} | {1} | {2} | {3} | {4} | {5}",
                    rec.Id, rec.Name, string.IsNullOrEmpty(rec.Prof) ? "-" : CleanName(rec.Prof) ?? "-",
                    rec.Skill > 0 ? rec.Skill.ToString(CultureInfo.InvariantCulture) : "-",
                    rec.Made > 0 ? rec.Made.ToString(CultureInfo.InvariantCulture) : "-",
                    string.Join(", ", rec.Reagents.Select(x => x[0] + "x" + x[1])));
                list.Add(rec);
            }
            return list;
        }

        /// <summary>Discovered recipes from every account's saved data. A profession window's copy wins.</summary>
        public static List<Rec> Collect(IEnumerable<string> savedFiles, out List<string> errors)
        {
            errors = new List<string>();
            var best = new Dictionary<long, Rec>();
            foreach (var f in savedFiles.Distinct(StringComparer.OrdinalIgnoreCase))
            {
                if (!File.Exists(f)) continue;
                try
                {
                    foreach (var rec in FromSavedText(File.ReadAllText(f)))
                    {
                        Rec old;
                        if (!best.TryGetValue(rec.Id, out old) || (old.Src != "window" && rec.Src == "window")) best[rec.Id] = rec;
                    }
                }
                catch (Exception ex) { errors.Add(Path.GetFileName(Path.GetDirectoryName(f)) + ": " + ex.Message); }
            }
            return best.Values.OrderBy(r => r.Prof ?? "").ThenBy(r => r.Name).ToList();
        }

        public sealed class Result
        {
            public string Url;
            public string FullText;
            public int InLink;
        }

        public static string FileText(List<Rec> recs)
        {
            var sb = new StringBuilder("MilkSuite recipes v1\n");
            foreach (var r in recs) sb.Append(r.Line).Append('\n');
            return sb.ToString();
        }

        /// <summary>The issue link with as many recipes as fit; the rest go in the file.</summary>
        public static Result Build(List<Rec> recs, string appVersion, string addonVersion, string fileName)
        {
            var res = new Result { FullText = FileText(recs) };
            int keep = recs.Count;
            while (true)
            {
                var part = recs.Take(keep).ToList();
                string body = "```\n" + FileText(part) + "```" + (keep < recs.Count
                    ? "\n" + (recs.Count - keep) + " more didn't fit: drag " + fileName + " (Documents\\MilkSuite Logs\\Reports) into this box."
                    : "");
                string title = "[Recipes] " + recs.Count + " discovered recipe" + (recs.Count == 1 ? "" : "s");
                string url = "https://github.com/" + Reporter.Repo + "/issues/new?template=" + Template +
                             "&title=" + Uri.EscapeDataString(title) +
                             "&recipes=" + Uri.EscapeDataString(body) +
                             "&version=" + Uri.EscapeDataString(addonVersion ?? "") +
                             "&appversion=" + Uri.EscapeDataString(appVersion ?? "");
                if (url.Length <= Reporter.MaxUrl || keep <= 1)
                {
                    res.Url = url;
                    res.InLink = keep;
                    return res;
                }
                keep = keep > 20 ? keep * 3 / 4 : keep - 1;
            }
        }
    }
}
