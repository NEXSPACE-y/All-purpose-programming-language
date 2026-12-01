# Phase 3 Batch 3-10: ext/xmlwriter runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpXmlWriterCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Text;

namespace AllPhp.XmlWriterRuntime
{
    public sealed class XmlOpResult
    {
        public bool BoolValue;
        public long IntValue;
        public byte[] BytesValue;
        public string ErrorType;
        public string ErrorMessage;
    }

    public sealed class PhpXmlWriter
    {
        private enum FrameKind
        {
            Elem = 0,
            Attr = 1,
            Comment = 2,
            Pi = 3,
            Cdata = 4,
            Dtd = 5,
            DtdElem = 6,
            DtdAttlist = 7,
            DtdEntity = 8
        }

        private sealed class WriterFrame
        {
            public FrameKind Kind;
            public string Name;
            public bool StartTagOpen;
            public bool HasChild;
            public bool HasContent;
            public bool PiNeedSpace;
            public bool DtdHasSubset;
            public List<KeyValuePair<string, string>> PendingNs;

            public WriterFrame(FrameKind kind, string name)
            {
                Kind = kind;
                Name = name;
                StartTagOpen = false;
                HasChild = false;
                HasContent = false;
                PiNeedSpace = false;
                DtdHasSubset = false;
                PendingNs = null;
            }
        }

        private readonly MemoryStream _buf = new MemoryStream();
        private readonly List<WriterFrame> _stack = new List<WriterFrame>();
        private bool _initialized = false;
        private bool _indent = false;
        private string _indentString = " ";
        private string _encodingName = "UTF-8";
        private byte _lastByte = 0;
        private static bool _codePagesTried = false;

        private static void EnsureCodePages()
        {
            if (_codePagesTried) return;
            _codePagesTried = true;
            try
            {
                Type encProvType = Type.GetType("System.Text.CodePagesEncodingProvider, System.Text.Encoding.CodePages", false);
                if (encProvType != null)
                {
                    PropertyInfo instProp = encProvType.GetProperty("Instance", BindingFlags.Public | BindingFlags.Static);
                    if (instProp != null)
                    {
                        object prov = instProp.GetValue(null, null);
                        if (prov != null)
                        {
                            MethodInfo regMethod = typeof(Encoding).GetMethod("RegisterProvider", BindingFlags.Public | BindingFlags.Static);
                            if (regMethod != null)
                            {
                                regMethod.Invoke(null, new object[] { prov });
                            }
                        }
                    }
                }
            }
            catch
            {
            }
        }

        private Encoding ResolveEncoding()
        {
            if (string.IsNullOrEmpty(_encodingName) || string.Equals(_encodingName, "UTF-8", StringComparison.OrdinalIgnoreCase) || string.Equals(_encodingName, "UTF8", StringComparison.OrdinalIgnoreCase))
            {
                return new UTF8Encoding(false);
            }
            EnsureCodePages();
            try
            {
                return Encoding.GetEncoding(_encodingName);
            }
            catch
            {
                return new UTF8Encoding(false);
            }
        }

        private void WriteRawString(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            byte[] bytes = ResolveEncoding().GetBytes(text);
            if (bytes.Length > 0)
            {
                _buf.Write(bytes, 0, bytes.Length);
                _lastByte = bytes[bytes.Length - 1];
            }
        }

        private void WriteAscii(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            byte[] bytes = Encoding.ASCII.GetBytes(text);
            if (bytes.Length > 0)
            {
                _buf.Write(bytes, 0, bytes.Length);
                _lastByte = bytes[bytes.Length - 1];
            }
        }

        private void WriteNewline()
        {
            _buf.WriteByte(0x0A);
            _lastByte = 0x0A;
        }

        private void WriteIndent(int level)
        {
            if (!_indent || string.IsNullOrEmpty(_indentString)) return;
            for (int i = 0; i < level; i++)
            {
                WriteRawString(_indentString);
            }
        }

        private int ElementDepth()
        {
            int d = 0;
            for (int i = 0; i < _stack.Count; i++)
            {
                if (_stack[i].Kind == FrameKind.Elem) d++;
            }
            return d;
        }

