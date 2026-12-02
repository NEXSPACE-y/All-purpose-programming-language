# Phase 3 Batch 3-12: ext/libxml & ext/xmlreader C# 5.0 runtime core
# Zero external dependencies; compiled once per session via Import-AllPhpCachedTypeBlock.

$script:ALLPhpXmlReaderCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Xml;
using System.Xml.Schema;

namespace AllPhp.XmlReaderRuntime
{
    public class PhpXmlErrorInfo
    {
        public int Level;
        public int Code;
        public int Column;
        public string Message;
        public string File;
        public int Line;
    }

    public class PhpXmlAttr
    {
        public string Name;
        public string LocalName;
        public string Prefix;
        public string NamespaceUri;
        public string Value;
        public bool IsDefault;
        public string XmlLang;
    }

    public class PhpXmlNode
    {
        public int NodeType;
        public int Depth;
        public string Name;
        public string LocalName;
        public string Prefix;
        public string NamespaceUri;
        public string Value;
        public bool HasValue;
        public bool IsDefault;
        public bool IsEmptyElement;
        public string XmlLang;
        public string BaseUri;
        public List<PhpXmlAttr> Attributes;
        public Dictionary<string, string> NsScope;
        public string OuterXml;
        public string InnerXml;
        public string InnerText;
    }

    public class PhpXmlReader
    {
        private byte[] _rawBytes;
        private string _encodingName;
        private int _flags;
        private string _baseUri = "";
        private bool _hasSource;
        private bool _parsed;
        private bool _closed;
        private bool _isEndOfStream;
        private int _curIdx = -1;
        private int _attrIdx = -1;
        private List<PhpXmlNode> _nodes = new List<PhpXmlNode>();
        private PhpXmlErrorInfo _pendingError;
        private bool _errorDelivered;
        private int _errorDepth;
        private string _schemaPath;
        private string _schemaXml;
        private bool _schemaValid = true;
        private Dictionary<int, bool> _parserProps;

        public PhpXmlReader()
        {
            ResetParserProps();
        }

        private void ResetParserProps()
        {
            _parserProps = new Dictionary<int, bool>();
            _parserProps[1] = false; // LOADDTD
            _parserProps[2] = false; // DEFAULTATTRS
            _parserProps[3] = false; // VALIDATE
            _parserProps[4] = false; // SUBST_ENTITIES
        }

        public static bool IsValidEncodingName(string enc)
        {
            if (string.IsNullOrEmpty(enc)) return true;
            string trim = enc.Trim();
            if (trim.Length == 0) return false;
            string up = trim.ToUpperInvariant();
            if (up == "UTF8") return true;
            try
            {
                Encoding e = Encoding.GetEncoding(trim);
                return e != null;
            }
            catch
            {
                return false;
            }
        }

        private static Encoding ResolveEncodingObj(string enc)
        {
            if (string.IsNullOrEmpty(enc)) return null;
            string trim = enc.Trim();
            if (trim.Equals("UTF8", StringComparison.OrdinalIgnoreCase) || trim.Equals("UTF-8", StringComparison.OrdinalIgnoreCase))
            {
                return new UTF8Encoding(false, true);
            }
            return Encoding.GetEncoding(trim);
        }

        public bool OpenString(byte[] bytes, string encoding, int flags, string baseUri)
        {
            Close();
            _closed = false;
            _hasSource = true;
            _rawBytes = bytes ?? new byte[0];
            _encodingName = encoding;
            _flags = flags;
            _baseUri = baseUri ?? "";
            ApplyFlagsToParserProps(flags);
            return true;
        }

        public bool OpenFile(string resolvedPath, string uriText, string encoding, int flags)
        {
            Close();
            if (string.IsNullOrEmpty(resolvedPath) || !File.Exists(resolvedPath))
            {
                return false;
            }
            byte[] data;
            try
            {
                data = File.ReadAllBytes(resolvedPath);
            }
            catch
            {
                return false;
            }
            _closed = false;
            _hasSource = true;
            _rawBytes = data;
            _encodingName = encoding;
            _flags = flags;
            _baseUri = uriText ?? resolvedPath;
            ApplyFlagsToParserProps(flags);
            return true;
        }

