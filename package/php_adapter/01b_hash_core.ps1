        $script:ALLPhpHashCsPart1 = @'
using System;
using System.Collections.Generic;
using System.Text;

namespace AllPhp.HashRuntime
{
    public abstract class PhpHasher
    {
        public abstract string AlgoName { get; }
        public abstract int DigestSize { get; }
        public abstract int BlockSize { get; }
        public abstract bool IsCrypto { get; }
        public abstract void Update(byte[] data, int offset, int count);
        public abstract byte[] Final();
        public abstract PhpHasher CloneState();
        public virtual string SerializeAlgoName { get { return AlgoName; } }
        public virtual object[] SerializeState() { return null; }
        public virtual int SerializeMagic() { return 2; }
        public virtual int UnserializeState(object[] items) { return -1; }
    }

    public sealed class PhpHashContextState
    {
        public string Algo;
        public int Flags;
        public bool IsFinalized;
        public PhpHasher Inner;
        public byte[] HmacOuterPad;

        public void Update(byte[] data, int offset, int count)
        {
            if (IsFinalized) throw new InvalidOperationException("Context already finalized");
            if (count > 0) Inner.Update(data, offset, count);
        }

        public byte[] Final(bool rawOutput)
        {
            if (IsFinalized) throw new InvalidOperationException("Context already finalized");
            IsFinalized = true;
            byte[] digest = Inner.Final();
            if (HmacOuterPad != null)
            {
                PhpHasher outer = HashEngine.CreateRawHasher(Algo, false, 0, null);
                outer.Update(HmacOuterPad, 0, HmacOuterPad.Length);
                outer.Update(digest, 0, digest.Length);
                digest = outer.Final();
                Array.Clear(HmacOuterPad, 0, HmacOuterPad.Length);
            }
            if (rawOutput) return digest;
            return Encoding.ASCII.GetBytes(HashEngine.ToHexLower(digest));
        }

        public PhpHashContextState Clone()
        {
            if (IsFinalized) throw new InvalidOperationException("Cannot clone a finalized HashContext");
            var c = new PhpHashContextState();
            c.Algo = Algo;
            c.Flags = Flags;
            c.IsFinalized = false;
            c.Inner = Inner.CloneState();
            if (HmacOuterPad != null)
            {
                c.HmacOuterPad = new byte[HmacOuterPad.Length];
                Buffer.BlockCopy(HmacOuterPad, 0, c.HmacOuterPad, 0, HmacOuterPad.Length);
            }
            return c;
        }
    }

    public static partial class HashEngine
    {
        public static readonly string[] AllAlgos = new string[]
        {
            "md2","md4","md5","sha1","sha224","sha256","sha384","sha512/224","sha512/256","sha512",
            "sha3-224","sha3-256","sha3-384","sha3-512","ripemd128","ripemd160","ripemd256","ripemd320",
            "whirlpool","tiger128,3","tiger160,3","tiger192,3","tiger128,4","tiger160,4","tiger192,4",
            "snefru","snefru256","gost","gost-crypto","adler32","crc32","crc32b","crc32c",
            "fnv132","fnv1a32","fnv164","fnv1a64","joaat","murmur3a","murmur3c","murmur3f",
            "xxh32","xxh64","xxh3","xxh128",
            "haval128,3","haval160,3","haval192,3","haval224,3","haval256,3",
            "haval128,4","haval160,4","haval192,4","haval224,4","haval256,4",
            "haval128,5","haval160,5","haval192,5","haval224,5","haval256,5"
        };

        public static readonly string[] HmacAlgos = new string[]
        {
            "md2","md4","md5","sha1","sha224","sha256","sha384","sha512/224","sha512/256","sha512",
            "sha3-224","sha3-256","sha3-384","sha3-512","ripemd128","ripemd160","ripemd256","ripemd320",
            "whirlpool","tiger128,3","tiger160,3","tiger192,3","tiger128,4","tiger160,4","tiger192,4",
            "snefru","snefru256","gost","gost-crypto",
            "haval128,3","haval160,3","haval192,3","haval224,3","haval256,3",
            "haval128,4","haval160,4","haval192,4","haval224,4","haval256,4",
            "haval128,5","haval160,5","haval192,5","haval224,5","haval256,5"
        };

        private static readonly HashSet<string> ValidAlgoSet = BuildSet(AllAlgos);
        private static readonly HashSet<string> CryptoAlgoSet = BuildSet(HmacAlgos);

        private static HashSet<string> BuildSet(string[] items)
        {
            var s = new HashSet<string>(StringComparer.Ordinal);
            for (int i = 0; i < items.Length; i++) s.Add(items[i]);
            return s;
        }

        public static string NormalizeAlgo(string algo)
        {
            if (algo == null) return "";
            char[] c = algo.ToCharArray();
            for (int i = 0; i < c.Length; i++)
            {
                if (c[i] >= 'A' && c[i] <= 'Z') c[i] = (char)(c[i] + 32);
            }
            return new string(c);
        }

        public static bool IsValidAlgo(string algo)
        {
            return ValidAlgoSet.Contains(NormalizeAlgo(algo));
        }

        public static bool IsCryptoAlgo(string algo)
        {
            return CryptoAlgoSet.Contains(NormalizeAlgo(algo));
        }

        public static int GetDigestSize(string algo)
        {
            PhpHasher h = CreateRawHasher(algo, false, 0, null);
            return h.DigestSize;
        }

        public static int GetBlockSize(string algo)
        {
            PhpHasher h = CreateRawHasher(algo, false, 0, null);
            return h.BlockSize;
        }

        public static string ToHexLower(byte[] bytes)
        {
            char[] hex = new char[bytes.Length * 2];
            const string digits = "0123456789abcdef";
            for (int i = 0; i < bytes.Length; i++)
            {
                byte b = bytes[i];
                hex[i * 2] = digits[(b >> 4) & 0xF];
                hex[i * 2 + 1] = digits[b & 0xF];
            }
            return new string(hex);
        }

        public static bool ConstantTimeEquals(byte[] a, byte[] b)
        {
            if (a == null || b == null || a.Length != b.Length) return false;
            int diff = 0;
            for (int i = 0; i < a.Length; i++)
            {
                diff |= (a[i] ^ b[i]);
            }
            return diff == 0;
        }

        public static PhpHashContextState CreateContext(string algo, int flags, byte[] hmacKey, bool hasSeed, ulong seed, byte[] secret)
        {
            string norm = NormalizeAlgo(algo);
            PhpHasher inner = CreateRawHasher(norm, hasSeed, seed, secret);
            var ctx = new PhpHashContextState();
            ctx.Algo = norm;
            ctx.Flags = flags;
            ctx.IsFinalized = false;
            ctx.Inner = inner;
            if ((flags & 1) != 0)
            {
                int bs = inner.BlockSize;
                byte[] k = hmacKey ?? new byte[0];
                if (k.Length > bs)
                {
                    PhpHasher kh = CreateRawHasher(norm, false, 0, null);
                    kh.Update(k, 0, k.Length);
                    k = kh.Final();
                }
                byte[] ipad = new byte[bs];
                byte[] opad = new byte[bs];
                for (int i = 0; i < bs; i++)
                {
                    byte kb = (i < k.Length) ? k[i] : (byte)0;
                    ipad[i] = (byte)(kb ^ 0x36);
                    opad[i] = (byte)(kb ^ 0x5c);
                }
                inner.Update(ipad, 0, bs);
                Array.Clear(ipad, 0, bs);
                ctx.HmacOuterPad = opad;
            }
            return ctx;
        }

        public static byte[] ComputeOnce(string algo, byte[] data, bool rawOutput, bool hasSeed, ulong seed, byte[] secret)
        {
            PhpHashContextState ctx = CreateContext(algo, 0, null, hasSeed, seed, secret);
            if (data != null && data.Length > 0) ctx.Update(data, 0, data.Length);
            return ctx.Final(rawOutput);
        }

        public static byte[] ComputeHmac(string algo, byte[] data, byte[] key, bool rawOutput)
        {
            PhpHashContextState ctx = CreateContext(algo, 1, key, false, 0, null);
            if (data != null && data.Length > 0) ctx.Update(data, 0, data.Length);
            return ctx.Final(rawOutput);
        }

        public static byte[] ComputeHkdf(string algo, byte[] ikm, int length, byte[] info, byte[] salt)
        {
            string norm = NormalizeAlgo(algo);
            int digestLen = GetDigestSize(norm);
            if (length == 0) length = digestLen;
            byte[] actualSalt = (salt == null || salt.Length == 0) ? new byte[digestLen] : salt;
            byte[] prk = ComputeHmac(norm, ikm, actualSalt, true);
            byte[] okm = new byte[length];
            byte[] prevT = new byte[0];
            int filled = 0;
            byte counter = 1;
            int infoLen = (info != null) ? info.Length : 0;
            while (filled < length)
            {
                PhpHashContextState c = CreateContext(norm, 1, prk, false, 0, null);
                if (prevT.Length > 0) c.Update(prevT, 0, prevT.Length);
                if (infoLen > 0) c.Update(info, 0, infoLen);
                c.Update(new byte[] { counter }, 0, 1);
                prevT = c.Final(true);
                int take = Math.Min(prevT.Length, length - filled);
                Buffer.BlockCopy(prevT, 0, okm, filled, take);
                filled += take;
                counter++;
            }
            return okm;
        }

        public static byte[] ComputePbkdf2(string algo, byte[] password, byte[] salt, int iterations, int length, bool rawOutput)
        {
            string norm = NormalizeAlgo(algo);
            int digestLen = GetDigestSize(norm);
            if (length == 0) length = rawOutput ? digestLen : (digestLen * 2);
            int rawBytesNeeded = rawOutput ? length : ((length + 1) / 2);
            byte[] rawOut = new byte[rawBytesNeeded];
            byte[] uBuf = new byte[digestLen];
            byte[] tBuf = new byte[digestLen];
            byte[] blockBe = new byte[4];
            int saltLen = (salt != null) ? salt.Length : 0;
            int filled = 0;
            uint blockIdx = 1;

            // Precompute HMAC ipad/opad base state for fast cloning per iteration
            PhpHashContextState baseHmac = CreateContext(norm, 1, password, false, 0, null);
            while (filled < rawBytesNeeded)
            {
                blockBe[0] = (byte)(blockIdx >> 24);
                blockBe[1] = (byte)(blockIdx >> 16);
                blockBe[2] = (byte)(blockIdx >> 8);
                blockBe[3] = (byte)(blockIdx);

                PhpHashContextState c1 = baseHmac.Clone();
                if (saltLen > 0) c1.Update(salt, 0, saltLen);
                c1.Update(blockBe, 0, 4);
                uBuf = c1.Final(true);
                Buffer.BlockCopy(uBuf, 0, tBuf, 0, digestLen);

                for (int it = 1; it < iterations; it++)
                {
                    PhpHashContextState ci = baseHmac.Clone();
                    ci.Update(uBuf, 0, digestLen);
                    uBuf = ci.Final(true);
                    for (int k = 0; k < digestLen; k++) tBuf[k] ^= uBuf[k];
                }

                int take = Math.Min(digestLen, rawBytesNeeded - filled);
                Buffer.BlockCopy(tBuf, 0, rawOut, filled, take);
                filled += take;
                blockIdx++;
            }

            if (rawOutput) return rawOut;
            byte[] hexBytes = new byte[length];
            const string digits = "0123456789abcdef";
            for (int i = 0; i < length; i++)
            {
                byte b = rawOut[i >> 1];
                int nib = ((i & 1) == 0) ? ((b >> 4) & 0xF) : (b & 0xF);
                hexBytes[i] = (byte)digits[nib];
            }
            return hexBytes;
        }

        private static uint RotL32(uint x, int n) { return (x << n) | (x >> (32 - n)); }
        private static uint RotR32(uint x, int n) { return (x >> n) | (x << (32 - n)); }
        private static ulong RotL64(ulong x, int n) { return (x << n) | (x >> (64 - n)); }
        private static ulong RotR64(ulong x, int n) { return (x >> n) | (x << (64 - n)); }

        private static bool TryReadInt32(object[] items, int idx, out uint val)
        {
            val = 0;
            if (items == null || idx < 0 || idx >= items.Length) return false;
            object o = items[idx];
            if (o is int) { val = unchecked((uint)(int)o); return true; }
            if (o is long) { val = unchecked((uint)(long)o); return true; }
            if (o is uint) { val = (uint)o; return true; }
            return false;
        }
        private static bool TryReadSignedInt(object[] items, int idx, out int val)
        {
            val = 0;
            if (items == null || idx < 0 || idx >= items.Length) return false;
            object o = items[idx];
            if (o is int) { val = (int)o; return true; }
            if (o is long)
            {
                long lv = (long)o;
                if (lv < int.MinValue || lv > int.MaxValue) return false;
                val = (int)lv;
                return true;
            }
            return false;
        }
        private static bool TryReadBytes(object[] items, int idx, int exactLen, out byte[] val)
        {
            val = null;
            if (items == null || idx < 0 || idx >= items.Length) return false;
            byte[] b = items[idx] as byte[];
            if (b == null || b.Length != exactLen) return false;
            val = b;
            return true;
        }
        private static void PackU64LE(ulong v, object[] dst, int idx)
        {
            dst[idx] = unchecked((int)(uint)v);
            dst[idx + 1] = unchecked((int)(uint)(v >> 32));
        }
        private static bool TryReadU64LE(object[] items, int idx, out ulong val)
        {
            val = 0;
            uint lo, hi;
            if (!TryReadInt32(items, idx, out lo) || !TryReadInt32(items, idx + 1, out hi)) return false;
            val = (ulong)lo | ((ulong)hi << 32);
            return true;
        }

