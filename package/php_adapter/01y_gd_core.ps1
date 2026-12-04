# Phase 3 Batch 3-33: ext/gd runtime core (C# 5.0 pixel engine + pure codecs + gdiplus.dll bridge)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock (PS 5.1 .NET 4.x & pwsh 7.7 .NET 8/11 compatible).

$script:ALLPhpGdCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;

namespace AllPhp.GdCore
{
    public sealed class GdFontData
    {
        public int BuiltinId; // 1..5 for built-in fonts, 0 for custom loaded font
        public int NChars;
        public int Offset;
        public int Width;
        public int Height;
        public byte[] Data;

        public static GdFontData FromBuiltin(int id)
        {
            GdFontData f = new GdFontData();
            f.BuiltinId = id;
            f.NChars = 256;
            f.Offset = 0;
            switch (id)
            {
                case 1: f.Width = 5; f.Height = 8; break;
                case 2: f.Width = 6; f.Height = 13; break;
                case 3: f.Width = 7; f.Height = 13; break;
                case 4: f.Width = 8; f.Height = 16; break;
                default: f.Width = 9; f.Height = 15; break;
            }
            return f;
        }

        public static GdFontData LoadFromBytes(byte[] raw)
        {
            if (raw == null || raw.Length < 16) return null;
            GdCodec.LastFontErrorKind = null;
            if (raw == null || raw.Length < 16)
            {
                GdCodec.LastFontErrorKind = "EOF_HEADER";
                return null;
            }
            int nchars = BitConverter.ToInt32(raw, 0);
            int offset = BitConverter.ToInt32(raw, 4);
            int w = BitConverter.ToInt32(raw, 8);
            int h = BitConverter.ToInt32(raw, 12);
            if (nchars > 0 && w > 0 && h > 0)
            {
                long prod = (long)nchars * (long)w;
                if (prod > int.MaxValue || prod * (long)h > int.MaxValue)
                {
                    GdCodec.LastFontErrorKind = "INT_MAX";
                    return null;
                }
            }
            // Try big-endian fallback if little-endian values look invalid
            if (nchars <= 0 || nchars > 65536 || w <= 0 || w > 256 || h <= 0 || h > 256)
            {
                int beN = (raw[0] << 24) | (raw[1] << 16) | (raw[2] << 8) | raw[3];
                int beOff = (raw[4] << 24) | (raw[5] << 16) | (raw[6] << 8) | raw[7];
                int beW = (raw[8] << 24) | (raw[9] << 16) | (raw[10] << 8) | raw[11];
                int beH = (raw[12] << 24) | (raw[13] << 16) | (raw[14] << 8) | raw[15];
                if (beN > 0 && beW > 0 && beH > 0)
                {
                    long beProd = (long)beN * (long)beW;
                    if (beProd > int.MaxValue || beProd * (long)beH > int.MaxValue)
                    {
                        GdCodec.LastFontErrorKind = "INT_MAX";
                        return null;
                    }
                }
                nchars = beN;
                offset = beOff;
                w = beW;
                h = beH;
            }
            if (nchars <= 0 || nchars > 65536 || w <= 0 || w > 256 || h <= 0 || h > 256)
            {
                GdCodec.LastFontErrorKind = "INVALID_HEADER";
                return null;
            }
            int bodyLen = raw.Length - 16;
            if (bodyLen <= 0)
            {
                GdCodec.LastFontErrorKind = "INT_MAX";
                return null;
            }
            GdFontData f = new GdFontData();
            f.BuiltinId = 0;
            f.NChars = nchars;
            f.Offset = offset;
            f.Width = w;
            f.Height = h;
            f.Data = new byte[bodyLen];
            Buffer.BlockCopy(raw, 16, f.Data, 0, bodyLen);
            return f;
        }
    }

    internal static class BuiltinFont5x7
    {
        // Compact 5x7 column-free row-major (5-bit per row, 7 rows) glyphs for ASCII 32..126
        private static readonly byte[][] Rows = BuildGlyphTable();

        private static byte[][] BuildGlyphTable()
        {
            byte[][] t = new byte[128][];
            for (int i = 0; i < 128; i++) t[i] = new byte[] { 0x1F, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1F };
            t[' '] = new byte[] { 0, 0, 0, 0, 0, 0, 0 };
            t['!'] = new byte[] { 4, 4, 4, 4, 4, 0, 4 };
            t['"'] = new byte[] { 10, 10, 10, 0, 0, 0, 0 };
            t['#'] = new byte[] { 10, 31, 10, 10, 31, 10, 0 };
            t['$'] = new byte[] { 4, 15, 20, 14, 5, 30, 4 };
            t['%'] = new byte[] { 24, 25, 2, 4, 8, 19, 3 };
            t['&'] = new byte[] { 12, 18, 20, 8, 21, 18, 13 };
            t['\''] = new byte[] { 4, 4, 8, 0, 0, 0, 0 };
            t['('] = new byte[] { 2, 4, 8, 8, 8, 4, 2 };
            t[')'] = new byte[] { 8, 4, 2, 2, 2, 4, 8 };
            t['*'] = new byte[] { 0, 4, 21, 14, 21, 4, 0 };
            t['+'] = new byte[] { 0, 4, 4, 31, 4, 4, 0 };
            t[','] = new byte[] { 0, 0, 0, 0, 4, 4, 8 };
            t['-'] = new byte[] { 0, 0, 0, 31, 0, 0, 0 };
            t['.'] = new byte[] { 0, 0, 0, 0, 0, 12, 12 };
            t['/'] = new byte[] { 1, 2, 2, 4, 8, 8, 16 };
            t['0'] = new byte[] { 14, 17, 19, 21, 25, 17, 14 };
            t['1'] = new byte[] { 4, 12, 4, 4, 4, 4, 14 };
            t['2'] = new byte[] { 14, 17, 1, 6, 8, 16, 31 };
            t['3'] = new byte[] { 31, 2, 4, 6, 1, 17, 14 };
            t['4'] = new byte[] { 2, 6, 10, 18, 31, 2, 2 };
            t['5'] = new byte[] { 31, 16, 30, 1, 1, 17, 14 };
            t['6'] = new byte[] { 6, 8, 16, 30, 17, 17, 14 };
            t['7'] = new byte[] { 31, 1, 2, 4, 8, 8, 8 };
            t['8'] = new byte[] { 14, 17, 17, 14, 17, 17, 14 };
            t['9'] = new byte[] { 14, 17, 17, 15, 1, 2, 12 };
            t[':'] = new byte[] { 0, 12, 12, 0, 12, 12, 0 };
            t[';'] = new byte[] { 0, 12, 12, 0, 12, 4, 8 };
            t['<'] = new byte[] { 2, 4, 8, 16, 8, 4, 2 };
            t['='] = new byte[] { 0, 0, 31, 0, 31, 0, 0 };
            t['>'] = new byte[] { 8, 4, 2, 1, 2, 4, 8 };
            t['?'] = new byte[] { 14, 17, 1, 2, 4, 0, 4 };
            t['@'] = new byte[] { 14, 17, 23, 21, 23, 16, 14 };
            t['A'] = new byte[] { 14, 17, 17, 31, 17, 17, 17 };
            t['B'] = new byte[] { 30, 17, 17, 30, 17, 17, 30 };
            t['C'] = new byte[] { 14, 17, 16, 16, 16, 17, 14 };
            t['D'] = new byte[] { 28, 18, 17, 17, 17, 18, 28 };
            t['E'] = new byte[] { 31, 16, 16, 30, 16, 16, 31 };
            t['F'] = new byte[] { 31, 16, 16, 30, 16, 16, 16 };
            t['G'] = new byte[] { 14, 17, 16, 23, 17, 17, 15 };
            t['H'] = new byte[] { 17, 17, 17, 31, 17, 17, 17 };
            t['I'] = new byte[] { 14, 4, 4, 4, 4, 4, 14 };
            t['J'] = new byte[] { 7, 2, 2, 2, 2, 18, 12 };
            t['K'] = new byte[] { 17, 18, 20, 24, 20, 18, 17 };
            t['L'] = new byte[] { 16, 16, 16, 16, 16, 16, 31 };
            t['M'] = new byte[] { 17, 27, 21, 21, 17, 17, 17 };
            t['N'] = new byte[] { 17, 25, 21, 19, 17, 17, 17 };
            t['O'] = new byte[] { 14, 17, 17, 17, 17, 17, 14 };
            t['P'] = new byte[] { 30, 17, 17, 30, 16, 16, 16 };
            t['Q'] = new byte[] { 14, 17, 17, 17, 21, 18, 13 };
            t['R'] = new byte[] { 30, 17, 17, 30, 20, 18, 17 };
            t['S'] = new byte[] { 15, 16, 16, 14, 1, 1, 30 };
            t['T'] = new byte[] { 31, 4, 4, 4, 4, 4, 4 };
            t['U'] = new byte[] { 17, 17, 17, 17, 17, 17, 14 };
            t['V'] = new byte[] { 17, 17, 17, 17, 17, 10, 4 };
            t['W'] = new byte[] { 17, 17, 17, 21, 21, 27, 17 };
            t['X'] = new byte[] { 17, 17, 10, 4, 10, 17, 17 };
            t['Y'] = new byte[] { 17, 17, 10, 4, 4, 4, 4 };
            t['Z'] = new byte[] { 31, 1, 2, 4, 8, 16, 31 };
            t['['] = new byte[] { 14, 8, 8, 8, 8, 8, 14 };
            t['\\'] = new byte[] { 16, 8, 8, 4, 2, 2, 1 };
            t[']'] = new byte[] { 14, 2, 2, 2, 2, 2, 14 };
            t['^'] = new byte[] { 4, 10, 17, 0, 0, 0, 0 };
            t['_'] = new byte[] { 0, 0, 0, 0, 0, 0, 31 };
            t['`'] = new byte[] { 8, 4, 2, 0, 0, 0, 0 };
            t['a'] = new byte[] { 0, 0, 14, 1, 15, 17, 15 };
            t['b'] = new byte[] { 16, 16, 22, 25, 17, 17, 30 };
            t['c'] = new byte[] { 0, 0, 14, 16, 16, 17, 14 };
            t['d'] = new byte[] { 1, 1, 13, 19, 17, 17, 15 };
            t['e'] = new byte[] { 0, 0, 14, 17, 31, 16, 14 };
            t['f'] = new byte[] { 6, 9, 8, 28, 8, 8, 8 };
            t['g'] = new byte[] { 0, 15, 17, 17, 15, 1, 14 };
            t['h'] = new byte[] { 16, 16, 22, 25, 17, 17, 17 };
            t['i'] = new byte[] { 4, 0, 12, 4, 4, 4, 14 };
            t['j'] = new byte[] { 2, 0, 6, 2, 2, 18, 12 };
            t['k'] = new byte[] { 16, 16, 18, 20, 24, 20, 18 };
            t['l'] = new byte[] { 12, 4, 4, 4, 4, 4, 14 };
            t['m'] = new byte[] { 0, 0, 26, 21, 21, 17, 17 };
            t['n'] = new byte[] { 0, 0, 22, 25, 17, 17, 17 };
            t['o'] = new byte[] { 0, 0, 14, 17, 17, 17, 14 };
            t['p'] = new byte[] { 0, 0, 30, 17, 30, 16, 16 };
            t['q'] = new byte[] { 0, 0, 13, 19, 15, 1, 1 };
            t['r'] = new byte[] { 0, 0, 22, 25, 16, 16, 16 };
            t['s'] = new byte[] { 0, 0, 14, 16, 14, 1, 30 };
            t['t'] = new byte[] { 8, 8, 28, 8, 8, 9, 6 };
            t['u'] = new byte[] { 0, 0, 17, 17, 17, 19, 13 };
            t['v'] = new byte[] { 0, 0, 17, 17, 17, 10, 4 };
            t['w'] = new byte[] { 0, 0, 17, 17, 21, 21, 10 };
            t['x'] = new byte[] { 0, 0, 17, 10, 4, 10, 17 };
            t['y'] = new byte[] { 0, 0, 17, 17, 15, 1, 14 };
            t['z'] = new byte[] { 0, 0, 31, 2, 4, 8, 31 };
            t['{'] = new byte[] { 2, 4, 4, 8, 4, 4, 2 };
            t['|'] = new byte[] { 4, 4, 4, 4, 4, 4, 4 };
            t['}'] = new byte[] { 8, 4, 4, 2, 4, 4, 8 };
            t['~'] = new byte[] { 0, 0, 8, 21, 2, 0, 0 };
            return t;
        }

        public static bool GetPixel(GdFontData font, int ch, int x, int y)
        {
            if (font == null || x < 0 || y < 0 || x >= font.Width || y >= font.Height) return false;
            if (font.BuiltinId == 0 && font.Data != null)
            {
                int idxChar = ch - font.Offset;
                if (idxChar < 0 || idxChar >= font.NChars) return false;
                int offset = idxChar * font.Width * font.Height + y * font.Width + x;
                if (offset < 0 || offset >= font.Data.Length) return false;
                return font.Data[offset] != 0;
            }
            if (ch < 32 || ch > 126) ch = '?';
            int gx = (x * 5) / Math.Max(1, font.Width);
            int gy = (y * 7) / Math.Max(1, font.Height);
            if (gx < 0 || gx >= 5 || gy < 0 || gy >= 7) return false;
            byte row = Rows[ch][gy];
            return ((row >> (4 - gx)) & 1) != 0;
        }
    }

    public sealed class GdImageData
    {
        public const int IMG_ARC_PIE = 0;
        public const int IMG_ARC_CHORD = 1;
        public const int IMG_ARC_NOFILL = 2;
        public const int IMG_ARC_EDGED = 4;

        public const int IMG_COLOR_TILED = -5;
        public const int IMG_COLOR_STYLED = -2;
        public const int IMG_COLOR_BRUSHED = -3;
        public const int IMG_COLOR_STYLEDBRUSHED = -4;
        public const int IMG_COLOR_TRANSPARENT = -6;

        public const int IMG_EFFECT_REPLACE = 0;
        public const int IMG_EFFECT_ALPHABLEND = 1;
        public const int IMG_EFFECT_NORMAL = 2;
        public const int IMG_EFFECT_OVERLAY = 3;
        public const int IMG_EFFECT_MULTIPLY = 4;

        public const int IMG_FLIP_HORIZONTAL = 1;
        public const int IMG_FLIP_VERTICAL = 2;
        public const int IMG_FLIP_BOTH = 3;

        public const int IMG_CROP_DEFAULT = 0;
        public const int IMG_CROP_TRANSPARENT = 1;
        public const int IMG_CROP_BLACK = 2;
        public const int IMG_CROP_WHITE = 3;
        public const int IMG_CROP_SIDES = 4;
        public const int IMG_CROP_THRESHOLD = 5;

        public int Width;
        public int Height;
        public bool IsTrueColor;
        public int[] Tpels;
        public byte[] Pixels;

        public int PaletteCount;
        public byte[] PalR = new byte[256];
        public byte[] PalG = new byte[256];
        public byte[] PalB = new byte[256];
        public byte[] PalA = new byte[256];
        public bool[] PalOpen = new bool[256];

        public int Transparent = -1;
        public bool AlphaBlending;
        public bool SaveAlpha;
        public bool Interlace;
        public bool AntiAlias;
        public int Thickness = 1;
        public int LayerEffect = IMG_EFFECT_NORMAL;
        public int Interpolation = 3; // IMG_BILINEAR_FIXED
        public int DpiX = 96;
        public int DpiY = 96;
        public int ClipX1;
        public int ClipY1;
        public int ClipX2;
        public int ClipY2;
        public int[] Style;
        public int StylePos;
        public GdImageData Brush;
        public GdImageData Tile;

        public static bool CheckPixelAlloc(int w, int h, int bytesPerPixel)
        {
            if (w <= 0 || h <= 0) return false;
            long pixels = (long)w * (long)h;
            if (pixels > int.MaxValue / Math.Max(1, bytesPerPixel))
            {
                GdCodec.LastRequestedBytes = pixels * (long)Math.Max(1, bytesPerPixel);
                return false;
            }
            long need = pixels * (long)bytesPerPixel;
            if (GdCodec.MaxAllocBytes > 0 && need > GdCodec.MaxAllocBytes)
            {
                GdCodec.LastRequestedBytes = need;
                return false;
            }
            return true;
        }

        public static GdImageData CreateTrueColor(int w, int h)
        {
            if (!CheckPixelAlloc(w, h, 4)) return null;
            GdImageData im = new GdImageData();
            im.Width = w;
            im.Height = h;
            im.IsTrueColor = true;
            im.Tpels = new int[w * h];
            im.AlphaBlending = true;
            im.ClipX1 = 0;
            im.ClipY1 = 0;
            im.ClipX2 = w - 1;
            im.ClipY2 = h - 1;
            for (int i = 0; i < 256; i++) im.PalOpen[i] = true;
            return im;
        }

        public static GdImageData CreatePalette(int w, int h)
        {
            if (!CheckPixelAlloc(w, h, 1)) return null;
            GdImageData im = new GdImageData();
            im.Width = w;
            im.Height = h;
            im.IsTrueColor = false;
            im.Pixels = new byte[w * h];
            im.AlphaBlending = false;
            im.ClipX1 = 0;
            im.ClipY1 = 0;
            im.ClipX2 = w - 1;
            im.ClipY2 = h - 1;
            for (int i = 0; i < 256; i++) im.PalOpen[i] = true;
            return im;
        }

        public static int PackTrueColor(int r, int g, int b, int a)
        {
            return ((a & 0x7F) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);
        }

        public static int AlphaBlendLibgd(int dst, int src)
        {
            int sa = (src >> 24) & 0x7F;
            if (sa == 0) return src;
            if (sa == 127) return dst;
            int da = (dst >> 24) & 0x7F;
            int sr = (src >> 16) & 0xFF;
            int sg = (src >> 8) & 0xFF;
            int sb = src & 0xFF;
            int dr = (dst >> 16) & 0xFF;
            int dg = (dst >> 8) & 0xFF;
            int db = dst & 0xFF;
            double sAlpha = 1.0 - (sa / 127.0);
            double dAlpha = 1.0 - (da / 127.0);
            double outA = sAlpha + dAlpha * (1.0 - sAlpha);
            int nr = (int)Math.Round(sr * sAlpha + dr * (1.0 - sAlpha));
            int ng = (int)Math.Round(sg * sAlpha + dg * (1.0 - sAlpha));
            int nb = (int)Math.Round(sb * sAlpha + db * (1.0 - sAlpha));
            int na = (int)Math.Round((1.0 - Math.Min(1.0, Math.Max(0.0, outA))) * 127.0);
            if (nr < 0) nr = 0; else if (nr > 255) nr = 255;
            if (ng < 0) ng = 0; else if (ng > 255) ng = 255;
            if (nb < 0) nb = 0; else if (nb > 255) nb = 255;
            if (na < 0) na = 0; else if (na > 127) na = 127;
            return PackTrueColor(nr, ng, nb, na);
        }

        private static int ClampByte(int v)
        {
            if (v < 0) return 0;
            if (v > 255) return 255;
            return v;
        }

        public int ColorAllocate(int r, int g, int b)
        {
            return ColorAllocateAlpha(r, g, b, 0);
        }

        public int ColorAllocateAlpha(int r, int g, int b, int a)
        {
            byte br = (byte)(r & 0xFF);
            byte bg = (byte)(g & 0xFF);
            byte bb = (byte)(b & 0xFF);
            byte ba = (byte)(a & 0x7F);
            if (IsTrueColor)
            {
                return PackTrueColor(br, bg, bb, ba);
            }
            for (int i = 0; i < PaletteCount; i++)
            {
                if (PalOpen[i])
                {
                    PalOpen[i] = false;
                    PalR[i] = br; PalG[i] = bg; PalB[i] = bb; PalA[i] = ba;
                    return i;
                }
            }
            if (PaletteCount >= 256) return -1;
            int idx = PaletteCount++;
            PalOpen[idx] = false;
            PalR[idx] = br; PalG[idx] = bg; PalB[idx] = bb; PalA[idx] = ba;
            return idx;
        }

        public void ColorDeallocate(int color)
        {
            if (!IsTrueColor && color >= 0 && color < PaletteCount)
            {
                PalOpen[color] = true;
            }
        }

        public int ColorExact(int r, int g, int b)
        {
            return ColorExactAlpha(r, g, b, 0);
        }

        public int ColorExactAlpha(int r, int g, int b, int a)
        {
            if (IsTrueColor) return PackTrueColor(r & 0xFF, g & 0xFF, b & 0xFF, a & 0x7F);
            for (int i = 0; i < PaletteCount; i++)
            {
                if (!PalOpen[i] && PalR[i] == (r & 0xFF) && PalG[i] == (g & 0xFF) && PalB[i] == (b & 0xFF) && PalA[i] == (a & 0x7F))
                {
                    return i;
                }
            }
            return -1;
        }

        public int ColorClosest(int r, int g, int b)
        {
            return ColorClosestAlpha(r, g, b, 0);
        }

        public int ColorClosestAlpha(int r, int g, int b, int a)
        {
            if (IsTrueColor) return PackTrueColor(r & 0xFF, g & 0xFF, b & 0xFF, a & 0x7F);
            int ct = -1;
            long minDist = long.MaxValue;
            for (int i = 0; i < PaletteCount; i++)
            {
                if (PalOpen[i]) continue;
                long dr = PalR[i] - r;
                long dg = PalG[i] - g;
                long db = PalB[i] - b;
                long da = PalA[i] - a;
                long d = dr * dr + dg * dg + db * db + da * da;
                if (d < minDist)
                {
                    minDist = d;
                    ct = i;
                }
            }
            return ct;
        }

        private static double ComputeHwbHue(int r, int g, int b, int w, int v)
        {
            if (v <= w) return -1.0;
            double f = (r == w) ? (double)(g - b) : ((g == w) ? (double)(b - r) : (double)(r - g));
            int i = (r == w) ? 3 : ((g == w) ? 5 : 1);
            return (double)i - f / (double)(v - w);
        }

