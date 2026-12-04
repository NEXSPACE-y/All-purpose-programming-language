# Phase 3 Batch 3-16a: ext/bz2 C# 5.0 runtime core
# Compatible with both Windows PowerShell 5.1 (.NET Framework 4.8) and pwsh 7.7 (.NET 8).

$script:ALLPhpBz2CsCode = @'
using System;
using System.Collections.Generic;
using System.IO;

namespace AllPhp.Bz2Runtime
{
    public static class Bz2Constants
    {
        public const int BZ_OK = 0;
        public const int BZ_SEQUENCE_ERROR = -1;
        public const int BZ_PARAM_ERROR = -2;
        public const int BZ_MEM_ERROR = -3;
        public const int BZ_DATA_ERROR = -4;
        public const int BZ_DATA_ERROR_MAGIC = -5;
        public const int BZ_IO_ERROR = -6;
        public const int BZ_UNEXPECTED_EOF = -7;
        public const int BZ_OUTBUFF_FULL = -8;
        public const int BZ_CONFIG_ERROR = -9;

        public static string ErrStr(int code)
        {
            switch (code)
            {
                case BZ_OK: return "OK";
                case BZ_SEQUENCE_ERROR: return "SEQUENCE_ERROR";
                case BZ_PARAM_ERROR: return "PARAM_ERROR";
                case BZ_MEM_ERROR: return "MEM_ERROR";
                case BZ_DATA_ERROR: return "DATA_ERROR";
                case BZ_DATA_ERROR_MAGIC: return "DATA_ERROR_MAGIC";
                case BZ_IO_ERROR: return "IO_ERROR";
                case BZ_UNEXPECTED_EOF: return "UNEXPECTED_EOF";
                case BZ_OUTBUFF_FULL: return "OUTBUFF_FULL";
                case BZ_CONFIG_ERROR: return "CONFIG_ERROR";
                default: return "OK";
            }
        }
    }

    public sealed class PhpBz2Result
    {
        public bool Success;
        public int ErrorCode;
        public string ErrorMessage;
        public byte[] Data;
        public bool OomTriggered;
        public long OomNeededBytes;
    }

    internal static class Bz2Tables
    {
        public static readonly uint[] Crc32Table = BuildCrcTable();

        // Standard libbz2 rNums table (512 entries) for randomised blocks
        public static readonly int[] RNums = new int[512]
        {
            619, 720, 127, 481, 931, 816, 813, 233, 566, 247,
            985, 724, 205, 454, 863, 491, 741, 242, 949, 214,
            733, 851, 389, 700, 417, 12,  711, 216, 112, 920,
            647, 114, 449, 457, 214, 515, 439, 145, 400, 243,
            365, 257, 749, 543, 68,  689, 389, 878, 242, 385,
            412, 953, 833, 273, 883, 282, 54,  615, 881, 546,
            762, 253, 597, 920, 517, 738, 705, 920, 651, 111,
            730, 1,   387, 751, 724, 422, 169, 606, 371, 247,
            576, 519, 85,  363, 276, 851, 236, 984, 155, 190,
            530, 507, 402, 968, 279, 307, 634, 424, 787, 796,
            606, 580, 519, 77,  248, 789, 908, 721, 41,  887,
            615, 845, 377, 421, 281, 58,  740, 264, 28,  448,
            694, 678, 434, 415, 208, 705, 121, 938, 633, 51,
            518, 595, 444, 737, 240, 103, 938, 660, 748, 85,
            242, 133, 871, 961, 174, 57,  864, 878, 820, 927,
            538, 578, 171, 122, 497, 267, 449, 578, 34,  922,
            205, 894, 818, 861, 825, 117, 561, 962, 656, 657,
            128, 487, 399, 517, 174, 987, 239, 12,  858, 308,
            855, 123, 267, 388, 323, 306, 650, 91,  325, 98,
            880, 344, 389, 2,   915, 443, 810, 425, 181, 679,
            194, 362, 128, 768, 530, 616, 676, 360, 239, 714,
            730, 697, 323, 738, 151, 397, 419, 590, 199, 645,
            663, 531, 18,  614, 154, 179, 819, 78,  530, 82,
            530, 840, 727, 576, 161, 358, 615, 906, 510, 886,
            87,  824, 240, 120, 46,  663, 213, 623, 51,  206,
            584, 715, 727, 462, 405, 214, 602, 541, 712, 652,
            444, 148, 593, 657, 627, 362, 193, 548, 846, 237,
            497, 799, 265, 243, 999, 414, 520, 694, 880, 730,
            666, 849, 233, 342, 660, 765, 961, 709, 20,  445,
            682, 810, 534, 839, 937, 557, 206, 493, 842, 544,
            8,   690, 874, 410, 716, 976, 143, 609, 420, 426,
            987, 432, 759, 955, 934, 456, 358, 497, 899, 506,
            677, 4,   815, 955, 164, 662, 516, 764, 858, 588,
            6,   402, 754, 333, 589, 501, 139, 683, 199, 613,
            248, 403, 813, 27,  443, 19,  128, 416, 908, 358,
            615, 274, 813, 663, 925, 969, 421, 934, 340, 441,
            208, 182, 715, 651, 664, 535, 54,  648, 897, 225,
            537, 831, 393, 343, 176, 444, 649, 810, 466, 587,
            461, 204, 701, 628, 44,  495, 243, 524, 907, 174,
            176, 710, 399, 52,  373, 39,  987, 744, 853, 810,
            135, 661, 221, 37,  809, 989, 368, 635, 1,   62,
            63,  355, 535, 580, 896, 510, 7,   204, 624, 402,
            926, 761, 193, 351, 738, 224, 794, 554, 456, 350,
            647, 508, 631, 141, 644, 161, 40,  78,  853, 547,
            207, 208, 154, 530, 150, 792, 630, 128, 868, 608,
            500, 82,  299, 370, 804, 175, 135, 549, 616, 305,
            120, 64,  855, 616, 867, 711, 512, 948, 117, 113,
            126, 935, 424, 158, 738, 405, 593, 513, 455, 766,
            198, 163, 997, 439, 612, 720, 874, 17,  476, 196,
            655, 609, 154, 496, 116, 10,  710, 575, 465, 631,
            569, 476, 913, 860, 957, 519, 210, 728, 663, 276,
            855, 953
        };

        private static uint[] BuildCrcTable()
        {
            uint[] table = new uint[256];
            for (int i = 0; i < 256; i++)
            {
                uint c = (uint)i << 24;
                for (int j = 0; j < 8; j++)
                {
                    if ((c & 0x80000000U) != 0)
                        c = (c << 1) ^ 0x04C11DB7U;
                    else
                        c = (c << 1);
                }
                table[i] = c;
            }
            return table;
        }
    }

    public sealed class PhpBz2CompressContext
    {
        public readonly int BlockSize100k;
        public readonly int WorkFactor;

        private readonly int _nblockMax;
        private readonly byte[] _block;
        private readonly bool[] _inUse = new bool[256];

