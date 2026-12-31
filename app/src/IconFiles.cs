using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>
    /// The game's icons by file number. WoW gives macro, pet and some action bar icons only as a number;
    /// the plugin's pictures need the icon's name. The list (icon-files.txt.gz, "number name" a line) is made
    /// from the game's own file table by dev/dock/make_icon_files.py, and read once when first needed.
    /// </summary>
    static class IconFiles
    {
        static Dictionary<int, string> names;
        static readonly object gate = new object();

        public static string Name(int file)
        {
            if (file <= 0) return null;
            lock (gate) { if (names == null) names = Load(); }
            string n;
            return names.TryGetValue(file, out n) ? n : null;
        }

        static Dictionary<int, string> Load()
        {
            var d = new Dictionary<int, string>();
            try
            {
                using (var s = typeof(IconFiles).Assembly.GetManifestResourceStream("icon-files.txt.gz"))
                {
                    if (s == null) return d;
                    using (var r = new StreamReader(new GZipStream(s, CompressionMode.Decompress), Encoding.ASCII))
                    {
                        string line;
                        while ((line = r.ReadLine()) != null)
                        {
                            int sp = line.IndexOf(' ');
                            int id;
                            if (sp > 0 && int.TryParse(line.Substring(0, sp), out id)) d[id] = line.Substring(sp + 1);
                        }
                    }
                }
            }
            catch { }
            return d;
        }
    }
}