        public int ColorClosestHwb(int r, int g, int b)
        {
            if (IsTrueColor) return PackTrueColor(r & 0xFF, g & 0xFF, b & 0xFF, 0);
            int best = -1;
            double bestDist = double.MaxValue;
            int w1i = Math.Min(r, Math.Min(g, b));
            int v1i = Math.Max(r, Math.Max(g, b));
            double w1 = w1i / 255.0;
            double b1 = 1.0 - v1i / 255.0;
            double h1 = ComputeHwbHue(r, g, b, w1i, v1i);
            for (int i = 0; i < PaletteCount; i++)
            {
                if (PalOpen[i]) continue;
                int pr = PalR[i], pg = PalG[i], pb = PalB[i];
                int w2i = Math.Min(pr, Math.Min(pg, pb));
                int v2i = Math.Max(pr, Math.Max(pg, pb));
                double w2 = w2i / 255.0;
                double b2 = 1.0 - v2i / 255.0;
                double h2 = ComputeHwbHue(pr, pg, pb, w2i, v2i);
                double dh = 0.0;
                if (h1 >= 0.0 && h2 >= 0.0)
                {
                    dh = Math.Abs(h1 - h2);
                    if (dh > 3.0) dh = 6.0 - dh;
                    dh /= 6.0;
                }
                double d = Math.Abs(w1 - w2) + Math.Abs(b1 - b2) + dh;
                if (d < bestDist) { bestDist = d; best = i; }
            }
            return best;
        }

        public int ColorResolve(int r, int g, int b)
        {
            return ColorResolveAlpha(r, g, b, 0);
        }

        public int ColorResolveAlpha(int r, int g, int b, int a)
        {
            int c = ColorExactAlpha(r, g, b, a);
            if (c >= 0) return c;
            c = ColorAllocateAlpha(r, g, b, a);
            if (c >= 0) return c;
            return ColorClosestAlpha(r, g, b, a);
        }

        public bool ColorSet(int index, int r, int g, int b, int a)
        {
            if (IsTrueColor) return false;
            if (index < 0 || index >= PaletteCount || PalOpen[index]) return false;
            PalR[index] = (byte)(r & 0xFF);
            PalG[index] = (byte)(g & 0xFF);
            PalB[index] = (byte)(b & 0xFF);
            PalA[index] = (byte)(a & 0x7F);
            return true;
        }

        public int ColorTransparent(int color)
        {
            if (color == -1) { Transparent = -1; return -1; }
            if (!IsTrueColor)
            {
                if (color >= 0 && color < PaletteCount) Transparent = color;
            }
            else
            {
                Transparent = color;
            }
            return Transparent;
        }

        public void PaletteCopy(GdImageData src)
        {
            if (src == null || IsTrueColor) return;
            PaletteCount = src.PaletteCount;
            for (int i = 0; i < 256; i++)
            {
                PalR[i] = src.PalR[i];
                PalG[i] = src.PalG[i];
                PalB[i] = src.PalB[i];
                PalA[i] = src.PalA[i];
                PalOpen[i] = src.PalOpen[i];
            }
            Transparent = src.Transparent;
        }

        public bool PaletteToTrueColor()
        {
            if (IsTrueColor) return true;
            if (!CheckPixelAlloc(Width, Height, 4)) return false;
            int total = Width * Height;
            int[] tp = new int[total];
            for (int i = 0; i < total; i++)
            {
                int idx = Pixels[i];
                int a = (idx == Transparent) ? 127 : PalA[idx];
                tp[i] = PackTrueColor(PalR[idx], PalG[idx], PalB[idx], a);
            }
            Tpels = tp;
            Pixels = null;
            IsTrueColor = true;
            AlphaBlending = true;
            PaletteCount = 0;
            return true;
        }

        public bool TrueColorToPalette(bool dither, int numColors)
        {
            if (numColors <= 0 || numColors > 256) return false;
            if (!IsTrueColor) return true;
            int total = Width * Height;
            byte[] pix = new byte[total];
            int[] palCols = new int[256];
            int pCount = 0;
            Dictionary<int, int> exactMap = new Dictionary<int, int>();

            // Fast exact color scan first
            bool tooMany = false;
            for (int i = 0; i < total; i++)
            {
                int c = Tpels[i] & 0x00FFFFFF;
                int found;
                if (!exactMap.TryGetValue(c, out found))
                {
                    if (pCount >= numColors)
                    {
                        tooMany = true;
                        break;
                    }
                    found = pCount++;
                    palCols[found] = Tpels[i];
                    exactMap[c] = found;
                }
                pix[i] = (byte)found;
            }

            if (tooMany)
            {
                // Pick top distinct colors actually present in the image (sampling if huge) to avoid inventing absent pure white
                Dictionary<int, int> hist = new Dictionary<int, int>();
                int step = Math.Max(1, total / 32768);
                for (int i = 0; i < total; i += step)
                {
                    int rgb = Tpels[i] & 0x00FFFFFF;
                    int cnt;
                    if (hist.TryGetValue(rgb, out cnt)) hist[rgb] = cnt + 1;
                    else hist[rgb] = 1;
                }
                List<KeyValuePair<int, int>> sorted = new List<KeyValuePair<int, int>>(hist);
                sorted.Sort(delegate(KeyValuePair<int, int> a, KeyValuePair<int, int> b) { return b.Value.CompareTo(a.Value); });
                pCount = 0;
                HashSet<int> usedRgb = new HashSet<int>();
                for (int i = 0; i < sorted.Count && pCount < numColors; i++)
                {
                    int c = sorted[i].Key;
                    if (usedRgb.Add(c)) palCols[pCount++] = c;
                }
                // Fill any remaining slots up to numColors (without duplicating 0xFFFFFF) if needed
                int fillVal = 0x010101;
                while (pCount < numColors && fillVal < 0xFFFFFF)
                {
                    if (usedRgb.Add(fillVal)) palCols[pCount++] = fillVal;
                    fillVal += 0x010203;
                }
                for (int i = 0; i < total; i++)
                {
                    int tc = Tpels[i];
                    int tr = (tc >> 16) & 0xFF;
                    int tg = (tc >> 8) & 0xFF;
                    int tb = tc & 0xFF;
                    int best = 0;
                    int bestD = int.MaxValue;
                    for (int k = 0; k < pCount; k++)
                    {
                        int pr = (palCols[k] >> 16) & 0xFF;
                        int pg = (palCols[k] >> 8) & 0xFF;
                        int pb = palCols[k] & 0xFF;
                        int dist = (tr - pr) * (tr - pr) + (tg - pg) * (tg - pg) + (tb - pb) * (tb - pb);
                        if (dist < bestD) { bestD = dist; best = k; if (dist == 0) break; }
                    }
                    pix[i] = (byte)best;
                }
            }

            IsTrueColor = false;
            Pixels = pix;
            Tpels = null;
            AlphaBlending = false;
            PaletteCount = pCount;
            for (int i = 0; i < 256; i++)
            {
                if (i < pCount)
                {
                    PalOpen[i] = false;
                    PalR[i] = (byte)((palCols[i] >> 16) & 0xFF);
                    PalG[i] = (byte)((palCols[i] >> 8) & 0xFF);
                    PalB[i] = (byte)(palCols[i] & 0xFF);
                    PalA[i] = (byte)((palCols[i] >> 24) & 0x7F);
                }
                else
                {
                    PalOpen[i] = true;
                }
            }
            return true;
        }

        public bool InBounds(int x, int y)
        {
            return x >= 0 && y >= 0 && x < Width && y < Height;
        }

        public bool InClip(int x, int y)
        {
            return x >= ClipX1 && y >= ClipY1 && x <= ClipX2 && y <= ClipY2 && x >= 0 && y >= 0 && x < Width && y < Height;
        }

        public int GetRawPixel(int x, int y)
        {
            if (x < 0 || y < 0 || x >= Width || y >= Height) return 0;
            if (IsTrueColor) return Tpels[y * Width + x];
            return Pixels[y * Width + x];
        }

        public int GetRgbaPixel(int x, int y)
        {
            if (x < 0 || y < 0 || x >= Width || y >= Height) return 0;
            if (IsTrueColor) return Tpels[y * Width + x];
            int idx = Pixels[y * Width + x];
            int a = (idx == Transparent) ? 127 : PalA[idx];
            return PackTrueColor(PalR[idx], PalG[idx], PalB[idx], a);
        }

        public void SetClip(int x1, int y1, int x2, int y2)
        {
            if (x1 > x2) { int t = x1; x1 = x2; x2 = t; }
            if (y1 > y2) { int t = y1; y1 = y2; y2 = t; }
            if (x1 < 0) x1 = 0;
            if (y1 < 0) y1 = 0;
            if (x2 >= Width) x2 = Width - 1;
            if (y2 >= Height) y2 = Height - 1;
            ClipX1 = x1; ClipY1 = y1; ClipX2 = x2; ClipY2 = y2;
        }

        public void SetPixel(int x, int y, int color)
        {
            if (color == IMG_COLOR_TILED)
            {
                if (!InClip(x, y) || Tile == null) return;
                int tx = ((x % Tile.Width) + Tile.Width) % Tile.Width;
                int ty = ((y % Tile.Height) + Tile.Height) % Tile.Height;
                int tc = Tile.GetRgbaPixel(tx, ty);
                if (IsTrueColor) SetTrueColorPixel(x, y, tc);
                else
                {
                    int idx = Tile.GetRawPixel(tx, ty);
                    if (!Tile.IsTrueColor && idx == Tile.Transparent) return;
                    SetDirectPixel(x, y, IsTrueColor ? tc : ColorResolveAlpha((tc >> 16) & 0xFF, (tc >> 8) & 0xFF, tc & 0xFF, (tc >> 24) & 0x7F));
                }
                return;
            }
            if (color == IMG_COLOR_STYLED || color == IMG_COLOR_STYLEDBRUSHED)
            {
                if (Style == null || Style.Length == 0) return;
                int sc = Style[StylePos % Style.Length];
                StylePos = (StylePos + 1) % Style.Length;
                if (sc == IMG_COLOR_TRANSPARENT) return;
                if (color == IMG_COLOR_STYLEDBRUSHED && Brush != null)
                {
                    StampBrush(x, y);
                }
                else
                {
                    SetDirectPixel(x, y, sc);
                }
                return;
            }
            if (color == IMG_COLOR_BRUSHED)
            {
                if (Brush != null) StampBrush(x, y);
                return;
            }
            if (color == IMG_COLOR_TRANSPARENT) return;
            SetDirectPixel(x, y, color);
        }

