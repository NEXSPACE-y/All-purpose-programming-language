# Compiled once per session via Import-AllPhpCachedTypeBlock (C# 5.0 compatible).
$script:ALLPhpSimpleXmlCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Xml;
using System.Xml.XPath;

namespace AllPhp.SimpleXmlRuntime
{
    public enum SxeNodeKind
    {
        Element = 0,
        Attribute = 1,
        AttributeList = 2,
        Empty = 3,
        Uninitialized = 4
    }

    public enum SxeIterMode
    {
        ChildAll = 0,
        SameNameSiblings = 1,
        AttrList = 2,
        SingleAttr = 3
    }

    public sealed class SxeErrorInfo
    {
        public int Level;
        public int Code;
        public int Column;
        public string Message;
        public string File;
        public int Line;
    }

    public sealed class SxeDumpSubItem
    {
        public bool IsText;
        public string TextValue;
        public PhpSxeNode NodeValue;
    }

    public sealed class SxeDumpEntry
    {
        public string Key;
        public string Kind; // "attrs", "text", "node", "mixed_array"
        public string TextValue;
        public List<KeyValuePair<string, string>> AttrDict;
        public PhpSxeNode SingleNode;
        public List<SxeDumpSubItem> ArrayItems;
    }

    public sealed class SxeIterItem
    {
        public string Key;
        public PhpSxeNode Value;
    }

    public sealed class SxeParseResult
    {
        public PhpSxeNode Node;
        public List<SxeErrorInfo> Errors = new List<SxeErrorInfo>();
    }

    public sealed class PhpSxeNode
    {
        public const int OPT_RECOVER = 1;
        public const int OPT_NOBLANKS = 256;
        public const int OPT_NOCDATA = 16384;

        public XmlDocument Doc;
        public XmlNode Node;
        public SxeNodeKind Kind;
        public SxeIterMode IterMode;
        public string NsUri;
        public bool IsPrefix;
        public string TargetClassName;
        public Dictionary<string, string> XPathNamespaces;
        public int ParseOptions;
        public bool FromXPathAttr;
        public string DocEncoding;
        public string DocStandalone;

        // Deferred auto-vivification proxy state (for Kind == SxeNodeKind.Empty)
        public PhpSxeNode AutoParent;
        public string AutoName;
        public long AutoIndex;
        public bool AutoAppend;

        public PhpSxeNode()
        {
            this.NsUri = "";
            this.IsPrefix = false;
            this.TargetClassName = "SimpleXMLElement";
            this.XPathNamespaces = new Dictionary<string, string>(StringComparer.Ordinal);
            this.IterMode = SxeIterMode.ChildAll;
            this.AutoIndex = -1;
            this.DocEncoding = "";
            this.DocStandalone = "";
        }

        private PhpSxeNode WrapNode(XmlNode target, SxeNodeKind kind, string nsUri, bool isPrefix, SxeIterMode iterMode)
        {
            PhpSxeNode n = new PhpSxeNode();
            n.Doc = this.Doc;
            n.Node = target;
            n.Kind = kind;
            n.IterMode = iterMode;
            n.NsUri = nsUri ?? "";
            n.IsPrefix = isPrefix;
            n.TargetClassName = this.TargetClassName;
            n.XPathNamespaces = this.XPathNamespaces;
            n.ParseOptions = this.ParseOptions;
            n.DocEncoding = this.DocEncoding;
            n.DocStandalone = this.DocStandalone;
            return n;
        }

        private PhpSxeNode MakeEmpty()
        {
            PhpSxeNode n = new PhpSxeNode();
            n.Doc = this.Doc;
            n.Node = null;
            n.Kind = SxeNodeKind.Empty;
            n.IterMode = SxeIterMode.ChildAll;
            n.NsUri = this.NsUri;
            n.IsPrefix = this.IsPrefix;
            n.TargetClassName = this.TargetClassName;
            n.XPathNamespaces = this.XPathNamespaces;
            n.ParseOptions = this.ParseOptions;
            n.DocEncoding = this.DocEncoding;
            n.DocStandalone = this.DocStandalone;
            return n;
        }

        private PhpSxeNode MakeAutoChild(PhpSxeNode parent, string propName)
        {
            PhpSxeNode n = MakeEmpty();
            n.AutoParent = parent;
            n.AutoName = propName;
            n.AutoIndex = -1;
            n.AutoAppend = false;
            return n;
        }

        private PhpSxeNode MakeAutoIndex(PhpSxeNode parent, long idx, bool append)
        {
            PhpSxeNode n = MakeEmpty();
            n.AutoParent = parent;
            n.AutoName = null;
            n.AutoIndex = idx;
            n.AutoAppend = append;
            return n;
        }

        public static PhpSxeNode MakeUninitialized(string targetClass)
        {
            PhpSxeNode n = new PhpSxeNode();
            n.Kind = SxeNodeKind.Uninitialized;
            n.TargetClassName = string.IsNullOrEmpty(targetClass) ? "SimpleXMLElement" : targetClass;
            return n;
        }

        private static XmlDocument TryRecoverDocument(string xml, int options, List<SxeErrorInfo> errs, out string declEnc, out string declStandalone)
        {
            declEnc = "";
            declStandalone = "";
            XmlDocument doc = new XmlDocument();
            doc.PreserveWhitespace = ((options & OPT_NOBLANKS) == 0);
            doc.XmlResolver = null;
            XmlReaderSettings rs = new XmlReaderSettings();
            rs.DtdProcessing = DtdProcessing.Parse;
            rs.XmlResolver = null;
            rs.IgnoreComments = false;
            rs.IgnoreProcessingInstructions = false;
            rs.IgnoreWhitespace = ((options & OPT_NOBLANKS) != 0);
            rs.CheckCharacters = false;

            Stack<XmlElement> stk = new Stack<XmlElement>();
            try
            {
                using (StringReader sr = new StringReader(xml))
                using (XmlReader xr = XmlReader.Create(sr, rs))
                {
                    while (xr.Read())
                    {
                        switch (xr.NodeType)
                        {
                            case XmlNodeType.XmlDeclaration:
                                declEnc = xr.GetAttribute("encoding") ?? "";
                                declStandalone = xr.GetAttribute("standalone") ?? "";
                                break;
                            case XmlNodeType.Element:
                                XmlElement el = doc.CreateElement(xr.Prefix, xr.LocalName, xr.NamespaceURI);
                                bool empty = xr.IsEmptyElement;
                                if (xr.HasAttributes)
                                {
                                    while (xr.MoveToNextAttribute())
                                    {
                                        XmlAttribute at = doc.CreateAttribute(xr.Prefix, xr.LocalName, xr.NamespaceURI);
                                        at.Value = xr.Value;
                                        el.Attributes.Append(at);
                                    }
                                    xr.MoveToElement();
                                }
                                if (stk.Count == 0)
                                {
                                    if (doc.DocumentElement == null) doc.AppendChild(el);
                                }
                                else
                                {
                                    stk.Peek().AppendChild(el);
                                }
                                if (!empty) stk.Push(el);
                                break;
                            case XmlNodeType.EndElement:
                                if (stk.Count > 0) stk.Pop();
                                break;
                            case XmlNodeType.Text:
                            case XmlNodeType.Whitespace:
                            case XmlNodeType.SignificantWhitespace:
                                if (stk.Count > 0) stk.Peek().AppendChild(doc.CreateTextNode(xr.Value));
                                break;
                            case XmlNodeType.CDATA:
                                if (stk.Count > 0)
                                {
                                    if ((options & OPT_NOCDATA) != 0) stk.Peek().AppendChild(doc.CreateTextNode(xr.Value));
                                    else stk.Peek().AppendChild(doc.CreateCDataSection(xr.Value));
                                }
                                break;
                            case XmlNodeType.Comment:
                                if (stk.Count > 0) stk.Peek().AppendChild(doc.CreateComment(xr.Value));
                                else doc.AppendChild(doc.CreateComment(xr.Value));
                                break;
                            case XmlNodeType.ProcessingInstruction:
                                if (stk.Count > 0) stk.Peek().AppendChild(doc.CreateProcessingInstruction(xr.Name, xr.Value));
                                else doc.AppendChild(doc.CreateProcessingInstruction(xr.Name, xr.Value));
                                break;
                        }
                    }
                }
            }
            catch (XmlException xe)
            {
                SxeErrorInfo err = new SxeErrorInfo();
                err.Level = 3;
                err.Code = 76;
                err.Column = xe.LinePosition;
                err.Message = xe.Message;
                err.File = "";
                err.Line = xe.LineNumber;
                errs.Add(err);
            }
            catch (Exception ex)
            {
                SxeErrorInfo err = new SxeErrorInfo();
                err.Level = 3;
                err.Code = 1;
                err.Message = ex.Message;
                err.File = "";
                errs.Add(err);
            }
            return doc;
        }

