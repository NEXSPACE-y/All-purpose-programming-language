# Phase 3 Batch 3-16b: ext/zip C# 5.0 runtime core
# Compatible with both Windows PowerShell 5.1 (.NET Framework 4.8) and pwsh 7.7 (.NET 8).

$script:ALLPhpZipCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;

namespace AllPhp.ZipRuntime
{
    public static class ZipConstants
    {
        public const int CREATE = 1;
        public const int EXCL = 2;
        public const int CHECKCONS = 4;
        public const int OVERWRITE = 8;
        public const int RDONLY = 16;

        public const int FL_NOCASE = 1;
        public const int FL_NODIR = 2;
        public const int FL_COMPRESSED = 4;
        public const int FL_UNCHANGED = 8;
        public const int FL_RECOMPRESS = 16;
        public const int FL_ENCRYPTED = 32;
        public const int FL_ENC_GUESS = 0;
        public const int FL_ENC_RAW = 64;
        public const int FL_ENC_STRICT = 128;
        public const int FL_LOCAL = 256;
        public const int FL_CENTRAL = 512;
        public const int FL_ENC_UTF_8 = 2048;
        public const int FL_ENC_CP437 = 4096;
        public const int FL_OVERWRITE = 8192;
        public const int FL_OPEN_FILE_NOW = 1073741824;

        public const long LENGTH_TO_END = 0;
        public const long LENGTH_UNCHECKED = -2;

        public const int AFL_RDONLY = 2;
        public const int AFL_IS_TORRENTZIP = 4;
        public const int AFL_WANT_TORRENTZIP = 8;
        public const int AFL_CREATE_OR_KEEP_FILE_FOR_EMPTY_ARCHIVE = 16;

        public const int CM_DEFAULT = -1;
        public const int CM_STORE = 0;
        public const int CM_SHRINK = 1;
        public const int CM_REDUCE_1 = 2;
        public const int CM_REDUCE_2 = 3;
        public const int CM_REDUCE_3 = 4;
        public const int CM_REDUCE_4 = 5;
        public const int CM_IMPLODE = 6;
        public const int CM_PKWARE_IMPLODE = 10;
        public const int CM_DEFLATE = 8;
        public const int CM_DEFLATE64 = 9;
        public const int CM_BZIP2 = 12;
        public const int CM_LZMA = 14;
        public const int CM_TERSE = 18;
        public const int CM_LZ77 = 19;
        public const int CM_LZMA2 = 33;
        public const int CM_ZSTD = 93;
        public const int CM_XZ = 95;
        public const int CM_JPEG = 96;
        public const int CM_WAVPACK = 97;
        public const int CM_PPMD = 98;

        public const int EM_NONE = 0;
        public const int EM_TRAD_PKWARE = 1;
        public const int EM_AES_128 = 257;
        public const int EM_AES_192 = 258;
        public const int EM_AES_256 = 259;
        public const int EM_UNKNOWN = 65535;

        public const int OPSYS_DOS = 0;
        public const int OPSYS_AMIGA = 1;
        public const int OPSYS_OPENVMS = 2;
        public const int OPSYS_UNIX = 3;
        public const int OPSYS_VM_CMS = 4;
        public const int OPSYS_ATARI_ST = 5;
        public const int OPSYS_OS_2 = 6;
        public const int OPSYS_MACINTOSH = 7;
        public const int OPSYS_Z_SYSTEM = 8;
        public const int OPSYS_CPM = 9;
        public const int OPSYS_WINDOWS_NTFS = 10;
        public const int OPSYS_MVS = 11;
        public const int OPSYS_VSE = 12;
        public const int OPSYS_ACORN_RISC = 13;
        public const int OPSYS_VFAT = 14;
        public const int OPSYS_ALTERNATE_MVS = 15;
        public const int OPSYS_BEOS = 16;
        public const int OPSYS_TANDEM = 17;
        public const int OPSYS_OS_400 = 18;
        public const int OPSYS_OS_X = 19;
        public const int OPSYS_DEFAULT = 3;

        public const int ER_OK = 0;
        public const int ER_MULTIDISK = 1;
        public const int ER_RENAME = 2;
        public const int ER_CLOSE = 3;
        public const int ER_SEEK = 4;
        public const int ER_READ = 5;
        public const int ER_WRITE = 6;
        public const int ER_CRC = 7;
        public const int ER_ZIPCLOSED = 8;
        public const int ER_NOENT = 9;
        public const int ER_EXISTS = 10;
        public const int ER_OPEN = 11;
        public const int ER_TMPOPEN = 12;
        public const int ER_ZLIB = 13;
        public const int ER_MEMORY = 14;
        public const int ER_CHANGED = 15;
        public const int ER_COMPNOTSUPP = 16;
        public const int ER_EOF = 17;
        public const int ER_INVAL = 18;
        public const int ER_NOZIP = 19;
        public const int ER_INTERNAL = 20;
        public const int ER_INCONS = 21;
        public const int ER_REMOVE = 22;
        public const int ER_DELETED = 23;
        public const int ER_ENCRNOTSUPP = 24;
        public const int ER_RDONLY = 25;
        public const int ER_NOPASSWD = 26;
        public const int ER_WRONGPASSWD = 27;
        public const int ER_OPNOTSUPP = 28;
        public const int ER_INUSE = 29;
        public const int ER_TELL = 30;
        public const int ER_COMPRESSED_DATA = 31;
        public const int ER_CANCELLED = 32;
        public const int ER_DATA_LENGTH = 33;
        public const int ER_NOT_ALLOWED = 34;

        public const string LIBZIP_VERSION = "1.11.2";

        public static string GetErrorString(int er)
        {
            switch (er)
            {
                case ER_OK: return "No error";
                case ER_MULTIDISK: return "Multi-disk zip archives not supported";
                case ER_RENAME: return "Renaming temporary file failed";
                case ER_CLOSE: return "Closing zip archive failed";
                case ER_SEEK: return "Seek error";
                case ER_READ: return "Read error";
                case ER_WRITE: return "Write error";
                case ER_CRC: return "CRC error";
                case ER_ZIPCLOSED: return "Containing zip archive was closed";
                case ER_NOENT: return "No such file";
                case ER_EXISTS: return "File already exists";
                case ER_OPEN: return "Can't open file";
                case ER_TMPOPEN: return "Failure to create temporary file";
                case ER_ZLIB: return "Zlib error";
                case ER_MEMORY: return "Malloc failure";
                case ER_CHANGED: return "Entry has been changed";
                case ER_COMPNOTSUPP: return "Compression method not supported";
                case ER_EOF: return "Premature end of file";
                case ER_INVAL: return "Invalid argument";
                case ER_NOZIP: return "Not a zip archive";
                case ER_INTERNAL: return "Internal error";
                case ER_INCONS: return "Zip archive inconsistent";
                case ER_REMOVE: return "Can't remove file";
                case ER_DELETED: return "Entry has been deleted";
                case ER_ENCRNOTSUPP: return "Encryption method not supported";
                case ER_RDONLY: return "Read-only archive";
                case ER_NOPASSWD: return "No password set";
                case ER_WRONGPASSWD: return "Wrong password";
                case ER_OPNOTSUPP: return "Operation not supported";
                case ER_INUSE: return "Resource still in use";
                case ER_TELL: return "Tell error";
                case ER_COMPRESSED_DATA: return "Compressed data invalid";
                case ER_CANCELLED: return "Operation cancelled";
                case ER_DATA_LENGTH: return "Unexpected length of data";
                case ER_NOT_ALLOWED: return "Not allowed in torrentzip";
                default: return "Unknown error " + er;
            }
        }
    }

    internal static class ZipCrc32
    {
        private static readonly uint[] Table = Build();

        private static uint[] Build()
        {
            uint[] t = new uint[256];
            for (int i = 0; i < 256; i++)
            {
                uint c = (uint)i;
                for (int k = 0; k < 8; k++)
                {
                    c = ((c & 1U) != 0) ? (0xEDB88320U ^ (c >> 1)) : (c >> 1);
                }
                t[i] = c;
            }
            return t;
        }

        public static uint Compute(byte[] data, int off, int len)
        {
            uint crc = 0xFFFFFFFFU;
            if (data != null)
            {
                int end = off + len;
                for (int i = off; i < end; i++)
                {
                    crc = (crc >> 8) ^ Table[(crc ^ data[i]) & 0xFFU];
                }
            }
            return crc ^ 0xFFFFFFFFU;
        }

        public static uint Step(uint crc, byte b)
        {
            return (crc >> 8) ^ Table[(crc ^ b) & 0xFFU];
        }
    }

    internal static class ZipCrypto
    {
        private static byte[] DerivePbkdf2Sha1(byte[] password, byte[] salt, int iterations, int cb)
        {
            byte[] pwd = password ?? new byte[0];
            byte[] slt = salt ?? new byte[0];
            byte[] result = new byte[cb];
            int offset = 0;
            uint blockIndex = 1;
            using (HMACSHA1 hmac = new HMACSHA1(pwd))
            {
                byte[] input = new byte[slt.Length + 4];
                if (slt.Length > 0) Buffer.BlockCopy(slt, 0, input, 0, slt.Length);
                while (offset < cb)
                {
                    input[slt.Length] = (byte)(blockIndex >> 24);
                    input[slt.Length + 1] = (byte)(blockIndex >> 16);
                    input[slt.Length + 2] = (byte)(blockIndex >> 8);
                    input[slt.Length + 3] = (byte)blockIndex;
                    byte[] u = hmac.ComputeHash(input);
                    byte[] t = new byte[u.Length];
                    Buffer.BlockCopy(u, 0, t, 0, u.Length);
                    for (int iter = 2; iter <= iterations; iter++)
                    {
                        u = hmac.ComputeHash(u);
                        for (int j = 0; j < t.Length; j++) t[j] ^= u[j];
                    }
                    int take = Math.Min(t.Length, cb - offset);
                    Buffer.BlockCopy(t, 0, result, offset, take);
                    offset += take;
                    blockIndex++;
                }
            }
            return result;
        }

