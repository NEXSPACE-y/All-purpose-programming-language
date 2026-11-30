        $script:ALLPhpHashCsPart2 = @'
namespace AllPhp.HashRuntime
{
    using System;
    using System.Text;

    public static partial class HashEngine
    {
        public static PhpHasher CreateRawHasher(string norm, bool hasSeed, ulong seed, byte[] secret)
        {
            switch (norm)
            {
                case "md2": return new Md2Hasher();
                case "md4": return new Md4Hasher();
                case "md5": return new Md5Hasher();
                case "sha1": return new Sha1Hasher();
                case "sha224": return new Sha256Hasher(true);
                case "sha256": return new Sha256Hasher(false);
                case "sha384": return new Sha512Hasher("sha384");
                case "sha512/224": return new Sha512Hasher("sha512/224");
                case "sha512/256": return new Sha512Hasher("sha512/256");
                case "sha512": return new Sha512Hasher("sha512");
                case "sha3-224": return new Sha3Hasher(224);
                case "sha3-256": return new Sha3Hasher(256);
                case "sha3-384": return new Sha3Hasher(384);
                case "sha3-512": return new Sha3Hasher(512);
                case "ripemd128": return new RipemdHasher(128);
                case "ripemd160": return new RipemdHasher(160);
                case "ripemd256": return new RipemdHasher(256);
                case "ripemd320": return new RipemdHasher(320);
                case "whirlpool": return new WhirlpoolHasher();
                case "tiger128,3": return new TigerHasher(128, 3);
                case "tiger160,3": return new TigerHasher(160, 3);
                case "tiger192,3": return new TigerHasher(192, 3);
                case "tiger128,4": return new TigerHasher(128, 4);
                case "tiger160,4": return new TigerHasher(160, 4);
                case "tiger192,4": return new TigerHasher(192, 4);
                case "snefru": return new SnefruHasher("snefru");
                case "snefru256": return new SnefruHasher("snefru256");
                case "gost": return new GostHasher(false);
                case "gost-crypto": return new GostHasher(true);
                case "adler32": return new Adler32Hasher();
                case "crc32": return new Crc32Hasher("crc32");
                case "crc32b": return new Crc32Hasher("crc32b");
                case "crc32c": return new Crc32Hasher("crc32c");
                case "fnv132": return new FnvHasher("fnv132", false, false);
                case "fnv1a32": return new FnvHasher("fnv1a32", false, true);
                case "fnv164": return new FnvHasher("fnv164", true, false);
                case "fnv1a64": return new FnvHasher("fnv1a64", true, true);
                case "joaat": return new JoaatHasher();
                case "murmur3a": return new Murmur3AHasher(hasSeed ? (uint)seed : 0u);
                case "murmur3c": return new Murmur3CHasher(hasSeed ? (uint)seed : 0u);
                case "murmur3f": return new Murmur3FHasher(hasSeed ? (uint)seed : 0u);
                case "xxh32": return new Xxh32Hasher(hasSeed ? (uint)seed : 0u);
                case "xxh64": return new Xxh64Hasher(hasSeed ? seed : 0UL);
                case "xxh3": return new Xxh3Hasher(false, hasSeed ? seed : 0UL, secret);
                case "xxh128": return new Xxh3Hasher(true, hasSeed ? seed : 0UL, secret);
                case "haval128,3": return new HavalHasher(128, 3);
                case "haval160,3": return new HavalHasher(160, 3);
                case "haval192,3": return new HavalHasher(192, 3);
                case "haval224,3": return new HavalHasher(224, 3);
                case "haval256,3": return new HavalHasher(256, 3);
                case "haval128,4": return new HavalHasher(128, 4);
                case "haval160,4": return new HavalHasher(160, 4);
                case "haval192,4": return new HavalHasher(192, 4);
                case "haval224,4": return new HavalHasher(224, 4);
                case "haval256,4": return new HavalHasher(256, 4);
                case "haval128,5": return new HavalHasher(128, 5);
                case "haval160,5": return new HavalHasher(160, 5);
                case "haval192,5": return new HavalHasher(192, 5);
                case "haval224,5": return new HavalHasher(224, 5);
                case "haval256,5": return new HavalHasher(256, 5);
                default: throw new ArgumentException("Unknown hash algorithm: " + norm);
            }
        }

        // ---- RIPEMD-128 / 160 / 256 / 320 ----
        private sealed class RipemdHasher : PhpHasher
        {
            private static readonly int[] RL160 = {
                0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,
                7,4,13,1,10,6,15,3,12,0,9,5,2,14,11,8,
                3,10,14,4,9,15,8,1,2,7,0,6,13,11,5,12,
                1,9,11,10,0,8,12,4,13,3,7,15,14,5,6,2,
                4,0,5,9,7,12,2,10,14,1,3,8,11,6,15,13
            };
            private static readonly int[] RR160 = {
                5,14,7,0,9,2,11,4,13,6,15,8,1,10,3,12,
                6,11,3,7,0,13,5,10,14,15,8,12,4,9,1,2,
                15,5,1,3,7,14,6,9,11,8,12,2,10,0,4,13,
                8,6,4,1,3,11,15,0,5,12,2,13,9,7,10,14,
                12,15,10,4,1,5,8,7,6,2,13,14,0,3,9,11
            };
            private static readonly int[] SL160 = {
                11,14,15,12,5,8,7,9,11,13,14,15,6,7,9,8,
                7,6,8,13,11,9,7,15,7,12,15,9,11,7,13,12,
                11,13,6,7,14,9,13,15,14,8,13,6,5,12,7,5,
                11,12,14,15,14,15,9,8,9,14,5,6,8,6,5,12,
                9,15,5,11,6,8,13,12,5,12,13,14,11,8,5,6
            };
            private static readonly int[] SR160 = {
                8,9,9,11,13,15,15,5,7,7,8,11,14,14,12,6,
                9,13,15,7,12,8,9,11,7,7,12,7,6,15,13,11,
                9,7,15,11,8,6,6,14,12,13,5,14,13,13,7,5,
                15,5,8,11,14,14,6,14,6,9,12,9,12,5,15,8,
                8,5,12,9,12,5,14,6,8,13,6,5,15,13,11,11
            };

            private readonly int bits;
            private readonly int words;
            private uint[] state = new uint[10];
            private ulong countBits = 0;
            private byte[] buffer = new byte[64];