        private void StampBrush(int cx, int cy)
        {
            if (Brush == null) return;
            int ox = Brush.Width / 2;
            int oy = Brush.Height / 2;
            for (int by = 0; by < Brush.Height; by++)
            {
                for (int bx = 0; bx < Brush.Width; bx++)
                {
                    if (Brush.IsTrueColor)
                    {
                        int c = Brush.Tpels[by * Brush.Width + bx];
                        if (((c >> 24) & 0x7F) == 127) continue;
                        SetDirectPixel(cx - ox + bx, cy - oy + by, IsTrueColor ? c : ColorResolveAlpha((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF, (c >> 24) & 0x7F));
                    }
                    else
                    {
                        int idx = Brush.Pixels[by * Brush.Width + bx];
                        if (idx == Brush.Transparent) continue;
                        int r = Brush.PalR[idx], g = Brush.PalG[idx], b = Brush.PalB[idx], a = Brush.PalA[idx];
                        SetDirectPixel(cx - ox + bx, cy - oy + by, IsTrueColor ? PackTrueColor(r, g, b, a) : ColorResolveAlpha(r, g, b, a));
                    }
                }
            }
        }

        private void SetTrueColorPixel(int x, int y, int src)
        {
            int pos = y * Width + x;
            if (!AlphaBlending || LayerEffect == IMG_EFFECT_REPLACE)
            {
                Tpels[pos] = src;
                return;
            }
            if (LayerEffect == IMG_EFFECT_NORMAL || LayerEffect == IMG_EFFECT_ALPHABLEND)
            {
                Tpels[pos] = AlphaBlendLibgd(Tpels[pos], src);
                return;
            }
            int dst = Tpels[pos];
            int sr = (src >> 16) & 0xFF, sg = (src >> 8) & 0xFF, sb = src & 0xFF, sa = (src >> 24) & 0x7F;
            int dr = (dst >> 16) & 0xFF, dg = (dst >> 8) & 0xFF, db = dst & 0xFF;
            if (LayerEffect == IMG_EFFECT_MULTIPLY)
            {
                Tpels[pos] = PackTrueColor((sr * dr) / 255, (sg * dg) / 255, (sb * db) / 255, sa);
            }
            else if (LayerEffect == IMG_EFFECT_OVERLAY)
            {
                int nr = dr < 128 ? (2 * dr * sr) / 255 : 255 - (2 * (255 - dr) * (255 - sr)) / 255;
                int ng = dg < 128 ? (2 * dg * sg) / 255 : 255 - (2 * (255 - dg) * (255 - sg)) / 255;
                int nb = db < 128 ? (2 * db * sb) / 255 : 255 - (2 * (255 - db) * (255 - sb)) / 255;
                Tpels[pos] = PackTrueColor(ClampByte(nr), ClampByte(ng), ClampByte(nb), sa);
            }
        }

        private void SetDirectPixel(int x, int y, int color)
        {
            if (!InClip(x, y)) return;
            if (IsTrueColor)
            {
                SetTrueColorPixel(x, y, color);
            }
            else if (color >= 0 && color < 256)
            {
                Pixels[y * Width + x] = (byte)color;
            }
        }

        public void DrawLine(int x1, int y1, int x2, int y2, int color)
        {
            if (Thickness <= 1)
            {
                DrawThinLine(x1, y1, x2, y2, color);
                return;
            }
            int half = Thickness / 2;
            int dx = Math.Abs(x2 - x1);
            int dy = Math.Abs(y2 - y1);
            if (dx >= dy)
            {
                for (int off = -half; off < Thickness - half; off++)
                {
                    DrawThinLine(x1, y1 + off, x2, y2 + off, color);
                }
            }
            else
            {
                for (int off = -half; off < Thickness - half; off++)
                {
                    DrawThinLine(x1 + off, y1, x2 + off, y2, color);
                }
            }
        }

        private int OutCode(double x, double y)
        {
            int code = 0;
            if (x < ClipX1) code |= 1;
            else if (x > ClipX2) code |= 2;
            if (y < ClipY1) code |= 4;
            else if (y > ClipY2) code |= 8;
            return code;
        }

        private void DrawThinLine(int x1, int y1, int x2, int y2, int color)
        {
            double fx1 = x1, fy1 = y1, fx2 = x2, fy2 = y2;
            int c1 = OutCode(fx1, fy1);
            int c2 = OutCode(fx2, fy2);
            bool accept = false;
            for (int iter = 0; iter < 16; iter++)
            {
                if ((c1 | c2) == 0) { accept = true; break; }
                if ((c1 & c2) != 0) break;
                int cOut = (c1 != 0) ? c1 : c2;
                double x = 0, y = 0;
                if ((cOut & 8) != 0)
                {
                    x = fx1 + (fx2 - fx1) * (ClipY2 - fy1) / (fy2 - fy1);
                    y = ClipY2;
                }
                else if ((cOut & 4) != 0)
                {
                    x = fx1 + (fx2 - fx1) * (ClipY1 - fy1) / (fy2 - fy1);
                    y = ClipY1;
                }
                else if ((cOut & 2) != 0)
                {
                    y = fy1 + (fy2 - fy1) * (ClipX2 - fx1) / (fx2 - fx1);
                    x = ClipX2;
                }
                else
                {
                    y = fy1 + (fy2 - fy1) * (ClipX1 - fx1) / (fx2 - fx1);
                    x = ClipX1;
                }
                if (cOut == c1) { fx1 = x; fy1 = y; c1 = OutCode(fx1, fy1); }
                else { fx2 = x; fy2 = y; c2 = OutCode(fx2, fy2); }
            }
            if (!accept) return;
            int ix1 = (int)Math.Round(fx1), iy1 = (int)Math.Round(fy1);
            int ix2 = (int)Math.Round(fx2), iy2 = (int)Math.Round(fy2);
            long dx = Math.Abs((long)ix2 - (long)ix1);
            long dy = Math.Abs((long)iy2 - (long)iy1);
            int sx = ix1 < ix2 ? 1 : -1;
            int sy = iy1 < iy2 ? 1 : -1;
            long err = dx - dy;
            while (true)
            {
                SetPixel(ix1, iy1, color);
                if (ix1 == ix2 && iy1 == iy2) break;
                long e2 = 2L * err;
                if (e2 > -dy) { err -= dy; ix1 += sx; }
                if (e2 < dx) { err += dx; iy1 += sy; }
            }
        }

        public void DrawDashedLine(int x1, int y1, int x2, int y2, int color)
        {
            int dx = Math.Abs(x2 - x1);
            int dy = Math.Abs(y2 - y1);
            int sx = x1 < x2 ? 1 : -1;
            int sy = y1 < y2 ? 1 : -1;
            int err = dx - dy;
            int cnt = 0;
            while (true)
            {
                if ((cnt / 4) % 2 == 0) SetPixel(x1, y1, color);
                cnt++;
                if (x1 == x2 && y1 == y2) break;
                int e2 = 2 * err;
                if (e2 > -dy) { err -= dy; x1 += sx; }
                if (e2 < dx) { err += dx; y1 += sy; }
            }
        }

        public void DrawRectangle(int x1, int y1, int x2, int y2, int color)
        {
            if (x1 > x2) { int t = x1; x1 = x2; x2 = t; }
            if (y1 > y2) { int t = y1; y1 = y2; y2 = t; }
            DrawLine(x1, y1, x2, y1, color);
            DrawLine(x1, y2, x2, y2, color);
            if (y2 - y1 > 1)
            {
                DrawLine(x1, y1 + 1, x1, y2 - 1, color);
                DrawLine(x2, y1 + 1, x2, y2 - 1, color);
            }
        }

        public void FilledRectangle(int x1, int y1, int x2, int y2, int color)
        {
            if (x1 > x2) { int t = x1; x1 = x2; x2 = t; }
            if (y1 > y2) { int t = y1; y1 = y2; y2 = t; }
            int cx1 = Math.Max(x1, ClipX1);
            int cy1 = Math.Max(y1, ClipY1);
            int cx2 = Math.Min(x2, ClipX2);
            int cy2 = Math.Min(y2, ClipY2);
            for (int y = cy1; y <= cy2; y++)
            {
                for (int x = cx1; x <= cx2; x++)
                {
                    SetPixel(x, y, color);
                }
            }
        }

        public void DrawPolygon(int[] xs, int[] ys, int color, bool closed)
        {
            int n = xs.Length;
            if (n < 2) return;
            for (int i = 0; i < n - 1; i++)
            {
                DrawLine(xs[i], ys[i], xs[i + 1], ys[i + 1], color);
            }
            if (closed && n > 2)
            {
                DrawLine(xs[n - 1], ys[n - 1], xs[0], ys[0], color);
            }
        }

        public void FilledPolygon(int[] xs, int[] ys, int color)
        {
            int n = xs.Length;
            if (n < 3) return;
            int minY = ys[0], maxY = ys[0];
            for (int i = 1; i < n; i++)
            {
                if (ys[i] < minY) minY = ys[i];
                if (ys[i] > maxY) maxY = ys[i];
            }
            if (minY < ClipY1) minY = ClipY1;
            if (maxY > ClipY2) maxY = ClipY2;
            int[] nodes = new int[n + 2];
            for (int y = minY; y <= maxY; y++)
            {
                int nodeCount = 0;
                int j = n - 1;
                for (int i = 0; i < n; i++)
                {
                    if ((ys[i] < y && ys[j] >= y) || (ys[j] < y && ys[i] >= y))
                    {
                        nodes[nodeCount++] = xs[i] + (int)Math.Round(((double)(y - ys[i]) / (ys[j] - ys[i])) * (xs[j] - xs[i]));
                    }
                    j = i;
                }
                Array.Sort(nodes, 0, nodeCount);
                for (int i = 0; i + 1 < nodeCount; i += 2)
                {
                    int xStart = Math.Max(ClipX1, nodes[i]);
                    int xEnd = Math.Min(ClipX2, nodes[i + 1]);
                    for (int x = xStart; x <= xEnd; x++)
                    {
                        SetPixel(x, y, color);
                    }
                }
            }
        }

        public void DrawArc(int cx, int cy, int w, int h, int startDeg, int endDeg, int color, int style, bool filled)
        {
            if (w <= 0 || h <= 0) return;
            int rx = w / 2;
            int ry = h / 2;
            while (endDeg < startDeg) endDeg += 360;
            if (endDeg - startDeg > 360) endDeg = startDeg + 360;
            if (startDeg == endDeg) endDeg = startDeg + 360;

            long stepsL = (long)w + (long)h;
            int steps = (int)Math.Min(4096L, Math.Max(36L, stepsL));
            double sRad = startDeg * Math.PI / 180.0;
            double eRad = endDeg * Math.PI / 180.0;

            if (!filled)
            {
                int prevX = cx + (int)Math.Round(rx * Math.Cos(sRad));
                int prevY = cy + (int)Math.Round(ry * Math.Sin(sRad));
                for (int i = 1; i <= steps; i++)
                {
                    double ang = sRad + (eRad - sRad) * i / steps;
                    int nx = cx + (int)Math.Round(rx * Math.Cos(ang));
                    int ny = cy + (int)Math.Round(ry * Math.Sin(ang));
                    DrawLine(prevX, prevY, nx, ny, color);
                    prevX = nx; prevY = ny;
                }
                return;
            }

            if ((style & IMG_ARC_NOFILL) != 0)
            {
                if ((style & IMG_ARC_CHORD) != 0)
                {
                    int x1 = cx + (int)Math.Round(rx * Math.Cos(sRad));
                    int y1 = cy + (int)Math.Round(ry * Math.Sin(sRad));
                    int x2 = cx + (int)Math.Round(rx * Math.Cos(eRad));
                    int y2 = cy + (int)Math.Round(ry * Math.Sin(eRad));
                    DrawLine(x1, y1, x2, y2, color);
                }
                else
                {
                    DrawArc(cx, cy, w, h, startDeg, endDeg, color, 0, false);
                }
                if ((style & IMG_ARC_EDGED) != 0)
                {
                    DrawLine(cx, cy, cx + (int)Math.Round(rx * Math.Cos(sRad)), cy + (int)Math.Round(ry * Math.Sin(sRad)), color);
                    DrawLine(cx, cy, cx + (int)Math.Round(rx * Math.Cos(eRad)), cy + (int)Math.Round(ry * Math.Sin(eRad)), color);
                }
                return;
            }

            List<int> pxList = new List<int>();
            List<int> pyList = new List<int>();
            if ((style & IMG_ARC_CHORD) == 0)
            {
                pxList.Add(cx);
                pyList.Add(cy);
            }
            for (int i = 0; i <= steps; i++)
            {
                double ang = sRad + (eRad - sRad) * i / steps;
                pxList.Add(cx + (int)Math.Round(rx * Math.Cos(ang)));
                pyList.Add(cy + (int)Math.Round(ry * Math.Sin(ang)));
                if ((style & IMG_ARC_CHORD) != 0 && i == 0) break;
            }
            if ((style & IMG_ARC_CHORD) != 0)
            {
                pxList.Add(cx + (int)Math.Round(rx * Math.Cos(eRad)));
                pyList.Add(cy + (int)Math.Round(ry * Math.Sin(eRad)));
                pxList.Add(cx);
                pyList.Add(cy);
            }
            FilledPolygon(pxList.ToArray(), pyList.ToArray(), color);
        }

        public void DrawEllipse(int cx, int cy, int w, int h, int color, bool filled)
        {
            if (w <= 0 || h <= 0) return;
            double a = w / 2.0;
            double b = h / 2.0;
            if (filled)
            {
                long minYL = Math.Max((long)ClipY1, (long)cy - (long)Math.Ceiling(b));
                long maxYL = Math.Min((long)ClipY2, (long)cy + (long)Math.Ceiling(b));
                for (long y = minYL; y <= maxYL; y++)
                {
                    double dy = (y - (double)cy) / b;
                    double inside = 1.0 - dy * dy;
                    if (inside < 0) continue;
                    double spanD = a * Math.Sqrt(inside);
                    long sxL = (spanD > 1e9) ? (long)ClipX1 : Math.Max((long)ClipX1, (long)cx - (long)Math.Floor(spanD));
                    long exL = (spanD > 1e9) ? (long)ClipX2 : Math.Min((long)ClipX2, (long)cx + (long)Math.Floor(spanD));
                    for (int x = (int)sxL; x <= (int)exL; x++) SetPixel(x, (int)y, color);
                }
            }
            else
            {
                if (w > 131072 || h > 131072)
                {
                    double s = Math.Max(0.0, a * a * 0.0); // Avoid long loops for huge out-of-bounds ellipses while scanning visible pixels
                    double a2 = a * a, b2 = b * b;
                    for (int y = ClipY1; y <= ClipY2; y++)
                    {
                        double dy = (y - (double)cy) / b;
                        double inside = 1.0 - dy * dy;
                        if (inside < 0) continue;
                        double xOff = a * Math.Sqrt(inside);
                        double lx = cx - xOff, rx = cx + xOff;
                        if (lx >= ClipX1 && lx <= ClipX2) SetPixel((int)Math.Round(lx), y, color);
                        if (rx >= ClipX1 && rx <= ClipX2) SetPixel((int)Math.Round(rx), y, color);
                    }
                    for (int x = ClipX1; x <= ClipX2; x++)
                    {
                        double dx = (x - (double)cx) / a;
                        double inside = 1.0 - dx * dx;
                        if (inside < 0) continue;
                        double yOff = b * Math.Sqrt(inside);
                        double ty = cy - yOff, by = cy + yOff;
                        if (ty >= ClipY1 && ty <= ClipY2) SetPixel(x, (int)Math.Round(ty), color);
                        if (by >= ClipY1 && by <= ClipY2) SetPixel(x, (int)Math.Round(by), color);
                    }
                    return;
                }
                DrawArc(cx, cy, w, h, 0, 360, color, 0, false);
            }
        }

        public void FloodFill(int x, int y, int fillColor)
        {
            if (!InClip(x, y)) return;
            if (!IsTrueColor && fillColor >= 0 && (fillColor >= PaletteCount || PalOpen[fillColor])) return;
            int targetColor = GetRawPixel(x, y);
            if (fillColor >= 0 && targetColor == fillColor) return;
            bool[] visited = new bool[Width * Height];
            Stack<int> stack = new Stack<int>();
            stack.Push(y * Width + x);
            while (stack.Count > 0)
            {
                int pos = stack.Pop();
                int py = pos / Width;
                int px = pos % Width;
                if (!InClip(px, py) || visited[pos]) continue;
                if (GetRawPixel(px, py) != targetColor) continue;
                int lx = px;
                while (lx > ClipX1 && !visited[py * Width + (lx - 1)] && GetRawPixel(lx - 1, py) == targetColor) lx--;
                int rx = px;
                while (rx < ClipX2 && !visited[py * Width + (rx + 1)] && GetRawPixel(rx + 1, py) == targetColor) rx++;
                for (int cx = lx; cx <= rx; cx++)
                {
                    visited[py * Width + cx] = true;
                    if (fillColor >= 0)
                    {
                        if (IsTrueColor) Tpels[py * Width + cx] = fillColor;
                        else SetDirectPixel(cx, py, fillColor);
                    }
                    else
                    {
                        SetPixel(cx, py, fillColor);
                    }
                    if (py > ClipY1 && !visited[(py - 1) * Width + cx] && GetRawPixel(cx, py - 1) == targetColor) stack.Push((py - 1) * Width + cx);
                    if (py < ClipY2 && !visited[(py + 1) * Width + cx] && GetRawPixel(cx, py + 1) == targetColor) stack.Push((py + 1) * Width + cx);
                }
            }
        }

        public void FloodFillToBorder(int x, int y, int borderColor, int fillColor)
        {
            if (!InClip(x, y)) return;
            if (GetRawPixel(x, y) == borderColor) return;
            bool[] visited = new bool[Width * Height];
            Stack<int> stack = new Stack<int>();
            stack.Push(y * Width + x);
            while (stack.Count > 0)
            {
                int pos = stack.Pop();
                int py = pos / Width;
                int px = pos % Width;
                if (!InClip(px, py) || visited[pos]) continue;
                int cur = GetRawPixel(px, py);
                if (cur == borderColor || (fillColor >= 0 && cur == fillColor)) continue;
                visited[pos] = true;
                if (IsTrueColor && fillColor >= 0)
                {
                    if (InClip(px, py)) Tpels[py * Width + px] = fillColor;
                }
                else
                {
                    SetPixel(px, py, fillColor);
                }
                if (px > ClipX1) stack.Push(py * Width + (px - 1));
                if (px < ClipX2) stack.Push(py * Width + (px + 1));
                if (py > ClipY1) stack.Push((py - 1) * Width + px);
                if (py < ClipY2) stack.Push((py + 1) * Width + px);
            }
        }

        public void DrawChar(GdFontData font, int x, int y, int ch, int color, bool vertical)
        {
            if (font == null) font = GdFontData.FromBuiltin(1);
            for (int fy = 0; fy < font.Height; fy++)
            {
                for (int fx = 0; fx < font.Width; fx++)
                {
                    if (BuiltinFont5x7.GetPixel(font, ch, fx, fy))
                    {
                        if (!vertical) SetDirectPixel(x + fx, y + fy, color);
                        else SetDirectPixel(x + fy, y - fx, color);
                    }
                }
            }
        }

        public void DrawString(GdFontData font, int x, int y, byte[] text, int color, bool vertical)
        {
            if (text == null) return;
            if (font == null) font = GdFontData.FromBuiltin(1);
            for (int i = 0; i < text.Length; i++)
            {
                if (!vertical)
                {
                    DrawChar(font, x + i * font.Width, y, text[i], color, false);
                }
                else
                {
                    DrawChar(font, x, y - i * font.Width, text[i], color, true);
                }
            }
        }

        public void CopyFrom(GdImageData src, int dstX, int dstY, int srcX, int srcY, int srcW, int srcH, int mergePct, bool mergeGray)
        {
            if (src == null) return;
            for (int sy = 0; sy < srcH; sy++)
            {
                int iy = srcY + sy;
                int oy = dstY + sy;
                if (iy < 0 || iy >= src.Height || oy < ClipY1 || oy > ClipY2) continue;
                for (int sx = 0; sx < srcW; sx++)
                {
                    int ix = srcX + sx;
                    int ox = dstX + sx;
                    if (ix < 0 || ix >= src.Width || !InClip(ox, oy)) continue;
                    int srcRgba = src.GetRgbaPixel(ix, iy);
                    if (!src.IsTrueColor && src.GetRawPixel(ix, iy) == src.Transparent) continue;
                    if (mergePct >= 0 && mergePct < 100)
                    {
                        int dstRgba = GetRgbaPixel(ox, oy);
                        if (mergeGray)
                        {
                            int dr = (dstRgba >> 16) & 0xFF, dg = (dstRgba >> 8) & 0xFF, db = dstRgba & 0xFF;
                            int lum = (int)(0.299 * dr + 0.587 * dg + 0.114 * db);
                            dstRgba = PackTrueColor(lum, lum, lum, (dstRgba >> 24) & 0x7F);
                        }
                        int r = (((srcRgba >> 16) & 0xFF) * mergePct + ((dstRgba >> 16) & 0xFF) * (100 - mergePct)) / 100;
                        int g = (((srcRgba >> 8) & 0xFF) * mergePct + ((dstRgba >> 8) & 0xFF) * (100 - mergePct)) / 100;
                        int b = ((srcRgba & 0xFF) * mergePct + (dstRgba & 0xFF) * (100 - mergePct)) / 100;
                        int col = IsTrueColor ? PackTrueColor(r, g, b, (dstRgba >> 24) & 0x7F) : ColorResolve(r, g, b);
                        SetDirectPixel(ox, oy, col);
                    }
                    else
                    {
                        if (IsTrueColor) SetTrueColorPixel(ox, oy, srcRgba);
                        else
                        {
                            int sa = (srcRgba >> 24) & 0x7F;
                            int cr = (srcRgba >> 16) & 0xFF;
                            int cg = (srcRgba >> 8) & 0xFF;
                            int cb = srcRgba & 0xFF;
                            if (sa == 127)
                            {
                                int tIdx = Transparent;
                                if (tIdx < 0)
                                {
                                    for (int pi = 0; pi < PaletteCount; pi++)
                                    {
                                        if (!PalOpen[pi] && PalA[pi] == 127) { tIdx = pi; break; }
                                    }
                                }
                                if (tIdx >= 0) SetDirectPixel(ox, oy, tIdx);
                                else SetDirectPixel(ox, oy, ColorResolveAlpha(cr, cg, cb, sa));
                            }
                            else SetDirectPixel(ox, oy, ColorResolveAlpha(cr, cg, cb, sa));
                        }
                    }
                }
            }
        }

        public void CopyResized(GdImageData src, int dstX, int dstY, int srcX, int srcY, int dstW, int dstH, int srcW, int srcH, bool resample)
        {
            if (src == null || dstW <= 0 || dstH <= 0 || srcW <= 0 || srcH <= 0) return;
            for (int dy = 0; dy < dstH; dy++)
            {
                int oy = dstY + dy;
                if (oy < ClipY1 || oy > ClipY2) continue;
                double syF = srcY + (dy + (resample ? 0.5 : 0.0)) * srcH / dstH - (resample ? 0.5 : 0.0);
                for (int dx = 0; dx < dstW; dx++)
                {
                    int ox = dstX + dx;
                    if (!InClip(ox, oy)) continue;
                    double sxF = srcX + (dx + (resample ? 0.5 : 0.0)) * srcW / dstW - (resample ? 0.5 : 0.0);
                    int tc;
                    if (!resample)
                    {
                        int ix = Math.Max(0, Math.Min(src.Width - 1, (int)Math.Floor(sxF)));
                        int iy = Math.Max(0, Math.Min(src.Height - 1, (int)Math.Floor(syF)));
                        if (!src.IsTrueColor && src.GetRawPixel(ix, iy) == src.Transparent) continue;
                        tc = src.GetRgbaPixel(ix, iy);
                    }
                    else
                    {
                        int x0 = (int)Math.Floor(sxF);
                        int y0 = (int)Math.Floor(syF);
                        double fx = sxF - x0;
                        double fy = syF - y0;
                        int x1 = Math.Max(0, Math.Min(src.Width - 1, x0 + 1));
                        int y1 = Math.Max(0, Math.Min(src.Height - 1, y0 + 1));
                        x0 = Math.Max(0, Math.Min(src.Width - 1, x0));
                        y0 = Math.Max(0, Math.Min(src.Height - 1, y0));
                        int c00 = src.GetRgbaPixel(x0, y0);
                        int c10 = src.GetRgbaPixel(x1, y0);
                        int c01 = src.GetRgbaPixel(x0, y1);
                        int c11 = src.GetRgbaPixel(x1, y1);
                        double w00 = (1 - fx) * (1 - fy);
                        double w10 = fx * (1 - fy);
                        double w01 = (1 - fx) * fy;
                        double w11 = fx * fy;
                        int r = ClampByte((int)Math.Round(((c00 >> 16) & 0xFF) * w00 + ((c10 >> 16) & 0xFF) * w10 + ((c01 >> 16) & 0xFF) * w01 + ((c11 >> 16) & 0xFF) * w11));
                        int g = ClampByte((int)Math.Round(((c00 >> 8) & 0xFF) * w00 + ((c10 >> 8) & 0xFF) * w10 + ((c01 >> 8) & 0xFF) * w01 + ((c11 >> 8) & 0xFF) * w11));
                        int b = ClampByte((int)Math.Round((c00 & 0xFF) * w00 + (c10 & 0xFF) * w10 + (c01 & 0xFF) * w01 + (c11 & 0xFF) * w11));
                        int a = Math.Max(0, Math.Min(127, (int)Math.Round(((c00 >> 24) & 0x7F) * w00 + ((c10 >> 24) & 0x7F) * w10 + ((c01 >> 24) & 0x7F) * w01 + ((c11 >> 24) & 0x7F) * w11)));
                        tc = PackTrueColor(r, g, b, a);
                    }
                    if (IsTrueColor) SetTrueColorPixel(ox, oy, tc);
                    else SetDirectPixel(ox, oy, ColorResolveAlpha((tc >> 16) & 0xFF, (tc >> 8) & 0xFF, tc & 0xFF, (tc >> 24) & 0x7F));
                }
            }
        }

        public void Flip(int mode)
        {
            bool h = (mode == IMG_FLIP_HORIZONTAL || mode == IMG_FLIP_BOTH);
            bool v = (mode == IMG_FLIP_VERTICAL || mode == IMG_FLIP_BOTH);
            if (!h && !v) return;
            if (IsTrueColor)
            {
                int[] next = new int[Width * Height];
                for (int y = 0; y < Height; y++)
                {
                    int sy = v ? (Height - 1 - y) : y;
                    for (int x = 0; x < Width; x++)
                    {
                        int sx = h ? (Width - 1 - x) : x;
                        next[y * Width + x] = Tpels[sy * Width + sx];
                    }
                }
                Tpels = next;
            }
            else
            {
                byte[] next = new byte[Width * Height];
                for (int y = 0; y < Height; y++)
                {
                    int sy = v ? (Height - 1 - y) : y;
                    for (int x = 0; x < Width; x++)
                    {
                        int sx = h ? (Width - 1 - x) : x;
                        next[y * Width + x] = Pixels[sy * Width + sx];
                    }
                }
                Pixels = next;
            }
        }

        public GdImageData Crop(int x, int y, int w, int h)
        {
            if (w <= 0 || h <= 0) return null;
            GdImageData dst = IsTrueColor ? CreateTrueColor(w, h) : CreatePalette(w, h);
            if (dst == null) return null;
            if (!IsTrueColor) dst.PaletteCopy(this);
            for (int ry = 0; ry < h; ry++)
            {
                int sy = y + ry;
                if (sy < 0 || sy >= Height) continue;
                for (int rx = 0; rx < w; rx++)
                {
                    int sx = x + rx;
                    if (sx < 0 || sx >= Width) continue;
                    if (IsTrueColor) dst.Tpels[ry * w + rx] = Tpels[sy * Width + sx];
                    else dst.Pixels[ry * w + rx] = Pixels[sy * Width + sx];
                }
            }
            return dst;
        }

        public GdImageData CropAuto(int mode, double threshold, int color)
        {
            if (Width <= 0 || Height <= 0) return null;
            if (mode == IMG_CROP_SIDES)
            {
                int tl = GetRawPixel(0, 0);
                int tr = GetRawPixel(Width - 1, 0);
                int bl = GetRawPixel(0, Height - 1);
                int br = GetRawPixel(Width - 1, Height - 1);
                int minX = 0, maxX = Width - 1, minY = 0, maxY = Height - 1;
                if (tl == bl)
                {
                    while (minX <= maxX)
                    {
                        bool allMatch = true;
                        for (int y = 0; y < Height; y++) { if (GetRawPixel(minX, y) != tl) { allMatch = false; break; } }
                        if (!allMatch) break;
                        minX++;
                    }
                }
                if (minX > maxX) return null;
                if (tr == br)
                {
                    while (maxX >= minX)
                    {
                        bool allMatch = true;
                        for (int y = 0; y < Height; y++) { if (GetRawPixel(maxX, y) != tr) { allMatch = false; break; } }
                        if (!allMatch) break;
                        maxX--;
                    }
                }
                if (minX > maxX) return null;
                if (tl == tr)
                {
                    while (minY <= maxY)
                    {
                        bool allMatch = true;
                        for (int x = minX; x <= maxX; x++) { if (GetRawPixel(x, minY) != tl) { allMatch = false; break; } }
                        if (!allMatch) break;
                        minY++;
                    }
                }
                if (minY > maxY) return null;
                if (bl == br)
                {
                    while (maxY >= minY)
                    {
                        bool allMatch = true;
                        for (int x = minX; x <= maxX; x++) { if (GetRawPixel(x, maxY) != bl) { allMatch = false; break; } }
                        if (!allMatch) break;
                        maxY--;
                    }
                }
                if (maxX < minX || maxY < minY) return null;
                return Crop(minX, minY, maxX - minX + 1, maxY - minY + 1);
            }

            if (mode == IMG_CROP_DEFAULT)
            {
                GdImageData tc = CropAuto(IMG_CROP_TRANSPARENT, threshold, color);
                if (tc != null) return tc;
                return CropAuto(IMG_CROP_SIDES, threshold, color);
            }

            int cropColor = color;
            if (mode == IMG_CROP_TRANSPARENT)
            {
                cropColor = IsTrueColor ? PackTrueColor(0, 0, 0, 127) : (Transparent >= 0 ? Transparent : 0);
            }
            else if (mode == IMG_CROP_BLACK)
            {
                cropColor = 0;
            }
            else if (mode == IMG_CROP_WHITE)
            {
                cropColor = 0x00FFFFFF;
            }

            int refRgba = (mode == IMG_CROP_THRESHOLD) ? (IsTrueColor ? color : GetRgbaForIndex(color)) : (IsTrueColor ? cropColor : GetRgbaForIndex(cropColor));

            int minX2 = Width, maxX2 = -1, minY2 = Height, maxY2 = -1;
            for (int y = 0; y < Height; y++)
            {
                for (int x = 0; x < Width; x++)
                {
                    int px = GetRgbaPixel(x, y);
                    bool match = false;
                    if (mode == IMG_CROP_TRANSPARENT)
                    {
                        match = (((px >> 24) & 0x7F) == 127) || (!IsTrueColor && GetRawPixel(x, y) == Transparent);
                    }
                    else if (mode == IMG_CROP_THRESHOLD)
                    {
                        double dr = ((px >> 16) & 0xFF) - ((refRgba >> 16) & 0xFF);
                        double dg = ((px >> 8) & 0xFF) - ((refRgba >> 8) & 0xFF);
                        double db = (px & 0xFF) - (refRgba & 0xFF);
                        double d = (dr * dr + dg * dg + db * db) / (3.0 * 255.0 * 255.0) * 100.0;
                        match = (d <= threshold);
                    }
                    else
                    {
                        match = (px == refRgba);
                    }
                    if (!match)
                    {
                        if (x < minX2) minX2 = x;
                        if (x > maxX2) maxX2 = x;
                        if (y < minY2) minY2 = y;
                        if (y > maxY2) maxY2 = y;
                    }
                }
            }
            if (maxX2 < minX2 || maxY2 < minY2) return null;
            return Crop(minX2, minY2, maxX2 - minX2 + 1, maxY2 - minY2 + 1);
        }

        private int GetRgbaForIndex(int c)
        {
            if (IsTrueColor) return c;
            if (c >= 0 && c < 256) return PackTrueColor(PalR[c], PalG[c], PalB[c], (c == Transparent) ? 127 : PalA[c]);
            return c;
        }

        public GdImageData Scale(int newWidth, int newHeight, int mode)
        {
            if (Width <= 0 || Height <= 0) return null;
            if (newWidth < 0 && newHeight > 0)
            {
                newWidth = (int)Math.Max(1L, ((long)Width * (long)newHeight) / (long)Height);
            }
            else if (newHeight < 0 && newWidth > 0)
            {
                newHeight = (int)Math.Max(1L, ((long)Height * (long)newWidth) / (long)Width);
            }
            if (newWidth <= 0 || newHeight <= 0) return null;
            GdImageData dst = CreateTrueColor(newWidth, newHeight);
            if (dst == null) return null;
            dst.AlphaBlending = false;
            dst.CopyResized(this, 0, 0, 0, 0, newWidth, newHeight, Width, Height, mode != 16);
            dst.AlphaBlending = true;
            return dst;
        }

        public GdImageData Rotate(double angleDeg, int bgColor)
        {
            if (!IsTrueColor && bgColor < 0) return null;
            double normAngle = angleDeg % 360.0;
            if (normAngle < 0) normAngle += 360.0;
            double rad = -normAngle * Math.PI / 180.0;
            double cosA = Math.Cos(rad);
            double sinA = Math.Sin(rad);
            int nw, nh;
            if (Math.Abs(sinA) < 1e-9)
            {
                nw = Width; nh = Height;
            }
            else if (Math.Abs(cosA) < 1e-9)
            {
                nw = Height; nh = Width;
            }
            else
            {
                double spanX = (Width - 1) * Math.Abs(cosA) + (Height - 1) * Math.Abs(sinA);
                double spanY = (Width - 1) * Math.Abs(sinA) + (Height - 1) * Math.Abs(cosA);
                nw = Math.Max(1, (int)Math.Floor(spanX));
                nh = Math.Max(1, (int)Math.Ceiling(spanY));
            }
            double w2 = Width / 2.0;
            double h2 = Height / 2.0;
            GdImageData dst = IsTrueColor ? CreateTrueColor(nw, nh) : CreatePalette(nw, nh);
            if (dst == null) return null;
            if (!IsTrueColor) dst.PaletteCopy(this);
            int bgVal = IsTrueColor ? bgColor : ((bgColor >= 0 && bgColor < 256) ? bgColor : 0);
            for (int i = 0; i < nw * nh; i++)
            {
                if (IsTrueColor) dst.Tpels[i] = bgVal;
                else dst.Pixels[i] = (byte)bgVal;
            }
            double nw2 = nw / 2.0;
            double nh2 = nh / 2.0;
            for (int dy = 0; dy < nh; dy++)
            {
                double ry = dy + 0.5 - nh2;
                for (int dx = 0; dx < nw; dx++)
                {
                    double rx = dx + 0.5 - nw2;
                    double sxF = rx * cosA + ry * sinA + w2;
                    double syF = -rx * sinA + ry * cosA + h2;
                    int sx = (int)Math.Floor(sxF);
                    int sy = (int)Math.Floor(syF);
                    if (sx >= 0 && sy >= 0 && sx < Width && sy < Height)
                    {
                        if (IsTrueColor) dst.Tpels[dy * nw + dx] = Tpels[sy * Width + sx];
                        else dst.Pixels[dy * nw + dx] = Pixels[sy * Width + sx];
                    }
                }
            }
            return dst;
        }

        public GdImageData Affine(double[] m, bool hasClip, int cx, int cy, int cw, int ch)
        {
            if (m == null || m.Length < 6) return null;
            for (int i = 0; i < 6; i++)
            {
                if (double.IsNaN(m[i]) || double.IsInfinity(m[i])) return null;
            }
            try
            {
                int outX = hasClip ? cx : 0;
                int outY = hasClip ? cy : 0;
                int outW = hasClip ? cw : Width;
                int outH = hasClip ? ch : Height;
                if (!hasClip)
                {
                    double[] ptsX = new double[] { 0, Width, Width, 0 };
                    double[] ptsY = new double[] { 0, 0, Height, Height };
                    double minX = double.MaxValue, maxX = double.MinValue, minY = double.MaxValue, maxY = double.MinValue;
                    for (int i = 0; i < 4; i++)
                    {
                        double nx = m[0] * ptsX[i] + m[2] * ptsY[i] + m[4];
                        double ny = m[1] * ptsX[i] + m[3] * ptsY[i] + m[5];
                        if (double.IsNaN(nx) || double.IsInfinity(nx) || double.IsNaN(ny) || double.IsInfinity(ny)) return null;
                        if (nx < minX) minX = nx; if (nx > maxX) maxX = nx;
                        if (ny < minY) minY = ny; if (ny > maxY) maxY = ny;
                    }
                    double fMinX = Math.Floor(minX);
                    double fMaxX = Math.Ceiling(maxX);
                    double fMinY = Math.Floor(minY);
                    double fMaxY = Math.Ceiling(maxY);
                    if (fMaxX - fMinX > 32768.0 || fMaxY - fMinY > 32768.0 || Math.Abs(fMinX) > 1e9 || Math.Abs(fMinY) > 1e9) return null;
                    outX = (int)fMinX;
                    outY = (int)fMinY;
                    outW = Math.Max(1, (int)(fMaxX - fMinX));
                    outH = Math.Max(1, (int)(fMaxY - fMinY));
                }
                if (outW <= 0 || outH <= 0 || outW > 32768 || outH > 32768) return null;
                double det = m[0] * m[3] - m[1] * m[2];
                if (Math.Abs(det) < 1e-12 || double.IsNaN(det) || double.IsInfinity(det)) return null;
                GdImageData dst = CreateTrueColor(outW, outH);
                if (dst == null) return null;
                dst.AlphaBlending = false;
                for (int dy = 0; dy < outH; dy++)
                {
                    double py = outY + dy + 0.5 - m[5];
                    for (int dx = 0; dx < outW; dx++)
                    {
                        double px = outX + dx + 0.5 - m[4];
                        double sxF = (m[3] * px - m[2] * py) / det;
                        double syF = (-m[1] * px + m[0] * py) / det;
                        int sx = (int)Math.Floor(sxF);
                        int sy = (int)Math.Floor(syF);
                        if (sx >= 0 && sy >= 0 && sx < Width && sy < Height)
                        {
                            dst.Tpels[dy * outW + dx] = GetRgbaPixel(sx, sy);
                        }
                        else
                        {
                            dst.Tpels[dy * outW + dx] = PackTrueColor(0, 0, 0, 127);
                        }
                    }
                }
                dst.AlphaBlending = true;
                return dst;
            }
            catch
            {
                return null;
            }
        }

        public bool Convolution(double[,] mat, double div, double offset)
        {
            if (mat == null || mat.GetLength(0) != 3 || mat.GetLength(1) != 3) return false;
            if (!IsTrueColor) PaletteToTrueColor();
            int[] orig = new int[Width * Height];
            Array.Copy(Tpels, orig, Tpels.Length);
            if (Math.Abs(div) < 1e-12) div = 1.0;
            for (int y = 0; y < Height; y++)
            {
                for (int x = 0; x < Width; x++)
                {
                    double sr = 0, sg = 0, sb = 0;
                    for (int ky = -1; ky <= 1; ky++)
                    {
                        int sy = Math.Max(0, Math.Min(Height - 1, y + ky));
                        for (int kx = -1; kx <= 1; kx++)
                        {
                            int sx = Math.Max(0, Math.Min(Width - 1, x + kx));
                            double k = mat[ky + 1, kx + 1];
                            int c = orig[sy * Width + sx];
                            sr += ((c >> 16) & 0xFF) * k;
                            sg += ((c >> 8) & 0xFF) * k;
                            sb += (c & 0xFF) * k;
                        }
                    }
                    int a = (orig[y * Width + x] >> 24) & 0x7F;
                    int nr = ClampByte((int)Math.Round(sr / div + offset));
                    int ng = ClampByte((int)Math.Round(sg / div + offset));
                    int nb = ClampByte((int)Math.Round(sb / div + offset));
                    Tpels[y * Width + x] = PackTrueColor(nr, ng, nb, a);
                }
            }
            return true;
        }

        public bool ApplyFilter(int filterType, double[] args)
        {
            if (filterType == 5) // EDGEDETECT
            {
                return Convolution(new double[,] { { -1, 0, -1 }, { 0, 4, 0 }, { -1, 0, -1 } }, 1.0, 127.0);
            }
            if (filterType == 6) // EMBOSS
            {
                return Convolution(new double[,] { { 1.5, 0, 0 }, { 0, 0, 0 }, { 0, 0, -1.5 } }, 1.0, 127.0);
            }
            if (filterType == 7) // GAUSSIAN_BLUR
            {
                return Convolution(new double[,] { { 1, 2, 1 }, { 2, 4, 2 }, { 1, 2, 1 } }, 16.0, 0.0);
            }
            if (filterType == 8) // SELECTIVE_BLUR
            {
                return Convolution(new double[,] { { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 } }, 9.0, 0.0);
            }
            if (filterType == 9) // MEAN_REMOVAL
            {
                return Convolution(new double[,] { { -1, -1, -1 }, { -1, 9, -1 }, { -1, -1, -1 } }, 1.0, 0.0);
            }
            if (filterType == 10) // SMOOTH
            {
                double w = (args != null && args.Length >= 1) ? args[0] : 8.0;
                return Convolution(new double[,] { { 1, 1, 1 }, { 1, w, 1 }, { 1, 1, 1 } }, w + 8.0, 0.0);
            }
            if (!IsTrueColor) PaletteToTrueColor();
            if (filterType == 11) // PIXELATE
            {
                int bs = (args != null && args.Length >= 1 && (int)args[0] > 0) ? (int)args[0] : 1;
                if (bs <= 1) return true;
                for (int y = 0; y < Height; y += bs)
                {
                    for (int x = 0; x < Width; x += bs)
                    {
                        int c = Tpels[y * Width + x];
                        for (int dy = 0; dy < bs && y + dy < Height; dy++)
                            for (int dx = 0; dx < bs && x + dx < Width; dx++)
                                Tpels[(y + dy) * Width + (x + dx)] = c;
                    }
                }
                return true;
            }
            if (filterType == 12) // SCATTER
            {
                int sub = (args != null && args.Length >= 1) ? (int)args[0] : 0;
                int plus = (args != null && args.Length >= 2) ? (int)args[1] : 0;
                if (sub >= plus || sub < 0 || plus <= 0) return false;
                Random rnd = new Random(1);
                int[] copy = new int[Tpels.Length];
                Array.Copy(Tpels, copy, copy.Length);
                for (int y = 0; y < Height; y++)
                {
                    for (int x = 0; x < Width; x++)
                    {
                        int dx = rnd.Next(-plus, plus + 1);
                        int dy = rnd.Next(-plus, plus + 1);
                        int sx = Math.Max(0, Math.Min(Width - 1, x + dx));
                        int sy = Math.Max(0, Math.Min(Height - 1, y + dy));
                        Tpels[y * Width + x] = copy[sy * Width + sx];
                    }
                }
                return true;
            }

            for (int i = 0; i < Tpels.Length; i++)
            {
                int c = Tpels[i];
                int a = (c >> 24) & 0x7F;
                int r = (c >> 16) & 0xFF;
                int g = (c >> 8) & 0xFF;
                int b = c & 0xFF;
                if (filterType == 0) // NEGATE
                {
                    r = 255 - r; g = 255 - g; b = 255 - b;
                }
                else if (filterType == 1) // GRAYSCALE
                {
                    int l = ClampByte((int)(0.299 * r + 0.587 * g + 0.114 * b));
                    r = l; g = l; b = l;
                }
                else if (filterType == 2) // BRIGHTNESS
                {
                    int d = (args != null && args.Length >= 1) ? (int)args[0] : 0;
                    r = ClampByte(r + d); g = ClampByte(g + d); b = ClampByte(b + d);
                }
                else if (filterType == 3) // CONTRAST
                {
                    double cv = (args != null && args.Length >= 1) ? args[0] : 0;
                    double f = (100.0 - cv) / 100.0;
                    f = f * f;
                    r = ClampByte((int)(((r / 255.0 - 0.5) * f + 0.5) * 255.0));
                    g = ClampByte((int)(((g / 255.0 - 0.5) * f + 0.5) * 255.0));
                    b = ClampByte((int)(((b / 255.0 - 0.5) * f + 0.5) * 255.0));
                }
                else if (filterType == 4) // COLORIZE
                {
                    int dr = (args != null && args.Length >= 1) ? (int)args[0] : 0;
                    int dg = (args != null && args.Length >= 2) ? (int)args[1] : 0;
                    int db = (args != null && args.Length >= 3) ? (int)args[2] : 0;
                    int da = (args != null && args.Length >= 4) ? (int)args[3] : 0;
                    r = ClampByte(r + dr); g = ClampByte(g + dg); b = ClampByte(b + db);
                    a = Math.Max(0, Math.Min(127, a + da));
                }
                else return false;
                Tpels[i] = PackTrueColor(r, g, b, a);
            }
            return true;
        }

        public void GammaCorrect(double inputGamma, double outputGamma)
        {
            if (inputGamma <= 0 || outputGamma <= 0) return;
            double ratio = inputGamma / outputGamma;
            if (!IsTrueColor)
            {
                for (int i = 0; i < PaletteCount; i++)
                {
                    if (PalOpen[i]) continue;
                    PalR[i] = (byte)ClampByte((int)Math.Round(Math.Pow(PalR[i] / 255.0, ratio) * 255.0));
                    PalG[i] = (byte)ClampByte((int)Math.Round(Math.Pow(PalG[i] / 255.0, ratio) * 255.0));
                    PalB[i] = (byte)ClampByte((int)Math.Round(Math.Pow(PalB[i] / 255.0, ratio) * 255.0));
                }
                return;
            }
            for (int i = 0; i < Tpels.Length; i++)
            {
                int c = Tpels[i];
                int r = ClampByte((int)Math.Round(Math.Pow(((c >> 16) & 0xFF) / 255.0, ratio) * 255.0));
                int g = ClampByte((int)Math.Round(Math.Pow(((c >> 8) & 0xFF) / 255.0, ratio) * 255.0));
                int b = ClampByte((int)Math.Round(Math.Pow((c & 0xFF) / 255.0, ratio) * 255.0));
                Tpels[i] = PackTrueColor(r, g, b, (c >> 24) & 0x7F);
            }
        }
    }

