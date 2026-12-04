# Phase 3 Batch 3-8: ext/bcmath runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock with System.Numerics.BigInteger reference.

$script:ALLPhpBcMathCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Numerics;
using System.Text;

namespace AllPhp.BcMathRuntime
{
    public sealed class BcResult
    {
        public string Value;
        public int Scale;
        public string Quotient;
        public int QuotientScale;
        public string Remainder;
        public int RemainderScale;
        public int Compare;
        public string ErrorType;
        public string ErrorMessage;
    }

    public sealed class ParsedBcNum
    {
        public bool IsValid;
        public bool IsNeg;
        public bool IsZero;
        public int Scale;
        public BigInteger AbsInt; // value * 10^Scale >= 0
    }

    public static class PhpBcMathOps
    {
        public const int MAX_SCALE = 2147483647;
        // Guard against pathological allocations (e.g. pow('2', '1000000000000'))
        private const long MAX_RESULT_DIGITS = 50000000L;

        public const int ROUND_HALF_AWAY_FROM_ZERO = 0;
        public const int ROUND_HALF_TOWARDS_ZERO = 1;
        public const int ROUND_HALF_EVEN = 2;
        public const int ROUND_HALF_ODD = 3;
        public const int ROUND_TOWARDS_ZERO = 4;
        public const int ROUND_AWAY_FROM_ZERO = 5;
        public const int ROUND_NEGATIVE_INFINITY = 6;
        public const int ROUND_POSITIVE_INFINITY = 7;

        private static readonly BigInteger[] Pow10Cache = InitPow10Cache();

        private static BigInteger[] InitPow10Cache()
        {
            BigInteger[] arr = new BigInteger[33];
            arr[0] = BigInteger.One;
            for (int i = 1; i < arr.Length; i++)
            {
                arr[i] = arr[i - 1] * 10;
            }
            return arr;
        }

        private static BigInteger Pow10(int exp)
        {
            if (exp <= 0) return BigInteger.One;
            if (exp < Pow10Cache.Length) return Pow10Cache[exp];
            return BigInteger.Pow(10, exp);
        }

        public static bool IsZeroString(string s)
        {
            ParsedBcNum p = ParseNumber(s);
            return p.IsValid && p.IsZero;
        }

        public static ParsedBcNum ParseNumber(string raw)
        {
            ParsedBcNum res = new ParsedBcNum();
            if (raw == null)
            {
                res.IsValid = false;
                return res;
            }
            int len = raw.Length;
            if (len == 0)
            {
                res.IsValid = true;
                res.IsNeg = false;
                res.IsZero = true;
                res.Scale = 0;
                res.AbsInt = BigInteger.Zero;
                return res;
            }

            int pos = 0;
            bool neg = false;
            if (raw[0] == '+')
            {
                pos = 1;
            }
            else if (raw[0] == '-')
            {
                neg = true;
                pos = 1;
            }

            int dotPos = -1;
            int firstNonZeroInt = -1;
            int intCount = 0;
            int fracCount = 0;
            bool hasNonZeroFrac = false;

            for (int i = pos; i < len; i++)
            {
                char c = raw[i];
                if (c >= '0' && c <= '9')
                {
                    if (dotPos < 0)
                    {
                        intCount++;
                        if (c != '0' && firstNonZeroInt < 0) firstNonZeroInt = i;
                    }
                    else
                    {
                        fracCount++;
                        if (c != '0') hasNonZeroFrac = true;
                    }
                }
                else if (c == '.' && dotPos < 0)
                {
                    dotPos = i;
                }
                else
                {
                    res.IsValid = false;
                    return res;
                }
            }

            res.IsValid = true;
            res.Scale = fracCount;

            if (firstNonZeroInt < 0 && !hasNonZeroFrac)
            {
                res.IsNeg = false;
                res.IsZero = true;
                res.AbsInt = BigInteger.Zero;
                return res;
            }

            // Build compact digit string without leading zeros and without dot
            StringBuilder sb = new StringBuilder(intCount + fracCount);
            if (firstNonZeroInt >= 0)
            {
                int intEnd = (dotPos >= 0) ? dotPos : len;
                sb.Append(raw, firstNonZeroInt, intEnd - firstNonZeroInt);
                if (fracCount > 0)
                {
                    sb.Append(raw, dotPos + 1, fracCount);
                }
            }
            else
            {
                // Integer part is 0; find first non-zero in fraction
                int fracStart = dotPos + 1;
                int firstNzFrac = -1;
                for (int i = fracStart; i < len; i++)
                {
                    if (raw[i] != '0') { firstNzFrac = i; break; }
                }
                if (firstNzFrac >= 0)
                {
                    sb.Append(raw, firstNzFrac, len - firstNzFrac);
                }
            }

            if (sb.Length == 0)
            {
                res.IsNeg = false;
                res.IsZero = true;
                res.AbsInt = BigInteger.Zero;
                return res;
            }

            res.IsNeg = neg;
            res.IsZero = false;
            res.AbsInt = BigInteger.Parse(sb.ToString(), CultureInfo.InvariantCulture);
            return res;
        }

