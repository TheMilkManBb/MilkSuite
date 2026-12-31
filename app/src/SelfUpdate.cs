using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace MilkSuiteLog
{
    // Updates from the public repo's GitHub releases. Each release carries MilkSuite-<version>.zip and
    // SHA256SUMS.txt (made by .github/workflows/release.yml). Rules: https only, only from that repo's
    // release downloads, the zip must match its published SHA-256, the app inside must be the version the
    // release names, and never an older version than this one. Private copies are never offered it.
    public static class SelfUpdate
    {
        public const string Api = "https://api.github.com/repos/" + Reporter.Repo + "/releases/latest";
        public const string DownloadPrefix = "https://github.com/" + Reporter.Repo + "/releases/download/";
        const long MaxZip = 300L * 1024 * 1024;

        public sealed class Release
        {
            public string Version, Notes, Page, ZipName, ZipUrl, SumsUrl;
        }

        [DataContract] sealed class GhAsset
        {
            [DataMember(Name = "name")] public string Name;
            [DataMember(Name = "browser_download_url")] public string Url;
            [DataMember(Name = "size")] public long Size;
        }
        [DataContract] sealed class GhRelease
        {
            [DataMember(Name = "tag_name")] public string Tag;
            [DataMember(Name = "body")] public string Body;
            [DataMember(Name = "html_url")] public string Page;
            [DataMember(Name = "draft")] public bool Draft;
            [DataMember(Name = "prerelease")] public bool Prerelease;
            [DataMember(Name = "assets")] public List<GhAsset> Assets;
        }

        static HttpWebRequest Request(string url)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            var r = (HttpWebRequest)WebRequest.Create(url);
            r.UserAgent = "MilkSuite-Log/" + MainForm.AppVersion;
            r.Timeout = 20000;
            r.ReadWriteTimeout = 60000;
            r.AllowAutoRedirect = true;
            return r;
        }

        /// <summary>Reads a GitHub "latest release" answer. Null if it isn't a usable release.</summary>
        public static Release Parse(string json)
        {
            GhRelease g;
            using (var ms = new MemoryStream(Encoding.UTF8.GetBytes(json)))
                g = (GhRelease)new DataContractJsonSerializer(typeof(GhRelease)).ReadObject(ms);
            if (g == null || g.Draft || g.Prerelease || g.Tag == null) return null;
            string v = g.Tag.TrimStart('v', 'V');
            if (!Regex.IsMatch(v, @"^\d+\.\d+\.\d+(\.\d+)?$")) return null;   // 2.5.8 or 2.5.8.1
            var assets = g.Assets ?? new List<GhAsset>();
            var zip = assets.FirstOrDefault(a => a.Name == "MilkSuite-" + v + ".zip");
            var sums = assets.FirstOrDefault(a => a.Name == "SHA256SUMS.txt");
            if (zip == null || sums == null || !FromRepo(zip.Url) || !FromRepo(sums.Url) || zip.Size > MaxZip) return null;
            return new Release { Version = v, Notes = (g.Body ?? "").Trim(), Page = g.Page, ZipName = zip.Name, ZipUrl = zip.Url, SumsUrl = sums.Url };
        }

        public static bool FromRepo(string url)
        {
            return url != null && url.StartsWith(DownloadPrefix, StringComparison.Ordinal) && url.IndexOf("..", StringComparison.Ordinal) < 0;
        }

        public const double EveryHours = 3;
        /// <summary>Time to look for a newer app again? Every 3 hours, or if the clock went backwards.</summary>
        public static bool Due(DateTime lastCheck, DateTime now)
        {
            return lastCheck > now || (now - lastCheck).TotalHours >= EveryHours;
        }

        /// <summary>The newest public release if it's newer than this app, else null. Throws if GitHub can't be reached.</summary>
        public static Release Check()
        {
            var r = Request(Api);
            r.Accept = "application/vnd.github+json";
            string json;
            try
            {
                using (var resp = (HttpWebResponse)r.GetResponse())
                using (var sr = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
                    json = sr.ReadToEnd();
            }
            catch (WebException ex) when (ex.Response is HttpWebResponse && ((HttpWebResponse)ex.Response).StatusCode == HttpStatusCode.NotFound)
            {
                return null;   // no releases yet
            }
            var rel = Parse(json);
            return rel != null && Bundle.Newer(rel.Version, MainForm.AppVersion) ? rel : null;
        }

        /// <summary>The SHA-256 the release lists for a file name, or null.</summary>
        public static string SumFor(string sumsText, string name)
        {
            foreach (var line in (sumsText ?? "").Split('\n'))
            {
                var m = Regex.Match(line.Trim(), @"^([0-9a-fA-F]{64})\s+\*?(.+)$");
                if (m.Success && m.Groups[2].Value.Trim() == name) return m.Groups[1].Value.ToLowerInvariant();
            }
            return null;
        }

        public static string Sha256(string file)
        {
            using (var sha = SHA256.Create())
            using (var f = File.OpenRead(file))
                return BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant();
        }

        static void Download(string url, string to, long max)
        {
            var r = Request(url);
            using (var resp = (HttpWebResponse)r.GetResponse())
            {
                if (resp.ResponseUri.Scheme != Uri.UriSchemeHttps) throw new Exception("the download wasn't over a secure connection");
                using (var src = resp.GetResponseStream())
                using (var dst = File.Create(to))
                {
                    var buf = new byte[81920];
                    long total = 0;
                    int n;
                    while ((n = src.Read(buf, 0, buf.Length)) > 0)
                    {
                        total += n;
                        if (total > max) throw new Exception("the download is bigger than expected");
                        dst.Write(buf, 0, n);
                    }
                }
            }
        }

        /// <summary>
        /// Downloads and checks the release, unzips it, and returns the folder with the new MilkSuiteLog.exe.
        /// Throws with a plain message if anything doesn't check out; nothing is changed in that case.
        /// </summary>
        public static string Fetch(Release rel, string tempRoot)
        {
            string dir = Path.Combine(tempRoot, "update-" + rel.Version);
            if (Directory.Exists(dir)) Directory.Delete(dir, true);
            Directory.CreateDirectory(dir);
            string zip = Path.Combine(dir, rel.ZipName), sums = Path.Combine(dir, "SHA256SUMS.txt");
            Download(rel.SumsUrl, sums, 64 * 1024);
            string want = SumFor(File.ReadAllText(sums), rel.ZipName);
            if (want == null) throw new Exception("the release doesn't list a fingerprint for " + rel.ZipName);
            Download(rel.ZipUrl, zip, MaxZip);
            if (Sha256(zip) != want) throw new Exception("the download doesn't match its published fingerprint, so it wasn't used");
            string unz = Path.Combine(dir, "files");
            Updater.SafeExtract(zip, unz);
            string exe = Directory.GetFiles(unz, "MilkSuiteLog.exe", SearchOption.AllDirectories).OrderBy(p => p.Length).FirstOrDefault();
            if (exe == null) throw new Exception("there's no app in the download");
            string v = Bundle.FileVersion(exe);
            if (v != rel.Version) throw new Exception("the app in the download is " + v + ", not " + rel.Version);
            if (!Bundle.Newer(v, MainForm.AppVersion)) throw new Exception("it isn't newer than the one you have");
            if (Installer.IsPrivate(Path.GetDirectoryName(exe))) throw new Exception("the download is marked private");
            return Path.GetDirectoryName(exe);
        }
    }
}