        private MemoryStream _outMs = new MemoryStream();
        private uint _bsBuff = 0;
        private int _bsLive = 0;
        private bool _headerWritten = false;
        private bool _finished = false;

        private int _nblock = 0;
        private int _stateInCh = 256;
        private int _stateInLen = 0;
        private uint _blockCrc = 0xFFFFFFFFU;
        private uint _combinedCrc = 0U;

        public PhpBz2CompressContext(int blockSize100k, int workFactor)
        {
            if (blockSize100k < 1 || blockSize100k > 9) blockSize100k = 4;
            if (workFactor < 0 || workFactor > 250) workFactor = 0;
            this.BlockSize100k = blockSize100k;
            this.WorkFactor = (workFactor == 0) ? 30 : workFactor;
            _nblockMax = 100000 * blockSize100k - 19;
            _block = new byte[100000 * blockSize100k + 32];
        }

        private void BsW(int n, uint v)
        {
            while (_bsLive >= 8)
            {
                _outMs.WriteByte((byte)(_bsBuff >> 24));
                _bsBuff <<= 8;
                _bsLive -= 8;
            }
            _bsBuff |= (v << (32 - _bsLive - n));
            _bsLive += n;
        }

        private void BsPutUInt32(uint u)
        {
            BsW(8, (u >> 24) & 0xFFU);
            BsW(8, (u >> 16) & 0xFFU);
            BsW(8, (u >> 8) & 0xFFU);
            BsW(8, u & 0xFFU);
        }

        private void BsFinishedWithStream()
        {
            while (_bsLive > 0)
            {
                _outMs.WriteByte((byte)(_bsBuff >> 24));
                _bsBuff <<= 8;
                _bsLive -= 8;
            }
        }

        private void EnsureHeader()
        {
            if (!_headerWritten)
            {
                BsW(8, (uint)'B');
                BsW(8, (uint)'Z');
                BsW(8, (uint)'h');
                BsW(8, (uint)('0' + this.BlockSize100k));
                _headerWritten = true;
            }
        }

        private void InitBlock()
        {
            _nblock = 0;
            _stateInCh = 256;
            _stateInLen = 0;
            _blockCrc = 0xFFFFFFFFU;
            Array.Clear(_inUse, 0, 256);
        }

        private void AddPairToBlock()
        {
            int ch = _stateInCh;
            int len = _stateInLen;
            if (len <= 0 || ch > 255) return;
            byte bch = (byte)ch;
            for (int i = 0; i < len; i++)
            {
                _blockCrc = (_blockCrc << 8) ^ Bz2Tables.Crc32Table[((_blockCrc >> 24) ^ bch) & 0xFFU];
            }
            _inUse[bch] = true;
            switch (len)
            {
                case 1:
                    _block[_nblock++] = bch;
                    break;
                case 2:
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    break;
                case 3:
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    break;
                default:
                    _inUse[len - 4] = true;
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    _block[_nblock++] = bch;
                    _block[_nblock++] = (byte)(len - 4);
                    break;
            }
        }

        private void FlushRl()
        {
            if (_stateInCh < 256 && _stateInLen > 0)
            {
                AddPairToBlock();
            }
            _stateInCh = 256;
            _stateInLen = 0;
        }

