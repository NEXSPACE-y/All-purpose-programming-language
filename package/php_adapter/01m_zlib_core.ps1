# Phase 3 Batch 3-14: ext/zlib C# 5.0 runtime core
# Compatible with both Windows PowerShell 5.1 (.NET Framework 4.8) and pwsh 7.7 (.NET 8).

$script:ALLPhpZlibCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;

namespace AllPhp.ZlibRuntime
{
    public static class ZlibConstants
    {
        public const int ENCODING_RAW = -15;
        public const int ENCODING_DEFLATE = 15;
        public const int ENCODING_GZIP = 31;

        public const int NO_FLUSH = 0;
        public const int PARTIAL_FLUSH = 1;
        public const int SYNC_FLUSH = 2;
        public const int FULL_FLUSH = 3;
        public const int FINISH = 4;
        public const int BLOCK = 5;

        public const int FILTERED = 1;
        public const int HUFFMAN_ONLY = 2;
        public const int RLE = 3;
        public const int FIXED = 4;
        public const int DEFAULT_STRATEGY = 0;

        public const int OK = 0;
        public const int STREAM_END = 1;
        public const int NEED_DICT = 2;
        public const int ERRNO = -1;
        public const int STREAM_ERROR = -2;
        public const int DATA_ERROR = -3;
        public const int MEM_ERROR = -4;
        public const int BUF_ERROR = -5;
        public const int VERSION_ERROR = -6;
    }

    public static class ZlibChecksums
    {
        private static readonly uint[] CrcTable = BuildCrcTable();

        private static uint[] BuildCrcTable()
        {
            uint[] tbl = new uint[256];
            for (uint n = 0; n < 256; n++)
            {
                uint c = n;
                for (int k = 0; k < 8; k++)
                {
                    if ((c & 1u) != 0u) c = 0xEDB88320u ^ (c >> 1);
                    else c >>= 1;
                }
                tbl[n] = c;
            }
            return tbl;
        }

        public static uint Crc32Update(uint crc, byte[] buf, int offset, int count)
        {
            uint c = crc ^ 0xFFFFFFFFu;
            int end = offset + count;
            for (int i = offset; i < end; i++)
            {
                c = CrcTable[(c ^ buf[i]) & 0xFFu] ^ (c >> 8);
            }
            return c ^ 0xFFFFFFFFu;
        }

        public static uint Adler32Update(uint adler, byte[] buf, int offset, int count)
        {
            const uint MOD_ADLER = 65521u;
            uint a = adler & 0xFFFFu;
            uint b = (adler >> 16) & 0xFFFFu;
            int end = offset + count;
            int i = offset;
            while (i < end)
            {
                int chunkEnd = i + 5552;
                if (chunkEnd > end) chunkEnd = end;
                while (i < chunkEnd)
                {
                    a += buf[i++];
                    b += a;
                }
                a %= MOD_ADLER;
                b %= MOD_ADLER;
            }
            return (b << 16) | a;
        }
    }

    public class ZlibOpResult
    {
        public bool Success;
        public byte[] Data;
        public int Status;
        public int ErrorCode;
        public string WarningMessage;
        public bool NeedDictWarning;
        public bool DictMismatchWarning;
        public bool OomTriggered;
        public long OomNeededBytes;
    }

    internal class HuffmanTable
    {
        public int MaxBits;
        public int[] Counts;
        public int[] Symbols;

        public static HuffmanTable Build(int[] lengths, int offset, int count)
        {
            int[] blCount = new int[16];
            int maxBits = 0;
            for (int i = 0; i < count; i++)
            {
                int len = lengths[offset + i];
                if (len > 15) return null;
                if (len > 0)
                {
                    blCount[len]++;
                    if (len > maxBits) maxBits = len;
                }
            }
            if (maxBits == 0)
            {
                HuffmanTable empty = new HuffmanTable();
                empty.MaxBits = 0;
                empty.Counts = new int[16];
                empty.Symbols = new int[0];
                return empty;
            }
            int left = 1;
            for (int bits = 1; bits <= maxBits; bits++)
            {
                left <<= 1;
                left -= blCount[bits];
                if (left < 0) return null;
            }
            int[] offs = new int[16];
            int total = 0;
            for (int bits = 1; bits <= 15; bits++)
            {
                offs[bits] = total;
                total += blCount[bits];
            }
            int[] syms = new int[count];
            for (int sym = 0; sym < count; sym++)
            {
                int len = lengths[offset + sym];
                if (len != 0)
                {
                    syms[offs[len]++] = sym;
                }
            }
            HuffmanTable tbl = new HuffmanTable();
            tbl.MaxBits = maxBits;
            tbl.Counts = blCount;
            tbl.Symbols = syms;
            return tbl;
        }
    }

    internal class BitWriter
    {
        private List<byte> _out;
        private uint _bitBuf;
        private int _bitCnt;

        public BitWriter(List<byte> output)
        {
            _out = output;
            _bitBuf = 0;
            _bitCnt = 0;
        }

        public void WriteBits(uint val, int bits)
        {
            _bitBuf |= (val << _bitCnt);
            _bitCnt += bits;
            while (_bitCnt >= 8)
            {
                _out.Add((byte)(_bitBuf & 0xFFu));
                _bitBuf >>= 8;
                _bitCnt -= 8;
            }
        }

        public void AlignToByte()
        {
            if (_bitCnt > 0)
            {
                _out.Add((byte)(_bitBuf & 0xFFu));
                _bitBuf = 0;
                _bitCnt = 0;
            }
        }
    }

    public class PhpDeflateContext
    {
        public int EncodingMode;
        public int Level;
        public int MemoryLevel;
        public int WindowBits;
        public int Strategy;
        public byte[] Dictionary;

        private bool _headerWritten;
        private bool _finished;
        private List<byte> _pending;
        private uint _adler;
        private uint _crc;
        private uint _isize;
        private byte[] _histWin;
        private int _histLen;
        private int[] _hashHead;
        private int[] _hashVer;
        private int[] _hashPrev;
        private int _curGen;

        private static readonly int[] LenBase = new int[] { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 };
        private static readonly int[] LenExtra = new int[] { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 };
        private static readonly int[] DistBase = new int[] { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 };
        private static readonly int[] DistExtra = new int[] { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 };

        public PhpDeflateContext(int encodingMode, int level, int memoryLevel, int windowBits, int strategy, byte[] dict)
        {
            this.EncodingMode = encodingMode;
            this.Level = level;
            this.MemoryLevel = memoryLevel;
            this.WindowBits = windowBits;
            this.Strategy = strategy;
            this.Dictionary = dict;
            Reset();
        }

        private void Reset()
        {
            _headerWritten = false;
            _finished = false;
            _pending = new List<byte>();
            _adler = 1u;
            _crc = 0u;
            _isize = 0u;
            _histWin = new byte[32768];
            _histLen = 0;
            _curGen = 0;
            if (this.Dictionary != null && this.Dictionary.Length > 0)
            {
                int copyLen = this.Dictionary.Length > 32768 ? 32768 : this.Dictionary.Length;
                int srcOff = this.Dictionary.Length - copyLen;
                Buffer.BlockCopy(this.Dictionary, srcOff, _histWin, 0, copyLen);
                _histLen = copyLen;
            }
        }