            public RipemdHasher(int bits)
            {
                this.bits = bits;
                this.words = bits / 32;
                state[0] = 0x67452301u; state[1] = 0xefcdab89u; state[2] = 0x98badcfeu; state[3] = 0x10325476u;
                if (bits == 256)
                {
                    state[4] = 0x76543210u; state[5] = 0xfedcba98u; state[6] = 0x89abcdefu; state[7] = 0x01234567u;
                }
                else
                {
                    state[4] = 0xc3d2e1f0u; state[5] = 0x76543210u; state[6] = 0xfedcba98u; state[7] = 0x89abcdefu; state[8] = 0x01234567u; state[9] = 0x3c2d1e0fu;
                }
            }
            public override string AlgoName { get { return "ripemd" + bits; } }
            public override int DigestSize { get { return bits / 8; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private static uint F0(uint x, uint y, uint z) { return x ^ y ^ z; }
            private static uint F1(uint x, uint y, uint z) { return (x & y) | (~x & z); }
            private static uint F2(uint x, uint y, uint z) { return (x | ~y) ^ z; }
            private static uint F3(uint x, uint y, uint z) { return (x & z) | (y & ~z); }
            private static uint F4(uint x, uint y, uint z) { return x ^ (y | ~z); }

            private static uint RndF(int r, uint x, uint y, uint z)
            {
                if (r == 0) return F0(x, y, z);
                if (r == 1) return F1(x, y, z);
                if (r == 2) return F2(x, y, z);
                if (r == 3) return F3(x, y, z);
                return F4(x, y, z);
            }

            private static readonly uint[] KL = { 0x00000000u, 0x5A827999u, 0x6ED9EBA1u, 0x8F1BBCDCu, 0xA953FD4Eu };
            private static readonly uint[] KR128 = { 0x50A28BE6u, 0x5C4DD124u, 0x6D703EF3u, 0x00000000u };
            private static readonly uint[] KR160 = { 0x50A28BE6u, 0x5C4DD124u, 0x6D703EF3u, 0x7A6D76E9u, 0x00000000u };

            private void Transform(byte[] block, int off)
            {
                uint[] x = new uint[16];
                for (int i = 0; i < 16; i++) x[i] = ReadUInt32LE(block, off + i * 4);

                if (bits == 128 || bits == 256)
                {
                    bool is256 = (bits == 256);
                    uint al = state[0], bl = state[1], cl = state[2], dl = state[3];
                    uint ar = is256 ? state[4] : state[0], br = is256 ? state[5] : state[1], cr = is256 ? state[6] : state[2], dr = is256 ? state[7] : state[3];
                    for (int r = 0; r < 4; r++)
                    {
                        for (int j = 0; j < 16; j++)
                        {
                            int idx = r * 16 + j;
                            uint tl = RotL32(al + RndF(r, bl, cl, dl) + x[RL160[idx]] + KL[r], SL160[idx]);
                            al = dl; dl = cl; cl = bl; bl = tl;
                            uint tr = RotL32(ar + RndF(3 - r, br, cr, dr) + x[RR160[idx]] + KR128[r], SR160[idx]);
                            ar = dr; dr = cr; cr = br; br = tr;
                        }
                        if (is256)
                        {
                            if (r == 0) { uint t = al; al = ar; ar = t; }
                            else if (r == 1) { uint t = bl; bl = br; br = t; }
                            else if (r == 2) { uint t = cl; cl = cr; cr = t; }
                            else { uint t = dl; dl = dr; dr = t; }
                        }
                    }
                    if (!is256)
                    {
                        uint t = state[1] + cl + dr;
                        state[1] = state[2] + dl + ar;
                        state[2] = state[3] + al + br;
                        state[3] = state[0] + bl + cr;
                        state[0] = t;
                    }
                    else
                    {
                        state[0] += al; state[1] += bl; state[2] += cl; state[3] += dl;
                        state[4] += ar; state[5] += br; state[6] += cr; state[7] += dr;
                    }
                }
                else
                {
                    bool is320 = (bits == 320);
                    uint al = state[0], bl = state[1], cl = state[2], dl = state[3], el = state[4];
                    uint ar = is320 ? state[5] : state[0], br = is320 ? state[6] : state[1], cr = is320 ? state[7] : state[2], dr = is320 ? state[8] : state[3], er = is320 ? state[9] : state[4];
                    for (int r = 0; r < 5; r++)
                    {
                        for (int j = 0; j < 16; j++)
                        {
                            int idx = r * 16 + j;
                            uint tl = RotL32(al + RndF(r, bl, cl, dl) + x[RL160[idx]] + KL[r], SL160[idx]) + el;
                            al = el; el = dl; dl = RotL32(cl, 10); cl = bl; bl = tl;
                            uint tr = RotL32(ar + RndF(4 - r, br, cr, dr) + x[RR160[idx]] + KR160[r], SR160[idx]) + er;
                            ar = er; er = dr; dr = RotL32(cr, 10); cr = br; br = tr;
                        }
                        if (is320)
                        {
                            if (r == 0) { uint t = bl; bl = br; br = t; }
                            else if (r == 1) { uint t = dl; dl = dr; dr = t; }
                            else if (r == 2) { uint t = al; al = ar; ar = t; }
                            else if (r == 3) { uint t = cl; cl = cr; cr = t; }
                            else { uint t = el; el = er; er = t; }
                        }
                    }
                    if (!is320)
                    {
                        uint t = state[1] + cl + dr;
                        state[1] = state[2] + dl + er;
                        state[2] = state[3] + el + ar;
                        state[3] = state[4] + al + br;
                        state[4] = state[0] + bl + cr;
                        state[0] = t;
                    }
                    else
                    {
                        state[0] += al; state[1] += bl; state[2] += cl; state[3] += dl; state[4] += el;
                        state[5] += ar; state[6] += br; state[7] += cr; state[8] += dr; state[9] += er;
                    }
                }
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
                byte[] bitsArr = new byte[8];
                WriteUInt64LE(countBits, bitsArr, 0);
                int index = (int)((countBits >> 3) & 63UL);
                int padLen = (index < 56) ? (56 - index) : (120 - index);
                byte[] pad = new byte[padLen];
                pad[0] = 0x80;
                Update(pad, 0, padLen);
                Update(bitsArr, 0, 8);
                byte[] res = new byte[words * 4];
                for (int i = 0; i < words; i++) WriteUInt32LE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new RipemdHasher(bits);
                Buffer.BlockCopy(state, 0, c.state, 0, 40);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                int stLen = (bits == 128) ? 4 : ((bits == 160) ? 5 : ((bits == 256) ? 8 : 10));
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[stLen + 3];
                for (int i = 0; i < stLen; i++) res[i] = unchecked((int)state[i]);
                PackU64LE(countBits, res, stLen);
                res[stLen + 2] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                int stLen = (bits == 128) ? 4 : ((bits == 160) ? 5 : ((bits == 256) ? 8 : 10));
                if (items == null || items.Length != stLen + 3) return -1;
                uint[] st = new uint[stLen]; ulong cb; byte[] b;
                for (int i = 0; i < stLen; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                if (!TryReadU64LE(items, stLen, out cb) || !TryReadBytes(items, stLen + 2, 64, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, stLen * 4);
                countBits = cb;
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- Whirlpool ----
        private sealed class WhirlpoolHasher : PhpHasher
        {
            private static readonly byte[] EBox = { 1, 0xb, 9, 0xc, 0xd, 6, 0xf, 3, 0xe, 8, 7, 4, 0xa, 2, 5, 0 };
            private static readonly byte[] EInvBox = { 0xf, 0, 0xd, 7, 0xb, 0xe, 5, 0xa, 9, 2, 0xc, 1, 3, 4, 8, 6 };
            private static readonly byte[] RBox = { 7, 0xc, 0xb, 0xd, 0xe, 4, 9, 0xf, 6, 3, 8, 0xa, 2, 5, 1, 0 };
            private static readonly ulong[,] C = new ulong[8, 256];
            private static readonly ulong[] RC = BuildWhirlpoolTables();

            private static byte MulGF256(int a, int b)
            {
                int p = 0;
                for (int i = 0; i < 8; i++)
                {
                    if ((b & 1) != 0) p ^= a;
                    bool hi = (a & 0x80) != 0;
                    a = (a << 1) & 0xFF;
                    if (hi) a ^= 0x1D; // poly x^8+x^4+x^3+x^2+1 = 0x11D
                    b >>= 1;
                }
                return (byte)p;
            }

            private static ulong[] BuildWhirlpoolTables()
            {
                byte[] sbox = new byte[256];
                for (int x = 0; x < 256; x++)
                {
                    int u = EBox[(x >> 4) & 0xf];
                    int v = EInvBox[x & 0xf];
                    int r = RBox[u ^ v];
                    int ul = EBox[u ^ r];
                    int vl = EInvBox[v ^ r];
                    sbox[x] = (byte)((ul << 4) | vl);
                }
                byte[] circ = { 1, 1, 4, 1, 8, 5, 2, 9 };
                for (int x = 0; x < 256; x++)
                {
                    byte sb = sbox[x];
                    ulong baseRow = 0;
                    for (int col = 0; col < 8; col++)
                    {
                        byte m = MulGF256(sb, circ[col]);
                        baseRow = (baseRow << 8) | m;
                    }
                    for (int t = 0; t < 8; t++)
                    {
                        C[t, x] = (t == 0) ? baseRow : ((baseRow >> (8 * t)) | (baseRow << (64 - 8 * t)));
                    }
                }
                ulong[] rc = new ulong[11];
                for (int r = 1; r <= 10; r++)
                {
                    int baseIdx = 8 * (r - 1);
                    rc[r] = (C[0, baseIdx] & 0xff00000000000000UL) ^
                            (C[1, baseIdx + 1] & 0x00ff000000000000UL) ^
                            (C[2, baseIdx + 2] & 0x0000ff0000000000UL) ^
                            (C[3, baseIdx + 3] & 0x000000ff00000000UL) ^
                            (C[4, baseIdx + 4] & 0x00000000ff000000UL) ^
                            (C[5, baseIdx + 5] & 0x0000000000ff0000UL) ^
                            (C[6, baseIdx + 6] & 0x000000000000ff00UL) ^
                            (C[7, baseIdx + 7] & 0x00000000000000ffUL);
                }
                return rc;
            }

            private ulong[] hashState = new ulong[8];
            private byte[] bitLength = new byte[32]; // 256-bit big-endian bit length
            private byte[] buffer = new byte[64];
            private int bufferBits = 0;

            public override string AlgoName { get { return "whirlpool"; } }
            public override int DigestSize { get { return 64; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private void ProcessBlock(byte[] block, int off)
            {
                ulong[] K = new ulong[8];
                ulong[] st = new ulong[8];
                ulong[] L = new ulong[8];
                ulong[] blockWords = new ulong[8];
                for (int i = 0; i < 8; i++)
                {
                    blockWords[i] = ReadUInt64BE(block, off + i * 8);
                    K[i] = hashState[i];
                    st[i] = blockWords[i] ^ K[i];
                }
                for (int r = 1; r <= 10; r++)
                {
                    for (int i = 0; i < 8; i++)
                    {
                        L[i] = C[0, (int)(K[i] >> 56) & 0xff] ^
                               C[1, (int)(K[(i + 7) & 7] >> 48) & 0xff] ^
                               C[2, (int)(K[(i + 6) & 7] >> 40) & 0xff] ^
                               C[3, (int)(K[(i + 5) & 7] >> 32) & 0xff] ^
                               C[4, (int)(K[(i + 4) & 7] >> 24) & 0xff] ^
                               C[5, (int)(K[(i + 3) & 7] >> 16) & 0xff] ^
                               C[6, (int)(K[(i + 2) & 7] >> 8) & 0xff] ^
                               C[7, (int)K[(i + 1) & 7] & 0xff];
                    }
                    L[0] ^= RC[r];
                    for (int i = 0; i < 8; i++) K[i] = L[i];
                    for (int i = 0; i < 8; i++)
                    {
                        L[i] = K[i] ^
                               C[0, (int)(st[i] >> 56) & 0xff] ^
                               C[1, (int)(st[(i + 7) & 7] >> 48) & 0xff] ^
                               C[2, (int)(st[(i + 6) & 7] >> 40) & 0xff] ^
                               C[3, (int)(st[(i + 5) & 7] >> 32) & 0xff] ^
                               C[4, (int)(st[(i + 4) & 7] >> 24) & 0xff] ^
                               C[5, (int)(st[(i + 3) & 7] >> 16) & 0xff] ^
                               C[6, (int)(st[(i + 2) & 7] >> 8) & 0xff] ^
                               C[7, (int)st[(i + 1) & 7] & 0xff];
                    }
                    for (int i = 0; i < 8; i++) st[i] = L[i];
                }
                for (int i = 0; i < 8; i++) hashState[i] ^= st[i] ^ blockWords[i];
            }

            public override void Update(byte[] data, int offset, int count)
            {
                ulong bitsToAdd = (ulong)count << 3;
                ulong carry = bitsToAdd;
                for (int i = 31; i >= 0 && carry > 0; i--)
                {
                    carry += bitLength[i];
                    bitLength[i] = (byte)(carry & 0xFF);
                    carry >>= 8;
                }
                int bufPos = bufferBits >> 3;
                int rem = count;
                int pos = offset;
                if (bufPos > 0)
                {
                    int take = Math.Min(64 - bufPos, rem);
                    Buffer.BlockCopy(data, pos, buffer, bufPos, take);
                    bufPos += take; pos += take; rem -= take;
                    if (bufPos == 64) { ProcessBlock(buffer, 0); bufPos = 0; }
                }
                while (rem >= 64) { ProcessBlock(data, pos); pos += 64; rem -= 64; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, buffer, 0, rem); bufPos = rem; }
                bufferBits = bufPos << 3;
            }

            public override byte[] Final()
            {
                int bufPos = bufferBits >> 3;
                buffer[bufPos++] = 0x80;
                if (bufPos > 32)
                {
                    while (bufPos < 64) buffer[bufPos++] = 0;
                    ProcessBlock(buffer, 0);
                    bufPos = 0;
                }
                while (bufPos < 32) buffer[bufPos++] = 0;
                Buffer.BlockCopy(bitLength, 0, buffer, 32, 32);
                ProcessBlock(buffer, 0);
                byte[] res = new byte[64];
                for (int i = 0; i < 8; i++) WriteUInt64BE(hashState[i], res, i * 8);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new WhirlpoolHasher();
                Buffer.BlockCopy(hashState, 0, c.hashState, 0, 64);
                Buffer.BlockCopy(bitLength, 0, c.bitLength, 0, 32);
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                c.bufferBits = bufferBits;
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] bl = new byte[32]; Buffer.BlockCopy(bitLength, 0, bl, 0, 32);
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                object[] res = new object[20];
                for (int i = 0; i < 8; i++) PackU64LE(hashState[i], res, i * 2);
                res[16] = bl;
                res[17] = bufferBits >> 3;
                res[18] = bufferBits;
                res[19] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 20) return -1;
                ulong[] hs = new ulong[8]; byte[] bl; int bp, bb; byte[] b;
                for (int i = 0; i < 8; i++) { if (!TryReadU64LE(items, i * 2, out hs[i])) return -1024; }
                if (!TryReadBytes(items, 16, 32, out bl) || !TryReadSignedInt(items, 17, out bp) || !TryReadSignedInt(items, 18, out bb) || !TryReadBytes(items, 19, 64, out b)) return -1024;
                if (bp < 0 || bp >= 64 || bb < 0 || bb >= 512) return -2000;
                Buffer.BlockCopy(hs, 0, hashState, 0, 64);
                Buffer.BlockCopy(bl, 0, bitLength, 0, 32);
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                bufferBits = bb;
                return 0;
            }
        }

        // ---- Tiger (128/160/192, 3 or 4 passes) ----
        private sealed class TigerHasher : PhpHasher
        {
            private static readonly ulong[] T1 = new ulong[256];
            private static readonly ulong[] T2 = new ulong[256];
            private static readonly ulong[] T3 = new ulong[256];
            private static readonly ulong[] T4 = new ulong[256];
            private static readonly bool SboxesInit = InitTigerSboxes();

            private static void TigerRound(ref ulong a, ref ulong b, ref ulong c, ulong x, ulong mul)
            {
                c ^= x;
                a -= T1[(int)(byte)c] ^ T2[(int)(byte)(c >> 16)] ^ T3[(int)(byte)(c >> 32)] ^ T4[(int)(byte)(c >> 48)];
                b += T4[(int)(byte)(c >> 8)] ^ T3[(int)(byte)(c >> 24)] ^ T2[(int)(byte)(c >> 40)] ^ T1[(int)(byte)(c >> 56)];
                b *= mul;
            }

            private static void TigerPass(ref ulong a, ref ulong b, ref ulong c, ulong[] x, ulong mul)
            {
                TigerRound(ref a, ref b, ref c, x[0], mul);
                TigerRound(ref b, ref c, ref a, x[1], mul);
                TigerRound(ref c, ref a, ref b, x[2], mul);
                TigerRound(ref a, ref b, ref c, x[3], mul);
                TigerRound(ref b, ref c, ref a, x[4], mul);
                TigerRound(ref c, ref a, ref b, x[5], mul);
                TigerRound(ref a, ref b, ref c, x[6], mul);
                TigerRound(ref b, ref c, ref a, x[7], mul);
            }

            private static void TigerKeySchedule(ulong[] x)
            {
                x[0] -= x[7] ^ 0xA5A5A5A5A5A5A5A5UL; x[1] ^= x[0]; x[2] += x[1];
                x[3] -= x[2] ^ ((~x[1]) << 19); x[4] ^= x[3]; x[5] += x[4];
                x[6] -= x[5] ^ ((~x[4]) >> 23); x[7] ^= x[6];
                x[0] += x[7]; x[1] -= x[0] ^ ((~x[7]) << 19); x[2] ^= x[1];
                x[3] += x[2]; x[4] -= x[3] ^ ((~x[2]) >> 23); x[5] ^= x[4];
                x[6] += x[5]; x[7] -= x[6] ^ 0x0123456789ABCDEFUL;
            }

            private static void TigerCompressWords(ulong[] srcX, ref ulong a, ref ulong b, ref ulong c, int passes)
            {
                ulong[] x = new ulong[8];
                Buffer.BlockCopy(srcX, 0, x, 0, 64);
                ulong aa = a, bb = b, cc = c;
                for (int p = 0; p < passes; p++)
                {
                    if (p != 0) TigerKeySchedule(x);
                    ulong mul = (p == 0) ? 5UL : ((p == 1) ? 7UL : 9UL);
                    TigerPass(ref a, ref b, ref c, x, mul);
                    ulong tmpa = a; a = c; c = b; b = tmpa;
                }
                a ^= aa; b -= bb; c += cc;
            }

            private static bool InitTigerSboxes()
            {
                byte[] str = Encoding.ASCII.GetBytes("Tiger - A Fast New Hash Function, by Ross Anderson and Eli Biham");
                ulong a = 0x0123456789ABCDEFUL, b = 0xFEDCBA9876543210UL, c = 0xF096A5B4C3B2E187UL;
                ulong[] x = new ulong[8];
                for (int i = 0; i < 8; i++) x[i] = ReadUInt64LE(str, i * 8);

                for (int i = 0; i < 1024; i++)
                {
                    ulong val = (ulong)(i & 0xff) * 0x0101010101010101UL;
                    int idx = i & 0xff;
                    if (i < 256) T1[idx] = val;
                    else if (i < 512) T2[idx] = val;
                    else if (i < 768) T3[idx] = val;
                    else T4[idx] = val;
                }
                int abc = 2;
                for (int cnt = 0; cnt < 5; cnt++)
                {
                    for (int i = 0; i < 256; i++)
                    {
                        for (int sb = 0; sb < 4; sb++)
                        {
                            abc++;
                            if (abc == 3)
                            {
                                abc = 0;
                                TigerCompressWords(x, ref a, ref b, ref c, 3);
                            }
                            ulong[] tbl = (sb == 0) ? T1 : ((sb == 1) ? T2 : ((sb == 2) ? T3 : T4));
                            ulong mixVal = (abc == 0) ? a : ((abc == 1) ? b : c);
                            for (int bIdx = 0; bIdx < 8; bIdx++)
                            {
                                byte bt = (byte)((mixVal >> (bIdx * 8)) & 0xFF);
                                ulong tmp = (tbl[i] >> (bIdx * 8)) & 0xFFUL;
                                ulong tmp2 = (tbl[bt] >> (bIdx * 8)) & 0xFFUL;
                                tbl[i] = (tbl[i] & ~(0xFFUL << (bIdx * 8))) | (tmp2 << (bIdx * 8));
                                tbl[bt] = (tbl[bt] & ~(0xFFUL << (bIdx * 8))) | (tmp << (bIdx * 8));
                            }
                        }
                    }
                }
                return true;
            }

            private readonly int bits;
            private readonly int passes;
            private ulong[] state = new ulong[] { 0x0123456789ABCDEFUL, 0xFEDCBA9876543210UL, 0xF096A5B4C3B2E187UL };
            private ulong countBytes = 0;
            private byte[] buffer = new byte[64];

            public TigerHasher(int bits, int passes)
            {
                bool unused = SboxesInit;
                this.bits = bits;
                this.passes = passes;
            }

            public override string AlgoName { get { return "tiger" + bits + "," + passes; } }
            public override int DigestSize { get { return bits / 8; } }
            public override int BlockSize { get { return 64; } }
            public override bool IsCrypto { get { return true; } }

            private void Compress(byte[] block, int off)
            {
                ulong[] x = new ulong[8];
                for (int i = 0; i < 8; i++) x[i] = ReadUInt64LE(block, off + i * 8);
                ulong a = state[0], b = state[1], c = state[2];
                TigerCompressWords(x, ref a, ref b, ref c, passes);
                state[0] = a; state[1] = b; state[2] = c;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)(countBytes & 63UL);
                countBytes += (ulong)count;
                int partLen = 64 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Compress(buffer, 0);
                        i = partLen;
                    }
                    while (i + 63 < count) { Compress(data, offset + i); i += 64; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                ulong totalBits = countBytes << 3;
                int index = (int)(countBytes & 63UL);
                buffer[index++] = 0x01;
                if (index > 56)
                {
                    while (index < 64) buffer[index++] = 0;
                    Compress(buffer, 0);
                    index = 0;
                }
                while (index < 56) buffer[index++] = 0;
                WriteUInt64LE(totalBits, buffer, 56);
                Compress(buffer, 0);
                // PHP ext/hash outputs Tiger state words as LE bytes in BE word or LE word? Check tiger.phpt!
                // In tiger.phpt: '' -> 3293ac630c13f024 5f92bbb1766e1616 7a4e58492dde73f3
                byte[] full = new byte[24];
                WriteUInt64LE(state[0], full, 0);
                WriteUInt64LE(state[1], full, 8);
                WriteUInt64LE(state[2], full, 16);
                int outLen = bits / 8;
                if (outLen == 24) return full;
                byte[] res = new byte[outLen];
                Buffer.BlockCopy(full, 0, res, 0, outLen);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new TigerHasher(bits, passes);
                Buffer.BlockCopy(state, 0, c.state, 0, 24);
                c.countBytes = countBytes;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 64);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[64]; Buffer.BlockCopy(buffer, 0, b, 0, 64);
                int len = (int)(countBytes & 63UL);
                ulong passed = (countBytes & ~63UL) << 3;
                object[] res = new object[10];
                for (int i = 0; i < 3; i++) PackU64LE(state[i], res, i * 2);
                PackU64LE(passed, res, 6);
                res[8] = b;
                res[9] = len;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 10) return -1;
                ulong[] st = new ulong[3]; ulong passed; byte[] b; int len;
                for (int i = 0; i < 3; i++) { if (!TryReadU64LE(items, i * 2, out st[i])) return -1024; }
                if (!TryReadU64LE(items, 6, out passed) || !TryReadBytes(items, 8, 64, out b) || !TryReadSignedInt(items, 9, out len)) return -1024;
                if (len < 0 || len >= 64) return -2000;
                Buffer.BlockCopy(st, 0, state, 0, 24);
                countBytes = (passed >> 3) + (ulong)len;
                Buffer.BlockCopy(b, 0, buffer, 0, 64);
                return 0;
            }
        }

        // ---- GOST R 34.11-94 (gost / gost-crypto) ----
        private sealed class GostHasher : PhpHasher
        {
            private static readonly byte[,] SboxTest = {
                { 4,10,9,2,13,8,0,14,6,11,1,12,7,15,5,3 },
                { 14,11,4,12,6,13,15,10,2,3,8,1,0,7,5,9 },
                { 5,8,1,13,10,3,4,2,14,15,12,7,6,0,9,11 },
                { 7,13,10,1,0,8,9,15,14,4,6,12,11,2,5,3 },
                { 6,12,7,1,5,15,13,8,4,10,9,14,0,3,11,2 },
                { 4,11,10,0,7,2,1,13,3,6,8,5,9,12,15,14 },
                { 13,11,4,1,3,15,5,9,0,10,14,7,6,8,2,12 },
                { 1,15,13,0,5,7,10,4,9,2,3,14,6,11,8,12 }
            };
            private static readonly byte[,] SboxCrypto = {
                { 10,4,5,6,8,1,3,7,13,12,14,0,9,2,11,15 },
                { 5,15,4,0,2,13,11,9,1,7,6,3,12,14,10,8 },
                { 7,15,12,14,9,4,1,0,3,11,5,2,6,10,8,13 },
                { 4,10,7,12,0,15,2,8,14,1,6,5,13,11,9,3 },
                { 7,6,4,11,9,12,2,10,1,8,0,14,15,13,3,5 },
                { 7,6,2,4,13,9,15,0,10,1,5,11,8,14,12,3 },
                { 13,14,4,1,7,0,5,10,3,12,8,15,6,2,9,11 },
                { 1,3,10,9,5,11,4,15,8,6,7,14,13,0,2,12 }
            };
            private static readonly uint[] GostC3 = new uint[] {
                0xff00ff00u, 0xff00ff00u, 0x00ff00ffu, 0x00ff00ffu, 0x00ffff00u, 0xff0000ffu, 0x000000ffu, 0xff00ffffu
            };
            private static readonly uint[,] TablesTest = BuildGostTables(SboxTest);
            private static readonly uint[,] TablesCrypto = BuildGostTables(SboxCrypto);

            private static uint[,] BuildGostTables(byte[,] sbox)
            {
                uint[,] t = new uint[4, 256];
                for (int i = 0; i < 256; i++)
                {
                    int lo = i & 0xf, hi = (i >> 4) & 0xf;
                    t[0, i] = RotL32((uint)(sbox[0, lo] | (sbox[1, hi] << 4)), 11);
                    t[1, i] = RotL32((uint)(sbox[2, lo] | (sbox[3, hi] << 4)) << 8, 11);
                    t[2, i] = RotL32((uint)(sbox[4, lo] | (sbox[5, hi] << 4)) << 16, 11);
                    t[3, i] = RotL32((uint)(sbox[6, lo] | (sbox[7, hi] << 4)) << 24, 11);
                }
                return t;
            }

            private readonly bool isCrypto;
            private uint[] state = new uint[8];
            private uint[] sum = new uint[8];
            private ulong countBits = 0;
            private byte[] buffer = new byte[32];
            private int inBuf = 0;

            public GostHasher(bool isCrypto) { this.isCrypto = isCrypto; }
            public override string AlgoName { get { return isCrypto ? "gost-crypto" : "gost"; } }
            public override int DigestSize { get { return 32; } }
            public override int BlockSize { get { return 32; } }
            public override bool IsCrypto { get { return true; } }

            private static void GostEncrypt(uint[,] t, uint[] k, uint[] s, out uint o0, out uint o1, int idx)
            {
                uint l = s[idx], r = s[idx + 1];
                int[] kIdx = {
                    0,1,2,3,4,5,6,7, 0,1,2,3,4,5,6,7, 0,1,2,3,4,5,6,7, 7,6,5,4,3,2,1,0
                };
                for (int i = 0; i < 32; i++)
                {
                    uint tmp = l + k[kIdx[i]];
                    uint f = t[0, tmp & 0xff] ^ t[1, (tmp >> 8) & 0xff] ^ t[2, (tmp >> 16) & 0xff] ^ t[3, (tmp >> 24) & 0xff];
                    uint nextL = r ^ f;
                    r = l; l = nextL;
                }
                o0 = r; o1 = l;
            }

            private static void TransformBlock(uint[,] t, uint[] h, uint[] m)
            {
                uint[] u = new uint[8];
                uint[] v = new uint[8];
                uint[] w = new uint[8];
                uint[] k = new uint[8];
                uint[] s = new uint[8];
                for (int i = 0; i < 8; i++) { u[i] = h[i]; v[i] = m[i]; w[i] = u[i] ^ v[i]; }

                for (int r = 0; r < 4; r++)
                {
                    // P(w) -> k
                    for (int i = 0; i < 4; i++)
                    {
                        uint w0 = w[i], w1 = w[i + 4];
                        k[i * 2] = (w0 & 0xff) | ((w0 & 0xff0000) >> 8) | ((w1 & 0xff) << 16) | ((w1 & 0xff0000) << 8);
                        k[i * 2 + 1] = ((w0 >> 8) & 0xff) | ((w0 >> 24) << 8) | (((w1 >> 8) & 0xff) << 16) | (((w1 >> 24) & 0xff) << 24);
                    }
                    // Actually standard P permutation byte-wise: P(y[0..31]) has y[i+8*k] -> k[4*i+k]
                    byte[] wb = new byte[32];
                    for (int i = 0; i < 8; i++) WriteUInt32LE(w[i], wb, i * 4);
                    byte[] kb = new byte[32];
                    for (int i = 0; i < 4; i++)
                        for (int j = 0; j < 8; j++) kb[i * 8 + j] = wb[j * 4 + i]; // wait: k[i + 4*0..]
                    // Correct GOST P: P(w) packs byte (4*a + b) -> (8*b + a)? No, P(y)[4*k + i] = y[8*i + k] for i=0..3, k=0..7 => indices 0,8,16,24, 1,9,17,25...
                    for (int pIdx = 0; pIdx < 32; pIdx++) kb[pIdx] = wb[((pIdx & 3) * 8) + (pIdx >> 2)];
                    for (int i = 0; i < 8; i++) k[i] = ReadUInt32LE(kb, i * 4);

                    GostEncrypt(t, k, h, out s[r * 2], out s[r * 2 + 1], r * 2);

                    if (r < 3)
                    {
                        uint u0 = u[0], u1 = u[1], u2 = u[2], u3 = u[3];
                        for (int i = 0; i < 6; i++) u[i] = u[i + 2];
                        u[6] = u0 ^ u2; u[7] = u1 ^ u3;
                        if (r == 1) for (int i = 0; i < 8; i++) u[i] ^= GostC3[i];
                        uint v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3];
                        for (int i = 0; i < 4; i++) v[i] = v[i + 4];
                        v[4] = v0 ^ v2; v[5] = v1 ^ v3; v[6] = v2 ^ v[0]; v[7] = v3 ^ v[1];
                        for (int i = 0; i < 8; i++) w[i] = u[i] ^ v[i];
                    }
                }

                // psi^12(s) ^ m -> psi(x) mixes word[0] = x[0]^x[1]^x[2]^x[3]^x[12]^x[15] (16-bit words)
                ushort[] sw = new ushort[16];
                for (int i = 0; i < 8; i++) { sw[i * 2] = (ushort)(s[i] & 0xffff); sw[i * 2 + 1] = (ushort)(s[i] >> 16); }
                for (int iter = 0; iter < 12; iter++)
                {
                    ushort nw = (ushort)(sw[0] ^ sw[1] ^ sw[2] ^ sw[3] ^ sw[12] ^ sw[15]);
                    for (int i = 0; i < 15; i++) sw[i] = sw[i + 1];
                    sw[15] = nw;
                }
                for (int i = 0; i < 16; i++) sw[i] ^= (ushort)(i % 2 == 0 ? (m[i / 2] & 0xffff) : (m[i / 2] >> 16));
                ushort nw2 = (ushort)(sw[0] ^ sw[1] ^ sw[2] ^ sw[3] ^ sw[12] ^ sw[15]);
                for (int i = 0; i < 15; i++) sw[i] = sw[i + 1];
                sw[15] = nw2;
                for (int i = 0; i < 16; i++) sw[i] ^= (ushort)(i % 2 == 0 ? (h[i / 2] & 0xffff) : (h[i / 2] >> 16));
                for (int iter = 0; iter < 61; iter++)
                {
                    ushort nw = (ushort)(sw[0] ^ sw[1] ^ sw[2] ^ sw[3] ^ sw[12] ^ sw[15]);
                    for (int i = 0; i < 15; i++) sw[i] = sw[i + 1];
                    sw[15] = nw;
                }
                for (int i = 0; i < 8; i++) h[i] = (uint)sw[i * 2] | ((uint)sw[i * 2 + 1] << 16);
            }

            private void ProcessBlock(byte[] block, int off)
            {
                uint[] m = new uint[8];
                for (int i = 0; i < 8; i++) m[i] = ReadUInt32LE(block, off + i * 4);
                TransformBlock(isCrypto ? TablesCrypto : TablesTest, state, m);
                // 256-bit sum with carry propagation
                ulong carry = 0;
                for (int i = 0; i < 8; i++)
                {
                    ulong acc = (ulong)sum[i] + m[i] + carry;
                    sum[i] = (uint)acc;
                    carry = acc >> 32;
                }
            }

            public override void Update(byte[] data, int offset, int count)
            {
                countBits += (ulong)count << 3;
                int pos = offset, rem = count;
                if (inBuf > 0)
                {
                    int take = Math.Min(32 - inBuf, rem);
                    Buffer.BlockCopy(data, pos, buffer, inBuf, take);
                    inBuf += take; pos += take; rem -= take;
                    if (inBuf == 32) { ProcessBlock(buffer, 0); inBuf = 0; }
                }
                while (rem >= 32) { ProcessBlock(data, pos); pos += 32; rem -= 32; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, buffer, 0, rem); inBuf = rem; }
            }