        private static string FormatAbsScaled(bool isNeg, BigInteger absScaled, int scale)
        {
            if (scale > MAX_RESULT_DIGITS)
            {
                return "0";
            }
            if (absScaled.IsZero)
            {
                if (scale <= 0) return "0";
                return "0." + new string('0', scale);
            }

            string digits = absScaled.ToString(CultureInfo.InvariantCulture);
            StringBuilder sb = new StringBuilder((isNeg ? 1 : 0) + Math.Max(digits.Length, scale + 1) + 2);
            if (isNeg) sb.Append('-');

            if (scale <= 0)
            {
                sb.Append(digits);
                return sb.ToString();
            }

            if (digits.Length <= scale)
            {
                sb.Append("0.");
                int pad = scale - digits.Length;
                if (pad > 0) sb.Append('0', pad);
                sb.Append(digits);
            }
            else
            {
                int intLen = digits.Length - scale;
                sb.Append(digits, 0, intLen);
                sb.Append('.');
                sb.Append(digits, intLen, scale);
            }
            return sb.ToString();
        }

        private static BcResult OkResult(string value, int scale)
        {
            BcResult r = new BcResult();
            r.Value = value;
            r.Scale = scale;
            return r;
        }

        private static BcResult ErrorResult(string errType, string errMsg)
        {
            BcResult r = new BcResult();
            r.ErrorType = errType;
            r.ErrorMessage = errMsg;
            return r;
        }

        private static BigInteger RescaleTruncate(BigInteger absVal, int fromScale, int toScale)
        {
            if (absVal.IsZero || fromScale == toScale) return absVal;
            if (toScale > fromScale)
            {
                return absVal * Pow10(toScale - fromScale);
            }
            return absVal / Pow10(fromScale - toScale);
        }

        private static void StripTrailingZerosToMinScale(ref BigInteger absVal, ref int scale, int minScale)
        {
            if (scale <= minScale) return;
            if (absVal.IsZero)
            {
                scale = minScale;
                return;
            }
            string s = absVal.ToString(CultureInfo.InvariantCulture);
            int idx = s.Length - 1;
            int maxTrim = scale - minScale;
            int trimmed = 0;
            while (trimmed < maxTrim && idx >= 0 && s[idx] == '0')
            {
                trimmed++;
                idx--;
            }
            if (trimmed > 0)
            {
                scale -= trimmed;
                absVal = BigInteger.Parse(s.Substring(0, s.Length - trimmed), CultureInfo.InvariantCulture);
            }
        }

        private static bool TryExtractIntegral(ParsedBcNum p, out BigInteger signedInt)
        {
            signedInt = BigInteger.Zero;
            if (p.IsZero)
            {
                return true;
            }
            if (p.Scale == 0)
            {
                signedInt = p.IsNeg ? -p.AbsInt : p.AbsInt;
                return true;
            }
            BigInteger rem;
            BigInteger q = BigInteger.DivRem(p.AbsInt, Pow10(p.Scale), out rem);
            if (!rem.IsZero) return false;
            signedInt = p.IsNeg ? -q : q;
            return true;
        }

        private static BigInteger AlignForCompare(ParsedBcNum p, int maxScale)
        {
            if (p.IsZero) return BigInteger.Zero;
            BigInteger scaled = (p.Scale < maxScale) ? (p.AbsInt * Pow10(maxScale - p.Scale)) : p.AbsInt;
            return p.IsNeg ? -scaled : scaled;
        }