        private void EmitCurrentBlock()
        {
            EnsureHeader();
            uint finalBlockCrc = ~_blockCrc;
            _combinedCrc = ((_combinedCrc << 1) | (_combinedCrc >> 31)) ^ finalBlockCrc;

            // Block magic: 0x314159265359
            BsW(8, 0x31); BsW(8, 0x41); BsW(8, 0x59);
            BsW(8, 0x26); BsW(8, 0x53); BsW(8, 0x59);
            BsPutUInt32(finalBlockCrc);
            BsW(1, 0); // randomised = 0

            int n = _nblock;
            int origPtr = 0;
            byte[] bwtLast = PerformBwt(_block, n, out origPtr);
            BsW(8, (uint)((origPtr >> 16) & 0xFF));
            BsW(8, (uint)((origPtr >> 8) & 0xFF));
            BsW(8, (uint)(origPtr & 0xFF));

            // Mapping table (inUse16 + inUse)
            int nInUse = 0;
            byte[] seqToUnseq = new byte[256];
            byte[] unseqToSeq = new byte[256];
            bool[] inUse16 = new bool[16];
            for (int i = 0; i < 16; i++)
            {
                for (int j = 0; j < 16; j++)
                {
                    if (_inUse[i * 16 + j])
                    {
                        inUse16[i] = true;
                        seqToUnseq[nInUse] = (byte)(i * 16 + j);
                        unseqToSeq[i * 16 + j] = (byte)nInUse;
                        nInUse++;
                    }
                }
            }
            for (int i = 0; i < 16; i++) BsW(1, inUse16[i] ? 1U : 0U);
            for (int i = 0; i < 16; i++)
            {
                if (inUse16[i])
                {
                    for (int j = 0; j < 16; j++)
                    {
                        BsW(1, _inUse[i * 16 + j] ? 1U : 0U);
                    }
                }
            }

            // Generate MTF values with RUNA(0)/RUNB(1) RLE
            int eob = nInUse + 1;
            int alphaSize = nInUse + 2;
            ushort[] mtfv = new ushort[n + 2];
            int[] mtfFreq = new int[258];
            byte[] yy = new byte[256];
            for (int i = 0; i < nInUse; i++) yy[i] = (byte)i;

            int wr = 0;
            int zPend = 0;
            for (int i = 0; i < n; i++)
            {
                byte ll = unseqToSeq[bwtLast[i]];
                if (yy[0] == ll)
                {
                    zPend++;
                }
                else
                {
                    if (zPend > 0)
                    {
                        zPend--;
                        while (true)
                        {
                            if ((zPend & 1) != 0)
                            {
                                mtfv[wr++] = 1;
                                mtfFreq[1]++;
                            }
                            else
                            {
                                mtfv[wr++] = 0;
                                mtfFreq[0]++;
                            }
                            if (zPend < 2) break;
                            zPend = (zPend - 2) >> 1;
                        }
                        zPend = 0;
                    }
                    byte rtmp = yy[1];
                    yy[1] = yy[0];
                    int j = 1;
                    byte rtmp2 = ll;
                    while (rtmp != rtmp2)
                    {
                        j++;
                        byte t = rtmp;
                        rtmp = yy[j];
                        yy[j] = t;
                    }
                    yy[0] = rtmp2;
                    ushort sym = (ushort)(j + 1);
                    mtfv[wr++] = sym;
                    mtfFreq[sym]++;
                }
            }
            if (zPend > 0)
            {
                zPend--;
                while (true)
                {
                    if ((zPend & 1) != 0)
                    {
                        mtfv[wr++] = 1;
                        mtfFreq[1]++;
                    }
                    else
                    {
                        mtfv[wr++] = 0;
                        mtfFreq[0]++;
                    }
                    if (zPend < 2) break;
                    zPend = (zPend - 2) >> 1;
                }
            }
            mtfv[wr++] = (ushort)eob;
            mtfFreq[eob]++;
            int nMTF = wr;

            // sendMTFValues
            int nGroups;
            if (nMTF < 200) nGroups = 2;
            else if (nMTF < 600) nGroups = 3;
            else if (nMTF < 1200) nGroups = 4;
            else if (nMTF < 2400) nGroups = 5;
            else nGroups = 6;

            byte[][] len = new byte[6][];
            int[][] rfreq = new int[6][];
            int[][] code = new int[6][];
            for (int t = 0; t < 6; t++)
            {
                len[t] = new byte[258];
                rfreq[t] = new int[258];
                code[t] = new int[258];
            }

            // Initial coding tables seeded uniformly over frequency bands
            int nPart = nGroups;
            int remF = nMTF;
            int gs = 0;
            while (nPart > 0)
            {
                int tFreq = remF / nPart;
                int ge = gs - 1;
                int aFreq = 0;
                while (aFreq < tFreq && ge < alphaSize - 1)
                {
                    ge++;
                    aFreq += mtfFreq[ge];
                }
                if (ge > gs && nPart != nGroups && nPart != 1 && ((nGroups - nPart) % 2 == 1))
                {
                    aFreq -= mtfFreq[ge];
                    ge--;
                }
                for (int v = 0; v < alphaSize; v++)
                {
                    if (v >= gs && v <= ge) len[nPart - 1][v] = 0;
                    else len[nPart - 1][v] = 15;
                }
                nPart--;
                gs = ge + 1;
                remF -= aFreq;
            }

            int maxSelectors = (nMTF + 49) / 50 + 2;
            byte[] selector = new byte[maxSelectors];
            byte[] selectorMtf = new byte[maxSelectors];
            int nSelectors = 0;
            int[] fave = new int[6];
            int[] cost = new int[6];

            for (int iter = 0; iter < 4; iter++)
            {
                for (int t = 0; t < nGroups; t++) fave[t] = 0;
                for (int t = 0; t < nGroups; t++)
                {
                    for (int v = 0; v < alphaSize; v++) rfreq[t][v] = 0;
                }

                nSelectors = 0;
                gs = 0;
                while (gs < nMTF)
                {
                    int ge = gs + 50 - 1;
                    if (ge >= nMTF) ge = nMTF - 1;

                    for (int t = 0; t < nGroups; t++) cost[t] = 0;
                    if (nGroups == 6 && 50 == ge - gs + 1)
                    {
                        int c0 = 0, c1 = 0, c2 = 0, c3 = 0, c4 = 0, c5 = 0;
                        for (int idx = gs; idx <= ge; idx++)
                        {
                            ushort icv = mtfv[idx];
                            c0 += len[0][icv];
                            c1 += len[1][icv];
                            c2 += len[2][icv];
                            c3 += len[3][icv];
                            c4 += len[4][icv];
                            c5 += len[5][icv];
                        }
                        cost[0] = c0; cost[1] = c1; cost[2] = c2;
                        cost[3] = c3; cost[4] = c4; cost[5] = c5;
                    }
                    else
                    {
                        for (int idx = gs; idx <= ge; idx++)
                        {
                            ushort icv = mtfv[idx];
                            for (int t = 0; t < nGroups; t++) cost[t] += len[t][icv];
                        }
                    }

                    int bc = 999999999;
                    int bt = -1;
                    for (int t = 0; t < nGroups; t++)
                    {
                        if (cost[t] < bc)
                        {
                            bc = cost[t];
                            bt = t;
                        }
                    }
                    fave[bt]++;
                    selector[nSelectors++] = (byte)bt;
                    for (int idx = gs; idx <= ge; idx++)
                    {
                        rfreq[bt][mtfv[idx]]++;
                    }
                    gs = ge + 1;
                }

                for (int t = 0; t < nGroups; t++)
                {
                    HbMakeCodeLengths(len[t], rfreq[t], alphaSize, 17);
                }
            }

            // Compute MTF values for selectors
            byte[] pos = new byte[6];
            for (int i = 0; i < nGroups; i++) pos[i] = (byte)i;
            for (int i = 0; i < nSelectors; i++)
            {
                byte ll = selector[i];
                int j = 0;
                byte tmp = pos[j];
                while (ll != tmp)
                {
                    j++;
                    byte tmp2 = tmp;
                    tmp = pos[j];
                    pos[j] = tmp2;
                }
                pos[0] = tmp;
                selectorMtf[i] = (byte)j;
            }

            // Assign canonical Huffman codes
            for (int t = 0; t < nGroups; t++)
            {
                int minLen = 32;
                int maxLen = 0;
                for (int i = 0; i < alphaSize; i++)
                {
                    if (len[t][i] > maxLen) maxLen = len[t][i];
                    if (len[t][i] < minLen) minLen = len[t][i];
                }
                HbAssignCodes(code[t], len[t], minLen, maxLen, alphaSize);
            }

            // Write selectors & tables
            BsW(3, (uint)nGroups);
            BsW(15, (uint)nSelectors);
            for (int i = 0; i < nSelectors; i++)
            {
                for (int j = 0; j < selectorMtf[i]; j++) BsW(1, 1);
                BsW(1, 0);
            }
            for (int t = 0; t < nGroups; t++)
            {
                int curr = len[t][0];
                BsW(5, (uint)curr);
                for (int i = 0; i < alphaSize; i++)
                {
                    while (curr < len[t][i]) { BsW(2, 2); curr++; }
                    while (curr > len[t][i]) { BsW(2, 3); curr--; }
                    BsW(1, 0);
                }
            }

            // Write MTF data
            int selIdx = 0;
            gs = 0;
            while (gs < nMTF)
            {
                int ge = gs + 50 - 1;
                if (ge >= nMTF) ge = nMTF - 1;
                int sel = selector[selIdx++];
                byte[] selLen = len[sel];
                int[] selCode = code[sel];
                for (int i = gs; i <= ge; i++)
                {
                    ushort sym = mtfv[i];
                    BsW((int)selLen[sym], (uint)selCode[sym]);
                }
                gs = ge + 1;
            }

            InitBlock();
        }