    internal static class GdiPlusBridge
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct GdiplusStartupInput
        {
            public uint GdiplusVersion;
            public IntPtr DebugEventCallback;
            public int SuppressBackgroundThread;
            public int SuppressExternalCodecs;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct GpRect
        {
            public int X;
            public int Y;
            public int Width;
            public int Height;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct GpRectF
        {
            public float X;
            public float Y;
            public float Width;
            public float Height;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct BitmapDataNative
        {
            public uint Width;
            public uint Height;
            public int Stride;
            public int PixelFormat;
            public IntPtr Scan0;
            public IntPtr Reserved;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct EncoderParameterNative
        {
            public Guid Guid;
            public uint NumberOfValues;
            public uint Type;
            public IntPtr Value;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct EncoderParametersNative
        {
            public uint Count;
            public EncoderParameterNative Parameter;
        }

        private const int PixelFormat32bppARGB = 0x26200A;
        private const int PixelFormat24bppRGB = 0x21808;
        private static IntPtr _token = IntPtr.Zero;
        private static readonly bool _ready = InitGdiPlus();

        [DllImport("gdiplus.dll")]
        private static extern int GdiplusStartup(out IntPtr token, ref GdiplusStartupInput input, IntPtr output);

        [DllImport("gdiplus.dll")]
        private static extern int GdipCreateBitmapFromStream(IntPtr stream, out IntPtr bitmap);

        [DllImport("gdiplus.dll")]
        private static extern int GdipCreateBitmapFromScan0(int width, int height, int stride, int format, IntPtr scan0, out IntPtr bitmap);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDisposeImage(IntPtr image);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetImageWidth(IntPtr image, out uint width);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetImageHeight(IntPtr image, out uint height);

        [DllImport("gdiplus.dll")]
        private static extern int GdipBitmapLockBits(IntPtr bitmap, ref GpRect rect, uint flags, int format, out BitmapDataNative lockedBitmapData);

        [DllImport("gdiplus.dll")]
        private static extern int GdipBitmapUnlockBits(IntPtr bitmap, ref BitmapDataNative lockedBitmapData);

        [DllImport("gdiplus.dll")]
        private static extern int GdipSaveImageToStream(IntPtr image, IntPtr stream, ref Guid clsidEncoder, IntPtr encoderParams);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetImageGraphicsContext(IntPtr image, out IntPtr graphics);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDeleteGraphics(IntPtr graphics);

        [DllImport("gdiplus.dll")]
        private static extern int GdipSetTextRenderingHint(IntPtr graphics, int mode);

        [DllImport("gdiplus.dll")]
        private static extern int GdipTranslateWorldTransform(IntPtr graphics, float dx, float dy, int order);

        [DllImport("gdiplus.dll")]
        private static extern int GdipRotateWorldTransform(IntPtr graphics, float angle, int order);

        [DllImport("gdiplus.dll")]
        private static extern int GdipNewPrivateFontCollection(out IntPtr fontCollection);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDeletePrivateFontCollection(ref IntPtr fontCollection);

        [DllImport("gdiplus.dll", CharSet = CharSet.Unicode)]
        private static extern int GdipPrivateAddFontFile(IntPtr fontCollection, string filename);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetFontCollectionFamilyCount(IntPtr fontCollection, out int numFound);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetFontCollectionFamilyList(IntPtr fontCollection, int numSought, IntPtr[] gpfamilies, out int numFound);

        [DllImport("gdiplus.dll")]
        private static extern int GdipCreateFont(IntPtr fontFamily, float emSize, int style, int unit, out IntPtr font);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDeleteFont(IntPtr font);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetCellAscent(IntPtr family, int style, out ushort cellAscent);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetCellDescent(IntPtr family, int style, out ushort cellDescent);

        [DllImport("gdiplus.dll")]
        private static extern int GdipGetEmHeight(IntPtr family, int style, out ushort emHeight);

        [DllImport("gdiplus.dll")]
        private static extern int GdipCreateSolidFill(uint color, out IntPtr brush);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDeleteBrush(IntPtr brush);

        [DllImport("gdiplus.dll")]
        private static extern int GdipStringFormatGetGenericTypographic(out IntPtr format);

        [DllImport("gdiplus.dll")]
        private static extern int GdipDeleteStringFormat(IntPtr format);

        [DllImport("gdiplus.dll", CharSet = CharSet.Unicode)]
        private static extern int GdipMeasureString(IntPtr graphics, string str, int length, IntPtr font, ref GpRectF layoutRect, IntPtr stringFormat, out GpRectF boundingBox, out int codepointsFitted, out int linesFilled);

        [DllImport("gdiplus.dll", CharSet = CharSet.Unicode)]
        private static extern int GdipDrawString(IntPtr graphics, string str, int length, IntPtr font, ref GpRectF layoutRect, IntPtr stringFormat, IntPtr brush);

        [DllImport("ole32.dll")]
        private static extern int CreateStreamOnHGlobal(IntPtr hGlobal, bool fDeleteOnRelease, out IntPtr ppstm);

        [DllImport("ole32.dll")]
        private static extern int GetHGlobalFromStream(IntPtr pstm, out IntPtr phglobal);

        [DllImport("kernel32.dll")]
        private static extern IntPtr GlobalAlloc(uint uFlags, UIntPtr dwBytes);

        [DllImport("kernel32.dll")]
        private static extern IntPtr GlobalFree(IntPtr hMem);

        [DllImport("kernel32.dll")]
        private static extern IntPtr GlobalLock(IntPtr hMem);

        [DllImport("kernel32.dll")]
        private static extern bool GlobalUnlock(IntPtr hMem);

        [DllImport("kernel32.dll")]
        private static extern UIntPtr GlobalSize(IntPtr hMem);

        private static bool InitGdiPlus()
        {
            try
            {
                GdiplusStartupInput input = new GdiplusStartupInput();
                input.GdiplusVersion = 1;
                return GdiplusStartup(out _token, ref input, IntPtr.Zero) == 0;
            }
            catch
            {
                return false;
            }
        }

        public static GdImageData DecodeBytes(byte[] data)
        {
            if (!_ready || data == null || data.Length == 0) return null;
            IntPtr hMem = IntPtr.Zero;
            IntPtr stream = IntPtr.Zero;
            IntPtr bmp = IntPtr.Zero;
            try
            {
                hMem = GlobalAlloc(0x0002 /* GMEM_MOVEABLE */, (UIntPtr)data.Length);
                if (hMem == IntPtr.Zero) return null;
                IntPtr pMem = GlobalLock(hMem);
                if (pMem == IntPtr.Zero) return null;
                Marshal.Copy(data, 0, pMem, data.Length);
                GlobalUnlock(hMem);

                if (CreateStreamOnHGlobal(hMem, true, out stream) != 0)
                {
                    GlobalFree(hMem);
                    hMem = IntPtr.Zero;
                    return null;
                }
                hMem = IntPtr.Zero; // Owned by stream
                if (GdipCreateBitmapFromStream(stream, out bmp) != 0 || bmp == IntPtr.Zero) return null;

                uint uw, uh;
                GdipGetImageWidth(bmp, out uw);
                GdipGetImageHeight(bmp, out uh);
                int w = (int)uw, h = (int)uh;
                if (w <= 0 || h <= 0) return null;

                GdImageData im = GdImageData.CreateTrueColor(w, h);
                if (im == null) return null;
                GpRect r = new GpRect();
                r.X = 0; r.Y = 0; r.Width = w; r.Height = h;
                BitmapDataNative bd;
                if (GdipBitmapLockBits(bmp, ref r, 1 /* Read */, PixelFormat32bppARGB, out bd) != 0) return null;
                try
                {
                    byte[] row = new byte[w * 4];
                    for (int y = 0; y < h; y++)
                    {
                        IntPtr srcRow = (IntPtr)(bd.Scan0.ToInt64() + (long)y * bd.Stride);
                        Marshal.Copy(srcRow, row, 0, w * 4);
                        for (int x = 0; x < w; x++)
                        {
                            int pb = row[x * 4 + 0];
                            int pg = row[x * 4 + 1];
                            int pr = row[x * 4 + 2];
                            int pa = row[x * 4 + 3];
                            int gdA = 127 - ((pa * 127 + 127) / 255);
                            if (gdA < 0) gdA = 0; if (gdA > 127) gdA = 127;
                            im.Tpels[y * w + x] = GdImageData.PackTrueColor(pr, pg, pb, gdA);
                        }
                    }
                }
                finally
                {
                    GdipBitmapUnlockBits(bmp, ref bd);
                }
                return im;
            }
            catch
            {
                return null;
            }
            finally
            {
                if (bmp != IntPtr.Zero) GdipDisposeImage(bmp);
                if (stream != IntPtr.Zero) Marshal.Release(stream);
                if (hMem != IntPtr.Zero) GlobalFree(hMem);
            }
        }

        public static byte[] EncodeJpeg(GdImageData img, int quality)
        {
            if (!_ready || img == null) return null;
            if (quality < 0) quality = 75;
            if (quality > 100) quality = 100;
            int w = img.Width, h = img.Height;
            int stride = ((w * 3 + 3) / 4) * 4;
            byte[] rgbBuf = new byte[stride * h];
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int tc = img.GetRgbaPixel(x, y);
                    int off = y * stride + x * 3;
                    rgbBuf[off + 0] = (byte)(tc & 0xFF);
                    rgbBuf[off + 1] = (byte)((tc >> 8) & 0xFF);
                    rgbBuf[off + 2] = (byte)((tc >> 16) & 0xFF);
                }
            }

            IntPtr scanPtr = Marshal.AllocHGlobal(rgbBuf.Length);
            IntPtr bmp = IntPtr.Zero;
            IntPtr stream = IntPtr.Zero;
            IntPtr qValPtr = Marshal.AllocHGlobal(8);
            IntPtr encParamsPtr = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(EncoderParametersNative)));
            try
            {
                Marshal.Copy(rgbBuf, 0, scanPtr, rgbBuf.Length);
                if (GdipCreateBitmapFromScan0(w, h, stride, PixelFormat24bppRGB, scanPtr, out bmp) != 0 || bmp == IntPtr.Zero) return null;
                if (CreateStreamOnHGlobal(IntPtr.Zero, true, out stream) != 0 || stream == IntPtr.Zero) return null;

                Marshal.WriteInt64(qValPtr, (long)quality);
                EncoderParametersNative ep = new EncoderParametersNative();
                ep.Count = 1;
                ep.Parameter.Guid = new Guid("1D5BE4B5-FA4A-452D-9CDD-5DB35105E7EB");
                ep.Parameter.NumberOfValues = 1;
                ep.Parameter.Type = 4; // EncoderParameterValueTypeLong
                ep.Parameter.Value = qValPtr;
                Marshal.StructureToPtr(ep, encParamsPtr, false);

                Guid jpegClsid = new Guid("557CF401-1A04-11D3-9A73-0000F81EF32E");
                if (GdipSaveImageToStream(bmp, stream, ref jpegClsid, encParamsPtr) != 0) return null;

                IntPtr hGlobal;
                if (GetHGlobalFromStream(stream, out hGlobal) != 0 || hGlobal == IntPtr.Zero) return null;
                int size = (int)GlobalSize(hGlobal).ToUInt64();
                byte[] res = new byte[size];
                IntPtr pData = GlobalLock(hGlobal);
                if (pData != IntPtr.Zero)
                {
                    Marshal.Copy(pData, res, 0, size);
                    GlobalUnlock(hGlobal);
                }
                return res;
            }
            catch
            {
                return null;
            }
            finally
            {
                Marshal.FreeHGlobal(encParamsPtr);
                Marshal.FreeHGlobal(qValPtr);
                if (bmp != IntPtr.Zero) GdipDisposeImage(bmp);
                if (stream != IntPtr.Zero) Marshal.Release(stream);
                Marshal.FreeHGlobal(scanPtr);
            }
        }

        public static int[] MeasureOrDrawTtf(GdImageData target, double sizePt, double angleDeg, int x, int y, int color, string fontFile, string text, bool draw, out string errMsg)
        {
            errMsg = null;
            if (!_ready) { errMsg = "GDI+ unavailable"; return null; }
            if (string.IsNullOrEmpty(fontFile) || !System.IO.File.Exists(fontFile))
            {
                errMsg = "Could not find/open font";
                return null;
            }
            if (text == null) text = "";

            IntPtr pfc = IntPtr.Zero;
            IntPtr font = IntPtr.Zero;
            IntPtr sf = IntPtr.Zero;
            IntPtr tmpBmp = IntPtr.Zero;
            IntPtr g = IntPtr.Zero;
            IntPtr brush = IntPtr.Zero;
            try
            {
                if (GdipNewPrivateFontCollection(out pfc) != 0 || pfc == IntPtr.Zero) { errMsg = "Could not open font"; return null; }
                if (GdipPrivateAddFontFile(pfc, fontFile) != 0) { errMsg = "Could not find/open font"; return null; }
                int famCount;
                GdipGetFontCollectionFamilyCount(pfc, out famCount);
                if (famCount <= 0) { errMsg = "Could not find/open font"; return null; }
                IntPtr[] fams = new IntPtr[famCount];
                int found;
                GdipGetFontCollectionFamilyList(pfc, famCount, fams, out found);
                if (found <= 0 || fams[0] == IntPtr.Zero) { errMsg = "Could not find/open font"; return null; }
                IntPtr family = fams[0];

                // PHP GD assumes 96 DPI: 1 pt = 96/72 px. GDI+ UnitPoint (3) on 96-DPI bitmap matches PHP pt scaling closely.
                if (GdipCreateFont(family, (float)Math.Max(0.1, sizePt), 0, 3 /* UnitPoint */, out font) != 0) { errMsg = "Could not open font"; return null; }
                GdipStringFormatGetGenericTypographic(out sf);

                ushort ascU, descU, emU;
                GdipGetCellAscent(family, 0, out ascU);
                GdipGetCellDescent(family, 0, out descU);
                GdipGetEmHeight(family, 0, out emU);
                double pxScale = (emU > 0) ? (sizePt * 96.0 / 72.0 / emU) : (sizePt / 1000.0);
                double ascentPx = ascU * pxScale;
                double descentPx = descU * pxScale;

                if (GdipCreateBitmapFromScan0(16, 16, 64, PixelFormat32bppARGB, IntPtr.Zero, out tmpBmp) != 0) { errMsg = "GDI+ bitmap failed"; return null; }
                GdipGetImageGraphicsContext(tmpBmp, out g);
                GdipSetTextRenderingHint(g, 4 /* AntiAlias */);

                GpRectF layout = new GpRectF();
                layout.X = 0; layout.Y = 0; layout.Width = 10000f; layout.Height = 10000f;
                GpRectF bounds;
                int cp, lines;
                GdipMeasureString(g, text, text.Length, font, ref layout, sf, out bounds, out cp, out lines);

                double left = Math.Max(0.0, bounds.X);
                double right = left + bounds.Width;
                double top = -ascentPx;
                double bottom = descentPx;

                double rad = -angleDeg * Math.PI / 180.0;
                double cosA = Math.Cos(rad);
                double sinA = Math.Sin(rad);
                double[] cx = new double[] { left, right, right, left };
                double[] cy = new double[] { bottom, bottom, top, top };
                int[] bbox = new int[8];
                for (int i = 0; i < 4; i++)
                {
                    bbox[i * 2 + 0] = x + (int)Math.Round(cx[i] * cosA - cy[i] * sinA);
                    bbox[i * 2 + 1] = y + (int)Math.Round(cx[i] * sinA + cy[i] * cosA);
                }

                if (draw && target != null && text.Length > 0)
                {
                    GdipDeleteGraphics(g); g = IntPtr.Zero;
                    GdipDisposeImage(tmpBmp); tmpBmp = IntPtr.Zero;

                    int tw = target.Width, th = target.Height;
                    if (GdipCreateBitmapFromScan0(tw, th, tw * 4, PixelFormat32bppARGB, IntPtr.Zero, out tmpBmp) != 0) return bbox;
                    GdipGetImageGraphicsContext(tmpBmp, out g);
                    GdipSetTextRenderingHint(g, 4);

                    int colVal = target.IsTrueColor ? color : target.ColorExactAlpha(0, 0, 0, 0);
                    int r, cg, b, ga;
                    if (target.IsTrueColor)
                    {
                        ga = (color >> 24) & 0x7F;
                        r = (color >> 16) & 0xFF;
                        cg = (color >> 8) & 0xFF;
                        b = color & 0xFF;
                    }
                    else
                    {
                        int ci = (color >= 0 && color < 256) ? color : 0;
                        ga = target.PalA[ci];
                        r = target.PalR[ci];
                        cg = target.PalG[ci];
                        b = target.PalB[ci];
                    }
                    uint argbA = (uint)(255 - (ga * 255) / 127);
                    uint argb = (argbA << 24) | ((uint)r << 16) | ((uint)cg << 8) | (uint)b;
                    GdipCreateSolidFill(argb, out brush);

                    GdipTranslateWorldTransform(g, (float)x, (float)y, 0);
                    if (Math.Abs(angleDeg) > 1e-6) GdipRotateWorldTransform(g, (float)(-angleDeg), 0);
                    GpRectF drawRect = new GpRectF();
                    drawRect.X = 0f;
                    drawRect.Y = (float)(-ascentPx);
                    drawRect.Width = 10000f;
                    drawRect.Height = 10000f;
                    GdipDrawString(g, text, text.Length, font, ref drawRect, sf, brush);

                    GpRect lockR = new GpRect();
                    lockR.X = 0; lockR.Y = 0; lockR.Width = tw; lockR.Height = th;
                    BitmapDataNative bd;
                    if (GdipBitmapLockBits(tmpBmp, ref lockR, 1, PixelFormat32bppARGB, out bd) == 0)
                    {
                        try
                        {
                            byte[] row = new byte[tw * 4];
                            for (int py = 0; py < th; py++)
                            {
                                IntPtr ptr = (IntPtr)(bd.Scan0.ToInt64() + (long)py * bd.Stride);
                                Marshal.Copy(ptr, row, 0, tw * 4);
                                for (int px = 0; px < tw; px++)
                                {
                                    int pa = row[px * 4 + 3];
                                    if (pa == 0) continue;
                                    int pb = row[px * 4 + 0];
                                    int pg = row[px * 4 + 1];
                                    int pr = row[px * 4 + 2];
                                    int gdA = 127 - ((pa * 127 + 127) / 255);
                                    if (target.IsTrueColor)
                                    {
                                        target.SetPixel(px, py, GdImageData.PackTrueColor(pr, pg, pb, gdA));
                                    }
                                    else if (pa >= 64)
                                    {
                                        target.SetPixel(px, py, color);
                                    }
                                }
                            }
                        }
                        finally
                        {
                            GdipBitmapUnlockBits(tmpBmp, ref bd);
                        }
                    }
                }
                return bbox;
            }
            catch (Exception ex)
            {
                errMsg = ex.Message;
                return null;
            }
            finally
            {
                if (brush != IntPtr.Zero) GdipDeleteBrush(brush);
                if (g != IntPtr.Zero) GdipDeleteGraphics(g);
                if (tmpBmp != IntPtr.Zero) GdipDisposeImage(tmpBmp);
                if (sf != IntPtr.Zero) GdipDeleteStringFormat(sf);
                if (font != IntPtr.Zero) GdipDeleteFont(font);
                if (pfc != IntPtr.Zero) GdipDeletePrivateFontCollection(ref pfc);
            }
        }
    }

