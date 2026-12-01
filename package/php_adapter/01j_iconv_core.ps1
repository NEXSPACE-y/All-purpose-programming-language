# Phase 3 Batch 3-11a: ext/iconv runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpIconvCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Text;

namespace AllPhp.IconvRuntime
{
    public sealed class IconvResult
    {
        public bool Ok;
        public byte[] Bytes;
        public long IntValue;
        public string ErrorKind; // "encoding", "illegal", "incomplete", "generic"
        public string ErrorMessage;
        public List<KeyValuePair<string, byte[]>> Headers;
    }

    public static class PhpIconvOps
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

        private sealed class EncSpec
        {
            public string RawName;
            public string Canonical;
            public bool Ignore;
            public bool Translit;
            public bool IsUtf8;
            public bool IsAscii;
            public bool IsLatin1;
            public bool IsUtf32Le;
            public bool IsUtf32Be;
            public bool IsUtf16Le;
            public bool IsUtf16Be;
            public Encoding NetEnc;
        }

        private static EncSpec ResolveEncoding(string raw)
        {
            if (string.IsNullOrEmpty(raw)) return null;
            string s = raw.Trim();
            bool ignore = false;
            bool translit = false;
            while (true)
            {
                if (s.EndsWith("//IGNORE", StringComparison.OrdinalIgnoreCase))
                {
                    ignore = true;
                    s = s.Substring(0, s.Length - 8);
                }
                else if (s.EndsWith("//TRANSLIT", StringComparison.OrdinalIgnoreCase))
                {
                    translit = true;
                    s = s.Substring(0, s.Length - 10);
                }
                else if (s.EndsWith("//", StringComparison.Ordinal))
                {
                    s = s.Substring(0, s.Length - 2);
                }
                else
                {
                    break;
                }
            }
            s = s.Trim();
            if (string.IsNullOrEmpty(s)) return null;
            string norm = s.ToUpperInvariant().Replace('_', '-');

            EncSpec spec = new EncSpec();
            spec.RawName = raw;
            spec.Ignore = ignore;
            spec.Translit = translit;

            if (norm == "UTF-8" || norm == "UTF8")
            {
                spec.Canonical = "UTF-8";
                spec.IsUtf8 = true;
                spec.NetEnc = new UTF8Encoding(false, true);
                return spec;
            }
            if (norm == "ASCII" || norm == "US-ASCII" || norm == "ANSI-X3.4-1968" || norm == "646")
            {
                spec.Canonical = "ASCII";
                spec.IsAscii = true;
                spec.NetEnc = MakeStrictEncoding(20127, null);
                return spec;
            }
            if (norm == "ISO-8859-1" || norm == "ISO8859-1" || norm == "LATIN1" || norm == "LATIN-1" || norm == "L1")
            {
                spec.Canonical = "ISO-8859-1";
                spec.IsLatin1 = true;
                spec.NetEnc = MakeStrictEncoding(28591, null);
                return spec;
            }
            if (norm == "UTF-32" || norm == "UTF-32LE" || norm == "UTF32LE" || norm == "UCS-4" || norm == "UCS-4LE" || norm == "UCS4" || norm == "UCS4LE")
            {
                spec.Canonical = "UCS-4LE";
                spec.IsUtf32Le = true;
                spec.NetEnc = new UTF32Encoding(false, false, true);
                return spec;
            }
            if (norm == "UTF-32BE" || norm == "UTF32BE" || norm == "UCS-4BE" || norm == "UCS4BE")
            {
                spec.Canonical = "UCS-4BE";
                spec.IsUtf32Be = true;
                spec.NetEnc = new UTF32Encoding(true, false, true);
                return spec;
            }
            if (norm == "UTF-16" || norm == "UTF-16LE" || norm == "UTF16LE" || norm == "UCS-2" || norm == "UCS-2LE" || norm == "UCS2LE")
            {
                spec.Canonical = "UTF-16LE";
                spec.IsUtf16Le = true;
                spec.NetEnc = new UnicodeEncoding(false, false, true);
                return spec;
            }
            if (norm == "UTF-16BE" || norm == "UTF16BE" || norm == "UCS-2BE" || norm == "UCS2BE")
            {
                spec.Canonical = "UTF-16BE";
                spec.IsUtf16Be = true;
                spec.NetEnc = new UnicodeEncoding(true, false, true);
                return spec;
            }

            int cp = 0;
            string webName = null;
            if (norm == "EUC-JP" || norm == "EUCJP" || norm == "UJIS") { cp = 51932; spec.Canonical = "EUC-JP"; }
            else if (norm == "SJIS" || norm == "SHIFT-JIS" || norm == "CP932" || norm == "SJIS-WIN" || norm == "WINDOWS-31J" || norm == "MS932") { cp = 932; spec.Canonical = "SHIFT_JIS"; }
            else if (norm == "ISO-2022-JP" || norm == "CSISO2022JP") { cp = 50220; spec.Canonical = "ISO-2022-JP"; }
            else if (norm == "ISO-8859-2" || norm == "ISO8859-2" || norm == "LATIN2") { cp = 28592; spec.Canonical = "ISO-8859-2"; }
            else if (norm == "ISO-8859-3" || norm == "ISO8859-3" || norm == "LATIN3") { cp = 28593; spec.Canonical = "ISO-8859-3"; }
            else if (norm == "ISO-8859-4" || norm == "ISO8859-4" || norm == "LATIN4") { cp = 28594; spec.Canonical = "ISO-8859-4"; }
            else if (norm == "ISO-8859-5" || norm == "ISO8859-5") { cp = 28595; spec.Canonical = "ISO-8859-5"; }
            else if (norm == "ISO-8859-6" || norm == "ISO8859-6") { cp = 28596; spec.Canonical = "ISO-8859-6"; }
            else if (norm == "ISO-8859-7" || norm == "ISO8859-7") { cp = 28597; spec.Canonical = "ISO-8859-7"; }
            else if (norm == "ISO-8859-8" || norm == "ISO8859-8") { cp = 28598; spec.Canonical = "ISO-8859-8"; }
            else if (norm == "ISO-8859-9" || norm == "ISO8859-9" || norm == "LATIN5") { cp = 28599; spec.Canonical = "ISO-8859-9"; }
            else if (norm == "ISO-8859-13" || norm == "ISO8859-13") { cp = 28603; spec.Canonical = "ISO-8859-13"; }
            else if (norm == "ISO-8859-15" || norm == "ISO8859-15" || norm == "LATIN9") { cp = 28605; spec.Canonical = "ISO-8859-15"; }
            else if (norm == "KOI8-R" || norm == "KOI8R") { cp = 20866; spec.Canonical = "KOI8-R"; }
            else if (norm == "KOI8-U" || norm == "KOI8U") { cp = 21866; spec.Canonical = "KOI8-U"; }
            else if (norm == "BIG5" || norm == "BIG-5" || norm == "CP950") { cp = 950; spec.Canonical = "BIG5"; }
            else if (norm == "GBK" || norm == "CP936") { cp = 936; spec.Canonical = "GBK"; }
            else if (norm == "GB2312" || norm == "EUC-CN") { cp = 54936; spec.Canonical = "GB2312"; }
            else if (norm == "EUC-KR" || norm == "EUCKR") { cp = 51949; spec.Canonical = "EUC-KR"; }
            else if (norm.StartsWith("WINDOWS-125") && norm.Length == 12 && norm[11] >= '0' && norm[11] <= '8')
            {
                cp = 1250 + (norm[11] - '0');
                spec.Canonical = norm;
            }
            else if (norm.StartsWith("CP125") && norm.Length == 6 && norm[5] >= '0' && norm[5] <= '8')
            {
                cp = 1250 + (norm[5] - '0');
                spec.Canonical = "WINDOWS-125" + norm[5];
            }
            else if (norm == "CP850") { cp = 850; spec.Canonical = "CP850"; }
            else if (norm == "CP437") { cp = 437; spec.Canonical = "CP437"; }
            else
            {
                webName = s;
                spec.Canonical = s.ToUpperInvariant();
            }

            Encoding strict = MakeStrictEncoding(cp, webName);
            if (strict == null) return null;
            spec.NetEnc = strict;
            return spec;
        }

