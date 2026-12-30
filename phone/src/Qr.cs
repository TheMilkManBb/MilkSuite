using System;
using System.Collections.Generic;
using System.Text;

namespace MilkSuitePhone
{
    /// <summary>
    /// A small QR code maker for the phone link: byte mode, error correction level M, versions 1 to 10
    /// (up to 213 bytes). Follows the QR standard (ISO/IEC 18004): data and Reed-Solomon codewords in
    /// blocks, finder, timing and alignment patterns, format and version bits, the best of the 8 masks.
    /// </summary>
    static class Qr
    {
        // Level M, versions 1..10: total codewords, EC codewords per block, blocks.
        static readonly int[] Total = { 0, 26, 44, 70, 100, 134, 172, 196, 242, 292, 346 };
        static readonly int[] EcPerBlock = { 0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26 };
        static readonly int[] Blocks = { 0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5 };
        static readonly int[][] Align = {
            null, new int[0], new[] { 6, 18 }, new[] { 6, 22 }, new[] { 6, 26 }, new[] { 6, 30 }, new[] { 6, 34 },
            new[] { 6, 22, 38 }, new[] { 6, 24, 42 }, new[] { 6, 26, 46 }, new[] { 6, 28, 50 } };

        /// <summary>The modules (true = dark), size x size, without the quiet zone.</summary>
        public static bool[,] Encode(string text)
        {
            byte[] data = Encoding.UTF8.GetBytes(text);
            int ver = 0;
            for (int v = 1; v <= 10; v++)
            {
                int cap = (Total[v] - EcPerBlock[v] * Blocks[v]) * 8;
                int need = 4 + (v < 10 ? 8 : 16) + data.Length * 8;
                if (need <= cap) { ver = v; break; }
            }
            if (ver == 0) throw new ArgumentException("too long for a QR code here");
            int dataCw = Total[ver] - EcPerBlock[ver] * Blocks[ver];

            // Bits: mode 0100, length, data, terminator, pad to bytes, pad bytes.
            var bits = new List<bool>();
            Action<int, int> put = (val, n) => { for (int i = n - 1; i >= 0; i--) bits.Add(((val >> i) & 1) != 0); };
            put(4, 4); put(data.Length, ver < 10 ? 8 : 16);
            foreach (byte b in data) put(b, 8);
            put(0, Math.Min(4, dataCw * 8 - bits.Count));
            while (bits.Count % 8 != 0) bits.Add(false);
            var cw = new List<byte>();
            for (int i = 0; i < bits.Count; i += 8) { int x = 0; for (int k = 0; k < 8; k++) x = x * 2 + (bits[i + k] ? 1 : 0); cw.Add((byte)x); }
            for (int p = 0; cw.Count < dataCw; p++) cw.Add(p % 2 == 0 ? (byte)0xEC : (byte)0x11);

            // Blocks: the short ones first, then those one codeword longer.
            int nb = Blocks[ver], ec = EcPerBlock[ver], shortLen = dataCw / nb, longCount = dataCw % nb;
            var gen = Generator(ec);
            var dataBlocks = new List<byte[]>(); var ecBlocks = new List<byte[]>();
            int pos = 0;
            for (int b = 0; b < nb; b++)
            {
                int len = shortLen + (b >= nb - longCount ? 1 : 0);
                var blk = cw.GetRange(pos, len).ToArray(); pos += len;
                dataBlocks.Add(blk); ecBlocks.Add(Remainder(blk, gen));
            }
            var all = new List<byte>();
            for (int i = 0; i <= shortLen; i++) foreach (var blk in dataBlocks) if (i < blk.Length) all.Add(blk[i]);
            for (int i = 0; i < ec; i++) foreach (var blk in ecBlocks) all.Add(blk[i]);

            int size = ver * 4 + 17;
            var m = new bool[size, size]; var fn = new bool[size, size];
            Action<int, int, bool> set = (x, y, d) => { m[y, x] = d; fn[y, x] = true; };
            // Finders with separators.
            foreach (var c in new[] { new[] { 3, 3 }, new[] { size - 4, 3 }, new[] { 3, size - 4 } })
                for (int dy = -4; dy <= 4; dy++) for (int dx = -4; dx <= 4; dx++)
                {
                    int x = c[0] + dx, y = c[1] + dy;
                    if (x < 0 || y < 0 || x >= size || y >= size) continue;
                    int d = Math.Max(Math.Abs(dx), Math.Abs(dy));
                    set(x, y, d != 2 && d != 4);
                }
            // Timing.
            for (int i = 0; i < size; i++) { if (!fn[6, i]) set(i, 6, i % 2 == 0); if (!fn[i, 6]) set(6, i, i % 2 == 0); }
            // Alignment.
            var al = Align[ver];
            for (int i = 0; i < al.Length; i++) for (int j = 0; j < al.Length; j++)
            {
                if ((i == 0 && j == 0) || (i == 0 && j == al.Length - 1) || (i == al.Length - 1 && j == 0)) continue;
                for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++)
                    set(al[i] + dx, al[j] + dy, Math.Max(Math.Abs(dx), Math.Abs(dy)) != 1);
            }
            // Reserve format areas (written later) and the dark module.
            Format(m, fn, size, 0, true);
            if (ver >= 7) Version(m, fn, size, ver);

