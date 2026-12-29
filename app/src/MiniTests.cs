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
    }
}
