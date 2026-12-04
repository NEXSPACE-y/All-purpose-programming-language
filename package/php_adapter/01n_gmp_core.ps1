# Phase 3 Batch 3-15: ext/gmp C# 5.0 runtime core (BigInteger backend)
# Compatible with both Windows PowerShell 5.1 (.NET Framework 4.8) and pwsh 7.7 (.NET 8).

$script:ALLPhpGmpCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace AllPhp.GmpRuntime
{
    public static class GmpConstants
    {
        public const int ROUND_ZERO = 0;
        public const int ROUND_PLUSINF = 1;
        public const int ROUND_MINUSINF = 2;

        public const int MSW_FIRST = 1;
        public const int LSW_FIRST = 2;
        public const int LITTLE_ENDIAN = 4;
        public const int BIG_ENDIAN = 8;
        public const int NATIVE_ENDIAN = 16;

        public const string MPIR_VERSION = "3.0.0";
        public const string GMP_VERSION = "6.0.0";
    }

    public sealed class PhpGmpValue
    {
        public BigInteger Value;

        public PhpGmpValue(BigInteger val)
        {
            this.Value = val;
        }

        public PhpGmpValue Clone()
        {
            return new PhpGmpValue(this.Value);
        }
    }

    public sealed class GmpOpResult
    {
        public bool Success;
        public string ErrorType;
        public string ErrorMessage;
        public BigInteger IntResult;
        public BigInteger SecondResult;
        public BigInteger ThirdResult;
        public bool BoolResult;
        public long LongResult;
        public string StrResult;
        public byte[] BytesResult;
    }

    public static class PhpGmpOps
    {
        private static readonly object PrngLock = new object();
        private static ulong _rngS0 = 0x9E3779B97F4A7C15UL;
        private static ulong _rngS1 = 0xBF58476D1CE4E5B9UL;
        private static ulong _rngS2 = 0x94D049BB133111EBUL;
        private static ulong _rngS3 = 0x517CC1B727220A95UL;
        private static bool _rngSeeded = false;

        private static readonly BigInteger Mask63 = new BigInteger(0x7FFFFFFFFFFFFFFFUL);
        private static readonly BigInteger AbsInt64Min = new BigInteger(0x8000000000000000UL);

        private static bool IsAsciiWhitespace(char ch)
        {
            return ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\v' || ch == '\f';
        }

        private static int DigitValue(char ch, int baseVal)
        {
            if (baseVal <= 36)
            {
                if (ch >= '0' && ch <= '9') return ch - '0';
                if (ch >= 'a' && ch <= 'z') return (ch - 'a') + 10;
                if (ch >= 'A' && ch <= 'Z') return (ch - 'A') + 10;
                return -1;
            }
            else
            {
                if (ch >= '0' && ch <= '9') return ch - '0';
                if (ch >= 'A' && ch <= 'Z') return (ch - 'A') + 10;
                if (ch >= 'a' && ch <= 'z') return (ch - 'a') + 36;
                return -1;
            }
        }

        public static bool TryParseString(string raw, int baseVal, out BigInteger result)
        {
            result = BigInteger.Zero;
            if (raw == null) return false;
            if (baseVal != 0 && (baseVal < 2 || baseVal > 62)) return false;

            int start = 0;
            int end = raw.Length - 1;
            while (start <= end && IsAsciiWhitespace(raw[start])) start++;
            while (end >= start && IsAsciiWhitespace(raw[end])) end--;
            if (start > end) return false;

            bool neg = false;
            char first = raw[start];
            if (first == '-')
            {
                neg = true;
                start++;
            }
            else if (first == '+')
            {
                return false;
            }
            if (start > end) return false;

            int effectiveBase = baseVal;
            int len = end - start + 1;

            if (effectiveBase == 0)
            {
                if (raw[start] == '0')
                {
                    if (len == 1)
                    {
                        result = BigInteger.Zero;
                        return true;
                    }
                    char p1 = raw[start + 1];
                    if (p1 == 'x' || p1 == 'X')
                    {
                        effectiveBase = 16;
                        start += 2;
                    }
                    else if (p1 == 'b' || p1 == 'B')
                    {
                        effectiveBase = 2;
                        start += 2;
                    }
                    else if (p1 == 'o' || p1 == 'O')
                    {
                        effectiveBase = 8;
                        start += 2;
                    }
                    else
                    {
                        effectiveBase = 8;
                    }
                }
                else
                {
                    effectiveBase = 10;
                }
            }
            else
            {
                if (effectiveBase == 16 && len >= 2 && raw[start] == '0' && (raw[start + 1] == 'x' || raw[start + 1] == 'X'))
                {
                    start += 2;
                }
                else if (effectiveBase == 2 && len >= 2 && raw[start] == '0' && (raw[start + 1] == 'b' || raw[start + 1] == 'B'))
                {
                    start += 2;
                }
                else if (effectiveBase == 8 && len >= 2 && raw[start] == '0' && (raw[start + 1] == 'o' || raw[start + 1] == 'O'))
                {
                    start += 2;
                }
            }

            if (start > end) return false;

            // Fast decimal path for base 10 using chunking
            if (effectiveBase == 10)
            {
                int digitsCount = end - start + 1;
                bool hasWhitespace10 = false;
                for (int i = start; i <= end; i++)
                {
                    if (raw[i] < '0' || raw[i] > '9')
                    {
                        if (IsAsciiWhitespace(raw[i])) { hasWhitespace10 = true; break; }
                        return false;
                    }
                }
                if (!hasWhitespace10)
                {
                    BigInteger acc = BigInteger.Zero;
                    int pos = start;
                    while (pos <= end)
                    {
                        int chunk = Math.Min(18, end - pos + 1);
                        ulong val = 0;
                        ulong pow10 = 1;
                        for (int k = 0; k < chunk; k++)
                        {
                            val = val * 10UL + (ulong)(raw[pos + k] - '0');
                            pow10 *= 10UL;
                        }
                        acc = acc * new BigInteger(pow10) + new BigInteger(val);
                        pos += chunk;
                    }
                    result = neg ? BigInteger.Negate(acc) : acc;
                    return digitsCount > 0;
                }
            }

            BigInteger bi = BigInteger.Zero;
            ulong chunkVal = 0;
            ulong chunkPow = 1;
            ulong limit = ulong.MaxValue / (ulong)effectiveBase;
            bool hasDigit = false;
            for (int i = start; i <= end; i++)
            {
                char ch = raw[i];
                if (IsAsciiWhitespace(ch)) continue;
                int dv = DigitValue(ch, effectiveBase);
                if (dv < 0 || dv >= effectiveBase) return false;
                hasDigit = true;
                if (chunkPow > limit)
                {
                    bi = bi * new BigInteger(chunkPow) + new BigInteger(chunkVal);
                    chunkVal = (ulong)dv;
                    chunkPow = (ulong)effectiveBase;
                }
                else
                {
                    chunkVal = chunkVal * (ulong)effectiveBase + (ulong)dv;
                    chunkPow *= (ulong)effectiveBase;
                }
            }
            if (!hasDigit) return false;
            if (chunkPow > 1)
            {
                bi = bi * new BigInteger(chunkPow) + new BigInteger(chunkVal);
            }
            result = neg ? BigInteger.Negate(bi) : bi;
            return true;
        }

        public static string ToBaseString(BigInteger val, int baseVal)
        {
            if (val.IsZero) return "0";
            bool neg = val.Sign < 0;
            BigInteger absV = neg ? BigInteger.Negate(val) : val;
            bool upperNegBase = false;
            int b = baseVal;
            if (b < 0)
            {
                upperNegBase = true;
                b = -b;
            }
            if (b == 10)
            {
                string sDec = absV.ToString(CultureInfo.InvariantCulture);
                return neg ? ("-" + sDec) : sDec;
            }

            string alphabet;
            if (b <= 36)
            {
                alphabet = upperNegBase ? "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" : "0123456789abcdefghijklmnopqrstuvwxyz";
            }
            else
            {
                alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
            }

            // Compute largest power of b fitting in ulong for fast base conversion
            ulong chunkBase = (ulong)b;
            int chunkDigits = 1;
            ulong maxPre = ulong.MaxValue / (ulong)b;
            while (chunkBase <= maxPre)
            {
                chunkBase *= (ulong)b;
                chunkDigits++;
            }

            List<char> chars = new List<char>(64);
            BigInteger cb = new BigInteger(chunkBase);
            BigInteger rem;
            while (!absV.IsZero)
            {
                absV = BigInteger.DivRem(absV, cb, out rem);
                ulong rv = (ulong)rem;
                if (!absV.IsZero)
                {
                    for (int i = 0; i < chunkDigits; i++)
                    {
                        chars.Add(alphabet[(int)(rv % (ulong)b)]);
                        rv /= (ulong)b;
                    }
                }
                else
                {
                    while (rv > 0)
                    {
                        chars.Add(alphabet[(int)(rv % (ulong)b)]);
                        rv /= (ulong)b;
                    }
                }
            }
            if (chars.Count == 0) chars.Add('0');
            if (neg) chars.Add('-');
            chars.Reverse();
            return new string(chars.ToArray());
        }

        public static long ToInt64(BigInteger v)
        {
            if (v.IsZero) return 0L;
            BigInteger absV = BigInteger.Abs(v);
            if (v.Sign < 0 && absV == AbsInt64Min) return long.MinValue;
            ulong low63 = (ulong)(absV & Mask63);
            long res = (long)low63;
            return v.Sign < 0 ? -res : res;
        }

        public static double ToDouble(BigInteger v)
        {
            return (double)v;
        }

        public static BigInteger Add(BigInteger a, BigInteger b) { return BigInteger.Add(a, b); }
        public static BigInteger Sub(BigInteger a, BigInteger b) { return BigInteger.Subtract(a, b); }
        public static BigInteger Mul(BigInteger a, BigInteger b) { return BigInteger.Multiply(a, b); }
        public static BigInteger Neg(BigInteger a) { return BigInteger.Negate(a); }
        public static BigInteger Abs(BigInteger a) { return BigInteger.Abs(a); }
        public static int Sign(BigInteger a) { return a.Sign; }
        public static int Cmp(BigInteger a, BigInteger b) { return BigInteger.Compare(a, b); }

        public static GmpOpResult DivQR(BigInteger a, BigInteger b, int roundMode, string fnName)
        {
            GmpOpResult res = new GmpOpResult();
            if (b.IsZero)
            {
                res.Success = false;
                res.ErrorType = "DivisionByZeroError";
                res.ErrorMessage = string.IsNullOrEmpty(fnName) ? "Division by zero" : (fnName + "(): Argument #2 ($num2) Division by zero");
                return res;
            }
            if (roundMode != GmpConstants.ROUND_ZERO && roundMode != GmpConstants.ROUND_PLUSINF && roundMode != GmpConstants.ROUND_MINUSINF)
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = fnName + "(): Argument #3 ($rounding_mode) must be one of GMP_ROUND_ZERO, GMP_ROUND_PLUSINF, or GMP_ROUND_MINUSINF";
                return res;
            }
            BigInteger r;
            BigInteger q = BigInteger.DivRem(a, b, out r);
            if (!r.IsZero)
            {
                if (roundMode == GmpConstants.ROUND_PLUSINF && (a.Sign == b.Sign))
                {
                    q += BigInteger.One;
                    r -= b;
                }
                else if (roundMode == GmpConstants.ROUND_MINUSINF && (a.Sign != b.Sign))
                {
                    q -= BigInteger.One;
                    r += b;
                }
            }
            res.Success = true;
            res.IntResult = q;
            res.SecondResult = r;
            return res;
        }

        public static GmpOpResult Mod(BigInteger a, BigInteger b, string errMsg)
        {
            GmpOpResult res = new GmpOpResult();
            if (b.IsZero)
            {
                res.Success = false;
                res.ErrorType = "DivisionByZeroError";
                res.ErrorMessage = errMsg;
                return res;
            }
            BigInteger absB = BigInteger.Abs(b);
            BigInteger r = BigInteger.Remainder(a, absB);
            if (r.Sign < 0) r += absB;
            res.Success = true;
            res.IntResult = r;
            return res;
        }

        public static BigInteger Fact(long n)
        {
            BigInteger acc = BigInteger.One;
            for (long i = 2; i <= n; i++)
            {
                acc *= new BigInteger(i);
            }
            return acc;
        }

        public static BigInteger Pow(BigInteger a, int exp)
        {
            if (exp == 0) return BigInteger.One;
            if (a.IsZero) return BigInteger.Zero;
            if (a.IsOne) return BigInteger.One;
            if (a == -BigInteger.One) return (exp & 1) == 0 ? BigInteger.One : -BigInteger.One;
            return BigInteger.Pow(a, exp);
        }

        public static BigInteger SqrtRem(BigInteger a, out BigInteger rem)
        {
            if (a.IsZero)
            {
                rem = BigInteger.Zero;
                return BigInteger.Zero;
            }
            if (a < 4)
            {
                rem = a - BigInteger.One;
                return BigInteger.One;
            }
            int bits = GetBitLength(a);
            BigInteger x = BigInteger.One << ((bits + 1) / 2);
            while (true)
            {
                BigInteger nx = (x + (a / x)) >> 1;
                if (nx >= x) break;
                x = nx;
            }
            while (x * x > a) x -= BigInteger.One;
            while ((x + BigInteger.One) * (x + BigInteger.One) <= a) x += BigInteger.One;
            rem = a - (x * x);
            return x;
        }

        private static int GetBitLength(BigInteger a)
        {
            if (a.IsZero) return 0;
            BigInteger absV = BigInteger.Abs(a);
            byte[] bytes = absV.ToByteArray();
            int idx = bytes.Length - 1;
            while (idx > 0 && bytes[idx] == 0) idx--;
            byte top = bytes[idx];
            int topBits = 0;
            while (top > 0)
            {
                top >>= 1;
                topBits++;
            }
            return idx * 8 + topBits;
        }

        public static BigInteger RootRem(BigInteger a, int nth, out BigInteger rem)
        {
            if (a.IsZero)
            {
                rem = BigInteger.Zero;
                return BigInteger.Zero;
            }
            if (nth == 1)
            {
                rem = BigInteger.Zero;
                return a;
            }
            if (nth == 2)
            {
                return SqrtRem(a, out rem);
            }
            bool neg = a.Sign < 0;
            BigInteger absA = neg ? BigInteger.Negate(a) : a;
            int bits = GetBitLength(absA);
            if (nth > bits)
            {
                BigInteger r1 = neg ? -BigInteger.One : BigInteger.One;
                rem = a - BigInteger.Pow(r1, nth);
                return r1;
            }
            int shift = (bits - 1) / nth;
            BigInteger lo = BigInteger.One << shift;
            BigInteger hi = BigInteger.One << (shift + 1);
            if (hi > absA) hi = absA;
            while (lo <= hi)
            {
                BigInteger mid = (lo + hi) >> 1;
                BigInteger p = BigInteger.Pow(mid, nth);
                int cmp = p.CompareTo(absA);
                if (cmp == 0)
                {
                    lo = mid + BigInteger.One;
                    break;
                }
                else if (cmp < 0)
                {
                    lo = mid + BigInteger.One;
                }
                else
                {
                    hi = mid - BigInteger.One;
                }
            }
            BigInteger rootAbs = lo - BigInteger.One;
            BigInteger root = neg ? BigInteger.Negate(rootAbs) : rootAbs;
            rem = a - BigInteger.Pow(root, nth);
            return root;
        }

        public static bool IsPerfectSquare(BigInteger a)
        {
            if (a.Sign < 0) return false;
            BigInteger rem;
            SqrtRem(a, out rem);
            return rem.IsZero;
        }

        public static bool IsPerfectPower(BigInteger a)
        {
            if (a.IsZero || a.IsOne || a == -BigInteger.One) return true;
            bool neg = a.Sign < 0;
            BigInteger absA = neg ? BigInteger.Negate(a) : a;
            int bits = GetBitLength(absA);
            int step = neg ? 2 : 1;
            int startK = neg ? 3 : 2;
            for (int k = startK; k <= bits; k += step)
            {
                BigInteger rem;
                RootRem(a, k, out rem);
                if (rem.IsZero) return true;
            }
            return false;
        }

        public static BigInteger Binomial(BigInteger n, long k)
        {
            if (k == 0) return BigInteger.One;
            if (n.Sign < 0)
            {
                BigInteger c = Binomial((-n) + new BigInteger(k) - BigInteger.One, k);
                return (k & 1L) != 0 ? BigInteger.Negate(c) : c;
            }
            if (n < new BigInteger(k)) return BigInteger.Zero;
            BigInteger diff = n - new BigInteger(k);
            if (diff < new BigInteger(k))
            {
                k = (long)diff;
            }
            if (k == 0) return BigInteger.One;
            BigInteger res = BigInteger.One;
            for (long i = 1; i <= k; i++)
            {
                res = (res * (n - new BigInteger(i - 1))) / new BigInteger(i);
            }
            return res;
        }

        public static BigInteger Gcd(BigInteger a, BigInteger b)
        {
            return BigInteger.GreatestCommonDivisor(a, b);
        }

        public static BigInteger Lcm(BigInteger a, BigInteger b)
        {
            if (a.IsZero || b.IsZero) return BigInteger.Zero;
            BigInteger g = BigInteger.GreatestCommonDivisor(a, b);
            return BigInteger.Abs((a / g) * b);
        }

        public static void GcdExt(BigInteger a, BigInteger b, out BigInteger g, out BigInteger s, out BigInteger t)
        {
            BigInteger oldR = a;
            BigInteger r = b;
            BigInteger oldS = BigInteger.One;
            BigInteger curS = BigInteger.Zero;
            BigInteger oldT = BigInteger.Zero;
            BigInteger curT = BigInteger.One;

            while (!r.IsZero)
            {
                BigInteger rem;
                BigInteger q = BigInteger.DivRem(oldR, r, out rem);
                oldR = r;
                r = rem;
                BigInteger ns = oldS - q * curS;
                oldS = curS;
                curS = ns;
                BigInteger nt = oldT - q * curT;
                oldT = curT;
                curT = nt;
            }
            if (oldR.Sign < 0)
            {
                oldR = BigInteger.Negate(oldR);
                oldS = BigInteger.Negate(oldS);
                oldT = BigInteger.Negate(oldT);
            }
            g = oldR;
            s = oldS;
            t = oldT;
        }

        public static bool Invert(BigInteger a, BigInteger b, out BigInteger inv)
        {
            BigInteger absB = BigInteger.Abs(b);
            if (absB.IsOne)
            {
                inv = BigInteger.Zero;
                return false;
            }
            BigInteger g, s, t;
            GcdExt(a, absB, out g, out s, out t);
            if (!g.IsOne)
            {
                inv = BigInteger.Zero;
                return false;
            }
            inv = s % absB;
            if (inv.Sign < 0) inv += absB;
            return true;
        }

        private static readonly int[] SmallPrimes = new int[] {
            2,3,5,7,11,13,17,19,23,29,31,37,41,43,47,53,59,61,67,71,73,79,83,89,97,
            101,103,107,109,113,127,131,137,139,149,151,157,163,167,173,179,181,191,193,197,199
        };

        public static int ProbPrime(BigInteger num, int reps)
        {
            BigInteger n = BigInteger.Abs(num);
            if (n < 2) return 0;
            for (int i = 0; i < SmallPrimes.Length; i++)
            {
                int sp = SmallPrimes[i];
                if (n == sp) return 2;
                if ((n % sp).IsZero) return 0;
            }
            if (n < 40000) return 2;

            BigInteger d = n - BigInteger.One;
            int r = 0;
            while (d.IsEven)
            {
                d >>= 1;
                r++;
            }

            int[] bases = new int[] { 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97 };
            int count = Math.Max(reps, 5);
            if (count > bases.Length) count = bases.Length;

            BigInteger nMinusOne = n - BigInteger.One;
            for (int bi = 0; bi < count; bi++)
            {
                BigInteger a = new BigInteger(bases[bi]);
                if (a >= n) break;
                BigInteger x = BigInteger.ModPow(a, d, n);
                if (x.IsOne || x == nMinusOne) continue;
                bool composite = true;
                for (int s = 1; s < r; s++)
                {
                    x = BigInteger.ModPow(x, 2, n);
                    if (x == nMinusOne)
                    {
                        composite = false;
                        break;
                    }
                }
                if (composite) return 0;
            }
            return 1;
        }

        public static BigInteger NextPrime(BigInteger a)
        {
            if (a < 2) return new BigInteger(2);
            BigInteger cand = a + BigInteger.One;
            if (cand == 2) return cand;
            if (cand.IsEven) cand += BigInteger.One;
            while (ProbPrime(cand, 25) == 0)
            {
                cand += 2;
            }
            return cand;
        }

        public static int Kronecker(BigInteger a, BigInteger b)
        {
            if (b.IsZero)
            {
                return (a.IsOne || a == -BigInteger.One) ? 1 : 0;
            }
            if (a.IsEven && b.IsEven) return 0;

            int v = 0;
            while (b.IsEven)
            {
                v++;
                b >>= 1;
            }
            int k;
            if ((v & 1) == 0)
            {
                k = 1;
            }
            else
            {
                int aMod8 = (int)(a & 7);
                k = (aMod8 == 1 || aMod8 == 7) ? 1 : -1;
            }
            if (b.Sign < 0)
            {
                b = BigInteger.Negate(b);
                if (a.Sign < 0) k = -k;
            }
            while (!a.IsZero)
            {
                int va = 0;
                while (a.IsEven)
                {
                    va++;
                    a >>= 1;
                }
                if ((va & 1) != 0)
                {
                    int bMod8 = (int)(b & 7);
                    if (bMod8 == 3 || bMod8 == 5) k = -k;
                }
                if (a.Sign < 0)
                {
                    a = BigInteger.Negate(a);
                    if ((int)(b & 3) == 3) k = -k;
                }
                if ((a & 3) == 3 && (b & 3) == 3) k = -k;
                BigInteger tmp = a;
                a = b % tmp;
                b = tmp;
            }
            return b.IsOne ? k : 0;
        }

        public static int Jacobi(BigInteger a, BigInteger p)
        {
            if (p.Sign <= 0 || p.IsEven) return 0;
            return Kronecker(a, p);
        }

        public static int Legendre(BigInteger a, BigInteger p)
        {
            return Jacobi(a, p);
        }

        public static BigInteger BitwiseAnd(BigInteger a, BigInteger b) { return a & b; }
        public static BigInteger BitwiseOr(BigInteger a, BigInteger b) { return a | b; }
        public static BigInteger BitwiseXor(BigInteger a, BigInteger b) { return a ^ b; }
        public static BigInteger BitwiseNot(BigInteger a) { return ~a; }
        public static BigInteger ShiftLeft(BigInteger a, int shift) { return shift == 0 ? a : (a << shift); }
        public static BigInteger ShiftRight(BigInteger a, int shift) { return shift == 0 ? a : (a >> shift); }

        public static BigInteger SetBit(BigInteger a, long index, bool val)
        {
            if (val)
            {
                return a | (BigInteger.One << (int)index);
            }
            else
            {
                return a & (~(BigInteger.One << (int)index));
            }
        }

        public static bool TestBit(BigInteger a, long index)
        {
            if (index > int.MaxValue) return a.Sign < 0;
            return !((a >> (int)index) & BigInteger.One).IsZero;
        }

        public static long PopCount(BigInteger a)
        {
            if (a.Sign < 0) return -1L;
            if (a.IsZero) return 0L;
            byte[] bytes = a.ToByteArray();
            long cnt = 0;
            for (int i = 0; i < bytes.Length; i++)
            {
                int b = bytes[i];
                while (b != 0)
                {
                    cnt += (b & 1);
                    b >>= 1;
                }
            }
            return cnt;
        }

        public static long HamDist(BigInteger a, BigInteger b)
        {
            if ((a.Sign < 0) != (b.Sign < 0)) return -1L;
            return PopCount(a ^ b);
        }

        public static long Scan0(BigInteger a, long start)
        {
            int st = (int)start;
            BigInteger shifted = a >> st;
            if (shifted == -BigInteger.One) return -1L;
            BigInteger inv = ~shifted; // find lowest 1 bit in ~shifted
            long offset = 0;
            while (!inv.IsZero)
            {
                ulong word = (ulong)(inv & new BigInteger(ulong.MaxValue));
                if (word != 0)
                {
                    while ((word & 1UL) == 0UL)
                    {
                        word >>= 1;
                        offset++;
                    }
                    return st + offset;
                }
                inv >>= 64;
                offset += 64;
            }
            return -1L;
        }

        public static long Scan1(BigInteger a, long start)
        {
            int st = (int)start;
            BigInteger shifted = a >> st;
            if (shifted.IsZero) return -1L;
            long offset = 0;
            while (!shifted.IsZero)
            {
                ulong word = (ulong)(shifted & new BigInteger(ulong.MaxValue));
                if (word != 0)
                {
                    while ((word & 1UL) == 0UL)
                    {
                        word >>= 1;
                        offset++;
                    }
                    return st + offset;
                }
                shifted >>= 64;
                offset += 64;
            }
            return -1L;
        }

        private static bool ResolveOrderAndEndian(long flags, string fnName, out bool mswFirst, out bool bigEndian, out string errMsg)
        {
            mswFirst = true;
            bigEndian = false;
            errMsg = null;
            long order = flags & (GmpConstants.MSW_FIRST | GmpConstants.LSW_FIRST);
            long endian = flags & (GmpConstants.LITTLE_ENDIAN | GmpConstants.BIG_ENDIAN | GmpConstants.NATIVE_ENDIAN);
            if (order == (GmpConstants.MSW_FIRST | GmpConstants.LSW_FIRST))
            {
                errMsg = fnName + "(): Argument #3 ($flags) cannot use multiple word order options";
                return false;
            }
            mswFirst = (order != GmpConstants.LSW_FIRST);
            if (endian == GmpConstants.BIG_ENDIAN) bigEndian = true;
            else if (endian == GmpConstants.LITTLE_ENDIAN) bigEndian = false;
            else if (endian == 0 || endian == GmpConstants.NATIVE_ENDIAN) bigEndian = !BitConverter.IsLittleEndian;
            else
            {
                errMsg = fnName + "(): Argument #3 ($flags) cannot use multiple endian options";
                return false;
            }
            return true;
        }

        public static GmpOpResult Import(byte[] data, long wordSize, long flags)
        {
            GmpOpResult res = new GmpOpResult();
            if (wordSize < 1 || wordSize > int.MaxValue)
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = "gmp_import(): Argument #2 ($word_size) must be greater than or equal to 1";
                return res;
            }
            bool mswFirst, bigEndian;
            string flagErr;
            if (!ResolveOrderAndEndian(flags, "gmp_import", out mswFirst, out bigEndian, out flagErr))
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = flagErr;
                return res;
            }
            if (data == null || data.Length == 0)
            {
                res.Success = true;
                res.IntResult = BigInteger.Zero;
                return res;
            }
            int ws = (int)wordSize;
            if (data.Length % ws != 0)
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = "gmp_import(): Argument #1 ($data) must be a multiple of argument #2 ($word_size)";
                return res;
            }
            int wordCount = data.Length / ws;
            // BigInteger(byte[]) expects little-endian two's complement (plus extra 0 byte for unsigned)
            byte[] leBytes = new byte[data.Length + 1];
            for (int wi = 0; wi < wordCount; wi++)
            {
                int srcWordIdx = mswFirst ? (wordCount - 1 - wi) : wi;
                int srcOff = srcWordIdx * ws;
                int dstOff = wi * ws;
                for (int bi = 0; bi < ws; bi++)
                {
                    int sb = bigEndian ? (ws - 1 - bi) : bi;
                    leBytes[dstOff + bi] = data[srcOff + sb];
                }
            }
            res.Success = true;
            res.IntResult = new BigInteger(leBytes);
            return res;
        }

        public static GmpOpResult Export(BigInteger num, long wordSize, long flags)
        {
            GmpOpResult res = new GmpOpResult();
            if (wordSize < 1)
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = "gmp_export(): Argument #2 ($word_size) must be greater than or equal to 1";
                return res;
            }
            if (wordSize > int.MaxValue / 4)
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = "gmp_export(): Argument #2 ($word_size) is too large for argument #1 ($num)";
                return res;
            }
            bool mswFirst, bigEndian;
            string flagErr;
            if (!ResolveOrderAndEndian(flags, "gmp_export", out mswFirst, out bigEndian, out flagErr))
            {
                res.Success = false;
                res.ErrorType = "ValueError";
                res.ErrorMessage = flagErr;
                return res;
            }
            if (num.IsZero)
            {
                res.Success = true;
                res.BytesResult = new byte[0];
                return res;
            }
            BigInteger absV = BigInteger.Abs(num);
            byte[] rawLe = absV.ToByteArray();
            int sigLen = rawLe.Length;
            while (sigLen > 1 && rawLe[sigLen - 1] == 0) sigLen--;
            int ws = (int)wordSize;
            int wordCount = (sigLen + ws - 1) / ws;
            byte[] outArr = new byte[wordCount * ws];
            for (int wi = 0; wi < wordCount; wi++)
            {
                int dstWordIdx = mswFirst ? (wordCount - 1 - wi) : wi;
                int dstOff = dstWordIdx * ws;
                int srcOff = wi * ws;
                for (int bi = 0; bi < ws; bi++)
                {
                    byte bVal = (srcOff + bi < sigLen) ? rawLe[srcOff + bi] : (byte)0;
                    int db = bigEndian ? (ws - 1 - bi) : bi;
                    outArr[dstOff + db] = bVal;
                }
            }
            res.Success = true;
            res.BytesResult = outArr;
            return res;
        }

        private static ulong Rotl(ulong x, int k)
        {
            return (x << k) | (x >> (64 - k));
        }

        private static ulong SplitMix64(ref ulong state)
        {
            ulong z = (state += 0x9E3779B97F4A7C15UL);
            z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return z ^ (z >> 31);
        }

        private static void EnsureSeededLocked()
        {
            if (_rngSeeded) return;
            byte[] seedBytes = new byte[32];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(seedBytes);
            }
            _rngS0 = BitConverter.ToUInt64(seedBytes, 0);
            _rngS1 = BitConverter.ToUInt64(seedBytes, 8);
            _rngS2 = BitConverter.ToUInt64(seedBytes, 16);
            _rngS3 = BitConverter.ToUInt64(seedBytes, 24);
            if (_rngS0 == 0 && _rngS1 == 0 && _rngS2 == 0 && _rngS3 == 0) _rngS0 = 1UL;
            _rngSeeded = true;
        }

        private static ulong NextUInt64Locked()
        {
            EnsureSeededLocked();
            ulong result = Rotl(_rngS1 * 5UL, 7) * 9UL;
            ulong t = _rngS1 << 17;
            _rngS2 ^= _rngS0;
            _rngS3 ^= _rngS1;
            _rngS1 ^= _rngS2;
            _rngS0 ^= _rngS3;
            _rngS2 ^= t;
            _rngS3 = Rotl(_rngS3, 45);
            return result;
        }

        public static void RandomSeed(BigInteger seed)
        {
            lock (PrngLock)
            {
                ulong s = (ulong)ToInt64(seed);
                byte[] b = seed.ToByteArray();
                for (int i = 0; i < b.Length; i++)
                {
                    s = (s * 1315423911UL) ^ b[i];
                }
                _rngS0 = SplitMix64(ref s);
                _rngS1 = SplitMix64(ref s);
                _rngS2 = SplitMix64(ref s);
                _rngS3 = SplitMix64(ref s);
                if (_rngS0 == 0 && _rngS1 == 0 && _rngS2 == 0 && _rngS3 == 0) _rngS0 = 1UL;
                _rngSeeded = true;
            }
        }

        public static BigInteger RandomBits(int bits)
        {
            int byteCount = (bits + 7) / 8;
            byte[] buf = new byte[byteCount + 1];
            lock (PrngLock)
            {
                int pos = 0;
                while (pos < byteCount)
                {
                    ulong w = NextUInt64Locked();
                    for (int k = 0; k < 8 && pos < byteCount; k++)
                    {
                        buf[pos++] = (byte)(w & 0xFFUL);
                        w >>= 8;
                    }
                }
            }
            int topBits = bits % 8;
            if (topBits != 0)
            {
                buf[byteCount - 1] &= (byte)((1 << topBits) - 1);
            }
            return new BigInteger(buf);
        }

        public static BigInteger RandomRange(BigInteger min, BigInteger max)
        {
            BigInteger span = max - min; // inclusive range: [0, span]
            int bits = GetBitLength(span);
            if (bits == 0) return min;
            while (true)
            {
                BigInteger r = RandomBits(bits);
                if (r <= span) return min + r;
            }
        }
    }
}
'@

$gmpRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.dll', 'System.Numerics.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.GmpRuntime.v1' $script:ALLPhpGmpCsCode $gmpRefs
