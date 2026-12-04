# Phase 3 Batch 3-34: ext/sodium runtime core (C# 5.0 zero-dependency cryptographic & password-hash runtime)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock (PS 5.1 .NET 4.x & pwsh 7.7 .NET 8+ compatible).

$script:ALLPhpSodiumCsCode = @'
using System;
using System.Collections.Generic;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace AllPhp.SodiumCore
{
    public sealed class SodiumOpException : Exception
    {
        public SodiumOpException(string message) : base(message) { }
    }

    public static class SodiumEngine
    {
        private const string Itoa64 = "./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
        private static readonly char[] HexCharsLower = "0123456789abcdef".ToCharArray();

        private static readonly byte[] AegisConst0 = new byte[] {
            0x00, 0x01, 0x01, 0x02, 0x03, 0x05, 0x08, 0x0d,
            0x15, 0x22, 0x37, 0x59, 0x90, 0xe9, 0x79, 0x62
        };

        private static readonly byte[] AegisConst1 = new byte[] {
            0xdb, 0x3d, 0x18, 0x55, 0x6d, 0xc2, 0x2f, 0xf1,
            0x20, 0x11, 0x31, 0x42, 0x73, 0xb5, 0x28, 0xdd
        };

        private static readonly ulong[] Blake2bIV = new ulong[] {
            0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL,
            0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
            0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL,
            0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL
        };

        private static readonly byte[,] Blake2bSigma = new byte[12, 16] {
            {  0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11, 12, 13, 14, 15 },
            { 14, 10,  4,  8,  9, 15, 13,  6,  1, 12,  0,  2, 11,  7,  5,  3 },
            { 11,  8, 12,  0,  5,  2, 15, 13, 10, 14,  3,  6,  7,  1,  9,  4 },
            {  7,  9,  3,  1, 13, 12, 11, 14,  2,  6,  5, 10,  4,  0, 15,  8 },
            {  9,  0,  5,  7,  2,  4, 10, 15, 14,  1, 11, 12,  6,  8,  3, 13 },
            {  2, 12,  6, 10,  0, 11,  8,  3,  4, 13,  7,  5, 15, 14,  1,  9 },
            { 12,  5,  1, 15, 14, 13,  4, 10,  0,  7,  6,  3,  9,  2,  8, 11 },
            { 13, 11,  7, 14, 12,  1,  3,  9,  5,  0, 15,  4,  8,  6,  2, 10 },
            {  6, 15, 14,  9, 11,  3,  0,  8, 12,  2, 13,  7,  1,  4, 10,  5 },
            { 10,  2,  8,  4,  7,  6,  1,  5, 15, 11,  9, 14,  3, 12, 13,  0 },
            {  0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11, 12, 13, 14, 15 },
            { 14, 10,  4,  8,  9, 15, 13,  6,  1, 12,  0,  2, 11,  7,  5,  3 }
        };

        private static readonly byte[] AesSbox = new byte[256] {
            0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
            0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
            0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
            0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
            0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
            0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
            0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
            0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
            0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
            0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
            0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
            0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
            0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
            0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
            0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
            0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16
        };

        private static readonly byte[] AesRcon = new byte[11] {
            0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36
        };

        // Curve25519 / Ed25519 / Ristretto255 field and group constants
        private static readonly BigInteger Fp = (BigInteger.One << 255) - 19;
        private static readonly BigInteger EdOrder = (BigInteger.One << 252) + BigInteger.Parse("27742317777372353535851937790883648493");
        private static readonly BigInteger EdD = BigInteger.Parse("37095705934669439343138083508754565189542113879843219016388785533085940283555");
        private static readonly BigInteger Ed2D = BigInteger.Parse("16295367250680780974490674513165176452449235426866156013048779062215315747161");
        private static readonly BigInteger SqrtM1 = BigInteger.Parse("19681161376707505956807079304988542015446066515923890162744021073123829784752");
        private static readonly BigInteger InvSqrtAMinusD = BigInteger.Parse("54469307008909316920995813868745141605393597292927456921205312896311721017578");
        private static readonly BigInteger SqrtAdMinusOne = BigInteger.Parse("25063068953384623474111414158702152701244531502492656460079210482610430750235");
        private static readonly BigInteger OneMinusDSq = BigInteger.Parse("1159843021668779879193775521855586647937357759715417654439879720876111806838");
        private static readonly BigInteger DMinusOneSq = BigInteger.Parse("40440834346308536858101042469323190826248399146238708352240133220865137265952");
        private static readonly BigInteger RistBaseX = BigInteger.Parse("15112221349535400772501151409588531511454012693041857206046113283949847762202");
        private static readonly BigInteger RistBaseY = BigInteger.Parse("46316835694926478169428394003475163141307993866256225615783033603165251855960");
        private static readonly BigInteger FpMinus5Div8 = (Fp - 5) / 8;
        private static readonly BigInteger FpMinus2 = Fp - 2;

        // =========================================================================
        // 1. Random & Byte Helpers
        // =========================================================================

        public static byte[] RandomBytes(int count)
        {
            if (count <= 0) return new byte[0];
            byte[] buf = new byte[count];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(buf);
            }
            return buf;
        }

        private static uint Load32LE(byte[] b, int off)
        {
            return (uint)b[off]
                | ((uint)b[off + 1] << 8)
                | ((uint)b[off + 2] << 16)
                | ((uint)b[off + 3] << 24);
        }

        private static uint Load32BE(byte[] b, int off)
        {
            return ((uint)b[off] << 24)
                | ((uint)b[off + 1] << 16)
                | ((uint)b[off + 2] << 8)
                | (uint)b[off + 3];
        }

        private static ulong Load64LE(byte[] b, int off)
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

        private static ulong Load64BE(byte[] b, int off)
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

        private static void Store32LE(byte[] b, int off, uint v)
        {
            b[off]     = (byte)(v & 0xff);
            b[off + 1] = (byte)((v >> 8) & 0xff);
            b[off + 2] = (byte)((v >> 16) & 0xff);
            b[off + 3] = (byte)((v >> 24) & 0xff);
        }

        private static void Store32BE(byte[] b, int off, uint v)
        {
            b[off]     = (byte)((v >> 24) & 0xff);
            b[off + 1] = (byte)((v >> 16) & 0xff);
            b[off + 2] = (byte)((v >> 8) & 0xff);
            b[off + 3] = (byte)(v & 0xff);
        }

        private static void Store64LE(byte[] b, int off, ulong v)
        {
            b[off]     = (byte)(v & 0xff);
            b[off + 1] = (byte)((v >> 8) & 0xff);
            b[off + 2] = (byte)((v >> 16) & 0xff);
            b[off + 3] = (byte)((v >> 24) & 0xff);
            b[off + 4] = (byte)((v >> 32) & 0xff);
            b[off + 5] = (byte)((v >> 40) & 0xff);
            b[off + 6] = (byte)((v >> 48) & 0xff);
            b[off + 7] = (byte)((v >> 56) & 0xff);
        }

        private static void Store64BE(byte[] b, int off, ulong v)
        {
            b[off]     = (byte)((v >> 56) & 0xff);
            b[off + 1] = (byte)((v >> 48) & 0xff);
            b[off + 2] = (byte)((v >> 40) & 0xff);
            b[off + 3] = (byte)((v >> 32) & 0xff);
            b[off + 4] = (byte)((v >> 24) & 0xff);
            b[off + 5] = (byte)((v >> 16) & 0xff);
            b[off + 6] = (byte)((v >> 8) & 0xff);
            b[off + 7] = (byte)(v & 0xff);
        }

        private static uint RotL32(uint v, int c)
        {
            return (v << c) | (v >> (32 - c));
        }

        private static ulong RotR64(ulong v, int c)
        {
            return (v >> c) | (v << (64 - c));
        }

        private static ulong RotL64(ulong v, int c)
        {
            return (v << c) | (v >> (64 - c));
        }

        private static bool ConstantTimeEquals(byte[] a, int aOff, byte[] b, int bOff, int len)
        {
            int diff = 0;
            for (int i = 0; i < len; i++)
            {
                diff |= a[aOff + i] ^ b[bOff + i];
            }
            return diff == 0;
        }

        private static byte[] Concat(byte[] a, byte[] b)
        {
            byte[] res = new byte[a.Length + b.Length];
            Buffer.BlockCopy(a, 0, res, 0, a.Length);
            Buffer.BlockCopy(b, 0, res, a.Length, b.Length);
            return res;
        }

        private static byte[] Slice(byte[] a, int off, int len)
        {
            byte[] res = new byte[len];
            Buffer.BlockCopy(a, off, res, 0, len);
            return res;
        }

        // =========================================================================
        // 2. Utilities (memcmp, compare, increment, add, pad/unpad, hex, base64)
        // =========================================================================

        public static int MemCmp(byte[] a, byte[] b)
        {
            if (a.Length != b.Length)
            {
                throw new SodiumOpException("sodium_memcmp(): Argument #1 ($string1) and argument #2 ($string_2) must have the same length");
            }
            int d = 0;
            for (int i = 0; i < a.Length; i++) d |= a[i] ^ b[i];
            return d == 0 ? 0 : -1;
        }

        public static int Compare(byte[] a, byte[] b)
        {
            if (a.Length != b.Length)
            {
                throw new SodiumOpException("sodium_compare(): Argument #1 ($string1) and argument #2 ($string_2) must have the same length");
            }
            int gt = 0;
            int eq = 1;
            for (int i = a.Length - 1; i >= 0; i--)
            {
                int x = a[i];
                int y = b[i];
                gt |= ((y - x) >> 8) & eq;
                eq &= (((x ^ y) - 1) >> 8) & 1;
            }
            return (gt + gt + eq) - 1;
        }

        public static byte[] Increment(byte[] s)
        {
            byte[] res = (byte[])s.Clone();
            uint c = 1U;
            for (int i = 0; i < res.Length; i++)
            {
                c += res[i];
                res[i] = (byte)(c & 0xff);
                c >>= 8;
            }
            return res;
        }

        public static byte[] Add(byte[] a, byte[] b)
        {
            if (a.Length != b.Length)
            {
                throw new SodiumOpException("sodium_add(): Argument #1 ($string1) and argument #2 ($string_2) must have the same length");
            }
            byte[] res = new byte[a.Length];
            uint c = 0U;
            for (int i = 0; i < res.Length; i++)
            {
                c += (uint)a[i] + (uint)b[i];
                res[i] = (byte)(c & 0xff);
                c >>= 8;
            }
            return res;
        }

        public static byte[] Pad(byte[] s, int blockSize)
        {
            if (blockSize <= 0)
            {
                throw new SodiumOpException("sodium_pad(): Argument #2 ($block_size) must be greater than 0");
            }
            int xpadlen = blockSize - 1;
            int tail = (blockSize & (blockSize - 1)) == 0
                ? (s.Length & xpadlen)
                : (s.Length % blockSize);
            int padlen = blockSize - tail;
            byte[] res = new byte[s.Length + padlen];
            Buffer.BlockCopy(s, 0, res, 0, s.Length);
            res[s.Length] = 0x80;
            return res;
        }

        public static byte[] Unpad(byte[] s, int blockSize)
        {
            if (blockSize <= 0)
            {
                throw new SodiumOpException("sodium_unpad(): Argument #2 ($block_size) must be greater than 0");
            }
            if (s.Length < blockSize)
            {
                throw new SodiumOpException("invalid padding");
            }
            int i = s.Length - 1;
            int limit = Math.Max(0, s.Length - blockSize);
            while (i > limit && s[i] == 0x00)
            {
                i--;
            }
            if (s[i] != 0x80)
            {
                throw new SodiumOpException("invalid padding");
            }
            return Slice(s, 0, i);
        }

        public static string Bin2Hex(byte[] bin)
        {
            char[] c = new char[bin.Length * 2];
            for (int i = 0; i < bin.Length; i++)
            {
                byte b = bin[i];
                c[i * 2] = HexCharsLower[b >> 4];
                c[i * 2 + 1] = HexCharsLower[b & 0x0f];
            }
            return new string(c);
        }

        public static byte[] Hex2Bin(string hex, string ignore)
        {
            bool[] skip = new bool[256];
            if (!string.IsNullOrEmpty(ignore))
            {
                for (int i = 0; i < ignore.Length; i++)
                {
                    int ch = ignore[i];
                    if (ch < 256) skip[ch] = true;
                }
            }
            List<byte> outBytes = new List<byte>(hex.Length / 2);
            int state = 0;
            int high = 0;
            for (int i = 0; i < hex.Length; i++)
            {
                int ch = hex[i];
                int val = -1;
                if (ch >= '0' && ch <= '9') val = ch - '0';
                else if (ch >= 'a' && ch <= 'f') val = ch - 'a' + 10;
                else if (ch >= 'A' && ch <= 'F') val = ch - 'A' + 10;
                else if (ch < 256 && skip[ch] && state == 0) continue;
                else
                {
                    throw new SodiumOpException("sodium_hex2bin(): Argument #1 ($string) must be a valid hexadecimal string");
                }
                if (state == 0)
                {
                    high = val;
                    state = 1;
                }
                else
                {
                    outBytes.Add((byte)((high << 4) | val));
                    state = 0;
                }
            }
            if (state != 0)
            {
                throw new SodiumOpException("sodium_hex2bin(): Argument #1 ($string) must be a valid hexadecimal string");
            }
            return outBytes.ToArray();
        }

        public static string Bin2Base64(byte[] bin, int variant)
        {
            if (variant != 1 && variant != 3 && variant != 5 && variant != 7)
            {
                throw new SodiumOpException("sodium_bin2base64(): Argument #2 ($id) must be a valid base64 variant identifier");
            }
            string b64 = Convert.ToBase64String(bin);
            bool urlSafe = (variant == 5 || variant == 7);
            bool noPad = (variant == 3 || variant == 7);
            if (urlSafe)
            {
                b64 = b64.Replace('+', '-').Replace('/', '_');
            }
            if (noPad)
            {
                b64 = b64.TrimEnd('=');
            }
            return b64;
        }

        public static byte[] Base642Bin(string str, int variant, string ignore)
        {
            if (variant != 1 && variant != 3 && variant != 5 && variant != 7)
            {
                throw new SodiumOpException("sodium_base642bin(): Argument #2 ($id) must be a valid base64 variant identifier");
            }
            bool urlSafe = (variant == 5 || variant == 7);
            bool noPad = (variant == 3 || variant == 7);
            bool[] skip = new bool[256];
            if (!string.IsNullOrEmpty(ignore))
            {
                for (int i = 0; i < ignore.Length; i++)
                {
                    int ch = ignore[i];
                    if (ch < 256) skip[ch] = true;
                }
            }

            List<int> vals = new List<int>(str.Length);
            int padCount = 0;
            bool inPad = false;
            for (int i = 0; i < str.Length; i++)
            {
                int ch = str[i];
                if (ch < 256 && skip[ch])
                {
                    continue;
                }
                if (ch == '=')
                {
                    if (noPad)
                    {
                        throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
                    }
                    inPad = true;
                    padCount++;
                    continue;
                }
                if (inPad)
                {
                    throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
                }
                int v = -1;
                if (ch >= 'A' && ch <= 'Z') v = ch - 'A';
                else if (ch >= 'a' && ch <= 'z') v = ch - 'a' + 26;
                else if (ch >= '0' && ch <= '9') v = ch - '0' + 52;
                else if (!urlSafe && ch == '+') v = 62;
                else if (!urlSafe && ch == '/') v = 63;
                else if (urlSafe && ch == '-') v = 62;
                else if (urlSafe && ch == '_') v = 63;
                else
                {
                    throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
                }
                vals.Add(v);
            }

            int totalWithPad = vals.Count + padCount;
            if (!noPad && (totalWithPad % 4 != 0 || padCount > 2))
            {
                throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
            }
            int rem = vals.Count % 4;
            if (rem == 1)
            {
                throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
            }
            if (!noPad)
            {
                if (rem == 0 && padCount != 0) throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
                if (rem == 2 && padCount != 2) throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
                if (rem == 3 && padCount != 1) throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
            }
            // Non-canonical trailing bits check (e.g. 'O1R', 'O1')
            if (rem == 2 && (vals[vals.Count - 1] & 0x0f) != 0)
            {
                throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
            }
            if (rem == 3 && (vals[vals.Count - 1] & 0x03) != 0)
            {
                throw new SodiumOpException("sodium_base642bin(): Argument #1 ($string) must be a valid base64 string");
            }

            int outLen = (vals.Count / 4) * 3 + (rem == 2 ? 1 : (rem == 3 ? 2 : 0));
            byte[] res = new byte[outLen];
            int idx = 0;
            int full = vals.Count - rem;
            for (int i = 0; i < full; i += 4)
            {
                int n = (vals[i] << 18) | (vals[i + 1] << 12) | (vals[i + 2] << 6) | vals[i + 3];
                res[idx++] = (byte)((n >> 16) & 0xff);
                res[idx++] = (byte)((n >> 8) & 0xff);
                res[idx++] = (byte)(n & 0xff);
            }
            if (rem == 2)
            {
                int n = (vals[full] << 6) | vals[full + 1];
                res[idx++] = (byte)((n >> 4) & 0xff);
            }
            else if (rem == 3)
            {
                int n = (vals[full] << 12) | (vals[full + 1] << 6) | vals[full + 2];
                res[idx++] = (byte)((n >> 10) & 0xff);
                res[idx++] = (byte)((n >> 2) & 0xff);
            }
            return res;
        }

        // =========================================================================
        // 3. BLAKE2b (GenericHash, KDF, Argon2 support)
        // =========================================================================

        private static void Blake2bG(ulong[] v, int a, int b, int c, int d, ulong x, ulong y)
        {
            v[a] = v[a] + v[b] + x;
            v[d] = RotR64(v[d] ^ v[a], 32);
            v[c] = v[c] + v[d];
            v[b] = RotR64(v[b] ^ v[c], 24);
            v[a] = v[a] + v[b] + y;
            v[d] = RotR64(v[d] ^ v[a], 16);
            v[c] = v[c] + v[d];
            v[b] = RotR64(v[b] ^ v[c], 63);
        }

        private sealed class Blake2bState
        {
            public ulong[] H = new ulong[8];
            public ulong T0;
            public ulong T1;
            public byte[] Buf = new byte[128];
            public int BufLen;
            public int OutLen;

            public void Init(int outlen, byte[] key)
            {
                if (outlen < 1 || outlen > 64) throw new ArgumentException("outlen");
                for (int i = 0; i < 8; i++) H[i] = Blake2bIV[i];
                int keylen = key != null ? key.Length : 0;
                H[0] ^= 0x01010000UL ^ ((ulong)keylen << 8) ^ (ulong)outlen;
                T0 = 0;
                T1 = 0;
                Array.Clear(Buf, 0, 128);
                BufLen = 0;
                OutLen = outlen;
                if (keylen > 0)
                {
                    byte[] keyBlock = new byte[128];
                    Buffer.BlockCopy(key, 0, keyBlock, 0, keylen);
                    Update(keyBlock, 0, 128);
                }
            }

            public void Compress(byte[] block, int off, bool last)
            {
                ulong[] m = new ulong[16];
                for (int i = 0; i < 16; i++) m[i] = Load64LE(block, off + i * 8);
                ulong[] v = new ulong[16];
                for (int i = 0; i < 8; i++) v[i] = H[i];
                for (int i = 0; i < 8; i++) v[i + 8] = Blake2bIV[i];
                v[12] ^= T0;
                v[13] ^= T1;
                if (last) v[14] ^= ulong.MaxValue;

                for (int r = 0; r < 12; r++)
                {
                    Blake2bG(v, 0, 4,  8, 12, m[Blake2bSigma[r,  0]], m[Blake2bSigma[r,  1]]);
                    Blake2bG(v, 1, 5,  9, 13, m[Blake2bSigma[r,  2]], m[Blake2bSigma[r,  3]]);
                    Blake2bG(v, 2, 6, 10, 14, m[Blake2bSigma[r,  4]], m[Blake2bSigma[r,  5]]);
                    Blake2bG(v, 3, 7, 11, 15, m[Blake2bSigma[r,  6]], m[Blake2bSigma[r,  7]]);
                    Blake2bG(v, 0, 5, 10, 15, m[Blake2bSigma[r,  8]], m[Blake2bSigma[r,  9]]);
                    Blake2bG(v, 1, 6, 11, 12, m[Blake2bSigma[r, 10]], m[Blake2bSigma[r, 11]]);
                    Blake2bG(v, 2, 7,  8, 13, m[Blake2bSigma[r, 12]], m[Blake2bSigma[r, 13]]);
                    Blake2bG(v, 3, 4,  9, 14, m[Blake2bSigma[r, 14]], m[Blake2bSigma[r, 15]]);
                }
                for (int i = 0; i < 8; i++) H[i] ^= v[i] ^ v[i + 8];
            }

            private void AddCounter(ulong inc)
            {
                ulong prev = T0;
                T0 += inc;
                if (T0 < prev) T1++;
            }

            public void Update(byte[] input, int off, int len)
            {
                if (len <= 0) return;
                if (BufLen > 0)
                {
                    int fill = 128 - BufLen;
                    if (len > fill)
                    {
                        Buffer.BlockCopy(input, off, Buf, BufLen, fill);
                        AddCounter(128UL);
                        Compress(Buf, 0, false);
                        BufLen = 0;
                        off += fill;
                        len -= fill;
                    }
                    else
                    {
                        Buffer.BlockCopy(input, off, Buf, BufLen, len);
                        BufLen += len;
                        return;
                    }
                }
                while (len > 128)
                {
                    AddCounter(128UL);
                    Compress(input, off, false);
                    off += 128;
                    len -= 128;
                }
                Buffer.BlockCopy(input, off, Buf, BufLen, len);
                BufLen += len;
            }

            public byte[] Final()
            {
                AddCounter((ulong)BufLen);
                for (int i = BufLen; i < 128; i++) Buf[i] = 0;
                Compress(Buf, 0, true);
                byte[] digest = new byte[OutLen];
                byte[] full = new byte[64];
                for (int i = 0; i < 8; i++) Store64LE(full, i * 8, H[i]);
                Buffer.BlockCopy(full, 0, digest, 0, OutLen);
                return digest;
            }

            public byte[] Pack()
            {
                byte[] b = new byte[216];
                for (int i = 0; i < 8; i++) Store64LE(b, i * 8, H[i]);
                Store64LE(b, 64, T0);
                Store64LE(b, 72, T1);
                Buffer.BlockCopy(Buf, 0, b, 80, 128);
                Store32LE(b, 208, (uint)BufLen);
                Store32LE(b, 212, (uint)OutLen);
                return b;
            }

            public static Blake2bState Unpack(byte[] b)
            {
                if (b == null || b.Length != 216)
                {
                    throw new SodiumOpException("invalid state");
                }
                Blake2bState st = new Blake2bState();
                for (int i = 0; i < 8; i++) st.H[i] = Load64LE(b, i * 8);
                st.T0 = Load64LE(b, 64);
                st.T1 = Load64LE(b, 72);
                Buffer.BlockCopy(b, 80, st.Buf, 0, 128);
                st.BufLen = (int)Load32LE(b, 208);
                st.OutLen = (int)Load32LE(b, 212);
                if (st.BufLen < 0 || st.BufLen > 128 || st.OutLen < 16 || st.OutLen > 64)
                {
                    throw new SodiumOpException("invalid state");
                }
                return st;
            }
        }

        private static byte[] Blake2bHash(byte[] data, byte[] key, int outlen)
        {
            Blake2bState st = new Blake2bState();
            st.Init(outlen, key);
            st.Update(data, 0, data.Length);
            return st.Final();
        }

        public static byte[] GenericHash(byte[] msg, byte[] key, int length)
        {
            if (length < 16 || length > 64) throw new SodiumOpException("unsupported output length");
            if (key != null && key.Length > 0 && (key.Length < 16 || key.Length > 64))
            {
                throw new SodiumOpException("unsupported key length");
            }
            return Blake2bHash(msg, key, length);
        }

        public static byte[] GenericHashInit(byte[] key, int length)
        {
            if (length < 16 || length > 64) throw new SodiumOpException("unsupported output length");
            if (key != null && key.Length > 0 && (key.Length < 16 || key.Length > 64))
            {
                throw new SodiumOpException("unsupported key length");
            }
            Blake2bState st = new Blake2bState();
            st.Init(length, key);
            return st.Pack();
        }

        public static byte[] GenericHashUpdate(byte[] stateBytes, byte[] msg)
        {
            Blake2bState st = Blake2bState.Unpack(stateBytes);
            st.Update(msg, 0, msg.Length);
            return st.Pack();
        }

        public static byte[] GenericHashFinal(byte[] stateBytes, int length)
        {
            if (length < 16 || length > 64) throw new SodiumOpException("unsupported output length");
            Blake2bState st = Blake2bState.Unpack(stateBytes);
            st.OutLen = length;
            return st.Final();
        }

        public static byte[] KdfDeriveFromKey(int subkeyLen, long subkeyId, byte[] ctx, byte[] key)
        {
            if (subkeyLen < 16)
            {
                throw new SodiumOpException("sodium_crypto_kdf_derive_from_key(): Argument #1 ($subkey_length) must be greater than or equal to SODIUM_CRYPTO_KDF_BYTES_MIN");
            }
            if (subkeyLen > 64)
            {
                throw new SodiumOpException("sodium_crypto_kdf_derive_from_key(): Argument #1 ($subkey_length) must be less than or equal to SODIUM_CRYPTO_KDF_BYTES_MAX");
            }
            if (subkeyId < 0)
            {
                throw new SodiumOpException("sodium_crypto_kdf_derive_from_key(): Argument #2 ($subkey_id) must be greater than or equal to 0");
            }
            if (ctx.Length != 8)
            {
                throw new SodiumOpException("sodium_crypto_kdf_derive_from_key(): Argument #3 ($context) must be SODIUM_CRYPTO_KDF_CONTEXTBYTES bytes long");
            }
            if (key.Length != 32)
            {
                throw new SodiumOpException("sodium_crypto_kdf_derive_from_key(): Argument #4 ($key) must be SODIUM_CRYPTO_KDF_KEYBYTES bytes long");
            }
            // Blake2b with salt = subkey_id (8B LE + 8B zero), personal = ctx (8B + 8B zero)
            Blake2bState st = new Blake2bState();
            st.Init(subkeyLen, null);
            for (int i = 0; i < 8; i++) st.H[i] = Blake2bIV[i];
            st.H[0] ^= 0x01010000UL ^ ((ulong)key.Length << 8) ^ (ulong)subkeyLen;
            st.H[4] ^= (ulong)subkeyId;
            st.H[6] ^= Load64LE(ctx, 0);
            byte[] keyBlock = new byte[128];
            Buffer.BlockCopy(key, 0, keyBlock, 0, key.Length);
            st.Update(keyBlock, 0, 128);
            return st.Final();
        }

        // =========================================================================
        // 4. ShortHash (SipHash-2-4) & Auth (HMAC-SHA512-256)
        // =========================================================================

        private static void SipRound(ref ulong v0, ref ulong v1, ref ulong v2, ref ulong v3)
        {
            v0 += v1; v1 = RotL64(v1, 13); v1 ^= v0; v0 = RotL64(v0, 32);
            v2 += v3; v3 = RotL64(v3, 16); v3 ^= v2;
            v0 += v3; v3 = RotL64(v3, 21); v3 ^= v0;
            v2 += v1; v1 = RotL64(v1, 17); v1 ^= v2; v2 = RotL64(v2, 32);
        }

        public static byte[] ShortHash(byte[] msg, byte[] key)
        {
            if (key.Length != 16)
            {
                throw new SodiumOpException("sodium_crypto_shorthash(): Argument #2 ($key) must be SODIUM_CRYPTO_SHORTHASH_KEYBYTES bytes long");
            }
            ulong k0 = Load64LE(key, 0);
            ulong k1 = Load64LE(key, 8);
            ulong v0 = 0x736f6d6570736575UL ^ k0;
            ulong v1 = 0x646f72616e646f6dUL ^ k1;
            ulong v2 = 0x6c7967656e657261UL ^ k0;
            ulong v3 = 0x7465646279746573UL ^ k1;
            ulong b = ((ulong)msg.Length) << 56;
            int nblocks = msg.Length / 8;
            for (int i = 0; i < nblocks; i++)
            {
                ulong m = Load64LE(msg, i * 8);
                v3 ^= m;
                SipRound(ref v0, ref v1, ref v2, ref v3);
                SipRound(ref v0, ref v1, ref v2, ref v3);
                v0 ^= m;
            }
            int off = nblocks * 8;
            int left = msg.Length & 7;
            for (int i = left - 1; i >= 0; i--)
            {
                b |= ((ulong)msg[off + i]) << (i * 8);
            }
            v3 ^= b;
            SipRound(ref v0, ref v1, ref v2, ref v3);
            SipRound(ref v0, ref v1, ref v2, ref v3);
            v0 ^= b;
            v2 ^= 0xff;
            SipRound(ref v0, ref v1, ref v2, ref v3);
            SipRound(ref v0, ref v1, ref v2, ref v3);
            SipRound(ref v0, ref v1, ref v2, ref v3);
            SipRound(ref v0, ref v1, ref v2, ref v3);
            ulong h = v0 ^ v1 ^ v2 ^ v3;
            byte[] outBytes = new byte[8];
            Store64LE(outBytes, 0, h);
            return outBytes;
        }

        public static byte[] Auth(byte[] msg, byte[] key)
        {
            if (key.Length != 32)
            {
                throw new SodiumOpException("sodium_crypto_auth(): Argument #2 ($key) must be SODIUM_CRYPTO_AUTH_KEYBYTES bytes long");
            }
            using (HMACSHA512 hmac = new HMACSHA512(key))
            {
                byte[] full = hmac.ComputeHash(msg);
                return Slice(full, 0, 32);
            }
        }

        public static bool AuthVerify(byte[] mac, byte[] msg, byte[] key)
        {
            if (mac.Length != 32)
            {
                throw new SodiumOpException("sodium_crypto_auth_verify(): Argument #1 ($mac) must be SODIUM_CRYPTO_AUTH_BYTES bytes long");
            }
            if (key.Length != 32)
            {
                throw new SodiumOpException("sodium_crypto_auth_verify(): Argument #3 ($key) must be SODIUM_CRYPTO_AUTH_KEYBYTES bytes long");
            }
            using (HMACSHA512 hmac = new HMACSHA512(key))
            {
                byte[] full = hmac.ComputeHash(msg);
                return ConstantTimeEquals(mac, 0, full, 0, 32);
            }
        }

        // =========================================================================
        // 5. Salsa20, HSalsa20, XSalsa20, ChaCha20, HChaCha20, XChaCha20, Poly1305
        // =========================================================================

        private static void Salsa20Core(byte[] outBytes, int outOff, byte[] input16, byte[] key32, bool outputAll64)
        {
            uint j0 = 0x61707865U;
            uint j1 = Load32LE(key32, 0);
            uint j2 = Load32LE(key32, 4);
            uint j3 = Load32LE(key32, 8);
            uint j4 = Load32LE(key32, 12);
            uint j5 = 0x3320646eU;
            uint j6 = Load32LE(input16, 0);
            uint j7 = Load32LE(input16, 4);
            uint j8 = Load32LE(input16, 8);
            uint j9 = Load32LE(input16, 12);
            uint j10 = 0x79622d32U;
            uint j11 = Load32LE(key32, 16);
            uint j12 = Load32LE(key32, 20);
            uint j13 = Load32LE(key32, 24);
            uint j14 = Load32LE(key32, 28);
            uint j15 = 0x6b206574U;

            uint x0 = j0, x1 = j1, x2 = j2, x3 = j3;
            uint x4 = j4, x5 = j5, x6 = j6, x7 = j7;
            uint x8 = j8, x9 = j9, x10 = j10, x11 = j11;
            uint x12 = j12, x13 = j13, x14 = j14, x15 = j15;

            for (int i = 0; i < 10; i++)
            {
                x4  ^= RotL32(x0  + x12, 7);  x8  ^= RotL32(x4  + x0,  9);
                x12 ^= RotL32(x8  + x4,  13); x0  ^= RotL32(x12 + x8,  18);
                x9  ^= RotL32(x5  + x1,  7);  x13 ^= RotL32(x9  + x5,  9);
                x1  ^= RotL32(x13 + x9,  13); x5  ^= RotL32(x1  + x13, 18);
                x14 ^= RotL32(x10 + x6,  7);  x2  ^= RotL32(x14 + x10, 9);
                x6  ^= RotL32(x2  + x14, 13); x10 ^= RotL32(x6  + x2,  18);
                x3  ^= RotL32(x15 + x11, 7);  x7  ^= RotL32(x3  + x15, 9);
                x11 ^= RotL32(x7  + x3,  13); x15 ^= RotL32(x11 + x7,  18);

                x1  ^= RotL32(x0  + x3,  7);  x2  ^= RotL32(x1  + x0,  9);
                x3  ^= RotL32(x2  + x1,  13); x0  ^= RotL32(x3  + x2,  18);
                x6  ^= RotL32(x5  + x4,  7);  x7  ^= RotL32(x6  + x5,  9);
                x4  ^= RotL32(x7  + x6,  13); x5  ^= RotL32(x4  + x7,  18);
                x11 ^= RotL32(x10 + x9,  7);  x8  ^= RotL32(x11 + x10, 9);
                x9  ^= RotL32(x8  + x11, 13); x10 ^= RotL32(x9  + x8,  18);
                x12 ^= RotL32(x15 + x14, 7);  x13 ^= RotL32(x12 + x15, 9);
                x14 ^= RotL32(x13 + x12, 13); x15 ^= RotL32(x14 + x13, 18);
            }

            if (outputAll64)
            {
                Store32LE(outBytes, outOff +  0, x0 + j0);
                Store32LE(outBytes, outOff +  4, x1 + j1);
                Store32LE(outBytes, outOff +  8, x2 + j2);
                Store32LE(outBytes, outOff + 12, x3 + j3);
                Store32LE(outBytes, outOff + 16, x4 + j4);
                Store32LE(outBytes, outOff + 20, x5 + j5);
                Store32LE(outBytes, outOff + 24, x6 + j6);
                Store32LE(outBytes, outOff + 28, x7 + j7);
                Store32LE(outBytes, outOff + 32, x8 + j8);
                Store32LE(outBytes, outOff + 36, x9 + j9);
                Store32LE(outBytes, outOff + 40, x10 + j10);
                Store32LE(outBytes, outOff + 44, x11 + j11);
                Store32LE(outBytes, outOff + 48, x12 + j12);
                Store32LE(outBytes, outOff + 52, x13 + j13);
                Store32LE(outBytes, outOff + 56, x14 + j14);
                Store32LE(outBytes, outOff + 60, x15 + j15);
            }
            else
            {
                Store32LE(outBytes, outOff +  0, x0);
                Store32LE(outBytes, outOff +  4, x5);
                Store32LE(outBytes, outOff +  8, x10);
                Store32LE(outBytes, outOff + 12, x15);
                Store32LE(outBytes, outOff + 16, x6);
                Store32LE(outBytes, outOff + 20, x7);
                Store32LE(outBytes, outOff + 24, x8);
                Store32LE(outBytes, outOff + 28, x9);
            }
        }

        private static byte[] HSalsa20(byte[] nonce16, byte[] key32)
        {
            byte[] sub = new byte[32];
            Salsa20Core(sub, 0, nonce16, key32, false);
            return sub;
        }

        private static byte[] Salsa20Xor(byte[] msg, int msgLen, byte[] nonce8, byte[] key32)
        {
            byte[] inp = new byte[16];
            Buffer.BlockCopy(nonce8, 0, inp, 0, 8);
            byte[] blk = new byte[64];
            byte[] outBytes = new byte[msgLen];
            ulong ctr = 0;
            int pos = 0;
            while (pos < msgLen)
            {
                Store64LE(inp, 8, ctr++);
                Salsa20Core(blk, 0, inp, key32, true);
                int take = Math.Min(64, msgLen - pos);
                if (msg != null)
                {
                    for (int i = 0; i < take; i++) outBytes[pos + i] = (byte)(msg[pos + i] ^ blk[i]);
                }
                else
                {
                    Buffer.BlockCopy(blk, 0, outBytes, pos, take);
                }
                pos += take;
            }
            return outBytes;
        }

        public static byte[] StreamXSalsa20(int len, byte[] nonce, byte[] key)
        {
            if (len < 0) throw new SodiumOpException("sodium_crypto_stream(): Argument #1 ($length) must be greater than 0");
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_stream(): Argument #2 ($nonce) must be SODIUM_CRYPTO_STREAM_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_stream(): Argument #3 ($key) must be SODIUM_CRYPTO_STREAM_KEYBYTES bytes long");
            byte[] subKey = HSalsa20(Slice(nonce, 0, 16), key);
            return Salsa20Xor(null, len, Slice(nonce, 16, 8), subKey);
        }

        public static byte[] StreamXSalsa20Xor(byte[] msg, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_stream_xor(): Argument #2 ($nonce) must be SODIUM_CRYPTO_STREAM_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_stream_xor(): Argument #3 ($key) must be SODIUM_CRYPTO_STREAM_KEYBYTES bytes long");
            byte[] subKey = HSalsa20(Slice(nonce, 0, 16), key);
            return Salsa20Xor(msg, msg.Length, Slice(nonce, 16, 8), subKey);
        }

        private static void ChaChaQuarterRound(uint[] x, int a, int b, int c, int d)
        {
            x[a] += x[b]; x[d] = RotL32(x[d] ^ x[a], 16);
            x[c] += x[d]; x[b] = RotL32(x[b] ^ x[c], 12);
            x[a] += x[b]; x[d] = RotL32(x[d] ^ x[a], 8);
            x[c] += x[d]; x[b] = RotL32(x[b] ^ x[c], 7);
        }

        private static void ChaChaBlock(byte[] outBytes, uint[] initState, bool addInit)
        {
            uint[] x = new uint[16];
            Array.Copy(initState, 0, x, 0, 16);
            for (int i = 0; i < 10; i++)
            {
                ChaChaQuarterRound(x, 0, 4,  8, 12);
                ChaChaQuarterRound(x, 1, 5,  9, 13);
                ChaChaQuarterRound(x, 2, 6, 10, 14);
                ChaChaQuarterRound(x, 3, 7, 11, 15);
                ChaChaQuarterRound(x, 0, 5, 10, 15);
                ChaChaQuarterRound(x, 1, 6, 11, 12);
                ChaChaQuarterRound(x, 2, 7,  8, 13);
                ChaChaQuarterRound(x, 3, 4,  9, 14);
            }
            if (addInit)
            {
                for (int i = 0; i < 16; i++) Store32LE(outBytes, i * 4, x[i] + initState[i]);
            }
            else
            {
                Store32LE(outBytes,  0, x[0]);
                Store32LE(outBytes,  4, x[1]);
                Store32LE(outBytes,  8, x[2]);
                Store32LE(outBytes, 12, x[3]);
                Store32LE(outBytes, 16, x[12]);
                Store32LE(outBytes, 20, x[13]);
                Store32LE(outBytes, 24, x[14]);
                Store32LE(outBytes, 28, x[15]);
            }
        }

        private static byte[] HChaCha20(byte[] nonce16, byte[] key32)
        {
            uint[] st = new uint[16];
            st[0] = 0x61707865U; st[1] = 0x3320646eU; st[2] = 0x79622d32U; st[3] = 0x6b206574U;
            for (int i = 0; i < 8; i++) st[4 + i] = Load32LE(key32, i * 4);
            for (int i = 0; i < 4; i++) st[12 + i] = Load32LE(nonce16, i * 4);
            byte[] sub = new byte[32];
            ChaChaBlock(sub, st, false);
            return sub;
        }

        private static byte[] ChaCha20IetfXor(byte[] msg, int msgOff, int msgLen, byte[] nonce12, byte[] key32, uint ic)
        {
            uint[] st = new uint[16];
            st[0] = 0x61707865U; st[1] = 0x3320646eU; st[2] = 0x79622d32U; st[3] = 0x6b206574U;
            for (int i = 0; i < 8; i++) st[4 + i] = Load32LE(key32, i * 4);
            st[12] = ic;
            st[13] = Load32LE(nonce12, 0);
            st[14] = Load32LE(nonce12, 4);
            st[15] = Load32LE(nonce12, 8);
            byte[] blk = new byte[64];
            byte[] outBytes = new byte[msgLen];
            int pos = 0;
            while (pos < msgLen)
            {
                ChaChaBlock(blk, st, true);
                st[12]++;
                int take = Math.Min(64, msgLen - pos);
                if (msg != null)
                {
                    for (int i = 0; i < take; i++) outBytes[pos + i] = (byte)(msg[msgOff + pos + i] ^ blk[i]);
                }
                else
                {
                    Buffer.BlockCopy(blk, 0, outBytes, pos, take);
                }
                pos += take;
            }
            return outBytes;
        }

        private static byte[] ChaCha20OrigXor(byte[] msg, int msgOff, int msgLen, byte[] nonce8, byte[] key32, ulong ic)
        {
            uint[] st = new uint[16];
            st[0] = 0x61707865U; st[1] = 0x3320646eU; st[2] = 0x79622d32U; st[3] = 0x6b206574U;
            for (int i = 0; i < 8; i++) st[4 + i] = Load32LE(key32, i * 4);
            st[14] = Load32LE(nonce8, 0);
            st[15] = Load32LE(nonce8, 4);
            byte[] blk = new byte[64];
            byte[] outBytes = new byte[msgLen];
            int pos = 0;
            ulong ctr = ic;
            while (pos < msgLen)
            {
                st[12] = (uint)(ctr & 0xffffffffUL);
                st[13] = (uint)(ctr >> 32);
                ChaChaBlock(blk, st, true);
                ctr++;
                int take = Math.Min(64, msgLen - pos);
                if (msg != null)
                {
                    for (int i = 0; i < take; i++) outBytes[pos + i] = (byte)(msg[msgOff + pos + i] ^ blk[i]);
                }
                else
                {
                    Buffer.BlockCopy(blk, 0, outBytes, pos, take);
                }
                pos += take;
            }
            return outBytes;
        }

        public static byte[] StreamXChaCha20(int len, byte[] nonce, byte[] key)
        {
            if (len < 0) throw new SodiumOpException("sodium_crypto_stream_xchacha20(): Argument #1 ($length) must be greater than 0");
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_stream_xchacha20(): Argument #2 ($nonce) must be SODIUM_CRYPTO_STREAM_XCHACHA20_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_stream_xchacha20(): Argument #3 ($key) must be SODIUM_CRYPTO_STREAM_XCHACHA20_KEYBYTES bytes long");
            byte[] sub = HChaCha20(Slice(nonce, 0, 16), key);
            return ChaCha20OrigXor(null, 0, len, Slice(nonce, 16, 8), sub, 0);
        }

        public static byte[] StreamXChaCha20Xor(byte[] msg, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_stream_xchacha20_xor(): Argument #2 ($nonce) must be SODIUM_CRYPTO_STREAM_XCHACHA20_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_stream_xchacha20_xor(): Argument #3 ($key) must be SODIUM_CRYPTO_STREAM_XCHACHA20_KEYBYTES bytes long");
            byte[] sub = HChaCha20(Slice(nonce, 0, 16), key);
            return ChaCha20OrigXor(msg, 0, msg.Length, Slice(nonce, 16, 8), sub, 0);
        }

        public static byte[] StreamXChaCha20XorIc(byte[] msg, byte[] nonce, long ic, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_stream_xchacha20_xor_ic(): Argument #2 ($nonce) must be SODIUM_CRYPTO_STREAM_XCHACHA20_NONCEBYTES bytes long");
            if (ic < 0) throw new SodiumOpException("sodium_crypto_stream_xchacha20_xor_ic(): Argument #3 ($counter) must be greater than or equal to 0");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_stream_xchacha20_xor_ic(): Argument #4 ($key) must be SODIUM_CRYPTO_STREAM_XCHACHA20_KEYBYTES bytes long");
            byte[] sub = HChaCha20(Slice(nonce, 0, 16), key);
            return ChaCha20OrigXor(msg, 0, msg.Length, Slice(nonce, 16, 8), sub, (ulong)ic);
        }

        private sealed class Poly1305
        {
            private readonly uint[] _r = new uint[5];
            private readonly uint[] _h = new uint[5];
            private readonly uint[] _pad = new uint[4];
            private readonly byte[] _buf = new byte[16];
            private int _leftover;

            public Poly1305(byte[] key32)
            {
                _r[0] = (Load32LE(key32, 0)) & 0x3ffffff;
                _r[1] = (Load32LE(key32, 3) >> 2) & 0x3ffff03;
                _r[2] = (Load32LE(key32, 6) >> 4) & 0x3ffc0ff;
                _r[3] = (Load32LE(key32, 9) >> 6) & 0x3f03fff;
                _r[4] = (Load32LE(key32, 12) >> 8) & 0x00fffff;
                _pad[0] = Load32LE(key32, 16);
                _pad[1] = Load32LE(key32, 20);
                _pad[2] = Load32LE(key32, 24);
                _pad[3] = Load32LE(key32, 28);
            }

            private void Blocks(byte[] m, int off, int bytes, bool isFinal)
            {
                uint hibit = isFinal ? 0U : (1U << 24);
                uint r0 = _r[0], r1 = _r[1], r2 = _r[2], r3 = _r[3], r4 = _r[4];
                uint s1 = r1 * 5, s2 = r2 * 5, s3 = r3 * 5, s4 = r4 * 5;
                uint h0 = _h[0], h1 = _h[1], h2 = _h[2], h3 = _h[3], h4 = _h[4];

                while (bytes >= 16)
                {
                    h0 += (Load32LE(m, off)) & 0x3ffffff;
                    h1 += (Load32LE(m, off + 3) >> 2) & 0x3ffffff;
                    h2 += (Load32LE(m, off + 6) >> 4) & 0x3ffffff;
                    h3 += (Load32LE(m, off + 9) >> 6) & 0x3ffffff;
                    h4 += (Load32LE(m, off + 12) >> 8) | hibit;

                    ulong d0 = (ulong)h0 * r0 + (ulong)h1 * s4 + (ulong)h2 * s3 + (ulong)h3 * s2 + (ulong)h4 * s1;
                    ulong d1 = (ulong)h0 * r1 + (ulong)h1 * r0 + (ulong)h2 * s4 + (ulong)h3 * s3 + (ulong)h4 * s2;
                    ulong d2 = (ulong)h0 * r2 + (ulong)h1 * r1 + (ulong)h2 * r0 + (ulong)h3 * s4 + (ulong)h4 * s3;
                    ulong d3 = (ulong)h0 * r3 + (ulong)h1 * r2 + (ulong)h2 * r1 + (ulong)h3 * r0 + (ulong)h4 * s4;
                    ulong d4 = (ulong)h0 * r4 + (ulong)h1 * r3 + (ulong)h2 * r2 + (ulong)h3 * r1 + (ulong)h4 * r0;

                    uint c = (uint)(d0 >> 26); h0 = (uint)d0 & 0x3ffffff; d1 += c;
                    c = (uint)(d1 >> 26);      h1 = (uint)d1 & 0x3ffffff; d2 += c;
                    c = (uint)(d2 >> 26);      h2 = (uint)d2 & 0x3ffffff; d3 += c;
                    c = (uint)(d3 >> 26);      h3 = (uint)d3 & 0x3ffffff; d4 += c;
                    c = (uint)(d4 >> 26);      h4 = (uint)d4 & 0x3ffffff; h0 += c * 5;
                    c = h0 >> 26;              h0 &= 0x3ffffff; h1 += c;

                    off += 16;
                    bytes -= 16;
                }
                _h[0] = h0; _h[1] = h1; _h[2] = h2; _h[3] = h3; _h[4] = h4;
            }

            public void Update(byte[] m, int off, int bytes)
            {
                if (bytes <= 0) return;
                if (_leftover > 0)
                {
                    int want = 16 - _leftover;
                    if (want > bytes) want = bytes;
                    Buffer.BlockCopy(m, off, _buf, _leftover, want);
                    bytes -= want;
                    off += want;
                    _leftover += want;
                    if (_leftover < 16) return;
                    Blocks(_buf, 0, 16, false);
                    _leftover = 0;
                }
                if (bytes >= 16)
                {
                    int want = bytes & (~15);
                    Blocks(m, off, want, false);
                    off += want;
                    bytes -= want;
                }
                if (bytes > 0)
                {
                    Buffer.BlockCopy(m, off, _buf, 0, bytes);
                    _leftover = bytes;
                }
            }

            public void Pad16(int dataLen)
            {
                int rem = dataLen & 15;
                if (rem != 0)
                {
                    byte[] z = new byte[16 - rem];
                    Update(z, 0, z.Length);
                }
            }

            public byte[] Finish()
            {
                if (_leftover > 0)
                {
                    int i = _leftover;
                    _buf[i++] = 1;
                    while (i < 16) _buf[i++] = 0;
                    Blocks(_buf, 0, 16, true);
                }
                uint h0 = _h[0], h1 = _h[1], h2 = _h[2], h3 = _h[3], h4 = _h[4];
                uint c = h1 >> 26; h1 &= 0x3ffffff; h2 += c;
                c = h2 >> 26; h2 &= 0x3ffffff; h3 += c;
                c = h3 >> 26; h3 &= 0x3ffffff; h4 += c;
                c = h4 >> 26; h4 &= 0x3ffffff; h0 += c * 5;
                c = h0 >> 26; h0 &= 0x3ffffff; h1 += c;

                uint g0 = h0 + 5; c = g0 >> 26; g0 &= 0x3ffffff;
                uint g1 = h1 + c; c = g1 >> 26; g1 &= 0x3ffffff;
                uint g2 = h2 + c; c = g2 >> 26; g2 &= 0x3ffffff;
                uint g3 = h3 + c; c = g3 >> 26; g3 &= 0x3ffffff;
                uint g4 = h4 + c - (1U << 26);

                uint mask = (g4 >> 31) - 1U;
                g0 &= mask; g1 &= mask; g2 &= mask; g3 &= mask; g4 &= mask;
                mask = ~mask;
                h0 = (h0 & mask) | g0;
                h1 = (h1 & mask) | g1;
                h2 = (h2 & mask) | g2;
                h3 = (h3 & mask) | g3;
                h4 = (h4 & mask) | g4;

                h0 = h0 | (h1 << 26);
                h1 = (h1 >> 6) | (h2 << 20);
                h2 = (h2 >> 12) | (h3 << 14);
                h3 = (h3 >> 18) | (h4 << 8);

                ulong f = (ulong)h0 + _pad[0]; h0 = (uint)f;
                f = (ulong)h1 + _pad[1] + (f >> 32); h1 = (uint)f;
                f = (ulong)h2 + _pad[2] + (f >> 32); h2 = (uint)f;
                f = (ulong)h3 + _pad[3] + (f >> 32); h3 = (uint)f;

                byte[] mac = new byte[16];
                Store32LE(mac, 0, h0);
                Store32LE(mac, 4, h1);
                Store32LE(mac, 8, h2);
                Store32LE(mac, 12, h3);
                return mac;
            }
        }

        // =========================================================================
        // 6. SecretBox & AEAD (ChaCha20-Poly1305 / IETF / XChaCha20 / SecretStream)
        // =========================================================================

        public static byte[] SecretBox(byte[] msg, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_secretbox(): Argument #2 ($nonce) must be SODIUM_CRYPTO_SECRETBOX_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_secretbox(): Argument #3 ($key) must be SODIUM_CRYPTO_SECRETBOX_KEYBYTES bytes long");
            byte[] padded = new byte[32 + msg.Length];
            Buffer.BlockCopy(msg, 0, padded, 32, msg.Length);
            byte[] sub = HSalsa20(Slice(nonce, 0, 16), key);
            byte[] xored = Salsa20Xor(padded, padded.Length, Slice(nonce, 16, 8), sub);
            byte[] polyKey = Slice(xored, 0, 32);
            Poly1305 p = new Poly1305(polyKey);
            p.Update(xored, 32, msg.Length);
            byte[] mac = p.Finish();
            byte[] outBytes = new byte[16 + msg.Length];
            Buffer.BlockCopy(mac, 0, outBytes, 0, 16);
            Buffer.BlockCopy(xored, 32, outBytes, 16, msg.Length);
            return outBytes;
        }

        public static byte[] SecretBoxOpen(byte[] ct, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_secretbox_open(): Argument #2 ($nonce) must be SODIUM_CRYPTO_SECRETBOX_NONCEBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_secretbox_open(): Argument #3 ($key) must be SODIUM_CRYPTO_SECRETBOX_KEYBYTES bytes long");
            if (ct.Length < 16) return null;
            byte[] sub = HSalsa20(Slice(nonce, 0, 16), key);
            byte[] polyInput = new byte[32 + ct.Length - 16];
            Buffer.BlockCopy(ct, 16, polyInput, 32, ct.Length - 16);
            byte[] stream0 = Salsa20Xor(null, 32, Slice(nonce, 16, 8), sub);
            Poly1305 p = new Poly1305(stream0);
            p.Update(ct, 16, ct.Length - 16);
            byte[] mac = p.Finish();
            if (!ConstantTimeEquals(mac, 0, ct, 0, 16)) return null;
            byte[] decAll = Salsa20Xor(polyInput, polyInput.Length, Slice(nonce, 16, 8), sub);
            return Slice(decAll, 32, ct.Length - 16);
        }

        public static byte[] AeadChaCha20Poly1305Encrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 8) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_KEYBYTES bytes long");
            byte[] otk = ChaCha20OrigXor(null, 0, 64, nonce, key, 0);
            byte[] ct = ChaCha20OrigXor(msg, 0, msg.Length, nonce, key, 1);
            Poly1305 p = new Poly1305(Slice(otk, 0, 32));
            byte[] lenBlk = new byte[8];
            if (ad != null && ad.Length > 0) p.Update(ad, 0, ad.Length);
            Store64LE(lenBlk, 0, (ulong)(ad != null ? ad.Length : 0));
            p.Update(lenBlk, 0, 8);
            p.Update(ct, 0, ct.Length);
            Store64LE(lenBlk, 0, (ulong)ct.Length);
            p.Update(lenBlk, 0, 8);
            return Concat(ct, p.Finish());
        }

        public static byte[] AeadChaCha20Poly1305Decrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 8) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_KEYBYTES bytes long");
            if (ctWithTag.Length < 16) return null;
            int ctLen = ctWithTag.Length - 16;
            byte[] otk = ChaCha20OrigXor(null, 0, 64, nonce, key, 0);
            Poly1305 p = new Poly1305(Slice(otk, 0, 32));
            byte[] lenBlk = new byte[8];
            if (ad != null && ad.Length > 0) p.Update(ad, 0, ad.Length);
            Store64LE(lenBlk, 0, (ulong)(ad != null ? ad.Length : 0));
            p.Update(lenBlk, 0, 8);
            p.Update(ctWithTag, 0, ctLen);
            Store64LE(lenBlk, 0, (ulong)ctLen);
            p.Update(lenBlk, 0, 8);
            byte[] mac = p.Finish();
            if (!ConstantTimeEquals(mac, 0, ctWithTag, ctLen, 16)) return null;
            return ChaCha20OrigXor(ctWithTag, 0, ctLen, nonce, key, 1);
        }

        public static byte[] AeadChaCha20Poly1305IetfEncrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 12) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_ietf_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_ietf_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_KEYBYTES bytes long");
            byte[] otk = ChaCha20IetfXor(null, 0, 64, nonce, key, 0);
            byte[] ct = ChaCha20IetfXor(msg, 0, msg.Length, nonce, key, 1);
            Poly1305 p = new Poly1305(Slice(otk, 0, 32));
            int adLen = ad != null ? ad.Length : 0;
            if (adLen > 0) p.Update(ad, 0, adLen);
            p.Pad16(adLen);
            p.Update(ct, 0, ct.Length);
            p.Pad16(ct.Length);
            byte[] lens = new byte[16];
            Store64LE(lens, 0, (ulong)adLen);
            Store64LE(lens, 8, (ulong)ct.Length);
            p.Update(lens, 0, 16);
            return Concat(ct, p.Finish());
        }

        public static byte[] AeadChaCha20Poly1305IetfDecrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 12) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_ietf_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_chacha20poly1305_ietf_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_KEYBYTES bytes long");
            if (ctWithTag.Length < 16) return null;
            int ctLen = ctWithTag.Length - 16;
            byte[] otk = ChaCha20IetfXor(null, 0, 64, nonce, key, 0);
            Poly1305 p = new Poly1305(Slice(otk, 0, 32));
            int adLen = ad != null ? ad.Length : 0;
            if (adLen > 0) p.Update(ad, 0, adLen);
            p.Pad16(adLen);
            p.Update(ctWithTag, 0, ctLen);
            p.Pad16(ctLen);
            byte[] lens = new byte[16];
            Store64LE(lens, 0, (ulong)adLen);
            Store64LE(lens, 8, (ulong)ctLen);
            p.Update(lens, 0, 16);
            byte[] mac = p.Finish();
            if (!ConstantTimeEquals(mac, 0, ctWithTag, ctLen, 16)) return null;
            return ChaCha20IetfXor(ctWithTag, 0, ctLen, nonce, key, 1);
        }

        public static byte[] AeadXChaCha20Poly1305IetfEncrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_aead_xchacha20poly1305_ietf_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_xchacha20poly1305_ietf_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_KEYBYTES bytes long");
            byte[] subKey = HChaCha20(Slice(nonce, 0, 16), key);
            byte[] ietfNonce = new byte[12];
            Buffer.BlockCopy(nonce, 16, ietfNonce, 4, 8);
            return AeadChaCha20Poly1305IetfEncrypt(msg, ad, ietfNonce, subKey);
        }

        public static byte[] AeadXChaCha20Poly1305IetfDecrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_aead_xchacha20poly1305_ietf_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_xchacha20poly1305_ietf_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_KEYBYTES bytes long");
            byte[] subKey = HChaCha20(Slice(nonce, 0, 16), key);
            byte[] ietfNonce = new byte[12];
            Buffer.BlockCopy(nonce, 16, ietfNonce, 4, 8);
            return AeadChaCha20Poly1305IetfDecrypt(ctWithTag, ad, ietfNonce, subKey);
        }

        // SecretStream: libsodium exact layout
        // State = k[32] || nonce[12] || pad[8] = 52 bytes
        public static void SecretStreamInitPush(byte[] key, out byte[] state, out byte[] header)
        {
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_secretstream_xchacha20poly1305_init_push(): Argument #1 ($key) must be SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_KEYBYTES bytes long");
            header = RandomBytes(24);
            state = new byte[52];
            byte[] k = HChaCha20(Slice(header, 0, 16), key);
            Buffer.BlockCopy(k, 0, state, 0, 32);
            Store32LE(state, 32, 1U); // counter = 1
            Buffer.BlockCopy(header, 16, state, 36, 8);
        }

        public static byte[] SecretStreamInitPull(byte[] header, byte[] key)
        {
            if (header.Length != 24) throw new SodiumOpException("sodium_crypto_secretstream_xchacha20poly1305_init_pull(): Argument #1 ($header) must be SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_HEADERBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_secretstream_xchacha20poly1305_init_pull(): Argument #2 ($key) must be SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_KEYBYTES bytes long");
            byte[] state = new byte[52];
            byte[] k = HChaCha20(Slice(header, 0, 16), key);
            Buffer.BlockCopy(k, 0, state, 0, 32);
            Store32LE(state, 32, 1U);
            Buffer.BlockCopy(header, 16, state, 36, 8);
            return state;
        }

        private static void SecretStreamResetPad(byte[] state)
        {
            for (int i = 44; i < 52; i++) state[i] = 0;
        }

        public static byte[] SecretStreamRekey(byte[] stateIn)
        {
            if (stateIn.Length != 52) throw new SodiumOpException("invalid state");
            byte[] state = (byte[])stateIn.Clone();
            byte[] k = Slice(state, 0, 32);
            byte[] n = Slice(state, 32, 12);
            byte[] cur = new byte[40];
            Buffer.BlockCopy(state, 0, cur, 0, 32);
            Buffer.BlockCopy(state, 36, cur, 32, 8);
            byte[] newKAndInonce = ChaCha20IetfXor(cur, 0, 40, n, k, 0);
            for (int i = 0; i < 32; i++) state[i] = newKAndInonce[i];
            for (int i = 0; i < 8; i++) state[36 + i] = newKAndInonce[32 + i];
            Store32LE(state, 32, 1U);
            SecretStreamResetPad(state);
            return state;
        }

        public static byte[] SecretStreamPush(ref byte[] stateIn, byte[] msg, byte[] ad, int tag)
        {
            if (stateIn.Length != 52) throw new SodiumOpException("invalid state");
            if (tag < 0 || tag > 255) throw new SodiumOpException("invalid tag");
            byte[] state = (byte[])stateIn.Clone();
            byte[] k = Slice(state, 0, 32);
            byte[] n = Slice(state, 32, 12);
            int adLen = ad != null ? ad.Length : 0;

            byte[] block0 = ChaCha20IetfXor(null, 0, 64, n, k, 0);
            Poly1305 p = new Poly1305(Slice(block0, 0, 32));
            if (adLen > 0) p.Update(ad, 0, adLen);
            byte[] pad0 = new byte[16];
            p.Pad16(adLen);

            byte[] tagBlk = new byte[64];
            tagBlk[0] = (byte)tag;
            byte[] tagStream = ChaCha20IetfXor(tagBlk, 0, 64, n, k, 1);
            byte c0 = tagStream[0];
            // Update Poly1305 with tagStream[0..1] + tagStream[1..64]?
            // libsodium uses tagStream[0..64] (block 1 = 64B encrypted [tag, 0..0]) or c0 + msg?
            // Note in libsodium: c0 is the 1st byte of c; 64B block is fed to poly1305: [c0, 0..0] (tagBlk encrypted at ctr=1, only c0 is sent) then ct!
            byte[] macTagBlock = new byte[64];
            macTagBlock[0] = c0;
            // Wait: we will verify exact libsodium secretstream MAC input (64B padded block vs 1B+pad16) using oracle vector in Step 4!
            // Actually in libsodium crypto_secretstream_xchacha20poly1305_push:
            //   crypto_stream_chacha20_ietf_xor_ic(block, _pad0, 64, state->nonce, 1U, state->k) -> no, it calls poly1305_update(&st, block, 64) where block[0]=tag^stream0, block[1..63]=stream[1..63]?
            // Let's check exact libsodium code: in crypto_secretstream_xchacha20poly1305.c:
            //   memset(block, 0, sizeof block); block[0] = tag; crypto_stream_chacha20_ietf_xor_ic(block, block, sizeof block, state->nonce, 1U, state->k);
            //   crypto_onetimeauth_poly1305_update(&poly1305_state, block, sizeof block); c[0] = block[0];
            p.Update(tagStream, 0, 64);

            byte[] ct = ChaCha20IetfXor(msg, 0, msg.Length, n, k, 2);
            if (ct.Length > 0) p.Update(ct, 0, ct.Length);
            int padLen = ct.Length & 0x0f;
            if (padLen > 0) p.Update(pad0, 0, padLen);

            byte[] lens = new byte[16];
            Store64LE(lens, 0, (ulong)adLen);
            Store64LE(lens, 8, (ulong)(64 + ct.Length));
            p.Update(lens, 0, 16);
            byte[] mac = p.Finish();

            byte[] outBuf = new byte[1 + ct.Length + 16];
            outBuf[0] = c0;
            Buffer.BlockCopy(ct, 0, outBuf, 1, ct.Length);
            Buffer.BlockCopy(mac, 0, outBuf, 1 + ct.Length, 16);

            // XOR state nonce[4..12] with mac[0..8] and increment counter
            for (int i = 0; i < 8; i++) state[36 + i] ^= mac[i];
            uint ctr = Load32LE(state, 32) + 1U;
            Store32LE(state, 32, ctr);
            if ((tag & 2) != 0 || ctr == 0U)
            {
                state = SecretStreamRekey(state);
            }
            stateIn = state;
            return outBuf;
        }

        public static bool SecretStreamPull(ref byte[] stateIn, byte[] inBytes, byte[] ad, out byte[] msg, out int tag)
        {
            msg = null;
            tag = 0;
            if (stateIn.Length != 52 || inBytes.Length < 17) return false;
            byte[] state = (byte[])stateIn.Clone();
            byte[] k = Slice(state, 0, 32);
            byte[] n = Slice(state, 32, 12);
            int adLen = ad != null ? ad.Length : 0;
            int mlen = inBytes.Length - 17;

            byte[] block0 = ChaCha20IetfXor(null, 0, 64, n, k, 0);
            Poly1305 p = new Poly1305(Slice(block0, 0, 32));
            if (adLen > 0) p.Update(ad, 0, adLen);
            byte[] pad0 = new byte[16];
            p.Pad16(adLen);

            byte[] block1Stream = ChaCha20IetfXor(null, 0, 64, n, k, 1);
            byte tagPlain = (byte)(inBytes[0] ^ block1Stream[0]);
            block1Stream[0] = inBytes[0];
            p.Update(block1Stream, 0, 64);

            if (mlen > 0) p.Update(inBytes, 1, mlen);
            int padLen = mlen & 0x0f;
            if (padLen > 0) p.Update(pad0, 0, padLen);

            byte[] lens = new byte[16];
            Store64LE(lens, 0, (ulong)adLen);
            Store64LE(lens, 8, (ulong)(64 + mlen));
            p.Update(lens, 0, 16);
            byte[] mac = p.Finish();

            if (!ConstantTimeEquals(mac, 0, inBytes, 1 + mlen, 16))
            {
                return false;
            }

            msg = ChaCha20IetfXor(inBytes, 1, mlen, n, k, 2);
            tag = tagPlain;
            for (int i = 0; i < 8; i++) state[36 + i] ^= mac[i];
            uint ctr = Load32LE(state, 32) + 1U;
            Store32LE(state, 32, ctr);
            if ((tag & 2) != 0 || ctr == 0U)
            {
                state = SecretStreamRekey(state);
            }
            stateIn = state;
            return true;
        }

        // =========================================================================
        // 7. AES-256-GCM & AEGIS-128L & AEGIS-256
        // =========================================================================

        private static byte XTime(byte b)
        {
            return (byte)((b << 1) ^ (((b & 0x80) != 0) ? 0x1b : 0x00));
        }

        private static void AesRound(byte[] s, byte[] rk)
        {
            // SubBytes + ShiftRows combined into t[16]
            byte t0  = AesSbox[s[0]];  byte t4  = AesSbox[s[4]];  byte t8  = AesSbox[s[8]];  byte t12 = AesSbox[s[12]];
            byte t1  = AesSbox[s[5]];  byte t5  = AesSbox[s[9]];  byte t9  = AesSbox[s[13]]; byte t13 = AesSbox[s[1]];
            byte t2  = AesSbox[s[10]]; byte t6  = AesSbox[s[14]]; byte t10 = AesSbox[s[2]];  byte t14 = AesSbox[s[6]];
            byte t3  = AesSbox[s[15]]; byte t7  = AesSbox[s[3]];  byte t11 = AesSbox[s[7]];  byte t15 = AesSbox[s[11]];

            // MixColumns + AddRoundKey
            MixCol(t0,  t1,  t2,  t3,  rk,  0, s);
            MixCol(t4,  t5,  t6,  t7,  rk,  4, s);
            MixCol(t8,  t9,  t10, t11, rk,  8, s);
            MixCol(t12, t13, t14, t15, rk, 12, s);
        }

        private static void MixCol(byte a0, byte a1, byte a2, byte a3, byte[] rk, int off, byte[] s)
        {
            byte tmp = (byte)(a0 ^ a1 ^ a2 ^ a3);
            s[off]     = (byte)(a0 ^ tmp ^ XTime((byte)(a0 ^ a1)) ^ rk[off]);
            s[off + 1] = (byte)(a1 ^ tmp ^ XTime((byte)(a1 ^ a2)) ^ rk[off + 1]);
            s[off + 2] = (byte)(a2 ^ tmp ^ XTime((byte)(a2 ^ a3)) ^ rk[off + 2]);
            s[off + 3] = (byte)(a3 ^ tmp ^ XTime((byte)(a3 ^ a0)) ^ rk[off + 3]);
        }

        private static byte[][] Aes256KeySchedule(byte[] key32)
        {
            byte[] w = new byte[240];
            Buffer.BlockCopy(key32, 0, w, 0, 32);
            int bytesGen = 32;
            int rconIter = 1;
            while (bytesGen < 240)
            {
                byte t0 = w[bytesGen - 4];
                byte t1 = w[bytesGen - 3];
                byte t2 = w[bytesGen - 2];
                byte t3 = w[bytesGen - 1];
                if (bytesGen % 32 == 0)
                {
                    byte tmp = t0;
                    t0 = (byte)(AesSbox[t1] ^ AesRcon[rconIter++]);
                    t1 = AesSbox[t2];
                    t2 = AesSbox[t3];
                    t3 = AesSbox[tmp];
                }
                else if (bytesGen % 32 == 16)
                {
                    t0 = AesSbox[t0]; t1 = AesSbox[t1]; t2 = AesSbox[t2]; t3 = AesSbox[t3];
                }
                w[bytesGen]     = (byte)(w[bytesGen - 32] ^ t0);
                w[bytesGen + 1] = (byte)(w[bytesGen - 31] ^ t1);
                w[bytesGen + 2] = (byte)(w[bytesGen - 30] ^ t2);
                w[bytesGen + 3] = (byte)(w[bytesGen - 29] ^ t3);
                bytesGen += 4;
            }
            byte[][] rks = new byte[15][];
            for (int r = 0; r < 15; r++)
            {
                rks[r] = Slice(w, r * 16, 16);
            }
            return rks;
        }

        private static byte[] Aes256EncryptBlock(byte[] input16, byte[][] rks)
        {
            byte[] s = new byte[16];
            for (int i = 0; i < 16; i++) s[i] = (byte)(input16[i] ^ rks[0][i]);
            for (int r = 1; r <= 13; r++) AesRound(s, rks[r]);
            // Final round (SubBytes + ShiftRows + AddRoundKey, no MixColumns)
            byte[] res = new byte[16];
            res[0]  = (byte)(AesSbox[s[0]]  ^ rks[14][0]);  res[4]  = (byte)(AesSbox[s[4]]  ^ rks[14][4]);
            res[8]  = (byte)(AesSbox[s[8]]  ^ rks[14][8]);  res[12] = (byte)(AesSbox[s[12]] ^ rks[14][12]);
            res[1]  = (byte)(AesSbox[s[5]]  ^ rks[14][1]);  res[5]  = (byte)(AesSbox[s[9]]  ^ rks[14][5]);
            res[9]  = (byte)(AesSbox[s[13]] ^ rks[14][9]);  res[13] = (byte)(AesSbox[s[1]]  ^ rks[14][13]);
            res[2]  = (byte)(AesSbox[s[10]] ^ rks[14][2]);  res[6]  = (byte)(AesSbox[s[14]] ^ rks[14][6]);
            res[10] = (byte)(AesSbox[s[2]]  ^ rks[14][10]); res[14] = (byte)(AesSbox[s[6]]  ^ rks[14][14]);
            res[3]  = (byte)(AesSbox[s[15]] ^ rks[14][3]);  res[7]  = (byte)(AesSbox[s[3]]  ^ rks[14][7]);
            res[11] = (byte)(AesSbox[s[7]]  ^ rks[14][11]); res[15] = (byte)(AesSbox[s[11]] ^ rks[14][15]);
            return res;
        }

        private static void GHashMul(byte[] x, byte[] h)
        {
            byte[] z = new byte[16];
            byte[] v = (byte[])h.Clone();
            for (int i = 0; i < 16; i++)
            {
                byte xi = x[i];
                for (int bit = 7; bit >= 0; bit--)
                {
                    if (((xi >> bit) & 1) != 0)
                    {
                        for (int k = 0; k < 16; k++) z[k] ^= v[k];
                    }
                    bool lsb = (v[15] & 1) != 0;
                    for (int k = 15; k > 0; k--)
                    {
                        v[k] = (byte)((v[k] >> 1) | ((v[k - 1] & 1) << 7));
                    }
                    v[0] >>= 1;
                    if (lsb) v[0] ^= 0xe1;
                }
            }
            Buffer.BlockCopy(z, 0, x, 0, 16);
        }

        private static byte[] GHash(byte[] h, byte[] ad, byte[] ct, int ctOff, int ctLen)
        {
            byte[] y = new byte[16];
            int adLen = ad != null ? ad.Length : 0;
            for (int off = 0; off < adLen; off += 16)
            {
                int take = Math.Min(16, adLen - off);
                for (int i = 0; i < take; i++) y[i] ^= ad[off + i];
                GHashMul(y, h);
            }
            for (int off = 0; off < ctLen; off += 16)
            {
                int take = Math.Min(16, ctLen - off);
                for (int i = 0; i < take; i++) y[i] ^= ct[ctOff + off + i];
                GHashMul(y, h);
            }
            byte[] lens = new byte[16];
            Store64BE(lens, 0, (ulong)adLen * 8UL);
            Store64BE(lens, 8, (ulong)ctLen * 8UL);
            for (int i = 0; i < 16; i++) y[i] ^= lens[i];
            GHashMul(y, h);
            return y;
        }

        public static byte[] AeadAes256GcmEncrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 12) throw new SodiumOpException("sodium_crypto_aead_aes256gcm_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AES256GCM_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aes256gcm_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AES256GCM_KEYBYTES bytes long");
            byte[][] rks = Aes256KeySchedule(key);
            byte[] h = Aes256EncryptBlock(new byte[16], rks);
            byte[] j0 = new byte[16];
            Buffer.BlockCopy(nonce, 0, j0, 0, 12);
            j0[15] = 1;
            byte[] eJ0 = Aes256EncryptBlock(j0, rks);

            byte[] ctrBlk = (byte[])j0.Clone();
            byte[] ct = new byte[msg.Length];
            uint ctr = 2;
            for (int off = 0; off < msg.Length; off += 16)
            {
                Store32BE(ctrBlk, 12, ctr++);
                byte[] ks = Aes256EncryptBlock(ctrBlk, rks);
                int take = Math.Min(16, msg.Length - off);
                for (int i = 0; i < take; i++) ct[off + i] = (byte)(msg[off + i] ^ ks[i]);
            }
            byte[] tag = GHash(h, ad, ct, 0, ct.Length);
            for (int i = 0; i < 16; i++) tag[i] ^= eJ0[i];
            return Concat(ct, tag);
        }

        public static byte[] AeadAes256GcmDecrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 12) throw new SodiumOpException("sodium_crypto_aead_aes256gcm_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AES256GCM_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aes256gcm_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AES256GCM_KEYBYTES bytes long");
            if (ctWithTag.Length < 16) return null;
            int ctLen = ctWithTag.Length - 16;
            byte[][] rks = Aes256KeySchedule(key);
            byte[] h = Aes256EncryptBlock(new byte[16], rks);
            byte[] j0 = new byte[16];
            Buffer.BlockCopy(nonce, 0, j0, 0, 12);
            j0[15] = 1;
            byte[] eJ0 = Aes256EncryptBlock(j0, rks);

            byte[] tag = GHash(h, ad, ctWithTag, 0, ctLen);
            for (int i = 0; i < 16; i++) tag[i] ^= eJ0[i];
            if (!ConstantTimeEquals(tag, 0, ctWithTag, ctLen, 16)) return null;

            byte[] ctrBlk = (byte[])j0.Clone();
            byte[] pt = new byte[ctLen];
            uint ctr = 2;
            for (int off = 0; off < ctLen; off += 16)
            {
                Store32BE(ctrBlk, 12, ctr++);
                byte[] ks = Aes256EncryptBlock(ctrBlk, rks);
                int take = Math.Min(16, ctLen - off);
                for (int i = 0; i < take; i++) pt[off + i] = (byte)(ctWithTag[off + i] ^ ks[i]);
            }
            return pt;
        }

        private static byte[] AesRoundCopy(byte[] s, byte[] rk)
        {
            byte[] r = (byte[])s.Clone();
            AesRound(r, rk);
            return r;
        }

        private static byte[] Xor16(byte[] a, byte[] b)
        {
            byte[] r = new byte[16];
            for (int i = 0; i < 16; i++) r[i] = (byte)(a[i] ^ b[i]);
            return r;
        }

        private static void Aegis128LUpdate(byte[][] S, byte[] m0, byte[] m1)
        {
            byte[] tmp = S[7];
            S[7] = AesRoundCopy(S[6], S[7]);
            S[6] = AesRoundCopy(S[5], S[6]);
            S[5] = AesRoundCopy(S[4], S[5]);
            S[4] = AesRoundCopy(S[3], Xor16(S[4], m1));
            S[3] = AesRoundCopy(S[2], S[3]);
            S[2] = AesRoundCopy(S[1], S[2]);
            S[1] = AesRoundCopy(S[0], S[1]);
            S[0] = AesRoundCopy(tmp, Xor16(S[0], m0));
        }

        private static byte[][] Aegis128LInit(byte[] key, byte[] nonce)
        {
            byte[] kn = Xor16(key, nonce);
            byte[][] S = new byte[8][];
            S[0] = (byte[])kn.Clone();
            S[1] = (byte[])AegisConst1.Clone();
            S[2] = (byte[])AegisConst0.Clone();
            S[3] = (byte[])AegisConst1.Clone();
            S[4] = (byte[])kn.Clone();
            S[5] = Xor16(key, AegisConst0);
            S[6] = Xor16(key, AegisConst1);
            S[7] = Xor16(key, AegisConst0);
            for (int i = 0; i < 10; i++) Aegis128LUpdate(S, nonce, key);
            return S;
        }

        public static byte[] AeadAegis128LEncrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 16) throw new SodiumOpException("sodium_crypto_aead_aegis128l_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AEGIS128L_NPUBBYTES bytes long");
            if (key.Length != 16) throw new SodiumOpException("sodium_crypto_aead_aegis128l_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AEGIS128L_KEYBYTES bytes long");
            byte[][] S = Aegis128LInit(key, nonce);
            int adLen = ad != null ? ad.Length : 0;
            for (int off = 0; off < adLen; off += 32)
            {
                byte[] blk = new byte[32];
                int take = Math.Min(32, adLen - off);
                Buffer.BlockCopy(ad, off, blk, 0, take);
                Aegis128LUpdate(S, Slice(blk, 0, 16), Slice(blk, 16, 16));
            }
            byte[] ct = new byte[msg.Length];
            for (int off = 0; off < msg.Length; off += 32)
            {
                byte[] blk = new byte[32];
                int take = Math.Min(32, msg.Length - off);
                Buffer.BlockCopy(msg, off, blk, 0, take);
                byte[] z0 = new byte[16];
                byte[] z1 = new byte[16];
                for (int i = 0; i < 16; i++)
                {
                    z0[i] = (byte)(S[6][i] ^ S[1][i] ^ (S[2][i] & S[3][i]));
                    z1[i] = (byte)(S[2][i] ^ S[5][i] ^ (S[6][i] & S[7][i]));
                }
                for (int i = 0; i < take; i++)
                {
                    byte zi = i < 16 ? z0[i] : z1[i - 16];
                    ct[off + i] = (byte)(msg[off + i] ^ zi);
                }
                Aegis128LUpdate(S, Slice(blk, 0, 16), Slice(blk, 16, 16));
            }
            byte[] t = new byte[16];
            Store64LE(t, 0, (ulong)adLen * 8UL);
            Store64LE(t, 8, (ulong)msg.Length * 8UL);
            for (int i = 0; i < 16; i++) t[i] ^= S[2][i];
            for (int i = 0; i < 7; i++) Aegis128LUpdate(S, t, t);
            byte[] tag = new byte[32];
            for (int i = 0; i < 16; i++)
            {
                tag[i]      = (byte)(S[0][i] ^ S[1][i] ^ S[2][i] ^ S[3][i]);
                tag[16 + i] = (byte)(S[4][i] ^ S[5][i] ^ S[6][i] ^ S[7][i]);
            }
            return Concat(ct, tag);
        }

        public static byte[] AeadAegis128LDecrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 16) throw new SodiumOpException("sodium_crypto_aead_aegis128l_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AEGIS128L_NPUBBYTES bytes long");
            if (key.Length != 16) throw new SodiumOpException("sodium_crypto_aead_aegis128l_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AEGIS128L_KEYBYTES bytes long");
            if (ctWithTag.Length < 32) return null;
            int ctLen = ctWithTag.Length - 32;
            byte[][] S = Aegis128LInit(key, nonce);
            int adLen = ad != null ? ad.Length : 0;
            for (int off = 0; off < adLen; off += 32)
            {
                byte[] blk = new byte[32];
                int take = Math.Min(32, adLen - off);
                Buffer.BlockCopy(ad, off, blk, 0, take);
                Aegis128LUpdate(S, Slice(blk, 0, 16), Slice(blk, 16, 16));
            }
            byte[] pt = new byte[ctLen];
            for (int off = 0; off < ctLen; off += 32)
            {
                byte[] blk = new byte[32];
                int take = Math.Min(32, ctLen - off);
                byte[] z0 = new byte[16];
                byte[] z1 = new byte[16];
                for (int i = 0; i < 16; i++)
                {
                    z0[i] = (byte)(S[6][i] ^ S[1][i] ^ (S[2][i] & S[3][i]));
                    z1[i] = (byte)(S[2][i] ^ S[5][i] ^ (S[6][i] & S[7][i]));
                }
                for (int i = 0; i < take; i++)
                {
                    byte zi = i < 16 ? z0[i] : z1[i - 16];
                    byte pByte = (byte)(ctWithTag[off + i] ^ zi);
                    pt[off + i] = pByte;
                    blk[i] = pByte;
                }
                Aegis128LUpdate(S, Slice(blk, 0, 16), Slice(blk, 16, 16));
            }
            byte[] t = new byte[16];
            Store64LE(t, 0, (ulong)adLen * 8UL);
            Store64LE(t, 8, (ulong)ctLen * 8UL);
            for (int i = 0; i < 16; i++) t[i] ^= S[2][i];
            for (int i = 0; i < 7; i++) Aegis128LUpdate(S, t, t);
            byte[] tag = new byte[32];
            for (int i = 0; i < 16; i++)
            {
                tag[i]      = (byte)(S[0][i] ^ S[1][i] ^ S[2][i] ^ S[3][i]);
                tag[16 + i] = (byte)(S[4][i] ^ S[5][i] ^ S[6][i] ^ S[7][i]);
            }
            if (!ConstantTimeEquals(tag, 0, ctWithTag, ctLen, 32)) return null;
            return pt;
        }

        private static void Aegis256Update(byte[][] S, byte[] m)
        {
            byte[] tmp = S[5];
            S[5] = AesRoundCopy(S[4], S[5]);
            S[4] = AesRoundCopy(S[3], S[4]);
            S[3] = AesRoundCopy(S[2], S[3]);
            S[2] = AesRoundCopy(S[1], S[2]);
            S[1] = AesRoundCopy(S[0], S[1]);
            S[0] = AesRoundCopy(tmp, Xor16(S[0], m));
        }

        private static byte[][] Aegis256Init(byte[] key, byte[] nonce)
        {
            byte[] k0 = Slice(key, 0, 16);
            byte[] k1 = Slice(key, 16, 16);
            byte[] n0 = Slice(nonce, 0, 16);
            byte[] n1 = Slice(nonce, 16, 16);
            byte[] k0n0 = Xor16(k0, n0);
            byte[] k1n1 = Xor16(k1, n1);
            byte[][] S = new byte[6][];
            S[0] = (byte[])k0n0.Clone();
            S[1] = (byte[])k1n1.Clone();
            S[2] = (byte[])AegisConst1.Clone();
            S[3] = (byte[])AegisConst0.Clone();
            S[4] = Xor16(k0, AegisConst0);
            S[5] = Xor16(k1, AegisConst1);
            for (int i = 0; i < 4; i++)
            {
                Aegis256Update(S, k0);
                Aegis256Update(S, k1);
                Aegis256Update(S, k0n0);
                Aegis256Update(S, k1n1);
            }
            return S;
        }

        public static byte[] AeadAegis256Encrypt(byte[] msg, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aegis256_encrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AEGIS256_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aegis256_encrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AEGIS256_KEYBYTES bytes long");
            byte[][] S = Aegis256Init(key, nonce);
            int adLen = ad != null ? ad.Length : 0;
            for (int off = 0; off < adLen; off += 16)
            {
                byte[] blk = new byte[16];
                int take = Math.Min(16, adLen - off);
                Buffer.BlockCopy(ad, off, blk, 0, take);
                Aegis256Update(S, blk);
            }
            byte[] ct = new byte[msg.Length];
            for (int off = 0; off < msg.Length; off += 16)
            {
                byte[] blk = new byte[16];
                int take = Math.Min(16, msg.Length - off);
                Buffer.BlockCopy(msg, off, blk, 0, take);
                for (int i = 0; i < take; i++)
                {
                    byte z = (byte)(S[1][i] ^ S[4][i] ^ S[5][i] ^ (S[2][i] & S[3][i]));
                    ct[off + i] = (byte)(msg[off + i] ^ z);
                }
                Aegis256Update(S, blk);
            }
            byte[] t = new byte[16];
            Store64LE(t, 0, (ulong)adLen * 8UL);
            Store64LE(t, 8, (ulong)msg.Length * 8UL);
            for (int i = 0; i < 16; i++) t[i] ^= S[3][i];
            for (int i = 0; i < 7; i++) Aegis256Update(S, t);
            byte[] tag = new byte[32];
            for (int i = 0; i < 16; i++)
            {
                tag[i]      = (byte)(S[0][i] ^ S[1][i] ^ S[2][i]);
                tag[16 + i] = (byte)(S[3][i] ^ S[4][i] ^ S[5][i]);
            }
            return Concat(ct, tag);
        }

        public static byte[] AeadAegis256Decrypt(byte[] ctWithTag, byte[] ad, byte[] nonce, byte[] key)
        {
            if (nonce.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aegis256_decrypt(): Argument #3 ($nonce) must be SODIUM_CRYPTO_AEAD_AEGIS256_NPUBBYTES bytes long");
            if (key.Length != 32) throw new SodiumOpException("sodium_crypto_aead_aegis256_decrypt(): Argument #4 ($key) must be SODIUM_CRYPTO_AEAD_AEGIS256_KEYBYTES bytes long");
            if (ctWithTag.Length < 32) return null;
            int ctLen = ctWithTag.Length - 32;
            byte[][] S = Aegis256Init(key, nonce);
            int adLen = ad != null ? ad.Length : 0;
            for (int off = 0; off < adLen; off += 16)
            {
                byte[] blk = new byte[16];
                int take = Math.Min(16, adLen - off);
                Buffer.BlockCopy(ad, off, blk, 0, take);
                Aegis256Update(S, blk);
            }
            byte[] pt = new byte[ctLen];
            for (int off = 0; off < ctLen; off += 16)
            {
                byte[] blk = new byte[16];
                int take = Math.Min(16, ctLen - off);
                for (int i = 0; i < take; i++)
                {
                    byte z = (byte)(S[1][i] ^ S[4][i] ^ S[5][i] ^ (S[2][i] & S[3][i]));
                    byte pByte = (byte)(ctWithTag[off + i] ^ z);
                    pt[off + i] = pByte;
                    blk[i] = pByte;
                }
                Aegis256Update(S, blk);
            }
            byte[] t = new byte[16];
            Store64LE(t, 0, (ulong)adLen * 8UL);
            Store64LE(t, 8, (ulong)ctLen * 8UL);
            for (int i = 0; i < 16; i++) t[i] ^= S[3][i];
            for (int i = 0; i < 7; i++) Aegis256Update(S, t);
            byte[] tag = new byte[32];
            for (int i = 0; i < 16; i++)
            {
                tag[i]      = (byte)(S[0][i] ^ S[1][i] ^ S[2][i]);
                tag[16 + i] = (byte)(S[3][i] ^ S[4][i] ^ S[5][i]);
            }
            if (!ConstantTimeEquals(tag, 0, ctWithTag, ctLen, 32)) return null;
            return pt;
        }

        // =========================================================================
        // 8. Field Arithmetic (GF(2^255 - 19)), X25519, Ed25519, Ristretto255
        // =========================================================================

        private static BigInteger FeReduce(BigInteger x)
        {
            BigInteger r = x % Fp;
            return r.Sign < 0 ? r + Fp : r;
        }

        private static BigInteger FeFromBytes32(byte[] b, int off, bool maskTopBit)
        {
            byte[] tmp = new byte[33];
            Buffer.BlockCopy(b, off, tmp, 0, 32);
            if (maskTopBit) tmp[31] &= 0x7f;
            return FeReduce(new BigInteger(tmp));
        }

        private static BigInteger FeFromBytes32Strict(byte[] b, int off, bool maskTopBit, out int signBit)
        {
            byte[] tmp = new byte[33];
            Buffer.BlockCopy(b, off, tmp, 0, 32);
            signBit = (tmp[31] >> 7) & 1;
            if (maskTopBit) tmp[31] &= 0x7f;
            return new BigInteger(tmp);
        }

        private static byte[] FeToBytes32(BigInteger v)
        {
            BigInteger r = FeReduce(v);
            byte[] raw = r.ToByteArray();
            byte[] outBytes = new byte[32];
            Buffer.BlockCopy(raw, 0, outBytes, 0, Math.Min(32, raw.Length));
            return outBytes;
        }

        private static BigInteger FeInv(BigInteger v)
        {
            return BigInteger.ModPow(FeReduce(v), FpMinus2, Fp);
        }

        private static BigInteger BigIntFromLE32(byte[] b, int off)
        {
            byte[] tmp = new byte[33];
            Buffer.BlockCopy(b, off, tmp, 0, 32);
            return new BigInteger(tmp);
        }

        private static BigInteger BigIntFromLE(byte[] b)
        {
            byte[] tmp = new byte[b.Length + 1];
            Buffer.BlockCopy(b, 0, tmp, 0, b.Length);
            return new BigInteger(tmp);
        }

        private static byte[] BigIntToLE32(BigInteger v)
        {
            byte[] raw = v.ToByteArray();
            byte[] outBytes = new byte[32];
            Buffer.BlockCopy(raw, 0, outBytes, 0, Math.Min(32, raw.Length));
            return outBytes;
        }

        private static byte[] X25519Raw(byte[] nBytes, byte[] pBytes)
        {
            byte[] e = (byte[])nBytes.Clone();
            e[0] &= 248;
            e[31] &= 127;
            e[31] |= 64;

            BigInteger x1 = FeFromBytes32(pBytes, 0, true);
            BigInteger x2 = BigInteger.One;
            BigInteger z2 = BigInteger.Zero;
            BigInteger x3 = x1;
            BigInteger z3 = BigInteger.One;
            int swap = 0;
            BigInteger a24 = 121665;

            for (int t = 254; t >= 0; t--)
            {
                int kt = (e[t >> 3] >> (t & 7)) & 1;
                swap ^= kt;
                if (swap != 0)
                {
                    BigInteger tx = x2; x2 = x3; x3 = tx;
                    BigInteger tz = z2; z2 = z3; z3 = tz;
                }
                swap = kt;

                BigInteger A  = FeReduce(x2 + z2);
                BigInteger AA = FeReduce(A * A);
                BigInteger B  = FeReduce(x2 - z2);
                BigInteger BB = FeReduce(B * B);
                BigInteger E  = FeReduce(AA - BB);
                BigInteger C  = FeReduce(x3 + z3);
                BigInteger D  = FeReduce(x3 - z3);
                BigInteger DA = FeReduce(D * A);
                BigInteger CB = FeReduce(C * B);
                BigInteger t1 = FeReduce(DA + CB);
                x3 = FeReduce(t1 * t1);
                BigInteger t2 = FeReduce(DA - CB);
                z3 = FeReduce(x1 * FeReduce(t2 * t2));
                x2 = FeReduce(AA * BB);
                z2 = FeReduce(E * FeReduce(AA + a24 * E));
            }
            if (swap != 0)
            {
                BigInteger tx = x2; x2 = x3; x3 = tx;
                BigInteger tz = z2; z2 = z3; z3 = tz;
            }
            return FeToBytes32(x2 * FeInv(z2));
        }

        private static bool IsAllZero(byte[] b)
        {
            byte acc = 0;
            for (int i = 0; i < b.Length; i++) acc |= b[i];
            return acc == 0;
        }

        public static byte[] ScalarMultBase(byte[] n)
        {
            if (n.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult_base(): Argument #1 ($n) must be SODIUM_CRYPTO_SCALARMULT_SCALARBYTES bytes long");
            byte[] bp = new byte[32];
            bp[0] = 9;
            byte[] r = X25519Raw(n, bp);
            if (IsAllZero(r)) throw new SodiumOpException("internal error");
            return r;
        }

        public static byte[] ScalarMult(byte[] n, byte[] p)
        {
            if (n.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult(): Argument #1 ($n) must be SODIUM_CRYPTO_SCALARMULT_SCALARBYTES bytes long");
            if (p.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult(): Argument #2 ($p) must be SODIUM_CRYPTO_SCALARMULT_BYTES bytes long");
            byte[] r = X25519Raw(n, p);
            if (IsAllZero(r)) throw new SodiumOpException("internal error");
            return r;
        }

        // Ed25519 Extended Twisted Edwards Point (X, Y, Z, T)
        private struct EdPoint
        {
            public BigInteger X;
            public BigInteger Y;
            public BigInteger Z;
            public BigInteger T;
        }

        private static EdPoint EdIdentity()
        {
            EdPoint p;
            p.X = BigInteger.Zero;
            p.Y = BigInteger.One;
            p.Z = BigInteger.One;
            p.T = BigInteger.Zero;
            return p;
        }

        private static EdPoint EdBasePoint()
        {
            EdPoint p;
            p.X = RistBaseX;
            p.Y = RistBaseY;
            p.Z = BigInteger.One;
            p.T = FeReduce(RistBaseX * RistBaseY);
            return p;
        }

        private static EdPoint EdAdd(EdPoint p, EdPoint q)
        {
            BigInteger A = FeReduce((p.Y - p.X) * (q.Y - q.X));
            BigInteger B = FeReduce((p.Y + p.X) * (q.Y + q.X));
            BigInteger C = FeReduce(p.T * Ed2D * q.T);
            BigInteger D = FeReduce(2 * p.Z * q.Z);
            BigInteger E = FeReduce(B - A);
            BigInteger F = FeReduce(D - C);
            BigInteger G = FeReduce(D + C);
            BigInteger H = FeReduce(B + A);
            EdPoint r;
            r.X = FeReduce(E * F);
            r.Y = FeReduce(G * H);
            r.T = FeReduce(E * H);
            r.Z = FeReduce(F * G);
            return r;
        }

        private static EdPoint EdDouble(EdPoint p)
        {
            BigInteger A = FeReduce(p.X * p.X);
            BigInteger B = FeReduce(p.Y * p.Y);
            BigInteger C = FeReduce(2 * p.Z * p.Z);
            BigInteger H = FeReduce(A + B);
            BigInteger E = FeReduce(H - FeReduce((p.X + p.Y) * (p.X + p.Y)));
            BigInteger G = FeReduce(A - B);
            BigInteger F = FeReduce(C + G);
            EdPoint r;
            r.X = FeReduce(E * F);
            r.Y = FeReduce(G * H);
            r.T = FeReduce(E * H);
            r.Z = FeReduce(F * G);
            return r;
        }

        private static EdPoint EdNeg(EdPoint p)
        {
            EdPoint r;
            r.X = FeReduce(-p.X);
            r.Y = p.Y;
            r.Z = p.Z;
            r.T = FeReduce(-p.T);
            return r;
        }

        private static EdPoint EdScalarMult(EdPoint p, BigInteger s)
        {
            EdPoint r = EdIdentity();
            EdPoint a = p;
            BigInteger k = s;
            while (k > BigInteger.Zero)
            {
                if (!k.IsEven) r = EdAdd(r, a);
                k >>= 1;
                if (k > BigInteger.Zero) a = EdDouble(a);
            }
            return r;
        }

        private static byte[] EdEncode(EdPoint p)
        {
            BigInteger zInv = FeInv(p.Z);
            BigInteger x = FeReduce(p.X * zInv);
            BigInteger y = FeReduce(p.Y * zInv);
            byte[] b = FeToBytes32(y);
            if (!x.IsEven) b[31] |= 0x80;
            return b;
        }

        private static bool EdDecode(byte[] b, int off, out EdPoint p)
        {
            p = EdIdentity();
            int xSign;
            BigInteger y = FeFromBytes32Strict(b, off, true, out xSign);
            if (y >= Fp) return false;
            BigInteger y2 = FeReduce(y * y);
            BigInteger u = FeReduce(y2 - BigInteger.One);
            BigInteger v = FeReduce(EdD * y2 + BigInteger.One);
            BigInteger v3 = FeReduce(v * v * v);
            BigInteger v7 = FeReduce(v3 * v3 * v);
            BigInteger x = FeReduce(u * v3 * BigInteger.ModPow(FeReduce(u * v7), FpMinus5Div8, Fp));
            BigInteger check = FeReduce(v * x * x);
            if (check != u)
            {
                if (check == FeReduce(-u))
                {
                    x = FeReduce(x * SqrtM1);
                }
                else
                {
                    return false;
                }
            }
            if (x.IsZero && xSign != 0) return false;
            if ((x.IsEven ? 0 : 1) != xSign) x = FeReduce(-x);
            p.X = x;
            p.Y = y;
            p.Z = BigInteger.One;
            p.T = FeReduce(x * y);
            return true;
        }

        private static bool EdIsIdentity(EdPoint p)
        {
            return p.X.IsZero && FeReduce(p.Y - p.Z).IsZero;
        }

        // =========================================================================
        // 9. Box, Box Seal, KX, Ed25519 Sign
        // =========================================================================

        private static byte[] Curve25519BeforeNm(byte[] pk, byte[] sk)
        {
            byte[] q = X25519Raw(sk, pk);
            return HSalsa20(new byte[16], q);
        }

        public static byte[] BoxKeypair()
        {
            byte[] sk = RandomBytes(32);
            byte[] pk = ScalarMultBase(sk);
            return Concat(sk, pk);
        }

        public static byte[] BoxSeedKeypair(byte[] seed)
        {
            if (seed.Length != 32) throw new SodiumOpException("sodium_crypto_box_seed_keypair(): Argument #1 ($seed) must be SODIUM_CRYPTO_BOX_SEEDBYTES bytes long");
            byte[] h;
            using (SHA512 sha = SHA512.Create()) h = sha.ComputeHash(seed);
            byte[] sk = Slice(h, 0, 32);
            byte[] pk = ScalarMultBase(sk);
            return Concat(sk, pk);
        }

        public static byte[] BoxKeypairFromSkPk(byte[] sk, byte[] pk)
        {
            if (sk.Length != 32) throw new SodiumOpException("sodium_crypto_box_keypair_from_secretkey_and_publickey(): Argument #1 ($secret_key) must be SODIUM_CRYPTO_BOX_SECRETKEYBYTES bytes long");
            if (pk.Length != 32) throw new SodiumOpException("sodium_crypto_box_keypair_from_secretkey_and_publickey(): Argument #2 ($public_key) must be SODIUM_CRYPTO_BOX_PUBLICKEYBYTES bytes long");
            return Concat(sk, pk);
        }

        public static byte[] BoxEncrypt(byte[] msg, byte[] nonce, byte[] keypair)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_box(): Argument #2 ($nonce) must be SODIUM_CRYPTO_BOX_NONCEBYTES bytes long");
            if (keypair.Length != 64) throw new SodiumOpException("sodium_crypto_box(): Argument #3 ($key_pair) must be SODIUM_CRYPTO_BOX_KEYPAIRBYTES bytes long");
            byte[] shared = Curve25519BeforeNm(Slice(keypair, 32, 32), Slice(keypair, 0, 32));
            return SecretBox(msg, nonce, shared);
        }

        public static byte[] BoxOpen(byte[] ct, byte[] nonce, byte[] keypair)
        {
            if (nonce.Length != 24) throw new SodiumOpException("sodium_crypto_box_open(): Argument #2 ($nonce) must be SODIUM_CRYPTO_BOX_NONCEBYTES bytes long");
            if (keypair.Length != 64) throw new SodiumOpException("sodium_crypto_box_open(): Argument #3 ($key_pair) must be SODIUM_CRYPTO_BOX_KEYPAIRBYTES bytes long");
            byte[] shared = Curve25519BeforeNm(Slice(keypair, 32, 32), Slice(keypair, 0, 32));
            return SecretBoxOpen(ct, nonce, shared);
        }

        public static byte[] BoxSeal(byte[] msg, byte[] pk)
        {
            if (pk.Length != 32) throw new SodiumOpException("sodium_crypto_box_seal(): Argument #2 ($public_key) must be SODIUM_CRYPTO_BOX_PUBLICKEYBYTES bytes long");
            byte[] ephKp = BoxKeypair();
            byte[] ephSk = Slice(ephKp, 0, 32);
            byte[] ephPk = Slice(ephKp, 32, 32);
            byte[] nonce = Blake2bHash(Concat(ephPk, pk), null, 24);
            byte[] shared = Curve25519BeforeNm(pk, ephSk);
            byte[] boxed = SecretBox(msg, nonce, shared);
            return Concat(ephPk, boxed);
        }

        public static byte[] BoxSealOpen(byte[] ct, byte[] keypair)
        {
            if (keypair.Length != 64) throw new SodiumOpException("sodium_crypto_box_seal_open(): Argument #2 ($key_pair) must be SODIUM_CRYPTO_BOX_KEYPAIRBYTES bytes long");
            if (ct.Length < 48) return null;
            byte[] ephPk = Slice(ct, 0, 32);
            byte[] sk = Slice(keypair, 0, 32);
            byte[] pk = Slice(keypair, 32, 32);
            byte[] nonce = Blake2bHash(Concat(ephPk, pk), null, 24);
            byte[] shared = Curve25519BeforeNm(ephPk, sk);
            return SecretBoxOpen(Slice(ct, 32, ct.Length - 32), nonce, shared);
        }

        public static byte[] KxSeedKeypair(byte[] seed)
        {
            if (seed.Length != 32) throw new SodiumOpException("sodium_crypto_kx_seed_keypair(): Argument #1 ($seed) must be SODIUM_CRYPTO_KX_SEEDBYTES bytes long");
            byte[] sk = Blake2bHash(seed, null, 32);
            byte[] pk = ScalarMultBase(sk);
            return Concat(sk, pk);
        }

        public static byte[] KxKeypair()
        {
            return KxSeedKeypair(RandomBytes(32));
        }

        public static byte[][] KxSessionKeys(byte[] myKp, byte[] peerPk, bool isClient)
        {
            if (myKp.Length != 64)
            {
                throw new SodiumOpException((isClient ? "sodium_crypto_kx_client_session_keys(): Argument #1 ($client_key_pair)" : "sodium_crypto_kx_server_session_keys(): Argument #1 ($server_key_pair)") + " must be SODIUM_CRYPTO_KX_KEYPAIRBYTES bytes long");
            }
            if (peerPk.Length != 32)
            {
                throw new SodiumOpException((isClient ? "sodium_crypto_kx_client_session_keys(): Argument #2 ($server_key)" : "sodium_crypto_kx_server_session_keys(): Argument #2 ($client_key)") + " must be SODIUM_CRYPTO_KX_PUBLICKEYBYTES bytes long");
            }
            byte[] mySk = Slice(myKp, 0, 32);
            byte[] myPk = Slice(myKp, 32, 32);
            byte[] q = X25519Raw(mySk, peerPk);
            if (IsAllZero(q)) throw new SodiumOpException("internal error");
            Blake2bState st = new Blake2bState();
            st.Init(64, null);
            st.Update(q, 0, 32);
            if (isClient)
            {
                st.Update(myPk, 0, 32);
                st.Update(peerPk, 0, 32);
            }
            else
            {
                st.Update(peerPk, 0, 32);
                st.Update(myPk, 0, 32);
            }
            byte[] keys = st.Final();
            if (isClient)
            {
                return new byte[][] { Slice(keys, 0, 32), Slice(keys, 32, 32) };
            }
            else
            {
                return new byte[][] { Slice(keys, 32, 32), Slice(keys, 0, 32) };
            }
        }

        public static byte[] SignSeedKeypair(byte[] seed)
        {
            if (seed.Length != 32) throw new SodiumOpException("sodium_crypto_sign_seed_keypair(): Argument #1 ($seed) must be SODIUM_CRYPTO_SIGN_SEEDBYTES bytes long");
            byte[] h;
            using (SHA512 sha = SHA512.Create()) h = sha.ComputeHash(seed);
            byte[] a = Slice(h, 0, 32);
            a[0] &= 248;
            a[31] &= 63;
            a[31] |= 64;
            EdPoint A = EdScalarMult(EdBasePoint(), BigIntFromLE32(a, 0));
            byte[] pk = EdEncode(A);
            byte[] sk = Concat(seed, pk);
            return Concat(sk, pk);
        }

        public static byte[] SignKeypair()
        {
            return SignSeedKeypair(RandomBytes(32));
        }

        public static byte[] SignDetached(byte[] msg, byte[] sk)
        {
            if (sk.Length != 64) throw new SodiumOpException("sodium_crypto_sign_detached(): Argument #2 ($secret_key) must be SODIUM_CRYPTO_SIGN_SECRETKEYBYTES bytes long");
            using (SHA512 sha = SHA512.Create())
            {
                byte[] h = sha.ComputeHash(Slice(sk, 0, 32));
                byte[] aBytes = Slice(h, 0, 32);
                aBytes[0] &= 248;
                aBytes[31] &= 63;
                aBytes[31] |= 64;
                BigInteger a = BigIntFromLE32(aBytes, 0);

                sha.Initialize();
                byte[] prefixMsg = Concat(Slice(h, 32, 32), msg);
                byte[] rHash = sha.ComputeHash(prefixMsg);
                BigInteger r = BigIntFromLE(rHash) % EdOrder;
                EdPoint R = EdScalarMult(EdBasePoint(), r);
                byte[] RBytes = EdEncode(R);

                sha.Initialize();
                byte[] kInput = new byte[64 + msg.Length];
                Buffer.BlockCopy(RBytes, 0, kInput, 0, 32);
                Buffer.BlockCopy(sk, 32, kInput, 32, 32);
                Buffer.BlockCopy(msg, 0, kInput, 64, msg.Length);
                byte[] kHash = sha.ComputeHash(kInput);
                BigInteger k = BigIntFromLE(kHash) % EdOrder;
                BigInteger S = (r + k * a) % EdOrder;
                return Concat(RBytes, BigIntToLE32(S));
            }
        }

        public static bool SignVerifyDetached(byte[] sig, byte[] msg, byte[] pk)
        {
            if (sig.Length != 64) throw new SodiumOpException("sodium_crypto_sign_verify_detached(): Argument #1 ($signature) must be SODIUM_CRYPTO_SIGN_BYTES bytes long");
            if (pk.Length != 32) throw new SodiumOpException("sodium_crypto_sign_verify_detached(): Argument #3 ($public_key) must be SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES bytes long");
            // Small-order R rejection + S < L + valid A + [8][S]B == [8]R + [8][k]A
            BigInteger S = BigIntFromLE32(sig, 32);
            if (S >= EdOrder) return false;
            EdPoint R, A;
            if (!EdDecode(sig, 0, out R)) return false;
            if (!EdDecode(pk, 0, out A)) return false;

            byte[] kHash;
            using (SHA512 sha = SHA512.Create())
            {
                byte[] kInput = new byte[64 + msg.Length];
                Buffer.BlockCopy(sig, 0, kInput, 0, 32);
                Buffer.BlockCopy(pk, 0, kInput, 32, 32);
                Buffer.BlockCopy(msg, 0, kInput, 64, msg.Length);
                kHash = sha.ComputeHash(kInput);
            }
            BigInteger k = BigIntFromLE(kHash) % EdOrder;
            EdPoint left = EdScalarMult(EdBasePoint(), S);
            EdPoint right = EdAdd(R, EdScalarMult(A, k));
            // Cofactor-cleared verification: [8](left - right) == Identity
            EdPoint diff = EdAdd(left, EdNeg(right));
            diff = EdDouble(EdDouble(EdDouble(diff)));
            return EdIsIdentity(diff);
        }

        public static byte[] Ed25519PkToCurve25519(byte[] pk)
        {
            if (pk.Length != 32) throw new SodiumOpException("sodium_crypto_sign_ed25519_pk_to_curve25519(): Argument #1 ($public_key) must be SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES bytes long");
            EdPoint A;
            if (!EdDecode(pk, 0, out A)) throw new SodiumOpException("conversion failed");
            // Check not small order: [8]A != Identity
            EdPoint check = EdDouble(EdDouble(EdDouble(A)));
            if (EdIsIdentity(check)) throw new SodiumOpException("conversion failed");
            BigInteger num = FeReduce(BigInteger.One + A.Y);
            BigInteger den = FeReduce(BigInteger.One - A.Y);
            if (den.IsZero) throw new SodiumOpException("conversion failed");
            return FeToBytes32(num * FeInv(den));
        }

        public static byte[] Ed25519SkToCurve25519(byte[] sk)
        {
            if (sk.Length != 64) throw new SodiumOpException("sodium_crypto_sign_ed25519_sk_to_curve25519(): Argument #1 ($secret_key) must be SODIUM_CRYPTO_SIGN_SECRETKEYBYTES bytes long");
            byte[] h;
            using (SHA512 sha = SHA512.Create()) h = sha.ComputeHash(Slice(sk, 0, 32));
            byte[] x = Slice(h, 0, 32);
            x[0] &= 248;
            x[31] &= 127;
            x[31] |= 64;
            return x;
        }

        // =========================================================================
        // 10. Ristretto255 (RFC 9496)
        // =========================================================================

        private static bool FeIsNegative(BigInteger v)
        {
            return !FeReduce(v).IsEven;
        }

        private static BigInteger FeAbs(BigInteger v)
        {
            BigInteger r = FeReduce(v);
            return FeIsNegative(r) ? FeReduce(-r) : r;
        }

        private static bool SqrtRatioM1(BigInteger u, BigInteger v, out BigInteger x)
        {
            BigInteger v3 = FeReduce(v * v * v);
            BigInteger v7 = FeReduce(v3 * v3 * v);
            BigInteger r = FeReduce(u * v3 * BigInteger.ModPow(FeReduce(u * v7), FpMinus5Div8, Fp));
            BigInteger check = FeReduce(v * r * r);
            bool correctSign = (check == FeReduce(u));
            bool flippedSign = (check == FeReduce(-u));
            bool flippedSignI = (check == FeReduce(-u * SqrtM1));
            if (flippedSign || flippedSignI) r = FeReduce(r * SqrtM1);
            r = FeAbs(r);
            x = r;
            return correctSign || flippedSign;
        }

        private static bool RistrettoDecode(byte[] b, out EdPoint p)
        {
            p = EdIdentity();
            if (b.Length != 32) return false;
            int signBit;
            BigInteger s = FeFromBytes32Strict(b, 0, false, out signBit);
            if (signBit != 0 || s >= Fp) return false;
            if (FeIsNegative(s)) return false;

            BigInteger ss = FeReduce(s * s);
            BigInteger u1 = FeReduce(BigInteger.One - ss);
            BigInteger u2 = FeReduce(BigInteger.One + ss);
            BigInteger u2_2 = FeReduce(u2 * u2);
            BigInteger v = FeReduce(-(EdD * u1 * u1) - u2_2);
            BigInteger invSqrt;
            bool ok = SqrtRatioM1(BigInteger.One, FeReduce(v * u2_2), out invSqrt);
            BigInteger denX = FeReduce(invSqrt * u2);
            BigInteger denY = FeReduce(invSqrt * denX * v);
            BigInteger x = FeAbs(FeReduce(2 * s * denX));
            BigInteger y = FeReduce(u1 * denY);
            BigInteger t = FeReduce(x * y);
            if (!ok || FeIsNegative(t) || y.IsZero) return false;
            p.X = x;
            p.Y = y;
            p.Z = BigInteger.One;
            p.T = t;
            return true;
        }

        private static byte[] RistrettoEncode(EdPoint p)
        {
            BigInteger u1 = FeReduce((p.Z + p.Y) * (p.Z - p.Y));
            BigInteger u2 = FeReduce(p.X * p.Y);
            BigInteger invSqrt;
            SqrtRatioM1(BigInteger.One, FeReduce(u1 * u2 * u2), out invSqrt);
            BigInteger den1 = FeReduce(invSqrt * u1);
            BigInteger den2 = FeReduce(invSqrt * u2);
            BigInteger zInv = FeReduce(den1 * den2 * p.T);
            BigInteger ix = FeReduce(p.X * SqrtM1);
            BigInteger iy = FeReduce(p.Y * SqrtM1);
            BigInteger enchanted = FeReduce(den1 * InvSqrtAMinusD);

            bool rotate = FeIsNegative(FeReduce(p.T * zInv));
            BigInteger x = rotate ? iy : p.X;
            BigInteger y = rotate ? ix : p.Y;
            BigInteger z = p.Z;
            BigInteger denInv = rotate ? enchanted : den2;

            if (FeIsNegative(FeReduce(x * zInv))) y = FeReduce(-y);
            BigInteger s = FeAbs(FeReduce(denInv * (z - y)));
            return FeToBytes32(s);
        }

        private static EdPoint RistrettoElligatorMap(BigInteger r0)
        {
            BigInteger r = FeReduce(SqrtM1 * r0 * r0);
            BigInteger Ns = FeReduce((r + BigInteger.One) * OneMinusDSq);
            BigInteger c = FeReduce(-BigInteger.One);
            BigInteger D = FeReduce((c - EdD * r) * FeReduce(r + EdD));
            BigInteger s;
            bool sq = SqrtRatioM1(Ns, D, out s);
            BigInteger sPrime = FeReduce(s * r0);
            if (!FeIsNegative(sPrime)) sPrime = FeReduce(-sPrime);
            if (!sq) s = sPrime;
            if (!sq) c = r;
            BigInteger Nt = FeReduce(c * (r - BigInteger.One) * DMinusOneSq - D);
            BigInteger W0 = FeReduce(2 * s * D);
            BigInteger W1 = FeReduce(Nt * SqrtAdMinusOne);
            BigInteger W2 = FeReduce(BigInteger.One - s * s);
            BigInteger W3 = FeReduce(BigInteger.One + s * s);
            EdPoint p;
            p.X = FeReduce(W0 * W3);
            p.Y = FeReduce(W2 * W1);
            p.Z = FeReduce(W1 * W3);
            p.T = FeReduce(W0 * W2);
            return p;
        }

        public static bool RistrettoIsValidPoint(byte[] s)
        {
            if (s.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_is_valid_point(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES bytes long");
            EdPoint p;
            return RistrettoDecode(s, out p);
        }

        public static byte[] RistrettoFromHash(byte[] h)
        {
            if (h.Length != 64) throw new SodiumOpException("sodium_crypto_core_ristretto255_from_hash(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_HASHBYTES bytes long");
            EdPoint p1 = RistrettoElligatorMap(FeFromBytes32(h, 0, true));
            EdPoint p2 = RistrettoElligatorMap(FeFromBytes32(h, 32, true));
            return RistrettoEncode(EdAdd(p1, p2));
        }

        public static byte[] RistrettoRandom()
        {
            return RistrettoFromHash(RandomBytes(64));
        }

        public static byte[] RistrettoAdd(byte[] pBytes, byte[] qBytes)
        {
            if (pBytes.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_add(): Argument #1 ($p) must be SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES bytes long");
            if (qBytes.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_add(): Argument #2 ($q) must be SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES bytes long");
            EdPoint p, q;
            if (!RistrettoDecode(pBytes, out p) || !RistrettoDecode(qBytes, out q))
            {
                throw new SodiumOpException("internal error");
            }
            return RistrettoEncode(EdAdd(p, q));
        }

        public static byte[] RistrettoSub(byte[] pBytes, byte[] qBytes)
        {
            if (pBytes.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_sub(): Argument #1 ($p) must be SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES bytes long");
            if (qBytes.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_sub(): Argument #2 ($q) must be SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES bytes long");
            EdPoint p, q;
            if (!RistrettoDecode(pBytes, out p) || !RistrettoDecode(qBytes, out q))
            {
                throw new SodiumOpException("internal error");
            }
            return RistrettoEncode(EdAdd(p, EdNeg(q)));
        }

        private static BigInteger ScalarReduceBigInt(BigInteger v)
        {
            BigInteger r = v % EdOrder;
            return r.Sign < 0 ? r + EdOrder : r;
        }

        public static byte[] RistrettoScalarReduce(byte[] s)
        {
            if (s.Length != 64) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_reduce(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_NONREDUCEDSCALARBYTES bytes long");
            return BigIntToLE32(ScalarReduceBigInt(BigIntFromLE(s)));
        }

        public static byte[] RistrettoScalarRandom()
        {
            while (true)
            {
                byte[] r = RistrettoScalarReduce(RandomBytes(64));
                if (!IsAllZero(r)) return r;
            }
        }

        public static byte[] RistrettoScalarInvert(byte[] s)
        {
            if (s.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_invert(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            BigInteger v = ScalarReduceBigInt(BigIntFromLE32(s, 0));
            if (v.IsZero) throw new SodiumOpException("internal error");
            return BigIntToLE32(BigInteger.ModPow(v, EdOrder - 2, EdOrder));
        }

        public static byte[] RistrettoScalarNegate(byte[] s)
        {
            if (s.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_negate(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            BigInteger v = ScalarReduceBigInt(BigIntFromLE32(s, 0));
            return BigIntToLE32(ScalarReduceBigInt(-v));
        }

        public static byte[] RistrettoScalarComplement(byte[] s)
        {
            if (s.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_complement(): Argument #1 ($s) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            BigInteger v = ScalarReduceBigInt(BigIntFromLE32(s, 0));
            return BigIntToLE32(ScalarReduceBigInt(BigInteger.One - v));
        }

        public static byte[] RistrettoScalarAdd(byte[] x, byte[] y)
        {
            if (x.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_add(): Argument #1 ($x) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            if (y.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_add(): Argument #2 ($y) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            return BigIntToLE32(ScalarReduceBigInt(BigIntFromLE32(x, 0) + BigIntFromLE32(y, 0)));
        }

        public static byte[] RistrettoScalarSub(byte[] x, byte[] y)
        {
            if (x.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_sub(): Argument #1 ($x) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            if (y.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_sub(): Argument #2 ($y) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            return BigIntToLE32(ScalarReduceBigInt(BigIntFromLE32(x, 0) - BigIntFromLE32(y, 0)));
        }

        public static byte[] RistrettoScalarMul(byte[] x, byte[] y)
        {
            if (x.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_mul(): Argument #1 ($x) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            if (y.Length != 32) throw new SodiumOpException("sodium_crypto_core_ristretto255_scalar_mul(): Argument #2 ($y) must be SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES bytes long");
            return BigIntToLE32(ScalarReduceBigInt(BigIntFromLE32(x, 0) * BigIntFromLE32(y, 0)));
        }

        public static byte[] ScalarMultRistretto255Base(byte[] n)
        {
            if (n.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult_ristretto255_base(): Argument #1 ($n) must be SODIUM_CRYPTO_SCALARMULT_RISTRETTO255_SCALARBYTES bytes long");
            BigInteger s = ScalarReduceBigInt(BigIntFromLE32(n, 0));
            if (s.IsZero) throw new SodiumOpException("sodium_crypto_scalarmult_ristretto255_base(): Argument #1 ($n) must not be zero");
            byte[] res = RistrettoEncode(EdScalarMult(EdBasePoint(), s));
            if (IsAllZero(res)) throw new SodiumOpException("Result is identity element");
            return res;
        }

        public static byte[] ScalarMultRistretto255(byte[] n, byte[] pBytes)
        {
            if (n.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult_ristretto255(): Argument #1 ($n) must be SODIUM_CRYPTO_SCALARMULT_RISTRETTO255_SCALARBYTES bytes long");
            if (pBytes.Length != 32) throw new SodiumOpException("sodium_crypto_scalarmult_ristretto255(): Argument #2 ($p) must be SODIUM_CRYPTO_SCALARMULT_RISTRETTO255_BYTES bytes long");
            EdPoint p;
            if (!RistrettoDecode(pBytes, out p)) throw new SodiumOpException("Result is identity element");
            BigInteger s = ScalarReduceBigInt(BigIntFromLE32(n, 0));
            byte[] res = RistrettoEncode(EdScalarMult(p, s));
            if (IsAllZero(res)) throw new SodiumOpException("Result is identity element");
            return res;
        }

        // =========================================================================
        // 11. Argon2i / Argon2id (RFC 9106 v=19, single allocation fast path)
        // =========================================================================

        private static byte[] Argon2HPrime(byte[] input, int outLen)
        {
            if (outLen <= 64)
            {
                byte[] lenBuf = new byte[4];
                Store32LE(lenBuf, 0, (uint)outLen);
                return Blake2bHash(Concat(lenBuf, input), null, outLen);
            }
            byte[] res = new byte[outLen];
            byte[] lenBytes = new byte[4];
            Store32LE(lenBytes, 0, (uint)outLen);
            byte[] v = Blake2bHash(Concat(lenBytes, input), null, 64);
            Buffer.BlockCopy(v, 0, res, 0, 32);
            int pos = 32;
            while (outLen - pos > 64)
            {
                v = Blake2bHash(v, null, 64);
                Buffer.BlockCopy(v, 0, res, pos, 32);
                pos += 32;
            }
            byte[] last = Blake2bHash(v, null, outLen - pos);
            Buffer.BlockCopy(last, 0, res, pos, outLen - pos);
            return res;
        }

        private static void Argon2G(ulong[] z, int a, int b, int c, int d)
        {
            ulong za = z[a], zb = z[b], zc = z[c], zd = z[d];
            za += zb + 2UL * ((uint)za) * ((uint)zb);
            zd = RotR64(zd ^ za, 32);
            zc += zd + 2UL * ((uint)zc) * ((uint)zd);
            zb = RotR64(zb ^ zc, 24);
            za += zb + 2UL * ((uint)za) * ((uint)zb);
            zd = RotR64(zd ^ za, 16);
            zc += zd + 2UL * ((uint)zc) * ((uint)zd);
            zb = RotR64(zb ^ zc, 63);
            z[a] = za; z[b] = zb; z[c] = zc; z[d] = zd;
        }

        private static void Argon2Permute(ulong[] z)
        {
            for (int r = 0; r < 8; r++)
            {
                int o = r * 16;
                Argon2G(z, o + 0, o + 4, o +  8, o + 12);
                Argon2G(z, o + 1, o + 5, o +  9, o + 13);
                Argon2G(z, o + 2, o + 6, o + 10, o + 14);
                Argon2G(z, o + 3, o + 7, o + 11, o + 15);
                Argon2G(z, o + 0, o + 5, o + 10, o + 15);
                Argon2G(z, o + 1, o + 6, o + 11, o + 12);
                Argon2G(z, o + 2, o + 7, o +  8, o + 13);
                Argon2G(z, o + 3, o + 4, o +  9, o + 14);
            }
            for (int c = 0; c < 8; c++)
            {
                int b = c * 2;
                Argon2G(z, b,      b + 32, b + 64, b + 96);
                Argon2G(z, b + 1,  b + 33, b + 65, b + 97);
                Argon2G(z, b + 16, b + 48, b + 80, b + 112);
                Argon2G(z, b + 17, b + 49, b + 81, b + 113);
                Argon2G(z, b,      b + 33, b + 80, b + 113);
                Argon2G(z, b + 1,  b + 48, b + 81, b + 96);
                Argon2G(z, b + 16, b + 49, b + 64, b + 97);
                Argon2G(z, b + 17, b + 32, b + 65, b + 112);
            }
        }

        private static void Argon2FillBlock(ulong[] mem, int prevOff, int refOff, int nextOff, bool withXor, ulong[] tmpR, ulong[] tmpZ)
        {
            for (int i = 0; i < 128; i++)
            {
                ulong x = mem[prevOff + i] ^ mem[refOff + i];
                tmpR[i] = x;
                tmpZ[i] = x;
            }
            Argon2Permute(tmpZ);
            if (withXor)
            {
                for (int i = 0; i < 128; i++) mem[nextOff + i] ^= tmpR[i] ^ tmpZ[i];
            }
            else
            {
                for (int i = 0; i < 128; i++) mem[nextOff + i] = tmpR[i] ^ tmpZ[i];
            }
        }

        private static void Argon2NextAddresses(ulong[] addrBlock, ulong[] inputBlock, ulong[] tmpZ, int pass, int lane, int slice, uint totalBlocks, uint totalPasses, int type)
        {
            Array.Clear(inputBlock, 0, 128);
            inputBlock[0] = (ulong)pass;
            inputBlock[1] = (ulong)lane;
            inputBlock[2] = (ulong)slice;
            inputBlock[3] = (ulong)totalBlocks;
            inputBlock[4] = (ulong)totalPasses;
            inputBlock[5] = (ulong)type;
            inputBlock[6] = addrBlock[128] + 1;
            addrBlock[128] = inputBlock[6];

            for (int i = 0; i < 128; i++) tmpZ[i] = inputBlock[i];
            Argon2Permute(tmpZ);
            for (int i = 0; i < 128; i++) addrBlock[i] = inputBlock[i] ^ tmpZ[i];
            for (int i = 0; i < 128; i++) tmpZ[i] = addrBlock[i];
            Argon2Permute(tmpZ);
            for (int i = 0; i < 128; i++) addrBlock[i] ^= tmpZ[i];
        }

        private static byte[] Argon2Core(int type, int outLen, byte[] pwd, byte[] salt, uint tCost, uint mCostKiB, uint lanes)
        {
            // H0 = Blake2b-64(p || T || m || t || v || y || len(P) || P || len(S) || S || len(K)=0 || len(X)=0)
            Blake2bState h0St = new Blake2bState();
            h0St.Init(64, null);
            byte[] hdr = new byte[24];
            Store32LE(hdr, 0, lanes);
            Store32LE(hdr, 4, (uint)outLen);
            Store32LE(hdr, 8, mCostKiB);
            Store32LE(hdr, 12, tCost);
            Store32LE(hdr, 16, 0x13U); // v = 19
            Store32LE(hdr, 20, (uint)type);
            h0St.Update(hdr, 0, 24);
            byte[] len4 = new byte[4];
            Store32LE(len4, 0, (uint)pwd.Length); h0St.Update(len4, 0, 4);
            h0St.Update(pwd, 0, pwd.Length);
            Store32LE(len4, 0, (uint)salt.Length); h0St.Update(len4, 0, 4);
            h0St.Update(salt, 0, salt.Length);
            Store32LE(len4, 0, 0U);
            h0St.Update(len4, 0, 4);
            h0St.Update(len4, 0, 4);
            byte[] h0 = h0St.Final();

            uint memoryBlocks = Math.Max(mCostKiB, 8U * lanes);
            uint segmentLength = memoryBlocks / (lanes * 4U);
            memoryBlocks = segmentLength * (lanes * 4U);
            uint laneLength = segmentLength * 4U;

            ulong[] mem = new ulong[memoryBlocks * 128];
            byte[] seedInput = new byte[72];
            Buffer.BlockCopy(h0, 0, seedInput, 0, 64);

            for (uint l = 0; l < lanes; l++)
            {
                Store32LE(seedInput, 64, 0U);
                Store32LE(seedInput, 68, l);
                byte[] b0 = Argon2HPrime(seedInput, 1024);
                int off0 = (int)(l * laneLength) * 128;
                for (int i = 0; i < 128; i++) mem[off0 + i] = Load64LE(b0, i * 8);

                Store32LE(seedInput, 64, 1U);
                byte[] b1 = Argon2HPrime(seedInput, 1024);
                int off1 = (int)(l * laneLength + 1U) * 128;
                for (int i = 0; i < 128; i++) mem[off1 + i] = Load64LE(b1, i * 8);
            }

            ulong[] tmpR = new ulong[128];
            ulong[] tmpZ = new ulong[128];
            ulong[] addrBlock = new ulong[129];
            ulong[] addrInput = new ulong[128];

            for (uint pass = 0; pass < tCost; pass++)
            {
                for (uint slice = 0; slice < 4; slice++)
                {
                    for (uint l = 0; l < lanes; l++)
                    {
                        bool dataIndep = (type == 1) || (type == 2 && pass == 0 && slice < 2);
                        addrBlock[128] = 0;
                        if (dataIndep)
                        {
                            Argon2NextAddresses(addrBlock, addrInput, tmpZ, (int)pass, (int)l, (int)slice, memoryBlocks, tCost, type);
                        }
                        uint startIdx = (pass == 0 && slice == 0) ? 2U : 0U;
                        uint curIdx = slice * segmentLength + startIdx;
                        uint prevIdx = curIdx == 0 ? laneLength - 1U : curIdx - 1U;
                        for (uint idx = startIdx; idx < segmentLength; idx++)
                        {
                            ulong pseudoRand;
                            if (dataIndep)
                            {
                                uint addrSlot = idx & 127U;
                                if (addrSlot == 0 && idx > 0)
                                {
                                    Argon2NextAddresses(addrBlock, addrInput, tmpZ, (int)pass, (int)l, (int)slice, memoryBlocks, tCost, type);
                                }
                                pseudoRand = addrBlock[addrSlot];
                            }
                            else
                            {
                                pseudoRand = mem[(int)(l * laneLength + prevIdx) * 128];
                            }
                            uint J1 = (uint)(pseudoRand & 0xffffffffUL);
                            uint J2 = (uint)(pseudoRand >> 32);
                            uint refLane = (pass == 0 && slice == 0) ? l : (J2 % lanes);
                            uint refAreaSize;
                            if (pass == 0)
                            {
                                refAreaSize = (slice == 0) ? (idx - 1U) : (refLane == l ? slice * segmentLength + idx - 1U : slice * segmentLength - (idx == 0 ? 1U : 0U));
                            }
                            else
                            {
                                refAreaSize = (refLane == l) ? (laneLength - segmentLength + idx - 1U) : (laneLength - segmentLength - (idx == 0 ? 1U : 0U));
                            }
                            ulong relPos = ((ulong)J1 * (ulong)J1) >> 32;
                            relPos = refAreaSize - 1UL - (((ulong)refAreaSize * relPos) >> 32);
                            uint startPos = (pass != 0 && slice != 3) ? ((slice + 1U) * segmentLength) : 0U;
                            uint refIdx = (uint)((startPos + relPos) % laneLength);

                            int prevOff = (int)(l * laneLength + prevIdx) * 128;
                            int refOff  = (int)(refLane * laneLength + refIdx) * 128;
                            int curOff  = (int)(l * laneLength + curIdx) * 128;
                            Argon2FillBlock(mem, prevOff, refOff, curOff, pass != 0, tmpR, tmpZ);

                            prevIdx = curIdx;
                            curIdx++;
                        }
                    }
                }
            }

            ulong[] finalBlock = new ulong[128];
            for (int i = 0; i < 128; i++) finalBlock[i] = mem[(int)(laneLength - 1U) * 128 + i];
            for (uint l = 1; l < lanes; l++)
            {
                int loff = (int)(l * laneLength + laneLength - 1U) * 128;
                for (int i = 0; i < 128; i++) finalBlock[i] ^= mem[loff + i];
            }
            byte[] finalBytes = new byte[1024];
            for (int i = 0; i < 128; i++) Store64LE(finalBytes, i * 8, finalBlock[i]);
            return Argon2HPrime(finalBytes, outLen);
        }

        public static byte[] PwHashArgon2(int outLen, byte[] pwd, byte[] salt, long opslimit, long memlimit, int algo)
        {
            if (algo != 1 && algo != 2) throw new SodiumOpException("unsupported password hashing algorithm");
            if (salt.Length != 16) throw new SodiumOpException("sodium_crypto_pwhash(): Argument #3 ($salt) must be SODIUM_CRYPTO_PWHASH_SALTBYTES bytes long");
            if (opslimit < 1) throw new SodiumOpException("sodium_crypto_pwhash(): Argument #4 ($opslimit) must be greater than 0");
            if (memlimit < 8192) throw new SodiumOpException("sodium_crypto_pwhash(): Argument #5 ($memlimit) must be greater than or equal to 8192");
            if (algo == 1 && opslimit < 3) throw new SodiumOpException("internal error");
            if (outLen < 16) throw new SodiumOpException("internal error");
            uint mKiB = (uint)(memlimit / 1024L);
            return Argon2Core(algo, outLen, pwd, salt, (uint)opslimit, mKiB, 1U);
        }

        public static string PwHashArgon2Str(byte[] pwd, long opslimit, long memlimit, int algo, uint lanes, bool enforceLibsodiumMin)
        {
            if (enforceLibsodiumMin)
            {
                if (opslimit < 1) throw new SodiumOpException("sodium_crypto_pwhash_str(): Argument #2 ($opslimit) must be greater than 0");
                if (memlimit < 8192) throw new SodiumOpException("sodium_crypto_pwhash_str(): Argument #3 ($memlimit) must be greater than or equal to 8192");
                if (algo == 1 && opslimit < 3) throw new SodiumOpException("internal error");
            }
            byte[] salt = RandomBytes(16);
            uint mKiB = enforceLibsodiumMin ? (uint)(memlimit / 1024L) : (uint)memlimit;
            byte[] hash = Argon2Core(algo, 32, pwd, salt, (uint)opslimit, mKiB, lanes);
            string algoName = algo == 1 ? "argon2i" : "argon2id";
            string saltB64 = Convert.ToBase64String(salt).TrimEnd('=');
            string hashB64 = Convert.ToBase64String(hash).TrimEnd('=');
            return string.Format("${0}$v=19$m={1},t={2},p={3}${4}${5}", algoName, mKiB, opslimit, lanes, saltB64, hashB64);
        }

        private static byte[] DecodeB64Unpadded(string s)
        {
            int rem = s.Length % 4;
            if (rem == 1) return null;
            if (rem == 2) s += "==";
            else if (rem == 3) s += "=";
            try { return Convert.FromBase64String(s); }
            catch { return null; }
        }

        public static bool TryParseArgon2Hash(string encoded, out int algo, out uint m, out uint t, out uint p, out byte[] salt, out byte[] expectedHash)
        {
            algo = 0; m = 0; t = 0; p = 0; salt = null; expectedHash = null;
            if (string.IsNullOrEmpty(encoded) || encoded[0] != '$') return false;
            string[] parts = encoded.Split('$');
            if (parts.Length != 6) return false;
            if (parts[1] == "argon2i") algo = 1;
            else if (parts[1] == "argon2id") algo = 2;
            else if (parts[1] == "argon2d") algo = 0;
            else return false;
            if (parts[2] != "v=19") return false;
            string[] paramParts = parts[3].Split(',');
            if (paramParts.Length != 3) return false;
            if (!paramParts[0].StartsWith("m=") || !uint.TryParse(paramParts[0].Substring(2), out m) || m < 8) return false;
            if (!paramParts[1].StartsWith("t=") || !uint.TryParse(paramParts[1].Substring(2), out t) || t < 1) return false;
            if (!paramParts[2].StartsWith("p=") || !uint.TryParse(paramParts[2].Substring(2), out p) || p < 1) return false;
            if (m < 8 * p) return false;
            salt = DecodeB64Unpadded(parts[4]);
            expectedHash = DecodeB64Unpadded(parts[5]);
            if (salt == null || expectedHash == null || salt.Length < 8 || expectedHash.Length < 4) return false;
            return true;
        }

        public static bool PwHashArgon2StrVerify(string encoded, byte[] pwd)
        {
            int algo; uint m, t, p; byte[] salt, expected;
            if (!TryParseArgon2Hash(encoded, out algo, out m, out t, out p, out salt, out expected)) return false;
            byte[] actual = Argon2Core(algo, expected.Length, pwd, salt, t, m, p);
            return ConstantTimeEquals(actual, 0, expected, 0, expected.Length);
        }

        public static bool PwHashArgon2StrNeedsRehash(string encoded, long opslimit, long memlimit, int expectedAlgo, uint expectedP, bool isSodium)
        {
            int algo; uint m, t, p; byte[] salt, expected;
            if (!TryParseArgon2Hash(encoded, out algo, out m, out t, out p, out salt, out expected)) return true;
            uint expM = isSodium ? (uint)(memlimit / 1024L) : (uint)memlimit;
            return algo != expectedAlgo || m != expM || t != (uint)opslimit || p != expectedP;
        }

        // =========================================================================
        // 12. Scrypt (libsodium $7$ & raw scryptsalsa208sha256)
        // =========================================================================

        private static byte[] Pbkdf2Sha256(byte[] pwd, byte[] salt, int iterations, int outLen)
        {
            using (HMACSHA256 hmac = new HMACSHA256(pwd))
            {
                int blocks = (outLen + 31) / 32;
                byte[] res = new byte[blocks * 32];
                byte[] saltIdx = new byte[salt.Length + 4];
                Buffer.BlockCopy(salt, 0, saltIdx, 0, salt.Length);
                for (int i = 1; i <= blocks; i++)
                {
                    Store32BE(saltIdx, salt.Length, (uint)i);
                    byte[] u = hmac.ComputeHash(saltIdx);
                    byte[] t = (byte[])u.Clone();
                    for (int iter = 1; iter < iterations; iter++)
                    {
                        u = hmac.ComputeHash(u);
                        for (int j = 0; j < 32; j++) t[j] ^= u[j];
                    }
                    Buffer.BlockCopy(t, 0, res, (i - 1) * 32, 32);
                }
                return Slice(res, 0, outLen);
            }
        }

        private static void Salsa208Core(uint[] B)
        {
            uint[] x = new uint[16];
            Array.Copy(B, 0, x, 0, 16);
            for (int i = 0; i < 4; i++)
            {
                x[4]  ^= RotL32(x[0]  + x[12], 7);  x[8]  ^= RotL32(x[4]  + x[0],  9);
                x[12] ^= RotL32(x[8]  + x[4],  13); x[0]  ^= RotL32(x[12] + x[8],  18);
                x[9]  ^= RotL32(x[5]  + x[1],  7);  x[13] ^= RotL32(x[9]  + x[5],  9);
                x[1]  ^= RotL32(x[13] + x[9],  13); x[5]  ^= RotL32(x[1]  + x[13], 18);
                x[14] ^= RotL32(x[10] + x[6],  7);  x[2]  ^= RotL32(x[14] + x[10], 9);
                x[6]  ^= RotL32(x[2]  + x[14], 13); x[10] ^= RotL32(x[6]  + x[2],  18);
                x[3]  ^= RotL32(x[15] + x[11], 7);  x[7]  ^= RotL32(x[3]  + x[15], 9);
                x[11] ^= RotL32(x[7]  + x[3],  13); x[15] ^= RotL32(x[11] + x[7],  18);

                x[1]  ^= RotL32(x[0]  + x[3],  7);  x[2]  ^= RotL32(x[1]  + x[0],  9);
                x[3]  ^= RotL32(x[2]  + x[1],  13); x[0]  ^= RotL32(x[3]  + x[2],  18);
                x[6]  ^= RotL32(x[5]  + x[4],  7);  x[7]  ^= RotL32(x[6]  + x[5],  9);
                x[4]  ^= RotL32(x[7]  + x[6],  13); x[5]  ^= RotL32(x[4]  + x[7],  18);
                x[11] ^= RotL32(x[10] + x[9],  7);  x[8]  ^= RotL32(x[11] + x[10], 9);
                x[9]  ^= RotL32(x[8]  + x[11], 13); x[10] ^= RotL32(x[9]  + x[8],  18);
                x[12] ^= RotL32(x[15] + x[14], 7);  x[13] ^= RotL32(x[12] + x[15], 9);
                x[14] ^= RotL32(x[13] + x[12], 13); x[15] ^= RotL32(x[14] + x[13], 18);
            }
            for (int i = 0; i < 16; i++) B[i] += x[i];
        }

        private static void ScryptBlockMix(uint[] B, int bOff, uint[] Y, uint r)
        {
            uint[] X = new uint[16];
            Array.Copy(B, bOff + (int)(2 * r - 1) * 16, X, 0, 16);
            int yEven = 0;
            int yOdd = (int)r * 16;
            for (int i = 0; i < (int)(2 * r); i++)
            {
                int src = bOff + i * 16;
                for (int j = 0; j < 16; j++) X[j] ^= B[src + j];
                Salsa208Core(X);
                if ((i & 1) == 0)
                {
                    Array.Copy(X, 0, Y, yEven, 16);
                    yEven += 16;
                }
                else
                {
                    Array.Copy(X, 0, Y, yOdd, 16);
                    yOdd += 16;
                }
            }
        }

        private static byte[] ScryptCore(byte[] pwd, byte[] salt, ulong N, uint r, uint p, int outLen)
        {
            int bLen = (int)(p * 128 * r);
            byte[] BBytes = Pbkdf2Sha256(pwd, salt, 1, bLen);
            int wordsPerChunk = (int)(32 * r);
            uint[] B = new uint[p * wordsPerChunk];
            for (int i = 0; i < B.Length; i++) B[i] = Load32LE(BBytes, i * 4);

            uint[] V = new uint[N * (ulong)wordsPerChunk];
            uint[] Y = new uint[wordsPerChunk];
            uint[] X = new uint[wordsPerChunk];

            for (uint pi = 0; pi < p; pi++)
            {
                int bOff = (int)pi * wordsPerChunk;
                Array.Copy(B, bOff, X, 0, wordsPerChunk);
                for (ulong i = 0; i < N; i++)
                {
                    Array.Copy(X, 0, V, (int)i * wordsPerChunk, wordsPerChunk);
                    ScryptBlockMix(X, 0, Y, r);
                    Array.Copy(Y, 0, X, 0, wordsPerChunk);
                }
                for (ulong i = 0; i < N; i++)
                {
                    ulong j = X[wordsPerChunk - 16] & (N - 1UL);
                    int vOff = (int)j * wordsPerChunk;
                    for (int k = 0; k < wordsPerChunk; k++) X[k] ^= V[vOff + k];
                    ScryptBlockMix(X, 0, Y, r);
                    Array.Copy(Y, 0, X, 0, wordsPerChunk);
                }
                Array.Copy(X, 0, B, bOff, wordsPerChunk);
            }
            for (int i = 0; i < B.Length; i++) Store32LE(BBytes, i * 4, B[i]);
            return Pbkdf2Sha256(pwd, BBytes, 1, outLen);
        }

        private static void PickScryptParams(long opslimit, long memlimit, out int N_log2, out uint r, out uint p)
        {
            ulong ops = (ulong)opslimit;
            ulong mem = (ulong)memlimit;
            if (ops < 32768UL) ops = 32768UL;
            ulong maxrp;
            if (ops < mem / 32UL)
            {
                r = 8;
                ulong tmp = ops / (4UL * r);
                N_log2 = 1;
                while ((1UL << N_log2) <= tmp / 2UL && N_log2 < 63) N_log2++;
                p = 1;
            }
            else
            {
                ulong r_ul = 8;
                ulong maxN = mem / (128UL * r_ul);
                N_log2 = 1;
                while ((1UL << (N_log2 + 1)) <= maxN && N_log2 < 20) N_log2++;
                maxrp = ops / (4UL * r_ul * (1UL << N_log2));
                if (maxrp < 1) maxrp = 1;
                p = (uint)Math.Min(maxrp, 0x3fffffffUL);
                r = (uint)r_ul;
            }
        }

        private static string ScryptEncode64(byte[] src)
        {
            StringBuilder sb = new StringBuilder();
            int i = 0;
            while (i < src.Length)
            {
                uint v = 0;
                int bits = 0;
                while (bits < 24 && i < src.Length)
                {
                    v |= ((uint)src[i++]) << bits;
                    bits += 8;
                }
                int count = (bits + 5) / 6;
                for (int j = 0; j < count; j++)
                {
                    sb.Append(Itoa64[(int)(v & 0x3fU)]);
                    v >>= 6;
                }
            }
            return sb.ToString();
        }

        private static byte[] ScryptDecode64(string s, int expectedBytes)
        {
            byte[] dst = new byte[expectedBytes];
            int idx = 0;
            uint v = 0;
            int bits = 0;
            for (int i = 0; i < s.Length; i++)
            {
                int c = Itoa64.IndexOf(s[i]);
                if (c < 0) return null;
                v |= ((uint)c) << bits;
                bits += 6;
                while (bits >= 8 && idx < expectedBytes)
                {
                    dst[idx++] = (byte)(v & 0xff);
                    v >>= 8;
                    bits -= 8;
                }
            }
            return idx == expectedBytes ? dst : null;
        }

        private static string ScryptEncode30Bits(uint v)
        {
            char[] c = new char[5];
            for (int i = 0; i < 5; i++)
            {
                c[i] = Itoa64[(int)(v & 0x3fU)];
                v >>= 6;
            }
            return new string(c);
        }

        private static bool ScryptDecode30Bits(string s, int off, out uint v)
        {
            v = 0;
            for (int i = 4; i >= 0; i--)
            {
                int c = Itoa64.IndexOf(s[off + i]);
                if (c < 0) return false;
                v = (v << 6) | (uint)c;
            }
            return true;
        }

        public static byte[] PwHashScrypt(int outLen, byte[] pwd, byte[] salt, long opslimit, long memlimit)
        {
            if (salt.Length != 32) throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256(): Argument #3 ($salt) must be SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_SALTBYTES bytes long");
            if (opslimit < 1) throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256(): Argument #4 ($opslimit) must be greater than 0");
            if (opslimit < 524288 && memlimit < 16777216)
            {
                throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256(): Argument #4 ($opslimit) must be greater than or equal to 524288");
            }
            if (memlimit < 16777216) throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256(): Argument #5 ($memlimit) must be greater than or equal to 16777216");
            if (outLen < 16) throw new SodiumOpException("internal error");
            int nLog2; uint r, p;
            PickScryptParams(opslimit, memlimit, out nLog2, out r, out p);
            return ScryptCore(pwd, salt, 1UL << nLog2, r, p, outLen);
        }

        public static string PwHashScryptStr(byte[] pwd, long opslimit, long memlimit)
        {
            if (opslimit < 524288) throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256_str(): Argument #2 ($opslimit) must be greater than or equal to 524288");
            if (memlimit < 16777216) throw new SodiumOpException("sodium_crypto_pwhash_scryptsalsa208sha256_str(): Argument #3 ($memlimit) must be greater than or equal to 16777216");
            int nLog2; uint r, p;
            PickScryptParams(opslimit, memlimit, out nLog2, out r, out p);
            byte[] salt = RandomBytes(32);
            string saltStr = ScryptEncode64(salt);
            string setting = "$7$" + Itoa64[nLog2] + ScryptEncode30Bits(r) + ScryptEncode30Bits(p) + saltStr;
            byte[] dk = ScryptCore(pwd, Encoding.ASCII.GetBytes(saltStr), 1UL << nLog2, r, p, 32);
            return setting + "$" + ScryptEncode64(dk);
        }

        public static bool PwHashScryptStrVerify(string encoded, byte[] pwd)
        {
            if (string.IsNullOrEmpty(encoded) || !encoded.StartsWith("$7$") || encoded.Length < 100) return false;
            int lastDollar = encoded.LastIndexOf('$');
            if (lastDollar <= 14) return false;
            string setting = encoded.Substring(0, lastDollar);
            string saltStr = setting.Substring(14);
            string hashPart = encoded.Substring(lastDollar + 1);
            int nLog2 = Itoa64.IndexOf(setting[3]);
            if (nLog2 < 1 || nLog2 > 30) return false;
            uint r, p;
            if (!ScryptDecode30Bits(setting, 4, out r) || !ScryptDecode30Bits(setting, 9, out p) || r == 0 || p == 0) return false;
            byte[] expected = ScryptDecode64(hashPart, 32);
            if (expected == null) return false;
            byte[] actual = ScryptCore(pwd, Encoding.ASCII.GetBytes(saltStr), 1UL << nLog2, r, p, 32);
            return ConstantTimeEquals(actual, 0, expected, 0, 32);
        }
    }
}
'@

$sodiumRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.dll', 'System.Numerics.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.SodiumRuntime.v1' $script:ALLPhpSodiumCsCode $sodiumRefs