        public bool OpenBytesWithUri(byte[] bytes, string uriText, string encoding, int flags)
        {
            Close();
            _closed = false;
            _hasSource = true;
            _rawBytes = bytes ?? new byte[0];
            _encodingName = encoding;
            _flags = flags;
            _baseUri = uriText ?? "";
            ApplyFlagsToParserProps(flags);
            return true;
        }

        private void ApplyFlagsToParserProps(int flags)
        {
            if ((flags & 2) != 0) _parserProps[4] = true;  // LIBXML_NOENT
            if ((flags & 4) != 0) _parserProps[1] = true;  // LIBXML_DTDLOAD
            if ((flags & 8) != 0) _parserProps[2] = true;  // LIBXML_DTDATTR
            if ((flags & 16) != 0) _parserProps[3] = true; // LIBXML_DTDVALID
        }

        public void Close()
        {
            _rawBytes = null;
            _encodingName = null;
            _flags = 0;
            _baseUri = "";
            _hasSource = false;
            _parsed = false;
            _closed = true;
            _isEndOfStream = false;
            _curIdx = -1;
            _attrIdx = -1;
            _nodes.Clear();
            _pendingError = null;
            _errorDelivered = false;
            _errorDepth = 0;
            _schemaPath = null;
            _schemaXml = null;
            _schemaValid = true;
        }

        public bool HasSource() { return _hasSource && !_closed; }
        public bool IsPositioned() { return _parsed && _curIdx >= 0 && _curIdx < _nodes.Count && !_isEndOfStream; }

        public bool GetParserProperty(int prop, out bool valid)
        {
            bool val;
            if (_parserProps.TryGetValue(prop, out val))
            {
                valid = true;
                return val;
            }
            valid = false;
            return false;
        }

        public bool SetParserProperty(int prop, bool val)
        {
            if (!_parserProps.ContainsKey(prop)) return false;
            _parserProps[prop] = val;
            return true;
        }

        public bool SetSchemaFile(string resolvedPath, out string errMsg)
        {
            errMsg = null;
            if (resolvedPath == null)
            {
                _schemaPath = null;
                _schemaXml = null;
                _schemaValid = true;
                return true;
            }
            if (!File.Exists(resolvedPath))
            {
                errMsg = "Unable to set schema. This must be set prior to reading or schema contains errors.";
                return false;
            }
            try
            {
                XmlSchemaSet set = new XmlSchemaSet();
                set.Add(null, resolvedPath);
                set.Compile();
                _schemaPath = resolvedPath;
                _schemaXml = null;
                return true;
            }
            catch
            {
                errMsg = "Unable to set schema. This must be set prior to reading or schema contains errors.";
                return false;
            }
        }

        public bool SetRelaxNGSource(string rngSource, string rngFile, out string errMsg)
        {
            errMsg = null;
            if (rngSource == null && rngFile == null)
            {
                _schemaXml = null;
                _schemaValid = true;
                return true;
            }
            if (rngFile != null && !File.Exists(rngFile))
            {
                errMsg = "Unable to set schema.";
                return false;
            }
            _schemaXml = rngSource ?? (rngFile != null ? File.ReadAllText(rngFile) : null);
            return true;
        }

        public bool IsValid()
        {
            return _schemaValid && _pendingError == null;
        }

        private static int MapNodeType(XmlNodeType nt)
        {
            switch (nt)
            {
                case XmlNodeType.None: return 0;
                case XmlNodeType.Element: return 1;
                case XmlNodeType.Attribute: return 2;
                case XmlNodeType.Text: return 3;
                case XmlNodeType.CDATA: return 4;
                case XmlNodeType.EntityReference: return 5;
                case XmlNodeType.Entity: return 6;
                case XmlNodeType.ProcessingInstruction: return 7;
                case XmlNodeType.Comment: return 8;
                case XmlNodeType.Document: return 9;
                case XmlNodeType.DocumentType: return 10;
                case XmlNodeType.DocumentFragment: return 11;
                case XmlNodeType.Notation: return 12;
                case XmlNodeType.Whitespace: return 13;
                case XmlNodeType.SignificantWhitespace: return 14;
                case XmlNodeType.EndElement: return 15;
                case XmlNodeType.EndEntity: return 16;
                case XmlNodeType.XmlDeclaration: return 17;
                default: return 0;
            }
        }

