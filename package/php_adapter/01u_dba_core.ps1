# Phase 3 Batch 3-27: ext/dba runtime core (C# 5.0 zero-dependency implementation)
# Handlers: cdb, cdb_make, inifile, flatfile
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpDbaCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace AllPhp.DbaCore
{
    public sealed class DbaByteSpan
    {
        public bool Found;
        public byte[] Data;
    }

    internal sealed class CdbBucketEntry
    {
        public uint Hash;
        public uint Pos;
        public CdbBucketEntry(uint h, uint p) { Hash = h; Pos = p; }
    }

    internal sealed class IniLineEntry
    {
        public byte[] Group;
        public byte[] Name;
        public byte[] Value;
        public bool IsGroupHeader;
    }

    public sealed class DbaHandle
    {
        public string Handler;
        public string FilePath;
        public string LockFilePath;
        public char ModeChar;   // r, w, c, n
        public char LockChar;   // l, d, -
        public bool IsReadOnly;
        public bool IsWriteOnly;
        public bool Closed;
        public bool IsPersistent;

        // Iteration state for firstkey/nextkey
        internal long FlatCursorOffset;
        internal long CdbCursorOffset;
        internal long CdbEodOffset;
        internal byte[] CdbRawBytes;
        internal int IniIterIndex;

        // Skip=-1 stateful cursor for inifile (bug70825)
        internal byte[] IniLastSkipGroup;
        internal byte[] IniLastSkipName;
        internal int IniLastSkipMatchIndex;

        // cdb / cdb_make writer buffer/state
        internal List<byte[]> CdbMakeKeys;
        internal List<byte[]> CdbMakeVals;
        internal List<CdbBucketEntry>[] CdbMakeBuckets;
        internal uint CdbMakePos;

        // inifile in-memory model
        internal List<IniLineEntry> IniLines;
        internal bool IniDirty;
    }

    public static class DbaOps
    {
        private const FileShare AllShare = FileShare.ReadWrite | FileShare.Delete;

        public static uint CdbHash(byte[] buf, int offset, int len)
        {
            uint h = 5381;
            for (int i = 0; i < len; i++)
            {
                h = unchecked(((h << 5) + h) ^ (uint)buf[offset + i]);
            }
            return h;
        }

        public static byte[][] KeySplit(byte[] key)
        {
            if (key == null) return new byte[][] { new byte[0], new byte[0] };
            if (key.Length > 0 && key[0] == (byte)'[')
            {
                int closeIdx = -1;
                for (int i = 1; i < key.Length; i++)
                {
                    if (key[i] == (byte)']')
                    {
                        closeIdx = i;
                        break;
                    }
                }
                if (closeIdx >= 0)
                {
                    byte[] g = new byte[closeIdx - 1];
                    if (g.Length > 0) Buffer.BlockCopy(key, 1, g, 0, g.Length);
                    int nLen = key.Length - (closeIdx + 1);
                    byte[] n = new byte[nLen];
                    if (nLen > 0) Buffer.BlockCopy(key, closeIdx + 1, n, 0, nLen);
                    return new byte[][] { g, n };
                }
            }
            byte[] copy = new byte[key.Length];
            if (key.Length > 0) Buffer.BlockCopy(key, 0, copy, 0, key.Length);
            return new byte[][] { new byte[0], copy };
        }

        private static bool BytesEqual(byte[] a, byte[] b)
        {
            if (a == null || b == null) return a == b;
            if (a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++)
            {
                if (a[i] != b[i]) return false;
            }
            return true;
        }

        private static bool BytesEqualSpan(byte[] buf, int off, int len, byte[] target)
        {
            if (target == null || len != target.Length) return false;
            for (int i = 0; i < len; i++)
            {
                if (buf[off + i] != target[i]) return false;
            }
            return true;
        }

        private static uint ReadUInt32LE(byte[] buf, int off)
        {
            return (uint)buf[off]
                | ((uint)buf[off + 1] << 8)
                | ((uint)buf[off + 2] << 16)
                | ((uint)buf[off + 3] << 24);
        }

        private static void WriteUInt32LE(Stream s, uint v)
        {
            s.WriteByte((byte)(v & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
            s.WriteByte((byte)((v >> 16) & 0xFF));
            s.WriteByte((byte)((v >> 24) & 0xFF));
        }

        private static byte[] ReadAllBytesShared(string path)
        {
            if (!File.Exists(path)) return new byte[0];
            using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, AllShare))
            {
                int len = (int)fs.Length;
                byte[] buf = new byte[len];
                int read = 0;
                while (read < len)
                {
                    int n = fs.Read(buf, read, len - read);
                    if (n <= 0) break;
                    read += n;
                }
                return buf;
            }
        }

        private static void WriteAllBytesShared(string path, byte[] data)
        {
            using (FileStream fs = new FileStream(path, FileMode.OpenOrCreate, FileAccess.Write, AllShare))
            {
                fs.SetLength(0);
                if (data.Length > 0) fs.Write(data, 0, data.Length);
                fs.Flush();
            }
        }

        public static DbaHandle Open(
            string handler,
            string resolvedPath,
            char modeChar,
            char lockChar,
            bool testLock,
            bool persistent,
            out string failKind,
            out string failDetail)
        {
            failKind = null;
            failDetail = null;

            bool isRo = (modeChar == 'r');
            bool isWo = (handler == "cdb_make") || (handler == "cdb" && modeChar == 'n');

            if (handler == "cdb" && modeChar != 'r' && modeChar != 'n')
            {
                failKind = "driver";
                failDetail = "Update operations are not supported";
                return null;
            }
            if (handler == "cdb_make" && modeChar != 'n')
            {
                failKind = "driver";
                failDetail = (modeChar == 'r') ? "Read operations are not supported" : "Only creation/truncation mode is supported";
                return null;
            }

            if (modeChar == 'r' || modeChar == 'w')
            {
                if (!File.Exists(resolvedPath))
                {
                    failKind = "stream";
                    failDetail = "No such file or directory";
                    return null;
                }
            }
            else
            {
                string parentDir = Path.GetDirectoryName(resolvedPath);
                if (!string.IsNullOrEmpty(parentDir) && !Directory.Exists(parentDir))
                {
                    failKind = "stream";
                    failDetail = "No such file or directory";
                    return null;
                }
            }

            DbaHandle h = new DbaHandle();
            h.Handler = handler;
            h.FilePath = resolvedPath;
            h.ModeChar = modeChar;
            h.LockChar = lockChar;
            h.IsReadOnly = isRo;
            h.IsWriteOnly = isWo;
            h.IsPersistent = persistent;
            h.LockFilePath = (lockChar == 'l') ? (resolvedPath + ".lck") : (lockChar == 'd' ? resolvedPath : null);

            if (lockChar == 'l' && !string.IsNullOrEmpty(h.LockFilePath))
            {
                try
                {
                    if (!File.Exists(h.LockFilePath))
                    {
                        using (FileStream lfs = new FileStream(h.LockFilePath, FileMode.OpenOrCreate, FileAccess.Write, AllShare)) { }
                    }
                }
                catch { }
            }

            try
            {
                if (modeChar == 'n')
                {
                    using (FileStream fs = new FileStream(resolvedPath, FileMode.OpenOrCreate, FileAccess.Write, AllShare))
                    {
                        fs.SetLength(0);
                    }
                }
                else if (modeChar == 'c')
                {
                    if (!File.Exists(resolvedPath))
                    {
                        using (FileStream fs = new FileStream(resolvedPath, FileMode.OpenOrCreate, FileAccess.Write, AllShare)) { }
                    }
                }
            }
            catch (Exception ex)
            {
                failKind = "stream";
                failDetail = ex.Message;
                return null;
            }

            try
            {
                if (handler == "cdb" && modeChar == 'r')
                {
                    byte[] raw = ReadAllBytesShared(resolvedPath);
                    if (raw.Length < 2048)
                    {
                        failKind = "driver";
                        failDetail = "Invalid CDB database";
                        return null;
                    }
                    h.CdbRawBytes = raw;
                    uint minTable = (uint)raw.Length;
                    for (int i = 0; i < 256; i++)
                    {
                        uint tPos = ReadUInt32LE(raw, i * 8);
                        if (tPos >= 2048 && tPos < minTable)
                        {
                            minTable = tPos;
                        }
                    }
                    h.CdbEodOffset = minTable;
                    h.CdbCursorOffset = 2048;
                }
                else if (handler == "cdb_make" || (handler == "cdb" && modeChar == 'n'))
                {
                    h.CdbMakeKeys = new List<byte[]>();
                    h.CdbMakeVals = new List<byte[]>();
                    h.CdbMakeBuckets = new List<CdbBucketEntry>[256];
                    for (int i = 0; i < 256; i++) h.CdbMakeBuckets[i] = new List<CdbBucketEntry>();
                    h.CdbMakePos = 2048;
                }
                else if (handler == "inifile")
                {
                    LoadIniFile(h);
                }
                else if (handler == "flatfile")
                {
                    h.FlatCursorOffset = 0;
                }
            }
            catch (Exception ex)
            {
                failKind = "driver";
                failDetail = ex.Message;
                return null;
            }

            return h;
        }

        public static void Close(DbaHandle h)
        {
            if (h == null || h.Closed) return;
            try
            {
                if (h.Handler == "cdb_make" || (h.Handler == "cdb" && h.IsWriteOnly))
                {
                    FlushCdbMake(h);
                }
                else if (h.Handler == "inifile" && !h.IsReadOnly && h.IniDirty)
                {
                    SaveIniFile(h);
                }
            }
            finally
            {
                h.Closed = true;
            }
        }

        public static bool Sync(DbaHandle h)
        {
            if (h == null || h.Closed) return false;
            if (h.Handler == "inifile" && !h.IsReadOnly && h.IniDirty)
            {
                SaveIniFile(h);
            }
            return true;
        }

        public static bool Optimize(DbaHandle h)
        {
            if (h == null || h.Closed) return false;
            if (h.IsReadOnly) return true;
            if (h.Handler == "inifile" && h.IniDirty)
            {
                SaveIniFile(h);
            }
            return true;
        }

        // ==================== CDB_MAKE & CDB ====================

        private static void FlushCdbMake(DbaHandle h)
        {
            uint eod = h.CdbMakePos;
            uint[] tablePos = new uint[256];
            uint[] tableSlots = new uint[256];
            byte[] emptyHeader = new byte[2048];

            using (FileStream targetStream = new FileStream(h.FilePath, FileMode.OpenOrCreate, FileAccess.Write, AllShare))
            {
                targetStream.SetLength(0);
                targetStream.Write(emptyHeader, 0, 2048);
                for (int i = 0; i < h.CdbMakeKeys.Count; i++)
                {
                    byte[] k = h.CdbMakeKeys[i];
                    byte[] v = h.CdbMakeVals[i];
                    WriteUInt32LE(targetStream, (uint)k.Length);
                    WriteUInt32LE(targetStream, (uint)v.Length);
                    if (k.Length > 0) targetStream.Write(k, 0, k.Length);
                    if (v.Length > 0) targetStream.Write(v, 0, v.Length);
                }

                uint curPos = eod;
                for (int b = 0; b < 256; b++)
                {
                    List<CdbBucketEntry> bucket = h.CdbMakeBuckets[b];
                    uint cnt = (uint)bucket.Count;
                    uint nslots = cnt * 2;
                    tablePos[b] = curPos;
                    tableSlots[b] = nslots;
                    if (nslots > 0)
                    {
                        uint[] slotH = new uint[nslots];
                        uint[] slotP = new uint[nslots];
                        for (int j = 0; j < bucket.Count; j++)
                        {
                            CdbBucketEntry ent = bucket[j];
                            uint idx = (ent.Hash >> 8) % nslots;
                            while (slotP[idx] != 0)
                            {
                                idx++;
                                if (idx == nslots) idx = 0;
                            }
                            slotH[idx] = ent.Hash;
                            slotP[idx] = ent.Pos;
                        }
                        for (uint s = 0; s < nslots; s++)
                        {
                            WriteUInt32LE(targetStream, slotH[s]);
                            WriteUInt32LE(targetStream, slotP[s]);
                        }
                        curPos += nslots * 8;
                    }
                }

                targetStream.Seek(0, SeekOrigin.Begin);
                for (int b = 0; b < 256; b++)
                {
                    WriteUInt32LE(targetStream, tablePos[b]);
                    WriteUInt32LE(targetStream, tableSlots[b]);
                }
                targetStream.Flush();
            }
        }

        private static DbaByteSpan CdbFetch(DbaHandle h, byte[] key, int skip)
        {
            DbaByteSpan res = new DbaByteSpan();
            byte[] raw = h.CdbRawBytes;
            if (raw == null || raw.Length < 2048 || key == null) return res;
            if (skip < 0) skip = 0;

            uint kh = CdbHash(key, 0, key.Length);
            int b = (int)(kh & 255);
            uint tPos = ReadUInt32LE(raw, b * 8);
            uint nSlots = ReadUInt32LE(raw, b * 8 + 4);
            if (nSlots == 0 || (long)tPos + (long)nSlots * 8L > raw.Length) return res;

            uint slot = (kh >> 8) % nSlots;
            int foundCount = 0;
            for (uint step = 0; step < nSlots; step++)
            {
                long sOff = (long)tPos + (long)slot * 8L;
                uint sh = ReadUInt32LE(raw, (int)sOff);
                uint sp = ReadUInt32LE(raw, (int)sOff + 4);
                if (sp == 0) break;
                if (sh == kh && (long)sp + 8L <= raw.Length)
                {
                    uint kl = ReadUInt32LE(raw, (int)sp);
                    uint vl = ReadUInt32LE(raw, (int)sp + 4);
                    if ((long)sp + 8L + (long)kl + (long)vl <= raw.Length &&
                        BytesEqualSpan(raw, (int)sp + 8, (int)kl, key))
                    {
                        if (foundCount == skip)
                        {
                            byte[] val = new byte[vl];
                            if (vl > 0) Buffer.BlockCopy(raw, (int)sp + 8 + (int)kl, val, 0, (int)vl);
                            res.Found = true;
                            res.Data = val;
                            return res;
                        }
                        foundCount++;
                    }
                }
                slot++;
                if (slot == nSlots) slot = 0;
            }
            return res;
        }

        private static DbaByteSpan CdbFirstOrNextKey(DbaHandle h, bool isFirst)
        {
            DbaByteSpan res = new DbaByteSpan();
            byte[] raw = h.CdbRawBytes;
            if (raw == null || raw.Length < 2048) return res;
            if (isFirst) h.CdbCursorOffset = 2048;

            long off = h.CdbCursorOffset;
            if (off < 2048 || off + 8 > h.CdbEodOffset || off + 8 > raw.Length) return res;

            uint kl = ReadUInt32LE(raw, (int)off);
            uint vl = ReadUInt32LE(raw, (int)off + 4);
            long recEnd = off + 8L + (long)kl + (long)vl;
            if (recEnd > h.CdbEodOffset || recEnd > raw.Length) return res;

            byte[] key = new byte[kl];
            if (kl > 0) Buffer.BlockCopy(raw, (int)off + 8, key, 0, (int)kl);
            h.CdbCursorOffset = recEnd;
            res.Found = true;
            res.Data = key;
            return res;
        }

        // ==================== FLATFILE ====================

        private static bool TryParseLengthLine(byte[] raw, ref int pos, out int len)
        {
            len = 0;
            if (pos >= raw.Length) return false;
            int nl = Array.IndexOf(raw, (byte)'\n', pos);
            if (nl < 0) return false;
            int lineLen = nl - pos;
            if (lineLen <= 0 || lineLen > 12) return false;
            long val = 0;
            for (int i = pos; i < nl; i++)
            {
                byte c = raw[i];
                if (c < (byte)'0' || c > (byte)'9') return false;
                val = val * 10 + (c - (byte)'0');
                if (val > int.MaxValue) return false;
            }
            if (nl + 1 + val > raw.Length) return false;
            pos = nl + 1;
            len = (int)val;
            return true;
        }

        private static bool TryReadFlatRecord(byte[] raw, ref int pos, out int keyStart, out int keyLen, out int valStart, out int valLen)
        {
            keyStart = 0; keyLen = 0; valStart = 0; valLen = 0;
            int p = pos;
            int kl;
            if (!TryParseLengthLine(raw, ref p, out kl)) return false;
            int ks = p;
            p += kl;
            int vl;
            if (!TryParseLengthLine(raw, ref p, out vl)) return false;
            int vs = p;
            p += vl;
            pos = p;
            keyStart = ks;
            keyLen = kl;
            valStart = vs;
            valLen = vl;
            return true;
        }

        private static DbaByteSpan FlatFetch(DbaHandle h, byte[] key)
        {
            DbaByteSpan res = new DbaByteSpan();
            byte[] raw = ReadAllBytesShared(h.FilePath);
            int pos = 0;
            int ks, kl, vs, vl;
            while (TryReadFlatRecord(raw, ref pos, out ks, out kl, out vs, out vl))
            {
                if (BytesEqualSpan(raw, ks, kl, key))
                {
                    byte[] val = new byte[vl];
                    if (vl > 0) Buffer.BlockCopy(raw, vs, val, 0, vl);
                    res.Found = true;
                    res.Data = val;
                    return res;
                }
            }
            return res;
        }

        private static DbaByteSpan FlatFirstOrNextKey(DbaHandle h, bool isFirst)
        {
            DbaByteSpan res = new DbaByteSpan();
            byte[] raw = ReadAllBytesShared(h.FilePath);
            if (isFirst) h.FlatCursorOffset = 0;
            int pos = (int)h.FlatCursorOffset;
            int ks, kl, vs, vl;
            if (!TryReadFlatRecord(raw, ref pos, out ks, out kl, out vs, out vl))
            {
                return res;
            }
            h.FlatCursorOffset = pos;
            byte[] k = new byte[kl];
            if (kl > 0) Buffer.BlockCopy(raw, ks, k, 0, kl);
            res.Found = true;
            res.Data = k;
            return res;
        }

        private static bool FlatInsert(DbaHandle h, byte[] key, byte[] val)
        {
            if (FlatFetch(h, key).Found) return false;
            byte[] raw = ReadAllBytesShared(h.FilePath);
            byte[] kLenB = Encoding.ASCII.GetBytes(key.Length.ToString() + "\n");
            byte[] vLenB = Encoding.ASCII.GetBytes(val.Length.ToString() + "\n");
            byte[] next = new byte[raw.Length + kLenB.Length + key.Length + vLenB.Length + val.Length];
            int p = 0;
            if (raw.Length > 0) { Buffer.BlockCopy(raw, 0, next, p, raw.Length); p += raw.Length; }
            Buffer.BlockCopy(kLenB, 0, next, p, kLenB.Length); p += kLenB.Length;
            if (key.Length > 0) { Buffer.BlockCopy(key, 0, next, p, key.Length); p += key.Length; }
            Buffer.BlockCopy(vLenB, 0, next, p, vLenB.Length); p += vLenB.Length;
            if (val.Length > 0) { Buffer.BlockCopy(val, 0, next, p, val.Length); }
            WriteAllBytesShared(h.FilePath, next);
            return true;
        }

        private static bool FlatDelete(DbaHandle h, byte[] key)
        {
            byte[] raw = ReadAllBytesShared(h.FilePath);
            int pos = 0;
            int ks, kl, vs, vl;
            bool deleted = false;
            MemoryStream ms = new MemoryStream();
            while (TryReadFlatRecord(raw, ref pos, out ks, out kl, out vs, out vl))
            {
                if (!deleted && BytesEqualSpan(raw, ks, kl, key))
                {
                    deleted = true;
                    continue;
                }
                byte[] klB = Encoding.ASCII.GetBytes(kl.ToString() + "\n");
                byte[] vlB = Encoding.ASCII.GetBytes(vl.ToString() + "\n");
                ms.Write(klB, 0, klB.Length);
                if (kl > 0) ms.Write(raw, ks, kl);
                ms.Write(vlB, 0, vlB.Length);
                if (vl > 0) ms.Write(raw, vs, vl);
            }
            if (!deleted) return false;
            WriteAllBytesShared(h.FilePath, ms.ToArray());
            return true;
        }

        private static bool FlatReplace(DbaHandle h, byte[] key, byte[] val)
        {
            byte[] raw = ReadAllBytesShared(h.FilePath);
            int pos = 0;
            int ks, kl, vs, vl;
            bool replaced = false;
            MemoryStream ms = new MemoryStream();
            while (TryReadFlatRecord(raw, ref pos, out ks, out kl, out vs, out vl))
            {
                if (BytesEqualSpan(raw, ks, kl, key))
                {
                    if (!replaced)
                    {
                        byte[] klB = Encoding.ASCII.GetBytes(key.Length.ToString() + "\n");
                        byte[] vlB = Encoding.ASCII.GetBytes(val.Length.ToString() + "\n");
                        ms.Write(klB, 0, klB.Length);
                        if (key.Length > 0) ms.Write(key, 0, key.Length);
                        ms.Write(vlB, 0, vlB.Length);
                        if (val.Length > 0) ms.Write(val, 0, val.Length);
                        replaced = true;
                    }
                    continue;
                }
                byte[] oklB = Encoding.ASCII.GetBytes(kl.ToString() + "\n");
                byte[] ovlB = Encoding.ASCII.GetBytes(vl.ToString() + "\n");
                ms.Write(oklB, 0, oklB.Length);
                if (kl > 0) ms.Write(raw, ks, kl);
                ms.Write(ovlB, 0, ovlB.Length);
                if (vl > 0) ms.Write(raw, vs, vl);
            }
            if (!replaced)
            {
                byte[] klB = Encoding.ASCII.GetBytes(key.Length.ToString() + "\n");
                byte[] vlB = Encoding.ASCII.GetBytes(val.Length.ToString() + "\n");
                ms.Write(klB, 0, klB.Length);
                if (key.Length > 0) ms.Write(key, 0, key.Length);
                ms.Write(vlB, 0, vlB.Length);
                if (val.Length > 0) ms.Write(val, 0, val.Length);
            }
            WriteAllBytesShared(h.FilePath, ms.ToArray());
            return true;
        }

        // ==================== INIFILE ====================

        private static void LoadIniFile(DbaHandle h)
        {
            List<IniLineEntry> lines = new List<IniLineEntry>();
            byte[] raw = ReadAllBytesShared(h.FilePath);
            byte[] curGroup = new byte[0];
            int i = 0;
            while (i < raw.Length)
            {
                int nl = Array.IndexOf(raw, (byte)'\n', i);
                int end = (nl >= 0) ? nl : raw.Length;
                int trimEnd = end;
                while (trimEnd > i && raw[trimEnd - 1] == (byte)'\r') trimEnd--;
                if (trimEnd > i)
                {
                    if (raw[i] == (byte)'[' && raw[trimEnd - 1] == (byte)']')
                    {
                        byte[] g = new byte[trimEnd - i - 2];
                        if (g.Length > 0) Buffer.BlockCopy(raw, i + 1, g, 0, g.Length);
                        curGroup = g;
                        IniLineEntry hdr = new IniLineEntry();
                        hdr.Group = g;
                        hdr.Name = new byte[0];
                        hdr.Value = new byte[0];
                        hdr.IsGroupHeader = true;
                        lines.Add(hdr);
                    }
                    else
                    {
                        int eq = -1;
                        for (int k = i; k < trimEnd; k++)
                        {
                            if (raw[k] == (byte)'=') { eq = k; break; }
                        }
                        if (eq >= 0)
                        {
                            byte[] name = new byte[eq - i];
                            if (name.Length > 0) Buffer.BlockCopy(raw, i, name, 0, name.Length);
                            byte[] val = new byte[trimEnd - (eq + 1)];
                            if (val.Length > 0) Buffer.BlockCopy(raw, eq + 1, val, 0, val.Length);
                            IniLineEntry ent = new IniLineEntry();
                            ent.Group = curGroup;
                            ent.Name = name;
                            ent.Value = val;
                            ent.IsGroupHeader = false;
                            lines.Add(ent);
                        }
                    }
                }
                if (nl < 0) break;
                i = nl + 1;
            }
            h.IniLines = lines;
            h.IniDirty = false;
        }

        private static void SaveIniFile(DbaHandle h)
        {
            MemoryStream ms = new MemoryStream();
            // Always serialize group-less (Group.Length == 0) entries first so they don't fall under a preceding [section].
            for (int i = 0; i < h.IniLines.Count; i++)
            {
                IniLineEntry ent = h.IniLines[i];
                if (!ent.IsGroupHeader && ent.Group.Length == 0)
                {
                    if (ent.Name.Length > 0) ms.Write(ent.Name, 0, ent.Name.Length);
                    ms.WriteByte((byte)'=');
                    if (ent.Value.Length > 0) ms.Write(ent.Value, 0, ent.Value.Length);
                    ms.WriteByte((byte)'\n');
                }
            }
            for (int i = 0; i < h.IniLines.Count; i++)
            {
                IniLineEntry ent = h.IniLines[i];
                if (ent.Group.Length == 0) continue;
                if (ent.IsGroupHeader)
                {
                    ms.WriteByte((byte)'[');
                    ms.Write(ent.Group, 0, ent.Group.Length);
                    ms.WriteByte((byte)']');
                    ms.WriteByte((byte)'\n');
                }
                else
                {
                    if (ent.Name.Length > 0) ms.Write(ent.Name, 0, ent.Name.Length);
                    ms.WriteByte((byte)'=');
                    if (ent.Value.Length > 0) ms.Write(ent.Value, 0, ent.Value.Length);
                    ms.WriteByte((byte)'\n');
                }
            }
            WriteAllBytesShared(h.FilePath, ms.ToArray());
            h.IniDirty = false;
        }

        private static byte[] FormatIniPublicKey(IniLineEntry ent)
        {
            if (ent.IsGroupHeader)
            {
                byte[] res = new byte[ent.Group.Length + 2];
                res[0] = (byte)'[';
                if (ent.Group.Length > 0) Buffer.BlockCopy(ent.Group, 0, res, 1, ent.Group.Length);
                res[res.Length - 1] = (byte)']';
                return res;
            }
            if (ent.Group.Length > 0)
            {
                byte[] res = new byte[ent.Group.Length + 2 + ent.Name.Length];
                res[0] = (byte)'[';
                Buffer.BlockCopy(ent.Group, 0, res, 1, ent.Group.Length);
                res[1 + ent.Group.Length] = (byte)']';
                if (ent.Name.Length > 0) Buffer.BlockCopy(ent.Name, 0, res, 2 + ent.Group.Length, ent.Name.Length);
                return res;
            }
            byte[] copy = new byte[ent.Name.Length];
            if (ent.Name.Length > 0) Buffer.BlockCopy(ent.Name, 0, copy, 0, ent.Name.Length);
            return copy;
        }

        private static bool MatchIniEntry(IniLineEntry ent, byte[] group, byte[] name)
        {
            if (name.Length == 0)
            {
                return ent.IsGroupHeader && group.Length > 0 && BytesEqual(ent.Group, group);
            }
            return !ent.IsGroupHeader && BytesEqual(ent.Group, group) && BytesEqual(ent.Name, name);
        }

        private static DbaByteSpan IniFetch(DbaHandle h, byte[] key, int skip)
        {
            DbaByteSpan res = new DbaByteSpan();
            byte[][] parts = KeySplit(key);
            byte[] g = parts[0];
            byte[] n = parts[1];
            if (g.Length == 0 && n.Length == 0) return res;

            if (!h.IsReadOnly) LoadIniFile(h);

            int targetIdx = skip;
            if (skip < 0)
            {
                if (h.IniLastSkipGroup != null && h.IniLastSkipName != null &&
                    BytesEqual(h.IniLastSkipGroup, g) && BytesEqual(h.IniLastSkipName, n))
                {
                    targetIdx = h.IniLastSkipMatchIndex + 1;
                }
                else
                {
                    targetIdx = 0;
                }
                h.IniLastSkipGroup = g;
                h.IniLastSkipName = n;
                h.IniLastSkipMatchIndex = targetIdx;
            }
            else
            {
                h.IniLastSkipGroup = null;
                h.IniLastSkipName = null;
            }

            int matchIdx = 0;
            for (int i = 0; i < h.IniLines.Count; i++)
            {
                IniLineEntry ent = h.IniLines[i];
                if (MatchIniEntry(ent, g, n))
                {
                    if (matchIdx == targetIdx)
                    {
                        byte[] val = new byte[ent.Value.Length];
                        if (val.Length > 0) Buffer.BlockCopy(ent.Value, 0, val, 0, val.Length);
                        res.Found = true;
                        res.Data = val;
                        return res;
                    }
                    matchIdx++;
                }
            }
            return res;
        }

        private static DbaByteSpan IniFirstOrNextKey(DbaHandle h, bool isFirst)
        {
            DbaByteSpan res = new DbaByteSpan();
            if (isFirst)
            {
                if (!h.IsReadOnly) LoadIniFile(h);
                h.IniIterIndex = 0;
            }
            if (h.IniIterIndex < 0 || h.IniIterIndex >= h.IniLines.Count) return res;
            IniLineEntry ent = h.IniLines[h.IniIterIndex];
            h.IniIterIndex++;
            res.Found = true;
            res.Data = FormatIniPublicKey(ent);
            return res;
        }

        private static bool IniInsert(DbaHandle h, byte[] key, byte[] val)
        {
            byte[][] parts = KeySplit(key);
            byte[] g = parts[0];
            byte[] n = parts[1];
            if (g.Length == 0 && n.Length == 0) return true;

            int headerIdx = -1;
            int lastInGroupIdx = -1;
            for (int i = 0; i < h.IniLines.Count; i++)
            {
                IniLineEntry ent = h.IniLines[i];
                if (BytesEqual(ent.Group, g))
                {
                    if (ent.IsGroupHeader && headerIdx < 0) headerIdx = i;
                    lastInGroupIdx = i;
                }
            }

            if (n.Length == 0)
            {
                if (headerIdx < 0)
                {
                    IniLineEntry hdr = new IniLineEntry();
                    hdr.Group = g;
                    hdr.Name = new byte[0];
                    hdr.Value = new byte[0];
                    hdr.IsGroupHeader = true;
                    h.IniLines.Add(hdr);
                    h.IniDirty = true;
                    SaveIniFile(h);
                }
                return true;
            }

            if (g.Length > 0 && headerIdx < 0)
            {
                IniLineEntry hdr = new IniLineEntry();
                hdr.Group = g;
                hdr.Name = new byte[0];
                hdr.Value = new byte[0];
                hdr.IsGroupHeader = true;
                h.IniLines.Add(hdr);
                lastInGroupIdx = h.IniLines.Count - 1;
            }

            IniLineEntry added = new IniLineEntry();
            added.Group = g;
            added.Name = n;
            added.Value = val ?? new byte[0];
            added.IsGroupHeader = false;
            if (lastInGroupIdx >= 0 && lastInGroupIdx + 1 < h.IniLines.Count)
            {
                h.IniLines.Insert(lastInGroupIdx + 1, added);
            }
            else if (g.Length == 0)
            {
                int firstGroupIdx = h.IniLines.Count;
                for (int i = 0; i < h.IniLines.Count; i++)
                {
                    if (h.IniLines[i].Group.Length > 0) { firstGroupIdx = i; break; }
                }
                h.IniLines.Insert(firstGroupIdx, added);
            }
            else
            {
                h.IniLines.Add(added);
            }
            h.IniDirty = true;
            SaveIniFile(h);
            return true;
        }

        private static bool IniReplace(DbaHandle h, byte[] key, byte[] val)
        {
            byte[][] parts = KeySplit(key);
            byte[] g = parts[0];
            byte[] n = parts[1];
            if (g.Length == 0 && n.Length == 0) return false;
            if (n.Length == 0) return IniInsert(h, key, new byte[0]);

            bool replaced = false;
            for (int i = h.IniLines.Count - 1; i >= 0; i--)
            {
                if (MatchIniEntry(h.IniLines[i], g, n))
                {
                    if (!replaced)
                    {
                        h.IniLines[i].Value = val ?? new byte[0];
                        replaced = true;
                    }
                    else
                    {
                        h.IniLines.RemoveAt(i);
                    }
                }
            }
            if (!replaced) return IniInsert(h, key, val);
            h.IniDirty = true;
            SaveIniFile(h);
            return true;
        }

        private static bool IniDelete(DbaHandle h, byte[] key)
        {
            byte[][] parts = KeySplit(key);
            byte[] g = parts[0];
            byte[] n = parts[1];
            if (g.Length == 0 && n.Length == 0) return false;

            bool deleted = false;
            for (int i = h.IniLines.Count - 1; i >= 0; i--)
            {
                if (MatchIniEntry(h.IniLines[i], g, n))
                {
                    h.IniLines.RemoveAt(i);
                    deleted = true;
                }
            }
            if (!deleted) return false;
            h.IniDirty = true;
            SaveIniFile(h);
            return true;
        }

        // ==================== PUBLIC DISPATCH ====================

        public static bool Exists(DbaHandle h, byte[] key)
        {
            if (h == null || h.Closed || h.IsWriteOnly) return false;
            if (key == null) key = new byte[0];
            return Fetch(h, key, 0).Found;
        }

        public static DbaByteSpan Fetch(DbaHandle h, byte[] key, int skip)
        {
            if (h == null || h.Closed || h.IsWriteOnly) return new DbaByteSpan();
            if (key == null) key = new byte[0];
            if (h.Handler == "cdb") return CdbFetch(h, key, skip);
            if (h.Handler == "flatfile") return FlatFetch(h, key);
            if (h.Handler == "inifile") return IniFetch(h, key, skip);
            return new DbaByteSpan();
        }

        public static DbaByteSpan FirstKey(DbaHandle h)
        {
            if (h == null || h.Closed || h.IsWriteOnly) return new DbaByteSpan();
            if (h.Handler == "cdb") return CdbFirstOrNextKey(h, true);
            if (h.Handler == "flatfile") return FlatFirstOrNextKey(h, true);
            if (h.Handler == "inifile") return IniFirstOrNextKey(h, true);
            return new DbaByteSpan();
        }

        public static DbaByteSpan NextKey(DbaHandle h)
        {
            if (h == null || h.Closed || h.IsWriteOnly) return new DbaByteSpan();
            if (h.Handler == "cdb") return CdbFirstOrNextKey(h, false);
            if (h.Handler == "flatfile") return FlatFirstOrNextKey(h, false);
            if (h.Handler == "inifile") return IniFirstOrNextKey(h, false);
            return new DbaByteSpan();
        }

        public static bool Insert(DbaHandle h, byte[] key, byte[] val)
        {
            if (h == null || h.Closed || h.IsReadOnly) return false;
            if (key == null) key = new byte[0];
            if (val == null) val = new byte[0];
            if (h.Handler == "cdb_make" || (h.Handler == "cdb" && h.IsWriteOnly))
            {
                byte[] kc = new byte[key.Length];
                if (key.Length > 0) Buffer.BlockCopy(key, 0, kc, 0, key.Length);
                byte[] vc = new byte[val.Length];
                if (val.Length > 0) Buffer.BlockCopy(val, 0, vc, 0, val.Length);
                uint ch = CdbHash(kc, 0, kc.Length);
                h.CdbMakeBuckets[ch & 255].Add(new CdbBucketEntry(ch, h.CdbMakePos));
                h.CdbMakeKeys.Add(kc);
                h.CdbMakeVals.Add(vc);
                h.CdbMakePos = unchecked(h.CdbMakePos + 8u + (uint)kc.Length + (uint)vc.Length);
                return true;
            }
            if (h.Handler == "flatfile") return FlatInsert(h, key, val);
            if (h.Handler == "inifile") return IniInsert(h, key, val);
            return false;
        }

        public static bool Replace(DbaHandle h, byte[] key, byte[] val)
        {
            if (h == null || h.Closed || h.IsReadOnly || h.IsWriteOnly) return false;
            if (key == null) key = new byte[0];
            if (val == null) val = new byte[0];
            if (h.Handler == "flatfile") return FlatReplace(h, key, val);
            if (h.Handler == "inifile") return IniReplace(h, key, val);
            return false;
        }

        public static bool Delete(DbaHandle h, byte[] key)
        {
            if (h == null || h.Closed || h.IsReadOnly || h.IsWriteOnly) return false;
            if (key == null) key = new byte[0];
            if (h.Handler == "flatfile") return FlatDelete(h, key);
            if (h.Handler == "inifile") return IniDelete(h, key);
            return false;
        }
    }
}
'@

if (-not ('AllPhp.DbaCore.DbaOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'dba' $script:ALLPhpDbaCsCode
}