    public sealed class ImageSizeInfo
    {
        public int Width;
        public int Height;
        public int ImageType;
        public int Bits;
        public int Channels;
        public string Mime;
    }

    public static class GdCodec
    {
        public static long MaxAllocBytes = 0;
        public static long LastRequestedBytes = 0;
        public static string LastFontErrorKind = null;
        public static string LastDecodeWarning = null;
        private static readonly uint[] CrcTable = BuildCrcTable();

        private static uint[] BuildCrcTable()
        {
            uint[] t = new uint[256];
            for (uint n = 0; n < 256; n++)
            {
                uint c = n;
                for (int k = 0; k < 8; k++)
                {
                    if ((c & 1) != 0) c = 0xEDB88320u ^ (c >> 1);
                    else c >>= 1;
                }
                t[n] = c;
            }
            return t;
        }

        private static uint ComputeCrc32(byte[] type, byte[] data)
        {
            uint c = 0xFFFFFFFFu;
            for (int i = 0; i < type.Length; i++) c = CrcTable[(c ^ type[i]) & 0xFF] ^ (c >> 8);
            if (data != null)
            {
                for (int i = 0; i < data.Length; i++) c = CrcTable[(c ^ data[i]) & 0xFF] ^ (c >> 8);
            }
            return c ^ 0xFFFFFFFFu;
        }

        private static uint ComputeAdler32(byte[] data)
        {
            uint s1 = 1, s2 = 0;
            for (int i = 0; i < data.Length; i++)
            {
                s1 = (s1 + data[i]) % 65521u;
                s2 = (s2 + s1) % 65521u;
            }
            return (s2 << 16) | s1;
        }

        private static int ReadBE32(byte[] b, int off)
        {
            return (b[off] << 24) | (b[off + 1] << 16) | (b[off + 2] << 8) | b[off + 3];
        }

        private static int ReadBE16(byte[] b, int off)
        {
            return (b[off] << 8) | b[off + 1];
        }

        private static int ReadLE32(byte[] b, int off)
        {
            return b[off] | (b[off + 1] << 8) | (b[off + 2] << 16) | (b[off + 3] << 24);
        }

        private static int ReadLE16(byte[] b, int off)
        {
            return b[off] | (b[off + 1] << 8);
        }