            public override byte[] Final()
            {
                uint[] h = new uint[8];
                Buffer.BlockCopy(state, 0, h, 0, 32);
                uint[] sCopy = new uint[8];
                Buffer.BlockCopy(sum, 0, sCopy, 0, 32);
                uint[,] tbl = isCrypto ? TablesCrypto : TablesTest;
                if (inBuf > 0)
                {
                    byte[] pad = new byte[32];
                    Buffer.BlockCopy(buffer, 0, pad, 0, inBuf);
                    uint[] m = new uint[8];
                    for (int i = 0; i < 8; i++) m[i] = ReadUInt32LE(pad, i * 4);
                    TransformBlock(tbl, h, m);
                    ulong carry = 0;
                    for (int i = 0; i < 8; i++)
                    {
                        ulong acc = (ulong)sCopy[i] + m[i] + carry;
                        sCopy[i] = (uint)acc;
                        carry = acc >> 32;
                    }
                }
                uint[] lenBlock = new uint[8];
                lenBlock[0] = (uint)countBits;
                lenBlock[1] = (uint)(countBits >> 32);
                TransformBlock(tbl, h, lenBlock);
                TransformBlock(tbl, h, sCopy);
                byte[] res = new byte[32];
                for (int i = 0; i < 8; i++) WriteUInt32LE(h[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new GostHasher(isCrypto);
                Buffer.BlockCopy(state, 0, c.state, 0, 32);
                Buffer.BlockCopy(sum, 0, c.sum, 0, 32);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 32);
                c.inBuf = inBuf;
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[32]; Buffer.BlockCopy(buffer, 0, b, 0, 32);
                object[] res = new object[20];
                for (int i = 0; i < 8; i++) res[i] = unchecked((int)state[i]);
                for (int i = 0; i < 8; i++) res[8 + i] = unchecked((int)sum[i]);
                PackU64LE(countBits, res, 16);
                res[18] = inBuf;
                res[19] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 20) return -1;
                uint[] st = new uint[8]; uint[] sm = new uint[8]; ulong cb; int ib; byte[] b;
                for (int i = 0; i < 8; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                for (int i = 0; i < 8; i++) { if (!TryReadInt32(items, 8 + i, out sm[i])) return -1024; }
                if (!TryReadU64LE(items, 16, out cb) || !TryReadSignedInt(items, 18, out ib) || !TryReadBytes(items, 19, 32, out b)) return -1024;
                if (ib < 0 || ib >= 32) return -2000;
                Buffer.BlockCopy(st, 0, state, 0, 32);
                Buffer.BlockCopy(sm, 0, sum, 0, 32);
                countBits = cb; inBuf = ib;
                Buffer.BlockCopy(b, 0, buffer, 0, 32);
                return 0;
            }
        }