        public static BcResult NormalizeForNumber(string raw, string funcName, int argNum, string argName)
        {
            ParsedBcNum p = ParseNumber(raw);
            if (!p.IsValid)
            {
                return ErrorResult("ValueError", funcName + "(): Argument #" + argNum + " ($" + argName + ") is not well-formed");
            }
            return OkResult(FormatAbsScaled(p.IsNeg, p.AbsInt, p.Scale), p.Scale);
        }

        public static BcResult Add(string s1, string s2, bool hasScale, int scale, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            int outScale = hasScale ? scale : Math.Max(p1.Scale, p2.Scale);
            int workScale = Math.Max(p1.Scale, p2.Scale);
            BigInteger a = AlignForCompare(p1, workScale);
            BigInteger b = AlignForCompare(p2, workScale);
            BigInteger sum = a + b;
            bool isNeg = sum.Sign < 0;
            BigInteger absSum = BigInteger.Abs(sum);
            BigInteger rescaled = RescaleTruncate(absSum, workScale, outScale);
            return OkResult(FormatAbsScaled(isNeg, rescaled, outScale), outScale);
        }

        public static BcResult Sub(string s1, string s2, bool hasScale, int scale, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            int outScale = hasScale ? scale : Math.Max(p1.Scale, p2.Scale);
            int workScale = Math.Max(p1.Scale, p2.Scale);
            BigInteger a = AlignForCompare(p1, workScale);
            BigInteger b = AlignForCompare(p2, workScale);
            BigInteger diff = a - b;
            bool isNeg = diff.Sign < 0;
            BigInteger absDiff = BigInteger.Abs(diff);
            BigInteger rescaled = RescaleTruncate(absDiff, workScale, outScale);
            return OkResult(FormatAbsScaled(isNeg, rescaled, outScale), outScale);
        }

        public static BcResult Mul(string s1, string s2, bool hasScale, int scale, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            long fullScaleL = (long)p1.Scale + (long)p2.Scale;
            if (fullScaleL > MAX_SCALE)
            {
                return ErrorResult("ValueError", errCtx + "(): Multiplication scale overflow");
            }
            int fullScale = (int)fullScaleL;
            int outScale = hasScale ? scale : fullScale;

            if (p1.IsZero || p2.IsZero)
            {
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
            }

            bool isNeg = (p1.IsNeg != p2.IsNeg);
            BigInteger prod = p1.AbsInt * p2.AbsInt;
            BigInteger rescaled = RescaleTruncate(prod, fullScale, outScale);
            return OkResult(FormatAbsScaled(isNeg, rescaled, outScale), outScale);
        }

        public static BcResult Div(string s1, string s2, bool hasScale, int scale, bool isNumberAuto, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }
            if (p2.IsZero)
            {
                return ErrorResult("DivisionByZeroError", "Division by zero");
            }

            int workScale;
            if (isNumberAuto)
            {
                long ws = (long)p1.Scale + 10L;
                workScale = (ws > MAX_SCALE) ? MAX_SCALE : (int)ws;
            }
            else
            {
                workScale = scale;
            }

