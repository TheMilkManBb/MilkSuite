using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>
    /// "Save my Finder list": the item names Finder has collected, read from every watched
    /// account's saved data and written to a plain text file (item number, kind, name: nothing
    /// else from the saved file, so no character names or other data). That file can be built
    /// into Finder as its starter list, so new players don't wait for the list to fill.
    /// </summary>
    public static class FinderShare
    {
        public const string Header = "MilkSuite Finder list 1";

        public sealed class Item { public long Id; public long Kind; public string Name; }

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

        /// <summary>A name as one safe line: no tabs, line breaks or control characters.</summary>
        public static string Clean(string s)
        {
            if (string.IsNullOrEmpty(s)) return null;
            var sb = new StringBuilder();
            foreach (char c in s) if (!char.IsControl(c)) sb.Append(c);
            string r = sb.ToString().Replace("]==]", "] ==]").Trim();
            if (r.Length > 100) r = r.Substring(0, 100).Trim();
            return r.Length > 0 ? r : null;
        }

        /// <summary>Finder's items in one saved-data file's text.</summary>
        public static List<Item> FromSavedText(string text)
        {
            var list = new List<Item>();
            var vars = LuaReader.ReadFile(text);
            object f;
            if (!vars.TryGetValue("MilkSuite_FinderDB", out f) || !(f is LuaTable)) return list;
            var names = ((LuaTable)f).Table("names");
            var kinds = ((LuaTable)f).Table("kinds");
            if (names == null) return list;
            var kindOf = new Dictionary<long, long>();
            if (kinds != null) foreach (var kv in Entries(kinds)) if (kv.Value is double) kindOf[kv.Key] = (long)(double)kv.Value;
            foreach (var kv in Entries(names))
            {
                string n = Clean(kv.Value as string);
                if (n == null || kv.Key <= 0 || kv.Key > 10000000) continue;
                long k;
                list.Add(new Item { Id = kv.Key, Name = n, Kind = kindOf.TryGetValue(kv.Key, out k) ? k : 15 });
            }
            return list;
        }

        /// <summary>Every item from these saved files, one per item number (the first name found wins).</summary>
        public static List<Item> Collect(IEnumerable<string> files, out List<string> errors)
        {
            errors = new List<string>();
            var byId = new Dictionary<long, Item>();
            foreach (var file in files.Where(x => x != null).Distinct(StringComparer.OrdinalIgnoreCase))
            {
                if (!File.Exists(file)) continue;
                try
                {
                    foreach (var it in FromSavedText(File.ReadAllText(file)))
                        if (!byId.ContainsKey(it.Id)) byId[it.Id] = it;
                }
                catch (Exception ex) { errors.Add("Couldn't read " + Path.GetFileName(file) + ": " + ex.Message); }
            }
            return byId.Values.OrderBy(x => x.Id).ToList();
        }

        public static string Build(List<Item> items, string appVersion)
        {
            var sb = new StringBuilder();
            sb.Append(Header).Append('\n');
            sb.Append("# ").Append(items.Count.ToString(CultureInfo.InvariantCulture)).Append(" items, saved by MilkSuite Log ").Append(appVersion)
              .Append(" on ").Append(DateTime.Now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)).Append('\n');
            sb.Append("# item number, kind, name\n");
            foreach (var it in items)
                sb.Append(it.Id.ToString(CultureInfo.InvariantCulture)).Append('\t')
                  .Append(it.Kind.ToString(CultureInfo.InvariantCulture)).Append('\t').Append(it.Name).Append('\n');
            return sb.ToString();
        }
    }
}