        private static uint ReadUInt32LE(byte[] b, int o)
        {
            return (uint)b[o] | ((uint)b[o + 1] << 8) | ((uint)b[o + 2] << 16) | ((uint)b[o + 3] << 24);
        }
        private static uint ReadUInt32BE(byte[] b, int o)
        {
            return ((uint)b[o] << 24) | ((uint)b[o + 1] << 16) | ((uint)b[o + 2] << 8) | (uint)b[o + 3];
        }
        private static ulong ReadUInt64LE(byte[] b, int o)
        {
            return (ulong)b[o] | ((ulong)b[o + 1] << 8) | ((ulong)b[o + 2] << 16) | ((ulong)b[o + 3] << 24) |
                   ((ulong)b[o + 4] << 32) | ((ulong)b[o + 5] << 40) | ((ulong)b[o + 6] << 48) | ((ulong)b[o + 7] << 56);
        }
        private static ulong ReadUInt64BE(byte[] b, int o)
        {
            return ((ulong)b[o] << 56) | ((ulong)b[o + 1] << 48) | ((ulong)b[o + 2] << 40) | ((ulong)b[o + 3] << 32) |
                   ((ulong)b[o + 4] << 24) | ((ulong)b[o + 5] << 16) | ((ulong)b[o + 6] << 8) | (ulong)b[o + 7];
        }
        private static void WriteUInt32LE(uint v, byte[] b, int o)
        {
            b[o] = (byte)v; b[o + 1] = (byte)(v >> 8); b[o + 2] = (byte)(v >> 16); b[o + 3] = (byte)(v >> 24);
        }
        private static void WriteUInt32BE(uint v, byte[] b, int o)
        {
            b[o] = (byte)(v >> 24); b[o + 1] = (byte)(v >> 16); b[o + 2] = (byte)(v >> 8); b[o + 3] = (byte)v;
        }
        private static void WriteUInt64LE(ulong v, byte[] b, int o)
        {
            b[o] = (byte)v; b[o + 1] = (byte)(v >> 8); b[o + 2] = (byte)(v >> 16); b[o + 3] = (byte)(v >> 24);
            b[o + 4] = (byte)(v >> 32); b[o + 5] = (byte)(v >> 40); b[o + 6] = (byte)(v >> 48); b[o + 7] = (byte)(v >> 56);
        }
        private static void WriteUInt64BE(ulong v, byte[] b, int o)
        {
            b[o] = (byte)(v >> 56); b[o + 1] = (byte)(v >> 48); b[o + 2] = (byte)(v >> 40); b[o + 3] = (byte)(v >> 32);
            b[o + 4] = (byte)(v >> 24); b[o + 5] = (byte)(v >> 16); b[o + 6] = (byte)(v >> 8); b[o + 7] = (byte)v;
        }

        // ---- MD2 ----
        private sealed class Md2Hasher : PhpHasher
        {
            private static readonly byte[] S = new byte[] {
                41,46,67,201,162,216,124,1,61,54,84,161,236,240,6,19,
                98,167,5,243,192,199,115,140,152,147,43,217,188,76,130,202,
                30,155,87,60,253,212,224,22,103,66,111,24,138,23,229,18,
                190,78,196,214,218,158,222,73,160,251,245,142,187,47,238,122,
                169,104,121,145,21,178,7,63,148,194,16,137,11,34,95,33,
                128,127,93,154,90,144,50,39,53,62,204,231,191,247,151,3,
                255,25,48,179,72,165,181,209,215,94,146,42,172,86,170,198,
                79,184,56,210,150,164,125,182,118,252,107,226,156,116,4,241,
                69,157,112,89,100,113,135,32,134,91,207,101,230,45,168,2,
                27,96,37,173,174,176,185,246,28,70,97,105,52,64,126,15,
                85,71,163,35,221,81,175,58,195,92,249,206,186,197,234,38,
                44,83,13,110,133,40,132,9,211,223,205,244,65,129,77,82,
                106,220,55,200,108,193,171,250,36,225,123,8,12,189,177,74,
                120,136,149,139,227,99,232,109,233,203,213,254,59,0,29,57,
                242,239,183,14,102,88,208,228,166,119,114,248,235,117,75,10,
                49,68,80,180,143,237,31,26,219,153,141,51,159,17,131,20
            };
            private byte[] state = new byte[48];
            private byte[] cksum = new byte[16];
            private byte[] buffer = new byte[16];
            private int inBuffer = 0;

            public override string AlgoName { get { return "md2"; } }
            public override int DigestSize { get { return 16; } }
            public override int BlockSize { get { return 16; } }
            public override bool IsCrypto { get { return true; } }

            private void Transform(byte[] block, int off)
            {
                int l = cksum[15];
                for (int i = 0; i < 16; i++)
                {
                    byte b = block[off + i];
                    state[16 + i] = b;
                    state[32 + i] = (byte)(b ^ state[i]);
                    l = cksum[i] ^= S[b ^ l];
                }
                int t = 0;
                for (int i = 0; i < 18; i++)
                {
                    for (int j = 0; j < 48; j++)
                    {
                        t = state[j] ^= S[t];
                    }
                    t = (t + i) & 0xFF;
                }
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int pos = offset;
                int rem = count;
                if (inBuffer > 0)
                {
                    int take = Math.Min(16 - inBuffer, rem);
                    Buffer.BlockCopy(data, pos, buffer, inBuffer, take);
                    inBuffer += take; pos += take; rem -= take;
                    if (inBuffer == 16) { Transform(buffer, 0); inBuffer = 0; }
                }
                while (rem >= 16) { Transform(data, pos); pos += 16; rem -= 16; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, buffer, 0, rem); inBuffer = rem; }
            }

