using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;
using System.Web.Script.Serialization;

namespace MilkSuiteLog
{
    /// <summary>
    /// The link to the MilkSuite Stream Dock plugin (VSDinside / MiraBox N4): the app writes
    /// dock.json (what the game's Stream Dock strip says) and reads dock-request.txt
    /// ("key &lt;n&gt; &lt;id&gt;") when a key button is pressed. What's in the bags is not shared.
    /// </summary>
    static class DockLink
    {
        public const string PluginFolder = "com.milksuite.streamdock.milksuite.sdPlugin";
        public const string Resource = "dock/" + PluginFolder;

        public static Dictionary<string, object> Info(DockState st, long? dayStart, bool wowFound, DateTime nowUtc)
        {
            lock (st.Lock)
            {
                return new Dictionary<string, object>
                {
                    { "live", st.Live }, { "wow", wowFound }, { "keys", st.KeysReady },
                    { "copper", st.Copper }, { "today", dayStart.HasValue && st.Copper >= 0 ? (object)(st.Copper - dayStart.Value) : null },
                    { "sessionSecs", st.SessionSecs }, { "sessionGold", st.SessionGold }, { "sessionXp", st.SessionXp },
                    { "level", st.Level }, { "xp", st.Xp }, { "xpMax", st.XpMax }, { "xpLeft", Math.Max(0, st.XpMax - st.Xp) }, { "rested", st.Rested },
                    { "free", st.Free }, { "total", st.Total }, { "mail", st.Mail },
                    { "hearth", st.Hearth.HasValue ? (object)st.Hearth.Value : null }, { "hearthPlace", st.HearthPlace },
                    { "durability", st.Durability.HasValue ? (object)st.Durability.Value : null },
                    { "ms", st.Ms }, { "fps", st.Fps }, { "friends", st.Friends }, { "guild", st.Guild },
                    { "updated", nowUtc.ToString("o", CultureInfo.InvariantCulture) },
                };
            }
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

        /// <summary>A new key press request ("key &lt;1-6&gt; &lt;id&gt;"), or 0. `last` remembers the request already done.</summary>
        public static int ReadRequest(string path, ref string last)
        {
            try
            {
                if (!File.Exists(path)) return 0;
                string text = File.ReadAllText(path).Trim();
                if (text == last) return 0;
                last = text;
                var parts = text.Split(' ');
                int n;
                if (parts.Length != 3 || parts[0] != "key" || !int.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out n)) return 0;
                return KeyCombo(n) != null ? n : 0;
            }
            catch { return 0; }
        }

        /// <summary>The keys for button n: Ctrl+Shift+F1..F6, as the game part binds them. Null for anything else.
        /// Never Alt: Windows closes the window in front on Alt+F4, even with Ctrl and Shift held too.</summary>
        public static byte[] KeyCombo(int n)
        {
            if (n < 1 || n > 6) return null;
            return new byte[] { 0x11, 0x10, (byte)(0x70 + n - 1) };
        }

        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
        [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);

        /// <summary>Presses button n's keys, only if WoW is the window in front. True if pressed.</summary>
        public static bool Press(int n, IntPtr wow)
        {
            var keys = KeyCombo(n);
            if (keys == null || wow == IntPtr.Zero || GetForegroundWindow() != wow) return false;
            foreach (var k in keys) keybd_event(k, (byte)MapVirtualKey(k, 0), 0, UIntPtr.Zero);
            System.Threading.Thread.Sleep(30);
            for (int i = keys.Length - 1; i >= 0; i--) keybd_event(keys[i], (byte)MapVirtualKey(keys[i], 0), 2, UIntPtr.Zero);
            return true;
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