        private static byte[] PerformBwt(byte[] block, int n, out int origPtr)
        {
            if (n <= 1)
            {
                origPtr = 0;
                byte[] single = new byte[n];
                if (n == 1) single[0] = block[0];
                return single;
            }

            int[] sa = new int[n];
            int[] rank = new int[n];
            int[] tmpRank = new int[n];
            for (int i = 0; i < n; i++)
            {
                sa[i] = i;
                rank[i] = block[i];
            }

            int[] count = new int[Math.Max(256, n)];
            int[] outSa = new int[n];

            // Initial counting sort by first byte (stability ensures cyclic tie order)
            int maxRank = 255;
            int step = 1;
            while (step < n)
            {
                // Counting sort on second key (sa[i] + step) % n
                int numBuckets = maxRank + 1;
                if (count.Length < numBuckets) count = new int[numBuckets];
                Array.Clear(count, 0, numBuckets);

                for (int i = 0; i < n; i++)
                {
                    int sec = i + step;
                    if (sec >= n) sec -= n;
                    count[rank[sec]]++;
                }
                for (int i = 1; i < numBuckets; i++) count[i] += count[i - 1];
                for (int i = n - 1; i >= 0; i--)
                {
                    int idx = sa[i];
                    int sec = idx + step;
                    if (sec >= n) sec -= n;
                    int r = rank[sec];
                    outSa[--count[r]] = idx;
                }

                // Counting sort on first key rank[outSa[i]]
                Array.Clear(count, 0, numBuckets);
                for (int i = 0; i < n; i++) count[rank[outSa[i]]]++;
                for (int i = 1; i < numBuckets; i++) count[i] += count[i - 1];
                for (int i = n - 1; i >= 0; i--)
                {
                    int idx = outSa[i];
                    int r = rank[idx];
                    sa[--count[r]] = idx;
                }

                // Recompute ranks
                tmpRank[sa[0]] = 0;
                int classes = 1;
                for (int i = 1; i < n; i++)
                {
                    int cur = sa[i];
                    int prev = sa[i - 1];
                    int cur2 = cur + step; if (cur2 >= n) cur2 -= n;
                    int prev2 = prev + step; if (prev2 >= n) prev2 -= n;
                    if (rank[cur] != rank[prev] || rank[cur2] != rank[prev2])
                    {
                        classes++;
                    }
                    tmpRank[cur] = classes - 1;
                }
                int[] swap = rank;
                rank = tmpRank;
                tmpRank = swap;
                maxRank = classes - 1;
                if (classes == n) break;
                step <<= 1;
            }
            if (maxRank + 1 < n)
            {
                int gi = 0;
                while (gi < n)
                {
                    int gj = gi + 1;
                    int rCur = rank[sa[gi]];
                    while (gj < n && rank[sa[gj]] == rCur) gj++;
                    if (gj - gi > 1)
                    {
                        Array.Sort(sa, gi, gj - gi);
                        Array.Reverse(sa, gi, gj - gi);
                    }
                    gi = gj;
                }
            }

            byte[] outBytes = new byte[n];
            origPtr = 0;
            for (int i = 0; i < n; i++)
            {
                int pos = sa[i];
                if (pos == 0) origPtr = i;
                int prevPos = pos - 1;
                if (prevPos < 0) prevPos += n;
                outBytes[i] = block[prevPos];
            }
            return outBytes;
        }

        private static void HbMakeCodeLengths(byte[] len, int[] freq, int alphaSize, int maxLen)
        {
            int[] heap = new int[260];
            int[] weight = new int[516];
            int[] parent = new int[516];

            for (int i = 0; i < alphaSize; i++)
            {
                weight[i + 1] = ((freq[i] == 0 ? 1 : freq[i]) << 8);
            }

            while (true)
            {
                int nNodes = alphaSize;
                int nHeap = 0;
                heap[0] = 0;
                weight[0] = 0;
                parent[0] = -2;

                for (int i = 1; i <= alphaSize; i++)
                {
                    parent[i] = -1;
                    nHeap++;
                    heap[nHeap] = i;
                    // UpHeap
                    int zz = nHeap;
                    int tmp = heap[zz];
                    while (weight[tmp] < weight[heap[zz >> 1]])
                    {
                        heap[zz] = heap[zz >> 1];
                        zz >>= 1;
                    }
                    heap[zz] = tmp;
                }

                while (nHeap > 1)
                {
                    int n1 = heap[1];
                    heap[1] = heap[nHeap--];
                    // DownHeap
                    int zz = 1;
                    int tmp = heap[zz];
                    while (true)
                    {
                        int yy = zz << 1;
                        if (yy > nHeap) break;
                        if (yy < nHeap && weight[heap[yy + 1]] < weight[heap[yy]]) yy++;
                        if (weight[tmp] < weight[heap[yy]]) break;
                        heap[zz] = heap[yy];
                        zz = yy;
                    }
                    heap[zz] = tmp;

                    int n2 = heap[1];
                    heap[1] = heap[nHeap--];
                    zz = 1;
                    tmp = heap[zz];
                    while (true)
                    {
                        int yy = zz << 1;
                        if (yy > nHeap) break;
                        if (yy < nHeap && weight[heap[yy + 1]] < weight[heap[yy]]) yy++;
                        if (weight[tmp] < weight[heap[yy]]) break;
                        heap[zz] = heap[yy];
                        zz = yy;
                    }
                    heap[zz] = tmp;

                    nNodes++;
                    parent[n1] = parent[n2] = nNodes;
                    int w1 = weight[n1];
                    int w2 = weight[n2];
                    int sumW = (int)((uint)(w1 & ~255) + (uint)(w2 & ~255));
                    int d1 = w1 & 255;
                    int d2 = w2 & 255;
                    weight[nNodes] = sumW | (1 + (d1 > d2 ? d1 : d2));
                    parent[nNodes] = -1;

                    nHeap++;
                    heap[nHeap] = nNodes;
                    zz = nHeap;
                    tmp = heap[zz];
                    while (weight[tmp] < weight[heap[zz >> 1]])
                    {
                        heap[zz] = heap[zz >> 1];
                        zz >>= 1;
                    }
                    heap[zz] = tmp;
                }

                bool tooLong = false;
                for (int i = 1; i <= alphaSize; i++)
                {
                    int j = 0;
                    int k = i;
                    while (parent[k] >= 0)
                    {
                        k = parent[k];
                        j++;
                    }
                    len[i - 1] = (byte)j;
                    if (j > maxLen) tooLong = true;
                }
                if (!tooLong) break;

                for (int i = 1; i <= alphaSize; i++)
                {
                    int j = weight[i] >> 8;
                    j = 1 + (j / 2);
                    weight[i] = j << 8;
                }
            }
        }

        private static void HbAssignCodes(int[] code, byte[] length, int minLen, int maxLen, int alphaSize)
        {
            int vec = 0;
            for (int n = minLen; n <= maxLen; n++)
            {
                for (int i = 0; i < alphaSize; i++)
                {
                    if (length[i] == n)
                    {
                        code[i] = vec;
                        vec++;
                    }
                }
                vec <<= 1;
            }
        }

        public byte[] Write(byte[] data)
        {
            if (_finished || data == null || data.Length == 0) return new byte[0];
            EnsureHeader();
            for (int i = 0; i < data.Length; i++)
            {
                int ch = data[i];
                if (_stateInCh == ch && _stateInLen < 255)
                {
                    _stateInLen++;
                }
                else
                {
                    if (_stateInCh < 256)
                    {
                        AddPairToBlock();
                        if (_nblock >= _nblockMax)
                        {
                            EmitCurrentBlock();
                        }
                    }
                    _stateInCh = ch;
                    _stateInLen = 1;
                }
            }
            return DrainOutBytes();
        }

        public byte[] Flush()
        {
            if (_finished) return new byte[0];
            EnsureHeader();
            FlushRl();
            if (_nblock > 0)
            {
                EmitCurrentBlock();
            }
            return DrainOutBytes();
        }