        public static SxeParseResult ParseString(string xml, int options, string ns, bool isPrefix, string targetClass)
        {
            SxeParseResult res = new SxeParseResult();
            if (string.IsNullOrEmpty(xml))
            {
                return res;
            }
            string declEnc = "";
            string declStandalone = "";
            try
            {
                XmlDocument doc = new XmlDocument();
                doc.PreserveWhitespace = ((options & OPT_NOBLANKS) == 0);
                doc.XmlResolver = null;
                XmlReaderSettings settings = new XmlReaderSettings();
                settings.DtdProcessing = DtdProcessing.Parse;
                settings.XmlResolver = null;
                settings.IgnoreComments = false;
                settings.IgnoreProcessingInstructions = false;
                settings.IgnoreWhitespace = ((options & OPT_NOBLANKS) != 0);
                settings.CheckCharacters = false;

                using (StringReader sr = new StringReader(xml))
                using (XmlReader xr = XmlReader.Create(sr, settings))
                {
                    doc.Load(xr);
                }

                if (doc.FirstChild is XmlDeclaration)
                {
                    XmlDeclaration xd = (XmlDeclaration)doc.FirstChild;
                    declEnc = xd.Encoding ?? "";
                    declStandalone = xd.Standalone ?? "";
                }

                if (doc.DocumentElement == null)
                {
                    return res;
                }

                if ((options & OPT_NOCDATA) != 0)
                {
                    FlattenCData(doc, doc.DocumentElement);
                }

                PhpSxeNode root = new PhpSxeNode();
                root.Doc = doc;
                root.Node = doc.DocumentElement;
                root.Kind = SxeNodeKind.Element;
                root.IterMode = SxeIterMode.ChildAll;
                root.NsUri = ns ?? "";
                root.IsPrefix = isPrefix;
                root.TargetClassName = string.IsNullOrEmpty(targetClass) ? "SimpleXMLElement" : targetClass;
                root.ParseOptions = options;
                root.DocEncoding = declEnc;
                root.DocStandalone = declStandalone;
                res.Node = root;
                return res;
            }
            catch (XmlException xe)
            {
                if ((options & OPT_RECOVER) != 0)
                {
                    XmlDocument recDoc = TryRecoverDocument(xml, options, res.Errors, out declEnc, out declStandalone);
                    if (recDoc != null && recDoc.DocumentElement != null)
                    {
                        PhpSxeNode root = new PhpSxeNode();
                        root.Doc = recDoc;
                        root.Node = recDoc.DocumentElement;
                        root.Kind = SxeNodeKind.Element;
                        root.IterMode = SxeIterMode.ChildAll;
                        root.NsUri = ns ?? "";
                        root.IsPrefix = isPrefix;
                        root.TargetClassName = string.IsNullOrEmpty(targetClass) ? "SimpleXMLElement" : targetClass;
                        root.ParseOptions = options;
                        root.DocEncoding = declEnc;
                        root.DocStandalone = declStandalone;
                        res.Node = root;
                        return res;
                    }
                    res.Node = MakeUninitialized(targetClass);
                    return res;
                }
                SxeErrorInfo err = new SxeErrorInfo();
                err.Level = 3;
                err.Code = 76;
                err.Column = xe.LinePosition;
                err.Message = xe.Message;
                err.File = "";
                err.Line = xe.LineNumber;
                res.Errors.Add(err);
                return res;
            }
            catch (Exception ex)
            {
                SxeErrorInfo err = new SxeErrorInfo();
                err.Level = 3;
                err.Code = 1;
                err.Column = 0;
                err.Message = ex.Message;
                err.File = "";
                err.Line = 0;
                res.Errors.Add(err);
                return res;
            }
        }

        private static void FlattenCData(XmlDocument doc, XmlNode node)
        {
            if (node == null) return;
            for (int i = 0; i < node.ChildNodes.Count; i++)
            {
                XmlNode ch = node.ChildNodes[i];
                if (ch.NodeType == XmlNodeType.CDATA)
                {
                    XmlText txt = doc.CreateTextNode(ch.Value ?? "");
                    node.ReplaceChild(txt, ch);
                }
                else if (ch.HasChildNodes)
                {
                    FlattenCData(doc, ch);
                }
            }
        }

        public static SxeParseResult ParseFile(string filePath, int options, string ns, bool isPrefix, string targetClass)
        {
            SxeParseResult res = new SxeParseResult();
            try
            {
                string content = File.ReadAllText(filePath, Encoding.UTF8);
                res = ParseString(content, options, ns, isPrefix, targetClass);
                for (int i = 0; i < res.Errors.Count; i++)
                {
                    if (string.IsNullOrEmpty(res.Errors[i].File)) res.Errors[i].File = filePath;
                }
                return res;
            }
            catch (Exception ex)
            {
                SxeErrorInfo err = new SxeErrorInfo();
                err.Level = 3;
                err.Code = 1;
                err.Column = 0;
                err.Message = ex.Message;
                err.File = filePath ?? "";
                err.Line = 0;
                res.Errors.Add(err);
                return res;
            }
        }

        private static bool IsNamespaceDeclAttr(XmlAttribute attr)
        {
            if (attr == null) return false;
            return attr.Name == "xmlns" || attr.Prefix == "xmlns" || attr.NamespaceURI == "http://www.w3.org/2000/xmlns/";
        }

        private static bool MatchesNs(XmlNode n, string ns, bool isPrefix)
        {
            if (n == null) return false;
            if (string.IsNullOrEmpty(ns))
            {
                if (n.NodeType == XmlNodeType.Attribute)
                {
                    return string.IsNullOrEmpty(n.NamespaceURI);
                }
                if (string.IsNullOrEmpty(n.NamespaceURI)) return true;
                if (string.IsNullOrEmpty(n.Prefix) && n.OwnerDocument != null && n.OwnerDocument.DocumentElement != null)
                {
                    XmlElement rootEl = n.OwnerDocument.DocumentElement;
                    if (rootEl.HasAttribute("xmlns") && string.Equals(n.NamespaceURI, rootEl.GetAttribute("xmlns"), StringComparison.Ordinal))
                    {
                        return true;
                    }
                    return string.Equals(n.NamespaceURI, rootEl.NamespaceURI, StringComparison.Ordinal) && string.IsNullOrEmpty(rootEl.Prefix);
                }
                return false;
            }
            if (isPrefix)
            {
                return string.Equals(n.Prefix ?? "", ns, StringComparison.Ordinal);
            }
            return string.Equals(n.NamespaceURI ?? "", ns, StringComparison.Ordinal);
        }

        private List<XmlElement> GetMatchingChildren(XmlElement parent, string nameFilter, string ns, bool isPrefix)
        {
            List<XmlElement> list = new List<XmlElement>();
            if (parent == null) return list;
            XmlNodeList cn = parent.ChildNodes;
            for (int i = 0; i < cn.Count; i++)
            {
                XmlElement el = cn[i] as XmlElement;
                if (el == null) continue;
                if (!MatchesNs(el, ns, isPrefix)) continue;
                if (nameFilter != null && !string.Equals(el.LocalName, nameFilter, StringComparison.Ordinal)) continue;
                list.Add(el);
            }
            return list;
        }

        private List<XmlAttribute> GetMatchingAttributes(XmlElement el, string ns, bool isPrefix)
        {
            List<XmlAttribute> list = new List<XmlAttribute>();
            if (el == null) return list;
            XmlAttributeCollection ac = el.Attributes;
            for (int i = 0; i < ac.Count; i++)
            {
                XmlAttribute at = ac[i];
                if (IsNamespaceDeclAttr(at)) continue;
                if (!MatchesNs(at, ns, isPrefix)) continue;
                list.Add(at);
            }
            return list;
        }

        private List<XmlElement> GetMatchingSiblings()
        {
            List<XmlElement> list = new List<XmlElement>();
            XmlElement el = this.Node as XmlElement;
            if (el == null) return list;
            XmlElement parent = el.ParentNode as XmlElement;
            if (parent == null)
            {
                list.Add(el);
                return list;
            }
            return GetMatchingChildren(parent, el.LocalName, this.NsUri, this.IsPrefix);
        }

        private static string GetDirectTextOfNode(XmlNode n)
        {
            if (n == null) return "";
            if (n.NodeType == XmlNodeType.Attribute || n.NodeType == XmlNodeType.Text || n.NodeType == XmlNodeType.CDATA || n.NodeType == XmlNodeType.Whitespace || n.NodeType == XmlNodeType.SignificantWhitespace || n.NodeType == XmlNodeType.Comment || n.NodeType == XmlNodeType.ProcessingInstruction)
            {
                return n.Value ?? "";
            }
            StringBuilder sb = new StringBuilder();
            AppendDirectTextNodes(n.ChildNodes, sb);
            return sb.ToString();
        }

