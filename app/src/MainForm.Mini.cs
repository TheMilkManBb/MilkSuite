using System;
using System.IO;
using System.Linq;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    // The mini screen: reads the Mini Screen strip from WoW and shows bags, gold
    // or the minimap on a second monitor.
    public sealed partial class MainForm
    {
        MiniReader miniReader;
        IconCache miniIcons;
        MiniForm miniForm;

        static Screen ScreenNamed(string name)
        {
            var all = Screen.AllScreens;
            return all.FirstOrDefault(s => s.DeviceName == name) ?? all.FirstOrDefault(s => !s.Primary) ?? Screen.PrimaryScreen;
        }

        /// <summary>Starts (or moves) the mini screen on the monitor with this device name.</summary>
        void StartMini(string screenName)
        {
            try
            {
                Directory.CreateDirectory(Embedded.Root);
                if (miniReader == null) miniReader = new MiniReader(Path.Combine(Embedded.Root, "mini-state.json"));
                if (miniIcons == null) { miniIcons = new IconCache(Path.Combine(Embedded.Root, "icon-names.json")); miniIcons.Start(); }
                var screen = ScreenNamed(screenName);
                if (miniForm == null || miniForm.IsDisposed)
                {
                    miniForm = new MiniForm(miniReader, miniIcons, screen);
                    miniForm.GoldFile = NewestSavedData;
                    miniForm.Show();
                }
                else miniForm.MoveTo(screen);
                miniReader.Start();
            }
            catch { }
        }

        string NewestSavedData()
        {
            try
            {
                return watched.Where(w => File.Exists(w.File)).OrderByDescending(w => File.GetLastWriteTimeUtc(w.File)).Select(w => w.File).FirstOrDefault();
            }
            catch { return null; }
        }

        void StopMini()
        {
            try
            {
                if (miniReader != null) miniReader.Stop();
                if (miniForm != null && !miniForm.IsDisposed) miniForm.Close();
                miniForm = null;
            }
            catch { }
        }
    }
}