        public byte[] Finish()
        {
            if (_finished) return new byte[0];
            _finished = true;
            EnsureHeader();
            FlushRl();
            if (_nblock > 0)
            {
                EmitCurrentBlock();
            }
            // End of stream magic: 0x177245385090
            BsW(8, 0x17); BsW(8, 0x72); BsW(8, 0x45);
            BsW(8, 0x38); BsW(8, 0x50); BsW(8, 0x90);
            BsPutUInt32(_combinedCrc);
            BsFinishedWithStream();
            return DrainOutBytes();
        }

        private byte[] DrainOutBytes()
        {
            if (_outMs.Length == 0) return new byte[0];
            byte[] res = _outMs.ToArray();
            _outMs.SetLength(0);
            return res;
        }
    }

    internal sealed class Bz2BitReader
    {
        private readonly byte[] _buf;
        private int _pos;
        private uint _bsBuff = 0;
        private int _bsLive = 0;

        public Bz2BitReader(byte[] buf, int startPos)
        {
            _buf = buf ?? new byte[0];
            _pos = startPos;
        }

        public int BytePosition { get { return _pos - (_bsLive / 8); } }

        public bool TryReadBits(int n, out uint val)
        {
            val = 0;
            while (_bsLive < n)
            {
                if (_pos >= _buf.Length) return false;
                _bsBuff = (_bsBuff << 8) | _buf[_pos++];
                _bsLive += 8;
            }
            val = (_bsBuff >> (_bsLive - n)) & ((n == 32) ? 0xFFFFFFFFU : ((1U << n) - 1U));
            _bsLive -= n;
            return true;
        }

        public bool TryReadUInt32(out uint val)
        {
            uint hi, lo;
            if (!TryReadBits(16, out hi) || !TryReadBits(16, out lo))
            {
                val = 0;
                return false;
            }
            val = (hi << 16) | lo;
            return true;
        }

        public bool TryReadBit(out int bit)
        {
            if (_bsLive == 0)
            {
                if (_pos >= _buf.Length)
                {
                    bit = 0;
                    return false;
                }
                _bsBuff = (_bsBuff << 8) | _buf[_pos++];
                _bsLive = 8;
            }
            _bsLive--;
            bit = (int)((_bsBuff >> _bsLive) & 1U);
            return true;
        }

        public void AlignToByte()
        {
            int rem = _bsLive & 7;
            _bsLive -= rem;
        }

        public bool HasMoreBytes()
        {
            return _pos < _buf.Length || _bsLive >= 8;
        }
    }

    public sealed class PhpBz2DecompressContext
    {
        public readonly bool Small;
        public readonly bool Concatenated;
        public long MemoryBudgetBytes = -1;

        private List<byte> _inBuf = new List<byte>();

        public PhpBz2DecompressContext(bool small, bool concatenated)
        {
            this.Small = small;
            this.Concatenated = concatenated;
        }

        public void Reset()
        {
            _inBuf.Clear();
        }

        public PhpBz2Result Add(byte[] chunk, bool isClosing)
        {
            if (chunk != null && chunk.Length > 0)
            {
                _inBuf.AddRange(chunk);
            }
            if (!isClosing)
            {
                PhpBz2Result rWait = new PhpBz2Result();
                rWait.Success = true;
                rWait.ErrorCode = Bz2Constants.BZ_OK;
                rWait.Data = new byte[0];
                return rWait;
            }
            byte[] all = _inBuf.ToArray();
            if (all.Length == 0)
            {
                PhpBz2Result rEmpty = new PhpBz2Result();
                rEmpty.Success = true;
                rEmpty.ErrorCode = Bz2Constants.BZ_OK;
                rEmpty.Data = new byte[0];
                return rEmpty;
            }
            PhpBz2Result r = PhpBz2Codec.Decompress(all, this.Small, this.MemoryBudgetBytes, this.Concatenated);
            if (!r.Success)
            {
                if (r.ErrorCode == Bz2Constants.BZ_UNEXPECTED_EOF)
                {
                    // Truncated compressed stream on filter/EOF emits empty string without failure warning in PHP bug71263 case 2
                    r.Success = true;
                    r.ErrorCode = Bz2Constants.BZ_OK;
                    r.Data = new byte[0];
                    return r;
                }
                r.ErrorMessage = "bzip2 decompression failed";
            }
            return r;
        }
    }

    public static class PhpBz2Codec
    {
        public static PhpBz2Result Compress(byte[] data, int blockSize100k, int workFactor)
        {
            PhpBz2Result res = new PhpBz2Result();
            if (blockSize100k < 1 || blockSize100k > 9 || workFactor < 0 || workFactor > 250)
            {
                res.Success = false;
                res.ErrorCode = Bz2Constants.BZ_PARAM_ERROR;
                res.ErrorMessage = "Invalid parameter";
                return res;
            }
            PhpBz2CompressContext ctx = new PhpBz2CompressContext(blockSize100k, workFactor);
            MemoryStream ms = new MemoryStream();
            if (data != null && data.Length > 0)
            {
                byte[] p1 = ctx.Write(data);
                if (p1.Length > 0) ms.Write(p1, 0, p1.Length);
            }
            byte[] p2 = ctx.Finish();
            if (p2.Length > 0) ms.Write(p2, 0, p2.Length);
            res.Success = true;
            res.ErrorCode = Bz2Constants.BZ_OK;
            res.Data = ms.ToArray();
            return res;
        }

