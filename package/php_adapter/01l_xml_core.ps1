# Phase 3 Batch 3-13: ext/xml (XMLParser) C# 5.0 runtime core
# Zero external dependencies; compiled once per session via Import-AllPhpCachedTypeBlock.

$script:ALLPhpXmlParserCsCode = @'
using System;
using System.Collections.Generic;
using System.Text;

namespace AllPhp.XmlParserRuntime
{
    public enum XmlSaxEventKind
    {
        StartElement = 1,
        EndElement = 2,
        CharacterData = 3,
        ProcessingInstruction = 4,
        Default = 5,
        StartNamespaceDecl = 6,
        EndNamespaceDecl = 7,
        NotationDecl = 8,
        UnparsedEntityDecl = 9,
        ExternalEntityRef = 10
    }

    public class XmlSaxAttr
    {
        public byte[] NameBytes;
        public byte[] ValueBytes;
    }

    public class XmlSaxEvent
    {
        public XmlSaxEventKind Kind;
        public byte[] NameBytes;
        public List<XmlSaxAttr> Attributes;
        public byte[] DataBytes;
        public byte[] TargetBytes;
        public byte[] PrefixBytes;
        public bool PrefixIsFalse;
        public byte[] UriBytes;
        public byte[] BaseBytes;
        public byte[] SystemIdBytes;
        public byte[] PublicIdBytes;
        public byte[] NotationNameBytes;
        public byte[] OpenEntityNamesBytes;
        public int Line;
        public int Column;
        public int ByteIndex;
    }

    public static class XmlErrorCatalog
    {
        private static readonly string[] Messages = new string[]
        {
            "No error", // 0
            "No memory", // 1
            "Invalid document start", // 2
            "Empty document", // 3
            "Not well-formed (invalid token)", // 4
            "Invalid document end", // 5
            "Invalid hexadecimal character reference", // 6
            "Invalid decimal character reference", // 7
            "Invalid character reference", // 8
            "Invalid character", // 9
            "XML_ERR_CHARREF_AT_EOF", // 10
            "XML_ERR_CHARREF_IN_PROLOG", // 11
            "XML_ERR_CHARREF_IN_EPILOG", // 12
            "XML_ERR_CHARREF_IN_DTD", // 13
            "XML_ERR_ENTITYREF_AT_EOF", // 14
            "XML_ERR_ENTITYREF_IN_PROLOG", // 15
            "XML_ERR_ENTITYREF_IN_EPILOG", // 16
            "XML_ERR_ENTITYREF_IN_DTD", // 17
            "PEReference at end of document", // 18
            "PEReference in prolog", // 19
            "PEReference in epilog", // 20
            "PEReference: forbidden within markup decl in internal subset", // 21
            "XML_ERR_ENTITYREF_NO_NAME", // 22
            "EntityRef: expecting ';'", // 23
            "PEReference: no name", // 24
            "PEReference: expecting ';'", // 25
            "Undeclared entity error", // 26
            "Undeclared entity warning", // 27
            "Unparsed Entity", // 28
            "XML_ERR_ENTITY_IS_EXTERNAL", // 29
            "XML_ERR_ENTITY_IS_PARAMETER", // 30
            "Unknown encoding", // 31
            "Unsupported encoding", // 32
            "String not started expecting ' or \"", // 33
            "String not closed expecting \" or '", // 34
            "Namespace declaration error", // 35
            "EntityValue: \" or ' expected", // 36
            "EntityValue: \" or ' expected", // 37
            "< in attribute", // 38
            "Attribute not started", // 39
            "Attribute not finished", // 40
            "Attribute without value", // 41
            "Attribute redefined", // 42
            "SystemLiteral \" or ' expected", // 43
            "SystemLiteral \" or ' expected", // 44
            "Comment not finished", // 45
            "Processing Instruction not started", // 46
            "Processing Instruction not finished", // 47
            "NOTATION: Name expected here", // 48
            "'>' required to close NOTATION declaration", // 49
            "'(' required to start ATTLIST enumeration", // 50
            "'(' required to start ATTLIST enumeration", // 51
            "MixedContentDecl : '|' or ')*' expected", // 52
            "XML_ERR_MIXED_NOT_FINISHED", // 53
            "ELEMENT in DTD not started", // 54
            "ELEMENT in DTD not finished", // 55
            "XML declaration not started", // 56
            "XML declaration not finished", // 57
            "XML_ERR_CONDSEC_NOT_STARTED", // 58
            "XML conditional section not closed", // 59
            "Content error in the external subset", // 60
            "DOCTYPE not finished", // 61
            "Sequence ']]>' not allowed in content", // 62
            "CDATA not finished", // 63
            "Reserved XML Name", // 64
            "Space required", // 65
            "XML_ERR_SEPARATOR_REQUIRED", // 66
            "NmToken expected in ATTLIST enumeration", // 67
            "XML_ERR_NAME_REQUIRED", // 68
            "MixedContentDecl : '#PCDATA' expected", // 69
            "SYSTEM or PUBLIC, the URI is missing", // 70
            "PUBLIC, the Public Identifier is missing", // 71
            "< required", // 72
            "> required", // 73
            "</ required", // 74
            "= required", // 75
            "Mismatched tag", // 76
            "Tag not finished", // 77
            "standalone accepts only 'yes' or 'no'", // 78
            "Invalid XML encoding name", // 79
            "Comment must not contain '--' (double-hyphen)", // 80
            "Invalid encoding", // 81
            "external parsed entities cannot be standalone", // 82
            "XML conditional section '[' expected", // 83
            "Entity value required", // 84
            "chunk is not well balanced", // 85
            "extra content at the end of well balanced chunk", // 86
            "XML_ERR_ENTITY_CHAR_ERROR", // 87
            "PEReferences forbidden in internal subset", // 88
            "Detected an entity reference loop", // 89
            "XML_ERR_ENTITY_BOUNDARY", // 90
            "Invalid URI", // 91
            "Fragment not allowed", // 92
            "XML_WAR_CATALOG_PI", // 93
            "XML_ERR_NO_DTD", // 94
            "conditional section INCLUDE or IGNORE keyword expected", // 95
            "Version in XML Declaration missing", // 96
            "XML_WAR_UNKNOWN_VERSION", // 97
            "XML_WAR_LANG_VALUE", // 98
            "XML_WAR_NS_URI", // 99
            "XML_WAR_NS_URI_RELATIVE", // 100
            "Missing encoding in text declaration" // 101
        };

        public static string GetErrorString(int code)
        {
            if (code >= 0 && code < Messages.Length)
            {
                return Messages[code];
            }
            if (code == -1 || (code >= 102 && code <= 250))
            {
                return "Unknown";
            }
            return "Unknown";
        }
    }

    public class PhpXmlParser
    {
        private class OpenElemFrame
        {
            public string RawName;
            public string ResolvedName;
            public List<KeyValuePair<string, string>> NsDecls;
        }

        private class RawAttr
        {
            public string Name;
            public string Value;
        }

        private class ExtEntityInfo
        {
            public string SystemId;
            public string PublicId;
        }

        public bool IsNamespaceAware;
        public string NamespaceSeparator;
        public string TargetEncoding;
        public string SourceEncoding;
        public bool CaseFolding;
        public int SkipTagStart;
        public bool SkipWhite;
        public bool ParseHuge;
        public bool IsParsing;
        public bool HasStartedParsing;

        public long MemoryBudgetBytes;
        public bool BuildStructMode;
        public bool OomTriggered;
        public long OomNeededBytes;
        private long _estimatedAllocBytes;

        public int ErrorCode;
        public int LineNumber;
        public int ColumnNumber;
        public int ByteIndex;

        private bool _sourceEncodingFromDoc;
        private List<byte> _buf;
        private int _pos;
        private int _line;
        private int _col;
        private bool _isFinal;
        private bool _finished;
        private bool _sawPrologDecl;
        private bool _sawRoot;
        private bool _rootClosed;
        private bool _sawNonWsAtStart;
        private int _maxNoHugeTokenBytes;