        private void AppendHeader(List<byte> outBuf)
        {
            if (this.EncodingMode == ZlibConstants.ENCODING_DEFLATE)
            {
                int wBits = this.WindowBits;
                if (wBits < 8) wBits = 8;
                if (wBits > 15) wBits = 15;
                int cmf = 8 | ((wBits - 8) << 4);
                int flevel = 2;
                if (this.Level == 0) flevel = 0;
                else if (this.Level == 1 || this.Level == 2) flevel = 1;
                else if (this.Level >= 7) flevel = 3;
                int fdict = (this.Dictionary != null) ? 0x20 : 0;
                int flg = (flevel << 6) | fdict;
                int rem = (cmf * 256 + flg) % 31;
                if (rem != 0) flg += (31 - rem);
                outBuf.Add((byte)cmf);
                outBuf.Add((byte)flg);
                if (this.Dictionary != null)
                {
                    uint dictAdler = ZlibChecksums.Adler32Update(1u, this.Dictionary, 0, this.Dictionary.Length);
                    outBuf.Add((byte)((dictAdler >> 24) & 0xFFu));
                    outBuf.Add((byte)((dictAdler >> 16) & 0xFFu));
                    outBuf.Add((byte)((dictAdler >> 8) & 0xFFu));
                    outBuf.Add((byte)(dictAdler & 0xFFu));
                }
            }
            else if (this.EncodingMode == ZlibConstants.ENCODING_GZIP)
            {
                byte xfl = 0;
                if (this.Level == 9) xfl = 2;
                else if (this.Level == 1) xfl = 4;
                outBuf.Add(0x1F);
                outBuf.Add(0x8B);
                outBuf.Add(0x08);
                outBuf.Add(0x00);
                outBuf.Add(0x00);
                outBuf.Add(0x00);
                outBuf.Add(0x00);
                outBuf.Add(0x00);
                outBuf.Add(xfl);
                outBuf.Add(0x0B); // NTFS/Windows filesystem code
            }
            _headerWritten = true;
        }

        private void AppendFooter(List<byte> outBuf)
        {
            if (this.EncodingMode == ZlibConstants.ENCODING_DEFLATE)
            {
                outBuf.Add((byte)((_adler >> 24) & 0xFFu));
                outBuf.Add((byte)((_adler >> 16) & 0xFFu));
                outBuf.Add((byte)((_adler >> 8) & 0xFFu));
                outBuf.Add((byte)(_adler & 0xFFu));
            }
            else if (this.EncodingMode == ZlibConstants.ENCODING_GZIP)
            {
                outBuf.Add((byte)(_crc & 0xFFu));
                outBuf.Add((byte)((_crc >> 8) & 0xFFu));
                outBuf.Add((byte)((_crc >> 16) & 0xFFu));
                outBuf.Add((byte)((_crc >> 24) & 0xFFu));
                outBuf.Add((byte)(_isize & 0xFFu));
                outBuf.Add((byte)((_isize >> 8) & 0xFFu));
                outBuf.Add((byte)((_isize >> 16) & 0xFFu));
                outBuf.Add((byte)((_isize >> 24) & 0xFFu));
            }
        }

        private static uint ReverseBits(uint code, int len)
        {
            uint res = 0;
            for (int i = 0; i < len; i++)
            {
                res = (res << 1) | (code & 1u);
                code >>= 1;
            }
            return res;
        }

        private static void WriteFixedLiteral(BitWriter bw, int lit)
        {
            if (lit <= 143)
            {
                bw.WriteBits(ReverseBits((uint)(0x30 + lit), 8), 8);
            }
            else if (lit <= 255)
            {
                bw.WriteBits(ReverseBits((uint)(0x190 + (lit - 144)), 9), 9);
            }
            else if (lit <= 279)
            {
                bw.WriteBits(ReverseBits((uint)(lit - 256), 7), 7);
            }
            else
            {
                bw.WriteBits(ReverseBits((uint)(0xC0 + (lit - 280)), 8), 8);
            }
        }

        private void CompressWithWindowFixedHuffman(byte[] input, int offset, int count, bool isFinal, List<byte> outBuf)
        {
            if (count == 0)
            {
                if (isFinal)
                {
                    outBuf.Add(0x03);
                    outBuf.Add(0x00);
                }
                else
                {
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0xFF);
                    outBuf.Add(0xFF);
                }
                return;
            }

            // Fast path for tiny chunks (e.g., 1-byte streaming flush): avoid hashing 32KB history per byte
            if (count < 8)
            {
                BitWriter bwTiny = new BitWriter(outBuf);
                bwTiny.WriteBits(isFinal ? 1u : 0u, 1);
                bwTiny.WriteBits(1u, 2);
                for (int ti = 0; ti < count; ti++)
                {
                    WriteFixedLiteral(bwTiny, input[offset + ti]);
                }
                WriteFixedLiteral(bwTiny, 256);
                if (!isFinal)
                {
                    bwTiny.WriteBits(0u, 1);
                    bwTiny.WriteBits(0u, 2);
                    bwTiny.AlignToByte();
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0xFF);
                    outBuf.Add(0xFF);
                }
                else
                {
                    bwTiny.AlignToByte();
                }
                if (_histLen + count <= 32768)
                {
                    Buffer.BlockCopy(input, offset, _histWin, _histLen, count);
                    _histLen += count;
                }
                else
                {
                    int drop = (_histLen + count) - 32768;
                    int keep = _histLen - drop;
                    if (keep > 0) Buffer.BlockCopy(_histWin, drop, _histWin, 0, keep);
                    int addCount = count > 32768 ? 32768 : count;
                    Buffer.BlockCopy(input, offset + count - addCount, _histWin, 32768 - addCount, addCount);
                    _histLen = 32768;
                }
                return;
            }

            // Combined history + input buffer for dictionary & LZ77 backreference matching
            byte[] comb = new byte[_histLen + count];
            if (_histLen > 0) Buffer.BlockCopy(_histWin, 0, comb, 0, _histLen);
            Buffer.BlockCopy(input, offset, comb, _histLen, count);

            const int HASH_BITS = 15;
            const int HASH_SIZE = 1 << HASH_BITS;
            const int HASH_MASK = HASH_SIZE - 1;
            if (_hashHead == null)
            {
                _hashHead = new int[HASH_SIZE];
                _hashVer = new int[HASH_SIZE];
            }
            if (_hashPrev == null || _hashPrev.Length < comb.Length)
            {
                int cap = comb.Length < 65536 ? 65536 : comb.Length;
                _hashPrev = new int[cap];
            }
            _curGen++;
            if (_curGen == int.MaxValue)
            {
                Array.Clear(_hashVer, 0, HASH_SIZE);
                _curGen = 1;
            }
            int gen = _curGen;
            int[] head = _hashHead;
            int[] ver = _hashVer;
            int[] prev = _hashPrev;

            int initEnd = comb.Length - 2;
            int histScanStart = (this.Dictionary != null) ? 0 : (_histLen > 4096 && count < 512 ? _histLen - 4096 : 0);
            for (int p = histScanStart; p < _histLen && p < initEnd; p++)
            {
                int hv = ((comb[p] << 10) ^ (comb[p + 1] << 5) ^ comb[p + 2]) & HASH_MASK;
                prev[p] = (ver[hv] == gen) ? head[hv] : -1;
                ver[hv] = gen;
                head[hv] = p;
            }

            BitWriter bw = new BitWriter(outBuf);
            bw.WriteBits(isFinal ? 1u : 0u, 1); // BFINAL
            bw.WriteBits(1u, 2); // BTYPE = 01 Fixed Huffman