        // ---- HAVAL (128/160/192/224/256, 3/4/5 passes) ----
        private sealed class HavalHasher : PhpHasher
        {
            private static readonly uint[] MC = new uint[] {
                0x243F6A88u,0x85A308D3u,0x13198A2Eu,0x03707344u,0xA4093822u,0x299F31D0u,0x082EFA98u,0xEC4E6C89u,
                0x452821E6u,0x38D01377u,0xBE5466CFu,0x34E90C6Cu,0xC0AC29B7u,0xC97C50DDu,0x3F84D5B5u,0xB5470917u,
                0x9216D5D9u,0x8979FB1Bu,0xD1310BA6u,0x98DFB5ACu,0x2FFD72DBu,0xD01ADFB7u,0xB8E1AFEDu,0x6A267E96u,
                0xBA7C9045u,0xF12C7F99u,0x24A19947u,0xB3916CF7u,0x0801F2E2u,0x858EFC16u,0x636920D8u,0x71574E69u,
                0xA458FEA3u,0xF4933D7Eu,0x0D95748Fu,0x728EB658u,0x718BCD58u,0x82154AEEu,0x7B54A41Du,0xC25A59B5u,
                0x9C30D539u,0x2AF26013u,0xC5D1B023u,0x286085F0u,0xCA417918u,0xB8DB38EFu,0x8E79DCB0u,0x603A180Eu,
                0x6C9E0E8Bu,0xB01E8A3Eu,0xD71577C1u,0xBD314B27u,0x78AF2FDAu,0x55605C60u,0xE65525F3u,0xAA55AB94u,
                0x57489862u,0x63E81440u,0x55CA396Au,0x2AAB10B6u,0xB4CC5C34u,0x1141E8CEu,0xA15486AFu,0x7C72E993u,
                0xB3EE1411u,0x636FBC2Au,0x2BA9C55Du,0x741831F6u,0xCE5C3E16u,0x9B87931Eu,0xAFD6BA33u,0x6C24CF5Cu,
                0x7A325381u,0x28958677u,0x3B8F4898u,0x6B4BB9AFu,0xC4BFE81Bu,0x66282193u,0x61D809CCu,0xFB21A991u,
                0x487CAC60u,0x5DEC8032u,0xEF845D5Du,0xE98575B1u,0xDC262302u,0xEB651B88u,0x23893E81u,0xD396ACC5u,
                0x0F6D6FF3u,0x83F44239u,0x2E0B4482u,0xA4842004u,0x69C8F04Au,0x9E1F9B5Eu,0x21C66842u,0xF6E96C9Au,
                0x670C9C61u,0xABD388F0u,0x6A51A0D2u,0xD8542F68u,0x960FA728u,0xAB5133A3u,0x6EEF0B6Cu,0x137A3BE4u,
                0xBA3BF050u,0x7EFB2A98u,0xA1F1651Du,0x39AF0176u,0x66CA593Eu,0x82430E88u,0x8CEE8619u,0x456F9FB4u,
                0x7D84A5C3u,0x3B8B5EBEu,0xE06F75D8u,0x85C12073u,0x401A449Fu,0x56C16AA6u,0x4ED3AA62u,0x363F7706u,
                0x1BFEDF72u,0x429B023Du,0x37D0D724u,0xD00A1248u,0xDB0FEAD3u,0x49F1C09Bu,0x075372C9u,0x80991B7Bu,
                0x25D479D8u,0xF6E8DEF7u,0xE3FE501Au,0xB6794C3Bu,0x976CE0BDu,0x04C006BAu,0xC1A94FB6u,0x409F60C4u,
                0x5E5C9EC2u,0x196A2463u,0x68FB6FAFu,0x3E6C53B5u,0x1339B2EBu,0x3B52EC6Fu,0x6DFC511Fu,0x9B30952Cu,
                0xCC814544u,0xAF5EBD09u,0xBEE3D004u,0xDE334AFDu,0x660F2807u,0x192E4BB3u,0xC0CBA857u,0x45C8740Fu,
                0xD20B5F39u,0xB9D3FBDBu,0x5579C0BDu,0x1A60320Au,0xD6A100C6u,0x402C7279u,0x679F25FEu,0xFB1FA3CCu
            };
            private static readonly int[] Ord2 = { 5,14,26,18,11,28,7,16,0,23,20,22,1,10,4,8,30,3,21,9,17,24,29,6,19,12,15,13,2,25,31,27 };
            private static readonly int[] Ord3 = { 19,9,4,20,28,17,8,22,29,14,25,12,24,30,16,26,31,15,7,3,1,0,18,27,13,6,21,10,23,11,5,2 };
            private static readonly int[] Ord4 = { 24,4,0,14,2,7,28,23,26,6,30,20,18,25,19,3,22,11,31,21,8,27,12,9,1,29,5,15,17,10,16,13 };
            private static readonly int[] Ord5 = { 27,3,21,26,17,11,20,29,19,0,12,7,13,8,31,10,5,9,14,30,18,6,28,24,2,23,16,22,4,1,25,15 };

