        $script:ALLPhpFilterCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace AllPhp.FilterRuntime
{
    public sealed class FilterResult
    {
        // Kind: 0=Fail, 1=Bytes, 2=Int, 3=Float, 4=Bool, 5=Null, 6=ValueError, 7=Warning, 8=MemoryLimitExceeded
        public int Kind;
        public byte[] BytesVal;
        public long IntVal;
        public double FloatVal;
        public bool BoolVal;
        public string ErrorMessage;
        public long NeededBytes;

        public static FilterResult Fail()
        {
            FilterResult r = new FilterResult();
            r.Kind = 0;
            return r;
        }

        public static FilterResult FromBytes(byte[] b)
        {
            FilterResult r = new FilterResult();
            r.Kind = 1;
            r.BytesVal = b;
            return r;
        }

        public static FilterResult FromInt(long v)
        {
            FilterResult r = new FilterResult();
            r.Kind = 2;
            r.IntVal = v;
            return r;
        }

        public static FilterResult FromFloat(double d)
        {
            FilterResult r = new FilterResult();
            r.Kind = 3;
            r.FloatVal = d;
            return r;
        }

        public static FilterResult FromBool(bool b)
        {
            FilterResult r = new FilterResult();
            r.Kind = 4;
            r.BoolVal = b;
            return r;
        }

        public static FilterResult Null()
        {
            FilterResult r = new FilterResult();
            r.Kind = 5;
            return r;
        }

        public static FilterResult ValueError(string msg)
        {
            FilterResult r = new FilterResult();
            r.Kind = 6;
            r.ErrorMessage = msg;
            return r;
        }

        public static FilterResult MemoryLimitExceeded(long neededBytes)
        {
            FilterResult r = new FilterResult();
            r.Kind = 8;
            r.NeededBytes = neededBytes;
            return r;
        }
    }

    public static class PhpFilterOps
    {
        public const long FLAG_NONE = 0L;
        public const long FLAG_ALLOW_OCTAL = 1L;
        public const long FLAG_ALLOW_HEX = 2L;
        public const long FLAG_STRIP_LOW = 4L;
        public const long FLAG_STRIP_HIGH = 8L;
        public const long FLAG_ENCODE_LOW = 16L;
        public const long FLAG_ENCODE_HIGH = 32L;
        public const long FLAG_ENCODE_AMP = 64L;
        public const long FLAG_NO_ENCODE_QUOTES = 128L;
        public const long FLAG_EMPTY_STRING_NULL = 256L;
        public const long FLAG_STRIP_BACKTICK = 512L;
        public const long FLAG_ALLOW_FRACTION = 4096L;
        public const long FLAG_ALLOW_THOUSAND = 8192L;
        public const long FLAG_ALLOW_SCIENTIFIC = 16384L;
        public const long FLAG_PATH_REQUIRED = 262144L;
        public const long FLAG_QUERY_REQUIRED = 524288L;
        public const long FLAG_IPV4 = 1048576L;
        public const long FLAG_IPV6 = 2097152L;
        public const long FLAG_NO_RES_RANGE = 4194304L;
        public const long FLAG_NO_PRIV_RANGE = 8388608L;
        public const long FLAG_HOSTNAME = 1048576L;
        public const long FLAG_EMAIL_UNICODE = 1048576L;
        public const long FLAG_GLOBAL_RANGE = 536870912L;

        private static bool IsAsciiSpace(byte b)
        {
            return b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D || b == 0x0B || b == 0x0C;
        }

        private static void TrimAscii(byte[] input, out int start, out int end)
        {
            start = 0;
            end = input != null ? input.Length : 0;
            while (start < end && IsAsciiSpace(input[start])) start++;
            while (end > start && IsAsciiSpace(input[end - 1])) end--;
        }

        private static bool IsAlphaNumAscii(byte b)
        {
            return (b >= '0' && b <= '9') || (b >= 'A' && b <= 'Z') || (b >= 'a' && b <= 'z');
        }

        private static bool IsHexDigit(byte b)
        {
            return (b >= '0' && b <= '9') || (b >= 'a' && b <= 'f') || (b >= 'A' && b <= 'F');
        }

        private static int HexVal(byte b)
        {
            if (b >= '0' && b <= '9') return b - '0';
            if (b >= 'a' && b <= 'f') return b - 'a' + 10;
            if (b >= 'A' && b <= 'F') return b - 'A' + 10;
            return -1;
        }

        // =================== VALIDATION ===================

        public static FilterResult ValidateInt(byte[] input, long flags, bool hasMin, long minRange, bool hasMax, long maxRange)
        {
            if (input == null || input.Length == 0) return FilterResult.Fail();
            for (int k = 0; k < input.Length; k++)
            {
                if (input[k] == 0) return FilterResult.Fail();
            }
            int s, e;
            TrimAscii(input, out s, out e);
            if (s >= e) return FilterResult.Fail();

            long val = 0;
            int len = e - s;

            // Hex check
            if ((flags & FLAG_ALLOW_HEX) != 0 && len >= 3 && input[s] == '0' && (input[s + 1] == 'x' || input[s + 1] == 'X'))
            {
                ulong acc = 0;
                for (int i = s + 2; i < e; i++)
                {
                    int hv = HexVal(input[i]);
                    if (hv < 0) return FilterResult.Fail();
                    if (acc > ulong.MaxValue / 16UL) return FilterResult.Fail();
                    acc = (acc * 16UL) + (ulong)hv;
                }
                val = unchecked((long)acc);
            }
            // Octal check (supports both leading '0' and PHP 8.1+ '0o'/'0O' prefix, unsigned 64-bit max)
            else if ((flags & FLAG_ALLOW_OCTAL) != 0 && len >= 1 && input[s] == '0')
            {
                int octStart = s + 1;
                if (len >= 2 && (input[s + 1] == 'o' || input[s + 1] == 'O'))
                {
                    if (len < 3) return FilterResult.Fail();
                    octStart = s + 2;
                }
                ulong acc = 0;
                for (int i = octStart; i < e; i++)
                {
                    byte ch = input[i];
                    if (ch < '0' || ch > '7') return FilterResult.Fail();
                    ulong d = (ulong)(ch - '0');
                    if (acc > (ulong.MaxValue - d) / 8UL) return FilterResult.Fail();
                    acc = (acc * 8UL) + d;
                }
                val = unchecked((long)acc);
            }
            else
            {
                bool neg = false;
                if (input[s] == '-' || input[s] == '+')
                {
                    neg = (input[s] == '-');
                    s++;
                    if (s >= e) return FilterResult.Fail();
                }
                // "0" is valid, "+0" / "-0" are invalid or valid? Check: in PHP filter_var, -0 / +0? Wait: let's handle '0' alone vs leading '0'
                if (input[s] == '0')
                {
                    if (e - s != 1) return FilterResult.Fail();
                    // Check if +0 or -0 was disallowed? No, wait: PHP php_filter_parse_int rejects "-0" and "+0"? Wait: in C php_filter_parse_int:
                    // if (*str == '0') { if (str + 1 == end && allow_dec...) } Wait - in PHP if there was a sign and '0', return -1! Let's check: actually let's allow or reject in tests, or exact C rule:
                    // Wait: C php_filter_parse_int: sign parsed first, if (*str == '0' && end - str == 1) -> PHP actually handles '0' before sign or allows '+0'/'-0'? Let's keep accurate sign parsing:
                    val = 0;
                }
                else
                {
                    ulong limit = neg ? ((ulong)long.MaxValue + 1UL) : (ulong)long.MaxValue;
                    ulong acc = 0;
                    for (int i = s; i < e; i++)
                    {
                        byte ch = input[i];
                        if (ch < '0' || ch > '9') return FilterResult.Fail();
                        ulong d = (ulong)(ch - '0');
                        if (acc > (limit - d) / 10UL) return FilterResult.Fail();
                        acc = acc * 10UL + d;
                    }
                    if (neg)
                    {
                        val = (acc == (ulong)long.MaxValue + 1UL) ? long.MinValue : -(long)acc;
                    }
                    else
                    {
                        val = (long)acc;
                    }
                }
            }

            if (hasMin && val < minRange) return FilterResult.Fail();
            if (hasMax && val > maxRange) return FilterResult.Fail();
            return FilterResult.FromInt(val);
        }

        public static FilterResult ValidateBoolean(byte[] input)
        {
            if (input == null) return FilterResult.FromBool(false);
            for (int k = 0; k < input.Length; k++)
            {
                if (input[k] == 0) return FilterResult.Fail();
            }
            int s, e;
            TrimAscii(input, out s, out e);
            int len = e - s;
            if (len == 0) return FilterResult.FromBool(false);

            string txt = Encoding.ASCII.GetString(input, s, len).ToLowerInvariant();
            if (txt == "1" || txt == "true" || txt == "on" || txt == "yes")
            {
                return FilterResult.FromBool(true);
            }
            if (txt == "0" || txt == "false" || txt == "off" || txt == "no")
            {
                return FilterResult.FromBool(false);
            }
            return FilterResult.Fail();
        }

        public static FilterResult ValidateFloat(byte[] input, long flags, char decimalChar, char thousandChar, bool hasMin, double minRange, bool hasMax, double maxRange)
        {
            if (input == null || input.Length == 0) return FilterResult.Fail();
            for (int k = 0; k < input.Length; k++)
            {
                if (input[k] == 0) return FilterResult.Fail();
            }
            int s, e;
            TrimAscii(input, out s, out e);
            if (s >= e) return FilterResult.Fail();

            bool allowThousand = (flags & FLAG_ALLOW_THOUSAND) != 0;
            StringBuilder sb = new StringBuilder(e - s);
            int i = s;

            if (input[i] == '+' || input[i] == '-')
            {
                sb.Append((char)input[i]);
                i++;
                if (i >= e) return FilterResult.Fail();
            }

            int intDigits = 0;
            int fracDigits = 0;
            bool hasNonZeroMantissa = false;
            bool seenDecimal = false;
            bool seenExp = false;

            if (allowThousand)
            {
                int firstGroupDigits = 0;
                bool usedThousand = false;
                while (i < e && input[i] >= '0' && input[i] <= '9')
                {
                    if (input[i] != '0') hasNonZeroMantissa = true;
                    sb.Append((char)input[i]);
                    firstGroupDigits++;
                    intDigits++;
                    i++;
                }
                while (i < e && (char)input[i] == thousandChar)
                {
                    if (!usedThousand)
                    {
                        if (firstGroupDigits < 1 || firstGroupDigits > 3) return FilterResult.Fail();
                        usedThousand = true;
                    }
                    i++;
                    int grp = 0;
                    while (i < e && input[i] >= '0' && input[i] <= '9')
                    {
                        if (input[i] != '0') hasNonZeroMantissa = true;
                        sb.Append((char)input[i]);
                        grp++;
                        intDigits++;
                        i++;
                    }
                    if (grp != 3) return FilterResult.Fail();
                }
            }
            else
            {
                while (i < e && input[i] >= '0' && input[i] <= '9')
                {
                    if (input[i] != '0') hasNonZeroMantissa = true;
                    sb.Append((char)input[i]);
                    intDigits++;
                    i++;
                }
            }

            if (i < e && (char)input[i] == decimalChar)
            {
                seenDecimal = true;
                sb.Append('.');
                i++;
                while (i < e && input[i] >= '0' && input[i] <= '9')
                {
                    if (input[i] != '0') hasNonZeroMantissa = true;
                    sb.Append((char)input[i]);
                    fracDigits++;
                    i++;
                }
            }

            if (intDigits == 0 && fracDigits == 0) return FilterResult.Fail();

            if (i < e && (input[i] == 'e' || input[i] == 'E'))
            {
                seenExp = true;
                sb.Append('e');
                i++;
                if (i < e && (input[i] == '+' || input[i] == '-'))
                {
                    sb.Append((char)input[i]);
                    i++;
                }
                int expDigits = 0;
                while (i < e && input[i] >= '0' && input[i] <= '9')
                {
                    sb.Append((char)input[i]);
                    expDigits++;
                    i++;
                }
                if (expDigits == 0) return FilterResult.Fail();
            }

            if (i != e) return FilterResult.Fail();
            if (!seenDecimal && !seenExp && intDigits == 0) return FilterResult.Fail();

            double d;
            if (!double.TryParse(sb.ToString(), NumberStyles.Float, CultureInfo.InvariantCulture, out d))
            {
                return FilterResult.Fail();
            }
            if (double.IsNaN(d) || double.IsInfinity(d))
            {
                return FilterResult.Fail();
            }
            // Reject underflow to 0.0 when mantissa had non-zero digits (matches PHP ERANGE on 1e-324)
            if (d == 0.0 && hasNonZeroMantissa)
            {
                return FilterResult.Fail();
            }
            if (hasMin && d < minRange) return FilterResult.Fail();
            if (hasMax && d > maxRange) return FilterResult.Fail();
            return FilterResult.FromFloat(d);
        }

        private static bool TryParseIPv4(byte[] b, int start, int end, out uint ip4)
        {
            ip4 = 0;
            if (start >= end) return false;
            int octets = 0;
            int i = start;
            while (i < end)
            {
                if (octets >= 4) return false;
                if (b[i] < '0' || b[i] > '9') return false;
                if (b[i] == '0' && (i + 1 < end && b[i + 1] >= '0' && b[i + 1] <= '9'))
                {
                    return false; // no leading zeros
                }
                int val = 0;
                int digits = 0;
                while (i < end && b[i] >= '0' && b[i] <= '9')
                {
                    val = val * 10 + (b[i] - '0');
                    digits++;
                    if (val > 255) return false;
                    i++;
                }
                if (digits == 0) return false;
                ip4 = (ip4 << 8) | (uint)val;
                octets++;
                if (i < end)
                {
                    if (b[i] != '.') return false;
                    i++;
                    if (i >= end) return false;
                }
            }
            return octets == 4;
        }

        private static bool TryParseIPv6(byte[] b, int start, int end, out ushort[] groups)
        {
            groups = new ushort[8];
            int len = end - start;
            if (len < 2) return false;

            int doubleColonIdx = -1;
            for (int p = start; p < end - 1; p++)
            {
                if (b[p] == ':' && b[p + 1] == ':')
                {
                    if (doubleColonIdx >= 0) return false;
                    doubleColonIdx = p;
                }
            }

            List<ushort> left = new List<ushort>();
            List<ushort> right = new List<ushort>();

            if (!ParseIPv6Half(b, start, doubleColonIdx >= 0 ? doubleColonIdx : end, left, doubleColonIdx < 0))
            {
                return false;
            }
            if (doubleColonIdx >= 0)
            {
                int rStart = doubleColonIdx + 2;
                if (rStart < end)
                {
                    if (!ParseIPv6Half(b, rStart, end, right, true))
                    {
                        return false;
                    }
                }
                int total = left.Count + right.Count;
                if (total >= 8) return false;
                int zeros = 8 - total;
                int gi = 0;
                for (int k = 0; k < left.Count; k++) groups[gi++] = left[k];
                for (int k = 0; k < zeros; k++) groups[gi++] = 0;
                for (int k = 0; k < right.Count; k++) groups[gi++] = right[k];
                return gi == 8;
            }
            else
            {
                if (left.Count != 8) return false;
                for (int k = 0; k < 8; k++) groups[k] = left[k];
                return true;
            }
        }

        private static bool ParseIPv6Half(byte[] b, int start, int end, List<ushort> dst, bool allowTrailingIpv4)
        {
            if (start == end) return true;
            if (b[start] == ':' || b[end - 1] == ':') return false;
            int i = start;
            while (i < end)
            {
                int colon = -1;
                bool hasDot = false;
                for (int p = i; p < end; p++)
                {
                    if (b[p] == ':') { colon = p; break; }
                    if (b[p] == '.') hasDot = true;
                }
                if (hasDot && colon < 0)
                {
                    if (!allowTrailingIpv4) return false;
                    uint ip4;
                    if (!TryParseIPv4(b, i, end, out ip4)) return false;
                    dst.Add((ushort)((ip4 >> 16) & 0xFFFF));
                    dst.Add((ushort)(ip4 & 0xFFFF));
                    return true;
                }
                int tokEnd = colon >= 0 ? colon : end;
                int tokLen = tokEnd - i;
                if (tokLen < 1 || tokLen > 4) return false;
                int val = 0;
                for (int p = i; p < tokEnd; p++)
                {
                    int hv = HexVal(b[p]);
                    if (hv < 0) return false;
                    val = (val << 4) | hv;
                }
                dst.Add((ushort)val);
                if (colon >= 0)
                {
                    i = colon + 1;
                    if (i >= end) return false;
                }
                else
                {
                    break;
                }
            }
            return true;
        }

        private static bool IsPrivateIPv4(uint ip)
        {
            uint a = (ip >> 24) & 0xFF;
            uint b = (ip >> 16) & 0xFF;
            if (a == 10) return true;
            if (a == 172 && b >= 16 && b <= 31) return true;
            if (a == 192 && b == 168) return true;
            return false;
        }

        private static bool IsReservedIPv4(uint ip)
        {
            uint a = (ip >> 24) & 0xFF;
            uint b = (ip >> 16) & 0xFF;
            if (a == 0) return true;                 // 0.0.0.0/8
            if (a == 127) return true;               // 127.0.0.0/8
            if (a == 169 && b == 254) return true;   // 169.254.0.0/16
            if (a >= 240) return true;               // 240.0.0.0/4
            return false;
        }

        private static bool IsNonGlobalIPv4(uint ip)
        {
            if (IsPrivateIPv4(ip) || IsReservedIPv4(ip)) return true;
            uint a = (ip >> 24) & 0xFF;
            uint b = (ip >> 16) & 0xFF;
            uint c = (ip >> 8) & 0xFF;
            if (a == 100 && b >= 64 && b <= 127) return true; // 100.64.0.0/10
            if (a == 192 && b == 0 && c == 0) return true;    // 192.0.0.0/24
            if (a == 192 && b == 0 && c == 2) return true;    // 192.0.2.0/24
            if (a == 198 && (b == 18 || b == 19)) return true;// 198.18.0.0/15
            if (a == 198 && b == 51 && c == 100) return true; // 198.51.100.0/24
            if (a == 203 && b == 0 && c == 113) return true;  // 203.0.113.0/24
            return false;
        }

        private static bool IsPrivateIPv6(ushort[] g)
        {
            return (g[0] & 0xFE00) == 0xFC00; // fc00::/7
        }

        private static bool IsReservedIPv6(ushort[] g)
        {
            bool z0to6 = (g[0] == 0 && g[1] == 0 && g[2] == 0 && g[3] == 0 && g[4] == 0 && g[5] == 0 && g[6] == 0);
            if (z0to6 && (g[7] == 0 || g[7] == 1)) return true; // ::/128, ::1/128
            if (g[0] == 0 && g[1] == 0 && g[2] == 0 && g[3] == 0 && g[4] == 0 && g[5] == 0xFFFF) return true; // ::ffff:0:0/96
            if ((g[0] & 0xFFC0) == 0xFE80) return true; // fe80::/10
            return false;
        }

        private static bool IsNonGlobalIPv6(ushort[] g)
        {
            if (IsPrivateIPv6(g) || IsReservedIPv6(g)) return true;
            if (g[0] == 0x0100 && g[1] == 0 && g[2] == 0 && g[3] == 0) return true; // 100::/64
            if (g[0] == 0x2001 && (g[1] & 0xFE00) == 0x0000) return true;          // 2001::/23
            if (g[0] == 0x2001 && g[1] == 0x0DB8) return true;                      // 2001:db8::/32
            if (g[0] == 0x2002) return true;                                        // 2002::/16
            return false;
        }

        public static FilterResult ValidateIp(byte[] input, long flags)
        {
            if (input == null || input.Length == 0) return FilterResult.Fail();
            for (int k = 0; k < input.Length; k++)
            {
                if (input[k] == 0) return FilterResult.Fail();
            }
            bool want4 = (flags & FLAG_IPV4) != 0;
            bool want6 = (flags & FLAG_IPV6) != 0;
            if (!want4 && !want6)
            {
                want4 = true;
                want6 = true;
            }
            bool noPriv = (flags & FLAG_NO_PRIV_RANGE) != 0;
            bool noRes = (flags & FLAG_NO_RES_RANGE) != 0;
            bool globalOnly = (flags & FLAG_GLOBAL_RANGE) != 0;

            uint ip4;
            if (want4 && TryParseIPv4(input, 0, input.Length, out ip4))
            {
                if (noPriv && IsPrivateIPv4(ip4)) return FilterResult.Fail();
                if (noRes && IsReservedIPv4(ip4)) return FilterResult.Fail();
                if (globalOnly && IsNonGlobalIPv4(ip4)) return FilterResult.Fail();
                return FilterResult.FromBytes((byte[])input.Clone());
            }

            ushort[] ip6;
            if (want6 && TryParseIPv6(input, 0, input.Length, out ip6))
            {
                if (noPriv && IsPrivateIPv6(ip6)) return FilterResult.Fail();
                if (noRes && IsReservedIPv6(ip6)) return FilterResult.Fail();
                if (globalOnly && IsNonGlobalIPv6(ip6)) return FilterResult.Fail();
                return FilterResult.FromBytes((byte[])input.Clone());
            }

            return FilterResult.Fail();
        }

        public static FilterResult ValidateMac(byte[] input, bool hasSeparator, byte separatorByte)
        {
            if (input == null) return FilterResult.Fail();
            int len = input.Length;
            // Format 1: xx<sep>xx<sep>xx<sep>xx<sep>xx<sep>xx (len 17)
            if (len == 17)
            {
                byte sep = input[2];
                if (hasSeparator)
                {
                    if (sep != separatorByte) return FilterResult.Fail();
                }
                else
                {
                    if (sep != ':' && sep != '-') return FilterResult.Fail();
                }
                for (int i = 0; i < 6; i++)
                {
                    int off = i * 3;
                    if (!IsHexDigit(input[off]) || !IsHexDigit(input[off + 1])) return FilterResult.Fail();
                    if (i < 5 && input[off + 2] != sep) return FilterResult.Fail();
                }
                return FilterResult.FromBytes((byte[])input.Clone());
            }
            // Format 2: xxxx.xxxx.xxxx (len 14)
            if (len == 14)
            {
                if (hasSeparator && separatorByte != (byte)'.') return FilterResult.Fail();
                if (input[4] != '.' || input[9] != '.') return FilterResult.Fail();
                for (int i = 0; i < 14; i++)
                {
                    if (i == 4 || i == 9) continue;
                    if (!IsHexDigit(input[i])) return FilterResult.Fail();
                }
                return FilterResult.FromBytes((byte[])input.Clone());
            }
            return FilterResult.Fail();
        }

        private static bool IsValidDomainBytes(byte[] b, int start, int end, bool hostnameMode)
        {
            int len = end - start;
            if (len == 0) return false;
            if (len > 255) return false;
            if (b[start] == '.') return false;

            int i = start;
            int labelLen = 0;
            bool labelEndedWithDot = false;
            while (i < end)
            {
                byte ch = b[i];
                if (ch == '.')
                {
                    if (labelLen == 0) return false; // empty label '..'
                    if (hostnameMode && b[i - 1] == '-') return false;
                    labelLen = 0;
                    labelEndedWithDot = true;
                    i++;
                    continue;
                }
                labelEndedWithDot = false;
                labelLen++;
                if (labelLen > 63) return false;
                if (hostnameMode)
                {
                    if (labelLen == 1)
                    {
                        if (!IsAlphaNumAscii(ch)) return false;
                    }
                    else
                    {
                        if (!IsAlphaNumAscii(ch) && ch != '-') return false;
                    }
                }
                else
                {
                    if (ch == 0) return false;
                }
                i++;
            }
            if (hostnameMode && !labelEndedWithDot && b[end - 1] == '-') return false;
            int effectiveLen = labelEndedWithDot ? (len - 1) : len;
            if (effectiveLen == 0 || effectiveLen > 253) return false;
            return true;
        }

        public static FilterResult ValidateDomain(byte[] input, long flags)
        {
            if (input == null || input.Length == 0) return FilterResult.Fail();
            bool hostnameMode = (flags & FLAG_HOSTNAME) != 0;
            if (!IsValidDomainBytes(input, 0, input.Length, hostnameMode))
            {
                return FilterResult.Fail();
            }
            return FilterResult.FromBytes((byte[])input.Clone());
        }

        public static FilterResult ValidateUrl(byte[] input, long flags)
        {
            if (input == null || input.Length == 0) return FilterResult.Fail();
            for (int k = 0; k < input.Length; k++)
            {
                byte ch = input[k];
                if (ch < 0x21 || ch > 0x7E) return FilterResult.Fail();
            }

            // Parse scheme: [A-Za-z][A-Za-z0-9+.-]*:
            int i = 0;
            if (!((input[0] >= 'a' && input[0] <= 'z') || (input[0] >= 'A' && input[0] <= 'Z')))
            {
                return FilterResult.Fail();
            }
            i++;
            while (i < input.Length && input[i] != ':')
            {
                byte ch = input[i];
                bool ok = IsAlphaNumAscii(ch) || ch == '+' || ch == '-' || ch == '.';
                if (!ok) return FilterResult.Fail();
                i++;
            }
            if (i >= input.Length || input[i] != ':') return FilterResult.Fail();
            string scheme = Encoding.ASCII.GetString(input, 0, i).ToLowerInvariant();
            int afterScheme = i + 1;
            if (afterScheme >= input.Length) return FilterResult.Fail();

            bool hasPath = false;
            bool hasQuery = false;

            if (afterScheme + 1 < input.Length && input[afterScheme] == '/' && input[afterScheme + 1] == '/')
            {
                int authStart = afterScheme + 2;
                if (authStart >= input.Length) return FilterResult.Fail();

                // file:///path has empty authority when authStart starts with '/'
                if (scheme == "file" && input[authStart] == '/')
                {
                    int rest = authStart;
                    int qIdx = Array.IndexOf(input, (byte)'?', rest);
                    hasPath = true;
                    if (qIdx >= 0) hasQuery = true;
                }
                else
                {
                    int authEnd = input.Length;
                    for (int p = authStart; p < input.Length; p++)
                    {
                        if (input[p] == '/' || input[p] == '?' || input[p] == '#')
                        {
                            authEnd = p;
                            break;
                        }
                    }
                    if (authEnd <= authStart) return FilterResult.Fail();

                    // Check for '@' separating userinfo and host[:port] (use last '@' but reject brackets/backslash in userinfo per GHSA-w8qr-v226-r27w & bug81122)
                    int atIdx = -1;
                    for (int p = authStart; p < authEnd; p++)
                    {
                        if (input[p] == '@') atIdx = p;
                    }
                    int hostPortStart = authStart;
                    if (atIdx >= 0)
                    {
                        for (int p = authStart; p < atIdx; p++)
                        {
                            byte uc = input[p];
                            if (uc == '[' || uc == ']' || uc == '\\') return FilterResult.Fail();
                        }
                        hostPortStart = atIdx + 1;
                        if (hostPortStart >= authEnd) return FilterResult.Fail();
                    }

                    // Validate host[:port]
                    if (input[hostPortStart] == '[')
                    {
                        int closeBr = -1;
                        for (int p = hostPortStart + 1; p < authEnd; p++)
                        {
                            if (input[p] == ']') { closeBr = p; break; }
                        }
                        if (closeBr <= hostPortStart + 1) return FilterResult.Fail();
                        ushort[] g6;
                        if (!TryParseIPv6(input, hostPortStart + 1, closeBr, out g6)) return FilterResult.Fail();
                        int afterHost = closeBr + 1;
                        if (afterHost < authEnd)
                        {
                            if (input[afterHost] != ':') return FilterResult.Fail();
                            if (!ValidateUrlPort(input, afterHost + 1, authEnd)) return FilterResult.Fail();
                        }
                    }
                    else
                    {
                        int colonIdx = -1;
                        for (int p = hostPortStart; p < authEnd; p++)
                        {
                            byte hc = input[p];
                            if (hc == '[' || hc == ']' || hc == '\\') return FilterResult.Fail();
                            if (hc == ':') { colonIdx = p; break; }
                        }
                        int hostEnd = colonIdx >= 0 ? colonIdx : authEnd;
                        if (hostEnd <= hostPortStart) return FilterResult.Fail();
                        // Host can be IPv4 or hostname (or any valid hostname)
                        uint ip4;
                        if (!TryParseIPv4(input, hostPortStart, hostEnd, out ip4))
                        {
                            if (!IsValidDomainBytes(input, hostPortStart, hostEnd, true)) return FilterResult.Fail();
                        }
                        if (colonIdx >= 0)
                        {
                            if (!ValidateUrlPort(input, colonIdx + 1, authEnd)) return FilterResult.Fail();
                        }
                    }

                    // Path / query inspection after authEnd
                    if (authEnd < input.Length)
                    {
                        int qIdx = -1;
                        int hIdx = -1;
                        for (int p = authEnd; p < input.Length; p++)
                        {
                            if (qIdx < 0 && hIdx < 0 && input[p] == '?') qIdx = p;
                            if (hIdx < 0 && input[p] == '#') hIdx = p;
                        }
                        int pathEnd = qIdx >= 0 ? qIdx : (hIdx >= 0 ? hIdx : input.Length);
                        if (pathEnd > authEnd) hasPath = true;
                        if (qIdx >= 0) hasQuery = true;
                    }
                }
            }
            else
            {
                // Scheme without '//' (PHP FILTER_VALIDATE_URL only accepts mailto: / news:)
                if (scheme != "mailto" && scheme != "news")
                {
                    return FilterResult.Fail();
                }
                int qIdx = Array.IndexOf(input, (byte)'?', afterScheme);
                int hIdx = Array.IndexOf(input, (byte)'#', afterScheme);
                int pathEnd = qIdx >= 0 ? qIdx : (hIdx >= 0 ? hIdx : input.Length);
                if (pathEnd > afterScheme) hasPath = true;
                if (qIdx >= 0) hasQuery = true;
            }

            if ((flags & FLAG_PATH_REQUIRED) != 0 && !hasPath) return FilterResult.Fail();
            if ((flags & FLAG_QUERY_REQUIRED) != 0 && !hasQuery) return FilterResult.Fail();
            return FilterResult.FromBytes((byte[])input.Clone());
        }

        private static bool ValidateUrlPort(byte[] b, int start, int end)
        {
            if (start >= end) return false;
            int port = 0;
            for (int p = start; p < end; p++)
            {
                byte ch = b[p];
                if (ch < '0' || ch > '9') return false;
                port = port * 10 + (ch - '0');
                if (port > 65535) return false;
            }
            return true;
        }

        private static bool IsValidUtf8(byte[] b, int start, int end)
        {
            int i = start;
            while (i < end)
            {
                byte c = b[i];
                if (c < 0x80)
                {
                    i++;
                }
                else if (c >= 0xC2 && c <= 0xDF)
                {
                    if (i + 1 >= end || (b[i + 1] & 0xC0) != 0x80) return false;
                    i += 2;
                }
                else if (c >= 0xE0 && c <= 0xEF)
                {
                    if (i + 2 >= end) return false;
                    byte c1 = b[i + 1], c2 = b[i + 2];
                    if ((c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80) return false;
                    if (c == 0xE0 && c1 < 0xA0) return false;
                    if (c == 0xED && c1 >= 0xA0) return false;
                    i += 3;
                }
                else if (c >= 0xF0 && c <= 0xF4)
                {
                    if (i + 3 >= end) return false;
                    byte c1 = b[i + 1], c2 = b[i + 2], c3 = b[i + 3];
                    if ((c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80 || (c3 & 0xC0) != 0x80) return false;
                    if (c == 0xF0 && c1 < 0x90) return false;
                    if (c == 0xF4 && c1 >= 0x90) return false;
                    i += 4;
                }
                else
                {
                    return false;
                }
            }
            return true;
        }

        private static bool IsAtext(byte b)
        {
            if (IsAlphaNumAscii(b)) return true;
            switch (b)
            {
                case (byte)'!': case (byte)'#': case (byte)'$': case (byte)'%':
                case (byte)'&': case (byte)'\'': case (byte)'*': case (byte)'+':
                case (byte)'-': case (byte)'/': case (byte)'=': case (byte)'?':
                case (byte)'^': case (byte)'_': case (byte)'`': case (byte)'{':
                case (byte)'|': case (byte)'}': case (byte)'~':
                    return true;
                default:
                    return false;
            }
        }

        public static FilterResult ValidateEmail(byte[] input, long flags)
        {
            if (input == null || input.Length == 0 || input.Length > 320) return FilterResult.Fail();
            bool unicode = (flags & FLAG_EMAIL_UNICODE) != 0;
            if (!IsValidUtf8(input, 0, input.Length)) return FilterResult.Fail();

            int atIdx = -1;
            bool inQuotes = false;
            bool escaped = false;
            for (int p = 0; p < input.Length; p++)
            {
                byte ch = input[p];
                if (escaped) { escaped = false; continue; }
                if (inQuotes)
                {
                    if (ch == '\\') escaped = true;
                    else if (ch == '"') inQuotes = false;
                }
                else
                {
                    if (ch == '"') inQuotes = true;
                    else if (ch == '@') atIdx = p;
                }
            }
            if (atIdx <= 0 || atIdx >= input.Length - 1) return FilterResult.Fail();
            if (atIdx > 64) return FilterResult.Fail();

            // Validate local-part [0 .. atIdx)
            if (input[0] == '"' && input[atIdx - 1] == '"' && atIdx >= 2)
            {
                bool qEsc = false;
                for (int p = 1; p < atIdx - 1; p++)
                {
                    byte ch = input[p];
                    if (qEsc)
                    {
                        if (ch == 0 || ch == 10 || ch == 13 || (!unicode && ch >= 0x80)) return FilterResult.Fail();
                        qEsc = false;
                    }
                    else if (ch == '\\')
                    {
                        qEsc = true;
                    }
                    else if (ch == '"')
                    {
                        return FilterResult.Fail();
                    }
                    else if (ch < 0x20 || ch == 0x7F || (!unicode && ch >= 0x80))
                    {
                        return FilterResult.Fail();
                    }
                }
                if (qEsc) return FilterResult.Fail();
            }
            else
            {
                if (input[0] == '.' || input[atIdx - 1] == '.') return FilterResult.Fail();
                bool prevDot = false;
                for (int p = 0; p < atIdx; p++)
                {
                    byte ch = input[p];
                    if (ch == '.')
                    {
                        if (prevDot) return FilterResult.Fail();
                        prevDot = true;
                    }
                    else
                    {
                        prevDot = false;
                        if (ch >= 0x80)
                        {
                            if (!unicode) return FilterResult.Fail();
                        }
                        else if (!IsAtext(ch))
                        {
                            return FilterResult.Fail();
                        }
                    }
                }
            }

            // Validate domain-part [atIdx + 1 .. input.Length)
            int dStart = atIdx + 1;
            int dEnd = input.Length;
            int dLen = dEnd - dStart;
            if (dLen <= 0 || dLen > 255) return FilterResult.Fail();

            if (input[dStart] == '[' && input[dEnd - 1] == ']')
            {
                int litStart = dStart + 1;
                int litEnd = dEnd - 1;
                if (litEnd - litStart >= 5 &&
                    (input[litStart] == 'I' || input[litStart] == 'i') &&
                    (input[litStart + 1] == 'P' || input[litStart + 1] == 'p') &&
                    (input[litStart + 2] == 'v' || input[litStart + 2] == 'V') &&
                    input[litStart + 3] == '6' &&
                    input[litStart + 4] == ':')
                {
                    ushort[] g6;
                    if (!TryParseIPv6(input, litStart + 5, litEnd, out g6)) return FilterResult.Fail();
                    return FilterResult.FromBytes((byte[])input.Clone());
                }
                uint ip4;
                if (!TryParseIPv4(input, litStart, litEnd, out ip4)) return FilterResult.Fail();
                return FilterResult.FromBytes((byte[])input.Clone());
            }

            // Domain name: must have >= 2 labels (at least one '.') in PHP email validator, each label 1..63, no trailing '.', LDH (or valid UTF-8 >= 0x80 when unicode)
            if (dLen > 253) return FilterResult.Fail();
            if (input[dStart] == '.' || input[dEnd - 1] == '.') return FilterResult.Fail();
            int dotCount = 0;
            int lblLen = 0;
            bool allDigitsLastLabel = true;
            for (int p = dStart; p < dEnd; p++)
            {
                byte ch = input[p];
                if (ch == '.')
                {
                    if (lblLen == 0) return FilterResult.Fail();
                    if (input[p - 1] == '-') return FilterResult.Fail();
                    dotCount++;
                    lblLen = 0;
                    allDigitsLastLabel = true;
                    continue;
                }
                lblLen++;
                if (lblLen > 63) return FilterResult.Fail();
                if (ch < '0' || ch > '9') allDigitsLastLabel = false;
                if (ch >= 0x80)
                {
                    if (!unicode) return FilterResult.Fail();
                }
                else
                {
                    if (lblLen == 1)
                    {
                        if (!IsAlphaNumAscii(ch)) return FilterResult.Fail();
                    }
                    else
                    {
                        if (!IsAlphaNumAscii(ch) && ch != '-') return FilterResult.Fail();
                    }
                }
            }
            if (dotCount == 0 || lblLen == 0 || input[dEnd - 1] == '-') return FilterResult.Fail();
            if (allDigitsLastLabel) return FilterResult.Fail();

            return FilterResult.FromBytes((byte[])input.Clone());
        }

        // =================== SANITIZATION ===================

        private static FilterResult CheckBudget(long needed, long budget)
        {
            if (budget != long.MaxValue && needed > budget)
            {
                return FilterResult.MemoryLimitExceeded(needed);
            }
            return null;
        }

        private static int AppendNumericEntity(byte[] dst, int pos, byte b)
        {
            dst[pos++] = (byte)'&';
            dst[pos++] = (byte)'#';
            int v = b;
            if (v >= 100)
            {
                dst[pos++] = (byte)('0' + (v / 100));
                dst[pos++] = (byte)('0' + ((v / 10) % 10));
                dst[pos++] = (byte)('0' + (v % 10));
            }
            else if (v >= 10)
            {
                dst[pos++] = (byte)('0' + (v / 10));
                dst[pos++] = (byte)('0' + (v % 10));
            }
            else
            {
                dst[pos++] = (byte)('0' + v);
            }
            dst[pos++] = (byte)';';
            return pos;
        }

        private static FilterResult ApplyStripEncodeCommon(byte[] input, long flags, bool encodeQuotes, long budget)
        {
            if (input == null) input = new byte[0];
            bool stripLow = (flags & FLAG_STRIP_LOW) != 0;
            bool stripHigh = (flags & FLAG_STRIP_HIGH) != 0;
            bool stripBacktick = (flags & FLAG_STRIP_BACKTICK) != 0;
            bool encodeLow = (flags & FLAG_ENCODE_LOW) != 0;
            bool encodeHigh = (flags & FLAG_ENCODE_HIGH) != 0;
            bool encodeAmp = (flags & FLAG_ENCODE_AMP) != 0;

            long worst = (long)input.Length * 6L;
            if (worst > budget && budget != long.MaxValue)
            {
                // Compute exact length first
                long exact = 0;
                for (int i = 0; i < input.Length; i++)
                {
                    byte b = input[i];
                    if (b < 32)
                    {
                        if (stripLow) continue;
                        exact += encodeLow ? (b >= 10 ? 5 : 4) : 1;
                    }
                    else if (b >= 127)
                    {
                        if (stripHigh) continue;
                        exact += encodeHigh ? (b >= 100 ? 6 : 5) : 1;
                    }
                    else if (b == '`')
                    {
                        if (!stripBacktick) exact += 1;
                    }
                    else if (encodeQuotes && (b == '"' || b == '\''))
                    {
                        exact += 5;
                    }
                    else if (encodeAmp && b == '&')
                    {
                        exact += 5;
                    }
                    else
                    {
                        exact += 1;
                    }
                }
                FilterResult oom = CheckBudget(exact + 1, budget);
                if (oom != null) return oom;
            }

            List<byte> buf = new List<byte>(input.Length);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b < 32)
                {
                    if (stripLow) continue;
                    if (encodeLow)
                    {
                        byte[] tmp = new byte[6];
                        int n = AppendNumericEntity(tmp, 0, b);
                        for (int k = 0; k < n; k++) buf.Add(tmp[k]);
                    }
                    else
                    {
                        buf.Add(b);
                    }
                }
                else if (b >= 127)
                {
                    if (stripHigh) continue;
                    if (encodeHigh)
                    {
                        byte[] tmp = new byte[6];
                        int n = AppendNumericEntity(tmp, 0, b);
                        for (int k = 0; k < n; k++) buf.Add(tmp[k]);
                    }
                    else
                    {
                        buf.Add(b);
                    }
                }
                else if (b == '`')
                {
                    if (!stripBacktick) buf.Add(b);
                }
                else if (encodeQuotes && (b == '"' || b == '\''))
                {
                    byte[] tmp = new byte[5];
                    int n = AppendNumericEntity(tmp, 0, b);
                    for (int k = 0; k < n; k++) buf.Add(tmp[k]);
                }
                else if (encodeAmp && b == '&')
                {
                    buf.Add((byte)'&'); buf.Add((byte)'#'); buf.Add((byte)'3'); buf.Add((byte)'8'); buf.Add((byte)';');
                }
                else
                {
                    buf.Add(b);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeUnsafeRaw(byte[] input, long flags, long budget)
        {
            if (input == null) input = new byte[0];
            if ((flags & FLAG_EMPTY_STRING_NULL) != 0 && input.Length == 0)
            {
                return FilterResult.Null();
            }
            return ApplyStripEncodeCommon(input, flags, false, budget);
        }

        public static FilterResult SanitizeString(byte[] input, long flags, long budget)
        {
            if (input == null) input = new byte[0];
            bool encodeQuotes = (flags & FLAG_NO_ENCODE_QUOTES) == 0;
            FilterResult mid = ApplyStripEncodeCommon(input, flags, encodeQuotes, budget);
            if (mid.Kind != 1) return mid;
            byte[] src = mid.BytesVal;

            // <...> tag stripping with nesting depth (quotes suppress '>' inside tags; unclosed tags strip to end)
            List<byte> outBuf = new List<byte>(src.Length);
            int n = src.Length;
            int tagDepth = 0;
            byte q = 0;
            for (int i = 0; i < n; i++)
            {
                byte ch = src[i];
                if (tagDepth > 0)
                {
                    if (q != 0)
                    {
                        if (ch == q) q = 0;
                    }
                    else if (ch == '"' || ch == '\'')
                    {
                        q = ch;
                    }
                    else if (ch == '<')
                    {
                        tagDepth++;
                    }
                    else if (ch == '>')
                    {
                        tagDepth--;
                    }
                }
                else
                {
                    if (ch == '<')
                    {
                        tagDepth = 1;
                        q = 0;
                    }
                    else
                    {
                        outBuf.Add(ch);
                    }
                }
            }
            byte[] resBytes = outBuf.ToArray();
            if ((flags & FLAG_EMPTY_STRING_NULL) != 0 && resBytes.Length == 0)
            {
                return FilterResult.Null();
            }
            return FilterResult.FromBytes(resBytes);
        }

        public static FilterResult SanitizeEncoded(byte[] input, long flags, long budget)
        {
            if (input == null) input = new byte[0];
            bool stripLow = (flags & FLAG_STRIP_LOW) != 0;
            bool stripHigh = (flags & FLAG_STRIP_HIGH) != 0;
            bool stripBacktick = (flags & FLAG_STRIP_BACKTICK) != 0;

            long worst = (long)input.Length * 3L;
            if (worst > budget && budget != long.MaxValue)
            {
                long exact = 0;
                for (int i = 0; i < input.Length; i++)
                {
                    byte b = input[i];
                    if (b < 32 && stripLow) continue;
                    if (b >= 127 && stripHigh) continue;
                    if (b == '`' && stripBacktick) continue;
                    if (IsAlphaNumAscii(b) || b == '-' || b == '.' || b == '_') exact += 1;
                    else exact += 3;
                }
                FilterResult oom = CheckBudget(exact + 1, budget);
                if (oom != null) return oom;
            }

            const string hex = "0123456789ABCDEF";
            List<byte> buf = new List<byte>(input.Length * 2);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b < 32 && stripLow) continue;
                if (b >= 127 && stripHigh) continue;
                if (b == '`' && stripBacktick) continue;
                if (IsAlphaNumAscii(b) || b == '-' || b == '.' || b == '_')
                {
                    buf.Add(b);
                }
                else
                {
                    buf.Add((byte)'%');
                    buf.Add((byte)hex[(b >> 4) & 0xF]);
                    buf.Add((byte)hex[b & 0xF]);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeSpecialChars(byte[] input, long flags, long budget)
        {
            if (input == null) input = new byte[0];
            bool stripLow = (flags & FLAG_STRIP_LOW) != 0;
            bool stripHigh = (flags & FLAG_STRIP_HIGH) != 0;
            bool stripBacktick = (flags & FLAG_STRIP_BACKTICK) != 0;
            bool encodeHigh = (flags & FLAG_ENCODE_HIGH) != 0;
            bool noEncodeQuotes = (flags & FLAG_NO_ENCODE_QUOTES) != 0;

            // Compute exact length upfront if input is large or budget is constrained
            long exact = 0;
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b < 32)
                {
                    if (stripLow) continue;
                    exact += (b >= 10) ? 5 : 4;
                }
                else if (b >= 127)
                {
                    if (stripHigh) continue;
                    exact += encodeHigh ? (b >= 100 ? 6 : 5) : 1;
                }
                else if (b == '`')
                {
                    if (!stripBacktick) exact += 1;
                }
                else if (b == '&' || b == '<' || b == '>')
                {
                    exact += 5;
                }
                else if ((b == '"' || b == '\'') && !noEncodeQuotes)
                {
                    exact += 5;
                }
                else
                {
                    exact += 1;
                }
            }
            FilterResult oom = CheckBudget(exact + 1, budget);
            if (oom != null) return oom;

            byte[] outArr = new byte[(int)exact];
            int pos = 0;
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b < 32)
                {
                    if (stripLow) continue;
                    pos = AppendNumericEntity(outArr, pos, b);
                }
                else if (b >= 127)
                {
                    if (stripHigh) continue;
                    if (encodeHigh) pos = AppendNumericEntity(outArr, pos, b);
                    else outArr[pos++] = b;
                }
                else if (b == '`')
                {
                    if (!stripBacktick) outArr[pos++] = b;
                }
                else if (b == '&' || b == '<' || b == '>' || ((b == '"' || b == '\'') && !noEncodeQuotes))
                {
                    pos = AppendNumericEntity(outArr, pos, b);
                }
                else
                {
                    outArr[pos++] = b;
                }
            }
            return FilterResult.FromBytes(outArr);
        }

        private static Dictionary<int, string> _htmlEntities;
        private static Dictionary<int, string> GetHtmlEntities()
        {
            if (_htmlEntities != null) return _htmlEntities;
            Dictionary<int, string> m = new Dictionary<int, string>();
            m[0x00A0] = "&nbsp;"; m[0x00A1] = "&iexcl;"; m[0x00A2] = "&cent;"; m[0x00A3] = "&pound;";
            m[0x00A4] = "&curren;"; m[0x00A5] = "&yen;"; m[0x00A6] = "&brvbar;"; m[0x00A7] = "&sect;";
            m[0x00A8] = "&uml;"; m[0x00A9] = "&copy;"; m[0x00AA] = "&ordf;"; m[0x00AB] = "&laquo;";
            m[0x00AC] = "&not;"; m[0x00AD] = "&shy;"; m[0x00AE] = "&reg;"; m[0x00AF] = "&macr;";
            m[0x00B0] = "&deg;"; m[0x00B1] = "&plusmn;"; m[0x00B2] = "&sup2;"; m[0x00B3] = "&sup3;";
            m[0x00B4] = "&acute;"; m[0x00B5] = "&micro;"; m[0x00B6] = "&para;"; m[0x00B7] = "&middot;";
            m[0x00B8] = "&cedil;"; m[0x00B9] = "&sup1;"; m[0x00BA] = "&ordm;"; m[0x00BB] = "&raquo;";
            m[0x00BC] = "&frac14;"; m[0x00BD] = "&frac12;"; m[0x00BE] = "&frac34;"; m[0x00BF] = "&iquest;";
            m[0x00C0] = "&Agrave;"; m[0x00C1] = "&Aacute;"; m[0x00C2] = "&Acirc;"; m[0x00C3] = "&Atilde;";
            m[0x00C4] = "&Auml;"; m[0x00C5] = "&Aring;"; m[0x00C6] = "&AElig;"; m[0x00C7] = "&Ccedil;";
            m[0x00C8] = "&Egrave;"; m[0x00C9] = "&Eacute;"; m[0x00CA] = "&Ecirc;"; m[0x00CB] = "&Euml;";
            m[0x00CC] = "&Igrave;"; m[0x00CD] = "&Iacute;"; m[0x00CE] = "&Icirc;"; m[0x00CF] = "&Iuml;";
            m[0x00D0] = "&ETH;"; m[0x00D1] = "&Ntilde;"; m[0x00D2] = "&Ograve;"; m[0x00D3] = "&Oacute;";
            m[0x00D4] = "&Ocirc;"; m[0x00D5] = "&Otilde;"; m[0x00D6] = "&Ouml;"; m[0x00D7] = "&times;";
            m[0x00D8] = "&Oslash;"; m[0x00D9] = "&Ugrave;"; m[0x00DA] = "&Uacute;"; m[0x00DB] = "&Ucirc;";
            m[0x00DC] = "&Uuml;"; m[0x00DD] = "&Yacute;"; m[0x00DE] = "&THORN;"; m[0x00DF] = "&szlig;";
            m[0x00E0] = "&agrave;"; m[0x00E1] = "&aacute;"; m[0x00E2] = "&acirc;"; m[0x00E3] = "&atilde;";
            m[0x00E4] = "&auml;"; m[0x00E5] = "&aring;"; m[0x00E6] = "&aelig;"; m[0x00E7] = "&ccedil;";
            m[0x00E8] = "&egrave;"; m[0x00E9] = "&eacute;"; m[0x00EA] = "&ecirc;"; m[0x00EB] = "&euml;";
            m[0x00EC] = "&igrave;"; m[0x00ED] = "&iacute;"; m[0x00EE] = "&icirc;"; m[0x00EF] = "&iuml;";
            m[0x00F0] = "&eth;"; m[0x00F1] = "&ntilde;"; m[0x00F2] = "&ograve;"; m[0x00F3] = "&oacute;";
            m[0x00F4] = "&ocirc;"; m[0x00F5] = "&otilde;"; m[0x00F6] = "&ouml;"; m[0x00F7] = "&divide;";
            m[0x00F8] = "&oslash;"; m[0x00F9] = "&ugrave;"; m[0x00FA] = "&uacute;"; m[0x00FB] = "&ucirc;";
            m[0x00FC] = "&uuml;"; m[0x00FD] = "&yacute;"; m[0x00FE] = "&thorn;"; m[0x00FF] = "&yuml;";
            m[0x0152] = "&OElig;"; m[0x0153] = "&oelig;"; m[0x0160] = "&Scaron;"; m[0x0161] = "&scaron;";
            m[0x0178] = "&Yuml;"; m[0x0192] = "&fnof;"; m[0x02C6] = "&circ;"; m[0x02DC] = "&tilde;";
            m[0x2002] = "&ensp;"; m[0x2003] = "&emsp;"; m[0x2009] = "&thinsp;"; m[0x200C] = "&zwnj;";
            m[0x200D] = "&zwj;"; m[0x200E] = "&lrm;"; m[0x200F] = "&rlm;"; m[0x2013] = "&ndash;";
            m[0x2014] = "&mdash;"; m[0x2018] = "&lsquo;"; m[0x2019] = "&rsquo;"; m[0x201A] = "&sbquo;";
            m[0x201C] = "&ldquo;"; m[0x201D] = "&rdquo;"; m[0x201E] = "&bdquo;"; m[0x2020] = "&dagger;";
            m[0x2021] = "&Dagger;"; m[0x2022] = "&bull;"; m[0x2026] = "&hellip;"; m[0x2030] = "&permil;";
            m[0x2032] = "&prime;"; m[0x2033] = "&Prime;"; m[0x2039] = "&lsaquo;"; m[0x203A] = "&rsaquo;";
            m[0x203E] = "&oline;"; m[0x2044] = "&frasl;"; m[0x20AC] = "&euro;"; m[0x2111] = "&image;";
            m[0x2118] = "&weierp;"; m[0x211C] = "&real;"; m[0x2122] = "&trade;"; m[0x2135] = "&alefsym;";
            m[0x2190] = "&larr;"; m[0x2191] = "&uarr;"; m[0x2192] = "&rarr;"; m[0x2193] = "&darr;";
            m[0x2194] = "&harr;"; m[0x21B5] = "&crarr;"; m[0x21D0] = "&lArr;"; m[0x21D1] = "&uArr;";
            m[0x21D2] = "&rArr;"; m[0x21D3] = "&dArr;"; m[0x21D4] = "&hArr;"; m[0x2200] = "&forall;";
            m[0x2202] = "&part;"; m[0x2203] = "&exist;"; m[0x2205] = "&empty;"; m[0x2207] = "&nabla;";
            m[0x2208] = "&isin;"; m[0x2209] = "&notin;"; m[0x220B] = "&ni;"; m[0x220F] = "&prod;";
            m[0x2211] = "&sum;"; m[0x2212] = "&minus;"; m[0x2217] = "&lowast;"; m[0x221A] = "&radic;";
            m[0x221D] = "&prop;"; m[0x221E] = "&infin;"; m[0x2220] = "&ang;"; m[0x2227] = "&and;";
            m[0x2228] = "&or;"; m[0x2229] = "&cap;"; m[0x222A] = "&cup;"; m[0x222B] = "&int;";
            m[0x2234] = "&there4;"; m[0x223C] = "&sim;"; m[0x2245] = "&cong;"; m[0x2248] = "&asymp;";
            m[0x2260] = "&ne;"; m[0x2261] = "&equiv;"; m[0x2264] = "&le;"; m[0x2265] = "&ge;";
            m[0x2282] = "&sub;"; m[0x2283] = "&sup;"; m[0x2284] = "&nsub;"; m[0x2286] = "&sube;";
            m[0x2287] = "&supe;"; m[0x2295] = "&oplus;"; m[0x2297] = "&otimes;"; m[0x22A5] = "&perp;";
            m[0x22C5] = "&sdot;"; m[0x2308] = "&lceil;"; m[0x2309] = "&rceil;"; m[0x230A] = "&lfloor;";
            m[0x230B] = "&rfloor;"; m[0x2329] = "&lang;"; m[0x232A] = "&rang;"; m[0x25CA] = "&loz;";
            m[0x2660] = "&spades;"; m[0x2663] = "&clubs;"; m[0x2665] = "&hearts;"; m[0x2666] = "&diams;";
            _htmlEntities = m;
            return _htmlEntities;
        }

        public static FilterResult SanitizeFullSpecialChars(byte[] input, long flags, bool isUtf8, long budget)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            if (isUtf8 && !IsValidUtf8(input, 0, input.Length))
            {
                return FilterResult.FromBytes(new byte[0]);
            }
            bool noEncodeQuotes = (flags & FLAG_NO_ENCODE_QUOTES) != 0;
            Dictionary<int, string> ents = GetHtmlEntities();

            // Pre-calculate exact output byte length so OOM triggers before allocation
            long exact = 0;
            int idx = 0;
            while (idx < input.Length)
            {
                int cp;
                int step;
                byte b = input[idx];
                if (!isUtf8 || b < 0x80)
                {
                    cp = b;
                    step = 1;
                }
                else if (b < 0xE0)
                {
                    cp = ((b & 0x1F) << 6) | (input[idx + 1] & 0x3F);
                    step = 2;
                }
                else if (b < 0xF0)
                {
                    cp = ((b & 0x0F) << 12) | ((input[idx + 1] & 0x3F) << 6) | (input[idx + 2] & 0x3F);
                    step = 3;
                }
                else
                {
                    cp = ((b & 0x07) << 18) | ((input[idx + 1] & 0x3F) << 12) | ((input[idx + 2] & 0x3F) << 6) | (input[idx + 3] & 0x3F);
                    step = 4;
                }

                if (cp == '&') exact += 5;
                else if (cp == '<' || cp == '>') exact += 4;
                else if (cp == '"' && !noEncodeQuotes) exact += 6;
                else if (cp == '\'' && !noEncodeQuotes) exact += 6;
                else
                {
                    string rep;
                    if (ents.TryGetValue(cp, out rep)) exact += rep.Length;
                    else exact += step;
                }
                idx += step;
            }
            FilterResult oom = CheckBudget(exact + 1, budget);
            if (oom != null) return oom;

            byte[] outArr = new byte[(int)exact];
            int pos = 0;
            idx = 0;
            while (idx < input.Length)
            {
                int cp;
                int step;
                byte b = input[idx];
                if (!isUtf8 || b < 0x80)
                {
                    cp = b;
                    step = 1;
                }
                else if (b < 0xE0)
                {
                    cp = ((b & 0x1F) << 6) | (input[idx + 1] & 0x3F);
                    step = 2;
                }
                else if (b < 0xF0)
                {
                    cp = ((b & 0x0F) << 12) | ((input[idx + 1] & 0x3F) << 6) | (input[idx + 2] & 0x3F);
                    step = 3;
                }
                else
                {
                    cp = ((b & 0x07) << 18) | ((input[idx + 1] & 0x3F) << 12) | ((input[idx + 2] & 0x3F) << 6) | (input[idx + 3] & 0x3F);
                    step = 4;
                }

                string rep = null;
                if (cp == '&') rep = "&amp;";
                else if (cp == '<') rep = "&lt;";
                else if (cp == '>') rep = "&gt;";
                else if (cp == '"' && !noEncodeQuotes) rep = "&quot;";
                else if (cp == '\'' && !noEncodeQuotes) rep = "&#039;";
                else ents.TryGetValue(cp, out rep);

                if (rep != null)
                {
                    for (int k = 0; k < rep.Length; k++) outArr[pos++] = (byte)rep[k];
                }
                else
                {
                    for (int k = 0; k < step; k++) outArr[pos++] = input[idx + k];
                }
                idx += step;
            }
            return FilterResult.FromBytes(outArr);
        }

        public static FilterResult SanitizeEmail(byte[] input)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            List<byte> buf = new List<byte>(input.Length);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if ((IsAtext(b) && b != (byte)'/') || b == '.' || b == '@' || b == '[' || b == ']')
                {
                    buf.Add(b);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeUrl(byte[] input)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            List<byte> buf = new List<byte>(input.Length);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b >= 0x21 && b <= 0x7E)
                {
                    buf.Add(b);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeNumberInt(byte[] input)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            List<byte> buf = new List<byte>(input.Length);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if ((b >= '0' && b <= '9') || b == '+' || b == '-')
                {
                    buf.Add(b);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeNumberFloat(byte[] input, long flags)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            bool frac = (flags & FLAG_ALLOW_FRACTION) != 0;
            bool thou = (flags & FLAG_ALLOW_THOUSAND) != 0;
            bool sci = (flags & FLAG_ALLOW_SCIENTIFIC) != 0;
            List<byte> buf = new List<byte>(input.Length);
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if ((b >= '0' && b <= '9') || b == '+' || b == '-'
                    || (frac && b == '.')
                    || (thou && b == ',')
                    || (sci && (b == 'e' || b == 'E')))
                {
                    buf.Add(b);
                }
            }
            return FilterResult.FromBytes(buf.ToArray());
        }

        public static FilterResult SanitizeAddSlashes(byte[] input, long budget)
        {
            if (input == null || input.Length == 0) return FilterResult.FromBytes(new byte[0]);
            long exact = 0;
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b == '\'' || b == '"' || b == '\\' || b == 0) exact += 2;
                else exact += 1;
            }
            FilterResult oom = CheckBudget(exact + 1, budget);
            if (oom != null) return oom;

            byte[] outArr = new byte[(int)exact];
            int pos = 0;
            for (int i = 0; i < input.Length; i++)
            {
                byte b = input[i];
                if (b == '\'' || b == '"' || b == '\\')
                {
                    outArr[pos++] = (byte)'\\';
                    outArr[pos++] = b;
                }
                else if (b == 0)
                {
                    outArr[pos++] = (byte)'\\';
                    outArr[pos++] = (byte)'0';
                }
                else
                {
                    outArr[pos++] = b;
                }
            }
            return FilterResult.FromBytes(outArr);
        }
    }
}
'@
        if (-not ('AllPhp.FilterRuntime.PhpFilterOps' -as [type])) {
            Import-AllPhpCachedTypeBlock 'filter' $script:ALLPhpFilterCsCode
        }
