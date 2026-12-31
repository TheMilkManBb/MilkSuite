using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace MilkSuiteLog
{
    /// <summary>Self-tests for the mini screen: MilkSuiteLog.exe --striptest &lt;fixture&gt; / --minitest.</summary>
    static class MiniTests
    {
        static int fails;
        static void Check(bool ok, string what)
        {
            Console.WriteLine((ok ? "ok:   " : "FAIL: ") + what);
            if (!ok) fails++;
        }

        // Draws the 48 x 4 blocks of the sample at `block` pixels each, `off` pixels in,
        // with a little colour noise, the way a screen copy might look.
        static int[] Render(int[][] levels, int block, int off, int noise, Random rnd, out int w, out int h)
        {
            w = 48 * block + off + 6; h = 4 * block + off + 6;
            var px = new int[w * h];
            for (int i = 0; i < px.Length; i++) px[i] = unchecked((int)0xFF101010);
            for (int b = 0; b < 192; b++)
            {
                int col = b % 48, row = b / 48;
                for (int y = 0; y < block; y++)
                    for (int x = 0; x < block; x++)
                    {
                        int[] c = new int[3];
                        for (int k = 0; k < 3; k++)
                            c[k] = Math.Max(0, Math.Min(255, levels[b][k] * 85 + (noise > 0 ? rnd.Next(-noise, noise + 1) : 0)));
                        px[(off + row * block + y) * w + off + col * block + x] = unchecked((int)0xFF000000) | (c[0] << 16) | (c[1] << 8) | c[2];
                    }
            }
            return px;
        }

        public static int StripTest(string fixture)
        {
            var lines = File.ReadAllLines(fixture);
            int seq = int.Parse(lines[0].Trim());
            string hex = lines[1].Trim();
            var payload = Enumerable.Range(0, hex.Length / 2).Select(i => Convert.ToByte(hex.Substring(i * 2, 2), 16)).ToArray();
            var levels = new int[192][];
            for (int row = 0; row < 4; row++)
            {
                var cells = lines[2 + row].Trim().Split(' ');
                for (int col = 0; col < 48; col++)
                    levels[row * 48 + col] = cells[col].Select(ch => ch - '0').ToArray();
            }
            var rnd = new Random(7);
            foreach (int block in new[] { 3, 4, 5 })
            {
                int w, h;
                var px = Render(levels, block, 2, 12, rnd, out w, out h);
                var f = MiniStrip.Decode(px, w, h);
                Check(f.Ok && f.Seq == seq && f.Block == block && f.Payload.SequenceEqual(payload),
                    "blocks of " + block + " pixels, 2 pixels in, with noise: decodes the sample");
            }
            {
                int w, h;
                var px = Render(levels, 3, 0, 0, rnd, out w, out h);
                Check(MiniStrip.Decode(px, w, h).Ok, "right at the corner");
                var bad = levels.Select(l => (int[])l.Clone()).ToArray();
                bad[20][0] = (bad[20][0] + 1) % 4;
                px = Render(bad, 3, 2, 0, rnd, out w, out h);
                Check(!MiniStrip.Decode(px, w, h).Ok, "one changed block is refused");
                Check(!MiniStrip.Decode(new int[100 * 20], 100, 20).Ok, "no strip at all: nothing found");
            }
            var recs = MiniStrip.Parse(payload);
            Check(recs.Count == 4, "4 records in the sample");
            if (recs.Count == 4)
            {
                Check(recs[0].Type == 1 && recs[0].Page == 1, "PAGE 1");
                Check(recs[1].Type == 2 && recs[1].Copper == 123456789, "GOLD 123456789");
                Check(recs[2].Type == 3 && recs[2].Bag == 0 && recs[2].Slots == 16, "BAG backpack, 16 slots");
                Check(recs[3].Type == 4 && recs[3].Bag == 0 && recs[3].Slot == 3 && recs[3].ItemId == 2287 && recs[3].Count == 12 && recs[3].Quality == 1, "SLOT 0:3 item 2287 x12");
            }
            Check(MiniStrip.Parse(new byte[] { 4, 0, 3 }).Count == 0, "a cut-off record is ignored");
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }

        static MiniStrip.Record Slot(int bag, int slot, int id, int count, int q) { return new MiniStrip.Record { Type = 4, Bag = bag, Slot = slot, ItemId = id, Count = count, Quality = q }; }
        static MiniStrip.Record Bag(int bag, int slots, int id) { return new MiniStrip.Record { Type = 3, Bag = bag, Slots = slots, ItemId = id }; }

        public static int MiniTest(string fixture)
        {
            var lines = File.ReadAllLines(fixture);
            string hex = lines[1].Trim();
            var payload = Enumerable.Range(0, hex.Length / 2).Select(i => Convert.ToByte(hex.Substring(i * 2, 2), 16)).ToArray();
            var st = new MiniState();
            Check(st.Copper < 0 && st.Slots.Count == 0 && !st.Live, "starts empty, not live");
            Check(st.Apply(MiniStrip.Parse(payload)), "the sample changes the state");
            Check(st.Page == 1 && st.Copper == 123456789, "page and gold");
            Check(st.BagSlots.ContainsKey(0) && st.BagSlots[0] == 16, "the backpack has 16 slots");
            MiniState.SlotItem it;
            Check(st.Slots.TryGetValue("0:3", out it) && it.Id == 2287 && it.Count == 12 && it.Quality == 1, "backpack slot 3: 12 of item 2287");
            Check(!st.Apply(MiniStrip.Parse(payload)), "the same frame again changes nothing");

            st.Apply(new List<MiniStrip.Record> { Slot(0, 10, 4306, 20, 1), Slot(1, 2, 2589, 5, 1) });
            Check(st.Slots.ContainsKey("0:10"), "a slot before its bag is known is kept");
            st.Apply(new List<MiniStrip.Record> { Bag(0, 4, 0) });
            Check(!st.Slots.ContainsKey("0:10") && st.Slots.ContainsKey("0:3"), "a smaller bag drops the slots past its end");
            st.Apply(new List<MiniStrip.Record> { Bag(1, 0, 0) });
            Check(!st.BagSlots.ContainsKey(1) && !st.Slots.ContainsKey("1:2"), "a removed bag goes, with its slots");
            st.Apply(new List<MiniStrip.Record> { Slot(0, 3, 0, 0, 0) });
            Check(!st.Slots.ContainsKey("0:3"), "an empty slot holds nothing");
            st.Apply(new List<MiniStrip.Record> { Slot(0, 3, 2287, 12, 1) });

            var t0 = new DateTime(2026, 12, 29, 12, 0, 0);
            st.Seen(t0);
            Check(st.Live, "a good frame makes it live");
            Check(!st.CheckLive(t0.AddSeconds(4)) && st.Live, "still live after 4 seconds");
            Check(st.CheckLive(t0.AddSeconds(6)) && !st.Live, "not live after 5 seconds without a frame");
            Check(st.Slots.ContainsKey("0:3") && st.LastSeen == t0, "and the last bags and their time are kept");

            string tmp = Path.Combine(Path.GetTempPath(), "mini-state-test-" + Guid.NewGuid().ToString("N") + ".json");
            st.Seen(t0);
            st.Save(tmp);
            var back = MiniState.Load(tmp);
            Check(back.Slots.ContainsKey("0:3") && back.Slots["0:3"].Id == 2287 && back.BagSlots[0] == 4 && back.Copper == 123456789 && back.LastSeen == t0,
                "saved and loaded again");
            Check(!back.Live, "loaded bags are not live");
            File.Delete(tmp);
            Check(MiniState.Load(tmp).Slots.Count == 0, "no saved file: empty");
            File.WriteAllText(tmp, "{ broken");
            Check(MiniState.Load(tmp).Slots.Count == 0, "a broken file: empty, no crash");
            File.Delete(tmp);
            Check(MiniReader.LooksLikeWow("Wow", "GxWindowClass") && MiniReader.LooksLikeWow("WowClassic", "GxWindowClass"), "WoW's game window is found");
            Check(MiniReader.LooksLikeWow("SomethingElse", "GxWindowClass"), "any program with WoW's game window class counts");
            Check(!MiniReader.LooksLikeWow("WowUp", "Chrome_WidgetWin_1") && !MiniReader.LooksLikeWow("WowUp-CF", "Chrome_WidgetWin_1"), "the WowUp addon manager is not WoW");
            Check(!MiniReader.LooksLikeWow("WowVoiceProxy", ""), "WoW's voice helper is not the game");
            Check(!MiniReader.LooksLikeWow("notepad", "Notepad"), "other programs are not WoW");
            Check(MiniReader.LooksLikeWow("Wow", "GxWindowClassD3d") && MiniReader.LooksLikeWow("WowClassic", "GxWindowClassOpenGl"), "older clients' window names count");
            Check(MiniReader.LooksLikeWow("WowForever", "SomeOtherWindow") && MiniReader.LooksLikeWow("Wow-64", ""), "a game named Wow... with its own window name still counts");
            Check(!MiniReader.LooksLikeWow("WowLauncher", "Qt5QWindowIcon"), "a launcher is not the game");
            string json = st.ToJson();
            Check(json.Contains("\"live\":true") && json.Contains("\"0:3\""), "JSON for the page");
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }

        public static int IconTest()
        {
            string tmp = Path.Combine(Path.GetTempPath(), "icon-test-" + Guid.NewGuid().ToString("N") + ".json");
            int calls = 0;
            Func<int, IconCache.Info> fake = id =>
            {
                calls++;
                if (id == 7) throw new Exception("no such item");
                return new IconCache.Info { Icon = "inv_misc_food_18", Name = "Haunch of Meat" };
            };
            var c = new IconCache(tmp, fake);
            int found = 0;
            c.Found += (id, info) => found++;
            Check(c.Get(2287) == null, "an item not looked up yet: nothing");
            c.Get(2287);
            c.RunPending();
            Check(calls == 1, "looked up once, even when asked twice");
            var it = c.Get(2287);
            Check(it != null && it.Icon == "inv_misc_food_18" && it.Name == "Haunch of Meat", "icon and name remembered");
            Check(found == 1, "the page is told");
            c.Get(7); c.RunPending();
            Check(c.Get(7) == null, "one failed lookup: tried again later");
            c.RunPending();
            var none = c.Get(7);
            Check(calls == 3 && none != null && none.Icon == "", "two failures: remembered as no icon");
            c.Get(7); c.RunPending();
            Check(calls == 3, "and not looked up again");
            calls = 0;
            var c2 = new IconCache(tmp, fake);
            Check(c2.Get(2287) != null && c2.Get(2287).Icon == "inv_misc_food_18" && c2.Get(7) != null, "remembered after a restart");
            c2.RunPending();
            Check(calls == 0, "no lookups after a restart");
            File.Delete(tmp);
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }

        public static int GoldTest()
        {
            var now = new DateTime(2026, 12, 29, 15, 0, 0, DateTimeKind.Local);
            long Unix(DateTime d) { return (long)(d.ToUniversalTime() - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; }
            string Ev(DateTime d, long bal) { return "{ " + Unix(d) + ", " + bal + ", 0, \"loot\" },"; }
            string lua = "MilkSuite_GoldDB = {\n [\"chars\"] = {\n"
                + "  [\"Alt-Test Realm\"] = { [\"name\"] = \"Alt\", [\"money\"] = 50, [\"events\"] = { " + Ev(now.AddHours(-1), 50) + " } },\n"
                + "  [\"Milkman-Test Realm\"] = { [\"name\"] = \"Milkman\", [\"money\"] = 9000, [\"events\"] = { "
                + Ev(now.AddDays(-30), 100) + Ev(now.AddDays(-3), 5000) + Ev(now.AddDays(-1), 7000) + Ev(now.AddHours(-2), 9000) + " } },\n"
                + " },\n}\n";
            string tmp = Path.Combine(Path.GetTempPath(), "gold-test-" + Guid.NewGuid().ToString("N") + ".lua");
            File.WriteAllText(tmp, lua);
            var g = MiniGold.Read(tmp, 9000, now);
            Check(g != null && (string)g["name"] == "Milkman", "the character whose gold matches the live gold");
            var pts = g == null ? new List<object[]>() : (List<object[]>)g["points"];
            Check(pts.Count == 4, "the last 7 days, starting from where it stood 7 days ago (" + pts.Count + " points)");
            Check(pts.Count > 0 && Convert.ToInt64(pts[0][1]) == 100 && Convert.ToInt64(pts[0][0]) == Unix(now.AddDays(-7)), "the first point is 7 days ago at the older balance");
            Check(g != null && Convert.ToInt64(g["dayStart"]) == 7000, "today started at 7000");
            g = MiniGold.Read(tmp, 123, now);
            Check(g != null && (string)g["name"] == "Alt", "no match: the character whose saved gold is nearest");
            g = MiniGold.Read(tmp, 9100, now);
            Check(g != null && (string)g["name"] == "Milkman", "gold changed since the last reload: still the right character");
            Check(MiniGold.Read(tmp + ".missing", 1, now) == null, "no file: nothing");
            File.WriteAllText(tmp, "MilkSuite_GoldDB = { broken");
            Check(MiniGold.Read(tmp, 1, now) == null, "a broken file: nothing, no crash");
            File.Delete(tmp);

            // The mini screen as a window: where it opens.
            var screens = new[] { new System.Drawing.Rectangle(0, 0, 1920, 1080), new System.Drawing.Rectangle(1920, 0, 800, 480) };
            var r = MiniForm.WindowPlace(null, screens, screens[1]);
            Check(r.Width == 480 && r.Height == 320 && screens[1].Contains(r), "first time: a small window in the middle of the chosen monitor " + r);
            r = MiniForm.WindowPlace(new[] { 100, 200, 600, 400 }, screens, screens[1]);
            Check(r == new System.Drawing.Rectangle(100, 200, 600, 400), "after that: where and how big it was left");
            r = MiniForm.WindowPlace(new[] { 5000, 200, 600, 400 }, screens, screens[1]);
            Check(screens[1].Contains(r), "left on a monitor that's gone: back on the chosen one");
            r = MiniForm.WindowPlace(new[] { 100, 100, 20, 10 }, screens, screens[1]);
            Check(r.Width == 480, "a size too small to use: the usual size");
            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }
    }
}
