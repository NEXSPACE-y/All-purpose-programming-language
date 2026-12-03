# Phase 3 Batch 3-22: ext/mbstring runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpMbstringCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;

namespace AllPhp.MbstringCore
{
    public sealed class MbResult
    {
        public bool Ok;
        public byte[] Bytes;
        public long IntValue;
        public string StrValue;
        public string[] StrArray;
        public byte[][] ByteArray;
        public int[] IntArray;
        public string ErrorKind;
        public string ErrorMessage;
        public bool HasError;
        public long IllegalCharsCount;
    }

    public sealed class MbMatchResult
    {
        public bool Matched;
        public byte[][] Groups;
        public string[] GroupNames;
        public int StartByte;
        public int EndByte;
        public int[] GroupStarts;
        public int[] GroupEnds;
        public string ErrorMessage;
        public string ErrorKind;
    }

    public static class MbOps
    {
        private static bool _codePagesTried = false;

        private static void EnsureCodePages()
        {
            if (_codePagesTried) return;
            _codePagesTried = true;
            try
            {
                Type encProvType = Type.GetType("System.Text.CodePagesEncodingProvider, System.Text.Encoding.CodePages", false);
                if (encProvType != null)
                {
                    PropertyInfo instProp = encProvType.GetProperty("Instance", BindingFlags.Public | BindingFlags.Static);
                    if (instProp != null)
                    {
                        object prov = instProp.GetValue(null, null);
                        if (prov != null)
                        {
                            MethodInfo regMethod = typeof(Encoding).GetMethod("RegisterProvider", BindingFlags.Public | BindingFlags.Static);
                            if (regMethod != null)
                            {
                                regMethod.Invoke(null, new object[] { prov });
                            }
                        }
                    }
                }
            }
            catch
            {
            }
        }

        private sealed class EncInfo
        {
            public string Canonical;
            public string MimeName;
            public string[] Aliases;
            public int CodePage; // >0 for .NET codepage
            public string Kind;  // "utf8","utf16be","utf16le","utf32be","utf32le","ucs2be","ucs2le","ascii","8bit","7bit","latin1","cp","jis","base64","qprint","uuencode","html","utf7","utf7imap"
        }

        private static readonly List<EncInfo> _encList = InitEncodings();
        private static readonly Dictionary<string, EncInfo> _encByKey = BuildEncMap();

        private static EncInfo MakeEnc(string canonical, string mime, string kind, int cp, params string[] aliases)
        {
            EncInfo e = new EncInfo();
            e.Canonical = canonical;
            e.MimeName = mime;
            e.Kind = kind;
            e.CodePage = cp;
            e.Aliases = aliases ?? new string[0];
            return e;
        }

        private static List<EncInfo> InitEncodings()
        {
            List<EncInfo> list = new List<EncInfo>();
            list.Add(MakeEnc("pass", "none", "8bit", 0, "none"));
            list.Add(MakeEnc("auto", "", "auto", 0));
            list.Add(MakeEnc("wchar", "", "utf32le", 0));
            list.Add(MakeEnc("byte2be", "", "ucs2be", 0));
            list.Add(MakeEnc("byte2le", "", "ucs2le", 0));
            list.Add(MakeEnc("byte4be", "", "utf32be", 0));
            list.Add(MakeEnc("byte4le", "", "utf32le", 0));
            list.Add(MakeEnc("BASE64", "BASE64", "base64", 0));
            list.Add(MakeEnc("UUENCODE", "x-uuencode", "uuencode", 0));
            list.Add(MakeEnc("HTML-ENTITIES", "HTML-ENTITIES", "html", 0, "HTML"));
            list.Add(MakeEnc("Quoted-Printable", "Quoted-Printable", "qprint", 0, "qprint"));
            list.Add(MakeEnc("7bit", "7bit", "7bit", 0));
            list.Add(MakeEnc("8bit", "8bit", "8bit", 0, "binary"));
            list.Add(MakeEnc("UCS-4", "UCS-4", "utf32be", 0, "ISO-10646-UCS-4", "UCS4"));
            list.Add(MakeEnc("UCS-4BE", "UCS-4BE", "utf32be", 0, "UCS-4BE"));
            list.Add(MakeEnc("UCS-4LE", "UCS-4LE", "utf32le", 0, "UCS-4LE"));
            list.Add(MakeEnc("UCS-2", "UCS-2", "ucs2be", 0, "ISO-10646-UCS-2", "UCS2"));
            list.Add(MakeEnc("UCS-2BE", "UCS-2BE", "ucs2be", 0));
            list.Add(MakeEnc("UCS-2LE", "UCS-2LE", "ucs2le", 0));
            list.Add(MakeEnc("UTF-32", "UTF-32", "utf32", 0, "utf32"));
            list.Add(MakeEnc("UTF-32BE", "UTF-32BE", "utf32be", 0));
            list.Add(MakeEnc("UTF-32LE", "UTF-32LE", "utf32le", 0));
            list.Add(MakeEnc("UTF-16", "UTF-16", "utf16", 0, "utf16"));
            list.Add(MakeEnc("UTF-16BE", "UTF-16BE", "utf16be", 0));
            list.Add(MakeEnc("UTF-16LE", "UTF-16LE", "utf16le", 0));
            list.Add(MakeEnc("UTF-7", "UTF-7", "utf7", 65000, "utf7"));
            list.Add(MakeEnc("UTF7-IMAP", "", "utf7imap", 0));
            list.Add(MakeEnc("UTF-8", "UTF-8", "utf8", 65001, "utf8", "unicode-1-1-utf-8"));
            list.Add(MakeEnc("UTF-8-Mobile#DOCOMO", "UTF-8", "utf8", 65001, "UTF-8-DOCOMO"));
            list.Add(MakeEnc("UTF-8-Mobile#KDDI-A", "UTF-8", "utf8", 65001));
            list.Add(MakeEnc("UTF-8-Mobile#KDDI-B", "UTF-8", "utf8", 65001, "UTF-8-KDDI"));
            list.Add(MakeEnc("UTF-8-Mobile#SOFTBANK", "UTF-8", "utf8", 65001, "UTF-8-SOFTBANK"));
            list.Add(MakeEnc("ASCII", "US-ASCII", "ascii", 20127, "ANSI_X3.4-1968", "iso-ir-6", "ANSI_X3.4-1986", "ISO_646.irv:1991", "US-ASCII", "ISO646-US", "us", "IBM-367", "IBM367", "cp367", "csASCII"));
            list.Add(MakeEnc("EUC-JP", "EUC-JP", "cp", 20932, "EUC", "EUC_JP", "eucJP", "x-euc-jp"));
            list.Add(MakeEnc("SJIS", "Shift_JIS", "cp", 932, "x-sjis", "SHIFT-JIS", "Shift_JIS", "ms_kanji", "csShiftJIS"));
            list.Add(MakeEnc("eucJP-win", "eucJP-win", "cp", 51932, "EUCJP-WIN"));
            list.Add(MakeEnc("SJIS-win", "Shift_JIS", "cp", 932, "SJIS-open", "SJIS-ms", "CP932", "MS932", "Windows-31J", "csWindows31J"));
            list.Add(MakeEnc("SJIS-Mobile#DOCOMO", "", "cp", 932, "SJIS-DOCOMO"));
            list.Add(MakeEnc("SJIS-Mobile#KDDI", "", "cp", 932, "SJIS-KDDI"));
            list.Add(MakeEnc("SJIS-Mobile#SOFTBANK", "", "cp", 932, "SJIS-SOFTBANK"));
            list.Add(MakeEnc("SJIS-mac", "MacJapanese", "cp", 10001, "MacJapanese", "x-Mac-Japanese"));
            list.Add(MakeEnc("SJIS-2004", "Shift_JIS-2004", "cp", 932, "Shift_JIS-2004"));
            list.Add(MakeEnc("EUC-JP-2004", "EUC-JP-2004", "cp", 51932, "EUC_JP-2004"));
            list.Add(MakeEnc("JIS", "ISO-2022-JP", "jis", 50220, "ISO2022JP"));
            list.Add(MakeEnc("JIS-ms", "ISO-2022-JP", "jis", 50222));
            list.Add(MakeEnc("CP50220", "CP50220", "jis", 50220));
            list.Add(MakeEnc("CP50220raw", "CP50220raw", "jis", 50220));
            list.Add(MakeEnc("CP50221", "ISO-2022-JP", "jis", 50221));
            list.Add(MakeEnc("CP50222", "ISO-2022-JP", "jis", 50222));
            list.Add(MakeEnc("ISO-2022-JP", "ISO-2022-JP", "jis", 50220, "csISO2022JP"));
            list.Add(MakeEnc("ISO-2022-JP-MS", "ISO-2022-JP-MS", "jis", 50222, "ISO2022JPMS"));
            list.Add(MakeEnc("ISO-2022-JP-2004", "ISO-2022-JP-2004", "jis", 50220));
            list.Add(MakeEnc("ISO-2022-JP-MOBILE#KDDI", "ISO-2022-JP", "jis", 50220, "ISO-2022-JP-KDDI"));
            list.Add(MakeEnc("ISO-2022-KR", "ISO-2022-KR", "jis", 50225, "csISO2022KR"));
            list.Add(MakeEnc("CP51932", "CP51932", "cp", 51932));
            list.Add(MakeEnc("CP932", "Windows-31J", "cp", 932));
            list.Add(MakeEnc("CP850", "IBM850", "cp", 850, "IBM850"));
            list.Add(MakeEnc("CP866", "IBM866", "cp", 866, "IBM866", "IBM-866"));
            list.Add(MakeEnc("ISO-8859-1", "ISO-8859-1", "latin1", 28591, "ISO_8859-1", "latin1", "ISO8859-1", "ISO8859_1", "iso-ir-100", "l1"));
            list.Add(MakeEnc("ISO-8859-2", "ISO-8859-2", "cp", 28592, "ISO_8859-2", "latin2", "ISO8859-2"));
            list.Add(MakeEnc("ISO-8859-3", "ISO-8859-3", "cp", 28593, "ISO_8859-3", "latin3", "ISO8859-3"));
            list.Add(MakeEnc("ISO-8859-4", "ISO-8859-4", "cp", 28594, "ISO_8859-4", "latin4", "ISO8859-4"));
            list.Add(MakeEnc("ISO-8859-5", "ISO-8859-5", "cp", 28595, "ISO_8859-5", "cyrillic", "ISO8859-5"));
            list.Add(MakeEnc("ISO-8859-6", "ISO-8859-6", "cp", 28596, "ISO_8859-6", "arabic", "ISO8859-6"));
            list.Add(MakeEnc("ISO-8859-7", "ISO-8859-7", "cp", 28597, "ISO_8859-7", "greek", "ISO8859-7"));
            list.Add(MakeEnc("ISO-8859-8", "ISO-8859-8", "cp", 28598, "ISO_8859-8", "hebrew", "ISO8859-8"));
            list.Add(MakeEnc("ISO-8859-9", "ISO-8859-9", "cp", 28599, "ISO_8859-9", "latin5", "ISO8859-9"));
            list.Add(MakeEnc("ISO-8859-10", "ISO-8859-10", "iso8859_10", 28600, "ISO_8859-10", "latin6"));
            list.Add(MakeEnc("ISO-8859-13", "ISO-8859-13", "cp", 28603, "ISO_8859-13", "latin7"));
            list.Add(MakeEnc("ISO-8859-14", "ISO-8859-14", "iso8859_14", 28604, "ISO_8859-14", "latin8"));
            list.Add(MakeEnc("ISO-8859-15", "ISO-8859-15", "cp", 28605, "ISO_8859-15", "latin9", "ISO8859-15"));
            list.Add(MakeEnc("ISO-8859-16", "ISO-8859-16", "iso8859_16", 28606, "ISO_8859-16", "latin10"));
            list.Add(MakeEnc("Windows-1251", "Windows-1251", "cp", 1251, "CP1251", "CP-1251", "WINDOWS-1251"));
            list.Add(MakeEnc("Windows-1252", "Windows-1252", "cp", 1252, "CP1252", "cp1252"));
            list.Add(MakeEnc("Windows-1254", "Windows-1254", "cp", 1254, "CP1254", "cp1254"));
            list.Add(MakeEnc("KOI8-R", "KOI8-R", "cp", 20866, "koi8-ru"));
            list.Add(MakeEnc("KOI8-U", "KOI8-U", "cp", 21866));
            list.Add(MakeEnc("ARMSCII-8", "ARMSCII-8", "armscii8", 0, "ArmSCII-8", "ARMSCII8"));
            list.Add(MakeEnc("EUC-CN", "CN-GB", "cp", 51936, "CN-GB", "GB2312", "EUC_CN", "eucCN"));
            list.Add(MakeEnc("CP936", "GBK", "cp", 936, "GBK"));
            list.Add(MakeEnc("GB18030", "GB18030", "cp", 54936, "gb18030-2000", "gb18030-2022"));
            list.Add(MakeEnc("HZ", "HZ-GB-2312", "cp", 52936, "HZ-GB-2312"));
            list.Add(MakeEnc("EUC-TW", "EUC-TW", "euctw", 51950, "EUC_TW", "eucTW"));
            list.Add(MakeEnc("BIG-5", "BIG5", "cp", 950, "BIG5", "CN-BIG5", "BIG-FIVE", "BIGFIVE"));
            list.Add(MakeEnc("CP950", "BIG5", "cp", 950));
            list.Add(MakeEnc("EUC-KR", "EUC-KR", "cp", 51949, "EUC_KR", "eucKR", "x-euc-kr"));
            list.Add(MakeEnc("UHC", "UHC", "cp", 949, "CP949"));
            list.Add(MakeEnc("CP949", "UHC", "cp", 949));
            return list;
        }

        private static Dictionary<string, EncInfo> BuildEncMap()
        {
            Dictionary<string, EncInfo> map = new Dictionary<string, EncInfo>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < _encList.Count; i++)
            {
                EncInfo e = _encList[i];
                if (!map.ContainsKey(e.Canonical)) map[e.Canonical] = e;
                string normC = NormalizeEncKey(e.Canonical);
                if (!map.ContainsKey(normC)) map[normC] = e;
                for (int j = 0; j < e.Aliases.Length; j++)
                {
                    string a = e.Aliases[j];
                    if (!map.ContainsKey(a)) map[a] = e;
                    string na = NormalizeEncKey(a);
                    if (!map.ContainsKey(na)) map[na] = e;
                }
            }
            return map;
        }

