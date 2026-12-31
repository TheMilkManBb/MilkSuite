using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;

namespace MilkSuiteLog
{
    /// <summary>Self-tests for the Stream Dock: MilkSuiteLog.exe --docktest &lt;dock strip sample&gt; [dock.json out].</summary>
    static class DockTests
    {
        static int fails;
        static void Check(bool ok, string what)
        {
            Console.WriteLine((ok ? "ok:   " : "FAIL: ") + what);
            if (!ok) fails++;
        }

        static byte[] Zip(Dictionary<string, string> files)
        {
            using (var ms = new MemoryStream())
            {
                using (var z = new ZipArchive(ms, ZipArchiveMode.Create, true))
                    foreach (var kv in files)
                        using (var w = new StreamWriter(z.CreateEntry(kv.Key).Open())) w.Write(kv.Value);
                return ms.ToArray();
            }
        }

        // Paints strips (block levels) into one picture, one under another, the way the game stacks them.
        static int[] Paint(List<int[][]> strips, int block, int gapBlocks, out int w, out int h)
        {
            w = 48 * block + 8; h = strips.Count * 4 * block + (strips.Count - 1) * gapBlocks * block + 8;
            var px = Enumerable.Repeat(unchecked((int)0xFF101010), w * h).ToArray();
            var rnd = new Random(3);
            int top = 2;
            foreach (var levels in strips)
            {
                for (int b = 0; b < 192; b++)
                    for (int y = 0; y < block; y++)
                        for (int x = 0; x < block; x++)
                        {
                            var l = levels[b];
                            int r = Math.Min(255, Math.Max(0, l[0] * 85 + rnd.Next(-10, 11))), g = Math.Min(255, Math.Max(0, l[1] * 85 + rnd.Next(-10, 11))), bl = Math.Min(255, Math.Max(0, l[2] * 85 + rnd.Next(-10, 11)));
                            px[(top + (b / 48) * block + y) * w + 3 + (b % 48) * block + x] = unchecked((int)0xFF000000) | (r << 16) | (g << 8) | bl;
                        }
                top += (4 + gapBlocks) * block;
            }
            return px;
        }

        static int[][] Levels(string[] lines)
        {
            var levels = new int[192][];
            for (int row = 0; row < 4; row++)
            {
                var cells = lines[2 + row].Trim().Split(' ');
                for (int col = 0; col < 48; col++) levels[row * 48 + col] = cells[col].Select(ch => ch - '0').ToArray();
            }
            return levels;
        }