        public static PhpBz2Result Decompress(byte[] data, bool small, long memoryBudgetBytes, bool allowConcatenated)
        {
            PhpBz2Result res = new PhpBz2Result();
            if (data == null || data.Length < 4)
            {
                res.Success = false;
                res.ErrorCode = (data == null || data.Length == 0) ? Bz2Constants.BZ_UNEXPECTED_EOF : Bz2Constants.BZ_DATA_ERROR_MAGIC;
                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                return res;
            }

            MemoryStream outMs = new MemoryStream();
            int streamOffset = 0;

            while (streamOffset < data.Length)
            {
                if (streamOffset + 4 > data.Length)
                {
                    if (streamOffset == 0)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR_MAGIC;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    break;
                }
                if (data[streamOffset] != (byte)'B' || data[streamOffset + 1] != (byte)'Z' ||
                    data[streamOffset + 2] != (byte)'h' || data[streamOffset + 3] < (byte)'1' || data[streamOffset + 3] > (byte)'9')
                {
                    if (streamOffset == 0)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR_MAGIC;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    break;
                }

                int blockSize100k = data[streamOffset + 3] - (byte)'0';
                int maxBlockSize = 100000 * blockSize100k;
                Bz2BitReader br = new Bz2BitReader(data, streamOffset + 4);
                uint calcCombinedCrc = 0U;
                bool streamEnded = false;

                while (true)
                {
                    uint m0, m1, m2;
                    if (!br.TryReadBits(16, out m0) || !br.TryReadBits(16, out m1) || !br.TryReadBits(16, out m2))
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    // End of stream: 0x1772 0x4538 0x5090
                    if (m0 == 0x1772U && m1 == 0x4538U && m2 == 0x5090U)
                    {
                        uint storedCombinedCrc;
                        if (!br.TryReadUInt32(out storedCombinedCrc))
                        {
                            res.Success = false;
                            res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                            res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                            return res;
                        }
                        if (storedCombinedCrc != calcCombinedCrc)
                        {
                            res.Success = false;
                            res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                            res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                            return res;
                        }
                        br.AlignToByte();
                        streamOffset = br.BytePosition;
                        streamEnded = true;
                        break;
                    }

                    // Block magic: 0x3141 0x5926 0x5359
                    if (m0 != 0x3141U || m1 != 0x5926U || m2 != 0x5359U)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    uint storedBlockCrc, randBit, origPtrHi, origPtrLo, uTmp;
                    if (!br.TryReadUInt32(out storedBlockCrc) || !br.TryReadBits(1, out randBit) || !br.TryReadBits(16, out origPtrHi) || !br.TryReadBits(8, out origPtrLo))
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    int origPtr = (int)((origPtrHi << 8) | origPtrLo);
                    if (origPtr < 0 || origPtr >= maxBlockSize + 10)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    // Mapping table
                    uint inUse16Mask;
                    if (!br.TryReadBits(16, out inUse16Mask))
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    byte[] seqToUnseq = new byte[256];
                    int nInUse = 0;
                    for (int i = 0; i < 16; i++)
                    {
                        if ((inUse16Mask & (1U << (15 - i))) != 0)
                        {
                            uint rowMask;
                            if (!br.TryReadBits(16, out rowMask))
                            {
                                res.Success = false;
                                res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                            for (int j = 0; j < 16; j++)
                            {
                                if ((rowMask & (1U << (15 - j))) != 0)
                                {
                                    seqToUnseq[nInUse++] = (byte)(i * 16 + j);
                                }
                            }
                        }
                    }
                    if (nInUse == 0)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    int alphaSize = nInUse + 2;
                    uint nGroupsU, nSelectorsU;
                    if (!br.TryReadBits(3, out nGroupsU) || !br.TryReadBits(15, out nSelectorsU))
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    int nGroups = (int)nGroupsU;
                    int nSelectors = (int)nSelectorsU;
                    if (nGroups < 2 || nGroups > 6 || nSelectors < 1)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    int maxSelectors = 2 + (maxBlockSize / 50);
                    byte[] selector = new byte[Math.Max(nSelectors, 1)];
                    byte[] pos = new byte[6];
                    for (int i = 0; i < nGroups; i++) pos[i] = (byte)i;
                    for (int i = 0; i < nSelectors; i++)
                    {
                        int j = 0;
                        while (true)
                        {
                            int bit;
                            if (!br.TryReadBit(out bit))
                            {
                                res.Success = false;
                                res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                            if (bit == 0) break;
                            j++;
                            if (j >= nGroups)
                            {
                                res.Success = false;
                                res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                        }
                        if (i < maxSelectors)
                        {
                            byte tmp = pos[j];
                            while (j > 0) { pos[j] = pos[j - 1]; j--; }
                            pos[0] = tmp;
                            selector[i] = tmp;
                        }
                    }
                    if (nSelectors > maxSelectors)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    // Coding tables
                    byte[][] len = new byte[nGroups][];
                    int[] minLens = new int[nGroups];
                    int[][] limit = new int[nGroups][];
                    int[][] baseArr = new int[nGroups][];
                    int[][] perm = new int[nGroups][];

                    for (int t = 0; t < nGroups; t++)
                    {
                        len[t] = new byte[alphaSize];
                        limit[t] = new int[24];
                        baseArr[t] = new int[24];
                        perm[t] = new int[258];

                        if (!br.TryReadBits(5, out uTmp))
                        {
                            res.Success = false;
                            res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                            res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                            return res;
                        }
                        int curr = (int)uTmp;
                        for (int i = 0; i < alphaSize; i++)
                        {
                            while (true)
                            {
                                if (curr < 1 || curr > 20)
                                {
                                    res.Success = false;
                                    res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                                    res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                    return res;
                                }
                                int b0;
                                if (!br.TryReadBit(out b0))
                                {
                                    res.Success = false;
                                    res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                                    res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                    return res;
                                }
                                if (b0 == 0) break;
                                int b1;
                                if (!br.TryReadBit(out b1))
                                {
                                    res.Success = false;
                                    res.ErrorCode = Bz2Constants.BZ_UNEXPECTED_EOF;
                                    res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                    return res;
                                }
                                if (b1 == 0) curr++; else curr--;
                            }
                            len[t][i] = (byte)curr;
                        }

                        int mn = 23, mx = 0;
                        for (int i = 0; i < alphaSize; i++)
                        {
                            if (len[t][i] > mx) mx = len[t][i];
                            if (len[t][i] < mn) mn = len[t][i];
                        }
                        minLens[t] = mn;
                        HbCreateDecodeTables(limit[t], baseArr[t], perm[t], len[t], mn, mx, alphaSize);
                    }

                    // Decode MTF symbols + undo MTF into BWT buffer
                    byte[] yy = new byte[256];
                    for (int i = 0; i < 256; i++) yy[i] = (byte)i;
                    int[] unzftab = new int[256];
                    int eob = nInUse + 1;
                    byte[] ll8 = new byte[maxBlockSize];
                    int nblock = 0;

                    int groupNo = -1;
                    int groupPos = 0;
                    int nextSym = 0;
                    if (!GetMtfVal(br, selector, nSelectors, minLens, limit, baseArr, perm, ref groupNo, ref groupPos, out nextSym))
                    {
                        res.Success = false;
                        res.ErrorCode = (nextSym == -2) ? Bz2Constants.BZ_DATA_ERROR : Bz2Constants.BZ_UNEXPECTED_EOF;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    while (nextSym != eob)
                    {
                        if (nextSym == 0 || nextSym == 1)
                        {
                            int es = -1;
                            int n = 1;
                            do
                            {
                                if (nextSym == 0) es += n;
                                else if (nextSym == 1) es += 2 * n;
                                n <<= 1;
                                if (!GetMtfVal(br, selector, nSelectors, minLens, limit, baseArr, perm, ref groupNo, ref groupPos, out nextSym))
                                {
                                    res.Success = false;
                                    res.ErrorCode = (nextSym == -2) ? Bz2Constants.BZ_DATA_ERROR : Bz2Constants.BZ_UNEXPECTED_EOF;
                                    res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                    return res;
                                }
                            } while (nextSym == 0 || nextSym == 1);

                            es++;
                            byte uc = seqToUnseq[yy[0]];
                            unzftab[uc] += es;
                            if (nblock + es > maxBlockSize)
                            {
                                res.Success = false;
                                res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                            while (es > 0)
                            {
                                ll8[nblock++] = uc;
                                es--;
                            }
                        }
                        else
                        {
                            if (nblock >= maxBlockSize)
                            {
                                res.Success = false;
                                res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                            int nn = nextSym - 1;
                            byte uc = yy[nn];
                            for (int j = nn; j > 0; j--) yy[j] = yy[j - 1];
                            yy[0] = uc;
                            byte realByte = seqToUnseq[uc];
                            unzftab[realByte]++;
                            ll8[nblock++] = realByte;

                            if (!GetMtfVal(br, selector, nSelectors, minLens, limit, baseArr, perm, ref groupNo, ref groupPos, out nextSym))
                            {
                                res.Success = false;
                                res.ErrorCode = (nextSym == -2) ? Bz2Constants.BZ_DATA_ERROR : Bz2Constants.BZ_UNEXPECTED_EOF;
                                res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                                return res;
                            }
                        }
                    }

                    if (origPtr < 0 || origPtr >= nblock)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }

                    // Inverse BWT LF mapping
                    int[] cftab = new int[257];
                    cftab[0] = 0;
                    for (int i = 1; i <= 256; i++) cftab[i] = unzftab[i - 1];
                    for (int i = 1; i <= 256; i++) cftab[i] += cftab[i - 1];

                    int[] tt = new int[nblock];
                    for (int i = 0; i < nblock; i++)
                    {
                        byte uc = ll8[i];
                        tt[cftab[uc]] = i;
                        cftab[uc]++;
                    }

                    // Undo BWT + RLE1 + block CRC32
                    int tPos = tt[origPtr];
                    int nblockUsed = 0;
                    int rNToGo = 0;
                    int rTPos = 0;
                    bool isRand = (randBit != 0);
                    uint blockCrc = 0xFFFFFFFFU;

                    int nblockLimit = nblock + 1;
                    int k0 = 0;
                    if (nblockUsed < nblock)
                    {
                        k0 = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                    }
                    else
                    {
                        nblockUsed = nblockLimit;
                    }
                    int sOutLen = 0;
                    int sOutCh = k0;

                    byte[] flushBuf = new byte[4096];
                    int flushPos = 0;

                    while (nblockUsed <= nblockLimit)
                    {
                        if (sOutLen == 0)
                        {
                            if (nblockUsed >= nblockLimit) break;
                            sOutCh = k0;
                            sOutLen = 1;
                            k0 = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                            if (nblockUsed >= nblockLimit) continue;
                            if (k0 != sOutCh) continue;
                            sOutLen = 2;
                            k0 = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                            if (nblockUsed >= nblockLimit) continue;
                            if (k0 != sOutCh) continue;
                            sOutLen = 3;
                            k0 = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                            if (nblockUsed >= nblockLimit) continue;
                            if (k0 != sOutCh) continue;
                            int extra = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                            sOutLen = extra + 4;
                            k0 = GetBwtByte(ll8, tt, nblock, ref tPos, ref nblockUsed, isRand, ref rNToGo, ref rTPos);
                        }
                        else
                        {
                            // Check memory limit proactively during RLE1 expansion
                            if (memoryBudgetBytes >= 0 && (outMs.Length + flushPos + sOutLen) > memoryBudgetBytes)
                            {
                                res.Success = false;
                                res.OomTriggered = true;
                                res.OomNeededBytes = (long)(outMs.Length + flushPos + sOutLen);
                                return res;
                            }
                            byte bOut = (byte)sOutCh;
                            while (sOutLen > 0)
                            {
                                blockCrc = (blockCrc << 8) ^ Bz2Tables.Crc32Table[((blockCrc >> 24) ^ bOut) & 0xFFU];
                                flushBuf[flushPos++] = bOut;
                                if (flushPos == flushBuf.Length)
                                {
                                    outMs.Write(flushBuf, 0, flushPos);
                                    flushPos = 0;
                                }
                                sOutLen--;
                            }
                        }
                    }

                    if (flushPos > 0)
                    {
                        if (memoryBudgetBytes >= 0 && (outMs.Length + flushPos) > memoryBudgetBytes)
                        {
                            res.Success = false;
                            res.OomTriggered = true;
                            res.OomNeededBytes = (long)(outMs.Length + flushPos);
                            return res;
                        }
                        outMs.Write(flushBuf, 0, flushPos);
                    }

                    uint finalBlockCrc = ~blockCrc;
                    if (finalBlockCrc != storedBlockCrc)
                    {
                        res.Success = false;
                        res.ErrorCode = Bz2Constants.BZ_DATA_ERROR;
                        res.ErrorMessage = Bz2Constants.ErrStr(res.ErrorCode);
                        return res;
                    }
                    calcCombinedCrc = ((calcCombinedCrc << 1) | (calcCombinedCrc >> 31)) ^ finalBlockCrc;
                }

                if (!streamEnded || !allowConcatenated) break;
            }

            res.Success = true;
            res.ErrorCode = Bz2Constants.BZ_OK;
            res.Data = outMs.ToArray();
            return res;
        }

        private static int GetBwtByte(byte[] ll8, int[] tt, int nblock, ref int tPos, ref int nblockUsed, bool isRand, ref int rNToGo, ref int rTPos)
        {
            if (nblockUsed >= nblock)
            {
                nblockUsed++;
                return 0;
            }
            int k = ll8[tPos];
            tPos = tt[tPos];
            nblockUsed++;
            if (isRand)
            {
                if (rNToGo == 0)
                {
                    rNToGo = Bz2Tables.RNums[rTPos];
                    rTPos++;
                    if (rTPos == 512) rTPos = 0;
                }
                rNToGo--;
                k ^= (rNToGo == 1) ? 1 : 0;
            }
            return k;
        }

        private static bool GetMtfVal(Bz2BitReader br, byte[] selector, int nSelectors, int[] minLens, int[][] limit, int[][] baseArr, int[][] perm, ref int groupNo, ref int groupPos, out int sym)
        {
            if (groupPos == 0)
            {
                groupNo++;
                if (groupNo >= nSelectors)
                {
                    sym = -2;
                    return false;
                }
                groupPos = 50;
            }
            groupPos--;
            int gSel = selector[groupNo];
            int zn = minLens[gSel];
            uint zvecU;
            if (!br.TryReadBits(zn, out zvecU))
            {
                sym = -1;
                return false;
            }
            int zvec = (int)zvecU;
            int[] lim = limit[gSel];
            while (zvec > lim[zn])
            {
                zn++;
                if (zn > 20)
                {
                    sym = -2;
                    return false;
                }
                int b;
                if (!br.TryReadBit(out b))
                {
                    sym = -1;
                    return false;
                }
                zvec = (zvec << 1) | b;
            }
            int pIdx = zvec - baseArr[gSel][zn];
            if (pIdx < 0 || pIdx >= 258)
            {
                sym = -2;
                return false;
            }
            sym = perm[gSel][pIdx];
            return true;
        }

        private static void HbCreateDecodeTables(int[] limit, int[] baseArr, int[] perm, byte[] length, int minLen, int maxLen, int alphaSize)
        {
            int pp = 0;
            for (int i = minLen; i <= maxLen; i++)
            {
                for (int j = 0; j < alphaSize; j++)
                {
                    if (length[j] == i)
                    {
                        perm[pp++] = j;
                    }
                }
            }
            for (int i = 0; i < 23; i++) baseArr[i] = 0;
            for (int i = 0; i < alphaSize; i++) baseArr[length[i] + 1]++;
            for (int i = 1; i < 23; i++) baseArr[i] += baseArr[i - 1];
            for (int i = 0; i < 23; i++) limit[i] = 0;
            int vec = 0;
            for (int i = minLen; i <= maxLen; i++)
            {
                vec += (baseArr[i + 1] - baseArr[i]);
                limit[i] = vec - 1;
                vec <<= 1;
            }
            for (int i = minLen + 1; i <= maxLen; i++)
            {
                baseArr[i] = ((limit[i - 1] + 1) << 1) - baseArr[i];
            }
        }
    }

    public sealed class PhpBz2Stream
    {
        public string FilePath;
        public bool IsWriteMode;
        public bool IsClosed;
        public bool IsEof;
        public long Pos;
        public int LastErrno;
        public string LastErrStr = "OK";

        private byte[] _rawFileBytes;
        private byte[] _readData;
        private bool _readInitialized;
        private MemoryStream _writeBuf;

        private PhpBz2Stream() { }

        public static PhpBz2Stream OpenFile(string path, bool isWrite, out string openErr)
        {
            openErr = null;
            PhpBz2Stream st = new PhpBz2Stream();
            st.FilePath = path;
            st.IsWriteMode = isWrite;
            st.IsClosed = false;
            st.IsEof = false;
            st.Pos = 0;
            st.LastErrno = Bz2Constants.BZ_OK;
            st.LastErrStr = "OK";

            if (isWrite)
            {
                try
                {
                    string dir = Path.GetDirectoryName(path);
                    if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                    {
                        openErr = "No such file or directory";
                        return null;
                    }
                    // Verify writable immediately and truncate
                    using (FileStream fs = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.ReadWrite)) { }
                    st._writeBuf = new MemoryStream();
                    return st;
                }
                catch (Exception ex)
                {
                    openErr = ex.Message;
                    return null;
                }
            }
            else
            {
                try
                {
                    if (!File.Exists(path))
                    {
                        openErr = "No such file or directory";
                        return null;
                    }
                    using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                    {
                        byte[] buf = new byte[fs.Length];
                        int off = 0;
                        while (off < buf.Length)
                        {
                            int n = fs.Read(buf, off, buf.Length - off);
                            if (n <= 0) break;
                            off += n;
                        }
                        if (off != buf.Length) Array.Resize(ref buf, off);
                        st._rawFileBytes = buf;
                    }
                    st._readInitialized = false;
                    return st;
                }
                catch (Exception ex)
                {
                    openErr = ex.Message;
                    return null;
                }
            }
        }

        private bool EnsureReadDecoded()
        {
            if (_readInitialized) return this.LastErrno == Bz2Constants.BZ_OK;
            _readInitialized = true;
            if (_rawFileBytes == null || _rawFileBytes.Length == 0)
            {
                _readData = new byte[0];
                this.LastErrno = Bz2Constants.BZ_OK;
                this.LastErrStr = "OK";
                return true;
            }
            PhpBz2Result r = PhpBz2Codec.Decompress(_rawFileBytes, false, -1, true);
            if (!r.Success)
            {
                this.LastErrno = r.ErrorCode;
                this.LastErrStr = Bz2Constants.ErrStr(r.ErrorCode);
                _readData = null;
                this.IsEof = true;
                return false;
            }
            _readData = r.Data ?? new byte[0];
            this.LastErrno = Bz2Constants.BZ_OK;
            this.LastErrStr = "OK";
            return true;
        }

        public byte[] Read(int length)
        {
            if (this.IsClosed || this.IsWriteMode) return null;
            if (!EnsureReadDecoded()) return null;
            if (length == 0) return new byte[0];
            if (_readData == null || this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)Math.Min((long)length, (long)(_readData.Length - this.Pos));
            byte[] outB = new byte[avail];
            Buffer.BlockCopy(_readData, (int)this.Pos, outB, 0, avail);
            this.Pos += avail;
            if (this.Pos >= _readData.Length) this.IsEof = true;
            return outB;
        }

        public byte[] ReadLine(int length, bool hasLimit)
        {
            if (this.IsClosed || this.IsWriteMode) return null;
            if (!EnsureReadDecoded()) return null;
            if (_readData == null || this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return null;
            }
            int start = (int)this.Pos;
            int maxEnd = _readData.Length;
            if (hasLimit && length > 1)
            {
                int lim = start + (length - 1);
                if (lim < maxEnd) maxEnd = lim;
            }
            int end = start;
            while (end < maxEnd)
            {
                if (_readData[end] == (byte)'\n')
                {
                    end++;
                    break;
                }
                end++;
            }
            int take = end - start;
            byte[] outB = new byte[take];
            if (take > 0) Buffer.BlockCopy(_readData, start, outB, 0, take);
            this.Pos = end;
            if (this.Pos >= _readData.Length) this.IsEof = true;
            return outB;
        }

        public byte[] ReadToEnd()
        {
            if (this.IsClosed || this.IsWriteMode) return new byte[0];
            if (!EnsureReadDecoded()) return new byte[0];
            if (_readData == null || this.Pos >= _readData.Length)
            {
                this.IsEof = true;
                return new byte[0];
            }
            int avail = (int)(_readData.Length - this.Pos);
            byte[] outB = new byte[avail];
            Buffer.BlockCopy(_readData, (int)this.Pos, outB, 0, avail);
            this.Pos = _readData.Length;
            this.IsEof = true;
            return outB;
        }

        public int Write(byte[] data, int maxLen, bool hasMaxLen)
        {
            if (this.IsClosed || !this.IsWriteMode) return 0;
            if (data == null || data.Length == 0) return 0;
            int len = hasMaxLen ? Math.Min(maxLen, data.Length) : data.Length;
            if (len <= 0) return 0;
            _writeBuf.Write(data, 0, len);
            this.Pos += len;
            return len;
        }

        public int Seek(long offset, int whence)
        {
            if (this.IsClosed) return -1;
            if (this.IsWriteMode)
            {
                if (whence == 1 && offset == 0) return 0;
                return -1;
            }
            if (!EnsureReadDecoded()) return -1;
            long total = (_readData != null) ? (long)_readData.Length : 0L;
            long target;
            if (whence == 0) target = offset;
            else if (whence == 1) target = this.Pos + offset;
            else target = total + offset;
            if (target < 0) return -1;
            this.Pos = target;
            this.IsEof = (this.Pos >= total);
            return 0;
        }

        public bool Rewind()
        {
            return Seek(0, 0) == 0;
        }

        public bool Flush()
        {
            if (this.IsClosed || !this.IsWriteMode) return false;
            byte[] raw = (_writeBuf != null) ? _writeBuf.ToArray() : new byte[0];
            PhpBz2Result r = PhpBz2Codec.Compress(raw, 4, 0);
            if (!r.Success)
            {
                this.LastErrno = r.ErrorCode;
                this.LastErrStr = Bz2Constants.ErrStr(r.ErrorCode);
                return false;
            }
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

$bz2Refs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.Bz2Runtime.v1' $script:ALLPhpBz2CsCode $bz2Refs