        private WriterFrame TopFrame()
        {
            return _stack.Count > 0 ? _stack[_stack.Count - 1] : null;
        }

        private static bool IsXmlNameStart(char c)
        {
            if (c >= 'A' && c <= 'Z') return true;
            if (c >= 'a' && c <= 'z') return true;
            if (c == '_' || c == ':') return true;
            return c >= 0xC0;
        }

        private static bool IsXmlNameChar(char c)
        {
            if (IsXmlNameStart(c)) return true;
            if (c >= '0' && c <= '9') return true;
            return c == '-' || c == '.';
        }

        public static bool IsValidXmlName(string name)
        {
            if (string.IsNullOrEmpty(name)) return false;
            if (!IsXmlNameStart(name[0])) return false;
            for (int i = 1; i < name.Length; i++)
            {
                if (!IsXmlNameChar(name[i])) return false;
            }
            return true;
        }

        private static bool IsValidXmlNcName(string name)
        {
            if (string.IsNullOrEmpty(name)) return false;
            if (name.IndexOf(':') >= 0) return false;
            return IsValidXmlName(name);
        }

        private static XmlOpResult OkBool(bool v)
        {
            XmlOpResult r = new XmlOpResult();
            r.BoolValue = v;
            return r;
        }

        private static XmlOpResult ErrVal(string fnName, int argNo, string paramName, string kindDesc, string given)
        {
            XmlOpResult r = new XmlOpResult();
            r.ErrorType = "ValueError";
            r.ErrorMessage = fnName + "(): Argument #" + argNo.ToString() + " ($" + paramName + ") must be a valid " + kindDesc + ", \"" + given + "\" given";
            return r;
        }

        private void CloseOpenElementStartTag()
        {
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Elem && top.StartTagOpen)
            {
                if (top.PendingNs != null)
                {
                    for (int i = 0; i < top.PendingNs.Count; i++)
                    {
                        KeyValuePair<string, string> kv = top.PendingNs[i];
                        WriteAscii(" xmlns");
                        if (!string.IsNullOrEmpty(kv.Key))
                        {
                            WriteAscii(":");
                            WriteRawString(kv.Key);
                        }
                        WriteAscii("=\"");
                        WriteEscapedAttr(kv.Value);
                        WriteAscii("\"");
                    }
                    top.PendingNs.Clear();
                }
                WriteAscii(">");
                top.StartTagOpen = false;
            }
        }