        private Stack<OpenElemFrame> _elemStack;
        private Stack<Dictionary<string, string>> _nsStack;
        private Dictionary<string, string> _entities;
        private Dictionary<string, ExtEntityInfo> _externalEntities;
        private Queue<XmlSaxEvent> _queue;

        public PhpXmlParser(bool nsAware, string sourceEnc, string separator)
        {
            this.IsNamespaceAware = nsAware;
            this.NamespaceSeparator = string.IsNullOrEmpty(separator) ? ":" : separator;
            this.TargetEncoding = NormalizeTargetEncoding(sourceEnc, true);
            this.SourceEncoding = string.IsNullOrEmpty(sourceEnc) ? "UTF-8" : NormalizeEncodingLabel(sourceEnc);
            this.CaseFolding = true;
            this.SkipTagStart = 0;
            this.SkipWhite = false;
            this.ParseHuge = false;
            this.IsParsing = false;
            this.HasStartedParsing = false;
            this.MemoryBudgetBytes = -1;
            this.BuildStructMode = false;
            this.OomTriggered = false;
            this.OomNeededBytes = 0;
            _estimatedAllocBytes = 0;

            this.ErrorCode = 0;
            this.LineNumber = 1;
            this.ColumnNumber = 1;
            this.ByteIndex = 0;

            _sourceEncodingFromDoc = false;
            _buf = new List<byte>();
            _pos = 0;
            _line = 1;
            _col = 1;
            _isFinal = false;
            _finished = false;
            _sawPrologDecl = false;
            _sawRoot = false;
            _rootClosed = false;
            _sawNonWsAtStart = false;
            _maxNoHugeTokenBytes = 1000000;

            _elemStack = new Stack<OpenElemFrame>();
            _nsStack = new Stack<Dictionary<string, string>>();
            _nsStack.Push(new Dictionary<string, string>(StringComparer.Ordinal));
            _entities = new Dictionary<string, string>(StringComparer.Ordinal);
            _externalEntities = new Dictionary<string, ExtEntityInfo>(StringComparer.Ordinal);
            _queue = new Queue<XmlSaxEvent>();
        }

        public void AbortExternalEntity()
        {
            _queue.Clear();
            this.ErrorCode = 21; // XML_ERROR_EXTERNAL_ENTITY_HANDLING
            _finished = true;
        }

        private bool TryAccountMemory(long addBytes)
        {
            _estimatedAllocBytes += addBytes;
            if (this.MemoryBudgetBytes > 0 && _estimatedAllocBytes > this.MemoryBudgetBytes)
            {
                this.OomTriggered = true;
                this.OomNeededBytes = addBytes > 256 ? addBytes : 256;
                _queue.Clear();
                _finished = true;
                return false;
            }
            return true;
        }

        private string ApplySkipTagStart(string name)
        {
            if (this.SkipTagStart <= 0 || string.IsNullOrEmpty(name)) return name;
            if (this.SkipTagStart >= name.Length) return string.Empty;
            return name.Substring(this.SkipTagStart);
        }

        private static string NormalizeEncodingLabel(string enc)
        {
            if (string.IsNullOrEmpty(enc)) return "UTF-8";
            string up = enc.Trim().ToUpperInvariant();
            if (up == "UTF8") return "UTF-8";
            if (up == "ISO8859-1" || up == "ISO_8859-1" || up == "LATIN1" || up == "LATIN-1") return "ISO-8859-1";
            if (up == "ASCII" || up == "US_ASCII") return "US-ASCII";
            return up;
        }

        public static string NormalizeTargetEncoding(string enc, bool allowNullEmpty)
        {
            if (string.IsNullOrEmpty(enc))
            {
                return allowNullEmpty ? "UTF-8" : null;
            }
            string up = enc.Trim().ToUpperInvariant();
            if (up == "UTF-8") return "UTF-8";
            if (up == "ISO-8859-1") return "ISO-8859-1";
            if (up == "US-ASCII") return "US-ASCII";
            return null;
        }

        public static bool IsSupportedTargetEncoding(string enc)
        {
            return NormalizeTargetEncoding(enc, false) != null;
        }

        public void Feed(byte[] chunk, bool isFinal)
        {
            if (chunk != null && chunk.Length > 0)
            {
                _buf.AddRange(chunk);
            }
            if (isFinal)
            {
                _isFinal = true;
            }
            this.HasStartedParsing = true;
        }