            int pos = _histLen;
            int end = comb.Length;
            while (pos < end)
            {
                int bestLen = 0;
                int bestDist = 0;
                if (this.Level != 0 && this.Strategy != ZlibConstants.HUFFMAN_ONLY && pos + 2 < end)
                {
                    int hv = ((comb[pos] << 10) ^ (comb[pos + 1] << 5) ^ comb[pos + 2]) & HASH_MASK;
                    int matchPos = (ver[hv] == gen) ? head[hv] : -1;
                    prev[pos] = matchPos;
                    ver[hv] = gen;
                    head[hv] = pos;
                    int chainLimit = 64;
                    int maxAvail = end - pos;
                    if (maxAvail > 258) maxAvail = 258;
                    while (matchPos >= 0 && chainLimit-- > 0)
                    {
                        int dist = pos - matchPos;
                        if (dist > 32768) break;
                        if (dist > 0)
                        {
                            int ml = 0;
                            while (ml < maxAvail && comb[matchPos + ml] == comb[pos + ml]) ml++;
                            if (ml >= 3 && ml > bestLen)
                            {
                                bestLen = ml;
                                bestDist = dist;
                                if (ml == maxAvail) break;
                            }
                        }
                        matchPos = prev[matchPos];
                    }
                }
                if (bestLen >= 3)
                {
                    // Encode length
                    int lCode = 257;
                    for (int li = LenBase.Length - 1; li >= 0; li--)
                    {
                        if (bestLen >= LenBase[li]) { lCode = 257 + li; break; }
                    }
                    int lIdx = lCode - 257;
                    WriteFixedLiteral(bw, lCode);
                    if (LenExtra[lIdx] > 0)
                    {
                        bw.WriteBits((uint)(bestLen - LenBase[lIdx]), LenExtra[lIdx]);
                    }
                    // Encode distance (5 bits reversed)
                    int dCode = 0;
                    for (int di = DistBase.Length - 1; di >= 0; di--)
                    {
                        if (bestDist >= DistBase[di]) { dCode = di; break; }
                    }
                    bw.WriteBits(ReverseBits((uint)dCode, 5), 5);
                    if (DistExtra[dCode] > 0)
                    {
                        bw.WriteBits((uint)(bestDist - DistBase[dCode]), DistExtra[dCode]);
                    }
                    // Insert skipped positions into hash table
                    int advanceEnd = pos + bestLen;
                    for (int q = pos + 1; q < advanceEnd && q + 2 < end; q++)
                    {
                        int qh = ((comb[q] << 10) ^ (comb[q + 1] << 5) ^ comb[q + 2]) & HASH_MASK;
                        prev[q] = (ver[qh] == gen) ? head[qh] : -1;
                        ver[qh] = gen;
                        head[qh] = q;
                    }
                    pos += bestLen;
                }
                else
                {
                    WriteFixedLiteral(bw, comb[pos]);
                    pos++;
                }
            }
            WriteFixedLiteral(bw, 256); // End of block

            if (!isFinal)
            {
                bw.WriteBits(0u, 1); // BFINAL = 0
                bw.WriteBits(0u, 2); // BTYPE = 00 Stored
                bw.AlignToByte();
                outBuf.Add(0x00);
                outBuf.Add(0x00);
                outBuf.Add(0xFF);
                outBuf.Add(0xFF);
            }
            else
            {
                bw.AlignToByte();
            }

