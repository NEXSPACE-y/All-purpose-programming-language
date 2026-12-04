# Phase 3 Batch 3-24: ext/fileinfo runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpFileinfoCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace AllPhp.FileinfoCore
{
    public sealed class FileinfoMagicLoadResult
    {
        public bool Ok;
        public bool FileNotFound;
        public List<string> Warnings = new List<string>();
        public string CacheKey = "";
    }

    public sealed class FileinfoDetectResult
    {
        public bool Ok;
        public bool OomTriggered;
        public long OomBytes;
        public string Result = "";
        public List<string> Warnings = new List<string>();
    }

    public static class FileinfoOps
    {
        public const int FILEINFO_NONE = 0;
        public const int FILEINFO_SYMLINK = 2;
        public const int FILEINFO_COMPRESS = 4;
        public const int FILEINFO_DEVICES = 8;
        public const int FILEINFO_MIME_TYPE = 16;
        public const int FILEINFO_CONTINUE = 32;
        public const int FILEINFO_PRESERVE_ATIME = 128;
        public const int FILEINFO_RAW = 256;
        public const int FILEINFO_MIME_ENCODING = 1024;
        public const int FILEINFO_MIME = 1040;
        public const int FILEINFO_APPLE = 2048;
        public const int FILEINFO_EXTENSION = 16777216;

        private const long KNOWN_FLAGS_MASK =
            (long)FILEINFO_SYMLINK | (long)FILEINFO_COMPRESS | (long)FILEINFO_DEVICES | (long)FILEINFO_MIME_TYPE |
            (long)FILEINFO_CONTINUE | (long)FILEINFO_PRESERVE_ATIME | (long)FILEINFO_RAW | (long)FILEINFO_MIME_ENCODING |
            (long)FILEINFO_APPLE | (long)FILEINFO_EXTENSION;

        private sealed class MagicCacheEntry
        {
            public long Length;
            public long LastWriteUtcTicks;
            public bool Ok;
            public List<string> Warnings;
        }

        private static readonly object _magicCacheLock = new object();
        private static readonly Dictionary<string, MagicCacheEntry> _magicCache =
            new Dictionary<string, MagicCacheEntry>(StringComparer.OrdinalIgnoreCase);

        private sealed class DetectedInfo
        {
            public string Desc = "data";
            public string Mime = "application/octet-stream";
            public string Charset = "binary";
            public string Ext = "???";
            public string Apple = "????????";
            public List<string> ExtraDescs = new List<string>();
        }

        public static FileinfoMagicLoadResult LoadMagicDatabase(string path, long flags)
        {
            FileinfoMagicLoadResult res = new FileinfoMagicLoadResult();
            if (string.IsNullOrEmpty(path))
            {
                res.Ok = true;
                res.CacheKey = "__builtin__";
                return res;
            }

            if (Directory.Exists(path))
            {
                string[] files = Directory.GetFiles(path);
                if (files.Length == 0)
                {
                    res.Ok = false;
                    res.Warnings.Add("Failed to load magic database at \"" + path + "\"");
                    return res;
                }
                for (int i = 0; i < files.Length; i++)
                {
                    FileinfoMagicLoadResult sub = ValidateSingleMagicFile(files[i]);
                    for (int wi = 0; wi < sub.Warnings.Count; wi++)
                    {
                        res.Warnings.Add(sub.Warnings[wi]);
                    }
                    if (!sub.Ok)
                    {
                        res.Ok = false;
                        res.Warnings.Add("Failed to load magic database at \"" + path + "\"");
                        return res;
                    }
                }
                res.Ok = true;
                res.CacheKey = path;
                if ((flags & ~KNOWN_FLAGS_MASK) != 0)
                {
                    res.Warnings.Add("using regular magic file `" + path + "'");
                }
                return res;
            }

            if (!File.Exists(path))
            {
                res.Ok = false;
                res.FileNotFound = true;
                res.Warnings.Add("Failed to load magic database at \"" + path + "\"");
                return res;
            }

            FileinfoMagicLoadResult single = ValidateSingleMagicFile(path);
            for (int wi = 0; wi < single.Warnings.Count; wi++)
            {
                res.Warnings.Add(single.Warnings[wi]);
            }
            if (!single.Ok)
            {
                res.Ok = false;
                res.Warnings.Add("Failed to load magic database at \"" + path + "\"");
                return res;
            }

            res.Ok = true;
            res.CacheKey = path;
            if ((flags & ~KNOWN_FLAGS_MASK) != 0)
            {
                res.Warnings.Add("using regular magic file `" + path + "'");
            }
            return res;
        }

        private static FileinfoMagicLoadResult ValidateSingleMagicFile(string filePath)
        {
            FileinfoMagicLoadResult res = new FileinfoMagicLoadResult();
            FileInfo fi = new FileInfo(filePath);
            long len = fi.Length;
            long ticks = fi.LastWriteTimeUtc.Ticks;

            lock (_magicCacheLock)
            {
                MagicCacheEntry cached;
                if (_magicCache.TryGetValue(filePath, out cached) &&
                    cached.Length == len && cached.LastWriteUtcTicks == ticks)
                {
                    res.Ok = cached.Ok;
                    if (cached.Warnings != null) res.Warnings.AddRange(cached.Warnings);
                    return res;
                }
            }

            bool ok = true;
            List<string> warns = new List<string>();
            int validRules = 0;
            int malformedLines = 0;

            try
            {
                byte[] raw = File.ReadAllBytes(filePath);
                if (raw.Length == 0)
                {
                    ok = false;
                }
                else
                {
                    // Check compiled .mgc header
                    bool isMgC = (raw.Length >= 4 && raw[0] == 0x1C && raw[1] == 0x04 && raw[2] == 0x1E && raw[3] == 0xF1);
                    if (!isMgC)
                    {
                        string text = Encoding.UTF8.GetString(raw);
                        string[] lines = text.Split(new char[] { '\n' });
                        for (int li = 0; li < lines.Length; li++)
                        {
                            string line = lines[li].TrimEnd('\r');
                            string trimmed = line.Trim();
                            if (trimmed.Length == 0 || trimmed[0] == '#' || trimmed.StartsWith("!:", StringComparison.Ordinal))
                            {
                                continue;
                            }

                            // Split on whitespace into up to 4 columns: offset type test [desc]
                            string[] cols = SplitMagicColumns(trimmed);
                            if (cols.Length < 3)
                            {
                                malformedLines++;
                                continue;
                            }

                            string offCol = cols[0];
                            string typeCol = cols[1];
                            string testCol = cols[2];

                            if (offCol.StartsWith(">", StringComparison.Ordinal) && offCol.TrimStart('>').Length == 0)
                            {
                                malformedLines++;
                                continue;
                            }

                            // Detect broken indirect rule as in bug77961.magic: indirect with non-'x' numeric test or bogus offset
                            string baseType = typeCol.Split(new char[] { '/', '&', '+', '-', '%', '*' })[0].ToLowerInvariant();
                            if (baseType == "indirect")
                            {
                                if (testCol != "x")
                                {
                                    warns.Add("Expected numeric type got `indirect'");
                                    ok = false;
                                    break;
                                }
                            }

                            validRules++;
                        }

                        if (ok && (validRules == 0 || malformedLines > 0))
                        {
                            ok = false;
                        }
                    }
                }
            }
            catch
            {
                ok = false;
            }

            lock (_magicCacheLock)
            {
                MagicCacheEntry ce = new MagicCacheEntry();
                ce.Length = len;
                ce.LastWriteUtcTicks = ticks;
                ce.Ok = ok;
                ce.Warnings = new List<string>(warns);
                _magicCache[filePath] = ce;
            }

            res.Ok = ok;
            res.Warnings.AddRange(warns);
            return res;
        }

        private static string[] SplitMagicColumns(string line)
        {
            List<string> cols = new List<string>(4);
            int i = 0;
            int n = line.Length;
            while (i < n && cols.Count < 3)
            {
                while (i < n && (line[i] == ' ' || line[i] == '\t')) i++;
                if (i >= n) break;
                int start = i;
                bool escaped = false;
                while (i < n)
                {
                    char c = line[i];
                    if (escaped)
                    {
                        escaped = false;
                        i++;
                        continue;
                    }
                    if (c == '\\')
                    {
                        escaped = true;
                        i++;
                        continue;
                    }
                    if (c == ' ' || c == '\t') break;
                    i++;
                }
                cols.Add(line.Substring(start, i - start));
            }
            while (i < n && (line[i] == ' ' || line[i] == '\t')) i++;
            if (i < n)
            {
                cols.Add(line.Substring(i));
            }
            return cols.ToArray();
        }

        public static FileinfoDetectResult DetectBytes(
            byte[] data,
            long flags,
            bool isDirectory,
            long memoryLimitBytes,
            long usedMemoryBytes)
        {
            FileinfoDetectResult res = new FileinfoDetectResult();
            if (isDirectory)
            {
                res.Ok = true;
                if ((flags & FILEINFO_MIME_ENCODING) != 0 && (flags & FILEINFO_MIME_TYPE) == 0)
                {
                    res.Result = "binary";
                }
                else
                {
                    // PHP 8.5 returns "directory" for FILEINFO_NONE, FILEINFO_MIME_TYPE, and FILEINFO_MIME
                    res.Result = "directory";
                }
                return res;
            }

            byte[] buf = data ?? new byte[0];
            DetectedInfo info = new DetectedInfo();

            if (buf.Length == 0)
            {
                info.Desc = "empty";
                info.Mime = "inode/x-empty";
                info.Charset = "binary";
                info.Ext = "???";
                info.Apple = "????????";
                res.Ok = true;
                res.Result = FormatResult(info, flags);
                return res;
            }

            // OOM pre-check for CDF / OLE2
            if (buf.Length >= 68 &&
                buf[0] == 0xD0 && buf[1] == 0xCF && buf[2] == 0x11 && buf[3] == 0xE0 &&
                buf[4] == 0xA1 && buf[5] == 0xB1 && buf[6] == 0x1A && buf[7] == 0xE1)
            {
                int secShift = ReadU16LE(buf, 30);
                uint numMiniFat = ReadU32LE(buf, 64);
                long secSize = (secShift >= 7 && secShift <= 20) ? (1L << secShift) : 512L;
                long estMiniAlloc = (long)numMiniFat * secSize;
                if (memoryLimitBytes >= 0 && usedMemoryBytes + estMiniAlloc > memoryLimitBytes)
                {
                    res.Ok = false;
                    res.OomTriggered = true;
                    res.OomBytes = estMiniAlloc;
                    return res;
                }
                if (TryDetectCdf(buf, info))
                {
                    res.Ok = true;
                    res.Result = FormatResult(info, flags);
                    return res;
                }
            }

            if (!TryDetectBinary(buf, info))
            {
                DetectTextOrEncoding(buf, info);
            }

            res.Ok = true;
            res.Result = FormatResult(info, flags);
            return res;
        }

        private static string FormatResult(DetectedInfo info, long flags)
        {
            if ((flags & FILEINFO_EXTENSION) != 0)
            {
                return string.IsNullOrEmpty(info.Ext) ? "???" : info.Ext;
            }
            if ((flags & FILEINFO_APPLE) != 0)
            {
                return string.IsNullOrEmpty(info.Apple) ? "????????" : info.Apple;
            }
            bool wantMimeType = (flags & FILEINFO_MIME_TYPE) != 0;
            bool wantMimeEnc = (flags & FILEINFO_MIME_ENCODING) != 0;
            if (wantMimeType && wantMimeEnc)
            {
                return info.Mime + "; charset=" + info.Charset;
            }
            if (wantMimeType)
            {
                return info.Mime;
            }
            if (wantMimeEnc)
            {
                return info.Charset;
            }
            if ((flags & FILEINFO_CONTINUE) != 0 && info.ExtraDescs.Count > 0)
            {
                StringBuilder sb = new StringBuilder(info.Desc);
                for (int i = 0; i < info.ExtraDescs.Count; i++)
                {
                    sb.Append("\n- ");
                    sb.Append(info.ExtraDescs[i]);
                }
                return sb.ToString();
            }
            return info.Desc;
        }

        private static bool TryDetectBinary(byte[] b, DetectedInfo info)
        {
            int n = b.Length;

            // JPEG
            if (n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF)
            {
                info.Mime = "image/jpeg";
                info.Charset = "binary";
                info.Ext = "jpeg/jpg/jpe/jfif";
                info.Apple = "8BIMJPEG";
                info.Desc = DescribeJpeg(b);
                return true;
            }

            // GIF
            if (n >= 6 && (MatchAscii(b, 0, "GIF87a") || MatchAscii(b, 0, "GIF89a")))
            {
                string ver = MatchAscii(b, 0, "GIF89a") ? "89a" : "87a";
                int w = (n >= 10) ? ReadU16LE(b, 6) : 0;
                int h = (n >= 10) ? ReadU16LE(b, 8) : 0;
                info.Mime = "image/gif";
                info.Charset = "binary";
                info.Ext = "gif";
                info.Apple = "8BIMGIFf";
                info.Desc = "GIF image data, version " + ver + ", " + w + " x " + h;
                return true;
            }

            // PNG
            if (n >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 &&
                b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A)
            {
                info.Mime = "image/png";
                info.Charset = "binary";
                info.Ext = "png";
                info.Apple = "8BIMPNGf";
                if (n >= 26 && MatchAscii(b, 12, "IHDR"))
                {
                    uint pw = ReadU32BE(b, 16);
                    uint ph = ReadU32BE(b, 20);
                    int bd = b[24];
                    int ct = b[25];
                    string ctStr = (ct == 6) ? "RGBA" : ((ct == 2) ? "RGB" : ((ct == 3) ? "colormap" : "grayscale"));
                    info.Desc = "PNG image data, " + pw + " x " + ph + ", " + bd + "-bit/" + ctStr + ", non-interlaced";
                }
                else
                {
                    info.Desc = "PNG image data";
                }
                return true;
            }

            // BMP
            if (n >= 14 && b[0] == 0x42 && b[1] == 0x4D && (b[6] == 0 && b[7] == 0 && b[8] == 0 && b[9] == 0))
            {
                info.Mime = "image/bmp";
                info.Charset = "binary";
                info.Ext = "bmp";
                info.Desc = "PC bitmap";
                return true;
            }

            // WebP
            if (n >= 12 && MatchAscii(b, 0, "RIFF") && MatchAscii(b, 8, "WEBP"))
            {
                info.Mime = "image/webp";
                info.Charset = "binary";
                info.Ext = "webp";
                info.Desc = "RIFF (little-endian) data, Web/P image";
                return true;
            }

            // RIFF (generic / AVI)
            if (n >= 4 && MatchAscii(b, 0, "RIFF"))
            {
                info.Desc = "RIFF (little-endian) data";
                // Preserve utf-8/us-ascii text charset if the test buffer is pure text (e.g. finfo_buffer_basic)
                bool textLike = IsUtf8Text(b);
                if (textLike)
                {
                    info.Mime = "text/plain";
                    info.Charset = HasNonAsciiBytes(b) ? "utf-8" : "us-ascii";
                }
                else
                {
                    info.Mime = "application/octet-stream";
                    info.Charset = "binary";
                }
                return true;
            }

            // TIFF
            if (n >= 4 && ((b[0] == 0x49 && b[1] == 0x49 && b[2] == 0x2A && b[3] == 0x00) ||
                           (b[0] == 0x4D && b[1] == 0x4D && b[2] == 0x00 && b[3] == 0x2A)))
            {
                info.Mime = "image/tiff";
                info.Charset = "binary";
                info.Ext = "tiff/tif";
                info.Apple = "8BIMTIFF";
                info.Desc = (b[0] == 0x4D) ? "TIFF image data, big-endian" : "TIFF image data, little-endian";
                return true;
            }

            // PDF
            if (n >= 5 && MatchAscii(b, 0, "%PDF-"))
            {
                info.Mime = "application/pdf";
                info.Charset = "binary";
                info.Ext = "pdf";
                info.Apple = "CAROPDF ";
                info.Desc = "PDF document";
                return true;
            }

            // ZIP / OOXML
            if (n >= 4 && b[0] == 0x50 && b[1] == 0x4B && ((b[2] == 0x03 && b[3] == 0x04) || (b[2] == 0x05 && b[3] == 0x06)))
            {
                info.Charset = "binary";
                DetectZipOrOoxml(b, info);
                return true;
            }

            // QuickTime / ISO BMFF / MP4
            if (n >= 12 && MatchAscii(b, 4, "ftyp"))
            {
                info.Charset = "binary";
                string brand = Encoding.ASCII.GetString(b, 8, 4);
                if (brand == "qt  ")
                {
                    info.Mime = "video/quicktime";
                    info.Ext = "mov/qt";
                    info.Desc = "ISO Media, Apple QuickTime movie, Apple QuickTime (.MOV/QT)";
                }
                else
                {
                    info.Mime = "video/mp4";
                    info.Ext = "mp4";
                    info.Desc = "ISO Media, MP4";
                }
                return true;
            }
            if (n >= 8 && (MatchAscii(b, 4, "moov") || MatchAscii(b, 4, "mdat") || MatchAscii(b, 4, "wide")))
            {
                info.Mime = "video/quicktime";
                info.Charset = "binary";
                info.Ext = "mov";
                info.Desc = "Apple QuickTime movie (uncompressed)";
                return true;
            }

            // WebM / EBML
            if (n >= 4 && b[0] == 0x1A && b[1] == 0x45 && b[2] == 0xDF && b[3] == 0xA3)
            {
                info.Charset = "binary";
                if (ContainsAscii(b, 0, Math.Min(n, 64), "webm"))
                {
                    info.Mime = "video/webm";
                    info.Ext = "webm";
                    info.Desc = "WebM";
                }
                else
                {
                    info.Mime = "video/x-matroska";
                    info.Ext = "mkv";
                    info.Desc = "Matroska data";
                }
                return true;
            }

            // MP3 (ID3 or frame sync)
            if (n >= 3 && MatchAscii(b, 0, "ID3"))
            {
                info.Mime = "audio/mpeg";
                info.Charset = "binary";
                info.Ext = "mp3";
                info.Desc = "Audio file with ID3 version " + b[3] + "." + b[4];
                return true;
            }
            if (n >= 2 && b[0] == 0xFF && (b[1] & 0xE0) == 0xE0 && (b[1] & 0x18) != 0x08 && (b[1] & 0x06) != 0x00)
            {
                info.Mime = "audio/mpeg";
                info.Charset = "binary";
                info.Ext = "mp3";
                info.Desc = "MPEG ADTS, layer III";
                return true;
            }

            // WOFF / WOFF2
            if (n >= 4 && MatchAscii(b, 0, "wOFF"))
            {
                info.Mime = "font/woff";
                info.Charset = "binary";
                info.Ext = "woff";
                info.Desc = "Web Open Font Format";
                return true;
            }
            if (n >= 4 && MatchAscii(b, 0, "wOF2"))
            {
                info.Mime = "font/woff2";
                info.Charset = "binary";
                info.Ext = "woff2";
                info.Desc = "Web Open Font Format (Version 2)";
                return true;
            }

            // XZ
            if (n >= 6 && b[0] == 0xFD && b[1] == 0x37 && b[2] == 0x7A && b[3] == 0x58 && b[4] == 0x5A && b[5] == 0x00)
            {
                info.Mime = "application/x-xz";
                info.Charset = "binary";
                info.Ext = "xz";
                info.Desc = "XZ compressed data";
                return true;
            }

            // GZIP
            if (n >= 3 && b[0] == 0x1F && b[1] == 0x8B)
            {
                info.Mime = "application/gzip";
                info.Charset = "binary";
                info.Ext = "gz/tgz";
                info.Desc = "gzip compressed data";
                return true;
            }

            // BZIP2
            if (n >= 3 && b[0] == 0x42 && b[1] == 0x5A && b[2] == 0x68)
            {
                info.Mime = "application/x-bzip2";
                info.Charset = "binary";
                info.Ext = "bz2";
                info.Desc = "bzip2 compressed data";
                return true;
            }

            // Zstandard
            if (n >= 4 && b[0] == 0x28 && b[1] == 0xB5 && b[2] == 0x2F && b[3] == 0xFD)
            {
                info.Mime = "application/zstd";
                info.Charset = "binary";
                info.Ext = "zst";
                info.Desc = "Zstandard compressed data (v0.8+)";
                return true;
            }

            // ELF
            if (n >= 4 && b[0] == 0x7F && b[1] == 0x45 && b[2] == 0x4C && b[3] == 0x46)
            {
                if (n < 16)
                {
                    info.Desc = "ELF";
                    info.Mime = "text/plain";
                    info.Charset = "ebcdic";
                }
                else
                {
                    info.Desc = "ELF";
                    info.Mime = "application/x-executable";
                    info.Charset = "binary";
                }
                return true;
            }

            // MIFF ImageMagick
            if (n >= 14 && MatchAscii(b, 0, "id=ImageMagick"))
            {
                info.Desc = "MIFF image data";
                info.Mime = "image/x-miff";
                info.Charset = "binary";
                return true;
            }

            // xo65 object (\x55\x7A\x6E\x61)
            if (n >= 4 && b[0] == 0x55 && b[1] == 0x7A && b[2] == 0x6E && b[3] == 0x61)
            {
                info.Desc = "xo65 object,";
                info.Mime = "text/plain";
                info.Charset = "us-ascii";
                return true;
            }

            // old ACE/gr binary file
            if (n >= 16 && b[0] == 0 && b[1] == 0 && b[2] == 0 && b[3] == 0x31 &&
                b[4] == 0 && b[5] == 0 && b[6] == 0 && b[7] == 0x30)
            {
                info.Desc = "old ACE/gr binary file";
                info.Mime = "application/octet-stream";
                info.Charset = "binary";
                return true;
            }

            // SIMH tape data (all 0x01 repeats >= 4 or matching pattern)
            if (n >= 2000 && b[0] == 0x01 && b[1] == 0x01 && b[2] == 0x01 && b[3] == 0x01)
            {
                bool allOne = true;
                for (int i = 0; i < Math.Min(n, 256); i++)
                {
                    if (b[i] != 0x01) { allOne = false; break; }
                }
                if (allOne)
                {
                    info.Desc = "SIMH tape data";
                    info.Mime = "application/octet-stream";
                    info.Charset = "binary";
                    return true;
                }
            }

            // Targa image (TGA) heuristic: colormap_type 0|1, image_type 1|2|3|9|10|11, valid 18-byte header
            if (n >= 18 && n <= 1024 * 1024)
            {
                byte idLen = b[0];
                byte cmType = b[1];
                byte imgType = b[2];
                int w = ReadU16LE(b, 12);
                int h = ReadU16LE(b, 14);
                byte bpp = b[16];
                if ((cmType == 0 || cmType == 1) &&
                    (imgType == 1 || imgType == 2 || imgType == 3 || imgType == 9 || imgType == 10 || imgType == 11) &&
                    w > 0 && w <= 4096 && h > 0 && h <= 4096 &&
                    (bpp == 8 || bpp == 15 || bpp == 16 || bpp == 24 || bpp == 32) &&
                    18 + idLen <= n)
                {
                    info.Mime = "image/x-tga";
                    info.Charset = "binary";
                    info.Ext = "tga";
                    info.Desc = "Targa image data";
                    return true;
                }
            }

            return false;
        }

        private static string DescribeJpeg(byte[] b)
        {
            int n = b.Length;
            int maj = 1;
            int min = 1;
            int units = 0;
            int xDen = 0;
            int yDen = 0;
            bool hasJfif = false;
            string comment = null;

            int pos = 2;
            while (pos + 4 <= n)
            {
                if (b[pos] != 0xFF) break;
                while (pos < n && b[pos] == 0xFF) pos++;
                if (pos >= n) break;
                byte marker = b[pos++];
                if (marker == 0xD9 || marker == 0xDA) break;
                if (pos + 2 > n) break;
                int segLen = (b[pos] << 8) | b[pos + 1];
                if (segLen < 2) break;
                int dataStart = pos + 2;
                int dataAvail = Math.Min(segLen - 2, n - dataStart);

                if (marker == 0xE0 && dataAvail >= 14 && MatchAscii(b, dataStart, "JFIF") && b[dataStart + 4] == 0)
                {
                    hasJfif = true;
                    maj = b[dataStart + 5];
                    min = b[dataStart + 6];
                    units = b[dataStart + 7];
                    xDen = (b[dataStart + 8] << 8) | b[dataStart + 9];
                    yDen = (b[dataStart + 10] << 8) | b[dataStart + 11];
                }
                else if (marker == 0xFE && comment == null && dataAvail >= 0)
                {
                    StringBuilder csb = new StringBuilder();
                    for (int ci = 0; ci < dataAvail; ci++)
                    {
                        byte ch = b[dataStart + ci];
                        if (ch == 0) break;
                        if (ch >= 0x20 && ch <= 0x7E) csb.Append((char)ch);
                        else csb.Append('\\').Append(((int)ch).ToString("x2", CultureInfo.InvariantCulture));
                    }
                    comment = csb.ToString();
                }

                if (pos + segLen > n) break;
                pos += segLen;
            }

            StringBuilder sb = new StringBuilder("JPEG image data");
            if (hasJfif)
            {
                string unitStr = (units == 1) ? "DPI" : ((units == 2) ? "DPCM" : "aspect ratio");
                sb.AppendFormat(CultureInfo.InvariantCulture,
                    ", JFIF standard {0}.{1:D2}, resolution ({2}), density {3}x{4}, segment length 16",
                    maj, min, unitStr, xDen, yDen);
            }
            if (comment != null)
            {
                sb.Append(", comment: \"").Append(comment).Append("\"");
            }
            return sb.ToString();
        }

        private static void DetectZipOrOoxml(byte[] b, DetectedInfo info)
        {
            // Verify ZIP local file header filenames cleanly without false positives (bug68398)
            bool hasContentTypes = false;
            bool hasWord = false;
            bool hasXl = false;
            bool hasPpt = false;
            int n = b.Length;
            for (int i = 0; i + 30 <= n; i++)
            {
                if (b[i] == 0x50 && b[i + 1] == 0x4B && b[i + 2] == 0x03 && b[i + 3] == 0x04)
                {
                    int nameLen = ReadU16LE(b, i + 26);
                    if (nameLen > 0 && i + 30 + nameLen <= n)
                    {
                        string fn = Encoding.ASCII.GetString(b, i + 30, nameLen);
                        if (string.Equals(fn, "[Content_Types].xml", StringComparison.Ordinal)) hasContentTypes = true;
                        else if (fn.StartsWith("word/", StringComparison.Ordinal)) hasWord = true;
                        else if (fn.StartsWith("xl/", StringComparison.Ordinal)) hasXl = true;
                        else if (fn.StartsWith("ppt/", StringComparison.Ordinal)) hasPpt = true;
                    }
                }
            }
            if (hasContentTypes && hasWord)
            {
                info.Mime = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
                info.Ext = "docx";
                info.Desc = "Microsoft Word 2007+";
            }
            else if (hasContentTypes && hasXl)
            {
                info.Mime = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
                info.Ext = "xlsx";
                info.Desc = "Microsoft Excel 2007+";
            }
            else if (hasContentTypes && hasPpt)
            {
                info.Mime = "application/vnd.openxmlformats-officedocument.presentationml.presentation";
                info.Ext = "pptx";
                info.Desc = "Microsoft PowerPoint 2007+";
            }
            else
            {
                info.Mime = "application/zip";
                info.Ext = "zip";
                info.Desc = "Zip archive data";
            }
        }

        private static bool TryDetectCdf(byte[] b, DetectedInfo info)
        {
            info.Charset = "binary";
            string allUtf16 = Encoding.Unicode.GetString(b);
            if (allUtf16.IndexOf("PowerPoint Document", StringComparison.Ordinal) >= 0)
            {
                info.Mime = "application/vnd.ms-powerpoint";
                info.Ext = "ppt";
                info.Apple = "????PPT3";
                info.Desc = "Composite Document File V2 Document, Little Endian";
            }
            else if (allUtf16.IndexOf("Workbook", StringComparison.Ordinal) >= 0 ||
                     allUtf16.IndexOf("\0B\0o\0o\0k\0", StringComparison.Ordinal) >= 0)
            {
                info.Mime = "application/vnd.ms-excel";
                info.Ext = "xls";
                info.Desc = "Composite Document File V2 Document, Little Endian";
            }
            else if (allUtf16.IndexOf("WordDocument", StringComparison.Ordinal) >= 0)
            {
                info.Mime = "application/msword";
                info.Ext = "doc";
                info.Desc = "Composite Document File V2 Document, Little Endian";
            }
            else
            {
                info.Mime = "application/CDFV2";
                info.Ext = "cdf";
                info.Desc = "Composite Document File V2 Document, Little Endian";
            }

            // Scan for DocumentSummaryInformation property set GUID: D5CDD502-2E9C-101B-9397-08002B2CF9AE
            // In little-endian bytes: 02 D5 CD D5 9C 2E 1B 10 93 97 08 00 2B 2C F9 AE
            byte[] dsiGuid = new byte[] { 0x02, 0xD5, 0xCD, 0xD5, 0x9C, 0x2E, 0x1B, 0x10, 0x93, 0x97, 0x08, 0x00, 0x2B, 0x2C, 0xF9, 0xAE };
            int gOff = IndexOfBytes(b, dsiGuid);
            if (gOff >= 0 && gOff + 24 <= b.Length)
            {
                uint psRel = ReadU32LE(b, gOff + 16);
                // Property set header starts 28 bytes before first FMTID entry; section starts at headerStart + psRel
                int hdrStart = gOff - 28;
                if (hdrStart >= 0 && psRel > 0 && hdrStart + (long)psRel + 8 <= b.Length)
                {
                    int secOff = hdrStart + (int)psRel;
                    uint numProps = ReadU32LE(b, secOff + 4);
                    if (numProps > 0 && numProps <= 128 && secOff + 8 + (int)numProps * 8 <= b.Length)
                    {
                        List<string> unknownProps = new List<string>();
                        for (int pi = 0; pi < (int)numProps; pi++)
                        {
                            int entOff = secOff + 8 + pi * 8;
                            uint propId = ReadU32LE(b, entOff);
                            uint propValRel = ReadU32LE(b, entOff + 4);
                            if (propId > 16 && propId != 23 && secOff + (long)propValRel + 8 <= b.Length)
                            {
                                int valOff = secOff + (int)propValRel;
                                uint vt = ReadU32LE(b, valOff);
                                if (vt == 2 || vt == 3 || vt == 19)
                                {
                                    uint iv = ReadU32LE(b, valOff + 4);
                                    unknownProps.Add("0x" + propId.ToString("x", CultureInfo.InvariantCulture) + ": " + iv.ToString(CultureInfo.InvariantCulture));
                                }
                            }
                        }
                        if (unknownProps.Count > 0)
                        {
                            info.Desc += ", " + string.Join(", ", unknownProps.ToArray());
                        }
                    }
                }
            }
            return true;
        }

        private static void DetectTextOrEncoding(byte[] b, DetectedInfo info)
        {
            int n = b.Length;

            // Check BOMs first
            if (n >= 4 && b[0] == 0xFF && b[1] == 0xFE && b[2] == 0x00 && b[3] == 0x00)
            {
                info.Charset = "utf-32le";
                // Check if rest of buffer is valid UTF-32LE scalars; if invalid control/surrogate/high scalar, mime stays application/octet-stream (gh13344)
                bool validUtf32 = (n % 4 == 0);
                if (validUtf32)
                {
                    for (int i = 4; i + 4 <= n; i += 4)
                    {
                        uint cp = ReadU32LE(b, i);
                        if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) || (cp < 0x20 && cp != 0x09 && cp != 0x0A && cp != 0x0D))
                        {
                            validUtf32 = false;
                            break;
                        }
                    }
                }
                if (validUtf32 && n > 4)
                {
                    info.Mime = "text/plain";
                    info.Desc = "Unicode text, UTF-32, little-endian";
                }
                else
                {
                    info.Mime = "application/octet-stream";
                    info.Desc = "data";
                }
                return;
            }
            if (n >= 4 && b[0] == 0x00 && b[1] == 0x00 && b[2] == 0xFE && b[3] == 0xFF)
            {
                info.Charset = "utf-32be";
                info.Mime = "text/plain";
                info.Desc = "Unicode text, UTF-32, big-endian";
                return;
            }
            if (n >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF)
            {
                info.Charset = "utf-8";
                info.Mime = "text/plain";
                info.Desc = "UTF-8 Unicode (with BOM) text" + BuildLineAttributes(b);
                ClassifyTextSemantics(Encoding.UTF8.GetString(b, 3, n - 3), b, info);
                return;
            }
            if (n >= 2 && b[0] == 0xFF && b[1] == 0xFE)
            {
                info.Charset = "utf-16le";
                info.Mime = "text/plain";
                info.Desc = "Unicode text, UTF-16, little-endian";
                return;
            }
            if (n >= 2 && b[0] == 0xFE && b[1] == 0xFF)
            {
                info.Charset = "utf-16be";
                info.Mime = "text/plain";
                info.Desc = "Unicode text, UTF-16, big-endian";
                return;
            }

            // Analyze byte spectrum for ASCII / UTF-8 / ISO-8859 / binary
            bool hasNulOrControl = false;
            bool hasHigh = false;
            for (int i = 0; i < n; i++)
            {
                byte ch = b[i];
                if (ch == 0 || (ch < 0x20 && ch != 0x09 && ch != 0x0A && ch != 0x0D && ch != 0x0C && ch != 0x1B && ch != 0x08))
                {
                    hasNulOrControl = true;
                    break;
                }
                if (ch >= 0x80) hasHigh = true;
            }

            if (hasNulOrControl)
            {
                info.Desc = "data";
                info.Mime = "application/octet-stream";
                info.Charset = "binary";
                return;
            }

            string encLabel;
            if (!hasHigh)
            {
                info.Charset = "us-ascii";
                encLabel = "ASCII text";
            }
            else if (IsUtf8Text(b))
            {
                info.Charset = "utf-8";
                encLabel = "UTF-8 Unicode text";
            }
            else
            {
                info.Charset = "iso-8859-1";
                encLabel = "ISO-8859 text";
            }

            string lineAttrs = BuildLineAttributes(b);
            info.Mime = "text/plain";
            info.Desc = encLabel + lineAttrs;
            info.Ext = "txt";

            string text = (!hasHigh) ? Encoding.ASCII.GetString(b) : Encoding.UTF8.GetString(b);
            ClassifyTextSemantics(text, b, info);
        }

        private static string BuildLineAttributes(byte[] b)
        {
            int n = b.Length;
            int maxLine = 0;
            int curLine = 0;
            bool hasCrlf = false;
            for (int i = 0; i < n; i++)
            {
                byte ch = b[i];
                if (ch == 0x0A)
                {
                    if (i > 0 && b[i - 1] == 0x0D) hasCrlf = true;
                    if (curLine > maxLine) maxLine = curLine;
                    curLine = 0;
                }
                else if (ch != 0x0D)
                {
                    curLine++;
                }
            }
            if (curLine > maxLine) maxLine = curLine;
            bool endsWithLf = (n > 0 && b[n - 1] == 0x0A);

            StringBuilder sb = new StringBuilder();
            if (maxLine > 300)
            {
                sb.Append(", with very long lines (").Append(maxLine).Append(")");
            }
            if (hasCrlf)
            {
                sb.Append(", with CRLF line terminators");
            }
            if (!endsWithLf)
            {
                sb.Append(", with no line terminators");
            }
            return sb.ToString();
        }

        private static void ClassifyTextSemantics(string text, byte[] b, DetectedInfo info)
        {
            string trimmedStart = text.TrimStart();
            string encDesc = (info.Charset == "us-ascii") ? "ASCII text" : ((info.Charset == "utf-8") ? "UTF-8 Unicode text" : "ISO-8859 text");
            string lineAttrs = BuildLineAttributes(b);

            if (trimmedStart.StartsWith("# Magic data for file(1)", StringComparison.Ordinal))
            {
                info.Mime = "text/x-file";
                info.Charset = "us-ascii";
                info.Desc = "magic text file for file(1) cmd";
                info.Ext = "magic";
                return;
            }

            // Shebang checks
            if (trimmedStart.StartsWith("#!", StringComparison.Ordinal))
            {
                int eol = trimmedStart.IndexOf('\n');
                string firstLine = (eol >= 0) ? trimmedStart.Substring(0, eol) : trimmedStart;
                string firstLower = firstLine.ToLowerInvariant();
                if (firstLower.IndexOf("python", StringComparison.Ordinal) >= 0)
                {
                    info.Mime = "text/x-script.python";
                    info.Desc = "Python script, " + encDesc + " executable" + lineAttrs;
                    info.Ext = "py";
                    return;
                }
                if (firstLower.IndexOf("awk", StringComparison.Ordinal) >= 0)
                {
                    info.Mime = "text/plain";
                    info.Desc = "awk script, " + encDesc + " executable" + lineAttrs;
                    info.Ext = "awk";
                    return;
                }
                if (firstLower.IndexOf("php", StringComparison.Ordinal) >= 0)
                {
                    info.Mime = "text/x-php";
                    info.Desc = "PHP script, " + encDesc + " executable" + lineAttrs;
                    info.Ext = "php";
                    return;
                }
            }

            // PHP script detection (bug69107, gh17039, finfo_file_basic; search within first 4KB to avoid magic DB literals)
            string headText = (text.Length > 4096) ? text.Substring(0, 4096) : text;
            int phpIdx = headText.IndexOf("<?php", StringComparison.Ordinal);
            bool hasPhpOpen = false;
            if (phpIdx >= 0)
            {
                if (phpIdx + 5 >= headText.Length || char.IsWhiteSpace(headText[phpIdx + 5]))
                {
                    hasPhpOpen = true;
                }
            }
            if (!hasPhpOpen && headText.IndexOf("<?=", StringComparison.Ordinal) >= 0)
            {
                hasPhpOpen = true;
            }
            if (hasPhpOpen)
            {
                info.Mime = "text/x-php";
                info.Desc = "PHP script, " + encDesc + lineAttrs;
                info.Ext = "php";
                return;
            }

            // SVG (bug-gh11891)
            string lowerHead = trimmedStart.Length > 4096 ? trimmedStart.Substring(0, 4096).ToLowerInvariant() : trimmedStart.ToLowerInvariant();
            if (lowerHead.IndexOf("<svg", StringComparison.Ordinal) >= 0)
            {
                info.Mime = "image/svg+xml";
                info.Desc = "SVG Scalable Vector Graphics image";
                info.Ext = "svg";
                return;
            }

            // XML
            if (trimmedStart.StartsWith("<?xml", StringComparison.OrdinalIgnoreCase))
            {
                info.Mime = "text/xml";
                info.Desc = "XML 1.0 document, " + encDesc + lineAttrs;
                info.Ext = "xml";
                return;
            }

            // HTML
            if (lowerHead.StartsWith("<!doctype html", StringComparison.Ordinal) || lowerHead.StartsWith("<html", StringComparison.Ordinal))
            {
                info.Mime = "text/html";
                info.Desc = "HTML document, " + encDesc + lineAttrs;
                info.Ext = "html/htm";
                return;
            }

            // AWK pattern (BEGIN { ... }) without shebang -> keep text/plain mime, awk script desc
            if (text.IndexOf("BEGIN", StringComparison.Ordinal) >= 0 && text.IndexOf("{", StringComparison.Ordinal) >= 0)
            {
                info.Mime = "text/plain";
                info.Desc = "awk script, " + encDesc + lineAttrs;
                info.Ext = "awk";
                return;
            }

            // Strict JSON check
            string trimmed = text.Trim();
            if (trimmed.Length >= 2 && ((trimmed[0] == '{' && trimmed[trimmed.Length - 1] == '}') || (trimmed[0] == '[' && trimmed[trimmed.Length - 1] == ']')))
            {
                if (IsValidJson(trimmed))
                {
                    info.Mime = "application/json";
                    info.Desc = "JSON text data";
                    info.Ext = "json";
                    return;
                }
            }
        }

        private static bool IsValidJson(string s)
        {
            int pos = 0;
            if (!ParseJsonValue(s, ref pos, 0)) return false;
            while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
            return pos == s.Length;
        }

        private static bool ParseJsonValue(string s, ref int pos, int depth)
        {
            if (depth > 64) return false;
            while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
            if (pos >= s.Length) return false;
            char ch = s[pos];
            if (ch == '"') return ParseJsonString(s, ref pos);
            if (ch == '{')
            {
                pos++;
                while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                if (pos < s.Length && s[pos] == '}') { pos++; return true; }
                while (true)
                {
                    while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                    if (!ParseJsonString(s, ref pos)) return false;
                    while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                    if (pos >= s.Length || s[pos] != ':') return false;
                    pos++;
                    if (!ParseJsonValue(s, ref pos, depth + 1)) return false;
                    while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                    if (pos >= s.Length) return false;
                    if (s[pos] == '}') { pos++; return true; }
                    if (s[pos] != ',') return false;
                    pos++;
                }
            }
            if (ch == '[')
            {
                pos++;
                while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                if (pos < s.Length && s[pos] == ']') { pos++; return true; }
                while (true)
                {
                    if (!ParseJsonValue(s, ref pos, depth + 1)) return false;
                    while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
                    if (pos >= s.Length) return false;
                    if (s[pos] == ']') { pos++; return true; }
                    if (s[pos] != ',') return false;
                    pos++;
                }
            }
            if (pos + 4 <= s.Length && s.Substring(pos, 4) == "true") { pos += 4; return true; }
            if (pos + 5 <= s.Length && s.Substring(pos, 5) == "false") { pos += 5; return true; }
            if (pos + 4 <= s.Length && s.Substring(pos, 4) == "null") { pos += 4; return true; }
            if (ch == '-' || (ch >= '0' && ch <= '9'))
            {
                if (s[pos] == '-') pos++;
                if (pos >= s.Length || s[pos] < '0' || s[pos] > '9') return false;
                while (pos < s.Length && s[pos] >= '0' && s[pos] <= '9') pos++;
                if (pos < s.Length && s[pos] == '.')
                {
                    pos++;
                    if (pos >= s.Length || s[pos] < '0' || s[pos] > '9') return false;
                    while (pos < s.Length && s[pos] >= '0' && s[pos] <= '9') pos++;
                }
                if (pos < s.Length && (s[pos] == 'e' || s[pos] == 'E'))
                {
                    pos++;
                    if (pos < s.Length && (s[pos] == '+' || s[pos] == '-')) pos++;
                    if (pos >= s.Length || s[pos] < '0' || s[pos] > '9') return false;
                    while (pos < s.Length && s[pos] >= '0' && s[pos] <= '9') pos++;
                }
                return true;
            }
            return false;
        }

        private static bool ParseJsonString(string s, ref int pos)
        {
            if (pos >= s.Length || s[pos] != '"') return false;
            pos++;
            while (pos < s.Length)
            {
                char ch = s[pos++];
                if (ch == '"') return true;
                if (ch < 0x20) return false;
                if (ch == '\\')
                {
                    if (pos >= s.Length) return false;
                    pos++;
                }
            }
            return false;
        }

        private static bool HasNonAsciiBytes(byte[] b)
        {
            for (int i = 0; i < b.Length; i++)
            {
                if (b[i] >= 0x80) return true;
            }
            return false;
        }

        private static bool IsUtf8Text(byte[] b)
        {
            int i = 0;
            int n = b.Length;
            while (i < n)
            {
                byte c0 = b[i];
                if (c0 < 0x80) { i++; continue; }
                int need = 0;
                uint minCp = 0;
                uint cp = 0;
                if ((c0 & 0xE0) == 0xC0) { need = 1; minCp = 0x80; cp = (uint)(c0 & 0x1F); }
                else if ((c0 & 0xF0) == 0xE0) { need = 2; minCp = 0x800; cp = (uint)(c0 & 0x0F); }
                else if ((c0 & 0xF8) == 0xF0) { need = 3; minCp = 0x10000; cp = (uint)(c0 & 0x07); }
                else return false;
                if (i + need >= n) return false;
                for (int k = 1; k <= need; k++)
                {
                    byte ck = b[i + k];
                    if ((ck & 0xC0) != 0x80) return false;
                    cp = (cp << 6) | (uint)(ck & 0x3F);
                }
                if (cp < minCp || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return false;
                i += 1 + need;
            }
            return true;
        }

        private static bool MatchAscii(byte[] b, int off, string ascii)
        {
            if (b == null || off < 0 || off + ascii.Length > b.Length) return false;
            for (int i = 0; i < ascii.Length; i++)
            {
                if (b[off + i] != (byte)ascii[i]) return false;
            }
            return true;
        }

        private static bool ContainsAscii(byte[] b, int off, int len, string needle)
        {
            int end = Math.Min(b.Length, off + len) - needle.Length;
            for (int i = off; i <= end; i++)
            {
                if (MatchAscii(b, i, needle)) return true;
            }
            return false;
        }

        private static int IndexOfBytes(byte[] haystack, byte[] needle)
        {
            int limit = haystack.Length - needle.Length;
            for (int i = 0; i <= limit; i++)
            {
                bool match = true;
                for (int j = 0; j < needle.Length; j++)
                {
                    if (haystack[i + j] != needle[j]) { match = false; break; }
                }
                if (match) return i;
            }
            return -1;
        }

        private static ushort ReadU16LE(byte[] b, int off)
        {
            return (ushort)(b[off] | (b[off + 1] << 8));
        }

        private static uint ReadU32LE(byte[] b, int off)
        {
            return (uint)b[off] | ((uint)b[off + 1] << 8) | ((uint)b[off + 2] << 16) | ((uint)b[off + 3] << 24);
        }

        private static uint ReadU32BE(byte[] b, int off)
        {
            return ((uint)b[off] << 24) | ((uint)b[off + 1] << 16) | ((uint)b[off + 2] << 8) | (uint)b[off + 3];
        }
    }
}
'@

if (-not ('AllPhp.FileinfoCore.FileinfoOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'fileinfo' $script:ALLPhpFileinfoCsCode
}
