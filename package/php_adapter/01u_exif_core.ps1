# Phase 3 Batch 3-23: ext/exif runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpExifCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace AllPhp.ExifCore
{
    public sealed class ExifDiag
    {
        public int Level;
        public string Message;
    }

    public sealed class ExifEntry
    {
        public string Key;
        public string Kind; // "int", "float", "bytes", "array"
        public long IntVal;
        public double FloatVal;
        public byte[] BytesVal;
        public List<ExifEntry> ArrayItems;
    }

    public sealed class ExifSection
    {
        public string Name;
        public List<ExifEntry> Entries = new List<ExifEntry>();
    }

    public sealed class ExifWinXpRaw
    {
        public string Name;
        public byte[] RawBytes;
    }

    public sealed class ExifResult
    {
        public bool Ok;
        public bool OomTriggered;
        public long OomBytes;
        public string Caller;
        public List<ExifDiag> Diagnostics = new List<ExifDiag>();
        public List<ExifSection> Sections = new List<ExifSection>();
        public string SectionsFoundStr;
        public int FileType;
        public string MimeType;
        public bool HasByteOrder;
        public bool ByteOrderMotorola;
        public bool HasUserComment;
        public byte[] UserCommentRaw;
        public string UserCommentEncType;
        public List<ExifWinXpRaw> WinXpRawList = new List<ExifWinXpRaw>();
        public bool HasThumbnail;
        public byte[] ThumbnailBytes;
        public int ThumbWidth;
        public int ThumbHeight;
        public int ThumbType;
        public string ThumbMimeType;
    }

    public static class ExifOps
    {
        public const int IMAGETYPE_GIF = 1;
        public const int IMAGETYPE_JPEG = 2;
        public const int IMAGETYPE_PNG = 3;
        public const int IMAGETYPE_SWF = 4;
        public const int IMAGETYPE_PSD = 5;
        public const int IMAGETYPE_BMP = 6;
        public const int IMAGETYPE_TIFF_II = 7;
        public const int IMAGETYPE_TIFF_MM = 8;
        public const int IMAGETYPE_JPC = 9;
        public const int IMAGETYPE_JP2 = 10;
        public const int IMAGETYPE_JPX = 11;
        public const int IMAGETYPE_JB2 = 12;
        public const int IMAGETYPE_SWC = 13;
        public const int IMAGETYPE_IFF = 14;
        public const int IMAGETYPE_WBMP = 15;
        public const int IMAGETYPE_XBM = 16;
        public const int IMAGETYPE_ICO = 17;
        public const int IMAGETYPE_WEBP = 18;
        public const int IMAGETYPE_AVIF = 19;
        public const int IMAGETYPE_HEIF = 20;

        private const int MAX_IFD_NESTING_LEVEL = 10;
        private const int MAX_DIAG_COUNT = 20;

        private static readonly int[] FmtByteSize = new int[] {
            0, // 0 unused
            1, // 1 BYTE
            1, // 2 STRING
            2, // 3 USHORT
            4, // 4 ULONG
            8, // 5 URATIONAL
            1, // 6 SBYTE
            1, // 7 UNDEFINED
            2, // 8 SSHORT
            4, // 9 SLONG
            8, // 10 SRATIONAL
            4, // 11 SINGLE
            8  // 12 DOUBLE
        };

        private static readonly Dictionary<int, string> _ifdTags = BuildIfdTags();
        private static readonly Dictionary<int, string> _gpsTags = BuildGpsTags();
        private static readonly Dictionary<int, string> _interopTags = BuildInteropTags();

        private static Dictionary<int, string> BuildIfdTags()
        {
            Dictionary<int, string> t = new Dictionary<int, string>();
            t[0x000B] = "ACDComment";
            t[0x00FE] = "NewSubFile";
            t[0x00FF] = "SubFile";
            t[0x0100] = "ImageWidth";
            t[0x0101] = "ImageLength";
            t[0x0102] = "BitsPerSample";
            t[0x0103] = "Compression";
            t[0x0106] = "PhotometricInterpretation";
            t[0x010A] = "FillOrder";
            t[0x010D] = "DocumentName";
            t[0x010E] = "ImageDescription";
            t[0x010F] = "Make";
            t[0x0110] = "Model";
            t[0x0111] = "StripOffsets";
            t[0x0112] = "Orientation";
            t[0x0115] = "SamplesPerPixel";
            t[0x0116] = "RowsPerStrip";
            t[0x0117] = "StripByteCounts";
            t[0x0118] = "MinSampleValue";
            t[0x0119] = "MaxSampleValue";
            t[0x011A] = "XResolution";
            t[0x011B] = "YResolution";
            t[0x011C] = "PlanarConfiguration";
            t[0x011D] = "PageName";
            t[0x011E] = "XPosition";
            t[0x011F] = "YPosition";
            t[0x0120] = "FreeOffsets";
            t[0x0121] = "FreeByteCounts";
            t[0x0122] = "GrayResponseUnit";
            t[0x0123] = "GrayResponseCurve";
            t[0x0124] = "T4Options";
            t[0x0125] = "T6Options";
            t[0x0128] = "ResolutionUnit";
            t[0x0129] = "PageNumber";
            t[0x012D] = "TransferFunction";
            t[0x0131] = "Software";
            t[0x0132] = "DateTime";
            t[0x013B] = "Artist";
            t[0x013C] = "HostComputer";
            t[0x013D] = "Predictor";
            t[0x013E] = "WhitePoint";
            t[0x013F] = "PrimaryChromaticities";
            t[0x0140] = "ColorMap";
            t[0x0141] = "HalftoneHints";
            t[0x0142] = "TileWidth";
            t[0x0143] = "TileLength";
            t[0x0144] = "TileOffsets";
            t[0x0145] = "TileByteCounts";
            t[0x014A] = "SubIFD";
            t[0x014C] = "InkSet";
            t[0x014D] = "InkNames";
            t[0x014E] = "NumberOfInks";
            t[0x0150] = "DotRange";
            t[0x0151] = "TargetPrinter";
            t[0x0152] = "ExtraSample";
            t[0x0153] = "SampleFormat";
            t[0x0154] = "SMinSampleValue";
            t[0x0155] = "SMaxSampleValue";
            t[0x0156] = "TransferRange";
            t[0x0157] = "ClipPath";
            t[0x0158] = "XClipPathUnits";
            t[0x0159] = "YClipPathUnits";
            t[0x015A] = "Indexed";
            t[0x015B] = "JPEGTables";
            t[0x015F] = "OPIProxy";
            t[0x0200] = "JPEGProc";
            t[0x0201] = "JPEGInterchangeFormat";
            t[0x0202] = "JPEGInterchangeFormatLength";
            t[0x0203] = "JPEGRestartInterval";
            t[0x0205] = "JPEGLosslessPredictors";
            t[0x0206] = "JPEGPointTransforms";
            t[0x0207] = "JPEGQTables";
            t[0x0208] = "JPEGDCTables";
            t[0x0209] = "JPEGACTables";
            t[0x0211] = "YCbCrCoefficients";
            t[0x0212] = "YCbCrSubSampling";
            t[0x0213] = "YCbCrPositioning";
            t[0x0214] = "ReferenceBlackWhite";
            t[0x02BC] = "ExtensibleMetadataPlatform";
            t[0x0301] = "Gamma";
            t[0x0302] = "ICCProfileDescriptor";
            t[0x0303] = "SRGBRenderingIntent";
            t[0x0320] = "ImageTitle";
            t[0x5001] = "ResolutionXUnit";
            t[0x5002] = "ResolutionYUnit";
            t[0x5003] = "ResolutionXLengthUnit";
            t[0x5004] = "ResolutionYLengthUnit";
            t[0x5005] = "PrintFlags";
            t[0x5006] = "PrintFlagsVersion";
            t[0x5007] = "PrintFlagsCrop";
            t[0x5008] = "PrintFlagsBleedWidth";
            t[0x5009] = "PrintFlagsBleedWidthScale";
            t[0x500A] = "HalftoneLPI";
            t[0x500B] = "HalftoneLPIUnit";
            t[0x500C] = "HalftoneDegree";
            t[0x500D] = "HalftoneShape";
            t[0x500E] = "HalftoneMisc";
            t[0x500F] = "HalftoneScreen";
            t[0x5010] = "JPEGQuality";
            t[0x5011] = "GridSize";
            t[0x5012] = "ThumbnailFormat";
            t[0x5013] = "ThumbnailWidth";
            t[0x5014] = "ThumbnailHeight";
            t[0x5015] = "ThumbnailColorDepth";
            t[0x5016] = "ThumbnailPlanes";
            t[0x5017] = "ThumbnailRawBytes";
            t[0x5018] = "ThumbnailSize";
            t[0x5019] = "ThumbnailCompressedSize";
            t[0x501A] = "ColorTransferFunction";
            t[0x501B] = "ThumbnailData";
            t[0x5020] = "ThumbnailImageWidth";
            t[0x5021] = "ThumbnailImageHeight";
            t[0x5022] = "ThumbnailBitsPerSample";
            t[0x5023] = "ThumbnailCompression";
            t[0x5024] = "ThumbnailPhotometricInterp";
            t[0x5025] = "ThumbnailImageDescription";
            t[0x5026] = "ThumbnailEquipMake";
            t[0x5027] = "ThumbnailEquipModel";
            t[0x5028] = "ThumbnailStripOffsets";
            t[0x5029] = "ThumbnailOrientation";
            t[0x502A] = "ThumbnailSamplesPerPixel";
            t[0x502B] = "ThumbnailRowsPerStrip";
            t[0x502C] = "ThumbnailStripBytesCount";
            t[0x502D] = "ThumbnailResolutionX";
            t[0x502E] = "ThumbnailResolutionY";
            t[0x502F] = "ThumbnailPlanarConfig";
            t[0x5030] = "ThumbnailResolutionUnit";
            t[0x5031] = "ThumbnailTransferFunction";
            t[0x5032] = "ThumbnailSoftwareUsed";
            t[0x5033] = "ThumbnailDateTime";
            t[0x5034] = "ThumbnailArtist";
            t[0x5035] = "ThumbnailWhitePoint";
            t[0x5036] = "ThumbnailPrimaryChromaticities";
            t[0x5037] = "ThumbnailYCbCrCoefficients";
            t[0x5038] = "ThumbnailYCbCrSubsampling";
            t[0x5039] = "ThumbnailYCbCrPositioning";
            t[0x503A] = "ThumbnailRefBlackWhite";
            t[0x503B] = "ThumbnailCopyRight";
            t[0x5090] = "LuminanceTable";
            t[0x5091] = "ChrominanceTable";
            t[0x5100] = "FrameDelay";
            t[0x5101] = "LoopCount";
            t[0x5110] = "PixelUnit";
            t[0x5111] = "PixelPerUnitX";
            t[0x5112] = "PixelPerUnitY";
            t[0x5113] = "PaletteHistogram";
            t[0x800D] = "ImageID";
            t[0x80A3] = "WangTag1";
            t[0x80A4] = "WangAnnotation";
            t[0x80A5] = "WangTag3";
            t[0x80A6] = "WangTag4";
            t[0x80E3] = "Matteing";
            t[0x80E4] = "DataType";
            t[0x80E5] = "ImageDepth";
            t[0x80E6] = "TileDepth";
            t[0x827D] = "Model2";
            t[0x828D] = "CFARepeatPatternDim";
            t[0x828E] = "CFAPattern";
            t[0x828F] = "BatteryLevel";
            t[0x8298] = "Copyright";
            t[0x829A] = "ExposureTime";
            t[0x829D] = "FNumber";
            t[0x82A5] = "MDFileTag";
            t[0x82A6] = "MDScalePixel";
            t[0x82A7] = "MDColorTable";
            t[0x82A8] = "MDLabName";
            t[0x82A9] = "MDSampleInfo";
            t[0x82AA] = "MDPrepDate";
            t[0x82AB] = "MDPrepTime";
            t[0x82AC] = "MDFileUnits";
            t[0x830E] = "ModelPixelScaleTag";
            t[0x83BB] = "IPTC/NAA";
            t[0x847E] = "IntergraphPacketData";
            t[0x847F] = "IntergraphFlagRegisters";
            t[0x8480] = "IntergraphMatrixTag";
            t[0x8482] = "ModelTiepointTag";
            t[0x84E0] = "Site";
            t[0x84E1] = "ColorSequence";
            t[0x84E2] = "IT8Header";
            t[0x84E3] = "RasterPadding";
            t[0x84E4] = "BitsPerRunLength";
            t[0x84E5] = "BitsPerExtendedRunLength";
            t[0x84E6] = "ColorTable";
            t[0x84E7] = "ImageColorIndicator";
            t[0x84E8] = "BackgroundColorIndicator";
            t[0x84E9] = "ImageColorValue";
            t[0x84EA] = "BackgroundColorValue";
            t[0x84EB] = "PixelIntensityRange";
            t[0x84EC] = "TransparencyIndicator";
            t[0x84ED] = "ColorCharacterization";
            t[0x85B8] = "FrameCount";
            t[0x85D8] = "ModelTransformationTag";
            t[0x8602] = "FaxRecvParams";
            t[0x8603] = "FaxSubAddress";
            t[0x8604] = "FaxRecvTime";
            t[0x8606] = "LeafData";
            t[0x8769] = "Exif_IFD_Pointer";
            t[0x8773] = "InterColorProfile";
            t[0x87B0] = "GeoKeyDirectoryTag";
            t[0x87B1] = "GeoDoubleParamsTag";
            t[0x87B2] = "GeoAsciiParamsTag";
            t[0x8822] = "ExposureProgram";
            t[0x8824] = "SpectralSensitivity";
            t[0x8825] = "GPS_IFD_Pointer";
            t[0x8827] = "ISOSpeedRatings";
            t[0x8828] = "OECF";
            t[0x8829] = "Interlace";
            t[0x882A] = "TimeZoneOffset";
            t[0x882B] = "SelfTimerMode";
            t[0x885C] = "FaxRecvParams";
            t[0x885D] = "FaxSubAddress";
            t[0x885E] = "FaxRecvTime";
            t[0x9000] = "ExifVersion";
            t[0x9003] = "DateTimeOriginal";
            t[0x9004] = "DateTimeDigitized";
            t[0x9010] = "OffsetTime";
            t[0x9011] = "OffsetTimeOriginal";
            t[0x9012] = "OffsetTimeDigitized";
            t[0x9101] = "ComponentsConfiguration";
            t[0x9102] = "CompressedBitsPerPixel";
            t[0x9201] = "ShutterSpeedValue";
            t[0x9202] = "ApertureValue";
            t[0x9203] = "BrightnessValue";
            t[0x9204] = "ExposureBiasValue";
            t[0x9205] = "MaxApertureValue";
            t[0x9206] = "SubjectDistance";
            t[0x9207] = "MeteringMode";
            t[0x9208] = "LightSource";
            t[0x9209] = "Flash";
            t[0x920A] = "FocalLength";
            t[0x920B] = "FlashEnergy";
            t[0x920C] = "SpatialFrequencyResponse";
            t[0x920D] = "Noise";
            t[0x920E] = "FocalPlaneXResolution";
            t[0x920F] = "FocalPlaneYResolution";
            t[0x9210] = "FocalPlaneResolutionUnit";
            t[0x9211] = "ImageNumber";
            t[0x9212] = "SecurityClassification";
            t[0x9213] = "ImageHistory";
            t[0x9214] = "SubjectLocation";
            t[0x9215] = "ExposureIndex";
            t[0x9216] = "TIFF/EPStandardID";
            t[0x9217] = "SensingMethod";
            t[0x923F] = "StoNits";
            t[0x927C] = "MakerNote";
            t[0x9286] = "UserComment";
            t[0x9290] = "SubSecTime";
            t[0x9291] = "SubSecTimeOriginal";
            t[0x9292] = "SubSecTimeDigitized";
            t[0x935C] = "ImageSourceData";
            t[0x9C9B] = "Title";
            t[0x9C9C] = "Comments";
            t[0x9C9D] = "Author";
            t[0x9C9E] = "Keywords";
            t[0x9C9F] = "Subject";
            t[0xA000] = "FlashPixVersion";
            t[0xA001] = "ColorSpace";
            t[0xA002] = "ExifImageWidth";
            t[0xA003] = "ExifImageLength";
            t[0xA004] = "RelatedSoundFile";
            t[0xA005] = "InteroperabilityOffset";
            t[0xA20B] = "FlashEnergy";
            t[0xA20C] = "SpatialFrequencyResponse";
            t[0xA20E] = "FocalPlaneXResolution";
            t[0xA20F] = "FocalPlaneYResolution";
            t[0xA210] = "FocalPlaneResolutionUnit";
            t[0xA214] = "SubjectLocation";
            t[0xA215] = "ExposureIndex";
            t[0xA217] = "SensingMethod";
            t[0xA300] = "FileSource";
            t[0xA301] = "SceneType";
            t[0xA302] = "CFAPattern";
            t[0xA401] = "CustomRendered";
            t[0xA402] = "ExposureMode";
            t[0xA403] = "WhiteBalance";
            t[0xA404] = "DigitalZoomRatio";
            t[0xA405] = "FocalLengthIn35mmFilm";
            t[0xA406] = "SceneCaptureType";
            t[0xA407] = "GainControl";
            t[0xA408] = "Contrast";
            t[0xA409] = "Saturation";
            t[0xA40A] = "Sharpness";
            t[0xA40B] = "DeviceSettingDescription";
            t[0xA40C] = "SubjectDistanceRange";
            t[0xA420] = "ImageUniqueID";
            t[0xA500] = "Gamma";
            t[0xBC01] = "PixelFormat";
            t[0xBC02] = "Transformation";
            t[0xBC03] = "Uncompressed";
            t[0xBC04] = "ImageType";
            t[0xBC80] = "ImageWidth";
            t[0xBC81] = "ImageHeight";
            t[0xBC82] = "WidthResolution";
            t[0xBC83] = "HeightResolution";
            t[0xBCC0] = "ImageOffset";
            t[0xBCC1] = "ImageByteCount";
            t[0xBCC2] = "AlphaOffset";
            t[0xBCC3] = "AlphaByteCount";
            t[0xBCC4] = "ImageDataDiscard";
            t[0xBCC5] = "AlphaDataDiscard";
            t[0xC4A5] = "PrintImageMatching";
            t[0xC612] = "DNGVersion";
            t[0xC613] = "DNGBackwardVersion";
            t[0xC614] = "UniqueCameraModel";
            t[0xC615] = "LocalizedCameraModel";
            t[0xC616] = "CFAPlaneColor";
            t[0xC617] = "CFALayout";
            t[0xC618] = "LinearizationTable";
            t[0xC619] = "BlackLevelRepeatDim";
            t[0xC61A] = "BlackLevel";
            t[0xC61D] = "WhiteLevel";
            t[0xC61E] = "DefaultScale";
            t[0xC61F] = "DefaultCropOrigin";
            t[0xC620] = "DefaultCropSize";
            t[0xC621] = "ColorMatrix1";
            t[0xC622] = "ColorMatrix2";
            t[0xC623] = "CameraCalibration1";
            t[0xC624] = "CameraCalibration2";
            t[0xC625] = "ReductionMatrix1";
            t[0xC626] = "ReductionMatrix2";
            t[0xC627] = "AnalogBalance";
            t[0xC628] = "AsShotNeutral";
            t[0xC629] = "AsShotWhiteXY";
            t[0xC62A] = "BaselineExposure";
            t[0xC62B] = "BaselineNoise";
            t[0xC62C] = "BaselineSharpness";
            t[0xC62D] = "BayerGreenSplit";
            t[0xC62E] = "LinearResponseLimit";
            t[0xC62F] = "CameraSerialNumber";
            t[0xC630] = "LensInfo";
            t[0xC631] = "ChromaBlurRadius";
            t[0xC632] = "AntiAliasStrength";
            t[0xC633] = "ShadowScale";
            t[0xC634] = "DNGPrivateData";
            t[0xC635] = "MakerNoteSafety";
            t[0xEA1C] = "Padding";
            return t;
        }

        private static Dictionary<int, string> BuildGpsTags()
        {
            Dictionary<int, string> t = new Dictionary<int, string>();
            t[0x0000] = "GPSVersion";
            t[0x0001] = "GPSLatitudeRef";
            t[0x0002] = "GPSLatitude";
            t[0x0003] = "GPSLongitudeRef";
            t[0x0004] = "GPSLongitude";
            t[0x0005] = "GPSAltitudeRef";
            t[0x0006] = "GPSAltitude";
            t[0x0007] = "GPSTimeStamp";
            t[0x0008] = "GPSSatellites";
            t[0x0009] = "GPSStatus";
            t[0x000A] = "GPSMeasureMode";
            t[0x000B] = "GPSDOP";
            t[0x000C] = "GPSSpeedRef";
            t[0x000D] = "GPSSpeed";
            t[0x000E] = "GPSTrackRef";
            t[0x000F] = "GPSTrack";
            t[0x0010] = "GPSImgDirectionRef";
            t[0x0011] = "GPSImgDirection";
            t[0x0012] = "GPSMapDatum";
            t[0x0013] = "GPSDestLatitudeRef";
            t[0x0014] = "GPSDestLatitude";
            t[0x0015] = "GPSDestLongitudeRef";
            t[0x0016] = "GPSDestLongitude";
            t[0x0017] = "GPSDestBearingRef";
            t[0x0018] = "GPSDestBearing";
            t[0x0019] = "GPSDestDistanceRef";
            t[0x001A] = "GPSDestDistance";
            t[0x001B] = "GPSProcessingMode";
            t[0x001C] = "GPSAreaInformation";
            t[0x001D] = "GPSDateStamp";
            t[0x001E] = "GPSDifferential";
            t[0x001F] = "GPSHPositioningError";
            return t;
        }

        private static Dictionary<int, string> BuildInteropTags()
        {
            Dictionary<int, string> t = new Dictionary<int, string>();
            t[0x0001] = "InterOperabilityIndex";
            t[0x0002] = "InterOperabilityVersion";
            t[0x1000] = "RelatedFileFormat";
            t[0x1001] = "RelatedImageWidth";
            t[0x1002] = "RelatedImageHeight";
            return t;
        }

        private static Dictionary<int, string> BuildSonyTags()
        {
            Dictionary<int, string> t = new Dictionary<int, string>();
            t[0x2001] = "PreviewImage";
            t[0xB000] = "FileFormat";
            t[0xB001] = "SonyModelID";
            t[0xB020] = "ColorReproduction";
            t[0xB021] = "ColorTemperature";
            t[0xB022] = "ColorCompensationFilter";
            t[0xB023] = "SceneMode";
            t[0xB024] = "ZoneMatching";
            t[0xB025] = "DynamicRangeOptimizer";
            t[0xB026] = "ImageStabilization";
            t[0xB027] = "LensID";
            t[0xB028] = "MinoltaMakerNote";
            t[0xB029] = "ColorMode";
            t[0xB02B] = "FullImageSize";
            t[0xB02C] = "PreviewImageSize";
            t[0xB040] = "Macro";
            t[0xB041] = "ExposureMode";
            t[0xB042] = "FocusMode";
            t[0xB043] = "AFMode";
            t[0xB044] = "AFIlluminator";
            t[0xB047] = "JPEGQuality";
            t[0xB048] = "FlashLevel";
            t[0xB049] = "ReleaseMode";
            t[0xB04A] = "SequenceNumber";
            t[0xB04B] = "AntiBlur";
            t[0xB04E] = "LongExposureNoiseReduction";
            t[0xB04F] = "DynamicRangeOptimizer";
            t[0xB052] = "IntelligentAuto";
            t[0xB054] = "WhiteBalance2";
            t[0xB02E] = "Panorama";
            t[0x1003] = "Panorama";
            return t;
        }
        private static readonly Dictionary<int, string> _sonyTags = BuildSonyTags();

        public static string GetTagName(int index)
        {
            string name;
            if (_ifdTags.TryGetValue(index, out name)) return name;
            return null;
        }

        private static string LookupTagName(int tag, int sectionKind)
        {
            // sectionKind: 0=normal/IFD0/EXIF/THUMBNAIL, 1=GPS, 2=INTEROP, 3=SONY_MN
            string s;
            if (sectionKind == 1)
            {
                if (_gpsTags.TryGetValue(tag, out s)) return s;
            }
            else if (sectionKind == 2)
            {
                if (_interopTags.TryGetValue(tag, out s)) return s;
            }
            else if (sectionKind == 3)
            {
                if (_sonyTags.TryGetValue(tag, out s)) return s;
            }
            else
            {
                if (_ifdTags.TryGetValue(tag, out s)) return s;
            }
            return "UndefinedTag:0x" + tag.ToString("X4", CultureInfo.InvariantCulture);
        }

        private static bool MatchPrefix(byte[] d, int off, string ascii)
        {
            if (d == null || off < 0 || off + ascii.Length > d.Length) return false;
            for (int i = 0; i < ascii.Length; i++)
            {
                if (d[off + i] != (byte)ascii[i]) return false;
            }
            return true;
        }

        public static int DetectImageType(byte[] data)
        {
            if (data == null || data.Length < 3) return 0;
            int n = data.Length;
            if (n >= 6 && (MatchPrefix(data, 0, "GIF87a") || MatchPrefix(data, 0, "GIF89a"))) return IMAGETYPE_GIF;
            if (n >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) return IMAGETYPE_JPEG;
            if (n >= 8 && data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4E && data[3] == 0x47 &&
                data[4] == 0x0D && data[5] == 0x0A && data[6] == 0x1A && data[7] == 0x0A) return IMAGETYPE_PNG;
            if (n >= 3 && MatchPrefix(data, 0, "FWS")) return IMAGETYPE_SWF;
            if (n >= 3 && MatchPrefix(data, 0, "CWS")) return IMAGETYPE_SWC;
            if (n >= 4 && MatchPrefix(data, 0, "8BPS")) return IMAGETYPE_PSD;
            if (n >= 2 && data[0] == 0x42 && data[1] == 0x4D) return IMAGETYPE_BMP;
            if (n >= 4 && data[0] == 0x49 && data[1] == 0x49 && data[2] == 0x2A && data[3] == 0x00) return IMAGETYPE_TIFF_II;
            if (n >= 4 && data[0] == 0x4D && data[1] == 0x4D && data[2] == 0x00 && data[3] == 0x2A) return IMAGETYPE_TIFF_MM;
            if (n >= 4 && data[0] == 0xFF && data[1] == 0x4F && data[2] == 0xFF && data[3] == 0x51) return IMAGETYPE_JPC;
            if (n >= 12 && data[0] == 0x00 && data[1] == 0x00 && data[2] == 0x00 && data[3] == 0x0C &&
                data[4] == 0x6A && data[5] == 0x50 && data[6] == 0x20 && data[7] == 0x20) return IMAGETYPE_JP2;
            if (n >= 12 && MatchPrefix(data, 0, "RIFF") && MatchPrefix(data, 8, "WEBP")) return IMAGETYPE_WEBP;
            if (n >= 12 && MatchPrefix(data, 0, "FORM") && (MatchPrefix(data, 8, "ILBM") || MatchPrefix(data, 8, "PBM "))) return IMAGETYPE_IFF;
            if (n >= 12 && MatchPrefix(data, 4, "ftyp"))
            {
                if (MatchPrefix(data, 8, "avif") || MatchPrefix(data, 8, "avis")) return IMAGETYPE_AVIF;
                if (MatchPrefix(data, 8, "heic") || MatchPrefix(data, 8, "heix") ||
                    MatchPrefix(data, 8, "hevc") || MatchPrefix(data, 8, "hevx") ||
                    MatchPrefix(data, 8, "mif1") || MatchPrefix(data, 8, "msf1"))
                {
                    int boxLen = (int)ReadU32BE(data, 0);
                    int scanEnd = Math.Min(n, (boxLen >= 16 && boxLen <= 4096) ? boxLen : n);
                    for (int p = 16; p + 4 <= scanEnd; p += 4)
                    {
                        if (MatchPrefix(data, p, "avif") || MatchPrefix(data, p, "avis"))
                        {
                            if (MatchPrefix(data, 8, "mif1") || MatchPrefix(data, 8, "msf1")) return IMAGETYPE_AVIF;
                        }
                    }
                    return IMAGETYPE_HEIF;
                }
            }
            if (n >= 4 && data[0] == 0x00 && data[1] == 0x00 && data[2] == 0x01 && data[3] == 0x00) return IMAGETYPE_ICO;
            if (n >= 7 && MatchPrefix(data, 0, "#define")) return IMAGETYPE_XBM;
            return 0;
        }

        public static string GetMimeType(int imageType)
        {
            switch (imageType)
            {
                case IMAGETYPE_GIF: return "image/gif";
                case IMAGETYPE_JPEG: return "image/jpeg";
                case IMAGETYPE_PNG: return "image/png";
                case IMAGETYPE_SWF:
                case IMAGETYPE_SWC: return "application/x-shockwave-flash";
                case IMAGETYPE_PSD: return "image/psd";
                case IMAGETYPE_BMP: return "image/bmp";
                case IMAGETYPE_TIFF_II:
                case IMAGETYPE_TIFF_MM: return "image/tiff";
                case IMAGETYPE_JPC: return "application/octet-stream";
                case IMAGETYPE_JP2: return "image/jp2";
                case IMAGETYPE_JPX: return "image/jpx";
                case IMAGETYPE_JB2: return "application/octet-stream";
                case IMAGETYPE_IFF: return "image/iff";
                case IMAGETYPE_WBMP: return "image/vnd.wap.wbmp";
                case IMAGETYPE_XBM: return "image/xbm";
                case IMAGETYPE_ICO: return "image/vnd.microsoft.icon";
                case IMAGETYPE_WEBP: return "image/webp";
                case IMAGETYPE_AVIF: return "image/avif";
                case IMAGETYPE_HEIF: return "image/heif";
                default: return "";
            }
        }

        private static ushort ReadU16(byte[] b, int off, bool mot)
        {
            if (mot) return (ushort)((b[off] << 8) | b[off + 1]);
            return (ushort)(b[off] | (b[off + 1] << 8));
        }

        private static short ReadI16(byte[] b, int off, bool mot)
        {
            return (short)ReadU16(b, off, mot);
        }

        private static uint ReadU32BE(byte[] b, int off)
        {
            return ((uint)b[off] << 24) | ((uint)b[off + 1] << 16) | ((uint)b[off + 2] << 8) | (uint)b[off + 3];
        }

        private static uint ReadU32(byte[] b, int off, bool mot)
        {
            if (mot) return ((uint)b[off] << 24) | ((uint)b[off + 1] << 16) | ((uint)b[off + 2] << 8) | (uint)b[off + 3];
            return (uint)b[off] | ((uint)b[off + 1] << 8) | ((uint)b[off + 2] << 16) | ((uint)b[off + 3] << 24);
        }

        private static int ReadI32(byte[] b, int off, bool mot)
        {
            return (int)ReadU32(b, off, mot);
        }

        private static ulong ReadU64BE(byte[] b, int off)
        {
            return ((ulong)ReadU32BE(b, off) << 32) | (ulong)ReadU32BE(b, off + 4);
        }

        private static ulong ReadVarUintBE(byte[] b, int off, int sz)
        {
            ulong v = 0;
            for (int i = 0; i < sz; i++)
            {
                v = (v << 8) | b[off + i];
            }
            return v;
        }

        private static float ReadFloat(byte[] b, int off, bool mot)
        {
            byte[] tmp = new byte[4];
            if (mot == BitConverter.IsLittleEndian)
            {
                tmp[0] = b[off + 3]; tmp[1] = b[off + 2]; tmp[2] = b[off + 1]; tmp[3] = b[off];
            }
            else
            {
                tmp[0] = b[off]; tmp[1] = b[off + 1]; tmp[2] = b[off + 2]; tmp[3] = b[off + 3];
            }
            return BitConverter.ToSingle(tmp, 0);
        }

        private static double ReadDouble(byte[] b, int off, bool mot)
        {
            byte[] tmp = new byte[8];
            if (mot == BitConverter.IsLittleEndian)
            {
                for (int i = 0; i < 8; i++) tmp[i] = b[off + 7 - i];
            }
            else
            {
                for (int i = 0; i < 8; i++) tmp[i] = b[off + i];
            }
            return BitConverter.ToDouble(tmp, 0);
        }

        private sealed class ParseCtx
        {
            public ExifResult Res;
            public byte[] FileData;
            public string FileName = "";
            public string Caller;
            public long MemoryLimitBytes;
            public long EstMemBytes;
            public int DiagCount;
            public bool DiagSuppressed;
            public bool FatalError;
            public bool HasIfd0Section;
            public bool HasAnyTag;
            public bool ReadThumbnail;
            public bool ThumbnailOnly;
            public bool AllowExifInJpeg;
            public bool CorruptExifInJpeg;
            public int ExifTiffBaseInFile = -1;
            public HashSet<string> SeenSections = new HashSet<string>(StringComparer.Ordinal);

            public int Width;
            public int Height;
            public int IsColor;
            public string ApertureFNumber;
            public string CopyrightFull;
            public string CopyrightPhotog;
            public string CopyrightEditor;
            public bool HasCopyright;
            public string MakeStr = "";

            public long ThumbOffset = -1;
            public long ThumbLength = -1;
            public int ThumbFromTiffStripOff = -1;
            public int ThumbFromTiffStripLen = -1;
            public bool ThumbIsTiff;

            public Dictionary<string, ExifSection> SectionMap = new Dictionary<string, ExifSection>(StringComparer.Ordinal);
            public HashSet<int> VisitedIfdOffsets = new HashSet<int>();
            public int JpegSectionCount;

            public ExifSection GetOrCreateSection(string name)
            {
                ExifSection s;
                if (!SectionMap.TryGetValue(name, out s))
                {
                    s = new ExifSection();
                    s.Name = name;
                    SectionMap[name] = s;
                }
                return s;
            }

            public void AddDiag(int level, string msg)
            {
                if (DiagSuppressed) return;
                string head = string.IsNullOrEmpty(FileName) ? (Caller + "(): ") : (Caller + "(" + FileName + "): ");
                if (DiagCount >= MAX_DIAG_COUNT)
                {
                    DiagSuppressed = true;
                    ExifDiag sup = new ExifDiag();
                    sup.Level = 2;
                    sup.Message = head + "Further exif parsing errors have been suppressed";
                    Res.Diagnostics.Add(sup);
                    return;
                }
                DiagCount++;
                ExifDiag d = new ExifDiag();
                d.Level = level;
                d.Message = head + msg;
                Res.Diagnostics.Add(d);
            }

            public bool ChargeMemory(long bytes)
            {
                if (bytes <= 0) return true;
                EstMemBytes += bytes;
                if (MemoryLimitBytes >= 0 && EstMemBytes > MemoryLimitBytes)
                {
                    Res.OomTriggered = true;
                    Res.OomBytes = bytes;
                    return false;
                }
                return true;
            }
        }

        private static ExifEntry MakeIntEntry(string key, long v)
        {
            ExifEntry e = new ExifEntry();
            e.Key = key;
            e.Kind = "int";
            e.IntVal = v;
            return e;
        }

        private static ExifEntry MakeFloatEntry(string key, double v)
        {
            ExifEntry e = new ExifEntry();
            e.Key = key;
            e.Kind = "float";
            e.FloatVal = v;
            return e;
        }

        private static ExifEntry MakeBytesEntry(string key, byte[] b)
        {
            ExifEntry e = new ExifEntry();
            e.Key = key;
            e.Kind = "bytes";
            e.BytesVal = b ?? new byte[0];
            return e;
        }

        private static ExifEntry MakeNullEntry(string key)
        {
            ExifEntry e = new ExifEntry();
            e.Key = key;
            e.Kind = "null";
            return e;
        }

        private static ExifEntry MakeAsciiEntry(string key, string s)
        {
            return MakeBytesEntry(key, Encoding.UTF8.GetBytes(s ?? ""));
        }

        private static void SetOrAddEntry(ExifSection sec, ExifEntry entry)
        {
            for (int i = 0; i < sec.Entries.Count; i++)
            {
                if (string.Equals(sec.Entries[i].Key, entry.Key, StringComparison.Ordinal))
                {
                    sec.Entries[i] = entry;
                    return;
                }
            }
            sec.Entries.Add(entry);
        }

        private static bool ParseJpeg(ParseCtx ctx, byte[] data)
        {
            int pos = 2;
            int n = data.Length;
            bool gotExif = false;
            bool gotSof = false;

            while (pos < n)
            {
                while (pos < n && data[pos] == 0xFF) pos++;
                if (pos >= n) break;
                byte marker = data[pos];
                pos++;

                if (marker == 0xD9 || marker == 0xDA)
                {
                    break;
                }
                if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8))
                {
                    continue;
                }
                if (pos + 2 > n)
                {
                    ctx.AddDiag(2, "File structure corrupted");
                    return false;
                }
                int itemLen = (data[pos] << 8) | data[pos + 1];
                if (itemLen < 2)
                {
                    ctx.AddDiag(2, "File structure corrupted");
                    return false;
                }
                int avail = n - pos;
                if (itemLen > avail)
                {
                    int got = Math.Max(0, avail - 2);
                    ctx.AddDiag(2, "Error reading from file: got=x" + got.ToString("X4", CultureInfo.InvariantCulture) +
                        "(=" + got + ") != itemlen-2=x" + (itemLen - 2).ToString("X4", CultureInfo.InvariantCulture) +
                        "(=" + (itemLen - 2) + ")");
                    ctx.AddDiag(2, "Invalid JPEG file");
                    return false;
                }
                ctx.JpegSectionCount++;
                if (!ctx.ChargeMemory(64L + itemLen)) return false;

                int bodyPos = pos + 2;
                int bodyLen = itemLen - 2;

                if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC)
                {
                    if (!gotSof && bodyLen >= 6)
                    {
                        gotSof = true;
                        ctx.Height = (data[bodyPos + 1] << 8) | data[bodyPos + 2];
                        ctx.Width = (data[bodyPos + 3] << 8) | data[bodyPos + 4];
                        int comps = data[bodyPos + 5];
                        ctx.IsColor = (comps == 3) ? 1 : 0;
                    }
                }
                else if (marker == 0xFE) // COM
                {
                    byte[] comB = new byte[bodyLen];
                    if (bodyLen > 0) Array.Copy(data, bodyPos, comB, 0, bodyLen);
                    // Trim trailing NULs
                    int trimEnd = comB.Length;
                    while (trimEnd > 0 && comB[trimEnd - 1] == 0) trimEnd--;
                    if (trimEnd < comB.Length)
                    {
                        byte[] trimmed = new byte[trimEnd];
                        if (trimEnd > 0) Array.Copy(comB, 0, trimmed, 0, trimEnd);
                        comB = trimmed;
                    }
                    ExifSection comSec = ctx.GetOrCreateSection("COMMENT");
                    string idxKey = comSec.Entries.Count.ToString(CultureInfo.InvariantCulture);
                    comSec.Entries.Add(MakeBytesEntry(idxKey, comB));
                }
                else if (marker == 0xE1 && !gotExif) // APP1
                {
                    if (bodyLen >= 6 && MatchPrefix(data, bodyPos, "Exif") && data[bodyPos + 4] == 0 && data[bodyPos + 5] == 0)
                    {
                        gotExif = true;
                        ctx.ExifTiffBaseInFile = bodyPos + 6;
                        byte[] tiffSlice = new byte[bodyLen - 6];
                        if (tiffSlice.Length > 0) Array.Copy(data, bodyPos + 6, tiffSlice, 0, tiffSlice.Length);
                        if (!ParseTiffBuffer(ctx, tiffSlice, true))
                        {
                            if (ctx.Res.OomTriggered) return false;
                            if (ctx.CorruptExifInJpeg)
                            {
                                ctx.AddDiag(2, "File structure corrupted");
                                ctx.AddDiag(2, "Invalid JPEG file");
                                return false;
                            }
                        }
                    }
                }
                pos += itemLen;
            }
            return true;
        }

        private static bool ParseTiffFile(ParseCtx ctx, byte[] data)
        {
            ctx.ThumbIsTiff = true;
            return ParseTiffBuffer(ctx, data, false);
        }

        private static bool ParseHeif(ParseCtx ctx, byte[] data)
        {
            int n = data.Length;
            int pos = 0;
            bool foundMeta = false;
            byte[] exifData = null;

            while (pos + 8 <= n)
            {
                uint size32 = ReadU32BE(data, pos);
                string boxType = Encoding.ASCII.GetString(data, pos + 4, 4);
                long boxSize;
                int headerSize = 8;

                if (size32 == 0)
                {
                    bool asciiBox = true;
                    for (int bi = 0; bi < 4; bi++)
                    {
                        byte ch = data[pos + 4 + bi];
                        if (ch < 0x20 || ch > 0x7E) { asciiBox = false; break; }
                    }
                    if (!asciiBox)
                    {
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                    boxSize = (long)(n - pos);
                    if (boxSize <= 8)
                    {
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                }
                else if (size32 == 1)
                {
                    if (pos + 16 > n)
                    {
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                    ulong size64 = ReadU64BE(data, pos + 8);
                    headerSize = 16;
                    if (size64 < 16 || size64 > (ulong)(n - pos))
                    {
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                    boxSize = (long)size64;
                }
                else
                {
                    if (size32 < 8 || (long)size32 > (long)(n - pos))
                    {
                        if (boxType == "mdat" && size32 >= 8) break;
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                    boxSize = (long)size32;
                }

                if (boxType == "meta")
                {
                    foundMeta = true;
                    int metaBodyStart = pos + headerSize + 4; // FullBox: 4 bytes version+flags
                    int metaEnd = (int)Math.Min((long)n, (long)pos + boxSize);
                    if (metaBodyStart > metaEnd)
                    {
                        ctx.AddDiag(2, "Invalid HEIF file");
                        return false;
                    }
                    if (!ParseHeifMeta(ctx, data, metaBodyStart, metaEnd, out exifData))
                    {
                        return false;
                    }
                    break;
                }

                pos += (int)boxSize;
            }

            if (!foundMeta) return true;
            if (exifData != null)
            {
                if (exifData.Length <= 4)
                {
                    ctx.AddDiag(2, "Invalid HEIF file");
                    return false;
                }
                uint tiffHeaderOffset = ReadU32BE(exifData, 0);
                long skip = 4L + (long)tiffHeaderOffset;
                if (skip >= exifData.Length)
                {
                    ctx.AddDiag(2, "Invalid HEIF file");
                    return false;
                }
                int rem = (int)(exifData.Length - skip);
                byte[] tiffBuf = new byte[rem];
                Array.Copy(exifData, (int)skip, tiffBuf, 0, rem);
                return ParseTiffBuffer(ctx, tiffBuf, true);
            }
            return true;
        }

        private static bool ParseHeifMeta(ParseCtx ctx, byte[] data, int start, int end, out byte[] exifData)
        {
            exifData = null;
            int pos = start;
            int exifItemId = -1;
            int ilocOffSize = 0, ilocLenSize = 0, ilocBaseOffSize = 0, ilocIdxSize = 0;
            byte[] ilocData = null;
            int ilocVersion = 0;
            bool hasIloc = false;

            while (pos + 8 <= end)
            {
                uint bSize32 = ReadU32BE(data, pos);
                string bType = Encoding.ASCII.GetString(data, pos + 4, 4);
                long bSize = (bSize32 == 0) ? (long)(end - pos) : (long)bSize32;
                int hdr = 8;
                if (bSize32 == 1)
                {
                    if (pos + 16 > end) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    ulong s64 = ReadU64BE(data, pos + 8);
                    hdr = 16;
                    if (s64 < 16 || s64 > (ulong)(end - pos)) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    bSize = (long)s64;
                }
                else if (bSize < 8 || (long)pos + bSize > (long)end)
                {
                    ctx.AddDiag(2, "Invalid HEIF file");
                    return false;
                }

                int bodyStart = pos + hdr;
                int bodyEnd = pos + (int)bSize;

                if (bType == "iinf" && bodyStart + 6 <= bodyEnd)
                {
                    int ver = data[bodyStart];
                    int cur = bodyStart + 4;
                    int entryCount;
                    if (ver == 0)
                    {
                        entryCount = (data[cur] << 8) | data[cur + 1];
                        cur += 2;
                    }
                    else
                    {
                        if (cur + 4 > bodyEnd) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                        entryCount = (int)ReadU32BE(data, cur);
                        cur += 4;
                    }
                    for (int ei = 0; ei < entryCount && cur + 8 <= bodyEnd; ei++)
                    {
                        uint iSize = ReadU32BE(data, cur);
                        if (iSize < 8 || cur + (int)iSize > bodyEnd) break;
                        string iType = Encoding.ASCII.GetString(data, cur + 4, 4);
                        if (iType == "infe" && iSize >= 16)
                        {
                            int infeVer = data[cur + 8];
                            int itemId = -1;
                            int itemTypeOff = -1;
                            if (infeVer == 2 && iSize >= 20)
                            {
                                itemId = (data[cur + 12] << 8) | data[cur + 13];
                                itemTypeOff = cur + 16;
                            }
                            else if (infeVer == 3 && iSize >= 22)
                            {
                                itemId = (int)ReadU32BE(data, cur + 12);
                                itemTypeOff = cur + 18;
                            }
                            if (itemId >= 0 && itemTypeOff + 4 <= cur + (int)iSize)
                            {
                                if (MatchPrefix(data, itemTypeOff, "Exif"))
                                {
                                    exifItemId = itemId;
                                }
                            }
                        }
                        cur += (int)iSize;
                    }
                }
                else if (bType == "iloc" && bodyStart + 8 <= bodyEnd)
                {
                    ilocVersion = data[bodyStart];
                    int cur = bodyStart + 4;
                    byte b0 = data[cur++];
                    byte b1 = data[cur++];
                    ilocOffSize = (b0 >> 4) & 0xF;
                    ilocLenSize = b0 & 0xF;
                    ilocBaseOffSize = (b1 >> 4) & 0xF;
                    ilocIdxSize = (ilocVersion == 1 || ilocVersion == 2) ? (b1 & 0xF) : 0;
                    int sliceLen = bodyEnd - cur;
                    ilocData = new byte[sliceLen];
                    Array.Copy(data, cur, ilocData, 0, sliceLen);
                    hasIloc = true;
                }
                else if (bType == "iprp")
                {
                    // Skip ispe Width/Height injection so HEIF COMPUTED matches PHP ext/exif (no html/Width/Height)
                }

                pos += (int)bSize;
            }

            if (exifItemId >= 0 && hasIloc && ilocData != null)
            {
                int cur = 0;
                int ilLen = ilocData.Length;
                int itemCount = 0;
                if (ilocVersion < 2)
                {
                    if (cur + 2 > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    itemCount = (ilocData[cur] << 8) | ilocData[cur + 1];
                    cur += 2;
                }
                else
                {
                    if (cur + 4 > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    itemCount = (int)ReadU32BE(ilocData, cur);
                    cur += 4;
                }

                for (int ii = 0; ii < itemCount; ii++)
                {
                    int idSz = (ilocVersion < 2) ? 2 : 4;
                    if (cur + idSz > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    ulong curId = ReadVarUintBE(ilocData, cur, idSz);
                    cur += idSz;

                    int constructionMethod = 0;
                    if (ilocVersion == 1 || ilocVersion == 2)
                    {
                        if (cur + 2 > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                        constructionMethod = ilocData[cur + 1] & 0xF;
                        cur += 2;
                    }
                    if (cur + 2 + ilocBaseOffSize + 2 > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                    cur += 2; // data_reference_index
                    ulong baseOff = ReadVarUintBE(ilocData, cur, ilocBaseOffSize);
                    cur += ilocBaseOffSize;
                    int extCount = (ilocData[cur] << 8) | ilocData[cur + 1];
                    cur += 2;

                    for (int exi = 0; exi < extCount; exi++)
                    {
                        if (cur + ilocIdxSize + ilocOffSize + ilocLenSize > ilLen) { ctx.AddDiag(2, "Invalid HEIF file"); return false; }
                        cur += ilocIdxSize;
                        ulong extOff = ReadVarUintBE(ilocData, cur, ilocOffSize);
                        cur += ilocOffSize;
                        ulong extLen = ReadVarUintBE(ilocData, cur, ilocLenSize);
                        cur += ilocLenSize;

                        if ((long)curId == exifItemId && constructionMethod == 0 && exifData == null)
                        {
                            ulong absOff = baseOff + extOff;
                            if (absOff < baseOff || absOff > (ulong)data.Length || extLen > (ulong)data.Length - absOff)
                            {
                                ctx.AddDiag(2, "Invalid HEIF file");
                                return false;
                            }
                            if (extLen > 0)
                            {
                                exifData = new byte[(int)extLen];
                                Array.Copy(data, (int)absOff, exifData, 0, (int)extLen);
                            }
                        }
                    }
                }
            }

            return true;
        }

        private static bool ParseTiffBuffer(ParseCtx ctx, byte[] buf, bool allowExifInJpeg)
        {
            ctx.AllowExifInJpeg = allowExifInJpeg;
            if (buf == null || buf.Length < 2)
            {
                ctx.AddDiag(2, "Missing TIFF alignment marker");
                if (allowExifInJpeg) ctx.CorruptExifInJpeg = true;
                return false;
            }
            if (buf.Length < 8)
            {
                ctx.AddDiag(2, "Invalid TIFF start (1)");
                return false;
            }
            bool mot;
            if (buf[0] == 0x49 && buf[1] == 0x49 && buf[2] == 0x2A && buf[3] == 0x00) mot = false;
            else if (buf[0] == 0x4D && buf[1] == 0x4D && buf[2] == 0x00 && buf[3] == 0x2A) mot = true;
            else
            {
                ctx.AddDiag(2, "Invalid TIFF start (2)");
                return false;
            }
            ctx.Res.HasByteOrder = true;
            ctx.Res.ByteOrderMotorola = mot;

            uint ifd0Off = ReadU32(buf, 4, mot);
            if (ifd0Off < 8 || (long)ifd0Off >= buf.Length)
            {
                ctx.AddDiag(2, "Invalid IFD start");
                return false;
            }

            int ifd0Entries = ((long)ifd0Off + 2L <= buf.Length) ? (int)ReadU16(buf, (int)ifd0Off, mot) : 0;

            uint nextIfd = 0;
            if (!ParseIfd(ctx, buf, (int)ifd0Off, mot, "IFD0", 0, 0, out nextIfd))
            {
                return false;
            }
            ctx.HasIfd0Section = true;

            if (nextIfd != 0)
            {
                if (nextIfd == ifd0Off)
                {
                    if (ifd0Entries > 0)
                    {
                        ctx.VisitedIfdOffsets.Remove((int)ifd0Off);
                        try
                        {
                            uint dummySelf;
                            if (!ParseIfd(ctx, buf, (int)nextIfd, mot, "THUMBNAIL", 0, 1, out dummySelf))
                            {
                                if (ctx.Res.OomTriggered || ctx.FatalError || ctx.CorruptExifInJpeg) return false;
                            }
                        }
                        finally
                        {
                            ctx.VisitedIfdOffsets.Add((int)ifd0Off);
                        }
                    }
                }
                else if ((long)nextIfd < buf.Length && (long)nextIfd >= 8)
                {
                    uint dummy;
                    if (!ParseIfd(ctx, buf, (int)nextIfd, mot, "THUMBNAIL", 0, 1, out dummy))
                    {
                        if (ctx.Res.OomTriggered || ctx.FatalError || ctx.CorruptExifInJpeg) return false;
                    }
                }
                else
                {
                    if (allowExifInJpeg)
                    {
                        ctx.AddDiag(2, "Illegal IFD offset");
                        ctx.CorruptExifInJpeg = true;
                        return false;
                    }
                    else
                    {
                        long dirHex = (long)nextIfd + 2L;
                        ctx.AddDiag(2, "Error in TIFF: filesize(x" + buf.Length.ToString("X4", CultureInfo.InvariantCulture) + ") less than start of IFD dir(x" + dirHex.ToString("X4", CultureInfo.InvariantCulture) + ")");
                    }
                }
            }

            if (!allowExifInJpeg && ctx.DiagSuppressed)
            {
                return false;
            }

            return true;
        }

        private static bool ParseIfd(ParseCtx ctx, byte[] buf, int ifdOff, bool mot, string sectionName, int sectionKind, int depth, out uint nextIfdOff)
        {
            nextIfdOff = 0;
            if (depth >= MAX_IFD_NESTING_LEVEL)
            {
                ctx.FatalError = true;
                ctx.AddDiag(2, "corrupt EXIF header: maximum directory nesting level reached");
                return false;
            }
            if (ifdOff < 0 || ifdOff + 2 > buf.Length)
            {
                ctx.AddDiag(2, "Error in TIFF: filesize(x" + buf.Length.ToString("X4", CultureInfo.InvariantCulture) + ") less than start of IFD dir(x" + ifdOff.ToString("X4", CultureInfo.InvariantCulture) + ")");
                return false;
            }
            if (ctx.VisitedIfdOffsets.Contains(ifdOff))
            {
                ctx.FatalError = true;
                ctx.AddDiag(2, "corrupt EXIF header: recursive IFD pointer");
                return false;
            }
            ctx.VisitedIfdOffsets.Add(ifdOff);

            int numEntries = ReadU16(buf, ifdOff, mot);
            long dirBytesNeeded = 2L + (long)numEntries * 12L;
            if ((long)ifdOff + dirBytesNeeded > buf.Length)
            {
                ctx.AddDiag(2, "Illegal IFD size");
                return false;
            }
            if (numEntries > 0)
            {
                ctx.SeenSections.Add(sectionName);
            }

            ExifSection sec = ctx.GetOrCreateSection(sectionName);
            List<KeyValuePair<string, int>> subIfds = new List<KeyValuePair<string, int>>();
            int makerNoteOff = -1;
            int makerNoteLen = 0;

            for (int i = 0; i < numEntries; i++)
            {
                int entOff = ifdOff + 2 + i * 12;
                int tag = ReadU16(buf, entOff, mot);
                int fmt = ReadU16(buf, entOff + 2, mot);
                uint comp = ReadU32(buf, entOff + 4, mot);
                uint valOrOff = ReadU32(buf, entOff + 8, mot);

                string tagName = LookupTagName(tag, sectionKind);
                string diagTagName = tagName.StartsWith("UndefinedTag:", StringComparison.Ordinal) ? "UndefinedTag" : tagName;

                if (fmt < 1 || fmt > 12)
                {
                    ctx.AddDiag(2, "Process tag(x" + tag.ToString("X4", CultureInfo.InvariantCulture) + "=" + diagTagName + "): Illegal format code 0x" + fmt.ToString("X4", CultureInfo.InvariantCulture) + ", suppose BYTE");
                    fmt = 1;
                }

                if (comp == 0)
                {
                    if (tag >= 0x9C9B && tag <= 0x9C9F)
                    {
                        ExifWinXpRaw wxEmpty = new ExifWinXpRaw();
                        wxEmpty.Name = tagName;
                        wxEmpty.RawBytes = new byte[0];
                        ctx.Res.WinXpRawList.Add(wxEmpty);
                        ctx.HasAnyTag = true;
                        continue;
                    }
                    ctx.AddDiag(2, "Process tag(x" + tag.ToString("X4", CultureInfo.InvariantCulture) + "=" + diagTagName + "): Cannot be empty");
                    if (ctx.AllowExifInJpeg)
                    {
                        ctx.CorruptExifInJpeg = true;
                        return false;
                    }
                    continue;
                }

                long byteCount = (long)comp * (long)FmtByteSize[fmt];
                if (byteCount < 0 || byteCount > 0x7FFFFFFFL)
                {
                    ctx.AddDiag(2, "Process tag(x" + tag.ToString("X4", CultureInfo.InvariantCulture) + "=" + diagTagName + "): Illegal byte_count");
                    continue;
                }

                int dataOff;
                if (byteCount <= 4)
                {
                    dataOff = entOff + 8;
                }
                else
                {
                    if ((long)valOrOff >= buf.Length || byteCount > (long)buf.Length - (long)valOrOff)
                    {
                        ctx.AddDiag(2, "Process tag(x" + tag.ToString("X4", CultureInfo.InvariantCulture) + "=" + diagTagName + "): Illegal pointer offset(x" + valOrOff.ToString("X4", CultureInfo.InvariantCulture) + " + x" + byteCount.ToString("X4", CultureInfo.InvariantCulture) + " = x" + ((long)valOrOff + byteCount).ToString("X4", CultureInfo.InvariantCulture) + " > x" + buf.Length.ToString("X4", CultureInfo.InvariantCulture) + ")");
                        continue;
                    }
                    dataOff = (int)valOrOff;
                }

                // Memory limit estimation for tags and expanded numeric arrays
                long estItemMem = (fmt == 2 || fmt == 7) ? (64L + byteCount) : (64L + (long)comp * 24L);
                if (!ctx.ChargeMemory(estItemMem)) return false;

                // Track special sub-IFD pointers
                if ((tag == 0x8769 || tag == 0x8825 || tag == 0xA005) && (fmt == 4 || fmt == 3 || fmt == 9) && comp == 1)
                {
                    uint subOff = (fmt == 3) ? ReadU16(buf, dataOff, mot) : ReadU32(buf, dataOff, mot);
                    string targetSec = (tag == 0x8769) ? "EXIF" : ((tag == 0x8825) ? "GPS" : "INTEROP");
                    subIfds.Add(new KeyValuePair<string, int>(targetSec, (int)subOff));
                    if (ctx.ThumbIsTiff)
                    {
                        ctx.HasAnyTag = true;
                        continue;
                    }
                }

                // Capture TIFF width/height when not JPEG
                if (ctx.Width == 0 && tag == 0x0100 && comp == 1 && (fmt == 3 || fmt == 4 || fmt == 11))
                {
                    if (fmt == 11)
                    {
                        float fv = ReadFloat(buf, dataOff, mot);
                        ctx.Width = (!float.IsNaN(fv) && !float.IsInfinity(fv) && fv >= (float)int.MinValue && fv <= (float)int.MaxValue) ? (int)fv : (int)ReadU16(buf, dataOff, mot);
                    }
                    else
                    {
                        ctx.Width = (fmt == 3) ? (int)ReadU16(buf, dataOff, mot) : (int)ReadU32(buf, dataOff, mot);
                    }
                }
                if (ctx.Height == 0 && tag == 0x0101 && comp == 1 && (fmt == 3 || fmt == 4 || fmt == 11))
                {
                    if (fmt == 11)
                    {
                        float fv = ReadFloat(buf, dataOff, mot);
                        ctx.Height = (!float.IsNaN(fv) && !float.IsInfinity(fv) && fv >= (float)int.MinValue && fv <= (float)int.MaxValue) ? (int)fv : (int)ReadU16(buf, dataOff, mot);
                    }
                    else
                    {
                        ctx.Height = (fmt == 3) ? (int)ReadU16(buf, dataOff, mot) : (int)ReadU32(buf, dataOff, mot);
                    }
                }
                if (ctx.ThumbIsTiff && sectionName == "IFD0" && comp == 1 && (fmt == 3 || fmt == 4))
                {
                    if (tag == 0x0106)
                    {
                        int piVal = (fmt == 3) ? (int)ReadU16(buf, dataOff, mot) : (int)ReadU32(buf, dataOff, mot);
                        if (piVal == 2 || piVal == 3) ctx.IsColor = 1;
                    }
                    else if (tag == 0x0115)
                    {
                        int sppVal = (fmt == 3) ? (int)ReadU16(buf, dataOff, mot) : (int)ReadU32(buf, dataOff, mot);
                        if (sppVal >= 3) ctx.IsColor = 1;
                    }
                }

                // Capture Thumbnail pointer/length in IFD1 (THUMBNAIL) or JPEG IFD0
                if (sectionName == "THUMBNAIL" || (ctx.AllowExifInJpeg && sectionName == "IFD0"))
                {
                    if ((tag == 0x0201 || (tag == 0x0111 && ctx.ThumbOffset < 0)) && comp == 1 && (fmt == 3 || fmt == 4))
                    {
                        ctx.ThumbOffset = (fmt == 3) ? (long)ReadU16(buf, dataOff, mot) : (long)ReadU32(buf, dataOff, mot);
                    }
                    else if ((tag == 0x0202 || (tag == 0x0117 && ctx.ThumbLength < 0)) && comp == 1 && (fmt == 3 || fmt == 4))
                    {
                        ctx.ThumbLength = (fmt == 3) ? (long)ReadU16(buf, dataOff, mot) : (long)ReadU32(buf, dataOff, mot);
                    }
                }
                if (ctx.ThumbIsTiff && sectionName == "IFD0")
                {
                    if (tag == 0x0111 && comp == 1 && (fmt == 3 || fmt == 4))
                    {
                        ctx.ThumbFromTiffStripOff = (int)((fmt == 3) ? ReadU16(buf, dataOff, mot) : ReadU32(buf, dataOff, mot));
                    }
                    else if (tag == 0x0117 && comp == 1 && (fmt == 3 || fmt == 4))
                    {
                        ctx.ThumbFromTiffStripLen = (int)((fmt == 3) ? ReadU16(buf, dataOff, mot) : ReadU32(buf, dataOff, mot));
                    }
                }

                // WINXP tags
                if (tag >= 0x9C9B && tag <= 0x9C9F)
                {
                    byte[] rawXp = new byte[(int)byteCount];
                    Array.Copy(buf, dataOff, rawXp, 0, (int)byteCount);
                    ExifWinXpRaw wx = new ExifWinXpRaw();
                    wx.Name = tagName;
                    wx.RawBytes = rawXp;
                    ctx.Res.WinXpRawList.Add(wx);
                    ctx.HasAnyTag = true;
                    continue;
                }

                // UserComment
                if (tag == 0x9286)
                {
                    byte[] ucBytes = new byte[(int)byteCount];
                    Array.Copy(buf, dataOff, ucBytes, 0, (int)byteCount);
                    ProcessUserComment(ctx, sec, tagName, ucBytes);
                    ctx.HasAnyTag = true;
                    continue;
                }

                // MakerNote
                if (tag == 0x927C && byteCount >= 4)
                {
                    makerNoteOff = dataOff;
                    makerNoteLen = (int)byteCount;
                    string mnDisp = ExtractMakerNoteDisplay(buf, dataOff, (int)byteCount);
                    if (mnDisp == null)
                    {
                        bool isSamsung = (!string.IsNullOrEmpty(ctx.MakeStr) && ctx.MakeStr.IndexOf("SAMSUNG", StringComparison.OrdinalIgnoreCase) >= 0);
                        if (isSamsung)
                        {
                            SetOrAddEntry(sec, MakeNullEntry(tagName));
                            ctx.HasAnyTag = true;
                        }
                        else if (!(byteCount >= 4 && buf[dataOff] == 0 && buf[dataOff + 1] == 0))
                        {
                            byte[] rawMn = new byte[(int)byteCount];
                            Array.Copy(buf, dataOff, rawMn, 0, (int)byteCount);
                            SetOrAddEntry(sec, MakeBytesEntry(tagName, rawMn));
                            ctx.HasAnyTag = true;
                        }
                    }
                    else if (mnDisp.Length > 0)
                    {
                        SetOrAddEntry(sec, MakeAsciiEntry(tagName, mnDisp));
                        ctx.HasAnyTag = true;
                    }
                    continue;
                }

                // Copyright special split
                if (tag == 0x8298 && fmt == 2)
                {
                    byte[] cpRaw = new byte[(int)byteCount];
                    Array.Copy(buf, dataOff, cpRaw, 0, (int)byteCount);
                    ProcessCopyright(ctx, sec, tagName, cpRaw);
                    ctx.HasAnyTag = true;
                    continue;
                }

                ExifEntry decoded = DecodeTagValue(buf, dataOff, fmt, (int)comp, mot, tagName, sectionKind);
                if (decoded != null)
                {
                    if (tag == 0x010F && decoded.Kind == "bytes")
                    {
                        ctx.MakeStr = Encoding.ASCII.GetString(decoded.BytesVal).Trim();
                    }
                    if (tag == 0x829D && decoded.Kind == "bytes") // FNumber -> ApertureFNumber
                    {
                        ctx.ApertureFNumber = FormatApertureFNumber(Encoding.ASCII.GetString(decoded.BytesVal));
                    }
                    SetOrAddEntry(sec, decoded);
                    ctx.HasAnyTag = true;
                }
            }

            if (ifdOff + 2 + numEntries * 12 + 4 <= buf.Length)
            {
                nextIfdOff = ReadU32(buf, ifdOff + 2 + numEntries * 12, mot);
            }

            // Parse MakerNote if recognizable
            if (makerNoteOff >= 0 && makerNoteLen > 8)
            {
                TryParseMakerNote(ctx, buf, makerNoteOff, makerNoteLen, mot, sec, depth + 1);
            }

            // Parse sub-IFDs
            for (int si = 0; si < subIfds.Count; si++)
            {
                string target = subIfds[si].Key;
                int subOff = subIfds[si].Value;
                int sk = (target == "GPS") ? 1 : ((target == "INTEROP") ? 2 : 0);
                uint dummyNext;
                if (!ParseIfd(ctx, buf, subOff, mot, target, sk, depth + 1, out dummyNext))
                {
                    if (ctx.Res.OomTriggered || ctx.FatalError || ctx.CorruptExifInJpeg) return false;
                }
            }

            return true;
        }

        private static string ExtractMakerNoteDisplay(byte[] buf, int off, int len)
        {
            if (MatchPrefix(buf, off, "Apple iOS")) return "Apple iOS";
            if (MatchPrefix(buf, off, "Nikon")) return "Nikon";
            if (MatchPrefix(buf, off, "Panasonic")) return "Panasonic";
            if (MatchPrefix(buf, off, "SONY DSC ")) return "SONY DSC ";
            // C-string up to first NUL if printable ASCII starts at off
            int nul = -1;
            for (int i = 0; i < len; i++)
            {
                if (buf[off + i] == 0) { nul = i; break; }
            }
            if (nul == 0) return null;
            if (nul > 0)
            {
                bool allAscii = true;
                for (int i = 0; i < nul; i++)
                {
                    if (buf[off + i] < 0x20 || buf[off + i] > 0x7E) { allAscii = false; break; }
                }
                if (allAscii) return Encoding.ASCII.GetString(buf, off, nul);
            }
            return null;
        }

        private static void TryParseMakerNote(ParseCtx ctx, byte[] buf, int off, int len, bool mot, ExifSection sec, int depth)
        {
            if (MatchPrefix(buf, off, "SONY DSC \0\0\0") && len >= 14)
            {
                uint dummy;
                ParseIfd(ctx, buf, off + 12, false, sec.Name, 3, depth, out dummy);
            }
            else if (MatchPrefix(buf, off, "Nikon\0") && len >= 18 && buf[off + 6] == 2)
            {
                // Nikon Type 3 embeds a complete TIFF header at off + 10
                int subLen = len - 10;
                if (subLen >= 8)
                {
                    byte[] subTiff = new byte[subLen];
                    Array.Copy(buf, off + 10, subTiff, 0, subLen);
                    bool nMot = (subTiff[0] == 0x4D && subTiff[1] == 0x4D);
                    uint nIfdOff = ReadU32(subTiff, 4, nMot);
                    uint dummy;
                    HashSet<int> savedVisited = ctx.VisitedIfdOffsets;
                    ctx.VisitedIfdOffsets = new HashSet<int>();
                    try
                    {
                        ParseIfd(ctx, subTiff, (int)nIfdOff, nMot, sec.Name, 0, depth, out dummy);
                    }
                    finally
                    {
                        ctx.VisitedIfdOffsets = savedVisited;
                    }
                }
            }
        }

        private static void ProcessCopyright(ParseCtx ctx, ExifSection sec, string tagName, byte[] raw)
        {
            int n = raw.Length;
            int firstNul = Array.IndexOf(raw, (byte)0);
            string photog;
            string editor = "";
            if (firstNul < 0)
            {
                photog = Encoding.UTF8.GetString(raw).TrimEnd(' ');
            }
            else
            {
                photog = Encoding.UTF8.GetString(raw, 0, firstNul).TrimEnd(' ');
                int edStart = firstNul + 1;
                int edEnd = n;
                while (edEnd > edStart && raw[edEnd - 1] == 0) edEnd--;
                if (edEnd > edStart)
                {
                    editor = Encoding.UTF8.GetString(raw, edStart, edEnd - edStart).TrimEnd(' ');
                }
            }
            ctx.HasCopyright = true;
            ctx.CopyrightPhotog = photog;
            ctx.CopyrightEditor = editor;
            ctx.CopyrightFull = (editor.Length > 0) ? (photog + ", " + editor) : photog;
            SetOrAddEntry(sec, MakeAsciiEntry(tagName, photog));
        }

        private static void ProcessUserComment(ParseCtx ctx, ExifSection sec, string tagName, byte[] raw)
        {
            // Store raw tag entry trimmed to first NUL as PHP does for IFD['UserComment']
            int tagEnd = raw.Length;
            int firstNul = Array.IndexOf(raw, (byte)0);
            if (firstNul >= 0) tagEnd = firstNul;
            byte[] tagVal = new byte[tagEnd];
            if (tagEnd > 0) Array.Copy(raw, 0, tagVal, 0, tagEnd);
            SetOrAddEntry(sec, MakeBytesEntry(tagName, tagVal));

            if (raw.Length < 8)
            {
                ctx.Res.HasUserComment = true;
                ctx.Res.UserCommentEncType = "UNDEFINED";
                ctx.Res.UserCommentRaw = raw;
                return;
            }

            string encType = "UNDEFINED";
            int payloadOff = 8;
            if (MatchPrefix(raw, 0, "ASCII\0\0\0")) encType = "ASCII";
            else if (MatchPrefix(raw, 0, "UNICODE\0")) encType = "UNICODE";
            else if (MatchPrefix(raw, 0, "JIS\0\0\0\0\0")) encType = "JIS";
            else if (raw[0] == 0 && raw[1] == 0 && raw[2] == 0 && raw[3] == 0 && raw[4] == 0 && raw[5] == 0 && raw[6] == 0 && raw[7] == 0) encType = "UNDEFINED";
            else { encType = "UNDEFINED"; payloadOff = 0; }

            int pLen = raw.Length - payloadOff;
            if (encType == "ASCII" || encType == "UNDEFINED")
            {
                while (pLen > 0 && raw[payloadOff + pLen - 1] == 0) pLen--;
            }
            byte[] payload = new byte[pLen];
            if (pLen > 0) Array.Copy(raw, payloadOff, payload, 0, pLen);

            ctx.Res.HasUserComment = true;
            ctx.Res.UserCommentEncType = encType;
            ctx.Res.UserCommentRaw = payload;
        }

        private static string FormatApertureFNumber(string rational)
        {
            if (string.IsNullOrEmpty(rational)) return null;
            int sl = rational.IndexOf('/');
            if (sl <= 0) return null;
            double num, den;
            if (!double.TryParse(rational.Substring(0, sl), NumberStyles.Any, CultureInfo.InvariantCulture, out num)) return null;
            if (!double.TryParse(rational.Substring(sl + 1), NumberStyles.Any, CultureInfo.InvariantCulture, out den) || den == 0.0) return null;
            double val = num / den;
            return "f/" + val.ToString("0.0", CultureInfo.InvariantCulture);
        }

        private static ExifEntry DecodeTagValue(byte[] buf, int off, int fmt, int comp, bool mot, string key, int sectionKind)
        {
            if (fmt == 1 && sectionKind == 1) // GPS BYTE tags return raw binary string
            {
                byte[] gb = new byte[comp];
                Array.Copy(buf, off, gb, 0, comp);
                return MakeBytesEntry(key, gb);
            }
            if (fmt == 2) // STRING
            {
                int end = comp;
                while (end > 0 && buf[off + end - 1] == 0) end--;
                int nul = -1;
                for (int i = 0; i < end; i++) { if (buf[off + i] == 0) { nul = i; break; } }
                if (nul >= 0) end = nul;
                byte[] sb = new byte[end];
                if (end > 0) Array.Copy(buf, off, sb, 0, end);
                return MakeBytesEntry(key, sb);
            }
            if (fmt == 7) // UNDEFINED
            {
                byte[] ub = new byte[comp];
                Array.Copy(buf, off, ub, 0, comp);
                return MakeBytesEntry(key, ub);
            }
            if (comp == 1)
            {
                return DecodeSingleScalar(buf, off, fmt, mot, key);
            }
            ExifEntry arr = new ExifEntry();
            arr.Key = key;
            arr.Kind = "array";
            arr.ArrayItems = new List<ExifEntry>(comp);
            int step = FmtByteSize[fmt];
            for (int i = 0; i < comp; i++)
            {
                ExifEntry item = DecodeSingleScalar(buf, off + i * step, fmt, mot, i.ToString(CultureInfo.InvariantCulture));
                arr.ArrayItems.Add(item);
            }
            return arr;
        }

        private static ExifEntry DecodeSingleScalar(byte[] buf, int off, int fmt, bool mot, string key)
        {
            switch (fmt)
            {
                case 1: return MakeIntEntry(key, (long)buf[off]);
                case 6: return MakeIntEntry(key, (long)(sbyte)buf[off]);
                case 3: return MakeIntEntry(key, (long)ReadU16(buf, off, mot));
                case 8: return MakeIntEntry(key, (long)ReadI16(buf, off, mot));
                case 4: return MakeIntEntry(key, (long)ReadU32(buf, off, mot));
                case 9: return MakeIntEntry(key, (long)ReadI32(buf, off, mot));
                case 5:
                    {
                        uint n = ReadU32(buf, off, mot);
                        uint d = ReadU32(buf, off + 4, mot);
                        return MakeAsciiEntry(key, n.ToString(CultureInfo.InvariantCulture) + "/" + d.ToString(CultureInfo.InvariantCulture));
                    }
                case 10:
                    {
                        int n = ReadI32(buf, off, mot);
                        int d = ReadI32(buf, off + 4, mot);
                        return MakeAsciiEntry(key, n.ToString(CultureInfo.InvariantCulture) + "/" + d.ToString(CultureInfo.InvariantCulture));
                    }
                case 11: return MakeFloatEntry(key, (double)ReadFloat(buf, off, mot));
                case 12: return MakeFloatEntry(key, ReadDouble(buf, off, mot));
                default: return MakeIntEntry(key, (long)buf[off]);
            }
        }

        private static bool ExtractJpegDimensions(byte[] jpegBytes, out int w, out int h)
        {
            w = 0; h = 0;
            if (jpegBytes == null || jpegBytes.Length < 4 || jpegBytes[0] != 0xFF || jpegBytes[1] != 0xD8) return false;
            int pos = 2;
            int n = jpegBytes.Length;
            while (pos < n)
            {
                while (pos < n && jpegBytes[pos] == 0xFF) pos++;
                if (pos >= n) break;
                byte m = jpegBytes[pos++];
                if (m == 0xD9 || m == 0xDA) break;
                if (m == 0x00 || m == 0x01 || (m >= 0xD0 && m <= 0xD8)) continue;
                if (pos + 2 > n) break;
                int len = (jpegBytes[pos] << 8) | jpegBytes[pos + 1];
                if (len < 2 || pos + len > n) break;
                if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC && len >= 7)
                {
                    h = (jpegBytes[pos + 3] << 8) | jpegBytes[pos + 4];
                    w = (jpegBytes[pos + 5] << 8) | jpegBytes[pos + 6];
                    return true;
                }
                pos += len;
            }
            return false;
        }

        public static ExifResult ReadExif(
            byte[] data,
            string fileName,
            long fileDateTime,
            long fileSize,
            string requiredSections,
            bool asArrays,
            bool readThumbnail,
            bool thumbnailOnly,
            long memoryLimitBytes,
            long usedMemoryBytes)
        {
            ExifResult res = new ExifResult();
            res.Caller = thumbnailOnly ? "exif_thumbnail" : "exif_read_data";
            byte[] src = data ?? new byte[0];

            ParseCtx ctx = new ParseCtx();
            ctx.Res = res;
            ctx.FileData = src;
            ctx.FileName = fileName ?? "";
            ctx.Caller = res.Caller;
            ctx.MemoryLimitBytes = memoryLimitBytes;
            ctx.EstMemBytes = usedMemoryBytes;
            ctx.ReadThumbnail = readThumbnail || thumbnailOnly;
            ctx.ThumbnailOnly = thumbnailOnly;

            if (src.Length == 0)
            {
                ctx.AddDiag(2, "File too small (0)");
                res.Ok = false;
                return res;
            }

            int imgType = DetectImageType(src);
            if (imgType == 0 && src.Length >= 2 && src[0] == 0xFF && src[1] == 0xD8)
            {
                imgType = IMAGETYPE_JPEG;
            }
            res.FileType = imgType;
            res.MimeType = GetMimeType(imgType);

            bool parsedOk = true;
            if (imgType == IMAGETYPE_JPEG)
            {
                parsedOk = ParseJpeg(ctx, src);
            }
            else if (imgType == IMAGETYPE_TIFF_II || imgType == IMAGETYPE_TIFF_MM)
            {
                parsedOk = ParseTiffFile(ctx, src);
            }
            else if (imgType == IMAGETYPE_HEIF || imgType == IMAGETYPE_AVIF)
            {
                parsedOk = ParseHeif(ctx, src);
            }
            else
            {
                ctx.AddDiag(2, "File not supported");
                res.Ok = false;
                return res;
            }

            if (res.OomTriggered)
            {
                res.Ok = false;
                return res;
            }
            if (!parsedOk)
            {
                res.Ok = false;
                return res;
            }

            // Thumbnail extraction check (bounds BEFORE memory_limit check)
            long thOff = ctx.ThumbOffset;
            long thLen = ctx.ThumbLength;
            if (thOff < 0 && ctx.ThumbIsTiff && ctx.ThumbFromTiffStripOff >= 0 && ctx.ThumbFromTiffStripLen > 0)
            {
                thOff = ctx.ThumbFromTiffStripOff;
                thLen = ctx.ThumbFromTiffStripLen;
            }

            byte[] thumbSlice = null;
            if (thOff >= 0 && thLen > 0)
            {
                long absTh = thOff;
                bool haveBase = true;
                if (imgType == IMAGETYPE_JPEG)
                {
                    if (ctx.ExifTiffBaseInFile >= 0)
                    {
                        absTh = (long)ctx.ExifTiffBaseInFile + thOff;
                    }
                    else
                    {
                        int exifSig = -1;
                        for (int pi = 2; pi + 8 < src.Length; pi++)
                        {
                            if (src[pi] == 0xFF && src[pi + 1] == 0xE1 && pi + 10 <= src.Length && MatchPrefix(src, pi + 4, "Exif") && src[pi + 8] == 0 && src[pi + 9] == 0)
                            {
                                exifSig = pi + 10;
                                break;
                            }
                        }
                        if (exifSig < 0) haveBase = false;
                        else absTh = (long)exifSig + thOff;
                    }
                }

                if (haveBase)
                {
                    if (absTh < 0 || absTh >= src.Length || thLen > (long)src.Length - absTh)
                    {
                        ctx.AddDiag(2, "Thumbnail goes IFD boundary or end of file reached");
                        if (imgType == IMAGETYPE_JPEG && ctx.ReadThumbnail)
                        {
                            ctx.AddDiag(2, "File structure corrupted");
                            ctx.AddDiag(2, "Invalid JPEG file");
                            res.Ok = false;
                            return res;
                        }
                    }
                    else
                    {
                        if (ctx.ReadThumbnail)
                        {
                            if (ctx.MemoryLimitBytes >= 0 && ctx.EstMemBytes + thLen > ctx.MemoryLimitBytes)
                            {
                                res.OomTriggered = true;
                                res.OomBytes = thLen;
                                res.Ok = false;
                                return res;
                            }
                            thumbSlice = new byte[(int)thLen];
                            Array.Copy(src, (int)absTh, thumbSlice, 0, (int)thLen);
                        }
                        else
                        {
                            int peekLen = (int)Math.Min(16L, thLen);
                            byte[] peek = new byte[peekLen];
                            Array.Copy(src, (int)absTh, peek, 0, peekLen);
                            int tt = DetectImageType(peek);
                            if (tt != 0)
                            {
                                res.ThumbType = tt;
                                res.ThumbMimeType = GetMimeType(tt);
                            }
                        }
                    }
                }
            }

            if (thumbSlice != null && thumbSlice.Length > 0)
            {
                res.HasThumbnail = true;
                res.ThumbnailBytes = thumbSlice;
                res.ThumbType = DetectImageType(thumbSlice);
                res.ThumbMimeType = GetMimeType(res.ThumbType);
                int tw, th;
                if (res.ThumbType == IMAGETYPE_JPEG && ExtractJpegDimensions(thumbSlice, out tw, out th))
                {
                    res.ThumbWidth = tw;
                    res.ThumbHeight = th;
                }
                else if (res.ThumbType == IMAGETYPE_TIFF_II || res.ThumbType == IMAGETYPE_TIFF_MM)
                {
                    res.ThumbWidth = ctx.Width;
                    res.ThumbHeight = ctx.Height;
                }
            }

            if (thumbnailOnly)
            {
                res.Ok = true;
                return res;
            }

            // Build SectionsFound
            string[] orderNames = new string[] { "IFD0", "THUMBNAIL", "COMMENT", "EXIF", "GPS", "INTEROP", "WINXP" };
            List<string> foundNames = new List<string>();
            if (ctx.HasAnyTag) foundNames.Add("ANY_TAG");
            for (int i = 0; i < orderNames.Length; i++)
            {
                string sn = orderNames[i];
                if (sn == "WINXP")
                {
                    if (res.WinXpRawList.Count > 0) foundNames.Add("WINXP");
                }
                else if (sn == "IFD0")
                {
                    ExifSection es;
                    if (ctx.HasIfd0Section || (ctx.SectionMap.TryGetValue(sn, out es) && es.Entries.Count > 0)) foundNames.Add("IFD0");
                }
                else
                {
                    ExifSection es;
                    if ((ctx.SectionMap.TryGetValue(sn, out es) && es.Entries.Count > 0) || (sn == "EXIF" && ctx.SeenSections.Contains("EXIF"))) foundNames.Add(sn);
                }
            }
            string sectionsFoundStr = string.Join(", ", foundNames.ToArray());
            res.SectionsFoundStr = sectionsFoundStr;

            // FILE section
            ExifSection fileSec = new ExifSection();
            fileSec.Name = "FILE";
            if (!string.IsNullOrEmpty(fileName))
            {
                fileSec.Entries.Add(MakeAsciiEntry("FileName", fileName));
            }
            fileSec.Entries.Add(MakeIntEntry("FileDateTime", fileDateTime));
            fileSec.Entries.Add(MakeIntEntry("FileSize", fileSize));
            fileSec.Entries.Add(MakeIntEntry("FileType", imgType));
            fileSec.Entries.Add(MakeAsciiEntry("MimeType", res.MimeType));
            fileSec.Entries.Add(MakeAsciiEntry("SectionsFound", sectionsFoundStr));

            // COMPUTED section
            ExifSection compSec = new ExifSection();
            compSec.Name = "COMPUTED";
            if (ctx.Width > 0 || ctx.Height > 0)
            {
                compSec.Entries.Add(MakeAsciiEntry("html", "width=\"" + ctx.Width + "\" height=\"" + ctx.Height + "\""));
                compSec.Entries.Add(MakeIntEntry("Height", ctx.Height));
                compSec.Entries.Add(MakeIntEntry("Width", ctx.Width));
            }
            compSec.Entries.Add(MakeIntEntry("IsColor", ctx.IsColor));
            if (res.HasByteOrder)
            {
                compSec.Entries.Add(MakeIntEntry("ByteOrderMotorola", res.ByteOrderMotorola ? 1L : 0L));
            }
            if (!string.IsNullOrEmpty(ctx.ApertureFNumber))
            {
                compSec.Entries.Add(MakeAsciiEntry("ApertureFNumber", ctx.ApertureFNumber));
            }
            if (ctx.HasCopyright)
            {
                compSec.Entries.Add(MakeAsciiEntry("Copyright", ctx.CopyrightFull));
                if (ctx.CopyrightEditor.Length > 0)
                {
                    compSec.Entries.Add(MakeAsciiEntry("Copyright.Photographer", ctx.CopyrightPhotog));
                    compSec.Entries.Add(MakeAsciiEntry("Copyright.Editor", ctx.CopyrightEditor));
                }
            }
            if (res.ThumbType != 0)
            {
                compSec.Entries.Add(MakeIntEntry("Thumbnail.FileType", res.ThumbType));
                compSec.Entries.Add(MakeAsciiEntry("Thumbnail.MimeType", res.ThumbMimeType));
            }

            // Assemble ordered sections
            res.Sections.Add(fileSec);
            res.Sections.Add(compSec);
            for (int i = 0; i < orderNames.Length; i++)
            {
                string sn = orderNames[i];
                if (sn == "WINXP") continue; // Handled by PS with mbstring decoding
                ExifSection es;
                if (ctx.SectionMap.TryGetValue(sn, out es) && es.Entries.Count > 0)
                {
                    res.Sections.Add(es);
                }
            }

            res.Ok = true;
            return res;
        }
    }
}
'@

if (-not ('AllPhp.ExifCore.ExifOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'exif' $script:ALLPhpExifCsCode
}
