using System.Collections.Generic;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;

namespace MilkSuiteLog
{
    [DataContract]
    public sealed class Settings
    {
        [DataMember] public List<string> ExtraFolders = new List<string>();
        [DataMember] public bool NotifyErrors = true;
        [DataMember] public bool ToldAboutTray;
        [DataMember] public int Filter;
        [DataMember] public string SkippedAddon;   // bundled addon version the user said no to
        [DataMember] public List<string> OfferedMemeCopy = new List<string>();
        [DataMember] public List<string> OfferedOldRemove = new List<string>();   // sets of old addons already offered for removal
        [DataMember] public List<string> SharedRecipes = new List<string>();   // recipe lines already shared on GitHub
        [DataMember] public List<string> SkippedParts = new List<string>();    // MilkSuite parts unticked on the Parts page
        [DataMember] public bool ClassicLook;                                  // the plain window instead of the themed one
        [DataMember] public string GamesName, GamesRealm;
        [DataMember] public System.DateTime LastAppCheck;                             // last look at GitHub for a newer app
        [DataMember] public string SkippedAppVersion;                          // app version the user said "Skip" to                      // the name on arcade scores set in the app (null: the last character played)
        [DataMember] public bool MiniOn;                                       // the mini screen is showing (and starts with the app)
        [DataMember] public string MiniScreen;                                 // its monitor's device name
        [DataMember] public float[] MiniMap;
        [DataMember] public string MiniShow;                                   // "window": a window to move and size; else it fills the monitor
        [DataMember] public int[] MiniPlace;                                   // the window's place and size, as left
        [DataMember] public string MiniBags;                                   // "one": one bag at a time; else all together
        [DataMember] public int MiniEvery;                                     // one bag at a time: next bag by itself every so many seconds (0: only on a click)
        [DataMember] public bool DockOn;                                       // share gold, free slots and the page with the Stream Dock plugin                                   // where the minimap is in the WoW window (parts of it), null = usual place

        public static Settings Load(string file)
        {
            try
            {
                if (File.Exists(file))
                    using (var fs = File.OpenRead(file))
                    {
                        var s = (Settings)new DataContractJsonSerializer(typeof(Settings)).ReadObject(fs);
                        if (s.ExtraFolders == null) s.ExtraFolders = new List<string>();
                        if (s.OfferedMemeCopy == null) s.OfferedMemeCopy = new List<string>();
                        if (s.OfferedOldRemove == null) s.OfferedOldRemove = new List<string>();
                        if (s.SharedRecipes == null) s.SharedRecipes = new List<string>();
                        if (s.SkippedParts == null) s.SkippedParts = new List<string>();
                        return s;
                    }
            }
            catch { }
            return new Settings();
        }

        public void Save(string file)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(file));
                using (var fs = File.Create(file))
                    new DataContractJsonSerializer(typeof(Settings)).WriteObject(fs, this);
            }
            catch { }
        }
    }
}