            public override byte[] Final()
            {
                byte pad = (byte)(16 - inBuffer);
                for (int i = inBuffer; i < 16; i++) buffer[i] = pad;
                Transform(buffer, 0);
                // Last block uses checksum with checksum update; save cksum first
                byte[] ck = new byte[16];
                Buffer.BlockCopy(cksum, 0, ck, 0, 16);
                Transform(ck, 0);
                byte[] res = new byte[16];
                Buffer.BlockCopy(state, 0, res, 0, 16);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Md2Hasher();
                Buffer.BlockCopy(state, 0, c.state, 0, 48);
                Buffer.BlockCopy(cksum, 0, c.cksum, 0, 16);
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 16);
                c.inBuffer = inBuffer;
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] s = new byte[48]; Buffer.BlockCopy(state, 0, s, 0, 48);
                byte[] k = new byte[16]; Buffer.BlockCopy(cksum, 0, k, 0, 16);
                byte[] b = new byte[16]; Buffer.BlockCopy(buffer, 0, b, 0, 16);
                return new object[] { s, k, b, inBuffer };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 4) return -1;
                byte[] s, k, b; int ib;
                if (!TryReadBytes(items, 0, 48, out s) || !TryReadBytes(items, 1, 16, out k) || !TryReadBytes(items, 2, 16, out b) || !TryReadSignedInt(items, 3, out ib)) return -1024;
                if (ib < 0 || ib >= 16) return -2000;
                Buffer.BlockCopy(s, 0, state, 0, 48);
                Buffer.BlockCopy(k, 0, cksum, 0, 16);
                Buffer.BlockCopy(b, 0, buffer, 0, 16);
                inBuffer = ib;
                return 0;
            }
        }

        // ---- MD4 ----
        private sealed class Md4Hasher : PhpHasher
        {
            private uint[] state = new uint[] { 0x67452301u, 0xefcdab89u, 0x98badcfeu, 0x10325476u };
            private ulong countBits = 0;
            private byte[] buffer = new byte[64];

            public override string AlgoName { get { return "md4"; } }
            public override int DigestSize { get { return 16; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private static uint F(uint x, uint y, uint z) { return (x & y) | (~x & z); }
            private static uint G(uint x, uint y, uint z) { return (x & y) | (x & z) | (y & z); }
            private static uint H(uint x, uint y, uint z) { return x ^ y ^ z; }

            private void Transform(byte[] block, int off)
            {
                uint a = state[0], b = state[1], c = state[2], d = state[3];
                uint[] x = new uint[16];
                for (int i = 0; i < 16; i++) x[i] = ReadUInt32LE(block, off + i * 4);

                a = RotL32(a + F(b, c, d) + x[0], 3); d = RotL32(d + F(a, b, c) + x[1], 7); c = RotL32(c + F(d, a, b) + x[2], 11); b = RotL32(b + F(c, d, a) + x[3], 19);
                a = RotL32(a + F(b, c, d) + x[4], 3); d = RotL32(d + F(a, b, c) + x[5], 7); c = RotL32(c + F(d, a, b) + x[6], 11); b = RotL32(b + F(c, d, a) + x[7], 19);
                a = RotL32(a + F(b, c, d) + x[8], 3); d = RotL32(d + F(a, b, c) + x[9], 7); c = RotL32(c + F(d, a, b) + x[10], 11); b = RotL32(b + F(c, d, a) + x[11], 19);
                a = RotL32(a + F(b, c, d) + x[12], 3); d = RotL32(d + F(a, b, c) + x[13], 7); c = RotL32(c + F(d, a, b) + x[14], 11); b = RotL32(b + F(c, d, a) + x[15], 19);

                a = RotL32(a + G(b, c, d) + x[0] + 0x5a827999u, 3); d = RotL32(d + G(a, b, c) + x[4] + 0x5a827999u, 5); c = RotL32(c + G(d, a, b) + x[8] + 0x5a827999u, 9); b = RotL32(b + G(c, d, a) + x[12] + 0x5a827999u, 13);
                a = RotL32(a + G(b, c, d) + x[1] + 0x5a827999u, 3); d = RotL32(d + G(a, b, c) + x[5] + 0x5a827999u, 5); c = RotL32(c + G(d, a, b) + x[9] + 0x5a827999u, 9); b = RotL32(b + G(c, d, a) + x[13] + 0x5a827999u, 13);
                a = RotL32(a + G(b, c, d) + x[2] + 0x5a827999u, 3); d = RotL32(d + G(a, b, c) + x[6] + 0x5a827999u, 5); c = RotL32(c + G(d, a, b) + x[10] + 0x5a827999u, 9); b = RotL32(b + G(c, d, a) + x[14] + 0x5a827999u, 13);
                a = RotL32(a + G(b, c, d) + x[3] + 0x5a827999u, 3); d = RotL32(d + G(a, b, c) + x[7] + 0x5a827999u, 5); c = RotL32(c + G(d, a, b) + x[11] + 0x5a827999u, 9); b = RotL32(b + G(c, d, a) + x[15] + 0x5a827999u, 13);

                a = RotL32(a + H(b, c, d) + x[0] + 0x6ed9eba1u, 3); d = RotL32(d + H(a, b, c) + x[8] + 0x6ed9eba1u, 9); c = RotL32(c + H(d, a, b) + x[4] + 0x6ed9eba1u, 11); b = RotL32(b + H(c, d, a) + x[12] + 0x6ed9eba1u, 15);
                a = RotL32(a + H(b, c, d) + x[2] + 0x6ed9eba1u, 3); d = RotL32(d + H(a, b, c) + x[10] + 0x6ed9eba1u, 9); c = RotL32(c + H(d, a, b) + x[6] + 0x6ed9eba1u, 11); b = RotL32(b + H(c, d, a) + x[14] + 0x6ed9eba1u, 15);
                a = RotL32(a + H(b, c, d) + x[1] + 0x6ed9eba1u, 3); d = RotL32(d + H(a, b, c) + x[9] + 0x6ed9eba1u, 9); c = RotL32(c + H(d, a, b) + x[5] + 0x6ed9eba1u, 11); b = RotL32(b + H(c, d, a) + x[13] + 0x6ed9eba1u, 15);
                a = RotL32(a + H(b, c, d) + x[3] + 0x6ed9eba1u, 3); d = RotL32(d + H(a, b, c) + x[11] + 0x6ed9eba1u, 9); c = RotL32(c + H(d, a, b) + x[7] + 0x6ed9eba1u, 11); b = RotL32(b + H(c, d, a) + x[15] + 0x6ed9eba1u, 15);

                state[0] += a; state[1] += b; state[2] += c; state[3] += d;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countBits >> 3) & 63UL);
                countBits += (ulong)count << 3;
                int partLen = 64 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Transform(buffer, 0);
                        i = partLen;
                    }
                    while (i + 63 < count) { Transform(data, offset + i); i += 64; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                byte[] bits = new byte[8];
                WriteUInt64LE(countBits, bits, 0);
                int index = (int)((countBits >> 3) & 63UL);
                int padLen = (index < 56) ? (56 - index) : (120 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bits, 0, 8);
                byte[] res = new byte[16];
                for (int i = 0; i < 4; i++) WriteUInt32LE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Md4Hasher();
                Buffer.BlockCopy(state, 0, c.state, 0, 16);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[7];
                for (int i = 0; i < 4; i++) res[i] = unchecked((int)state[i]);
                PackU64LE(countBits, res, 4);
                res[6] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 7) return -1;
                uint[] st = new uint[4]; ulong cb; byte[] b;
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                if (!TryReadU64LE(items, 4, out cb) || !TryReadBytes(items, 6, 64, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, 16);
                countBits = cb;
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- MD5 ----
        private sealed class Md5Hasher : PhpHasher
        {
            private static readonly int[] Shifts = new int[] {
                7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
                5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
                4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
                6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21
            };
            private static readonly uint[] K = new uint[] {
                0xd76aa478u,0xe8c7b756u,0x242070dbu,0xc1bdceeeu,0xf57c0fafu,0x4787c62au,0xa8304613u,0xfd469501u,
                0x698098d8u,0x8b44f7afu,0xffff5bb1u,0x895cd7beu,0x6b901122u,0xfd987193u,0xa679438eu,0x49b40821u,
                0xf61e2562u,0xc040b340u,0x265e5a51u,0xe9b6c7aau,0xd62f105du,0x02441453u,0xd8a1e681u,0xe7d3fbc8u,
                0x21e1cde6u,0xc33707d6u,0xf4d50d87u,0x455a14edu,0xa9e3e905u,0xfcefa3f8u,0x676f02d9u,0x8d2a4c8au,
                0xfffa3942u,0x8771f681u,0x6d9d6122u,0xfde5380cu,0xa4beea44u,0x4bdecfa9u,0xf6bb4b60u,0xbebfbc70u,
                0x289b7ec6u,0xeaa127fau,0xd4ef3085u,0x04881d05u,0xd9d4d039u,0xe6db99e5u,0x1fa27cf8u,0xc4ac5665u,
                0xf4292244u,0x432aff97u,0xab9423a7u,0xfc93a039u,0x655b59c3u,0x8f0ccc92u,0xffeff47du,0x85845dd1u,
                0x6fa87e4fu,0xfe2ce6e0u,0xa3014314u,0x4e0811a1u,0xf7537e82u,0xbd3af235u,0x2ad7d2bbu,0xeb86d391u
            };
            private uint[] state = new uint[] { 0x67452301u, 0xefcdab89u, 0x98badcfeu, 0x10325476u };
            private ulong countBits = 0;
            private byte[] buffer = new byte[64];

            public override string AlgoName { get { return "md5"; } }
            public override int DigestSize { get { return 16; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private void Transform(byte[] block, int off)
            {
                uint[] x = new uint[16];
                for (int i = 0; i < 16; i++) x[i] = ReadUInt32LE(block, off + i * 4);
                uint a = state[0], b = state[1], c = state[2], d = state[3];
                for (int i = 0; i < 64; i++)
                {
                    uint f;
                    int g;
                    if (i < 16) { f = (b & c) | ((~b) & d); g = i; }
                    else if (i < 32) { f = (d & b) | ((~d) & c); g = (5 * i + 1) & 15; }
                    else if (i < 48) { f = b ^ c ^ d; g = (3 * i + 5) & 15; }
                    else { f = c ^ (b | (~d)); g = (7 * i) & 15; }
                    uint temp = d;
                    d = c;
                    c = b;
                    b = b + RotL32(a + f + K[i] + x[g], Shifts[i]);
                    a = temp;
                }
                state[0] += a; state[1] += b; state[2] += c; state[3] += d;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countBits >> 3) & 63UL);
                countBits += (ulong)count << 3;
                int partLen = 64 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Transform(buffer, 0);
                        i = partLen;
                    }
                    while (i + 63 < count) { Transform(data, offset + i); i += 64; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                byte[] bits = new byte[8];
                WriteUInt64LE(countBits, bits, 0);
                int index = (int)((countBits >> 3) & 63UL);
                int padLen = (index < 56) ? (56 - index) : (120 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bits, 0, 8);
                byte[] res = new byte[16];
                for (int i = 0; i < 4; i++) WriteUInt32LE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Md5Hasher();
                Buffer.BlockCopy(state, 0, c.state, 0, 16);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[23];
                PackU64LE(countBits >> 3, res, 0);
                for (int i = 0; i < 4; i++) res[2 + i] = unchecked((int)state[i]);
                res[6] = b;
                for (int i = 7; i < 23; i++) res[i] = 0;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 23) return -1;
                ulong cBytes; uint[] st = new uint[4]; byte[] b; uint dummy;
                if (!TryReadU64LE(items, 0, out cBytes)) return -1024;
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, 2 + i, out st[i])) return -1024; }
                if (!TryReadBytes(items, 6, 64, out b)) return -1024;
                for (int i = 7; i < 23; i++) { if (!TryReadInt32(items, i, out dummy)) return -1024; }
                countBits = cBytes << 3;
                Buffer.BlockCopy(st, 0, state, 0, 16);
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- SHA-1 ----
        private sealed class Sha1Hasher : PhpHasher
        {
            private uint[] state = new uint[] { 0x67452301u, 0xefcdab89u, 0x98badcfeu, 0x10325476u, 0xc3d2e1f0u };
            private ulong countBits = 0;
            private byte[] buffer = new byte[64];

            public override string AlgoName { get { return "sha1"; } }
            public override int DigestSize { get { return 20; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private void Transform(byte[] block, int off)
            {
                uint[] w = new uint[80];
                for (int i = 0; i < 16; i++) w[i] = ReadUInt32BE(block, off + i * 4);
                for (int i = 16; i < 80; i++) w[i] = RotL32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
                uint a = state[0], b = state[1], c = state[2], d = state[3], e = state[4];
                for (int i = 0; i < 80; i++)
                {
                    uint f, k;
                    if (i < 20) { f = (b & c) | ((~b) & d); k = 0x5a827999u; }
                    else if (i < 40) { f = b ^ c ^ d; k = 0x6ed9eba1u; }
                    else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8f1bbcdcu; }
                    else { f = b ^ c ^ d; k = 0xca62c1d6u; }
                    uint temp = RotL32(a, 5) + f + e + k + w[i];
                    e = d; d = c; c = RotL32(b, 30); b = a; a = temp;
                }
                state[0] += a; state[1] += b; state[2] += c; state[3] += d; state[4] += e;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countBits >> 3) & 63UL);
                countBits += (ulong)count << 3;
                int partLen = 64 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Transform(buffer, 0);
                        i = partLen;
                    }
                    while (i + 63 < count) { Transform(data, offset + i); i += 64; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                byte[] bits = new byte[8];
                WriteUInt64BE(countBits, bits, 0);
                int index = (int)((countBits >> 3) & 63UL);
                int padLen = (index < 56) ? (56 - index) : (120 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bits, 0, 8);
                byte[] res = new byte[20];
                for (int i = 0; i < 5; i++) WriteUInt32BE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Sha1Hasher();
                Buffer.BlockCopy(state, 0, c.state, 0, 20);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[8];
                for (int i = 0; i < 5; i++) res[i] = unchecked((int)state[i]);
                PackU64LE(countBits, res, 5);
                res[7] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 8) return -1;
                uint[] st = new uint[5]; ulong cb; byte[] b;
                for (int i = 0; i < 5; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                if (!TryReadU64LE(items, 5, out cb) || !TryReadBytes(items, 7, 64, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, 20);
                countBits = cb;
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- SHA-224 / SHA-256 ----
        private sealed class Sha256Hasher : PhpHasher
        {
            private static readonly uint[] K = new uint[] {
                0x428a2f98u,0x71374491u,0xb5c0fbcfu,0xe9b5dba5u,0x3956c25bu,0x59f111f1u,0x923f82a4u,0xab1c5ed5u,
                0xd807aa98u,0x12835b01u,0x243185beu,0x550c7dc3u,0x72be5d74u,0x80deb1feu,0x9bdc06a7u,0xc19bf174u,
                0xe49b69c1u,0xefbe4786u,0x0fc19dc6u,0x240ca1ccu,0x2de92c6fu,0x4a7484aau,0x5cb0a9dcu,0x76f988dau,
                0x983e5152u,0xa831c66du,0xb00327c8u,0xbf597fc7u,0xc6e00bf3u,0xd5a79147u,0x06ca6351u,0x14292967u,
                0x27b70a85u,0x2e1b2138u,0x4d2c6dfcu,0x53380d13u,0x650a7354u,0x766a0abbu,0x81c2c92eu,0x92722c85u,
                0xa2bfe8a1u,0xa81a664bu,0xc24b8b70u,0xc76c51a3u,0xd192e819u,0xd6990624u,0xf40e3585u,0x106aa070u,
                0x19a4c116u,0x1e376c08u,0x2748774cu,0x34b0bcb5u,0x391c0cb3u,0x4ed8aa4au,0x5b9cca4fu,0x682e6ff3u,
                0x748f82eeu,0x78a5636fu,0x84c87814u,0x8cc70208u,0x90befffau,0xa4506cebu,0xbef9a3f7u,0xc67178f2u
            };
            private readonly bool is224;
            private uint[] state = new uint[8];
            private ulong countBits = 0;
            private byte[] buffer = new byte[64];

            public Sha256Hasher(bool is224)
            {
                this.is224 = is224;
                if (is224)
                {
                    state[0] = 0xc1059ed8u; state[1] = 0x367cd507u; state[2] = 0x3070dd17u; state[3] = 0xf70e5939u;
                    state[4] = 0xffc00b31u; state[5] = 0x68581511u; state[6] = 0x64f98fa7u; state[7] = 0xbefa4fa4u;
                }
                else
                {
                    state[0] = 0x6a09e667u; state[1] = 0xbb67ae85u; state[2] = 0x3c6ef372u; state[3] = 0xa54ff53au;
                    state[4] = 0x510e527fu; state[5] = 0x9b05688cu; state[6] = 0x1f83d9abu; state[7] = 0x5be0cd19u;
                }
            }

            public override string AlgoName { get { return is224 ? "sha224" : "sha256"; } }
            public override int DigestSize { get { return is224 ? 28 : 32; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private void Transform(byte[] block, int off)
            {
                uint[] w = new uint[64];
                for (int i = 0; i < 16; i++) w[i] = ReadUInt32BE(block, off + i * 4);
                for (int i = 16; i < 64; i++)
                {
                    uint s0 = RotR32(w[i - 15], 7) ^ RotR32(w[i - 15], 18) ^ (w[i - 15] >> 3);
                    uint s1 = RotR32(w[i - 2], 17) ^ RotR32(w[i - 2], 19) ^ (w[i - 2] >> 10);
                    w[i] = w[i - 16] + s0 + w[i - 7] + s1;
                }
                uint a = state[0], b = state[1], c = state[2], d = state[3];
                uint e = state[4], f = state[5], g = state[6], h = state[7];
                for (int i = 0; i < 64; i++)
                {
                    uint S1 = RotR32(e, 6) ^ RotR32(e, 11) ^ RotR32(e, 25);
                    uint ch = (e & f) ^ ((~e) & g);
                    uint t1 = h + S1 + ch + K[i] + w[i];
                    uint S0 = RotR32(a, 2) ^ RotR32(a, 13) ^ RotR32(a, 22);
                    uint maj = (a & b) ^ (a & c) ^ (b & c);
                    uint t2 = S0 + maj;
                    h = g; g = f; f = e; e = d + t1;
                    d = c; c = b; b = a; a = t1 + t2;
                }
                state[0] += a; state[1] += b; state[2] += c; state[3] += d;
                state[4] += e; state[5] += f; state[6] += g; state[7] += h;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countBits >> 3) & 63UL);
                countBits += (ulong)count << 3;
                int partLen = 64 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Transform(buffer, 0);
                        i = partLen;
                    }
                    while (i + 63 < count) { Transform(data, offset + i); i += 64; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                byte[] bits = new byte[8];
                WriteUInt64BE(countBits, bits, 0);
                int index = (int)((countBits >> 3) & 63UL);
                int padLen = (index < 56) ? (56 - index) : (120 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bits, 0, 8);
                int words = is224 ? 7 : 8;
                byte[] res = new byte[words * 4];
                for (int i = 0; i < words; i++) WriteUInt32BE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Sha256Hasher(is224);
                Buffer.BlockCopy(state, 0, c.state, 0, 32);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[11];
                for (int i = 0; i < 8; i++) res[i] = unchecked((int)state[i]);
                PackU64LE(countBits, res, 8);
                res[10] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 11) return -1;
                uint[] st = new uint[8]; ulong cb; byte[] b;
                for (int i = 0; i < 8; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                if (!TryReadU64LE(items, 8, out cb) || !TryReadBytes(items, 10, 64, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, 32);
                countBits = cb;
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- SHA-512 family (sha384, sha512/224, sha512/256, sha512) ----
        private sealed class Sha512Hasher : PhpHasher
        {
            private static readonly ulong[] K = new ulong[] {
                0x428a2f98d728ae22UL,0x7137449123ef65cdUL,0xb5c0fbcfec4d3b2fUL,0xe9b5dba58189dbbcUL,
                0x3956c25bf348b538UL,0x59f111f1b605d019UL,0x923f82a4af194f9bUL,0xab1c5ed5da6d8118UL,
                0xd807aa98a3030242UL,0x12835b0145706fbeUL,0x243185be4ee4b28cUL,0x550c7dc3d5ffb4e2UL,
                0x72be5d74f27b896fUL,0x80deb1fe3b1696b1UL,0x9bdc06a725c71235UL,0xc19bf174cf692694UL,
                0xe49b69c19ef14ad2UL,0xefbe4786384f25e3UL,0x0fc19dc68b8cd5b5UL,0x240ca1cc77ac9c65UL,
                0x2de92c6f592b0275UL,0x4a7484aa6ea6e483UL,0x5cb0a9dcbd41fbd4UL,0x76f988da831153b5UL,
                0x983e5152ee66dfabUL,0xa831c66d2db43210UL,0xb00327c898fb213fUL,0xbf597fc7beef0ee4UL,
                0xc6e00bf33da88fc2UL,0xd5a79147930aa725UL,0x06ca6351e003826fUL,0x142929670a0e6e70UL,
                0x27b70a8546d22ffcUL,0x2e1b21385c26c926UL,0x4d2c6dfc5ac42aedUL,0x53380d139d95b3dfUL,
                0x650a73548baf63deUL,0x766a0abb3c77b2a8UL,0x81c2c92e47edaee6UL,0x92722c851482353bUL,
                0xa2bfe8a14cf10364UL,0xa81a664bbc423001UL,0xc24b8b70d0f89791UL,0xc76c51a30654be30UL,
                0xd192e819d6ef5218UL,0xd69906245565a910UL,0xf40e35855771202aUL,0x106aa07032bbd1b8UL,
                0x19a4c116b8d2d0c8UL,0x1e376c085141ab53UL,0x2748774cdf8eeb99UL,0x34b0bcb5e19b48a8UL,
                0x391c0cb3c5c95a63UL,0x4ed8aa4ae3418acbUL,0x5b9cca4f7763e373UL,0x682e6ff3d6b2b8a3UL,
                0x748f82ee5defb2fcUL,0x78a5636f43172f60UL,0x84c87814a1f0ab72UL,0x8cc702081a6439ecUL,
                0x90befffa23631e28UL,0xa4506cebde82bde9UL,0xbef9a3f7b2c67915UL,0xc67178f2e372532bUL,
                0xca273eceea26619cUL,0xd186b8c721c0c207UL,0xeada7dd6cde0eb1eUL,0xf57d4f7fee6ed178UL,
                0x06f067aa72176fbaUL,0x0a637dc5a2c898a6UL,0x113f9804bef90daeUL,0x1b710b35131c471bUL,
                0x28db77f523047d84UL,0x32caab7b40c72493UL,0x3c9ebe0a15c9bebcUL,0x431d67c49c100d4cUL,
                0x4cc5d4becb3e42b6UL,0x597f299cfc657e2aUL,0x5fcb6fab3ad6faecUL,0x6c44198c4a475817UL
            };
            private readonly string name;
            private readonly int digestSize;
            private ulong[] state = new ulong[8];
            private ulong countLow = 0;
            private ulong countHigh = 0;
            private byte[] buffer = new byte[128];

            public Sha512Hasher(string name)
            {
                this.name = name;
                if (name == "sha384")
                {
                    digestSize = 48;
                    state[0] = 0xcbbb9d5dc1059ed8UL; state[1] = 0x629a292a367cd507UL; state[2] = 0x9159015a3070dd17UL; state[3] = 0x152fecd8f70e5939UL;
                    state[4] = 0x67332667ffc00b31UL; state[5] = 0x8eb44a8768581511UL; state[6] = 0xdb0c2e0d64f98fa7UL; state[7] = 0x47b5481dbefa4fa4UL;
                }
                else if (name == "sha512/224")
                {
                    digestSize = 28;
                    state[0] = 0x8c3d37c819544da2UL; state[1] = 0x73e1996689dcd4d6UL; state[2] = 0x1dfab7ae32ff9c82UL; state[3] = 0x679dd514582f9fcfUL;
                    state[4] = 0x0f6d2b697bd44da8UL; state[5] = 0x77e36f7304c48942UL; state[6] = 0x3f9d85a86a1d36c8UL; state[7] = 0x1112e6ad91d692a1UL;
                }
                else if (name == "sha512/256")
                {
                    digestSize = 32;
                    state[0] = 0x22312194fc2bf72cUL; state[1] = 0x9f555fa3c84c64c2UL; state[2] = 0x2393b86b6f53b151UL; state[3] = 0x963877195940eabdUL;
                    state[4] = 0x96283ee2a88effe3UL; state[5] = 0xbe5e1e2553863992UL; state[6] = 0x2b0199fc2c85b8aaUL; state[7] = 0x0eb72ddc81c52ca2UL;
                }
                else
                {
                    digestSize = 64;
                    state[0] = 0x6a09e667f3bcc908UL; state[1] = 0xbb67ae8584caa73bUL; state[2] = 0x3c6ef372fe94f82bUL; state[3] = 0xa54ff53a5f1d36f1UL;
                    state[4] = 0x510e527fade682d1UL; state[5] = 0x9b05688c2b3e6c1fUL; state[6] = 0x1f83d9abfb41bd6bUL; state[7] = 0x5be0cd19137e2179UL;
                }
            }

            public override string AlgoName { get { return name; } }
            public override int DigestSize { get { return digestSize; } }
            public override int BlockSize { get { return 128; } }
            public override bool IsCrypto { get { return true; } }

            private void Transform(byte[] block, int off)
            {
                ulong[] w = new ulong[80];
                for (int i = 0; i < 16; i++) w[i] = ReadUInt64BE(block, off + i * 8);
                for (int i = 16; i < 80; i++)
                {
                    ulong s0 = RotR64(w[i - 15], 1) ^ RotR64(w[i - 15], 8) ^ (w[i - 15] >> 7);
                    ulong s1 = RotR64(w[i - 2], 19) ^ RotR64(w[i - 2], 61) ^ (w[i - 2] >> 6);
                    w[i] = w[i - 16] + s0 + w[i - 7] + s1;
                }
                ulong a = state[0], b = state[1], c = state[2], d = state[3];
                ulong e = state[4], f = state[5], g = state[6], h = state[7];
                for (int i = 0; i < 80; i++)
                {
                    ulong S1 = RotR64(e, 14) ^ RotR64(e, 18) ^ RotR64(e, 41);
                    ulong ch = (e & f) ^ ((~e) & g);
                    ulong t1 = h + S1 + ch + K[i] + w[i];
                    ulong S0 = RotR64(a, 28) ^ RotR64(a, 34) ^ RotR64(a, 39);
                    ulong maj = (a & b) ^ (a & c) ^ (b & c);
                    ulong t2 = S0 + maj;
                    h = g; g = f; f = e; e = d + t1;
                    d = c; c = b; b = a; a = t1 + t2;
                }
                state[0] += a; state[1] += b; state[2] += c; state[3] += d;
                state[4] += e; state[5] += f; state[6] += g; state[7] += h;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countLow >> 3) & 127UL);
                ulong addBits = (ulong)count << 3;
                ulong newLow = countLow + addBits;
                if (newLow < countLow) countHigh++;
                countLow = newLow;
                countHigh += ((ulong)count >> 61);
                int partLen = 128 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Transform(buffer, 0);
                        i = partLen;
                    }
                    while (i + 127 < count) { Transform(data, offset + i); i += 128; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                byte[] bits = new byte[16];
                WriteUInt64BE(countHigh, bits, 0);
                WriteUInt64BE(countLow, bits, 8);
                int index = (int)((countLow >> 3) & 127UL);
                int padLen = (index < 112) ? (112 - index) : (240 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bits, 0, 16);
                byte[] full = new byte[64];
                for (int i = 0; i < 8; i++) WriteUInt64BE(state[i], full, i * 8);
                if (digestSize == 64) return full;
                byte[] res = new byte[digestSize];
                Buffer.BlockCopy(full, 0, res, 0, digestSize);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Sha512Hasher(name);
                Buffer.BlockCopy(state, 0, c.state, 0, 64);
                c.countLow = countLow;
                c.countHigh = countHigh;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 128);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[128]; Buffer.BlockCopy(buffer, 0, b, 0, 128);
                object[] res = new object[21];
                for (int i = 0; i < 8; i++) PackU64LE(state[i], res, i * 2);
                PackU64LE(countLow, res, 16);
                PackU64LE(countHigh, res, 18);
                res[20] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 21) return -1;
                ulong[] st = new ulong[8]; ulong cl, ch; byte[] b;
                for (int i = 0; i < 8; i++) { if (!TryReadU64LE(items, i * 2, out st[i])) return -1024; }
                if (!TryReadU64LE(items, 16, out cl) || !TryReadU64LE(items, 18, out ch) || !TryReadBytes(items, 20, 128, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, 64);
                countLow = cl;
                countHigh = ch;
                Buffer.BlockCopy(b, 0, buffer, 0, 128);
                return 0;
            }
        }

        // ---- SHA-3 (Keccak-f[1600]) ----
        private sealed class Sha3Hasher : PhpHasher
        {
            private static readonly ulong[] RC = new ulong[] {
                0x0000000000000001UL,0x0000000000008082UL,0x800000000000808aUL,0x8000000080008000UL,
                0x000000000000808bUL,0x0000000080000001UL,0x8000000080008081UL,0x8000000000008009UL,
                0x000000000000008aUL,0x0000000000000088UL,0x0000000080008009UL,0x000000008000000aUL,
                0x000000008000808bUL,0x800000000000008bUL,0x8000000000008089UL,0x8000000000008003UL,
                0x8000000000008002UL,0x8000000000000080UL,0x000000000000800aUL,0x800000008000000aUL,
                0x8000000080008081UL,0x8000000000008080UL,0x0000000080000001UL,0x8000000080008008UL
            };
            private static readonly int[] RotOffsets = new int[] {
                0,1,62,28,27, 36,44,6,55,20, 3,10,43,25,39, 41,45,15,21,8, 18,2,61,56,14
            };
            private readonly string name;
            private readonly int digestSize;
            private readonly int rate;
            private byte[] stateBytes = new byte[200];
            private int pos = 0;

            public Sha3Hasher(int bits)
            {
                this.name = "sha3-" + bits;
                this.digestSize = bits / 8;
                this.rate = 200 - 2 * digestSize;
            }

            public override string AlgoName { get { return name; } }
            public override int DigestSize { get { return digestSize; } }
            public override int BlockSize { get { return rate; } }
            public override bool IsCrypto { get { return true; } }

            private void KeccakF1600()
            {
                ulong[] a = new ulong[25];
                for (int i = 0; i < 25; i++) a[i] = ReadUInt64LE(stateBytes, i * 8);
                ulong[] c = new ulong[5];
                ulong[] d = new ulong[5];
                ulong[] b = new ulong[25];

                for (int round = 0; round < 24; round++)
                {
                    for (int x = 0; x < 5; x++) c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20];
                    for (int x = 0; x < 5; x++) d[x] = c[(x + 4) % 5] ^ RotL64(c[(x + 1) % 5], 1);
                    for (int i = 0; i < 25; i++) a[i] ^= d[i % 5];

                    for (int y = 0; y < 5; y++)
                    {
                        for (int x = 0; x < 5; x++)
                        {
                            int srcIdx = x + 5 * y;
                            int dstX = y;
                            int dstY = (2 * x + 3 * y) % 5;
                            b[dstX + 5 * dstY] = (RotOffsets[srcIdx] == 0) ? a[srcIdx] : RotL64(a[srcIdx], RotOffsets[srcIdx]);
                        }
                    }

                    for (int y = 0; y < 5; y++)
                    {
                        int baseIdx = 5 * y;
                        for (int x = 0; x < 5; x++)
                        {
                            a[baseIdx + x] = b[baseIdx + x] ^ ((~b[baseIdx + ((x + 1) % 5)]) & b[baseIdx + ((x + 2) % 5)]);
                        }
                    }
                    a[0] ^= RC[round];
                }

                for (int i = 0; i < 25; i++) WriteUInt64LE(a[i], stateBytes, i * 8);
            }

            public override void Update(byte[] data, int offset, int count)
            {
                for (int i = 0; i < count; i++)
                {
                    stateBytes[pos++] ^= data[offset + i];
                    if (pos == rate) { KeccakF1600(); pos = 0; }
                }
            }

            public override byte[] Final()
            {
                stateBytes[pos] ^= 0x06;
                stateBytes[rate - 1] ^= 0x80;
                KeccakF1600();
                byte[] res = new byte[digestSize];
                Buffer.BlockCopy(stateBytes, 0, res, 0, digestSize);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new Sha3Hasher(digestSize * 8);
                Buffer.BlockCopy(stateBytes, 0, c.stateBytes, 0, 200);
                c.pos = pos;
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] sb = new byte[200]; Buffer.BlockCopy(stateBytes, 0, sb, 0, 200);
                return new object[] { sb, pos };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 2) return -1;
                byte[] sb; int p;
                if (!TryReadBytes(items, 0, 200, out sb) || !TryReadSignedInt(items, 1, out p)) return -1024;
                if (p < 0 || p >= rate) return -2000;
                Buffer.BlockCopy(sb, 0, stateBytes, 0, 200);
                pos = p;
                return 0;
            }
        }

        // ---- Adler-32 ----
        private sealed class Adler32Hasher : PhpHasher
        {
            private uint state = 1;
            public override string AlgoName { get { return "adler32"; } }
            public override int DigestSize { get { return 4; } }
            public override int BlockSize { get { return 4; } }
            public override bool IsCrypto { get { return false; } }
            public override void Update(byte[] data, int offset, int count)
            {
                uint s = state & 0xFFFFu;
                uint s2 = (state >> 16) & 0xFFFFu;
                for (int i = 0; i < count; i++)
                {
                    s = (s + data[offset + i]) % 65521u;
                    s2 = (s2 + s) % 65521u;
                }
                state = s | (s2 << 16);
            }
            public override byte[] Final()
            {
                byte[] r = new byte[4];
                WriteUInt32BE(state, r, 0);
                return r;
            }
            public override PhpHasher CloneState()
            {
                var c = new Adler32Hasher();
                c.state = state;
                return c;
            }
            public override object[] SerializeState()
            {
                return new object[] { unchecked((int)state) };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 1) return -1;
                uint st;
                if (!TryReadInt32(items, 0, out st)) return -1024;
                state = st;
                return 0;
            }
        }

        // ---- CRC32 / CRC32B / CRC32C ----
        private sealed class Crc32Hasher : PhpHasher
        {
            private static readonly uint[] Crc32Table = BuildCrc32MsbTable(0x04c11db7u);
            private static readonly uint[] Crc32BTable = BuildCrc32LsbTable(0xedb88320u);
            private static readonly uint[] Crc32CTable = BuildCrc32LsbTable(0x82f63b78u);

            private static uint[] BuildCrc32MsbTable(uint poly)
            {
                uint[] t = new uint[256];
                for (uint i = 0; i < 256; i++)
                {
                    uint c = i << 24;
                    for (int k = 0; k < 8; k++) c = ((c & 0x80000000u) != 0) ? ((c << 1) ^ poly) : (c << 1);
                    t[i] = c;
                }
                return t;
            }
            private static uint[] BuildCrc32LsbTable(uint poly)
            {
                uint[] t = new uint[256];
                for (uint i = 0; i < 256; i++)
                {
                    uint c = i;
                    for (int k = 0; k < 8; k++) c = ((c & 1u) != 0) ? ((c >> 1) ^ poly) : (c >> 1);
                    t[i] = c;
                }
                return t;
            }

            private readonly string name;
            private readonly int mode; // 0=crc32 (LE reflected wait? verify!), 1=crc32b, 2=crc32c
            private uint state = 0xffffffffu;

            public Crc32Hasher(string name)
            {
                this.name = name;
                this.mode = (name == "crc32") ? 0 : ((name == "crc32b") ? 1 : 2);
            }

            public override string AlgoName { get { return name; } }
            public override int DigestSize { get { return 4; } }
            public override int BlockSize { get { return 4; } }
            public override bool IsCrypto { get { return false; } }

            public override void Update(byte[] data, int offset, int count)
            {
                if (mode == 0)
                {
                    uint crc = state;
                    for (int i = 0; i < count; i++)
                    {
                        crc = (crc << 8) ^ Crc32Table[((crc >> 24) ^ data[offset + i]) & 0xFFu];
                    }
                    state = crc;
                }
                else
                {
                    uint[] tab = (mode == 1) ? Crc32BTable : Crc32CTable;
                    uint crc = state;
                    for (int i = 0; i < count; i++)
                    {
                        crc = (crc >> 8) ^ tab[(crc ^ data[offset + i]) & 0xFFu];
                    }
                    state = crc;
                }
            }

            public override byte[] Final()
            {
                byte[] r = new byte[4];
                if (mode == 0)
                {
                    WriteUInt32LE(~state, r, 0);
                }
                else
                {
                    WriteUInt32BE(~state, r, 0);
                }
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Crc32Hasher(name);
                c.state = state;
                return c;
            }
            public override object[] SerializeState()
            {
                return new object[] { unchecked((int)state) };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 1) return -1;
                uint st;
                if (!TryReadInt32(items, 0, out st)) return -1024;
                state = st;
                return 0;
            }
        }

        // ---- FNV-1 / FNV-1a (32 / 64) ----
        private sealed class FnvHasher : PhpHasher
        {
            private readonly string name;
            private readonly bool is64;
            private readonly bool is1a;
            private uint state32 = 2166136261u;
            private ulong state64 = 14695981039346656037UL;

            public FnvHasher(string name, bool is64, bool is1a)
            {
                this.name = name; this.is64 = is64; this.is1a = is1a;
            }
            public override string AlgoName { get { return name; } }
            public override int DigestSize { get { return is64 ? 8 : 4; } }
            public override int BlockSize { get { return 4; } }
            public override bool IsCrypto { get { return false; } }

            public override void Update(byte[] data, int offset, int count)
            {
                if (!is64)
                {
                    uint h = state32;
                    for (int i = 0; i < count; i++)
                    {
                        if (is1a) { h ^= data[offset + i]; h *= 16777619u; }
                        else { h *= 16777619u; h ^= data[offset + i]; }
                    }
                    state32 = h;
                }
                else
                {
                    ulong h = state64;
                    for (int i = 0; i < count; i++)
                    {
                        if (is1a) { h ^= data[offset + i]; h *= 1099511628211UL; }
                        else { h *= 1099511628211UL; h ^= data[offset + i]; }
                    }
                    state64 = h;
                }
            }
            public override byte[] Final()
            {
                byte[] r = new byte[DigestSize];
                if (is64) WriteUInt64BE(state64, r, 0);
                else WriteUInt32BE(state32, r, 0);
                return r;
            }
            public override PhpHasher CloneState()
            {
                var c = new FnvHasher(name, is64, is1a);
                c.state32 = state32;
                c.state64 = state64;
                return c;
            }
            public override object[] SerializeState()
            {
                if (!is64) return new object[] { unchecked((int)state32) };
                object[] res = new object[2];
                PackU64LE(state64, res, 0);
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (!is64)
                {
                    if (items == null || items.Length != 1) return -1;
                    uint s32;
                    if (!TryReadInt32(items, 0, out s32)) return -1024;
                    state32 = s32;
                    return 0;
                }
                if (items == null || items.Length != 2) return -1;
                ulong s64;
                if (!TryReadU64LE(items, 0, out s64)) return -1024;
                state64 = s64;
                return 0;
            }
        }

        // ---- JOAAT ----
        private sealed class JoaatHasher : PhpHasher
        {
            private uint state = 0;
            public override string AlgoName { get { return "joaat"; } }
            public override int DigestSize { get { return 4; } }
            public override int BlockSize { get { return 4; } }
            public override bool IsCrypto { get { return false; } }
            public override void Update(byte[] data, int offset, int count)
            {
                uint h = state;
                for (int i = 0; i < count; i++)
                {
                    h += data[offset + i];
                    h += (h << 10);
                    h ^= (h >> 6);
                }
                state = h;
            }
            public override byte[] Final()
            {
                uint h = state;
                h += (h << 3);
                h ^= (h >> 11);
                h += (h << 15);
                byte[] r = new byte[4];
                WriteUInt32BE(h, r, 0);
                return r;
            }
            public override PhpHasher CloneState()
            {
                var c = new JoaatHasher();
                c.state = state;
                return c;
            }
            public override object[] SerializeState()
            {
                return new object[] { unchecked((int)state) };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 1) return -1;
                uint st;
                if (!TryReadInt32(items, 0, out st)) return -1024;
                state = st;
                return 0;
            }
        }

        // ---- MurmurHash3 (3a / 3c / 3f) ----
        private sealed class Murmur3AHasher : PhpHasher
        {
            private uint h1;
            private byte[] carry = new byte[4];
            private int carryLen = 0;
            private uint totalLen = 0;

            public Murmur3AHasher(uint seed) { this.h1 = seed; }
            public override string AlgoName { get { return "murmur3a"; } }
            public override int DigestSize { get { return 4; } }
            public override int BlockSize { get { return 4; } }
            public override bool IsCrypto { get { return false; } }

            private void MixBlock(uint k1)
            {
                k1 *= 0xcc9e2d51u;
                k1 = RotL32(k1, 15);
                k1 *= 0x1b873593u;
                h1 ^= k1;
                h1 = RotL32(h1, 13);
                h1 = h1 * 5u + 0xe6546b64u;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                totalLen += (uint)count;
                int pos = offset;
                int rem = count;
                if (carryLen > 0)
                {
                    int take = Math.Min(4 - carryLen, rem);
                    Buffer.BlockCopy(data, pos, carry, carryLen, take);
                    carryLen += take; pos += take; rem -= take;
                    if (carryLen == 4) { MixBlock(ReadUInt32LE(carry, 0)); carryLen = 0; }
                }
                while (rem >= 4) { MixBlock(ReadUInt32LE(data, pos)); pos += 4; rem -= 4; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, carry, 0, rem); carryLen = rem; }
            }

            public override byte[] Final()
            {
                if (carryLen > 0)
                {
                    uint k1 = 0;
                    if (carryLen >= 3) k1 ^= ((uint)carry[2] << 16);
                    if (carryLen >= 2) k1 ^= ((uint)carry[1] << 8);
                    k1 ^= carry[0];
                    k1 *= 0xcc9e2d51u;
                    k1 = RotL32(k1, 15);
                    k1 *= 0x1b873593u;
                    h1 ^= k1;
                }
                h1 ^= totalLen;
                h1 ^= h1 >> 16;
                h1 *= 0x85ebca6bu;
                h1 ^= h1 >> 13;
                h1 *= 0xc2b2ae35u;
                h1 ^= h1 >> 16;
                byte[] r = new byte[4];
                WriteUInt32BE(h1, r, 0);
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Murmur3AHasher(h1);
                Buffer.BlockCopy(carry, 0, c.carry, 0, 4);
                c.carryLen = carryLen;
                c.totalLen = totalLen;
                return c;
            }
            public override object[] SerializeState()
            {
                uint cp = (uint)carryLen;
                if (carryLen == 1) cp |= ((uint)carry[0] << 24);
                else if (carryLen == 2) cp |= ((uint)carry[1] << 24) | ((uint)carry[0] << 16);
                else if (carryLen == 3) cp |= ((uint)carry[2] << 24) | ((uint)carry[1] << 16) | ((uint)carry[0] << 8);
                return new object[] { unchecked((int)h1), unchecked((int)cp), unchecked((int)totalLen) };
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 3) return -1;
                uint nh, cp, tl;
                if (!TryReadInt32(items, 0, out nh) || !TryReadInt32(items, 1, out cp) || !TryReadInt32(items, 2, out tl)) return -1024;
                int cl = (int)(cp & 3u);
                Array.Clear(carry, 0, 4);
                if (cl == 1) { carry[0] = (byte)(cp >> 24); }
                else if (cl == 2) { carry[0] = (byte)(cp >> 16); carry[1] = (byte)(cp >> 24); }
                else if (cl == 3) { carry[0] = (byte)(cp >> 8); carry[1] = (byte)(cp >> 16); carry[2] = (byte)(cp >> 24); }
                h1 = nh; carryLen = cl; totalLen = tl;
                return 0;
            }
        }

        private sealed class Murmur3CHasher : PhpHasher
        {
            private uint h1, h2, h3, h4;
            private byte[] carry = new byte[16];
            private int carryLen = 0;
            private uint totalLen = 0;

            public Murmur3CHasher(uint seed) { h1 = h2 = h3 = h4 = seed; }
            public override string AlgoName { get { return "murmur3c"; } }
            public override int DigestSize { get { return 16; } }
            public override int BlockSize { get { return 16; } }
            public override bool IsCrypto { get { return false; } }

            private static uint Fmix32(uint h)
            {
                h ^= h >> 16; h *= 0x85ebca6bu;
                h ^= h >> 13; h *= 0xc2b2ae35u;
                h ^= h >> 16;
                return h;
            }

            private void MixBlock(byte[] buf, int off)
            {
                uint k1 = ReadUInt32LE(buf, off);
                uint k2 = ReadUInt32LE(buf, off + 4);
                uint k3 = ReadUInt32LE(buf, off + 8);
                uint k4 = ReadUInt32LE(buf, off + 12);

                k1 *= 0x239b961bu; k1 = RotL32(k1, 15); k1 *= 0xab0e9789u; h1 ^= k1;
                h1 = RotL32(h1, 19); h1 += h2; h1 = h1 * 5u + 0x561ccd1bu;

                k2 *= 0xab0e9789u; k2 = RotL32(k2, 16); k2 *= 0x38b34ae5u; h2 ^= k2;
                h2 = RotL32(h2, 17); h2 += h3; h2 = h2 * 5u + 0x0bcaa747u;

                k3 *= 0x38b34ae5u; k3 = RotL32(k3, 17); k3 *= 0xa1e38b93u; h3 ^= k3;
                h3 = RotL32(h3, 15); h3 += h4; h3 = h3 * 5u + 0x96cd1c35u;

                k4 *= 0xa1e38b93u; k4 = RotL32(k4, 18); k4 *= 0x239b961bu; h4 ^= k4;
                h4 = RotL32(h4, 13); h4 += h1; h4 = h4 * 5u + 0x32ac3b17u;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                totalLen += (uint)count;
                int pos = offset;
                int rem = count;
                if (carryLen > 0)
                {
                    int take = Math.Min(16 - carryLen, rem);
                    Buffer.BlockCopy(data, pos, carry, carryLen, take);
                    carryLen += take; pos += take; rem -= take;
                    if (carryLen == 16) { MixBlock(carry, 0); carryLen = 0; }
                }
                while (rem >= 16) { MixBlock(data, pos); pos += 16; rem -= 16; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, carry, 0, rem); carryLen = rem; }
            }

            public override byte[] Final()
            {
                if (carryLen > 0)
                {
                    uint k1 = 0, k2 = 0, k3 = 0, k4 = 0;
                    for (int i = carryLen - 1; i >= 0; i--)
                    {
                        if (i >= 12) k4 = (k4 << 8) | carry[i];
                        else if (i >= 8) k3 = (k3 << 8) | carry[i];
                        else if (i >= 4) k2 = (k2 << 8) | carry[i];
                        else k1 = (k1 << 8) | carry[i];
                    }
                    if (carryLen > 12) { k4 *= 0xa1e38b93u; k4 = RotL32(k4, 18); k4 *= 0x239b961bu; h4 ^= k4; }
                    if (carryLen > 8) { k3 *= 0x38b34ae5u; k3 = RotL32(k3, 17); k3 *= 0xa1e38b93u; h3 ^= k3; }
                    if (carryLen > 4) { k2 *= 0xab0e9789u; k2 = RotL32(k2, 16); k2 *= 0x38b34ae5u; h2 ^= k2; }
                    k1 *= 0x239b961bu; k1 = RotL32(k1, 15); k1 *= 0xab0e9789u; h1 ^= k1;
                }
                h1 ^= totalLen; h2 ^= totalLen; h3 ^= totalLen; h4 ^= totalLen;
                h1 += h2; h1 += h3; h1 += h4;
                h2 += h1; h3 += h1; h4 += h1;
                h1 = Fmix32(h1); h2 = Fmix32(h2); h3 = Fmix32(h3); h4 = Fmix32(h4);
                h1 += h2; h1 += h3; h1 += h4;
                h2 += h1; h3 += h1; h4 += h1;
                byte[] r = new byte[16];
                WriteUInt32BE(h1, r, 0);
                WriteUInt32BE(h2, r, 4);
                WriteUInt32BE(h3, r, 8);
                WriteUInt32BE(h4, r, 12);
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Murmur3CHasher(0);
                c.h1 = h1; c.h2 = h2; c.h3 = h3; c.h4 = h4;
                Buffer.BlockCopy(carry, 0, c.carry, 0, 16);
                c.carryLen = carryLen;
                c.totalLen = totalLen;
                return c;
            }
            public override object[] SerializeState()
            {
                object[] res = new object[9];
                res[0] = unchecked((int)h1); res[1] = unchecked((int)h2);
                res[2] = unchecked((int)h3); res[3] = unchecked((int)h4);
                for (int i = 0; i < 4; i++) res[4 + i] = unchecked((int)ReadUInt32LE(carry, i * 4));
                res[8] = unchecked((int)totalLen);
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 9) return -1;
                uint[] hs = new uint[4]; uint[] cw = new uint[4]; uint tl;
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, i, out hs[i])) return -1024; }
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, 4 + i, out cw[i])) return -1024; }
                if (!TryReadInt32(items, 8, out tl)) return -1024;
                h1 = hs[0]; h2 = hs[1]; h3 = hs[2]; h4 = hs[3];
                for (int i = 0; i < 4; i++) WriteUInt32LE(cw[i], carry, i * 4);
                totalLen = tl;
                carryLen = (int)(tl & 15u);
                return 0;
            }
        }

        private sealed class Murmur3FHasher : PhpHasher
        {
            private ulong h1, h2;
            private byte[] carry = new byte[16];
            private int carryLen = 0;
            private ulong totalLen = 0;

            public Murmur3FHasher(uint seed) { h1 = seed; h2 = seed; }
            public override string AlgoName { get { return "murmur3f"; } }
            public override int DigestSize { get { return 16; } }
            public override int BlockSize { get { return 16; } }
            public override bool IsCrypto { get { return false; } }

            private static ulong Fmix64(ulong k)
            {
                k ^= k >> 33; k *= 0xff51afd7ed558ccdUL;
                k ^= k >> 33; k *= 0xc4ceb9fe1a85ec53UL;
                k ^= k >> 33;
                return k;
            }

            private void MixBlock(byte[] buf, int off)
            {
                ulong k1 = ReadUInt64LE(buf, off);
                ulong k2 = ReadUInt64LE(buf, off + 8);

                k1 *= 0x87c37b91114253d5UL; k1 = RotL64(k1, 31); k1 *= 0x4cf5ad432745937fUL; h1 ^= k1;
                h1 = RotL64(h1, 27); h1 += h2; h1 = h1 * 5UL + 0x52dce729UL;

                k2 *= 0x4cf5ad432745937fUL; k2 = RotL64(k2, 33); k2 *= 0x87c37b91114253d5UL; h2 ^= k2;
                h2 = RotL64(h2, 31); h2 += h1; h2 = h2 * 5UL + 0x38495ab5UL;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                totalLen += (ulong)count;
                int pos = offset;
                int rem = count;
                if (carryLen > 0)
                {
                    int take = Math.Min(16 - carryLen, rem);
                    Buffer.BlockCopy(data, pos, carry, carryLen, take);
                    carryLen += take; pos += take; rem -= take;
                    if (carryLen == 16) { MixBlock(carry, 0); carryLen = 0; }
                }
                while (rem >= 16) { MixBlock(data, pos); pos += 16; rem -= 16; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, carry, 0, rem); carryLen = rem; }
            }

            public override byte[] Final()
            {
                if (carryLen > 0)
                {
                    ulong k1 = 0, k2 = 0;
                    for (int i = carryLen - 1; i >= 0; i--)
                    {
                        if (i >= 8) k2 = (k2 << 8) | carry[i];
                        else k1 = (k1 << 8) | carry[i];
                    }
                    if (carryLen > 8) { k2 *= 0x4cf5ad432745937fUL; k2 = RotL64(k2, 33); k2 *= 0x87c37b91114253d5UL; h2 ^= k2; }
                    k1 *= 0x87c37b91114253d5UL; k1 = RotL64(k1, 31); k1 *= 0x4cf5ad432745937fUL; h1 ^= k1;
                }
                h1 ^= totalLen; h2 ^= totalLen;
                h1 += h2; h2 += h1;
                h1 = Fmix64(h1); h2 = Fmix64(h2);
                h1 += h2; h2 += h1;
                byte[] r = new byte[16];
                WriteUInt64BE(h1, r, 0);
                WriteUInt64BE(h2, r, 8);
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Murmur3FHasher(0);
                c.h1 = h1; c.h2 = h2;
                Buffer.BlockCopy(carry, 0, c.carry, 0, 16);
                c.carryLen = carryLen;
                c.totalLen = totalLen;
                return c;
            }
            public override object[] SerializeState()
            {
                object[] res = new object[9];
                PackU64LE(h1, res, 0);
                PackU64LE(h2, res, 2);
                for (int i = 0; i < 4; i++) res[4 + i] = unchecked((int)ReadUInt32LE(carry, i * 4));
                res[8] = unchecked((int)(uint)totalLen);
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 9) return -1;
                ulong nh1, nh2; uint[] cw = new uint[4]; uint tl;
                if (!TryReadU64LE(items, 0, out nh1) || !TryReadU64LE(items, 2, out nh2)) return -1024;
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, 4 + i, out cw[i])) return -1024; }
                if (!TryReadInt32(items, 8, out tl)) return -1024;
                h1 = nh1; h2 = nh2;
                for (int i = 0; i < 4; i++) WriteUInt32LE(cw[i], carry, i * 4);
                totalLen = tl;
                carryLen = (int)(tl & 15u);
                return 0;
            }
        }

        // ---- xxHash32 ----
        private sealed class Xxh32Hasher : PhpHasher
        {
            private const uint P1 = 0x9E3779B1u;
            private const uint P2 = 0x85EBCA77u;
            private const uint P3 = 0xC2B2AE3Du;
            private const uint P4 = 0x27D4EB2Fu;
            private const uint P5 = 0x165667B1u;

            private uint totalLen = 0;
            private bool largeLen = false;
            private uint v1, v2, v3, v4;
            private byte[] mem = new byte[16];
            private int memSize = 0;
            private uint seed;

            public Xxh32Hasher(uint seed)
            {
                this.seed = seed;
                v1 = seed + P1 + P2;
                v2 = seed + P2;
                v3 = seed;
                v4 = seed - P1;
            }
            public override string AlgoName { get { return "xxh32"; } }
            public override int DigestSize { get { return 4; } }
            public override int BlockSize { get { return 16; } }
            public override bool IsCrypto { get { return false; } }

            private static uint Round(uint acc, uint input) { return RotL32(acc + input * P2, 13) * P1; }

            public override void Update(byte[] data, int offset, int count)
            {
                totalLen += (uint)count;
                largeLen |= (count >= 16) || (totalLen >= 16);
                int pos = offset;
                int end = offset + count;
                if (memSize + count < 16)
                {
                    Buffer.BlockCopy(data, pos, mem, memSize, count);
                    memSize += count;
                    return;
                }
                if (memSize > 0)
                {
                    int take = 16 - memSize;
                    Buffer.BlockCopy(data, pos, mem, memSize, take);
                    v1 = Round(v1, ReadUInt32LE(mem, 0));
                    v2 = Round(v2, ReadUInt32LE(mem, 4));
                    v3 = Round(v3, ReadUInt32LE(mem, 8));
                    v4 = Round(v4, ReadUInt32LE(mem, 12));
                    pos += take;
                    memSize = 0;
                }
                while (pos + 16 <= end)
                {
                    v1 = Round(v1, ReadUInt32LE(data, pos));
                    v2 = Round(v2, ReadUInt32LE(data, pos + 4));
                    v3 = Round(v3, ReadUInt32LE(data, pos + 8));
                    v4 = Round(v4, ReadUInt32LE(data, pos + 12));
                    pos += 16;
                }
                if (pos < end)
                {
                    memSize = end - pos;
                    Buffer.BlockCopy(data, pos, mem, 0, memSize);
                }
            }

            public override byte[] Final()
            {
                uint h32;
                if (largeLen) h32 = RotL32(v1, 1) + RotL32(v2, 7) + RotL32(v3, 12) + RotL32(v4, 18);
                else h32 = v3 + P5;
                h32 += totalLen;
                int idx = 0;
                while (idx + 4 <= memSize)
                {
                    h32 += ReadUInt32LE(mem, idx) * P3;
                    h32 = RotL32(h32, 17) * P4;
                    idx += 4;
                }
                while (idx < memSize)
                {
                    h32 += (uint)mem[idx] * P5;
                    h32 = RotL32(h32, 11) * P1;
                    idx++;
                }
                h32 ^= h32 >> 15; h32 *= P2;
                h32 ^= h32 >> 13; h32 *= P3;
                h32 ^= h32 >> 16;
                byte[] r = new byte[4];
                WriteUInt32BE(h32, r, 0);
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Xxh32Hasher(seed);
                c.totalLen = totalLen; c.largeLen = largeLen;
                c.v1 = v1; c.v2 = v2; c.v3 = v3; c.v4 = v4;
                Buffer.BlockCopy(mem, 0, c.mem, 0, 16);
                c.memSize = memSize;
                return c;
            }
            public override object[] SerializeState()
            {
                object[] res = new object[12];
                res[0] = unchecked((int)totalLen);
                res[1] = largeLen ? 1 : 0;
                res[2] = unchecked((int)v1); res[3] = unchecked((int)v2);
                res[4] = unchecked((int)v3); res[5] = unchecked((int)v4);
                for (int i = 0; i < 4; i++) res[6 + i] = unchecked((int)ReadUInt32LE(mem, i * 4));
                res[10] = memSize;
                res[11] = 0;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 12) return -1;
                uint tl; int ll, ms, resv; uint[] vs = new uint[4]; uint[] mw = new uint[4];
                if (!TryReadInt32(items, 0, out tl) || !TryReadSignedInt(items, 1, out ll)) return -1024;
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, 2 + i, out vs[i])) return -1024; }
                for (int i = 0; i < 4; i++) { if (!TryReadInt32(items, 6 + i, out mw[i])) return -1024; }
                if (!TryReadSignedInt(items, 10, out ms) || !TryReadSignedInt(items, 11, out resv)) return -1024;
                if (ms < 0 || ms >= 16) return -2000;
                totalLen = tl; largeLen = (ll != 0);
                v1 = vs[0]; v2 = vs[1]; v3 = vs[2]; v4 = vs[3];
                for (int i = 0; i < 4; i++) WriteUInt32LE(mw[i], mem, i * 4);
                memSize = ms;
                return 0;
            }
        }

        // ---- xxHash64 ----
        private sealed class Xxh64Hasher : PhpHasher
        {
            private const ulong P1 = 0x9E3779B185EBCA87UL;
            private const ulong P2 = 0xC2B2AE3D27D4EB4FUL;
            private const ulong P3 = 0x165667B19E3779F9UL;
            private const ulong P4 = 0x85EBCA77C2B2AE63UL;
            private const ulong P5 = 0x27D4EB2F165667C5UL;

            private ulong totalLen = 0;
            private ulong v1, v2, v3, v4;
            private byte[] mem = new byte[32];
            private int memSize = 0;
            private ulong seed;

            public Xxh64Hasher(ulong seed)
            {
                this.seed = seed;
                v1 = seed + P1 + P2;
                v2 = seed + P2;
                v3 = seed;
                v4 = seed - P1;
            }
            public override string AlgoName { get { return "xxh64"; } }
            public override int DigestSize { get { return 8; } }
            public override int BlockSize { get { return 32; } }
            public override bool IsCrypto { get { return false; } }

            private static ulong Round(ulong acc, ulong input) { return RotL64(acc + input * P2, 31) * P1; }
            private static ulong MergeRound(ulong acc, ulong val)
            {
                val = Round(0, val);
                acc ^= val;
                return acc * P1 + P4;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                totalLen += (ulong)count;
                int pos = offset;
                int end = offset + count;
                if (memSize + count < 32)
                {
                    Buffer.BlockCopy(data, pos, mem, memSize, count);
                    memSize += count;
                    return;
                }
                if (memSize > 0)
                {
                    int take = 32 - memSize;
                    Buffer.BlockCopy(data, pos, mem, memSize, take);
                    v1 = Round(v1, ReadUInt64LE(mem, 0));
                    v2 = Round(v2, ReadUInt64LE(mem, 8));
                    v3 = Round(v3, ReadUInt64LE(mem, 16));
                    v4 = Round(v4, ReadUInt64LE(mem, 24));
                    pos += take;
                    memSize = 0;
                }
                while (pos + 32 <= end)
                {
                    v1 = Round(v1, ReadUInt64LE(data, pos));
                    v2 = Round(v2, ReadUInt64LE(data, pos + 8));
                    v3 = Round(v3, ReadUInt64LE(data, pos + 16));
                    v4 = Round(v4, ReadUInt64LE(data, pos + 24));
                    pos += 32;
                }
                if (pos < end)
                {
                    memSize = end - pos;
                    Buffer.BlockCopy(data, pos, mem, 0, memSize);
                }
            }

            public override byte[] Final()
            {
                ulong h64;
                if (totalLen >= 32)
                {
                    h64 = RotL64(v1, 1) + RotL64(v2, 7) + RotL64(v3, 12) + RotL64(v4, 18);
                    h64 = MergeRound(h64, v1);
                    h64 = MergeRound(h64, v2);
                    h64 = MergeRound(h64, v3);
                    h64 = MergeRound(h64, v4);
                }
                else
                {
                    h64 = seed + P5;
                }
                h64 += totalLen;
                int idx = 0;
                while (idx + 8 <= memSize)
                {
                    ulong k1 = Round(0, ReadUInt64LE(mem, idx));
                    h64 ^= k1;
                    h64 = RotL64(h64, 27) * P1 + P4;
                    idx += 8;
                }
                if (idx + 4 <= memSize)
                {
                    h64 ^= (ulong)ReadUInt32LE(mem, idx) * P1;
                    h64 = RotL64(h64, 23) * P2 + P3;
                    idx += 4;
                }
                while (idx < memSize)
                {
                    h64 ^= (ulong)mem[idx] * P5;
                    h64 = RotL64(h64, 11) * P1;
                    idx++;
                }
                h64 ^= h64 >> 33; h64 *= P2;
                h64 ^= h64 >> 29; h64 *= P3;
                h64 ^= h64 >> 32;
                byte[] r = new byte[8];
                WriteUInt64BE(h64, r, 0);
                return r;
            }

            public override PhpHasher CloneState()
            {
                var c = new Xxh64Hasher(seed);
                c.totalLen = totalLen;
                c.v1 = v1; c.v2 = v2; c.v3 = v3; c.v4 = v4;
                Buffer.BlockCopy(mem, 0, c.mem, 0, 32);
                c.memSize = memSize;
                return c;
            }
            public override object[] SerializeState()
            {
                object[] res = new object[22];
                PackU64LE(totalLen, res, 0);
                PackU64LE(v1, res, 2);
                PackU64LE(v2, res, 4);
                PackU64LE(v3, res, 6);
                PackU64LE(v4, res, 8);
                for (int i = 0; i < 8; i++) res[10 + i] = unchecked((int)ReadUInt32LE(mem, i * 4));
                res[18] = memSize;
                res[19] = 0; res[20] = 0; res[21] = 0;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 22) return -1;
                ulong tl; ulong[] vs = new ulong[4]; uint[] mw = new uint[8]; int ms, r0, r1, r2;
                if (!TryReadU64LE(items, 0, out tl)) return -1024;
                for (int i = 0; i < 4; i++) { if (!TryReadU64LE(items, 2 + i * 2, out vs[i])) return -1024; }
                for (int i = 0; i < 8; i++) { if (!TryReadInt32(items, 10 + i, out mw[i])) return -1024; }
                if (!TryReadSignedInt(items, 18, out ms) || !TryReadSignedInt(items, 19, out r0) || !TryReadSignedInt(items, 20, out r1) || !TryReadSignedInt(items, 21, out r2)) return -1024;
                if (ms < 0 || ms >= 32) return -2000;
                totalLen = tl;
                v1 = vs[0]; v2 = vs[1]; v3 = vs[2]; v4 = vs[3];
                for (int i = 0; i < 8; i++) WriteUInt32LE(mw[i], mem, i * 4);
                memSize = ms;
                seed = v3;
                return 0;
            }
        }

        // ---- XXH3 (64-bit) / XXH128 (128-bit) ----
        private sealed class Xxh3Hasher : PhpHasher
        {
            private const ulong P32_1 = 0x9E3779B1UL;
            private const ulong P32_2 = 0x85EBCA77UL;
            private const ulong P32_3 = 0xC2B2AE3DUL;
            private const ulong P64_1 = 0x9E3779B185EBCA87UL;
            private const ulong P64_2 = 0xC2B2AE3D27D4EB4FUL;
            private const ulong P64_3 = 0x165667B19E3779F9UL;
            private const ulong P64_4 = 0x85EBCA77C2B2AE63UL;
            private const ulong P64_5 = 0x27D4EB2F165667C5UL;
            private const ulong PrimeMx1 = 0x165667919E3779F9UL;
            private const ulong PrimeMx2 = 0x9FB21C651E98DF25UL;

            private static readonly byte[] DefaultSecret = new byte[] {
                0xb8,0xfe,0x6c,0x39,0x23,0xa4,0x4b,0xbe,0x7c,0x01,0x81,0x2c,0xf7,0x21,0xad,0x1c,
                0xde,0xd4,0x6d,0xe9,0x83,0x90,0x97,0xdb,0x72,0x40,0xa4,0xa4,0xb7,0xb3,0x67,0x1f,
                0xcb,0x79,0xe6,0x4e,0xcc,0xc0,0xe5,0x78,0x82,0x5a,0xd0,0x7d,0xcc,0xff,0x72,0x21,
                0xb8,0x08,0x46,0x74,0xf7,0x43,0x24,0x8e,0xe0,0x35,0x90,0xe6,0x81,0x3a,0x26,0x4c,
                0x3c,0x28,0x52,0xbb,0x91,0xc3,0x00,0xcb,0x88,0xd0,0x65,0x8b,0x1b,0x53,0x2e,0xa3,
                0x71,0x64,0x48,0x97,0xa2,0x0d,0xf9,0x4e,0x38,0x19,0xef,0x46,0xa9,0xde,0xac,0xd8,
                0xa8,0xfa,0x76,0x3f,0xe3,0x9c,0x34,0x3f,0xf9,0xdc,0xbb,0xc7,0xc7,0x0b,0x4f,0x1d,
                0x8a,0x51,0xe0,0x4b,0xcd,0xb4,0x59,0x31,0xc8,0x9f,0x7e,0xc9,0xd9,0x78,0x73,0x64,
                0xea,0xc5,0xac,0x83,0x34,0xd3,0xeb,0xc3,0xc5,0x81,0xa0,0xff,0xfa,0x13,0x63,0xeb,
                0x17,0x0d,0xdd,0x51,0xb7,0xf0,0xda,0x49,0xd3,0x16,0x55,0x26,0x29,0xd4,0x68,0x9e,
                0x2b,0x16,0xbe,0x58,0x7d,0x47,0xa1,0xfc,0x8f,0xf8,0xb8,0xd1,0x7a,0xd0,0x31,0xce,
                0x45,0xcb,0x3a,0x8f,0x95,0x16,0x04,0x28,0xaf,0xd7,0xfb,0xca,0xbb,0x4b,0x40,0x7e
            };

            private readonly bool is128;
            private readonly ulong seed;
            private readonly bool hasCustomSecret;
            private readonly byte[] secret;
            private ulong[] acc = new ulong[] { P32_3, P64_1, P64_2, P64_3, P64_4, P32_2, P64_5, P32_1 };
            private byte[] buffer = new byte[256];
            private byte[] lastStripe = new byte[64];
            private int bufferedSize = 0;
            private int nbStripesSoFar = 0;
            private ulong totalLen = 0;

            public Xxh3Hasher(bool is128, ulong seed, byte[] customSecret)
            {
                this.is128 = is128;
                this.seed = seed;
                this.hasCustomSecret = (customSecret != null);
                if (customSecret != null)
                {
                    this.secret = customSecret;
                }
                else if (seed != 0)
                {
                    byte[] ds = new byte[192];
                    for (int i = 0; i < 192; i += 16)
                    {
                        WriteUInt64LE(ReadUInt64LE(DefaultSecret, i) + seed, ds, i);
                        WriteUInt64LE(ReadUInt64LE(DefaultSecret, i + 8) - seed, ds, i + 8);
                    }
                    this.secret = ds;
                }
                else
                {
                    this.secret = DefaultSecret;
                }
            }

            public override string AlgoName { get { return is128 ? "xxh128" : "xxh3"; } }
            public override int DigestSize { get { return is128 ? 16 : 8; } }
            public override int BlockSize { get { return is128 ? 64 : 32; } }
            public override bool IsCrypto { get { return false; } }

            private static ulong Xorshift64(ulong v, int shift) { return v ^ (v >> shift); }
            private static ulong Avalanche(ulong h) { h = Xorshift64(h, 37); h *= PrimeMx1; h = Xorshift64(h, 32); return h; }
            private static ulong Avalanche64(ulong h) { h ^= h >> 33; h *= P64_2; h ^= h >> 29; h *= P64_3; h ^= h >> 32; return h; }
            private static ulong Rrmxmx(ulong h, ulong len)
            {
                h ^= RotL64(h, 49) ^ RotL64(h, 24);
                h *= PrimeMx2;
                h ^= (h >> 35) + len;
                h *= PrimeMx2;
                return Xorshift64(h, 28);
            }
            private static void Mult64To128(ulong lhs, ulong rhs, out ulong lo, out ulong hi)
            {
                ulong a0 = (uint)lhs, a1 = lhs >> 32;
                ulong b0 = (uint)rhs, b1 = rhs >> 32;
                ulong p00 = a0 * b0, p01 = a0 * b1, p10 = a1 * b0, p11 = a1 * b1;
                ulong mid = (p00 >> 32) + (uint)p01 + (uint)p10;
                lo = (p00 & 0xffffffffUL) | (mid << 32);
                hi = (mid >> 32) + (p01 >> 32) + (p10 >> 32) + p11;
            }
            private static ulong Mul128Fold64(ulong lhs, ulong rhs)
            {
                ulong lo, hi;
                Mult64To128(lhs, rhs, out lo, out hi);
                return lo ^ hi;
            }

            private ulong Mix16B(byte[] inp, int inOff, byte[] sec, int secOff, ulong s)
            {
                ulong lo = ReadUInt64LE(inp, inOff) ^ (ReadUInt64LE(sec, secOff) + s);
                ulong hi = ReadUInt64LE(inp, inOff + 8) ^ (ReadUInt64LE(sec, secOff + 8) - s);
                return Mul128Fold64(lo, hi);
            }

            private void Mix32B(byte[] inp, int inOff1, int inOff2, byte[] sec, int secOff, ulong s, ref ulong a0, ref ulong a1)
            {
                ulong in0 = ReadUInt64LE(inp, inOff1), in1 = ReadUInt64LE(inp, inOff1 + 8);
                ulong in2 = ReadUInt64LE(inp, inOff2), in3 = ReadUInt64LE(inp, inOff2 + 8);
                a0 += Mix16B(inp, inOff1, sec, secOff, s);
                a0 ^= in2 + in3;
                a1 += Mix16B(inp, inOff2, sec, secOff + 16, s);
                a1 ^= in0 + in1;
            }

            private void Accumulate512(byte[] inp, int inOff, byte[] sec, int secOff)
            {
                for (int i = 0; i < 8; i++)
                {
                    ulong dataVal = ReadUInt64LE(inp, inOff + i * 8);
                    ulong keyVal = dataVal ^ ReadUInt64LE(sec, secOff + i * 8);
                    acc[i ^ 1] += dataVal;
                    acc[i] += (ulong)(uint)keyVal * (keyVal >> 32);
                }
            }

            private void ScrambleAcc(byte[] sec, int secOff)
            {
                for (int i = 0; i < 8; i++)
                {
                    ulong accVal = acc[i];
                    accVal = Xorshift64(accVal, 47);
                    accVal ^= ReadUInt64LE(sec, secOff + i * 8);
                    accVal *= P32_1;
                    acc[i] = accVal;
                }
            }

            private ulong MergeAccs(byte[] sec, int secOff, ulong start)
            {
                ulong result = start;
                for (int i = 0; i < 4; i++)
                {
                    ulong a = acc[2 * i] ^ ReadUInt64LE(sec, secOff + i * 16);
                    ulong b = acc[2 * i + 1] ^ ReadUInt64LE(sec, secOff + i * 16 + 8);
                    result += Mul128Fold64(a, b);
                }
                return Avalanche(result);
            }

            private void ConsumeStripes(byte[] inp, int inOff, int nbStripes, int stripesPerBlock)
            {
                for (int i = 0; i < nbStripes; i++)
                {
                    Accumulate512(inp, inOff + i * 64, secret, nbStripesSoFar * 8);
                    nbStripesSoFar++;
                    if (nbStripesSoFar == stripesPerBlock)
                    {
                        ScrambleAcc(secret, secret.Length - 64);
                        nbStripesSoFar = 0;
                    }
                }
            }

            public override void Update(byte[] data, int offset, int count)
            {
                if (count == 0) return;
                totalLen += (ulong)count;
                int stripesPerBlock = (secret.Length - 64) / 8;

                if (bufferedSize + count <= 256)
                {
                    Buffer.BlockCopy(data, offset, buffer, bufferedSize, count);
                    bufferedSize += count;
                    return;
                }

                int pos = offset;
                int end = offset + count;

                if (bufferedSize > 0)
                {
                    int load = 256 - bufferedSize;
                    Buffer.BlockCopy(data, pos, buffer, bufferedSize, load);
                    pos += load;
                    ConsumeStripes(buffer, 0, 4, stripesPerBlock);
                    Buffer.BlockCopy(buffer, 192, lastStripe, 0, 64);
                    bufferedSize = 0;
                }

                if (pos + 256 < end)
                {
                    while (pos + 256 < end)
                    {
                        ConsumeStripes(data, pos, 4, stripesPerBlock);
                        pos += 256;
                    }
                    Buffer.BlockCopy(data, pos - 64, lastStripe, 0, 64);
                }

                int rem = end - pos;
                if (rem > 0)
                {
                    Buffer.BlockCopy(data, pos, buffer, 0, rem);
                    bufferedSize = rem;
                }
            }

            private static byte[] ToResultBytes(bool is128, ulong lo, ulong hi)
            {
                if (!is128)
                {
                    byte[] r8 = new byte[8];
                    WriteUInt64BE(lo, r8, 0);
                    return r8;
                }
                byte[] r16 = new byte[16];
                WriteUInt64BE(hi, r16, 0);
                WriteUInt64BE(lo, r16, 8);
                return r16;
            }

            private byte[] HashShort(byte[] inp, int len)
            {
                byte[] sec = hasCustomSecret ? secret : DefaultSecret;
                if (len == 0)
                {
                    if (!is128)
                    {
                        ulong lo64 = Avalanche64(seed ^ ReadUInt64LE(sec, 56) ^ ReadUInt64LE(sec, 64));
                        return ToResultBytes(false, lo64, 0);
                    }
                    ulong lo = Avalanche64(seed ^ ReadUInt64LE(sec, 64) ^ ReadUInt64LE(sec, 72));
                    ulong hi = Avalanche64(seed ^ ReadUInt64LE(sec, 80) ^ ReadUInt64LE(sec, 88));
                    return ToResultBytes(true, lo, hi);
                }
                if (len <= 3)
                {
                    byte c1 = inp[0];
                    byte c2 = inp[len >> 1];
                    byte c3 = inp[len - 1];
                    uint comb = ((uint)c1 << 16) | ((uint)c2 << 24) | (uint)c3 | ((uint)len << 8);
                    if (!is128)
                    {
                        ulong bitflip = (ReadUInt32LE(sec, 0) ^ ReadUInt32LE(sec, 4)) + seed;
                        return ToResultBytes(false, Avalanche64((ulong)comb ^ bitflip), 0);
                    }
                    else
                    {
                        uint combHi = RotL32(SwapBytes32(comb), 13);
                        ulong bfLo = (ReadUInt32LE(sec, 0) ^ ReadUInt32LE(sec, 4)) + seed;
                        ulong bfHi = (ReadUInt32LE(sec, 8) ^ ReadUInt32LE(sec, 12)) - seed;
                        return ToResultBytes(true, Avalanche64((ulong)comb ^ bfLo), Avalanche64((ulong)combHi ^ bfHi));
                    }
                }
                if (len <= 8)
                {
                    ulong s2 = seed ^ ((ulong)SwapBytes32((uint)seed) << 32);
                    uint inp1 = ReadUInt32LE(inp, 0);
                    uint inp2 = ReadUInt32LE(inp, len - 4);
                    if (!is128)
                    {
                        ulong bitflip = (ReadUInt64LE(sec, 8) ^ ReadUInt64LE(sec, 16)) - s2;
                        ulong comb = (ulong)inp2 + ((ulong)inp1 << 32);
                        return ToResultBytes(false, Rrmxmx(comb ^ bitflip, (ulong)len), 0);
                    }
                    else
                    {
                        ulong bitflip = (ReadUInt64LE(sec, 16) ^ ReadUInt64LE(sec, 24)) + s2;
                        ulong comb = (ulong)inp1 + ((ulong)inp2 << 32);
                        ulong lo, hi;
                        Mult64To128(comb ^ bitflip, P64_1 + ((ulong)len << 2), out lo, out hi);
                        hi += (lo << 1);
                        lo ^= (hi >> 3);
                        lo = Xorshift64(lo, 35);
                        lo *= PrimeMx2;
                        lo = Xorshift64(lo, 28);
                        hi = Avalanche(hi);
                        return ToResultBytes(true, lo, hi);
                    }
                }
                if (len <= 16)
                {
                    ulong lo = ReadUInt64LE(inp, 0);
                    ulong hi = ReadUInt64LE(inp, len - 8);
                    if (!is128)
                    {
                        ulong bitflip1 = (ReadUInt64LE(sec, 24) ^ ReadUInt64LE(sec, 32)) + seed;
                        ulong bitflip2 = (ReadUInt64LE(sec, 40) ^ ReadUInt64LE(sec, 48)) - seed;
                        ulong inLo = lo ^ bitflip1;
                        ulong inHi = hi ^ bitflip2;
                        ulong acc64 = (ulong)len + SwapBytes64(inLo) + inHi + Mul128Fold64(inLo, inHi);
                        return ToResultBytes(false, Avalanche(acc64), 0);
                    }
                    else
                    {
                        ulong bitflip1 = (ReadUInt64LE(sec, 32) ^ ReadUInt64LE(sec, 40)) - seed;
                        ulong bitflip2 = (ReadUInt64LE(sec, 48) ^ ReadUInt64LE(sec, 56)) + seed;
                        ulong inLo = lo ^ hi;
                        ulong mLo, mHi;
                        Mult64To128(inLo ^ bitflip1, P64_1, out mLo, out mHi);
                        mLo += ((ulong)(len - 1)) << 54;
                        hi ^= bitflip2;
                        mHi += hi + ((ulong)(uint)hi * (P32_2 - 1UL));
                        mLo ^= SwapBytes64(mHi);
                        ulong h2Lo, h2Hi;
                        Mult64To128(mLo, P64_2, out h2Lo, out h2Hi);
                        h2Hi += mHi * P64_2;
                        return ToResultBytes(true, Avalanche(h2Lo), Avalanche(h2Hi));
                    }
                }
                if (len <= 128)
                {
                    if (!is128)
                    {
                        ulong a = (ulong)len * P64_1;
                        int nb = ((len - 1) >> 5) + 1;
                        for (int i = nb - 1; i >= 0; i--)
                        {
                            a += Mix16B(inp, i * 16, sec, i * 32, seed);
                            a += Mix16B(inp, len - 16 - i * 16, sec, i * 32 + 16, seed);
                        }
                        return ToResultBytes(false, Avalanche(a), 0);
                    }
                    else
                    {
                        ulong a0 = (ulong)len * P64_1, a1 = 0;
                        if (len > 32)
                        {
                            if (len > 64)
                            {
                                if (len > 96) Mix32B(inp, 48, len - 64, sec, 96, seed, ref a0, ref a1);
                                Mix32B(inp, 32, len - 48, sec, 64, seed, ref a0, ref a1);
                            }
                            Mix32B(inp, 16, len - 32, sec, 32, seed, ref a0, ref a1);
                        }
                        Mix32B(inp, 0, len - 16, sec, 0, seed, ref a0, ref a1);
                        ulong lo = a0 + a1;
                        ulong hi = a0 * P64_1 + a1 * P64_4 + ((ulong)len - seed) * P64_2;
                        lo = Avalanche(lo);
                        hi = 0UL - Avalanche(hi);
                        return ToResultBytes(true, lo, hi);
                    }
                }
                // 129..240 bytes
                if (!is128)
                {
                    ulong a = (ulong)len * P64_1;
                    int nbRounds = len / 16;
                    for (int i = 0; i < 8; i++) a += Mix16B(inp, 16 * i, sec, 16 * i, seed);
                    a = Avalanche(a);
                    for (int i = 8; i < nbRounds; i++) a += Mix16B(inp, 16 * i, sec, 16 * (i - 8) + 3, seed);
                    a += Mix16B(inp, len - 16, sec, 119, seed);
                    return ToResultBytes(false, Avalanche(a), 0);
                }
                else
                {
                    ulong a0 = (ulong)len * P64_1, a1 = 0;
                    int nbRounds = len / 32;
                    for (int i = 0; i < 4; i++) Mix32B(inp, 32 * i, 32 * i + 16, sec, 32 * i, seed, ref a0, ref a1);
                    a0 = Avalanche(a0);
                    a1 = Avalanche(a1);
                    for (int i = 4; i < nbRounds; i++) Mix32B(inp, 32 * i, 32 * i + 16, sec, 32 * (i - 4) + 3, seed, ref a0, ref a1);
                    Mix32B(inp, len - 16, len - 32, sec, 103, 0UL - seed, ref a0, ref a1);
                    ulong lo = a0 + a1;
                    ulong hi = a0 * P64_1 + a1 * P64_4 + ((ulong)len - seed) * P64_2;
                    lo = Avalanche(lo);
                    hi = 0UL - Avalanche(hi);
                    return ToResultBytes(true, lo, hi);
                }
            }

            private static uint SwapBytes32(uint x)
            {
                return ((x & 0xffu) << 24) | ((x & 0xff00u) << 8) | ((x & 0xff0000u) >> 8) | ((x & 0xff000000u) >> 24);
            }
            private static ulong SwapBytes64(ulong x)
            {
                return ((x & 0xffUL) << 56) | ((x & 0xff00UL) << 40) | ((x & 0xff0000UL) << 24) | ((x & 0xff000000UL) << 8) |
                       ((x & 0xff00000000UL) >> 8) | ((x & 0xff0000000000UL) >> 24) | ((x & 0xff000000000000UL) >> 40) | ((x & 0xff00000000000000UL) >> 56);
            }

            public override byte[] Final()
            {
                if (totalLen <= 240)
                {
                    return HashShort(buffer, (int)totalLen);
                }
                int stripesPerBlock = (secret.Length - 64) / 8;
                int nbStripes = (bufferedSize - 1) / 64;
                if (nbStripes > 0) ConsumeStripes(buffer, 0, nbStripes, stripesPerBlock);
                if (bufferedSize >= 64)
                {
                    Accumulate512(buffer, bufferedSize - 64, secret, secret.Length - 64 - 7);
                }
                else
                {
                    byte[] tail64 = new byte[64];
                    int fromPrev = 64 - bufferedSize;
                    Buffer.BlockCopy(lastStripe, bufferedSize, tail64, 0, fromPrev);
                    Buffer.BlockCopy(buffer, 0, tail64, fromPrev, bufferedSize);
                    Accumulate512(tail64, 0, secret, secret.Length - 64 - 7);
                }
                if (!is128)
                {
                    ulong h = MergeAccs(secret, 11, totalLen * P64_1);
                    return ToResultBytes(false, h, 0);
                }
                ulong lo = MergeAccs(secret, 11, totalLen * P64_1);
                ulong hi = MergeAccs(secret, secret.Length - 64 - 11, ~(totalLen * P64_2));
                return ToResultBytes(true, lo, hi);
            }

            public override PhpHasher CloneState()
            {
                var c = new Xxh3Hasher(is128, seed, hasCustomSecret ? secret : null);
                Buffer.BlockCopy(acc, 0, c.acc, 0, 64);
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 256);
                Buffer.BlockCopy(lastStripe, 0, c.lastStripe, 0, 64);
                c.bufferedSize = bufferedSize;
                c.nbStripesSoFar = nbStripesSoFar;
                c.totalLen = totalLen;
                return c;
            }
        }
    }
}
'@