        private static void WriteBE32(Stream s, int v)
        {
            s.WriteByte((byte)((v >> 24) & 0xFF));
            s.WriteByte((byte)((v >> 16) & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
            s.WriteByte((byte)(v & 0xFF));
        }

        private static void WriteBE16(Stream s, int v)
        {
            s.WriteByte((byte)((v >> 8) & 0xFF));
            s.WriteByte((byte)(v & 0xFF));
        }

        private static void WriteLE32(Stream s, int v)
        {
            s.WriteByte((byte)(v & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
            s.WriteByte((byte)((v >> 16) & 0xFF));
            s.WriteByte((byte)((v >> 24) & 0xFF));
        }

        private static void WriteLE16(Stream s, int v)
        {
            s.WriteByte((byte)(v & 0xFF));
            s.WriteByte((byte)((v >> 8) & 0xFF));
        }

        private static byte[] ZlibDecompress(byte[] compressed)
        {
            if (compressed == null || compressed.Length < 2) return null;
            using (MemoryStream ms = new MemoryStream(compressed, 2, compressed.Length - 2))
            using (DeflateStream ds = new DeflateStream(ms, CompressionMode.Decompress))
            using (MemoryStream outMs = new MemoryStream())
            {
                byte[] buf = new byte[8192];
                int n;
                while ((n = ds.Read(buf, 0, buf.Length)) > 0)
                {
                    outMs.Write(buf, 0, n);
                }
                return outMs.ToArray();
            }
        }

        private static byte[] ZlibCompress(byte[] raw)
        {
            using (MemoryStream ms = new MemoryStream())
            {
                ms.WriteByte(0x78);
                ms.WriteByte(0x9C);
                using (DeflateStream ds = new DeflateStream(ms, CompressionMode.Compress, true))
                {
                    ds.Write(raw, 0, raw.Length);
                }
                uint adler = ComputeAdler32(raw);
                WriteBE32(ms, (int)adler);
                return ms.ToArray();
            }
        }

        // ---- PNG ----
        public static GdImageData DecodePng(byte[] data)
        {
            if (data == null || data.Length < 33) return null;
            byte[] sig = new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 };
            for (int i = 0; i < 8; i++) if (data[i] != sig[i]) return null;

            int pos = 8;
            int w = 0, h = 0, bitDepth = 0, colorType = 0, interlace = 0;
            byte[] plte = null;
            byte[] trns = null;
            MemoryStream idatMs = new MemoryStream();
            int dpiX = 96, dpiY = 96;
            bool sawIend = false;
            bool truncated = false;

            try
            {
                while (pos + 12 <= data.Length)
                {
                    int len = ReadBE32(data, pos);
                    if (len < 0 || pos + 12 + len > data.Length) { truncated = true; break; }
                    string ctype = Encoding.ASCII.GetString(data, pos + 4, 4);
                    int dOff = pos + 8;
                    if (ctype == "IHDR" && len >= 13)
                    {
                        w = ReadBE32(data, dOff);
                        h = ReadBE32(data, dOff + 4);
                        bitDepth = data[dOff + 8];
                        colorType = data[dOff + 9];
                        interlace = data[dOff + 12];
                    }
                    else if (ctype == "PLTE")
                    {
                        plte = new byte[len];
                        Buffer.BlockCopy(data, dOff, plte, 0, len);
                    }
                    else if (ctype == "tRNS")
                    {
                        trns = new byte[len];
                        Buffer.BlockCopy(data, dOff, trns, 0, len);
                    }
                    else if (ctype == "pHYs" && len >= 9)
                    {
                        int ppux = ReadBE32(data, dOff);
                        int ppuy = ReadBE32(data, dOff + 4);
                        if (data[dOff + 8] == 1 && ppux > 0 && ppuy > 0)
                        {
                            dpiX = (int)Math.Round(ppux * 0.0254);
                            dpiY = (int)Math.Round(ppuy * 0.0254);
                        }
                    }
                    else if (ctype == "IDAT")
                    {
                        idatMs.Write(data, dOff, len);
                    }
                    else if (ctype == "IEND")
                    {
                        sawIend = true;
                        break;
                    }
                    pos += 12 + len;
                }
                if (w <= 0 || h <= 0) { LastDecodeWarning = "PNG_TRUNCATED"; return null; }
                bool isPal = (colorType == 3);
                if (isPal && plte == null) return null;
                if (!GdImageData.CheckPixelAlloc(w, h, isPal ? 1 : 4)) return null;
                if (truncated && idatMs.Length == 0) { LastDecodeWarning = "PNG_TRUNCATED"; return null; }
                byte[] raw = ZlibDecompress(idatMs.ToArray());
                if (raw == null) { LastDecodeWarning = "PNG_TRUNCATED"; return null; }

                int channels = 1;
                if (colorType == 2) channels = 3;
                else if (colorType == 4) channels = 2;
                else if (colorType == 6) channels = 4;
                int bpp = Math.Max(1, (channels * bitDepth + 7) / 8);

                GdImageData im = isPal ? GdImageData.CreatePalette(w, h) : GdImageData.CreateTrueColor(w, h);
                if (im == null) return null;
                im.DpiX = dpiX; im.DpiY = dpiY;
                if (interlace != 0) im.Interlace = true;
                if (isPal && plte != null)
                {
                    int nPal = Math.Min(256, plte.Length / 3);
                    im.PaletteCount = nPal;
                    for (int i = 0; i < nPal; i++)
                    {
                        im.PalOpen[i] = false;
                        im.PalR[i] = plte[i * 3 + 0];
                        im.PalG[i] = plte[i * 3 + 1];
                        im.PalB[i] = plte[i * 3 + 2];
                        int ga = 0;
                        if (trns != null && i < trns.Length)
                        {
                            if (trns[i] == 0 && im.Transparent < 0) im.Transparent = i;
                            ga = 127 - ((trns[i] * 127 + 127) / 255);
                        }
                        im.PalA[i] = (byte)ga;
                    }
                }

                int[] startX = interlace == 0 ? new int[] { 0 } : new int[] { 0, 4, 0, 2, 0, 1, 0 };
                int[] startY = interlace == 0 ? new int[] { 0 } : new int[] { 0, 0, 4, 0, 2, 0, 1 };
                int[] stepX = interlace == 0 ? new int[] { 1 } : new int[] { 8, 8, 4, 4, 2, 2, 1 };
                int[] stepY = interlace == 0 ? new int[] { 1 } : new int[] { 8, 8, 8, 4, 4, 2, 2 };

                int rOff = 0;
                for (int pass = 0; pass < startX.Length; pass++)
                {
                    if (startX[pass] >= w || startY[pass] >= h) continue;
                    int pw = (w - startX[pass] + stepX[pass] - 1) / stepX[pass];
                    int ph = (h - startY[pass] + stepY[pass] - 1) / stepY[pass];
                    int rowBytes = (pw * channels * bitDepth + 7) / 8;
                    byte[] prevRow = new byte[rowBytes];
                    byte[] curRow = new byte[rowBytes];
                    for (int py = 0; py < ph; py++)
                    {
                        if (rOff + 1 + rowBytes > raw.Length) { LastDecodeWarning = "PNG_TRUNCATED"; return null; }
                        byte filt = raw[rOff++];
                        for (int x = 0; x < rowBytes; x++)
                        {
                            byte val = raw[rOff++];
                            int a = (x >= bpp) ? curRow[x - bpp] : 0;
                            int b = prevRow[x];
                            int c = (x >= bpp) ? prevRow[x - bpp] : 0;
                            int recon = val;
                            if (filt == 1) recon = (val + a) & 0xFF;
                            else if (filt == 2) recon = (val + b) & 0xFF;
                            else if (filt == 3) recon = (val + ((a + b) >> 1)) & 0xFF;
                            else if (filt == 4) recon = (val + Paeth(a, b, c)) & 0xFF;
                            curRow[x] = (byte)recon;
                        }
                        Buffer.BlockCopy(curRow, 0, prevRow, 0, rowBytes);

                        int outY = startY[pass] + py * stepY[pass];
                        for (int px = 0; px < pw; px++)
                        {
                            int outX = startX[pass] + px * stepX[pass];
                            if (isPal)
                            {
                                int idxVal = ExtractSample(curRow, px, bitDepth);
                                im.Pixels[outY * w + outX] = (byte)idxVal;
                            }
                            else if (colorType == 0)
                            {
                                int gray = ExtractSample8(curRow, px, bitDepth);
                                int ga = (trns != null && trns.Length >= 2 && bitDepth == 8 && ExtractSample(curRow, px, bitDepth) == trns[1]) ? 127 : 0;
                                im.Tpels[outY * w + outX] = GdImageData.PackTrueColor(gray, gray, gray, ga);
                            }
                            else if (colorType == 4)
                            {
                                int stepB = (bitDepth == 16) ? 4 : 2;
                                int bo = px * stepB;
                                int gray = curRow[bo];
                                int alpha255 = (bitDepth == 16) ? curRow[bo + 2] : curRow[bo + 1];
                                int ga = 127 - ((alpha255 * 127 + 127) / 255);
                                im.Tpels[outY * w + outX] = GdImageData.PackTrueColor(gray, gray, gray, ga);
                            }
                            else if (colorType == 2)
                            {
                                int stepB = (bitDepth == 16) ? 6 : 3;
                                int bo = px * stepB;
                                int r = curRow[bo];
                                int g = (bitDepth == 16) ? curRow[bo + 2] : curRow[bo + 1];
                                int b2 = (bitDepth == 16) ? curRow[bo + 4] : curRow[bo + 2];
                                int ga = 0;
                                if (trns != null && trns.Length >= 6)
                                {
                                    int trR = (bitDepth == 16) ? trns[0] : trns[1];
                                    int trG = (bitDepth == 16) ? trns[2] : trns[3];
                                    int trB = (bitDepth == 16) ? trns[4] : trns[5];
                                    if (r == trR && g == trG && b2 == trB) ga = 127;
                                }
                                im.Tpels[outY * w + outX] = GdImageData.PackTrueColor(r, g, b2, ga);
                            }
                            else if (colorType == 6)
                            {
                                int stepB = (bitDepth == 16) ? 8 : 4;
                                int bo = px * stepB;
                                int r = curRow[bo];
                                int g = (bitDepth == 16) ? curRow[bo + 2] : curRow[bo + 1];
                                int b2 = (bitDepth == 16) ? curRow[bo + 4] : curRow[bo + 2];
                                int a255 = (bitDepth == 16) ? curRow[bo + 6] : curRow[bo + 3];
                                int ga = 127 - ((a255 * 127 + 127) / 255);
                                im.Tpels[outY * w + outX] = GdImageData.PackTrueColor(r, g, b2, ga);
                            }
                        }
                    }
                }
                if (!sawIend || truncated) { LastDecodeWarning = "PNG_TRUNCATED"; return null; }
                return im;
            }
            catch
            {
                if (LastRequestedBytes > 0) return null;
                LastDecodeWarning = "PNG_TRUNCATED";
                return null;
            }
        }

        private static int Paeth(int a, int b, int c)
        {
            int p = a + b - c;
            int pa = Math.Abs(p - a);
            int pb = Math.Abs(p - b);
            int pc = Math.Abs(p - c);
            if (pa <= pb && pa <= pc) return a;
            if (pb <= pc) return b;
            return c;
        }

        private static int ExtractSample(byte[] row, int px, int bitDepth)
        {
            if (bitDepth == 8) return row[px];
            if (bitDepth == 4) return ((px & 1) == 0) ? (row[px >> 1] >> 4) & 0xF : row[px >> 1] & 0xF;
            if (bitDepth == 2) return (row[px >> 2] >> (6 - (px & 3) * 2)) & 0x3;
            if (bitDepth == 1) return (row[px >> 3] >> (7 - (px & 7))) & 1;
            return row[px * 2];
        }

        private static int ExtractSample8(byte[] row, int px, int bitDepth)
        {
            int v = ExtractSample(row, px, bitDepth);
            if (bitDepth == 8 || bitDepth == 16) return v;
            if (bitDepth == 4) return v * 17;
            if (bitDepth == 2) return v * 85;
            return v * 255;
        }

        private static void WritePngChunk(Stream s, string type, byte[] data)
        {
            byte[] tBytes = Encoding.ASCII.GetBytes(type);
            WriteBE32(s, data == null ? 0 : data.Length);
            s.Write(tBytes, 0, 4);
            if (data != null && data.Length > 0) s.Write(data, 0, data.Length);
            uint crc = ComputeCrc32(tBytes, data);
            WriteBE32(s, (int)crc);
        }

        public static byte[] EncodePng(GdImageData img, int quality, int filters)
        {
            if (img == null) return null;
            using (MemoryStream ms = new MemoryStream())
            {
                byte[] sig = new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 };
                ms.Write(sig, 0, 8);

                byte colorType = img.IsTrueColor ? (img.SaveAlpha ? (byte)6 : (byte)2) : (byte)3;
                byte[] ihdr = new byte[13];
                ihdr[0] = (byte)((img.Width >> 24) & 0xFF); ihdr[1] = (byte)((img.Width >> 16) & 0xFF);
                ihdr[2] = (byte)((img.Width >> 8) & 0xFF); ihdr[3] = (byte)(img.Width & 0xFF);
                ihdr[4] = (byte)((img.Height >> 24) & 0xFF); ihdr[5] = (byte)((img.Height >> 16) & 0xFF);
                ihdr[6] = (byte)((img.Height >> 8) & 0xFF); ihdr[7] = (byte)(img.Height & 0xFF);
                ihdr[8] = 8;
                ihdr[9] = colorType;
                WritePngChunk(ms, "IHDR", ihdr);

                if (colorType == 3)
                {
                    int nPal = Math.Max(1, img.PaletteCount);
                    byte[] plte = new byte[nPal * 3];
                    bool hasAlpha = (img.Transparent >= 0);
                    for (int i = 0; i < nPal; i++)
                    {
                        plte[i * 3 + 0] = img.PalR[i];
                        plte[i * 3 + 1] = img.PalG[i];
                        plte[i * 3 + 2] = img.PalB[i];
                        if (img.PalA[i] > 0) hasAlpha = true;
                    }
                    WritePngChunk(ms, "PLTE", plte);
                    if (hasAlpha)
                    {
                        byte[] trns = new byte[nPal];
                        for (int i = 0; i < nPal; i++)
                        {
                            trns[i] = (i == img.Transparent) ? (byte)0 : (byte)(255 - (img.PalA[i] * 255) / 127);
                        }
                        WritePngChunk(ms, "tRNS", trns);
                    }
                }

                if (img.DpiX != 96 || img.DpiY != 96)
                {
                    byte[] phys = new byte[9];
                    int px = (int)Math.Round(img.DpiX / 0.0254);
                    int py = (int)Math.Round(img.DpiY / 0.0254);
                    phys[0] = (byte)((px >> 24) & 0xFF); phys[1] = (byte)((px >> 16) & 0xFF); phys[2] = (byte)((px >> 8) & 0xFF); phys[3] = (byte)(px & 0xFF);
                    phys[4] = (byte)((py >> 24) & 0xFF); phys[5] = (byte)((py >> 16) & 0xFF); phys[6] = (byte)((py >> 8) & 0xFF); phys[7] = (byte)(py & 0xFF);
                    phys[8] = 1;
                    WritePngChunk(ms, "pHYs", phys);
                }

                int ch = (colorType == 3) ? 1 : (colorType == 2 ? 3 : 4);
                int stride = img.Width * ch;
                byte[] scan = new byte[(stride + 1) * img.Height];
                for (int y = 0; y < img.Height; y++)
                {
                    int rowStart = y * (stride + 1);
                    scan[rowStart] = 0; // filter None
                    for (int x = 0; x < img.Width; x++)
                    {
                        if (colorType == 3)
                        {
                            scan[rowStart + 1 + x] = img.Pixels[y * img.Width + x];
                        }
                        else
                        {
                            int tc = img.Tpels[y * img.Width + x];
                            int off = rowStart + 1 + x * ch;
                            scan[off + 0] = (byte)((tc >> 16) & 0xFF);
                            scan[off + 1] = (byte)((tc >> 8) & 0xFF);
                            scan[off + 2] = (byte)(tc & 0xFF);
                            if (ch == 4)
                            {
                                int ga = (tc >> 24) & 0x7F;
                                scan[off + 3] = (byte)(255 - (ga * 255) / 127);
                            }
                        }
                    }
                }
                WritePngChunk(ms, "IDAT", ZlibCompress(scan));
                WritePngChunk(ms, "IEND", null);
                return ms.ToArray();
            }
        }

        // ---- BMP ----
        public static GdImageData DecodeBmp(byte[] data)
        {
            if (data == null || data.Length < 54 || data[0] != 'B' || data[1] != 'M') return null;
            int offBits = ReadLE32(data, 10);
            int hdrSize = ReadLE32(data, 14);
            if (hdrSize < 40 || offBits < 54 || offBits > data.Length) return null;
            int w = ReadLE32(data, 18);
            int hRaw = ReadLE32(data, 22);
            bool topDown = (hRaw < 0);
            int h = Math.Abs(hRaw);
            int bpp = ReadLE16(data, 28);
            int comp = ReadLE32(data, 30);
            if (w <= 0 || h <= 0) return null;

            if ((comp != 0 && comp != 1 && comp != 2 && comp != 3) || bpp == 16)
            {
                return GdiPlusBridge.DecodeBytes(data);
            }

            if (bpp <= 8)
            {
                int clrUsed = ReadLE32(data, 46);
                int maxColors = 1 << bpp;
                int nPal = (clrUsed > 0 && clrUsed <= maxColors) ? clrUsed : maxColors;
                int palOff = 14 + hdrSize;
                GdImageData im = GdImageData.CreatePalette(w, h);
                im.PaletteCount = nPal;
                for (int i = 0; i < nPal && palOff + i * 4 + 3 < data.Length; i++)
                {
                    im.PalOpen[i] = false;
                    im.PalB[i] = data[palOff + i * 4 + 0];
                    im.PalG[i] = data[palOff + i * 4 + 1];
                    im.PalR[i] = data[palOff + i * 4 + 2];
                    im.PalA[i] = 0;
                }
                if (comp == 1 && bpp == 8)
                {
                    int p = offBits; int x = 0; int y = 0;
                    while (p + 1 < data.Length && y < h)
                    {
                        byte c = data[p++]; byte v = data[p++];
                        if (c > 0)
                        {
                            for (int i = 0; i < c && x < w; i++)
                            {
                                int dy = topDown ? y : (h - 1 - y);
                                im.Pixels[dy * w + x++] = v;
                            }
                        }
                        else
                        {
                            if (v == 0) { x = 0; y++; }
                            else if (v == 1) break;
                            else if (v == 2 && p + 1 < data.Length) { x += data[p++]; y += data[p++]; }
                            else
                            {
                                for (int i = 0; i < v && p < data.Length; i++)
                                {
                                    int dy = topDown ? y : (h - 1 - y);
                                    if (x < w) im.Pixels[dy * w + x++] = data[p];
                                    p++;
                                }
                                if ((v & 1) != 0 && p < data.Length) p++;
                            }
                        }
                    }
                    return im;
                }
                int rowStride = ((w * bpp + 31) / 32) * 4;
                for (int y = 0; y < h; y++)
                {
                    int dy = topDown ? y : (h - 1 - y);
                    int rStart = offBits + y * rowStride;
                    if (rStart >= data.Length) break;
                    for (int x = 0; x < w; x++)
                    {
                        int idxVal = 0;
                        if (bpp == 8) { if (rStart + x < data.Length) idxVal = data[rStart + x]; }
                        else if (bpp == 4) { int bo = rStart + (x >> 1); if (bo < data.Length) idxVal = ((x & 1) == 0) ? (data[bo] >> 4) & 0xF : data[bo] & 0xF; }
                        else if (bpp == 1) { int bo = rStart + (x >> 3); if (bo < data.Length) idxVal = (data[bo] >> (7 - (x & 7))) & 1; }
                        im.Pixels[dy * w + x] = (byte)idxVal;
                    }
                }
                return im;
            }
            else
            {
                GdImageData im = GdImageData.CreateTrueColor(w, h);
                if (im == null) return null;
                int ch = (bpp == 32) ? 4 : 3;
                int rowStride = ((w * bpp + 31) / 32) * 4;
                for (int y = 0; y < h; y++)
                {
                    int dy = topDown ? y : (h - 1 - y);
                    int rStart = offBits + y * rowStride;
                    for (int x = 0; x < w; x++)
                    {
                        int bo = rStart + x * ch;
                        if (bo + ch - 1 >= data.Length) break;
                        int pb = data[bo + 0], pg = data[bo + 1], pr = data[bo + 2];
                        int ga = 0;
                        if (ch == 4)
                        {
                            int a255 = data[bo + 3];
                            ga = 127 - ((a255 * 127 + 127) / 255);
                        }
                        im.Tpels[dy * w + x] = GdImageData.PackTrueColor(pr, pg, pb, ga);
                    }
                }
                return im;
            }
        }

        public static byte[] EncodeBmp(GdImageData img, bool compressed)
        {
            if (img == null) return null;
            using (MemoryStream ms = new MemoryStream())
            {
                int w = img.Width, h = img.Height;
                if (!img.IsTrueColor)
                {
                    int nPal = Math.Max(1, Math.Min(256, img.PaletteCount));
                    int offBits = 14 + 40 + 256 * 4;
                    int rowStride = ((w + 3) / 4) * 4;
                    byte[] pixData;
                    int compMethod = 0;
                    if (compressed)
                    {
                        compMethod = 1;
                        MemoryStream rle = new MemoryStream();
                        for (int y = h - 1; y >= 0; y--)
                        {
                            int x = 0;
                            while (x < w)
                            {
                                byte v = img.Pixels[y * w + x];
                                int run = 1;
                                while (x + run < w && run < 255 && img.Pixels[y * w + x + run] == v) run++;
                                rle.WriteByte((byte)run);
                                rle.WriteByte(v);
                                x += run;
                            }
                            rle.WriteByte(0); rle.WriteByte((byte)(y == 0 ? 1 : 0));
                        }
                        pixData = rle.ToArray();
                    }
                    else
                    {
                        pixData = new byte[rowStride * h];
                        for (int y = 0; y < h; y++)
                        {
                            int sy = h - 1 - y;
                            Buffer.BlockCopy(img.Pixels, sy * w, pixData, y * rowStride, w);
                        }
                    }
                    ms.WriteByte((byte)'B'); ms.WriteByte((byte)'M');
                    WriteLE32(ms, offBits + pixData.Length);
                    WriteLE32(ms, 0);
                    WriteLE32(ms, offBits);
                    WriteLE32(ms, 40);
                    WriteLE32(ms, w); WriteLE32(ms, h);
                    WriteLE16(ms, 1); WriteLE16(ms, 8);
                    WriteLE32(ms, compMethod);
                    WriteLE32(ms, pixData.Length);
                    WriteLE32(ms, (int)Math.Round(img.DpiX / 0.0254));
                    WriteLE32(ms, (int)Math.Round(img.DpiY / 0.0254));
                    WriteLE32(ms, 256); WriteLE32(ms, 0);
                    for (int i = 0; i < 256; i++)
                    {
                        ms.WriteByte(i < nPal ? img.PalB[i] : (byte)0);
                        ms.WriteByte(i < nPal ? img.PalG[i] : (byte)0);
                        ms.WriteByte(i < nPal ? img.PalR[i] : (byte)0);
                        ms.WriteByte(0);
                    }
                    ms.Write(pixData, 0, pixData.Length);
                }
                else
                {
                    int bpp = img.SaveAlpha ? 32 : 24;
                    int ch = bpp / 8;
                    int rowStride = ((w * ch + 3) / 4) * 4;
                    int offBits = 54;
                    int imgSize = rowStride * h;
                    ms.WriteByte((byte)'B'); ms.WriteByte((byte)'M');
                    WriteLE32(ms, offBits + imgSize);
                    WriteLE32(ms, 0);
                    WriteLE32(ms, offBits);
                    WriteLE32(ms, 40);
                    WriteLE32(ms, w); WriteLE32(ms, h);
                    WriteLE16(ms, 1); WriteLE16(ms, bpp);
                    WriteLE32(ms, 0);
                    WriteLE32(ms, imgSize);
                    WriteLE32(ms, (int)Math.Round(img.DpiX / 0.0254));
                    WriteLE32(ms, (int)Math.Round(img.DpiY / 0.0254));
                    WriteLE32(ms, 0); WriteLE32(ms, 0);
                    byte[] row = new byte[rowStride];
                    for (int y = h - 1; y >= 0; y--)
                    {
                        Array.Clear(row, 0, rowStride);
                        for (int x = 0; x < w; x++)
                        {
                            int tc = img.Tpels[y * w + x];
                            row[x * ch + 0] = (byte)(tc & 0xFF);
                            row[x * ch + 1] = (byte)((tc >> 8) & 0xFF);
                            row[x * ch + 2] = (byte)((tc >> 16) & 0xFF);
                            if (ch == 4) row[x * ch + 3] = (byte)(255 - (((tc >> 24) & 0x7F) * 255) / 127);
                        }
                        ms.Write(row, 0, rowStride);
                    }
                }
                return ms.ToArray();
            }
        }

        // ---- GIF ----
        public static GdImageData DecodeGif(byte[] data)
        {
            if (data == null || data.Length < 14) return null;
            if (data[0] != 'G' || data[1] != 'I' || data[2] != 'F') return null;
            try
            {
                int lsw = ReadLE16(data, 6);
                int lsh = ReadLE16(data, 8);
                if (lsw <= 0 || lsh <= 0) return null;
                int packed = data[10];
                bool hasGct = (packed & 0x80) != 0;
                int gctSize = 1 << ((packed & 0x07) + 1);
                int pos = 13;
                byte[] gct = null;
                if (hasGct)
                {
                    if (pos + gctSize * 3 > data.Length) return null;
                    gct = new byte[gctSize * 3];
                    Buffer.BlockCopy(data, pos, gct, 0, gct.Length);
                    pos += gct.Length;
                }
                int transIdx = -1;
                while (pos < data.Length)
                {
                    byte b = data[pos++];
                    if (b == 0x3B) break;
                    if (b == 0x21)
                    {
                        if (pos >= data.Length) break;
                        byte lbl = data[pos++];
                        if (lbl == 0xF9 && pos + 5 <= data.Length && data[pos] == 4)
                        {
                            if ((data[pos + 1] & 1) != 0) transIdx = data[pos + 4];
                        }
                        while (pos < data.Length)
                        {
                            int sz = data[pos++];
                            if (sz == 0) break;
                            pos += sz;
                        }
                    }
                    else if (b == 0x2C && pos + 9 <= data.Length)
                    {
                        int ix = ReadLE16(data, pos);
                        int iy = ReadLE16(data, pos + 2);
                        int iw = ReadLE16(data, pos + 4);
                        int ih = ReadLE16(data, pos + 6);
                        int ipk = data[pos + 8];
                        pos += 9;
                        bool hasLct = (ipk & 0x80) != 0;
                        bool interlaced = (ipk & 0x40) != 0;
                        byte[] ct = gct;
                        int ctCount = gctSize;
                        if (hasLct)
                        {
                            ctCount = 1 << ((ipk & 0x07) + 1);
                            if (pos + ctCount * 3 > data.Length) return null;
                            ct = new byte[ctCount * 3];
                            Buffer.BlockCopy(data, pos, ct, 0, ct.Length);
                            pos += ct.Length;
                        }
                        if (pos >= data.Length || data[pos] == 0x3B)
                        {
                            GdImageData.CheckPixelAlloc(lsw, lsh, 1);
                            return null;
                        }
                        int minCodeSize = data[pos++];
                        if (minCodeSize < 2 || minCodeSize > 12) return null;
                        MemoryStream lzwMs = new MemoryStream();
                        while (pos < data.Length)
                        {
                            int sz = data[pos++];
                            if (sz == 0) break;
                            if (pos + sz > data.Length) break;
                            lzwMs.Write(data, pos, sz);
                            pos += sz;
                        }
                        if (!GdImageData.CheckPixelAlloc(lsw, lsh, 1)) return null;
                        byte[] idxOut = DecodeGifLzw(lzwMs.ToArray(), minCodeSize, iw * ih);
                        GdImageData im = GdImageData.CreatePalette(lsw, lsh);
                        if (im == null) return null;
                        if (interlaced) im.Interlace = true;
                        im.PaletteCount = Math.Min(256, ctCount);
                        if (ct != null)
                        {
                            for (int i = 0; i < im.PaletteCount; i++)
                            {
                                im.PalOpen[i] = false;
                                im.PalR[i] = ct[i * 3 + 0];
                                im.PalG[i] = ct[i * 3 + 1];
                                im.PalB[i] = ct[i * 3 + 2];
                                im.PalA[i] = 0;
                            }
                        }
                        if (transIdx >= 0 && transIdx < im.PaletteCount)
                        {
                            im.Transparent = transIdx;
                            im.PalA[transIdx] = 127;
                        }
                        int[] passStart = interlaced ? new int[] { 0, 4, 2, 1 } : new int[] { 0 };
                        int[] passStep = interlaced ? new int[] { 8, 8, 4, 2 } : new int[] { 1 };
                        int srcIdx = 0;
                        for (int p = 0; p < passStart.Length; p++)
                        {
                            for (int y = passStart[p]; y < ih; y += passStep[p])
                            {
                                int dy = iy + y;
                                for (int x = 0; x < iw; x++)
                                {
                                    if (srcIdx >= idxOut.Length) break;
                                    byte pv = idxOut[srcIdx++];
                                    if (pv >= im.PaletteCount)
                                    {
                                        for (int k = im.PaletteCount; k <= pv; k++)
                                        {
                                            im.PalOpen[k] = false;
                                            im.PalR[k] = 0; im.PalG[k] = 0; im.PalB[k] = 0; im.PalA[k] = 0;
                                        }
                                        im.PaletteCount = pv + 1;
                                    }
                                    int dx = ix + x;
                                    if (dx >= 0 && dy >= 0 && dx < lsw && dy < lsh) im.Pixels[dy * lsw + dx] = pv;
                                }
                            }
                        }
                        return im;
                    }
                }
                return null;
            }
            catch
            {
                if (LastRequestedBytes > 0) return null;
                return GdiPlusBridge.DecodeBytes(data);
            }
        }

        private static byte[] DecodeGifLzw(byte[] lzwData, int minCodeSize, int expectedPixels)
        {
            byte[] outBuf = new byte[expectedPixels];
            int outPos = 0;
            int clearCode = 1 << minCodeSize;
            int eoiCode = clearCode + 1;
            int codeSize = minCodeSize + 1;
            int nextCode = eoiCode + 1;

            int[] prefix = new int[4096];
            byte[] suffix = new byte[4096];
            byte[] stack = new byte[4096];
            for (int i = 0; i < clearCode; i++) { prefix[i] = -1; suffix[i] = (byte)i; }

            int bitBuf = 0, bitCnt = 0, bytePos = 0;
            int prevCode = -1;
            byte firstChar = 0;

            while (outPos < expectedPixels)
            {
                while (bitCnt < codeSize)
                {
                    if (bytePos >= lzwData.Length) return outBuf;
                    bitBuf |= (lzwData[bytePos++] << bitCnt);
                    bitCnt += 8;
                }
                int code = bitBuf & ((1 << codeSize) - 1);
                bitBuf >>= codeSize;
                bitCnt -= codeSize;

                if (code == clearCode)
                {
                    codeSize = minCodeSize + 1;
                    nextCode = eoiCode + 1;
                    prevCode = -1;
                    continue;
                }
                if (code == eoiCode) break;

                int sp = 0;
                int cur = code;
                if (cur >= nextCode)
                {
                    if (prevCode < 0) break;
                    stack[sp++] = firstChar;
                    cur = prevCode;
                }
                while (cur >= clearCode && sp < 4095)
                {
                    stack[sp++] = suffix[cur];
                    cur = prefix[cur];
                }
                firstChar = suffix[cur];
                stack[sp++] = firstChar;
                while (sp > 0 && outPos < expectedPixels)
                {
                    outBuf[outPos++] = stack[--sp];
                }
                if (prevCode >= 0 && nextCode < 4096)
                {
                    prefix[nextCode] = prevCode;
                    suffix[nextCode] = firstChar;
                    nextCode++;
                    if (nextCode == (1 << codeSize) && codeSize < 12) codeSize++;
                }
                prevCode = code;
            }
            return outBuf;
        }

        public static byte[] EncodeGif(GdImageData img)
        {
            if (img == null) return null;
            GdImageData palImg = img;
            if (img.IsTrueColor)
            {
                palImg = img.Crop(0, 0, img.Width, img.Height);
                if (palImg == null) return null;
                palImg.Interlace = img.Interlace;
                palImg.TrueColorToPalette(false, 256);
            }
            int colorBits = 1;
            while ((1 << colorBits) < Math.Max(2, palImg.PaletteCount) && colorBits < 8) colorBits++;
            int ctSize = 1 << colorBits;
            int minCodeSize = Math.Max(2, colorBits);

            using (MemoryStream ms = new MemoryStream())
            {
                byte[] hdr = Encoding.ASCII.GetBytes((palImg.Transparent >= 0 && palImg.Transparent < ctSize) ? "GIF89a" : "GIF87a");
                ms.Write(hdr, 0, 6);
                WriteLE16(ms, palImg.Width);
                WriteLE16(ms, palImg.Height);
                ms.WriteByte((byte)(0x80 | ((colorBits - 1) << 4) | (colorBits - 1)));
                ms.WriteByte(0);
                ms.WriteByte(0);
                for (int i = 0; i < ctSize; i++)
                {
                    ms.WriteByte(i < palImg.PaletteCount ? palImg.PalR[i] : (byte)0);
                    ms.WriteByte(i < palImg.PaletteCount ? palImg.PalG[i] : (byte)0);
                    ms.WriteByte(i < palImg.PaletteCount ? palImg.PalB[i] : (byte)0);
                }
                if (palImg.Transparent >= 0 && palImg.Transparent < ctSize)
                {
                    ms.WriteByte(0x21); ms.WriteByte(0xF9); ms.WriteByte(4);
                    ms.WriteByte(1); WriteLE16(ms, 0);
                    ms.WriteByte((byte)palImg.Transparent);
                    ms.WriteByte(0);
                }
                ms.WriteByte(0x2C);
                WriteLE16(ms, 0); WriteLE16(ms, 0);
                WriteLE16(ms, palImg.Width); WriteLE16(ms, palImg.Height);
                ms.WriteByte((byte)(palImg.Interlace ? 0x40 : 0));
                ms.WriteByte((byte)minCodeSize);
                byte[] srcPix = palImg.Pixels;
                if (palImg.Interlace)
                {
                    srcPix = new byte[palImg.Width * palImg.Height];
                    int[] pStart = new int[] { 0, 4, 2, 1 };
                    int[] pStep = new int[] { 8, 8, 4, 2 };
                    int di = 0;
                    for (int p = 0; p < pStart.Length; p++)
                    {
                        for (int y = pStart[p]; y < palImg.Height; y += pStep[p])
                        {
                            Buffer.BlockCopy(palImg.Pixels, y * palImg.Width, srcPix, di, palImg.Width);
                            di += palImg.Width;
                        }
                    }
                }
                byte[] lzw = EncodeGifLzw(srcPix, minCodeSize);
                int off = 0;
                while (off < lzw.Length)
                {
                    int chunk = Math.Min(255, lzw.Length - off);
                    ms.WriteByte((byte)chunk);
                    ms.Write(lzw, off, chunk);
                    off += chunk;
                }
                ms.WriteByte(0);
                ms.WriteByte(0x3B);
                return ms.ToArray();
            }
        }

        private static byte[] EncodeGifLzw(byte[] pixels, int minCodeSize)
        {
            int clearCode = 1 << minCodeSize;
            int eoiCode = clearCode + 1;
            int codeSize = minCodeSize + 1;
            int nextCode = eoiCode + 1;

            MemoryStream bs = new MemoryStream();
            int bitBuf = 0, bitCnt = 0;
            Action<int, int> emit = delegate(int c, int bits)
            {
                bitBuf |= (c << bitCnt);
                bitCnt += bits;
                while (bitCnt >= 8)
                {
                    bs.WriteByte((byte)(bitBuf & 0xFF));
                    bitBuf >>= 8;
                    bitCnt -= 8;
                }
            };

            emit(clearCode, codeSize);
            Dictionary<int, int> dict = new Dictionary<int, int>();
            int prefix = pixels.Length > 0 ? pixels[0] : 0;
            for (int i = 1; i < pixels.Length; i++)
            {
                int k = pixels[i];
                int key = (prefix << 8) | k;
                int found;
                if (dict.TryGetValue(key, out found))
                {
                    prefix = found;
                }
                else
                {
                    emit(prefix, codeSize);
                    if (nextCode < 4096)
                    {
                        dict[key] = nextCode++;
                        if (nextCode > (1 << codeSize) && codeSize < 12) codeSize++;
                    }
                    else
                    {
                        emit(clearCode, codeSize);
                        dict.Clear();
                        codeSize = minCodeSize + 1;
                        nextCode = eoiCode + 1;
                    }
                    prefix = k;
                }
            }
            if (pixels.Length > 0) emit(prefix, codeSize);
            emit(eoiCode, codeSize);
            if (bitCnt > 0) bs.WriteByte((byte)(bitBuf & 0xFF));
            return bs.ToArray();
        }

        // ---- WBMP ----
        private static int ReadMultiByteInt(byte[] data, ref int pos)
        {
            int val = 0;
            while (pos < data.Length)
            {
                byte b = data[pos++];
                val = (val << 7) | (b & 0x7F);
                if ((b & 0x80) == 0) break;
            }
            return val;
        }

        private static void WriteMultiByteInt(Stream s, int val)
        {
            byte[] tmp = new byte[5];
            int idx = 0;
            do
            {
                tmp[idx++] = (byte)(val & 0x7F);
                val >>= 7;
            } while (val > 0);
            for (int i = idx - 1; i >= 0; i--)
            {
                byte b = tmp[i];
                if (i > 0) b |= 0x80;
                s.WriteByte(b);
            }
        }

        public static GdImageData DecodeWbmp(byte[] data)
        {
            if (data == null || data.Length < 4 || data[0] != 0 || data[1] != 0) return null;
            int pos = 2;
            int w = ReadMultiByteInt(data, ref pos);
            int h = ReadMultiByteInt(data, ref pos);
            if (w <= 0 || h <= 0) return null;
            if ((long)w * (long)h > int.MaxValue / 4)
            {
                LastDecodeWarning = "INT_MAX";
                return null;
            }
            if (!GdImageData.CheckPixelAlloc(w, h, 1)) return null;
            long rowBytesL = ((long)w + 7L) / 8L;
            if ((long)pos + rowBytesL * (long)h > (long)data.Length) return null;
            int rowBytes = (int)rowBytesL;
            GdImageData im = GdImageData.CreatePalette(w, h);
            if (im == null) return null;
            im.ColorAllocate(255, 255, 255);
            im.ColorAllocate(0, 0, 0);
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int b = data[pos + y * rowBytes + (x >> 3)];
                    int bit = (b >> (7 - (x & 7))) & 1;
                    im.Pixels[y * w + x] = (byte)(bit == 0 ? 1 : 0);
                }
            }
            return im;
        }