            private readonly int bits;
            private readonly int passes;
            private uint[] state = new uint[] {
                0x243F6A88u, 0x85A308D3u, 0x13198A2Eu, 0x03707344u,
                0xA4093822u, 0x299F31D0u, 0x082EFA98u, 0xEC4E6C89u
            };
            private ulong countBits = 0;
            private byte[] buffer = new byte[128];

            public HavalHasher(int bits, int passes) { this.bits = bits; this.passes = passes; }
            public override string AlgoName { get { return "haval" + bits + "," + passes; } }
            public override int DigestSize { get { return bits / 8; } }
            public override int BlockSize { get { return 128; } }
            public override bool IsCrypto { get { return true; } }

            private static uint Phi1(uint x6, uint x5, uint x4, uint x3, uint x2, uint x1, uint x0)
            {
                return (x1 & x4) ^ (x2 & x5) ^ (x3 & x6) ^ (x0 & x1) ^ x0;
            }
            private static uint Phi2(uint x6, uint x5, uint x4, uint x3, uint x2, uint x1, uint x0)
            {
                return (x1 & x2 & x3) ^ (x2 & x4 & x5) ^ (x1 & x2) ^ (x1 & x4) ^ (x2 & x6) ^ (x3 & x5) ^ (x4 & x5) ^ (x0 & x2) ^ x0;
            }
            private static uint Phi3(uint x6, uint x5, uint x4, uint x3, uint x2, uint x1, uint x0)
            {
                return (x1 & x2 & x3) ^ (x1 & x4) ^ (x2 & x5) ^ (x3 & x6) ^ (x0 & x3) ^ x0;
            }
            private static uint Phi4(uint x6, uint x5, uint x4, uint x3, uint x2, uint x1, uint x0)
            {
                return (x1 & x2 & x3) ^ (x2 & x4 & x5) ^ (x3 & x4 & x6) ^ (x1 & x4) ^ (x2 & x6) ^ (x3 & x4) ^ (x3 & x5) ^ (x3 & x6) ^ (x4 & x5) ^ (x4 & x6) ^ (x0 & x4) ^ x0;
            }
            private static uint Phi5(uint x6, uint x5, uint x4, uint x3, uint x2, uint x1, uint x0)
            {
                return (x1 & x4) ^ (x2 & x5) ^ (x3 & x6) ^ (x0 & x1 & x2 & x3) ^ (x0 & x5) ^ x0;
            }

