using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Web.Script.Serialization;

namespace MilkSuiteLog
{
    /// <summary>
    /// The link to the MilkSuite Stream Dock plugin (VSDinside / MiraBox N4): the app writes
    /// dock.json (gold, today's change, free bag slots, the page, live or not) and reads
    /// dock-request.txt ("&lt;page&gt; &lt;id&gt;") when a button or knob picks a mini screen page.
    /// What's in the bags is not shared.
    /// </summary>
    static class DockLink
    {
        public const string PluginFolder = "com.milksuite.streamdock.milksuite.sdPlugin";
        public const string Resource = "dock/" + PluginFolder;

        public static Dictionary<string, object> Info(MiniState st, long? dayStart, DateTime nowUtc, bool wowFound = false)
        {
            int free, total;
            st.SlotCounts(out free, out total);
            long copper; bool live; int page;
            lock (st.Lock) { copper = st.Copper; live = st.Live; page = st.Page; }
            return new Dictionary<string, object>
            {
                { "live", live }, { "wow", wowFound }, { "page", page }, { "copper", copper },
                { "today", dayStart.HasValue && copper >= 0 ? (object)(copper - dayStart.Value) : null },
                { "free", free }, { "total", total },
                { "updated", nowUtc.ToString("o", CultureInfo.InvariantCulture) },
            };
        }

        public static void Write(string path, Dictionary<string, object> info)
        {
            try
            {
                string tmp = path + ".tmp";
                File.WriteAllText(tmp, new JavaScriptSerializer().Serialize(info), new UTF8Encoding(false));
                if (File.Exists(path)) File.Replace(tmp, path, null); else File.Move(tmp, path);
            }
            catch { }
        }

        /// <summary>A new page request (1-3), or 0. `last` remembers the request already done.</summary>
        public static int ReadRequest(string path, ref string last)
        {
            try
            {
                if (!File.Exists(path)) return 0;
                string text = File.ReadAllText(path).Trim();
                if (text == last) return 0;
                last = text;
                var parts = text.Split(' ');
                int page;
                if (parts.Length != 2 || !int.TryParse(parts[0], NumberStyles.None, CultureInfo.InvariantCulture, out page)) return 0;
                return page >= 1 && page <= 3 ? page : 0;
            }
            catch { return 0; }
        }

        /// <summary>The plugin's installer file, built into the app (null if this build has none).</summary>
        public static byte[] PluginBytes()
        {
            using (var s = typeof(DockLink).Assembly.GetManifestResourceStream(Resource))
            {
                if (s == null) return null;
                using (var ms = new MemoryStream()) { s.CopyTo(ms); return ms.ToArray(); }
            }
        }

        /// <summary>VSD Craft / Stream Dock's plugins folder.</summary>
        public static string PluginsRoot()
        {
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "HotSpot", "StreamDock", "plugins");
        }

        /// <summary>Unpacks the plugin into the plugins folder, replacing an older copy. Null if it worked, else what went wrong.</summary>
        public static string Install(byte[] zip, string pluginsRoot)
        {
            string target = Path.Combine(pluginsRoot, PluginFolder);
            string fresh = target + ".new";
            try
            {
                if (Directory.Exists(fresh)) Directory.Delete(fresh, true);
                string freshFull = Path.GetFullPath(fresh) + Path.DirectorySeparatorChar;
                using (var z = new ZipArchive(new MemoryStream(zip)))
                {
                    foreach (var e in z.Entries)
                    {
                        string name = e.FullName.Replace('\\', '/');
                        if (!name.StartsWith(PluginFolder + "/")) return "The plugin file isn't right.";
                        string rel = name.Substring(PluginFolder.Length + 1);
                        if (rel.Length == 0) continue;
                        string dest = Path.GetFullPath(Path.Combine(fresh, rel));
                        if (!dest.StartsWith(freshFull, StringComparison.OrdinalIgnoreCase)) return "The plugin file isn't right.";
                        if (name.EndsWith("/")) { Directory.CreateDirectory(dest); continue; }
                        Directory.CreateDirectory(Path.GetDirectoryName(dest));
                        e.ExtractToFile(dest, true);
                    }
                }
                if (!File.Exists(Path.Combine(fresh, "manifest.json"))) return "The plugin file isn't right.";
                if (Directory.Exists(target)) Directory.Delete(target, true);
                Directory.Move(fresh, target);
                return null;
            }
            catch (InvalidDataException) { return "The plugin file isn't right."; }
            catch (Exception ex) { return "Couldn't copy the plugin (" + ex.Message + "). Close VSD Craft and try again."; }
            finally { try { if (Directory.Exists(fresh)) Directory.Delete(fresh, true); } catch { } }
        }
    }
}
