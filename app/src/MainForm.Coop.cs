using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace MilkSuiteLog
{
    // Playing together, between the page and CoopNet: hosting, joining, and passing the game's lines on.
    public sealed partial class MainForm
    {
        CoopNet coop;
        bool coopRouter;

        void OnUi(Action a)
        {
            try { if (IsHandleCreated && !IsDisposed) BeginInvoke(a); } catch { }
        }

        CoopNet NewCoop()
        {
            CoopLeave();
            var n = new CoopNet();
            n.Line += (from, text) => OnUi(() => { if (coop == n) WebPost("coopLine", new Dictionary<string, object> { { "from", from }, { "text", text } }); });
            n.Roster += roster => OnUi(() => { if (coop == n) WebPost("coopRoster", new Dictionary<string, object> { { "roster", roster } }); });
            n.Gone += id => OnUi(() => { if (coop == n) WebPost("coopGone", new Dictionary<string, object> { { "id", id } }); });
            n.Note += what => OnUi(() => { if (coop == n) WebPost("coopNote", new Dictionary<string, object> { { "text", what } }); });
            coop = n;
            return n;
        }

        void CoopHost(string name)
        {
            var n = NewCoop();
            try { n.Host(name); }
            catch (Exception ex)
            {
                coop = null; n.Dispose();
                WebPost("coop", new Dictionary<string, object> { { "state", "off" }, { "error", "Couldn't start hosting: " + ex.Message + ". Is another copy of the app already hosting?" } });
                return;
            }
            var lan = CoopNet.LocalAddresses();
            WebPost("coop", new Dictionary<string, object> { { "state", "hosting" }, { "id", "h" }, { "lan", lan }, { "port", CoopNet.Port }, { "roster", n.RosterText() } });
        }

        // Only when the host clicks "Let friends elsewhere join": ask the router to let friends in from
        // outside, and find the address they should type. Never done by itself.
        void CoopOutside()
        {
            var n = coop;
            if (n == null || !n.Hosting) return;
            Task.Run(() =>
            {
                string problem;
                string outside = CoopNet.OpenRouterPort(CoopNet.Port, out problem);
                bool opened = outside != null;
                if (outside == null) outside = InternetAddress();
                OnUi(() =>
                {
                    if (coop != n) { if (opened) CoopNet.CloseRouterPort(CoopNet.Port); return; }
                    coopRouter = opened;
                    WebPost("coopAddress", new Dictionary<string, object> { { "internet", outside }, { "router", opened }, { "problem", problem } });
                });
            });
        }

        static string InternetAddress()
        {
            try
            {
                using (var http = new HttpClient { Timeout = TimeSpan.FromSeconds(6) })
                {
                    string ip = http.GetStringAsync("https://api.ipify.org").Result.Trim();
                    return System.Net.IPAddress.TryParse(ip, out _) ? ip : null;
                }
            }
            catch { return null; }
        }

        void CoopJoin(string address, string name)
        {
            var n = NewCoop();
            WebPost("coop", new Dictionary<string, object> { { "state", "joining" } });
            Task.Run(() =>
            {
                string problem = n.Join(address, name);
                OnUi(() =>
                {
                    if (coop != n) { n.Dispose(); return; }
                    if (problem != null)
                    {
                        coop = null; n.Dispose();
                        WebPost("coop", new Dictionary<string, object> { { "state", "off" }, { "error", problem } });
                        return;
                    }
                    WebPost("coop", new Dictionary<string, object> { { "state", "joined" }, { "id", n.MyId }, { "host", n.HostName }, { "roster", n.RosterText() } });
                });
            });
        }

        void CoopSend(string to, string text)
        {
            if (coop != null && to != null && text != null) coop.Send(to, text);
        }

        void CoopLeave()
        {
            var n = coop;
            coop = null;
            if (n != null) n.Dispose();
            if (coopRouter) { coopRouter = false; ThreadPool.QueueUserWorkItem(_ => CoopNet.CloseRouterPort(CoopNet.Port)); }
        }
    }
}
