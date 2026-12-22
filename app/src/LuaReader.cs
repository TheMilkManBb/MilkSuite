using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace MilkSuiteLog
{
    /// <summary>A Lua table as WoW writes it in SavedVariables files.</summary>
    public sealed class LuaTable
    {
        public readonly Dictionary<string, object> Named = new Dictionary<string, object>();
        public readonly SortedDictionary<long, object> Indexed = new SortedDictionary<long, object>();

        public object Get(string key) { object v; return Named.TryGetValue(key, out v) ? v : null; }
        public LuaTable Table(string key) { return Get(key) as LuaTable; }
        public string Str(string key) { var v = Get(key); return v == null ? null : (v is double ? Num((double)v) : v.ToString()); }
        public long Long(string key, long def = 0) { var v = Get(key); return v is double ? (long)(double)v : def; }
        public bool Has(string key) { return Named.ContainsKey(key); }

        static string Num(double d) { return d == Math.Floor(d) && Math.Abs(d) < 1e15 ? ((long)d).ToString(CultureInfo.InvariantCulture) : d.ToString(CultureInfo.InvariantCulture); }
    }

    /// <summary>Reads "Name = value" assignments from a SavedVariables file.</summary>
    public sealed class LuaReader
    {
        readonly string s;
        int i;

        LuaReader(string text) { s = text; }

        public static Dictionary<string, object> ReadFile(string text)
        {
            var r = new LuaReader(text);
            var result = new Dictionary<string, object>();
            while (true)
            {
                r.Skip();
                if (r.i >= r.s.Length) break;
                string name = r.Name();
                r.Skip();
                r.Expect('=');
                result[name] = r.Value();
            }
            return result;
        }

        Exception Fail(string what)
        {
            int line = 1;
            for (int k = 0; k < i && k < s.Length; k++) if (s[k] == '\n') line++;
            return new FormatException(what + " (line " + line + ")");
        }

        void Skip()
        {
            while (i < s.Length)
            {
                char c = s[i];
                if (char.IsWhiteSpace(c)) { i++; continue; }
                if (c == '-' && i + 1 < s.Length && s[i + 1] == '-')
                {
                    i += 2;
                    int level;
                    if (i < s.Length && s[i] == '[' && LongBracket(out level))
                    {
                        LongString(level);
                    }
                    else
                    {
                        while (i < s.Length && s[i] != '\n') i++;
                    }
                    continue;
                }
                break;
            }
        }

        void Expect(char c)
        {
            if (i >= s.Length || s[i] != c) throw Fail("expected '" + c + "'");
            i++;
        }

        string Name()
        {
            int start = i;
            while (i < s.Length && (char.IsLetterOrDigit(s[i]) || s[i] == '_')) i++;
            if (i == start) throw Fail("expected a name");
            return s.Substring(start, i - start);
        }

        // At '[': is this "[[" or "[==["? Sets level and moves past it.
        bool LongBracket(out int level)
        {
            level = 0;
            int k = i + 1;
            while (k < s.Length && s[k] == '=') { level++; k++; }
            if (k < s.Length && s[k] == '[') { i = k + 1; return true; }
            return false;
        }

        string LongString(int level)
        {
            if (i < s.Length && s[i] == '\r') i++;
            if (i < s.Length && s[i] == '\n') i++;
            string close = "]" + new string('=', level) + "]";
            int end = s.IndexOf(close, i, StringComparison.Ordinal);
            if (end < 0) throw Fail("unfinished long string");
            string v = s.Substring(i, end - i);
            i = end + close.Length;
            return v;
        }

        object Value()
        {
            Skip();
            if (i >= s.Length) throw Fail("unexpected end of file");
            char c = s[i];
            if (c == '{') return Table();
            if (c == '"' || c == '\'') return QuotedString();
            int level;
            if (c == '[' && LongBracket(out level)) return LongString(level);
            if (c == '-' || c == '.' || char.IsDigit(c)) return Number();
            string word = Name();
            switch (word)
            {
                case "nil": return null;
                case "true": return true;
                case "false": return false;
                case "inf": return double.PositiveInfinity;
                case "nan": return double.NaN;
            }
            throw Fail("unexpected '" + word + "'");
        }

        LuaTable Table()
        {
            Expect('{');
            var t = new LuaTable();
            long next = 1;
            while (true)
            {
                Skip();
                if (i >= s.Length) throw Fail("unfinished table");
                if (s[i] == '}') { i++; return t; }
                if (s[i] == '[' && !(LongBracketAhead()))
                {
                    i++;
                    object key = Value();
                    Skip(); Expect(']'); Skip(); Expect('=');
                    object v = Value();
                    Put(t, key, v);
                }
                else if ((char.IsLetter(s[i]) || s[i] == '_') && NameThenEquals())
                {
                    string key = Name();
                    Skip(); Expect('=');
                    Put(t, key, Value());
                }
                else
                {
                    object v = Value();
                    t.Indexed[next++] = v;
                }
                Skip();
                if (i < s.Length && (s[i] == ',' || s[i] == ';')) i++;
                else if (i >= s.Length) throw Fail("unfinished table");
                else if (s[i] != '}') throw Fail("expected ',' or '}'");
            }
        }

        bool LongBracketAhead()
        {
            int k = i + 1;
            while (k < s.Length && s[k] == '=') k++;
            return k < s.Length && s[k] == '[';
        }

        bool NameThenEquals()
        {
            int k = i;
            while (k < s.Length && (char.IsLetterOrDigit(s[k]) || s[k] == '_')) k++;
            while (k < s.Length && char.IsWhiteSpace(s[k])) k++;
            return k < s.Length && s[k] == '=' && (k + 1 >= s.Length || s[k + 1] != '=');
        }

        static void Put(LuaTable t, object key, object v)
        {
            if (key is double)
            {
                double d = (double)key;
                if (d == Math.Floor(d) && Math.Abs(d) < 9e15) { t.Indexed[(long)d] = v; return; }
                t.Named[d.ToString(CultureInfo.InvariantCulture)] = v;
            }
            else if (key is bool) t.Named[(bool)key ? "true" : "false"] = v;
            else if (key != null) t.Named[key.ToString()] = v;
        }

        string QuotedString()
        {
            char q = s[i++];
            var sb = new StringBuilder();
            while (true)
            {
                if (i >= s.Length) throw Fail("unfinished string");
                char c = s[i++];
                if (c == q) break;
                if (c != '\\') { sb.Append(c); continue; }
                if (i >= s.Length) throw Fail("unfinished string");
                char e = s[i++];
                switch (e)
                {
                    case 'n': sb.Append('\n'); break;
                    case 't': sb.Append('\t'); break;
                    case 'r': sb.Append('\r'); break;
                    case 'a': sb.Append('\a'); break;
                    case 'b': sb.Append('\b'); break;
                    case 'f': sb.Append('\f'); break;
                    case 'v': sb.Append('\v'); break;
                    case '\\': sb.Append('\\'); break;
                    case '"': sb.Append('"'); break;
                    case '\'': sb.Append('\''); break;
                    case '\n': sb.Append('\n'); if (i < s.Length && s[i] == '\r') i++; break;
                    case '\r': sb.Append('\n'); if (i < s.Length && s[i] == '\n') i++; break;
                    default:
                        if (char.IsDigit(e))
                        {
                            int n = e - '0', count = 1;
                            while (count < 3 && i < s.Length && char.IsDigit(s[i])) { n = n * 10 + (s[i++] - '0'); count++; }
                            sb.Append((char)n);
                        }
                        else sb.Append(e);
                        break;
                }
            }
            // WoW writes UTF-8 bytes as \ddd escapes or raw; we read the file as UTF-8, so
            // only fix up strings that came out as escaped bytes.
            return FixBytes(sb.ToString());
        }

        static string FixBytes(string v)
        {
            bool high = false;
            foreach (char c in v) { if (c > 0x7F && c < 0x100) { high = true; continue; } if (c >= 0x100) return v; }
            if (!high) return v;
            var bytes = new byte[v.Length];
            for (int k = 0; k < v.Length; k++) bytes[k] = (byte)v[k];
            try { return new UTF8Encoding(false, true).GetString(bytes); } catch { return v; }
        }

        double Number()
        {
            int start = i;
            if (s[i] == '-') { i++; Skip(); }
            int numStart = i;
            if (i + 1 < s.Length && s[i] == '0' && (s[i + 1] == 'x' || s[i + 1] == 'X'))
            {
                i += 2;
                int hs = i;
                while (i < s.Length && Uri.IsHexDigit(s[i])) i++;
                double hv = (double)long.Parse(s.Substring(hs, i - hs), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
                return s[start] == '-' ? -hv : hv;
            }
            if (i + 2 < s.Length && string.CompareOrdinal(s, i, "inf", 0, 3) == 0) { i += 3; return s[start] == '-' ? double.NegativeInfinity : double.PositiveInfinity; }
            while (i < s.Length && (char.IsDigit(s[i]) || s[i] == '.' || s[i] == 'e' || s[i] == 'E' ||
                   ((s[i] == '+' || s[i] == '-') && (s[i - 1] == 'e' || s[i - 1] == 'E')))) i++;
            double v;
            if (!double.TryParse(s.Substring(numStart, i - numStart), NumberStyles.Float, CultureInfo.InvariantCulture, out v))
                throw Fail("bad number");
            return s[start] == '-' ? -v : v;
        }
    }
}
