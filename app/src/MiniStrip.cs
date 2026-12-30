using System;
using System.Collections.Generic;

namespace MilkSuiteLog
{
    /// <summary>
    /// Reads the Mini Screen strip that the MilkSuite_MiniScreen addon paints in a
    /// corner of the WoW window: 48 x 4 square blocks, each colour channel one of
    /// 0, 85, 170, 255 (6 bits a block). Blocks 0-3 sync, 4-5 frame counter, 6-7
    /// payload length, 8-189 payload, 190-191 checksum. See the addon's Strip.lua.
    /// </summary>
    static class MiniStrip
    {
        public sealed class Frame { public bool Ok; public int Seq; public byte[] Payload; public int Block; public int X, Y; }
        public sealed class Record { public int Type, Page, Bag, Slot, Slots, ItemId, Count, Quality; public long Copper; }

        public static readonly int[] MiniSync = { 51, 12, 60, 3 };   // Mini Screen's strip
        public static readonly int[] DockSync = { 15, 48, 12, 51 };  // Stream Dock's strip
        public const int Capacity = 136;

        static int Level(int v, out bool clean)
        {
            int l = (v + 42) / 85;
            if (l > 3) l = 3;
            clean = Math.Abs(v - l * 85) <= 32;
            return l;
        }
        static int Value(int argb, out bool clean)
        {
            bool c1, c2, c3;
            int r = Level((argb >> 16) & 255, out c1), g = Level((argb >> 8) & 255, out c2), b = Level(argb & 255, out c3);
            clean = c1 && c2 && c3;
            return r * 16 + g * 4 + b;
        }

        /// <summary>Finds and reads the strip anywhere in these pixels (0xAARRGGBB, row by row).</summary>
        public static Frame Decode(int[] px, int w, int h) { return Decode(px, w, h, MiniSync); }
        public static Frame Decode(int[] px, int w, int h, int[] Sync)
        {
            for (int block = 3; block <= 5; block++)
            {
                int c = block / 2;
                for (int y = 0; y + 4 * block <= h; y++)
                    for (int x = 0; x + 48 * block <= w; x++)
                    {
                        bool match = true;
                        for (int i = 0; i < 4 && match; i++)
                        {
                            bool clean;
                            match = Value(px[(y + c) * w + x + i * block + c], out clean) == Sync[i] && clean;
                        }
                        if (!match) continue;
                        var f = Read(px, w, x, y, block);
                        if (f.Ok) return f;
                    }
            }
            return new Frame { Ok = false, Payload = new byte[0] };
        }

        static Frame Read(int[] px, int w, int x0, int y0, int block)
        {
            int c = block / 2;
            var v = new int[192];
            for (int i = 0; i < 192; i++)
            {
                bool clean;
                v[i] = Value(px[(y0 + (i / 48) * block + c) * w + x0 + (i % 48) * block + c], out clean);
            }
            int seq = v[4] * 64 + v[5], len = v[6] * 64 + v[7];
            var f = new Frame { Seq = seq, Block = block, X = x0, Y = y0, Payload = new byte[0] };
            if (len > Capacity) return f;
            var bytes = new byte[len];
            int bit = 0;
            long sum = 0;
            for (int n = 0; n < len; n++)
            {
                int b = 0;
                for (int k = 0; k < 8; k++, bit++)
                    b = b * 2 + ((v[8 + bit / 6] >> (5 - bit % 6)) & 1);
                bytes[n] = (byte)b;
                sum += b;
            }
            f.Ok = (sum * 7 + len * 13 + seq) % 4096 == v[190] * 64 + v[191];
            f.Payload = bytes;
            return f;
        }

        static int Big(byte[] p, int at, int n) { int x = 0; for (int i = 0; i < n; i++) x = x * 256 + p[at + i]; return x; }

        /// <summary>The records in a payload; stops at anything unknown or cut off.</summary>
        public static List<Record> Parse(byte[] p)
        {
            var list = new List<Record>();
            int i = 0;
            while (i < p.Length)
            {
                int t = p[i];
                int size = t == 1 ? 2 : t == 2 ? 5 : t == 3 ? 6 : t == 4 ? 9 : 0;
                if (size == 0 || i + size > p.Length) break;
                var r = new Record { Type = t };
                if (t == 1) r.Page = p[i + 1];
                else if (t == 2) r.Copper = ((long)p[i + 1] << 24) | ((long)p[i + 2] << 16) | ((long)p[i + 3] << 8) | p[i + 4];
                else if (t == 3) { r.Bag = p[i + 1]; r.Slots = p[i + 2]; r.ItemId = Big(p, i + 3, 3); }
                else { r.Bag = p[i + 1]; r.Slot = p[i + 2]; r.ItemId = Big(p, i + 3, 3); r.Count = Big(p, i + 6, 2); r.Quality = p[i + 8]; }
                list.Add(r);
                i += size;
            }
            return list;
        }
    }
}
