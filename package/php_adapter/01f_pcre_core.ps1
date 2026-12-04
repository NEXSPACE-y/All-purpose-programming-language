# Phase 3 Batch 3-6: ext/pcre runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpPcreCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace AllPhp.PcreRuntime
{
    public sealed class PcreGroupInfo
    {
        public int PcreNumber;
        public string NetGroupName;
        public string PhpName; // null if unnamed
    }

    public sealed class PcreCaptureEntry
    {
        public bool IsMatched;
        public int PcreNumber;
        public string PhpName;
        public byte[] ValueBytes;
        public int ByteOffset;
    }

    public sealed class PcreMatchSet
    {
        public List<PcreCaptureEntry> Entries;
    }

    public sealed class PcreResult
    {
        public bool Success;
        public int ErrorCode;
        public string WarningMessage;
        public bool Matched;
        public int MatchCount;
        public byte[] ResultBytes;
        public bool OomTriggered;
        public long OomNeededBytes;
        public bool IsOffsetOutOfBounds;
        public List<PcreCaptureEntry> SingleCaptures;
        public List<PcreMatchSet> MatchSets;
        public List<byte[]> SplitParts;
        public List<int> SplitOffsets;
        public bool HasNamedGroups;
        public int MaxPcreGroupNumber;
    }

    public sealed class CompiledPcre
    {
        public Regex RegexObj;
        public bool IsUtf8;
        public bool IsAnchored;
        public bool IsExtended;
        public bool IsUngreedy;
        public bool IsDollarEndOnly;
        public bool IsDupNames;
        public bool IsStudy;
        public bool HasKReset;
        public string KResetNetName;
        public List<PcreGroupInfo> Groups;
        public Dictionary<string, List<PcreGroupInfo>> GroupsByPhpName;
        public bool HasNamedGroups;
        public int MaxPcreGroupNumber;
        public bool IsSimpleEmptyPattern;
        public string WarningMessage;
        public int ErrorCode;
    }

    public static class PhpPcreOps
    {
        private static readonly object CacheLock = new object();
        private static readonly Dictionary<string, CompiledPcre> PatternCache = new Dictionary<string, CompiledPcre>(StringComparer.Ordinal);
        private static readonly UTF8Encoding StrictUtf8 = new UTF8Encoding(false, true);
        private static readonly Encoding Latin1 = Encoding.GetEncoding(28591);
        private static object _lastUtf8Token;
        private static byte[] _lastUtf8Bytes;
        private static string _lastUtf8Str;
        private static int[] _lastUtf16Map;
        private static bool _lastUtf8IsAscii;

        public const int PREG_PATTERN_ORDER = 1;
        public const int PREG_SET_ORDER = 2;
        public const int PREG_OFFSET_CAPTURE = 256;
        public const int PREG_UNMATCHED_AS_NULL = 512;

        public const int PREG_SPLIT_NO_EMPTY = 1;
        public const int PREG_SPLIT_DELIM_CAPTURE = 2;
        public const int PREG_SPLIT_OFFSET_CAPTURE = 4;

        public const int PREG_GREP_INVERT = 1;

        public const int PREG_NO_ERROR = 0;
        public const int PREG_INTERNAL_ERROR = 1;
        public const int PREG_BACKTRACK_LIMIT_ERROR = 2;
        public const int PREG_RECURSION_LIMIT_ERROR = 3;
        public const int PREG_BAD_UTF8_ERROR = 4;
        public const int PREG_BAD_UTF8_OFFSET_ERROR = 5;
        public const int PREG_JIT_STACKLIMIT_ERROR = 6;

        public static string GetErrorMessage(long code)
        {
            switch (code)
            {
                case 0: return "No error";
                case 1: return "Internal error";
                case 2: return "Backtrack limit exhausted";
                case 3: return "Recursion limit exhausted";
                case 4: return "Malformed UTF-8 characters, possibly incorrectly encoded";
                case 5: return "The offset did not correspond to the beginning of a valid UTF-8 code point";
                case 6: return "JIT stack limit exhausted";
                default: return "";
            }
        }

        public static byte[] Quote(byte[] strBytes, byte[] delimBytes)
        {
            if (strBytes == null) return new byte[0];
            bool hasDelim = (delimBytes != null && delimBytes.Length > 0);
            byte delim = hasDelim ? delimBytes[0] : (byte)0;

            List<byte> outBytes = new List<byte>(strBytes.Length * 2);
            for (int i = 0; i < strBytes.Length; i++)
            {
                byte b = strBytes[i];
                if (b == 0)
                {
                    outBytes.Add((byte)'\\');
                    outBytes.Add((byte)'0');
                    outBytes.Add((byte)'0');
                    outBytes.Add((byte)'0');
                    continue;
                }
                bool isSpecial =
                    b == (byte)'.' || b == (byte)'\\' || b == (byte)'+' || b == (byte)'*' ||
                    b == (byte)'?' || b == (byte)'[' || b == (byte)'^' || b == (byte)']' ||
                    b == (byte)'$' || b == (byte)'(' || b == (byte)')' || b == (byte)'{' ||
                    b == (byte)'}' || b == (byte)'=' || b == (byte)'!' || b == (byte)'<' ||
                    b == (byte)'>' || b == (byte)'|' || b == (byte)':' || b == (byte)'-' ||
                    b == (byte)'#';
                if (isSpecial || (hasDelim && b == delim))
                {
                    outBytes.Add((byte)'\\');
                }
                outBytes.Add(b);
            }
            return outBytes.ToArray();
        }

        private static bool IsBracketDelimiter(byte b, out byte closing)
        {
            switch (b)
            {
                case (byte)'(': closing = (byte)')'; return true;
                case (byte)'[': closing = (byte)']'; return true;
                case (byte)'{': closing = (byte)'}'; return true;
                case (byte)'<': closing = (byte)'>'; return true;
                default: closing = b; return false;
            }
        }

        private static bool IsAsciiWhitespace(byte b)
        {
            return b == (byte)' ' || b == (byte)'\t' || b == (byte)'\n' || b == (byte)'\r' || b == (byte)'\f' || b == (byte)'\v';
        }

        private static bool IsInvalidDelimiter(byte b)
        {
            if (b == 0 || b == (byte)'\\') return true;
            if ((b >= (byte)'0' && b <= (byte)'9') ||
                (b >= (byte)'a' && b <= (byte)'z') ||
                (b >= (byte)'A' && b <= (byte)'Z'))
            {
                return true;
            }
            return IsAsciiWhitespace(b);
        }

        private static bool TryValidateStrictUtf8(byte[] bytes, out string text)
        {
            text = null;
            if (bytes == null || bytes.Length == 0)
            {
                text = "";
                return true;
            }
            try
            {
                text = StrictUtf8.GetString(bytes);
                return true;
            }
            catch
            {
                return false;
            }
        }

        private static string BytesToLatin1String(byte[] bytes)
        {
            if (bytes == null || bytes.Length == 0) return "";
            char[] chars = new char[bytes.Length];
            for (int i = 0; i < bytes.Length; i++)
            {
                chars[i] = (char)bytes[i];
            }
            return new string(chars);
        }

        private static byte[] Latin1StringToBytes(string s)
        {
            if (string.IsNullOrEmpty(s)) return new byte[0];
            byte[] bytes = new byte[s.Length];
            for (int i = 0; i < s.Length; i++)
            {
                bytes[i] = (byte)(s[i] & 0xFF);
            }
            return bytes;
        }

        private static byte[] SubstringToBytes(string s, bool isUtf8)
        {
            if (string.IsNullOrEmpty(s)) return new byte[0];
            if (isUtf8) return StrictUtf8.GetBytes(s);
            return Latin1StringToBytes(s);
        }

        private static int[] BuildUtf16ToByteOffsetMap(string s)
        {
            int[] map = new int[s.Length + 1];
            int bytePos = 0;
            for (int i = 0; i < s.Length; i++)
            {
                map[i] = bytePos;
                char c = s[i];
                if (c < 0x80)
                {
                    bytePos += 1;
                }
                else if (c < 0x800)
                {
                    bytePos += 2;
                }
                else if (char.IsHighSurrogate(c) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    map[i + 1] = bytePos; // inside surrogate pair
                    bytePos += 4;
                    i++;
                }
                else
                {
                    bytePos += 3;
                }
            }
            map[s.Length] = bytePos;
            return map;
        }

        private static bool TryDecodeUtf8Cached(byte[] rawBytes, object subjectToken, out string text, out int[] utf16Map, out bool isAllAscii)
        {
            text = null;
            utf16Map = null;
            isAllAscii = false;

            if (rawBytes == null || rawBytes.Length == 0)
            {
                text = "";
                isAllAscii = true;
                return true;
            }

            if (subjectToken != null)
            {
                lock (CacheLock)
                {
                    if (object.ReferenceEquals(subjectToken, _lastUtf8Token) && _lastUtf8Bytes != null && _lastUtf8Bytes.Length == rawBytes.Length)
                    {
                        text = _lastUtf8Str;
                        utf16Map = _lastUtf16Map;
                        isAllAscii = _lastUtf8IsAscii;
                        return true;
                    }
                }
            }

            bool allAscii = true;
            for (int i = 0; i < rawBytes.Length; i++)
            {
                if (rawBytes[i] >= 0x80)
                {
                    allAscii = false;
                    break;
                }
            }

            if (allAscii)
            {
                text = Encoding.ASCII.GetString(rawBytes);
                isAllAscii = true;
                utf16Map = null;
            }
            else
            {
                if (!TryValidateStrictUtf8(rawBytes, out text))
                {
                    return false;
                }
                isAllAscii = false;
                utf16Map = BuildUtf16ToByteOffsetMap(text);
            }

            if (subjectToken != null)
            {
                lock (CacheLock)
                {
                    _lastUtf8Token = subjectToken;
                    _lastUtf8Bytes = rawBytes;
                    _lastUtf8Str = text;
                    _lastUtf16Map = utf16Map;
                    _lastUtf8IsAscii = isAllAscii;
                }
            }
            return true;
        }

        private static int FindCharOffsetFromByteOffset(byte[] rawBytes, int targetByteOffset, string utf8Str, int[] cachedMap, bool isAllAscii, bool isUtf8, out int errorCode, out bool outOfBounds)
        {
            errorCode = PREG_NO_ERROR;
            outOfBounds = false;
            int len = rawBytes.Length;
            if (targetByteOffset < 0)
            {
                targetByteOffset = len + targetByteOffset;
                if (targetByteOffset < 0)
                {
                    return 0;
                }
            }
            if (targetByteOffset > len)
            {
                outOfBounds = true;
                return -1;
            }
            if (!isUtf8 || isAllAscii)
            {
                return targetByteOffset;
            }
            if (targetByteOffset < len && (rawBytes[targetByteOffset] & 0xC0) == 0x80)
            {
                errorCode = PREG_BAD_UTF8_OFFSET_ERROR;
                return -1;
            }
            if (targetByteOffset == 0) return 0;
            if (targetByteOffset == len) return utf8Str.Length;
            int[] map = cachedMap != null ? cachedMap : BuildUtf16ToByteOffsetMap(utf8Str);
            for (int i = 0; i < map.Length; i++)
            {
                if (map[i] == targetByteOffset)
                {
                    return i;
                }
            }
            errorCode = PREG_BAD_UTF8_OFFSET_ERROR;
            return -1;
        }

        public static CompiledPcre Compile(byte[] rawPattern)
        {
            if (rawPattern == null || rawPattern.Length == 0)
            {
                return MakeCompileError("Empty regular expression", PREG_INTERNAL_ERROR);
            }

            string cacheKey = Convert.ToBase64String(rawPattern);
            lock (CacheLock)
            {
                CompiledPcre cached;
                if (PatternCache.TryGetValue(cacheKey, out cached))
                {
                    return cached;
                }
            }

            CompiledPcre compiled = CompileInternal(rawPattern);
            lock (CacheLock)
            {
                if (PatternCache.Count >= 512)
                {
                    PatternCache.Clear();
                }
                PatternCache[cacheKey] = compiled;
            }
            return compiled;
        }

        private static CompiledPcre MakeCompileError(string msg, int errorCode)
        {
            CompiledPcre c = new CompiledPcre();
            c.WarningMessage = msg;
            c.ErrorCode = errorCode;
            return c;
        }

        private static CompiledPcre CompileInternal(byte[] rawPattern)
        {
            int start = 0;
            while (start < rawPattern.Length && IsAsciiWhitespace(rawPattern[start]))
            {
                start++;
            }
            if (start >= rawPattern.Length)
            {
                return MakeCompileError("Empty regular expression", PREG_INTERNAL_ERROR);
            }

            byte openDelim = rawPattern[start];
            if (IsInvalidDelimiter(openDelim))
            {
                return MakeCompileError("Delimiter must not be alphanumeric, backslash, or NUL byte", PREG_INTERNAL_ERROR);
            }

            byte closeDelim;
            bool isBracket = IsBracketDelimiter(openDelim, out closeDelim);

            int endDelimPos = -1;
            int depth = 1;
            for (int i = start + 1; i < rawPattern.Length; i++)
            {
                byte b = rawPattern[i];
                if (b == (byte)'\\')
                {
                    i++; // skip escaped byte
                    continue;
                }
                if (isBracket)
                {
                    if (b == openDelim)
                    {
                        depth++;
                    }
                    else if (b == closeDelim)
                    {
                        depth--;
                        if (depth == 0)
                        {
                            endDelimPos = i;
                            break;
                        }
                    }
                }
                else
                {
                    if (b == closeDelim)
                    {
                        endDelimPos = i;
                        break;
                    }
                }
            }

            if (endDelimPos < 0)
            {
                char dc = (char)closeDelim;
                return MakeCompileError("No ending " + (isBracket ? "matching " : "") + "delimiter '" + dc + "' found", PREG_INTERNAL_ERROR);
            }

            int bodyLen = endDelimPos - (start + 1);
            byte[] bodyBytes = new byte[bodyLen];
            if (bodyLen > 0)
            {
                Buffer.BlockCopy(rawPattern, start + 1, bodyBytes, 0, bodyLen);
            }

            bool isCaseInsensitive = false;
            bool isMultiline = false;
            bool isSingleline = false;
            bool isExtended = false;
            bool isAnchored = false;
            bool isDollarEndOnly = false;
            bool isUngreedy = false;
            bool isUtf8 = false;
            bool isDupNames = false;
            bool isStudy = false;
            bool isNoAutoCapture = false;
            bool isCaselessRestrict = false;

            for (int i = endDelimPos + 1; i < rawPattern.Length; i++)
            {
                byte m = rawPattern[i];
                if (m == 0)
                {
                    return MakeCompileError("NUL byte is not a valid modifier", PREG_INTERNAL_ERROR);
                }
                if (IsAsciiWhitespace(m)) continue;
                switch (m)
                {
                    case (byte)'i': isCaseInsensitive = true; break;
                    case (byte)'m': isMultiline = true; break;
                    case (byte)'s': isSingleline = true; break;
                    case (byte)'x': isExtended = true; break;
                    case (byte)'A': isAnchored = true; break;
                    case (byte)'D': isDollarEndOnly = true; break;
                    case (byte)'U': isUngreedy = true; break;
                    case (byte)'u': isUtf8 = true; break;
                    case (byte)'J': isDupNames = true; break;
                    case (byte)'S': isStudy = true; break;
                    case (byte)'X': break; // PCRE_EXTRA
                    case (byte)'n': isNoAutoCapture = true; break;
                    case (byte)'r': isCaselessRestrict = true; break;
                    default:
                        return MakeCompileError("Unknown modifier '" + (char)m + "'", PREG_INTERNAL_ERROR);
                }
            }

            string bodyText;
            if (isUtf8)
            {
                if (!TryValidateStrictUtf8(bodyBytes, out bodyText))
                {
                    return MakeCompileError("Compilation failed: UTF-8 error: isolated byte or invalid sequence", PREG_BAD_UTF8_ERROR);
                }
            }
            else
            {
                bodyText = BytesToLatin1String(bodyBytes);
            }

            bool useAsciiOnlyCaseless = (isCaselessRestrict && isCaseInsensitive);

            // Translate PCRE body into .NET Regex
            List<PcreGroupInfo> groups = new List<PcreGroupInfo>();
            bool hasKReset = false;
            string kResetNetName = "__all_k_reset";
            string translateErr;
            string netPattern = TranslatePcreToNet(
                bodyText,
                isUtf8,
                isExtended,
                isUngreedy,
                isDollarEndOnly,
                isDupNames,
                isNoAutoCapture,
                isMultiline,
                isAnchored,
                useAsciiOnlyCaseless,
                groups,
                out hasKReset,
                out translateErr);

            if (translateErr != null)
            {
                return MakeCompileError("Compilation failed: " + translateErr, PREG_INTERNAL_ERROR);
            }

            RegexOptions opts = RegexOptions.CultureInvariant;
            if (isCaseInsensitive && !useAsciiOnlyCaseless) opts |= RegexOptions.IgnoreCase;
            if (isMultiline) opts |= RegexOptions.Multiline;
            if (isSingleline) opts |= RegexOptions.Singleline;
            if (isExtended) opts |= RegexOptions.IgnorePatternWhitespace;

            Regex rx;
            try
            {
                rx = new Regex(netPattern, opts, TimeSpan.FromMilliseconds(2500));
            }
            catch (Exception ex)
            {
                return MakeCompileError("Compilation failed: " + ex.Message, PREG_INTERNAL_ERROR);
            }

            CompiledPcre res = new CompiledPcre();
            res.RegexObj = rx;
            res.IsUtf8 = isUtf8;
            res.IsAnchored = isAnchored;
            res.IsExtended = isExtended;
            res.IsUngreedy = isUngreedy;
            res.IsDollarEndOnly = isDollarEndOnly;
            res.IsDupNames = isDupNames;
            res.IsStudy = isStudy;
            res.HasKReset = hasKReset;
            res.KResetNetName = kResetNetName;
            res.Groups = groups;
            res.GroupsByPhpName = new Dictionary<string, List<PcreGroupInfo>>(StringComparer.Ordinal);
            bool hasNamed = false;
            int maxNum = 0;
            for (int g = 0; g < groups.Count; g++)
            {
                PcreGroupInfo gi = groups[g];
                if (gi.PcreNumber > maxNum) maxNum = gi.PcreNumber;
                if (!string.IsNullOrEmpty(gi.PhpName))
                {
                    hasNamed = true;
                    List<PcreGroupInfo> lst;
                    if (!res.GroupsByPhpName.TryGetValue(gi.PhpName, out lst))
                    {
                        lst = new List<PcreGroupInfo>();
                        res.GroupsByPhpName[gi.PhpName] = lst;
                    }
                    lst.Add(gi);
                }
            }
            res.HasNamedGroups = hasNamed;
            res.MaxPcreGroupNumber = maxNum;
            res.IsSimpleEmptyPattern = (bodyText.Length == 0);
            res.ErrorCode = PREG_NO_ERROR;
            return res;
        }

        private sealed class ParenFrame
        {
            public bool PrevUngreedy;
            public bool PrevExtended;
            public bool PrevNoAutoCapture;
            public bool PrevDupNames;
            public bool IsLookaround;
        }

        private static string TranslatePcreToNet(
            string pat,
            bool isUtf8,
            bool initExtended,
            bool initUngreedy,
            bool isDollarEndOnly,
            bool initDupNames,
            bool initNoAutoCapture,
            bool initMultiline,
            bool isAnchored,
            bool useAsciiOnlyCaseless,
            List<PcreGroupInfo> groups,
            out bool hasKReset,
            out string errorMsg)
        {
            hasKReset = false;
            errorMsg = null;

            int i = 0;
            int len = pat.Length;

            // Handle leading PCRE verbs like (*UTF8), (*UCP), (*CRLF), (*ANYCRLF), (*NO_JIT), (*LIMIT_MATCH=...), etc.
            while (i + 2 < len && pat[i] == '(' && pat[i + 1] == '*')
            {
                int closeIdx = pat.IndexOf(')', i + 2);
                if (closeIdx < 0) break;
                string verb = pat.Substring(i + 2, closeIdx - (i + 2));
                if (verb == "UTF" || verb == "UTF8" || verb == "UCP" ||
                    verb == "NO_JIT" || verb == "NO_AUTO_POSSESS" || verb == "NO_START_OPT" ||
                    verb == "CR" || verb == "LF" || verb == "CRLF" || verb == "ANYCRLF" || verb == "ANY" ||
                    verb == "BSR_ANYCRLF" || verb == "BSR_UNICODE" ||
                    verb.StartsWith("LIMIT_MATCH=", StringComparison.Ordinal) ||
                    verb.StartsWith("LIMIT_DEPTH=", StringComparison.Ordinal) ||
                    verb.StartsWith("LIMIT_HEAP=", StringComparison.Ordinal))
                {
                    i = closeIdx + 1;
                    continue;
                }
                break;
            }

            StringBuilder sb = new StringBuilder(pat.Length * 2 + 16);
            if (isAnchored)
            {
                sb.Append(@"\G(?:");
            }

            Stack<ParenFrame> parenStack = new Stack<ParenFrame>();
            bool curUngreedy = initUngreedy;
            bool curExtended = initExtended;
            bool curNoAutoCapture = initNoAutoCapture;
            bool curDupNames = initDupNames;
            int lookaroundDepth = 0;

            int nextGroupNum = 1;
            Dictionary<string, string> namedToFirstNet = new Dictionary<string, string>(StringComparer.Ordinal);
            Dictionary<int, string> numToNet = new Dictionary<int, string>();

            bool inCharClass = false;
            bool charClassFirst = false;
            bool hasAtom = false;

            while (i < len)
            {
                char c = pat[i];

                if (inCharClass)
                {
                    if (c == '\\' && i + 1 < len)
                    {
                        string escErr;
                        string esc = TranslateEscape(pat, ref i, isUtf8, true, numToNet, namedToFirstNet, out escErr);
                        if (escErr != null) { errorMsg = escErr; return null; }
                        sb.Append(esc);
                        charClassFirst = false;
                        continue;
                    }
                    if (c == '[' && i + 1 < len && pat[i + 1] == ':')
                    {
                        int closeCol = pat.IndexOf(":]", i + 2, StringComparison.Ordinal);
                        if (closeCol > 0)
                        {
                            string posixName = pat.Substring(i + 2, closeCol - (i + 2));
                            string mappedPosix = MapPosixClass(posixName, isUtf8);
                            if (mappedPosix != null)
                            {
                                sb.Append(mappedPosix);
                                i = closeCol + 2;
                                charClassFirst = false;
                                continue;
                            }
                        }
                    }
                    if (c == ']' && !charClassFirst)
                    {
                        inCharClass = false;
                        sb.Append(']');
                        i++;
                        hasAtom = true;
                        AppendConvertedQuantifierIfAny(pat, ref i, sb, curUngreedy);
                        continue;
                    }
                    if (c == '^' && charClassFirst)
                    {
                        sb.Append('^');
                        i++;
                        charClassFirst = true;
                        continue;
                    }
                    if (useAsciiOnlyCaseless && IsAsciiLetter(c))
                    {
                        if (i + 2 < len && pat[i + 1] == '-' && pat[i + 2] != ']' && IsAsciiLetter(pat[i + 2]))
                        {
                            char c2 = pat[i + 2];
                            sb.Append(char.ToLowerInvariant(c)).Append('-').Append(char.ToLowerInvariant(c2));
                            sb.Append(char.ToUpperInvariant(c)).Append('-').Append(char.ToUpperInvariant(c2));
                            i += 3;
                            charClassFirst = false;
                            continue;
                        }
                        sb.Append(char.ToLowerInvariant(c)).Append(char.ToUpperInvariant(c));
                        charClassFirst = false;
                        i++;
                        continue;
                    }
                    if (c == '\0')
                    {
                        sb.Append(@"\x00");
                    }
                    else
                    {
                        sb.Append(c);
                    }
                    charClassFirst = false;
                    i++;
                    continue;
                }

                // Extended mode comment or whitespace outside char class
                if (curExtended && c == '#')
                {
                    int nl = pat.IndexOf('\n', i);
                    if (nl < 0)
                    {
                        sb.Append(pat.Substring(i));
                        i = len;
                    }
                    else
                    {
                        sb.Append(pat.Substring(i, nl - i + 1));
                        i = nl + 1;
                    }
                    continue;
                }

                if (c == '\\')
                {
                    if (i + 1 < len && pat[i + 1] == 'K')
                    {
                        if (lookaroundDepth > 0)
                        {
                            errorMsg = @"\K is not allowed in lookarounds (but see PCRE2_EXTRA_ALLOW_LOOKAROUND_BSK) at offset " + (i + 3).ToString(CultureInfo.InvariantCulture);
                            return null;
                        }
                        hasKReset = true;
                        sb.Append(@"(?<__all_k_reset>)");
                        i += 2;
                        hasAtom = false;
                        continue;
                    }
                    if (i + 1 < len && pat[i + 1] == 'Q')
                    {
                        int endQ = pat.IndexOf(@"\E", i + 2, StringComparison.Ordinal);
                        string lit;
                        if (endQ >= 0)
                        {
                            lit = pat.Substring(i + 2, endQ - (i + 2));
                            i = endQ + 2;
                        }
                        else
                        {
                            lit = pat.Substring(i + 2);
                            i = len;
                        }
                        sb.Append(Regex.Escape(lit));
                        hasAtom = (lit.Length > 0);
                        continue;
                    }
                    if (i + 1 < len && pat[i + 1] == 'G')
                    {
                        sb.Append(@"\G");
                        i += 2;
                        hasAtom = false;
                        continue;
                    }
                    char escNext = (i + 1 < len) ? pat[i + 1] : '\0';
                    string escErr;
                    string esc = TranslateEscape(pat, ref i, isUtf8, false, numToNet, namedToFirstNet, out escErr);
                    if (escErr != null) { errorMsg = escErr; return null; }
                    sb.Append(esc);
                    hasAtom = !(escNext == 'b' || escNext == 'B' || escNext == 'A' || escNext == 'Z' || escNext == 'z');
                    if (hasAtom)
                    {
                        AppendConvertedQuantifierIfAny(pat, ref i, sb, curUngreedy);
                    }
                    continue;
                }

                if (c == '[')
                {
                    inCharClass = true;
                    charClassFirst = true;
                    sb.Append('[');
                    i++;
                    continue;
                }

                if (c == '$')
                {
                    if (isDollarEndOnly)
                    {
                        sb.Append(@"\z");
                    }
                    else
                    {
                        sb.Append('$');
                    }
                    i++;
                    hasAtom = false;
                    continue;
                }

                if ((c == '*' || c == '+' || c == '?') && !hasAtom)
                {
                    errorMsg = "quantifier does not follow a repeatable item at offset " + i.ToString(CultureInfo.InvariantCulture);
                    return null;
                }

                if (c == '(')
                {
                    if (i + 1 < len && pat[i + 1] == '*')
                    {
                        int closeVerb = pat.IndexOf(')', i + 2);
                        if (closeVerb >= 0)
                        {
                            string verbBody = pat.Substring(i + 2, closeVerb - (i + 2));
                            if (verbBody == "FAIL" || verbBody == "F")
                            {
                                sb.Append("(?!)");
                            }
                            // Other PCRE verbs like (*MARK:...), (*PRUNE), (*SKIP), (*COMMIT), (*THEN), (*ACCEPT)
                            // Pass through empty non-capturing match so they don't trigger quantifier errors.
                            i = closeVerb + 1;
                            hasAtom = false;
                            continue;
                        }
                    }

                    if (i + 1 < len && pat[i + 1] == '?')
                    {
                        if (i + 2 < len && pat[i + 2] == '#')
                        {
                            int endC = pat.IndexOf(')', i + 3);
                            if (endC < 0)
                            {
                                errorMsg = "missing closing parenthesis for comment";
                                return null;
                            }
                            sb.Append(pat, i, endC - i + 1);
                            i = endC + 1;
                            continue;
                        }
                        if (i + 2 < len && pat[i + 2] == ':')
                        {
                            PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                            sb.Append("(?:");
                            i += 3;
                            hasAtom = false;
                            continue;
                        }
                        if (i + 2 < len && (pat[i + 2] == '=' || pat[i + 2] == '!' || pat[i + 2] == '>'))
                        {
                            bool isLa = (pat[i + 2] == '=' || pat[i + 2] == '!');
                            if (isLa) lookaroundDepth++;
                            PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, isLa);
                            sb.Append(pat, i, 3);
                            i += 3;
                            hasAtom = false;
                            continue;
                        }
                        if (i + 3 < len && pat[i + 2] == '<' && (pat[i + 3] == '=' || pat[i + 3] == '!'))
                        {
                            lookaroundDepth++;
                            PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, true);
                            sb.Append(pat, i, 4);
                            i += 4;
                            hasAtom = false;
                            continue;
                        }
                        if (i + 2 < len && pat[i + 2] == '|')
                        {
                            PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                            sb.Append("(?:");
                            i += 3;
                            hasAtom = false;
                            continue;
                        }

                        if (i + 2 < len && pat[i + 2] == 'P')
                        {
                            if (i + 3 < len && pat[i + 3] == '<')
                            {
                                int endName = pat.IndexOf('>', i + 4);
                                if (endName > i + 4)
                                {
                                    string phpName = pat.Substring(i + 4, endName - (i + 4));
                                    if (phpName[0] >= '0' && phpName[0] <= '9')
                                    {
                                        errorMsg = "subpattern name must start with a non-digit at offset " + (i + 4).ToString(CultureInfo.InvariantCulture);
                                        return null;
                                    }
                                    RegisterNamedGroup(phpName, ref nextGroupNum, groups, numToNet, namedToFirstNet, sb);
                                    PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                                    i = endName + 1;
                                    hasAtom = false;
                                    continue;
                                }
                            }
                            if (i + 3 < len && pat[i + 3] == '=')
                            {
                                int endName = pat.IndexOf(')', i + 4);
                                if (endName > i + 4)
                                {
                                    string phpName = pat.Substring(i + 4, endName - (i + 4));
                                    string targetNet;
                                    if (namedToFirstNet.TryGetValue(phpName, out targetNet))
                                    {
                                        sb.Append(@"\k<").Append(targetNet).Append('>');
                                    }
                                    else
                                    {
                                        sb.Append(@"\k<").Append(phpName).Append('>');
                                    }
                                    i = endName + 1;
                                    hasAtom = true;
                                    AppendConvertedQuantifierIfAny(pat, ref i, sb, curUngreedy);
                                    continue;
                                }
                            }
                        }

                        if (i + 2 < len && (pat[i + 2] == '<' || pat[i + 2] == '\''))
                        {
                            char closeQ = (pat[i + 2] == '<') ? '>' : '\'';
                            int endName = pat.IndexOf(closeQ, i + 3);
                            if (endName > i + 3)
                            {
                                string phpName = pat.Substring(i + 3, endName - (i + 3));
                                if (phpName[0] >= '0' && phpName[0] <= '9')
                                {
                                    errorMsg = "subpattern name must start with a non-digit at offset " + (i + 3).ToString(CultureInfo.InvariantCulture);
                                    return null;
                                }
                                RegisterNamedGroup(phpName, ref nextGroupNum, groups, numToNet, namedToFirstNet, sb);
                                PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                                i = endName + 1;
                                hasAtom = false;
                                continue;
                            }
                        }

                        int modEnd = i + 2;
                        bool validMod = true;
                        while (modEnd < len && pat[modEnd] != ')' && pat[modEnd] != ':')
                        {
                            char mc = pat[modEnd];
                            if ("imsxUJni-^r".IndexOf(mc) < 0)
                            {
                                validMod = false;
                                break;
                            }
                            modEnd++;
                        }
                        if (validMod && modEnd < len && (pat[modEnd] == ')' || pat[modEnd] == ':'))
                        {
                            string modSpec = pat.Substring(i + 2, modEnd - (i + 2));
                            bool isScoped = (pat[modEnd] == ':');
                            if (isScoped)
                            {
                                PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                                hasAtom = false;
                            }

                            StringBuilder netMods = new StringBuilder();
                            bool neg = false;
                            if (modSpec.Length > 0 && modSpec[0] == '^')
                            {
                                curUngreedy = false;
                                curExtended = false;
                                curNoAutoCapture = false;
                                curDupNames = false;
                                if (!useAsciiOnlyCaseless) netMods.Append("-imsx");
                                else netMods.Append("-msx");
                                modSpec = modSpec.Substring(1);
                            }
                            for (int m = 0; m < modSpec.Length; m++)
                            {
                                char mc = modSpec[m];
                                if (mc == '-') { neg = true; netMods.Append('-'); continue; }
                                if (mc == 'U') { curUngreedy = !neg; continue; }
                                if (mc == 'J') { curDupNames = !neg; continue; }
                                if (mc == 'x') { curExtended = !neg; netMods.Append('x'); continue; }
                                if (mc == 'n') { curNoAutoCapture = !neg; continue; }
                                if (mc == 'r') { continue; }
                                if (mc == 'i' && useAsciiOnlyCaseless) { continue; }
                                if (mc == 'i' || mc == 'm' || mc == 's') { netMods.Append(mc); continue; }
                            }
                            string modStr = netMods.ToString();
                            if (modStr.EndsWith("-", StringComparison.Ordinal))
                            {
                                modStr = modStr.Substring(0, modStr.Length - 1);
                            }
                            if (isScoped)
                            {
                                if (modStr.Length > 0)
                                    sb.Append("(?").Append(modStr).Append(':');
                                else
                                    sb.Append("(?:");
                            }
                            else if (modStr.Length > 0)
                            {
                                sb.Append("(?").Append(modStr).Append(')');
                            }
                            i = modEnd + 1;
                            continue;
                        }

                        PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                        sb.Append('(');
                        i++;
                        // Inside unsupported constructs like (?(...) or (?R) keep hasAtom true so trailing ')'/quantifiers do not misreport
                        hasAtom = true;
                        continue;
                    }

                    PushFrame(parenStack, curUngreedy, curExtended, curNoAutoCapture, curDupNames, false);
                    if (curNoAutoCapture)
                    {
                        sb.Append("(?:");
                    }
                    else
                    {
                        int pNum = nextGroupNum++;
                        string netName = "__all_g" + pNum.ToString(CultureInfo.InvariantCulture);
                        PcreGroupInfo gi = new PcreGroupInfo();
                        gi.PcreNumber = pNum;
                        gi.NetGroupName = netName;
                        gi.PhpName = null;
                        groups.Add(gi);
                        numToNet[pNum] = netName;
                        sb.Append("(?<").Append(netName).Append('>');
                    }
                    i++;
                    hasAtom = false;
                    continue;
                }

                if (c == ')')
                {
                    bool poppedLookaround = false;
                    if (parenStack.Count > 0)
                    {
                        ParenFrame pf = parenStack.Pop();
                        curUngreedy = pf.PrevUngreedy;
                        curExtended = pf.PrevExtended;
                        curNoAutoCapture = pf.PrevNoAutoCapture;
                        curDupNames = pf.PrevDupNames;
                        poppedLookaround = pf.IsLookaround;
                        if (poppedLookaround && lookaroundDepth > 0) lookaroundDepth--;
                    }
                    sb.Append(')');
                    i++;
                    hasAtom = !poppedLookaround;
                    if (hasAtom)
                    {
                        AppendConvertedQuantifierIfAny(pat, ref i, sb, curUngreedy);
                    }
                    continue;
                }

                if (curExtended && char.IsWhiteSpace(c))
                {
                    sb.Append(c);
                    i++;
                    continue;
                }

                if (c == '|' || c == '^')
                {
                    sb.Append(c);
                    i++;
                    hasAtom = false;
                    continue;
                }

                if (c == '\0')
                {
                    sb.Append(@"\x00");
                }
                else if (useAsciiOnlyCaseless && IsAsciiLetter(c))
                {
                    sb.Append('[').Append(char.ToLowerInvariant(c)).Append(char.ToUpperInvariant(c)).Append(']');
                }
                else
                {
                    sb.Append(c);
                }
                i++;
                hasAtom = true;
                AppendConvertedQuantifierIfAny(pat, ref i, sb, curUngreedy);
            }

            if (inCharClass)
            {
                errorMsg = "missing terminating ] for character class at offset " + len.ToString(CultureInfo.InvariantCulture);
                return null;
            }

            if (isAnchored)
            {
                sb.Append(')');
            }

            return sb.ToString();
        }

        private static bool IsAsciiLetter(char c)
        {
            return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
        }

        private static void PushFrame(Stack<ParenFrame> st, bool u, bool x, bool n, bool j, bool isLookaround)
        {
            ParenFrame pf = new ParenFrame();
            pf.PrevUngreedy = u;
            pf.PrevExtended = x;
            pf.PrevNoAutoCapture = n;
            pf.PrevDupNames = j;
            pf.IsLookaround = isLookaround;
            st.Push(pf);
        }

        private static void RegisterNamedGroup(
            string phpName,
            ref int nextGroupNum,
            List<PcreGroupInfo> groups,
            Dictionary<int, string> numToNet,
            Dictionary<string, string> namedToFirstNet,
            StringBuilder sb)
        {
            int pNum = nextGroupNum++;
            string netName = "__all_g" + pNum.ToString(CultureInfo.InvariantCulture);
            PcreGroupInfo gi = new PcreGroupInfo();
            gi.PcreNumber = pNum;
            gi.NetGroupName = netName;
            gi.PhpName = phpName;
            groups.Add(gi);
            numToNet[pNum] = netName;
            if (!namedToFirstNet.ContainsKey(phpName))
            {
                namedToFirstNet[phpName] = netName;
            }
            sb.Append("(?<").Append(netName).Append('>');
        }

        private static void AppendConvertedQuantifierIfAny(string pat, ref int i, StringBuilder sb, bool isUngreedy)
        {
            if (i >= pat.Length) return;
            char q = pat[i];
            int qStart = i;
            int qEnd = -1;

            if (q == '*' || q == '+' || q == '?')
            {
                qEnd = i + 1;
            }
            else if (q == '{')
            {
                int scan = i + 1;
                bool sawDigit = false;
                while (scan < pat.Length && pat[scan] >= '0' && pat[scan] <= '9') { sawDigit = true; scan++; }
                if (sawDigit)
                {
                    if (scan < pat.Length && pat[scan] == ',')
                    {
                        scan++;
                        while (scan < pat.Length && pat[scan] >= '0' && pat[scan] <= '9') scan++;
                    }
                    if (scan < pat.Length && pat[scan] == '}')
                    {
                        qEnd = scan + 1;
                    }
                }
            }

            if (qEnd < 0) return;

            string qStr = pat.Substring(qStart, qEnd - qStart);
            i = qEnd;

            bool hasMod = false;
            char mod = '\0';
            if (i < pat.Length && (pat[i] == '?' || pat[i] == '+'))
            {
                hasMod = true;
                mod = pat[i];
                i++;
            }

            if (hasMod && mod == '+')
            {
                // Possessive quantifier: emit quantifier cleanly inside atomic group isn't trivial without wrapping atom,
                // best-effort: emit greedy quantifier so pattern compiles cleanly
                sb.Append(qStr);
            }
            else if (hasMod && mod == '?')
            {
                // With /U, '?' flips back to greedy! Without /U, '?' makes it lazy.
                sb.Append(qStr);
                if (!isUngreedy) sb.Append('?');
            }
            else
            {
                sb.Append(qStr);
                if (isUngreedy) sb.Append('?');
            }
        }

        private static string TranslateEscape(
            string pat,
            ref int i,
            bool isUtf8,
            bool inCharClass,
            Dictionary<int, string> numToNet,
            Dictionary<string, string> namedToFirstNet,
            out string errorMsg)
        {
            errorMsg = null;
            int len = pat.Length;
            if (i + 1 >= len)
            {
                i = len;
                return "\\";
            }
            char next = pat[i + 1];

            if (!inCharClass && next == 'C')
            {
                if (isUtf8)
                {
                    errorMsg = @"using \C is incompatible with the 'u' modifier at offset " + i.ToString(CultureInfo.InvariantCulture);
                    return "";
                }
                i += 2;
                return @"[\x00-\xFF]";
            }

            if (!inCharClass && next == 'X')
            {
                i += 2;
                return @"(?:\P{M}\p{M}*|[\x00-\xFF])";
            }

            // \x{HHHH...}
            if (next == 'x' && i + 2 < len && pat[i + 2] == '{')
            {
                int endBrace = pat.IndexOf('}', i + 3);
                if (endBrace > i + 3)
                {
                    string hex = pat.Substring(i + 3, endBrace - (i + 3));
                    int cp;
                    if (int.TryParse(hex, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out cp))
                    {
                        i = endBrace + 1;
                        if (cp <= 0xFFFF)
                        {
                            return @"\u" + cp.ToString("X4", CultureInfo.InvariantCulture);
                        }
                        if (cp <= 0x10FFFF)
                        {
                            string surrogateStr = char.ConvertFromUtf32(cp);
                            return @"\u" + ((int)surrogateStr[0]).ToString("X4", CultureInfo.InvariantCulture) +
                                   @"\u" + ((int)surrogateStr[1]).ToString("X4", CultureInfo.InvariantCulture);
                        }
                    }
                }
            }

            // \x (without hex digits or with 1-2 hex digits -> .NET requires 2 hex digits)
            if (next == 'x')
            {
                int hStart = i + 2;
                int hCount = 0;
                while (hCount < 2 && hStart + hCount < len && IsHex(pat[hStart + hCount])) hCount++;
                if (hCount == 0)
                {
                    i += 2;
                    return @"\x00";
                }
                if (hCount == 1)
                {
                    i += 3;
                    return @"\x0" + pat[hStart];
                }
                i += 4;
                return pat.Substring(hStart - 2, 4);
            }

            // \h (horizontal whitespace), \H, \v (vertical whitespace), \V, \R (newline seq)
            if (next == 'h')
            {
                i += 2;
                return inCharClass ? @" \t\xA0" : @"[ \t\xA0]";
            }
            if (next == 'H')
            {
                i += 2;
                return inCharClass ? @"\u0000-\u0008\u000A-\u001F\u0021-\u009F\u00A1-\uFFFF" : @"[^ \t\xA0]";
            }
            if (next == 'v')
            {
                i += 2;
                return inCharClass ? @"\n\r\x0B\f" : @"[\n\r\x0B\f]";
            }
            if (next == 'V')
            {
                i += 2;
                return inCharClass ? @"\u0000-\u0009\u000E-\uFFFF" : @"[^\n\r\x0B\f]";
            }
            if (next == 'R' && !inCharClass)
            {
                i += 2;
                return @"(?:\r\n|[\n\r\x0B\f])";
            }

            // C-locale character class shorthands when NOT /u
            if (!isUtf8)
            {
                if (next == 'd') { i += 2; return inCharClass ? "0-9" : "[0-9]"; }
                if (next == 'D') { i += 2; return inCharClass ? @"\x00-\x2F\x3A-\xFF" : "[^0-9]"; }
                if (next == 'w') { i += 2; return inCharClass ? "0-9A-Za-z_" : "[0-9A-Za-z_]"; }
                if (next == 'W') { i += 2; return inCharClass ? @"\x00-\x2F\x3A-\x40\x5B-\x5E\x60\x7B-\xFF" : "[^0-9A-Za-z_]"; }
                if (next == 's') { i += 2; return inCharClass ? @" \t\n\r\f" : @"[ \t\n\r\f]"; }
                if (next == 'S') { i += 2; return inCharClass ? @"\x00-\x08\x0B\x0E-\x1F\x21-\xFF" : @"[^ \t\n\r\f]"; }
            }

            // \pX or \p{...} or \PX or \P{...}
            if (next == 'p' || next == 'P')
            {
                bool negated = (next == 'P');
                if (i + 2 < len && pat[i + 2] == '{')
                {
                    int closeB = pat.IndexOf('}', i + 3);
                    if (closeB > i + 3)
                    {
                        string propName = pat.Substring(i + 3, closeB - (i + 3));
                        if (propName.StartsWith("^", StringComparison.Ordinal))
                        {
                            negated = !negated;
                            propName = propName.Substring(1);
                        }
                        i = closeB + 1;
                        return MapUnicodeProperty(propName, negated, inCharClass);
                    }
                }
                else if (i + 2 < len)
                {
                    string propName = pat[i + 2].ToString();
                    i += 3;
                    return MapUnicodeProperty(propName, negated, inCharClass);
                }
            }

            // \k<name> or \k'name' or \k{name}
            if (!inCharClass && next == 'k' && i + 2 < len)
            {
                char open = pat[i + 2];
                char close = (open == '<') ? '>' : (open == '\'' ? '\'' : (open == '{' ? '}' : '\0'));
                if (close != '\0')
                {
                    int endN = pat.IndexOf(close, i + 3);
                    if (endN > i + 3)
                    {
                        string phpName = pat.Substring(i + 3, endN - (i + 3));
                        string netTarget;
                        if (!namedToFirstNet.TryGetValue(phpName, out netTarget)) netTarget = phpName;
                        i = endN + 1;
                        return @"\k<" + netTarget + ">";
                    }
                }
            }

            // \g{n} or \g<n> or \g'n' or \g1
            if (!inCharClass && next == 'g' && i + 2 < len)
            {
                char ch2 = pat[i + 2];
                if (ch2 == '{' || ch2 == '<' || ch2 == '\'')
                {
                    char close = (ch2 == '{') ? '}' : ch2;
                    int endN = pat.IndexOf(close, i + 3);
                    if (endN > i + 3)
                    {
                        string spec = pat.Substring(i + 3, endN - (i + 3));
                        int n;
                        if (int.TryParse(spec, NumberStyles.Integer, CultureInfo.InvariantCulture, out n))
                        {
                            int targetNum = (n < 0) ? (numToNet.Count + 1 + n) : n;
                            string netTarget;
                            i = endN + 1;
                            if (numToNet.TryGetValue(targetNum, out netTarget))
                                return @"\k<" + netTarget + ">";
                            return @"\" + targetNum.ToString(CultureInfo.InvariantCulture);
                        }
                        string netNamed;
                        i = endN + 1;
                        if (namedToFirstNet.TryGetValue(spec, out netNamed))
                            return @"\k<" + netNamed + ">";
                        return @"\k<" + spec + ">";
                    }
                }
            }

            // Backreference \1..\99 outside character class
            if (!inCharClass && next >= '1' && next <= '9')
            {
                int scan = i + 1;
                int val = 0;
                while (scan < len && pat[scan] >= '0' && pat[scan] <= '9' && val < 100)
                {
                    val = val * 10 + (pat[scan] - '0');
                    scan++;
                }
                string netTarget;
                if (numToNet.TryGetValue(val, out netTarget))
                {
                    i = scan;
                    return @"\k<" + netTarget + ">";
                }
            }

            // \0 -> \x00
            if (next == '0' && !(i + 2 < len && pat[i + 2] >= '0' && pat[i + 2] <= '7'))
            {
                i += 2;
                return @"\x00";
            }

            if (!inCharClass && IsAsciiLetter(next))
            {
                if ("abBcdDefgGhHkKnNopPQErsStuvVwWxXzZAC".IndexOf(next) < 0)
                {
                    errorMsg = @"unrecognized character follows \ at offset " + (i + 1).ToString(CultureInfo.InvariantCulture);
                    return "";
                }
            }

            // Default: keep 2-char escape as-is
            i += 2;
            return "\\" + next;
        }

        private static bool IsHex(char c)
        {
            return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
        }

        private static string MapPosixClass(string name, bool isUtf8)
        {
            switch (name)
            {
                case "alnum": return isUtf8 ? @"\p{L}\p{Nd}" : "0-9A-Za-z";
                case "alpha": return isUtf8 ? @"\p{L}" : "A-Za-z";
                case "ascii": return @"\x00-\x7F";
                case "blank": return @" \t";
                case "cntrl": return @"\x00-\x1F\x7F";
                case "digit": return "0-9";
                case "graph": return @"\x21-\x7E";
                case "lower": return isUtf8 ? @"\p{Ll}" : "a-z";
                case "print": return @"\x20-\x7E";
                case "punct": return @"\x21-\x2F\x3A-\x40\x5B-\x60\x7B-\x7E";
                case "space": return isUtf8 ? @"\s" : @" \t\n\r\f\x0B";
                case "upper": return isUtf8 ? @"\p{Lu}" : "A-Z";
                case "word": return isUtf8 ? @"\p{L}\p{Nd}_" : "0-9A-Za-z_";
                case "xdigit": return "0-9A-Fa-f";
                default: return null;
            }
        }

        private static string MapUnicodeProperty(string prop, bool negated, bool inCharClass)
        {
            string pNorm = prop.Replace("_", "").Replace("-", "").Replace(" ", "");
            // Check .NET supported general categories
            if (pNorm == "L" || pNorm == "Lu" || pNorm == "Ll" || pNorm == "Lt" || pNorm == "Lm" || pNorm == "Lo" ||
                pNorm == "M" || pNorm == "Mn" || pNorm == "Mc" || pNorm == "Me" ||
                pNorm == "N" || pNorm == "Nd" || pNorm == "Nl" || pNorm == "No" ||
                pNorm == "P" || pNorm == "Pc" || pNorm == "Pd" || pNorm == "Ps" || pNorm == "Pe" || pNorm == "Pi" || pNorm == "Pf" || pNorm == "Po" ||
                pNorm == "S" || pNorm == "Sm" || pNorm == "Sc" || pNorm == "Sk" || pNorm == "So" ||
                pNorm == "Z" || pNorm == "Zs" || pNorm == "Zl" || pNorm == "Zp" ||
                pNorm == "C" || pNorm == "Cc" || pNorm == "Cf" || pNorm == "Cs" || pNorm == "Co" || pNorm == "Cn")
            {
                return (negated ? @"\P{" : @"\p{") + pNorm + "}";
            }

            // Common PCRE2 Unicode Scripts -> .NET Unicode Block approximations
            string blockOrRange = null;
            string low = pNorm.ToLowerInvariant();
            switch (low)
            {
                case "arabic": blockOrRange = @"\p{IsArabic}\p{IsArabicSupplement}\p{IsArabicPresentationForms-A}\p{IsArabicPresentationForms-B}"; break;
                case "latin": blockOrRange = @"\p{IsBasicLatin}\p{IsLatin-1Supplement}\p{IsLatinExtended-A}\p{IsLatinExtended-B}\p{IsLatinExtendedAdditional}"; break;
                case "cyrillic": blockOrRange = @"\p{IsCyrillic}\p{IsCyrillicSupplement}"; break;
                case "greek": blockOrRange = @"\p{IsGreek}\p{IsGreekExtended}"; break;
                case "hebrew": blockOrRange = @"\p{IsHebrew}"; break;
                case "hiragana": blockOrRange = @"\p{IsHiragana}"; break;
                case "katakana": blockOrRange = @"\p{IsKatakana}\p{IsKatakanaPhoneticExtensions}"; break;
                case "han": blockOrRange = @"\p{IsCJKUnifiedIdeographs}\p{IsCJKUnifiedIdeographsExtensionA}\p{IsCJKCompatibilityIdeographs}"; break;
                case "hangul": blockOrRange = @"\p{IsHangulSyllables}\p{IsHangulJamo}\p{IsHangulCompatibilityJamo}"; break;
                case "devanagari": blockOrRange = @"\p{IsDevanagari}"; break;
                case "thai": blockOrRange = @"\p{IsThai}"; break;
                case "armenia":
                case "armenian": blockOrRange = @"\p{IsArmenian}"; break;
                case "georgian": blockOrRange = @"\p{IsGeorgian}"; break;
                case "xan": blockOrRange = @"\p{L}\p{N}"; break;
                case "xps": blockOrRange = @"\s"; break;
                case "xsp": blockOrRange = @"\s"; break;
                case "xuc": blockOrRange = @"$\x24\x40\x60\u00A0-\uD7FF\uE000-\uFFFF"; break;
                case "xwd": blockOrRange = @"\p{L}\p{N}_"; break;
                case "common": blockOrRange = @"\p{P}\p{S}\p{Z}\p{Nd}\p{Cc}"; break;
                case "inherited": blockOrRange = @"\p{Mn}\p{Me}"; break;
            }
            if (blockOrRange != null)
            {
                if (inCharClass) return negated ? ("^" + blockOrRange) : blockOrRange;
                return (negated ? "[^" : "[") + blockOrRange + "]";
            }

            return (negated ? @"\P{" : @"\p{") + prop + "}";
        }

        public static PcreResult MatchSingle(byte[] rawPattern, byte[] subjectBytes, int flags, int byteOffset, bool wantMatches)
        {
            return MatchSingleWithBudget(rawPattern, subjectBytes, null, flags, byteOffset, wantMatches, -1, 0);
        }

        public static PcreResult MatchSingleWithBudget(
            byte[] rawPattern,
            byte[] subjectBytes,
            object subjectToken,
            int flags,
            int byteOffset,
            bool wantMatches,
            long memoryLimitBytes,
            long currentMemoryBytes)
        {
            PcreResult res = new PcreResult();
            res.ErrorCode = PREG_NO_ERROR;

            CompiledPcre compiled = Compile(rawPattern);
            if (compiled.WarningMessage != null)
            {
                res.Success = false;
                res.ErrorCode = compiled.ErrorCode;
                res.WarningMessage = compiled.WarningMessage;
                return res;
            }

            if (subjectBytes == null) subjectBytes = new byte[0];
            int effByteOffset = byteOffset;
            if (effByteOffset < 0)
            {
                effByteOffset = subjectBytes.Length + effByteOffset;
                if (effByteOffset < 0) effByteOffset = 0;
            }
            if (effByteOffset > subjectBytes.Length)
            {
                res.Success = true;
                res.IsOffsetOutOfBounds = true;
                res.Matched = false;
                res.MatchCount = 0;
                res.SingleCaptures = new List<PcreCaptureEntry>();
                return res;
            }

            string subjectStr;
            int[] utf16Map = null;
            bool isAllAscii = false;
            int offsetShift = 0;
            int charOffset;

            if (compiled.IsUtf8)
            {
                if (TryDecodeUtf8Cached(subjectBytes, subjectToken, out subjectStr, out utf16Map, out isAllAscii))
                {
                    int offErr;
                    bool outOfBounds;
                    charOffset = FindCharOffsetFromByteOffset(subjectBytes, effByteOffset, subjectStr, utf16Map, isAllAscii, true, out offErr, out outOfBounds);
                    if (offErr != PREG_NO_ERROR)
                    {
                        res.Success = false;
                        res.ErrorCode = offErr;
                        return res;
                    }
                    if (outOfBounds || charOffset < 0 || charOffset > subjectStr.Length)
                    {
                        res.Success = true;
                        res.IsOffsetOutOfBounds = outOfBounds;
                        res.Matched = false;
                        res.MatchCount = 0;
                        res.SingleCaptures = new List<PcreCaptureEntry>();
                        return res;
                    }
                }
                else
                {
                    if (effByteOffset == 0)
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_ERROR;
                        return res;
                    }
                    if (effByteOffset < subjectBytes.Length && (subjectBytes[effByteOffset] & 0xC0) == 0x80)
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_OFFSET_ERROR;
                        return res;
                    }
                    int sliceLen = subjectBytes.Length - effByteOffset;
                    byte[] slice = new byte[sliceLen];
                    if (sliceLen > 0) Buffer.BlockCopy(subjectBytes, effByteOffset, slice, 0, sliceLen);
                    if (!TryValidateStrictUtf8(slice, out subjectStr))
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_ERROR;
                        return res;
                    }
                    utf16Map = BuildUtf16ToByteOffsetMap(subjectStr);
                    isAllAscii = false;
                    offsetShift = effByteOffset;
                    charOffset = 0;
                }
            }
            else
            {
                subjectStr = BytesToLatin1String(subjectBytes);
                isAllAscii = true;
                charOffset = effByteOffset;
            }

            Match m;
            try
            {
                m = compiled.RegexObj.Match(subjectStr, charOffset);
            }
            catch (RegexMatchTimeoutException)
            {
                res.Success = false;
                res.ErrorCode = PREG_BACKTRACK_LIMIT_ERROR;
                return res;
            }
            catch
            {
                res.Success = false;
                res.ErrorCode = PREG_INTERNAL_ERROR;
                return res;
            }

            res.Success = true;
            res.Matched = m.Success;
            res.MatchCount = m.Success ? 1 : 0;
            res.HasNamedGroups = compiled.HasNamedGroups;
            res.MaxPcreGroupNumber = compiled.MaxPcreGroupNumber;

            if (!m.Success || !wantMatches)
            {
                res.SingleCaptures = new List<PcreCaptureEntry>();
                return res;
            }

            bool unmatchedAsNull = (flags & PREG_UNMATCHED_AS_NULL) != 0;
            res.SingleCaptures = ExtractCapturesForMatch(m, compiled, subjectStr, utf16Map, isAllAscii, unmatchedAsNull, offsetShift);
            if (memoryLimitBytes > 0)
            {
                long alloc = 0;
                for (int i = 0; i < res.SingleCaptures.Count; i++)
                {
                    PcreCaptureEntry ce = res.SingleCaptures[i];
                    alloc += (long)((ce.ValueBytes != null ? ce.ValueBytes.Length : 0) + 64);
                }
                if (currentMemoryBytes + alloc > memoryLimitBytes)
                {
                    res.Success = false;
                    res.OomTriggered = true;
                    res.OomNeededBytes = currentMemoryBytes + alloc;
                    res.SingleCaptures = null;
                    return res;
                }
            }
            return res;
        }

        public static PcreResult MatchAll(byte[] rawPattern, byte[] subjectBytes, int flags, int byteOffset, bool wantMatches)
        {
            return MatchAllWithLimit(rawPattern, subjectBytes, flags, byteOffset, wantMatches, -1, -1, 0);
        }

        public static PcreResult MatchAllWithLimit(byte[] rawPattern, byte[] subjectBytes, int flags, int byteOffset, bool wantMatches, long maxMatches)
        {
            return MatchAllWithLimit(rawPattern, subjectBytes, flags, byteOffset, wantMatches, maxMatches, -1, 0);
        }

        public static PcreResult MatchAllWithLimit(
            byte[] rawPattern,
            byte[] subjectBytes,
            int flags,
            int byteOffset,
            bool wantMatches,
            long maxMatches,
            long memoryLimitBytes,
            long currentMemoryBytes)
        {
            PcreResult res = new PcreResult();
            res.ErrorCode = PREG_NO_ERROR;

            CompiledPcre compiled = Compile(rawPattern);
            if (compiled.WarningMessage != null)
            {
                res.Success = false;
                res.ErrorCode = compiled.ErrorCode;
                res.WarningMessage = compiled.WarningMessage;
                return res;
            }

            if (subjectBytes == null) subjectBytes = new byte[0];
            int effByteOffset = byteOffset;
            if (effByteOffset < 0)
            {
                effByteOffset = subjectBytes.Length + effByteOffset;
                if (effByteOffset < 0) effByteOffset = 0;
            }
            if (effByteOffset > subjectBytes.Length)
            {
                res.Success = true;
                res.IsOffsetOutOfBounds = true;
                res.Matched = false;
                res.MatchCount = 0;
                res.HasNamedGroups = compiled.HasNamedGroups;
                res.MaxPcreGroupNumber = compiled.MaxPcreGroupNumber;
                res.MatchSets = new List<PcreMatchSet>();
                return res;
            }

            if (maxMatches == 0)
            {
                res.Success = true;
                res.Matched = false;
                res.MatchCount = 0;
                res.HasNamedGroups = compiled.HasNamedGroups;
                res.MaxPcreGroupNumber = compiled.MaxPcreGroupNumber;
                res.MatchSets = new List<PcreMatchSet>();
                return res;
            }

            string subjectStr;
            int[] utf16Map = null;
            bool isAllAscii = false;
            int offsetShift = 0;
            int charOffset;

            if (compiled.IsUtf8)
            {
                if (TryDecodeUtf8Cached(subjectBytes, null, out subjectStr, out utf16Map, out isAllAscii))
                {
                    int offErr;
                    bool outOfBounds;
                    charOffset = FindCharOffsetFromByteOffset(subjectBytes, effByteOffset, subjectStr, utf16Map, isAllAscii, true, out offErr, out outOfBounds);
                    if (offErr != PREG_NO_ERROR)
                    {
                        res.Success = false;
                        res.ErrorCode = offErr;
                        return res;
                    }
                    if (outOfBounds || charOffset < 0 || charOffset > subjectStr.Length)
                    {
                        res.Success = true;
                        res.IsOffsetOutOfBounds = outOfBounds;
                        res.Matched = false;
                        res.MatchCount = 0;
                        res.HasNamedGroups = compiled.HasNamedGroups;
                        res.MaxPcreGroupNumber = compiled.MaxPcreGroupNumber;
                        res.MatchSets = new List<PcreMatchSet>();
                        return res;
                    }
                }
                else
                {
                    if (effByteOffset == 0)
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_ERROR;
                        return res;
                    }
                    if (effByteOffset < subjectBytes.Length && (subjectBytes[effByteOffset] & 0xC0) == 0x80)
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_OFFSET_ERROR;
                        return res;
                    }
                    int sliceLen = subjectBytes.Length - effByteOffset;
                    byte[] slice = new byte[sliceLen];
                    if (sliceLen > 0) Buffer.BlockCopy(subjectBytes, effByteOffset, slice, 0, sliceLen);
                    if (!TryValidateStrictUtf8(slice, out subjectStr))
                    {
                        res.Success = false;
                        res.ErrorCode = PREG_BAD_UTF8_ERROR;
                        return res;
                    }
                    utf16Map = BuildUtf16ToByteOffsetMap(subjectStr);
                    isAllAscii = false;
                    offsetShift = effByteOffset;
                    charOffset = 0;
                }
            }
            else
            {
                subjectStr = BytesToLatin1String(subjectBytes);
                isAllAscii = true;
                charOffset = effByteOffset;
            }

            List<Match> matches = new List<Match>();
            long allocBytes = 0;
            int estEntriesPerMatch = 1 + compiled.Groups.Count;
            try
            {
                Match m = compiled.RegexObj.Match(subjectStr, charOffset);
                while (m.Success)
                {
                    matches.Add(m);
                    if (wantMatches && memoryLimitBytes > 0)
                    {
                        allocBytes += (long)m.Length + ((long)estEntriesPerMatch * 64L);
                        if (currentMemoryBytes + allocBytes > memoryLimitBytes)
                        {
                            res.Success = false;
                            res.OomTriggered = true;
                            res.OomNeededBytes = currentMemoryBytes + allocBytes;
                            return res;
                        }
                    }
                    if (maxMatches > 0 && matches.Count >= maxMatches) break;
                    if (compiled.IsAnchored) break;
                    int nextPos = m.Index + m.Length;
                    if (m.Length == 0)
                    {
                        nextPos = AdvanceOneCodePointOrByte(subjectStr, m.Index, compiled.IsUtf8);
                    }
                    if (nextPos > subjectStr.Length) break;
                    m = compiled.RegexObj.Match(subjectStr, nextPos);
                }
            }
            catch (RegexMatchTimeoutException)
            {
                res.Success = false;
                res.ErrorCode = PREG_BACKTRACK_LIMIT_ERROR;
                return res;
            }
            catch
            {
                res.Success = false;
                res.ErrorCode = PREG_INTERNAL_ERROR;
                return res;
            }

            res.Success = true;
            res.MatchCount = matches.Count;
            res.Matched = matches.Count > 0;
            res.HasNamedGroups = compiled.HasNamedGroups;
            res.MaxPcreGroupNumber = compiled.MaxPcreGroupNumber;
            res.MatchSets = new List<PcreMatchSet>(matches.Count);

            if (wantMatches && matches.Count > 0)
            {
                bool emitAllGroups = ((flags & PREG_UNMATCHED_AS_NULL) != 0) || ((flags & PREG_SET_ORDER) == 0);
                long extractAllocBytes = 0;
                for (int i = 0; i < matches.Count; i++)
                {
                    PcreMatchSet ms = new PcreMatchSet();
                    ms.Entries = ExtractCapturesForMatch(matches[i], compiled, subjectStr, utf16Map, isAllAscii, emitAllGroups, offsetShift);
                    if (memoryLimitBytes > 0)
                    {
                        for (int ei = 0; ei < ms.Entries.Count; ei++)
                        {
                            PcreCaptureEntry ce = ms.Entries[ei];
                            extractAllocBytes += (long)((ce.ValueBytes != null ? ce.ValueBytes.Length : 0) + 64);
                        }
                        if (currentMemoryBytes + extractAllocBytes > memoryLimitBytes)
                        {
                            res.Success = false;
                            res.OomTriggered = true;
                            res.OomNeededBytes = currentMemoryBytes + extractAllocBytes;
                            res.MatchSets = null;
                            return res;
                        }
                    }
                    res.MatchSets.Add(ms);
                }
            }

            return res;
        }

        private static int AdvanceOneCodePointOrByte(string s, int pos, bool isUtf8)
        {
            if (pos >= s.Length) return s.Length + 1;
            if (isUtf8 && char.IsHighSurrogate(s[pos]) && pos + 1 < s.Length && char.IsLowSurrogate(s[pos + 1]))
            {
                return pos + 2;
            }
            return pos + 1;
        }

        private static List<PcreCaptureEntry> ExtractCapturesForMatch(
            Match m,
            CompiledPcre compiled,
            string subjectStr,
            int[] utf16Map,
            bool isAllAscii,
            bool unmatchedAsNull,
            int offsetShift)
        {
            int gCount = compiled.Groups.Count;
            PcreCaptureEntry[] rawEntries = new PcreCaptureEntry[gCount + 1];

            // Group 0 (with \K reset support)
            int g0CharStart = m.Index;
            if (compiled.HasKReset)
            {
                Group kg = m.Groups[compiled.KResetNetName];
                if (kg != null && kg.Success)
                {
                    g0CharStart = kg.Index;
                }
            }
            int g0CharEnd = m.Index + m.Length;
            if (g0CharStart > g0CharEnd) g0CharStart = g0CharEnd;
            string g0Text = subjectStr.Substring(g0CharStart, g0CharEnd - g0CharStart);

            PcreCaptureEntry e0 = new PcreCaptureEntry();
            e0.IsMatched = true;
            e0.PcreNumber = 0;
            e0.PhpName = null;
            e0.ValueBytes = SubstringToBytes(g0Text, compiled.IsUtf8);
            e0.ByteOffset = offsetShift + ((compiled.IsUtf8 && !isAllAscii) ? utf16Map[g0CharStart] : g0CharStart);
            rawEntries[0] = e0;

            int highestMatched = 0;
            for (int i = 0; i < gCount; i++)
            {
                PcreGroupInfo gi = compiled.Groups[i];
                Group g = m.Groups[gi.NetGroupName];
                PcreCaptureEntry ce = new PcreCaptureEntry();
                ce.PcreNumber = gi.PcreNumber;
                ce.PhpName = gi.PhpName;
                if (g != null && g.Success)
                {
                    ce.IsMatched = true;
                    ce.ValueBytes = SubstringToBytes(g.Value, compiled.IsUtf8);
                    ce.ByteOffset = offsetShift + ((compiled.IsUtf8 && !isAllAscii) ? utf16Map[g.Index] : g.Index);
                    highestMatched = gi.PcreNumber;
                }
                else
                {
                    ce.IsMatched = false;
                    ce.ValueBytes = new byte[0];
                    ce.ByteOffset = -1;
                }
                rawEntries[i + 1] = ce;
            }

            List<PcreCaptureEntry> outList = new List<PcreCaptureEntry>(rawEntries.Length);
            outList.Add(rawEntries[0]);
            int limit = unmatchedAsNull ? gCount : highestMatched;
            for (int i = 1; i <= limit; i++)
            {
                outList.Add(rawEntries[i]);
            }
            return outList;
        }

        public static PcreResult Replace(
            byte[] rawPattern,
            byte[] replacementBytes,
            byte[] subjectBytes,
            long limit,
            long memoryLimitBytes,
            long currentMemoryBytes)
        {
            PcreResult res = new PcreResult();
            res.ErrorCode = PREG_NO_ERROR;

            CompiledPcre compiled = Compile(rawPattern);
            if (compiled.WarningMessage != null)
            {
                res.Success = false;
                res.ErrorCode = compiled.ErrorCode;
                res.WarningMessage = compiled.WarningMessage;
                return res;
            }

            string subjectStr;
            if (compiled.IsUtf8)
            {
                if (!TryValidateStrictUtf8(subjectBytes, out subjectStr))
                {
                    res.Success = false;
                    res.ErrorCode = PREG_BAD_UTF8_ERROR;
                    return res;
                }
            }
            else
            {
                subjectStr = BytesToLatin1String(subjectBytes);
            }

            if (limit == 0)
            {
                res.Success = true;
                res.MatchCount = 0;
                res.Matched = false;
                res.ResultBytes = subjectBytes;
                return res;
            }

            List<Match> matches = new List<Match>();
            try
            {
                Match m = compiled.RegexObj.Match(subjectStr, 0);
                while (m.Success)
                {
                    matches.Add(m);
                    if (limit > 0 && matches.Count >= limit) break;
                    if (compiled.IsAnchored) break;
                    int nextPos = m.Index + m.Length;
                    if (m.Length == 0)
                    {
                        nextPos = AdvanceOneCodePointOrByte(subjectStr, m.Index, compiled.IsUtf8);
                    }
                    if (nextPos > subjectStr.Length) break;
                    m = compiled.RegexObj.Match(subjectStr, nextPos);
                }
            }
            catch (RegexMatchTimeoutException)
            {
                res.Success = false;
                res.ErrorCode = PREG_BACKTRACK_LIMIT_ERROR;
                return res;
            }
            catch
            {
                res.Success = false;
                res.ErrorCode = PREG_INTERNAL_ERROR;
                return res;
            }

            res.Success = true;
            res.MatchCount = matches.Count;
            res.Matched = matches.Count > 0;
            if (matches.Count == 0)
            {
                res.ResultBytes = subjectBytes;
                return res;
            }

            long estOutCap = (long)subjectBytes.Length;
            List<byte> outBuf = new List<byte>(subjectBytes.Length);
            int lastCharPos = 0;

            for (int mi = 0; mi < matches.Count; mi++)
            {
                Match m = matches[mi];
                int mStart = m.Index;
                if (compiled.HasKReset)
                {
                    Group kg = m.Groups[compiled.KResetNetName];
                    if (kg != null && kg.Success && kg.Index <= m.Index + m.Length)
                    {
                        mStart = kg.Index;
                    }
                }
                if (mStart > lastCharPos)
                {
                    byte[] prefixBytes = SubstringToBytes(subjectStr.Substring(lastCharPos, mStart - lastCharPos), compiled.IsUtf8);
                    outBuf.AddRange(prefixBytes);
                }

                byte[] replExpanded = ExpandReplacement(replacementBytes, m, compiled, subjectStr);
                outBuf.AddRange(replExpanded);

                if (memoryLimitBytes > 0 && (currentMemoryBytes + outBuf.Count) > memoryLimitBytes)
                {
                    res.Success = false;
                    res.OomTriggered = true;
                    res.OomNeededBytes = currentMemoryBytes + outBuf.Count;
                    return res;
                }

                lastCharPos = m.Index + m.Length;
            }

            if (lastCharPos < subjectStr.Length)
            {
                byte[] suffixBytes = SubstringToBytes(subjectStr.Substring(lastCharPos), compiled.IsUtf8);
                outBuf.AddRange(suffixBytes);
            }

            if (memoryLimitBytes > 0 && (currentMemoryBytes + outBuf.Count) > memoryLimitBytes)
            {
                res.Success = false;
                res.OomTriggered = true;
                res.OomNeededBytes = currentMemoryBytes + outBuf.Count;
                return res;
            }

            res.ResultBytes = outBuf.ToArray();
            return res;
        }

        private static byte[] ExpandReplacement(byte[] repl, Match m, CompiledPcre compiled, string subjectStr)
        {
            if (repl == null || repl.Length == 0) return new byte[0];
            List<byte> outBytes = new List<byte>(repl.Length);
            int len = repl.Length;

            for (int i = 0; i < len; i++)
            {
                byte b = repl[i];
                if (b == (byte)'\\' && i + 1 < len)
                {
                    byte n = repl[i + 1];
                    if (n == (byte)'\\' || n == (byte)'$')
                    {
                        outBytes.Add(n);
                        i++;
                        continue;
                    }
                    if (n >= (byte)'0' && n <= (byte)'9')
                    {
                        int grp = n - (byte)'0';
                        i += 2;
                        if (i < len && repl[i] >= (byte)'0' && repl[i] <= (byte)'9')
                        {
                            int two = grp * 10 + (repl[i] - (byte)'0');
                            if (two <= compiled.MaxPcreGroupNumber)
                            {
                                grp = two;
                                i++;
                            }
                        }
                        i--;
                        AppendGroupBytes(outBytes, grp, m, compiled, subjectStr);
                        continue;
                    }
                }
                else if (b == (byte)'$' && i + 1 < len)
                {
                    byte n = repl[i + 1];
                    if (n == (byte)'{' && i + 2 < len)
                    {
                        int closeB = -1;
                        int num = 0;
                        bool allDigits = true;
                        for (int j = i + 2; j < len; j++)
                        {
                            if (repl[j] == (byte)'}') { closeB = j; break; }
                            if (repl[j] < (byte)'0' || repl[j] > (byte)'9') { allDigits = false; break; }
                            num = num * 10 + (repl[j] - (byte)'0');
                        }
                        if (allDigits && closeB > i + 2)
                        {
                            AppendGroupBytes(outBytes, num, m, compiled, subjectStr);
                            i = closeB;
                            continue;
                        }
                    }
                    else if (n >= (byte)'0' && n <= (byte)'9')
                    {
                        int grp = n - (byte)'0';
                        i += 2;
                        if (i < len && repl[i] >= (byte)'0' && repl[i] <= (byte)'9')
                        {
                            int two = grp * 10 + (repl[i] - (byte)'0');
                            if (two <= compiled.MaxPcreGroupNumber)
                            {
                                grp = two;
                                i++;
                            }
                        }
                        i--;
                        AppendGroupBytes(outBytes, grp, m, compiled, subjectStr);
                        continue;
                    }
                }
                outBytes.Add(b);
            }
            return outBytes.ToArray();
        }

        private static void AppendGroupBytes(List<byte> outBytes, int grpNum, Match m, CompiledPcre compiled, string subjectStr)
        {
            if (grpNum == 0)
            {
                int g0CharStart = m.Index;
                if (compiled.HasKReset)
                {
                    Group kg = m.Groups[compiled.KResetNetName];
                    if (kg != null && kg.Success) g0CharStart = kg.Index;
                }
                int g0End = m.Index + m.Length;
                if (g0CharStart > g0End) g0CharStart = g0End;
                byte[] b0 = SubstringToBytes(subjectStr.Substring(g0CharStart, g0End - g0CharStart), compiled.IsUtf8);
                outBytes.AddRange(b0);
                return;
            }
            if (grpNum >= 1 && grpNum <= compiled.Groups.Count)
            {
                PcreGroupInfo gi = compiled.Groups[grpNum - 1];
                Group g = m.Groups[gi.NetGroupName];
                if (g != null && g.Success)
                {
                    outBytes.AddRange(SubstringToBytes(g.Value, compiled.IsUtf8));
                }
            }
        }

        public static PcreResult Split(
            byte[] rawPattern,
            byte[] subjectBytes,
            long limit,
            int flags,
            long memoryLimitBytes,
            long currentMemoryBytes)
        {
            PcreResult res = new PcreResult();
            res.ErrorCode = PREG_NO_ERROR;
            res.SplitParts = new List<byte[]>();
            res.SplitOffsets = new List<int>();

            CompiledPcre compiled = Compile(rawPattern);
            if (compiled.WarningMessage != null)
            {
                res.Success = false;
                res.ErrorCode = compiled.ErrorCode;
                res.WarningMessage = compiled.WarningMessage;
                return res;
            }

            string subjectStr;
            if (compiled.IsUtf8)
            {
                if (!TryValidateStrictUtf8(subjectBytes, out subjectStr))
                {
                    res.Success = false;
                    res.ErrorCode = PREG_BAD_UTF8_ERROR;
                    return res;
                }
            }
            else
            {
                subjectStr = BytesToLatin1String(subjectBytes);
            }

            bool noEmpty = (flags & PREG_SPLIT_NO_EMPTY) != 0;
            bool delimCapture = (flags & PREG_SPLIT_DELIM_CAPTURE) != 0;
            int[] utf16Map = compiled.IsUtf8 ? BuildUtf16ToByteOffsetMap(subjectStr) : null;

            long effectiveLimit = (limit <= 0) ? long.MaxValue : limit;
            int sliceStart = 0;
            int searchPos = 0;
            int countParts = 0;
            long allocBytes = 0;

            try
            {
                while (true)
                {
                    if (effectiveLimit != long.MaxValue && countParts + 1 >= effectiveLimit)
                    {
                        break;
                    }
                    if (searchPos > subjectStr.Length) break;

                    Match m = compiled.RegexObj.Match(subjectStr, searchPos);
                    if (!m.Success) break;

                    int mStart = m.Index;
                    if (compiled.HasKReset)
                    {
                        Group kg = m.Groups[compiled.KResetNetName];
                        if (kg != null && kg.Success && kg.Index <= m.Index + m.Length)
                        {
                            mStart = kg.Index;
                        }
                    }

                    byte[] beforeBytes = SubstringToBytes(subjectStr.Substring(sliceStart, mStart - sliceStart), compiled.IsUtf8);
                    if (!noEmpty || beforeBytes.Length > 0)
                    {
                        res.SplitParts.Add(beforeBytes);
                        res.SplitOffsets.Add(compiled.IsUtf8 ? utf16Map[sliceStart] : sliceStart);
                        countParts++;
                        allocBytes += beforeBytes.Length + 64;
                    }

                    if (delimCapture)
                    {
                        int lastNonEmpty = -1;
                        for (int gi = 0; gi < compiled.Groups.Count; gi++)
                        {
                            Group g = m.Groups[compiled.Groups[gi].NetGroupName];
                            if (g != null && g.Success) lastNonEmpty = gi;
                        }
                        for (int gi = 0; gi <= lastNonEmpty; gi++)
                        {
                            Group g = m.Groups[compiled.Groups[gi].NetGroupName];
                            if (g != null && g.Success)
                            {
                                byte[] gb = SubstringToBytes(g.Value, compiled.IsUtf8);
                                if (!noEmpty || gb.Length > 0)
                                {
                                    res.SplitParts.Add(gb);
                                    res.SplitOffsets.Add(compiled.IsUtf8 ? utf16Map[g.Index] : g.Index);
                                    allocBytes += gb.Length + 64;
                                }
                            }
                            else if (!noEmpty)
                            {
                                res.SplitParts.Add(new byte[0]);
                                res.SplitOffsets.Add(-1);
                            }
                        }
                    }

                    if (memoryLimitBytes > 0 && currentMemoryBytes + allocBytes > memoryLimitBytes)
                    {
                        res.Success = false;
                        res.OomTriggered = true;
                        res.OomNeededBytes = currentMemoryBytes + allocBytes;
                        return res;
                    }

                    sliceStart = m.Index + m.Length;
                    if (m.Length == 0)
                    {
                        if (m.Index >= subjectStr.Length) break;
                        searchPos = AdvanceOneCodePointOrByte(subjectStr, m.Index, compiled.IsUtf8);
                    }
                    else
                    {
                        searchPos = m.Index + m.Length;
                    }
                    if (compiled.IsAnchored) break;
                }
            }
            catch (RegexMatchTimeoutException)
            {
                res.Success = false;
                res.ErrorCode = PREG_BACKTRACK_LIMIT_ERROR;
                return res;
            }

            // Remainder
            if (sliceStart <= subjectStr.Length)
            {
                byte[] remBytes = SubstringToBytes(subjectStr.Substring(sliceStart), compiled.IsUtf8);
                if (!noEmpty || remBytes.Length > 0)
                {
                    res.SplitParts.Add(remBytes);
                    res.SplitOffsets.Add(compiled.IsUtf8 ? utf16Map[sliceStart] : sliceStart);
                }
            }

            res.Success = true;
            return res;
        }
    }
}
'@

        if (-not ('AllPhp.PcreRuntime.PhpPcreOps' -as [type])) {
            Import-AllPhpCachedTypeBlock 'pcre' $script:ALLPhpPcreCsCode
        }