        public static byte[] DecryptWinZipAes(byte[] payload, byte[] passwordBytes, int aesMethod, out int errorCode)
        {
            errorCode = ZipConstants.ER_OK;
            int keyBytesLen = (aesMethod == ZipConstants.EM_AES_128) ? 16 : ((aesMethod == ZipConstants.EM_AES_192) ? 24 : 32);
            int saltLen = keyBytesLen / 2;
            if (payload == null || payload.Length < saltLen + 2 + 10)
            {
                errorCode = ZipConstants.ER_COMPRESSED_DATA;
                return null;
            }
            if (passwordBytes == null)
            {
                errorCode = ZipConstants.ER_NOPASSWD;
                return null;
            }
            byte[] salt = new byte[saltLen];
            Buffer.BlockCopy(payload, 0, salt, 0, saltLen);
            byte pv0 = payload[saltLen];
            byte pv1 = payload[saltLen + 1];
            int encLen = payload.Length - saltLen - 2 - 10;
            int macOff = saltLen + 2 + encLen;

            byte[] derived = DerivePbkdf2Sha1(passwordBytes, salt, 1000, keyBytesLen * 2 + 2);
            byte[] encKey = new byte[keyBytesLen];
            byte[] macKey = new byte[keyBytesLen];
            Buffer.BlockCopy(derived, 0, encKey, 0, keyBytesLen);
            Buffer.BlockCopy(derived, keyBytesLen, macKey, 0, keyBytesLen);
            if (derived[keyBytesLen * 2] != pv0 || derived[keyBytesLen * 2 + 1] != pv1)
            {
                errorCode = ZipConstants.ER_WRONGPASSWD;
                return null;
            }

            using (HMACSHA1 hmac = new HMACSHA1(macKey))
            {
                byte[] tag = hmac.ComputeHash(payload, saltLen + 2, encLen);
                for (int i = 0; i < 10; i++)
                {
                    if (tag[i] != payload[macOff + i])
                    {
                        errorCode = ZipConstants.ER_WRONGPASSWD;
                        return null;
                    }
                }
            }

            byte[] plain = new byte[encLen];
            AesCtrTransform(encKey, payload, saltLen + 2, plain, 0, encLen);
            return plain;
        }

        public static byte[] EncryptWinZipAes(byte[] plain, byte[] passwordBytes, int aesMethod)
        {
            int keyBytesLen = (aesMethod == ZipConstants.EM_AES_128) ? 16 : ((aesMethod == ZipConstants.EM_AES_192) ? 24 : 32);
            int saltLen = keyBytesLen / 2;
            byte[] salt = new byte[saltLen];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(salt);
            }
            byte[] derived = DerivePbkdf2Sha1(passwordBytes ?? new byte[0], salt, 1000, keyBytesLen * 2 + 2);
            byte[] encKey = new byte[keyBytesLen];
            byte[] macKey = new byte[keyBytesLen];
            Buffer.BlockCopy(derived, 0, encKey, 0, keyBytesLen);
            Buffer.BlockCopy(derived, keyBytesLen, macKey, 0, keyBytesLen);

            int pLen = (plain != null) ? plain.Length : 0;
            byte[] outBuf = new byte[saltLen + 2 + pLen + 10];
            Buffer.BlockCopy(salt, 0, outBuf, 0, saltLen);
            outBuf[saltLen] = derived[keyBytesLen * 2];
            outBuf[saltLen + 1] = derived[keyBytesLen * 2 + 1];
            if (pLen > 0)
            {
                AesCtrTransform(encKey, plain, 0, outBuf, saltLen + 2, pLen);
            }
            using (HMACSHA1 hmac = new HMACSHA1(macKey))
            {
                byte[] tag = hmac.ComputeHash(outBuf, saltLen + 2, pLen);
                Buffer.BlockCopy(tag, 0, outBuf, saltLen + 2 + pLen, 10);
            }
            return outBuf;
        }

        private static void AesCtrTransform(byte[] key, byte[] src, int srcOff, byte[] dst, int dstOff, int len)
        {
            using (Aes aes = Aes.Create())
            {
                aes.Mode = CipherMode.ECB;
                aes.Padding = PaddingMode.None;
                aes.Key = key;
                using (ICryptoTransform enc = aes.CreateEncryptor())
                {
                    byte[] counter = new byte[16];
                    byte[] keystream = new byte[16];
                    counter[0] = 1;
                    int pos = 0;
                    while (pos < len)
                    {
                        enc.TransformBlock(counter, 0, 16, keystream, 0);
                        int blockLen = Math.Min(16, len - pos);
                        for (int i = 0; i < blockLen; i++)
                        {
                            dst[dstOff + pos + i] = (byte)(src[srcOff + pos + i] ^ keystream[i]);
                        }
                        pos += blockLen;
                        for (int c = 0; c < 16; c++)
                        {
                            if (++counter[c] != 0) break;
                        }
                    }
                }
            }
        }

        public static byte[] DecryptPkware(byte[] payload, byte[] passwordBytes, uint crc32, ushort dosTime, out int errorCode)
        {
            errorCode = ZipConstants.ER_OK;
            if (payload == null || payload.Length < 12)
            {
                errorCode = ZipConstants.ER_COMPRESSED_DATA;
                return null;
            }
            if (passwordBytes == null)
            {
                errorCode = ZipConstants.ER_NOPASSWD;
                return null;
            }
            uint k0 = 0x12345678U, k1 = 0x23456789U, k2 = 0x34567890U;
            for (int i = 0; i < passwordBytes.Length; i++) UpdateKeys(ref k0, ref k1, ref k2, passwordBytes[i]);

            byte last = 0;
            for (int i = 0; i < 12; i++)
            {
                byte dec = (byte)(payload[i] ^ DecryptByte(k2));
                UpdateKeys(ref k0, ref k1, ref k2, dec);
                last = dec;
            }
            byte expectedCrc = (byte)((crc32 >> 24) & 0xFFU);
            byte expectedTime = (byte)((dosTime >> 8) & 0xFFU);
            if (last != expectedCrc && last != expectedTime)
            {
                errorCode = ZipConstants.ER_WRONGPASSWD;
                return null;
            }
            int len = payload.Length - 12;
            byte[] plain = new byte[len];
            for (int i = 0; i < len; i++)
            {
                byte dec = (byte)(payload[12 + i] ^ DecryptByte(k2));
                UpdateKeys(ref k0, ref k1, ref k2, dec);
                plain[i] = dec;
            }
            return plain;
        }

