        $script:ALLPhpRandomCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace AllPhp.RandomRuntime
{
    public sealed class PhpBrokenEngineException : Exception
    {
        public PhpBrokenEngineException(string message) : base(message) { }
    }

    public sealed class PhpRandomValueException : Exception
    {
        public PhpRandomValueException(string message) : base(message) { }
    }

    public sealed class PhpRandomSerializeException : Exception
    {
        public PhpRandomSerializeException(string message) : base(message) { }
    }

    public interface IPhpRandomEngine
    {
        byte[] Generate();
        uint GenerateU32();
        ulong GenerateU64();
        int EngineSizeBytes { get; }
        bool IsMtRandPhp { get; }
        IPhpRandomEngine CloneEngine();
    }

    public static class ByteHelpers
    {
        public static uint ReadUInt32LE(byte[] b, int off)
        {
            return (uint)b[off]
                | ((uint)b[off + 1] << 8)
                | ((uint)b[off + 2] << 16)
                | ((uint)b[off + 3] << 24);
        }

        public static ulong ReadUInt64LE(byte[] b, int off)
        {
            return (ulong)b[off]
                | ((ulong)b[off + 1] << 8)
                | ((ulong)b[off + 2] << 16)
                | ((ulong)b[off + 3] << 24)
                | ((ulong)b[off + 4] << 32)
                | ((ulong)b[off + 5] << 40)
                | ((ulong)b[off + 6] << 48)
                | ((ulong)b[off + 7] << 56);
        }

        public static ulong ReadUInt64BE(byte[] b, int off)
        {
            return ((ulong)b[off] << 56)
                | ((ulong)b[off + 1] << 48)
                | ((ulong)b[off + 2] << 40)
                | ((ulong)b[off + 3] << 32)
                | ((ulong)b[off + 4] << 24)
                | ((ulong)b[off + 5] << 16)
                | ((ulong)b[off + 6] << 8)
                | (ulong)b[off + 7];
        }

        public static void WriteUInt32LE(uint v, byte[] b, int off)
        {
            b[off] = (byte)v;
            b[off + 1] = (byte)(v >> 8);
            b[off + 2] = (byte)(v >> 16);
            b[off + 3] = (byte)(v >> 24);
        }

        public static void WriteUInt64LE(ulong v, byte[] b, int off)
        {
            b[off] = (byte)v;
            b[off + 1] = (byte)(v >> 8);
            b[off + 2] = (byte)(v >> 16);
            b[off + 3] = (byte)(v >> 24);
            b[off + 4] = (byte)(v >> 32);
            b[off + 5] = (byte)(v >> 40);
            b[off + 6] = (byte)(v >> 48);
            b[off + 7] = (byte)(v >> 56);
        }

        public static string FormatUInt32LEHex(uint v)
        {
            byte[] b = new byte[4];
            WriteUInt32LE(v, b, 0);
            char[] c = new char[8];
            const string hex = "0123456789abcdef";
            for (int i = 0; i < 4; i++)
            {
                c[i * 2] = hex[b[i] >> 4];
                c[i * 2 + 1] = hex[b[i] & 15];
            }
            return new string(c);
        }

        public static string FormatUInt64LEHex(ulong v)
        {
            byte[] b = new byte[8];
            WriteUInt64LE(v, b, 0);
            char[] c = new char[16];
            const string hex = "0123456789abcdef";
            for (int i = 0; i < 8; i++)
            {
                c[i * 2] = hex[b[i] >> 4];
                c[i * 2 + 1] = hex[b[i] & 15];
            }
            return new string(c);
        }

        private static int HexNib(char c)
        {
            if (c >= '0' && c <= '9') return c - '0';
            if (c >= 'a' && c <= 'f') return c - 'a' + 10;
            if (c >= 'A' && c <= 'F') return c - 'A' + 10;
            return -1;
        }

        public static bool TryParseLEHex32(string s, out uint value)
        {
            value = 0U;
            if (s == null || s.Length != 8) return false;
            byte[] b = new byte[4];
            for (int i = 0; i < 4; i++)
            {
                int h = HexNib(s[i * 2]);
                int l = HexNib(s[i * 2 + 1]);
                if (h < 0 || l < 0) return false;
                b[i] = (byte)((h << 4) | l);
            }
            value = ReadUInt32LE(b, 0);
            return true;
        }

        public static bool TryParseLEHex64(string s, out ulong value)
        {
            value = 0UL;
            if (s == null || s.Length != 16) return false;
            byte[] b = new byte[8];
            for (int i = 0; i < 8; i++)
            {
                int h = HexNib(s[i * 2]);
                int l = HexNib(s[i * 2 + 1]);
                if (h < 0 || l < 0) return false;
                b[i] = (byte)((h << 4) | l);
            }
            value = ReadUInt64LE(b, 0);
            return true;
        }

        public static uint GenerateCryptoSeed32()
        {
            byte[] buf = new byte[4];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(buf);
            }
            return ReadUInt32LE(buf, 0);
        }

        public static void GenerateCryptoBytes(byte[] buf)
        {
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(buf);
            }
        }
    }

    public sealed class PhpMt19937Engine : IPhpRandomEngine
    {
        public uint[] State = new uint[624];
        public int Count;
        public int Mode; // 0 = MT_RAND_MT19937, 1 = MT_RAND_PHP

        public PhpMt19937Engine()
        {
            Seed(ByteHelpers.GenerateCryptoSeed32(), 0);
        }

        public PhpMt19937Engine(uint seed, int mode)
        {
            Seed(seed, mode);
        }

        private PhpMt19937Engine(bool empty)
        {
        }

        public int EngineSizeBytes { get { return 4; } }
        public bool IsMtRandPhp { get { return Mode == 1; } }

        public void Seed(uint seed, int mode)
        {
            State[0] = seed;
            for (int i = 1; i < 624; i++)
            {
                uint prev = State[i - 1];
                State[i] = unchecked(1812433253U * (prev ^ (prev >> 30)) + (uint)i);
            }
            Mode = (mode == 1) ? 1 : 0;
            Reload();
        }

        private uint Twist(uint m, uint u, uint v)
        {
            uint y = (u & 0x80000000U) | (v & 0x7fffffffU);
            uint lsb = (Mode == 1) ? (u & 1U) : (v & 1U);
            uint mag = (lsb != 0U) ? 0x9908b0dfU : 0U;
            return m ^ (y >> 1) ^ mag;
        }

        public void Reload()
        {
            for (int i = 0; i < 227; i++)
            {
                State[i] = Twist(State[i + 397], State[i], State[i + 1]);
            }
            for (int i = 227; i < 623; i++)
            {
                State[i] = Twist(State[i - 227], State[i], State[i + 1]);
            }
            State[623] = Twist(State[396], State[623], State[0]);
            Count = 0;
        }

        public uint NextU32()
        {
            if (Count >= 624) Reload();
            uint s1 = State[Count++];
            s1 ^= (s1 >> 11);
            s1 ^= (s1 << 7) & 0x9d2c5680U;
            s1 ^= (s1 << 15) & 0xefc60000U;
            return s1 ^ (s1 >> 18);
        }

        public byte[] Generate()
        {
            uint v = NextU32();
            byte[] res = new byte[4];
            ByteHelpers.WriteUInt32LE(v, res, 0);
            return res;
        }

        public uint GenerateU32()
        {
            return NextU32();
        }

        public ulong GenerateU64()
        {
            ulong lo = (ulong)NextU32();
            ulong hi = (ulong)NextU32();
            return lo | (hi << 32);
        }

        public long MtRandRangePhp(long min, long max)
        {
            long r = (long)(NextU32() >> 1);
            double span = (double)max - (double)min + 1.0;
            return min + (long)(span * ((double)r / 2147483648.0));
        }

        public IPhpRandomEngine CloneEngine()
        {
            PhpMt19937Engine copy = new PhpMt19937Engine(true);
            Buffer.BlockCopy(State, 0, copy.State, 0, 624 * 4);
            copy.Count = Count;
            copy.Mode = Mode;
            return copy;
        }

        public string[] SerializeHexStates()
        {
            string[] hex = new string[624];
            for (int i = 0; i < 624; i++)
            {
                hex[i] = ByteHelpers.FormatUInt32LEHex(State[i]);
            }
            return hex;
        }

        public static bool TryUnserialize(string[] hex624, int count, int mode, out PhpMt19937Engine eng)
        {
            eng = null;
            if (hex624 == null || hex624.Length != 624) return false;
            if (count < 0 || count > 624) return false;
            if (mode != 0 && mode != 1) return false;
            PhpMt19937Engine candidate = new PhpMt19937Engine(true);
            for (int i = 0; i < 624; i++)
            {
                uint v;
                if (!ByteHelpers.TryParseLEHex32(hex624[i], out v)) return false;
                candidate.State[i] = v;
            }
            candidate.Count = count;
            candidate.Mode = mode;
            eng = candidate;
            return true;
        }
    }

    public sealed class PhpPcg128Engine : IPhpRandomEngine
    {
        private const ulong MultHi = 2549297995355413924UL;
        private const ulong MultLo = 4865540595714422341UL;
        private const ulong IncHi = 6364136223846793005UL;
        private const ulong IncLo = 1442695040888963407UL;

        public ulong StateHi;
        public ulong StateLo;

        public PhpPcg128Engine()
        {
            byte[] buf = new byte[16];
            ByteHelpers.GenerateCryptoBytes(buf);
            SeedBytes16(buf);
        }

        public PhpPcg128Engine(long seed)
        {
            SeedInt(seed);
        }

        public PhpPcg128Engine(byte[] seedBytes)
        {
            if (seedBytes == null || seedBytes.Length != 16)
            {
                throw new PhpRandomValueException("Random\\Engine\\PcgOneseq128XslRr64::__construct(): Argument #1 ($seed) must be a 16 byte (128 bit) string");
            }
            SeedBytes16(seedBytes);
        }

        private PhpPcg128Engine(ulong hi, ulong lo)
        {
            StateHi = hi;
            StateLo = lo;
        }

        public int EngineSizeBytes { get { return 8; } }
        public bool IsMtRandPhp { get { return false; } }

        private static void Add128(ulong aHi, ulong aLo, ulong bHi, ulong bLo, out ulong rHi, out ulong rLo)
        {
            rLo = unchecked(aLo + bLo);
            rHi = unchecked(aHi + bHi + (rLo < aLo ? 1UL : 0UL));
        }

        private static void Mul64To128(ulong a, ulong b, out ulong hi, out ulong lo)
        {
            ulong a0 = (uint)a;
            ulong a1 = a >> 32;
            ulong b0 = (uint)b;
            ulong b1 = b >> 32;
            ulong p00 = a0 * b0;
            ulong p01 = a0 * b1;
            ulong p10 = a1 * b0;
            ulong p11 = a1 * b1;
            ulong mid = (p00 >> 32) + (uint)p01 + (uint)p10;
            lo = (mid << 32) | (uint)p00;
            hi = p11 + (p01 >> 32) + (p10 >> 32) + (mid >> 32);
        }

        private static void Mul128(ulong aHi, ulong aLo, ulong bHi, ulong bLo, out ulong rHi, out ulong rLo)
        {
            ulong hi;
            ulong lo;
            Mul64To128(aLo, bLo, out hi, out lo);
            rLo = lo;
            rHi = unchecked(hi + aHi * bLo + aLo * bHi);
        }

        private void Step()
        {
            ulong mHi, mLo;
            Mul128(StateHi, StateLo, MultHi, MultLo, out mHi, out mLo);
            Add128(mHi, mLo, IncHi, IncLo, out StateHi, out StateLo);
        }

        private void SeedU128(ulong hi, ulong lo)
        {
            StateHi = 0UL;
            StateLo = 0UL;
            Step();
            ulong nHi, nLo;
            Add128(StateHi, StateLo, hi, lo, out nHi, out nLo);
            StateHi = nHi;
            StateLo = nLo;
            Step();
        }

        public void SeedInt(long seed)
        {
            SeedU128(0UL, unchecked((ulong)seed));
        }

        public void SeedBytes16(byte[] b)
        {
            ulong hi = ByteHelpers.ReadUInt64LE(b, 8);
            ulong lo = ByteHelpers.ReadUInt64LE(b, 0);
            SeedU128(hi, lo);
        }

        public ulong NextU64()
        {
            Step();
            ulong x = StateHi ^ StateLo;
            int rot = (int)(StateHi >> 58);
            if (rot == 0) return x;
            return (x >> rot) | (x << (64 - rot));
        }

        public byte[] Generate()
        {
            ulong v = NextU64();
            byte[] res = new byte[8];
            ByteHelpers.WriteUInt64LE(v, res, 0);
            return res;
        }

        public uint GenerateU32()
        {
            return (uint)NextU64();
        }

        public ulong GenerateU64()
        {
            return NextU64();
        }

        public void Jump(ulong advance)
        {
            ulong curMultHi = MultHi, curMultLo = MultLo;
            ulong curPlusHi = IncHi, curPlusLo = IncLo;
            ulong accMultHi = 0UL, accMultLo = 1UL;
            ulong accPlusHi = 0UL, accPlusLo = 0UL;
            ulong delta = advance;
            while (delta > 0UL)
            {
                if ((delta & 1UL) != 0UL)
                {
                    ulong tHi, tLo;
                    Mul128(accMultHi, accMultLo, curMultHi, curMultLo, out tHi, out tLo);
                    accMultHi = tHi; accMultLo = tLo;

                    Mul128(accPlusHi, accPlusLo, curMultHi, curMultLo, out tHi, out tLo);
                    Add128(tHi, tLo, curPlusHi, curPlusLo, out accPlusHi, out accPlusLo);
                }
                ulong cm1Hi, cm1Lo;
                Add128(curMultHi, curMultLo, 0UL, 1UL, out cm1Hi, out cm1Lo);
                ulong npHi, npLo;
                Mul128(cm1Hi, cm1Lo, curPlusHi, curPlusLo, out npHi, out npLo);
                curPlusHi = npHi; curPlusLo = npLo;

                ulong nmHi, nmLo;
                Mul128(curMultHi, curMultLo, curMultHi, curMultLo, out nmHi, out nmLo);
                curMultHi = nmHi; curMultLo = nmLo;

                delta >>= 1;
            }
            ulong fHi, fLo;
            Mul128(accMultHi, accMultLo, StateHi, StateLo, out fHi, out fLo);
            Add128(fHi, fLo, accPlusHi, accPlusLo, out StateHi, out StateLo);
        }

        public IPhpRandomEngine CloneEngine()
        {
            return new PhpPcg128Engine(StateHi, StateLo);
        }

        public string[] SerializeHexStates()
        {
            return new string[]
            {
                ByteHelpers.FormatUInt64LEHex(StateHi),
                ByteHelpers.FormatUInt64LEHex(StateLo)
            };
        }

        public static bool TryUnserialize(string hiHex, string loHex, out PhpPcg128Engine eng)
        {
            eng = null;
            ulong hi, lo;
            if (!ByteHelpers.TryParseLEHex64(hiHex, out hi)) return false;
            if (!ByteHelpers.TryParseLEHex64(loHex, out lo)) return false;
            eng = new PhpPcg128Engine(hi, lo);
            return true;
        }
    }

    public sealed class PhpXoshiro256Engine : IPhpRandomEngine
    {
        public ulong[] S = new ulong[4];

        public PhpXoshiro256Engine()
        {
            byte[] buf = new byte[32];
            while (true)
            {
                ByteHelpers.GenerateCryptoBytes(buf);
                if (!AllZero(buf))
                {
                    SetBytes32(buf);
                    break;
                }
            }
        }

        public PhpXoshiro256Engine(long seed)
        {
            SeedInt(seed);
        }

        public PhpXoshiro256Engine(byte[] seedBytes)
        {
            if (seedBytes == null || seedBytes.Length != 32)
            {
                throw new PhpRandomValueException("Random\\Engine\\Xoshiro256StarStar::__construct(): Argument #1 ($seed) must be a 32 byte (256 bit) string");
            }
            if (AllZero(seedBytes))
            {
                throw new PhpRandomValueException("Random\\Engine\\Xoshiro256StarStar::__construct(): Argument #1 ($seed) must not consist entirely of NUL bytes");
            }
            SetBytes32(seedBytes);
        }

        private PhpXoshiro256Engine(ulong s0, ulong s1, ulong s2, ulong s3)
        {
            S[0] = s0; S[1] = s1; S[2] = s2; S[3] = s3;
        }

        public int EngineSizeBytes { get { return 8; } }
        public bool IsMtRandPhp { get { return false; } }

        private static bool AllZero(byte[] b)
        {
            for (int i = 0; i < b.Length; i++)
            {
                if (b[i] != 0) return false;
            }
            return true;
        }

        private static ulong SplitMix64(ref ulong state)
        {
            state = unchecked(state + 0x9e3779b97f4a7c15UL);
            ulong z = state;
            z = unchecked((z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL);
            z = unchecked((z ^ (z >> 27)) * 0x94d049bb133111ebUL);
            return z ^ (z >> 31);
        }

        public void SeedInt(long seed)
        {
            ulong sm = unchecked((ulong)seed);
            do
            {
                S[0] = SplitMix64(ref sm);
                S[1] = SplitMix64(ref sm);
                S[2] = SplitMix64(ref sm);
                S[3] = SplitMix64(ref sm);
            } while ((S[0] | S[1] | S[2] | S[3]) == 0UL);
        }

        private void SetBytes32(byte[] b)
        {
            S[0] = ByteHelpers.ReadUInt64LE(b, 0);
            S[1] = ByteHelpers.ReadUInt64LE(b, 8);
            S[2] = ByteHelpers.ReadUInt64LE(b, 16);
            S[3] = ByteHelpers.ReadUInt64LE(b, 24);
        }

        private static ulong Rotl64(ulong x, int k)
        {
            return (x << k) | (x >> (64 - k));
        }

        public ulong NextU64()
        {
            ulong result = unchecked(Rotl64(unchecked(S[1] * 5UL), 7) * 9UL);
            ulong t = S[1] << 17;
            S[2] ^= S[0];
            S[3] ^= S[1];
            S[1] ^= S[2];
            S[0] ^= S[3];
            S[2] ^= t;
            S[3] = Rotl64(S[3], 45);
            return result;
        }

        public byte[] Generate()
        {
            ulong v = NextU64();
            byte[] res = new byte[8];
            ByteHelpers.WriteUInt64LE(v, res, 0);
            return res;
        }

        public uint GenerateU32()
        {
            return (uint)NextU64();
        }

        public ulong GenerateU64()
        {
            return NextU64();
        }

        private void ApplyJumpTable(ulong[] table)
        {
            ulong s0 = 0UL, s1 = 0UL, s2 = 0UL, s3 = 0UL;
            for (int i = 0; i < 4; i++)
            {
                for (int b = 0; b < 64; b++)
                {
                    if ((table[i] & (1UL << b)) != 0UL)
                    {
                        s0 ^= S[0];
                        s1 ^= S[1];
                        s2 ^= S[2];
                        s3 ^= S[3];
                    }
                    NextU64();
                }
            }
            S[0] = s0; S[1] = s1; S[2] = s2; S[3] = s3;
        }

        public void Jump()
        {
            ApplyJumpTable(new ulong[]
            {
                0x180ec6d33cfd0abaUL, 0xd5a61266f0c9392cUL,
                0xa9582618e03fc9aaUL, 0x39abdc4529b1661cUL
            });
        }

        public void JumpLong()
        {
            ApplyJumpTable(new ulong[]
            {
                0x76e15d3efefdcbbfUL, 0xc5004e441c522fb3UL,
                0x77710069854ee241UL, 0x39109bb02acbe635UL
            });
        }

        public IPhpRandomEngine CloneEngine()
        {
            return new PhpXoshiro256Engine(S[0], S[1], S[2], S[3]);
        }

        public string[] SerializeHexStates()
        {
            return new string[]
            {
                ByteHelpers.FormatUInt64LEHex(S[0]),
                ByteHelpers.FormatUInt64LEHex(S[1]),
                ByteHelpers.FormatUInt64LEHex(S[2]),
                ByteHelpers.FormatUInt64LEHex(S[3])
            };
        }

        public static bool TryUnserialize(string[] hex4, out PhpXoshiro256Engine eng)
        {
            eng = null;
            if (hex4 == null || hex4.Length != 4) return false;
            ulong[] s = new ulong[4];
            for (int i = 0; i < 4; i++)
            {
                if (!ByteHelpers.TryParseLEHex64(hex4[i], out s[i])) return false;
            }
            if ((s[0] | s[1] | s[2] | s[3]) == 0UL) return false;
            eng = new PhpXoshiro256Engine(s[0], s[1], s[2], s[3]);
            return true;
        }
    }

    public sealed class PhpSecureEngine : IPhpRandomEngine
    {
        public int EngineSizeBytes { get { return 8; } }
        public bool IsMtRandPhp { get { return false; } }

        public byte[] Generate()
        {
            byte[] buf = new byte[8];
            ByteHelpers.GenerateCryptoBytes(buf);
            return buf;
        }

        public uint GenerateU32()
        {
            byte[] buf = Generate();
            return ByteHelpers.ReadUInt32LE(buf, 0);
        }

        public ulong GenerateU64()
        {
            byte[] buf = Generate();
            return ByteHelpers.ReadUInt64LE(buf, 0);
        }

        public IPhpRandomEngine CloneEngine()
        {
            throw new InvalidOperationException("Secure engine is not cloneable");
        }
    }

    public sealed class PhpLcgState
    {
        private int s1;
        private int s2;

        public PhpLcgState()
        {
            byte[] buf = new byte[8];
            ByteHelpers.GenerateCryptoBytes(buf);
            uint u1 = ByteHelpers.ReadUInt32LE(buf, 0);
            uint u2 = ByteHelpers.ReadUInt32LE(buf, 4);
            s1 = (int)(u1 % 2147483562U) + 1;
            s2 = (int)(u2 % 2147483398U) + 1;
        }

        public double Next()
        {
            int q1 = s1 / 53668;
            s1 = 40014 * (s1 - q1 * 53668) - q1 * 12211;
            if (s1 < 0) s1 += 2147483563;

            int q2 = s2 / 52774;
            s2 = 40692 * (s2 - q2 * 52774) - q2 * 3791;
            if (s2 < 0) s2 += 2147483399;

            int z = s1 - s2;
            if (z < 1) z += 2147483562;
            return (double)z * 4.656613e-10;
        }
    }

    public struct GammaSectionParams
    {
        public bool DirectReturn;
        public double DirectValue;
        public bool LeftAnchor;
        public bool ClosedLeft;
        public bool ClosedRight;
        public double Anchor;
        public double Gamma;
        public double Scale;
        public double ClampMin;
        public double ClampMax;
        public ulong Umax;
    }

    public static class PhpRandomOps
    {
        private static bool IsFinite(double x)
        {
            return !double.IsNaN(x) && !double.IsInfinity(x);
        }

        public static double NextAfter(double x, double y)
        {
            if (double.IsNaN(x) || double.IsNaN(y)) return double.NaN;
            if (x == y) return y;
            if (x == 0.0)
            {
                long tiny = (BitConverter.DoubleToInt64Bits(y) < 0L)
                    ? unchecked((long)0x8000000000000001UL)
                    : 1L;
                return BitConverter.Int64BitsToDouble(tiny);
            }
            long bits = BitConverter.DoubleToInt64Bits(x);
            if ((x < y) == (x > 0.0)) bits++;
            else bits--;
            return BitConverter.Int64BitsToDouble(bits);
        }

        public static uint Range32(IPhpRandomEngine eng, uint umax)
        {
            uint r = eng.GenerateU32();
            if (umax == uint.MaxValue) return r;
            uint span = umax + 1U;
            if ((span & (span - 1U)) == 0U) return r & umax;
            ulong limit = (0x100000000UL / (ulong)span) * (ulong)span - 1UL;
            int attempts = 0;
            while ((ulong)r > limit)
            {
                if (++attempts > 50)
                {
                    throw new PhpBrokenEngineException("Failed to generate an acceptable random number in 50 attempts");
                }
                r = eng.GenerateU32();
            }
            return r % span;
        }

        public static ulong Range64(IPhpRandomEngine eng, ulong umax)
        {
            ulong r = eng.GenerateU64();
            if (umax == ulong.MaxValue) return r;
            ulong span = umax + 1UL;
            if ((span & (span - 1UL)) == 0UL) return r & umax;
            ulong rem = (ulong.MaxValue % span) + 1UL;
            ulong limit = (rem == span) ? ulong.MaxValue : (ulong.MaxValue - rem);
            int attempts = 0;
            while (r > limit)
            {
                if (++attempts > 50)
                {
                    throw new PhpBrokenEngineException("Failed to generate an acceptable random number in 50 attempts");
                }
                r = eng.GenerateU64();
            }
            return r % span;
        }

        public static long RangeInt(IPhpRandomEngine eng, long min, long max, bool allowMtPhpBadScale)
        {
            if (allowMtPhpBadScale && eng.IsMtRandPhp)
            {
                PhpMt19937Engine mt = (PhpMt19937Engine)eng;
                return mt.MtRandRangePhp(min, max);
            }
            ulong umax = unchecked((ulong)max - (ulong)min);
            if (umax <= uint.MaxValue)
            {
                uint off32 = Range32(eng, (uint)umax);
                return unchecked((long)((ulong)min + (ulong)off32));
            }
            ulong off64 = Range64(eng, umax);
            return unchecked((long)((ulong)min + off64));
        }

        public static long NextInt(IPhpRandomEngine eng)
        {
            if (eng.EngineSizeBytes == 4)
            {
                return (long)(eng.GenerateU32() >> 1);
            }
            return (long)(eng.GenerateU64() >> 1);
        }

        public static double NextFloat(IPhpRandomEngine eng)
        {
            return (double)(eng.GenerateU64() >> 11) * (1.0 / 9007199254740992.0);
        }

        // boundary: 0=ClosedOpen, 1=ClosedClosed, 2=OpenClosed, 3=OpenOpen
        public static GammaSectionParams ComputeGammaSectionParams(double min, double max, int boundary)
        {
            if (!IsFinite(min))
            {
                throw new PhpRandomValueException("Random\\Randomizer::getFloat(): Argument #1 ($min) must be finite");
            }
            if (!IsFinite(max))
            {
                throw new PhpRandomValueException("Random\\Randomizer::getFloat(): Argument #2 ($max) must be finite");
            }
            bool closedLeft = (boundary == 0 || boundary == 1);
            bool closedRight = (boundary == 1 || boundary == 2);
            if (closedLeft && closedRight)
            {
                if (max < min)
                {
                    throw new PhpRandomValueException("Random\\Randomizer::getFloat(): Argument #2 ($max) must be greater than or equal to argument #1 ($min)");
                }
            }
            else
            {
                if (max <= min)
                {
                    throw new PhpRandomValueException("Random\\Randomizer::getFloat(): Argument #2 ($max) must be greater than argument #1 ($min)");
                }
                if (!closedLeft && !closedRight)
                {
                    if (NextAfter(min, double.PositiveInfinity) >= max)
                    {
                        throw new PhpRandomValueException("The given interval is empty, there are no floats between argument #1 ($min) and argument #2 ($max)");
                    }
                }
            }

            GammaSectionParams p = new GammaSectionParams();
            if (closedLeft && closedRight && min == max)
            {
                p.DirectReturn = true;
                p.DirectValue = min;
                p.Umax = 0UL;
                return p;
            }

            double scale = 1.0;
            double a = min;
            double b = max;
            if (double.IsInfinity(b - a))
            {
                a = min / 2.0;
                b = max / 2.0;
                scale = 2.0;
            }

            bool leftAnchor = Math.Abs(a) > Math.Abs(b);
            double gamma = leftAnchor
                ? (NextAfter(a, double.PositiveInfinity) - a)
                : (b - NextAfter(b, double.NegativeInfinity));

            ulong steps = (ulong)Math.Ceiling((b - a) / gamma);
            if (steps == 0UL) steps = 1UL;

            ulong umax;
            if (closedLeft && closedRight)
            {
                umax = steps;
            }
            else if (closedLeft || closedRight)
            {
                umax = (steps >= 1UL) ? (steps - 1UL) : 0UL;
            }
            else
            {
                umax = (steps >= 2UL) ? (steps - 2UL) : 0UL;
            }

            p.DirectReturn = false;
            p.LeftAnchor = leftAnchor;
            p.ClosedLeft = closedLeft;
            p.ClosedRight = closedRight;
            p.Anchor = leftAnchor ? a : b;
            p.Gamma = gamma;
            p.Scale = scale;
            p.ClampMin = min;
            p.ClampMax = max;
            p.Umax = umax;
            return p;
        }

        public static double FinishGammaSection(GammaSectionParams p, ulong k)
        {
            if (p.DirectReturn)
            {
                return p.DirectValue;
            }
            double res;
            if (p.LeftAnchor)
            {
                ulong stepIndex = p.ClosedLeft ? k : (k + 1UL);
                uint hi = (uint)(stepIndex >> 32);
                uint lo = (uint)stepIndex;
                double hiTerm = ((double)hi * 4294967296.0) * p.Gamma;
                double loTerm = (double)lo * p.Gamma;
                res = ((p.Anchor + hiTerm) + loTerm) * p.Scale;
                if (p.ClosedRight)
                {
                    if (res > p.ClampMax) res = p.ClampMax;
                }
                else
                {
                    if (res >= p.ClampMax) res = NextAfter(p.ClampMax, double.NegativeInfinity);
                }
            }
            else
            {
                ulong stepIndex = p.ClosedRight ? k : (k + 1UL);
                uint hi = (uint)(stepIndex >> 32);
                uint lo = (uint)stepIndex;
                double hiTerm = ((double)hi * 4294967296.0) * p.Gamma;
                double loTerm = (double)lo * p.Gamma;
                res = ((p.Anchor - hiTerm) - loTerm) * p.Scale;
                if (p.ClosedLeft)
                {
                    if (res < p.ClampMin) res = p.ClampMin;
                }
                else
                {
                    if (res <= p.ClampMin) res = NextAfter(p.ClampMin, double.PositiveInfinity);
                }
            }
            return res;
        }

        public static double GetFloat(IPhpRandomEngine eng, double min, double max, int boundary)
        {
            GammaSectionParams p = ComputeGammaSectionParams(min, max, boundary);
            ulong k = Range64(eng, p.Umax);
            return FinishGammaSection(p, k);
        }

        public static byte[] GetBytes(IPhpRandomEngine eng, int length)
        {
            if (length < 1)
            {
                throw new PhpRandomValueException("Random\\Randomizer::getBytes(): Argument #1 ($length) must be greater than 0");
            }
            byte[] res = new byte[length];
            int pos = 0;
            while (pos < length)
            {
                byte[] chunk = eng.Generate();
                if (chunk == null || chunk.Length == 0)
                {
                    throw new PhpBrokenEngineException("A random engine must return a non-empty string");
                }
                int take = chunk.Length;
                if (take > 8) take = 8;
                if (pos + take > length) take = length - pos;
                Buffer.BlockCopy(chunk, 0, res, pos, take);
                pos += take;
            }
            return res;
        }

        public static byte[] GetBytesFromString(IPhpRandomEngine eng, byte[] alphabet, int length)
        {
            if (alphabet == null || alphabet.Length == 0)
            {
                throw new PhpRandomValueException("Random\\Randomizer::getBytesFromString(): Argument #1 ($string) must not be empty");
            }
            if (length < 1)
            {
                throw new PhpRandomValueException("Random\\Randomizer::getBytesFromString(): Argument #2 ($length) must be greater than 0");
            }
            byte[] res = new byte[length];
            int alphaLen = alphabet.Length;
            if (alphaLen <= 256)
            {
                int maxOff = alphaLen - 1;
                int mask = maxOff;
                mask |= mask >> 1;
                mask |= mask >> 2;
                mask |= mask >> 4;
                int pos = 0;
                int failures = 0;
                while (pos < length)
                {
                    byte[] chunk = eng.Generate();
                    if (chunk == null || chunk.Length == 0)
                    {
                        throw new PhpBrokenEngineException("A random engine must return a non-empty string");
                    }
                    int take = chunk.Length;
                    if (take > 8) take = 8;
                    for (int i = 0; i < take && pos < length; i++)
                    {
                        int off = chunk[i] & mask;
                        if (off <= maxOff)
                        {
                            res[pos++] = alphabet[off];
                            failures = 0;
                        }
                        else
                        {
                            if (++failures > 50)
                            {
                                throw new PhpBrokenEngineException("Failed to generate an acceptable random number in 50 attempts");
                            }
                        }
                    }
                }
                return res;
            }
            else
            {
                long maxIdx = (long)(alphaLen - 1);
                for (int pos = 0; pos < length; pos++)
                {
                    int off = (int)RangeInt(eng, 0L, maxIdx, false);
                    res[pos] = alphabet[off];
                }
                return res;
            }
        }

        public static byte[] ShuffleBytes(IPhpRandomEngine eng, byte[] input)
        {
            if (input == null || input.Length == 0) return new byte[0];
            byte[] res = new byte[input.Length];
            Buffer.BlockCopy(input, 0, res, 0, input.Length);
            if (res.Length <= 1) return res;
            for (int i = res.Length - 1; i > 0; i--)
            {
                int j = (int)RangeInt(eng, 0L, (long)i, false);
                byte tmp = res[i];
                res[i] = res[j];
                res[j] = tmp;
            }
            return res;
        }

        public static int[] ShuffleIndices(IPhpRandomEngine eng, int count)
        {
            int[] idx = new int[count];
            for (int i = 0; i < count; i++) idx[i] = i;
            for (int i = count - 1; i > 0; i--)
            {
                int j = (int)RangeInt(eng, 0L, (long)i, false);
                int tmp = idx[i];
                idx[i] = idx[j];
                idx[j] = tmp;
            }
            return idx;
        }

        public static int[] PickArrayIndices(IPhpRandomEngine eng, int count, int num)
        {
            if (num == count)
            {
                int[] all = new int[count];
                for (int i = 0; i < count; i++) all[i] = i;
                return all;
            }
            if (num == 1)
            {
                return new int[] { (int)RangeInt(eng, 0L, (long)(count - 1), false) };
            }
            bool complement = (num > (count / 2));
            int target = complement ? (count - num) : num;
            bool[] picked = new bool[count];
            long maxIdx = (long)(count - 1);
            for (int i = 0; i < target; i++)
            {
                int randIdx = (int)RangeInt(eng, 0L, maxIdx, false);
                int attempts = 0;
                while (picked[randIdx])
                {
                    if (++attempts > 50)
                    {
                        throw new PhpBrokenEngineException("Failed to generate an acceptable random number in 50 attempts");
                    }
                    randIdx = (int)RangeInt(eng, 0L, maxIdx, false);
                }
                picked[randIdx] = true;
            }
            int[] result = new int[num];
            int rPos = 0;
            for (int i = 0; i < count; i++)
            {
                if (picked[i] != complement)
                {
                    result[rPos++] = i;
                }
            }
            return result;
        }

        public static byte[] PackBoxed(string format, object[] args, Func<object, long> toLong, Func<object, double> toDouble, Func<object, byte[]> toBytes)
        {
            List<byte> outBuf = new List<byte>();
            int argIdx = 0;
            int argCount = (args == null) ? 0 : args.Length;
            int fi = 0;
            int flen = (format == null) ? 0 : format.Length;

            while (fi < flen)
            {
                char code = format[fi++];
                if (code == ' ' || code == '\t' || code == '\r' || code == '\n') continue;
                bool isStar = false;
                int rep = 1;
                if (fi < flen)
                {
                    if (format[fi] == '*')
                    {
                        isStar = true;
                        fi++;
                    }
                    else if (format[fi] >= '0' && format[fi] <= '9')
                    {
                        int start = fi;
                        while (fi < flen && format[fi] >= '0' && format[fi] <= '9') fi++;
                        rep = int.Parse(format.Substring(start, fi - start), CultureInfo.InvariantCulture);
                    }
                }

                if (code == 'a' || code == 'A' || code == 'Z')
                {
                    if (argIdx >= argCount) throw new PhpRandomValueException("pack(): Type " + code + ": not enough arguments");
                    byte[] sb = toBytes(args[argIdx++]);
                    int targetLen = isStar ? (code == 'Z' ? sb.Length + 1 : sb.Length) : rep;
                    byte pad = (code == 'A') ? (byte)0x20 : (byte)0x00;
                    int copyLen = Math.Min(sb.Length, targetLen);
                    if (code == 'Z' && !isStar && targetLen > 0 && copyLen == targetLen) copyLen = targetLen - 1;
                    for (int i = 0; i < copyLen; i++) outBuf.Add(sb[i]);
                    for (int i = copyLen; i < targetLen; i++) outBuf.Add(pad);
                    continue;
                }
                if (code == 'h' || code == 'H')
                {
                    if (argIdx >= argCount) throw new PhpRandomValueException("pack(): Type " + code + ": not enough arguments");
                    byte[] sb = toBytes(args[argIdx++]);
                    int nibbles = isStar ? sb.Length : rep;
                    int idx = 0;
                    while (idx < nibbles)
                    {
                        int n1 = (idx < sb.Length) ? HexVal(sb[idx]) : 0;
                        idx++;
                        int n2 = (idx < nibbles && idx < sb.Length) ? HexVal(sb[idx]) : 0;
                        idx++;
                        if (code == 'h') outBuf.Add((byte)((n2 << 4) | n1));
                        else outBuf.Add((byte)((n1 << 4) | n2));
                    }
                    continue;
                }
                if (code == 'x')
                {
                    int n = isStar ? 0 : rep;
                    for (int i = 0; i < n; i++) outBuf.Add(0);
                    continue;
                }
                if (code == 'X')
                {
                    int n = isStar ? outBuf.Count : rep;
                    if (n > outBuf.Count) throw new PhpRandomValueException("pack(): Type X: outside of string");
                    if (n > 0) outBuf.RemoveRange(outBuf.Count - n, n);
                    continue;
                }
                if (code == '@')
                {
                    int pos = isStar ? 0 : rep;
                    if (pos < outBuf.Count) outBuf.RemoveRange(pos, outBuf.Count - pos);
                    else while (outBuf.Count < pos) outBuf.Add(0);
                    continue;
                }

                int count = isStar ? (argCount - argIdx) : rep;
                if (!isStar && argIdx + count > argCount)
                {
                    throw new PhpRandomValueException("pack(): Type " + code + ": not enough arguments");
                }

                for (int r = 0; r < count; r++)
                {
                    object val = args[argIdx++];
                    switch (code)
                    {
                        case 'c':
                        case 'C':
                            outBuf.Add((byte)toLong(val));
                            break;
                        case 's':
                        case 'S':
                        case 'v':
                        {
                            ushort v = unchecked((ushort)toLong(val));
                            outBuf.Add((byte)v);
                            outBuf.Add((byte)(v >> 8));
                            break;
                        }
                        case 'n':
                        {
                            ushort v = unchecked((ushort)toLong(val));
                            outBuf.Add((byte)(v >> 8));
                            outBuf.Add((byte)v);
                            break;
                        }
                        case 'i':
                        case 'I':
                        case 'l':
                        case 'L':
                        case 'V':
                        {
                            uint v = unchecked((uint)toLong(val));
                            outBuf.Add((byte)v);
                            outBuf.Add((byte)(v >> 8));
                            outBuf.Add((byte)(v >> 16));
                            outBuf.Add((byte)(v >> 24));
                            break;
                        }
                        case 'N':
                        {
                            uint v = unchecked((uint)toLong(val));
                            outBuf.Add((byte)(v >> 24));
                            outBuf.Add((byte)(v >> 16));
                            outBuf.Add((byte)(v >> 8));
                            outBuf.Add((byte)v);
                            break;
                        }
                        case 'q':
                        case 'Q':
                        case 'P':
                        {
                            ulong v = unchecked((ulong)toLong(val));
                            for (int b = 0; b < 8; b++) outBuf.Add((byte)(v >> (b * 8)));
                            break;
                        }
                        case 'J':
                        {
                            ulong v = unchecked((ulong)toLong(val));
                            for (int b = 7; b >= 0; b--) outBuf.Add((byte)(v >> (b * 8)));
                            break;
                        }
                        case 'f':
                        case 'g':
                        case 'G':
                        {
                            float fv = (float)toDouble(val);
                            byte[] fb = BitConverter.GetBytes(fv);
                            if (code == 'G') Array.Reverse(fb);
                            outBuf.AddRange(fb);
                            break;
                        }
                        case 'd':
                        case 'e':
                        case 'E':
                        {
                            double dv = toDouble(val);
                            byte[] db = BitConverter.GetBytes(dv);
                            if (code == 'E') Array.Reverse(db);
                            outBuf.AddRange(db);
                            break;
                        }
                        default:
                            throw new PhpRandomValueException("pack(): Type " + code + ": unknown format code");
                    }
                }
            }
            return outBuf.ToArray();
        }

        public static object[] UnpackBoxed(string format, byte[] data, int offset)
        {
            if (data == null) data = new byte[0];
            if (offset < 0 || offset > data.Length)
            {
                throw new PhpRandomValueException("unpack(): Argument #3 ($offset) must be contained in argument #2 ($string)");
            }
            if (string.IsNullOrEmpty(format)) return new object[0];

            List<object> pairs = new List<object>(); // [keyStringOrLong, valueObject, ...]
            string[] segments = format.Split('/');
            int pos = offset;
            for (int si = 0; si < segments.Length; si++)
            {
                string seg = segments[si];
                if (string.IsNullOrEmpty(seg)) continue;
                int siPos = 0;
                while (siPos < seg.Length && char.IsWhiteSpace(seg[siPos])) siPos++;
                if (siPos >= seg.Length) continue;
                char code = seg[siPos++];
                bool isStar = false;
                int rep = 1;
                bool hasRep = false;
                if (siPos < seg.Length)
                {
                    if (seg[siPos] == '*')
                    {
                        isStar = true;
                        hasRep = true;
                        siPos++;
                    }
                    else if (seg[siPos] >= '0' && seg[siPos] <= '9')
                    {
                        int dStart = siPos;
                        while (siPos < seg.Length && seg[siPos] >= '0' && seg[siPos] <= '9') siPos++;
                        rep = int.Parse(seg.Substring(dStart, siPos - dStart), CultureInfo.InvariantCulture);
                        hasRep = true;
                    }
                }
                string label = seg.Substring(siPos);

                if (code == 'a' || code == 'A' || code == 'Z')
                {
                    int avail = data.Length - pos;
                    int take = isStar ? avail : Math.Min(rep, avail);
                    if (!isStar && avail < rep)
                    {
                        throw new PhpRandomValueException("unpack(): Type " + code + ": not enough input values, need " + rep + " values, only " + avail + " left");
                    }
                    int endIdx = pos + take;
                    if (code == 'A')
                    {
                        while (endIdx > pos && (data[endIdx - 1] == 0x20 || data[endIdx - 1] == 0x00 || data[endIdx - 1] == 0x09 || data[endIdx - 1] == 0x0A || data[endIdx - 1] == 0x0D || data[endIdx - 1] == 0x0B))
                        {
                            endIdx--;
                        }
                    }
                    else if (code == 'Z')
                    {
                        int z = pos;
                        while (z < endIdx && data[z] != 0) z++;
                        endIdx = z;
                    }
                    byte[] slice = new byte[endIdx - pos];
                    if (slice.Length > 0) Buffer.BlockCopy(data, pos, slice, 0, slice.Length);
                    pos += take;
                    object k = string.IsNullOrEmpty(label) ? (object)1L : (object)label;
                    pairs.Add(k);
                    pairs.Add(slice);
                    continue;
                }
                if (code == 'h' || code == 'H')
                {
                    int availNib = (data.Length - pos) * 2;
                    int nibs = isStar ? availNib : rep;
                    if (!isStar && availNib < nibs)
                    {
                        throw new PhpRandomValueException("unpack(): Type " + code + ": not enough input values, need " + ((nibs + 1) / 2) + " values, only " + (data.Length - pos) + " left");
                    }
                    StringBuilder hs = new StringBuilder(nibs);
                    const string hex = "0123456789abcdef";
                    int done = 0;
                    while (done < nibs && pos < data.Length)
                    {
                        byte b = data[pos++];
                        if (code == 'h')
                        {
                            hs.Append(hex[b & 0x0F]);
                            done++;
                            if (done < nibs) { hs.Append(hex[(b >> 4) & 0x0F]); done++; }
                        }
                        else
                        {
                            hs.Append(hex[(b >> 4) & 0x0F]);
                            done++;
                            if (done < nibs) { hs.Append(hex[b & 0x0F]); done++; }
                        }
                    }
                    object k = string.IsNullOrEmpty(label) ? (object)1L : (object)label;
                    pairs.Add(k);
                    pairs.Add(Encoding.ASCII.GetBytes(hs.ToString()));
                    continue;
                }
                if (code == 'x')
                {
                    int n = isStar ? (data.Length - pos) : rep;
                    if (pos + n > data.Length) throw new PhpRandomValueException("unpack(): Type x: not enough input");
                    pos += n;
                    continue;
                }
                if (code == 'X')
                {
                    int n = isStar ? pos : rep;
                    if (n > pos) throw new PhpRandomValueException("unpack(): Type X: outside of string");
                    pos -= n;
                    continue;
                }
                if (code == '@')
                {
                    int target = isStar ? 0 : rep;
                    if (target > data.Length) throw new PhpRandomValueException("unpack(): Type @: outside of string");
                    pos = target;
                    continue;
                }

                int elemSize = UnpackElemSize(code);
                if (elemSize <= 0)
                {
                    throw new PhpRandomValueException("unpack(): Invalid format type " + code);
                }
                int maxItems = (data.Length - pos) / elemSize;
                int count = isStar ? maxItems : rep;
                if (!isStar && count > maxItems)
                {
                    throw new PhpRandomValueException("unpack(): Type " + code + ": not enough input values, need " + (count * elemSize) + " values, only " + (data.Length - pos) + " left");
                }
                bool multiKey = (hasRep && (isStar || rep != 1)) || string.IsNullOrEmpty(label);
                for (int r = 0; r < count; r++)
                {
                    object val = UnpackOne(code, data, pos);
                    pos += elemSize;
                    object keyObj;
                    if (string.IsNullOrEmpty(label))
                    {
                        keyObj = (long)(r + 1);
                    }
                    else if (multiKey)
                    {
                        keyObj = label + (r + 1).ToString(CultureInfo.InvariantCulture);
                    }
                    else
                    {
                        keyObj = label;
                    }
                    pairs.Add(keyObj);
                    pairs.Add(val);
                }
            }
            return pairs.ToArray();
        }

        private static int UnpackElemSize(char code)
        {
            switch (code)
            {
                case 'c': case 'C': return 1;
                case 's': case 'S': case 'n': case 'v': return 2;
                case 'i': case 'I': case 'l': case 'L': case 'N': case 'V': case 'f': case 'g': case 'G': return 4;
                case 'q': case 'Q': case 'J': case 'P': case 'd': case 'e': case 'E': return 8;
                default: return 0;
            }
        }

        private static object UnpackOne(char code, byte[] d, int p)
        {
            switch (code)
            {
                case 'c': return (long)(sbyte)d[p];
                case 'C': return (long)d[p];
                case 's': return (long)(short)(d[p] | (d[p + 1] << 8));
                case 'S':
                case 'v': return (long)(ushort)(d[p] | (d[p + 1] << 8));
                case 'n': return (long)(ushort)((d[p] << 8) | d[p + 1]);
                case 'i':
                case 'l': return (long)(int)(d[p] | (d[p + 1] << 8) | (d[p + 2] << 16) | (d[p + 3] << 24));
                case 'I':
                case 'L':
                case 'V': return (long)(uint)(d[p] | (d[p + 1] << 8) | (d[p + 2] << 16) | (d[p + 3] << 24));
                case 'N': return (long)(uint)((d[p] << 24) | (d[p + 1] << 16) | (d[p + 2] << 8) | d[p + 3]);
                case 'q':
                {
                    ulong u = 0;
                    for (int b = 0; b < 8; b++) u |= ((ulong)d[p + b]) << (b * 8);
                    return unchecked((long)u);
                }
                case 'Q':
                case 'P':
                {
                    ulong u = 0;
                    for (int b = 0; b < 8; b++) u |= ((ulong)d[p + b]) << (b * 8);
                    return unchecked((long)u);
                }
                case 'J':
                {
                    ulong u = 0;
                    for (int b = 0; b < 8; b++) u = (u << 8) | d[p + b];
                    return unchecked((long)u);
                }
                case 'f':
                case 'g':
                {
                    return (double)BitConverter.ToSingle(d, p);
                }
                case 'G':
                {
                    byte[] tmp = new byte[] { d[p + 3], d[p + 2], d[p + 1], d[p] };
                    return (double)BitConverter.ToSingle(tmp, 0);
                }
                case 'd':
                case 'e':
                {
                    return BitConverter.ToDouble(d, p);
                }
                case 'E':
                {
                    byte[] tmp = new byte[8];
                    for (int b = 0; b < 8; b++) tmp[b] = d[p + 7 - b];
                    return BitConverter.ToDouble(tmp, 0);
                }
                default: return 0L;
            }
        }

        private static int HexVal(byte b)
        {
            if (b >= '0' && b <= '9') return b - '0';
            if (b >= 'a' && b <= 'f') return b - 'a' + 10;
            if (b >= 'A' && b <= 'F') return b - 'A' + 10;
            return 0;
        }
    }
}
'@
        if (-not ('AllPhp.RandomRuntime.PhpRandomOps' -as [type])) {
            Import-AllPhpCachedTypeBlock 'random' $script:ALLPhpRandomCsCode
        }