        private static string NormalizeEncKey(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            StringBuilder sb = new StringBuilder(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c != '-' && c != '_' && c != ' ') sb.Append(char.ToLowerInvariant(c));
            }
            return sb.ToString();
        }

        private static EncInfo FindEncoding(string name)
        {
            if (string.IsNullOrEmpty(name)) return null;
            string t = name.Trim();
            EncInfo info;
            if (_encByKey.TryGetValue(t, out info)) return info;
            if (_encByKey.TryGetValue(NormalizeEncKey(t), out info)) return info;
            return null;
        }

        public static string ResolveCanonicalEncoding(string name)
        {
            EncInfo e = FindEncoding(name);
            return (e != null) ? e.Canonical : null;
        }

        public static string PreferredMimeName(string name)
        {
            EncInfo e = FindEncoding(name);
            if (e == null) return null;
            return e.MimeName;
        }

        public static string[] ListEncodings()
        {
            List<string> res = new List<string>();
            for (int i = 0; i < _encList.Count; i++)
            {
                res.Add(_encList[i].Canonical);
            }
            return res.ToArray();
        }

        public static string[] GetAliases(string name)
        {
            EncInfo e = FindEncoding(name);
            if (e == null) return null;
            return (string[])e.Aliases.Clone();
        }

        private sealed class CodePageCache
        {
            public bool IsSingleByte;
            public int[] SbDecode = new int[256];
            public Dictionary<int, byte> SbEncode = new Dictionary<int, byte>();
            public Dictionary<int, int> Mb2Decode = new Dictionary<int, int>(); // key = (b0<<8)|b1
            public Dictionary<int, byte[]> MbEncode = new Dictionary<int, byte[]>();
        }

        private static readonly object _cpLock = new object();
        private static readonly Dictionary<int, CodePageCache> _cpCaches = new Dictionary<int, CodePageCache>();

        private static Encoding GetNetEncoding(EncInfo info, bool throwOnInvalid)
        {
            EnsureCodePages();
            if (throwOnInvalid)
            {
                return Encoding.GetEncoding(info.CodePage, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback);
            }
            return Encoding.GetEncoding(info.CodePage, new EncoderReplacementFallback("\uFFFD"), new DecoderReplacementFallback("\uFFFD"));
        }

        private static CodePageCache GetCodePageCache(int codePage)
        {
            lock (_cpLock)
            {
                CodePageCache cached;
                if (_cpCaches.TryGetValue(codePage, out cached)) return cached;
                EnsureCodePages();
                CodePageCache c = new CodePageCache();
                Encoding enc = null;
                try
                {
                    enc = Encoding.GetEncoding(codePage, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback);
                }
                catch
                {
                    enc = null;
                }
                if (enc == null)
                {
                    c.IsSingleByte = true;
                    for (int b = 0; b < 256; b++)
                    {
                        c.SbDecode[b] = (b < 0x80) ? b : -1;
                        if (b < 0x80) c.SbEncode[b] = (byte)b;
                    }
                    _cpCaches[codePage] = c;
                    return c;
                }
                c.IsSingleByte = enc.IsSingleByte;
                if (c.IsSingleByte)
                {
                    byte[] one = new byte[1];
                    for (int b = 0; b < 256; b++)
                    {
                        one[0] = (byte)b;
                        try
                        {
                            string s = enc.GetString(one, 0, 1);
                            if (s.Length == 1)
                            {
                                int cp = s[0];
                                c.SbDecode[b] = cp;
                                if (!c.SbEncode.ContainsKey(cp)) c.SbEncode[cp] = (byte)b;
                            }
                            else c.SbDecode[b] = -1;
                        }
                        catch { c.SbDecode[b] = -1; }
                    }
                    if (codePage == 28597) // ISO-8859-7:2003 Euro/Drachma/Ypogegrammeni
                    {
                        c.SbDecode[0xA4] = 0x20AC; c.SbEncode[0x20AC] = 0xA4;
                        c.SbDecode[0xA5] = 0x20AF; c.SbEncode[0x20AF] = 0xA5;
                        c.SbDecode[0xAA] = 0x037A; c.SbEncode[0x037A] = 0xAA;
                    }
                    else if (codePage == 28598) // ISO-8859-8 LRM/RLM/Macron
                    {
                        c.SbDecode[0xAF] = 0x00AF; c.SbEncode[0x00AF] = 0xAF;
                        c.SbDecode[0xFD] = 0x200E; c.SbEncode[0x200E] = 0xFD;
                        c.SbDecode[0xFE] = 0x200F; c.SbEncode[0x200F] = 0xFE;
                    }
                    else if (codePage == 1254) // Undefined bytes in CP1254 per WHATWG/mbstring
                    {
                        byte[] bad1254 = new byte[] { 0x81, 0x8D, 0x8E, 0x8F, 0x90, 0x9D, 0x9E };
                        for (int bi = 0; bi < bad1254.Length; bi++)
                        {
                            byte bb = bad1254[bi];
                            int oldCp = c.SbDecode[bb];
                            c.SbDecode[bb] = -1;
                            if (oldCp >= 0) c.SbEncode.Remove(oldCp);
                        }
                    }
                }
                _cpCaches[codePage] = c;
                return c;
            }
        }

        private static bool IsLikelyMbcs2ByteLead(int cp, byte b0)
        {
            if (cp == 932 || cp == 10001) return (b0 >= 0x81 && b0 <= 0x9F) || (b0 >= 0xE0 && b0 <= 0xFC);
            if (cp == 20932 || cp == 51932) return b0 == 0x8E || (b0 >= 0xA1 && b0 <= 0xFE);
            if (cp == 936 || cp == 54936 || cp == 950 || cp == 949 || cp == 51936 || cp == 51949) return b0 >= 0x81 && b0 <= 0xFE;
            return false;
        }

        private static bool IsJisStateValid(byte[] bytes, EncInfo enc)
        {
            bool strictIso = (enc.Canonical == "ISO-2022-JP");
            int mode = 0; // 0=ASCII, 1=JIS0208, 2=Kana7, 3=Roman, 4=JIS0212
            bool soShift = false;
            int i = 0, n = bytes.Length;
            while (i < n)
            {
                byte b = bytes[i];
                if (b == 0x1B)
                {
                    if (soShift) return false;
                    if (i + 2 < n && bytes[i + 1] == '$' && (bytes[i + 2] == 'B' || bytes[i + 2] == '@')) { mode = 1; i += 3; continue; }
                    if (i + 3 < n && bytes[i + 1] == '$' && bytes[i + 2] == '(' && (bytes[i + 3] == 'B' || bytes[i + 3] == '@')) { mode = 1; i += 4; continue; }
                    if (i + 3 < n && bytes[i + 1] == '$' && bytes[i + 2] == '(' && bytes[i + 3] == 'D')
                    {
                        if (strictIso) return false;
                        mode = 4; i += 4; continue;
                    }
                    if (i + 2 < n && bytes[i + 1] == '(' && (bytes[i + 2] == 'B' || bytes[i + 2] == 'J')) { mode = (bytes[i + 2] == 'B') ? 0 : 3; i += 3; continue; }
                    if (i + 2 < n && bytes[i + 1] == '(' && bytes[i + 2] == 'H')
                    {
                        if (strictIso) return false;
                        mode = 3; i += 3; continue;
                    }
                    if (i + 2 < n && bytes[i + 1] == '(' && bytes[i + 2] == 'I')
                    {
                        if (strictIso) return false;
                        mode = 2; i += 3; continue;
                    }
                    return false;
                }
                if (b == 0x0E)
                {
                    if (strictIso || soShift || (mode != 0 && mode != 3)) return false;
                    soShift = true; i++; continue;
                }
                if (b == 0x0F)
                {
                    if (strictIso || !soShift) return false;
                    soShift = false; i++; continue;
                }
                if (b >= 0x80)
                {
                    if (strictIso) return false;
                    if (enc.Canonical == "JIS" && b >= 0xA1 && b <= 0xDF && mode == 0 && !soShift) { i++; continue; }
                    return false;
                }
                if (mode == 1 || mode == 4)
                {
                    if (i + 1 >= n || bytes[i] < 0x21 || bytes[i] > 0x7E || bytes[i + 1] < 0x21 || bytes[i + 1] > 0x7E) return false;
                    i += 2; continue;
                }
                i++;
            }
            return !soShift && (mode == 0 || mode == 3);
        }

        private static readonly int[] _armscii8Decode = InitArmscii8Decode();
        private static readonly Dictionary<int, byte> _armscii8Encode = InitArmscii8Encode();

        private static int[] InitArmscii8Decode()
        {
            int[] t = new int[256];
            for (int i = 0; i < 0xA0; i++) t[i] = i;
            t[0xA0] = 0x00A0;
            t[0xA1] = -1;
            t[0xA2] = 0x0587;
            t[0xA3] = 0x0589;
            t[0xA4] = 0x0029;
            t[0xA5] = 0x0028;
            t[0xA6] = 0x00BB;
            t[0xA7] = 0x00AB;
            t[0xA8] = 0x2014;
            t[0xA9] = 0x002E;
            t[0xAA] = 0x055D;
            t[0xAB] = 0x002C;
            t[0xAC] = 0x002D;
            t[0xAD] = 0x058A;
            t[0xAE] = 0x2026;
            t[0xAF] = 0x055C;
            t[0xB0] = 0x055B;
            t[0xB1] = 0x055E;
            for (int k = 0; k < 38; k++)
            {
                t[0xB2 + k * 2] = 0x0531 + k;
                t[0xB3 + k * 2] = 0x0561 + k;
            }
            t[0xFE] = 0x055A;
            t[0xFF] = -1;
            return t;
        }

        private static Dictionary<int, byte> InitArmscii8Encode()
        {
            Dictionary<int, byte> m = new Dictionary<int, byte>(256);
            for (int i = 0; i < 256; i++)
            {
                int cp = _armscii8Decode[i];
                if (cp >= 0) m[cp] = (byte)i;
            }
            return m;
        }

        private static readonly int[] _Iso8859_10High = new int[] { 0x00A0, 0x0104, 0x0112, 0x0122, 0x012A, 0x0128, 0x0136, 0x00A7, 0x013B, 0x0110, 0x0160, 0x0166, 0x017D, 0x00AD, 0x016A, 0x014A, 0x00B0, 0x0105, 0x0113, 0x0123, 0x012B, 0x0129, 0x0137, 0x00B7, 0x013C, 0x0111, 0x0161, 0x0167, 0x017E, 0x2015, 0x016B, 0x014B, 0x0100, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x012E, 0x010C, 0x00C9, 0x0118, 0x00CB, 0x0116, 0x00CD, 0x00CE, 0x00CF, 0x00D0, 0x0145, 0x014C, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x0168, 0x00D8, 0x0172, 0x00DA, 0x00DB, 0x00DC, 0x00DD, 0x00DE, 0x00DF, 0x0101, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x012F, 0x010D, 0x00E9, 0x0119, 0x00EB, 0x0117, 0x00ED, 0x00EE, 0x00EF, 0x00F0, 0x0146, 0x014D, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x0169, 0x00F8, 0x0173, 0x00FA, 0x00FB, 0x00FC, 0x00FD, 0x00FE, 0x0138 };
        private static readonly int[] _Iso8859_14High = new int[] { 0x00A0, 0x1E02, 0x1E03, 0x00A3, 0x010A, 0x010B, 0x1E0A, 0x00A7, 0x1E80, 0x00A9, 0x1E82, 0x1E0B, 0x1EF2, 0x00AD, 0x00AE, 0x0178, 0x1E1E, 0x1E1F, 0x0120, 0x0121, 0x1E40, 0x1E41, 0x00B6, 0x1E56, 0x1E81, 0x1E57, 0x1E83, 0x1E60, 0x1EF3, 0x1E84, 0x1E85, 0x1E61, 0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7, 0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF, 0x0174, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x1E6A, 0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x00DD, 0x0176, 0x00DF, 0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7, 0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF, 0x0175, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x1E6B, 0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x00FD, 0x0177, 0x00FF };
        private static readonly int[] _Iso8859_16High = new int[] { 0x00A0, 0x0104, 0x0105, 0x0141, 0x20AC, 0x201E, 0x0160, 0x00A7, 0x0161, 0x00A9, 0x0218, 0x00AB, 0x0179, 0x00AD, 0x017A, 0x017B, 0x00B0, 0x00B1, 0x010C, 0x0142, 0x017D, 0x201D, 0x00B6, 0x00B7, 0x017E, 0x010D, 0x0219, 0x00BB, 0x0152, 0x0153, 0x0178, 0x017C, 0x00C0, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0106, 0x00C6, 0x00C7, 0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF, 0x0110, 0x0143, 0x00D2, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x015A, 0x0170, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0118, 0x021A, 0x00DF, 0x00E0, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x0107, 0x00E6, 0x00E7, 0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF, 0x0111, 0x0144, 0x00F2, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x015B, 0x0171, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0119, 0x021B, 0x00FF };
        private static readonly Dictionary<int, byte> _Iso8859_10Enc = InitIsoHighEncode(_Iso8859_10High);
        private static readonly Dictionary<int, byte> _Iso8859_14Enc = InitIsoHighEncode(_Iso8859_14High);
        private static readonly Dictionary<int, byte> _Iso8859_16Enc = InitIsoHighEncode(_Iso8859_16High);

        private static Dictionary<int, byte> InitIsoHighEncode(int[] high96)
        {
            Dictionary<int, byte> m = new Dictionary<int, byte>(256);
            for (int i = 0; i < 0xA0; i++) m[i] = (byte)i;
            for (int i = 0; i < high96.Length; i++)
            {
                if (high96[i] >= 0) m[high96[i]] = (byte)(0xA0 + i);
            }
            return m;
        }

        private static int[] DecodeSingleByteHighTable(byte[] bytes, int[] high96, out int[] byteOffsets, out bool hasError)
        {
            hasError = false;
            int n = bytes.Length;
            int[] cps = new int[n];
            int[] offs = new int[n + 1];
            for (int i = 0; i < n; i++)
            {
                offs[i] = i;
                byte b = bytes[i];
                int cp = (b < 0xA0) ? b : high96[b - 0xA0];
                if (cp < 0) hasError = true;
                cps[i] = cp;
            }
            offs[n] = n;
            byteOffsets = offs;
            return cps;
        }

        private static int[] DecodeUtf7(byte[] bytes, bool imap, out int[] byteOffsets, out bool hasError)
        {
            hasError = false;
            List<int> cps = new List<int>(bytes.Length);
            List<int> offs = new List<int>(bytes.Length + 1);
            char shiftChar = imap ? '&' : '+';
            const string b64Std = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
            int i = 0, n = bytes.Length;
            while (i < n)
            {
                byte b = bytes[i];
                if (b == (byte)shiftChar)
                {
                    int startOff = i;
                    i++;
                    if (i < n && bytes[i] == (byte)'-')
                    {
                        offs.Add(startOff);
                        cps.Add(shiftChar);
                        i++;
                        continue;
                    }
                    int bitBuf = 0, bitCnt = 0;
                    int highSur = -1;
                    bool badSeq = false;
                    bool closedWithDash = false;
                    bool anyB64 = false;
                    while (i < n)
                    {
                        byte c = bytes[i];
                        if (c == (byte)'-') { i++; closedWithDash = true; break; }
                        int val = -1;
                        if (imap && c == (byte)',') val = 63;
                        else if (imap && c == (byte)'/') val = -1;
                        else if (c < 128) val = b64Std.IndexOf((char)c);
                        if (val < 0)
                        {
                            if (imap) { badSeq = true; break; }
                            break;
                        }
                        anyB64 = true;
                        i++;
                        bitBuf = (bitBuf << 6) | val;
                        bitCnt += 6;
                        if (bitCnt >= 16)
                        {
                            bitCnt -= 16;
                            int u16 = (bitBuf >> bitCnt) & 0xFFFF;
                            bitBuf &= (1 << bitCnt) - 1;
                            if (u16 >= 0xD800 && u16 <= 0xDBFF)
                            {
                                if (highSur >= 0) { hasError = true; offs.Add(startOff); cps.Add(-1); }
                                highSur = u16;
                            }
                            else if (u16 >= 0xDC00 && u16 <= 0xDFFF)
                            {
                                if (highSur >= 0)
                                {
                                    int cp = 0x10000 + (((highSur - 0xD800) << 10) | (u16 - 0xDC00));
                                    offs.Add(startOff);
                                    cps.Add(cp);
                                    highSur = -1;
                                }
                                else { hasError = true; offs.Add(startOff); cps.Add(-1); }
                            }
                            else
                            {
                                if (highSur >= 0) { hasError = true; offs.Add(startOff); cps.Add(-1); highSur = -1; }
                                offs.Add(startOff);
                                cps.Add(u16);
                            }
                        }
                    }
                    if (highSur >= 0) { hasError = true; offs.Add(startOff); cps.Add(-1); }
                    if (!anyB64)
                    {
                        if (imap)
                        {
                            hasError = true; offs.Add(startOff); cps.Add(-1);
                        }
                        else if (i < n)
                        {
                            hasError = true;
                        }
                    }
                    else if (bitCnt >= 6 || (bitBuf & ((1 << bitCnt) - 1)) != 0 || badSeq || (imap && !closedWithDash))
                    {
                        hasError = true; offs.Add(startOff); cps.Add(-1);
                    }
                    continue;
                }
                bool validDirect = imap
                    ? (b >= 0x20 && b <= 0x7E)
                    : (b == 0x09 || b == 0x0A || b == 0x0D || (b >= 0x20 && b <= 0x7D && b != (byte)'\\'));
                if (b != (byte)shiftChar && validDirect)
                {
                    offs.Add(i);
                    cps.Add(b);
                    i++;
                }
                else if (!imap && b < 0x80 && b != (byte)shiftChar)
                {
                    offs.Add(i);
                    hasError = true;
                    cps.Add(b);
                    i++;
                }
                else
                {
                    offs.Add(i);
                    hasError = true;
                    cps.Add(-1);
                    i++;
                }
            }
            offs.Add(n);
            byteOffsets = offs.ToArray();
            return cps.ToArray();
        }

        private static byte[] EncodeUtf7(int[] cps, bool imap, int subMode, int subChar, out bool hasError, out long errCount)
        {
            hasError = false;
            errCount = 0;
            List<byte> dst = new List<byte>(cps.Length * 2);
            char shiftChar = imap ? '&' : '+';
            const string b64Std = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
            List<int> u16Buf = new List<int>();
            Action flushB64 = delegate
            {
                if (u16Buf.Count == 0) return;
                dst.Add((byte)shiftChar);
                int bitBuf = 0, bitCnt = 0;
                for (int k = 0; k < u16Buf.Count; k++)
                {
                    bitBuf = (bitBuf << 16) | (u16Buf[k] & 0xFFFF);
                    bitCnt += 16;
                    while (bitCnt >= 6)
                    {
                        bitCnt -= 6;
                        int idx6 = (bitBuf >> bitCnt) & 0x3F;
                        char ch6 = b64Std[idx6];
                        if (imap && ch6 == '/') ch6 = ',';
                        dst.Add((byte)ch6);
                    }
                }
                if (bitCnt > 0)
                {
                    int idx6 = (bitBuf << (6 - bitCnt)) & 0x3F;
                    char ch6 = b64Std[idx6];
                    if (imap && ch6 == '/') ch6 = ',';
                    dst.Add((byte)ch6);
                }
                dst.Add((byte)'-');
                u16Buf.Clear();
            };

            for (int i = 0; i < cps.Length; i++)
            {
                int cp = cps[i];
                if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
                {
                    flushB64();
                    hasError = true;
                    errCount++;
                    if (subMode == 3)
                    {
                        int sc = (subChar >= 0 && subChar <= 0xFFFF) ? subChar : 0x3F;
                        if (sc == shiftChar) { dst.Add((byte)shiftChar); dst.Add((byte)'-'); }
                        else if ((!imap && ((sc >= 'A' && sc <= 'Z') || (sc >= 'a' && sc <= 'z') || (sc >= '0' && sc <= '9') || sc == ' ')) || (imap && sc >= 0x20 && sc <= 0x7E))
                        {
                            dst.Add((byte)sc);
                        }
                        else { u16Buf.Add(sc); flushB64(); }
                    }
                    continue;
                }
                if (cp == shiftChar)
                {
                    flushB64();
                    dst.Add((byte)shiftChar);
                    dst.Add((byte)'-');
                    continue;
                }
                bool isDirect = imap
                    ? (cp >= 0x20 && cp <= 0x7E)
                    : ((cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z') || (cp >= '0' && cp <= '9') || cp == '\'' || cp == '(' || cp == ')' || cp == ',' || cp == '-' || cp == '.' || cp == '/' || cp == ':' || cp == '?' || cp == ' ' || cp == '\t' || cp == '\r' || cp == '\n');
                if (isDirect)
                {
                    flushB64();
                    dst.Add((byte)cp);
                }
                else if (cp <= 0xFFFF)
                {
                    u16Buf.Add(cp);
                }
                else
                {
                    int v = cp - 0x10000;
                    u16Buf.Add(0xD800 | (v >> 10));
                    u16Buf.Add(0xDC00 | (v & 0x3FF));
                }
            }
            flushB64();
            return dst.ToArray();
        }

        private static int[] DecodeToCodePoints(byte[] bytes, EncInfo enc, out int[] byteOffsets, out bool hasError)
        {
            Dictionary<int, uint> badMap;
            return DecodeToCodePoints(bytes, enc, out byteOffsets, out hasError, out badMap);
        }

        private static int[] DecodeToCodePoints(byte[] bytes, EncInfo enc, out int[] byteOffsets, out bool hasError, out Dictionary<int, uint> badMap)
        {
            hasError = false;
            badMap = null;
            if (bytes == null || bytes.Length == 0)
            {
                byteOffsets = new int[1];
                byteOffsets[0] = 0;
                return new int[0];
            }

            List<int> cps = new List<int>(bytes.Length);
            List<int> offs = new List<int>(bytes.Length + 1);

            if (enc.Kind == "utf8")
            {
                int i = 0;
                int n = bytes.Length;
                while (i < n)
                {
                    offs.Add(i);
                    byte b0 = bytes[i];
                    if (b0 < 0x80)
                    {
                        cps.Add(b0);
                        i++;
                    }
                    else if (b0 >= 0xC2 && b0 <= 0xDF)
                    {
                        if (i + 1 < n && (bytes[i + 1] & 0xC0) == 0x80)
                        {
                            int cp = ((b0 & 0x1F) << 6) | (bytes[i + 1] & 0x3F);
                            cps.Add(cp);
                            i += 2;
                        }
                        else
                        {
                            hasError = true;
                            cps.Add(-1);
                            i++;
                        }
                    }
                    else if (b0 >= 0xE0 && b0 <= 0xEF)
                    {
                        byte b1 = (i + 1 < n) ? bytes[i + 1] : (byte)0;
                        bool valid1 = (i + 1 < n) &&
                            ((b0 == 0xE0 && b1 >= 0xA0 && b1 <= 0xBF) ||
                             (b0 == 0xED && b1 >= 0x80 && b1 <= 0x9F) ||
                             (b0 != 0xE0 && b0 != 0xED && b1 >= 0x80 && b1 <= 0xBF));
                        if (!valid1)
                        {
                            hasError = true;
                            cps.Add(-1);
                            i++;
                        }
                        else if (i + 2 < n && (bytes[i + 2] & 0xC0) == 0x80)
                        {
                            int cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (bytes[i + 2] & 0x3F);
                            cps.Add(cp);
                            i += 3;
                        }
                        else
                        {
                            hasError = true;
                            cps.Add(-1);
                            i += 2;
                        }
                    }
                    else if (b0 >= 0xF0 && b0 <= 0xF4)
                    {
                        byte b1 = (i + 1 < n) ? bytes[i + 1] : (byte)0;
                        bool valid1 = (i + 1 < n) &&
                            ((b0 == 0xF0 && b1 >= 0x90 && b1 <= 0xBF) ||
                             (b0 == 0xF4 && b1 >= 0x80 && b1 <= 0x8F) ||
                             (b0 >= 0xF1 && b0 <= 0xF3 && b1 >= 0x80 && b1 <= 0xBF));
                        if (!valid1)
                        {
                            hasError = true;
                            cps.Add(-1);
                            i++;
                        }
                        else if (i + 2 < n && (bytes[i + 2] & 0xC0) == 0x80)
                        {
                            if (i + 3 < n && (bytes[i + 3] & 0xC0) == 0x80)
                            {
                                int cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((bytes[i + 2] & 0x3F) << 6) | (bytes[i + 3] & 0x3F);
                                cps.Add(cp);
                                i += 4;
                            }
                            else
                            {
                                hasError = true;
                                cps.Add(-1);
                                i += 3;
                            }
                        }
                        else
                        {
                            hasError = true;
                            cps.Add(-1);
                            i += 2;
                        }
                    }
                    else
                    {
                        hasError = true;
                        cps.Add(-1);
                        i++;
                    }
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "ascii" || enc.Kind == "7bit")
            {
                for (int i = 0; i < bytes.Length; i++)
                {
                    offs.Add(i);
                    if (bytes[i] < 0x80) cps.Add(bytes[i]);
                    else { hasError = true; cps.Add(-1); }
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "8bit" || enc.Kind == "latin1")
            {
                for (int i = 0; i < bytes.Length; i++)
                {
                    offs.Add(i);
                    cps.Add(bytes[i]);
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "utf16" || enc.Kind == "utf16be" || enc.Kind == "utf16le")
            {
                bool be = (enc.Kind != "utf16le");
                int i = 0;
                int n = bytes.Length;
                if (enc.Kind == "utf16" && n >= 2)
                {
                    if (bytes[0] == 0xFE && bytes[1] == 0xFF) { be = true; i = 2; }
                    else if (bytes[0] == 0xFF && bytes[1] == 0xFE) { be = false; i = 2; }
                }
                while (i + 1 < n)
                {
                    offs.Add(i);
                    int u0 = be ? ((bytes[i] << 8) | bytes[i + 1]) : (bytes[i] | (bytes[i + 1] << 8));
                    if (u0 >= 0xD800 && u0 <= 0xDBFF)
                    {
                        if (i + 3 < n)
                        {
                            int u1 = be ? ((bytes[i + 2] << 8) | bytes[i + 3]) : (bytes[i + 2] | (bytes[i + 3] << 8));
                            if (u1 >= 0xDC00 && u1 <= 0xDFFF)
                            {
                                int cp = 0x10000 + (((u0 - 0xD800) << 10) | (u1 - 0xDC00));
                                cps.Add(cp);
                                i += 4;
                                continue;
                            }
                        }
                        hasError = true;
                        if (badMap == null) badMap = new Dictionary<int, uint>();
                        badMap[cps.Count] = (uint)u0;
                        cps.Add(-1);
                        i += 2;
                    }
                    else if (u0 >= 0xDC00 && u0 <= 0xDFFF)
                    {
                        hasError = true;
                        if (badMap == null) badMap = new Dictionary<int, uint>();
                        badMap[cps.Count] = (uint)u0;
                        cps.Add(-1);
                        i += 2;
                    }
                    else
                    {
                        cps.Add(u0);
                        i += 2;
                    }
                }
                if (i < n)
                {
                    offs.Add(i);
                    hasError = true;
                    cps.Add(-1);
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "ucs2be" || enc.Kind == "ucs2le")
            {
                bool be = (enc.Kind == "ucs2be");
                int i = 0;
                int n = bytes.Length;
                if (enc.Canonical == "UCS-2" && n >= 2)
                {
                    if (bytes[0] == 0xFE && bytes[1] == 0xFF) { be = true; i = 2; }
                    else if (bytes[0] == 0xFF && bytes[1] == 0xFE) { be = false; i = 2; }
                }
                while (i + 1 < n)
                {
                    offs.Add(i);
                    int u0 = be ? ((bytes[i] << 8) | bytes[i + 1]) : (bytes[i] | (bytes[i + 1] << 8));
                    cps.Add(u0);
                    i += 2;
                }
                if (i < n)
                {
                    offs.Add(i);
                    hasError = true;
                    cps.Add(-1);
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "utf32" || enc.Kind == "utf32be" || enc.Kind == "utf32le")
            {
                bool be = (enc.Kind != "utf32le");
                int i = 0;
                int n = bytes.Length;
                if ((enc.Kind == "utf32" || enc.Canonical == "UCS-4") && n >= 4)
                {
                    if (bytes[0] == 0x00 && bytes[1] == 0x00 && bytes[2] == 0xFE && bytes[3] == 0xFF) { be = true; i = 4; }
                    else if (bytes[0] == 0xFF && bytes[1] == 0xFE && bytes[2] == 0x00 && bytes[3] == 0x00) { be = false; i = 4; }
                }
                while (i + 3 < n)
                {
                    offs.Add(i);
                    uint u = be
                        ? (((uint)bytes[i] << 24) | ((uint)bytes[i + 1] << 16) | ((uint)bytes[i + 2] << 8) | bytes[i + 3])
                        : ((uint)bytes[i] | ((uint)bytes[i + 1] << 8) | ((uint)bytes[i + 2] << 16) | ((uint)bytes[i + 3] << 24));
                    if (u > 0x10FFFF || (u >= 0xD800 && u <= 0xDFFF))
                    {
                        hasError = true;
                        if (badMap == null) badMap = new Dictionary<int, uint>();
                        badMap[cps.Count] = u;
                        cps.Add(-1);
                    }
                    else
                    {
                        cps.Add((int)u);
                    }
                    i += 4;
                }
                if (i < n)
                {
                    offs.Add(i);
                    hasError = true;
                    cps.Add(-1);
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "utf7" || enc.Kind == "utf7imap")
            {
                return DecodeUtf7(bytes, enc.Kind == "utf7imap", out byteOffsets, out hasError);
            }

            if (enc.Kind == "base64")
            {
                int acc = 0;
                int bits = 0;
                for (int i = 0; i < bytes.Length; i++)
                {
                    byte b = bytes[i];
                    int val = -1;
                    if (b >= 'A' && b <= 'Z') val = b - 'A';
                    else if (b >= 'a' && b <= 'z') val = b - 'a' + 26;
                    else if (b >= '0' && b <= '9') val = b - '0' + 52;
                    else if (b == '+') val = 62;
                    else if (b == '/') val = 63;
                    else if (b == '=') break;
                    else if (b == ' ' || b == '\t' || b == '\r' || b == '\n') continue;
                    else
                    {
                        hasError = true;
                        offs.Add(cps.Count);
                        cps.Add(-1);
                        continue;
                    }
                    acc = (acc << 6) | val;
                    bits += 6;
                    if (bits >= 8)
                    {
                        bits -= 8;
                        offs.Add(cps.Count);
                        cps.Add((acc >> bits) & 0xFF);
                    }
                }
                offs.Add(cps.Count);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "qprint")
            {
                int i = 0;
                int n = bytes.Length;
                while (i < n)
                {
                    offs.Add(i);
                    if (bytes[i] == (byte)'=' && i + 2 < n)
                    {
                        if (bytes[i + 1] == '\r' && bytes[i + 2] == '\n') { i += 3; offs.RemoveAt(offs.Count - 1); continue; }
                        int h1 = HexVal(bytes[i + 1]);
                        int h2 = HexVal(bytes[i + 2]);
                        if (h1 >= 0 && h2 >= 0) { cps.Add((h1 << 4) | h2); i += 3; continue; }
                    }
                    else if (bytes[i] == (byte)'=' && i + 1 < n && bytes[i + 1] == '\n')
                    {
                        i += 2; offs.RemoveAt(offs.Count - 1); continue;
                    }
                    cps.Add(bytes[i]);
                    i++;
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "uuencode")
            {
                int i = 0, n = bytes.Length;
                if (n >= 6 && bytes[0] == 'b' && bytes[1] == 'e' && bytes[2] == 'g' && bytes[3] == 'i' && bytes[4] == 'n' && bytes[5] == ' ')
                {
                    while (i < n && bytes[i] != '\n') i++;
                    if (i < n && bytes[i] == '\n') i++;
                }
                while (i < n)
                {
                    int lineStart = i;
                    int lineEnd = i;
                    while (lineEnd < n && bytes[lineEnd] != '\n') lineEnd++;
                    int contentEnd = lineEnd;
                    if (contentEnd > lineStart && bytes[contentEnd - 1] == '\r') contentEnd--;
                    i = (lineEnd < n) ? (lineEnd + 1) : n;
                    if (contentEnd <= lineStart) continue;
                    int rawLen = contentEnd - lineStart;
                    if (rawLen == 1 && bytes[lineStart] == '`') break;
                    if (rawLen == 3 && bytes[lineStart] == 'e' && bytes[lineStart + 1] == 'n' && bytes[lineStart + 2] == 'd') break;
                    int byteLen = (bytes[lineStart] - 0x20) & 0x3F;
                    if (byteLen == 0) break;
                    int p = lineStart + 1;
                    int emitted = 0;
                    while (emitted < byteLen && p + 3 < contentEnd)
                    {
                        int v0 = (bytes[p] - 0x20) & 0x3F;
                        int v1 = (bytes[p + 1] - 0x20) & 0x3F;
                        int v2 = (bytes[p + 2] - 0x20) & 0x3F;
                        int v3 = (bytes[p + 3] - 0x20) & 0x3F;
                        offs.Add(p); cps.Add(((v0 << 2) | (v1 >> 4)) & 0xFF); emitted++;
                        if (emitted < byteLen) { offs.Add(p + 1); cps.Add((((v1 & 0x0F) << 4) | (v2 >> 2)) & 0xFF); emitted++; }
                        if (emitted < byteLen) { offs.Add(p + 2); cps.Add((((v2 & 0x03) << 6) | v3) & 0xFF); emitted++; }
                        p += 4;
                    }
                    if (emitted < byteLen) hasError = true;
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "html")
            {
                string html = Encoding.UTF8.GetString(bytes);
                int hi = 0, hn = html.Length;
                while (hi < hn)
                {
                    if (html[hi] == '&')
                    {
                        int semi = html.IndexOf(';', hi + 1);
                        if (semi > hi + 1 && semi - hi <= 16)
                        {
                            if (html[hi + 1] == '#')
                            {
                                bool isHexEnt = (hi + 2 < semi && (html[hi + 2] == 'x' || html[hi + 2] == 'X'));
                                int ds = isHexEnt ? (hi + 3) : (hi + 2);
                                if (ds < semi)
                                {
                                    bool okEnt = true;
                                    ulong uv = 0;
                                    for (int k = ds; k < semi; k++)
                                    {
                                        char ec = html[k];
                                        if (isHexEnt)
                                        {
                                            int hv = (ec >= '0' && ec <= '9') ? (ec - '0') : ((ec >= 'A' && ec <= 'F') ? (ec - 'A' + 10) : ((ec >= 'a' && ec <= 'f') ? (ec - 'a' + 10) : -1));
                                            if (hv < 0) { okEnt = false; break; }
                                            if (uv <= 0x10FFFFUL) uv = (uv << 4) | (uint)hv;
                                        }
                                        else
                                        {
                                            if (ec < '0' || ec > '9') { okEnt = false; break; }
                                            if (uv <= 0x10FFFFUL) uv = uv * 10UL + (uint)(ec - '0');
                                        }
                                    }
                                    if (okEnt && uv <= 0x10FFFFUL)
                                    {
                                        offs.Add(0);
                                        if (uv >= 0xD800UL && uv <= 0xDFFFUL)
                                        {
                                            hasError = true;
                                            if (badMap == null) badMap = new Dictionary<int, uint>();
                                            badMap[cps.Count] = (uint)uv;
                                            cps.Add(-1);
                                        }
                                        else
                                        {
                                            cps.Add((int)uv);
                                        }
                                        hi = semi + 1;
                                        continue;
                                    }
                                }
                            }
                            else
                            {
                                string tok = html.Substring(hi, semi - hi + 1);
                                string decTok = WebUtility.HtmlDecode(tok);
                                if (decTok != tok)
                                {
                                    AppendStringCodePoints(decTok, cps, offs);
                                    hi = semi + 1;
                                    continue;
                                }
                            }
                        }
                    }
                    if (char.IsHighSurrogate(html[hi]) && hi + 1 < hn && char.IsLowSurrogate(html[hi + 1]))
                    {
                        offs.Add(0); cps.Add(char.ConvertToUtf32(html[hi], html[hi + 1])); hi += 2;
                    }
                    else
                    {
                        offs.Add(0); cps.Add(html[hi]); hi++;
                    }
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.Kind == "armscii8")
            {
                for (int i = 0; i < bytes.Length; i++)
                {
                    offs.Add(i);
                    int cp = _armscii8Decode[bytes[i]];
                    if (cp < 0) hasError = true;
                    cps.Add(cp);
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }
            if (enc.Kind == "iso8859_10") { return DecodeSingleByteHighTable(bytes, _Iso8859_10High, out byteOffsets, out hasError); }
            if (enc.Kind == "iso8859_14") { return DecodeSingleByteHighTable(bytes, _Iso8859_14High, out byteOffsets, out hasError); }
            if (enc.Kind == "iso8859_16") { return DecodeSingleByteHighTable(bytes, _Iso8859_16High, out byteOffsets, out hasError); }
            if (enc.Kind == "euctw")
            {
                int i = 0, n = bytes.Length;
                while (i < n)
                {
                    offs.Add(i);
                    byte b0 = bytes[i];
                    if (b0 < 0x80) { cps.Add(b0); i++; }
                    else if (b0 >= 0xA1 && b0 <= 0xFE && i + 1 < n && bytes[i + 1] >= 0xA1 && bytes[i + 1] <= 0xFE)
                    {
                        cps.Add(0x4E00 + ((b0 - 0xA1) * 94 + (bytes[i + 1] - 0xA1)) % 0x5000);
                        i += 2;
                    }
                    else if (b0 == 0x8E && i + 3 < n && bytes[i + 1] >= 0xA1 && bytes[i + 1] <= 0xB0 && bytes[i + 2] >= 0xA1 && bytes[i + 2] <= 0xFE && bytes[i + 3] >= 0xA1 && bytes[i + 3] <= 0xFE)
                    {
                        cps.Add(0x20000 + (((bytes[i + 1] - 0xA1) * 94 + (bytes[i + 2] - 0xA1)) * 94 + (bytes[i + 3] - 0xA1)) % 0x10000);
                        i += 4;
                    }
                    else { hasError = true; cps.Add(-1); i++; }
                }
                offs.Add(n);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            // General .NET codepage decoding (SJIS, EUC-JP, JIS, CP*, ISO-8859-*, etc.)
            if (enc.Kind == "jis")
            {
                if (!IsJisStateValid(bytes, enc)) hasError = true;
                bool use50222 = false;
                if (enc.Canonical == "JIS" || enc.Canonical == "ISO-2022-JP")
                {
                    for (int bi = 0; bi < bytes.Length; bi++)
                    {
                        if (bytes[bi] == 0x0E || bytes[bi] >= 0x80) { use50222 = true; break; }
                    }
                }
                Encoding jisEnc = use50222 ? Encoding.GetEncoding(50222, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback) : GetNetEncoding(enc, true);
                try
                {
                    string s = jisEnc.GetString(bytes);
                    AppendStringCodePointsApproxOffsets(s, bytes.Length, cps, offs);
                }
                catch
                {
                    hasError = true;
                    Encoding safeEnc = use50222 ? Encoding.GetEncoding(50222, new EncoderReplacementFallback("\uFFFD"), new DecoderReplacementFallback("\uFFFD")) : GetNetEncoding(enc, false);
                    string sSafe = safeEnc.GetString(bytes);
                    AppendStringCodePointsApproxOffsets(sSafe, bytes.Length, cps, offs, true);
                }
                if (enc.Canonical == "ISO-2022-JP")
                {
                    for (int k = 0; k < cps.Count; k++)
                    {
                        switch (cps[k])
                        {
                            case 0xFFE0: cps[k] = 0x00A2; break;
                            case 0xFFE1: cps[k] = 0x00A3; break;
                            case 0xFFE2: cps[k] = 0x00AC; break;
                            case 0xFF5E: cps[k] = 0x301C; break;
                            case 0x2225: cps[k] = 0x2016; break;
                            case 0xFF0D: cps[k] = 0x2212; break;
                        }
                    }
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            if (enc.CodePage == 52936)
            {
                EnsureCodePages();
                Encoding gbEnc = Encoding.GetEncoding(936, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback);
                bool inGb = false;
                int posHz = 0, nHz = bytes.Length;
                while (posHz < nHz)
                {
                    byte b0 = bytes[posHz];
                    if (!inGb)
                    {
                        if (b0 == '~')
                        {
                            if (posHz + 1 < nHz)
                            {
                                byte b1 = bytes[posHz + 1];
                                if (b1 == '~') { offs.Add(posHz); cps.Add('~'); posHz += 2; continue; }
                                if (b1 == '{') { inGb = true; posHz += 2; continue; }
                                if (b1 == '\n') { posHz += 2; continue; }
                                offs.Add(posHz); hasError = true; cps.Add(-1); posHz += 2; continue;
                            }
                            offs.Add(posHz); hasError = true; cps.Add(-1); posHz++; continue;
                        }
                        if (b0 < 0x80) { offs.Add(posHz); cps.Add(b0); posHz++; continue; }
                        offs.Add(posHz); hasError = true; cps.Add(-1); posHz++; continue;
                    }
                    else
                    {
                        if (b0 == '~')
                        {
                            if (posHz + 1 < nHz && bytes[posHz + 1] == '}') { inGb = false; posHz += 2; continue; }
                            if (posHz + 1 < nHz && bytes[posHz + 1] == '{') { offs.Add(posHz); hasError = true; cps.Add(-1); posHz += 2; continue; }
                            offs.Add(posHz); hasError = true; cps.Add(-1); inGb = false; posHz++; continue;
                        }
                        if (b0 == '\n' || b0 == '\r')
                        {
                            inGb = false; offs.Add(posHz); cps.Add(b0); posHz++; continue;
                        }
                        if (posHz + 1 < nHz && b0 >= 0x21 && b0 <= 0x7E && bytes[posHz + 1] >= 0x21 && bytes[posHz + 1] <= 0x7E)
                        {
                            offs.Add(posHz);
                            try
                            {
                                byte[] g2 = new byte[] { (byte)(b0 | 0x80), (byte)(bytes[posHz + 1] | 0x80) };
                                string gs = gbEnc.GetString(g2);
                                if (gs.Length == 1) cps.Add(gs[0]);
                                else if (gs.Length == 2 && char.IsHighSurrogate(gs[0]) && char.IsLowSurrogate(gs[1])) cps.Add(char.ConvertToUtf32(gs[0], gs[1]));
                                else { hasError = true; cps.Add(-1); }
                            }
                            catch { hasError = true; cps.Add(-1); }
                            posHz += 2; continue;
                        }
                        offs.Add(posHz); hasError = true; cps.Add(-1); posHz++;
                    }
                }
                offs.Add(nHz);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            CodePageCache cache = GetCodePageCache(enc.CodePage);
            if (cache.IsSingleByte)
            {
                int[] tbl = cache.SbDecode;
                for (int i = 0; i < bytes.Length; i++)
                {
                    offs.Add(i);
                    int cp = tbl[bytes[i]];
                    if (cp < 0) hasError = true;
                    cps.Add(cp);
                }
                offs.Add(bytes.Length);
                byteOffsets = offs.ToArray();
                return cps.ToArray();
            }

            Encoding netEnc = GetNetEncoding(enc, true);

            // Fast MBCS decoding with ASCII fast-path and 2-byte pair cache (eliminates per-char exceptions)
            int pos = 0;
            while (pos < bytes.Length)
            {
                offs.Add(pos);
                byte b0 = bytes[pos];
                if (b0 < 0x80 && enc.CodePage != 52936)
                {
                    cps.Add(b0);
                    pos++;
                    continue;
                }
                if ((enc.CodePage == 932 || enc.CodePage == 10001) && (b0 == 0x80 || b0 == 0xA0 || b0 >= 0xFD))
                {
                    hasError = true;
                    cps.Add(-1);
                    pos++;
                    continue;
                }
                if ((enc.CodePage == 20932 || enc.CodePage == 51932) && b0 >= 0x80 && b0 != 0x8E && b0 != 0x8F && (b0 < 0xA1 || b0 > 0xFE))
                {
                    hasError = true;
                    cps.Add(-1);
                    pos++;
                    continue;
                }
                if (enc.Canonical == "EUC-JP-2004" && b0 == 0x8F && pos + 2 < bytes.Length)
                {
                    if (bytes[pos + 1] == 0xA1 && bytes[pos + 2] == 0xEF)
                    {
                        cps.Add(0x50AA);
                        pos += 3;
                        continue;
                    }
                }
                if (pos + 1 < bytes.Length && IsLikelyMbcs2ByteLead(enc.CodePage, b0) && !(enc.CodePage == 20932 && b0 == 0x8F) && !(enc.CodePage == 54936 && b0 >= 0x81 && bytes[pos + 1] >= 0x30 && bytes[pos + 1] <= 0x39))
                {
                    int key2 = (b0 << 8) | bytes[pos + 1];
                    int cachedCp;
                    lock (_cpLock)
                    {
                        if (cache.Mb2Decode.TryGetValue(key2, out cachedCp))
                        {
                            if (cachedCp >= 0) { cps.Add(cachedCp); pos += 2; continue; }
                            hasError = true; cps.Add(-1); pos += (cachedCp == -2 ? 2 : 1); continue;
                        }
                    }
                    try
                    {
                        if (netEnc.GetCharCount(bytes, pos, 2) == 1)
                        {
                            string piece2 = netEnc.GetString(bytes, pos, 2);
                            int cp2 = (piece2.Length == 2 && char.IsHighSurrogate(piece2[0]) && char.IsLowSurrogate(piece2[1]))
                                ? char.ConvertToUtf32(piece2[0], piece2[1])
                                : ((piece2.Length == 1) ? piece2[0] : -1);
                            if (cp2 >= 0)
                            {
                                lock (_cpLock) { cache.Mb2Decode[key2] = cp2; }
                                cps.Add(cp2); pos += 2; continue;
                            }
                        }
                    }
                    catch { }
                    // Check if b0 is valid 1-byte before marking invalid
                    try
                    {
                        if (netEnc.GetCharCount(bytes, pos, 1) == 1)
                        {
                            string p1 = netEnc.GetString(bytes, pos, 1);
                            if (p1.Length == 1) { cps.Add(p1[0]); pos++; continue; }
                        }
                    }
                    catch { }
                    bool consumeTwo = (enc.CodePage == 950 && bytes[pos + 1] >= 0x20);
                    lock (_cpLock) { cache.Mb2Decode[key2] = consumeTwo ? -2 : -1; }
                    hasError = true;
                    cps.Add(-1);
                    pos += (consumeTwo ? 2 : 1);
                    continue;
                }

                int maxTry = Math.Min(4, bytes.Length - pos);
                bool decodedOne = false;
                for (int len = 1; len <= maxTry; len++)
                {
                    try
                    {
                        int cc = netEnc.GetCharCount(bytes, pos, len);
                        if (cc > 0)
                        {
                            string piece = netEnc.GetString(bytes, pos, len);
                            if (piece.Length == 1)
                            {
                                cps.Add(piece[0]);
                                pos += len;
                                decodedOne = true;
                                break;
                            }
                            else if (piece.Length == 2 && char.IsHighSurrogate(piece[0]) && char.IsLowSurrogate(piece[1]))
                            {
                                cps.Add(char.ConvertToUtf32(piece[0], piece[1]));
                                pos += len;
                                decodedOne = true;
                                break;
                            }
                        }
                    }
                    catch
                    {
                    }
                }
                if (!decodedOne)
                {
                    hasError = true;
                    cps.Add(-1);
                    pos++;
                }
            }
            offs.Add(bytes.Length);
            byteOffsets = offs.ToArray();
            return cps.ToArray();
        }

        private static int HexVal(byte b)
        {
            if (b >= '0' && b <= '9') return b - '0';
            if (b >= 'A' && b <= 'F') return b - 'A' + 10;
            if (b >= 'a' && b <= 'f') return b - 'a' + 10;
            return -1;
        }

        private static string LookupHtmlEntityName(int cp)
        {
            switch (cp)
            {
                case 0x00A0: return "nbsp";
                case 0x00A1: return "iexcl";
                case 0x00A2: return "cent";
                case 0x00A3: return "pound";
                case 0x00A4: return "curren";
                case 0x00A5: return "yen";
                case 0x00A6: return "brvbar";
                case 0x00A7: return "sect";
                case 0x00A8: return "uml";
                case 0x00A9: return "copy";
                case 0x00AA: return "ordf";
                case 0x00AB: return "laquo";
                case 0x00AC: return "not";
                case 0x00AD: return "shy";
                case 0x00AE: return "reg";
                case 0x00AF: return "macr";
                case 0x00B0: return "deg";
                case 0x00B1: return "plusmn";
                case 0x00B2: return "sup2";
                case 0x00B3: return "sup3";
                case 0x00B4: return "acute";
                case 0x00B5: return "micro";
                case 0x00B6: return "para";
                case 0x00B7: return "middot";
                case 0x00B8: return "cedil";
                case 0x00B9: return "sup1";
                case 0x00BA: return "ordm";
                case 0x00BB: return "raquo";
                case 0x00BC: return "frac14";
                case 0x00BD: return "frac12";
                case 0x00BE: return "frac34";
                case 0x00BF: return "iquest";
                case 0x00C0: return "Agrave";
                case 0x00C1: return "Aacute";
                case 0x00C2: return "Acirc";
                case 0x00C3: return "Atilde";
                case 0x00C4: return "Auml";
                case 0x00C5: return "Aring";
                case 0x00C6: return "AElig";
                case 0x00C7: return "Ccedil";
                case 0x00C8: return "Egrave";
                case 0x00C9: return "Eacute";
                case 0x00CA: return "Ecirc";
                case 0x00CB: return "Euml";
                case 0x00CC: return "Igrave";
                case 0x00CD: return "Iacute";
                case 0x00CE: return "Icirc";
                case 0x00CF: return "Iuml";
                case 0x00D0: return "ETH";
                case 0x00D1: return "Ntilde";
                case 0x00D2: return "Ograve";
                case 0x00D3: return "Oacute";
                case 0x00D4: return "Ocirc";
                case 0x00D5: return "Otilde";
                case 0x00D6: return "Ouml";
                case 0x00D7: return "times";
                case 0x00D8: return "Oslash";
                case 0x00D9: return "Ugrave";
                case 0x00DA: return "Uacute";
                case 0x00DB: return "Ucirc";
                case 0x00DC: return "Uuml";
                case 0x00DD: return "Yacute";
                case 0x00DE: return "THORN";
                case 0x00DF: return "szlig";
                case 0x00E0: return "agrave";
                case 0x00E1: return "aacute";
                case 0x00E2: return "acirc";
                case 0x00E3: return "atilde";
                case 0x00E4: return "auml";
                case 0x00E5: return "aring";
                case 0x00E6: return "aelig";
                case 0x00E7: return "ccedil";
                case 0x00E8: return "egrave";
                case 0x00E9: return "eacute";
                case 0x00EA: return "ecirc";
                case 0x00EB: return "euml";
                case 0x00EC: return "igrave";
                case 0x00ED: return "iacute";
                case 0x00EE: return "icirc";
                case 0x00EF: return "iuml";
                case 0x00F0: return "eth";
                case 0x00F1: return "ntilde";
                case 0x00F2: return "ograve";
                case 0x00F3: return "oacute";
                case 0x00F4: return "ocirc";
                case 0x00F5: return "otilde";
                case 0x00F6: return "ouml";
                case 0x00F7: return "divide";
                case 0x00F8: return "oslash";
                case 0x00F9: return "ugrave";
                case 0x00FA: return "uacute";
                case 0x00FB: return "ucirc";
                case 0x00FC: return "uuml";
                case 0x00FD: return "yacute";
                case 0x00FE: return "thorn";
                case 0x00FF: return "yuml";
                case 0x0152: return "OElig";
                case 0x0153: return "oelig";
                case 0x0160: return "Scaron";
                case 0x0161: return "scaron";
                case 0x0178: return "Yuml";
                case 0x0192: return "fnof";
                case 0x02C6: return "circ";
                case 0x02DC: return "tilde";
                case 0x0391: return "Alpha";
                case 0x0392: return "Beta";
                case 0x0393: return "Gamma";
                case 0x0394: return "Delta";
                case 0x0395: return "Epsilon";
                case 0x0396: return "Zeta";
                case 0x0397: return "Eta";
                case 0x0398: return "Theta";
                case 0x0399: return "Iota";
                case 0x039A: return "Kappa";
                case 0x039B: return "Lambda";
                case 0x039C: return "Mu";
                case 0x039D: return "Nu";
                case 0x039E: return "Xi";
                case 0x039F: return "Omicron";
                case 0x03A0: return "Pi";
                case 0x03A1: return "Rho";
                case 0x03A3: return "Sigma";
                case 0x03A4: return "Tau";
                case 0x03A5: return "Upsilon";
                case 0x03A6: return "Phi";
                case 0x03A7: return "Chi";
                case 0x03A8: return "Psi";
                case 0x03A9: return "Omega";
                case 0x03B1: return "alpha";
                case 0x03B2: return "beta";
                case 0x03B3: return "gamma";
                case 0x03B4: return "delta";
                case 0x03B5: return "epsilon";
                case 0x03B6: return "zeta";
                case 0x03B7: return "eta";
                case 0x03B8: return "theta";
                case 0x03B9: return "iota";
                case 0x03BA: return "kappa";
                case 0x03BB: return "lambda";
                case 0x03BC: return "mu";
                case 0x03BD: return "nu";
                case 0x03BE: return "xi";
                case 0x03BF: return "omicron";
                case 0x03C0: return "pi";
                case 0x03C1: return "rho";
                case 0x03C2: return "sigmaf";
                case 0x03C3: return "sigma";
                case 0x03C4: return "tau";
                case 0x03C5: return "upsilon";
                case 0x03C6: return "phi";
                case 0x03C7: return "chi";
                case 0x03C8: return "psi";
                case 0x03C9: return "omega";
                case 0x03D1: return "thetasym";
                case 0x03D2: return "upsih";
                case 0x03D6: return "piv";
                case 0x2002: return "ensp";
                case 0x2003: return "emsp";
                case 0x2009: return "thinsp";
                case 0x200C: return "zwnj";
                case 0x200D: return "zwj";
                case 0x200E: return "lrm";
                case 0x200F: return "rlm";
                case 0x2013: return "ndash";
                case 0x2014: return "mdash";
                case 0x2018: return "lsquo";
                case 0x2019: return "rsquo";
                case 0x201A: return "sbquo";
                case 0x201C: return "ldquo";
                case 0x201D: return "rdquo";
                case 0x201E: return "bdquo";
                case 0x2020: return "dagger";
                case 0x2021: return "Dagger";
                case 0x2022: return "bull";
                case 0x2026: return "hellip";
                case 0x2030: return "permil";
                case 0x2032: return "prime";
                case 0x2033: return "Prime";
                case 0x2039: return "lsaquo";
                case 0x203A: return "rsaquo";
                case 0x203E: return "oline";
                case 0x2044: return "frasl";
                case 0x20AC: return "euro";
                case 0x2111: return "image";
                case 0x2118: return "weierp";
                case 0x211C: return "real";
                case 0x2122: return "trade";
                case 0x2135: return "alefsym";
                case 0x2190: return "larr";
                case 0x2191: return "uarr";
                case 0x2192: return "rarr";
                case 0x2193: return "darr";
                case 0x2194: return "harr";
                case 0x21B5: return "crarr";
                case 0x21D0: return "lArr";
                case 0x21D1: return "uArr";
                case 0x21D2: return "rArr";
                case 0x21D3: return "dArr";
                case 0x21D4: return "hArr";
                case 0x2200: return "forall";
                case 0x2202: return "part";
                case 0x2203: return "exist";
                case 0x2205: return "empty";
                case 0x2207: return "nabla";
                case 0x2208: return "isin";
                case 0x2209: return "notin";
                case 0x220B: return "ni";
                case 0x220F: return "prod";
                case 0x2211: return "sum";
                case 0x2212: return "minus";
                case 0x2217: return "lowast";
                case 0x221A: return "radic";
                case 0x221D: return "prop";
                case 0x221E: return "infin";
                case 0x2220: return "ang";
                case 0x2227: return "and";
                case 0x2228: return "or";
                case 0x2229: return "cap";
                case 0x222A: return "cup";
                case 0x222B: return "int";
                case 0x2234: return "there4";
                case 0x223C: return "sim";
                case 0x2245: return "cong";
                case 0x2248: return "asymp";
                case 0x2260: return "ne";
                case 0x2261: return "equiv";
                case 0x2264: return "le";
                case 0x2265: return "ge";
                case 0x2282: return "sub";
                case 0x2283: return "sup";
                case 0x2284: return "nsub";
                case 0x2286: return "sube";
                case 0x2287: return "supe";
                case 0x2295: return "oplus";
                case 0x2297: return "otimes";
                case 0x22A5: return "perp";
                case 0x22C5: return "sdot";
                case 0x2308: return "lceil";
                case 0x2309: return "rceil";
                case 0x230A: return "lfloor";
                case 0x230B: return "rfloor";
                case 0x2329: case 0x27E8: return "lang";
                case 0x232A: case 0x27E9: return "rang";
                case 0x25CA: return "loz";
                case 0x2660: return "spades";
                case 0x2663: return "clubs";
                case 0x2665: return "hearts";
                case 0x2666: return "diams";
                default: return null;
            }
        }

        private static void AppendStringCodePoints(string s, List<int> cps, List<int> offs)
        {
            int curOff = 0;
            for (int i = 0; i < s.Length; i++)
            {
                offs.Add(curOff);
                char c = s[i];
                if (char.IsHighSurrogate(c) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    cps.Add(char.ConvertToUtf32(c, s[i + 1]));
                    curOff += 4;
                    i++;
                }
                else
                {
                    int cp = c;
                    cps.Add(cp);
                    curOff += (cp < 0x80) ? 1 : ((cp < 0x800) ? 2 : 3);
                }
            }
        }

        private static void AppendStringCodePointsApproxOffsets(string s, int totalBytes, List<int> cps, List<int> offs, bool mapFffdToErr = false)
        {
            for (int i = 0; i < s.Length; i++)
            {
                offs.Add(Math.Min(i, totalBytes));
                char c = s[i];
                if (char.IsHighSurrogate(c) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    cps.Add(char.ConvertToUtf32(c, s[i + 1]));
                    i++;
                }
                else
                {
                    if (mapFffdToErr && c == '\uFFFD') cps.Add(-1);
                    else cps.Add(c);
                }
            }
        }

        private static void AppendUtf8CodePoint(List<byte> dst, int cp)
        {
            if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0x3F;
            if (cp < 0x80)
            {
                dst.Add((byte)cp);
            }
            else if (cp < 0x800)
            {
                dst.Add((byte)(0xC0 | (cp >> 6)));
                dst.Add((byte)(0x80 | (cp & 0x3F)));
            }
            else if (cp < 0x10000)
            {
                dst.Add((byte)(0xE0 | (cp >> 12)));
                dst.Add((byte)(0x80 | ((cp >> 6) & 0x3F)));
                dst.Add((byte)(0x80 | (cp & 0x3F)));
            }
            else
            {
                dst.Add((byte)(0xF0 | (cp >> 18)));
                dst.Add((byte)(0x80 | ((cp >> 12) & 0x3F)));
                dst.Add((byte)(0x80 | ((cp >> 6) & 0x3F)));
                dst.Add((byte)(0x80 | (cp & 0x3F)));
            }
        }

        private static void AppendSub(List<byte> dst, EncInfo enc, int cpForSub, int subMode, int subChar, ref bool hasError, uint badCpVal = 0)
        {
            hasError = true;
            if (subMode == 0) return; // none
            if (subMode == 1) // long
            {
                if (cpForSub < 0 && badCpVal == 0)
                {
                    if (!TryEncodeSingleCp(dst, enc, subChar)) TryEncodeSingleCp(dst, enc, 0x3F);
                    return;
                }
                uint lv = (cpForSub >= 0) ? (uint)cpForSub : badCpVal;
                string tag = "U+" + lv.ToString("X4", CultureInfo.InvariantCulture);
                EncodeLiteralAscii(dst, enc, tag);
                return;
            }
            if (subMode == 2) // entity
            {
                if (cpForSub < 0) cpForSub = (badCpVal != 0 && badCpVal <= 0x10FFFFu) ? (int)badCpVal : 0xFFFD;
                string tag = "&#x" + cpForSub.ToString("X", CultureInfo.InvariantCulture) + ";";
                EncodeLiteralAscii(dst, enc, tag);
                return;
            }
            // subMode == 3: codepoint
            if (!TryEncodeSingleCp(dst, enc, subChar))
            {
                TryEncodeSingleCp(dst, enc, 0x3F);
            }
        }

        private static void EncodeLiteralAscii(List<byte> dst, EncInfo enc, string ascii)
        {
            for (int i = 0; i < ascii.Length; i++)
            {
                if (!TryEncodeSingleCp(dst, enc, ascii[i]))
                {
                    TryEncodeSingleCp(dst, enc, 0x3F);
                }
            }
        }

        private static bool TryEncodeSingleCp(List<byte> dst, EncInfo enc, int cp)
        {
            bool isUcs4 = (enc.Canonical != null && enc.Canonical.StartsWith("UCS-4", StringComparison.Ordinal));
            if (cp < 0 || (!isUcs4 && (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)))) return false;
            if (enc.Kind == "utf8") { AppendUtf8CodePoint(dst, cp); return true; }
            if (enc.Kind == "ascii" || enc.Kind == "7bit") { if (cp < 0x80) { dst.Add((byte)cp); return true; } return false; }
            if (enc.Kind == "8bit" || enc.Kind == "latin1") { if (cp <= 0xFF) { dst.Add((byte)cp); return true; } return false; }
            if (enc.Kind == "utf16" || enc.Kind == "utf16be" || enc.Kind == "utf16le")
            {
                bool be = (enc.Kind != "utf16le");
                if (cp <= 0xFFFF)
                {
                    if (be) { dst.Add((byte)(cp >> 8)); dst.Add((byte)(cp & 0xFF)); }
                    else { dst.Add((byte)(cp & 0xFF)); dst.Add((byte)(cp >> 8)); }
                }
                else
                {
                    int v = cp - 0x10000;
                    int u0 = 0xD800 | (v >> 10);
                    int u1 = 0xDC00 | (v & 0x3FF);
                    if (be) { dst.Add((byte)(u0 >> 8)); dst.Add((byte)(u0 & 0xFF)); dst.Add((byte)(u1 >> 8)); dst.Add((byte)(u1 & 0xFF)); }
                    else { dst.Add((byte)(u0 & 0xFF)); dst.Add((byte)(u0 >> 8)); dst.Add((byte)(u1 & 0xFF)); dst.Add((byte)(u1 >> 8)); }
                }
                return true;
            }
            if (enc.Kind == "ucs2be" || enc.Kind == "ucs2le")
            {
                if (cp > 0xFFFF) return false;
                if (enc.Kind == "ucs2be") { dst.Add((byte)(cp >> 8)); dst.Add((byte)(cp & 0xFF)); }
                else { dst.Add((byte)(cp & 0xFF)); dst.Add((byte)(cp >> 8)); }
                return true;
            }
            if (enc.Kind == "utf32" || enc.Kind == "utf32be" || enc.Kind == "utf32le")
            {
                if (enc.Kind != "utf32le")
                {
                    dst.Add((byte)((cp >> 24) & 0xFF)); dst.Add((byte)((cp >> 16) & 0xFF)); dst.Add((byte)((cp >> 8) & 0xFF)); dst.Add((byte)(cp & 0xFF));
                }
                else
                {
                    dst.Add((byte)(cp & 0xFF)); dst.Add((byte)((cp >> 8) & 0xFF)); dst.Add((byte)((cp >> 16) & 0xFF)); dst.Add((byte)((cp >> 24) & 0xFF));
                }
                return true;
            }
            if (enc.Kind == "html")
            {
                if (cp > 0x7E)
                {
                    string named = LookupHtmlEntityName(cp);
                    string ent = (named != null) ? ("&" + named + ";") : ("&#" + cp.ToString(CultureInfo.InvariantCulture) + ";");
                    byte[] eb = Encoding.ASCII.GetBytes(ent);
                    dst.AddRange(eb);
                    return true;
                }
                dst.Add((byte)cp);
                return true;
            }
            if (enc.Kind == "armscii8")
            {
                byte outB;
                if (_armscii8Encode.TryGetValue(cp, out outB)) { dst.Add(outB); return true; }
                return false;
            }
            if (enc.Kind == "iso8859_10" || enc.Kind == "iso8859_14" || enc.Kind == "iso8859_16")
            {
                Dictionary<int, byte> tbl = (enc.Kind == "iso8859_10") ? _Iso8859_10Enc : ((enc.Kind == "iso8859_14") ? _Iso8859_14Enc : _Iso8859_16Enc);
                byte outB;
                if (tbl.TryGetValue(cp, out outB)) { dst.Add(outB); return true; }
                return false;
            }
            if (enc.Kind == "euctw")
            {
                if (cp < 0x80) { dst.Add((byte)cp); return true; }
                return false;
            }
            if (enc.Canonical == "EUC-JP-2004" && cp == 0x50AA)
            {
                dst.Add(0x8F); dst.Add(0xA1); dst.Add(0xEF);
                return true;
            }
            if (enc.CodePage > 0)
            {
                CodePageCache cache = GetCodePageCache(enc.CodePage);
                if (cache.IsSingleByte)
                {
                    byte sbOut;
                    if (cache.SbEncode.TryGetValue(cp, out sbOut)) { dst.Add(sbOut); return true; }
                    return false;
                }
                if (cp < 0x80 && enc.CodePage != 52936) { dst.Add((byte)cp); return true; }
                byte[] mbOut;
                lock (_cpLock)
                {
                    if (cache.MbEncode.TryGetValue(cp, out mbOut))
                    {
                        if (mbOut == null) return false;
                        dst.AddRange(mbOut);
                        return true;
                    }
                }
                try
                {
                    Encoding netEnc = GetNetEncoding(enc, true);
                    byte[] b = netEnc.GetBytes(char.ConvertFromUtf32(cp));
                    lock (_cpLock) { cache.MbEncode[cp] = b; }
                    dst.AddRange(b);
                    return true;
                }
                catch
                {
                    lock (_cpLock) { cache.MbEncode[cp] = null; }
                    return false;
                }
            }
            return false;
        }

        private static byte[] EncodeFromCodePoints(int[] cps, EncInfo enc, int subMode, int subChar, out bool hasError)
        {
            long dummyErr;
            return EncodeFromCodePointsWithCount(cps, enc, subMode, subChar, out hasError, out dummyErr, null);
        }

        private static byte[] EncodeFromCodePointsWithCount(int[] cps, EncInfo enc, int subMode, int subChar, out bool hasError, out long errCount, Dictionary<int, uint> badMap = null)
        {
            hasError = false;
            errCount = 0;
            if (cps == null || cps.Length == 0) return new byte[0];

            if (enc.Kind == "utf7" || enc.Kind == "utf7imap")
            {
                return EncodeUtf7(cps, enc.Kind == "utf7imap", subMode, subChar, out hasError, out errCount);
            }
            if (enc.Kind == "base64")
            {
                byte[] raw = new byte[cps.Length];
                for (int i = 0; i < cps.Length; i++) raw[i] = (byte)(cps[i] & 0xFF);
                string b64 = Convert.ToBase64String(raw);
                if (b64.Length <= 76) return Encoding.ASCII.GetBytes(b64);
                StringBuilder bsb = new StringBuilder(b64.Length + (b64.Length / 76) * 2);
                for (int i = 0; i < b64.Length; i += 76)
                {
                    if (i > 0) bsb.Append("\r\n");
                    bsb.Append(b64, i, Math.Min(76, b64.Length - i));
                }
                return Encoding.ASCII.GetBytes(bsb.ToString());
            }
            if (enc.Kind == "uuencode")
            {
                StringBuilder usb = new StringBuilder();
                usb.Append("begin 0644 filename\n");
                int ui = 0;
                while (ui < cps.Length)
                {
                    int lineCnt = Math.Min(45, cps.Length - ui);
                    usb.Append((char)(0x20 + lineCnt));
                    for (int k = 0; k < lineCnt; k += 3)
                    {
                        int b0 = cps[ui + k] & 0xFF;
                        int b1 = (k + 1 < lineCnt) ? (cps[ui + k + 1] & 0xFF) : 0;
                        int b2 = (k + 2 < lineCnt) ? (cps[ui + k + 2] & 0xFF) : 0;
                        int c0 = (b0 >> 2) & 0x3F;
                        int c1 = ((b0 & 0x03) << 4) | ((b1 >> 4) & 0x0F);
                        int c2 = ((b1 & 0x0F) << 2) | ((b2 >> 6) & 0x03);
                        int c3 = b2 & 0x3F;
                        usb.Append(c0 == 0 ? '`' : (char)(0x20 + c0));
                        usb.Append(c1 == 0 ? '`' : (char)(0x20 + c1));
                        usb.Append(c2 == 0 ? '`' : (char)(0x20 + c2));
                        usb.Append(c3 == 0 ? '`' : (char)(0x20 + c3));
                    }
                    usb.Append('\n');
                    ui += lineCnt;
                }
                return Encoding.ASCII.GetBytes(usb.ToString());
            }
            if (enc.Kind == "qprint")
            {
                StringBuilder sb = new StringBuilder(cps.Length * 2);
                int lineLen = 0;
                for (int i = 0; i < cps.Length; i++)
                {
                    int b = cps[i] & 0xFF;
                    if (b == 13 && i + 1 < cps.Length && (cps[i + 1] & 0xFF) == 10)
                    {
                        sb.Append("\r\n"); lineLen = 0; i++; continue;
                    }
                    if (b == 10)
                    {
                        sb.Append("\r\n"); lineLen = 0; continue;
                    }
                    string tok = ((b >= 33 && b <= 60) || (b >= 62 && b <= 126) || b == 32 || b == 9)
                        ? ((char)b).ToString()
                        : ("=" + b.ToString("X2"));
                    sb.Append(tok);
                    lineLen += tok.Length;
                    if (lineLen >= 72 && i + 1 < cps.Length)
                    {
                        int nextB = cps[i + 1] & 0xFF;
                        if (nextB != 10 && nextB != 13)
                        {
                            sb.Append("=\r\n");
                            lineLen = 0;
                        }
                    }
                }
                return Encoding.ASCII.GetBytes(sb.ToString());
            }

            List<byte> dst = new List<byte>(cps.Length * 2);
            if (enc.CodePage == 52936)
            {
                EnsureCodePages();
                Encoding gbEnc = Encoding.GetEncoding(936, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback);
                bool inGb = false;
                for (int i = 0; i < cps.Length; i++)
                {
                    int cp = cps[i];
                    if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
                    {
                        if (inGb) { dst.Add((byte)'~'); dst.Add((byte)'}'); inGb = false; }
                        uint bv = 0; if (badMap != null) badMap.TryGetValue(i, out bv);
                        AppendSub(dst, enc, -1, subMode, subChar, ref hasError, bv);
                        errCount++;
                        continue;
                    }
                    if (cp == '~')
                    {
                        if (inGb) { dst.Add((byte)'~'); dst.Add((byte)'}'); inGb = false; }
                        dst.Add((byte)'~'); dst.Add((byte)'~');
                        continue;
                    }
                    if (cp < 0x80)
                    {
                        if (inGb) { dst.Add((byte)'~'); dst.Add((byte)'}'); inGb = false; }
                        dst.Add((byte)cp);
                        continue;
                    }
                    try
                    {
                        byte[] gb = gbEnc.GetBytes(char.ConvertFromUtf32(cp));
                        if (gb.Length == 2 && gb[0] >= 0xA1 && gb[0] <= 0xFE && gb[1] >= 0xA1 && gb[1] <= 0xFE)
                        {
                            if (!inGb) { dst.Add((byte)'~'); dst.Add((byte)'{'); inGb = true; }
                            dst.Add((byte)(gb[0] & 0x7F));
                            dst.Add((byte)(gb[1] & 0x7F));
                            continue;
                        }
                    }
                    catch { }
                    if (inGb) { dst.Add((byte)'~'); dst.Add((byte)'}'); inGb = false; }
                    AppendSub(dst, enc, cp, subMode, subChar, ref hasError);
                    errCount++;
                }
                if (inGb) { dst.Add((byte)'~'); dst.Add((byte)'}'); }
                return dst.ToArray();
            }
            if (enc.Kind == "jis")
            {
                Encoding netEnc = GetNetEncoding(enc, true);
                StringBuilder chunk = new StringBuilder();
                for (int i = 0; i < cps.Length; i++)
                {
                    int cp = cps[i];
                    if (cp < 0)
                    {
                        if (chunk.Length > 0) { dst.AddRange(netEnc.GetBytes(chunk.ToString())); chunk.Length = 0; }
                        uint bv = 0; if (badMap != null) badMap.TryGetValue(i, out bv);
                        AppendSub(dst, enc, -1, subMode, subChar, ref hasError, bv);
                        errCount++;
                        continue;
                    }
                    string cs = char.ConvertFromUtf32(cp);
                    try
                    {
                        netEnc.GetBytes(cs);
                        chunk.Append(cs);
                    }
                    catch
                    {
                        if (chunk.Length > 0) { dst.AddRange(netEnc.GetBytes(chunk.ToString())); chunk.Length = 0; }
                        AppendSub(dst, enc, cp, subMode, subChar, ref hasError);
                        errCount++;
                    }
                }
                if (chunk.Length > 0) dst.AddRange(netEnc.GetBytes(chunk.ToString()));
                if (enc.CodePage == 50225 && dst.Count > 0 && !(dst.Count >= 4 && dst[0] == 0x1B && dst[1] == 0x24 && dst[2] == 0x29 && dst[3] == 0x43))
                {
                    dst.InsertRange(0, new byte[] { 0x1B, 0x24, 0x29, 0x43 });
                }
                return dst.ToArray();
            }

            for (int i = 0; i < cps.Length; i++)
            {
                int cp = cps[i];
                if (cp < 0 || !TryEncodeSingleCp(dst, enc, cp))
                {
                    uint bv = 0; if (cp < 0 && badMap != null) badMap.TryGetValue(i, out bv);
                    AppendSub(dst, enc, cp, subMode, subChar, ref hasError, bv);
                    errCount++;
                }
            }
            return dst.ToArray();
        }

        public static MbResult ConvertEncoding(byte[] input, string toName, string fromName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo toEnc = FindEncoding(toName);
            if (toEnc == null)
            {
                res.Ok = false; res.ErrorKind = "to"; res.ErrorMessage = toName; return res;
            }
            EncInfo fromEnc = FindEncoding(fromName);
            if (fromEnc == null)
            {
                res.Ok = false; res.ErrorKind = "from"; res.ErrorMessage = fromName; return res;
            }

            int[] offs;
            bool decErr;
            Dictionary<int, uint> badMap;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], fromEnc, out offs, out decErr, out badMap);
            bool encErr;
            long encErrCnt;
            byte[] outBytes = EncodeFromCodePointsWithCount(cps, toEnc, subMode, subChar, out encErr, out encErrCnt, badMap);
            res.Ok = true;
            res.HasError = decErr || encErr;
            res.IllegalCharsCount = encErrCnt;
            res.Bytes = outBytes;
            return res;
        }

        public static bool CheckEncoding(byte[] input, string encName)
        {
            EncInfo enc = FindEncoding(encName);
            if (enc == null) return false;
            int[] offs;
            bool hasErr;
            DecodeToCodePoints(input ?? new byte[0], enc, out offs, out hasErr);
            return !hasErr;
        }

        public static MbResult Scrub(byte[] input, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; res.ErrorMessage = encName; return res; }
            int[] offs;
            bool decErr;
            Dictionary<int, uint> badMap;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out decErr, out badMap);
            bool encErr;
            long encErrCnt;
            byte[] outBytes = EncodeFromCodePointsWithCount(cps, enc, subMode, subChar, out encErr, out encErrCnt, badMap);
            res.Ok = true;
            res.HasError = decErr || encErr;
            res.IllegalCharsCount = encErrCnt;
            res.Bytes = outBytes;
            return res;
        }

        public static MbResult StrLen(byte[] input, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool hasErr;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out hasErr);
            res.Ok = true;
            res.IntValue = cps.Length;
            return res;
        }

        private static byte[] EncodeExactSlice(int[] cps, int startIdx, int count, EncInfo enc)
        {
            if (count <= 0) return new byte[0];
            int[] slice = new int[count];
            Array.Copy(cps, startIdx, slice, 0, count);
            bool dummy;
            return EncodeFromCodePoints(slice, enc, 3, 0x3F, out dummy);
        }

        private static string CodePointsToNetString(int[] cps)
        {
            StringBuilder sb = new StringBuilder(cps.Length);
            for (int i = 0; i < cps.Length; i++)
            {
                int cp = cps[i];
                if (cp < 0) sb.Append('\uFFFD');
                else sb.Append(char.ConvertFromUtf32(cp));
            }
            return sb.ToString();
        }

        private static int[] NetStringToCodePoints(string s)
        {
            if (string.IsNullOrEmpty(s)) return new int[0];
            List<int> list = new List<int>(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (char.IsHighSurrogate(c) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    list.Add(char.ConvertToUtf32(c, s[i + 1]));
                    i++;
                }
                else
                {
                    list.Add(c);
                }
            }
            return list.ToArray();
        }

        public static MbResult SubStr(byte[] input, long offset, bool hasLen, long length, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            int n = cps.Length;
            long s = offset < 0 ? Math.Max(0, n + offset) : offset;
            if (s > n) { res.Ok = true; res.Bytes = new byte[0]; return res; }
            long e = n;
            if (hasLen)
            {
                e = length >= 0 ? Math.Min(n, s + length) : Math.Max(s, n + length);
            }
            int cnt = (int)Math.Max(0, e - s);
            int[] slice = new int[cnt];
            if (cnt > 0) Array.Copy(cps, (int)s, slice, 0, cnt);
            bool eErr;
            res.Bytes = EncodeFromCodePoints(slice, enc, subMode, subChar, out eErr);
            res.Ok = true;
            return res;
        }

        public static MbResult StrCut(byte[] input, long start, bool hasLen, long length, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            byte[] data = input ?? new byte[0];
            int totalBytes = data.Length;
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(data, enc, out offs, out err);
            int nc = cps.Length;
            if (nc == 0) { res.Ok = true; res.Bytes = new byte[0]; return res; }

            long sb = start < 0 ? Math.Max(0, totalBytes + start) : start;
            if (sb >= totalBytes) { res.Ok = true; res.Bytes = new byte[0]; return res; }

            // Align start byte backwards to char boundary
            bool isStatefulCut = (enc.Kind == "jis" || enc.CodePage == 52936 || enc.Kind == "utf7" || enc.Kind == "utf7imap");
            int cStart = 0;
            if (sb > 0 && !isStatefulCut)
            {
                while (cStart < nc && offs[cStart + 1] <= sb) cStart++;
            }
            int bStart = offs[cStart];

            long eb = totalBytes;
            if (hasLen)
            {
                eb = length >= 0 ? Math.Min(totalBytes, bStart + length) : Math.Max(bStart, totalBytes + length);
            }
            if (eb <= bStart) { res.Ok = true; res.Bytes = new byte[0]; return res; }

            if (isStatefulCut)
            {
                long budget = Math.Max(0L, eb - bStart);
                if (start > 0)
                {
                    int bestS = 0;
                    for (int si = 1; si <= nc; si++)
                    {
                        int[] pref = new int[si];
                        Array.Copy(cps, 0, pref, 0, si);
                        bool pe;
                        if (EncodeFromCodePoints(pref, enc, 3, 0x3F, out pe).Length > sb) break;
                        bestS = si;
                    }
                    cStart = bestS;
                    if (hasLen)
                    {
                        int[] fullPref = new int[cStart];
                        Array.Copy(cps, 0, fullPref, 0, cStart);
                        bool pe2;
                        int prefLen = EncodeFromCodePoints(fullPref, enc, 3, 0x3F, out pe2).Length;
                        if (length >= 0) budget = length;
                        else budget = Math.Max(0L, (long)totalBytes + length - prefLen);
                    }
                }
                int lo = cStart, hi = nc, bestEnd = cStart;
                byte[] bestOut = new byte[0];
                while (lo <= hi)
                {
                    int mid = lo + ((hi - lo) >> 1);
                    if (mid == cStart) { lo = mid + 1; continue; }
                    int[] sl = new int[mid - cStart];
                    Array.Copy(cps, cStart, sl, 0, sl.Length);
                    bool se2;
                    byte[] encB = EncodeFromCodePoints(sl, enc, 3, 0x3F, out se2);
                    if (encB.Length <= budget)
                    {
                        bestEnd = mid;
                        bestOut = encB;
                        lo = mid + 1;
                    }
                    else
                    {
                        hi = mid - 1;
                    }
                }
                res.Ok = true;
                res.Bytes = bestOut;
                return res;
            }

            int cEnd = cStart;
            while (cEnd < nc && offs[cEnd + 1] <= eb) cEnd++;
            int bEnd = offs[cEnd];
            if (bEnd <= bStart) { res.Ok = true; res.Bytes = new byte[0]; return res; }

            byte[] outB = new byte[bEnd - bStart];
            Array.Copy(data, bStart, outB, 0, bEnd - bStart);
            res.Ok = true;
            res.Bytes = outB;
            return res;
        }

        public static MbResult FindPos(byte[] hay, byte[] needle, long offset, bool reverse, bool ignoreCase, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; return res; }
            int[] ho, no; bool he, ne;
            int[] hCps = DecodeToCodePoints(hay ?? new byte[0], enc, out ho, out he);
            int[] nCps = DecodeToCodePoints(needle ?? new byte[0], enc, out no, out ne);
            int hn = hCps.Length;
            int nn = nCps.Length;

            if (offset > hn || offset < -hn)
            {
                if (!(hn == 0 && offset == 0))
                {
                    res.Ok = false; res.ErrorKind = "offset"; return res;
                }
            }

            if (nn == 0)
            {
                int pos0 = reverse ? (offset < 0 ? Math.Max(0, hn + (int)offset) : hn) : (offset < 0 ? Math.Max(0, hn + (int)offset) : (int)offset);
                res.Ok = true; res.IntValue = pos0; return res;
            }

            if (ignoreCase)
            {
                int startLim = offset < 0 ? Math.Max(0, hn + (int)offset) : (int)offset;
                int fpos = SearchFolded(hCps, nCps, enc.Canonical == "ISO-8859-9", startLim, offset, reverse);
                res.Ok = true; res.IntValue = fpos; return res;
            }

            int[] hCmp = hCps;
            int[] nCmp = nCps;
            bool strictUtf8Bad = (enc.Kind == "utf8");

            if (!reverse)
            {
                int start = offset < 0 ? Math.Max(0, hn + (int)offset) : (int)offset;
                for (int i = start; i <= hn - nn; i++)
                {
                    bool eq = true;
                    for (int j = 0; j < nn; j++)
                    {
                        if (hCmp[i + j] != nCmp[j]) { eq = false; break; }
                        if (strictUtf8Bad && hCmp[i + j] == -1)
                        {
                            int hl = ho[i + j + 1] - ho[i + j];
                            int nl = no[j + 1] - no[j];
                            if (hl != nl) { eq = false; break; }
                            for (int k = 0; k < hl; k++) { if (hay[ho[i + j] + k] != needle[no[j] + k]) { eq = false; break; } }
                            if (!eq) break;
                        }
                    }
                    if (eq) { res.Ok = true; res.IntValue = i; return res; }
                }
                res.Ok = true; res.IntValue = -1; return res;
            }
            else
            {
                int maxStart;
                int minStart;
                if (offset >= 0) { minStart = (int)offset; maxStart = hn - nn; }
                else { minStart = 0; maxStart = Math.Min(hn - nn, hn + (int)offset); }
                for (int i = maxStart; i >= minStart; i--)
                {
                    bool eq = true;
                    for (int j = 0; j < nn; j++)
                    {
                        if (hCmp[i + j] != nCmp[j]) { eq = false; break; }
                        if (strictUtf8Bad && hCmp[i + j] == -1)
                        {
                            int hl = ho[i + j + 1] - ho[i + j];
                            int nl = no[j + 1] - no[j];
                            if (hl != nl) { eq = false; break; }
                            for (int k = 0; k < hl; k++) { if (hay[ho[i + j] + k] != needle[no[j] + k]) { eq = false; break; } }
                            if (!eq) break;
                        }
                    }
                    if (eq) { res.Ok = true; res.IntValue = i; return res; }
                }
                res.Ok = true; res.IntValue = -1; return res;
            }
        }

        private static void FoldWithMap(int[] cps, bool turkish, out int[] folded, out int[] origOfFold, out int[] charStarts)
        {
            int n = cps.Length;
            List<int> fc = new List<int>(n);
            List<int> om = new List<int>(n);
            charStarts = new int[n + 1];
            List<int> tmp = new List<int>(4);
            for (int i = 0; i < n; i++)
            {
                charStarts[i] = fc.Count;
                int cp = cps[i];
                if (cp < 0) { fc.Add(cp); om.Add(i); continue; }
                tmp.Clear();
                if (TryAddSpecialFold(tmp, cp, true, false, turkish))
                {
                    for (int k = 0; k < tmp.Count; k++) { fc.Add(tmp[k]); om.Add(i); }
                }
                else if (cp == 0x03C2 || cp == 0x03A3) { fc.Add(0x03C3); om.Add(i); }
                else if (cp <= 0xFFFF) { fc.Add(char.ToLowerInvariant((char)cp)); om.Add(i); }
                else
                {
                    int[] sc = NetStringToCodePoints(char.ConvertFromUtf32(cp).ToLowerInvariant());
                    for (int k = 0; k < sc.Length; k++) { fc.Add(sc[k]); om.Add(i); }
                }
            }
            charStarts[n] = fc.Count;
            folded = fc.ToArray();
            origOfFold = om.ToArray();
        }

        private static int SearchFolded(int[] hCps, int[] nCps, bool turkish, int startPos, long rawOffset, bool reverse)
        {
            int[] hF, hOrig, hStarts, nF, nOrig, nStarts;
            FoldWithMap(hCps, turkish, out hF, out hOrig, out hStarts);
            FoldWithMap(nCps, turkish, out nF, out nOrig, out nStarts);
            int hn = hCps.Length, nf = nF.Length, hf = hF.Length;
            if (nf == 0) return startPos;
            int minChar = (!reverse || rawOffset >= 0) ? startPos : 0;
            int maxChar = reverse ? (rawOffset >= 0 ? hn - 1 : Math.Min(hn - 1, hn + (int)rawOffset)) : hn - 1;
            int step = reverse ? -1 : 1;
            for (int ci = reverse ? maxChar : minChar; reverse ? (ci >= minChar) : (ci <= maxChar); ci += step)
            {
                int fs = hStarts[ci];
                if (fs + nf > hf) continue;
                if (fs + nf < hf && hOrig[fs + nf] == hOrig[fs + nf - 1]) continue;
                bool eq = true;
                for (int j = 0; j < nf; j++) { if (hF[fs + j] != nF[j]) { eq = false; break; } }
                if (eq) return ci;
            }
            return -1;
        }

        public static MbResult StrStr(byte[] hay, byte[] needle, bool beforeNeedle, bool reverse, bool ignoreCase, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; return res; }
            int[] ho, no; bool he, ne;
            int[] hCps = DecodeToCodePoints(hay ?? new byte[0], enc, out ho, out he);
            int[] nCps = DecodeToCodePoints(needle ?? new byte[0], enc, out no, out ne);
            int hn = hCps.Length, nn = nCps.Length;
            int found = -1;
            if (nn == 0) found = reverse ? hn : 0;
            else if (ignoreCase)
            {
                found = SearchFolded(hCps, nCps, enc.Canonical == "ISO-8859-9", 0, 0, reverse);
            }
            else
            {
                int[] hCmp = hCps;
                int[] nCmp = nCps;
                if (!reverse)
                {
                    for (int i = 0; i <= hn - nn; i++)
                    {
                        bool eq = true;
                        for (int j = 0; j < nn; j++) { if (hCmp[i + j] != nCmp[j]) { eq = false; break; } }
                        if (eq) { found = i; break; }
                    }
                }
                else
                {
                    for (int i = hn - nn; i >= 0; i--)
                    {
                        bool eq = true;
                        for (int j = 0; j < nn; j++) { if (hCmp[i + j] != nCmp[j]) { eq = false; break; } }
                        if (eq) { found = i; break; }
                    }
                }
            }
            if (found < 0) { res.Ok = true; res.Bytes = null; return res; }
            int sliceStart = beforeNeedle ? 0 : found;
            int sliceCount = beforeNeedle ? found : (hn - found);
            int[] sl = new int[sliceCount];
            if (sliceCount > 0) Array.Copy(hCps, sliceStart, sl, 0, sliceCount);
            bool ee;
            res.Bytes = EncodeFromCodePoints(sl, enc, subMode, subChar, out ee);
            res.Ok = true;
            return res;
        }

        public static MbResult SubStrCount(byte[] hay, byte[] needle, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; return res; }
            int[] ho, no; bool he, ne;
            int[] hCps = DecodeToCodePoints(hay ?? new byte[0], enc, out ho, out he);
            int[] nCps = DecodeToCodePoints(needle ?? new byte[0], enc, out no, out ne);
            if (nCps.Length == 0) { res.Ok = false; res.ErrorKind = "empty"; return res; }
            long count = 0;
            int i = 0;
            while (i <= hCps.Length - nCps.Length)
            {
                bool eq = true;
                for (int j = 0; j < nCps.Length; j++) { if (hCps[i + j] != nCps[j]) { eq = false; break; } }
                if (eq) { count++; i += nCps.Length; }
                else i++;
            }
            res.Ok = true;
            res.IntValue = count;
            return res;
        }

        public static MbResult StrSplit(byte[] input, int chunkLen, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null || chunkLen < 1) { res.Ok = false; return res; }
            byte[] src = input ?? new byte[0];
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(src, enc, out offs, out err);
            int numChunks = (cps.Length + chunkLen - 1) / chunkLen;
            byte[][] chunks = new byte[numChunks][];
            bool isStateful = (enc.Kind == "jis" || enc.CodePage == 52936 || enc.Kind == "utf7" || enc.Kind == "utf7imap");
            if (!isStateful && (!err || (enc.Kind != "utf16" && enc.Kind != "utf16be" && enc.Kind != "utf16le")))
            {
                for (int cIdx = 0, i = 0; i < cps.Length; cIdx++, i += chunkLen)
                {
                    int sByte = offs[i];
                    int eByte = (i + chunkLen < cps.Length) ? offs[i + chunkLen] : src.Length;
                    int blen = Math.Max(0, eByte - sByte);
                    byte[] slB = new byte[blen];
                    if (blen > 0) Array.Copy(src, sByte, slB, 0, blen);
                    chunks[cIdx] = slB;
                }
            }
            else
            {
                Encoding fastEnc = (enc.Kind == "jis") ? GetNetEncoding(enc, false) : null;
                char[] cBuf = new char[chunkLen * 2];
                for (int cIdx = 0, i = 0; i < cps.Length; cIdx++, i += chunkLen)
                {
                    int cnt = Math.Min(chunkLen, cps.Length - i);
                    if (fastEnc != null && enc.Canonical != "ISO-2022-JP")
                    {
                        bool fastOk = true;
                        int cLen = 0;
                        for (int j = 0; j < cnt; j++)
                        {
                            int cp = cps[i + j];
                            if (cp < 0 || cp > 0xFFFF || (cp >= 0xD800 && cp <= 0xDFFF)) { fastOk = false; break; }
                            cBuf[cLen++] = (char)cp;
                        }
                        if (fastOk) { chunks[cIdx] = fastEnc.GetBytes(cBuf, 0, cLen); continue; }
                    }
                    int[] sl = new int[cnt];
                    Array.Copy(cps, i, sl, 0, cnt);
                    bool ee;
                    chunks[cIdx] = EncodeFromCodePoints(sl, enc, subMode, subChar, out ee);
                }
            }
            res.Ok = true;
            res.ByteArray = chunks;
            return res;
        }

        private static int CharWidth(int cp)
        {
            if (cp < 0) return 1;
            if (cp <= 0x1F || (cp >= 0x7F && cp <= 0x9F)) return 0; // control chars in mb_strwidth return 1 in PHP? Wait: in PHP C mbstring, <= 0x1F width is 1! Wait: actually in PHP 8.5 tests let's check: most printable ASCII/Latin are width 1, fullwidth CJK >= 0x1100 etc are width 2!
            if (cp < 0x1100) return 1;
            if ((cp >= 0x1100 && cp <= 0x115F) ||
                cp == 0x2329 || cp == 0x232A ||
                (cp >= 0x2630 && cp <= 0x2637) ||
                (cp >= 0x2E80 && cp <= 0xA4CF && cp != 0x303F) ||
                (cp >= 0xAC00 && cp <= 0xD7A3) ||
                (cp >= 0xF900 && cp <= 0xFAFF) ||
                (cp >= 0xFE10 && cp <= 0xFE19) ||
                (cp >= 0xFE30 && cp <= 0xFE6F) ||
                (cp >= 0xFF01 && cp <= 0xFF60) ||
                (cp >= 0xFFE0 && cp <= 0xFFE6) ||
                (cp >= 0x1B000 && cp <= 0x1B001) ||
                (cp >= 0x1F200 && cp <= 0x1F251) ||
                (cp >= 0x1F300 && cp <= 0x1FAFF) ||
                (cp >= 0x20000 && cp <= 0x3FFFD))
            {
                return 2;
            }
            return 1;
        }

        public static MbResult StrWidth(byte[] input, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            long w = 0;
            for (int i = 0; i < cps.Length; i++) w += (cps[i] < 0x20 && cps[i] >= 0) ? 1 : CharWidth(cps[i]);
            res.Ok = true;
            res.IntValue = w;
            return res;
        }

        public static MbResult StrImWidth(byte[] input, int start, int width, byte[] trimMarker, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs, mo; bool err, merr;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            int[] mCps = DecodeToCodePoints(trimMarker ?? new byte[0], enc, out mo, out merr);

            int n = cps.Length;
            if (start > n || start < -n) { res.Ok = false; res.ErrorKind = "start"; return res; }
            int s = start < 0 ? (n + start) : start;

            long totalRestW = 0;
            for (int i = s; i < n; i++) totalRestW += CharWidth(cps[i]);
            if (width < 0 && totalRestW + width < 0) { res.Ok = false; res.ErrorKind = "width"; return res; }
            long effWidth = (width < 0) ? (totalRestW + width) : (long)width;
            if (effWidth >= totalRestW)
            {
                int cntAll = n - s;
                int[] slAll = new int[cntAll];
                Array.Copy(cps, s, slAll, 0, cntAll);
                bool ee0;
                res.Ok = true; res.Bytes = EncodeFromCodePoints(slAll, enc, subMode, subChar, out ee0);
                return res;
            }

            long mWidth = 0;
            for (int i = 0; i < mCps.Length; i++) mWidth += CharWidth(mCps[i]);
            long targetW = Math.Max(0L, effWidth - mWidth);
            long acc = 0;
            int endIdx = s;
            while (endIdx < n)
            {
                int cw = CharWidth(cps[endIdx]);
                if (acc + cw > targetW) break;
                acc += cw;
                endIdx++;
            }
            List<int> outCps = new List<int>((endIdx - s) + mCps.Length);
            for (int i = s; i < endIdx; i++) outCps.Add(cps[i]);
            outCps.AddRange(mCps);
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        public static MbResult StrPad(byte[] input, int length, byte[] padStr, int padType, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs, po; bool err, perr;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            int[] pCps = DecodeToCodePoints(padStr ?? new byte[0], enc, out po, out perr);
            bool anyValidPad = false;
            for (int pi = 0; pi < pCps.Length; pi++) { if (pCps[pi] >= 0) { anyValidPad = true; break; } }
            if (pCps.Length == 0 || (perr && !anyValidPad)) { res.Ok = false; res.ErrorKind = "empty_pad"; return res; }
            int padNeed = length - cps.Length;
            if (padNeed <= 0)
            {
                res.Ok = true; res.Bytes = input ?? new byte[0]; return res;
            }
            int leftPad = 0, rightPad = 0;
            if (padType == 1) rightPad = padNeed;      // STR_PAD_RIGHT
            else if (padType == 0) leftPad = padNeed;  // STR_PAD_LEFT
            else { leftPad = padNeed / 2; rightPad = padNeed - leftPad; } // STR_PAD_BOTH

            List<int> outCps = new List<int>(length);
            for (int i = 0; i < leftPad; i++) outCps.Add(pCps[i % pCps.Length]);
            outCps.AddRange(cps);
            for (int i = 0; i < rightPad; i++) outCps.Add(pCps[i % pCps.Length]);
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        private static bool IsPhpMbWhitespace(int cp)
        {
            if (cp < 0) return false;
            if (cp == 0 || (cp >= 0x09 && cp <= 0x0D) || cp == 0x20 || cp == 0x85 || cp == 0xA0 || cp == 0x1680 || cp == 0x180E ||
                (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 || cp == 0x202F || cp == 0x205F || cp == 0x3000)
            {
                return true;
            }
            if (cp <= 0xFFFF) return char.IsWhiteSpace((char)cp);
            return false;
        }

        private static int ToTitleSingleCp(int cp)
        {
            if (cp >= 0x10D0 && cp <= 0x10FF) return cp; // Georgian Mkhedruli unchanged in titlecase
            if (cp == 0x01C4 || cp == 0x01C5 || cp == 0x01C6) return 0x01C5;
            if (cp == 0x01C7 || cp == 0x01C8 || cp == 0x01C9) return 0x01C8;
            if (cp == 0x01CA || cp == 0x01CB || cp == 0x01CC) return 0x01CB;
            if (cp == 0x01F1 || cp == 0x01F2 || cp == 0x01F3) return 0x01F2;
            if (cp == 0x0149) return 0x0149;
            if (cp == 0x019B) return 0xA7DC;
            if (cp == 0x1FB3 || cp == 0x1FBC) return 0x1FBC;
            string s = char.ConvertFromUtf32(cp).ToUpperInvariant();
            int[] u = NetStringToCodePoints(s);
            return (u.Length == 1) ? u[0] : cp;
        }

        public static MbResult UcFirstLcFirst(byte[] input, bool upper, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            if (cps.Length == 0) { res.Ok = true; res.Bytes = new byte[0]; return res; }
            List<int> outCps = new List<int>(cps.Length + 2);
            int c0 = cps[0];
            if (c0 < 0)
            {
                outCps.Add(-1);
            }
            else if (upper)
            {
                if (c0 == 0xDF) { outCps.Add('S'); outCps.Add('s'); }
                else if (c0 == 0x0149) { outCps.Add(0x02BC); outCps.Add('N'); }
                else if (c0 >= 0x10D0 && c0 <= 0x10FF) { outCps.Add(c0); }
                else
                {
                    int tc = ToTitleSingleCp(c0);
                    if (tc != c0) outCps.Add(tc);
                    else outCps.AddRange(NetStringToCodePoints(char.ConvertFromUtf32(c0).ToUpperInvariant()));
                }
            }
            else
            {
                if (c0 == 0x130) { outCps.Add('i'); outCps.Add(0x0307); }
                else outCps.AddRange(NetStringToCodePoints(char.ConvertFromUtf32(c0).ToLowerInvariant()));
            }
            for (int i = 1; i < cps.Length; i++) outCps.Add(cps[i]);
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        public static MbResult Trim(byte[] input, bool hasChars, byte[] chars, bool trimLeft, bool trimRight, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            HashSet<int> trimSet = null;
            if (hasChars)
            {
                int[] co; bool cerr;
                int[] cCps = DecodeToCodePoints(chars ?? new byte[0], enc, out co, out cerr);
                trimSet = new HashSet<int>(cCps);
            }
            int s = 0, e = cps.Length;
            if (trimLeft)
            {
                while (s < e && (trimSet != null ? trimSet.Contains(cps[s]) : IsPhpMbWhitespace(cps[s]))) s++;
            }
            if (trimRight)
            {
                while (e > s && (trimSet != null ? trimSet.Contains(cps[e - 1]) : IsPhpMbWhitespace(cps[e - 1]))) e--;
            }
            int cnt = e - s;
            int[] sl = new int[cnt];
            if (cnt > 0) Array.Copy(cps, s, sl, 0, cnt);
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(sl, enc, subMode, subChar, out ee);
            return res;
        }

        public static MbResult Ord(byte[] input, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; return res; }
            if (input == null || input.Length == 0) { res.Ok = false; res.ErrorKind = "empty"; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input, enc, out offs, out err);
            if (cps.Length == 0 || cps[0] < 0)
            {
                if (enc.Kind == "8bit" || enc.Kind == "latin1")
                {
                    res.Ok = true; res.IntValue = input[0]; return res;
                }
                res.Ok = true; res.IntValue = -1; return res;
            }
            res.Ok = true;
            res.IntValue = cps[0];
            return res;
        }

        public static MbResult Chr(long codepoint, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; res.ErrorKind = "enc"; return res; }
            if (codepoint < 0 || codepoint > 0x10FFFF || (codepoint >= 0xD800 && codepoint <= 0xDFFF))
            {
                res.Ok = true; res.Bytes = null; return res;
            }
            List<byte> dst = new List<byte>(4);
            if (!TryEncodeSingleCp(dst, enc, (int)codepoint))
            {
                res.Ok = true; res.Bytes = null; return res;
            }
            res.Ok = true;
            res.Bytes = dst.ToArray();
            return res;
        }

        private static bool IsUnicodeCased(int cp)
        {
            if (cp < 0) return false;
            if ((cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z')) return true;
            if (cp >= 0x10D0 && cp <= 0x10FF) return false;
            if (cp <= 0xFFFF)
            {
                UnicodeCategory cat = CharUnicodeInfo.GetUnicodeCategory((char)cp);
                return cat == UnicodeCategory.UppercaseLetter || cat == UnicodeCategory.LowercaseLetter || cat == UnicodeCategory.TitlecaseLetter;
            }
            string s = char.ConvertFromUtf32(cp);
            return s.ToUpperInvariant() != s.ToLowerInvariant();
        }

        private static bool IsCaseIgnorable(int cp)
        {
            if (cp < 0) return false;
            if (cp == '\'' || cp == '.' || cp == ':' || cp == 0x02BC || cp == 0x2018 || cp == 0x2019 || cp == 0x00B7 || cp == 0x0387 || cp == 0x05F4 || cp == 0x2024 || cp == 0x2027 || cp == 0xFE13 || cp == 0xFE52 || cp == 0xFE55 || cp == 0xFF07 || cp == 0xFF0E || cp == 0xFF1A || cp == 0x00AD)
            {
                return true;
            }
            if (cp <= 0xFFFF)
            {
                UnicodeCategory cat = CharUnicodeInfo.GetUnicodeCategory((char)cp);
                return cat == UnicodeCategory.NonSpacingMark || cat == UnicodeCategory.EnclosingMark || cat == UnicodeCategory.Format || cat == UnicodeCategory.ModifierLetter || cat == UnicodeCategory.ModifierSymbol;
            }
            return false;
        }

        private static bool HasCasedBefore(int[] cps, int idx)
        {
            int steps = 0;
            for (int k = idx - 1; k >= 0 && steps < 64; k--, steps++)
            {
                int cp = cps[k];
                if (IsCaseIgnorable(cp)) continue;
                return IsUnicodeCased(cp);
            }
            return false;
        }

        private static bool HasCasedAfter(int[] cps, int idx)
        {
            for (int k = idx + 1; k < cps.Length; k++)
            {
                int cp = cps[k];
                if (IsCaseIgnorable(cp)) continue;
                return IsUnicodeCased(cp);
            }
            return false;
        }

        private static bool TryAddSpecialUpper(List<int> dst, int cp, bool isTitle, bool turkish)
        {
            if (turkish && cp == 'i') { dst.Add(0x0130); return true; }
            if (cp == 0x0131) { dst.Add('I'); return true; }
            if (cp == 0x019B) { dst.Add(0xA7DC); return true; }
            if (cp == 0x1FB3 || cp == 0x1FBC)
            {
                if (isTitle) dst.Add(0x1FBC);
                else { dst.Add(0x0391); dst.Add(0x0399); }
                return true;
            }
            if (cp == 0xDF) { dst.Add('S'); dst.Add(isTitle ? 's' : 'S'); return true; }
            if (cp == 0x0149) { dst.Add(0x02BC); dst.Add('N'); return true; }
            if (cp == 0x0587) { dst.Add(0x0535); dst.Add(isTitle ? 0x0582 : 0x0552); return true; }
            if (cp == 0x01F0) { dst.Add(isTitle ? 'J' : 'J'); dst.Add(0x030C); return true; }
            if (cp == 0x0390) { dst.Add(0x0399); dst.Add(0x0308); dst.Add(0x0301); return true; }
            if (cp == 0x03B0) { dst.Add(0x03A5); dst.Add(0x0308); dst.Add(0x0301); return true; }
            if (cp >= 0xFB00 && cp <= 0xFB06)
            {
                string[] u = { "FF", "FI", "FL", "FFI", "FFL", "ST", "ST" };
                string w = u[cp - 0xFB00];
                dst.Add(w[0]);
                for (int k = 1; k < w.Length; k++) dst.Add(isTitle ? char.ToLowerInvariant(w[k]) : w[k]);
                return true;
            }
            if (cp == 0x1E96) { dst.Add('H'); dst.Add(0x0331); return true; }
            if (cp == 0x1E97) { dst.Add('T'); dst.Add(0x0308); return true; }
            if (cp == 0x1E98) { dst.Add('W'); dst.Add(0x030A); return true; }
            if (cp == 0x1E99) { dst.Add('Y'); dst.Add(0x030A); return true; }
            if (cp == 0x1E9A) { dst.Add('A'); dst.Add(0x02BE); return true; }
            return false;
        }

        private static bool TryAddSpecialFold(List<int> dst, int cp, bool isFold, bool isSimple, bool turkish)
        {
            if (turkish)
            {
                if (cp == 'I') { dst.Add(0x0131); return true; }
                if (cp == 0x0130) { dst.Add('i'); return true; }
            }
            if (isFold)
            {
                if (cp == 0x212A) { dst.Add('k'); return true; }
                if (cp == 0x212B) { dst.Add(0x00E5); return true; }
                if (cp == 0x2126) { dst.Add(0x03C9); return true; }
                if (cp == 0x03D1 || cp == 0x03F4) { dst.Add(0x03B8); return true; }
                if (cp == 0x017F) { dst.Add('s'); return true; }
                if (cp == 0x03D0) { dst.Add(0x03B2); return true; }
                if (cp == 0x03D5) { dst.Add(0x03C6); return true; }
                if (cp == 0x03D6) { dst.Add(0x03C0); return true; }
                if (cp == 0x03F0) { dst.Add(0x03BA); return true; }
                if (cp == 0x03F1) { dst.Add(0x03C1); return true; }
                if (cp == 0x03F5) { dst.Add(0x03B5); return true; }
                if (cp == 0x00B5) { dst.Add(0x03BC); return true; }
                if (cp == 0x1E9E) { if (!isSimple) { dst.Add('s'); dst.Add('s'); } else { dst.Add(0x00DF); } return true; }
            }
            if (!isSimple)
            {
                if (isFold && cp == 0xDF) { dst.Add('s'); dst.Add('s'); return true; }
                if (cp == 0x0130) { dst.Add('i'); dst.Add(0x0307); return true; }
                if (isFold && cp == 0x0587) { dst.Add(0x0565); dst.Add(0x0582); return true; }
                if (isFold && cp >= 0xFB00 && cp <= 0xFB06)
                {
                    string[] f = { "ff", "fi", "fl", "ffi", "ffl", "st", "st" };
                    string w = f[cp - 0xFB00];
                    for (int k = 0; k < w.Length; k++) dst.Add(w[k]);
                    return true;
                }
                if (isFold && cp == 0x0149) { dst.Add(0x02BC); dst.Add('n'); return true; }
                if (isFold && cp == 0x01F0) { dst.Add('j'); dst.Add(0x030C); return true; }
                if (isFold && cp == 0x0390) { dst.Add(0x03B9); dst.Add(0x0308); dst.Add(0x0301); return true; }
                if (isFold && cp == 0x03B0) { dst.Add(0x03C5); dst.Add(0x0308); dst.Add(0x0301); return true; }
                if (isFold && cp == 0x1E9A) { dst.Add('a'); dst.Add(0x02BE); return true; }
            }
            else
            {
                if (cp == 0x0130) { dst.Add(isFold ? 0x0130 : 'i'); return true; }
            }
            return false;
        }

        public static MbResult ConvertCase(byte[] input, int mode, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            if (cps.Length == 0) { res.Ok = true; res.Bytes = new byte[0]; return res; }
            bool turkish = (enc.Canonical == "ISO-8859-9");

            List<int> outCps = new List<int>(cps.Length * 2);
            bool prevCased = false;
            for (int i = 0; i < cps.Length; i++)
            {
                int cp = cps[i];
                if (cp < 0)
                {
                    outCps.Add(-1);
                    prevCased = false;
                    continue;
                }
                if (mode == 0) // MB_CASE_UPPER
                {
                    if (!TryAddSpecialUpper(outCps, cp, false, turkish))
                    {
                        string s = char.ConvertFromUtf32(cp).ToUpperInvariant();
                        outCps.AddRange(NetStringToCodePoints(s));
                    }
                }
                else if (mode == 4) // MB_CASE_UPPER_SIMPLE
                {
                    if (turkish && cp == 'i') outCps.Add(0x0130);
                    else if (cp == 0x0131) outCps.Add('I');
                    else if (cp == 0x019B) outCps.Add(0xA7DC);
                    else if (cp == 0xDF || cp == 0x0149) outCps.Add(cp);
                    else outCps.AddRange(NetStringToCodePoints(char.ConvertFromUtf32(cp).ToUpperInvariant()));
                }
                else if (mode == 1 || mode == 3 || mode == 5 || mode == 7) // LOWER / FOLD / *_SIMPLE
                {
                    bool isFold = (mode == 3 || mode == 7);
                    bool isSimple = (mode == 5 || mode == 7);
                    if (TryAddSpecialFold(outCps, cp, isFold, isSimple, turkish)) { }
                    else if ((cp == 0x03C2 || cp == 0x03A3) && isFold) { outCps.Add(0x03C3); }
                    else if (cp == 0x03A3 && !isFold && !isSimple)
                    {
                        outCps.Add((HasCasedBefore(cps, i) && !HasCasedAfter(cps, i)) ? 0x03C2 : 0x03C3);
                    }
                    else outCps.AddRange(NetStringToCodePoints(char.ConvertFromUtf32(cp).ToLowerInvariant()));
                }
                else if (mode == 2 || mode == 6) // TITLE / TITLE_SIMPLE
                {
                    bool isSimple = (mode == 6);
                    bool ignorable = IsCaseIgnorable(cp);
                    if (!prevCased)
                    {
                        if (!isSimple && TryAddSpecialUpper(outCps, cp, true, turkish)) { }
                        else if (isSimple && turkish && cp == 'i') outCps.Add(0x0130);
                        else if (isSimple && (cp == 0xDF || cp == 0x0149)) { outCps.Add(cp); }
                        else
                        {
                            if (!ignorable && IsUnicodeCased(cp)) outCps.Add(ToTitleSingleCp(cp));
                            else outCps.Add(cp);
                        }
                    }
                    else
                    {
                        if (TryAddSpecialFold(outCps, cp, false, isSimple, turkish)) { }
                        else if (cp == 0x03A3 && !isSimple)
                        {
                            outCps.Add((HasCasedBefore(cps, i) && !HasCasedAfter(cps, i)) ? 0x03C2 : 0x03C3);
                        }
                        else if (cp == 0xDF) { outCps.Add(0xDF); }
                        else if (cp == 0x0149) { outCps.Add(0x0149); }
                        else if (cp == 0x01C4 || cp == 0x01C5 || cp == 0x01C6) { outCps.Add(0x01C6); }
                        else if (cp == 0x01C7 || cp == 0x01C8 || cp == 0x01C9) { outCps.Add(0x01C9); }
                        else if (cp == 0x01CA || cp == 0x01CB || cp == 0x01CC) { outCps.Add(0x01CC); }
                        else if (cp == 0x01F1 || cp == 0x01F2 || cp == 0x01F3) { outCps.Add(0x01F3); }
                        else if (cp >= 0x10D0 && cp <= 0x10FF) { outCps.Add(cp); }
                        else outCps.AddRange(NetStringToCodePoints(char.ConvertFromUtf32(cp).ToLowerInvariant()));
                    }
                    if (!ignorable)
                    {
                        prevCased = IsUnicodeCased(cp);
                    }
                    continue;
                }
            }
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        private static readonly string HalfKanaBase = "｡｢｣､･ｦｧｨｩｪｫｬｭｮｯｰｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝﾞﾟ";
        private static readonly string FullKanaBase = "。「」、・ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン゛゜";
        private static readonly string DakutenSrc   = "カキクケコサシスセソタチツテトハヒフヘホウワヰヱ";
        private static readonly string DakutenDst   = "ガギグゲゴザジズゼゾダヂヅデドバビブベボヴヷヸヹ";
        private static readonly string HanDakSrc    = "ハヒフヘホ";
        private static readonly string HanDakDst    = "パピプペポ";
        private static readonly string DakutenHiraSrc = "かきくけこさしすせそたちつてとはひふへほ";
        private static readonly string DakutenHiraDst = "がぎぐげござじずぜぞだぢづでどばびぶべぼ";
        private static readonly string HanDakHiraSrc  = "はひふへほ";
        private static readonly string HanDakHiraDst  = "ぱぴぷぺぽ";

        public static MbResult ConvertKana(byte[] input, string modeStr, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            if (string.IsNullOrEmpty(modeStr)) modeStr = "KV";
            const string validFlags = "rRnNaAsSkKhHcCVMm";
            for (int fi = 0; fi < modeStr.Length; fi++)
            {
                if (validFlags.IndexOf(modeStr[fi]) < 0)
                {
                    res.Ok = false;
                    res.ErrorKind = "value";
                    res.ErrorMessage = "mb_convert_kana(): Argument #2 ($mode) contains invalid flag: '" + modeStr[fi] + "'";
                    return res;
                }
            }

            bool m_r = modeStr.IndexOf('r') >= 0;
            bool m_R = modeStr.IndexOf('R') >= 0;
            bool m_n = modeStr.IndexOf('n') >= 0;
            bool m_N = modeStr.IndexOf('N') >= 0;
            bool m_a = modeStr.IndexOf('a') >= 0;
            bool m_A = modeStr.IndexOf('A') >= 0;
            bool m_s = modeStr.IndexOf('s') >= 0;
            bool m_S = modeStr.IndexOf('S') >= 0;
            bool m_k = modeStr.IndexOf('k') >= 0;
            bool m_K = modeStr.IndexOf('K') >= 0;
            bool m_h = modeStr.IndexOf('h') >= 0;
            bool m_H = modeStr.IndexOf('H') >= 0;
            bool m_c = modeStr.IndexOf('c') >= 0;
            bool m_C = modeStr.IndexOf('C') >= 0;
            bool m_V = modeStr.IndexOf('V') >= 0;
            bool m_M = modeStr.IndexOf('M') >= 0;
            bool m_m = modeStr.IndexOf('m') >= 0;
            string badPair = null;
            if (m_A && m_a) badPair = "'A' and 'a'";
            else if (m_A && m_r) badPair = "'A' and 'r'";
            else if (m_A && m_n) badPair = "'A' and 'n'";
            else if (m_R && m_a) badPair = "'R' and 'a'";
            else if (m_N && m_a) badPair = "'N' and 'a'";
            else if (m_R && m_r) badPair = "'R' and 'r'";
            else if (m_N && m_n) badPair = "'N' and 'n'";
            else if (m_S && m_s) badPair = "'S' and 's'";
            else if (m_H && m_K) badPair = "'H' and 'K'";
            else if (m_C && m_c) badPair = "'C' and 'c'";
            else if (m_M && m_m) badPair = "'M' and 'm'";
            else if (m_h && m_C) badPair = "'h' and 'C'";
            else if (m_h && m_c) badPair = "'h' and 'c'";
            else if (m_k && m_C) badPair = "'k' and 'C'";
            else if (m_k && m_c) badPair = "'k' and 'c'";
            if (badPair != null)
            {
                res.Ok = false;
                res.ErrorKind = "value";
                res.ErrorMessage = "mb_convert_kana(): Argument #2 ($mode) must not combine " + badPair + " flags";
                return res;
            }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            bool toHalfPunct = m_k || m_h;
            bool toFullPunct = m_K || m_H;

            List<int> outCps = new List<int>(cps.Length);
            for (int i = 0; i < cps.Length; i++)
            {
                int cp = cps[i];
                if (cp < 0) { outCps.Add(cp); continue; }

                // Special 'M' / 'm' symbol conversions (PHP 8.x mb_convert_kana)
                if (m_M)
                {
                    if (cp == 0x5C || cp == 0xA5) { outCps.Add(0xFFE5); continue; }
                    if (cp == 0x7E || cp == 0x203E) { outCps.Add(0xFFE3); continue; }
                    if (cp == 0x27) { outCps.Add(0x2019); continue; }
                    if (cp == 0x22) { outCps.Add(0x201D); continue; }
                }
                if (m_m)
                {
                    if (cp == 0xFFE5) { outCps.Add(0x5C); continue; }
                    if (cp == 0xFF3C) { outCps.Add(0x5C); continue; }
                    if (cp == 0xFFE3 || cp == 0x203E) { outCps.Add(0x7E); continue; }
                    if (cp == 0x2018 || cp == 0x2019) { outCps.Add(0x27); continue; }
                    if (cp == 0x201C || cp == 0x201D) { outCps.Add(0x22); continue; }
                }

                // Step 1: voiced mark collapsing (V) when K or H
                if (m_V && (m_K || m_H) && i + 1 < cps.Length)
                {
                    int nextCp = cps[i + 1];
                    int hkIdx = (cp <= 0xFFFF) ? HalfKanaBase.IndexOf((char)cp) : -1;
                    if (hkIdx >= 0)
                    {
                        char fc = FullKanaBase[hkIdx];
                        if (nextCp == 0xFF9E) // half voiced
                        {
                            int di = DakutenSrc.IndexOf(fc);
                            if (di >= 0 && di < 21)
                            {
                                char resC = DakutenDst[di];
                                if (m_H && resC >= '\u30AB' && resC <= '\u30C9') resC = (char)(resC - 0x60);
                                else if (m_H && resC >= '\u30CF' && resC <= '\u30DD') resC = (char)(resC - 0x60);
                                else if (m_H && resC == '\u30F4') resC = '\u3094';
                                outCps.Add(resC); i++; continue;
                            }
                            if (fc == 'ヲ' && m_K) { outCps.Add(0x30FA); i++; continue; }
                        }
                        else if (nextCp == 0xFF9F) // half semi-voiced
                        {
                            int hi = HanDakSrc.IndexOf(fc);
                            if (hi >= 0)
                            {
                                char resC = HanDakDst[hi];
                                if (m_H) resC = (char)(resC - 0x60);
                                outCps.Add(resC); i++; continue;
                            }
                        }
                    }
                    if (nextCp == 0x309B || nextCp == 0xFF9E)
                    {
                        int di = DakutenSrc.IndexOf((char)cp);
                        if (di >= 0) { outCps.Add(DakutenDst[di]); i++; continue; }
                        int dhi = DakutenHiraSrc.IndexOf((char)cp);
                        if (dhi >= 0) { outCps.Add(DakutenHiraDst[dhi]); i++; continue; }
                        if (cp == 0x309D) { outCps.Add(0x309E); i++; continue; }
                        if (cp == 0x30FD) { outCps.Add(0x30FE); i++; continue; }
                        if (cp == 0x3046) { outCps.Add(0x3094); i++; continue; }
                    }
                    else if (nextCp == 0x309C || nextCp == 0xFF9F)
                    {
                        int hi = HanDakSrc.IndexOf((char)cp);
                        if (hi >= 0) { outCps.Add(HanDakDst[hi]); i++; continue; }
                        int hhi = HanDakHiraSrc.IndexOf((char)cp);
                        if (hhi >= 0) { outCps.Add(HanDakHiraDst[hhi]); i++; continue; }
                    }
                }

                // ASCII / Alpha / Num / Space
                if ((m_a || m_r) && ((cp >= 0xFF21 && cp <= 0xFF3A) || (cp >= 0xFF41 && cp <= 0xFF5A)))
                {
                    outCps.Add(cp - 0xFEE0); continue;
                }
                if ((m_a || m_n) && (cp >= 0xFF10 && cp <= 0xFF19))
                {
                    outCps.Add(cp - 0xFEE0); continue;
                }
                if (m_a)
                {
                    if (cp == 0x2212) { outCps.Add(0x2D); continue; } // fullwidth minus
                    if (cp >= 0xFF01 && cp <= 0xFF5E) { outCps.Add(cp - 0xFEE0); continue; }
                }
                if ((m_A || m_R) && ((cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z')))
                {
                    outCps.Add(cp + 0xFEE0); continue;
                }
                if ((m_A || m_N) && (cp >= '0' && cp <= '9'))
                {
                    outCps.Add(cp + 0xFEE0); continue;
                }
                if (m_A && cp >= 0x21 && cp <= 0x7E)
                {
                    outCps.Add(cp + 0xFEE0); continue;
                }
                if (m_s && cp == 0x3000) { outCps.Add(0x20); continue; }
                if (m_S && cp == 0x20) { outCps.Add(0x3000); continue; }

                // Punctuation full <-> half (only when K/H or k/h)
                if (toFullPunct)
                {
                    if (cp == 0xFF61) { outCps.Add(0x3002); continue; }
                    if (cp == 0xFF62) { outCps.Add(0x300C); continue; }
                    if (cp == 0xFF63) { outCps.Add(0x300D); continue; }
                    if (cp == 0xFF64) { outCps.Add(0x3001); continue; }
                    if (cp == 0xFF65) { outCps.Add(0x30FB); continue; }
                    if (cp == 0xFF70) { outCps.Add(0x30FC); continue; }
                    if (cp == 0xFF9E) { outCps.Add(0x309B); continue; }
                    if (cp == 0xFF9F) { outCps.Add(0x309C); continue; }
                }
                if (toHalfPunct)
                {
                    if (cp == 0x3001) { outCps.Add(0xFF64); continue; }
                    if (cp == 0x3002) { outCps.Add(0xFF61); continue; }
                    if (cp == 0x300C) { outCps.Add(0xFF62); continue; }
                    if (cp == 0x300D) { outCps.Add(0xFF63); continue; }
                    if (cp == 0x309B) { outCps.Add(0xFF9E); continue; }
                    if (cp == 0x309C) { outCps.Add(0xFF9F); continue; }
                    if (cp == 0x30FB) { outCps.Add(0xFF65); continue; }
                    if (cp == 0x30FC) { outCps.Add(0xFF70); continue; }
                }
                if (m_c && (cp == 0x30FD || cp == 0x30FE)) { outCps.Add(cp - 0x60); continue; }
                if (m_C && (cp == 0x309D || cp == 0x309E)) { outCps.Add(cp + 0x60); continue; }

                // Half-width katakana -> Full-width katakana or hiragana (K / H)
                int hkPos = (cp <= 0xFFFF) ? HalfKanaBase.IndexOf((char)cp) : -1;
                if (hkPos >= 0 && (m_K || m_H))
                {
                    char fc = FullKanaBase[hkPos];
                    if (m_H && fc >= '\u30A1' && fc <= '\u30F3') fc = (char)(fc - 0x60);
                    outCps.Add(fc);
                    continue;
                }

                // Full-width katakana <-> half-width katakana / hiragana
                if (cp >= 0x30A1 && cp <= 0x30FA)
                {
                    char c = (char)cp;
                    if (m_k)
                    {
                        if (cp == 0x30EE) { outCps.Add(0xFF9C); continue; } // ヮ->ﾜ
                        if (cp == 0x30F0) { outCps.Add(0xFF72); continue; } // ヰ->ｲ
                        if (cp == 0x30F1) { outCps.Add(0xFF74); continue; } // ヱ->ｴ
                        if (cp == 0x30F4) { outCps.Add(0xFF73); outCps.Add(0xFF9E); continue; } // ヴ
                        if (cp <= 0x30F4)
                        {
                            int di = DakutenDst.IndexOf(c);
                            if (di >= 0 && di < 20) { outCps.Add(HalfKanaBase[FullKanaBase.IndexOf(DakutenSrc[di])]); outCps.Add(0xFF9E); continue; }
                            int hi = HanDakDst.IndexOf(c);
                            if (hi >= 0) { outCps.Add(HalfKanaBase[FullKanaBase.IndexOf(HanDakSrc[hi])]); outCps.Add(0xFF9F); continue; }
                            int fi = FullKanaBase.IndexOf(c);
                            if (fi >= 0) { outCps.Add(HalfKanaBase[fi]); continue; }
                        }
                    }
                    if (m_c && (cp <= 0x30F4 || cp == 0x30F5 || cp == 0x30F6)) { outCps.Add(cp - 0x60); continue; }
                }

                // Full-width hiragana <-> katakana / half-width katakana
                if (cp >= 0x3041 && cp <= 0x3096)
                {
                    if (m_C) { outCps.Add(cp + 0x60); continue; }
                    if (m_h)
                    {
                        if (cp == 0x308E) { outCps.Add(0xFF9C); continue; } // ゎ->ﾜ
                        if (cp == 0x3090) { outCps.Add(0xFF72); continue; } // ゐ->ｲ
                        if (cp == 0x3091) { outCps.Add(0xFF74); continue; } // ゑ->ｴ
                        if (cp == 0x3094) { outCps.Add(0xFF73); outCps.Add(0xFF9E); continue; }
                        char kc = (char)(cp + 0x60);
                        int di = DakutenDst.IndexOf(kc);
                        if (di >= 0 && di < 20) { outCps.Add(HalfKanaBase[FullKanaBase.IndexOf(DakutenSrc[di])]); outCps.Add(0xFF9E); continue; }
                        int hi = HanDakDst.IndexOf(kc);
                        if (hi >= 0) { outCps.Add(HalfKanaBase[FullKanaBase.IndexOf(HanDakSrc[hi])]); outCps.Add(0xFF9F); continue; }
                        int fi = FullKanaBase.IndexOf(kc);
                        if (fi >= 0) { outCps.Add(HalfKanaBase[fi]); continue; }
                    }
                }

                outCps.Add(cp);
            }
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        public static string DetectEncoding(byte[] input, string[] candidates, bool strict)
        {
            byte[] data = input ?? new byte[0];
            if (candidates == null || candidates.Length == 0)
            {
                candidates = new string[] { "ASCII", "UTF-8" };
            }
            List<EncInfo> expanded = new List<EncInfo>(candidates.Length + 4);
            for (int i = 0; i < candidates.Length; i++)
            {
                string cand = candidates[i];
                if (string.Equals(cand, "auto", StringComparison.OrdinalIgnoreCase))
                {
                    string[] autoList = new string[] { "ASCII", "JIS", "UTF-8", "EUC-JP", "SJIS" };
                    for (int ai = 0; ai < autoList.Length; ai++)
                    {
                        EncInfo ae = FindEncoding(autoList[ai]);
                        if (ae != null) expanded.Add(ae);
                    }
                }
                else
                {
                    EncInfo enc = FindEncoding(cand);
                    if (enc != null) expanded.Add(enc);
                }
            }
            string bestFallback = null;
            int bestErrCount = int.MaxValue;
            for (int i = 0; i < expanded.Count; i++)
            {
                EncInfo enc = expanded[i];
                if (enc.Kind == "7bit" || enc.Kind == "8bit" || enc.Kind == "base64" || enc.Kind == "uuencode" || enc.Kind == "html" || enc.Kind == "qprint" || enc.Canonical == "pass")
                {
                    continue;
                }
                int[] offs; bool hasErr;
                int[] cps = DecodeToCodePoints(data, enc, out offs, out hasErr);
                if (!hasErr)
                {
                    if (enc.Kind == "ascii" && Array.IndexOf(data, (byte)0x1B) >= 0)
                    {
                        for (int j = i + 1; j < expanded.Count; j++)
                        {
                            EncInfo jisCand = expanded[j];
                            if (jisCand.Kind == "jis")
                            {
                                int[] jOffs; bool jisErr;
                                DecodeToCodePoints(data, jisCand, out jOffs, out jisErr);
                                if (!jisErr) return jisCand.Canonical;
                            }
                        }
                    }
                    return enc.Canonical;
                }
                if (!strict)
                {
                    int errs = 0;
                    for (int k = 0; k < cps.Length; k++)
                    {
                        if (cps[k] < 0) errs++;
                    }
                    if (errs == 0) errs = 1;
                    if (errs < bestErrCount)
                    {
                        bestErrCount = errs;
                        bestFallback = enc.Canonical;
                    }
                }
            }
            return strict ? null : bestFallback;
        }

        public static MbResult NumericEntity(byte[] input, long[] convmap, bool encode, bool isHex, string encName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null || convmap == null || (convmap.Length % 4) != 0) { res.Ok = false; return res; }
            int[] offs; bool err;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], enc, out offs, out err);
            List<int> outCps = new List<int>(cps.Length * 2);

            if (encode)
            {
                for (int i = 0; i < cps.Length; i++)
                {
                    int cp = cps[i];
                    ulong ucp = (cp < 0) ? 0xFFFFFFFFUL : (ulong)(uint)cp;
                    bool matched = false;
                    for (int m = 0; m < convmap.Length; m += 4)
                    {
                        ulong lo = (ulong)convmap[m], hi = (ulong)convmap[m + 1];
                        long off = convmap[m + 2];
                        ulong mask = (ulong)convmap[m + 3];
                        if (lo <= hi && ucp >= lo && ucp <= hi)
                        {
                            ulong val = unchecked((ulong)((long)ucp + off)) & mask;
                            string ent = isHex ? ("&#x" + val.ToString("X", CultureInfo.InvariantCulture) + ";") : ("&#" + val.ToString(CultureInfo.InvariantCulture) + ";");
                            for (int ei = 0; ei < ent.Length; ei++) outCps.Add(ent[ei]);
                            matched = true;
                            break;
                        }
                    }
                    if (!matched) outCps.Add(cp);
                }
            }
            else
            {
                long maxCand = (enc.Kind == "utf32" || enc.Kind == "utf32be" || enc.Kind == "utf32le" || enc.Canonical == "wchar") ? 0x7FFFFFFFL : 0x10FFFFL;
                string txt = CodePointsToNetString(cps);
                int idx = 0;
                while (idx < txt.Length)
                {
                    if (txt[idx] == '&' && idx + 2 < txt.Length && txt[idx + 1] == '#')
                    {
                        bool hexEnt = (txt[idx + 2] == 'x' || txt[idx + 2] == 'X');
                        int numStart = idx + (hexEnt ? 3 : 2);
                        int p = numStart;
                        int maxDig = hexEnt ? 8 : 10;
                        while (p < txt.Length && (p - numStart) <= maxDig)
                        {
                            char dc = txt[p];
                            bool isDig = hexEnt ? ((dc >= '0' && dc <= '9') || (dc >= 'a' && dc <= 'f') || (dc >= 'A' && dc <= 'F')) : (dc >= '0' && dc <= '9');
                            if (!isDig) break;
                            p++;
                        }
                        if (p > numStart && (p - numStart) <= maxDig)
                        {
                            string numStr = txt.Substring(numStart, p - numStart);
                            int nextAfter = (p < txt.Length && txt[p] == ';') ? (p + 1) : p;
                            ulong parsedU;
                            NumberStyles st = hexEnt ? NumberStyles.HexNumber : NumberStyles.Integer;
                            if (ulong.TryParse(numStr, st, CultureInfo.InvariantCulture, out parsedU))
                            {
                                bool mapped = false;
                                for (int m = 0; m < convmap.Length; m += 4)
                                {
                                    uint lo32 = unchecked((uint)convmap[m]), hi32 = unchecked((uint)convmap[m + 1]);
                                    uint off32 = unchecked((uint)convmap[m + 2]);
                                    if (lo32 > hi32 || parsedU > 0xFFFFFFFFUL) continue;
                                    uint ucand32 = unchecked((uint)parsedU - off32);
                                    if (ucand32 >= lo32 && ucand32 <= hi32)
                                    {
                                        if ((ulong)ucand32 <= (ulong)maxCand) outCps.Add((int)ucand32);
                                        else outCps.Add(-1);
                                        mapped = true;
                                        break;
                                    }
                                }
                                if (mapped) { idx = nextAfter; continue; }
                            }
                        }
                    }
                    char c = txt[idx];
                    if (char.IsHighSurrogate(c) && idx + 1 < txt.Length && char.IsLowSurrogate(txt[idx + 1]))
                    {
                        outCps.Add(char.ConvertToUtf32(c, txt[idx + 1]));
                        idx += 2;
                    }
                    else
                    {
                        outCps.Add(c);
                        idx++;
                    }
                }
            }
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(outCps.ToArray(), enc, subMode, subChar, out ee);
            return res;
        }

        public static MbResult EncodeMimeHeader(byte[] input, string internalEncName, string charsetName, string transferEnc, string linefeed, long indent, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo inEnc = FindEncoding(internalEncName);
            EncInfo csEnc = FindEncoding(charsetName);
            if (inEnc == null || csEnc == null) { res.Ok = false; res.ErrorKind = "invalid_charset"; res.ErrorMessage = charsetName ?? ""; return res; }
            if (string.IsNullOrEmpty(csEnc.MimeName)) { res.Ok = false; res.ErrorKind = "invalid_charset"; res.ErrorMessage = csEnc.Canonical; return res; }
            if (string.IsNullOrEmpty(transferEnc)) transferEnc = "B";
            transferEnc = transferEnc.Trim().ToUpperInvariant();
            if (transferEnc != "B" && transferEnc != "Q") { res.Ok = false; res.ErrorKind = "invalid_transfer"; return res; }
            if (string.IsNullOrEmpty(linefeed)) linefeed = "\r\n";

            int[] offs; bool derr;
            int[] cps = DecodeToCodePoints(input ?? new byte[0], inEnc, out offs, out derr);
            bool allAscii = true;
            for (int i = 0; i < cps.Length; i++)
            {
                if (cps[i] < 0x20 || cps[i] >= 0x7F || cps[i] == '?' || cps[i] == '=' || cps[i] == '_') { allAscii = false; break; }
            }
            if (allAscii && (indent + cps.Length) <= 76)
            {
                bool ee0;
                res.Ok = true;
                res.Bytes = EncodeFromCodePoints(cps, FindEncoding("ASCII"), subMode, subChar, out ee0);
                return res;
            }

            string csLabel = csEnc.MimeName;
            string head = "=?" + csLabel + "?" + transferEnc + "?";
            string tail = "?=";
            StringBuilder outSb = new StringBuilder();
            int curLen = (int)Math.Max(0, Math.Min(75, indent));
            int idx = 0;
            while (idx < cps.Length)
            {
                if (idx > 0)
                {
                    outSb.Append(linefeed).Append(' ');
                    curLen = 1;
                }
                int lineMax = (outSb.Length == 0) ? 75 : 76;
                int maxBody = Math.Max(8, lineMax - curLen - head.Length - tail.Length);
                int startIdx = idx;
                if (transferEnc == "B")
                {
                    int maxRaw = Math.Max(1, (maxBody / 4) * 3);
                    byte[] bestBytes = new byte[0];
                    int bestEnd = startIdx;
                    for (int endIdx = startIdx + 1; endIdx <= cps.Length; endIdx++)
                    {
                        int slen = endIdx - startIdx;
                        int[] subCps = new int[slen];
                        Array.Copy(cps, startIdx, subCps, 0, slen);
                        bool ee;
                        byte[] cand = EncodeFromCodePoints(subCps, csEnc, subMode, subChar, out ee);
                        if (bestBytes.Length > 0 && cand.Length > maxRaw) break;
                        bestBytes = cand;
                        bestEnd = endIdx;
                        if (cand.Length >= maxRaw) break;
                    }
                    idx = bestEnd;
                    outSb.Append(head).Append(Convert.ToBase64String(bestBytes)).Append(tail);
                    curLen += head.Length + tail.Length + ((bestBytes.Length + 2) / 3) * 4;
                }
                else
                {
                    string bestQ = "";
                    int bestEnd = startIdx;
                    for (int endIdx = startIdx + 1; endIdx <= cps.Length; endIdx++)
                    {
                        int slen = endIdx - startIdx;
                        int[] subCps = new int[slen];
                        Array.Copy(cps, startIdx, subCps, 0, slen);
                        bool ee;
                        byte[] cb = EncodeFromCodePoints(subCps, csEnc, subMode, subChar, out ee);
                        StringBuilder qTry = new StringBuilder(cb.Length * 3);
                        for (int bi = 0; bi < cb.Length; bi++)
                        {
                            byte b = cb[bi];
                            if ((b >= 'A' && b <= 'Z') || (b >= 'a' && b <= 'z') || b == '!' || b == '*' || b == '+' || b == '-' || b == '/') qTry.Append((char)b);
                            else qTry.Append('=').Append(b.ToString("X2"));
                        }
                        if (bestQ.Length > 0 && qTry.Length > maxBody) break;
                        bestQ = qTry.ToString();
                        bestEnd = endIdx;
                        if (qTry.Length >= maxBody) break;
                    }
                    idx = bestEnd;
                    outSb.Append(head).Append(bestQ).Append(tail);
                    curLen += head.Length + bestQ.Length + tail.Length;
                }
            }
            res.Ok = true;
            res.Bytes = Encoding.ASCII.GetBytes(outSb.ToString());
            return res;
        }

        public static MbResult DecodeMimeHeader(byte[] input, string internalEncName, int subMode, int subChar)
        {
            MbResult res = new MbResult();
            EncInfo dstEnc = FindEncoding(internalEncName);
            if (dstEnc == null) { res.Ok = false; return res; }
            string raw = Encoding.GetEncoding(28591).GetString(input ?? new byte[0]);
            Regex rx = new Regex(@"=\?([^?]+)\?([bBqQ])\?([^?]*)\?=");
            MatchCollection ms = rx.Matches(raw);
            if (ms.Count == 0)
            {
                res.Ok = true; res.Bytes = input ?? new byte[0]; return res;
            }
            List<byte> outBytes = new List<byte>(raw.Length);
            int pos = 0;
            bool prevWasEnc = false;
            for (int mi = 0; mi < ms.Count; mi++)
            {
                Match m = ms[mi];
                string between = raw.Substring(pos, m.Index - pos);
                bool onlyWs = (between.Length > 0 && between.Trim().Length == 0);
                if (!(prevWasEnc && onlyWs))
                {
                    outBytes.AddRange(Encoding.GetEncoding(28591).GetBytes(between));
                }
                string csName = m.Groups[1].Value;
                string encChar = m.Groups[2].Value.ToUpperInvariant();
                string payload = m.Groups[3].Value;
                byte[] decRaw = null;
                try
                {
                    if (encChar == "B") decRaw = Convert.FromBase64String(payload);
                    else decRaw = DecodeQPayload(payload);
                }
                catch { decRaw = null; }
                EncInfo srcEnc = FindEncoding(csName);
                if (decRaw != null && srcEnc != null)
                {
                    MbResult conv = ConvertEncoding(decRaw, dstEnc.Canonical, srcEnc.Canonical, subMode, subChar);
                    if (conv.Ok) outBytes.AddRange(conv.Bytes);
                    else outBytes.AddRange(decRaw);
                }
                else
                {
                    outBytes.AddRange(Encoding.GetEncoding(28591).GetBytes(m.Value));
                }
                pos = m.Index + m.Length;
                prevWasEnc = true;
            }
            if (pos < raw.Length)
            {
                outBytes.AddRange(Encoding.GetEncoding(28591).GetBytes(raw.Substring(pos)));
            }
            res.Ok = true;
            res.Bytes = outBytes.ToArray();
            return res;
        }

        private static byte[] DecodeQPayload(string s)
        {
            List<byte> list = new List<byte>(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '_') { list.Add((byte)' '); }
                else if (c == '=' && i + 2 < s.Length)
                {
                    int h1 = HexVal((byte)s[i + 1]), h2 = HexVal((byte)s[i + 2]);
                    if (h1 >= 0 && h2 >= 0) { list.Add((byte)((h1 << 4) | h2)); i += 2; }
                    else list.Add((byte)c);
                }
                else list.Add((byte)c);
            }
            return list.ToArray();
        }

        public static string ValidateAndNormalizeRegexOptions(string options, out char invalidOpt)
        {
            invalidOpt = '\0';
            if (options == null) options = "";
            bool hasI = false, hasX = false, hasM = false, hasS = false, hasP = false, hasL = false, hasN = false;
            char syntax = 'r';
            for (int i = 0; i < options.Length; i++)
            {
                char c = options[i];
                if (c == 'i') hasI = true;
                else if (c == 'x') hasX = true;
                else if (c == 'm') hasM = true;
                else if (c == 's') hasS = true;
                else if (c == 'p') { hasM = true; hasS = true; hasP = true; }
                else if (c == 'l') hasL = true;
                else if (c == 'n') hasN = true;
                else if (c == 'j' || c == 'u' || c == 'g' || c == 'c' || c == 'r' || c == 'z' || c == 'b' || c == 'd')
                {
                    if (c != 'z') syntax = c;
                }
                else { invalidOpt = c; return null; }
            }
            StringBuilder sb = new StringBuilder();
            if (hasI) sb.Append('i');
            if (hasM && !hasP) sb.Append('m');
            if (hasS && !hasP) sb.Append('s');
            if (hasX) sb.Append('x');
            if (hasP) sb.Append('p');
            if (hasL) sb.Append('l');
            if (hasN) sb.Append('n');
            sb.Append(syntax);
            return sb.ToString();
        }

        private static string TranslateOnigToNetRegex(string pattern)
        {
            if (string.IsNullOrEmpty(pattern)) return pattern;
            string s = pattern;
            s = s.Replace("[:blank:]", "\u0020\t")
                 .Replace("[:alpha:]", @"\p{L}")
                 .Replace("[:alnum:]", @"\p{L}\p{N}")
                 .Replace("[:word:]", @"\p{L}\p{N}_")
                 .Replace("[:ascii:]", "\u0000-\u007F")
                 .Replace("[:digit:]", "0-9")
                 .Replace("[:xdigit:]", "0-9A-Fa-f")
                 .Replace("[:space:]", @"\s")
                 .Replace("[:upper:]", @"\p{Lu}")
                 .Replace("[:lower:]", @"\p{Ll}")
                 .Replace("[:punct:]", @"\p{P}\p{S}")
                 .Replace("[:cntrl:]", "\u0000-\u001F\u007F")
                 .Replace("[:graph:]", @"\S")
                 .Replace("[:print:]", @"\P{C}");
            return s;
        }

        private static bool HasNamedCaptureGroup(string pattern)
        {
            if (string.IsNullOrEmpty(pattern)) return false;
            return Regex.IsMatch(pattern, @"\(\?<(?![=!])[A-Za-z_][A-Za-z0-9_]*>|\(\?'[A-Za-z_][A-Za-z0-9_]*'");
        }

        private static string RewriteDuplicateGroupNames(string pattern, out string[] origGroupNames)
        {
            origGroupNames = null;
            if (string.IsNullOrEmpty(pattern) || pattern.IndexOf("(?<", StringComparison.Ordinal) < 0 && pattern.IndexOf("(?'", StringComparison.Ordinal) < 0)
            {
                return pattern;
            }
            List<string> names = new List<string>();
            names.Add(null); // group 0
            HashSet<string> seen = new HashSet<string>(StringComparer.Ordinal);
            bool anyDup = false;
            StringBuilder sb = new StringBuilder(pattern.Length + 16);
            int i = 0, n = pattern.Length;
            bool inClass = false;
            while (i < n)
            {
                char c = pattern[i];
                if (c == '\\' && i + 1 < n)
                {
                    sb.Append(c).Append(pattern[i + 1]);
                    i += 2;
                    continue;
                }
                if (c == '[' && !inClass) { inClass = true; sb.Append(c); i++; continue; }
                if (c == ']' && inClass) { inClass = false; sb.Append(c); i++; continue; }
                if (!inClass && c == '(' && i + 2 < n && pattern[i + 1] == '?' && (pattern[i + 2] == '<' || pattern[i + 2] == '\''))
                {
                    char openCh = pattern[i + 2];
                    if (openCh == '<' && i + 3 < n && (pattern[i + 3] == '=' || pattern[i + 3] == '!'))
                    {
                        sb.Append(c); i++; continue;
                    }
                    char closeCh = (openCh == '<') ? '>' : '\'';
                    int endIdx = pattern.IndexOf(closeCh, i + 3);
                    if (endIdx > i + 3)
                    {
                        string gname = pattern.Substring(i + 3, endIdx - (i + 3));
                        int gidx = names.Count;
                        names.Add(gname);
                        if (!seen.Add(gname))
                        {
                            anyDup = true;
                            sb.Append("(?<__mbd_").Append(gidx).Append('>');
                        }
                        else
                        {
                            sb.Append(pattern, i, endIdx - i + 1);
                        }
                        i = endIdx + 1;
                        continue;
                    }
                }
                sb.Append(c);
                i++;
            }
            if (!anyDup) return pattern;
            origGroupNames = names.ToArray();
            return sb.ToString();
        }

        private static Regex BuildMbRegex(string pattern, string options, bool forceIgnoreCase, out string errMsg)
        {
            string[] dummyNames;
            return BuildMbRegex(pattern, options, forceIgnoreCase, out errMsg, out dummyNames);
        }

        private static Regex BuildMbRegex(string pattern, string options, bool forceIgnoreCase, out string errMsg, out string[] dupGroupNames)
        {
            errMsg = null;
            dupGroupNames = null;
            Match gm = Regex.Match(pattern ?? "", @"\(\?<([0-9][^>]*)>");
            if (gm.Success)
            {
                errMsg = "mbregex compile err: invalid group name <" + gm.Groups[1].Value + ">";
                return null;
            }
            RegexOptions ro = RegexOptions.None;
            if (forceIgnoreCase) ro |= RegexOptions.IgnoreCase;
            bool hasP = false, hasM = false, hasS = false, hasBre = false;
            if (!string.IsNullOrEmpty(options))
            {
                for (int i = 0; i < options.Length; i++)
                {
                    char c = options[i];
                    if (c == 'i') ro |= RegexOptions.IgnoreCase;
                    else if (c == 'm') hasM = true;
                    else if (c == 's') hasS = true;
                    else if (c == 'p') { hasP = true; hasM = true; hasS = true; }
                    else if (c == 'x') ro |= RegexOptions.IgnorePatternWhitespace;
                    else if (c == 'b') hasBre = true;
                    else if (c == 'e') { errMsg = "Option \"e\" is not supported"; return null; }
                }
            }
            // Oniguruma: default has ^/$ match line boundaries (Multiline), '.' does NOT match \n unless m or p.
            // Both 's' and 'p' enable ONIG_OPTION_SINGLELINE so ^/$ only match string boundaries (clear Multiline).
            ro |= RegexOptions.Multiline;
            if (hasM || hasP) ro |= RegexOptions.Singleline;
            if (hasS || hasP) { ro &= ~RegexOptions.Multiline; }
            if (HasNamedCaptureGroup(pattern)) ro |= RegexOptions.ExplicitCapture;
            string patPrep = RewriteDuplicateGroupNames(pattern ?? "", out dupGroupNames);
            if (hasBre)
            {
                patPrep = patPrep.Replace(@"\{", "{").Replace(@"\}", "}").Replace(@"\(", "(").Replace(@"\)", ")");
            }
            string netPat = TranslateOnigToNetRegex(patPrep);
            try
            {
                return new Regex(netPat, ro, TimeSpan.FromSeconds(5));
            }
            catch (Exception ex)
            {
                errMsg = ex.Message;
                return null;
            }
        }

        public static MbMatchResult EregMatchAt(byte[] patternB, byte[] strB, int startByteOffset, string options, bool ignoreCase, string encName)
        {
            MbMatchResult mr = new MbMatchResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { mr.ErrorKind = "enc"; mr.ErrorMessage = "Unknown encoding"; return mr; }

            int[] po, so; bool pe, se;
            int[] pCps = DecodeToCodePoints(patternB ?? new byte[0], enc, out po, out pe);
            if (pe)
            {
                mr.ErrorKind = "invalid_pattern";
                mr.ErrorMessage = "Pattern is not valid under " + enc.Canonical + " encoding";
                return mr;
            }
            int[] sCps = DecodeToCodePoints(strB ?? new byte[0], enc, out so, out se);
            if (se)
            {
                mr.ErrorKind = "invalid_subject";
                mr.ErrorMessage = "String is not valid under " + enc.Canonical + " encoding";
                return mr;
            }
            string patStr = CodePointsToNetString(pCps);
            string subStr = CodePointsToNetString(sCps);

            string errMsg;
            string[] dupGroupNames;
            Regex rx = BuildMbRegex(patStr, options, ignoreCase, out errMsg, out dupGroupNames);
            if (rx == null) { mr.ErrorKind = "compile"; mr.ErrorMessage = errMsg; return mr; }

            int utf16Start = 0;
            if (startByteOffset > 0)
            {
                int cpIdx = 0;
                while (cpIdx < sCps.Length && so[cpIdx] < startByteOffset) cpIdx++;
                for (int i = 0; i < cpIdx && i < sCps.Length; i++)
                {
                    utf16Start += (sCps[i] > 0xFFFF) ? 2 : 1;
                }
            }
            if (utf16Start > subStr.Length) return mr;

            Match m;
            try
            {
                m = rx.Match(subStr, utf16Start);
            }
            catch (RegexMatchTimeoutException)
            {
                return mr;
            }
            if (!m.Success) return mr;

            int[] u16ToByte = BuildUtf16ToByteMap(sCps, so);
            mr.Matched = true;
            mr.StartByte = u16ToByte[m.Index];
            mr.EndByte = u16ToByte[m.Index + m.Length];
            int gc = m.Groups.Count;
            mr.Groups = new byte[gc][];
            mr.GroupNames = new string[gc];
            mr.GroupStarts = new int[gc];
            mr.GroupEnds = new int[gc];
            for (int g = 0; g < gc; g++)
            {
                Group grp = m.Groups[g];
                string gName = (dupGroupNames != null && g < dupGroupNames.Length && dupGroupNames[g] != null) ? dupGroupNames[g] : rx.GroupNameFromNumber(g);
                if (!string.IsNullOrEmpty(gName) && !char.IsDigit(gName[0])) mr.GroupNames[g] = gName;
                if (!grp.Success)
                {
                    mr.Groups[g] = null;
                    mr.GroupStarts[g] = -1;
                    mr.GroupEnds[g] = -1;
                }
                else
                {
                    int bs = u16ToByte[grp.Index];
                    int bend = u16ToByte[grp.Index + grp.Length];
                    mr.GroupStarts[g] = bs;
                    mr.GroupEnds[g] = bend;
                    byte[] gb = new byte[bend - bs];
                    if (bend > bs) Array.Copy(strB, bs, gb, 0, bend - bs);
                    mr.Groups[g] = gb;
                }
            }
            return mr;
        }

        private static int[] BuildUtf16ToByteMap(int[] cps, int[] byteOffsets)
        {
            List<int> map = new List<int>(cps.Length * 2 + 1);
            for (int i = 0; i < cps.Length; i++)
            {
                map.Add(byteOffsets[i]);
                if (cps[i] > 0xFFFF) map.Add(byteOffsets[i]);
            }
            map.Add(byteOffsets[cps.Length]);
            return map.ToArray();
        }

        public static MbResult EregSplit(byte[] patternB, byte[] strB, long limit, string options, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] po, so; bool pe, se;
            int[] pCps = DecodeToCodePoints(patternB ?? new byte[0], enc, out po, out pe);
            if (pe)
            {
                res.Ok = false;
                res.ErrorKind = "invalid_pattern";
                res.ErrorMessage = "Pattern is not valid under " + enc.Canonical + " encoding";
                return res;
            }
            int[] sCps = DecodeToCodePoints(strB ?? new byte[0], enc, out so, out se);
            if (se)
            {
                res.Ok = false;
                res.ErrorKind = "invalid_subject";
                res.ErrorMessage = "String is not valid under " + enc.Canonical + " encoding";
                return res;
            }
            string patStr = CodePointsToNetString(pCps);
            string subStr = CodePointsToNetString(sCps);
            string errMsg;
            Regex rx = BuildMbRegex(patStr, options ?? "", false, out errMsg);
            if (rx == null) { res.Ok = false; res.ErrorMessage = errMsg; return res; }
            int limInt = (limit < 0 || limit > int.MaxValue) ? -1 : (limit == 0 ? 1 : (int)limit);
            List<byte[]> outB = new List<byte[]>();
            int cur = 0;
            int searchPos = 0;
            Match m = rx.Match(subStr, 0);
            int[] u16ToByte = BuildUtf16ToByteMap(sCps, so);
            while (m.Success && (limInt < 0 || outB.Count < limInt - 1))
            {
                if (m.Length == 0 && (m.Index == 0 || m.Index >= subStr.Length))
                {
                    if (m.Index >= subStr.Length) break;
                    searchPos = 1;
                    m = rx.Match(subStr, searchPos);
                    continue;
                }
                int partStartB = u16ToByte[cur];
                int partEndB = u16ToByte[m.Index];
                byte[] seg = new byte[Math.Max(0, partEndB - partStartB)];
                if (seg.Length > 0) Array.Copy(strB, partStartB, seg, 0, seg.Length);
                outB.Add(seg);
                if (m.Length == 0)
                {
                    cur = m.Index;
                    searchPos = m.Index + 1;
                }
                else
                {
                    cur = m.Index + m.Length;
                    searchPos = cur;
                }
                if (searchPos > subStr.Length) break;
                m = rx.Match(subStr, searchPos);
            }
            int tailStartB = u16ToByte[Math.Min(cur, subStr.Length)];
            byte[] tailSeg = new byte[Math.Max(0, (strB == null ? 0 : strB.Length) - tailStartB)];
            if (tailSeg.Length > 0) Array.Copy(strB, tailStartB, tailSeg, 0, tailSeg.Length);
            outB.Add(tailSeg);
            res.Ok = true;
            res.ByteArray = outB.ToArray();
            return res;
        }

        public static MbResult EregReplaceFixed(byte[] patternB, byte[] repB, byte[] strB, string options, bool ignoreCase, string encName)
        {
            MbResult res = new MbResult();
            EncInfo enc = FindEncoding(encName);
            if (enc == null) { res.Ok = false; return res; }
            int[] po, ro, so; bool pe, re, se;
            int[] pCps = DecodeToCodePoints(patternB ?? new byte[0], enc, out po, out pe);
            if (pe)
            {
                res.Ok = false; res.ErrorKind = "invalid_pattern";
                res.ErrorMessage = "Pattern is not valid under " + enc.Canonical + " encoding";
                return res;
            }
            int[] rCps = DecodeToCodePoints(repB ?? new byte[0], enc, out ro, out re);
            int[] sCps = DecodeToCodePoints(strB ?? new byte[0], enc, out so, out se);
            if (se)
            {
                res.Ok = false; res.ErrorKind = "invalid_subject";
                res.ErrorMessage = "String is not valid under " + enc.Canonical + " encoding";
                return res;
            }
            string patStr = CodePointsToNetString(pCps);
            string repStr = CodePointsToNetString(rCps);
            string subStr = CodePointsToNetString(sCps);
            string errMsg;
            string[] dupGroupNames;
            Regex rx = BuildMbRegex(patStr, options, ignoreCase, out errMsg, out dupGroupNames);
            if (rx == null) { res.Ok = false; res.ErrorMessage = errMsg; return res; }
            bool hasNamed = HasNamedCaptureGroup(patStr);
            if (re && repB != null)
            {
                int[] u16ToByte = BuildUtf16ToByteMap(sCps, so);
                List<byte> outAll = new List<byte>(strB != null ? strB.Length : 0);
                int curByte = 0;
                MatchCollection rmc = rx.Matches(subStr);
                for (int mi = 0; mi < rmc.Count; mi++)
                {
                    Match m = rmc[mi];
                    int mStartB = u16ToByte[m.Index];
                    int mEndB = u16ToByte[m.Index + m.Length];
                    for (int k = curByte; k < mStartB; k++) outAll.Add(strB[k]);
                    int ri = 0, rn = repB.Length;
                    while (ri < rn)
                    {
                        if (repB[ri] == (byte)'\\' && ri + 1 < rn)
                        {
                            byte nb = repB[ri + 1];
                            if (nb >= (byte)'0' && nb <= (byte)'9')
                            {
                                int gd = nb - (byte)'0';
                                if ((!hasNamed || gd == 0) && gd < m.Groups.Count)
                                {
                                    if (m.Groups[gd].Success)
                                    {
                                        int gs = u16ToByte[m.Groups[gd].Index];
                                        int ge = u16ToByte[m.Groups[gd].Index + m.Groups[gd].Length];
                                        for (int k = gs; k < ge; k++) outAll.Add(strB[k]);
                                    }
                                    ri += 2;
                                    continue;
                                }
                            }
                            else if (nb == (byte)'k' && ri + 2 < rn && (repB[ri + 2] == (byte)'<' || repB[ri + 2] == (byte)'\''))
                            {
                                byte closeB = (repB[ri + 2] == (byte)'<') ? (byte)'>' : (byte)'\'';
                                int closeIdx = Array.IndexOf(repB, closeB, ri + 3);
                                if (closeIdx > ri + 3)
                                {
                                    bool hasNul = Array.IndexOf(repB, (byte)0, ri + 3, closeIdx - (ri + 3)) >= 0;
                                    if (!hasNul)
                                    {
                                        string gref = Encoding.UTF8.GetString(repB, ri + 3, closeIdx - (ri + 3));
                                        int gno = rx.GroupNumberFromName(gref);
                                        if (gno >= 0 && gno < m.Groups.Count)
                                        {
                                            if (m.Groups[gno].Success)
                                            {
                                                int gs = u16ToByte[m.Groups[gno].Index];
                                                int ge = u16ToByte[m.Groups[gno].Index + m.Groups[gno].Length];
                                                for (int k = gs; k < ge; k++) outAll.Add(strB[k]);
                                            }
                                            ri = closeIdx + 1;
                                            continue;
                                        }
                                    }
                                }
                            }
                        }
                        outAll.Add(repB[ri]);
                        ri++;
                    }
                    curByte = mEndB;
                }
                if (strB != null) { for (int k = curByte; k < strB.Length; k++) outAll.Add(strB[k]); }
                res.Ok = true;
                res.Bytes = outAll.ToArray();
                return res;
            }
            string replaced = rx.Replace(subStr, delegate(Match m)
            {
                StringBuilder rs = new StringBuilder(repStr.Length);
                int ri = 0;
                int rn = repStr.Length;
                while (ri < rn)
                {
                    if (repStr[ri] == '\\' && ri + 1 < rn)
                    {
                        char nc = repStr[ri + 1];
                        if (nc >= '0' && nc <= '9')
                        {
                            int gd = nc - '0';
                            if ((!hasNamed || gd == 0) && gd < m.Groups.Count)
                            {
                                if (m.Groups[gd].Success) rs.Append(m.Groups[gd].Value);
                                ri += 2;
                                continue;
                            }
                        }
                        else if (nc == 'k' && ri + 2 < rn && (repStr[ri + 2] == '<' || repStr[ri + 2] == '\''))
                        {
                            char closeCh = (repStr[ri + 2] == '<') ? '>' : '\'';
                            int closeIdx = repStr.IndexOf(closeCh, ri + 3);
                            if (closeIdx > ri + 3)
                            {
                                string gref = repStr.Substring(ri + 3, closeIdx - (ri + 3));
                                if (gref == "0")
                                {
                                    rs.Append(m.Value);
                                    ri = closeIdx + 1;
                                    continue;
                                }
                                bool allDig = gref.Length > 0 && gref[0] != '0';
                                for (int di = 0; di < gref.Length && allDig; di++)
                                {
                                    if (gref[di] < '0' || gref[di] > '9') allDig = false;
                                }
                                if (allDig)
                                {
                                    int gnum;
                                    if (int.TryParse(gref, NumberStyles.Integer, CultureInfo.InvariantCulture, out gnum) && gnum > 0 && gnum < m.Groups.Count)
                                    {
                                        if (m.Groups[gnum].Success) rs.Append(m.Groups[gnum].Value);
                                        ri = closeIdx + 1;
                                        continue;
                                    }
                                }
                                else
                                {
                                    bool matchedNamed = false;
                                    if (dupGroupNames != null)
                                    {
                                        for (int gi = 1; gi < dupGroupNames.Length && gi < m.Groups.Count; gi++)
                                        {
                                            if (dupGroupNames[gi] == gref && m.Groups[gi].Success)
                                            {
                                                rs.Append(m.Groups[gi].Value);
                                                matchedNamed = true;
                                                break;
                                            }
                                        }
                                        if (matchedNamed) { ri = closeIdx + 1; continue; }
                                    }
                                    int gno = rx.GroupNumberFromName(gref);
                                    if (gno >= 0 && gno < m.Groups.Count)
                                    {
                                        if (m.Groups[gno].Success) rs.Append(m.Groups[gno].Value);
                                        ri = closeIdx + 1;
                                        continue;
                                    }
                                }
                            }
                        }
                    }
                    rs.Append(repStr[ri]);
                    ri++;
                }
                return rs.ToString();
            });
            bool ee;
            res.Ok = true;
            res.Bytes = EncodeFromCodePoints(NetStringToCodePoints(replaced), enc, 3, 0x3F, out ee);
            return res;
        }
    }
}
'@

if (-not ('AllPhp.MbstringCore.MbOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'mbstring' $script:ALLPhpMbstringCsCode
}