        public static byte[] EncodeWbmp(GdImageData img, int foreground)
        {
            if (img == null) return null;
            using (MemoryStream ms = new MemoryStream())
            {
                ms.WriteByte(0); ms.WriteByte(0);
                WriteMultiByteInt(ms, img.Width);
                WriteMultiByteInt(ms, img.Height);
                int rowBytes = (img.Width + 7) / 8;
                for (int y = 0; y < img.Height; y++)
                {
                    for (int bx = 0; bx < rowBytes; bx++)
                    {
                        byte acc = 0;
                        for (int bit = 0; bit < 8; bit++)
                        {
                            int x = bx * 8 + bit;
                            if (x >= img.Width) break;
                            bool isFg = (img.GetRawPixel(x, y) == foreground);
                            if (!isFg) acc |= (byte)(1 << (7 - bit));
                        }
                        ms.WriteByte(acc);
                    }
                }
                return ms.ToArray();
            }
        }

        // ---- XBM ----
        public static GdImageData DecodeXbm(byte[] data)
        {
            if (data == null || data.Length == 0) return null;
            string s = Encoding.ASCII.GetString(data);
            int w = 0, h = 0;
            System.Text.RegularExpressions.Match mw = System.Text.RegularExpressions.Regex.Match(s, @"(?:^|[\s_])width\s+(\d+)");
            System.Text.RegularExpressions.Match mh = System.Text.RegularExpressions.Regex.Match(s, @"(?:^|[\s_])height\s+(\d+)");
            if (!mw.Success || !mh.Success) return null;
            if (!int.TryParse(mw.Groups[1].Value, out w) || !int.TryParse(mh.Groups[1].Value, out h)) return null;
            if (w <= 0 || h <= 0) return null;
            if (!GdImageData.CheckPixelAlloc(w, h, 1)) return null;
            int brace = s.IndexOf('{');
            if (brace < 0) { LastDecodeWarning = "INVALID_XBM"; return null; }
            string bodyStr = s.Substring(brace + 1);
            int rbrace = bodyStr.IndexOf('}');
            if (rbrace >= 0) bodyStr = bodyStr.Substring(0, rbrace);
            System.Text.RegularExpressions.MatchCollection hm = System.Text.RegularExpressions.Regex.Matches(bodyStr, @"0[xX]([0-9a-fA-F]+)|(\d+)");
            if (hm.Count == 0) { LastDecodeWarning = "INVALID_XBM"; return null; }
            byte[] bytes = new byte[hm.Count];
            for (int i = 0; i < hm.Count; i++)
            {
                if (hm[i].Groups[1].Success) bytes[i] = (byte)Convert.ToInt32(hm[i].Groups[1].Value, 16);
                else bytes[i] = (byte)int.Parse(hm[i].Groups[2].Value);
            }
            int rowBytes = (w + 7) / 8;
            if (bytes.Length < rowBytes * h) { LastDecodeWarning = "INVALID_XBM"; return null; }
            GdImageData im = GdImageData.CreatePalette(w, h);
            if (im == null) return null;
            im.ColorAllocate(255, 255, 255);
            im.ColorAllocate(0, 0, 0);
            for (int y = 0; y < h; y++)
            {
                for (int x = 0; x < w; x++)
                {
                    int b = bytes[y * rowBytes + (x >> 3)];
                    int bit = (b >> (x & 7)) & 1;
                    im.Pixels[y * w + x] = (byte)bit;
                }
            }
            return im;
        }

        public static byte[] EncodeXbm(GdImageData img, string name, int foreground)
        {
            if (img == null) return null;
            StringBuilder sb = new StringBuilder();
            string rawName = string.IsNullOrEmpty(name) ? "image" : name;
            byte[] nameBytes = Encoding.UTF8.GetBytes(rawName);
            StringBuilder symSb = new StringBuilder(nameBytes.Length);
            for (int i = 0; i < nameBytes.Length; i++)
            {
                byte b = nameBytes[i];
                bool isAlnum = (b >= (byte)'a' && b <= (byte)'z') || (b >= (byte)'A' && b <= (byte)'Z') || (b >= (byte)'0' && b <= (byte)'9') || b == (byte)'_';
                symSb.Append(isAlnum ? (char)b : '_');
            }
            string sym = symSb.ToString();
            sb.Append("#define ").Append(sym).Append("_width ").Append(img.Width).Append('\n');
            sb.Append("#define ").Append(sym).Append("_height ").Append(img.Height).Append('\n');
            sb.Append("static unsigned char ").Append(sym).Append("_bits[] = {\n  ");
            int rowBytes = (img.Width + 7) / 8;
            int count = 0;
            for (int y = 0; y < img.Height; y++)
            {
                for (int bx = 0; bx < rowBytes; bx++)
                {
                    byte acc = 0;
                    for (int bit = 0; bit < 8; bit++)
                    {
                        int x = bx * 8 + bit;
                        if (x >= img.Width) break;
                        if (img.GetRawPixel(x, y) == foreground) acc |= (byte)(1 << bit);
                    }
                    if (count > 0) sb.Append(count % 12 == 0 ? ", \n  " : ", ");
                    sb.Append("0x").Append(acc.ToString("X2"));
                    count++;
                }
            }
            sb.Append("};\n");
            return Encoding.ASCII.GetBytes(sb.ToString());
        }