            if (p1.IsZero)
            {
                int zScale = isNumberAuto ? p1.Scale : workScale;
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, zScale), zScale);
            }

            // Compute trunc( (p1.AbsInt / 10^p1.Scale) / (p2.AbsInt / 10^p2.Scale) * 10^workScale )
            // = trunc( p1.AbsInt * 10^(workScale + p2.Scale - p1.Scale) / p2.AbsInt )
            long shift = (long)workScale + (long)p2.Scale - (long)p1.Scale;
            BigInteger num = p1.AbsInt;
            BigInteger den = p2.AbsInt;
            if (shift >= 0)
            {
                if (shift > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Result scale is too large");
                }
                num = num * Pow10((int)shift);
            }
            else
            {
                long negShift = -shift;
                if (negShift > MAX_RESULT_DIGITS)
                {
                    return OkResult(FormatAbsScaled(false, BigInteger.Zero, isNumberAuto ? p1.Scale : workScale), isNumberAuto ? p1.Scale : workScale);
                }
                den = den * Pow10((int)negShift);
            }

            BigInteger q = num / den;
            bool isNeg = (p1.IsNeg != p2.IsNeg) && !q.IsZero;
            int outScale = workScale;
            if (isNumberAuto)
            {
                StripTrailingZerosToMinScale(ref q, ref outScale, p1.Scale);
            }
            return OkResult(FormatAbsScaled(isNeg, q, outScale), outScale);
        }

        public static BcResult Mod(string s1, string s2, bool hasScale, int scale, bool isNumberAuto, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }
            if (p2.IsZero)
            {
                return ErrorResult("DivisionByZeroError", "Modulo by zero");
            }

            int outScale = hasScale ? scale : (isNumberAuto ? Math.Max(p1.Scale, p2.Scale) : scale);
            if (p1.IsZero)
            {
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
            }

            int modScale = Math.Max(p1.Scale, p2.Scale);
            BigInteger aAbs = (p1.Scale < modScale) ? (p1.AbsInt * Pow10(modScale - p1.Scale)) : p1.AbsInt;
            BigInteger bAbs = (p2.Scale < modScale) ? (p2.AbsInt * Pow10(modScale - p2.Scale)) : p2.AbsInt;
            BigInteger remAbs = aAbs % bAbs;
            BigInteger remOut = RescaleTruncate(remAbs, modScale, outScale);
            bool isNeg = p1.IsNeg && !remOut.IsZero;
            return OkResult(FormatAbsScaled(isNeg, remOut, outScale), outScale);
        }

        public static BcResult DivMod(string s1, string s2, bool hasScale, int scale, bool isNumberAuto, string errCtx, string arg1Name, string arg2Name, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed");
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }
            if (p2.IsZero)
            {
                return ErrorResult("DivisionByZeroError", "Division by zero");
            }

            int remScale = hasScale ? scale : (isNumberAuto ? Math.Max(p1.Scale, p2.Scale) : scale);
            int workScale = Math.Max(p1.Scale, p2.Scale);
            BigInteger aAbs = (p1.Scale < workScale) ? (p1.AbsInt * Pow10(workScale - p1.Scale)) : p1.AbsInt;
            BigInteger bAbs = (p2.Scale < workScale) ? (p2.AbsInt * Pow10(workScale - p2.Scale)) : p2.AbsInt;

            BigInteger remAbs;
            BigInteger quotAbs = BigInteger.DivRem(aAbs, bAbs, out remAbs);

            bool qNeg = (p1.IsNeg != p2.IsNeg) && !quotAbs.IsZero;
            bool rNeg = p1.IsNeg && !remAbs.IsZero;

            BigInteger remOut = RescaleTruncate(remAbs, workScale, remScale);
            if (remOut.IsZero) rNeg = false;

            BcResult res = new BcResult();
            res.Quotient = FormatAbsScaled(qNeg, quotAbs, 0);
            res.QuotientScale = 0;
            res.Remainder = FormatAbsScaled(rNeg, remOut, remScale);
            res.RemainderScale = remScale;
            return res;
        }

        public static BcResult Pow(string s1, string s2, bool hasScale, int scale, bool isNumberAuto, bool isOperator, string errCtx, string arg1Name, string arg2Name, string badStrMsg1, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg1) ? badStrMsg1 : (errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed"));
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            BigInteger expBig;
            if (!TryExtractIntegral(p2, out expBig))
            {
                if (isOperator)
                {
                    return ErrorResult("ValueError", "exponent cannot have a fractional part");
                }
                if (errCtx == "BcMath\\Number::pow")
                {
                    return ErrorResult("ValueError", "BcMath\\Number::pow(): Argument #1 ($exponent) exponent cannot have a fractional part");
                }
                return ErrorResult("ValueError", errCtx + "(): Argument #2 ($" + arg2Name + ") cannot have a fractional part");
            }

            if (expBig > (BigInteger)MAX_SCALE || expBig < (BigInteger)(-MAX_SCALE))
            {
                if (isOperator)
                {
                    return ErrorResult("ValueError", "exponent is too large");
                }
                int expArg = (errCtx == "BcMath\\Number::pow") ? 1 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + expArg + " ($" + arg2Name + ") is too large");
            }

            int exp = (int)expBig;
            if (exp < 0 && p1.IsZero)
            {
                return ErrorResult("DivisionByZeroError", "Negative power of zero");
            }

            if (exp == 0)
            {
                int oneScale = hasScale ? scale : 0;
                return OkResult(FormatAbsScaled(false, BigInteger.One * Pow10(oneScale), oneScale), oneScale);
            }

            int absExp = (exp < 0) ? -exp : exp;
            if (p1.IsZero)
            {
                int outScaleZ;
                if (hasScale) outScaleZ = scale;
                else
                {
                    long zs = (long)p1.Scale * (long)absExp;
                    if (zs > MAX_SCALE) return ErrorResult("ValueError", "Power scale is too large");
                    outScaleZ = (int)zs;
                }
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScaleZ), outScaleZ);
            }

            if (p1.AbsInt == BigInteger.One && p1.Scale == 0)
            {
                bool resNeg1 = p1.IsNeg && ((absExp & 1) != 0);
                int outScale1 = hasScale ? scale : 0;
                return OkResult(FormatAbsScaled(resNeg1, Pow10(outScale1), outScale1), outScale1);
            }

            if (exp > 0)
            {
                long rawScaleL = (long)p1.Scale * (long)exp;
                if (rawScaleL > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Power result is too large");
                }
                // Approximate bit length of p1.AbsInt^exp to guard memory
                double approxDigits = ((double)p1.AbsInt.ToString(CultureInfo.InvariantCulture).Length) * (double)exp;
                if (approxDigits > (double)MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Power result is too large");
                }

                int rawScale = (int)rawScaleL;
                int outScale = hasScale ? scale : rawScale;
                BigInteger powAbs = BigInteger.Pow(p1.AbsInt, exp);
                bool resNeg = p1.IsNeg && ((exp & 1) != 0);
                if (!hasScale)
                {
                    return OkResult(FormatAbsScaled(resNeg, powAbs, rawScale), rawScale);
                }
                // PHP bcpow truncates to min(rawScale, outScale) or pads zeros up to outScale
                BigInteger rescaled = RescaleTruncate(powAbs, rawScale, outScale);
                return OkResult(FormatAbsScaled(resNeg, rescaled, outScale), outScale);
            }
            else
            {
                // exp < 0: 1 / (p1 ^ absExp)
                int workScale;
                if (isNumberAuto)
                {
                    long ws = (long)p1.Scale + 10L;
                    workScale = (ws > MAX_SCALE) ? MAX_SCALE : (int)ws;
                }
                else
                {
                    workScale = scale;
                }

                // Estimate numerator/denominator size: p1 = p1.AbsInt / 10^p1.Scale
                // 1 / (p1^absExp) = 10^(p1.Scale * absExp) / p1.AbsInt^absExp
                // With workScale: floor( 10^(workScale + p1.Scale * absExp) / p1.AbsInt^absExp )
                // Note: if |p1| > 1 and digits grow beyond workScale, result is 0 quickly!
                long denScaleL = (long)p1.Scale * (long)absExp;
                if (denScaleL > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Power scale is too large");
                }
                double approxDenDigits = ((double)p1.AbsInt.ToString(CultureInfo.InvariantCulture).Length) * (double)absExp;
                if (approxDenDigits > (double)MAX_RESULT_DIGITS)
                {
                    // If |p1| > 1 and approx integral part growth exceeds workScale, quotient is 0!
                    // Specifically |p1| >= 2 => |p1|^absExp >= 2^absExp >> 10^workScale when absExp > 4 * workScale
                    if (p1.AbsInt > Pow10(p1.Scale))
                    {
                        int outZ = isNumberAuto ? p1.Scale : workScale;
                        return OkResult(FormatAbsScaled(false, BigInteger.Zero, outZ), outZ);
                    }
                    return ErrorResult("ValueError", "Power result is too large");
                }

                BigInteger den = BigInteger.Pow(p1.AbsInt, absExp);
                long numExp = (long)workScale + denScaleL;
                if (numExp > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Power result is too large");
                }
                BigInteger num = Pow10((int)numExp);
                BigInteger q = num / den;
                bool isNeg = p1.IsNeg && ((absExp & 1) != 0) && !q.IsZero;
                int outScale = workScale;
                if (isNumberAuto)
                {
                    StripTrailingZerosToMinScale(ref q, ref outScale, p1.Scale);
                }
                return OkResult(FormatAbsScaled(isNeg, q, outScale), outScale);
            }
        }

        public static BcResult PowMod(string s1, string s2, string s3, bool hasScale, int scale, string errCtx, string arg1Name, string arg2Name, string arg3Name)
        {
            bool isMethod = (errCtx.IndexOf("::", StringComparison.Ordinal) >= 0);
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed");
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                int expArgW = isMethod ? 1 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + expArgW + " ($" + arg2Name + ") is not well-formed");
            }
            ParsedBcNum p3 = ParseNumber(s3);
            if (!p3.IsValid)
            {
                int modArgW = isMethod ? 2 : 3;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + modArgW + " ($" + arg3Name + ") is not well-formed");
            }
            if (scale < 0)
            {
                int scaleArg = isMethod ? 3 : 4;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            BigInteger baseInt;
            if (!TryExtractIntegral(p1, out baseInt))
            {
                if (!isMethod)
                {
                    return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") cannot have a fractional part");
                }
                return ErrorResult("ValueError", "Base number cannot have a fractional part");
            }
            BigInteger expInt;
            if (!TryExtractIntegral(p2, out expInt))
            {
                int expArgF = isMethod ? 1 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + expArgF + " ($" + arg2Name + ") cannot have a fractional part");
            }
            if (expInt.Sign < 0)
            {
                int expArg = isMethod ? 1 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + expArg + " ($" + arg2Name + ") must be greater than or equal to 0");
            }
            BigInteger modInt;
            if (!TryExtractIntegral(p3, out modInt))
            {
                int modArgF = isMethod ? 2 : 3;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + modArgF + " ($" + arg3Name + ") cannot have a fractional part");
            }
            if (modInt.IsZero)
            {
                return ErrorResult("DivisionByZeroError", "Modulo by zero");
            }

            int outScale = hasScale ? scale : 0;
            BigInteger absMod = BigInteger.Abs(modInt);
            if (absMod == BigInteger.One)
            {
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
            }

            bool baseWasNeg = baseInt.Sign < 0;
            BigInteger absBase = BigInteger.Abs(baseInt);
            BigInteger r = BigInteger.ModPow(absBase, expInt, absMod);
            bool resNeg = baseWasNeg && !expInt.IsEven && !r.IsZero;

            BigInteger scaled = r * Pow10(outScale);
            return OkResult(FormatAbsScaled(resNeg, scaled, outScale), outScale);
        }

        private static BigInteger IntegerSqrt(BigInteger n)
        {
            if (n.IsZero) return BigInteger.Zero;
            if (n < 4) return BigInteger.One;

            byte[] bytes = n.ToByteArray();
            int byteLen = bytes.Length;
            int topByte = bytes[byteLen - 1] & 0xFF;
            int topBits = 0;
            while (topByte > 0) { topBits++; topByte >>= 1; }
            int bitLen = (byteLen - 1) * 8 + topBits;
            int shift = (bitLen + 1) >> 1;

            BigInteger x = BigInteger.One << shift;
            while (true)
            {
                BigInteger y = (x + (n / x)) >> 1;
                if (y >= x) return x;
                x = y;
            }
        }

        public static BcResult Sqrt(string s1, bool hasScale, int scale, bool isNumberAuto, string errCtx, string arg1Name)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed");
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num") ? 2 : 1;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }
            if (p1.IsNeg && !p1.IsZero)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") must be greater than or equal to 0");
            }

            int workScale;
            if (isNumberAuto)
            {
                long ws = (long)p1.Scale + 10L;
                workScale = (ws > MAX_SCALE) ? MAX_SCALE : (int)ws;
            }
            else
            {
                workScale = scale;
            }

            if (p1.IsZero)
            {
                int zScale = isNumberAuto ? p1.Scale : workScale;
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, zScale), zScale);
            }

            // floor(sqrt(p1 * 10^(2*workScale)))
            long shift = 2L * (long)workScale - (long)p1.Scale;
            BigInteger radicand;
            if (shift >= 0)
            {
                if (shift > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Sqrt scale is too large");
                }
                radicand = p1.AbsInt * Pow10((int)shift);
            }
            else
            {
                long negShift = -shift;
                if (negShift > MAX_RESULT_DIGITS)
                {
                    radicand = BigInteger.Zero;
                }
                else
                {
                    radicand = p1.AbsInt / Pow10((int)negShift);
                }
            }

            BigInteger root = IntegerSqrt(radicand);
            int outScale = workScale;
            if (isNumberAuto)
            {
                StripTrailingZerosToMinScale(ref root, ref outScale, p1.Scale);
            }
            return OkResult(FormatAbsScaled(false, root, outScale), outScale);
        }

        public static BcResult Comp(string s1, string s2, bool hasScale, int scale, string errCtx, string arg1Name, string arg2Name, string badStrMsg2)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($" + arg1Name + ") is not well-formed");
            }
            ParsedBcNum p2 = ParseNumber(s2);
            if (!p2.IsValid)
            {
                return ErrorResult("ValueError", !string.IsNullOrEmpty(badStrMsg2) ? badStrMsg2 : (errCtx + "(): Argument #2 ($" + arg2Name + ") is not well-formed"));
            }
            if (scale < 0)
            {
                int scaleArg = (arg1Name == "num1") ? 3 : 2;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + scaleArg + " ($scale) must be between 0 and 2147483647");
            }

            int cmp;
            if (!hasScale)
            {
                int maxScale = Math.Max(p1.Scale, p2.Scale);
                BigInteger a = AlignForCompare(p1, maxScale);
                BigInteger b = AlignForCompare(p2, maxScale);
                cmp = a.CompareTo(b);
            }
            else
            {
                // Truncate both operands to `scale` before comparing (bc_is_zero_for_scale_clamp parity)
                BigInteger aAbs = RescaleTruncate(p1.AbsInt, p1.Scale, scale);
                BigInteger bAbs = RescaleTruncate(p2.AbsInt, p2.Scale, scale);
                BigInteger a = (p1.IsNeg && !aAbs.IsZero) ? -aAbs : aAbs;
                BigInteger b = (p2.IsNeg && !bAbs.IsZero) ? -bAbs : bAbs;
                cmp = a.CompareTo(b);
            }

            BcResult res = new BcResult();
            res.Compare = (cmp < 0) ? -1 : ((cmp > 0) ? 1 : 0);
            return res;
        }

        public static BcResult Floor(string s1, string errCtx)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($num) is not well-formed");
            }
            if (p1.IsZero) return OkResult("0", 0);
            if (p1.Scale == 0)
            {
                return OkResult(FormatAbsScaled(p1.IsNeg, p1.AbsInt, 0), 0);
            }
            BigInteger rem;
            BigInteger intAbs = BigInteger.DivRem(p1.AbsInt, Pow10(p1.Scale), out rem);
            if (!p1.IsNeg)
            {
                return OkResult(FormatAbsScaled(false, intAbs, 0), 0);
            }
            if (!rem.IsZero)
            {
                intAbs += BigInteger.One;
            }
            return OkResult(FormatAbsScaled(!intAbs.IsZero, intAbs, 0), 0);
        }

        public static BcResult Ceil(string s1, string errCtx)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($num) is not well-formed");
            }
            if (p1.IsZero) return OkResult("0", 0);
            if (p1.Scale == 0)
            {
                return OkResult(FormatAbsScaled(p1.IsNeg, p1.AbsInt, 0), 0);
            }
            BigInteger rem;
            BigInteger intAbs = BigInteger.DivRem(p1.AbsInt, Pow10(p1.Scale), out rem);
            if (!p1.IsNeg)
            {
                if (!rem.IsZero) intAbs += BigInteger.One;
                return OkResult(FormatAbsScaled(false, intAbs, 0), 0);
            }
            return OkResult(FormatAbsScaled(!intAbs.IsZero, intAbs, 0), 0);
        }

        public static BcResult Round(string s1, long precision, int mode, string errCtx)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid)
            {
                return ErrorResult("ValueError", errCtx + "(): Argument #1 ($num) is not well-formed");
            }
            if (precision > MAX_SCALE)
            {
                int precArg = (errCtx == "bcround") ? 2 : 1;
                return ErrorResult("ValueError", errCtx + "(): Argument #" + precArg + " ($precision) must be between -9223372036854775808 and 2147483647");
            }

            int outScale = (precision > 0) ? (int)precision : 0;
            if (p1.IsZero)
            {
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
            }

            // Rounding unit is 10^(-precision) = 10^(p1.Scale - precision) in p1's internal scaled integer
            long dropDigitsL = (long)p1.Scale - precision;
            if (dropDigitsL <= 0)
            {
                // No rounding needed; pad zeros up to outScale
                int pad = (int)(-dropDigitsL);
                BigInteger val = p1.AbsInt * Pow10(pad);
                return OkResult(FormatAbsScaled(p1.IsNeg, val, outScale), outScale);
            }

            // All digits will be dropped beyond current magnitude -> check quickly if dropDigitsL exceeds digit count + 2
            string sDigits = p1.AbsInt.ToString(CultureInfo.InvariantCulture);
            if (dropDigitsL > (long)sDigits.Length + 1L)
            {
                // Strict magnitude is < 0.1 of rounding unit (so cannot be >= 0.5)
                // Only Towards/AwayFromZero/NegInf/PosInf can produce 1 unit if negative precision
                bool roundUpTiny = false;
                switch (mode)
                {
                    case ROUND_AWAY_FROM_ZERO: roundUpTiny = true; break;
                    case ROUND_NEGATIVE_INFINITY: roundUpTiny = p1.IsNeg; break;
                    case ROUND_POSITIVE_INFINITY: roundUpTiny = !p1.IsNeg; break;
                }
                if (!roundUpTiny)
                {
                    return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
                }
                if (precision >= 0)
                {
                    return OkResult(FormatAbsScaled(p1.IsNeg, BigInteger.One, outScale), outScale);
                }
                // precision < 0 -> 10^(-precision)
                long pNeg = -precision;
                if (pNeg > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Round result is too large");
                }
                return OkResult(FormatAbsScaled(p1.IsNeg, Pow10((int)pNeg), 0), 0);
            }

            int dropDigits = (int)dropDigitsL;
            BigInteger div = Pow10(dropDigits);
            BigInteger rem;
            BigInteger q = BigInteger.DivRem(p1.AbsInt, div, out rem);

            if (!rem.IsZero)
            {
                BigInteger rem2 = rem * 2;
                int halfCmp = rem2.CompareTo(div); // <0 less than half, 0 exact half, >0 more than half
                bool roundUp = false;
                switch (mode)
                {
                    case ROUND_HALF_AWAY_FROM_ZERO:
                        roundUp = (halfCmp >= 0);
                        break;
                    case ROUND_HALF_TOWARDS_ZERO:
                        roundUp = (halfCmp > 0);
                        break;
                    case ROUND_HALF_EVEN:
                        roundUp = (halfCmp > 0) || (halfCmp == 0 && !q.IsEven);
                        break;
                    case ROUND_HALF_ODD:
                        roundUp = (halfCmp > 0) || (halfCmp == 0 && q.IsEven);
                        break;
                    case ROUND_TOWARDS_ZERO:
                        roundUp = false;
                        break;
                    case ROUND_AWAY_FROM_ZERO:
                        roundUp = true;
                        break;
                    case ROUND_NEGATIVE_INFINITY:
                        roundUp = p1.IsNeg;
                        break;
                    case ROUND_POSITIVE_INFINITY:
                        roundUp = !p1.IsNeg;
                        break;
                }
                if (roundUp) q += BigInteger.One;
            }

            if (q.IsZero)
            {
                return OkResult(FormatAbsScaled(false, BigInteger.Zero, outScale), outScale);
            }

            if (precision >= 0)
            {
                return OkResult(FormatAbsScaled(p1.IsNeg, q, outScale), outScale);
            }
            else
            {
                long mulZero = -precision;
                if (mulZero > MAX_RESULT_DIGITS)
                {
                    return ErrorResult("ValueError", "Round result is too large");
                }
                BigInteger finalInt = q * Pow10((int)mulZero);
                return OkResult(FormatAbsScaled(p1.IsNeg, finalInt, 0), 0);
            }
        }

        public static BcResult Negate(string s1)
        {
            ParsedBcNum p1 = ParseNumber(s1);
            if (!p1.IsValid) return ErrorResult("ValueError", "Invalid number");
            if (p1.IsZero) return OkResult(FormatAbsScaled(false, BigInteger.Zero, p1.Scale), p1.Scale);
            return OkResult(FormatAbsScaled(!p1.IsNeg, p1.AbsInt, p1.Scale), p1.Scale);
        }
    }
}
'@

        if (-not ('AllPhp.BcMathRuntime.PhpBcMathOps' -as [type])) {
            $bcAsmRefs = New-Object System.Collections.Generic.List[string]
            $biAsmLoc = [System.Numerics.BigInteger].Assembly.Location
            if (-not [string]::IsNullOrEmpty($biAsmLoc)) { [void]$bcAsmRefs.Add($biAsmLoc) }
            if ($PSVersionTable.PSEdition -eq 'Core') {
                $objAsmLoc = [object].Assembly.Location
                if (-not [string]::IsNullOrEmpty($objAsmLoc)) { [void]$bcAsmRefs.Add($objAsmLoc) }
            }
            Import-AllPhpCachedTypeBlock 'bcmath' $script:ALLPhpBcMathCsCode $bcAsmRefs.ToArray()
        }