        public static int Run(string fixture, string sampleOut)
        {
            // The game's N4 strip, as its test wrote it.
            var lines = File.ReadAllLines(fixture);
            string hex = lines[1].Trim();
            var payload = Enumerable.Range(0, hex.Length / 2).Select(i => Convert.ToByte(hex.Substring(i * 2, 2), 16)).ToArray();
            var dock = Levels(lines);
            var mini = Levels(File.ReadAllLines(Path.Combine(Path.GetDirectoryName(fixture), "strip_sample.txt")));
            foreach (int block in new[] { 3, 4, 5 })
            {
                int w, h;
                var px = Paint(new List<int[][]> { dock }, block, 0, out w, out h);
                var f = MiniStrip.Decode(px, w, h, MiniStrip.DockSync);
                Check(f.Ok && f.Payload.SequenceEqual(payload), "the app reads the game's N4 strip at " + block + "-pixel dots");
                Check(!MiniStrip.Decode(px, w, h).Ok, "and doesn't take it for the mini screen's (" + block + ")");
            }
            {
                int w, h;
                var px = Paint(new List<int[][]> { mini, dock }, 3, 1, out w, out h);
                Check(w <= MiniReader.CornerW && h <= MiniReader.CornerH, "both strips in one corner fit the box the app looks in");
                Check(MiniStrip.Decode(px, w, h).Ok && MiniStrip.Decode(px, w, h, MiniStrip.DockSync).Ok, "with both in one corner, each is read");
                px = Paint(new List<int[][]> { mini, dock }, 5, 1, out w, out h);
                Check(h <= MiniReader.CornerH + 8, "even with 5-pixel dots");
            }

            // Keys the player sets on a button: read the same way as the plugin reads them.
            int keyCases = 0;
            foreach (var line in File.ReadAllLines(Path.Combine(Path.GetDirectoryName(fixture), "key_cases.txt")))
            {
                if (line.StartsWith("#") || !line.Contains("\t")) continue;
                var parts = line.Split('\t');
                string combo, why;
                bool ok = DockKeys.Parse(parts[0], out combo, out why);
                if (parts[1].StartsWith("!")) { if (ok || why.IndexOf(parts[1].Substring(1), StringComparison.OrdinalIgnoreCase) < 0) Check(false, "refuses " + parts[0] + " (" + why + ")"); }
                else if (!ok || combo != parts[1]) Check(false, "reads " + parts[0] + " as " + parts[1] + " (got " + combo + why + ")");
                keyCases++;
            }
            Check(keyCases > 40, "reads all " + keyCases + " key cases as the plugin does");
            Check(DockKeys.Hash("") == "811c9dc5" && DockKeys.Hash("a") == "e40c292c", "picture names are worked out as the plugin does");
            var vk = DockKeys.Keys("Ctrl+Shift+M");
            Check(vk != null && vk.Select(k => k.Vk).SequenceEqual(new byte[] { 0x11, 0x10, 0x4D }), "Ctrl+Shift+M presses Ctrl, Shift, M");
            vk = DockKeys.Keys("Up");
            Check(vk != null && vk.Length == 1 && vk[0].Vk == 0x26 && vk[0].Extended, "arrow keys are pressed as the arrow keys, not the number pad");
            Check(DockLink.ScanCode(0x7C) == 0x64 && DockLink.ScanCode(0x83) == 0x6B && DockLink.ScanCode(0x87) == 0x76, "F13-F24 get their keyboard codes even where Windows doesn't give them");
            Check(DockLink.ScanCode(0x70) == -1, "other keys: Windows' own code");
            Check(DockKeys.Keys("Alt+F4") == null && DockKeys.Keys("Win+R") == null && DockKeys.Keys("junk") == null, "a refused or unknown key presses nothing");
            Check(DockKeys.Keys("Numpad5")[0].Vk == 0x65 && DockKeys.Keys("'")[0].Vk == 0xDE && DockKeys.Keys("F24")[0].Vk == 0x87, "number pad, punctuation, F24");
            vk = DockKeys.Keys("Ctrl+Shift+F13");
            Check(vk != null && vk.Length == 3 && vk[0].Vk == 0x11 && vk[1].Vk == 0x10 && vk[2].Vk == 0x7C, "a MilkSuite page key: Ctrl+Shift+F13, a key no keyboard has");
            vk = DockKeys.Keys("Shift+F16");
            Check(vk != null && vk.Length == 2 && vk[0].Vk == 0x10 && vk[1].Vk == 0x7F, "and Shift+F16");
            vk = DockKeys.Keys("Shift+F17");
            Check(vk != null && vk.Length == 2 && vk[1].Vk == 0x80, "and Shift+F17 (the Consumables page)");

            // What it says.
            var st = new DockState();
            Check(st.Apply(payload), "reading it changes the state");
            Check(!st.Apply(payload), "the same frame again changes nothing");
            Check(st.Copper == 50000 && st.Free == 22 && st.Total == 26, "gold and bag slots");
            Check(st.Level == 20 && st.Xp == 1000 && st.XpMax == 4000 && st.Rested == 2500, "level, XP and rested");
            Check(!st.Mail && st.Durability == 12 && st.Hearth == 0 && st.HearthPlace == "Goldshire", "mail, durability, hearthstone");
            Check(st.Ms == 61 && st.Fps == 60 && st.Friends == 5 && st.Guild == 7 && st.KeysReady, "latency, FPS, online, keys");
            Check(st.SessionSecs == 1 && st.SessionGold == 0 && st.SessionXp == 0, "this session so far");
            var odd = new byte[] { 2, 0, 0, 0, 5, 99, 1, 2, 3 };
            st.Apply(odd);
            Check(st.Copper == 5, "an unknown record ends the reading without harm");
            Check(!st.Apply(new byte[] { 4, 1, 2 }), "a cut-off record is ignored");

            st = new DockState();
            st.Apply(payload);
            st.Apply(new byte[] { 5, 0, 0x0e, 0x10, 0x80, 0x00, 0x75, 0x30, 0, 0, 0x27, 0x10, 6, 0xff, 0xff, 7, 0xff, 1, 1 });
            Check(st.SessionSecs == 3600 && st.SessionGold == 30000 && st.SessionXp == 10000, "a session an hour long");
            Check(st.Hearth == null && st.Durability == null && st.Mail, "no hearthstone, nothing to repair, new mail");
            st.Seen(DateTime.Now);
            var info = DockLink.Info(st, 1200000, true, new DateTime(2026, 12, 30, 12, 0, 0, DateTimeKind.Utc));
            Check((long)info["copper"] == 50000 && (long)info["today"] == 50000 - 1200000, "gold and today's change");
            Check((int)info["sessionSecs"] == 3600 && (long)info["sessionGold"] == 30000 && (long)info["sessionXp"] == 10000, "the session, for gold and XP per hour");
            Check((int)info["level"] == 20 && (long)info["xpLeft"] == 3000 && (long)info["rested"] == 2500, "XP to level and rested");
            Check((bool)info["mail"] && info["hearth"] == null && info["durability"] == null, "mail, hearthstone and durability");
            Check((int)info["ms"] == 61 && (int)info["fps"] == 60 && (int)info["friends"] == 5 && (int)info["guild"] == 7, "latency, FPS and online");
            Check((bool)info["live"] && (bool)info["wow"] && (bool)info["keys"], "live, WoW found, keys ready");
            Check(!info.ContainsKey("page") && !info.ContainsKey("slots"), "no mini screen page, nothing of what's in the bags");
            var none = DockLink.Info(new DockState(), null, false, DateTime.UtcNow);
            Check(!(bool)none["live"] && !(bool)none["wow"] && (long)none["copper"] == -1, "before WoW is seen: nothing known");

            string dir = Path.Combine(Path.GetTempPath(), "docktest-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(dir);
            try
            {
                string file = Path.Combine(dir, "dock.json");
                DockLink.Write(file, info);
                DockLink.Write(file, info);
                Check(File.ReadAllText(file).Contains("\"sessionGold\":30000") && !File.Exists(file + ".tmp"), "dock.json is written whole");

                // Key requests from the plugin.
                string req = Path.Combine(dir, "dock-request.txt");
                string last = null;
                Func<DockKeys.Key[], string> keys = k => k == null ? "none" : string.Join(",", k.Select(x => x.Vk.ToString("X2")));
                Check(DockLink.ReadRequest(req, ref last) == null, "no request file: nothing to do");
                File.WriteAllText(req, "key 1 a1"); Check(keys(DockLink.ReadRequest(req, ref last)) == "11,10,70", "a press of the Hearthstone button: its own key");
                Check(DockLink.ReadRequest(req, ref last) == null, "pressed once, done once");
                File.WriteAllText(req, "key 6 a2"); Check(keys(DockLink.ReadRequest(req, ref last)) == "11,10,75", "Screenshot");
                File.WriteAllText(req, "key 7 a3"); Check(DockLink.ReadRequest(req, ref last) == null, "a key that isn't one of the six is ignored");
                File.WriteAllText(req, "press Shift+M a4"); Check(keys(DockLink.ReadRequest(req, ref last)) == "10,4D", "a button set to the player's own key presses that key");
                File.WriteAllText(req, "press Alt+F4 a5"); Check(DockLink.ReadRequest(req, ref last) == null, "Alt+F4 is refused even if the plugin asks");
                File.WriteAllText(req, "press Win+R a6"); Check(DockLink.ReadRequest(req, ref last) == null, "the Windows key is refused");
                File.WriteAllText(req, "2 a7"); Check(DockLink.ReadRequest(req, ref last) == null, "an old page request is ignored");
                File.WriteAllText(req, "junk"); Check(DockLink.ReadRequest(req, ref last) == null, "junk is ignored");
                Check(DockLink.KeyCombo(1).SequenceEqual(new byte[] { 0x11, 0x10, 0x70 }) && DockLink.KeyCombo(6).Last() == 0x75, "Ctrl+Shift+F1 .. F6");
                Check(Enumerable.Range(1, 6).All(n => !DockLink.KeyCombo(n).Contains((byte)0x12)), "no button ever holds Alt (Alt+F4 closes WoW)");
                Check(DockLink.KeyCombo(0) == null && DockLink.KeyCombo(7) == null, "nothing else is ever pressed");

                // Pictures for the icon buttons.
                using (var icon = new Bitmap(56, 56)) {
                    using (var g = Graphics.FromImage(icon)) g.Clear(Color.SteelBlue);
                    var lit = DockIcons.Draw(icon, "Hearthstone", "Goldshire", true);
                    var dim = DockIcons.Draw(icon, "Hearthstone", "Goldshire", false);
                    var none2 = DockIcons.Draw(null, "Mail", "", true);
                    using (var bmp = new Bitmap(new MemoryStream(lit)))
                        Check(bmp.Width == 144 && bmp.Height == 144, "icon buttons are 144 x 144 pictures");
                    Check(!lit.SequenceEqual(dim), "a waiting button looks dimmed");
                    Check(none2 != null && none2.Length > 100, "without its game icon a button still has a picture");
                    var shines = Enumerable.Range(1, DockIcons.Frames).Select(i => DockIcons.Draw(icon, "Hearthstone", "Goldshire", true, i, false)).ToList();
                    var pressed = DockIcons.Draw(icon, "Hearthstone", "Goldshire", true, 0, true);
                    Check(shines.All(f => !f.SequenceEqual(lit)) && shines.Select(f => Convert.ToBase64String(f)).Distinct().Count() == DockIcons.Frames,
                        "a shine sweeps across the icon: " + DockIcons.Frames + " different frames");
                    Check(!pressed.SequenceEqual(lit), "a pressed look");
                }
                // The frames are written beside each picture, and kept for Game key pictures still in use.
                {
                    string root2 = Path.Combine(Path.GetTempPath(), "msdock-frames-" + Guid.NewGuid().ToString("N"));
                    Directory.CreateDirectory(root2);
                    try
                    {
                        File.WriteAllText(Path.Combine(root2, "dock-want.txt"), "inv_misc_rune_01|Blood Fury|Q\n");
                        DockIcons.WriteAll(root2, st, true);
                        string imgs = Path.Combine(root2, "dock-img");
                        Check(File.Exists(Path.Combine(imgs, "hearth~1.png")) && File.Exists(Path.Combine(imgs, "hearth~" + DockIcons.Frames + ".png")) && File.Exists(Path.Combine(imgs, "hearth~p.png")),
                            "each icon button gets its shine frames and pressed look");
                        int game = Directory.GetFiles(imgs, "g-*").Length;
                        DockIcons.WriteAll(root2, st, true);
                        Check(game == DockIcons.Frames + 2 && Directory.GetFiles(imgs, "g-*").Length == game, "a Game key's frames are kept while it's in use: " + game);
                    }
                    finally { try { Directory.Delete(root2, true); } catch { } }
                }
                // DOCK_PNG_DIR=<folder>: also save a few, to look at.
                string look = Environment.GetEnvironmentVariable("DOCK_PNG_DIR");
                if (!string.IsNullOrEmpty(look))
                    using (var icon = new Bitmap(56, 56))
                    {
                        using (var g = Graphics.FromImage(icon)) { g.Clear(Color.SteelBlue); g.FillEllipse(Brushes.Gold, 10, 10, 36, 36); }
                        File.WriteAllBytes(Path.Combine(look, "hearth.png"), DockIcons.Draw(icon, "Hearthstone", "Goldshire", true));
                        File.WriteAllBytes(Path.Combine(look, "hearth-wait.png"), DockIcons.Draw(icon, "Hearthstone", "14m", false));
                        File.WriteAllBytes(Path.Combine(look, "mail-none.png"), DockIcons.Draw(null, "Mail", "No mail", false));
                        File.WriteAllBytes(Path.Combine(look, "hearth-shine.png"), DockIcons.Draw(icon, "Hearthstone", "Goldshire", true, 3, false));
                        File.WriteAllBytes(Path.Combine(look, "hearth-pressed.png"), DockIcons.Draw(icon, "Hearthstone", "Goldshire", true, 0, true));
                    }
                Check(DockIcons.Url("inv_misc_rune_01") == "https://wow.zamimg.com/images/wow/icons/large/inv_misc_rune_01.jpg", "game icons come from the same place as the mini screen's");
                Check(DockIcons.Url("../x") == null, "an odd icon name is refused");
                var all = DockIcons.Buttons(st, true, DateTime.UtcNow);
                Check(all.ContainsKey("hearth") && all.ContainsKey("mail") && all.ContainsKey("character") && all.ContainsKey("interact")
                    && all.ContainsKey("map") && all.ContainsKey("allbags") && all.ContainsKey("screenshot"), "pictures for every icon button");
                Check(all["mail"].Lit && all["mail"].Sub == "New mail" && !all["hearth"].Lit, "mail lights up; no hearthstone is dimmed");
                var notReady = new DockState(); notReady.Apply(new byte[] { 11, 0 }); notReady.Seen(DateTime.Now);
                var nr = DockIcons.Buttons(notReady, true, DateTime.UtcNow);
                Check(!nr["character"].Lit && nr["character"].Sub == "After combat", "MilkSuite's own keys wait for combat to end");
                Check(nr["character-own"].Lit && nr["map-own"].Lit, "buttons set to the player's own keys don't wait for MilkSuite's");
                Check(nr["hearth-own"].Sub != "After combat", "nor does a Hearthstone on the player's own key");
                var gone = DockIcons.Buttons(new DockState(), false, DateTime.UtcNow);
                Check(!gone["character-own"].Lit && gone["character-own"].Sub == "WoW not seen", "but they do say when WoW isn't there");
                var wants = DockIcons.ReadWants(new[] { "ability_mount_ridinghorse|Mount|Shift+M", "../evil|x|y", "inv_potion_54|Potion|", "bad line" });
                Check(wants.Count == 2 && wants[0].File == "g-" + DockKeys.Hash("ability_mount_ridinghorse|Mount|Shift+M") && wants[0].Face.Sub == "Shift+M", "game key buttons: each its own picture, odd lines refused");
                Check(wants[1].Face.Sub == "Set a key", "a game key with no key yet says so");

                // Installing the plugin.
                string root = Path.Combine(dir, "plugins");
                string name = DockLink.PluginFolder;
                Directory.CreateDirectory(Path.Combine(root, name, "old"));
                string msg = DockLink.Install(Zip(new Dictionary<string, string> { { name + "/manifest.json", "{}" }, { name + "/plugin/index.js", "//" } }), root);
                Check(msg == null && File.Exists(Path.Combine(root, name, "manifest.json")) && !Directory.Exists(Path.Combine(root, name, "old")), "the plugin installs, replacing an older copy");
                msg = DockLink.Install(Zip(new Dictionary<string, string> { { name + "/../evil.txt", "x" }, { name + "/manifest.json", "{}" } }), root);
                Check(msg != null && !File.Exists(Path.Combine(root, "evil.txt")), "a file aiming outside the plugin's folder is refused");
                Check(DockLink.Install(new byte[] { 1, 2, 3 }, root) != null, "a broken plugin file is refused");
                string parts = DockLink.PartsFolder;
                msg = DockLink.Install(Zip(new Dictionary<string, string> { { parts + "/manifest.json", "{}" } }), root, parts);
                Check(msg == null && File.Exists(Path.Combine(root, parts, "manifest.json")) && File.Exists(Path.Combine(root, name, "manifest.json")),
                    "the MilkSuite parts plugin installs beside the main one");
                File.WriteAllText(Path.Combine(dir, "dock-want.txt"), "inv_misc_rune_01|Hearth|Shift+H\n");
                File.WriteAllText(Path.Combine(dir, "dock-want-parts.txt"), "inv_misc_coin_01|GoldTrail|Ctrl+Shift+F19\n");
                Check(DockIcons.WantLines(dir).Count == 2, "the pictures both plugins ask for are drawn");
            }
            finally { try { Directory.Delete(dir, true); } catch { } }

            var bundled = DockLink.PluginBytes();
            Check(bundled != null && bundled.Length > 1000, "the Stream Dock plugin is inside the app");
            var bundledParts = DockLink.PluginBytes(DockLink.PartsFolder);
            Check(bundledParts != null && bundledParts.Length > 1000, "and the MilkSuite parts plugin");
            if (sampleOut != null) DockLink.Write(sampleOut, DockLink.Info(st, 1200000, true, DateTime.UtcNow));

            // Your WoW key bindings, kept by the game at logout, for the Game key button's name and icon.
            string lua = "MilkSuite_DockDB = {\n[\"on\"] = true,\n[\"binds\"] = {\n[\"who\"] = \"Someone\",\n[\"at\"] = 1767100000,\n[\"keys\"] = {\n"
                + "[\"SHIFT-M\"] = { [\"n\"] = \"Swift Brown Horse\", [\"s\"] = 458, },\n"
                + "[\"3\"] = { [\"n\"] = \"Fireball\", [\"i\"] = \"spell_fire_flamebolt\", [\"s\"] = 133, },\n"
                + "[\"CTRL-E\"] = { [\"n\"] = \"Hearthstone\", [\"t\"] = 6948, },\n"
                + "[\"F\"] = { [\"n\"] = \"Pull\", },\n"
                + "[\"ALT-F4\"] = { [\"n\"] = \"Oops\", },\n"
                + "[\"BUTTON3\"] = { [\"n\"] = \"Mouse\", },\n"
                + "[\"M\"] = { [\"n\"] = \"Toggle World Map\", [\"i\"] = \"../../evil\", },\n"
                + "},\n},\n}\n";
            var asked = new List<string>();
            var binds = DockBinds.Read(lua, id => { asked.Add("s" + id); return id == 458 ? "ability_mount_ridinghorse" : null; },
                id => { asked.Add("t" + id); return id == 6948 ? "inv_misc_rune_01" : null; });
            var bk = binds == null ? null : (Dictionary<string, object>)binds["keys"];
            Func<string, string, string> bf = (combo, field) => bk != null && bk.ContainsKey(combo) ? ((Dictionary<string, object>)bk[combo])[field] as string : null;
            Check(bk != null && bf("Shift+M", "label") == "Swift Brown Horse" && bf("Shift+M", "icon") == "ability_mount_ridinghorse", "bindings: a mount, its icon found from its spell");
            Check(bf("3", "icon") == "spell_fire_flamebolt" && !asked.Contains("s133"), "an icon the game named is used as it is");
            Check(bf("Ctrl+E", "label") == "Hearthstone" && bf("Ctrl+E", "icon") == "inv_misc_rune_01", "an item's icon from the item");
            Check(bf("F", "label") == "Pull" && bf("F", "icon") == null, "a macro with no icon number: its name, no icon");
            Check(IconFiles.Name(135041) == "inv_shoulder_10" && IconFiles.Name(134400) == "inv_misc_questionmark" && IconFiles.Name(1) == null,
                "the game's icon numbers turn into icon names");
            var fileBinds = DockBinds.Read("MilkSuite_DockDB = { [\"binds\"] = { [\"keys\"] = { [\"X\"] = { [\"n\"] = \"Sit\", [\"f\"] = 135041, }, "
                + "[\"CTRL-1\"] = { [\"n\"] = \"Claw\", [\"f\"] = 132140, [\"s\"] = 16827, }, }, }, }", id => "wrong_from_spell", null);
            var fk = fileBinds == null ? null : (Dictionary<string, object>)fileBinds["keys"];
            Check(fk != null && fk.ContainsKey("X") && ((Dictionary<string, object>)fk["X"])["icon"] as string == "inv_shoulder_10", "a macro's icon number: its picture");
            Check(fk != null && fk.ContainsKey("Ctrl+1") && ((Dictionary<string, object>)fk["Ctrl+1"])["icon"] as string == "ability_druid_rake", "a pet ability: the icon the game shows, before asking Wowhead");
            Check(!bk.ContainsKey("Alt+F4") && bk.Count == 5, "keys MilkSuite can't press are left out: " + string.Join(", ", bk.Keys));
            Check(bf("M", "icon") == null && bf("M", "label") == "Toggle World Map", "an odd icon name is dropped");
            Check(DockBinds.Read("junk {{", null, null) == null, "an unreadable file: nothing");
            var noBinds = DockBinds.Read("MilkSuite_DockDB = { }", null, null);
            Check(noBinds != null && ((Dictionary<string, object>)noBinds["keys"]).Count == 0, "no bindings kept yet: an empty list, so the app can say so");
            Check(DockBinds.Summary(binds).StartsWith("5 key bindings") && DockBinds.Summary(noBinds).Contains("/reload") && DockBinds.Summary(null).Contains("/reload"),
                "the app's page says how many it read, or how to get them: " + DockBinds.Summary(binds));
            var oddBinds = DockBinds.Read(lua.Replace("[\"F\"] = { [\"n\"] = \"Pull\", },", "[\"F\"] = 5,"), null, null);
            Check(oddBinds != null && ((Dictionary<string, object>)oddBinds["keys"]).Count == 4, "one odd entry is skipped, not the whole list");

            // Several WoW accounts: the newest bindings win, and the page says why when there are none.
            string older = lua.Replace("1767100000", "1767000000").Replace("Swift Brown Horse", "Old Horse");
            string sum;
            var best = DockBinds.Best(new[] { older, "MilkSuite_GoldDB = { }", lua }, null, null, out sum);
            Check(best != null && (string)((Dictionary<string, object>)((Dictionary<string, object>)best["keys"])["Shift+M"])["label"] == "Swift Brown Horse",
                "two accounts: the newest saved bindings are used");
            Check(sum.StartsWith("5 key bindings"), "and counted: " + sum);
            DockBinds.Best(new[] { "MilkSuite_GoldDB = { }" }, null, null, out sum);
            Check(sum.Contains("/milk dock") && sum.Contains("Stream Dock settings"), "no Stream Dock settings saved yet: says to turn the part on: " + sum);
            DockBinds.Best(new[] { "MilkSuite_DockDB = { [\"on\"] = true, }" }, null, null, out sum);
            Check(sum.Contains("hasn't saved your key bindings") && sum.Contains("/reload"), "the part on but nothing saved yet: says /reload: " + sum);
            DockBinds.Best(new[] { "junk {{" }, null, null, out sum);
            Check(sum.Contains("Couldn't read"), "an unreadable file says so: " + sum);
            DockBinds.Best(new string[0], null, null, out sum);
            Check(sum.Contains("wasn't found"), "no saved file at all says so: " + sum);
            DockBinds.Best(new[] { "MilkSuite_DockDB = { [\"binds\"] = { [\"at\"] = 5, [\"keys\"] = { [\"BUTTON4\"] = { [\"n\"] = \"x\", }, }, }, }" }, null, null, out sum);
            Check(sum.Contains("none are on keys"), "bindings saved but none the N4 can press: " + sum);

            Console.WriteLine(fails == 0 ? "ALL GOOD" : fails + " FAILED");
            return fails == 0 ? 0 : 1;
        }
    }
}
