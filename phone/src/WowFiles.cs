using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

namespace MilkSuitePhone
{
    /// <summary>Finds MilkSuite's saved data (for the gold graph) next to the WoW that's running.</summary>
    static class WowFiles
    {
        /// <summary>The newest WTF\Account\*\SavedVariables\MilkSuite.lua in WoW's folder or the one above, or null.</summary>
        public static string Newest(string wowExe)
        {
            try
            {
                if (string.IsNullOrEmpty(wowExe)) return null;
                string dir = Path.GetDirectoryName(wowExe);
                var roots = new[] { dir, Path.GetDirectoryName(dir) }.Where(d => d != null && Directory.Exists(Path.Combine(d, "WTF", "Account")));
                return roots.SelectMany(r => Directory.GetDirectories(Path.Combine(r, "WTF", "Account")))
                    .Select(a => Path.Combine(a, "SavedVariables", "MilkSuite.lua")).Where(File.Exists)
                    .OrderByDescending(File.GetLastWriteTimeUtc).FirstOrDefault();
            }
            catch { return null; }
        }

        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
        [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int flags, StringBuilder name, ref int size);

        /// <summary>The program behind a window, or null.</summary>
        public static string ExeOf(IntPtr window)
        {
            try
            {
                if (window == IntPtr.Zero) return null;
                uint pid; GetWindowThreadProcessId(window, out pid);
                IntPtr h = OpenProcess(0x1000, false, pid);   // PROCESS_QUERY_LIMITED_INFORMATION
                if (h == IntPtr.Zero) return null;
                try { var sb = new StringBuilder(1024); int n = sb.Capacity; return QueryFullProcessImageName(h, 0, sb, ref n) ? sb.ToString() : null; }
                finally { CloseHandle(h); }
            }
            catch { return null; }
        }
    }
}