        public string GetDirectText()
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null)
            {
                return "";
            }
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                List<XmlAttribute> attrs = GetMatchingAttributes(this.Node as XmlElement, this.NsUri, this.IsPrefix);
                if (attrs.Count > 0) return attrs[0].Value ?? "";
                return "";
            }
            return GetDirectTextOfNode(this.Node);
        }

        private static void AppendDirectTextNodes(XmlNodeList children, StringBuilder sb)
        {
            if (children == null) return;
            for (int i = 0; i < children.Count; i++)
            {
                XmlNode ch = children[i];
                XmlNodeType nt = ch.NodeType;
                if (nt == XmlNodeType.Text || nt == XmlNodeType.CDATA || nt == XmlNodeType.Whitespace || nt == XmlNodeType.SignificantWhitespace)
                {
                    sb.Append(ch.Value ?? "");
                }
                else if (nt == XmlNodeType.EntityReference)
                {
                    AppendDirectTextNodes(ch.ChildNodes, sb);
                }
            }
        }

        public bool IsTruthy()
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return false;
            if (this.Kind == SxeNodeKind.Attribute) return true;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                return GetMatchingAttributes(this.Node as XmlElement, this.NsUri, this.IsPrefix).Count > 0;
            }
            XmlElement el = this.Node as XmlElement;
            if (el == null) return false;
            if (GetMatchingAttributes(el, this.NsUri, this.IsPrefix).Count > 0) return true;
            if (GetMatchingChildren(el, null, this.NsUri, this.IsPrefix).Count > 0) return true;
            return !string.IsNullOrEmpty(GetDirectText());
        }

        public string GetName()
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return "";
            if (this.Kind == SxeNodeKind.AttributeList) return "";
            if (this.Node.NodeType == XmlNodeType.Comment) return "comment";
            return this.Node.LocalName ?? "";
        }

        public int Count()
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return 0;
            if (this.IterMode == SxeIterMode.SingleAttr || this.Kind == SxeNodeKind.Attribute) return 0;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return 0;
            if (this.Kind == SxeNodeKind.AttributeList || this.IterMode == SxeIterMode.AttrList)
            {
                return GetMatchingAttributes(el, this.NsUri, this.IsPrefix).Count;
            }
            if (this.IterMode == SxeIterMode.SameNameSiblings)
            {
                return GetMatchingSiblings().Count;
            }
            return GetMatchingChildren(el, null, this.NsUri, this.IsPrefix).Count;
        }

        public PhpSxeNode GetPropertyForRead(string name)
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Kind == SxeNodeKind.Attribute || this.Kind == SxeNodeKind.AttributeList)
            {
                return null;
            }
            XmlElement el = this.Node as XmlElement;
            if (el == null) return null;
            List<XmlElement> matches = GetMatchingChildren(el, name, this.NsUri, this.IsPrefix);
            if (matches.Count > 0)
            {
                return WrapNode(matches[0], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.SameNameSiblings);
            }
            return MakeAutoChild(this, name);
        }

        public PhpSxeNode GetPropertyForWrite(string name)
        {
            if (this.Kind == SxeNodeKind.Empty)
            {
                if (this.AutoParent != null)
                {
                    return MakeAutoChild(this, name);
                }
                return null;
            }
            if (this.Kind != SxeNodeKind.Element || this.Node == null) return null;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return null;
            List<XmlElement> matches = GetMatchingChildren(el, name, this.NsUri, this.IsPrefix);
            if (matches.Count > 0)
            {
                return WrapNode(matches[0], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.SameNameSiblings);
            }
            return MakeAutoChild(this, name);
        }

        public bool IssetProperty(string name)
        {
            if (this.Kind != SxeNodeKind.Element) return false;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return false;
            return GetMatchingChildren(el, name, this.NsUri, this.IsPrefix).Count > 0;
        }

        private XmlElement CreateNamespacedElement(string name, string ns, bool isPrefix)
        {
            if (string.IsNullOrEmpty(ns) || isPrefix)
            {
                return this.Doc.CreateElement(name);
            }
            string pfx = LookupPrefixForUri(this.Node as XmlElement, ns);
            if (!string.IsNullOrEmpty(pfx))
            {
                return this.Doc.CreateElement(pfx, name, ns);
            }
            return this.Doc.CreateElement(name, ns);
        }

        public XmlElement ResolveForWrite()
        {
            if (this.Kind == SxeNodeKind.Element && this.Node is XmlElement)
            {
                return (XmlElement)this.Node;
            }
            if (this.Kind == SxeNodeKind.Empty && this.AutoParent != null)
            {
                XmlElement parentEl = this.AutoParent.ResolveForWrite();
                if (parentEl == null) return null;
                this.Doc = this.AutoParent.Doc;
                if (!string.IsNullOrEmpty(this.AutoName))
                {
                    List<XmlElement> matches = GetMatchingChildren(parentEl, this.AutoName, this.NsUri, this.IsPrefix);
                    if (matches.Count > 0)
                    {
                        this.Node = matches[0];
                        this.Kind = SxeNodeKind.Element;
                        this.IterMode = SxeIterMode.SameNameSiblings;
                        return matches[0];
                    }
                    XmlElement created = CreateNamespacedElement(this.AutoName, this.NsUri, this.IsPrefix);
                    parentEl.AppendChild(created);
                    this.Node = created;
                    this.Kind = SxeNodeKind.Element;
                    this.IterMode = SxeIterMode.SameNameSiblings;
                    return created;
                }
                else
                {
                    // AutoIndex or AutoAppend on AutoParent (parentEl is the base child sibling already, or empty sibling chain)
                    XmlElement realParent = parentEl.ParentNode as XmlElement;
                    if (realParent == null)
                    {
                        // AutoParent was just created as matches[0] on its parent, wait: parentEl IS matches[0]
                        if (this.AutoAppend)
                        {
                            // Wait: if parent had 0 matches before ResolveForWrite, AutoParent.ResolveForWrite created matches[0]!
                            // Check if AutoParent was freshly resolved or already existed.
                            // Wait: $xml->movie[] when movie didn't exist -> AutoParent was AutoChild("movie") which just created movie[0]!
                            // If parentEl only has 1 child and came from newly created AutoChild, use parentEl if empty? No, wait:
                            // Let's check: $xml->bla->posts[]->name where neither bla nor posts existed:
                            // posts AutoChild created <posts> on <bla>, then [] wants either that first <posts> if it was freshly created, OR a new <posts> if posts already existed!
                            // Cleanest rule: for AutoAppend/AutoIndex when AutoParent had AutoName, handle AutoChild+Index directly when resolving AutoParent!
                        }
                    }
                    // Simply delegate based on AutoParent's ParentNode
                    XmlElement container = (parentEl.ParentNode as XmlElement);
                    if (container == null) return parentEl;
                    List<XmlElement> sibs = GetMatchingChildren(container, parentEl.LocalName, this.NsUri, this.IsPrefix);
                    if (this.AutoAppend)
                    {
                        // Special case: if AutoParent was a freshly created placeholder, overwrite it or append
                        if (sibs.Count == 1 && sibs[0] == parentEl && !parentEl.HasChildNodes && parentEl.Attributes.Count == 0 && string.IsNullOrEmpty(this.AutoParent.AutoAppend ? "x" : ""))
                        {
                            // Keep freshly created empty node when [] follows a missing property like $xml->bla->posts[]
                        }
                        XmlElement neu = string.IsNullOrEmpty(parentEl.NamespaceURI)
                            ? this.Doc.CreateElement(parentEl.LocalName)
                            : this.Doc.CreateElement(parentEl.Name, parentEl.NamespaceURI);
                        container.AppendChild(neu);
                        this.Node = neu;
                        this.Kind = SxeNodeKind.Element;
                        this.IterMode = SxeIterMode.ChildAll;
                        return neu;
                    }
                    else if (this.AutoIndex >= 0)
                    {
                        if (this.AutoIndex < sibs.Count)
                        {
                            this.Node = sibs[(int)this.AutoIndex];
                            this.Kind = SxeNodeKind.Element;
                            this.IterMode = SxeIterMode.ChildAll;
                            return (XmlElement)this.Node;
                        }
                        if (this.AutoIndex == sibs.Count)
                        {
                            XmlElement neu = string.IsNullOrEmpty(parentEl.NamespaceURI)
                                ? this.Doc.CreateElement(parentEl.LocalName)
                                : this.Doc.CreateElement(parentEl.Name, parentEl.NamespaceURI);
                            container.AppendChild(neu);
                            this.Node = neu;
                            this.Kind = SxeNodeKind.Element;
                            this.IterMode = SxeIterMode.ChildAll;
                            return neu;
                        }
                    }
                }
            }
            return null;
        }

        private XmlElement ResolveAutoChainForIndex(long idx, bool append, out bool outCreated)
        {
            outCreated = false;
            if (this.Kind == SxeNodeKind.Empty && this.AutoParent != null && !string.IsNullOrEmpty(this.AutoName))
            {
                // This node represents a missing property like $xml->posts before [0] or []!
                XmlElement grandParent = this.AutoParent.ResolveForWrite();
                if (grandParent == null) return null;
                this.Doc = this.AutoParent.Doc;
                List<XmlElement> matches = GetMatchingChildren(grandParent, this.AutoName, this.NsUri, this.IsPrefix);
                if (append || idx == matches.Count)
                {
                    XmlElement created = CreateNamespacedElement(this.AutoName, this.NsUri, this.IsPrefix);
                    grandParent.AppendChild(created);
                    outCreated = true;
                    return created;
                }
                if (idx >= 0 && idx < matches.Count)
                {
                    return matches[(int)idx];
                }
                return null;
            }
            return ResolveForWrite();
        }

        public void SetProperty(string name, string val)
        {
            if (string.IsNullOrEmpty(name) || this.Kind == SxeNodeKind.Uninitialized) return;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                SetIndexString(name, val);
                return;
            }
            XmlElement el = ResolveForWrite();
            if (el == null || this.Doc == null) return;
            List<XmlElement> matches = GetMatchingChildren(el, name, this.NsUri, this.IsPrefix);
            if (matches.Count > 0)
            {
                XmlElement target = matches[0];
                for (int i = matches.Count - 1; i >= 1; i--)
                {
                    el.RemoveChild(matches[i]);
                }
                ReplaceElementText(target, val);
            }
            else
            {
                XmlElement child = CreateNamespacedElement(name, this.NsUri, this.IsPrefix);
                if (!string.IsNullOrEmpty(val)) child.AppendChild(this.Doc.CreateTextNode(val));
                el.AppendChild(child);
            }
        }

        public void UnsetProperty(string name)
        {
            if (this.Kind != SxeNodeKind.Element) return;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return;
            List<XmlElement> matches = GetMatchingChildren(el, name, this.NsUri, this.IsPrefix);
            for (int i = matches.Count - 1; i >= 0; i--)
            {
                el.RemoveChild(matches[i]);
            }
        }

        private void ReplaceElementText(XmlElement target, string val)
        {
            List<XmlNode> toRemove = new List<XmlNode>();
            for (int i = 0; i < target.ChildNodes.Count; i++)
            {
                XmlNode ch = target.ChildNodes[i];
                if (ch.NodeType != XmlNodeType.Element) toRemove.Add(ch);
            }
            for (int i = 0; i < toRemove.Count; i++) target.RemoveChild(toRemove[i]);
            if (!string.IsNullOrEmpty(val))
            {
                target.AppendChild(this.Doc.CreateTextNode(val));
            }
        }

        public PhpSxeNode GetIndexInt(long idx)
        {
            if (idx < 0 || this.Node == null) return null;
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized) return null;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                List<XmlAttribute> attrs = GetMatchingAttributes(this.Node as XmlElement, this.NsUri, this.IsPrefix);
                if (idx >= attrs.Count) return null;
                return WrapNode(attrs[(int)idx], SxeNodeKind.Attribute, "", false, SxeIterMode.SingleAttr);
            }
            if (this.Kind == SxeNodeKind.Attribute)
            {
                if (idx == 0) return this;
                return null;
            }
            if (this.IterMode == SxeIterMode.SameNameSiblings)
            {
                List<XmlElement> sibs = GetMatchingSiblings();
                if (idx >= sibs.Count) return null;
                return WrapNode(sibs[(int)idx], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
            }
            if (idx == 0)
            {
                return WrapNode(this.Node, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
            }
            return null;
        }

        public PhpSxeNode GetIndexForWrite(long idx, bool append, out string warnMsg)
        {
            warnMsg = null;
            if (this.Kind == SxeNodeKind.Empty && this.AutoParent != null)
            {
                bool unused;
                if (!append && idx < 0)
                {
                    warnMsg = "Cannot add element " + (this.AutoName ?? "") + " number " + idx + " when only 0 such elements exist";
                    return null;
                }
                XmlElement resolved = ResolveAutoChainForIndex(idx, append, out unused);
                if (resolved != null)
                {
                    return WrapNode(resolved, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
                }
                return null;
            }
            if (this.Kind == SxeNodeKind.Element && this.Node is XmlElement)
            {
                XmlElement el = (XmlElement)this.Node;
                XmlElement parent = el.ParentNode as XmlElement;
                if (parent == null)
                {
                    if (!append && idx == 0) return this;
                    return null;
                }
                if (this.IterMode != SxeIterMode.SameNameSiblings)
                {
                    if (!append && idx == 0) return this;
                    warnMsg = "Cannot add element " + el.LocalName + " number " + idx + " when only 0 such elements exist";
                    return null;
                }
                List<XmlElement> sibs = GetMatchingSiblings();
                if (idx < 0 && !append)
                {
                    warnMsg = "Cannot add element " + el.LocalName + " number " + idx + " when only " + sibs.Count + " such elements exist";
                    return null;
                }
                if (append || idx >= sibs.Count)
                {
                    if (!append && idx > sibs.Count)
                    {
                        warnMsg = "Cannot add element " + el.LocalName + " number " + idx + " when only " + sibs.Count + " such elements exist";
                    }
                    XmlElement neu = string.IsNullOrEmpty(el.NamespaceURI)
                        ? this.Doc.CreateElement(el.LocalName)
                        : this.Doc.CreateElement(el.Name, el.NamespaceURI);
                    parent.AppendChild(neu);
                    return WrapNode(neu, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
                }
                return WrapNode(sibs[(int)idx], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
            }
            return null;
        }

        public PhpSxeNode GetIndexForWrite(long idx, bool append)
        {
            string unused;
            return GetIndexForWrite(idx, append, out unused);
        }

        public PhpSxeNode GetIndexString(string key)
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return null;
            XmlElement el = (this.Kind == SxeNodeKind.Attribute) ? null : (this.Node as XmlElement);
            if (el == null) return null;
            List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
            for (int i = 0; i < attrs.Count; i++)
            {
                if (string.Equals(attrs[i].LocalName, key, StringComparison.Ordinal))
                {
                    return WrapNode(attrs[i], SxeNodeKind.Attribute, "", false, SxeIterMode.SingleAttr);
                }
            }
            return null;
        }

        public bool IssetIndexInt(long idx)
        {
            return GetIndexInt(idx) != null;
        }

        public bool IssetIndexString(string key)
        {
            return GetIndexString(key) != null;
        }

        public void SetIndexInt(long idx, string val, out string warnMsg)
        {
            warnMsg = null;
            if (this.Kind == SxeNodeKind.Uninitialized) return;
            if (this.Kind == SxeNodeKind.Empty && this.AutoParent != null)
            {
                if (idx < 0)
                {
                    warnMsg = "Cannot add element " + (this.AutoName ?? "") + " number " + idx + " when only 0 such elements exist";
                    return;
                }
                bool unused;
                XmlElement target = ResolveAutoChainForIndex(idx, idx > 0, out unused);
                if (idx > 0)
                {
                    warnMsg = "Cannot add element " + (this.AutoName ?? "") + " number " + idx + " when only 0 such elements exist";
                }
                if (target != null)
                {
                    ReplaceElementText(target, val);
                }
                return;
            }
            if (this.Doc == null || this.Node == null) return;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                List<XmlAttribute> attrs = GetMatchingAttributes(this.Node as XmlElement, this.NsUri, this.IsPrefix);
                if (idx < 0 || idx >= attrs.Count)
                {
                    warnMsg = "Cannot change attribute number " + idx + " when only " + attrs.Count + " attributes exist";
                    return;
                }
                attrs[(int)idx].Value = val ?? "";
                return;
            }
            if (this.Kind == SxeNodeKind.Attribute)
            {
                if (idx == 0) this.Node.Value = val ?? "";
                else warnMsg = "Cannot change attribute number " + idx + " when only 1 attributes exist";
                return;
            }
            if (this.IterMode != SxeIterMode.SameNameSiblings)
            {
                if (idx == 0)
                {
                    ReplaceElementText((XmlElement)this.Node, val);
                    return;
                }
                warnMsg = "Cannot add element " + this.Node.LocalName + " number " + idx + " when only 0 such elements exist";
                return;
            }
            List<XmlElement> sibs = GetMatchingSiblings();
            if (idx < 0)
            {
                warnMsg = "Cannot add element " + this.Node.LocalName + " number " + idx + " when only " + sibs.Count + " such elements exist";
                return;
            }
            if (idx < sibs.Count)
            {
                ReplaceElementText(sibs[(int)idx], val);
            }
            else if (this.Node.ParentNode is XmlElement)
            {
                if (idx > sibs.Count)
                {
                    warnMsg = "Cannot add element " + this.Node.LocalName + " number " + idx + " when only " + sibs.Count + " such elements exist";
                }
                XmlElement parent = (XmlElement)this.Node.ParentNode;
                XmlElement neu = string.IsNullOrEmpty(this.Node.NamespaceURI)
                    ? this.Doc.CreateElement(this.Node.LocalName)
                    : this.Doc.CreateElement(this.Node.Name, this.Node.NamespaceURI);
                if (!string.IsNullOrEmpty(val)) neu.AppendChild(this.Doc.CreateTextNode(val));
                parent.AppendChild(neu);
            }
        }

        public void SetIndexInt(long idx, string val)
        {
            string unused;
            SetIndexInt(idx, val, out unused);
        }

        public bool SetIndexAppend(string val, out string errMsg)
        {
            errMsg = null;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                errMsg = "Cannot append to an attribute list";
                return false;
            }
            if (this.Kind == SxeNodeKind.Empty && this.AutoParent != null)
            {
                bool unused;
                XmlElement neu = ResolveAutoChainForIndex(-1, true, out unused);
                if (neu != null && !string.IsNullOrEmpty(val)) neu.AppendChild(this.Doc.CreateTextNode(val));
                return true;
            }
            if (this.Doc == null || this.Kind != SxeNodeKind.Element || this.Node == null) return true;
            XmlElement parent = this.Node.ParentNode as XmlElement;
            if (parent == null)
            {
                errMsg = "Cannot append to an attribute list";
                return false;
            }
            XmlElement created = string.IsNullOrEmpty(this.Node.NamespaceURI)
                ? this.Doc.CreateElement(this.Node.LocalName)
                : this.Doc.CreateElement(this.Node.Name, this.Node.NamespaceURI);
            if (!string.IsNullOrEmpty(val)) created.AppendChild(this.Doc.CreateTextNode(val));
            parent.AppendChild(created);
            return true;
        }

        public void SetIndexString(string key, string val)
        {
            if (string.IsNullOrEmpty(key) || this.Kind == SxeNodeKind.Uninitialized) return;
            XmlElement el = (this.Kind == SxeNodeKind.Empty && this.AutoParent != null) ? ResolveForWrite() : (this.Node as XmlElement);
            if (this.Doc == null || el == null) return;
            List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
            for (int i = 0; i < attrs.Count; i++)
            {
                if (string.Equals(attrs[i].LocalName, key, StringComparison.Ordinal))
                {
                    attrs[i].Value = val ?? "";
                    return;
                }
            }
            XmlAttribute na = string.IsNullOrEmpty(this.NsUri) || this.IsPrefix
                ? this.Doc.CreateAttribute(key)
                : this.Doc.CreateAttribute(key, this.NsUri);
            na.Value = val ?? "";
            el.Attributes.Append(na);
        }

        public void UnsetIndexInt(long idx)
        {
            if (idx < 0 || this.Node == null) return;
            if (this.Kind == SxeNodeKind.AttributeList)
            {
                XmlElement el = this.Node as XmlElement;
                if (el == null) return;
                List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
                if (idx < attrs.Count) el.Attributes.Remove(attrs[(int)idx]);
                return;
            }
            if (this.Kind == SxeNodeKind.Element)
            {
                List<XmlElement> sibs = GetMatchingSiblings();
                if (idx < sibs.Count && sibs[(int)idx].ParentNode != null)
                {
                    sibs[(int)idx].ParentNode.RemoveChild(sibs[(int)idx]);
                }
            }
        }

        public void UnsetIndexString(string key)
        {
            if (this.Node == null) return;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return;
            List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
            for (int i = attrs.Count - 1; i >= 0; i--)
            {
                if (string.Equals(attrs[i].LocalName, key, StringComparison.Ordinal))
                {
                    el.Attributes.Remove(attrs[i]);
                }
            }
        }

        public PhpSxeNode Children(string ns, bool isPrefix)
        {
            if (this.Kind != SxeNodeKind.Element || this.Node == null) return null;
            return WrapNode(this.Node, SxeNodeKind.Element, ns ?? "", isPrefix, SxeIterMode.ChildAll);
        }

        public PhpSxeNode Attributes(string ns, bool isPrefix)
        {
            if (this.Kind != SxeNodeKind.Element || this.Node == null) return null;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return null;
            return WrapNode(el, SxeNodeKind.AttributeList, ns ?? "", isPrefix, SxeIterMode.AttrList);
        }

        private static string LookupPrefixForUri(XmlElement startEl, string nsUri)
        {
            if (startEl == null || string.IsNullOrEmpty(nsUri)) return null;
            XmlNode cur = startEl;
            while (cur != null && cur.NodeType == XmlNodeType.Element)
            {
                XmlElement cel = (XmlElement)cur;
                for (int i = 0; i < cel.Attributes.Count; i++)
                {
                    XmlAttribute a = cel.Attributes[i];
                    if (a.Prefix == "xmlns" && string.Equals(a.Value, nsUri, StringComparison.Ordinal))
                    {
                        return a.LocalName;
                    }
                }
                cur = cur.ParentNode;
            }
            return null;
        }

        private static bool HasPrefixDeclared(XmlElement startEl, string pfx, string nsUri)
        {
            if (startEl == null || string.IsNullOrEmpty(pfx)) return false;
            XmlNode cur = startEl;
            while (cur != null && cur.NodeType == XmlNodeType.Element)
            {
                XmlElement cel = (XmlElement)cur;
                for (int i = 0; i < cel.Attributes.Count; i++)
                {
                    XmlAttribute a = cel.Attributes[i];
                    if (a.Prefix == "xmlns" && string.Equals(a.LocalName, pfx, StringComparison.Ordinal))
                    {
                        return string.Equals(a.Value, nsUri, StringComparison.Ordinal);
                    }
                }
                cur = cur.ParentNode;
            }
            return false;
        }

        private static string DecodeXmlEntities(string input)
        {
            if (string.IsNullOrEmpty(input) || input.IndexOf('&') < 0) return input;
            StringBuilder sb = new StringBuilder(input.Length);
            int i = 0;
            while (i < input.Length)
            {
                if (input[i] == '&')
                {
                    int semi = input.IndexOf(';', i + 1);
                    if (semi > i + 1 && semi - i <= 12)
                    {
                        string ent = input.Substring(i + 1, semi - i - 1);
                        if (ent == "amp") { sb.Append('&'); i = semi + 1; continue; }
                        if (ent == "lt") { sb.Append('<'); i = semi + 1; continue; }
                        if (ent == "gt") { sb.Append('>'); i = semi + 1; continue; }
                        if (ent == "quot") { sb.Append('"'); i = semi + 1; continue; }
                        if (ent == "apos") { sb.Append('\''); i = semi + 1; continue; }
                        if (ent.StartsWith("#x", StringComparison.OrdinalIgnoreCase))
                        {
                            int cp;
                            if (int.TryParse(ent.Substring(2), System.Globalization.NumberStyles.HexNumber, System.Globalization.CultureInfo.InvariantCulture, out cp) && cp > 0 && cp <= 0x10FFFF)
                            {
                                sb.Append(char.ConvertFromUtf32(cp));
                                i = semi + 1;
                                continue;
                            }
                        }
                        else if (ent.StartsWith("#", StringComparison.Ordinal))
                        {
                            int cp;
                            if (int.TryParse(ent.Substring(1), out cp) && cp > 0 && cp <= 0x10FFFF)
                            {
                                sb.Append(char.ConvertFromUtf32(cp));
                                i = semi + 1;
                                continue;
                            }
                        }
                    }
                }
                sb.Append(input[i]);
                i++;
            }
            return sb.ToString();
        }

        private static void InsertNsDeclAttr(XmlDocument doc, XmlElement el, string pfx, string nsUri)
        {
            if (doc == null || el == null || string.IsNullOrEmpty(nsUri)) return;
            XmlAttribute decl;
            if (string.IsNullOrEmpty(pfx))
            {
                if (el.HasAttribute("xmlns") && string.Equals(el.GetAttribute("xmlns"), nsUri, StringComparison.Ordinal)) return;
                decl = doc.CreateAttribute("xmlns");
            }
            else
            {
                if (HasPrefixDeclared(el, pfx, nsUri)) return;
                decl = doc.CreateAttribute("xmlns", pfx, "http://www.w3.org/2000/xmlns/");
            }
            decl.Value = nsUri;
            XmlAttribute lastNs = null;
            for (int i = 0; i < el.Attributes.Count; i++)
            {
                if (IsNamespaceDeclAttr(el.Attributes[i])) lastNs = el.Attributes[i];
            }
            if (lastNs != null) el.Attributes.InsertAfter(decl, lastNs);
            else el.Attributes.Prepend(decl);
        }

        public PhpSxeNode AddChild(string qualifiedName, string value, bool hasNsArg, string ns, out string warnMsg)
        {
            warnMsg = null;
            if (this.Kind == SxeNodeKind.AttributeList || this.Kind == SxeNodeKind.Attribute)
            {
                warnMsg = "Cannot add element to attributes";
                return null;
            }
            if (this.Doc == null || this.Kind != SxeNodeKind.Element || this.Node == null)
            {
                return null;
            }
            XmlElement el = this.Node as XmlElement;
            if (el == null) return null;

            string pfx = "";
            string loc = qualifiedName;
            int colon = qualifiedName.IndexOf(':');
            if (colon >= 0)
            {
                pfx = qualifiedName.Substring(0, colon);
                loc = qualifiedName.Substring(colon + 1);
            }

            string useNs;
            if (hasNsArg)
            {
                useNs = ns ?? "";
            }
            else
            {
                useNs = el.NamespaceURI ?? "";
                if (!string.IsNullOrEmpty(useNs) && string.IsNullOrEmpty(pfx))
                {
                    pfx = el.Prefix ?? "";
                }
                else if (string.IsNullOrEmpty(useNs))
                {
                    pfx = "";
                }
            }

            XmlElement ch;
            if (!string.IsNullOrEmpty(useNs))
            {
                string existingPfx = LookupPrefixForUri(el, useNs);
                if (!string.IsNullOrEmpty(existingPfx))
                {
                    ch = this.Doc.CreateElement(existingPfx, loc, useNs);
                }
                else if (!string.IsNullOrEmpty(pfx))
                {
                    ch = this.Doc.CreateElement(pfx, loc, useNs);
                    InsertNsDeclAttr(this.Doc, ch, pfx, useNs);
                }
                else
                {
                    ch = this.Doc.CreateElement(loc, useNs);
                    if (!string.Equals(el.NamespaceURI ?? "", useNs, StringComparison.Ordinal))
                    {
                        InsertNsDeclAttr(this.Doc, ch, "", useNs);
                    }
                }
            }
            else
            {
                ch = this.Doc.CreateElement(loc);
            }

            if (!string.IsNullOrEmpty(value))
            {
                ch.AppendChild(this.Doc.CreateTextNode(DecodeXmlEntities(value)));
            }
            el.AppendChild(ch);
            return WrapNode(ch, SxeNodeKind.Element, useNs, false, SxeIterMode.ChildAll);
        }

        public void AddAttribute(string qualifiedName, string value, bool hasNsArg, string ns, out string warnMsg)
        {
            warnMsg = null;
            if (this.Doc == null || this.Node == null || (this.Kind != SxeNodeKind.Element && this.Kind != SxeNodeKind.AttributeList))
            {
                warnMsg = "Unable to locate parent Element";
                return;
            }
            XmlElement el = this.Node as XmlElement;
            if (el == null)
            {
                warnMsg = "Unable to locate parent Element";
                return;
            }

            string pfx = "";
            string loc = qualifiedName;
            int colon = qualifiedName.IndexOf(':');
            if (colon >= 0)
            {
                pfx = qualifiedName.Substring(0, colon);
                loc = qualifiedName.Substring(colon + 1);
            }

            string useNs = hasNsArg ? (ns ?? "") : "";
            if (!string.IsNullOrEmpty(useNs) && string.IsNullOrEmpty(pfx))
            {
                string existingPfx = LookupPrefixForUri(el, useNs);
                if (!string.IsNullOrEmpty(existingPfx))
                {
                    pfx = existingPfx;
                }
                else
                {
                    warnMsg = "Attribute requires prefix for namespace";
                    return;
                }
            }

            for (int i = 0; i < el.Attributes.Count; i++)
            {
                XmlAttribute ea = el.Attributes[i];
                if (IsNamespaceDeclAttr(ea)) continue;
                if (string.Equals(ea.LocalName, loc, StringComparison.Ordinal) &&
                    string.Equals(ea.NamespaceURI ?? "", useNs, StringComparison.Ordinal))
                {
                    warnMsg = "Attribute already exists";
                    return;
                }
            }

            XmlAttribute at;
            if (!string.IsNullOrEmpty(useNs))
            {
                InsertNsDeclAttr(this.Doc, el, pfx, useNs);
                at = this.Doc.CreateAttribute(pfx, loc, useNs);
            }
            else
            {
                at = this.Doc.CreateAttribute(loc);
            }
            at.Value = value ?? "";
            el.Attributes.Append(at);
        }

        private static string EscapeXmlText(string v)
        {
            if (string.IsNullOrEmpty(v)) return "";
            return v.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;");
        }

        private static string EscapeXmlAttr(string v)
        {
            if (string.IsNullOrEmpty(v)) return "";
            return v.Replace("&", "&amp;").Replace("\"", "&quot;").Replace("<", "&lt;").Replace(">", "&gt;");
        }

        private static void WriteLibXmlNode(XmlNode node, StringBuilder sb)
        {
            if (node == null) return;
            switch (node.NodeType)
            {
                case XmlNodeType.Element:
                    XmlElement el = (XmlElement)node;
                    sb.Append('<').Append(el.Name);
                    for (int i = 0; i < el.Attributes.Count; i++)
                    {
                        XmlAttribute a = el.Attributes[i];
                        sb.Append(' ').Append(a.Name).Append("=\"").Append(EscapeXmlAttr(a.Value ?? "")).Append('"');
                    }
                    if (!el.HasChildNodes)
                    {
                        sb.Append("/>");
                    }
                    else
                    {
                        sb.Append('>');
                        for (int i = 0; i < el.ChildNodes.Count; i++)
                        {
                            WriteLibXmlNode(el.ChildNodes[i], sb);
                        }
                        sb.Append("</").Append(el.Name).Append('>');
                    }
                    break;
                case XmlNodeType.Text:
                case XmlNodeType.Whitespace:
                case XmlNodeType.SignificantWhitespace:
                    sb.Append(EscapeXmlText(node.Value ?? ""));
                    break;
                case XmlNodeType.CDATA:
                    sb.Append("<![CDATA[").Append(node.Value ?? "").Append("]]>");
                    break;
                case XmlNodeType.Comment:
                    sb.Append("<!--").Append(node.Value ?? "").Append("-->");
                    break;
                case XmlNodeType.ProcessingInstruction:
                    sb.Append("<?").Append(node.Name);
                    if (!string.IsNullOrEmpty(node.Value)) sb.Append(' ').Append(node.Value);
                    sb.Append("?>");
                    break;
                case XmlNodeType.EntityReference:
                    sb.Append('&').Append(node.Name).Append(';');
                    break;
            }
        }

        public string AsXmlString()
        {
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return "";
            if (this.Kind == SxeNodeKind.Attribute)
            {
                return " " + this.Node.Name + "=\"" + EscapeXmlAttr(this.Node.Value ?? "") + "\"";
            }
            if (this.Doc != null && this.Node == this.Doc.DocumentElement)
            {
                StringBuilder sb = new StringBuilder();
                sb.Append("<?xml version=\"1.0\"");
                if (!string.IsNullOrEmpty(this.DocEncoding))
                {
                    sb.Append(" encoding=\"").Append(this.DocEncoding).Append('"');
                }
                if (!string.IsNullOrEmpty(this.DocStandalone))
                {
                    sb.Append(" standalone=\"").Append(this.DocStandalone).Append('"');
                }
                sb.Append("?>\n");
                WriteLibXmlNode(this.Doc.DocumentElement, sb);
                sb.Append('\n');
                return sb.ToString();
            }
            StringBuilder sub = new StringBuilder();
            WriteLibXmlNode(this.Node, sub);
            return sub.ToString();
        }

        public bool RegisterXPathNamespace(string prefix, string ns)
        {
            if (string.IsNullOrEmpty(prefix)) return false;
            this.XPathNamespaces[prefix] = ns ?? "";
            return true;
        }

        public List<PhpSxeNode> XPath(string expr, out string errKind)
        {
            errKind = null;
            if (this.Kind == SxeNodeKind.Uninitialized)
            {
                errKind = "uninit";
                return null;
            }
            if (this.Kind == SxeNodeKind.Empty || this.Node == null || this.Doc == null)
            {
                return null;
            }
            try
            {
                XPathNavigator nav = this.Node.CreateNavigator();
                if (nav == null) return null;
                XPathExpression xpe = nav.Compile(expr);
                XmlNamespaceManager nsm = new XmlNamespaceManager(this.Doc.NameTable);
                CollectDocNamespaces(this.Doc.DocumentElement, nsm);
                foreach (KeyValuePair<string, string> kv in this.XPathNamespaces)
                {
                    nsm.AddNamespace(kv.Key, kv.Value);
                }
                xpe.SetContext(nsm);
                if (xpe.ReturnType != XPathResultType.NodeSet)
                {
                    string rt = "unknown";
                    if (xpe.ReturnType == XPathResultType.Number) rt = "number";
                    else if (xpe.ReturnType == XPathResultType.String) rt = "string";
                    else if (xpe.ReturnType == XPathResultType.Boolean) rt = "bool";
                    errKind = "non_nodeset:" + rt;
                    return null;
                }
                XPathNodeIterator it = nav.Select(xpe);
                List<PhpSxeNode> list = new List<PhpSxeNode>();
                while (it.MoveNext())
                {
                    IHasXmlNode nodeBridge = it.Current as IHasXmlNode;
                    if (nodeBridge == null) continue;
                    XmlNode hn = nodeBridge.GetNode();
                    if (hn == null) continue;
                    if (hn.NodeType == XmlNodeType.Attribute)
                    {
                        PhpSxeNode an = WrapNode(hn, SxeNodeKind.Attribute, "", false, SxeIterMode.SingleAttr);
                        an.FromXPathAttr = true;
                        list.Add(an);
                    }
                    else if (hn.NodeType == XmlNodeType.Element || hn.NodeType == XmlNodeType.ProcessingInstruction || hn.NodeType == XmlNodeType.Comment)
                    {
                        list.Add(WrapNode(hn, SxeNodeKind.Element, "", false, SxeIterMode.ChildAll));
                    }
                    else if (hn.NodeType == XmlNodeType.Text || hn.NodeType == XmlNodeType.CDATA || hn.NodeType == XmlNodeType.SignificantWhitespace)
                    {
                        list.Add(WrapNode(hn, SxeNodeKind.Element, "", false, SxeIterMode.ChildAll));
                    }
                }
                return list;
            }
            catch
            {
                errKind = "invalid";
                return null;
            }
        }

        private static void CollectDocNamespaces(XmlElement el, XmlNamespaceManager nsm)
        {
            if (el == null) return;
            for (int i = 0; i < el.Attributes.Count; i++)
            {
                XmlAttribute a = el.Attributes[i];
                if (a.Prefix == "xmlns" && !string.IsNullOrEmpty(a.LocalName) && !string.IsNullOrEmpty(a.Value))
                {
                    nsm.AddNamespace(a.LocalName, a.Value);
                }
            }
            for (int i = 0; i < el.ChildNodes.Count; i++)
            {
                XmlElement ch = el.ChildNodes[i] as XmlElement;
                if (ch != null) CollectDocNamespaces(ch, nsm);
            }
        }

        public List<KeyValuePair<string, string>> GetNamespaces(bool recursive)
        {
            List<KeyValuePair<string, string>> res = new List<KeyValuePair<string, string>>();
            Dictionary<string, bool> seen = new Dictionary<string, bool>(StringComparer.Ordinal);
            if (this.Node is XmlElement)
            {
                CollectNodeUsedNamespaces((XmlElement)this.Node, recursive, seen, res);
            }
            return res;
        }

        private static void CollectNodeUsedNamespaces(XmlElement el, bool recursive, Dictionary<string, bool> seen, List<KeyValuePair<string, string>> res)
        {
            if (!string.IsNullOrEmpty(el.NamespaceURI))
            {
                string p = el.Prefix ?? "";
                if (!seen.ContainsKey(p)) { seen[p] = true; res.Add(new KeyValuePair<string, string>(p, el.NamespaceURI)); }
            }
            for (int i = 0; i < el.Attributes.Count; i++)
            {
                XmlAttribute a = el.Attributes[i];
                if (IsNamespaceDeclAttr(a)) continue;
                if (!string.IsNullOrEmpty(a.NamespaceURI))
                {
                    string p = a.Prefix ?? "";
                    if (!seen.ContainsKey(p)) { seen[p] = true; res.Add(new KeyValuePair<string, string>(p, a.NamespaceURI)); }
                }
            }
            if (recursive)
            {
                for (int i = 0; i < el.ChildNodes.Count; i++)
                {
                    XmlElement ch = el.ChildNodes[i] as XmlElement;
                    if (ch != null) CollectNodeUsedNamespaces(ch, true, seen, res);
                }
            }
        }

        public List<KeyValuePair<string, string>> GetDocNamespaces(bool recursive, bool fromRoot)
        {
            List<KeyValuePair<string, string>> res = new List<KeyValuePair<string, string>>();
            Dictionary<string, bool> seen = new Dictionary<string, bool>(StringComparer.Ordinal);
            XmlElement start = (fromRoot && this.Doc != null) ? this.Doc.DocumentElement : (this.Node as XmlElement);
            if (start != null)
            {
                CollectDeclaredNamespaces(start, recursive, seen, res);
            }
            return res;
        }

        private static void CollectDeclaredNamespaces(XmlElement el, bool recursive, Dictionary<string, bool> seen, List<KeyValuePair<string, string>> res)
        {
            for (int i = 0; i < el.Attributes.Count; i++)
            {
                XmlAttribute a = el.Attributes[i];
                if (a.Name == "xmlns")
                {
                    if (!seen.ContainsKey("")) { seen[""] = true; res.Add(new KeyValuePair<string, string>("", a.Value)); }
                }
                else if (a.Prefix == "xmlns")
                {
                    string p = a.LocalName ?? "";
                    if (!seen.ContainsKey(p)) { seen[p] = true; res.Add(new KeyValuePair<string, string>(p, a.Value)); }
                }
            }
            if (recursive)
            {
                for (int i = 0; i < el.ChildNodes.Count; i++)
                {
                    XmlElement ch = el.ChildNodes[i] as XmlElement;
                    if (ch != null) CollectDeclaredNamespaces(ch, true, seen, res);
                }
            }
        }

        public PhpSxeNode CloneNode()
        {
            if (this.Kind == SxeNodeKind.Uninitialized) return MakeUninitialized(this.TargetClassName);
            if (this.Kind == SxeNodeKind.Empty || this.Node == null) return MakeEmpty();
            if (this.Kind == SxeNodeKind.Attribute)
            {
                XmlDocument nd = new XmlDocument();
                nd.PreserveWhitespace = true;
                XmlAttribute clonedAttr = (XmlAttribute)nd.ImportNode(this.Node, true);
                PhpSxeNode c = WrapNode(clonedAttr, SxeNodeKind.Attribute, this.NsUri, this.IsPrefix, this.IterMode);
                c.Doc = nd;
                c.FromXPathAttr = this.FromXPathAttr;
                c.XPathNamespaces = new Dictionary<string, string>(this.XPathNamespaces, StringComparer.Ordinal);
                return c;
            }
            XmlDocument newDoc = new XmlDocument();
            newDoc.PreserveWhitespace = true;
            newDoc.XmlResolver = null;
            if (this.Doc != null && this.Node == this.Doc.DocumentElement)
            {
                for (int i = 0; i < this.Doc.ChildNodes.Count; i++)
                {
                    XmlNode ch = this.Doc.ChildNodes[i];
                    if (ch.NodeType == XmlNodeType.XmlDeclaration) continue;
                    newDoc.AppendChild(newDoc.ImportNode(ch, true));
                }
                PhpSxeNode c = WrapNode(newDoc.DocumentElement, this.Kind, this.NsUri, this.IsPrefix, this.IterMode);
                c.Doc = newDoc;
                c.XPathNamespaces = new Dictionary<string, string>(this.XPathNamespaces, StringComparer.Ordinal);
                return c;
            }
            else
            {
                XmlNode imp = newDoc.ImportNode(this.Node, true);
                newDoc.AppendChild(imp);
                PhpSxeNode c = WrapNode(imp, this.Kind, this.NsUri, this.IsPrefix, this.IterMode);
                c.Doc = newDoc;
                c.XPathNamespaces = new Dictionary<string, string>(this.XPathNamespaces, StringComparer.Ordinal);
                return c;
            }
        }

        public List<SxeIterItem> GetIteratorItems()
        {
            List<SxeIterItem> items = new List<SxeIterItem>();
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return items;
            XmlElement el = this.Node as XmlElement;
            if (el == null) return items;
            if (this.Kind == SxeNodeKind.AttributeList || this.IterMode == SxeIterMode.AttrList)
            {
                List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
                for (int i = 0; i < attrs.Count; i++)
                {
                    SxeIterItem it = new SxeIterItem();
                    it.Key = attrs[i].LocalName;
                    it.Value = WrapNode(attrs[i], SxeNodeKind.Attribute, "", false, SxeIterMode.SingleAttr);
                    items.Add(it);
                }
                return items;
            }
            if (this.IterMode == SxeIterMode.SameNameSiblings)
            {
                List<XmlElement> sibs = GetMatchingSiblings();
                for (int i = 0; i < sibs.Count; i++)
                {
                    SxeIterItem it = new SxeIterItem();
                    it.Key = sibs[i].LocalName;
                    it.Value = WrapNode(sibs[i], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
                    items.Add(it);
                }
                return items;
            }
            List<XmlElement> children = GetMatchingChildren(el, null, this.NsUri, this.IsPrefix);
            for (int i = 0; i < children.Count; i++)
            {
                SxeIterItem it = new SxeIterItem();
                it.Key = children[i].LocalName;
                it.Value = WrapNode(children[i], SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll);
                items.Add(it);
            }
            return items;
        }

        private static bool HasNonWhitespaceDirectText(XmlElement el)
        {
            string txt = GetDirectTextOfNode(el);
            return !string.IsNullOrEmpty(txt) && txt.Trim().Length > 0;
        }

        private static bool HasChildStructure(XmlElement el, string ns, bool isPrefix)
        {
            for (int i = 0; i < el.Attributes.Count; i++)
            {
                if (!IsNamespaceDeclAttr(el.Attributes[i])) return true;
            }
            for (int i = 0; i < el.ChildNodes.Count; i++)
            {
                XmlNode ch = el.ChildNodes[i];
                if (ch.NodeType == XmlNodeType.Element && MatchesNs(ch, ns, isPrefix)) return true;
                if (ch.NodeType == XmlNodeType.Comment || ch.NodeType == XmlNodeType.ProcessingInstruction || ch.NodeType == XmlNodeType.EntityReference) return true;
            }
            return false;
        }

        public List<SxeDumpEntry> GetDumpEntries()
        {
            List<SxeDumpEntry> list = new List<SxeDumpEntry>();
            if (this.Kind == SxeNodeKind.Empty || this.Kind == SxeNodeKind.Uninitialized || this.Node == null) return list;

            if (this.Kind == SxeNodeKind.Attribute)
            {
                if (this.FromXPathAttr)
                {
                    SxeDumpEntry ae = new SxeDumpEntry();
                    ae.Key = "@attributes";
                    ae.Kind = "attrs";
                    ae.AttrDict = new List<KeyValuePair<string, string>>();
                    ae.AttrDict.Add(new KeyValuePair<string, string>(this.Node.LocalName, this.Node.Value ?? ""));
                    list.Add(ae);
                    return list;
                }
                SxeDumpEntry e = new SxeDumpEntry();
                e.Key = "0";
                e.Kind = "text";
                e.TextValue = this.Node.Value ?? "";
                list.Add(e);
                return list;
            }

            if (this.Node.NodeType == XmlNodeType.EntityReference)
            {
                SxeDumpEntry er = new SxeDumpEntry();
                er.Key = this.Node.Name;
                er.Kind = "text";
                er.TextValue = GetDirectTextOfNode(this.Node);
                list.Add(er);
                return list;
            }

            if (this.Node.NodeType == XmlNodeType.Text || this.Node.NodeType == XmlNodeType.CDATA || this.Node.NodeType == XmlNodeType.SignificantWhitespace)
            {
                SxeDumpEntry te0 = new SxeDumpEntry();
                te0.Key = "0";
                te0.Kind = "text";
                te0.TextValue = this.Node.Value ?? "";
                list.Add(te0);
                return list;
            }

            XmlElement el = this.Node as XmlElement;
            if (el == null) return list;

            if (this.Kind == SxeNodeKind.AttributeList || this.IterMode == SxeIterMode.AttrList)
            {
                List<XmlAttribute> attrs0 = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
                if (attrs0.Count > 0)
                {
                    SxeDumpEntry ae0 = new SxeDumpEntry();
                    ae0.Key = "@attributes";
                    ae0.Kind = "attrs";
                    ae0.AttrDict = new List<KeyValuePair<string, string>>();
                    for (int i = 0; i < attrs0.Count; i++)
                    {
                        ae0.AttrDict.Add(new KeyValuePair<string, string>(attrs0[i].LocalName, attrs0[i].Value ?? ""));
                    }
                    list.Add(ae0);
                }
                return list;
            }

            if (this.IterMode == SxeIterMode.SameNameSiblings && !HasChildStructure(el, this.NsUri, this.IsPrefix))
            {
                List<XmlElement> sibs = GetMatchingSiblings();
                bool anyHasText = false;
                for (int si = 0; si < sibs.Count; si++)
                {
                    if (HasNonWhitespaceDirectText(sibs[si])) { anyHasText = true; break; }
                }
                if (anyHasText)
                {
                    for (int si = 0; si < sibs.Count; si++)
                    {
                        SxeDumpEntry se = new SxeDumpEntry();
                        se.Key = si.ToString(System.Globalization.CultureInfo.InvariantCulture);
                        se.Kind = "text";
                        se.TextValue = GetDirectTextOfNode(sibs[si]);
                        list.Add(se);
                    }
                    return list;
                }
            }

            List<XmlAttribute> attrs = GetMatchingAttributes(el, this.NsUri, this.IsPrefix);
            if (attrs.Count > 0)
            {
                SxeDumpEntry ae = new SxeDumpEntry();
                ae.Key = "@attributes";
                ae.Kind = "attrs";
                ae.AttrDict = new List<KeyValuePair<string, string>>();
                for (int i = 0; i < attrs.Count; i++)
                {
                    ae.AttrDict.Add(new KeyValuePair<string, string>(attrs[i].LocalName, attrs[i].Value ?? ""));
                }
                list.Add(ae);
            }

            List<string> orderKeys = new List<string>();
            Dictionary<string, List<SxeDumpSubItem>> groups = new Dictionary<string, List<SxeDumpSubItem>>(StringComparer.Ordinal);
            bool hasChildElemsOrComments = false;

            XmlNodeList cn = el.ChildNodes;
            for (int i = 0; i < cn.Count; i++)
            {
                XmlNode ch = cn[i];
                if (ch.NodeType == XmlNodeType.Comment)
                {
                    hasChildElemsOrComments = true;
                    AddGroupSubItem(orderKeys, groups, "comment", false, null, MakeEmpty());
                }
                else if (ch.NodeType == XmlNodeType.ProcessingInstruction)
                {
                    hasChildElemsOrComments = true;
                    XmlProcessingInstruction pi = (XmlProcessingInstruction)ch;
                    AddGroupSubItem(orderKeys, groups, pi.Target ?? "", false, null, MakeEmpty());
                }
                else if (ch.NodeType == XmlNodeType.EntityReference)
                {
                    hasChildElemsOrComments = true;
                    AddGroupSubItem(orderKeys, groups, ch.Name, false, null, WrapNode(ch, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.ChildAll));
                }
                else if (ch.NodeType == XmlNodeType.Element)
                {
                    XmlElement ce = (XmlElement)ch;
                    if (!MatchesNs(ce, this.NsUri, this.IsPrefix)) continue;
                    hasChildElemsOrComments = true;
                    if (HasNonWhitespaceDirectText(ce))
                    {
                        AddGroupSubItem(orderKeys, groups, ce.LocalName, true, GetDirectTextOfNode(ce), WrapNode(ce, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.SameNameSiblings));
                    }
                    else
                    {
                        AddGroupSubItem(orderKeys, groups, ce.LocalName, false, null, WrapNode(ce, SxeNodeKind.Element, this.NsUri, this.IsPrefix, SxeIterMode.SameNameSiblings));
                    }
                }
            }

            if (!hasChildElemsOrComments && HasNonWhitespaceDirectText(el) && (el.ParentNode is XmlElement || attrs.Count == 0))
            {
                SxeDumpEntry te = new SxeDumpEntry();
                te.Key = "0";
                te.Kind = "text";
                te.TextValue = GetDirectText();
                list.Add(te);
                return list;
            }

            for (int i = 0; i < orderKeys.Count; i++)
            {
                string k = orderKeys[i];
                List<SxeDumpSubItem> grp = groups[k];
                if (grp.Count == 1)
                {
                    SxeDumpEntry one = new SxeDumpEntry();
                    one.Key = k;
                    one.Kind = grp[0].IsText ? "text" : "node";
                    one.TextValue = grp[0].TextValue;
                    one.SingleNode = grp[0].NodeValue;
                    list.Add(one);
                }
                else
                {
                    SxeDumpEntry arr = new SxeDumpEntry();
                    arr.Key = k;
                    arr.Kind = "mixed_array";
                    arr.ArrayItems = grp;
                    list.Add(arr);
                }
            }
            return list;
        }

        private static void AddGroupSubItem(List<string> orderKeys, Dictionary<string, List<SxeDumpSubItem>> groups, string key, bool isText, string textVal, PhpSxeNode node)
        {
            List<SxeDumpSubItem> grp;
            if (!groups.TryGetValue(key, out grp))
            {
                grp = new List<SxeDumpSubItem>();
                groups[key] = grp;
                orderKeys.Add(key);
            }
            SxeDumpSubItem item = new SxeDumpSubItem();
            item.IsText = isText;
            item.TextValue = textVal;
            item.NodeValue = node;
            grp.Add(item);
        }
    }
}
'@

$sxRefs = if ($PSVersionTable.PSEdition -eq 'Core') { $null } else { @('System.Xml.dll') }
Import-AllPhpCachedTypeBlock 'AllPhp.SimpleXmlRuntime.v3' $script:ALLPhpSimpleXmlCsCode $sxRefs