        // ---- XPM ----
        public static GdImageData DecodeXpm(byte[] data)
        {
            if (data == null || data.Length == 0) return null;
            string s = Encoding.UTF8.GetString(data);
            System.Text.RegularExpressions.MatchCollection ms = System.Text.RegularExpressions.Regex.Matches(s, "\"((?:[^\"\\\\]|\\\\.)*)\"");
            if (ms.Count < 2) return null;
            string[] hdrParts = ms[0].Groups[1].Value.Trim().Split(new char[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
            if (hdrParts.Length < 4) return null;
            int w, h, nColors, cpp;
            if (!int.TryParse(hdrParts[0], out w) || !int.TryParse(hdrParts[1], out h) || !int.TryParse(hdrParts[2], out nColors) || !int.TryParse(hdrParts[3], out cpp)) return null;
            if (w <= 0 || h <= 0 || nColors <= 0 || cpp <= 0 || ms.Count < 1 + nColors + h) return null;

            bool useTc = (nColors > 256);
            GdImageData im = useTc ? GdImageData.CreateTrueColor(w, h) : GdImageData.CreatePalette(w, h);
            Dictionary<string, int> cmap = new Dictionary<string, int>(StringComparer.Ordinal);
            for (int i = 0; i < nColors; i++)
            {
                string line = ms[1 + i].Groups[1].Value;
                if (line.Length < cpp) continue;
                string key = line.Substring(0, cpp);
                string rest = line.Substring(cpp).Trim();
                int cPos = rest.LastIndexOf(" c ", StringComparison.OrdinalIgnoreCase);
                string colSpec = (cPos >= 0) ? rest.Substring(cPos + 3).Trim() : rest;
                int spIdx = colSpec.IndexOfAny(new char[] { ' ', '\t' });
                if (spIdx > 0 && !colSpec.StartsWith("#")) colSpec = colSpec.Substring(0, spIdx);
                int r = 0, g = 0, b = 0, a = 0;
                if (string.Equals(colSpec, "None", StringComparison.OrdinalIgnoreCase))
                {
                    a = 127;
                }
                else if (colSpec.StartsWith("#") && colSpec.Length >= 7)
                {
                    r = Convert.ToInt32(colSpec.Substring(1, 2), 16);
                    g = Convert.ToInt32(colSpec.Substring(3, 2), 16);
                    b = Convert.ToInt32(colSpec.Substring(5, 2), 16);
                }
                else
                {
                    string low = colSpec.ToLowerInvariant();
                    if (low == "white") { r = 255; g = 255; b = 255; }
                    else if (low == "red") { r = 255; }
                    else if (low == "green") { g = 255; }
                    else if (low == "blue") { b = 255; }
                    else if (low == "yellow") { r = 255; g = 255; }
                    else if (low == "gray" || low == "grey") { r = 128; g = 128; b = 128; }
                }
                int allocated = im.ColorAllocateAlpha(r, g, b, a);
                if (!useTc && a == 127 && im.Transparent < 0) im.Transparent = allocated;
                cmap[key] = allocated;
            }
            for (int y = 0; y < h; y++)
            {
                string row = ms[1 + nColors + y].Groups[1].Value;
                for (int x = 0; x < w; x++)
                {
                    int off = x * cpp;
                    if (off + cpp > row.Length) break;
                    int val;
                    if (!cmap.TryGetValue(row.Substring(off, cpp), out val)) val = 0;
                    if (useTc) im.Tpels[y * w + x] = val;
                    else im.Pixels[y * w + x] = (byte)val;
                }
            }
            return im;
        }

        // ---- GD / GD2 ----
        public static GdImageData DecodeGd(byte[] data)
        {
            if (data == null || data.Length < 4) return null;
            try
            {
                int sig = ReadBE16(data, 0);
                if (sig != 0xFFFF && sig != 0xFFFE)
                {
                    int ow = ReadBE16(data, 0);
                    int oh = ReadBE16(data, 2);
                    if (ow > 0 && oh > 0 && (long)ow * (long)oh > int.MaxValue / 4)
                    {
                        LastDecodeWarning = "INT_MAX";
                    }
                    return null;
                }
                if (data.Length < 11) return null;
                int w = ReadBE16(data, 2);
                int h = ReadBE16(data, 4);
                if (w <= 0 || h <= 0) return null;
                bool isTc = (data[6] != 0);
                int pos = 7;
                long pixels = (long)w * (long)h;
                if (pixels > int.MaxValue / 4)
                {
                    LastDecodeWarning = "INT_MAX";
                    return null;
                }
                if (!GdImageData.CheckPixelAlloc(w, h, isTc ? 4 : 1)) return null;
                if (isTc)
                {
                    if ((long)pos + 4L + pixels * 4L > (long)data.Length) return null;
                    int trans = ReadBE32(data, pos); pos += 4;
                    GdImageData im = GdImageData.CreateTrueColor(w, h);
                    if (im == null) return null;
                    im.Transparent = trans;
                    int pCount = (int)pixels;
                    for (int i = 0; i < pCount; i++)
                    {
                        im.Tpels[i] = ReadBE32(data, pos + i * 4);
                    }
                    return im;
                }
                else
                {
                    if ((long)pos + 6L + 1024L + pixels > (long)data.Length) return null;
                    int nPal = ReadBE16(data, pos); pos += 2;
                    if (nPal < 0 || nPal > 256) return null;
                    int trans = ReadBE32(data, pos); pos += 4;
                    GdImageData im = GdImageData.CreatePalette(w, h);
                    if (im == null) return null;
                    im.PaletteCount = Math.Min(256, nPal);
                    im.Transparent = trans;
                    for (int i = 0; i < 256; i++)
                    {
                        im.PalOpen[i] = (i >= im.PaletteCount);
                        im.PalR[i] = data[pos + i * 4 + 0];
                        im.PalG[i] = data[pos + i * 4 + 1];
                        im.PalB[i] = data[pos + i * 4 + 2];
                        im.PalA[i] = data[pos + i * 4 + 3];
                    }
                    pos += 1024;
                    Buffer.BlockCopy(data, pos, im.Pixels, 0, (int)pixels);
                    return im;
                }
            }
            catch
            {
                return null;
            }
        }

        public static byte[] EncodeGd(GdImageData img)
        {
            if (img == null) return null;
            using (MemoryStream ms = new MemoryStream())
            {
                WriteBE16(ms, img.IsTrueColor ? 0xFFFE : 0xFFFF);
                WriteBE16(ms, img.Width);
                WriteBE16(ms, img.Height);
                ms.WriteByte(img.IsTrueColor ? (byte)1 : (byte)0);
                if (img.IsTrueColor)
                {
                    WriteBE32(ms, img.Transparent);
                    for (int i = 0; i < img.Tpels.Length; i++) WriteBE32(ms, img.Tpels[i]);
                }
                else
                {
                    WriteBE16(ms, img.PaletteCount);
                    WriteBE32(ms, img.Transparent);
                    for (int i = 0; i < 256; i++)
                    {
                        ms.WriteByte(img.PalR[i]);
                        ms.WriteByte(img.PalG[i]);
                        ms.WriteByte(img.PalB[i]);
                        ms.WriteByte(i == img.Transparent ? (byte)0x7F : img.PalA[i]);
                    }
                    ms.Write(img.Pixels, 0, img.Pixels.Length);
                }
                return ms.ToArray();
            }
        }

        public static GdImageData DecodeGd2(byte[] data, bool isPart, int srcX, int srcY, int partW, int partH)
        {
            if (data == null || data.Length < 18) return null;
            try
            {
                if (data[0] != 'g' || data[1] != 'd' || data[2] != '2' || data[3] != 0) return null;
                int ver = ReadBE16(data, 4);
                int w = ReadBE16(data, 6);
                int h = ReadBE16(data, 8);
                int chunkSize = ReadBE16(data, 10);
                int fmt = ReadBE16(data, 12);
                int cx = ReadBE16(data, 14);
                int cy = ReadBE16(data, 16);
                if (ver != 2 || w <= 0 || h <= 0 || chunkSize <= 0 || cx <= 0 || cy <= 0)
                {
                    if (ver == 2 && (cx <= 0 || cy <= 0)) LastDecodeWarning = "GD2_EOF";
                    return null;
                }
                if (fmt < 1 || fmt > 4) return null;
                int pos = 18;
                bool isComp = (fmt == 2 || fmt == 4);
                bool hdrTc = (fmt == 3 || fmt == 4);
                long totalChunksL = (long)cx * (long)cy;
                if (totalChunksL <= 0 || totalChunksL > int.MaxValue / 8)
                {
                    LastDecodeWarning = "INT_MAX";
                    return null;
                }
                if (isComp && MaxAllocBytes > 0 && totalChunksL * 8L > MaxAllocBytes)
                {
                    LastRequestedBytes = totalChunksL * 8L;
                    return null;
                }
                if (isComp && chunkSize > 0)
                {
                    long cs = Math.Min((long)chunkSize, 4096L);
                    long chunkBuf = cs * cs * (hdrTc ? 4L : 1L);
                    if (MaxAllocBytes > 0 && chunkBuf > MaxAllocBytes)
                    {
                        LastRequestedBytes = chunkBuf;
                        return null;
                    }
                }
                if (!GdImageData.CheckPixelAlloc(w, h, hdrTc ? 4 : 1)) return null;
                int totalChunks = (int)totalChunksL;
                int[] cOffsets = null;
                int[] cSizes = null;
                if (isComp)
                {
                    cOffsets = new int[totalChunks];
                    cSizes = new int[totalChunks];
                    long maxComp = 0;
                    for (int i = 0; i < totalChunks; i++)
                    {
                        if ((long)pos + (long)i * 8L + 8L > (long)data.Length)
                        {
                            LastDecodeWarning = "GD2_EOF";
                            return null;
                        }
                        cOffsets[i] = ReadBE32(data, pos + i * 8);
                        cSizes[i] = ReadBE32(data, pos + i * 8 + 4);
                        if (cOffsets[i] < 0 || cSizes[i] < 0) return null;
                        if ((long)cSizes[i] > maxComp) maxComp = (long)cSizes[i];
                        if (MaxAllocBytes > 0 && maxComp > MaxAllocBytes)
                        {
                            LastRequestedBytes = maxComp;
                            return null;
                        }
                    }
                    pos += totalChunks * 8;
                }
                if (pos + 5 > data.Length) return null;
                bool isTc = (data[pos++] != 0) || hdrTc;
                int nPal = 0;
                if (!isTc)
                {
                    if (pos + 2 > data.Length) return null;
                    nPal = ReadBE16(data, pos); pos += 2;
                }
                if (pos + 4 > data.Length) return null;
                int trans = ReadBE32(data, pos); pos += 4;
                GdImageData full = isTc ? GdImageData.CreateTrueColor(w, h) : GdImageData.CreatePalette(w, h);
                if (full == null) return null;
                full.Transparent = trans;
                if (!isTc)
                {
                    if (pos + 1024 > data.Length) return null;
                    full.PaletteCount = Math.Min(256, nPal);
                    for (int i = 0; i < 256; i++)
                    {
                        full.PalOpen[i] = (i >= full.PaletteCount);
                        full.PalR[i] = data[pos + i * 4 + 0];
                        full.PalG[i] = data[pos + i * 4 + 1];
                        full.PalB[i] = data[pos + i * 4 + 2];
                        full.PalA[i] = data[pos + i * 4 + 3];
                    }
                    pos += 1024;
                }

                int idx = 0;
                for (int ciy = 0; ciy < cy; ciy++)
                {
                    int ch = Math.Min(chunkSize, h - ciy * chunkSize);
                    if (ch <= 0) break;
                    for (int cix = 0; cix < cx; cix++)
                    {
                        int cw = Math.Min(chunkSize, w - cix * chunkSize);
                        if (cw <= 0) break;
                        byte[] chunkRaw;
                        if (isComp)
                        {
                            if (cOffsets[idx] < 0 || cSizes[idx] < 0 || (long)cOffsets[idx] + (long)cSizes[idx] > (long)data.Length) return null;
                            byte[] compSlice = new byte[cSizes[idx]];
                            Buffer.BlockCopy(data, cOffsets[idx], compSlice, 0, cSizes[idx]);
                            chunkRaw = ZlibDecompress(compSlice);
                            if (chunkRaw == null) return null;
                        }
                        else
                        {
                            long needL = (long)cw * (long)ch * (isTc ? 4L : 1L);
                            if (needL <= 0 || needL > int.MaxValue || (long)pos + needL > (long)data.Length)
                            {
                                LastDecodeWarning = "GD2_EOF";
                                return null;
                            }
                            int need = (int)needL;
                            chunkRaw = new byte[need];
                            Buffer.BlockCopy(data, pos, chunkRaw, 0, need);
                            pos += need;
                        }
                        idx++;
                        int sOff = 0;
                        for (int y = 0; y < ch; y++)
                        {
                            int gy = ciy * chunkSize + y;
                            for (int x = 0; x < cw; x++)
                            {
                                int gx = cix * chunkSize + x;
                                if (isTc)
                                {
                                    if (sOff + 4 > chunkRaw.Length) return null;
                                    full.Tpels[gy * w + gx] = ReadBE32(chunkRaw, sOff);
                                    sOff += 4;
                                }
                                else
                                {
                                    if (sOff >= chunkRaw.Length) return null;
                                    full.Pixels[gy * w + gx] = chunkRaw[sOff++];
                                }
                            }
                        }
                    }
                }
                if (!isPart) return full;
                if (partW <= 0 || partH <= 0) return null;
                return full.Crop(srcX, srcY, partW, partH);
            }
            catch
            {
                return null;
            }
        }

        public static byte[] EncodeGd2(GdImageData img, int chunkSize, int mode)
        {
            if (img == null) return null;
            if (chunkSize <= 0) chunkSize = 128;
            bool isComp = (mode != 1);
            int fmt = (isComp ? 2 : 1) + (img.IsTrueColor ? 2 : 0);
            int cx = (img.Width + chunkSize - 1) / chunkSize;
            int cy = (img.Height + chunkSize - 1) / chunkSize;

            List<byte[]> chunks = new List<byte[]>();
            for (int ciy = 0; ciy < cy; ciy++)
            {
                int ch = Math.Min(chunkSize, img.Height - ciy * chunkSize);
                for (int cix = 0; cix < cx; cix++)
                {
                    int cw = Math.Min(chunkSize, img.Width - cix * chunkSize);
                    byte[] raw = new byte[cw * ch * (img.IsTrueColor ? 4 : 1)];
                    int off = 0;
                    for (int y = 0; y < ch; y++)
                    {
                        int gy = ciy * chunkSize + y;
                        for (int x = 0; x < cw; x++)
                        {
                            int gx = cix * chunkSize + x;
                            if (img.IsTrueColor)
                            {
                                int v = img.Tpels[gy * img.Width + gx];
                                raw[off++] = (byte)((v >> 24) & 0xFF);
                                raw[off++] = (byte)((v >> 16) & 0xFF);
                                raw[off++] = (byte)((v >> 8) & 0xFF);
                                raw[off++] = (byte)(v & 0xFF);
                            }
                            else
                            {
                                raw[off++] = img.Pixels[gy * img.Width + gx];
                            }
                        }
                    }
                    chunks.Add(isComp ? ZlibCompress(raw) : raw);
                }
            }

            using (MemoryStream ms = new MemoryStream())
            {
                ms.Write(Encoding.ASCII.GetBytes("gd2\0"), 0, 4);
                WriteBE16(ms, 2);
                WriteBE16(ms, img.Width);
                WriteBE16(ms, img.Height);
                WriteBE16(ms, chunkSize);
                WriteBE16(ms, fmt);
                WriteBE16(ms, cx);
                WriteBE16(ms, cy);

                int hdrMetaSize = 1 + (img.IsTrueColor ? 0 : 2) + 4 + (img.IsTrueColor ? 0 : 1024);
                int dataStart = 18 + (isComp ? chunks.Count * 8 : 0) + hdrMetaSize;
                if (isComp)
                {
                    int curOff = dataStart;
                    for (int i = 0; i < chunks.Count; i++)
                    {
                        WriteBE32(ms, curOff);
                        WriteBE32(ms, chunks[i].Length);
                        curOff += chunks[i].Length;
                    }
                }
                ms.WriteByte(img.IsTrueColor ? (byte)1 : (byte)0);
                if (!img.IsTrueColor) WriteBE16(ms, img.PaletteCount);
                WriteBE32(ms, img.Transparent);
                if (!img.IsTrueColor)
                {
                    for (int i = 0; i < 256; i++)
                    {
                        ms.WriteByte(img.PalR[i]);
                        ms.WriteByte(img.PalG[i]);
                        ms.WriteByte(img.PalB[i]);
                        ms.WriteByte(i == img.Transparent ? (byte)0x7F : img.PalA[i]);
                    }
                }
                for (int i = 0; i < chunks.Count; i++) ms.Write(chunks[i], 0, chunks[i].Length);
                return ms.ToArray();
            }
        }

        // ---- TGA ----
        public static GdImageData DecodeTga(byte[] data)
        {
            if (data == null || data.Length < 18) return null;
            int idLen = data[0];
            int cmapType = data[1];
            int imgType = data[2];
            int cmapStart = ReadLE16(data, 3);
            int cmapLen = ReadLE16(data, 5);
            int cmapDepth = data[7];
            int w = ReadLE16(data, 12);
            int h = ReadLE16(data, 14);
            int bpp = data[16];
            int desc = data[17];
            if (w <= 0 || h <= 0) return null;
            bool topDown = (desc & 0x20) != 0;
            bool isRle = (imgType == 9 || imgType == 10 || imgType == 11);
            int baseType = isRle ? (imgType - 8) : imgType;
            if (baseType != 1 && baseType != 2 && baseType != 3) return null;

            int pos = 18 + idLen;
            int[] cmap = null;
            if (cmapType == 1 && cmapLen > 0)
            {
                int cb = (cmapDepth + 7) / 8;
                if (pos + cmapLen * cb > data.Length) return null;
                cmap = new int[cmapStart + cmapLen];
                for (int i = 0; i < cmapLen; i++)
                {
                    int off = pos + i * cb;
                    int r = 0, g = 0, b = 0, ga = 0;
                    if (cb == 2)
                    {
                        int v = ReadLE16(data, off);
                        r = ((v >> 10) & 0x1F) * 255 / 31;
                        g = ((v >> 5) & 0x1F) * 255 / 31;
                        b = (v & 0x1F) * 255 / 31;
                    }
                    else if (cb >= 3)
                    {
                        b = data[off]; g = data[off + 1]; r = data[off + 2];
                        if (cb == 4) ga = 127 - ((data[off + 3] * 127 + 127) / 255);
                    }
                    cmap[cmapStart + i] = GdImageData.PackTrueColor(r, g, b, ga);
                }
                pos += cmapLen * cb;
            }

            GdImageData im = GdImageData.CreateTrueColor(w, h);
            if (im == null) return null;
            int pixBytes = (bpp + 7) / 8;
            int total = w * h;
            int pIdx = 0;
            while (pIdx < total && pos < data.Length)
            {
                int count = 1;
                bool rlePacket = false;
                if (isRle)
                {
                    byte hdr = data[pos++];
                    rlePacket = (hdr & 0x80) != 0;
                    count = (hdr & 0x7F) + 1;
                }
                for (int i = 0; i < count && pIdx < total; i++)
                {
                    if (!rlePacket || i == 0)
                    {
                        if (pos + pixBytes > data.Length) return null;
                    }
                    int curOff = pos;
                    int tc = 0;
                    if (baseType == 1 && cmap != null)
                    {
                        int ci = (pixBytes == 1) ? data[curOff] : ReadLE16(data, curOff);
                        tc = (ci >= 0 && ci < cmap.Length) ? cmap[ci] : 0;
                    }
                    else if (baseType == 3)
                    {
                        int gr = data[curOff];
                        tc = GdImageData.PackTrueColor(gr, gr, gr, 0);
                    }
                    else if (pixBytes == 2)
                    {
                        int v = ReadLE16(data, curOff);
                        tc = GdImageData.PackTrueColor(((v >> 10) & 0x1F) * 255 / 31, ((v >> 5) & 0x1F) * 255 / 31, (v & 0x1F) * 255 / 31, 0);
                    }
                    else if (pixBytes >= 3)
                    {
                        int b = data[curOff], g = data[curOff + 1], r = data[curOff + 2];
                        int ga = (pixBytes == 4) ? (127 - ((data[curOff + 3] * 127 + 127) / 255)) : 0;
                        tc = GdImageData.PackTrueColor(r, g, b, ga);
                    }
                    if (!rlePacket || i == count - 1) pos += pixBytes;
                    int x = pIdx % w;
                    int y = pIdx / w;
                    int dy = topDown ? y : (h - 1 - y);
                    im.Tpels[dy * w + x] = tc;
                    pIdx++;
                }
            }
            return im;
        }

        public static GdImageData DecodeAuto(byte[] data)
        {
            if (data == null || data.Length < 4) return null;
            try
            {
                if (data.Length >= 8 && data[0] == 137 && data[1] == 80 && data[2] == 78 && data[3] == 71)
                {
                    GdImageData p = DecodePng(data);
                    if (p != null || LastRequestedBytes > 0) return p;
                    return GdiPlusBridge.DecodeBytes(data);
                }
                if (data[0] == 'G' && data[1] == 'I' && data[2] == 'F') return DecodeGif(data);
                if (data[0] == 'B' && data[1] == 'M') return DecodeBmp(data);
                if (data[0] == 0xFF && data[1] == 0xD8) return GdiPlusBridge.DecodeBytes(data);
                if (data.Length >= 4 && data[0] == 'g' && data[1] == 'd' && data[2] == '2' && data[3] == 0) return DecodeGd2(data, false, 0, 0, 0, 0);
                if ((data[0] == 0xFF && (data[1] == 0xFE || data[1] == 0xFF))) return DecodeGd(data);
                if (data[0] == 0 && data[1] == 0) return DecodeWbmp(data);
                string head = Encoding.ASCII.GetString(data, 0, Math.Min(64, data.Length));
                if (head.IndexOf("#define", StringComparison.Ordinal) >= 0) return DecodeXbm(data);
                if (head.IndexOf("XPM", StringComparison.Ordinal) >= 0) return DecodeXpm(data);
                return GdiPlusBridge.DecodeBytes(data);
            }
            catch
            {
                return null;
            }
        }

        public static byte[] EncodeJpeg(GdImageData img, int quality)
        {
            byte[] jpg = GdiPlusBridge.EncodeJpeg(img, quality);
            if (jpg != null && img != null && jpg.Length >= 20 && jpg[0] == 0xFF && jpg[1] == 0xD8 && jpg[2] == 0xFF && jpg[3] == 0xE0)
            {
                if (jpg[6] == 'J' && jpg[7] == 'F' && jpg[8] == 'I' && jpg[9] == 'F' && jpg[10] == 0)
                {
                    int dx = Math.Max(1, Math.Min(65535, img.DpiX));
                    int dy = Math.Max(1, Math.Min(65535, img.DpiY));
                    jpg[13] = 1; // dots per inch
                    jpg[14] = (byte)((dx >> 8) & 0xFF);
                    jpg[15] = (byte)(dx & 0xFF);
                    jpg[16] = (byte)((dy >> 8) & 0xFF);
                    jpg[17] = (byte)(dy & 0xFF);
                }
            }
            return jpg;
        }
        public static GdImageData DecodeJpeg(byte[] data)
        {
            GdImageData im = GdiPlusBridge.DecodeBytes(data);
            if (im == null)
            {
                if (data != null && data.Length >= 2 && data[0] == 0xFF && data[1] == 0xD8 && LastRequestedBytes == 0)
                {
                    LastDecodeWarning = "JPEG_NO_IMAGE";
                }
                return null;
            }
            if (im != null && data != null && data.Length >= 20 && data[0] == 0xFF && data[1] == 0xD8)
            {
                int pos = 2;
                while (pos + 4 <= data.Length)
                {
                    if (data[pos] != 0xFF) break;
                    while (pos < data.Length && data[pos] == 0xFF) pos++;
                    if (pos >= data.Length) break;
                    byte marker = data[pos++];
                    if (marker == 0xD9 || marker == 0xDA) break;
                    if (marker == 0x00 || (marker >= 0xD0 && marker <= 0xD7)) continue;
                    if (pos + 2 > data.Length) break;
                    int segLen = ReadBE16(data, pos);
                    if (marker == 0xE0 && pos + 16 <= data.Length && data[pos + 2] == 'J' && data[pos + 3] == 'F' && data[pos + 4] == 'I' && data[pos + 5] == 'F' && data[pos + 6] == 0)
                    {
                        byte units = data[pos + 9];
                        int xd = ReadBE16(data, pos + 10);
                        int yd = ReadBE16(data, pos + 12);
                        if (units == 1 && xd > 0 && yd > 0) { im.DpiX = xd; im.DpiY = yd; }
                        else if (units == 2 && xd > 0 && yd > 0) { im.DpiX = (int)Math.Round(xd * 2.54); im.DpiY = (int)Math.Round(yd * 2.54); }
                        break;
                    }
                    pos += segLen;
                }
            }
            return im;
        }
        public static int[] TtfBoxOrText(GdImageData target, double size, double angle, int x, int y, int color, string fontFile, string text, bool draw, out string err)
        {
            return GdiPlusBridge.MeasureOrDrawTtf(target, size, angle, x, y, color, fontFile, text, draw, out err);
        }

        public static ImageSizeInfo DetectImageSize(byte[] data)
        {
            if (data == null || data.Length < 4) return null;
            if (data.Length >= 24 && data[0] == 137 && data[1] == 80 && data[2] == 78 && data[3] == 71)
            {
                ImageSizeInfo s = new ImageSizeInfo();
                s.Width = ReadBE32(data, 16); s.Height = ReadBE32(data, 20);
                s.ImageType = 3; s.Bits = data[24]; s.Channels = 3; s.Mime = "image/png";
                return (s.Width > 0 && s.Height > 0) ? s : null;
            }
            if (data.Length >= 10 && data[0] == 'G' && data[1] == 'I' && data[2] == 'F')
            {
                ImageSizeInfo s = new ImageSizeInfo();
                s.Width = ReadLE16(data, 6); s.Height = ReadLE16(data, 8);
                s.ImageType = 1; s.Bits = ((data[10] & 0x07) + 1); s.Channels = 3; s.Mime = "image/gif";
                return (s.Width > 0 && s.Height > 0) ? s : null;
            }
            if (data.Length >= 26 && data[0] == 'B' && data[1] == 'M')
            {
                ImageSizeInfo s = new ImageSizeInfo();
                s.Width = ReadLE32(data, 18); s.Height = Math.Abs(ReadLE32(data, 22));
                s.ImageType = 6; s.Bits = ReadLE16(data, 28); s.Channels = 3; s.Mime = "image/bmp";
                return (s.Width > 0 && s.Height > 0) ? s : null;
            }
            if (data[0] == 0xFF && data[1] == 0xD8)
            {
                int pos = 2;
                while (pos + 4 <= data.Length)
                {
                    if (data[pos] != 0xFF) break;
                    while (pos < data.Length && data[pos] == 0xFF) pos++;
                    if (pos >= data.Length) break;
                    byte marker = data[pos++];
                    if (marker == 0xD9 || marker == 0xDA) break;
                    if (marker == 0x00 || (marker >= 0xD0 && marker <= 0xD7)) continue;
                    if (pos + 2 > data.Length) break;
                    int segLen = ReadBE16(data, pos);
                    if ((marker >= 0xC0 && marker <= 0xC3) || (marker >= 0xC5 && marker <= 0xC7) || (marker >= 0xC9 && marker <= 0xCB) || (marker >= 0xCD && marker <= 0xCF))
                    {
                        if (pos + 7 <= data.Length)
                        {
                            ImageSizeInfo s = new ImageSizeInfo();
                            s.Bits = data[pos + 2];
                            s.Height = ReadBE16(data, pos + 3);
                            s.Width = ReadBE16(data, pos + 5);
                            s.Channels = (pos + 7 < data.Length) ? data[pos + 7] : 3;
                            s.ImageType = 2; s.Mime = "image/jpeg";
                            return s;
                        }
                    }
                    pos += segLen;
                }
            }
            if (data.Length >= 4 && data[0] == 0 && data[1] == 0)
            {
                GdImageData wbmp = DecodeWbmp(data);
                if (wbmp != null)
                {
                    ImageSizeInfo s = new ImageSizeInfo();
                    s.Width = wbmp.Width; s.Height = wbmp.Height;
                    s.ImageType = 15; s.Bits = 1; s.Channels = 1; s.Mime = "image/vnd.wap.wbmp";
                    return s;
                }
            }
            GdImageData dec = DecodeAuto(data);
            if (dec != null)
            {
                ImageSizeInfo s = new ImageSizeInfo();
                s.Width = dec.Width; s.Height = dec.Height;
                s.ImageType = 16; s.Bits = 1; s.Channels = 1; s.Mime = "image/xbm";
                return s;
            }
            return null;
        }
    }
}
'@

if (-not ('AllPhp.GdCore.GdImageData' -as [type])) {
    Import-AllPhpCachedTypeBlock 'gd' $script:ALLPhpGdCsCode
}