        private static Encoding MakeStrictEncoding(int codePage, string webName)
        {
            EnsureCodePages();
            try
            {
                Encoding raw = codePage > 0 ? Encoding.GetEncoding(codePage) : Encoding.GetEncoding(webName);
                Encoding cloned = (Encoding)raw.Clone();
                cloned.EncoderFallback = EncoderFallback.ExceptionFallback;
                cloned.DecoderFallback = DecoderFallback.ExceptionFallback;
                return cloned;
            }
            catch
            {
                return null;
            }
        }

        public static bool IsValidEncoding(string name)
        {
            return ResolveEncoding(name) != null;
        }

        private static bool DecodeToCodePoints(byte[] bytes, EncSpec spec, bool ignoreErr, out List<int> cps, out string errKind)
        {
            cps = new List<int>(bytes.Length);
            errKind = null;
            if (bytes == null || bytes.Length == 0) return true;

            if (spec.IsAscii)
            {
                for (int i = 0; i < bytes.Length; i++)
                {
                    if (bytes[i] <= 0x7F) cps.Add(bytes[i]);
                    else if (!ignoreErr) { errKind = "illegal"; return false; }
                }
                return true;
            }
            if (spec.IsLatin1)
            {
                for (int i = 0; i < bytes.Length; i++) cps.Add(bytes[i]);
                return true;
            }
            if (spec.IsUtf8)
            {
                int i = 0;
                int n = bytes.Length;
                while (i < n)
                {
                    byte b0 = bytes[i];
                    if (b0 <= 0x7F)
                    {
                        cps.Add(b0);
                        i++;
                    }
                    else if ((b0 & 0xE0) == 0xC0)
                    {
                        if (i + 1 >= n) { if (!ignoreErr) { errKind = "incomplete"; return false; } break; }
                        byte b1 = bytes[i + 1];
                        if ((b1 & 0xC0) != 0x80 || b0 < 0xC2)
                        {
                            if (!ignoreErr) { errKind = "illegal"; return false; }
                            i++; continue;
                        }
                        int cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F);
                        cps.Add(cp);
                        i += 2;
                    }
                    else if ((b0 & 0xF0) == 0xE0)
                    {
                        if (i + 2 >= n) { if (!ignoreErr) { errKind = "incomplete"; return false; } break; }
                        byte b1 = bytes[i + 1];
                        byte b2 = bytes[i + 2];
                        if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80)
                        {
                            if (!ignoreErr) { errKind = "illegal"; return false; }
                            i++; continue;
                        }
                        int cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F);
                        if (cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF))
                        {
                            if (!ignoreErr) { errKind = "illegal"; return false; }
                            i++; continue;
                        }
                        cps.Add(cp);
                        i += 3;
                    }
                    else if ((b0 & 0xF8) == 0xF0)
                    {
                        if (i + 3 >= n) { if (!ignoreErr) { errKind = "incomplete"; return false; } break; }
                        byte b1 = bytes[i + 1];
                        byte b2 = bytes[i + 2];
                        byte b3 = bytes[i + 3];
                        if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80)
                        {
                            if (!ignoreErr) { errKind = "illegal"; return false; }
                            i++; continue;
                        }
                        int cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
                        if (cp < 0x10000 || cp > 0x10FFFF)
                        {
                            if (!ignoreErr) { errKind = "illegal"; return false; }
                            i++; continue;
                        }
                        cps.Add(cp);
                        i += 4;
                    }
                    else
                    {
                        if (!ignoreErr) { errKind = "illegal"; return false; }
                        i++;
                    }
                }
                return true;
            }
            if (spec.IsUtf32Le || spec.IsUtf32Be)
            {
                int i = 0;
                while (i + 3 < bytes.Length)
                {
                    uint cp = spec.IsUtf32Le
                        ? (uint)(bytes[i] | (bytes[i + 1] << 8) | (bytes[i + 2] << 16) | (bytes[i + 3] << 24))
                        : (uint)((bytes[i] << 24) | (bytes[i + 1] << 16) | (bytes[i + 2] << 8) | bytes[i + 3]);
                    if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF))
                    {
                        if (!ignoreErr) { errKind = "illegal"; return false; }
                        i += 4; continue;
                    }
                    cps.Add((int)cp);
                    i += 4;
                }
                if (i < bytes.Length && !ignoreErr) { errKind = "incomplete"; return false; }
                return true;
            }

            try
            {
                string decoded;
                if (ignoreErr)
                {
                    Encoding loose = (Encoding)spec.NetEnc.Clone();
                    loose.DecoderFallback = new DecoderReplacementFallback("");
                    decoded = loose.GetString(bytes);
                }
                else
                {
                    decoded = spec.NetEnc.GetString(bytes);
                }
                for (int i = 0; i < decoded.Length; i++)
                {
                    char c = decoded[i];
                    if (char.IsHighSurrogate(c))
                    {
                        if (i + 1 < decoded.Length && char.IsLowSurrogate(decoded[i + 1]))
                        {
                            cps.Add(char.ConvertToUtf32(c, decoded[i + 1]));
                            i++;
                        }
                        else if (!ignoreErr)
                        {
                            errKind = "illegal";
                            return false;
                        }
                    }
                    else if (char.IsLowSurrogate(c))
                    {
                        if (!ignoreErr) { errKind = "illegal"; return false; }
                    }
                    else
                    {
                        cps.Add((int)c);
                    }
                }
                return true;
            }
            catch
            {
                errKind = "illegal";
                return false;
            }
        }

        private static string TranslitChar(int cp)
        {
            switch (cp)
            {
                case 0x2018: return "`";
                case 0x2019: return "'";
                case 0x201C: return "\"";
                case 0x201D: return "\"";
                case 0x2013: return "-";
                case 0x2014: return "--";
                case 0x2026: return "...";
                case 0x20AC: return "EUR";
                case 0x00C9: return "'E";
                case 0x00E9: return "'e";
                case 0x00C8: return "`E";
                case 0x00E8: return "`e";
                case 0x00FD: return "'y";
                case 0x00DD: return "'Y";
                case 0x00C0: return "`A";
                case 0x00E0: return "`a";
                case 0x00C1: return "'A";
                case 0x00E1: return "'a";
                case 0x0164: return "T";
                case 0x0165: return "t";
                case 0x016E: return "U";
                case 0x016F: return "u";
                case 0x017D: return "Z";
                case 0x017E: return "z";
                case 0x010C: return "C";
                case 0x010D: return "c";
                case 0x0147: return "N";
                case 0x0148: return "n";
                case 0x0158: return "R";
                case 0x0159: return "r";
                case 0x0160: return "S";
                case 0x0161: return "s";
                case 0x010E: return "D";
                case 0x010F: return "d";
                case 0x011A: return "E";
                case 0x011B: return "e";
            }
            string raw = char.ConvertFromUtf32(cp);
            string decomp = raw.Normalize(NormalizationForm.FormD);
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < decomp.Length; i++)
            {
                UnicodeCategory cat = CharUnicodeInfo.GetUnicodeCategory(decomp[i]);
                if (cat != UnicodeCategory.NonSpacingMark && cat != UnicodeCategory.SpacingCombiningMark && cat != UnicodeCategory.EnclosingMark)
                {
                    sb.Append(decomp[i]);
                }
            }
            string res = sb.ToString();
            if (res.Length == 0 || (res.Length == 1 && res[0] > 0x7F && raw == res))
            {
                return null;
            }
            return res;
        }

        private static bool EncodeFromCodePoints(List<int> cps, EncSpec toSpec, out byte[] outBytes)
        {
            outBytes = new byte[0];
            MemoryStream ms = new MemoryStream(cps.Count * 2);
            StringBuilder chunk = new StringBuilder(cps.Count);
            for (int i = 0; i < cps.Count; i++)
            {
                chunk.Append(char.ConvertFromUtf32(cps[i]));
            }
            string fullStr = chunk.ToString();
            if (!toSpec.Ignore && !toSpec.Translit)
            {
                try
                {
                    outBytes = toSpec.NetEnc.GetBytes(fullStr);
                    return true;
                }
                catch
                {
                    return false;
                }
            }
            if (toSpec.IsUtf8 || toSpec.IsUtf16Le || toSpec.IsUtf16Be || toSpec.IsUtf32Le || toSpec.IsUtf32Be)
            {
                outBytes = toSpec.NetEnc.GetBytes(fullStr);
                return true;
            }

            if (toSpec.Canonical == "ISO-2022-JP")
            {
                try
                {
                    if (toSpec.Ignore)
                    {
                        Encoding loose = (Encoding)toSpec.NetEnc.Clone();
                        loose.EncoderFallback = new EncoderReplacementFallback("");
                        outBytes = loose.GetBytes(fullStr);
                        return true;
                    }
                }
                catch { return false; }
            }

            for (int i = 0; i < cps.Count; i++)
            {
                int cp = cps[i];
                string chStr = char.ConvertFromUtf32(cp);
                try
                {
                    byte[] b = toSpec.NetEnc.GetBytes(chStr);
                    ms.Write(b, 0, b.Length);
                }
                catch
                {
                    if (toSpec.Translit)
                    {
                        string tr = TranslitChar(cp);
                        if (tr != null)
                        {
                            try
                            {
                                byte[] tb = toSpec.NetEnc.GetBytes(tr);
                                ms.Write(tb, 0, tb.Length);
                                continue;
                            }
                            catch { }
                        }
                        if (toSpec.Ignore) continue;
                        ms.WriteByte((byte)'?');
                    }
                    else if (toSpec.Ignore)
                    {
                        continue;
                    }
                    else
                    {
                        return false;
                    }
                }
            }
            outBytes = ms.ToArray();
            return true;
        }

        public static IconvResult Convert(string fnName, string fromEnc, string toEnc, byte[] input)
        {
            IconvResult res = new IconvResult();
            EncSpec fSpec = ResolveEncoding(fromEnc);
            EncSpec tSpec = ResolveEncoding(toEnc);
            if (fSpec == null || tSpec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"" + (fromEnc ?? "") + "\" to \"" + (toEnc ?? "") + "\" is not allowed";
                return res;
            }
            List<int> cps;
            string errKind;
            if (!DecodeToCodePoints(input ?? new byte[0], fSpec, tSpec.Ignore, out cps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + (errKind == "incomplete" ? "(): Detected an incomplete multibyte character in input string" : "(): Detected an illegal character in input string");
                return res;
            }
            byte[] outBytes;
            if (!EncodeFromCodePoints(cps, tSpec, out outBytes))
            {
                res.Ok = false;
                res.ErrorKind = "illegal";
                res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                return res;
            }
            res.Ok = true;
            res.Bytes = outBytes;
            return res;
        }

        public static IconvResult StrLen(string fnName, byte[] input, string enc)
        {
            IconvResult res = new IconvResult();
            EncSpec spec = ResolveEncoding(enc);
            if (spec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"" + (enc ?? "") + "\" to \"UCS-4LE\" is not allowed";
                return res;
            }
            List<int> cps;
            string errKind;
            if (!DecodeToCodePoints(input ?? new byte[0], spec, false, out cps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + (errKind == "incomplete" ? "(): Detected an incomplete multibyte character in input string" : "(): Detected an illegal character in input string");
                return res;
            }
            res.Ok = true;
            res.IntValue = cps.Count;
            return res;
        }

        public static IconvResult Substr(string fnName, byte[] input, long offset, bool hasLength, long length, string enc)
        {
            IconvResult res = new IconvResult();
            EncSpec spec = ResolveEncoding(enc);
            if (spec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"" + (enc ?? "") + "\" to \"UCS-4LE\" is not allowed";
                return res;
            }
            List<int> cps;
            string errKind;
            if (!DecodeToCodePoints(input ?? new byte[0], spec, false, out cps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + (errKind == "incomplete" ? "(): Detected an incomplete multibyte character in input string" : "(): Detected an illegal character in input string");
                return res;
            }
            long len = cps.Count;
            if (len == 0)
            {
                res.Ok = true;
                res.Bytes = new byte[0];
                return res;
            }
            long start = offset;
            if (start < 0) start = len + start;
            if (start < 0) start = 0;
            if (start >= len)
            {
                res.Ok = true;
                res.Bytes = new byte[0];
                return res;
            }
            long end = len;
            if (hasLength)
            {
                if (length < 0) end = len + length;
                else end = start + length;
            }
            if (end > len) end = len;
            if (end <= start)
            {
                res.Ok = true;
                res.Bytes = new byte[0];
                return res;
            }
            List<int> slice = cps.GetRange((int)start, (int)(end - start));
            byte[] outBytes;
            if (!EncodeFromCodePoints(slice, spec, out outBytes))
            {
                res.Ok = false;
                res.ErrorKind = "illegal";
                res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                return res;
            }
            res.Ok = true;
            res.Bytes = outBytes;
            return res;
        }

        public static IconvResult StrPos(string fnName, byte[] hay, byte[] needle, long offset, bool reverse, string enc)
        {
            IconvResult res = new IconvResult();
            EncSpec spec = ResolveEncoding(enc);
            if (spec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"" + (enc ?? "") + "\" to \"UCS-4LE\" is not allowed";
                return res;
            }
            List<int> hCps;
            string errKind;
            if (!DecodeToCodePoints(hay ?? new byte[0], spec, false, out hCps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + (errKind == "incomplete" ? "(): Detected an incomplete multibyte character in input string" : "(): Detected an illegal character in input string");
                return res;
            }
            List<int> nCps;
            if (!DecodeToCodePoints(needle ?? new byte[0], spec, false, out nCps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + (errKind == "incomplete" ? "(): Detected an incomplete multibyte character in input string" : "(): Detected an illegal character in input string");
                return res;
            }
            long hLen = hCps.Count;
            long nLen = nCps.Count;
            if (!reverse && (offset < -hLen || offset > hLen))
            {
                res.Ok = false;
                res.ErrorKind = "value_error";
                res.ErrorMessage = fnName + "(): Argument #3 ($offset) must be contained in argument #1 ($haystack)";
                return res;
            }
            if (nCps.Count == 0)
            {
                res.Ok = true;
                res.IntValue = -1;
                return res;
            }
            if (reverse)
            {
                for (long i = hLen - nLen; i >= 0; i--)
                {
                    bool match = true;
                    for (long j = 0; j < nLen; j++)
                    {
                        if (hCps[(int)(i + j)] != nCps[(int)j]) { match = false; break; }
                    }
                    if (match) { res.Ok = true; res.IntValue = i; return res; }
                }
                res.Ok = true;
                res.IntValue = -1;
                return res;
            }
            else
            {
                long start = offset;
                if (start < 0) start = hLen + start;
                if (start < 0) start = 0;
                for (long i = start; i <= hLen - nLen; i++)
                {
                    bool match = true;
                    for (long j = 0; j < nLen; j++)
                    {
                        if (hCps[(int)(i + j)] != nCps[(int)j]) { match = false; break; }
                    }
                    if (match) { res.Ok = true; res.IntValue = i; return res; }
                }
                res.Ok = true;
                res.IntValue = -1;
                return res;
            }
        }

        private static int HexVal(char c)
        {
            if (c >= '0' && c <= '9') return c - '0';
            if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
            if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
            return -1;
        }

        private static byte[] DecodeQBytes(string qText, out bool ok)
        {
            ok = true;
            MemoryStream ms = new MemoryStream(qText.Length);
            for (int i = 0; i < qText.Length; i++)
            {
                char c = qText[i];
                if (c == '_') ms.WriteByte(0x20);
                else if (c == '=')
                {
                    if (i + 2 < qText.Length)
                    {
                        int h = HexVal(qText[i + 1]);
                        int l = HexVal(qText[i + 2]);
                        if (h >= 0 && l >= 0)
                        {
                            ms.WriteByte((byte)((h << 4) | l));
                            i += 2;
                            continue;
                        }
                    }
                    ok = false;
                    return null;
                }
                else
                {
                    ms.WriteByte((byte)c);
                }
            }
            return ms.ToArray();
        }

        public static IconvResult MimeDecode(string fnName, byte[] input, int mode, string outEnc)
        {
            IconvResult res = new IconvResult();
            EncSpec tSpec = ResolveEncoding(outEnc);
            if (tSpec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"UTF-8\" to \"" + (outEnc ?? "") + "\" is not allowed";
                return res;
            }
            bool strict = (mode & 1) != 0;
            bool cont = (mode & 2) != 0;
            string raw = Encoding.GetEncoding(28591).GetString(input ?? new byte[0]);
            // Unfold CRLF/LF + WSP
            StringBuilder unfoldedSb = new StringBuilder(raw.Length);
            for (int i = 0; i < raw.Length; i++)
            {
                if (raw[i] == '\r' && i + 2 < raw.Length && raw[i + 1] == '\n' && (raw[i + 2] == ' ' || raw[i + 2] == '\t'))
                {
                    i += 1;
                    continue;
                }
                if (raw[i] == '\n' && i + 1 < raw.Length && (raw[i + 1] == ' ' || raw[i + 1] == '\t'))
                {
                    continue;
                }
                unfoldedSb.Append(raw[i]);
            }
            string unfolded = unfoldedSb.ToString();
            MemoryStream outMs = new MemoryStream(unfolded.Length);
            int idx = 0;
            bool prevWasEncodedWord = false;
            int pendingSpaceStart = -1;

            while (idx < unfolded.Length)
            {
                if (unfolded[idx] == '=' && idx + 1 < unfolded.Length && unfolded[idx + 1] == '?')
                {
                    int csStart = idx + 2;
                    int q1 = unfolded.IndexOf('?', csStart);
                    bool treatAsLiteral = (fnName == "iconv_mime_decode_headers" && (q1 < 0 || (csStart < unfolded.Length && (unfolded[csStart] == ' ' || unfolded[csStart] == '\t'))));
                    if (!treatAsLiteral)
                    {
                        int q2 = (q1 > 0) ? unfolded.IndexOf('?', q1 + 1) : -1;
                        int endToken = (q2 > 0) ? unfolded.IndexOf("?=", q2 + 1, StringComparison.Ordinal) : -1;
                        bool syntaxOk = false;
                        bool decodeErr = false;
                        char errScheme = '\0';
                        if (q1 > csStart && q2 == q1 + 2 && endToken >= q2 + 1)
                        {
                            string csRaw = unfolded.Substring(csStart, q1 - csStart);
                            int star = csRaw.IndexOf('*');
                            string csName = (star >= 0) ? csRaw.Substring(0, star) : csRaw;
                            char scheme = char.ToUpperInvariant(unfolded[q1 + 1]);
                            string payload = unfolded.Substring(q2 + 1, endToken - (q2 + 1));
                            bool payloadNoWs = (payload.IndexOf(' ') < 0 && payload.IndexOf('\t') < 0 && payload.IndexOf('\r') < 0 && payload.IndexOf('\n') < 0 && csRaw.IndexOf(' ') < 0 && csRaw.IndexOf('\t') < 0);
                            EncSpec fSpec = ResolveEncoding(csName);
                            if (payloadNoWs && fSpec != null && (scheme == 'B' || scheme == 'Q'))
                            {
                                syntaxOk = true;
                                errScheme = scheme;
                                byte[] rawWordBytes = null;
                                bool decOk = true;
                                bool b64Failed = false;
                                if (scheme == 'B')
                                {
                                    try { rawWordBytes = System.Convert.FromBase64String(payload); }
                                    catch { decOk = false; b64Failed = true; }
                                }
                                else
                                {
                                    for (int pi = 0; pi < payload.Length; pi++)
                                    {
                                        if ((int)payload[pi] >= 0x80)
                                        {
                                            decOk = false;
                                            break;
                                        }
                                    }
                                    if (decOk)
                                    {
                                        rawWordBytes = DecodeQBytes(payload, out decOk);
                                    }
                                }
                                if (b64Failed)
                                {
                                    idx = endToken + 2;
                                    prevWasEncodedWord = false;
                                    pendingSpaceStart = -1;
                                    continue;
                                }
                                if (decOk && rawWordBytes != null)
                                {
                                    IconvResult conv = Convert(fnName, fSpec.RawName, tSpec.RawName, rawWordBytes);
                                    if (conv.Ok)
                                    {
                                        outMs.Write(conv.Bytes, 0, conv.Bytes.Length);
                                        idx = endToken + 2;
                                        prevWasEncodedWord = true;
                                        pendingSpaceStart = -1;
                                        continue;
                                    }
                                }
                                decodeErr = true;
                            }
                        }
                        if (!syntaxOk)
                        {
                            if (!cont)
                            {
                                res.Ok = false;
                                res.ErrorKind = "malformed";
                                res.ErrorMessage = fnName + "(): Malformed string";
                                return res;
                            }
                            if (endToken >= q2 + 1 && q2 > 0)
                            {
                                idx = endToken + 2;
                            }
                            else
                            {
                                while (idx < unfolded.Length && unfolded[idx] != ' ' && unfolded[idx] != '\t') idx++;
                            }
                            prevWasEncodedWord = false;
                            pendingSpaceStart = -1;
                            continue;
                        }
                        if (decodeErr)
                        {
                            if (!cont)
                            {
                                res.Ok = false;
                                res.ErrorKind = "illegal";
                                res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                                return res;
                            }
                            idx = endToken + 2;
                            if (errScheme == 'Q' && idx < unfolded.Length && unfolded[idx] == ' ') idx++;
                            prevWasEncodedWord = false;
                            pendingSpaceStart = -1;
                            continue;
                        }
                    }
                }
                if ((int)unfolded[idx] >= 0x80)
                {
                    if (!cont)
                    {
                        res.Ok = false;
                        res.ErrorKind = "illegal";
                        res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                        return res;
                    }
                    idx++;
                    prevWasEncodedWord = false;
                    pendingSpaceStart = -1;
                    continue;
                }
                if (prevWasEncodedWord && (unfolded[idx] == ' ' || unfolded[idx] == '\t'))
                {
                    if (pendingSpaceStart < 0) pendingSpaceStart = idx;
                    int scan = idx;
                    while (scan < unfolded.Length && (unfolded[scan] == ' ' || unfolded[scan] == '\t')) scan++;
                    if (scan < unfolded.Length && scan + 1 < unfolded.Length && unfolded[scan] == '=' && unfolded[scan + 1] == '?')
                    {
                        idx = scan;
                        continue;
                    }
                }
                prevWasEncodedWord = false;
                pendingSpaceStart = -1;
                byte[] chBytes = Encoding.GetEncoding(28591).GetBytes(new char[] { unfolded[idx] });
                outMs.Write(chBytes, 0, chBytes.Length);
                idx++;
            }
            res.Ok = true;
            res.Bytes = outMs.ToArray();
            return res;
        }

        public static IconvResult MimeDecodeHeaders(string fnName, byte[] input, int mode, string outEnc)
        {
            IconvResult res = new IconvResult();
            EncSpec tSpec = ResolveEncoding(outEnc);
            if (tSpec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"UTF-8\" to \"" + (outEnc ?? "") + "\" is not allowed";
                return res;
            }
            string raw = Encoding.GetEncoding(28591).GetString(input ?? new byte[0]);
            string[] lines = raw.Replace("\r\n", "\n").Split('\n');
            List<string> merged = new List<string>();
            for (int i = 0; i < lines.Length; i++)
            {
                string ln = lines[i];
                if (ln.Length == 0) break;
                if ((ln[0] == ' ' || ln[0] == '\t') && merged.Count > 0)
                {
                    merged[merged.Count - 1] = merged[merged.Count - 1] + " " + ln.TrimStart(' ', '\t');
                }
                else
                {
                    merged.Add(ln);
                }
            }
            res.Headers = new List<KeyValuePair<string, byte[]>>();
            for (int i = 0; i < merged.Count; i++)
            {
                string hdr = merged[i];
                int col = hdr.IndexOf(':');
                if (col <= 0)
                {
                    if ((mode & 2) == 0)
                    {
                        res.Ok = false;
                        res.ErrorKind = "generic";
                        res.ErrorMessage = fnName + "(): Malformed header";
                        return res;
                    }
                    continue;
                }
                string hName = hdr.Substring(0, col);
                string hVal = hdr.Substring(col + 1).TrimStart(' ', '\t');
                IconvResult dec = MimeDecode(fnName, Encoding.GetEncoding(28591).GetBytes(hVal), mode, outEnc);
                if (!dec.Ok)
                {
                    if ((mode & 2) != 0) continue;
                    return dec;
                }
                res.Headers.Add(new KeyValuePair<string, byte[]>(hName, dec.Bytes));
            }
            res.Ok = true;
            return res;
        }

        public static IconvResult MimeEncode(string fnName, string fieldName, byte[] fieldVal, string scheme, string inCharset, string outCharset, int lineLen, string lineBreak)
        {
            IconvResult res = new IconvResult();
            EncSpec iSpec = ResolveEncoding(inCharset);
            EncSpec oSpec = ResolveEncoding(outCharset);
            if (iSpec == null || oSpec == null)
            {
                res.Ok = false;
                res.ErrorKind = "encoding";
                res.ErrorMessage = fnName + "(): Wrong encoding, conversion from \"" + (inCharset ?? "") + "\" to \"" + (outCharset ?? "") + "\" is not allowed";
                return res;
            }
            string sch = string.IsNullOrEmpty(scheme) ? "B" : scheme.ToUpperInvariant();
            if (sch != "B" && sch != "Q") sch = "B";
            if (lineLen <= 0) lineLen = 76;
            string lb = string.IsNullOrEmpty(lineBreak) ? "\r\n" : lineBreak;

            List<int> cps;
            string errKind;
            if (!DecodeToCodePoints(fieldVal ?? new byte[0], iSpec, false, out cps, out errKind))
            {
                res.Ok = false;
                res.ErrorKind = errKind;
                res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                return res;
            }
            byte[] convertedBytes;
            if (!EncodeFromCodePoints(cps, oSpec, out convertedBytes))
            {
                res.Ok = false;
                res.ErrorKind = "illegal";
                res.ErrorMessage = fnName + "(): Detected an illegal character in input string";
                return res;
            }

            string prefix = fieldName + ": ";
            string outCsDisp = string.IsNullOrEmpty(outCharset) ? oSpec.Canonical : outCharset;
            string wordHead = "=?" + outCsDisp + "?" + sch + "?";
            string wordTail = "?=";
            int minChunk = wordHead.Length + wordTail.Length + 4;
            if (lineLen < minChunk && lineLen < prefix.Length + minChunk)
            {
                // Still produce at least 1 char per line if tiny lineLen
            }

            StringBuilder outSb = new StringBuilder();
            outSb.Append(prefix);
            int curLineLen = prefix.Length;
            int charIdx = 0;

            while (charIdx < cps.Count)
            {
                int avail = lineLen - curLineLen - wordHead.Length - wordTail.Length;
                if (avail < 4 && curLineLen > 1)
                {
                    outSb.Append(lb).Append(' ');
                    curLineLen = 1;
                    avail = lineLen - curLineLen - wordHead.Length - wordTail.Length;
                }
                if (avail < 4) avail = 4;

                if (sch == "B")
                {
                    int maxRaw = (avail / 4) * 3;
                    if (maxRaw < 1) maxRaw = 1;
                    MemoryStream pieceMs = new MemoryStream();
                    while (charIdx < cps.Count)
                    {
                        List<int> one = new List<int>(1);
                        one.Add(cps[charIdx]);
                        byte[] cb;
                        if (!EncodeFromCodePoints(one, oSpec, out cb)) break;
                        if (pieceMs.Length > 0 && pieceMs.Length + cb.Length > maxRaw) break;
                        pieceMs.Write(cb, 0, cb.Length);
                        charIdx++;
                        if (pieceMs.Length >= maxRaw) break;
                    }
                    string b64 = System.Convert.ToBase64String(pieceMs.ToArray());
                    outSb.Append(wordHead).Append(b64).Append(wordTail);
                    curLineLen += wordHead.Length + b64.Length + wordTail.Length;
                }
                else
                {
                    StringBuilder qSb = new StringBuilder();
                    while (charIdx < cps.Count)
                    {
                        List<int> one = new List<int>(1);
                        one.Add(cps[charIdx]);
                        byte[] cb;
                        if (!EncodeFromCodePoints(one, oSpec, out cb)) break;
                        StringBuilder chQ = new StringBuilder();
                        for (int bi = 0; bi < cb.Length; bi++)
                        {
                            byte b = cb[bi];
                            if (b == 0x20) chQ.Append("=20");
                            else if ((b >= 'A' && b <= 'Z') || (b >= 'a' && b <= 'z') || (b >= '0' && b <= '9') || b == '!' || b == '*' || b == '+' || b == '-' || b == '/') chQ.Append((char)b);
                            else chQ.Append('=').Append(b.ToString("X2"));
                        }
                        if (qSb.Length > 0 && qSb.Length + chQ.Length > avail) break;
                        qSb.Append(chQ.ToString());
                        charIdx++;
                        if (qSb.Length >= avail) break;
                    }
                    outSb.Append(wordHead).Append(qSb.ToString()).Append(wordTail);
                    curLineLen += wordHead.Length + qSb.Length + wordTail.Length;
                }
            }
            if (cps.Count == 0)
            {
                outSb.Append(wordHead).Append(wordTail);
            }
            res.Ok = true;
            res.Bytes = Encoding.ASCII.GetBytes(outSb.ToString());
            return res;
        }
    }
}
'@

if (-not ('AllPhp.IconvRuntime.PhpIconvOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'iconv' $script:ALLPhpIconvCsCode
}