            // Data, in the zigzag.
            int bit = 0;
            for (int right = size - 1; right >= 1; right -= 2)
            {
                if (right == 6) right = 5;
                for (int vert = 0; vert < size; vert++)
                    for (int j = 0; j < 2; j++)
                    {
                        int x = right - j;
                        bool up = ((right + 1) & 2) == 0;
                        int y = up ? size - 1 - vert : vert;
                        if (fn[y, x]) continue;
                        if (bit < all.Count * 8) m[y, x] = ((all[bit >> 3] >> (7 - (bit & 7))) & 1) != 0;
                        bit++;
                    }
            }

            // The mask with the lowest penalty.
            int best = 0; long bestScore = long.MaxValue;
            for (int mask = 0; mask < 8; mask++)
            {
                var t = (bool[,])m.Clone();
                ApplyMask(t, fn, size, mask);
                Format(t, fn, size, mask, false);
                long s = Penalty(t, size);
                if (s < bestScore) { bestScore = s; best = mask; }
            }
            ApplyMask(m, fn, size, best);
            Format(m, fn, size, best, false);
            return m;
        }

        static bool MaskBit(int mask, int x, int y)
        {
            switch (mask)
            {
                case 0: return (x + y) % 2 == 0;
                case 1: return y % 2 == 0;
                case 2: return x % 3 == 0;
                case 3: return (x + y) % 3 == 0;
                case 4: return (x / 3 + y / 2) % 2 == 0;
                case 5: return x * y % 2 + x * y % 3 == 0;
                case 6: return (x * y % 2 + x * y % 3) % 2 == 0;
                default: return ((x + y) % 2 + x * y % 3) % 2 == 0;
            }
        }
        static void ApplyMask(bool[,] m, bool[,] fn, int size, int mask)
        {
            for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) if (!fn[y, x] && MaskBit(mask, x, y)) m[y, x] = !m[y, x];
        }

        static void Format(bool[,] m, bool[,] fn, int size, int mask, bool reserve)
        {
            int data = (0 << 3) | mask;   // level M = 00
            int rem = data;
            for (int i = 0; i < 10; i++) rem = (rem << 1) ^ (((rem >> 9) & 1) * 0x537);
            int bits = ((data << 10) | rem) ^ 0x5412;
            Func<int, bool> b = i => ((bits >> i) & 1) != 0;
            Action<int, int, bool> set = (x, y, d) => { m[y, x] = d; if (reserve) fn[y, x] = true; };
            for (int i = 0; i <= 5; i++) set(8, i, b(i));
            set(8, 7, b(6)); set(8, 8, b(7)); set(7, 8, b(8));
            for (int i = 9; i < 15; i++) set(14 - i, 8, b(i));
            for (int i = 0; i < 8; i++) set(size - 1 - i, 8, b(i));
            for (int i = 8; i < 15; i++) set(8, size - 15 + i, b(i));
            set(8, size - 8, true);
        }

        static void Version(bool[,] m, bool[,] fn, int size, int ver)
        {
            int rem = ver;
            for (int i = 0; i < 12; i++) rem = (rem << 1) ^ (((rem >> 11) & 1) * 0x1F25);
            int bits = (ver << 12) | rem;
            for (int i = 0; i < 18; i++)
            {
                bool d = ((bits >> i) & 1) != 0;
                int a = size - 11 + i % 3, c = i / 3;
                m[c, a] = d; fn[c, a] = true;
                m[a, c] = d; fn[a, c] = true;
            }
        }

        static long Penalty(bool[,] m, int size)
        {
            long s = 0;
            for (int pass = 0; pass < 2; pass++)
                for (int i = 0; i < size; i++)
                {
                    int run = 1;
                    for (int j = 1; j < size; j++)
                    {
                        bool a = pass == 0 ? m[i, j] : m[j, i], p = pass == 0 ? m[i, j - 1] : m[j - 1, i];
                        if (a == p) { run++; if (run == 5) s += 3; else if (run > 5) s++; } else run = 1;
                    }
                    // finder-like 1011101 with 4 light on a side
                    for (int j = 0; j + 10 < size; j++)
                    {
                        Func<int, bool> g = k => pass == 0 ? m[i, j + k] : m[j + k, i];
                        bool core = g(0) && !g(1) && g(2) && g(3) && g(4) && !g(5) && g(6);
                        bool core2 = g(4) && !g(5) && g(6) && g(7) && g(8) && !g(9) && g(10);
                        if (core && !g(7) && !g(8) && !g(9) && !g(10)) s += 40;
                        if (core2 && !g(0) && !g(1) && !g(2) && !g(3)) s += 40;
                    }
                }
            for (int y = 0; y + 1 < size; y++) for (int x = 0; x + 1 < size; x++)
                if (m[y, x] == m[y, x + 1] && m[y, x] == m[y + 1, x] && m[y, x] == m[y + 1, x + 1]) s += 3;
            int dark = 0; foreach (bool d in m) if (d) dark++;
            int total = size * size;
            s += (Math.Abs(dark * 20 - total * 10) + total - 1) / total * 10;
            return s;
        }

        // Reed-Solomon over GF(256), polynomial 0x11D.
        static byte Mul(byte a, byte b)
        {
            int r = 0, x = a, y = b;
            while (y != 0) { if ((y & 1) != 0) r ^= x; x <<= 1; if ((x & 0x100) != 0) x ^= 0x11D; y >>= 1; }
            return (byte)r;
        }
        static byte[] Generator(int degree)
        {
            var g = new byte[degree]; g[degree - 1] = 1;
            byte root = 1;
            for (int i = 0; i < degree; i++)
            {
                for (int j = 0; j < degree; j++) { g[j] = Mul(g[j], root); if (j + 1 < degree) g[j] ^= g[j + 1]; }
                root = Mul(root, 2);
            }
            return g;
        }
        static byte[] Remainder(byte[] data, byte[] gen)
        {
            var r = new byte[gen.Length];
            foreach (byte b in data)
            {
                byte f = (byte)(b ^ r[0]);
                Array.Copy(r, 1, r, 0, r.Length - 1); r[r.Length - 1] = 0;
                for (int i = 0; i < r.Length; i++) r[i] ^= Mul(gen[i], f);
            }
            return r;
        }

        /// <summary>The code as a picture, with a 4-module quiet zone.</summary>
        public static System.Drawing.Bitmap Picture(string text, int scale)
        {
            var m = Encode(text);
            int n = m.GetLength(0), side = (n + 8) * scale;
            var bmp = new System.Drawing.Bitmap(side, side);
            using (var g = System.Drawing.Graphics.FromImage(bmp))
            {
                g.Clear(System.Drawing.Color.White);
                for (int y = 0; y < n; y++) for (int x = 0; x < n; x++)
                    if (m[y, x]) g.FillRectangle(System.Drawing.Brushes.Black, (x + 4) * scale, (y + 4) * scale, scale, scale);
            }
            return bmp;
        }
    }
}