        private void EnsureDtdSubsetOpened()
        {
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Dtd && !top.DtdHasSubset)
            {
                WriteAscii(" [");
                top.DtdHasSubset = true;
            }
        }

        private void PrepareChildNode(bool isDtdChild)
        {
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Elem)
            {
                CloseOpenElementStartTag();
                top.HasChild = true;
                top.HasContent = true;
                if (_indent)
                {
                    WriteNewline();
                    WriteIndent(ElementDepth());
                }
                return;
            }
            if (top != null && top.Kind == FrameKind.Dtd)
            {
                if (isDtdChild)
                {
                    EnsureDtdSubsetOpened();
                    if (_indent)
                    {
                        WriteNewline();
                    }
                }
                return;
            }
            if (_stack.Count == 0 && _indent && _buf.Length > 0 && _lastByte != 0x0A)
            {
                WriteNewline();
            }
        }

        private void WriteEscapedText(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            StringBuilder sb = new StringBuilder(text.Length);
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                if (c == '&') sb.Append("&amp;");
                else if (c == '<') sb.Append("&lt;");
                else if (c == '>') sb.Append("&gt;");
                else if (c == '"') sb.Append("&quot;");
                else sb.Append(c);
            }
            WriteRawString(sb.ToString());
        }

        private void WriteEscapedAttr(string text)
        {
            if (string.IsNullOrEmpty(text)) return;
            StringBuilder sb = new StringBuilder(text.Length);
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                if (c == '&') sb.Append("&amp;");
                else if (c == '<') sb.Append("&lt;");
                else if (c == '>') sb.Append("&gt;");
                else if (c == '"') sb.Append("&quot;");
                else sb.Append(c);
            }
            WriteRawString(sb.ToString());
        }

        private static void AddPendingNs(WriterFrame elem, string prefix, string ns)
        {
            if (ns == null) return;
            string pfx = prefix ?? "";
            if (elem.PendingNs == null) elem.PendingNs = new List<KeyValuePair<string, string>>();
            for (int i = 0; i < elem.PendingNs.Count; i++)
            {
                if (elem.PendingNs[i].Key == pfx)
                {
                    return;
                }
            }
            elem.PendingNs.Add(new KeyValuePair<string, string>(pfx, ns));
        }

        public bool IsInitialized { get { return _initialized; } }

        public void Open()
        {
            _buf.SetLength(0);
            _stack.Clear();
            _initialized = true;
            _indent = false;
            _indentString = " ";
            _encodingName = "UTF-8";
            _lastByte = 0;
        }

        public bool SetIndent(bool enable)
        {
            if (!_initialized) return false;
            _indent = enable;
            return true;
        }

        public bool SetIndentString(string indentation)
        {
            if (!_initialized) return false;
            _indentString = indentation ?? "";
            return true;
        }

        public bool StartDocument(string version, string encoding, string standalone)
        {
            if (!_initialized) return false;
            if (!string.IsNullOrEmpty(encoding))
            {
                _encodingName = encoding;
            }
            string ver = string.IsNullOrEmpty(version) ? "1.0" : version;
            WriteAscii("<?xml version=\"");
            WriteRawString(ver);
            WriteAscii("\"");
            if (!string.IsNullOrEmpty(encoding))
            {
                WriteAscii(" encoding=\"");
                WriteRawString(encoding);
                WriteAscii("\"");
            }
            if (!string.IsNullOrEmpty(standalone))
            {
                WriteAscii(" standalone=\"");
                WriteRawString(standalone);
                WriteAscii("\"");
            }
            WriteAscii("?>");
            WriteNewline();
            return true;
        }

        public bool EndDocument()
        {
            if (!_initialized) return false;
            while (_stack.Count > 0)
            {
                WriterFrame top = _stack[_stack.Count - 1];
                if (top.Kind == FrameKind.Attr) EndAttribute();
                else if (top.Kind == FrameKind.Comment) EndComment();
                else if (top.Kind == FrameKind.Pi) EndPi();
                else if (top.Kind == FrameKind.Cdata) EndCdata();
                else if (top.Kind == FrameKind.DtdElem) EndDtdElement();
                else if (top.Kind == FrameKind.DtdAttlist) EndDtdAttlist();
                else if (top.Kind == FrameKind.DtdEntity) EndDtdEntity();
                else if (top.Kind == FrameKind.Dtd) EndDtd();
                else if (top.Kind == FrameKind.Elem) EndElement(false);
            }
            if (_buf.Length > 0 && _lastByte != 0x0A)
            {
                WriteNewline();
            }
            return true;
        }

        public XmlOpResult StartElement(string fnName, string name)
        {
            if (!_initialized) return OkBool(false);
            if (!IsValidXmlName(name)) return ErrVal(fnName, 1, "name", "element name", name ?? "");
            PrepareChildNode(false);
            WriteAscii("<");
            WriteRawString(name);
            WriterFrame f = new WriterFrame(FrameKind.Elem, name);
            f.StartTagOpen = true;
            _stack.Add(f);
            return OkBool(true);
        }

        public XmlOpResult StartElementNs(string fnName, string prefix, string name, string ns)
        {
            if (!_initialized) return OkBool(false);
            if (!string.IsNullOrEmpty(prefix) && !IsValidXmlNcName(prefix))
            {
                return ErrVal(fnName, 1, "prefix", "element prefix", prefix);
            }
            if (!IsValidXmlNcName(name))
            {
                return ErrVal(fnName, 2, "name", "element name", name ?? "");
            }
            string qname = string.IsNullOrEmpty(prefix) ? name : (prefix + ":" + name);
            PrepareChildNode(false);
            WriteAscii("<");
            WriteRawString(qname);
            WriterFrame f = new WriterFrame(FrameKind.Elem, qname);
            f.StartTagOpen = true;
            if (ns != null) AddPendingNs(f, prefix ?? "", ns);
            _stack.Add(f);
            return OkBool(true);
        }

        public bool EndElement(bool full)
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Elem) return false;
            _stack.RemoveAt(_stack.Count - 1);
            if (top.StartTagOpen)
            {
                if (top.PendingNs != null)
                {
                    for (int i = 0; i < top.PendingNs.Count; i++)
                    {
                        KeyValuePair<string, string> kv = top.PendingNs[i];
                        WriteAscii(" xmlns");
                        if (!string.IsNullOrEmpty(kv.Key))
                        {
                            WriteAscii(":");
                            WriteRawString(kv.Key);
                        }
                        WriteAscii("=\"");
                        WriteEscapedAttr(kv.Value);
                        WriteAscii("\"");
                    }
                    top.PendingNs.Clear();
                }
                if (full)
                {
                    WriteAscii("></");
                    WriteRawString(top.Name);
                    WriteAscii(">");
                }
                else
                {
                    WriteAscii("/>");
                }
            }
            else
            {
                if (_indent && top.HasChild)
                {
                    WriteNewline();
                    WriteIndent(ElementDepth());
                }
                WriteAscii("</");
                WriteRawString(top.Name);
                WriteAscii(">");
            }
            if (_indent && ElementDepth() == 0)
            {
                WriteNewline();
            }
            return true;
        }

        public XmlOpResult WriteElement(string fnName, string name, string content)
        {
            XmlOpResult r = StartElement(fnName, name);
            if (r.ErrorType != null || !r.BoolValue) return r;
            if (content != null)
            {
                Text(content);
                EndElement(true);
            }
            else
            {
                EndElement(false);
            }
            return OkBool(true);
        }

        public XmlOpResult WriteElementNs(string fnName, string prefix, string name, string ns, string content)
        {
            XmlOpResult r = StartElementNs(fnName, prefix, name, ns);
            if (r.ErrorType != null || !r.BoolValue) return r;
            if (content != null)
            {
                Text(content);
                EndElement(true);
            }
            else
            {
                EndElement(false);
            }
            return OkBool(true);
        }

        public XmlOpResult StartAttribute(string fnName, int argNo, string name)
        {
            if (!_initialized) return OkBool(false);
            if (!IsValidXmlName(name)) return ErrVal(fnName, argNo, "name", "attribute name", name ?? "");
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Elem || !top.StartTagOpen) return OkBool(false);
            WriteAscii(" ");
            WriteRawString(name);
            WriteAscii("=\"");
            _stack.Add(new WriterFrame(FrameKind.Attr, name));
            return OkBool(true);
        }

        public XmlOpResult StartAttributeNs(string fnName, int pfxArgNo, string prefix, int nameArgNo, string name, string ns)
        {
            if (!_initialized) return OkBool(false);
            if (!string.IsNullOrEmpty(prefix) && !IsValidXmlNcName(prefix))
            {
                return ErrVal(fnName, pfxArgNo, "prefix", "attribute prefix", prefix);
            }
            if (!IsValidXmlNcName(name))
            {
                return ErrVal(fnName, nameArgNo, "name", "attribute name", name ?? "");
            }
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Elem || !top.StartTagOpen) return OkBool(false);
            if (ns != null) AddPendingNs(top, prefix ?? "", ns);
            string qname = string.IsNullOrEmpty(prefix) ? name : (prefix + ":" + name);
            WriteAscii(" ");
            WriteRawString(qname);
            WriteAscii("=\"");
            _stack.Add(new WriterFrame(FrameKind.Attr, qname));
            return OkBool(true);
        }

        public bool EndAttribute()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Attr) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii("\"");
            return true;
        }

        public XmlOpResult WriteAttribute(string fnName, int argNo, string name, string value)
        {
            XmlOpResult r = StartAttribute(fnName, argNo, name);
            if (r.ErrorType != null || !r.BoolValue) return r;
            Text(value ?? "");
            EndAttribute();
            return OkBool(true);
        }

        public XmlOpResult WriteAttributeNs(string fnName, int pfxArgNo, string prefix, int nameArgNo, string name, string ns, string value)
        {
            XmlOpResult r = StartAttributeNs(fnName, pfxArgNo, prefix, nameArgNo, name, ns);
            if (r.ErrorType != null || !r.BoolValue) return r;
            Text(value ?? "");
            EndAttribute();
            return OkBool(true);
        }

        public bool Text(string content)
        {
            if (!_initialized) return false;
            string s = content ?? "";
            WriterFrame top = TopFrame();
            if (top == null)
            {
                WriteEscapedText(s);
                return true;
            }
            if (top.Kind == FrameKind.Attr)
            {
                WriteEscapedAttr(s);
                return true;
            }
            if (top.Kind == FrameKind.Elem)
            {
                CloseOpenElementStartTag();
                top.HasContent = true;
                WriteEscapedText(s);
                return true;
            }
            if (top.Kind == FrameKind.Pi)
            {
                if (top.PiNeedSpace && s.Length > 0)
                {
                    WriteAscii(" ");
                    top.PiNeedSpace = false;
                }
                WriteRawString(s);
                return true;
            }
            WriteRawString(s);
            return true;
        }

        public bool WriteRaw(string content)
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Elem)
            {
                CloseOpenElementStartTag();
                top.HasContent = true;
            }
            WriteRawString(content ?? "");
            return true;
        }

        public bool StartComment()
        {
            if (!_initialized) return false;
            PrepareChildNode(false);
            WriteAscii("<!--");
            _stack.Add(new WriterFrame(FrameKind.Comment, ""));
            return true;
        }

        public bool EndComment()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Comment) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii("-->");
            return true;
        }

        public bool WriteComment(string content)
        {
            if (!StartComment()) return false;
            Text(content ?? "");
            return EndComment();
        }

        public XmlOpResult StartPi(string fnName, int argNo, string target)
        {
            if (!_initialized) return OkBool(false);
            if (!IsValidXmlName(target)) return ErrVal(fnName, argNo, "target", "PI target", target ?? "");
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Elem)
            {
                CloseOpenElementStartTag();
                top.HasContent = true;
            }
            else if (_stack.Count == 0 && _indent && _buf.Length > 0 && _lastByte != 0x0A)
            {
                WriteNewline();
            }
            WriteAscii("<?");
            WriteRawString(target);
            WriterFrame f = new WriterFrame(FrameKind.Pi, target);
            f.PiNeedSpace = true;
            _stack.Add(f);
            return OkBool(true);
        }

        public bool EndPi()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Pi) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii("?>");
            return true;
        }

        public XmlOpResult WritePi(string fnName, int argNo, string target, string content)
        {
            XmlOpResult r = StartPi(fnName, argNo, target);
            if (r.ErrorType != null || !r.BoolValue) return r;
            Text(content ?? "");
            EndPi();
            return OkBool(true);
        }

        public bool StartCdata()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top != null && top.Kind == FrameKind.Elem)
            {
                CloseOpenElementStartTag();
                top.HasContent = true;
            }
            WriteAscii("<![CDATA[");
            _stack.Add(new WriterFrame(FrameKind.Cdata, ""));
            return true;
        }

        public bool EndCdata()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Cdata) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii("]]>");
            return true;
        }

        public bool WriteCdata(string content)
        {
            if (!StartCdata()) return false;
            Text(content ?? "");
            return EndCdata();
        }

        public bool StartDtd(string name, string publicId, string systemId)
        {
            if (!_initialized || string.IsNullOrEmpty(name)) return false;
            PrepareChildNode(false);
            WriteAscii("<!DOCTYPE ");
            WriteRawString(name);
            if (!string.IsNullOrEmpty(publicId))
            {
                WriteAscii(" PUBLIC \"");
                WriteRawString(publicId);
                WriteAscii("\"");
                if (!string.IsNullOrEmpty(systemId))
                {
                    WriteAscii(" \"");
                    WriteRawString(systemId);
                    WriteAscii("\"");
                }
            }
            else if (!string.IsNullOrEmpty(systemId))
            {
                WriteAscii(" SYSTEM \"");
                WriteRawString(systemId);
                WriteAscii("\"");
            }
            _stack.Add(new WriterFrame(FrameKind.Dtd, name));
            return true;
        }

        public bool EndDtd()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.Dtd) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii(top.DtdHasSubset ? "]>" : ">");
            return true;
        }

        public bool WriteDtd(string name, string publicId, string systemId, string subset)
        {
            if (!StartDtd(name, publicId, systemId)) return false;
            if (!string.IsNullOrEmpty(subset))
            {
                WriteAscii(" [");
                WriteRawString(subset);
                WriteAscii("]");
            }
            return EndDtd();
        }

        public bool StartDtdElement(string name)
        {
            if (!_initialized || string.IsNullOrEmpty(name)) return false;
            PrepareChildNode(true);
            WriteAscii("<!ELEMENT ");
            WriteRawString(name);
            WriteAscii(" ");
            _stack.Add(new WriterFrame(FrameKind.DtdElem, name));
            return true;
        }

        public bool EndDtdElement()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.DtdElem) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii(">");
            return true;
        }

        public bool WriteDtdElement(string name, string content)
        {
            if (!StartDtdElement(name)) return false;
            Text(content ?? "");
            return EndDtdElement();
        }

        public bool StartDtdAttlist(string name)
        {
            if (!_initialized || string.IsNullOrEmpty(name)) return false;
            PrepareChildNode(true);
            WriteAscii("<!ATTLIST ");
            WriteRawString(name);
            WriteAscii(" ");
            _stack.Add(new WriterFrame(FrameKind.DtdAttlist, name));
            return true;
        }

        public bool EndDtdAttlist()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.DtdAttlist) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii(">");
            return true;
        }

        public bool WriteDtdAttlist(string name, string content)
        {
            if (!StartDtdAttlist(name)) return false;
            Text(content ?? "");
            return EndDtdAttlist();
        }

        public bool StartDtdEntity(string name, bool isParam)
        {
            if (!_initialized || string.IsNullOrEmpty(name)) return false;
            PrepareChildNode(true);
            WriteAscii("<!ENTITY ");
            if (isParam) WriteAscii("% ");
            WriteRawString(name);
            WriteAscii(" \"");
            _stack.Add(new WriterFrame(FrameKind.DtdEntity, name));
            return true;
        }

        public bool EndDtdEntity()
        {
            if (!_initialized) return false;
            WriterFrame top = TopFrame();
            if (top == null || top.Kind != FrameKind.DtdEntity) return false;
            _stack.RemoveAt(_stack.Count - 1);
            WriteAscii("\">");
            return true;
        }

        public bool WriteDtdEntity(string name, string content, bool isParam, string publicId, string systemId, string notationData)
        {
            if (!_initialized || string.IsNullOrEmpty(name)) return false;
            bool hasExt = !string.IsNullOrEmpty(publicId) || !string.IsNullOrEmpty(systemId);
            if (!hasExt)
            {
                if (!StartDtdEntity(name, isParam)) return false;
                Text(content ?? "");
                return EndDtdEntity();
            }
            PrepareChildNode(true);
            WriteAscii("<!ENTITY ");
            if (isParam) WriteAscii("% ");
            WriteRawString(name);
            if (!string.IsNullOrEmpty(publicId))
            {
                WriteAscii(" PUBLIC \"");
                WriteRawString(publicId);
                WriteAscii("\"");
                if (!string.IsNullOrEmpty(systemId))
                {
                    WriteAscii(" \"");
                    WriteRawString(systemId);
                    WriteAscii("\"");
                }
            }
            else if (!string.IsNullOrEmpty(systemId))
            {
                WriteAscii(" SYSTEM \"");
                WriteRawString(systemId);
                WriteAscii("\"");
            }
            if (!string.IsNullOrEmpty(notationData))
            {
                WriteAscii(" NDATA ");
                WriteRawString(notationData);
            }
            WriteAscii(">");
            return true;
        }

        public byte[] FlushBytes(bool empty)
        {
            byte[] data = _buf.ToArray();
            if (empty)
            {
                _buf.SetLength(0);
                _lastByte = 0;
            }
            return data;
        }

        public bool HasPendingBytes()
        {
            return _buf.Length > 0;
        }
    }
}
'@

if (-not ('AllPhp.XmlWriterRuntime.PhpXmlWriter' -as [type])) {
    Import-AllPhpCachedTypeBlock 'xmlwriter' $script:ALLPhpXmlWriterCsCode
}