            // Update sliding history
            int keepLen = comb.Length > 32768 ? 32768 : comb.Length;
            Buffer.BlockCopy(comb, comb.Length - keepLen, _histWin, 0, keepLen);
            _histLen = keepLen;
        }

        private void CompressWithNetDeflate(byte[] input, int offset, int count, bool isFinal, List<byte> outBuf)
        {
            if (count == 0)
            {
                if (isFinal)
                {
                    outBuf.Add(0x03);
                    outBuf.Add(0x00);
                }
                else
                {
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0xFF);
                    outBuf.Add(0xFF);
                }
                return;
            }
            if (this.Level == 0)
            {
                // Stored blocks (max 65535 per block)
                int p = 0;
                while (p < count)
                {
                    int blk = count - p;
                    if (blk > 65535) blk = 65535;
                    bool lastBlk = isFinal && (p + blk == count);
                    outBuf.Add((byte)(lastBlk ? 0x01 : 0x00));
                    outBuf.Add((byte)(blk & 0xFF));
                    outBuf.Add((byte)((blk >> 8) & 0xFF));
                    int nblk = (~blk) & 0xFFFF;
                    outBuf.Add((byte)(nblk & 0xFF));
                    outBuf.Add((byte)((nblk >> 8) & 0xFF));
                    for (int k = 0; k < blk; k++) outBuf.Add(input[offset + p + k]);
                    p += blk;
                }
                if (!isFinal)
                {
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0x00);
                    outBuf.Add(0xFF);
                    outBuf.Add(0xFF);
                }
                return;
            }

            // Use .NET DeflateStream for standalone compression when final and no history dependencies;
            // For multi-chunk or dictionary or non-default strategy, use FixedHuffman with window history.
            if (!isFinal || _histLen > 0)
            {
                CompressWithWindowFixedHuffman(input, offset, count, isFinal, outBuf);
                return;
            }

            CompressionLevel cLvl = (this.Level >= 1 && this.Level <= 3) ? CompressionLevel.Fastest : CompressionLevel.Optimal;
            using (MemoryStream ms = new MemoryStream())
            {
                using (DeflateStream ds = new DeflateStream(ms, cLvl, true))
                {
                    ds.Write(input, offset, count);
                }
                byte[] comp = ms.ToArray();
                outBuf.AddRange(comp);
            }
        }

        public ZlibOpResult Add(byte[] data, int flushMode)
        {
            ZlibOpResult res = new ZlibOpResult();
            res.Success = true;
            if (data == null) data = new byte[0];

            if (_finished)
            {
                if (data.Length == 0 && flushMode == ZlibConstants.FINISH)
                {
                    res.Data = new byte[0];
                    return res;
                }
                Reset();
            }

            if (data.Length > 0)
            {
                _adler = ZlibChecksums.Adler32Update(_adler, data, 0, data.Length);
                _crc = ZlibChecksums.Crc32Update(_crc, data, 0, data.Length);
                _isize = (uint)((ulong)_isize + (ulong)data.Length);
                _pending.AddRange(data);
            }

            if (flushMode == ZlibConstants.NO_FLUSH)
            {
                res.Data = new byte[0];
                return res;
            }

            List<byte> outBuf = new List<byte>();
            if (!_headerWritten)
            {
                AppendHeader(outBuf);
            }

            byte[] chunk = _pending.ToArray();
            _pending.Clear();

            bool isFinal = (flushMode == ZlibConstants.FINISH);
            if (this.Dictionary != null || this.Strategy == ZlibConstants.HUFFMAN_ONLY || this.Strategy == ZlibConstants.RLE || this.Strategy == ZlibConstants.FIXED)
            {
                CompressWithWindowFixedHuffman(chunk, 0, chunk.Length, isFinal, outBuf);
            }
            else
            {
                CompressWithNetDeflate(chunk, 0, chunk.Length, isFinal, outBuf);
            }

            if (flushMode == ZlibConstants.FULL_FLUSH && !isFinal)
            {
                _histLen = 0;
            }

            if (isFinal)
            {
                AppendFooter(outBuf);
                _finished = true;
            }

            res.Data = outBuf.ToArray();
            return res;
        }

        public static byte[] CompressOneShot(byte[] data, int encodingMode, int level)
        {
            if (data == null) data = new byte[0];
            PhpDeflateContext ctx = new PhpDeflateContext(encodingMode, level, 8, 15, 0, null);
            ZlibOpResult r = ctx.Add(data, ZlibConstants.FINISH);
            return r.Data;
        }
    }

    public class PhpInflateContext
    {
        public int EncodingMode;
        public int WindowBits;
        public byte[] Dictionary;
        public int Status;
        public int TotalIn;
        public long MemoryBudgetBytes;

        private enum WrapState
        {
            HeaderInit = 0,
            ZlibHeader = 1,
            ZlibDictId = 2,
            GzipHeader = 3,
            GzipExtraLen = 4,
            GzipExtraData = 5,
            GzipName = 6,
            GzipComment = 7,
            GzipFhcrc = 8,
            DeflateBody = 9,
            ZlibFooter = 10,
            GzipFooter = 11,
            StreamEnd = 12,
            StreamError = 13,
            AutoHeader = 14
        }

        private enum BlockStage
        {
            Header = 0,
            StoredLen = 1,
            StoredCopy = 2,
            DynCounts = 3,
            DynClen = 4,
            DynLengths = 5,
            SymLit = 6,
            SymLenExtra = 7,
            SymDist = 8,
            SymDistExtra = 9,
            SymCopy = 10
        }

        private WrapState _wrapState;
        private bool _isAutoDetect;
        private List<byte> _inBuf;
        private int _inPos;
        private uint _bitBuf;
        private int _bitCnt;

        private byte[] _win;
        private int _winPos;
        private uint _adler;
        private uint _crc;
        private uint _isize;
        private uint _expectedDictId;

        // Gzip header temp state
        private int _gzFlags;
        private int _gzSubPos;
        private int _gzExtraLen;
        private byte[] _tmp4;
        private byte[] _tmp8;
        private int _tmpIdx;

        // Inflate block state
        private bool _isFinalBlock;
        private BlockStage _blkStage;
        private int _storedRemaining;
        private int _hlit;
        private int _hdist;
        private int _hclen;
        private int[] _clenLens;
        private int _clenIdx;
        private HuffmanTable _clenTable;
        private int[] _dynLens;
        private int _dynIdx;
        private int _dynRepeatVal;
        private int _dynRepeatStep; // 0=read sym, 1=read repeat bits

        private HuffmanTable _litTable;
        private HuffmanTable _distTable;
        private int _curLitSym;
        private int _matchLen;
        private int _curDistCode;
        private int _matchDist;

        private static readonly int[] ClenOrder = new int[] { 16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15 };
        private static readonly int[] LenBase = new int[] { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 };
        private static readonly int[] LenExtra = new int[] { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 };
        private static readonly int[] DistBase = new int[] { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 };
        private static readonly int[] DistExtra = new int[] { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 };

        private static readonly HuffmanTable FixedLitTable = BuildFixedLitTable();
        private static readonly HuffmanTable FixedDistTable = BuildFixedDistTable();

        private static HuffmanTable BuildFixedLitTable()
        {
            int[] l = new int[288];
            for (int i = 0; i <= 143; i++) l[i] = 8;
            for (int i = 144; i <= 255; i++) l[i] = 9;
            for (int i = 256; i <= 279; i++) l[i] = 7;
            for (int i = 280; i <= 287; i++) l[i] = 8;
            return HuffmanTable.Build(l, 0, 288);
        }

        private static HuffmanTable BuildFixedDistTable()
        {
            int[] l = new int[32];
            for (int i = 0; i < 32; i++) l[i] = 5;
            return HuffmanTable.Build(l, 0, 32);
        }

        public PhpInflateContext(int encodingMode, int windowBits, byte[] dict)
        {
            this.EncodingMode = encodingMode;
            _isAutoDetect = (encodingMode == 0);
            this.WindowBits = windowBits;
            this.Dictionary = dict;
            this.MemoryBudgetBytes = -1;
            ResetAll();
        }

        public void ResetAll()
        {
            if (_isAutoDetect) this.EncodingMode = 0;
            _inBuf = new List<byte>();
            _inPos = 0;
            _bitBuf = 0u;
            _bitCnt = 0;
            _win = new byte[32768];
            _winPos = 0;
            _adler = 1u;
            _crc = 0u;
            _isize = 0u;
            _expectedDictId = 0u;
            this.Status = ZlibConstants.OK;
            this.TotalIn = 0;
            _tmp4 = new byte[4];
            _tmp8 = new byte[8];
            _tmpIdx = 0;
            _gzFlags = 0;
            _gzSubPos = 0;
            _gzExtraLen = 0;
            _isFinalBlock = false;
            _blkStage = BlockStage.Header;

            if (this.EncodingMode == ZlibConstants.ENCODING_RAW)
            {
                LoadDictionaryToWindow();
                _wrapState = WrapState.DeflateBody;
            }
            else if (this.EncodingMode == ZlibConstants.ENCODING_GZIP)
            {
                _wrapState = WrapState.GzipHeader;
            }
            else if (this.EncodingMode == 0)
            {
                _wrapState = WrapState.AutoHeader;
            }
            else
            {
                _wrapState = WrapState.ZlibHeader;
            }
        }

        private void LoadDictionaryToWindow()
        {
            if (this.Dictionary != null && this.Dictionary.Length > 0)
            {
                int copyLen = this.Dictionary.Length > 32768 ? 32768 : this.Dictionary.Length;
                int srcOff = this.Dictionary.Length - copyLen;
                Buffer.BlockCopy(this.Dictionary, srcOff, _win, 0, copyLen);
                _winPos = copyLen % 32768;
            }
        }

        private int BytesAvailable()
        {
            return _inBuf.Count - _inPos;
        }

        private byte ReadByteAdvance()
        {
            byte b = _inBuf[_inPos++];
            this.TotalIn++;
            return b;
        }

        private bool EnsureBits(int n)
        {
            while (_bitCnt < n)
            {
                if (_inPos >= _inBuf.Count) return false;
                _bitBuf |= ((uint)_inBuf[_inPos++]) << _bitCnt;
                _bitCnt += 8;
                this.TotalIn++;
            }
            return true;
        }

        private uint TakeBits(int n)
        {
            uint v = _bitBuf & ((1u << n) - 1u);
            _bitBuf >>= n;
            _bitCnt -= n;
            return v;
        }

        private void DiscardSubByteBits()
        {
            int drop = _bitCnt & 7;
            if (drop > 0)
            {
                _bitBuf >>= drop;
                _bitCnt -= drop;
            }
        }

        private void RewindUnusedFullBytes()
        {
            int fullBytes = _bitCnt >> 3;
            if (fullBytes > 0)
            {
                _inPos -= fullBytes;
                this.TotalIn -= fullBytes;
            }
            _bitBuf = 0u;
            _bitCnt = 0;
        }

        private bool TryDecodeSymbol(HuffmanTable tbl, out int symbol, out bool dataErr)
        {
            symbol = 0;
            dataErr = false;
            int len = 1;
            int code = 0;
            int first = 0;
            int index = 0;
            int savedPos = _inPos;
            int savedTotalIn = this.TotalIn;
            uint savedBitBuf = _bitBuf;
            int savedBitCnt = _bitCnt;

            while (len <= tbl.MaxBits)
            {
                if (!EnsureBits(1))
                {
                    _inPos = savedPos;
                    this.TotalIn = savedTotalIn;
                    _bitBuf = savedBitBuf;
                    _bitCnt = savedBitCnt;
                    return false;
                }
                code |= (int)TakeBits(1);
                int cnt = tbl.Counts[len];
                if (code - cnt < first)
                {
                    symbol = tbl.Symbols[index + (code - first)];
                    return true;
                }
                index += cnt;
                first += cnt;
                first <<= 1;
                code <<= 1;
                len++;
            }
            dataErr = true;
            return false;
        }

        private void EmitByte(byte b, List<byte> outBuf)
        {
            outBuf.Add(b);
            _win[_winPos] = b;
            _winPos = (_winPos + 1) & 32767;
        }

        private void FlushChecksums(List<byte> outBuf, int prevOutCount)
        {
            int added = outBuf.Count - prevOutCount;
            if (added > 0)
            {
                byte[] seg = new byte[added];
                outBuf.CopyTo(prevOutCount, seg, 0, added);
                if (this.EncodingMode == ZlibConstants.ENCODING_DEFLATE)
                {
                    _adler = ZlibChecksums.Adler32Update(_adler, seg, 0, added);
                }
                else if (this.EncodingMode == ZlibConstants.ENCODING_GZIP)
                {
                    _crc = ZlibChecksums.Crc32Update(_crc, seg, 0, added);
                    _isize = (uint)((ulong)_isize + (ulong)added);
                }
            }
        }

        public ZlibOpResult Add(byte[] data, int flushMode, bool concatMultiMemberGzip, int maxLength)
        {
            ZlibOpResult res = new ZlibOpResult();
            res.Success = true;
            res.Status = this.Status;
            if (data == null) data = new byte[0];

            if (_wrapState == WrapState.StreamEnd || _wrapState == WrapState.StreamError)
            {
                if (data.Length == 0 && flushMode == ZlibConstants.FINISH)
                {
                    res.Data = new byte[0];
                    res.Status = this.Status;
                    return res;
                }
                if (data.Length > 0)
                {
                    ResetAll();
                }
            }

            if (data.Length > 0)
            {
                _inBuf.AddRange(data);
            }

            List<byte> outBuf = new List<byte>();
            int checkOutBase = 0;

            while (true)
            {
                if (this.MemoryBudgetBytes > 0 && outBuf.Count > this.MemoryBudgetBytes)
                {
                    res.OomTriggered = true;
                    res.OomNeededBytes = outBuf.Count;
                    res.Success = false;
                    return res;
                }
                if (maxLength > 0 && outBuf.Count > maxLength)
                {
                    FlushChecksums(outBuf, checkOutBase);
                    this.Status = ZlibConstants.BUF_ERROR;
                    res.Success = false;
                    res.Status = ZlibConstants.BUF_ERROR;
                    res.ErrorCode = ZlibConstants.BUF_ERROR;
                    res.WarningMessage = "insufficient memory";
                    return res;
                }

                if (_wrapState == WrapState.AutoHeader)
                {
                    if (BytesAvailable() < 2)
                    {
                        if (flushMode == ZlibConstants.FINISH && BytesAvailable() == 1)
                        {
                            SetDataError(res, "data error");
                            return res;
                        }
                        break;
                    }
                    if (_inBuf[_inPos] == 0x1F && _inBuf[_inPos + 1] == 0x8B)
                    {
                        this.EncodingMode = ZlibConstants.ENCODING_GZIP;
                        _wrapState = WrapState.GzipHeader;
                    }
                    else
                    {
                        this.EncodingMode = ZlibConstants.ENCODING_DEFLATE;
                        _wrapState = WrapState.ZlibHeader;
                    }
                    continue;
                }

                if (_wrapState == WrapState.ZlibHeader)
                {
                    if (BytesAvailable() < 2) break;
                    byte cmf = _inBuf[_inPos];
                    byte flg = _inBuf[_inPos + 1];
                    if ((cmf & 0x0F) != 8 || ((cmf >> 4) + 8) > 15 || ((cmf * 256 + flg) % 31) != 0)
                    {
                        SetDataError(res, "data error");
                        return res;
                    }
                    _inPos += 2;
                    this.TotalIn += 2;
                    if ((flg & 0x20) != 0)
                    {
                        _tmpIdx = 0;
                        _wrapState = WrapState.ZlibDictId;
                    }
                    else
                    {
                        _wrapState = WrapState.DeflateBody;
                    }
                    continue;
                }

                if (_wrapState == WrapState.ZlibDictId)
                {
                    while (_tmpIdx < 4 && BytesAvailable() > 0)
                    {
                        _tmp4[_tmpIdx++] = ReadByteAdvance();
                    }
                    if (_tmpIdx < 4) break;
                    _expectedDictId = ((uint)_tmp4[0] << 24) | ((uint)_tmp4[1] << 16) | ((uint)_tmp4[2] << 8) | (uint)_tmp4[3];
                    if (this.Dictionary == null)
                    {
                        this.Status = ZlibConstants.NEED_DICT;
                        res.Success = false;
                        res.Status = ZlibConstants.NEED_DICT;
                        res.ErrorCode = ZlibConstants.NEED_DICT;
                        res.NeedDictWarning = true;
                        _wrapState = WrapState.StreamError;
                        return res;
                    }
                    uint actualId = ZlibChecksums.Adler32Update(1u, this.Dictionary, 0, this.Dictionary.Length);
                    if (actualId != _expectedDictId)
                    {
                        this.Status = ZlibConstants.DATA_ERROR;
                        res.Success = false;
                        res.Status = ZlibConstants.DATA_ERROR;
                        res.ErrorCode = ZlibConstants.DATA_ERROR;
                        res.DictMismatchWarning = true;
                        _wrapState = WrapState.StreamError;
                        return res;
                    }
                    LoadDictionaryToWindow();
                    _wrapState = WrapState.DeflateBody;
                    continue;
                }

                if (_wrapState == WrapState.GzipHeader)
                {
                    if (BytesAvailable() < 10) break;
                    if (_inBuf[_inPos] != 0x1F || _inBuf[_inPos + 1] != 0x8B || _inBuf[_inPos + 2] != 0x08)
                    {
                        SetDataError(res, "data error");
                        return res;
                    }
                    _gzFlags = _inBuf[_inPos + 3];
                    if ((_gzFlags & 0xE0) != 0)
                    {
                        SetDataError(res, "data error");
                        return res;
                    }
                    _inPos += 10;
                    this.TotalIn += 10;
                    _gzSubPos = 0;
                    _gzExtraLen = 0;
                    _wrapState = WrapState.GzipExtraLen;
                    continue;
                }

                if (_wrapState == WrapState.GzipExtraLen)
                {
                    if ((_gzFlags & 0x04) == 0) { _wrapState = WrapState.GzipName; continue; }
                    while (_gzSubPos < 2 && BytesAvailable() > 0)
                    {
                        _tmp4[_gzSubPos++] = ReadByteAdvance();
                    }
                    if (_gzSubPos < 2) break;
                    _gzExtraLen = _tmp4[0] | (_tmp4[1] << 8);
                    _wrapState = WrapState.GzipExtraData;
                    continue;
                }

                if (_wrapState == WrapState.GzipExtraData)
                {
                    while (_gzExtraLen > 0 && BytesAvailable() > 0)
                    {
                        ReadByteAdvance();
                        _gzExtraLen--;
                    }
                    if (_gzExtraLen > 0) break;
                    _wrapState = WrapState.GzipName;
                    continue;
                }

                if (_wrapState == WrapState.GzipName)
                {
                    if ((_gzFlags & 0x08) == 0) { _wrapState = WrapState.GzipComment; continue; }
                    bool doneName = false;
                    while (BytesAvailable() > 0)
                    {
                        if (ReadByteAdvance() == 0) { doneName = true; break; }
                    }
                    if (!doneName) break;
                    _wrapState = WrapState.GzipComment;
                    continue;
                }

                if (_wrapState == WrapState.GzipComment)
                {
                    if ((_gzFlags & 0x10) == 0) { _gzSubPos = 0; _wrapState = WrapState.GzipFhcrc; continue; }
                    bool doneCmt = false;
                    while (BytesAvailable() > 0)
                    {
                        if (ReadByteAdvance() == 0) { doneCmt = true; break; }
                    }
                    if (!doneCmt) break;
                    _gzSubPos = 0;
                    _wrapState = WrapState.GzipFhcrc;
                    continue;
                }

                if (_wrapState == WrapState.GzipFhcrc)
                {
                    if ((_gzFlags & 0x02) == 0) { _wrapState = WrapState.DeflateBody; continue; }
                    while (_gzSubPos < 2 && BytesAvailable() > 0)
                    {
                        ReadByteAdvance();
                        _gzSubPos++;
                    }
                    if (_gzSubPos < 2) break;
                    _wrapState = WrapState.DeflateBody;
                    continue;
                }

                if (_wrapState == WrapState.DeflateBody)
                {
                    bool bodyDone = false;
                    bool bodyErr = false;
                    bool needMore = StepDeflateBody(outBuf, maxLength, out bodyDone, out bodyErr);
                    if (bodyErr)
                    {
                        FlushChecksums(outBuf, checkOutBase);
                        SetDataError(res, "data error");
                        return res;
                    }
                    if (this.MemoryBudgetBytes > 0 && outBuf.Count > this.MemoryBudgetBytes)
                    {
                        res.OomTriggered = true;
                        res.OomNeededBytes = outBuf.Count;
                        res.Success = false;
                        return res;
                    }
                    if (maxLength > 0 && outBuf.Count > maxLength)
                    {
                        FlushChecksums(outBuf, checkOutBase);
                        this.Status = ZlibConstants.BUF_ERROR;
                        res.Success = false;
                        res.Status = ZlibConstants.BUF_ERROR;
                        res.ErrorCode = ZlibConstants.BUF_ERROR;
                        res.WarningMessage = "insufficient memory";
                        return res;
                    }
                    if (bodyDone)
                    {
                        FlushChecksums(outBuf, checkOutBase);
                        checkOutBase = outBuf.Count;
                        RewindUnusedFullBytes();
                        _tmpIdx = 0;
                        if (this.EncodingMode == ZlibConstants.ENCODING_DEFLATE)
                        {
                            _wrapState = WrapState.ZlibFooter;
                        }
                        else if (this.EncodingMode == ZlibConstants.ENCODING_GZIP)
                        {
                            _wrapState = WrapState.GzipFooter;
                        }
                        else
                        {
                            this.Status = ZlibConstants.STREAM_END;
                            _wrapState = WrapState.StreamEnd;
                            break;
                        }
                        continue;
                    }
                    if (needMore) break;
                    continue;
                }

                if (_wrapState == WrapState.ZlibFooter)
                {
                    while (_tmpIdx < 4 && BytesAvailable() > 0)
                    {
                        _tmp4[_tmpIdx++] = ReadByteAdvance();
                    }
                    if (_tmpIdx < 4) break;
                    uint expAdler = ((uint)_tmp4[0] << 24) | ((uint)_tmp4[1] << 16) | ((uint)_tmp4[2] << 8) | (uint)_tmp4[3];
                    if (expAdler != _adler)
                    {
                        SetDataError(res, "data error");
                        return res;
                    }
                    this.Status = ZlibConstants.STREAM_END;
                    _wrapState = WrapState.StreamEnd;
                    break;
                }

                if (_wrapState == WrapState.GzipFooter)
                {
                    while (_tmpIdx < 8 && BytesAvailable() > 0)
                    {
                        _tmp8[_tmpIdx++] = ReadByteAdvance();
                    }
                    if (_tmpIdx < 8) break;
                    uint expCrc = (uint)_tmp8[0] | ((uint)_tmp8[1] << 8) | ((uint)_tmp8[2] << 16) | ((uint)_tmp8[3] << 24);
                    uint expLen = (uint)_tmp8[4] | ((uint)_tmp8[5] << 8) | ((uint)_tmp8[6] << 16) | ((uint)_tmp8[7] << 24);
                    if (expCrc != _crc || expLen != _isize)
                    {
                        SetDataError(res, "data error");
                        return res;
                    }
                    if (concatMultiMemberGzip && BytesAvailable() >= 2 && _inBuf[_inPos] == 0x1F && _inBuf[_inPos + 1] == 0x8B)
                    {
                        _crc = 0u;
                        _isize = 0u;
                        _winPos = 0;
                        _blkStage = BlockStage.Header;
                        _isFinalBlock = false;
                        _wrapState = WrapState.GzipHeader;
                        continue;
                    }
                    this.Status = ZlibConstants.STREAM_END;
                    _wrapState = WrapState.StreamEnd;
                    break;
                }

                break;
            }

            FlushChecksums(outBuf, checkOutBase);

            if (flushMode == ZlibConstants.FINISH && _wrapState != WrapState.StreamEnd)
            {
                SetDataError(res, "data error");
                return res;
            }

            if (maxLength > 0 && outBuf.Count > maxLength)
            {
                this.Status = ZlibConstants.BUF_ERROR;
                res.Success = false;
                res.Status = ZlibConstants.BUF_ERROR;
                res.ErrorCode = ZlibConstants.BUF_ERROR;
                res.WarningMessage = "insufficient memory";
                return res;
            }

            if (_inPos > 8192)
            {
                _inBuf.RemoveRange(0, _inPos);
                _inPos = 0;
            }

            res.Data = outBuf.ToArray();
            res.Status = this.Status;
            return res;
        }

        private void SetDataError(ZlibOpResult res, string msg)
        {
            this.Status = ZlibConstants.DATA_ERROR;
            _wrapState = WrapState.StreamError;
            res.Success = false;
            res.Status = ZlibConstants.DATA_ERROR;
            res.ErrorCode = ZlibConstants.DATA_ERROR;
            res.WarningMessage = msg;
        }

        private bool StepDeflateBody(List<byte> outBuf, int maxLength, out bool done, out bool err)
        {
            done = false;
            err = false;
            while (true)
            {
                if (this.MemoryBudgetBytes > 0 && outBuf.Count > this.MemoryBudgetBytes)
                {
                    return false;
                }
                if (maxLength > 0 && outBuf.Count > maxLength)
                {
                    return false;
                }

                if (_blkStage == BlockStage.Header)
                {
                    if (!EnsureBits(3)) return true;
                    _isFinalBlock = (TakeBits(1) == 1u);
                    int btype = (int)TakeBits(2);
                    if (btype == 0)
                    {
                        DiscardSubByteBits();
                        _blkStage = BlockStage.StoredLen;
                    }
                    else if (btype == 1)
                    {
                        _litTable = FixedLitTable;
                        _distTable = FixedDistTable;
                        _blkStage = BlockStage.SymLit;
                    }
                    else if (btype == 2)
                    {
                        _blkStage = BlockStage.DynCounts;
                    }
                    else
                    {
                        err = true;
                        return false;
                    }
                }
                else if (_blkStage == BlockStage.StoredLen)
                {
                    if (!EnsureBits(32)) return true;
                    int len = (int)TakeBits(16);
                    int nlen = (int)TakeBits(16);
                    if (((~len) & 0xFFFF) != nlen)
                    {
                        err = true;
                        return false;
                    }
                    _storedRemaining = len;
                    _blkStage = BlockStage.StoredCopy;
                }
                else if (_blkStage == BlockStage.StoredCopy)
                {
                    RewindUnusedFullBytes();
                    while (_storedRemaining > 0 && BytesAvailable() > 0)
                    {
                        byte sb = ReadByteAdvance();
                        EmitByte(sb, outBuf);
                        _storedRemaining--;
                        if ((this.MemoryBudgetBytes > 0 && outBuf.Count > this.MemoryBudgetBytes) || (maxLength > 0 && outBuf.Count > maxLength))
                        {
                            return false;
                        }
                    }
                    if (_storedRemaining > 0) return true;
                    if (_isFinalBlock) { done = true; return false; }
                    _blkStage = BlockStage.Header;
                }
                else if (_blkStage == BlockStage.DynCounts)
                {
                    if (!EnsureBits(14)) return true;
                    _hlit = (int)TakeBits(5) + 257;
                    _hdist = (int)TakeBits(5) + 1;
                    _hclen = (int)TakeBits(4) + 4;
                    _clenLens = new int[19];
                    _clenIdx = 0;
                    _blkStage = BlockStage.DynClen;
                }
                else if (_blkStage == BlockStage.DynClen)
                {
                    while (_clenIdx < _hclen)
                    {
                        if (!EnsureBits(3)) return true;
                        _clenLens[ClenOrder[_clenIdx]] = (int)TakeBits(3);
                        _clenIdx++;
                    }
                    _clenTable = HuffmanTable.Build(_clenLens, 0, 19);
                    if (_clenTable == null) { err = true; return false; }
                    _dynLens = new int[_hlit + _hdist];
                    _dynIdx = 0;
                    _dynRepeatStep = 0;
                    _blkStage = BlockStage.DynLengths;
                }
                else if (_blkStage == BlockStage.DynLengths)
                {
                    int totalCodes = _hlit + _hdist;
                    while (_dynIdx < totalCodes)
                    {
                        if (_dynRepeatStep == 0)
                        {
                            int sym;
                            bool decErr;
                            if (!TryDecodeSymbol(_clenTable, out sym, out decErr))
                            {
                                if (decErr) { err = true; return false; }
                                return true;
                            }
                            if (sym < 16)
                            {
                                _dynLens[_dynIdx++] = sym;
                            }
                            else
                            {
                                _dynRepeatVal = sym;
                                _dynRepeatStep = 1;
                            }
                        }
                        if (_dynRepeatStep == 1)
                        {
                            int repBits = (_dynRepeatVal == 16) ? 2 : ((_dynRepeatVal == 17) ? 3 : 7);
                            if (!EnsureBits(repBits)) return true;
                            int extra = (int)TakeBits(repBits);
                            int repCount;
                            int fillVal;
                            if (_dynRepeatVal == 16)
                            {
                                if (_dynIdx == 0) { err = true; return false; }
                                fillVal = _dynLens[_dynIdx - 1];
                                repCount = 3 + extra;
                            }
                            else if (_dynRepeatVal == 17)
                            {
                                fillVal = 0;
                                repCount = 3 + extra;
                            }
                            else
                            {
                                fillVal = 0;
                                repCount = 11 + extra;
                            }
                            if (_dynIdx + repCount > totalCodes) { err = true; return false; }
                            for (int r = 0; r < repCount; r++) _dynLens[_dynIdx++] = fillVal;
                            _dynRepeatStep = 0;
                        }
                    }
                    _litTable = HuffmanTable.Build(_dynLens, 0, _hlit);
                    _distTable = HuffmanTable.Build(_dynLens, _hlit, _hdist);
                    if (_litTable == null || _distTable == null) { err = true; return false; }
                    _blkStage = BlockStage.SymLit;
                }
                else if (_blkStage == BlockStage.SymLit)
                {
                    int sym;
                    bool decErr;
                    if (!TryDecodeSymbol(_litTable, out sym, out decErr))
                    {
                        if (decErr) { err = true; return false; }
                        return true;
                    }
                    if (sym < 256)
                    {
                        EmitByte((byte)sym, outBuf);
                    }
                    else if (sym == 256)
                    {
                        if (_isFinalBlock) { done = true; return false; }
                        _blkStage = BlockStage.Header;
                    }
                    else if (sym <= 285)
                    {
                        _curLitSym = sym;
                        _blkStage = BlockStage.SymLenExtra;
                    }
                    else
                    {
                        err = true;
                        return false;
                    }
                }
                else if (_blkStage == BlockStage.SymLenExtra)
                {
                    int lIdx = _curLitSym - 257;
                    int eb = LenExtra[lIdx];
                    if (eb > 0 && !EnsureBits(eb)) return true;
                    _matchLen = LenBase[lIdx] + (eb > 0 ? (int)TakeBits(eb) : 0);
                    _blkStage = BlockStage.SymDist;
                }
                else if (_blkStage == BlockStage.SymDist)
                {
                    int dCode;
                    bool decErr;
                    if (!TryDecodeSymbol(_distTable, out dCode, out decErr))
                    {
                        if (decErr) { err = true; return false; }
                        return true;
                    }
                    if (dCode > 29) { err = true; return false; }
                    _curDistCode = dCode;
                    _blkStage = BlockStage.SymDistExtra;
                }
                else if (_blkStage == BlockStage.SymDistExtra)
                {
                    int eb = DistExtra[_curDistCode];
                    if (eb > 0 && !EnsureBits(eb)) return true;
                    _matchDist = DistBase[_curDistCode] + (eb > 0 ? (int)TakeBits(eb) : 0);
                    for (int k = 0; k < _matchLen; k++)
                    {
                        byte mb = _win[(_winPos - _matchDist) & 32767];
                        EmitByte(mb, outBuf);
                        if ((this.MemoryBudgetBytes > 0 && outBuf.Count > this.MemoryBudgetBytes) || (maxLength > 0 && outBuf.Count > maxLength))
                        {
                            // Wait: pause right here? If match exceeded OOM/maxLength, outer loop handles immediately
                            return false;
                        }
                    }
                    _blkStage = BlockStage.SymLit;
                }
            }
        }

        public static ZlibOpResult DecompressOneShot(byte[] data, int encodingMode, int maxLength, long memoryBudgetBytes)
        {
            if (data == null || data.Length == 0)
            {
                ZlibOpResult emptyErr = new ZlibOpResult();
                emptyErr.Success = false;
                emptyErr.ErrorCode = ZlibConstants.DATA_ERROR;
                emptyErr.WarningMessage = "data error";
                return emptyErr;
            }
            if (encodingMode == 0)
            {
                // zlib_decode: auto-detect gzip vs zlib vs raw
                if (data.Length >= 2 && data[0] == 0x1F && data[1] == 0x8B)
                {
                    encodingMode = ZlibConstants.ENCODING_GZIP;
                }
                else if (data.Length >= 2 && (data[0] & 0x0F) == 8 && ((data[0] * 256 + data[1]) % 31) == 0)
                {
                    encodingMode = ZlibConstants.ENCODING_DEFLATE;
                }
                else
                {
                    encodingMode = ZlibConstants.ENCODING_RAW;
                }
            }
            PhpInflateContext ctx = new PhpInflateContext(encodingMode, 15, null);
            ctx.MemoryBudgetBytes = memoryBudgetBytes;
            bool concat = (encodingMode == ZlibConstants.ENCODING_GZIP);
            return ctx.Add(data, ZlibConstants.FINISH, concat, maxLength);
        }
    }

    public class PhpGzStream
    {
        public string FilePath;
        public string Mode;
        public bool IsWriteMode;
        public int Level;
        public int Strategy;
        public long Pos;
        public bool IsEof;
        public bool IsClosed;

        private byte[] _readData;
        private MemoryStream _writeBuf;

        public static PhpGzStream Open(string resolvedPath, string mode, long memoryBudgetBytes, out string errMsg, out bool oomTriggered, out long oomNeeded)
        {
            errMsg = null;
            oomTriggered = false;
            oomNeeded = 0;

            bool isWrite = false;
            bool isAppend = false;
            bool isExcl = false;
            int level = -1;
            int strategy = 0;

            if (string.IsNullOrEmpty(mode))
            {
                errMsg = "Invalid mode";
                return null;
            }
            if (mode.IndexOf('+') >= 0)
            {
                errMsg = "PLUS_MODE";
                return null;
            }
            char c0 = mode[0];
            if (c0 == 'r') isWrite = false;
            else if (c0 == 'w') isWrite = true;
            else if (c0 == 'a') { isWrite = true; isAppend = true; }
            else if (c0 == 'x') { isWrite = true; isExcl = true; }
            else if (c0 == 'c')
            {
                errMsg = "GZOPEN_FAILED";
                return null;
            }
            else
            {
                errMsg = "Invalid mode";
                return null;
            }

            for (int i = 1; i < mode.Length; i++)
            {
                char ch = mode[i];
                if (ch >= '0' && ch <= '9') level = ch - '0';
                else if (ch == 'f') strategy = ZlibConstants.FILTERED;
                else if (ch == 'h') strategy = ZlibConstants.HUFFMAN_ONLY;
                else if (ch == 'R') strategy = ZlibConstants.RLE;
            }

            if (!isWrite)
            {
                if (!File.Exists(resolvedPath))
                {
                    errMsg = "No such file or directory";
                    return null;
                }
                byte[] fileBytes = File.ReadAllBytes(resolvedPath);
                byte[] plainBytes;
                if (fileBytes.Length >= 2 && fileBytes[0] == 0x1F && fileBytes[1] == 0x8B)
                {
                    ZlibOpResult dec = PhpInflateContext.DecompressOneShot(fileBytes, ZlibConstants.ENCODING_GZIP, 0, memoryBudgetBytes);
                    if (dec.OomTriggered)
                    {
                        oomTriggered = true;
                        oomNeeded = dec.OomNeededBytes;
                        return null;
                    }
                    if (!dec.Success)
                    {
                        // PHP gzopen on corrupted gz allows open and returns empty or plain? Wait: standard gzread handles it
                        plainBytes = new byte[0];
                    }
                    else
                    {
                        plainBytes = dec.Data;
                    }
                }
                else
                {
                    plainBytes = fileBytes;
                }
                PhpGzStream st = new PhpGzStream();
                st.FilePath = resolvedPath;
                st.Mode = mode;
                st.IsWriteMode = false;
                st.Level = level;
                st.Strategy = strategy;
                st._readData = plainBytes;
                st.Pos = 0;
                st.IsEof = false;
                st.IsClosed = false;
                return st;
            }
            else
            {
                string dir = Path.GetDirectoryName(resolvedPath);
                if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                {
                    errMsg = "No such file or directory";
                    return null;
                }
                if (isExcl && File.Exists(resolvedPath))
                {
                    errMsg = "File exists";
                    return null;
                }
                if (!isAppend && !isExcl)
                {
                    File.WriteAllBytes(resolvedPath, new byte[0]);
                }
                else if (isExcl)
                {
                    File.WriteAllBytes(resolvedPath, new byte[0]);
                }
                PhpGzStream st = new PhpGzStream();
                st.FilePath = resolvedPath;
                st.Mode = mode;
                st.IsWriteMode = true;
                st.Level = level;
                st.Strategy = strategy;
                st._writeBuf = new MemoryStream();
                st.Pos = 0;
                if (isAppend && File.Exists(resolvedPath))
                {
                    byte[] prevGz = File.ReadAllBytes(resolvedPath);
                    if (prevGz.Length >= 2 && prevGz[0] == 0x1F && prevGz[1] == 0x8B)
                    {
                        ZlibOpResult prevDec = PhpInflateContext.DecompressOneShot(prevGz, ZlibConstants.ENCODING_GZIP, 0, memoryBudgetBytes);
                        if (prevDec.Success && prevDec.Data != null)
                        {
                            st._writeBuf.Write(prevDec.Data, 0, prevDec.Data.Length);
                            st.Pos = st._writeBuf.Length;
                        }
                    }
                }
                st.IsEof = false;
                st.IsClosed = false;
                return st;
            }
        }

        public byte[] Read(int length)
        {
            if (this.IsWriteMode || this.IsClosed) return null;
            if (this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)(_readData.Length - this.Pos);
            int take = (length < avail) ? length : avail;
            byte[] buf = new byte[take];
            Buffer.BlockCopy(_readData, (int)this.Pos, buf, 0, take);
            this.Pos += take;
            if (take < length)
            {
                this.IsEof = true;
            }
            return buf;
        }

        public byte[] ReadLine(int maxLength)
        {
            if (this.IsWriteMode || this.IsClosed) return null;
            if (this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return null;
            }
            int start = (int)this.Pos;
            int limit = _readData.Length;
            if (maxLength > 0)
            {
                int m = start + (maxLength - 1);
                if (m < limit) limit = m;
            }
            int cur = start;
            while (cur < limit)
            {
                if (_readData[cur] == (byte)'\n')
                {
                    cur++;
                    break;
                }
                cur++;
            }
            int len = cur - start;
            byte[] buf = new byte[len];
            Buffer.BlockCopy(_readData, start, buf, 0, len);
            this.Pos = cur;
            if (this.Pos >= _readData.Length)
            {
                this.IsEof = true;
            }
            return buf;
        }

        public int Write(byte[] data, int maxLen)
        {
            if (!this.IsWriteMode || this.IsClosed || data == null) return 0;
            int len = data.Length;
            if (maxLen >= 0 && maxLen < len) len = maxLen;
            if (_writeBuf.Position != this.Pos)
            {
                _writeBuf.Position = this.Pos;
            }
            if (len > 0)
            {
                _writeBuf.Write(data, 0, len);
                this.Pos = _writeBuf.Position;
            }
            return len;
        }

        public int Seek(long offset, int whence)
        {
            if (this.IsClosed) return -1;
            long target;
            if (whence == 0) target = offset; // SEEK_SET
            else if (whence == 1) target = this.Pos + offset; // SEEK_CUR
            else return -1; // gzseek does not support SEEK_END (returns -1)

            if (target < 0) return -1;
            if (!this.IsWriteMode)
            {
                this.Pos = target;
                this.IsEof = false;
                return 0;
            }
            else
            {
                if (target < this.Pos) return -1; // gzseek on write stream cannot seek backward
                if (target > _writeBuf.Length)
                {
                    _writeBuf.Position = _writeBuf.Length;
                    long pad = target - _writeBuf.Length;
                    byte[] zeros = new byte[4096];
                    while (pad > 0)
                    {
                        int chunk = (pad > 4096) ? 4096 : (int)pad;
                        _writeBuf.Write(zeros, 0, chunk);
                        pad -= chunk;
                    }
                }
                _writeBuf.Position = target;
                this.Pos = target;
                return 0;
            }
        }

        public bool Rewind()
        {
            if (this.IsClosed || this.IsWriteMode) return false;
            this.Pos = 0;
            this.IsEof = false;
            return true;
        }

        public byte[] ReadToEnd()
        {
            if (this.IsWriteMode || this.IsClosed) return new byte[0];
            if (this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)(_readData.Length - this.Pos);
            byte[] buf = new byte[avail];
            Buffer.BlockCopy(_readData, (int)this.Pos, buf, 0, avail);
            this.Pos = _readData.Length;
            this.IsEof = true;
            return buf;
        }

        public bool Flush()
        {
            if (this.IsClosed || !this.IsWriteMode) return false;
            byte[] raw = _writeBuf.ToArray();
            PhpDeflateContext ctx = new PhpDeflateContext(ZlibConstants.ENCODING_GZIP, this.Level, 8, 15, this.Strategy, null);
            ZlibOpResult r = ctx.Add(raw, ZlibConstants.FINISH);
            File.WriteAllBytes(this.FilePath, r.Data);
            return true;
        }

        public bool Close()
        {
            if (this.IsClosed) return false;
            if (this.IsWriteMode)
            {
                Flush();
            }
            this.IsClosed = true;
            return true;
        }
    }
}
'@

$zlibRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.dll', 'System.IO.Compression.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.ZlibRuntime.v1' $script:ALLPhpZlibCsCode $zlibRefs
