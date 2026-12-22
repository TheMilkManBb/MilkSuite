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
