using System;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>What the game's Stream Dock strip says: gold, bag space, XP, this session, mail,
    /// hearthstone, durability, latency/FPS, friends/guild online, and whether its keys are set.</summary>
    sealed class DockState
    {
        public long Copper = -1, Xp, XpMax, Rested, SessionGold, SessionXp;
        public int Free, Total, Level, SessionSecs, Ms, Fps, Friends, Guild;
        public int? Hearth, Durability;    // seconds left / lowest %; null = no hearthstone / nothing to repair
        public string HearthPlace = "";
        public bool Mail, KeysReady, Live;
        public DateTime LastSeen;
        public readonly object Lock = new object();
        public const double LiveSeconds = 5;

        static long U(byte[] b, int i, int n) { long v = 0; for (int k = 0; k < n; k++) v = v * 256 + b[i + k]; return v; }

        /// <summary>Reads one frame's records; true if anything changed. A cut-off or unknown record ends the reading.</summary>
        public bool Apply(byte[] b)
        {
            lock (Lock)
            {
                string before = Key();
                int i = 0;
                while (i < b.Length)
                {
                    int t = b[i], need = t == 1 ? 2 : t == 2 ? 5 : t == 3 ? 5 : t == 4 ? 14 : t == 5 ? 12 : t == 6 ? 3 : t == 7 ? 2 : t == 8 ? 4 : t == 9 ? 3 : t == 11 ? 2 : t == 10 ? 3 : 0;
                    if (need == 0 || i + need > b.Length) break;
                    if (t == 10) { need = 3 + b[i + 2]; if (i + need > b.Length) break; }
                    switch (t)
                    {
                        case 1: Mail = (b[i + 1] & 1) != 0; break;
                        case 2: Copper = U(b, i + 1, 4); break;
                        case 3: Free = (int)U(b, i + 1, 2); Total = (int)U(b, i + 3, 2); break;
                        case 4: Level = b[i + 1]; Xp = U(b, i + 2, 4); XpMax = U(b, i + 6, 4); Rested = U(b, i + 10, 4); break;
                        case 5: SessionSecs = (int)U(b, i + 1, 3); SessionGold = U(b, i + 4, 4) - 2147483648L; SessionXp = U(b, i + 8, 4); break;
                        case 6: { int s = (int)U(b, i + 1, 2); Hearth = s == 65535 ? (int?)null : s; } break;
                        case 7: Durability = b[i + 1] == 255 ? (int?)null : b[i + 1]; break;
                        case 8: Ms = (int)U(b, i + 1, 2); Fps = b[i + 3]; break;
                        case 9: Friends = b[i + 1]; Guild = b[i + 2]; break;
                        case 10: if (b[i + 1] == 1) HearthPlace = Encoding.UTF8.GetString(b, i + 3, b[i + 2]); break;
                        case 11: KeysReady = b[i + 1] != 0; break;
                    }
                    i += need;
                }
                return Key() != before;
            }
        }

        string Key()
        {
            return string.Join("|", Copper, Xp, XpMax, Rested, SessionGold, SessionXp, Free, Total, Level, SessionSecs, Ms, Fps, Friends, Guild,
                Hearth, Durability, HearthPlace, Mail, KeysReady);
        }

        public void Seen(DateTime now) { lock (Lock) { LastSeen = now; Live = true; } }
        public bool CheckLive(DateTime now)
        {
            lock (Lock)
            {
                if (Live && (now - LastSeen).TotalSeconds > LiveSeconds) { Live = false; return true; }
                return false;
            }
        }
    }
}