        public static byte[] EncryptPkware(byte[] plain, byte[] passwordBytes, uint crc32)
        {
            uint k0 = 0x12345678U, k1 = 0x23456789U, k2 = 0x34567890U;
            if (passwordBytes != null)
            {
                for (int i = 0; i < passwordBytes.Length; i++) UpdateKeys(ref k0, ref k1, ref k2, passwordBytes[i]);
            }
            byte[] hdr = new byte[12];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(hdr);
            }
            hdr[11] = (byte)((crc32 >> 24) & 0xFFU);
            int pLen = (plain != null) ? plain.Length : 0;
            byte[] outBuf = new byte[12 + pLen];
            for (int i = 0; i < 12; i++)
            {
                byte b = hdr[i];
                outBuf[i] = (byte)(b ^ DecryptByte(k2));
                UpdateKeys(ref k0, ref k1, ref k2, b);
            }
            for (int i = 0; i < pLen; i++)
            {
                byte b = plain[i];
                outBuf[12 + i] = (byte)(b ^ DecryptByte(k2));
                UpdateKeys(ref k0, ref k1, ref k2, b);
            }
            return outBuf;
        }

        private static byte DecryptByte(uint k2)
        {
            uint temp = (k2 & 0xFFFFU) | 2U;
            return (byte)(((temp * (temp ^ 1U)) >> 8) & 0xFFU);
        }

        private static void UpdateKeys(ref uint k0, ref uint k1, ref uint k2, byte c)
        {
            k0 = ZipCrc32.Step(k0, c);
            k1 = k1 + (k0 & 0xFFU);
            k1 = k1 * 134775813U + 1U;
            k2 = ZipCrc32.Step(k2, (byte)((k1 >> 24) & 0xFFU));
        }
    }

    public sealed class ZipEntrySnapshot
    {
        public string Name;
        public byte[] RawNameBytes;
        public byte[] CommentBytes;
        public long UncompressedSize;
        public long CompressedSize;
        public uint Crc;
        public int CompressionMethod;
        public int CompFlags;
        public int EncryptionMethod;
        public string Password;
        public long Mtime;
        public int OpSys;
        public uint ExternalAttributes;
        public ushort GeneralPurposeFlag;
        public long LocalHeaderOffset;
        public byte[] PreCompressedPayload;
        public byte[] StagedUncompressedData;
        public bool HasStagedUncompressed;
        public bool Dirty;
        public bool Deleted;
        public bool ForceRecompress;
        public int OriginalIndex = -1;
        public string SourceFilePath;
        public long SourceStart;
        public long SourceLength;
        public bool LazySourceFile;

        public ZipEntrySnapshot CloneSnapshot()
        {
            ZipEntrySnapshot c = new ZipEntrySnapshot();
            c.Name = this.Name;
            c.RawNameBytes = this.RawNameBytes != null ? (byte[])this.RawNameBytes.Clone() : null;
            c.CommentBytes = this.CommentBytes != null ? (byte[])this.CommentBytes.Clone() : null;
            c.UncompressedSize = this.UncompressedSize;
            c.CompressedSize = this.CompressedSize;
            c.Crc = this.Crc;
            c.CompressionMethod = this.CompressionMethod;
            c.CompFlags = this.CompFlags;
            c.EncryptionMethod = this.EncryptionMethod;
            c.Password = this.Password;
            c.Mtime = this.Mtime;
            c.OpSys = this.OpSys;
            c.ExternalAttributes = this.ExternalAttributes;
            c.GeneralPurposeFlag = this.GeneralPurposeFlag;
            c.LocalHeaderOffset = this.LocalHeaderOffset;
            c.PreCompressedPayload = this.PreCompressedPayload;
            c.StagedUncompressedData = this.StagedUncompressedData;
            c.HasStagedUncompressed = this.HasStagedUncompressed;
            c.Dirty = this.Dirty;
            c.Deleted = this.Deleted;
            c.ForceRecompress = this.ForceRecompress;
            c.OriginalIndex = this.OriginalIndex;
            c.SourceFilePath = this.SourceFilePath;
            c.SourceStart = this.SourceStart;
            c.SourceLength = this.SourceLength;
            c.LazySourceFile = this.LazySourceFile;
            return c;
        }
    }

    public sealed class ZipStatInfo
    {
        public string Name;
        public int Index;
        public uint Crc;
        public long Size;
        public long Mtime;
        public long CompSize;
        public int CompMethod;
        public int EncryptionMethod;
        public int Flags;
    }

    public sealed class PhpZipEntryStream
    {
        private readonly byte[] _data;
        private PhpZipArchive _owner;
        private readonly int _ownerGen;
        public long Pos;
        public bool IsEof;
        public bool IsClosed;
        public bool IsSeekable;
        public string LastError;
        public string ArchivePath;
        public string EntryName;
        public int OpenErrno;

        public PhpZipEntryStream(byte[] data, string archivePath, string entryName, PhpZipArchive owner, int ownerGen, bool isSeekable)
        {
            _data = data ?? new byte[0];
            _owner = owner;
            _ownerGen = ownerGen;
            this.Pos = 0;
            this.IsEof = (_data.Length == 0);
            this.IsClosed = false;
            this.IsSeekable = isSeekable;
            this.LastError = null;
            this.ArchivePath = archivePath ?? "";
            this.EntryName = entryName ?? "";
        }

        public void DetachOwner()
        {
            _owner = null;
        }

        private bool CheckInvalidOwner()
        {
            if (_owner != null && _owner.OpenGeneration != _ownerGen)
            {
                this.LastError = "Zip archive closed";
                this.IsEof = true;
                return true;
            }
            return false;
        }

        public byte[] Read(int length)
        {
            if (this.IsClosed || CheckInvalidOwner()) return null;
            if (length <= 0) return new byte[0];
            if (this.Pos >= _data.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)Math.Min((long)length, (long)(_data.Length - this.Pos));
            byte[] outB = new byte[avail];
            Buffer.BlockCopy(_data, (int)this.Pos, outB, 0, avail);
            this.Pos += avail;
            if (this.Pos >= _data.Length) this.IsEof = true;
            return outB;
        }

        public byte[] ReadLine(int length, bool hasLimit)
        {
            if (this.IsClosed || CheckInvalidOwner() || this.Pos >= _data.Length)
            {
                this.IsEof = true;
                return null;
            }
            int start = (int)this.Pos;
            int maxEnd = _data.Length;
            if (hasLimit && length > 1)
            {
                int lim = start + (length - 1);
                if (lim < maxEnd) maxEnd = lim;
            }
            int end = start;
            while (end < maxEnd)
            {
                if (_data[end] == (byte)'\n')
                {
                    end++;
                    break;
                }
                end++;
            }
            int take = end - start;
            byte[] outB = new byte[take];
            if (take > 0) Buffer.BlockCopy(_data, start, outB, 0, take);
            this.Pos = end;
            if (this.Pos >= _data.Length) this.IsEof = true;
            return outB;
        }

        public byte[] ReadToEnd()
        {
            if (this.IsClosed)
            {
                this.IsEof = true;
                return new byte[0];
            }
            if (CheckInvalidOwner()) return null;
            if (this.Pos >= _data.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)(_data.Length - this.Pos);
            byte[] outB = new byte[avail];
            Buffer.BlockCopy(_data, (int)this.Pos, outB, 0, avail);
            this.Pos = _data.Length;
            this.IsEof = true;
            return outB;
        }

        public int Seek(long offset, int whence)
        {
            if (this.IsClosed) return -1;
            long target;
            if (whence == 0) target = offset;
            else if (whence == 1) target = this.Pos + offset;
            else target = _data.Length + offset;
            if (target < 0) return -1;
            this.Pos = target;
            this.IsEof = (this.Pos >= _data.Length);
            return 0;
        }

        public bool Rewind()
        {
            return Seek(0, 0) == 0;
        }

        public bool Close()
        {
            if (this.IsClosed) return false;
            this.IsClosed = true;
            return true;
        }
    }

    public sealed class PhpZipArchive
    {
        public static Func<byte[], int, int, byte[]> Bzip2CompressHook;
        public static Func<byte[], byte[]> Bzip2DecompressHook;

        public string Filename = "";
        public int Status = ZipConstants.ER_OK;
        public int StatusSys = 0;
        public int LastId = -1;
        public bool IsOpen = false;
        public bool ReadOnly = false;
        public int OpenGeneration = 0;
        public string LastErrorEntryName = "";

        private byte[] _origFileBytes;
        private List<ZipEntrySnapshot> _entries = new List<ZipEntrySnapshot>();
        private List<ZipEntrySnapshot> _origEntries = new List<ZipEntrySnapshot>();
        private byte[] _archiveComment = new byte[0];
        private byte[] _origArchiveComment = new byte[0];
        private int _archiveFlags = 0;
        private string _defaultPassword = null;
        private int _openFlags = 0;
        private int _activeStreams = 0;

        public int NumFiles { get { return this.IsOpen ? CountActiveEntries() : 0; } }
        public string ArchiveCommentText { get { return DecodeName(_archiveComment, false); } }

        private int CountActiveEntries()
        {
            int c = 0;
            for (int i = 0; i < _entries.Count; i++)
            {
                if (!_entries[i].Deleted) c++;
            }
            return c;
        }

        public static bool IsCompressionSupported(int method, bool enc)
        {
            if (method == ZipConstants.CM_DEFAULT || method == ZipConstants.CM_STORE || method == ZipConstants.CM_DEFLATE) return true;
            if (method == ZipConstants.CM_BZIP2 && Bzip2CompressHook != null) return true;
            return false;
        }

        public static bool IsEncryptionSupported(int method, bool enc)
        {
            return method == ZipConstants.EM_NONE ||
                   method == ZipConstants.EM_TRAD_PKWARE ||
                   method == ZipConstants.EM_AES_128 ||
                   method == ZipConstants.EM_AES_192 ||
                   method == ZipConstants.EM_AES_256;
        }

        private void ClearState()
        {
            this.OpenGeneration++;
            this.IsOpen = false;
            this.ReadOnly = false;
            this.Filename = "";
            this.LastId = -1;
            this.LastErrorEntryName = "";
            _origFileBytes = null;
            _entries.Clear();
            _origEntries.Clear();
            _archiveComment = new byte[0];
            _origArchiveComment = new byte[0];
            _archiveFlags = 0;
            _defaultPassword = null;
        }

        public int Open(string fullPath, int flags)
        {
            if (this.IsOpen) Close(null, null);
            ClearState();
            this.Status = ZipConstants.ER_OK;
            this.StatusSys = 0;
            _openFlags = flags;

            if ((flags & ZipConstants.RDONLY) != 0 && ((flags & ZipConstants.CREATE) != 0 || (flags & ZipConstants.EXCL) != 0 || (flags & ZipConstants.OVERWRITE) != 0))
            {
                this.Status = ZipConstants.ER_RDONLY;
                return ZipConstants.ER_RDONLY;
            }

            bool exists = File.Exists(fullPath);
            if ((flags & ZipConstants.EXCL) != 0 && exists)
            {
                this.Status = ZipConstants.ER_EXISTS;
                return ZipConstants.ER_EXISTS;
            }

            if ((flags & ZipConstants.OVERWRITE) != 0)
            {
                exists = false;
            }

            if (!exists)
            {
                if ((flags & ZipConstants.CREATE) == 0 && (flags & ZipConstants.OVERWRITE) == 0)
                {
                    this.Status = ZipConstants.ER_NOENT;
                    return ZipConstants.ER_NOENT;
                }
                string parentDir = Path.GetDirectoryName(fullPath);
                if (!string.IsNullOrEmpty(parentDir) && !Directory.Exists(parentDir))
                {
                    this.Status = ZipConstants.ER_OPEN;
                    return ZipConstants.ER_OPEN;
                }
                this.Filename = fullPath;
                this.IsOpen = true;
                this.ReadOnly = false;
                return 0;
            }

            try
            {
                byte[] fileBytes = File.ReadAllBytes(fullPath);
                if (fileBytes.Length == 0)
                {
                    if ((flags & ZipConstants.CHECKCONS) != 0)
                    {
                        this.Status = ZipConstants.ER_NOZIP;
                        return ZipConstants.ER_NOZIP;
                    }
                    this.Filename = fullPath;
                    this.IsOpen = true;
                    this.ReadOnly = ((flags & ZipConstants.RDONLY) != 0);
                    return 0;
                }
                int parseErr = ParseZipBytes(fileBytes, (flags & ZipConstants.CHECKCONS) != 0);
                if (parseErr != ZipConstants.ER_OK)
                {
                    ClearState();
                    this.Status = parseErr;
                    return parseErr;
                }
                _origFileBytes = fileBytes;
                this.Filename = fullPath;
                this.IsOpen = true;
                this.ReadOnly = ((flags & ZipConstants.RDONLY) != 0);
                if (this.ReadOnly) _archiveFlags |= ZipConstants.AFL_RDONLY;
                return 0;
            }
            catch
            {
                ClearState();
                this.Status = ZipConstants.ER_OPEN;
                return ZipConstants.ER_OPEN;
            }
        }

        private int ParseZipBytes(byte[] data, bool checkCons)
        {
            if (data.Length < 22) return ZipConstants.ER_NOZIP;
            int eocdPos = -1;
            int minOff = Math.Max(0, data.Length - 65535 - 22);
            for (int i = data.Length - 22; i >= minOff; i--)
            {
                if (data[i] == 0x50 && data[i + 1] == 0x4B && data[i + 2] == 0x05 && data[i + 3] == 0x06)
                {
                    int cLen = ReadU16(data, i + 20);
                    if (i + 22 + cLen == data.Length || (!checkCons && i + 22 + cLen <= data.Length))
                    {
                        eocdPos = i;
                        break;
                    }
                }
            }
            if (eocdPos < 0) return ZipConstants.ER_NOZIP;

            int diskNo = ReadU16(data, eocdPos + 4);
            int cdDisk = ReadU16(data, eocdPos + 6);
            if (diskNo != 0 || cdDisk != 0) return ZipConstants.ER_MULTIDISK;

            long cdCount = ReadU16(data, eocdPos + 10);
            long cdSize = ReadU32(data, eocdPos + 12);
            long cdOffset = ReadU32(data, eocdPos + 16);
            int commentLen = ReadU16(data, eocdPos + 20);
            if (commentLen > 0 && eocdPos + 22 + commentLen <= data.Length)
            {
                _archiveComment = new byte[commentLen];
                Buffer.BlockCopy(data, eocdPos + 22, _archiveComment, 0, commentLen);
            }
            else
            {
                _archiveComment = new byte[0];
            }
            _origArchiveComment = (byte[])_archiveComment.Clone();
            if (_archiveComment.Length >= 14)
            {
                string cmtAscii = Encoding.ASCII.GetString(_archiveComment);
                if (cmtAscii.StartsWith("TORRENTZIPPED-", StringComparison.Ordinal))
                {
                    _archiveFlags |= ZipConstants.AFL_IS_TORRENTZIP;
                }
            }

            // Check ZIP64 EOCD locator
            if ((cdCount == 0xFFFF || cdSize == 0xFFFFFFFFL || cdOffset == 0xFFFFFFFFL) && eocdPos >= 20)
            {
                int loc = eocdPos - 20;
                if (data[loc] == 0x50 && data[loc + 1] == 0x4B && data[loc + 2] == 0x06 && data[loc + 3] == 0x07)
                {
                    long z64Off = (long)ReadU64(data, loc + 8);
                    if (z64Off >= 0 && z64Off + 56 <= data.Length &&
                        data[z64Off] == 0x50 && data[z64Off + 1] == 0x4B && data[z64Off + 2] == 0x06 && data[z64Off + 3] == 0x06)
                    {
                        cdCount = (long)ReadU64(data, (int)z64Off + 32);
                        cdSize = (long)ReadU64(data, (int)z64Off + 40);
                        cdOffset = (long)ReadU64(data, (int)z64Off + 48);
                    }
                }
            }

            if (cdOffset < 0 || cdOffset + cdSize > data.Length) return ZipConstants.ER_INCONS;

            long pos = cdOffset;
            for (long ei = 0; ei < cdCount; ei++)
            {
                if (pos + 46 > data.Length) return ZipConstants.ER_INCONS;
                if (data[pos] != 0x50 || data[pos + 1] != 0x4B || data[pos + 2] != 0x01 || data[pos + 3] != 0x02)
                {
                    return ZipConstants.ER_INCONS;
                }
                int verMade = ReadU16(data, (int)pos + 4);
                ushort gpFlag = ReadU16(data, (int)pos + 8);
                int method = ReadU16(data, (int)pos + 10);
                ushort dosTime = ReadU16(data, (int)pos + 12);
                ushort dosDate = ReadU16(data, (int)pos + 14);
                uint crc = ReadU32(data, (int)pos + 16);
                long compSz = ReadU32(data, (int)pos + 20);
                long uncompSz = ReadU32(data, (int)pos + 24);
                int nameLen = ReadU16(data, (int)pos + 28);
                int extraLen = ReadU16(data, (int)pos + 30);
                int cmtLen = ReadU16(data, (int)pos + 32);
                uint extAttr = ReadU32(data, (int)pos + 38);
                long lfhOff = ReadU32(data, (int)pos + 42);

                int p = (int)pos + 46;
                if (p + nameLen + extraLen + cmtLen > data.Length) return ZipConstants.ER_INCONS;
                byte[] nameBytes = new byte[nameLen];
                if (nameLen > 0) Buffer.BlockCopy(data, p, nameBytes, 0, nameLen);
                p += nameLen;

                int encMethod = ((gpFlag & 1) != 0) ? ZipConstants.EM_TRAD_PKWARE : ZipConstants.EM_NONE;
                long unixMtime = DosToUnixTime(dosDate, dosTime);
                int realCompMethod = method;

                // Parse CD extra fields (ZIP64 0x0001, ExtTimestamp 0x5455, InfoZip Unix 0x7875, WinZip AES 0x9901)
                int exEnd = p + extraLen;
                int ep = p;
                while (ep + 4 <= exEnd)
                {
                    ushort tag = ReadU16(data, ep);
                    ushort sz = ReadU16(data, ep + 2);
                    ep += 4;
                    if (ep + sz > exEnd) break;
                    if (tag == 0x0001)
                    {
                        int zp = ep;
                        if (uncompSz == 0xFFFFFFFFL && zp + 8 <= ep + sz) { uncompSz = (long)ReadU64(data, zp); zp += 8; }
                        if (compSz == 0xFFFFFFFFL && zp + 8 <= ep + sz) { compSz = (long)ReadU64(data, zp); zp += 8; }
                        if (lfhOff == 0xFFFFFFFFL && zp + 8 <= ep + sz) { lfhOff = (long)ReadU64(data, zp); zp += 8; }
                    }
                    else if (tag == 0x5455 && sz >= 5)
                    {
                        byte tflags = data[ep];
                        if ((tflags & 1) != 0) unixMtime = (long)(int)ReadU32(data, ep + 1);
                    }
                    else if (tag == 0x9901 && sz >= 7)
                    {
                        byte strength = data[ep + 4];
                        if (strength == 1) encMethod = ZipConstants.EM_AES_128;
                        else if (strength == 2) encMethod = ZipConstants.EM_AES_192;
                        else if (strength == 3) encMethod = ZipConstants.EM_AES_256;
                        realCompMethod = ReadU16(data, ep + 5);
                    }
                    ep += sz;
                }
                p += extraLen;

                byte[] cmtBytes = new byte[cmtLen];
                if (cmtLen > 0) Buffer.BlockCopy(data, p, cmtBytes, 0, cmtLen);
                pos = p + cmtLen;

                if (lfhOff < 0 || lfhOff + 30 > data.Length) return ZipConstants.ER_INCONS;
                if (data[lfhOff] != 0x50 || data[lfhOff + 1] != 0x4B || data[lfhOff + 2] != 0x03 || data[lfhOff + 3] != 0x04)
                {
                    return ZipConstants.ER_INCONS;
                }
                int lNameLen = ReadU16(data, (int)lfhOff + 26);
                int lExtraLen = ReadU16(data, (int)lfhOff + 28);
                long dataStart = lfhOff + 30 + lNameLen + lExtraLen;
                if (dataStart + compSz > data.Length) return ZipConstants.ER_EOF;

                byte[] payload = new byte[compSz];
                if (compSz > 0) Buffer.BlockCopy(data, (int)dataStart, payload, 0, (int)compSz);

                ZipEntrySnapshot snap = new ZipEntrySnapshot();
                snap.OriginalIndex = (int)ei;
                snap.RawNameBytes = nameBytes;
                snap.Name = DecodeNameBytes(nameBytes, ((gpFlag & 2048) != 0) ? ZipConstants.FL_ENC_UTF_8 : 0);
                snap.CommentBytes = cmtBytes;
                snap.UncompressedSize = uncompSz;
                snap.CompressedSize = compSz;
                snap.Crc = crc;
                snap.CompressionMethod = realCompMethod;
                snap.EncryptionMethod = encMethod;
                snap.Mtime = unixMtime;
                snap.OpSys = (verMade >> 8) & 0xFF;
                snap.ExternalAttributes = extAttr;
                snap.GeneralPurposeFlag = gpFlag;
                snap.LocalHeaderOffset = lfhOff;
                snap.PreCompressedPayload = payload;
                _entries.Add(snap);
                _origEntries.Add(snap.CloneSnapshot());
            }

            if (checkCons && pos != cdOffset + cdSize) return ZipConstants.ER_INCONS;
            return ZipConstants.ER_OK;
        }

        private ZipEntrySnapshot GetActiveEntry(int activeIdx)
        {
            if (activeIdx < 0) return null;
            int cur = 0;
            for (int i = 0; i < _entries.Count; i++)
            {
                if (_entries[i].Deleted) continue;
                if (cur == activeIdx) return _entries[i];
                cur++;
            }
            return null;
        }

        private int FindEntryIndexByName(string name, int flags)
        {
            bool nocase = (flags & ZipConstants.FL_NOCASE) != 0;
            bool nodir = (flags & ZipConstants.FL_NODIR) != 0;
            bool unchanged = (flags & ZipConstants.FL_UNCHANGED) != 0;
            StringComparison cmp = nocase ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;

            if (unchanged)
            {
                for (int i = 0; i < _origEntries.Count; i++)
                {
                    string cand = _origEntries[i].Name ?? "";
                    if (nodir)
                    {
                        int sl = cand.LastIndexOf('/');
                        if (sl >= 0) cand = cand.Substring(sl + 1);
                    }
                    if (string.Equals(cand, name, cmp)) return i;
                }
                return -1;
            }

            int activeIdx = 0;
            for (int i = 0; i < _entries.Count; i++)
            {
                if (_entries[i].Deleted) continue;
                string cand = _entries[i].Name ?? "";
                if (nodir)
                {
                    int sl = cand.LastIndexOf('/');
                    if (sl >= 0) cand = cand.Substring(sl + 1);
                }
                if (string.Equals(cand, name, cmp)) return activeIdx;
                activeIdx++;
            }
            return -1;
        }

        public int LocateName(string name, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return -1; }
            int idx = FindEntryIndexByName(name, flags);
            if (idx < 0) this.Status = ZipConstants.ER_NOENT;
            else this.Status = ZipConstants.ER_OK;
            return idx;
        }

        public byte[] GetNameIndexBytes(int index, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return null; }
            this.Status = ZipConstants.ER_OK;
            if ((flags & ZipConstants.FL_ENC_RAW) != 0 && e.RawNameBytes != null)
            {
                return (byte[])e.RawNameBytes.Clone();
            }
            string nm = GetNameIndex(index, flags);
            return nm != null ? Encoding.UTF8.GetBytes(nm) : null;
        }

        public string GetNameIndex(int index, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return null; }
            this.Status = ZipConstants.ER_OK;
            if ((flags & ZipConstants.FL_ENC_CP437) != 0 && e.RawNameBytes != null)
            {
                return DecodeCp437(e.RawNameBytes);
            }
            return e.Name;
        }

        public ZipStatInfo StatIndex(int index, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null)
            {
                this.Status = ZipConstants.ER_INVAL;
                return null;
            }
            this.Status = ZipConstants.ER_OK;
            ZipStatInfo s = new ZipStatInfo();
            s.Name = e.Name;
            s.Index = index;
            s.Crc = e.Crc;
            s.Size = e.UncompressedSize;
            s.Mtime = e.Mtime;
            s.CompSize = e.CompressedSize;
            s.CompMethod = e.CompressionMethod;
            s.EncryptionMethod = e.EncryptionMethod;
            s.Flags = e.GeneralPurposeFlag;
            return s;
        }

        public ZipStatInfo StatName(string name, int flags)
        {
            int idx = LocateName(name, flags);
            if (idx < 0) return null;
            return StatIndex(idx, flags);
        }

        public byte[] GetFromIndex(int index, long length, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            bool unchanged = (flags & ZipConstants.FL_UNCHANGED) != 0;
            ZipEntrySnapshot e = unchanged
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null)
            {
                this.Status = ZipConstants.ER_INVAL;
                return null;
            }
            if (!unchanged && e.HasStagedUncompressed && e.StagedUncompressedData != null)
            {
                byte[] staged = e.StagedUncompressedData;
                this.Status = ZipConstants.ER_OK;
                if (length > 0 && length < staged.Length)
                {
                    byte[] sub = new byte[length];
                    Buffer.BlockCopy(staged, 0, sub, 0, (int)length);
                    return sub;
                }
                return (byte[])staged.Clone();
            }
            if ((flags & ZipConstants.FL_COMPRESSED) != 0 && e.PreCompressedPayload != null)
            {
                this.Status = ZipConstants.ER_OK;
                byte[] pc = e.PreCompressedPayload;
                if (length > 0 && length < pc.Length)
                {
                    byte[] sub = new byte[length];
                    Buffer.BlockCopy(pc, 0, sub, 0, (int)length);
                    return sub;
                }
                return (byte[])pc.Clone();
            }
            byte[] decoded = DecodeEntryPayload(e);
            if (decoded == null) return null;
            if (length > 0 && length < decoded.Length)
            {
                byte[] sub = new byte[length];
                Buffer.BlockCopy(decoded, 0, sub, 0, (int)length);
                return sub;
            }
            return decoded;
        }

        public byte[] GetFromName(string name, long length, int flags)
        {
            int idx = LocateName(name, flags);
            if (idx < 0) return null;
            return GetFromIndex(idx, length, flags);
        }

        public PhpZipEntryStream GetStreamIndex(int index, int flags)
        {
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null) { if (this.IsOpen) this.Status = ZipConstants.ER_INVAL; else this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            bool seekable = (e.CompressionMethod == ZipConstants.CM_STORE);
            byte[] data = GetFromIndex(index, 0, flags);
            if (data == null) return null;
            string en = GetNameIndex(index, flags) ?? "";
            _activeStreams++;
            return new PhpZipEntryStream(data, this.Filename, en, this, this.OpenGeneration, seekable);
        }

        private byte[] DecodeEntryPayload(ZipEntrySnapshot e)
        {
            if (e.LazySourceFile)
            {
                if (string.IsNullOrEmpty(e.SourceFilePath) || !File.Exists(e.SourceFilePath))
                {
                    this.LastErrorEntryName = e.SourceFilePath ?? "";
                    this.Status = ZipConstants.ER_OPEN;
                    return null;
                }
                try
                {
                    byte[] all = File.ReadAllBytes(e.SourceFilePath);
                    long st = Math.Max(0L, e.SourceStart);
                    if (st > all.Length) st = all.Length;
                    long avail = all.Length - st;
                    long take = (e.SourceLength <= 0) ? avail : Math.Min(avail, e.SourceLength);
                    byte[] slice = new byte[take];
                    if (take > 0) Buffer.BlockCopy(all, (int)st, slice, 0, (int)take);
                    this.Status = ZipConstants.ER_OK;
                    return slice;
                }
                catch
                {
                    this.LastErrorEntryName = e.SourceFilePath ?? "";
                    this.Status = ZipConstants.ER_READ;
                    return null;
                }
            }
            if (e.HasStagedUncompressed && e.StagedUncompressedData != null)
            {
                this.Status = ZipConstants.ER_OK;
                return (byte[])e.StagedUncompressedData.Clone();
            }
            byte[] raw = e.PreCompressedPayload ?? new byte[0];
            if (e.EncryptionMethod != ZipConstants.EM_NONE)
            {
                string pw = e.Password ?? _defaultPassword;
                if (pw == null)
                {
                    this.Status = ZipConstants.ER_NOPASSWD;
                    return null;
                }
                byte[] pwB = Encoding.UTF8.GetBytes(pw);
                int decErr;
                if (e.EncryptionMethod == ZipConstants.EM_TRAD_PKWARE)
                {
                    ushort dt = 0, dd = 0;
                    UnixToDosTime(e.Mtime, out dd, out dt);
                    raw = ZipCrypto.DecryptPkware(raw, pwB, e.Crc, dt, out decErr);
                }
                else
                {
                    raw = ZipCrypto.DecryptWinZipAes(raw, pwB, e.EncryptionMethod, out decErr);
                }
                if (raw == null)
                {
                    this.Status = decErr;
                    return null;
                }
            }

            byte[] outBytes;
            if (e.CompressionMethod == ZipConstants.CM_STORE)
            {
                outBytes = raw;
            }
            else if (e.CompressionMethod == ZipConstants.CM_DEFLATE)
            {
                try
                {
                    using (MemoryStream msIn = new MemoryStream(raw))
                    using (DeflateStream ds = new DeflateStream(msIn, CompressionMode.Decompress))
                    using (MemoryStream msOut = new MemoryStream())
                    {
                        byte[] buf = new byte[8192];
                        int r;
                        while ((r = ds.Read(buf, 0, buf.Length)) > 0) msOut.Write(buf, 0, r);
                        outBytes = msOut.ToArray();
                    }
                }
                catch
                {
                    this.Status = ZipConstants.ER_ZLIB;
                    return null;
                }
            }
            else if (e.CompressionMethod == ZipConstants.CM_BZIP2 && Bzip2DecompressHook != null)
            {
                outBytes = Bzip2DecompressHook(raw);
                if (outBytes == null)
                {
                    this.Status = ZipConstants.ER_COMPRESSED_DATA;
                    return null;
                }
            }
            else
            {
                this.Status = ZipConstants.ER_COMPNOTSUPP;
                return null;
            }

            if (e.EncryptionMethod == ZipConstants.EM_NONE || e.EncryptionMethod == ZipConstants.EM_TRAD_PKWARE)
            {
                uint c = ZipCrc32.Compute(outBytes, 0, outBytes.Length);
                if (c != e.Crc && (e.UncompressedSize > 0 || outBytes.Length > 0 || e.Crc != 0))
                {
                    this.Status = ZipConstants.ER_CRC;
                    return null;
                }
            }
            this.Status = ZipConstants.ER_OK;
            return outBytes;
        }

        public bool SetPassword(string password)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            _defaultPassword = password;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool AddFromString(string localName, byte[] data, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            string norm = NormalizeEntryName(localName);
            int existing = FindEntryIndexByName(norm, 0);
            if (existing >= 0)
            {
                if ((flags & ZipConstants.FL_OVERWRITE) == 0)
                {
                    this.Status = ZipConstants.ER_EXISTS;
                    return false;
                }
                ZipEntrySnapshot target = GetActiveEntry(existing);
                StageNewContent(target, norm, data ?? new byte[0], existing);
                return true;
            }
            ZipEntrySnapshot snap = new ZipEntrySnapshot();
            _entries.Add(snap);
            int newActiveIdx = CountActiveEntries() - 1;
            StageNewContent(snap, norm, data ?? new byte[0], newActiveIdx);
            return true;
        }

        private void StageNewContent(ZipEntrySnapshot snap, string name, byte[] data, int activeIdx)
        {
            snap.Name = name;
            snap.RawNameBytes = Encoding.UTF8.GetBytes(name);
            snap.GeneralPurposeFlag = (ushort)(snap.GeneralPurposeFlag | 2048);
            snap.StagedUncompressedData = (byte[])data.Clone();
            snap.HasStagedUncompressed = true;
            snap.UncompressedSize = data.Length;
            snap.CompressedSize = data.Length;
            snap.Crc = ZipCrc32.Compute(data, 0, data.Length);
            snap.CompressionMethod = ZipConstants.CM_DEFAULT;
            snap.Mtime = DateTimeOffsetToUnix(DateTimeOffset.UtcNow);
            snap.OpSys = ZipConstants.OPSYS_UNIX;
            snap.ExternalAttributes = (0x81A4U << 16);
            snap.Dirty = true;
            snap.Deleted = false;
            this.LastId = activeIdx;
            this.Status = ZipConstants.ER_OK;
        }

        public bool AddEmptyDir(string dirName, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            string norm = NormalizeEntryName(dirName);
            if (!norm.EndsWith("/", StringComparison.Ordinal)) norm += "/";
            int existing = FindEntryIndexByName(norm, 0);
            if (existing >= 0)
            {
                if ((flags & ZipConstants.FL_OVERWRITE) == 0)
                {
                    this.LastId = -1;
                    this.Status = ZipConstants.ER_EXISTS;
                    return false;
                }
                ZipEntrySnapshot exSnap = GetActiveEntry(existing);
                StageNewContent(exSnap, norm, new byte[0], existing);
                exSnap.CompressionMethod = ZipConstants.CM_STORE;
                exSnap.ExternalAttributes = (0x41EDU << 16) | 0x10U;
                return true;
            }
            ZipEntrySnapshot snap = new ZipEntrySnapshot();
            _entries.Add(snap);
            int newActiveIdx = CountActiveEntries() - 1;
            StageNewContent(snap, norm, new byte[0], newActiveIdx);
            snap.CompressionMethod = ZipConstants.CM_STORE;
            snap.ExternalAttributes = (0x41EDU << 16) | 0x10U;
            return true;
        }

        public bool AddFile(string filePath, string entryName, long start, long length, int flags)
        {
            return AddFileInternal(filePath, entryName, start, length, flags, true);
        }

        public bool AddFilePreserveName(string filePath, string entryName, long start, long length, int flags)
        {
            return AddFileInternal(filePath, entryName, start, length, flags, false);
        }

        private bool AddFileInternal(string filePath, string entryName, long start, long length, int flags, bool normalizeName)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            if (!File.Exists(filePath))
            {
                this.Status = ZipConstants.ER_OPEN;
                return false;
            }
            string targetName = string.IsNullOrEmpty(entryName) ? filePath : entryName;
            string norm = normalizeName ? NormalizeEntryName(targetName) : targetName;
            int existing = FindEntryIndexByName(norm, 0);
            if (existing >= 0 && (flags & ZipConstants.FL_OVERWRITE) == 0)
            {
                this.LastId = -1;
                this.Status = ZipConstants.ER_EXISTS;
                return false;
            }
            if ((flags & ZipConstants.FL_OPEN_FILE_NOW) != 0)
            {
                try
                {
                    byte[] all = File.ReadAllBytes(filePath);
                    long st = Math.Max(0L, start);
                    if (st > all.Length) st = all.Length;
                    long avail = all.Length - st;
                    long take = (length <= 0) ? avail : Math.Min(avail, length);
                    byte[] slice = new byte[take];
                    if (take > 0) Buffer.BlockCopy(all, (int)st, slice, 0, (int)take);
                    bool ok = AddFromStringInternal(norm, slice, flags, false);
                    if (ok)
                    {
                        ZipEntrySnapshot lastE = GetActiveEntry(this.LastId);
                        if (lastE != null)
                        {
                            lastE.Mtime = new DateTimeOffset(File.GetLastWriteTimeUtc(filePath)).ToUnixTimeSeconds();
                        }
                    }
                    return ok;
                }
                catch
                {
                    this.Status = ZipConstants.ER_READ;
                    return false;
                }
            }
            long fileSz = 0;
            long mtime = 0;
            try
            {
                FileInfo fi = new FileInfo(filePath);
                fileSz = fi.Length;
                mtime = new DateTimeOffset(fi.LastWriteTimeUtc).ToUnixTimeSeconds();
            }
            catch
            {
                this.Status = ZipConstants.ER_OPEN;
                return false;
            }
            ZipEntrySnapshot snap;
            int actIdx;
            if (existing >= 0)
            {
                snap = GetActiveEntry(existing);
                actIdx = existing;
            }
            else
            {
                snap = new ZipEntrySnapshot();
                _entries.Add(snap);
                actIdx = CountActiveEntries() - 1;
            }
            long estSt = Math.Max(0L, Math.Min(fileSz, start));
            long estAv = fileSz - estSt;
            long estTk = (length <= 0) ? estAv : Math.Min(estAv, length);
            StageNewContent(snap, norm, new byte[0], actIdx);
            snap.StagedUncompressedData = null;
            snap.HasStagedUncompressed = false;
            snap.LazySourceFile = true;
            snap.SourceFilePath = filePath;
            snap.SourceStart = start;
            snap.SourceLength = length;
            snap.UncompressedSize = estTk;
            snap.CompressedSize = estTk;
            snap.Mtime = mtime;
            return true;
        }

        private bool AddFromStringInternal(string localName, byte[] data, int flags, bool normalize)
        {
            string norm = normalize ? NormalizeEntryName(localName) : localName;
            int existing = FindEntryIndexByName(norm, 0);
            if (existing >= 0)
            {
                if ((flags & ZipConstants.FL_OVERWRITE) == 0)
                {
                    this.LastId = -1;
                    this.Status = ZipConstants.ER_EXISTS;
                    return false;
                }
                ZipEntrySnapshot ex = GetActiveEntry(existing);
                StageNewContent(ex, norm, data ?? new byte[0], existing);
                ex.LazySourceFile = false;
                return true;
            }
            ZipEntrySnapshot snap = new ZipEntrySnapshot();
            _entries.Add(snap);
            int newActiveIdx = CountActiveEntries() - 1;
            StageNewContent(snap, norm, data ?? new byte[0], newActiveIdx);
            snap.LazySourceFile = false;
            return true;
        }

        public bool ReplaceFile(string filePath, int index, long start, long length, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot target = GetActiveEntry(index);
            if (target == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            if (!File.Exists(filePath)) { this.Status = ZipConstants.ER_OPEN; return false; }
            try
            {
                byte[] all = File.ReadAllBytes(filePath);
                long st = Math.Max(0L, start);
                if (st > all.Length) st = all.Length;
                long avail = all.Length - st;
                long take = (length <= 0) ? avail : Math.Min(avail, length);
                byte[] slice = new byte[take];
                if (take > 0) Buffer.BlockCopy(all, (int)st, slice, 0, (int)take);
                StageNewContent(target, target.Name, slice, index);
                target.Mtime = new DateTimeOffset(File.GetLastWriteTimeUtc(filePath)).ToUnixTimeSeconds();
                return true;
            }
            catch
            {
                this.Status = ZipConstants.ER_READ;
                return false;
            }
        }

        public bool DeleteIndex(int index)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            e.Deleted = true;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool DeleteName(string name)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return DeleteIndex(idx);
        }

        public bool RenameIndex(int index, string newName)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null || string.IsNullOrEmpty(newName)) { this.Status = ZipConstants.ER_INVAL; return false; }
            string norm = NormalizeEntryName(newName);
            int dup = FindEntryIndexByName(norm, 0);
            if (dup >= 0 && dup != index) { this.Status = ZipConstants.ER_EXISTS; return false; }
            e.Name = norm;
            e.RawNameBytes = Encoding.UTF8.GetBytes(norm);
            e.GeneralPurposeFlag |= 2048;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool RenameName(string name, string newName)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return RenameIndex(idx, newName);
        }

        public bool SetArchiveComment(string comment)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            byte[] b = Encoding.UTF8.GetBytes(comment ?? "");
            if (b.Length > 65535) { this.Status = ZipConstants.ER_INVAL; return false; }
            _archiveComment = b;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public string GetArchiveComment(int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            this.Status = ZipConstants.ER_OK;
            byte[] src = ((flags & ZipConstants.FL_UNCHANGED) != 0) ? _origArchiveComment : _archiveComment;
            return DecodeName(src, (flags & ZipConstants.FL_ENC_RAW) != 0);
        }

        public bool SetCommentIndex(int index, string comment)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            byte[] b = Encoding.UTF8.GetBytes(comment ?? "");
            if (b.Length > 65535) { this.Status = ZipConstants.ER_INVAL; return false; }
            e.CommentBytes = b;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool SetCommentName(string name, string comment)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return SetCommentIndex(idx, comment);
        }

        public string GetCommentIndex(int index, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return null; }
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return null; }
            this.Status = ZipConstants.ER_OK;
            return DecodeName(e.CommentBytes, (flags & ZipConstants.FL_ENC_RAW) != 0);
        }

        public string GetCommentName(string name, int flags)
        {
            int idx = LocateName(name, flags);
            if (idx < 0) return null;
            return GetCommentIndex(idx, flags);
        }

        public bool SetCompressionIndex(int index, int compMethod, int compFlags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            if (!IsCompressionSupported(compMethod, true)) { this.Status = ZipConstants.ER_COMPNOTSUPP; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            if (e.CompressionMethod != compMethod) e.ForceRecompress = true;
            e.CompressionMethod = compMethod;
            e.CompFlags = compFlags;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool SetCompressionName(string name, int compMethod, int compFlags)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return SetCompressionIndex(idx, compMethod, compFlags);
        }

        public bool SetEncryptionIndex(int index, int method, string password)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            if (!IsEncryptionSupported(method, true)) { this.Status = ZipConstants.ER_ENCRNOTSUPP; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            if (method != ZipConstants.EM_NONE && password == null && _defaultPassword == null)
            {
                this.Status = ZipConstants.ER_NOPASSWD;
                return false;
            }
            e.EncryptionMethod = method;
            if (password != null) e.Password = password;
            e.ForceRecompress = true;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool SetEncryptionName(string name, int method, string password)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return SetEncryptionIndex(idx, method, password);
        }

        public bool SetExternalAttributesIndex(int index, int opsys, uint attr)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            e.OpSys = opsys & 0xFF;
            e.ExternalAttributes = attr;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool SetExternalAttributesName(string name, int opsys, uint attr)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return SetExternalAttributesIndex(idx, opsys, attr);
        }

        public bool GetExternalAttributesIndex(int index, out int opsys, out uint attr, int flags)
        {
            opsys = 0; attr = 0;
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            ZipEntrySnapshot e = ((flags & ZipConstants.FL_UNCHANGED) != 0)
                ? ((index >= 0 && index < _origEntries.Count) ? _origEntries[index] : null)
                : GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            opsys = e.OpSys;
            attr = e.ExternalAttributes;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool GetExternalAttributesName(string name, out int opsys, out uint attr, int flags)
        {
            opsys = 0; attr = 0;
            int idx = LocateName(name, flags);
            if (idx < 0) return false;
            return GetExternalAttributesIndex(idx, out opsys, out attr, flags);
        }

        public bool SetMtimeIndex(int index, long timestamp)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            ZipEntrySnapshot e = GetActiveEntry(index);
            if (e == null) { this.Status = ZipConstants.ER_INVAL; return false; }
            e.Mtime = timestamp;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool SetMtimeName(string name, long timestamp)
        {
            int idx = LocateName(name, 0);
            if (idx < 0) return false;
            return SetMtimeIndex(idx, timestamp);
        }

        public int GetArchiveFlag(int flag, int flags)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return -1; }
            if ((flags & ZipConstants.FL_UNCHANGED) != 0)
            {
                return this.ReadOnly && (flag == ZipConstants.AFL_RDONLY) ? 1 : 0;
            }
            return ((_archiveFlags & flag) != 0) ? 1 : 0;
        }

        public bool SetArchiveFlag(int flag, int value)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly && flag == ZipConstants.AFL_RDONLY && value == 0)
            {
                this.Status = ZipConstants.ER_RDONLY;
                return false;
            }
            if (value != 0) _archiveFlags |= flag;
            else _archiveFlags &= ~flag;
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool UnchangeIndex(int index)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            if (index >= 0 && index < _entries.Count && _entries[index].OriginalIndex >= 0)
            {
                int origIdx = _entries[index].OriginalIndex;
                _entries[index] = _origEntries[origIdx].CloneSnapshot();
                this.Status = ZipConstants.ER_OK;
                return true;
            }
            this.Status = ZipConstants.ER_INVAL;
            return false;
        }

        public bool UnchangeName(string name)
        {
            for (int i = 0; i < _entries.Count; i++)
            {
                if (string.Equals(_entries[i].Name, name, StringComparison.Ordinal))
                {
                    return UnchangeIndex(i);
                }
            }
            for (int i = 0; i < _origEntries.Count; i++)
            {
                if (string.Equals(_origEntries[i].Name, name, StringComparison.Ordinal))
                {
                    if (i < _entries.Count)
                    {
                        _entries[i] = _origEntries[i].CloneSnapshot();
                        this.Status = ZipConstants.ER_OK;
                        return true;
                    }
                }
            }
            this.Status = ZipConstants.ER_NOENT;
            return false;
        }

        public bool UnchangeAll()
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            _entries.Clear();
            for (int i = 0; i < _origEntries.Count; i++) _entries.Add(_origEntries[i].CloneSnapshot());
            _archiveComment = (byte[])_origArchiveComment.Clone();
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool UnchangeArchive()
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (this.ReadOnly) { this.Status = ZipConstants.ER_RDONLY; return false; }
            _archiveComment = (byte[])_origArchiveComment.Clone();
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool ExtractTo(string destDir, string[] files)
        {
            if (!this.IsOpen) { this.Status = ZipConstants.ER_ZIPCLOSED; return false; }
            if (string.IsNullOrEmpty(destDir)) { this.Status = ZipConstants.ER_INVAL; return false; }
            if (!Directory.Exists(destDir))
            {
                try { Directory.CreateDirectory(destDir); }
                catch { this.Status = ZipConstants.ER_OPEN; return false; }
            }
            string destFull = Path.GetFullPath(destDir);
            if (!destFull.EndsWith(Path.DirectorySeparatorChar.ToString(), StringComparison.Ordinal))
            {
                destFull += Path.DirectorySeparatorChar;
            }

            List<ZipEntrySnapshot> targets = new List<ZipEntrySnapshot>();
            if (files != null && files.Length > 0)
            {
                for (int fi = 0; fi < files.Length; fi++)
                {
                    int idx = FindEntryIndexByName(files[fi], 0);
                    if (idx < 0)
                    {
                        this.Status = ZipConstants.ER_NOENT;
                        return false;
                    }
                    targets.Add(GetActiveEntry(idx));
                }
            }
            else
            {
                for (int i = 0; i < _entries.Count; i++)
                {
                    if (!_entries[i].Deleted) targets.Add(_entries[i]);
                }
            }

            for (int i = 0; i < targets.Count; i++)
            {
                ZipEntrySnapshot e = targets[i];
                string[] segs = (e.Name ?? "").Split(new char[] { '/', '\\' }, StringSplitOptions.RemoveEmptyEntries);
                List<string> safeSegs = new List<string>();
                for (int si = 0; si < segs.Length; si++)
                {
                    string sg = segs[si];
                    if (sg == "." || sg == "..") continue;
                    if (si == 0 && sg.Length == 2 && sg[1] == ':') continue;
                    safeSegs.Add(sg);
                }
                if (safeSegs.Count == 0) continue;
                string rel = string.Join(Path.DirectorySeparatorChar.ToString(), safeSegs.ToArray());
                string outPath = Path.GetFullPath(Path.Combine(destFull, rel));
                if (!outPath.StartsWith(destFull, StringComparison.OrdinalIgnoreCase)) continue;
                try
                {
                    if (e.Name.EndsWith("/", StringComparison.Ordinal))
                    {
                        Directory.CreateDirectory(outPath);
                    }
                    else
                    {
                        string parent = Path.GetDirectoryName(outPath);
                        if (!string.IsNullOrEmpty(parent)) Directory.CreateDirectory(parent);
                        byte[] plain = DecodeEntryPayload(e);
                        if (plain == null)
                        {
                            this.LastErrorEntryName = e.Name ?? "";
                            return false;
                        }
                        File.WriteAllBytes(outPath, plain);
                        if (e.Mtime > 0)
                        {
                            try
                            {
                                DateTime epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);
                                File.SetLastWriteTimeUtc(outPath, epoch.AddSeconds(e.Mtime));
                            }
                            catch {}
                        }
                    }
                }
                catch
                {
                    this.Status = ZipConstants.ER_OPEN;
                    return false;
                }
            }
            this.Status = ZipConstants.ER_OK;
            return true;
        }

        public bool Close(Action<double> progressCb, Func<bool> cancelCb)
        {
            if (!this.IsOpen)
            {
                this.Status = ZipConstants.ER_ZIPCLOSED;
                return false;
            }
            if (this.ReadOnly)
            {
                ClearState();
                this.Status = ZipConstants.ER_OK;
                return true;
            }
            bool anyChange = (_entries.Count != _origEntries.Count) || !BytesEqual(_archiveComment, _origArchiveComment) || ((_openFlags & ZipConstants.OVERWRITE) != 0);
            if (!anyChange)
            {
                for (int i = 0; i < _entries.Count; i++)
                {
                    ZipEntrySnapshot cur = _entries[i];
                    if (cur.Deleted || cur.Dirty || cur.ForceRecompress || cur.OriginalIndex < 0)
                    {
                        anyChange = true; break;
                    }
                    ZipEntrySnapshot orig = _origEntries[cur.OriginalIndex];
                    if (cur.Name != orig.Name || cur.Mtime != orig.Mtime || cur.ExternalAttributes != orig.ExternalAttributes ||
                        cur.OpSys != orig.OpSys || !BytesEqual(cur.CommentBytes, orig.CommentBytes))
                    {
                        anyChange = true; break;
                    }
                }
            }

            if (!anyChange && File.Exists(this.Filename))
            {
                ClearState();
                this.Status = ZipConstants.ER_OK;
                return true;
            }

            List<ZipEntrySnapshot> active = new List<ZipEntrySnapshot>();
            for (int i = 0; i < _entries.Count; i++)
            {
                if (!_entries[i].Deleted) active.Add(_entries[i]);
            }

            if (active.Count == 0 && _archiveComment.Length == 0 && (_archiveFlags & ZipConstants.AFL_CREATE_OR_KEEP_FILE_FOR_EMPTY_ARCHIVE) == 0 &&
                (_archiveFlags & ZipConstants.AFL_WANT_TORRENTZIP) == 0)
            {
                if (File.Exists(this.Filename))
                {
                    try { File.Delete(this.Filename); } catch {}
                }
                ClearState();
                this.Status = ZipConstants.ER_OK;
                return true;
            }

            if (cancelCb != null && cancelCb())
            {
                this.Status = ZipConstants.ER_CANCELLED;
                return false;
            }
            if (progressCb != null) progressCb(0.0);

            try
            {
                byte[] outZip = BuildZipBytes(active, progressCb, cancelCb);
                if (outZip == null)
                {
                    return false;
                }
                if (cancelCb != null && cancelCb())
                {
                    this.Status = ZipConstants.ER_CANCELLED;
                    return false;
                }
                if (progressCb != null) progressCb(1.0);
                File.WriteAllBytes(this.Filename, outZip);
                ClearState();
                this.Status = ZipConstants.ER_OK;
                return true;
            }
            catch (Exception)
            {
                if (this.Status == ZipConstants.ER_OK) this.Status = ZipConstants.ER_CLOSE;
                return false;
            }
        }

        private byte[] BuildZipBytes(List<ZipEntrySnapshot> active, Action<double> progressCb, Func<bool> cancelCb)
        {
            MemoryStream ms = new MemoryStream();
            List<byte[]> cdRecords = new List<byte[]>();
            int total = Math.Max(active.Count, 1);

            for (int i = 0; i < active.Count; i++)
            {
                if (cancelCb != null && cancelCb())
                {
                    this.Status = ZipConstants.ER_CANCELLED;
                    return null;
                }
                ZipEntrySnapshot e = active[i];
                byte[] plain = null;
                byte[] payload;
                int storedMethod;
                int realMethod = e.CompressionMethod;
                uint crc = e.Crc;
                long uncompSz = e.UncompressedSize;

                if (!e.HasStagedUncompressed && !e.ForceRecompress && e.PreCompressedPayload != null)
                {
                    payload = e.PreCompressedPayload;
                    storedMethod = (e.EncryptionMethod >= ZipConstants.EM_AES_128) ? 99 : e.CompressionMethod;
                }
                else
                {
                    plain = DecodeEntryPayload(e);
                    if (plain == null) return null;
                    uncompSz = plain.Length;
                    crc = ZipCrc32.Compute(plain, 0, plain.Length);

                    if (realMethod == ZipConstants.CM_DEFAULT)
                    {
                        byte[] defl = DeflateCompress(plain, e.CompFlags);
                        if (defl.Length < plain.Length)
                        {
                            realMethod = ZipConstants.CM_DEFLATE;
                            payload = defl;
                        }
                        else
                        {
                            realMethod = ZipConstants.CM_STORE;
                            payload = plain;
                        }
                    }
                    else if (realMethod == ZipConstants.CM_STORE)
                    {
                        payload = plain;
                    }
                    else if (realMethod == ZipConstants.CM_DEFLATE)
                    {
                        payload = DeflateCompress(plain, e.CompFlags);
                    }
                    else if (realMethod == ZipConstants.CM_BZIP2 && Bzip2CompressHook != null)
                    {
                        int blk = (e.CompFlags >= 1 && e.CompFlags <= 9) ? e.CompFlags : 4;
                        payload = Bzip2CompressHook(plain, blk, 0);
                    }
                    else
                    {
                        this.Status = ZipConstants.ER_COMPNOTSUPP;
                        return null;
                    }

                    if (e.EncryptionMethod != ZipConstants.EM_NONE)
                    {
                        string pw = e.Password ?? _defaultPassword;
                        if (pw == null) { this.Status = ZipConstants.ER_NOPASSWD; return null; }
                        byte[] pwB = Encoding.UTF8.GetBytes(pw);
                        if (e.EncryptionMethod == ZipConstants.EM_TRAD_PKWARE)
                        {
                            payload = ZipCrypto.EncryptPkware(payload, pwB, crc);
                            storedMethod = realMethod;
                        }
                        else
                        {
                            payload = ZipCrypto.EncryptWinZipAes(payload, pwB, e.EncryptionMethod);
                            storedMethod = 99;
                        }
                    }
                    else
                    {
                        storedMethod = realMethod;
                    }
                }

                ushort gpFlag = (ushort)(e.GeneralPurposeFlag | 2048);
                if (e.EncryptionMethod != ZipConstants.EM_NONE) gpFlag |= 1;
                else gpFlag &= 0xFFFE;

                byte[] nameB = e.RawNameBytes ?? Encoding.UTF8.GetBytes(e.Name ?? "");
                byte[] cmtB = e.CommentBytes ?? new byte[0];

                MemoryStream exMs = new MemoryStream();
                // Extended timestamp 0x5455
                exMs.WriteByte(0x55); exMs.WriteByte(0x54);
                WriteU16(exMs, 5);
                exMs.WriteByte(1);
                WriteU32(exMs, (uint)(int)e.Mtime);
                if (e.EncryptionMethod >= ZipConstants.EM_AES_128 && e.EncryptionMethod <= ZipConstants.EM_AES_256)
                {
                    exMs.WriteByte(0x01); exMs.WriteByte(0x99);
                    WriteU16(exMs, 7);
                    WriteU16(exMs, 2); // AE-2
                    exMs.WriteByte((byte)'A'); exMs.WriteByte((byte)'E');
                    byte strByte = (byte)(e.EncryptionMethod == ZipConstants.EM_AES_128 ? 1 : (e.EncryptionMethod == ZipConstants.EM_AES_192 ? 2 : 3));
                    exMs.WriteByte(strByte);
                    WriteU16(exMs, (ushort)realMethod);
                }
                byte[] extraB = exMs.ToArray();

                ushort dosD, dosT;
                UnixToDosTime(e.Mtime, out dosD, out dosT);
                long lfhOff = ms.Position;
                uint crcHdr = (e.EncryptionMethod >= ZipConstants.EM_AES_128 && e.EncryptionMethod <= ZipConstants.EM_AES_256) ? 0U : crc;

                // Local File Header
                WriteU32(ms, 0x04034B50U);
                WriteU16(ms, 20);
                WriteU16(ms, gpFlag);
                WriteU16(ms, (ushort)storedMethod);
                WriteU16(ms, dosT);
                WriteU16(ms, dosD);
                WriteU32(ms, crcHdr);
                WriteU32(ms, (uint)payload.Length);
                WriteU32(ms, (uint)uncompSz);
                WriteU16(ms, (ushort)nameB.Length);
                WriteU16(ms, (ushort)extraB.Length);
                ms.Write(nameB, 0, nameB.Length);
                ms.Write(extraB, 0, extraB.Length);
                ms.Write(payload, 0, payload.Length);

                // Central Directory Record
                MemoryStream cd = new MemoryStream();
                WriteU32(cd, 0x02014B50U);
                WriteU16(cd, (ushort)(((e.OpSys & 0xFF) << 8) | 20));
                WriteU16(cd, 20);
                WriteU16(cd, gpFlag);
                WriteU16(cd, (ushort)storedMethod);
                WriteU16(cd, dosT);
                WriteU16(cd, dosD);
                WriteU32(cd, crcHdr);
                WriteU32(cd, (uint)payload.Length);
                WriteU32(cd, (uint)uncompSz);
                WriteU16(cd, (ushort)nameB.Length);
                WriteU16(cd, (ushort)extraB.Length);
                WriteU16(cd, (ushort)cmtB.Length);
                WriteU16(cd, 0);
                WriteU16(cd, 0);
                WriteU32(cd, e.ExternalAttributes);
                WriteU32(cd, (uint)lfhOff);
                cd.Write(nameB, 0, nameB.Length);
                cd.Write(extraB, 0, extraB.Length);
                cd.Write(cmtB, 0, cmtB.Length);
                cdRecords.Add(cd.ToArray());

                if (progressCb != null && active.Count > 1)
                {
                    progressCb((double)(i + 1) / (double)total);
                }
            }

            long cdOff = ms.Position;
            for (int i = 0; i < cdRecords.Count; i++) ms.Write(cdRecords[i], 0, cdRecords[i].Length);
            long cdSz = ms.Position - cdOff;

            byte[] eocdCmt = _archiveComment;
            if ((_archiveFlags & ZipConstants.AFL_WANT_TORRENTZIP) != 0 && eocdCmt.Length == 0)
            {
                eocdCmt = Encoding.ASCII.GetBytes("TORRENTZIPPED-00000000");
            }
            // EOCD
            WriteU32(ms, 0x06054B50U);
            WriteU16(ms, 0);
            WriteU16(ms, 0);
            WriteU16(ms, (ushort)active.Count);
            WriteU16(ms, (ushort)active.Count);
            WriteU32(ms, (uint)cdSz);
            WriteU32(ms, (uint)cdOff);
            WriteU16(ms, (ushort)eocdCmt.Length);
            if (eocdCmt.Length > 0) ms.Write(eocdCmt, 0, eocdCmt.Length);
            return ms.ToArray();
        }

        private static byte[] DeflateCompress(byte[] plain, int compFlags)
        {
            if (plain == null || plain.Length == 0) return new byte[0];
            using (MemoryStream ms = new MemoryStream())
            {
                CompressionLevel lvl = (compFlags >= 1 && compFlags <= 3) ? CompressionLevel.Fastest : CompressionLevel.Optimal;
                using (DeflateStream ds = new DeflateStream(ms, lvl, true))
                {
                    ds.Write(plain, 0, plain.Length);
                }
                return ms.ToArray();
            }
        }

        private static string NormalizeEntryName(string name)
        {
            return (name ?? "").Replace('\\', '/');
        }

        private static readonly char[] Cp437High = new char[128]
        {
            '\u00C7','\u00FC','\u00E9','\u00E2','\u00E4','\u00E0','\u00E5','\u00E7','\u00EA','\u00EB','\u00E8','\u00EF','\u00EE','\u00EC','\u00C4','\u00C5',
            '\u00C9','\u00E6','\u00C6','\u00F4','\u00F6','\u00F2','\u00FB','\u00F9','\u00FF','\u00D6','\u00DC','\u00A2','\u00A3','\u00A5','\u20A7','\u0192',
            '\u00E1','\u00ED','\u00F3','\u00FA','\u00F1','\u00D1','\u00AA','\u00BA','\u00BF','\u2310','\u00AC','\u00BD','\u00BC','\u00A1','\u00AB','\u00BB',
            '\u2591','\u2592','\u2593','\u2502','\u2524','\u2561','\u2562','\u2556','\u2555','\u2563','\u2551','\u2557','\u255D','\u255C','\u255B','\u2510',
            '\u2514','\u2534','\u252C','\u251C','\u2500','\u253C','\u255E','\u255F','\u255A','\u2554','\u2569','\u2566','\u2560','\u2550','\u256C','\u2567',
            '\u2568','\u2564','\u2565','\u2559','\u2558','\u2552','\u2553','\u256B','\u256A','\u2518','\u250C','\u2588','\u2584','\u258C','\u2590','\u2580',
            '\u03B1','\u00DF','\u0393','\u03C0','\u03A3','\u03C3','\u00B5','\u03C4','\u03A6','\u0398','\u03A9','\u03B4','\u221E','\u03C6','\u03B5','\u2229',
            '\u2261','\u00B1','\u2265','\u2264','\u2320','\u2321','\u00F7','\u2248','\u00B0','\u2219','\u00B7','\u221A','\u207F','\u00B2','\u25A0','\u00A0'
        };

        public static string DecodeCp437(byte[] bytes)
        {
            if (bytes == null || bytes.Length == 0) return "";
            StringBuilder sb = new StringBuilder(bytes.Length);
            for (int i = 0; i < bytes.Length; i++)
            {
                byte b = bytes[i];
                sb.Append(b < 128 ? (char)b : Cp437High[b - 128]);
            }
            return sb.ToString();
        }

        public static string DecodeNameBytes(byte[] bytes, int flags)
        {
            if (bytes == null || bytes.Length == 0) return "";
            if ((flags & ZipConstants.FL_ENC_CP437) != 0)
            {
                return DecodeCp437(bytes);
            }
            try
            {
                UTF8Encoding strictUtf8 = new UTF8Encoding(false, true);
                return strictUtf8.GetString(bytes);
            }
            catch
            {
                return DecodeCp437(bytes);
            }
        }

        private static string DecodeName(byte[] bytes, bool raw)
        {
            return DecodeNameBytes(bytes, 0);
        }

        private static bool BytesEqual(byte[] a, byte[] b)
        {
            if (a == null && b == null) return true;
            if (a == null || b == null || a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }

        private static ushort ReadU16(byte[] b, int o)
        {
            return (ushort)(b[o] | (b[o + 1] << 8));
        }

        private static uint ReadU32(byte[] b, int o)
        {
            return (uint)b[o] | ((uint)b[o + 1] << 8) | ((uint)b[o + 2] << 16) | ((uint)b[o + 3] << 24);
        }

        private static ulong ReadU64(byte[] b, int o)
        {
            return (ulong)ReadU32(b, o) | ((ulong)ReadU32(b, o + 4) << 32);
        }

        private static void WriteU16(Stream s, ushort v)
        {
            s.WriteByte((byte)(v & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
        }

        private static void WriteU32(Stream s, uint v)
        {
            s.WriteByte((byte)(v & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
            s.WriteByte((byte)((v >> 16) & 0xFF));
            s.WriteByte((byte)((v >> 24) & 0xFF));
        }

        private static long DateTimeOffsetToUnix(DateTimeOffset dto)
        {
            DateTimeOffset epoch = new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero);
            return (long)(dto.ToUniversalTime() - epoch).TotalSeconds;
        }

        private static long DosToUnixTime(ushort dosDate, ushort dosTime)
        {
            try
            {
                int yr = ((dosDate >> 9) & 0x7F) + 1980;
                int mo = (dosDate >> 5) & 0x0F;
                int dy = dosDate & 0x1F;
                int hr = (dosTime >> 11) & 0x1F;
                int mn = (dosTime >> 5) & 0x3F;
                int sc = (dosTime & 0x1F) * 2;
                if (mo < 1 || mo > 12 || dy < 1 || dy > 31) return 0;
                DateTime dt = new DateTime(yr, mo, Math.Min(dy, DateTime.DaysInMonth(yr, mo)), Math.Min(hr, 23), Math.Min(mn, 59), Math.Min(sc, 59), DateTimeKind.Utc);
                return DateTimeOffsetToUnix(new DateTimeOffset(dt));
            }
            catch
            {
                return 0;
            }
        }

        private static void UnixToDosTime(long unix, out ushort dosDate, out ushort dosTime)
        {
            DateTimeOffset epoch = new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero);
            DateTime dt = epoch.AddSeconds(unix).UtcDateTime;
            if (dt.Year < 1980) { dosDate = (1 << 5) | 1; dosTime = 0; return; }
            dosDate = (ushort)(((dt.Year - 1980) << 9) | (dt.Month << 5) | dt.Day);
            dosTime = (ushort)((dt.Hour << 11) | (dt.Minute << 5) | (dt.Second / 2));
        }
    }
}
'@

$zipRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.dll', 'System.IO.Compression.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.ZipRuntime.v1' $script:ALLPhpZipCsCode $zipRefs
if (('AllPhp.ZipRuntime.PhpZipArchive' -as [type]) -and ('AllPhp.Bz2Runtime.PhpBz2Codec' -as [type])) {
    [AllPhp.ZipRuntime.PhpZipArchive]::Bzip2CompressHook = [System.Func`4[[byte[]],[int],[int],[byte[]]]]{
        param([byte[]]$d, [int]$blk, [int]$wf)
        $r = [AllPhp.Bz2Runtime.PhpBz2Codec]::Compress($d, $blk, $wf)
        if ($r.Success) { return $r.Data }
        return $null
    }
    [AllPhp.ZipRuntime.PhpZipArchive]::Bzip2DecompressHook = [System.Func`2[[byte[]],[byte[]]]]{
        param([byte[]]$d)
        $r = [AllPhp.Bz2Runtime.PhpBz2Codec]::Decompress($d, $false, -1, $true)
        if ($r.Success) { return $r.Data }
        return $null
    }
}