        private static string EscapeXmlText(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            StringBuilder sb = new StringBuilder(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '&') sb.Append("&amp;");
                else if (c == '<') sb.Append("&lt;");
                else if (c == '>') sb.Append("&gt;");
                else sb.Append(c);
            }
            return sb.ToString();
        }

        private static string EscapeXmlAttr(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            StringBuilder sb = new StringBuilder(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '&') sb.Append("&amp;");
                else if (c == '<') sb.Append("&lt;");
                else if (c == '>') sb.Append("&gt;");
                else if (c == '"') sb.Append("&quot;");
                else sb.Append(c);
            }
            return sb.ToString();
        }

        private class ElemBuildFrame
        {
            public PhpXmlNode StartNode;
            public StringBuilder InnerXmlSb;
            public StringBuilder InnerTextSb;
        }

        private void EnsureParsed()
        {
            if (_parsed) return;
            _parsed = true;
            _nodes.Clear();
            _pendingError = null;
            _schemaValid = true;

            if (_rawBytes == null || _rawBytes.Length == 0)
            {
                _pendingError = new PhpXmlErrorInfo
                {
                    Level = 3,
                    Code = 4,
                    Column = 1,
                    Message = "Document is empty",
                    File = _baseUri ?? "",
                    Line = 1
                };
                return;
            }

            XmlReaderSettings settings = new XmlReaderSettings();
            settings.DtdProcessing = DtdProcessing.Parse;
            settings.XmlResolver = null; // XXE disabled by default (matches libxml2 >= 2.9 behavior)
            settings.IgnoreWhitespace = ((_flags & 256) != 0); // LIBXML_NOBLANKS
            settings.IgnoreComments = false;
            settings.IgnoreProcessingInstructions = false;
            settings.CheckCharacters = ((_flags & 1) == 0); // relaxed when LIBXML_RECOVER
            settings.ConformanceLevel = ConformanceLevel.Document;

            if (!string.IsNullOrEmpty(_schemaPath))
            {
                try
                {
                    settings.ValidationType = ValidationType.Schema;
                    settings.Schemas.Add(null, _schemaPath);
                    settings.ValidationEventHandler += delegate(object sender, ValidationEventArgs e)
                    {
                        _schemaValid = false;
                    };
                }
                catch
                {
                    _schemaValid = false;
                }
            }

            MemoryStream ms = new MemoryStream(_rawBytes);
            XmlReader xr = null;
            Stack<Dictionary<string, string>> nsStack = new Stack<Dictionary<string, string>>();
            nsStack.Push(new Dictionary<string, string>(StringComparer.Ordinal));
            Stack<ElemBuildFrame> elemStack = new Stack<ElemBuildFrame>();

            try
            {
                Encoding encObj = ResolveEncodingObj(_encodingName);
                if (encObj != null)
                {
                    StreamReader sr = new StreamReader(ms, encObj, false);
                    xr = XmlReader.Create(sr, settings, _baseUri ?? "");
                }
                else
                {
                    xr = XmlReader.Create(ms, settings, _baseUri ?? "");
                }

                while (xr.Read())
                {
                    if (xr.NodeType == XmlNodeType.XmlDeclaration)
                    {
                        continue;
                    }

                    int mappedType = MapNodeType(xr.NodeType);
                    if (mappedType == 13) mappedType = 14; // libxml reports insignificant/indent whitespace as SIGNIFICANT_WHITESPACE (14)
                    if (xr.Depth == 0 && (mappedType == 13 || mappedType == 14 || mappedType == 3))
                    {
                        continue;
                    }

                    Dictionary<string, string> curNs = new Dictionary<string, string>(nsStack.Peek(), StringComparer.Ordinal);
                    List<PhpXmlAttr> attrs = new List<PhpXmlAttr>();

                    if (xr.NodeType == XmlNodeType.Element)
                    {
                        if (xr.HasAttributes)
                        {
                            for (int ai = 0; ai < xr.AttributeCount; ai++)
                            {
                                xr.MoveToAttribute(ai);
                                string aName = xr.Name ?? "";
                                string aLocal = xr.LocalName ?? "";
                                string aPrefix = xr.Prefix ?? "";
                                string aNs = xr.NamespaceURI ?? "";
                                string aVal = xr.Value ?? "";
                                if (aName == "xmlns")
                                {
                                    curNs[""] = aVal;
                                }
                                else if (aPrefix == "xmlns")
                                {
                                    curNs[aLocal] = aVal;
                                }
                                attrs.Add(new PhpXmlAttr
                                {
                                    Name = aName,
                                    LocalName = aLocal,
                                    Prefix = aPrefix,
                                    NamespaceUri = aNs,
                                    Value = aVal,
                                    IsDefault = xr.IsDefault,
                                    XmlLang = xr.XmlLang ?? ""
                                });
                            }
                            xr.MoveToElement();
                        }
                    }

                    PhpXmlNode node = new PhpXmlNode();
                    node.NodeType = mappedType;
                    node.Depth = xr.Depth;
                    if (mappedType == 3 || mappedType == 13 || mappedType == 14) node.Name = "#text";
                    else if (mappedType == 4) node.Name = "#cdata-section";
                    else if (mappedType == 8) node.Name = "#comment";
                    else node.Name = xr.Name ?? "";
                    node.LocalName = xr.LocalName ?? "";
                    node.Prefix = xr.Prefix ?? "";
                    node.NamespaceUri = xr.NamespaceURI ?? "";
                    node.Value = (mappedType == 10) ? "" : (xr.Value ?? "");
                    node.HasValue = (mappedType == 10) ? false : xr.HasValue;
                    node.IsDefault = xr.IsDefault;
                    node.IsEmptyElement = xr.IsEmptyElement;
                    node.XmlLang = xr.XmlLang ?? "";
                    node.BaseUri = string.IsNullOrEmpty(xr.BaseURI) ? (_baseUri ?? "") : xr.BaseURI;
                    node.Attributes = attrs;
                    node.NsScope = curNs;

                    // Assemble XML/text snippets for active element frames
                    string pieceOuter = "";
                    string pieceText = "";
                    if (mappedType == 1)
                    {
                        StringBuilder sbTag = new StringBuilder();
                        sbTag.Append('<').Append(node.Name);
                        for (int ai = 0; ai < attrs.Count; ai++)
                        {
                            sbTag.Append(' ').Append(attrs[ai].Name).Append("=\"").Append(EscapeXmlAttr(attrs[ai].Value)).Append('"');
                        }
                        if (node.IsEmptyElement)
                        {
                            sbTag.Append("/>");
                            node.OuterXml = sbTag.ToString();
                            node.InnerXml = "";
                            node.InnerText = "";
                            pieceOuter = node.OuterXml;
                        }
                        else
                        {
                            sbTag.Append('>');
                            node.OuterXml = sbTag.ToString(); // completed on EndElement
                        }
                    }
                    else if (mappedType == 15)
                    {
                        if (elemStack.Count > 0)
                        {
                            ElemBuildFrame doneFrame = elemStack.Pop();
                            if (nsStack.Count > 1) nsStack.Pop();
                            string inner = doneFrame.InnerXmlSb.ToString();
                            string text = doneFrame.InnerTextSb.ToString();
                            string fullOuter = doneFrame.StartNode.OuterXml + inner + "</" + doneFrame.StartNode.Name + ">";
                            doneFrame.StartNode.InnerXml = inner;
                            doneFrame.StartNode.OuterXml = fullOuter;
                            doneFrame.StartNode.InnerText = text;
                            node.InnerXml = "";
                            node.OuterXml = "";
                            node.InnerText = "";
                            node.Attributes = doneFrame.StartNode.Attributes;
                            pieceOuter = fullOuter;
                            pieceText = text;
                            if (elemStack.Count > 0)
                            {
                                elemStack.Peek().InnerXmlSb.Append(pieceOuter);
                                elemStack.Peek().InnerTextSb.Append(pieceText);
                            }
                            _nodes.Add(node);
                            continue;
                        }
                    }
                    else if (mappedType == 3 || mappedType == 14 || mappedType == 13)
                    {
                        pieceOuter = EscapeXmlText(node.Value);
                        pieceText = node.Value;
                        node.OuterXml = pieceOuter;
                        node.InnerXml = "";
                        node.InnerText = node.Value;
                    }
                    else if (mappedType == 4)
                    {
                        pieceOuter = "<![CDATA[" + node.Value + "]]>";
                        pieceText = node.Value;
                        node.OuterXml = pieceOuter;
                        node.InnerXml = node.Value;
                        node.InnerText = node.Value;
                    }
                    else if (mappedType == 8)
                    {
                        pieceOuter = "<!--" + node.Value + "-->";
                        node.OuterXml = pieceOuter;
                        node.InnerXml = "";
                        node.InnerText = "";
                    }
                    else if (mappedType == 7)
                    {
                        pieceOuter = "<?" + node.Name + (string.IsNullOrEmpty(node.Value) ? "" : " " + node.Value) + "?>";
                        node.OuterXml = pieceOuter;
                        node.InnerXml = "";
                        node.InnerText = "";
                    }
                    else if (mappedType == 5)
                    {
                        pieceOuter = "&" + node.Name + ";";
                        node.OuterXml = pieceOuter;
                        node.InnerXml = "";
                        node.InnerText = "";
                    }

                    _nodes.Add(node);

                    if (mappedType == 1 && !node.IsEmptyElement)
                    {
                        nsStack.Push(curNs);
                        elemStack.Push(new ElemBuildFrame
                        {
                            StartNode = node,
                            InnerXmlSb = new StringBuilder(),
                            InnerTextSb = new StringBuilder()
                        });
                    }
                    else if (elemStack.Count > 0 && pieceOuter.Length > 0)
                    {
                        elemStack.Peek().InnerXmlSb.Append(pieceOuter);
                        if (pieceText.Length > 0) elemStack.Peek().InnerTextSb.Append(pieceText);
                    }
                }
            }
            catch (XmlException ex)
            {
                _pendingError = new PhpXmlErrorInfo
                {
                    Level = 3,
                    Code = 76,
                    Column = ex.LinePosition,
                    Message = ex.Message,
                    File = _baseUri ?? "",
                    Line = ex.LineNumber
                };
            }
            catch (Exception ex)
            {
                _pendingError = new PhpXmlErrorInfo
                {
                    Level = 3,
                    Code = 4,
                    Column = 1,
                    Message = ex.Message,
                    File = _baseUri ?? "",
                    Line = 1
                };
            }
            finally
            {
                if (xr != null)
                {
                    try { xr.Close(); } catch { }
                }
                ms.Dispose();
                _errorDepth = (_pendingError != null) ? elemStack.Count : 0;
                while (elemStack.Count > 0)
                {
                    ElemBuildFrame unclosed = elemStack.Pop();
                    unclosed.StartNode.InnerXml = unclosed.InnerXmlSb.ToString();
                    unclosed.StartNode.OuterXml = unclosed.StartNode.OuterXml + unclosed.StartNode.InnerXml;
                    unclosed.StartNode.InnerText = unclosed.InnerTextSb.ToString();
                }
            }
        }

        public bool Read(out PhpXmlErrorInfo err)
        {
            err = null;
            if (!_hasSource || _closed)
            {
                return false;
            }
            EnsureParsed();
            _attrIdx = -1;
            if (_curIdx + 1 < _nodes.Count)
            {
                _curIdx++;
                _isEndOfStream = false;
                return true;
            }
            _isEndOfStream = true;
            _curIdx = _nodes.Count;
            if (_pendingError != null && !_errorDelivered)
            {
                _errorDelivered = true;
                err = _pendingError;
            }
            return false;
        }

        public bool Next(string localName, out PhpXmlErrorInfo err)
        {
            err = null;
            if (!_hasSource || _closed) return false;
            EnsureParsed();
            if (_isEndOfStream) return false;

            if (_curIdx < 0)
            {
                if (!Read(out err)) return false;
                if (string.IsNullOrEmpty(localName)) return true;
                if (_nodes[_curIdx].NodeType == 1 && (_nodes[_curIdx].LocalName == localName || _nodes[_curIdx].Name == localName))
                {
                    return true;
                }
            }

            while (true)
            {
                _attrIdx = -1;
                PhpXmlNode cur = _nodes[_curIdx];
                int curDepth = cur.Depth;
                if (cur.NodeType == 1 && !cur.IsEmptyElement)
                {
                    // Skip children until matching END_ELEMENT at same depth, then step past it
                    int scan = _curIdx + 1;
                    while (scan < _nodes.Count)
                    {
                        if (_nodes[scan].NodeType == 15 && _nodes[scan].Depth <= curDepth)
                        {
                            scan++;
                            break;
                        }
                        if (_nodes[scan].Depth < curDepth) break;
                        scan++;
                    }
                    _curIdx = scan;
                }
                else
                {
                    _curIdx++;
                }

                if (_curIdx >= _nodes.Count)
                {
                    _isEndOfStream = true;
                    if (_pendingError != null && !_errorDelivered)
                    {
                        _errorDelivered = true;
                        err = _pendingError;
                    }
                    return false;
                }

                if (string.IsNullOrEmpty(localName)) return true;
                PhpXmlNode cand = _nodes[_curIdx];
                if (cand.NodeType == 1 && (cand.LocalName == localName || cand.Name == localName))
                {
                    return true;
                }
            }
        }

        private PhpXmlNode CurrentNode()
        {
            if (_parsed && _curIdx >= 0 && _curIdx < _nodes.Count && !_isEndOfStream)
            {
                return _nodes[_curIdx];
            }
            return null;
        }

        private PhpXmlAttr CurrentAttr()
        {
            PhpXmlNode n = CurrentNode();
            if (n != null && _attrIdx >= 0 && _attrIdx < n.Attributes.Count)
            {
                return n.Attributes[_attrIdx];
            }
            return null;
        }

        public int GetAttributeCount()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1) return 0;
            return n.Attributes.Count;
        }

        public string GetBaseUri()
        {
            PhpXmlNode n = CurrentNode();
            return n != null ? (n.BaseUri ?? "") : "";
        }

        public int GetDepth()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null)
            {
                if (_isEndOfStream && _errorDelivered && _errorDepth > 0) return _errorDepth;
                return 0;
            }
            if (_attrIdx >= 0) return n.Depth + 1;
            return n.Depth;
        }

        public bool GetHasAttributes()
        {
            PhpXmlNode n = CurrentNode();
            return n != null && n.NodeType == 1 && n.Attributes.Count > 0;
        }

        public bool GetHasValue()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return true;
            PhpXmlNode n = CurrentNode();
            if (n == null) return false;
            return n.HasValue;
        }

        public bool GetIsDefault()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.IsDefault;
            PhpXmlNode n = CurrentNode();
            return n != null && n.IsDefault;
        }

        public bool GetIsEmptyElement()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null) return false;
            if (_attrIdx >= 0) return false;
            return n.IsEmptyElement;
        }

        public string GetLocalName()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.LocalName;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.LocalName : "";
        }

        public string GetName()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.Name;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.Name : "";
        }

        public string GetNamespaceUri()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.NamespaceUri;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.NamespaceUri : "";
        }

        public int GetNodeType()
        {
            if (_attrIdx >= 0 && CurrentNode() != null) return 2; // ATTRIBUTE
            PhpXmlNode n = CurrentNode();
            return n != null ? n.NodeType : 0;
        }

        public string GetPrefix()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.Prefix;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.Prefix : "";
        }

        public string GetValue()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.Value;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.Value : "";
        }

        public string GetXmlLang()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.XmlLang;
            PhpXmlNode n = CurrentNode();
            return n != null ? n.XmlLang : "";
        }

        public string GetAttribute(string name)
        {
            if (_attrIdx >= 0) return null;
            PhpXmlNode n = CurrentNode();
            if (n == null || (n.NodeType != 1 && n.NodeType != 15) || n.Attributes == null) return null;
            for (int i = 0; i < n.Attributes.Count; i++)
            {
                if (n.Attributes[i].Name == name) return n.Attributes[i].Value;
            }
            return null;
        }

        public string GetAttributeNo(int index)
        {
            if (_attrIdx >= 0) return null;
            PhpXmlNode n = CurrentNode();
            if (n == null || (n.NodeType != 1 && n.NodeType != 15) || n.Attributes == null || index < 0 || index >= n.Attributes.Count) return null;
            return n.Attributes[index].Value;
        }

        public string GetAttributeNs(string localName, string nsUri)
        {
            if (_attrIdx >= 0) return null;
            PhpXmlNode n = CurrentNode();
            if (n == null || (n.NodeType != 1 && n.NodeType != 15) || n.Attributes == null) return null;
            string targetNs = nsUri ?? "";
            for (int i = 0; i < n.Attributes.Count; i++)
            {
                if (n.Attributes[i].LocalName == localName && n.Attributes[i].NamespaceUri == targetNs)
                {
                    return n.Attributes[i].Value;
                }
            }
            return null;
        }

        public bool MoveToAttribute(string name)
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1) return false;
            for (int i = 0; i < n.Attributes.Count; i++)
            {
                if (n.Attributes[i].Name == name)
                {
                    _attrIdx = i;
                    return true;
                }
            }
            return false;
        }

        public bool MoveToAttributeNo(int index)
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1 || index < 0 || index >= n.Attributes.Count)
            {
                _attrIdx = -1;
                return false;
            }
            _attrIdx = index;
            return true;
        }

        public bool MoveToAttributeNs(string localName, string nsUri)
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1) return false;
            string targetNs = nsUri ?? "";
            for (int i = 0; i < n.Attributes.Count; i++)
            {
                if (n.Attributes[i].LocalName == localName && n.Attributes[i].NamespaceUri == targetNs)
                {
                    _attrIdx = i;
                    return true;
                }
            }
            return false;
        }

        public bool MoveToFirstAttribute()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1 || n.Attributes.Count == 0) return false;
            _attrIdx = 0;
            return true;
        }

        public bool MoveToNextAttribute()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NodeType != 1 || n.Attributes.Count == 0) return false;
            if (_attrIdx < 0)
            {
                _attrIdx = 0;
                return true;
            }
            if (_attrIdx + 1 < n.Attributes.Count)
            {
                _attrIdx++;
                return true;
            }
            return false;
        }

        public bool MoveToElement()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || _attrIdx < 0) return false;
            _attrIdx = -1;
            return true;
        }

        public string LookupNamespace(string prefix)
        {
            PhpXmlNode n = CurrentNode();
            if (n == null || n.NsScope == null) return null;
            string key = prefix ?? "";
            string uri;
            if (n.NsScope.TryGetValue(key, out uri))
            {
                return uri;
            }
            return null;
        }

        public string ReadInnerXml()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null) return "";
            if (_attrIdx >= 0) return "";
            return n.InnerXml ?? "";
        }

        public string ReadOuterXml()
        {
            PhpXmlNode n = CurrentNode();
            if (n == null) return "";
            if (_attrIdx >= 0) return "";
            return n.OuterXml ?? "";
        }

        public string ReadString()
        {
            PhpXmlAttr a = CurrentAttr();
            if (a != null) return a.Value ?? "";
            PhpXmlNode n = CurrentNode();
            if (n == null) return "";
            if (n.NodeType == 1) return n.InnerText ?? "";
            if (n.NodeType == 3 || n.NodeType == 4 || n.NodeType == 13 || n.NodeType == 14) return n.Value ?? "";
            return "";
        }
    }
}
'@

if (-not ('AllPhp.XmlReaderRuntime.PhpXmlReader' -as [type])) {
    $xrRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.Xml.dll') }
    Import-AllPhpCachedTypeBlock 'xmlreader' $script:ALLPhpXmlReaderCsCode $xrRefs
}