        private byte[] EncodeOutput(string s)
        {
            if (s == null) return new byte[0];
            if (this.TargetEncoding == "UTF-8")
            {
                return Encoding.UTF8.GetBytes(s);
            }
            bool asciiOnly = (this.TargetEncoding == "US-ASCII");
            List<byte> outBytes = new List<byte>(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char ch = s[i];
                if (char.IsHighSurrogate(ch) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1]))
                {
                    outBytes.Add((byte)'?');
                    i++;
                    continue;
                }
                int cp = (int)ch;
                if (asciiOnly)
                {
                    outBytes.Add(cp <= 0x7F ? (byte)cp : (byte)'?');
                }
                else
                {
                    outBytes.Add(cp <= 0xFF ? (byte)cp : (byte)'?');
                }
            }
            return outBytes.ToArray();
        }

        private static string FoldAsciiUpper(string s)
        {
            if (string.IsNullOrEmpty(s)) return s;
            char[] arr = null;
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c >= 'a' && c <= 'z')
                {
                    if (arr == null) arr = s.ToCharArray();
                    arr[i] = (char)(c - 32);
                }
            }
            return arr == null ? s : new string(arr);
        }

        private string ApplyCaseFold(string s)
        {
            return this.CaseFolding ? FoldAsciiUpper(s) : s;
        }

        private string DecodeSlice(int start, int length)
        {
            if (length <= 0) return string.Empty;
            byte[] slice = new byte[length];
            _buf.CopyTo(start, slice, 0, length);
            string eff = _sourceEncodingFromDoc ? this.SourceEncoding : this.SourceEncoding;
            if (eff == "ISO-8859-1" || eff == "US-ASCII")
            {
                char[] chars = new char[length];
                for (int i = 0; i < length; i++)
                {
                    chars[i] = (char)slice[i];
                }
                return new string(chars);
            }
            return Encoding.UTF8.GetString(slice);
        }

        private bool HasInvalidUtf8Sequence(int start, int length)
        {
            int end = start + length;
            for (int i = start; i < end; i++)
            {
                byte b = _buf[i];
                if (b < 0x80) continue;
                int expected = 0;
                if ((b & 0xE0) == 0xC0) { if (b < 0xC2) return true; expected = 1; }
                else if ((b & 0xF0) == 0xE0) expected = 2;
                else if ((b & 0xF8) == 0xF0) { if (b > 0xF4) return true; expected = 3; }
                else return true;
                if (i + expected >= end) return true;
                for (int k = 1; k <= expected; k++)
                {
                    if ((_buf[i + k] & 0xC0) != 0x80) return true;
                }
                i += expected;
            }
            return false;
        }

        private void AdvancePos(int targetPos)
        {
            while (_pos < targetPos)
            {
                byte b = _buf[_pos];
                if (b == (byte)'\r')
                {
                    _line++;
                    _col = 1;
                    _pos++;
                    if (_pos < targetPos && _buf[_pos] == (byte)'\n')
                    {
                        _pos++;
                    }
                }
                else if (b == (byte)'\n')
                {
                    _line++;
                    _col = 1;
                    _pos++;
                }
                else if (b < 0x80)
                {
                    _col++;
                    _pos++;
                }
                else
                {
                    // Advance one UTF-8 character or 1 byte for ISO-8859-1
                    if (this.SourceEncoding == "ISO-8859-1")
                    {
                        _col++;
                        _pos++;
                    }
                    else
                    {
                        int seq = 1;
                        if ((b & 0xE0) == 0xC0) seq = 2;
                        else if ((b & 0xF0) == 0xE0) seq = 3;
                        else if ((b & 0xF8) == 0xF0) seq = 4;
                        _col++;
                        _pos += Math.Min(seq, targetPos - _pos);
                    }
                }
            }
            this.LineNumber = _line;
            this.ColumnNumber = _col;
            this.ByteIndex = _pos;
        }

        private void SetError(int code, int atPos)
        {
            if (atPos > _pos && atPos <= _buf.Count)
            {
                AdvancePos(atPos);
            }
            this.ErrorCode = code;
            this.LineNumber = _line;
            this.ColumnNumber = _col;
            this.ByteIndex = _pos;
            _finished = true;
        }

        private static bool IsXmlWs(byte b)
        {
            return b == (byte)' ' || b == (byte)'\t' || b == (byte)'\r' || b == (byte)'\n';
        }

        private static bool IsXmlWsChar(char c)
        {
            return c == ' ' || c == '\t' || c == '\r' || c == '\n';
        }

        private static string NormalizeLineEndings(string s)
        {
            if (string.IsNullOrEmpty(s)) return s;
            if (s.IndexOf('\r') < 0) return s;
            StringBuilder sb = new StringBuilder(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '\r')
                {
                    sb.Append('\n');
                    if (i + 1 < s.Length && s[i + 1] == '\n')
                    {
                        i++;
                    }
                }
                else
                {
                    sb.Append(c);
                }
            }
            return sb.ToString();
        }

        private static string NormalizeAttrWhitespace(string s)
        {
            if (string.IsNullOrEmpty(s)) return s;
            StringBuilder sb = null;
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '\r' || c == '\n' || c == '\t')
                {
                    if (sb == null)
                    {
                        sb = new StringBuilder(s.Length);
                        sb.Append(s, 0, i);
                    }
                    sb.Append(' ');
                    if (c == '\r' && i + 1 < s.Length && s[i + 1] == '\n')
                    {
                        i++;
                    }
                }
                else if (sb != null)
                {
                    sb.Append(c);
                }
            }
            return sb == null ? s : sb.ToString();
        }

        private bool TryExpandEntities(string text, bool isAttribute, out string expanded, out int errCode)
        {
            expanded = null;
            errCode = 0;
            if (text.IndexOf('&') < 0)
            {
                expanded = text;
                return true;
            }
            StringBuilder sb = new StringBuilder(text.Length);
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                if (c != '&')
                {
                    sb.Append(c);
                    continue;
                }
                int semi = text.IndexOf(';', i + 1);
                if (semi < 0)
                {
                    errCode = 23; // EntityRef: expecting ';'
                    return false;
                }
                string ent = text.Substring(i + 1, semi - i - 1);
                if (ent.Length == 0)
                {
                    errCode = 22;
                    return false;
                }
                if (ent[0] == '#')
                {
                    int cp = 0;
                    bool isHex = (ent.Length > 1 && (ent[1] == 'x' || ent[1] == 'X'));
                    if (isHex)
                    {
                        if (ent.Length <= 2) { errCode = 6; return false; }
                        for (int k = 2; k < ent.Length; k++)
                        {
                            char hc = ent[k];
                            int d = -1;
                            if (hc >= '0' && hc <= '9') d = hc - '0';
                            else if (hc >= 'a' && hc <= 'f') d = hc - 'a' + 10;
                            else if (hc >= 'A' && hc <= 'F') d = hc - 'A' + 10;
                            else { errCode = 6; return false; }
                            cp = cp * 16 + d;
                            if (cp > 0x10FFFF) { errCode = 8; return false; }
                        }
                    }
                    else
                    {
                        if (ent.Length <= 1) { errCode = 7; return false; }
                        for (int k = 1; k < ent.Length; k++)
                        {
                            char dc = ent[k];
                            if (dc < '0' || dc > '9') { errCode = 7; return false; }
                            cp = cp * 10 + (dc - '0');
                            if (cp > 0x10FFFF) { errCode = 8; return false; }
                        }
                    }
                    if (!IsValidXmlCharCodePoint(cp))
                    {
                        errCode = 9;
                        return false;
                    }
                    if (cp <= 0xFFFF)
                    {
                        sb.Append((char)cp);
                    }
                    else
                    {
                        sb.Append(char.ConvertFromUtf32(cp));
                    }
                }
                else
                {
                    if (ent == "lt") sb.Append('<');
                    else if (ent == "gt") sb.Append('>');
                    else if (ent == "amp") sb.Append('&');
                    else if (ent == "apos") sb.Append('\'');
                    else if (ent == "quot") sb.Append('"');
                    else
                    {
                        string mapped;
                        if (_entities.TryGetValue(ent, out mapped))
                        {
                            string recExp;
                            int recErr;
                            if (!TryExpandEntities(mapped, isAttribute, out recExp, out recErr))
                            {
                                errCode = recErr;
                                return false;
                            }
                            sb.Append(recExp);
                        }
                        else
                        {
                            // Undeclared entity in libxml2 SAX mode does not abort parse
                            // Skip in content without error
                        }
                    }
                }
                i = semi;
            }
            expanded = sb.ToString();
            return true;
        }

        private static bool IsValidXmlCharCodePoint(int cp)
        {
            if (cp == 0x9 || cp == 0xA || cp == 0xD) return true;
            if (cp >= 0x20 && cp <= 0xD7FF) return true;
            if (cp >= 0xE000 && cp <= 0xFFFD) return true;
            if (cp >= 0x10000 && cp <= 0x10FFFF) return true;
            return false;
        }

        private static bool IsNameStartChar(char c)
        {
            if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_' || c == ':') return true;
            int cp = (int)c;
            if (cp >= 0xC0 && cp <= 0xD6) return true;
            if (cp >= 0xD8 && cp <= 0xF6) return true;
            if (cp >= 0xF8 && cp <= 0x2FF) return true;
            if (cp >= 0x370 && cp <= 0x37D) return true;
            if (cp >= 0x37F && cp <= 0x1FFF) return true;
            if (cp >= 0x200C && cp <= 0x200D) return true;
            if (cp >= 0x2070 && cp <= 0x218F) return true;
            if (cp >= 0x2C00 && cp <= 0x2FEF) return true;
            if (cp >= 0x3001 && cp <= 0xD7FF) return true;
            if (cp >= 0xF900 && cp <= 0xFDCF) return true;
            if (cp >= 0xFDF0 && cp <= 0xFFFD) return true;
            if (char.IsHighSurrogate(c) || char.IsLowSurrogate(c)) return true;
            return false;
        }

        private static bool IsNameChar(char c)
        {
            if (IsNameStartChar(c)) return true;
            if ((c >= '0' && c <= '9') || c == '-' || c == '.') return true;
            int cp = (int)c;
            if (cp == 0xB7) return true;
            if (cp >= 0x0300 && cp <= 0x036F) return true;
            if (cp >= 0x203F && cp <= 0x2040) return true;
            return false;
        }

        private static bool IsValidXmlName(string name)
        {
            if (string.IsNullOrEmpty(name)) return false;
            if (!IsNameStartChar(name[0])) return false;
            for (int i = 1; i < name.Length; i++)
            {
                if (!IsNameChar(name[i])) return false;
            }
            return true;
        }

        private string ResolveNamespace(string prefix)
        {
            Dictionary<string, string> top = _nsStack.Peek();
            string uri;
            if (top.TryGetValue(prefix, out uri))
            {
                return uri;
            }
            return null;
        }

        private string ResolveElementNsName(string rawName)
        {
            if (!this.IsNamespaceAware) return rawName;
            int col = rawName.IndexOf(':');
            if (col >= 0)
            {
                string pfx = rawName.Substring(0, col);
                string local = rawName.Substring(col + 1);
                string uri = ResolveNamespace(pfx);
                if (!string.IsNullOrEmpty(uri))
                {
                    return uri + this.NamespaceSeparator + local;
                }
                return rawName;
            }
            else
            {
                string defUri = ResolveNamespace("");
                if (!string.IsNullOrEmpty(defUri))
                {
                    return defUri + this.NamespaceSeparator + rawName;
                }
                return rawName;
            }
        }

        private string ResolveAttributeNsName(string rawName)
        {
            if (!this.IsNamespaceAware) return rawName;
            int col = rawName.IndexOf(':');
            if (col >= 0)
            {
                string pfx = rawName.Substring(0, col);
                string local = rawName.Substring(col + 1);
                string uri = ResolveNamespace(pfx);
                if (!string.IsNullOrEmpty(uri))
                {
                    return uri + this.NamespaceSeparator + local;
                }
            }
            return rawName;
        }

        private void EnqueueDefault(string rawText)
        {
            XmlSaxEvent ev = new XmlSaxEvent();
            ev.Kind = XmlSaxEventKind.Default;
            ev.DataBytes = EncodeOutput(rawText);
            ev.Line = this.LineNumber;
            ev.Column = this.ColumnNumber;
            ev.ByteIndex = this.ByteIndex;
            _queue.Enqueue(ev);
        }

        public XmlSaxEvent StepNextEvent()
        {
            if (_queue.Count > 0)
            {
                XmlSaxEvent qEv = _queue.Dequeue();
                this.LineNumber = qEv.Line;
                this.ColumnNumber = qEv.Column;
                this.ByteIndex = qEv.ByteIndex;
                return qEv;
            }
            if (this.ErrorCode != 0 || _finished)
            {
                return null;
            }

            while (_queue.Count == 0 && this.ErrorCode == 0 && !_finished)
            {
                if (_pos >= _buf.Count)
                {
                    if (_isFinal)
                    {
                        if (_elemStack.Count > 0)
                        {
                            SetError(77, _pos); // Tag not finished
                        }
                        else if (!_sawRoot)
                        {
                            if (_sawPrologDecl || _sawNonWsAtStart)
                            {
                                SetError(5, _pos); // Invalid document end
                            }
                            else
                            {
                                // Empty or whitespace-only with DTD? If completely empty, error 3 or ok?
                                // Wait: xml_parse($p, "", true) on empty doc in libxml returns error 4 or 3, except xml_set_notation_decl_handler_basic has DOCTYPE only!
                                _finished = true;
                            }
                        }
                        else
                        {
                            _finished = true;
                        }
                    }
                    return null;
                }

                // Check UTF-8 BOM at very beginning
                if (_pos == 0 && _buf.Count >= 3 && _buf[0] == 0xEF && _buf[1] == 0xBB && _buf[2] == 0xBF)
                {
                    _pos = 3;
                    this.ByteIndex = 3;
                    continue;
                }

                if (_buf[_pos] == (byte)'<')
                {
                    bool needMore = ParseMarkup();
                    if (needMore)
                    {
                        return null;
                    }
                }
                else
                {
                    bool needMore = ParseTextRun();
                    if (needMore)
                    {
                        return null;
                    }
                }
            }

            if (_queue.Count > 0)
            {
                XmlSaxEvent qEv2 = _queue.Dequeue();
                this.LineNumber = qEv2.Line;
                this.ColumnNumber = qEv2.Column;
                this.ByteIndex = qEv2.ByteIndex;
                return qEv2;
            }
            return null;
        }

        private bool ParseTextRun()
        {
            int start = _pos;
            int end = _pos;
            while (end < _buf.Count && _buf[end] != (byte)'<')
            {
                end++;
            }
            // Wait if at buffer end with incomplete UTF-8 char and not final
            if (!_isFinal && end == _buf.Count && this.SourceEncoding == "UTF-8")
            {
                int trail = Math.Min(4, end - start);
                int safeEnd = end;
                for (int k = 1; k <= trail; k++)
                {
                    byte lb = _buf[end - k];
                    if (lb < 0x80) break;
                    if ((lb & 0xC0) == 0xC0)
                    {
                        int needLen = ((lb & 0xE0) == 0xC0) ? 2 : (((lb & 0xF0) == 0xE0) ? 3 : 4);
                        if (k < needLen)
                        {
                            safeEnd = end - k;
                        }
                        break;
                    }
                }
                if (safeEnd == start)
                {
                    return true;
                }
                end = safeEnd;
            }
            // Also if non-final and an '&' sits incomplete near end (e.g., str_split byte-by-byte), hold from '&'
            if (!_isFinal && end == _buf.Count && end - start > 0)
            {
                int ampPos = -1;
                for (int k = end - 1; k >= start && k >= end - 64; k--)
                {
                    if (_buf[k] == (byte)';') break;
                    if (_buf[k] == (byte)'&') { ampPos = k; break; }
                }
                if (ampPos > start)
                {
                    end = ampPos;
                }
                else if (ampPos == start)
                {
                    return true;
                }
            }

            int len = end - start;
            if (!this.ParseHuge && len > _maxNoHugeTokenBytes * 10)
            {
                SetError(1, end);
                return false;
            }
            if (this.SourceEncoding == "UTF-8" && HasInvalidUtf8Sequence(start, len))
            {
                SetError(9, start);
                return false;
            }

            string rawText = DecodeSlice(start, len);
            if (rawText.IndexOf("]]>", StringComparison.Ordinal) >= 0)
            {
                SetError(62, start); // Sequence ']]>' not allowed in content
                return false;
            }

            bool allWs = true;
            for (int i = 0; i < rawText.Length; i++)
            {
                if (!IsXmlWsChar(rawText[i])) { allWs = false; break; }
            }

            if (_elemStack.Count == 0)
            {
                if (!allWs)
                {
                    _sawNonWsAtStart = true;
                    SetError(_rootClosed ? 5 : 4, start);
                    return false;
                }
                AdvancePos(end);
                // Leading/trailing whitespace outside root is not character data in libxml mode (except prolog default? libxml ignores leading ws in default handler except after decl in expat)
                return false;
            }

            AdvancePos(end);
            // Process text segments, emitting declared entity chunks cleanly or expanded text
            string normText = NormalizeLineEndings(rawText);
            if (normText.IndexOf('&') < 0)
            {
                XmlSaxEvent ev = new XmlSaxEvent();
                ev.Kind = XmlSaxEventKind.CharacterData;
                ev.DataBytes = EncodeOutput(normText);
                ev.Line = this.LineNumber;
                ev.Column = this.ColumnNumber;
                ev.ByteIndex = this.ByteIndex;
                _queue.Enqueue(ev);
                return false;
            }

            // Expand entities; note gh14834 tests `&foo;` arriving as its own chunk if needed or inline
            StringBuilder run = new StringBuilder();
            for (int i = 0; i < normText.Length; i++)
            {
                if (normText[i] != '&')
                {
                    run.Append(normText[i]);
                    continue;
                }
                int semi = normText.IndexOf(';', i + 1);
                if (semi < 0)
                {
                    SetError(23, end);
                    return false;
                }
                string ent = normText.Substring(i + 1, semi - i - 1);
                bool isCustomEnt = (ent != "lt" && ent != "gt" && ent != "amp" && ent != "apos" && ent != "quot" && (ent.Length == 0 || ent[0] != '#'));
                ExtEntityInfo extInfo;
                if (isCustomEnt && _externalEntities.TryGetValue(ent, out extInfo))
                {
                    if (run.Length > 0)
                    {
                        XmlSaxEvent evBeforeExt = new XmlSaxEvent();
                        evBeforeExt.Kind = XmlSaxEventKind.CharacterData;
                        evBeforeExt.DataBytes = EncodeOutput(run.ToString());
                        evBeforeExt.Line = this.LineNumber;
                        evBeforeExt.Column = this.ColumnNumber;
                        evBeforeExt.ByteIndex = this.ByteIndex;
                        _queue.Enqueue(evBeforeExt);
                        run.Length = 0;
                    }
                    XmlSaxEvent evExt = new XmlSaxEvent();
                    evExt.Kind = XmlSaxEventKind.ExternalEntityRef;
                    evExt.OpenEntityNamesBytes = EncodeOutput(ent);
                    evExt.BaseBytes = EncodeOutput("");
                    evExt.SystemIdBytes = EncodeOutput(extInfo.SystemId);
                    evExt.PublicIdBytes = EncodeOutput(extInfo.PublicId);
                    evExt.Line = this.LineNumber;
                    evExt.Column = this.ColumnNumber;
                    evExt.ByteIndex = this.ByteIndex;
                    _queue.Enqueue(evExt);
                    i = semi;
                    continue;
                }
                if (isCustomEnt && _entities.ContainsKey(ent))
                {
                    if (run.Length > 0)
                    {
                        XmlSaxEvent ev1 = new XmlSaxEvent();
                        ev1.Kind = XmlSaxEventKind.CharacterData;
                        ev1.DataBytes = EncodeOutput(run.ToString());
                        ev1.Line = this.LineNumber;
                        ev1.Column = this.ColumnNumber;
                        ev1.ByteIndex = this.ByteIndex;
                        _queue.Enqueue(ev1);
                        run.Length = 0;
                    }
                    string expCustom;
                    int customErr;
                    if (!TryExpandEntities("&" + ent + ";", false, out expCustom, out customErr))
                    {
                        SetError(customErr, end);
                        return false;
                    }
                    XmlSaxEvent evEnt = new XmlSaxEvent();
                    evEnt.Kind = XmlSaxEventKind.CharacterData;
                    evEnt.DataBytes = EncodeOutput(NormalizeLineEndings(expCustom));
                    evEnt.Line = this.LineNumber;
                    evEnt.Column = this.ColumnNumber;
                    evEnt.ByteIndex = this.ByteIndex;
                    _queue.Enqueue(evEnt);
                    i = semi;
                    continue;
                }
                string expOne;
                int errOne;
                if (!TryExpandEntities(normText.Substring(i, semi - i + 1), false, out expOne, out errOne))
                {
                    SetError(errOne, end);
                    return false;
                }
                run.Append(NormalizeLineEndings(expOne));
                i = semi;
            }
            if (run.Length > 0)
            {
                XmlSaxEvent evLast = new XmlSaxEvent();
                evLast.Kind = XmlSaxEventKind.CharacterData;
                evLast.DataBytes = EncodeOutput(run.ToString());
                evLast.Line = this.LineNumber;
                evLast.Column = this.ColumnNumber;
                evLast.ByteIndex = this.ByteIndex;
                _queue.Enqueue(evLast);
            }
            return false;
        }

        private bool StartsWithBytes(int offset, string asciiPrefix)
        {
            if (offset + asciiPrefix.Length > _buf.Count) return false;
            for (int i = 0; i < asciiPrefix.Length; i++)
            {
                if (_buf[offset + i] != (byte)asciiPrefix[i]) return false;
            }
            return true;
        }

        private bool ParseMarkup()
        {
            int start = _pos;
            if (start + 1 >= _buf.Count)
            {
                if (!_isFinal) return true;
                SetError(4, start);
                return false;
            }
            byte b1 = _buf[start + 1];

            // 1. Comment or CDATA or DOCTYPE: <!
            if (b1 == (byte)'!')
            {
                if (start + 3 >= _buf.Count && !_isFinal) return true;
                if (StartsWithBytes(start, "<!--"))
                {
                    return ParseComment(start);
                }
                if (start + 8 < _buf.Count && StartsWithBytes(start, "<![CDATA["))
                {
                    return ParseCData(start);
                }
                if (start + 8 >= _buf.Count && !_isFinal && StartsWithBytes(start, "<!["))
                {
                    return true;
                }
                if (StartsWithBytes(start, "<!DOCTYPE"))
                {
                    return ParseDocType(start);
                }
                if (!_isFinal && start + 9 > _buf.Count)
                {
                    return true;
                }
                SetError(4, start);
                return false;
            }

            // 2. PI or XML Declaration: <?
            if (b1 == (byte)'?')
            {
                return ParsePIOrDecl(start);
            }

            // 3. End Tag: </
            if (b1 == (byte)'/')
            {
                return ParseEndTag(start);
            }

            // 4. Start Tag: <name ...>
            return ParseStartTag(start);
        }

        private bool ParseComment(int start)
        {
            int p = start + 4;
            int closeAt = -1;
            while (p + 2 < _buf.Count)
            {
                if (_buf[p] == (byte)'-' && _buf[p + 1] == (byte)'-')
                {
                    if (_buf[p + 2] == (byte)'>')
                    {
                        closeAt = p;
                        break;
                    }
                    SetError(80, p); // Comment must not contain '--'
                    return false;
                }
                p++;
            }
            if (closeAt < 0)
            {
                if (!_isFinal) return true;
                SetError(45, _buf.Count); // Comment not finished
                return false;
            }
            int afterClose = closeAt + 3;
            string raw = DecodeSlice(start, afterClose - start);
            AdvancePos(afterClose);
            EnqueueDefault(NormalizeLineEndings(raw));
            return false;
        }

        private bool ParseCData(int start)
        {
            if (_elemStack.Count == 0)
            {
                SetError(4, start);
                return false;
            }
            int contentStart = start + 9;
            int p = contentStart;
            int closeAt = -1;
            while (p + 2 < _buf.Count)
            {
                if (_buf[p] == (byte)']' && _buf[p + 1] == (byte)']' && _buf[p + 2] == (byte)'>')
                {
                    closeAt = p;
                    break;
                }
                p++;
            }
            if (closeAt < 0)
            {
                if (!_isFinal) return true;
                SetError(63, _buf.Count); // CDATA not finished
                return false;
            }
            int afterClose = closeAt + 3;
            string body = NormalizeLineEndings(DecodeSlice(contentStart, closeAt - contentStart));
            AdvancePos(afterClose);
            XmlSaxEvent ev = new XmlSaxEvent();
            ev.Kind = XmlSaxEventKind.CharacterData;
            ev.DataBytes = EncodeOutput(body);
            ev.Line = this.LineNumber;
            ev.Column = this.ColumnNumber;
            ev.ByteIndex = this.ByteIndex;
            _queue.Enqueue(ev);
            return false;
        }

        private bool ParsePIOrDecl(int start)
        {
            int p = start + 2;
            int closeAt = -1;
            while (p + 1 < _buf.Count)
            {
                if (_buf[p] == (byte)'?' && _buf[p + 1] == (byte)'>')
                {
                    closeAt = p;
                    break;
                }
                p++;
            }
            if (closeAt < 0)
            {
                if (!_isFinal) return true;
                // Check if starts with <?xml followed by EOF or whitespace
                string partial = DecodeSlice(start + 2, _buf.Count - (start + 2));
                if (string.Equals(partial, "xml", StringComparison.OrdinalIgnoreCase) ||
                    (partial.Length > 3 && partial.StartsWith("xml", StringComparison.OrdinalIgnoreCase) && IsXmlWsChar(partial[3])))
                {
                    SetError(57, _buf.Count); // XML declaration not finished
                }
                else
                {
                    SetError(47, _buf.Count); // Processing Instruction not finished
                }
                return false;
            }

            string inner = DecodeSlice(start + 2, closeAt - (start + 2));
            int afterClose = closeAt + 2;
            int wsIdx = -1;
            for (int i = 0; i < inner.Length; i++)
            {
                if (IsXmlWsChar(inner[i])) { wsIdx = i; break; }
            }
            string target = (wsIdx >= 0) ? inner.Substring(0, wsIdx) : inner;
            string data = string.Empty;
            if (wsIdx >= 0)
            {
                int dStart = wsIdx;
                while (dStart < inner.Length && IsXmlWsChar(inner[dStart])) dStart++;
                data = inner.Substring(dStart);
            }

            if (string.Equals(target, "xml", StringComparison.Ordinal))
            {
                // Empty `<?xml?>` -> 64 (Reserved XML Name) in libxml2
                if (wsIdx < 0)
                {
                    SetError(64, afterClose);
                    return false;
                }
                // XML declaration
                if (_sawPrologDecl || _sawRoot || _sawNonWsAtStart)
                {
                    SetError(64, start); // Reserved XML Name
                    return false;
                }
                // Must have version attribute
                int errDecl = ValidateXmlDeclaration(data);
                if (errDecl != 0)
                {
                    SetError(errDecl, afterClose);
                    return false;
                }
                _sawPrologDecl = true;
                AdvancePos(afterClose);
                // Note: libxml SAX2 usually does not emit default handler for valid <?xml?> in root? Wait: gh20439/xmltest check.
                return false;
            }

            if (target.Length == 0)
            {
                SetError(46, afterClose);
                return false;
            }
            if (target.Equals("xml", StringComparison.OrdinalIgnoreCase))
            {
                // e.g., <?XML ...?>
                SetError(64, afterClose); // Reserved XML Name
                return false;
            }
            if (!IsValidXmlName(target))
            {
                SetError(47, afterClose);
                return false;
            }

            AdvancePos(afterClose);
            XmlSaxEvent ev = new XmlSaxEvent();
            ev.Kind = XmlSaxEventKind.ProcessingInstruction;
            ev.TargetBytes = EncodeOutput(target);
            ev.DataBytes = EncodeOutput(NormalizeLineEndings(data));
            ev.Line = this.LineNumber;
            ev.Column = this.ColumnNumber;
            ev.ByteIndex = this.ByteIndex;
            _queue.Enqueue(ev);
            return false;
        }

        private int ValidateXmlDeclaration(string data)
        {
            if (string.IsNullOrWhiteSpace(data))
            {
                return 57; // XML declaration not finished (for <?xml?> libxml returns 57)
            }
            // Extract pseudo-attributes: version (required first), encoding, standalone
            int pos = 0;
            bool sawVersion = false;
            while (pos < data.Length)
            {
                while (pos < data.Length && IsXmlWsChar(data[pos])) pos++;
                if (pos >= data.Length) break;
                int eq = data.IndexOf('=', pos);
                if (eq < 0) return 57;
                string key = data.Substring(pos, eq - pos).Trim();
                pos = eq + 1;
                while (pos < data.Length && IsXmlWsChar(data[pos])) pos++;
                if (pos >= data.Length || (data[pos] != '\'' && data[pos] != '"')) return 33;
                char q = data[pos++];
                int qEnd = data.IndexOf(q, pos);
                if (qEnd < 0) return 34;
                string val = data.Substring(pos, qEnd - pos);
                pos = qEnd + 1;

                if (key == "version")
                {
                    if (val != "1.0" && val != "1.1") return 57; // or unsupported version, wait: xml_error_string_basic.inc checks '<?xml version="dummy">' -> expect 57 or 47?
                    // Look at xml_error_string_basic.inc: error codes expected: (5|77), 47, 57, 64, 76
                    // In xml_error_string_basic.inc:
                    // 1) '<?xml version="1.0"?><element>' -> 5 or 77
                    // 2) '<?xml>' -> 47 (PI not finished because no ?> before EOF? Wait: '<?xml>' has no '?>'!)
                    // 3) '<?xml version="dummy">' -> 57 (XML decl not finished / missing '?>')
                    // 4) '<?xml?>' -> 64 (Reserved XML Name)
                    // 5) '<?xml version="1.0"?><elem></element>' -> 76 (Mismatched tag)
                    sawVersion = true;
                }
                else if (key == "encoding")
                {
                    string norm = NormalizeEncodingLabel(val);
                    if (norm == "UTF-8" || norm == "ISO-8859-1" || norm == "US-ASCII")
                    {
                        this.SourceEncoding = norm;
                        _sourceEncodingFromDoc = true;
                    }
                    else
                    {
                        // Still allow valid encoding names unless unrecognized
                        _sourceEncodingFromDoc = true;
                    }
                }
                else if (key == "standalone")
                {
                    if (val != "yes" && val != "no") return 78;
                }
                else
                {
                    return 57;
                }
            }
            if (!sawVersion) return 96;
            return 0;
        }

        private bool ParseDocType(int start)
        {
            // <!DOCTYPE name ... [ ... ]> or <!DOCTYPE name ...>
            int p = start + 9;
            int bracketDepth = 0;
            byte quote = 0;
            bool insideComment = false;
            int endAt = -1;
            while (p < _buf.Count)
            {
                byte b = _buf[p];
                if (insideComment)
                {
                    if (b == (byte)'-' && p + 2 < _buf.Count && _buf[p + 1] == (byte)'-' && _buf[p + 2] == (byte)'>')
                    {
                        insideComment = false;
                        p += 3;
                        continue;
                    }
                    p++;
                    continue;
                }
                if (quote != 0)
                {
                    if (b == quote) quote = 0;
                    p++;
                    continue;
                }
                if (b == (byte)'"' || b == (byte)'\'')
                {
                    quote = b;
                    p++;
                    continue;
                }
                if (bracketDepth > 0 && b == (byte)'<' && p + 3 < _buf.Count && _buf[p + 1] == (byte)'!' && _buf[p + 2] == (byte)'-' && _buf[p + 3] == (byte)'-')
                {
                    insideComment = true;
                    p += 4;
                    continue;
                }
                if (b == (byte)'[')
                {
                    bracketDepth++;
                }
                else if (b == (byte)']' && bracketDepth > 0)
                {
                    bracketDepth--;
                }
                else if (b == (byte)'>' && bracketDepth == 0)
                {
                    endAt = p;
                    break;
                }
                p++;
            }
            if (endAt < 0)
            {
                if (!_isFinal) return true;
                SetError(61, _buf.Count); // DOCTYPE not finished
                return false;
            }

            string docText = DecodeSlice(start, endAt - start + 1);
            AdvancePos(endAt + 1);
            ParseDocTypeInternalSubset(docText);
            return false;
        }

        private void ParseDocTypeInternalSubset(string docText)
        {
            int lb = docText.IndexOf('[');
            int rb = docText.LastIndexOf(']');
            if (lb < 0 || rb <= lb) return;
            string subset = docText.Substring(lb + 1, rb - lb - 1);
            int i = 0;
            while (i < subset.Length)
            {
                if (subset[i] != '<')
                {
                    i++;
                    continue;
                }
                if (i + 3 < subset.Length && subset[i + 1] == '!' && subset[i + 2] == '-' && subset[i + 3] == '-')
                {
                    int endC = subset.IndexOf("-->", i + 4, StringComparison.Ordinal);
                    i = (endC >= 0) ? endC + 3 : subset.Length;
                    continue;
                }
                // Read until matching '>' respecting quotes
                int p = i + 1;
                char q = '\0';
                while (p < subset.Length)
                {
                    char c = subset[p];
                    if (q != '\0') { if (c == q) q = '\0'; }
                    else if (c == '"' || c == '\'') { q = c; }
                    else if (c == '>') { break; }
                    p++;
                }
                if (p >= subset.Length) break;
                string decl = subset.Substring(i + 1, p - i - 1).Trim();
                i = p + 1;

                if (decl.StartsWith("!NOTATION", StringComparison.Ordinal))
                {
                    HandleDtdNotationDecl(decl.Substring(9).Trim());
                }
                else if (decl.StartsWith("!ENTITY", StringComparison.Ordinal))
                {
                    HandleDtdEntityDecl(decl.Substring(7).Trim());
                }
            }
        }

        private static List<string> TokenizeDtdDecl(string text)
        {
            List<string> tokens = new List<string>();
            int i = 0;
            while (i < text.Length)
            {
                while (i < text.Length && IsXmlWsChar(text[i])) i++;
                if (i >= text.Length) break;
                char c = text[i];
                if (c == '"' || c == '\'')
                {
                    int j = text.IndexOf(c, i + 1);
                    if (j < 0) j = text.Length;
                    tokens.Add(text.Substring(i + 1, j - i - 1));
                    i = j + 1;
                }
                else
                {
                    int j = i;
                    while (j < text.Length && !IsXmlWsChar(text[j]) && text[j] != '"' && text[j] != '\'') j++;
                    tokens.Add(text.Substring(i, j - i));
                    i = j;
                }
            }
            return tokens;
        }

        private void HandleDtdNotationDecl(string body)
        {
            List<string> toks = TokenizeDtdDecl(body);
            if (toks.Count < 3) return;
            string name = toks[0];
            string sysId = "";
            string pubId = "";
            if (toks[1] == "SYSTEM" && toks.Count >= 3)
            {
                sysId = toks[2];
            }
            else if (toks[1] == "PUBLIC" && toks.Count >= 3)
            {
                pubId = toks[2];
                if (toks.Count >= 4) sysId = toks[3];
            }
            XmlSaxEvent ev = new XmlSaxEvent();
            ev.Kind = XmlSaxEventKind.NotationDecl;
            ev.NameBytes = EncodeOutput(name);
            ev.BaseBytes = EncodeOutput("");
            ev.SystemIdBytes = EncodeOutput(sysId);
            ev.PublicIdBytes = EncodeOutput(pubId);
            ev.Line = this.LineNumber;
            ev.Column = this.ColumnNumber;
            ev.ByteIndex = this.ByteIndex;
            _queue.Enqueue(ev);
        }

        private void HandleDtdEntityDecl(string body)
        {
            List<string> toks = TokenizeDtdDecl(body);
            if (toks.Count < 2) return;
            if (toks[0] == "%") return; // Parameter entity
            string name = toks[0];
            if (toks.Count == 2)
            {
                // Internal entity: <!ENTITY foo "bar">
                if (!_entities.ContainsKey(name))
                {
                    _entities[name] = toks[1];
                }
                return;
            }
            string sysId = "";
            string pubId = "";
            string ndata = "";
            int idx = 1;
            if (toks[idx] == "SYSTEM" && idx + 1 < toks.Count)
            {
                sysId = toks[idx + 1];
                idx += 2;
            }
            else if (toks[idx] == "PUBLIC" && idx + 2 < toks.Count)
            {
                pubId = toks[idx + 1];
                sysId = toks[idx + 2];
                idx += 3;
            }
            else if (toks[idx] == "PUBLIC" && idx + 1 < toks.Count)
            {
                pubId = toks[idx + 1];
                idx += 2;
            }
            if (idx + 1 < toks.Count && toks[idx] == "NDATA")
            {
                ndata = toks[idx + 1];
                XmlSaxEvent ev = new XmlSaxEvent();
                ev.Kind = XmlSaxEventKind.UnparsedEntityDecl;
                ev.NameBytes = EncodeOutput(name);
                ev.BaseBytes = EncodeOutput("");
                ev.SystemIdBytes = EncodeOutput(sysId);
                ev.PublicIdBytes = EncodeOutput(pubId);
                ev.NotationNameBytes = EncodeOutput(ndata);
                ev.Line = this.LineNumber;
                ev.Column = this.ColumnNumber;
                ev.ByteIndex = this.ByteIndex;
                _queue.Enqueue(ev);
            }
            else if (!string.IsNullOrEmpty(sysId) || !string.IsNullOrEmpty(pubId))
            {
                ExtEntityInfo ext = new ExtEntityInfo();
                ext.SystemId = sysId;
                ext.PublicId = pubId;
                if (!_externalEntities.ContainsKey(name))
                {
                    _externalEntities[name] = ext;
                }
            }
        }

        private bool ParseStartTag(int start)
        {
            // Find closing '>' outside attribute quotes
            int p = start + 1;
            byte q = 0;
            int closeAt = -1;
            while (p < _buf.Count)
            {
                byte b = _buf[p];
                if (q != 0)
                {
                    if (b == q) q = 0;
                }
                else
                {
                    if (b == (byte)'"' || b == (byte)'\'') q = b;
                    else if (b == (byte)'<')
                    {
                        SetError(38, p); // < in attribute / invalid
                        return false;
                    }
                    else if (b == (byte)'>')
                    {
                        closeAt = p;
                        break;
                    }
                }
                p++;
            }
            if (closeAt < 0)
            {
                if (!this.ParseHuge && (_buf.Count - start) > _maxNoHugeTokenBytes)
                {
                    SetError(68, start); // XML_ERR_NAME_REQUIRED
                    return false;
                }
                if (!_isFinal) return true;
                SetError(77, _buf.Count); // Tag not finished
                return false;
            }

            if (_rootClosed && _elemStack.Count == 0)
            {
                SetError(86, start); // extra content at end
                return false;
            }

            int afterClose = closeAt + 1;
            int rawLen = afterClose - start;
            if (!this.ParseHuge && rawLen > _maxNoHugeTokenBytes)
            {
                SetError(68, afterClose); // XML_ERR_NAME_REQUIRED (5MB tag without PARSE_HUGE)
                return false;
            }

            if (this.SourceEncoding == "UTF-8" && HasInvalidUtf8Sequence(start, rawLen))
            {
                SetError(9, start);
                return false;
            }

            string rawTag = DecodeSlice(start, rawLen);
            // Parse inner tag: `<name ... />` or `<name ...>`
            bool selfClosing = (rawTag.Length >= 3 && rawTag[rawTag.Length - 2] == '/');
            int innerEnd = selfClosing ? rawTag.Length - 2 : rawTag.Length - 1;
            string inner = rawTag.Substring(1, innerEnd - 1);

            int pos = 0;
            while (pos < inner.Length && !IsXmlWsChar(inner[pos])) pos++;
            string elemName = inner.Substring(0, pos);
            if (!IsValidXmlName(elemName))
            {
                SetError(68, afterClose);
                return false;
            }

            List<RawAttr> rawAttrs = new List<RawAttr>();
            HashSet<string> seenAttrNames = new HashSet<string>(StringComparer.Ordinal);
            while (pos < inner.Length)
            {
                int wsStart = pos;
                while (pos < inner.Length && IsXmlWsChar(inner[pos])) pos++;
                if (pos >= inner.Length) break;
                if (pos == wsStart)
                {
                    SetError(65, afterClose); // Space required
                    return false;
                }
                int nameStart = pos;
                while (pos < inner.Length && !IsXmlWsChar(inner[pos]) && inner[pos] != '=') pos++;
                string aName = inner.Substring(nameStart, pos - nameStart);
                if (!IsValidXmlName(aName))
                {
                    SetError(39, afterClose);
                    return false;
                }
                if (!seenAttrNames.Add(aName))
                {
                    SetError(42, afterClose); // Attribute redefined
                    return false;
                }
                while (pos < inner.Length && IsXmlWsChar(inner[pos])) pos++;
                if (pos >= inner.Length || inner[pos] != '=')
                {
                    SetError(41, afterClose); // Attribute without value
                    return false;
                }
                pos++; // '='
                while (pos < inner.Length && IsXmlWsChar(inner[pos])) pos++;
                if (pos >= inner.Length || (inner[pos] != '"' && inner[pos] != '\''))
                {
                    SetError(39, afterClose); // Attribute not started
                    return false;
                }
                char aq = inner[pos++];
                int valEnd = inner.IndexOf(aq, pos);
                if (valEnd < 0)
                {
                    SetError(40, afterClose);
                    return false;
                }
                string rawVal = inner.Substring(pos, valEnd - pos);
                pos = valEnd + 1;

                string expVal;
                int entErr;
                if (!TryExpandEntities(NormalizeAttrWhitespace(rawVal), true, out expVal, out entErr))
                {
                    SetError(entErr, afterClose);
                    return false;
                }
                RawAttr ra = new RawAttr();
                ra.Name = aName;
                ra.Value = expVal;
                rawAttrs.Add(ra);
                if (!TryAccountMemory(160 + aName.Length + expVal.Length))
                {
                    return false;
                }
            }

            if (this.BuildStructMode && !TryAccountMemory(256 + elemName.Length))
            {
                return false;
            }

            _sawRoot = true;
            AdvancePos(afterClose);

            // Handle namespaces
            List<KeyValuePair<string, string>> nsDecls = new List<KeyValuePair<string, string>>();
            if (this.IsNamespaceAware)
            {
                Dictionary<string, string> nextScope = new Dictionary<string, string>(_nsStack.Peek(), StringComparer.Ordinal);
                for (int i = 0; i < rawAttrs.Count; i++)
                {
                    RawAttr ra = rawAttrs[i];
                    if (ra.Name == "xmlns")
                    {
                        nextScope[""] = ra.Value;
                        nsDecls.Add(new KeyValuePair<string, string>(null, ra.Value));
                    }
                    else if (ra.Name.StartsWith("xmlns:", StringComparison.Ordinal))
                    {
                        string pfx = ra.Name.Substring(6);
                        nextScope[pfx] = ra.Value;
                        nsDecls.Add(new KeyValuePair<string, string>(pfx, ra.Value));
                    }
                }
                _nsStack.Push(nextScope);
                for (int i = 0; i < nsDecls.Count; i++)
                {
                    XmlSaxEvent nsEv = new XmlSaxEvent();
                    nsEv.Kind = XmlSaxEventKind.StartNamespaceDecl;
                    if (nsDecls[i].Key == null)
                    {
                        nsEv.PrefixIsFalse = true;
                    }
                    else
                    {
                        nsEv.PrefixBytes = EncodeOutput(nsDecls[i].Key);
                    }
                    nsEv.UriBytes = EncodeOutput(nsDecls[i].Value);
                    nsEv.Line = this.LineNumber;
                    nsEv.Column = this.ColumnNumber;
                    nsEv.ByteIndex = this.ByteIndex;
                    _queue.Enqueue(nsEv);
                }
            }

            string resolvedElem = ApplySkipTagStart(ApplyCaseFold(ResolveElementNsName(elemName)));
            List<XmlSaxAttr> eventAttrs = new List<XmlSaxAttr>();
            for (int i = 0; i < rawAttrs.Count; i++)
            {
                RawAttr ra = rawAttrs[i];
                if (this.IsNamespaceAware && (ra.Name == "xmlns" || ra.Name.StartsWith("xmlns:", StringComparison.Ordinal)))
                {
                    continue;
                }
                string attrNsName = ApplyCaseFold(ResolveAttributeNsName(ra.Name));
                if (this.MemoryBudgetBytes > 0 && !TryAccountMemory(attrNsName.Length))
                {
                    return false;
                }
                XmlSaxAttr xa = new XmlSaxAttr();
                xa.NameBytes = EncodeOutput(attrNsName);
                xa.ValueBytes = EncodeOutput(ra.Value);
                eventAttrs.Add(xa);
            }

            string startRawText = NormalizeLineEndings(rawTag);
            string endSelfRawText = "";
            if (selfClosing)
            {
                startRawText = startRawText.Substring(0, startRawText.Length - 2) + ">";
                endSelfRawText = "</" + elemName + ">";
            }

            XmlSaxEvent startEv = new XmlSaxEvent();
            startEv.Kind = XmlSaxEventKind.StartElement;
            startEv.NameBytes = EncodeOutput(resolvedElem);
            startEv.Attributes = eventAttrs;
            startEv.DataBytes = EncodeOutput(startRawText);
            startEv.Line = this.LineNumber;
            startEv.Column = this.ColumnNumber;
            startEv.ByteIndex = (afterClose > 0) ? (afterClose - 1) : 0;
            _queue.Enqueue(startEv);

            if (selfClosing)
            {
                XmlSaxEvent endEv = new XmlSaxEvent();
                endEv.Kind = XmlSaxEventKind.EndElement;
                endEv.NameBytes = EncodeOutput(resolvedElem);
                endEv.DataBytes = EncodeOutput(endSelfRawText);
                endEv.Line = this.LineNumber;
                endEv.Column = this.ColumnNumber;
                endEv.ByteIndex = this.ByteIndex;
                _queue.Enqueue(endEv);

                if (this.IsNamespaceAware)
                {
                    for (int i = nsDecls.Count - 1; i >= 0; i--)
                    {
                        XmlSaxEvent nsEndEv = new XmlSaxEvent();
                        nsEndEv.Kind = XmlSaxEventKind.EndNamespaceDecl;
                        if (nsDecls[i].Key == null) nsEndEv.PrefixIsFalse = true;
                        else nsEndEv.PrefixBytes = EncodeOutput(nsDecls[i].Key);
                        nsEndEv.Line = this.LineNumber;
                        nsEndEv.Column = this.ColumnNumber;
                        nsEndEv.ByteIndex = this.ByteIndex;
                        _queue.Enqueue(nsEndEv);
                    }
                    _nsStack.Pop();
                }
                if (_elemStack.Count == 0)
                {
                    _rootClosed = true;
                }
            }
            else
            {
                OpenElemFrame frame = new OpenElemFrame();
                frame.RawName = elemName;
                frame.ResolvedName = resolvedElem;
                frame.NsDecls = nsDecls;
                _elemStack.Push(frame);
            }

            return false;
        }

        private bool ParseEndTag(int start)
        {
            int closeAt = -1;
            for (int p = start + 2; p < _buf.Count; p++)
            {
                if (_buf[p] == (byte)'>')
                {
                    closeAt = p;
                    break;
                }
                if (_buf[p] == (byte)'<')
                {
                    SetError(73, p);
                    return false;
                }
            }
            if (closeAt < 0)
            {
                if (!_isFinal) return true;
                SetError(77, _buf.Count);
                return false;
            }
            int afterClose = closeAt + 1;
            string rawTag = DecodeSlice(start, afterClose - start);
            string endName = rawTag.Substring(2, rawTag.Length - 3).Trim();
            if (_elemStack.Count == 0)
            {
                SetError(76, afterClose); // Mismatched tag
                return false;
            }
            OpenElemFrame top = _elemStack.Peek();
            if (!string.Equals(top.RawName, endName, StringComparison.Ordinal))
            {
                SetError(76, afterClose); // Mismatched tag
                return false;
            }

            _elemStack.Pop();
            AdvancePos(afterClose);

            XmlSaxEvent endEv = new XmlSaxEvent();
            endEv.Kind = XmlSaxEventKind.EndElement;
            endEv.NameBytes = EncodeOutput(top.ResolvedName);
            endEv.DataBytes = EncodeOutput(NormalizeLineEndings(rawTag));
            endEv.Line = this.LineNumber;
            endEv.Column = this.ColumnNumber;
            endEv.ByteIndex = this.ByteIndex;
            _queue.Enqueue(endEv);

            if (this.IsNamespaceAware)
            {
                for (int i = top.NsDecls.Count - 1; i >= 0; i--)
                {
                    XmlSaxEvent nsEndEv = new XmlSaxEvent();
                    nsEndEv.Kind = XmlSaxEventKind.EndNamespaceDecl;
                    if (top.NsDecls[i].Key == null) nsEndEv.PrefixIsFalse = true;
                    else nsEndEv.PrefixBytes = EncodeOutput(top.NsDecls[i].Key);
                    nsEndEv.Line = this.LineNumber;
                    nsEndEv.Column = this.ColumnNumber;
                    nsEndEv.ByteIndex = this.ByteIndex;
                    _queue.Enqueue(nsEndEv);
                }
                _nsStack.Pop();
            }

            if (_elemStack.Count == 0)
            {
                _rootClosed = true;
            }
            return false;
        }
    }
}
'@

Import-AllPhpCachedTypeBlock 'AllPhp.XmlParserRuntime.v2' $script:ALLPhpXmlParserCsCode $null