            private void Compress(byte[] block, int off)
            {
                uint[] w = new uint[32];
                for (int i = 0; i < 32; i++) w[i] = ReadUInt32LE(block, off + i * 4);
                uint[] E = new uint[8];
                Buffer.BlockCopy(state, 0, E, 0, 32);

                if (passes == 3)
                {
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi1(E[(1 - i) & 7], E[(0 - i) & 7], E[(3 - i) & 7], E[(5 - i) & 7], E[(6 - i) & 7], E[(2 - i) & 7], E[(4 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi2(E[(4 - i) & 7], E[(2 - i) & 7], E[(1 - i) & 7], E[(0 - i) & 7], E[(5 - i) & 7], E[(3 - i) & 7], E[(6 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord2[i]] + MC[8 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi3(E[(6 - i) & 7], E[(1 - i) & 7], E[(2 - i) & 7], E[(3 - i) & 7], E[(4 - i) & 7], E[(5 - i) & 7], E[(0 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord3[i]] + MC[40 + i];
                    }
                }
                else if (passes == 4)
                {
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi1(E[(2 - i) & 7], E[(6 - i) & 7], E[(1 - i) & 7], E[(4 - i) & 7], E[(5 - i) & 7], E[(3 - i) & 7], E[(0 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi2(E[(3 - i) & 7], E[(5 - i) & 7], E[(2 - i) & 7], E[(0 - i) & 7], E[(1 - i) & 7], E[(6 - i) & 7], E[(4 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord2[i]] + MC[8 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi3(E[(1 - i) & 7], E[(4 - i) & 7], E[(3 - i) & 7], E[(6 - i) & 7], E[(0 - i) & 7], E[(2 - i) & 7], E[(5 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord3[i]] + MC[40 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi4(E[(6 - i) & 7], E[(4 - i) & 7], E[(0 - i) & 7], E[(5 - i) & 7], E[(2 - i) & 7], E[(1 - i) & 7], E[(3 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord4[i]] + MC[72 + i];
                    }
                }
                else
                {
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi1(E[(3 - i) & 7], E[(4 - i) & 7], E[(1 - i) & 7], E[(0 - i) & 7], E[(5 - i) & 7], E[(2 - i) & 7], E[(6 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi2(E[(6 - i) & 7], E[(2 - i) & 7], E[(1 - i) & 7], E[(0 - i) & 7], E[(3 - i) & 7], E[(4 - i) & 7], E[(5 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord2[i]] + MC[8 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi3(E[(2 - i) & 7], E[(6 - i) & 7], E[(0 - i) & 7], E[(4 - i) & 7], E[(3 - i) & 7], E[(1 - i) & 7], E[(5 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord3[i]] + MC[40 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi4(E[(1 - i) & 7], E[(5 - i) & 7], E[(3 - i) & 7], E[(2 - i) & 7], E[(0 - i) & 7], E[(4 - i) & 7], E[(6 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord4[i]] + MC[72 + i];
                    }
                    for (int i = 0; i < 32; i++)
                    {
                        uint p = Phi5(E[(2 - i) & 7], E[(5 - i) & 7], E[(0 - i) & 7], E[(6 - i) & 7], E[(4 - i) & 7], E[(3 - i) & 7], E[(1 - i) & 7]);
                        E[7 - (i & 7)] = RotR32(p, 7) + RotR32(E[(7 - i) & 7], 11) + w[Ord5[i]] + MC[104 + i];
                    }
                }
                for (int i = 0; i < 8; i++) state[i] += E[i];
            }

            public override void Update(byte[] data, int offset, int count)
            {
                int index = (int)((countBits >> 3) & 127UL);
                countBits += (ulong)count << 3;
                int partLen = 128 - index;
                int i = 0;
                if (count >= partLen)
                {
                    if (index > 0)
                    {
                        Buffer.BlockCopy(data, offset, buffer, index, partLen);
                        Compress(buffer, 0);
                        i = partLen;
                    }
                    while (i + 127 < count) { Compress(data, offset + i); i += 128; }
                    index = 0;
                }
                if (i < count) Buffer.BlockCopy(data, offset + i, buffer, index, count - i);
            }

            public override byte[] Final()
            {
                int index = (int)((countBits >> 3) & 127UL);
                int padLen = (index < 118) ? (118 - index) : (246 - index);
                byte[] pad = new byte[padLen + 10];
                pad[0] = 0x01;
                int p = padLen;
                pad[p++] = (byte)((1 & 0x07) | ((passes & 0x07) << 3) | ((bits & 0x03) << 6));
                pad[p++] = (byte)(bits >> 2);
                WriteUInt64LE(countBits, pad, p);
                Update(pad, 0, pad.Length);

                uint[] d = new uint[8];
                Buffer.BlockCopy(state, 0, d, 0, 32);
                if (bits == 128)
                {
                    d[3] += (d[7] & 0xFF000000u) | (d[6] & 0x00FF0000u) | (d[5] & 0x0000FF00u) | (d[4] & 0x000000FFu);
                    d[2] += (((d[7] & 0x00FF0000u) | (d[6] & 0x0000FF00u) | (d[5] & 0x000000FFu)) << 8) | ((d[4] & 0xFF000000u) >> 24);
                    d[1] += (((d[7] & 0x0000FF00u) | (d[6] & 0x000000FFu)) << 16) | (((d[5] & 0xFF000000u) | (d[4] & 0x00FF0000u)) >> 16);
                    d[0] += ((d[7] & 0x000000FFu) << 24) | (((d[6] & 0xFF000000u) | (d[5] & 0x00FF0000u) | (d[4] & 0x0000FF00u)) >> 8);
                }
                else if (bits == 160)
                {
                    d[4] += ((d[7] & 0xFE000000u) | (d[6] & 0x01F80000u) | (d[5] & 0x0007F000u)) >> 12;
                    d[3] += ((d[7] & 0x01F80000u) | (d[6] & 0x0007F000u) | (d[5] & 0x00000FC0u)) >> 6;
                    d[2] += (d[7] & 0x0007F000u) | (d[6] & 0x00000FC0u) | (d[5] & 0x0000003Fu);
                    d[1] += RotR32((d[7] & 0x00000FC0u) | (d[6] & 0x0000003Fu) | (d[5] & 0xFE000000u), 25);
                    d[0] += RotR32((d[7] & 0x0000003Fu) | (d[6] & 0xFE000000u) | (d[5] & 0x01F80000u), 19);
                }
                else if (bits == 192)
                {
                    d[5] += ((d[7] & 0xFC000000u) | (d[6] & 0x03E00000u)) >> 21;
                    d[4] += ((d[7] & 0x03E00000u) | (d[6] & 0x001F0000u)) >> 16;
                    d[3] += ((d[7] & 0x001F0000u) | (d[6] & 0x0000FC00u)) >> 10;
                    d[2] += ((d[7] & 0x0000FC00u) | (d[6] & 0x000003E0u)) >> 5;
                    d[1] += (d[7] & 0x000003E0u) | (d[6] & 0x0000001Fu);
                    d[0] += RotR32((d[7] & 0x0000001Fu) | (d[6] & 0xFC000000u), 26);
                }
                else if (bits == 224)
                {
                    d[6] += d[7] & 0x0000000Fu;
                    d[5] += (d[7] >> 4) & 0x0000001Fu;
                    d[4] += (d[7] >> 9) & 0x0000000Fu;
                    d[3] += (d[7] >> 13) & 0x0000001Fu;
                    d[2] += (d[7] >> 18) & 0x0000000Fu;
                    d[1] += (d[7] >> 22) & 0x0000001Fu;
                    d[0] += (d[7] >> 27) & 0x0000001Fu;
                }
                int outWords = bits / 32;
                byte[] res = new byte[outWords * 4];
                for (int i = 0; i < outWords; i++) WriteUInt32LE(d[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new HavalHasher(bits, passes);
                Buffer.BlockCopy(state, 0, c.state, 0, 32);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 128);
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[128]; Buffer.BlockCopy(buffer, 0, b, 0, 128);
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
                if (!TryReadU64LE(items, 8, out cb) || !TryReadBytes(items, 10, 128, out b)) return -1024;
                Buffer.BlockCopy(st, 0, state, 0, 32);
                countBits = cb;
                Buffer.BlockCopy(b, 0, buffer, 0, 128);
                return 0;
            }
        }

        // ---- Snefru-256 (8 rounds, 16 standard S-boxes from Ralph Merkle Snefru-2.5a / PHP License 3.01) ----
        private sealed class SnefruHasher : PhpHasher
        {
            private static readonly uint[,] Tables = InitTables();
            private readonly string name;
            private uint[] state = new uint[16];
            private ulong countBits = 0;
            private byte[] buffer = new byte[32];
            private int inBuf = 0;

            private static uint[,] InitTables()
            {
                byte[] raw = Convert.FromBase64String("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");
                uint[,] t = new uint[16, 256];
                for (int i = 0; i < 4096; i++)
                {
                    t[i >> 8, i & 0xFF] = BitConverter.ToUInt32(raw, i * 4);
                }
                return t;
            }

            public SnefruHasher(string name) { this.name = name; }
            public override string AlgoName { get { return name; } }
            public override string SerializeAlgoName { get { return "snefru"; } }
            public override int DigestSize { get { return 32; } }
            public override int BlockSize { get { return 32; } }
            public override bool IsCrypto { get { return true; } }

            private static readonly int[] RotShifts = { 16, 8, 16, 24 };

            private static void SnefruCore(uint[] st)
            {
                uint[] B = new uint[16];
                for (int i = 0; i < 16; i++) B[i] = st[i];
                for (int idx = 0; idx < 8; idx++)
                {
                    int t0 = idx * 2;
                    int t1 = t0 + 1;
                    for (int b = 0; b < 4; b++)
                    {
                        for (int c = 0; c < 16; c++)
                        {
                            int tIdx = (((c >> 1) & 1) == 0) ? t0 : t1;
                            uint sbe = Tables[tIdx, (int)(B[c] & 0xFFu)];
                            B[(c + 15) & 15] ^= sbe;
                            B[(c + 1) & 15] ^= sbe;
                        }
                        int rshift = RotShifts[b];
                        for (int c = 0; c < 16; c++) B[c] = RotR32(B[c], rshift);
                    }
                }
                for (int i = 0; i < 8; i++) st[i] ^= B[15 - i];
            }

            private void Transform(byte[] block, int off)
            {
                for (int i = 0; i < 8; i++) state[8 + i] = ReadUInt32BE(block, off + i * 4);
                SnefruCore(state);
                for (int i = 8; i < 16; i++) state[i] = 0;
            }

            public override void Update(byte[] data, int offset, int count)
            {
                countBits += (ulong)count << 3;
                int pos = offset, rem = count;
                if (inBuf > 0)
                {
                    int take = Math.Min(32 - inBuf, rem);
                    Buffer.BlockCopy(data, pos, buffer, inBuf, take);
                    inBuf += take; pos += take; rem -= take;
                    if (inBuf == 32) { Transform(buffer, 0); inBuf = 0; }
                }
                while (rem >= 32) { Transform(data, pos); pos += 32; rem -= 32; }
                if (rem > 0) { Buffer.BlockCopy(data, pos, buffer, 0, rem); inBuf = rem; }
            }

            public override byte[] Final()
            {
                if (inBuf > 0)
                {
                    Array.Clear(buffer, inBuf, 32 - inBuf);
                    Transform(buffer, 0);
                }
                state[14] = (uint)(countBits >> 32);
                state[15] = (uint)countBits;
                SnefruCore(state);
                byte[] res = new byte[32];
                for (int i = 0; i < 8; i++) WriteUInt32BE(state[i], res, i * 4);
                return res;
            }

            public override PhpHasher CloneState()
            {
                var c = new SnefruHasher(name);
                Buffer.BlockCopy(state, 0, c.state, 0, 64);
                c.countBits = countBits;
                Buffer.BlockCopy(buffer, 0, c.buffer, 0, 32);
                c.inBuf = inBuf;
                return c;
            }
            public override object[] SerializeState()
            {
                byte[] b = new byte[32]; Buffer.BlockCopy(buffer, 0, b, 0, 32);
                object[] res = new object[20];
                for (int i = 0; i < 16; i++) res[i] = unchecked((int)state[i]);
                res[16] = unchecked((int)(uint)(countBits >> 32));
                res[17] = unchecked((int)(uint)countBits);
                res[18] = inBuf;
                res[19] = b;
                return res;
            }
            public override int UnserializeState(object[] items)
            {
                if (items == null || items.Length != 20) return -1;
                uint[] st = new uint[16]; uint cHi, cLo; int ib; byte[] b;
                for (int i = 0; i < 16; i++) { if (!TryReadInt32(items, i, out st[i])) return -1024; }
                if (!TryReadInt32(items, 16, out cHi) || !TryReadInt32(items, 17, out cLo) || !TryReadSignedInt(items, 18, out ib) || !TryReadBytes(items, 19, 32, out b)) return -1024;
                if (ib < 0 || ib >= 32) return -2000;
                Buffer.BlockCopy(st, 0, state, 0, 64);
                countBits = ((ulong)cHi << 32) | (ulong)cLo;
                inBuf = ib;
                Buffer.BlockCopy(b, 0, buffer, 0, 32);
                return 0;
            }
        }
    }
}
'@
        if (-not ('AllPhp.HashRuntime.HashEngine' -as [type])) {
            Import-AllPhpCachedTypeBlock 'hash' ($script:ALLPhpHashCsPart1 + "`n" + $script:ALLPhpHashCsPart2)
        }
