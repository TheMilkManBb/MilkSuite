using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Web.Script.Serialization;

namespace MilkSuitePhone
{
    /// <summary>The private code and port (kept so a phone's bookmark keeps working), in %LocalAppData%\MilkSuite Phone.</summary>
    sealed class PhoneSettings
    {
        public string Code = "";
        public int Port = 47853;

        public static string Folder { get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MilkSuite Phone"); } }
        static string FilePath { get { return Path.Combine(Folder, "phone.json"); } }

        public static PhoneSettings Load()
        {
            var s = new PhoneSettings();
            try
            {
                var d = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(FilePath));
                if (d.ContainsKey("code") && d["code"] is string && ((string)d["code"]).Length >= 16) s.Code = (string)d["code"];
                if (d.ContainsKey("port") && d["port"] is int && (int)d["port"] > 1024 && (int)d["port"] < 65000) s.Port = (int)d["port"];
            }
            catch { }
            if (s.Code.Length < 16 || !s.Code.All(char.IsLetterOrDigit)) { s.Code = PhoneServer.NewCode(); s.Save(); }
            return s;
        }

        public void Save()
        {
            try
            {
                Directory.CreateDirectory(Folder);
                File.WriteAllText(FilePath, new JavaScriptSerializer().Serialize(new Dictionary<string, object> { { "code", Code }, { "port", Port } }), new UTF8Encoding(false));
            }
            catch { }
        }

        /// <summary>This PC's IPv4 address on the home network (the network with a gateway), or null.</summary>
        public static string LanAddress()
        {
            try
            {
                var best = NetworkInterface.GetAllNetworkInterfaces()
                    .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
                    .Select(n => new { n, p = n.GetIPProperties() })
                    .OrderByDescending(x => x.p.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork))
                    .ThenBy(x => x.n.Description.IndexOf("virtual", StringComparison.OrdinalIgnoreCase) >= 0 ? 1 : 0)
                    .SelectMany(x => x.p.UnicastAddresses.Select(a => a.Address))
                    .FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork && !a.ToString().StartsWith("169.254."));
                return best == null ? null : best.ToString();
            }
            catch { return null; }
        }
    }
}
