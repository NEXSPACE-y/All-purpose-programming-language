# Phase 3 Batch 3-25: ext/gettext runtime core (C# 5.0 zero-dependency GNU .mo parser)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpGettextCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace AllPhp.GettextCore
{
    public static class GettextOps
    {
        private sealed class MoCatalog
        {
            public long Length;
            public long LastWriteUtcTicks;
            public string Charset = "UTF-8";
            public int NPlurals = 2;
            public string PluralExpr = "n!=1";
            public Dictionary<string, byte[]> SingularMap = new Dictionary<string, byte[]>(StringComparer.Ordinal);
            public Dictionary<string, List<byte[]>> PluralMap = new Dictionary<string, List<byte[]>>(StringComparer.Ordinal);
        }

        private static readonly object _cacheLock = new object();
        private static readonly Dictionary<string, MoCatalog> _catalogCache =
            new Dictionary<string, MoCatalog>(StringComparer.OrdinalIgnoreCase);

        public static string ResolveMoPath(string baseDir, string locale, string categoryName, string domain)
        {
            if (string.IsNullOrEmpty(baseDir) || string.IsNullOrEmpty(locale) ||
                string.IsNullOrEmpty(categoryName) || string.IsNullOrEmpty(domain))
            {
                return null;
            }
            if (!Directory.Exists(baseDir))
            {
                return null;
            }

            List<string> candidates = new List<string>();
            AddUnique(candidates, locale);

            int atIdx = locale.IndexOf('@');
            string noMod = (atIdx > 0) ? locale.Substring(0, atIdx) : locale;
            AddUnique(candidates, noMod);

            int dotIdx = noMod.IndexOf('.');
            string noCs = (dotIdx > 0) ? noMod.Substring(0, dotIdx) : noMod;
            AddUnique(candidates, noCs);

            int underIdx = noCs.IndexOf('_');
            if (underIdx > 0)
            {
                AddUnique(candidates, noCs.Substring(0, underIdx));
            }

            // On Windows/all-php, test locales like de_DE may map to de or en_US etc.;
            // also check sibling locale dirs whose prefix before '.' matches noCs
            for (int i = 0; i < candidates.Count; i++)
            {
                string cand = candidates[i];
                string p = Path.Combine(Path.Combine(Path.Combine(baseDir, cand), categoryName), domain + ".mo");
                if (File.Exists(p))
                {
                    return p;
                }
            }

            try
            {
                string[] subDirs = Directory.GetDirectories(baseDir);
                for (int i = 0; i < subDirs.Length; i++)
                {
                    string dName = Path.GetFileName(subDirs[i]);
                    if (string.Equals(dName, noCs, StringComparison.OrdinalIgnoreCase) ||
                        dName.StartsWith(noCs + ".", StringComparison.OrdinalIgnoreCase))
                    {
                        string p = Path.Combine(Path.Combine(subDirs[i], categoryName), domain + ".mo");
                        if (File.Exists(p))
                        {
                            return p;
                        }
                    }
                }
            }
            catch
            {
            }
            return null;
        }

        private static void AddUnique(List<string> list, string item)
        {
            if (string.IsNullOrEmpty(item)) return;
            for (int i = 0; i < list.Count; i++)
            {
                if (string.Equals(list[i], item, StringComparison.Ordinal)) return;
            }
            list.Add(item);
        }

        public static byte[] LookupSingular(string moPath, byte[] msgid)
        {
            MoCatalog cat = GetOrLoadCatalog(moPath);
            if (cat == null || msgid == null || msgid.Length == 0) return null;
            string key = BytesToHexKey(msgid);
            byte[] val;
            if (cat.SingularMap.TryGetValue(key, out val))
            {
                return val;
            }
            return null;
        }

        public static byte[] LookupPlural(string moPath, byte[] singular, byte[] plural, long count)
        {
            MoCatalog cat = GetOrLoadCatalog(moPath);
            if (cat == null || singular == null || plural == null) return null;
            byte[] combo = new byte[singular.Length + 1 + plural.Length];
            Buffer.BlockCopy(singular, 0, combo, 0, singular.Length);
            combo[singular.Length] = 0;
            Buffer.BlockCopy(plural, 0, combo, singular.Length + 1, plural.Length);
            string key = BytesToHexKey(combo);
            List<byte[]> forms;
            if (cat.PluralMap.TryGetValue(key, out forms) && forms.Count > 0)
            {
                int idx = EvalPluralIndex(cat, count);
                if (idx < 0 || idx >= forms.Count) idx = 0;
                return forms[idx];
            }
            return null;
        }

        private static int EvalPluralIndex(MoCatalog cat, long n)
        {
            string expr = cat.PluralExpr ?? "n!=1";
            string norm = expr.Replace(" ", "").ToLowerInvariant();
            if (norm == "0") return 0;
            if (norm == "n>1") return (n > 1) ? 1 : 0;
            if (norm == "n!=1" || norm == "(n!=1)" || norm == "n==1?0:1" || norm == "(n==1?0:1)")
            {
                return (n != 1) ? 1 : 0;
            }
            if (norm == "(n>1)") return (n > 1) ? 1 : 0;
            return (n != 1) ? 1 : 0;
        }

        private static MoCatalog GetOrLoadCatalog(string moPath)
        {
            if (string.IsNullOrEmpty(moPath) || !File.Exists(moPath)) return null;
            FileInfo fi = new FileInfo(moPath);
            long len = fi.Length;
            long ticks = fi.LastWriteTimeUtc.Ticks;

            lock (_cacheLock)
            {
                MoCatalog cached;
                if (_catalogCache.TryGetValue(moPath, out cached) &&
                    cached.Length == len && cached.LastWriteUtcTicks == ticks)
                {
                    return cached;
                }
            }

            MoCatalog parsed = ParseMoFile(moPath, len, ticks);
            if (parsed != null)
            {
                lock (_cacheLock)
                {
                    _catalogCache[moPath] = parsed;
                }
            }
            return parsed;
        }

        private static MoCatalog ParseMoFile(string moPath, long len, long ticks)
        {
            try
            {
                byte[] data = File.ReadAllBytes(moPath);
                if (data.Length < 28) return null;

                bool be = false;
                uint magicLE = ReadU32(data, 0, false);
                if (magicLE == 0x950412DEU) be = false;
                else if (magicLE == 0xDE120495U) be = true;
                else return null;

                uint numStrings = ReadU32(data, 8, be);
                uint origTabOff = ReadU32(data, 12, be);
                uint transTabOff = ReadU32(data, 16, be);

                if (numStrings > 1000000U) return null;
                if ((long)origTabOff + (long)numStrings * 8L > data.Length) return null;
                if ((long)transTabOff + (long)numStrings * 8L > data.Length) return null;

                MoCatalog cat = new MoCatalog();
                cat.Length = len;
                cat.LastWriteUtcTicks = ticks;

                for (uint i = 0; i < numStrings; i++)
                {
                    uint oLen = ReadU32(data, (int)(origTabOff + i * 8U), be);
                    uint oOff = ReadU32(data, (int)(origTabOff + i * 8U + 4U), be);
                    uint tLen = ReadU32(data, (int)(transTabOff + i * 8U), be);
                    uint tOff = ReadU32(data, (int)(transTabOff + i * 8U + 4U), be);

                    if ((long)oOff + (long)oLen > data.Length || (long)tOff + (long)tLen > data.Length)
                    {
                        continue;
                    }

                    byte[] origBytes = new byte[(int)oLen];
                    if (oLen > 0) Buffer.BlockCopy(data, (int)oOff, origBytes, 0, (int)oLen);
                    byte[] transBytes = new byte[(int)tLen];
                    if (tLen > 0) Buffer.BlockCopy(data, (int)tOff, transBytes, 0, (int)tLen);

                    if (oLen == 0)
                    {
                        ParseHeaderMetadata(cat, transBytes);
                        continue;
                    }

                    int nulIdx = Array.IndexOf(origBytes, (byte)0);
                    if (nulIdx < 0)
                    {
                        string k = BytesToHexKey(origBytes);
                        cat.SingularMap[k] = transBytes;
                    }
                    else
                    {
                        string kFull = BytesToHexKey(origBytes);
                        List<byte[]> forms = SplitNullBytes(transBytes);
                        cat.PluralMap[kFull] = forms;

                        byte[] singOnly = new byte[nulIdx];
                        if (nulIdx > 0) Buffer.BlockCopy(origBytes, 0, singOnly, 0, nulIdx);
                        if (forms.Count > 0)
                        {
                            cat.SingularMap[BytesToHexKey(singOnly)] = forms[0];
                        }
                    }
                }

                return cat;
            }
            catch
            {
                return null;
            }
        }

        private static void ParseHeaderMetadata(MoCatalog cat, byte[] hdrBytes)
        {
            string hdr = Encoding.UTF8.GetString(hdrBytes);
            string[] lines = hdr.Split(new char[] { '\n' });
            for (int i = 0; i < lines.Length; i++)
            {
                string line = lines[i].Trim();
                if (line.StartsWith("Content-Type:", StringComparison.OrdinalIgnoreCase))
                {
                    int csIdx = line.IndexOf("charset=", StringComparison.OrdinalIgnoreCase);
                    if (csIdx >= 0)
                    {
                        cat.Charset = line.Substring(csIdx + 8).Trim().TrimEnd(';');
                    }
                }
                else if (line.StartsWith("Plural-Forms:", StringComparison.OrdinalIgnoreCase))
                {
                    string body = line.Substring(13);
                    string[] parts = body.Split(new char[] { ';' });
                    for (int pi = 0; pi < parts.Length; pi++)
                    {
                        string p = parts[pi].Trim();
                        if (p.StartsWith("nplurals=", StringComparison.OrdinalIgnoreCase))
                        {
                            int np;
                            if (int.TryParse(p.Substring(9).Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out np) && np > 0)
                            {
                                cat.NPlurals = np;
                            }
                        }
                        else if (p.StartsWith("plural=", StringComparison.OrdinalIgnoreCase))
                        {
                            cat.PluralExpr = p.Substring(7).Trim();
                        }
                    }
                }
            }
        }

        private static List<byte[]> SplitNullBytes(byte[] src)
        {
            List<byte[]> res = new List<byte[]>();
            int start = 0;
            for (int i = 0; i <= src.Length; i++)
            {
                if (i == src.Length || src[i] == 0)
                {
                    int segLen = i - start;
                    byte[] seg = new byte[segLen];
                    if (segLen > 0) Buffer.BlockCopy(src, start, seg, 0, segLen);
                    res.Add(seg);
                    start = i + 1;
                }
            }
            return res;
        }

        private static string BytesToHexKey(byte[] b)
        {
            char[] c = new char[b.Length * 2];
            const string hex = "0123456789ABCDEF";
            for (int i = 0; i < b.Length; i++)
            {
                c[i * 2] = hex[(b[i] >> 4) & 0xF];
                c[i * 2 + 1] = hex[b[i] & 0xF];
            }
            return new string(c);
        }

        private static uint ReadU32(byte[] b, int off, bool be)
        {
            if (be)
            {
                return ((uint)b[off] << 24) | ((uint)b[off + 1] << 16) | ((uint)b[off + 2] << 8) | (uint)b[off + 3];
            }
            return (uint)b[off] | ((uint)b[off + 1] << 8) | ((uint)b[off + 2] << 16) | ((uint)b[off + 3] << 24);
        }
    }
}
'@

if (-not ('AllPhp.GettextCore.GettextOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'gettext' $script:ALLPhpGettextCsCode
}
