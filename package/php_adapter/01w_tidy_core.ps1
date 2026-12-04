# Phase 3 Batch 3-31: ext/tidy runtime core (C# 5.0 zero-dependency HTML/XML parser & cleaner)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock (PS 5.1 .NET 4.x & pwsh 7.7 .NET 8+ compatible).

$script:ALLPhpTidyCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace AllPhp.TidyCore
{
    public enum TidyOptKind
    {
        Bool,
        AutoBool,
        Int,
        String,
        Enum,
        ReadOnly
    }

    public sealed class TidyOptionDef
    {
        public string Name;
        public TidyOptKind Kind;
        public object DefaultValue;
        public string Doc;
        public string[] EnumValues;

        public TidyOptionDef(string name, TidyOptKind kind, object defVal, string doc, string[] enumVals)
        {
            Name = name;
            Kind = kind;
            DefaultValue = defVal;
            Doc = doc;
            EnumValues = enumVals;
        }
    }

    public sealed class TidyNodeData
    {
        public string Value;
        public string Name;
        public int Type;
        public int Line;
        public int Column;
        public bool Proprietary;
        public int TagId; // -1 => null
        public List<KeyValuePair<string, string>> Attributes;
        public List<TidyNodeData> Children;
        public TidyNodeData Parent;
        public int SiblingIndex;
        public TidyDoc Owner;
        public int Generation;

        // internal serializer helpers
        internal bool SelfClosing;
        internal bool IsCustom;
    }

    public sealed class TidyDoc
    {
        public int Generation;
        public bool Initialized;
        public bool Cleaned;
        public string Output;
        public string ErrorBuffer;
        public int ErrorCount;
        public int WarningCount;
        public int AccessCount;
        public int ConfigCount;
        public int HtmlVer;
        public bool IsXhtml;
        public bool IsXml;
        public TidyNodeData Root;
        public TidyNodeData HtmlNode;
        public TidyNodeData HeadNode;
        public TidyNodeData BodyNode;
        public Dictionary<string, object> Config;

        public TidyDoc()
        {
            Config = TidyEngine.CreateDefaultConfig();
            Generation = 1;
            Output = "";
            ErrorBuffer = null;
        }
    }

    public static class TidyEngine
    {
        public const int NODETYPE_ROOT = 0;
        public const int NODETYPE_DOCTYPE = 1;
        public const int NODETYPE_COMMENT = 2;
        public const int NODETYPE_PROCINS = 3;
        public const int NODETYPE_TEXT = 4;
        public const int NODETYPE_START = 5;
        public const int NODETYPE_END = 6;
        public const int NODETYPE_STARTEND = 7;
        public const int NODETYPE_CDATA = 8;
        public const int NODETYPE_SECTION = 9;
        public const int NODETYPE_ASP = 10;
        public const int NODETYPE_JSTE = 11;
        public const int NODETYPE_PHP = 12;
        public const int NODETYPE_XMLDECL = 13;

        private static readonly Dictionary<string, int> TagIdMap = BuildTagIdMap();
        private static readonly HashSet<string> VoidTags = BuildVoidTags();
        private static readonly HashSet<string> InlineTags = BuildInlineTags();
        private static readonly Dictionary<string, TidyOptionDef> OptionDefs = BuildOptionDefs();
        private static readonly HashSet<string> ValidEncodings = BuildValidEncodings();

        private static Dictionary<string, int> BuildTagIdMap()
        {
            Dictionary<string, int> m = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            m["a"] = 1; m["abbr"] = 2; m["acronym"] = 3; m["address"] = 4; m["align"] = 5;
            m["applet"] = 6; m["area"] = 7; m["b"] = 8; m["base"] = 9; m["basefont"] = 10;
            m["bdo"] = 11; m["bgsound"] = 12; m["big"] = 13; m["blink"] = 14; m["blockquote"] = 15;
            m["body"] = 16; m["br"] = 17; m["button"] = 18; m["caption"] = 19; m["center"] = 20;
            m["cite"] = 21; m["code"] = 22; m["col"] = 23; m["colgroup"] = 24; m["comment"] = 25;
            m["dd"] = 26; m["del"] = 27; m["dfn"] = 28; m["dir"] = 29; m["div"] = 30;
            m["dl"] = 31; m["dt"] = 32; m["em"] = 33; m["embed"] = 34; m["fieldset"] = 35;
            m["font"] = 36; m["form"] = 37; m["frame"] = 38; m["frameset"] = 39; m["h1"] = 40;
            m["h2"] = 41; m["h3"] = 42; m["h4"] = 43; m["h5"] = 44; m["h6"] = 45;
            m["head"] = 46; m["hr"] = 47; m["html"] = 48; m["i"] = 49; m["iframe"] = 50;
            m["ilayer"] = 51; m["img"] = 52; m["input"] = 53; m["ins"] = 54; m["isindex"] = 55;
            m["kbd"] = 56; m["keygen"] = 57; m["label"] = 58; m["layer"] = 59; m["legend"] = 60;
            m["li"] = 61; m["link"] = 62; m["listing"] = 63; m["map"] = 64; m["marquee"] = 66;
            m["menu"] = 67; m["meta"] = 68; m["multicol"] = 69; m["nobr"] = 70; m["noembed"] = 71;
            m["noframes"] = 72; m["nolayer"] = 73; m["nosave"] = 74; m["noscript"] = 75; m["object"] = 76;
            m["ol"] = 77; m["optgroup"] = 78; m["option"] = 79; m["p"] = 80; m["param"] = 81;
            m["plaintext"] = 83; m["pre"] = 84; m["q"] = 85; m["rb"] = 86; m["rbc"] = 87;
            m["rp"] = 88; m["rt"] = 89; m["rtc"] = 90; m["ruby"] = 91; m["s"] = 92;
            m["samp"] = 93; m["script"] = 94; m["select"] = 95; m["server"] = 96; m["servlet"] = 97;
            m["small"] = 98; m["spacer"] = 99; m["span"] = 100; m["strike"] = 101; m["strong"] = 102;
            m["style"] = 103; m["sub"] = 104; m["sup"] = 105; m["table"] = 107; m["tbody"] = 108;
            m["td"] = 109; m["textarea"] = 110; m["tfoot"] = 111; m["th"] = 112; m["thead"] = 113;
            m["title"] = 114; m["tr"] = 115; m["tt"] = 116; m["u"] = 117; m["ul"] = 118;
            m["var"] = 119; m["wbr"] = 120; m["xmp"] = 121; m["article"] = 123; m["aside"] = 124;
            m["audio"] = 125; m["bdi"] = 126; m["canvas"] = 127; m["command"] = 128; m["datalist"] = 130;
            m["details"] = 131; m["dialog"] = 132; m["figcaption"] = 133; m["figure"] = 134; m["footer"] = 135;
            m["header"] = 136; m["hgroup"] = 137; m["main"] = 138; m["mark"] = 139; m["menuitem"] = 140;
            m["meter"] = 141; m["nav"] = 142; m["output"] = 143; m["progress"] = 144; m["section"] = 145;
            m["source"] = 146; m["summary"] = 147; m["template"] = 148; m["time"] = 149; m["track"] = 150;
            m["video"] = 151;
            return m;
        }

        private static HashSet<string> BuildVoidTags()
        {
            return new HashSet<string>(new string[] {
                "area","base","basefont","bgsound","br","col","command","embed","frame",
                "hr","img","input","isindex","keygen","link","meta","param","source","spacer","track","wbr"
            }, StringComparer.OrdinalIgnoreCase);
        }

        private static HashSet<string> BuildInlineTags()
        {
            return new HashSet<string>(new string[] {
                "a","abbr","acronym","b","basefont","bdi","bdo","big","blink","br","button",
                "cite","code","del","dfn","em","font","i","img","input","ins","kbd","label",
                "map","mark","nobr","q","rb","rbc","rp","rt","rtc","ruby","s","samp","select",
                "small","span","strike","strong","sub","sup","textarea","time","tt","u","var","wbr"
            }, StringComparer.OrdinalIgnoreCase);
        }

        private static HashSet<string> BuildValidEncodings()
        {
            return new HashSet<string>(new string[] {
                "","raw","ascii","latin0","latin1","utf8","utf-8","iso2022","mac","win1252",
                "ibm858","utf16le","utf16be","utf16","big5","shiftjis"
            }, StringComparer.OrdinalIgnoreCase);
        }

        private static Dictionary<string, TidyOptionDef> BuildOptionDefs()
        {
            Dictionary<string, TidyOptionDef> d = new Dictionary<string, TidyOptionDef>(StringComparer.OrdinalIgnoreCase);
            Action<string, TidyOptKind, object, string, string[]> add = delegate(string nm, TidyOptKind k, object dv, string doc, string[] ev) {
                d[nm] = new TidyOptionDef(nm, k, dv, doc, ev);
            };
            add("tidy-mark", TidyOptKind.Bool, false, "This option specifies if Tidy should add a meta element to the document head to indicate that the document has been tidied.", null);
            add("error-file", TidyOptKind.String, "", "This option specifies the error file Tidy uses for errors and warnings.", null);
            add("tab-size", TidyOptKind.Int, 8, "This option specifies the number of columns that Tidy uses between successive tab stops.", null);
            add("newline", TidyOptKind.Enum, "LF", "This option specifies the type of newline used in output.", new string[] { "LF", "CRLF", "CR" });
            add("output-xhtml", TidyOptKind.Bool, false, "This option specifies if Tidy should generate pretty printed output, writing it as extensible HTML.", null);
            add("output-xml", TidyOptKind.Bool, false, "This option specifies if Tidy should pretty print output, writing it as well-formed XML.", null);
            add("output-html", TidyOptKind.Bool, false, "This option specifies if Tidy should generate pretty printed output, writing it as HTML.", null);
            add("input-xml", TidyOptKind.Bool, false, "This option specifies if Tidy should use the XML parser rather than the error correcting HTML parser.", null);
            add("show-body-only", TidyOptKind.AutoBool, 0, "This option specifies if Tidy should print only the contents of the body tag as an HTML fragment.", null);
            add("clean", TidyOptKind.Bool, false, "This option specifies if Tidy should strip out surplus presentational tags and attributes replacing them by style rules and structural markup as appropriate.", null);
            add("indent", TidyOptKind.AutoBool, 0, "This option specifies if Tidy should indent block-level tags.", null);
            add("indent-attributes", TidyOptKind.Bool, false, "This option specifies if Tidy should begin each attribute on a new line.", null);
            add("indent-spaces", TidyOptKind.Int, 2, "This option specifies the number of spaces or tabs that Tidy uses to indent content when indent is enabled.", null);
            add("wrap", TidyOptKind.Int, 68, "This option specifies the right margin Tidy uses for line wrapping. Tidy tries to wrap lines so that they do not exceed this length. Set wrap to zero if you want to disable line wrapping.", null);
            add("ncr", TidyOptKind.Bool, true, "This option specifies if Tidy should allow numeric character references. ", null);
            add("doctype", TidyOptKind.String, "auto", "This option specifies the DOCTYPE declaration generated by Tidy.", null);
            add("doctype-mode", TidyOptKind.ReadOnly, 1, "This option returns the doctype mode determined by Tidy.", null);
            add("markup", TidyOptKind.Bool, true, "This option specifies if Tidy should generate a pretty printed version of the markup.", null);
            add("merge-divs", TidyOptKind.AutoBool, 1, "This option can be used to modify the behavior of clean when set to yes.", null);
            add("quote-marks", TidyOptKind.Bool, false, "This option specifies if Tidy should output quotation marks as entity references.", null);
            add("drop-empty-paras", TidyOptKind.Bool, true, "This option specifies if Tidy should discard empty paragraphs.", null);
            add("accessibility-check", TidyOptKind.Int, 0, "This option specifies what level of accessibility checking, if any, that Tidy should perform.", null);
            add("new-blocklevel-tags", TidyOptKind.String, "", "This option specifies new block-level tags.", null);
            add("new-inline-tags", TidyOptKind.String, "", "This option specifies new non-empty inline tags.", null);
            add("new-empty-tags", TidyOptKind.String, "", "This option specifies new empty inline tags.", null);
            add("new-pre-tags", TidyOptKind.String, "", "This option specifies new tags that are to be processed in exactly the same way as HTML's <pre> element.", null);
            add("custom-tags", TidyOptKind.Enum, "no", "This option specifies if Tidy should accept custom HTML5 tags.", new string[] { "no", "blocklevel", "empty", "inline", "pre" });
            add("char-encoding", TidyOptKind.String, "utf8", "This option specifies the character encoding Tidy uses for both the input and output.", null);
            add("input-encoding", TidyOptKind.String, "utf8", "This option specifies the character encoding Tidy uses for the input.", null);
            add("output-encoding", TidyOptKind.String, "utf8", "This option specifies the character encoding Tidy uses for the output.", null);
            add("hide-comments", TidyOptKind.Bool, false, "This option specifies if Tidy should print out comments.", null);
            add("numeric-entities", TidyOptKind.Bool, false, "This option specifies if Tidy should output entities other than the built-in HTML entities in numeric form.", null);
            add("preserve-entities", TidyOptKind.Bool, false, "This option specifies if Tidy should preserve well-formed entities as found in the input.", null);
            add("quote-nbsp", TidyOptKind.Bool, true, "This option specifies if Tidy should output non-breaking space characters as entities.", null);
            add("show-warnings", TidyOptKind.Bool, true, "This option specifies if Tidy should suppress warnings.", null);
            add("show-errors", TidyOptKind.Int, 6, "This option specifies the number Tidy uses to determine if further errors should be shown.", null);
            add("quiet", TidyOptKind.Bool, false, "This option specifies if Tidy should output the summary of the numbers of errors and warnings.", null);
            add("force-output", TidyOptKind.Bool, false, "This option specifies if Tidy should produce output even if errors are encountered.", null);
            add("vertical-space", TidyOptKind.AutoBool, 0, "This option specifies if Tidy should add some extra empty lines for readability.", null);
            add("add-xml-decl", TidyOptKind.Bool, false, "This option specifies if Tidy should add the XML declaration when outputting XML or XHTML.", null);
            add("logical-emphasis", TidyOptKind.Bool, false, "This option specifies if Tidy should replace any occurrence of <i> with <em> and any occurrence of <b> with <strong>.", null);
            add("fix-uri", TidyOptKind.Bool, true, "This option specifies if Tidy should check attribute values that carry URIs for illegal characters.", null);
            add("lower-literals", TidyOptKind.Bool, true, "This option specifies if Tidy should convert the value of an attribute that takes a list of predefined values to lower case.", null);
            add("repeated-attributes", TidyOptKind.Enum, "keep-first", "This option specifies if Tidy should keep the first or last attribute, if an attribute is repeated.", new string[] { "keep-first", "keep-last" });
            add("sort-attributes", TidyOptKind.Enum, "none", "This option specifies that Tidy should sort attributes within an element.", new string[] { "none", "alpha" });
            add("wrap-attributes", TidyOptKind.Bool, false, "This option specifies if Tidy should line-wrap attribute values.", null);
            add("show-info", TidyOptKind.Bool, true, "This option specifies if Tidy should display info-level messages.", null);
            add("mute", TidyOptKind.String, "", "Use this option to prevent Tidy from displaying certain types of report output.", null);
            add("mute-id", TidyOptKind.Bool, false, "This option specifies if Tidy should display message IDs.", null);
            add("merge-spans", TidyOptKind.AutoBool, 1, "This option can be used to modify the behavior of clean when set to yes.", null);
            add("merge-emphasis", TidyOptKind.Bool, true, "This option specifies if Tidy should merge nested <b> and <i> elements.", null);
            add("enclose-text", TidyOptKind.Bool, false, "This option specifies if Tidy should enclose any text it finds in the body element within a <p> element.", null);
            add("enclose-block-text", TidyOptKind.Bool, false, "This option specifies if Tidy should insert a <p> element to enclose any text it finds in any element that allows mixed content.", null);
            return d;
        }

        public static Dictionary<string, object> CreateDefaultConfig()
        {
            Dictionary<string, object> cfg = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
            foreach (KeyValuePair<string, TidyOptionDef> kv in OptionDefs)
            {
                cfg[kv.Key] = kv.Value.DefaultValue;
            }
            return cfg;
        }

        public static bool IsValidOption(string optName)
        {
            return optName != null && OptionDefs.ContainsKey(optName);
        }

        public static TidyOptionDef GetOptionDef(string optName)
        {
            TidyOptionDef def;
            if (optName != null && OptionDefs.TryGetValue(optName, out def)) return def;
            return null;
        }

        public static bool IsValidEncoding(string enc)
        {
            if (enc == null) return true;
            return ValidEncodings.Contains(enc.Trim());
        }

        public static string GetRelease()
        {
            return "2021/07/10";
        }

        public static string NormalizeBoolEnumError(string optName, string valStr, out bool ok, out object parsedVal)
        {
            ok = false;
            parsedVal = null;
            TidyOptionDef def = GetOptionDef(optName);
            if (def == null)
            {
                return "Unknown Tidy configuration option \"" + optName + "\"";
            }
            if (def.Kind == TidyOptKind.ReadOnly)
            {
                return "Attempting to set read-only option \"" + optName + "\"";
            }
            if (optName.Equals("doctype", StringComparison.OrdinalIgnoreCase))
            {
                string low = (valStr ?? "").Trim().ToLowerInvariant();
                if (low == "html5" || low == "omit" || low == "auto" || low == "strict" || low == "transitional" || low == "loose" || low == "user" || (low.StartsWith("\"") && low.EndsWith("\"")))
                {
                    ok = true;
                    parsedVal = low;
                    return null;
                }
                return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
            }
            if (def.Kind == TidyOptKind.Enum && def.EnumValues != null)
            {
                string low = (valStr ?? "").Trim().ToLowerInvariant();
                if (optName.Equals("custom-tags", StringComparison.OrdinalIgnoreCase))
                {
                    int num;
                    if (low == "no" || low == "false" || low == "0") { ok = true; parsedVal = "no"; return null; }
                    if (low == "yes" || low == "true" || low == "1" || low == "blocklevel") { ok = true; parsedVal = "blocklevel"; return null; }
                    if (low == "empty" || low == "2") { ok = true; parsedVal = "empty"; return null; }
                    if (low == "inline" || low == "3") { ok = true; parsedVal = "inline"; return null; }
                    if (low == "pre" || low == "4") { ok = true; parsedVal = "pre"; return null; }
                    if (int.TryParse(low, out num))
                    {
                        if (num == 0) { ok = true; parsedVal = "no"; return null; }
                        if (num == 1) { ok = true; parsedVal = "blocklevel"; return null; }
                        if (num == 2) { ok = true; parsedVal = "empty"; return null; }
                        if (num == 3) { ok = true; parsedVal = "inline"; return null; }
                        if (num == 4) { ok = true; parsedVal = "pre"; return null; }
                    }
                    return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
                }
                for (int i = 0; i < def.EnumValues.Length; i++)
                {
                    if (string.Equals(def.EnumValues[i], valStr, StringComparison.OrdinalIgnoreCase))
                    {
                        ok = true;
                        parsedVal = def.EnumValues[i];
                        return null;
                    }
                }
                return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
            }
            if (def.Kind == TidyOptKind.Bool)
            {
                string low = (valStr ?? "").Trim().ToLowerInvariant();
                if (low == "1" || low == "true" || low == "yes" || low == "on") { ok = true; parsedVal = true; return null; }
                if (low == "0" || low == "false" || low == "no" || low == "off") { ok = true; parsedVal = false; return null; }
                return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
            }
            if (def.Kind == TidyOptKind.AutoBool)
            {
                string low = (valStr ?? "").Trim().ToLowerInvariant();
                if (low == "0" || low == "false" || low == "no" || low == "off") { ok = true; parsedVal = 0; return null; }
                if (low == "1" || low == "true" || low == "yes" || low == "on") { ok = true; parsedVal = 1; return null; }
                if (low == "2" || low == "auto") { ok = true; parsedVal = 2; return null; }
                return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
            }
            if (def.Kind == TidyOptKind.Int)
            {
                int iv;
                if (int.TryParse((valStr ?? "").Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out iv))
                {
                    ok = true;
                    parsedVal = iv;
                    return null;
                }
                return "TYPE:option \"" + optName + "\" does not accept \"" + valStr + "\" as a value";
            }
            ok = true;
            parsedVal = valStr ?? "";
            return null;
        }

        public static bool LoadConfigFile(string path, Dictionary<string, object> target, out bool hadParseErrors)
        {
            hadParseErrors = false;
            if (string.IsNullOrEmpty(path) || !File.Exists(path)) return false;
            string[] lines = File.ReadAllLines(path, Encoding.UTF8);
            for (int i = 0; i < lines.Length; i++)
            {
                string ln = lines[i].Trim();
                if (ln.Length == 0 || ln.StartsWith("//") || ln.StartsWith("#")) continue;
                int colon = ln.IndexOf(':');
                if (colon <= 0)
                {
                    hadParseErrors = true;
                    continue;
                }
                string k = ln.Substring(0, colon).Trim();
                string v = ln.Substring(colon + 1).Trim();
                bool ok;
                object pv;
                NormalizeBoolEnumError(k, v, out ok, out pv);
                if (ok) target[k] = pv;
                else hadParseErrors = true;
            }
            return true;
        }

        private static bool IsLineEnd(string s, int i)
        {
            return s[i] == '\n' || s[i] == '\r';
        }

        private static HashSet<string> SplitTagList(object val)
        {
            HashSet<string> hs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            string s = val as string;
            if (string.IsNullOrEmpty(s)) return hs;
            string[] parts = s.Split(new char[] { ',', ' ', '\t', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            for (int i = 0; i < parts.Length; i++)
            {
                hs.Add(parts[i].Trim());
            }
            return hs;
        }

        private static bool GetBoolOpt(Dictionary<string, object> cfg, string name, bool def)
        {
            object v;
            if (!cfg.TryGetValue(name, out v) || v == null) return def;
            if (v is bool) return (bool)v;
            if (v is int) return ((int)v) != 0;
            if (v is long) return ((long)v) != 0L;
            return def;
        }

        private static int GetIntOpt(Dictionary<string, object> cfg, string name, int def)
        {
            object v;
            if (!cfg.TryGetValue(name, out v) || v == null) return def;
            if (v is int) return (int)v;
            if (v is long) return (int)(long)v;
            if (v is bool) return ((bool)v) ? 1 : 0;
            return def;
        }

        private static string GetStrOpt(Dictionary<string, object> cfg, string name, string def)
        {
            object v;
            if (!cfg.TryGetValue(name, out v) || v == null) return def;
            return v.ToString();
        }

        public static void ParseDocument(TidyDoc doc, string rawInput, bool doClean)
        {
            doc.Generation++;
            doc.Initialized = true;
            doc.Cleaned = doClean;
            doc.ErrorCount = 0;
            doc.WarningCount = 0;
            doc.AccessCount = 0;
            doc.ConfigCount = 0;
            doc.HtmlVer = 0;

            string input = (rawInput ?? "").Replace("\0", "");
            Dictionary<string, object> cfg = doc.Config;
            bool outputXhtml = GetBoolOpt(cfg, "output-xhtml", false);
            bool outputXml = GetBoolOpt(cfg, "output-xml", false);
            bool inputXml = GetBoolOpt(cfg, "input-xml", false);
            bool markup = GetBoolOpt(cfg, "markup", true);
            string doctypeOpt = GetStrOpt(cfg, "doctype", "auto").ToLowerInvariant();
            string customTagsMode = GetStrOpt(cfg, "custom-tags", "no").ToLowerInvariant();
            string nlOpt = GetStrOpt(cfg, "newline", "LF").ToUpperInvariant();
            string nl = (nlOpt == "CRLF") ? "\r\n" : ((nlOpt == "CR") ? "\r" : "\n");

            HashSet<string> customBlocks = SplitTagList(cfg.ContainsKey("new-blocklevel-tags") ? cfg["new-blocklevel-tags"] : "");
            HashSet<string> customInlines = SplitTagList(cfg.ContainsKey("new-inline-tags") ? cfg["new-inline-tags"] : "");
            HashSet<string> customEmpties = SplitTagList(cfg.ContainsKey("new-empty-tags") ? cfg["new-empty-tags"] : "");
            HashSet<string> customPres = SplitTagList(cfg.ContainsKey("new-pre-tags") ? cfg["new-pre-tags"] : "");

            doc.IsXhtml = outputXhtml;
            doc.IsXml = outputXml || inputXml;

            List<string> msgs = new List<string>();
            TidyNodeData root = NewNode(doc, NODETYPE_ROOT, "", 1, 1);

            bool hasDoctype = false;
            bool hasXmlDecl = false;
            List<TidyNodeData> topNodes = new List<TidyNodeData>();
            Stack<TidyNodeData> elemStack = new Stack<TidyNodeData>();

            int len = input.Length;
            int pos = 0;
            int line = 1;
            int col = 1;
            int firstErrLine = 0;
            int firstErrCol = 0;

            Action<int> advanceTo = delegate(int target) {
                while (pos < target)
                {
                    if (input[pos] == '\n') { line++; col = 1; }
                    else if (input[pos] == '\r')
                    {
                        line++; col = 1;
                        if (pos + 1 < target && input[pos + 1] == '\n') pos++;
                    }
                    else { col++; }
                    pos++;
                }
            };

            Action<TidyNodeData> appendNode = delegate(TidyNodeData n) {
                if (elemStack.Count > 0)
                {
                    AddChild(elemStack.Peek(), n);
                }
                else
                {
                    topNodes.Add(n);
                }
            };

            while (pos < len)
            {
                int lt = input.IndexOf('<', pos);
                if (lt < 0)
                {
                    string txt = input.Substring(pos);
                    if (txt.Length > 0)
                    {
                        TidyNodeData tn = NewNode(doc, NODETYPE_TEXT, "", line, col);
                        tn.Value = txt;
                        appendNode(tn);
                    }
                    advanceTo(len);
                    break;
                }
                if (lt > pos)
                {
                    string txt = input.Substring(pos, lt - pos);
                    TidyNodeData tn = NewNode(doc, NODETYPE_TEXT, "", line, col);
                    tn.Value = txt;
                    appendNode(tn);
                    advanceTo(lt);
                }

                int startLine = line;
                int startCol = col;

                // ASP <% ... %>
                if (pos + 1 < len && input[pos + 1] == '%')
                {
                    int end = input.IndexOf("%>", pos + 2, StringComparison.Ordinal);
                    if (end < 0) end = len - 2;
                    int nextPos = Math.Min(len, end + 2);
                    string raw = input.Substring(pos, nextPos - pos);
                    TidyNodeData an = NewNode(doc, NODETYPE_ASP, "", startLine, startCol);
                    an.Value = raw;
                    appendNode(an);
                    advanceTo(nextPos);
                    continue;
                }
                // JSTE <# ... #>
                if (pos + 1 < len && input[pos + 1] == '#')
                {
                    int end = input.IndexOf("#>", pos + 2, StringComparison.Ordinal);
                    if (end < 0) end = len - 2;
                    int nextPos = Math.Min(len, end + 2);
                    string raw = input.Substring(pos, nextPos - pos);
                    TidyNodeData jn = NewNode(doc, NODETYPE_JSTE, "", startLine, startCol);
                    jn.Value = raw;
                    appendNode(jn);
                    advanceTo(nextPos);
                    continue;
                }
                // PHP <?php or <?= or <? (not <?xml)
                if (pos + 1 < len && input[pos + 1] == '?')
                {
                    int end = input.IndexOf("?>", pos + 2, StringComparison.Ordinal);
                    if (end < 0) end = len - 2;
                    int nextPos = Math.Min(len, end + 2);
                    string raw = input.Substring(pos, nextPos - pos);
                    if (raw.StartsWith("<?xml", StringComparison.OrdinalIgnoreCase))
                    {
                        hasXmlDecl = true;
                        TidyNodeData xn = NewNode(doc, NODETYPE_XMLDECL, "", startLine, startCol);
                        xn.Value = raw;
                        appendNode(xn);
                    }
                    else if (raw.StartsWith("<?php", StringComparison.OrdinalIgnoreCase) || raw.StartsWith("<?=", StringComparison.OrdinalIgnoreCase) || raw.StartsWith("<? ", StringComparison.OrdinalIgnoreCase))
                    {
                        TidyNodeData pn = NewNode(doc, NODETYPE_PHP, "", startLine, startCol);
                        pn.Value = raw;
                        appendNode(pn);
                    }
                    else
                    {
                        TidyNodeData pin = NewNode(doc, NODETYPE_PROCINS, "", startLine, startCol);
                        pin.Value = raw;
                        appendNode(pin);
                    }
                    advanceTo(nextPos);
                    continue;
                }
                // Comment <!-- ... -->
                if (pos + 3 < len && input.Substring(pos, 4) == "<!--")
                {
                    int end = input.IndexOf("-->", pos + 4, StringComparison.Ordinal);
                    if (end < 0) end = len - 3;
                    int nextPos = Math.Min(len, end + 3);
                    string raw = input.Substring(pos, nextPos - pos);
                    TidyNodeData cn = NewNode(doc, NODETYPE_COMMENT, "", startLine, startCol);
                    cn.Value = raw;
                    appendNode(cn);
                    advanceTo(nextPos);
                    continue;
                }
                // CDATA <![CDATA[ ... ]]>
                if (pos + 8 < len && input.Substring(pos, 9).Equals("<![CDATA[", StringComparison.OrdinalIgnoreCase))
                {
                    int end = input.IndexOf("]]>", pos + 9, StringComparison.Ordinal);
                    if (end < 0) end = len - 3;
                    int nextPos = Math.Min(len, end + 3);
                    string raw = input.Substring(pos, nextPos - pos);
                    TidyNodeData cdn = NewNode(doc, NODETYPE_CDATA, "", startLine, startCol);
                    cdn.Value = raw;
                    appendNode(cdn);
                    advanceTo(nextPos);
                    continue;
                }
                // DOCTYPE <!DOCTYPE ...>
                if (pos + 9 < len && input.Substring(pos, 9).Equals("<!DOCTYPE", StringComparison.OrdinalIgnoreCase))
                {
                    int gt = input.IndexOf('>', pos + 9);
                    if (gt < 0) gt = len - 1;
                    int nextPos = gt + 1;
                    string raw = input.Substring(pos, nextPos - pos);
                    hasDoctype = true;
                    if (raw.IndexOf("3.2", StringComparison.Ordinal) >= 0) doc.HtmlVer = 32;
                    else if (raw.IndexOf("4.01", StringComparison.Ordinal) >= 0) doc.HtmlVer = 401;
                    else if (raw.IndexOf("4.0", StringComparison.Ordinal) >= 0) doc.HtmlVer = 4;
                    else doc.HtmlVer = 5;
                    if (raw.IndexOf("XHTML", StringComparison.OrdinalIgnoreCase) >= 0) doc.IsXhtml = true;
                    TidyNodeData dn = NewNode(doc, NODETYPE_DOCTYPE, "", startLine, startCol);
                    dn.Value = raw;
                    appendNode(dn);
                    advanceTo(nextPos);
                    continue;
                }

                // Closing or opening tag
                int closeGt = FindTagEnd(input, pos + 1);
                if (closeGt < 0)
                {
                    string rem = input.Substring(pos);
                    TidyNodeData tn = NewNode(doc, NODETYPE_TEXT, "", startLine, startCol);
                    tn.Value = rem;
                    appendNode(tn);
                    advanceTo(len);
                    break;
                }

                string inner = input.Substring(pos + 1, closeGt - pos - 1).Trim();
                int nextP = closeGt + 1;

                if (inner.Length == 0)
                {
                    advanceTo(nextP);
                    continue;
                }

                if (inner[0] == '/')
                {
                    string closeName = inner.Substring(1).Trim().ToLowerInvariant();
                    int sp = closeName.IndexOfAny(new char[] { ' ', '\t', '\r', '\n' });
                    if (sp > 0) closeName = closeName.Substring(0, sp);

                    bool matched = false;
                    foreach (TidyNodeData stn in elemStack)
                    {
                        if (string.Equals(stn.Name, closeName, StringComparison.OrdinalIgnoreCase))
                        {
                            matched = true;
                            break;
                        }
                    }
                    if (!matched)
                    {
                        doc.WarningCount++;
                        msgs.Add("line " + startLine + " column " + startCol + " - Warning: discarding unexpected </" + closeName + ">");
                    }
                    else
                    {
                        while (elemStack.Count > 0)
                        {
                            TidyNodeData popped = elemStack.Pop();
                            if (string.Equals(popped.Name, closeName, StringComparison.OrdinalIgnoreCase))
                            {
                                if (popped.Name == "html" && (popped.Children == null || popped.Children.Count == 0))
                                {
                                    doc.WarningCount++;
                                    msgs.Add("line " + startLine + " column " + startCol + " - Warning: discarding unexpected </html>");
                                }
                                break;
                            }
                            else
                            {
                                doc.WarningCount++;
                                msgs.Add("line " + startLine + " column " + startCol + " - Warning: missing </" + popped.Name + ">");
                            }
                        }
                    }
                    advanceTo(nextP);
                    continue;
                }

                bool selfClose = false;
                if (inner.EndsWith("/"))
                {
                    selfClose = true;
                    inner = inner.Substring(0, inner.Length - 1).TrimEnd();
                }

                string tagName;
                List<KeyValuePair<string, string>> attrs = ParseTagHeader(inner, out tagName);
                string tagLow = tagName.ToLowerInvariant();

                int tid = -1;
                bool knownStd = TagIdMap.TryGetValue(tagLow, out tid);
                bool knownCustom = customBlocks.Contains(tagLow) || customInlines.Contains(tagLow) || customEmpties.Contains(tagLow) || customPres.Contains(tagLow) || (!string.IsNullOrEmpty(customTagsMode) && customTagsMode != "no");
                bool isCustomTag = !knownStd && knownCustom;

                if (!inputXml && !knownStd && !knownCustom)
                {
                    if (firstErrLine == 0) { firstErrLine = startLine; firstErrCol = startCol; }
                    doc.ErrorCount++;
                    doc.WarningCount++;
                    msgs.Add("line " + startLine + " column " + startCol + " - Error: <" + tagLow + "> is not recognized!");
                    msgs.Add("line " + startLine + " column " + startCol + " - Warning: discarding unexpected <" + tagLow + ">");
                    advanceTo(nextP);
                    continue;
                }

                TidyNodeData en = NewNode(doc, NODETYPE_START, tagLow, startLine, startCol);
                en.TagId = knownStd ? tid : -1;
                en.Proprietary = isCustomTag && !customBlocks.Contains(tagLow) && !customInlines.Contains(tagLow) && !customEmpties.Contains(tagLow) && !customPres.Contains(tagLow);
                en.IsCustom = isCustomTag;
                if (attrs != null && attrs.Count > 0) en.Attributes = attrs;
                en.SelfClosing = selfClose || VoidTags.Contains(tagLow) || customEmpties.Contains(tagLow) || (isCustomTag && customTagsMode == "empty");

                appendNode(en);
                if (!en.SelfClosing)
                {
                    elemStack.Push(en);
                }
                advanceTo(nextP);
            }

            if (!hasDoctype && !inputXml && !outputXml)
            {
                doc.WarningCount++;
                msgs.Insert(0, "line 1 column 1 - Warning: missing <!DOCTYPE> declaration");
            }

            if (!inputXml && !outputXml)
            {
                int tLine = (firstErrLine > 0) ? firstErrLine : line;
                int tCol = (firstErrLine > 0) ? firstErrCol : col;
                AssembleHtmlTree(doc, root, topNodes, hasDoctype, hasXmlDecl, doClean, doctypeOpt, msgs, customBlocks, customInlines, customEmpties, tLine, tCol);
                TrimWhitespaceNodes(root, customInlines, customPres, customEmpties);
            }
            else
            {
                for (int i = 0; i < topNodes.Count; i++) AddChild(root, topNodes[i]);
            }

            if (doc.HtmlVer == 0 && (hasDoctype || doClean)) doc.HtmlVer = 5;

            // Compute node serialized Values and Root tree links
            AssignTreeMeta(root, null, 0);
            SerializeNodeValues(root, cfg, nl, customInlines, customBlocks, customEmpties);

            doc.Root = root;

            if (!markup)
            {
                doc.Output = "";
            }
            else if (GetIntOpt(cfg, "show-body-only", 0) == 1 && doc.BodyNode != null)
            {
                StringBuilder bsb = new StringBuilder();
                if (doc.BodyNode.Children != null)
                {
                    for (int i = 0; i < doc.BodyNode.Children.Count; i++)
                    {
                        bsb.Append(doc.BodyNode.Children[i].Value);
                    }
                }
                string bodyOut = bsb.ToString().TrimEnd('\r', '\n');
                doc.Output = bodyOut.Length > 0 ? (bodyOut + nl) : "";
            }
            else
            {
                doc.Output = root.Value ?? "";
            }

            if (msgs.Count > 0)
            {
                doc.ErrorBuffer = string.Join(nl, msgs.ToArray()) + nl;
            }
            else
            {
                doc.ErrorBuffer = "";
            }
        }

        public static void Diagnose(TidyDoc doc)
        {
            if (doc == null || !doc.Initialized) return;
            string nlOpt = GetStrOpt(doc.Config, "newline", "LF").ToUpperInvariant();
            string nl = (nlOpt == "CRLF") ? "\r\n" : ((nlOpt == "CR") ? "\r" : "\n");
            List<string> lines = new List<string>();
            if (!string.IsNullOrEmpty(doc.ErrorBuffer))
            {
                lines.Add(doc.ErrorBuffer.TrimEnd('\r', '\n'));
            }
            string verStr = (doc.HtmlVer == 32) ? "HTML 3.2" : ((doc.HtmlVer == 401) ? "HTML 4.01" : "HTML5");
            lines.Add("Info: Document content looks like " + verStr);
            if (doc.WarningCount == 0 && doc.ErrorCount == 0)
            {
                lines.Add("No warnings or errors were found.");
            }
            else
            {
                lines.Add("Tidy found " + doc.WarningCount + " warnings and " + doc.ErrorCount + " errors!");
            }
            doc.ErrorBuffer = string.Join(nl, lines.ToArray()) + nl;
        }

        private static int FindTagEnd(string s, int start)
        {
            char quote = '\0';
            for (int i = start; i < s.Length; i++)
            {
                char c = s[i];
                if (quote != '\0')
                {
                    if (c == quote) quote = '\0';
                }
                else
                {
                    if (c == '"' || c == '\'') quote = c;
                    else if (c == '>') return i;
                }
            }
            return -1;
        }

        private static List<KeyValuePair<string, string>> ParseTagHeader(string inner, out string tagName)
        {
            int idx = 0;
            int n = inner.Length;
            while (idx < n && !char.IsWhiteSpace(inner[idx])) idx++;
            tagName = inner.Substring(0, idx);
            List<KeyValuePair<string, string>> list = new List<KeyValuePair<string, string>>();
            while (idx < n)
            {
                while (idx < n && char.IsWhiteSpace(inner[idx])) idx++;
                if (idx >= n) break;
                int ks = idx;
                while (idx < n && !char.IsWhiteSpace(inner[idx]) && inner[idx] != '=') idx++;
                string aName = inner.Substring(ks, idx - ks).ToLowerInvariant();
                while (idx < n && char.IsWhiteSpace(inner[idx])) idx++;
                string aVal = "";
                if (idx < n && inner[idx] == '=')
                {
                    idx++;
                    while (idx < n && char.IsWhiteSpace(inner[idx])) idx++;
                    if (idx < n && (inner[idx] == '"' || inner[idx] == '\''))
                    {
                        char q = inner[idx++];
                        int vs = idx;
                        while (idx < n && inner[idx] != q) idx++;
                        aVal = inner.Substring(vs, idx - vs);
                        if (idx < n && inner[idx] == q) idx++;
                    }
                    else
                    {
                        int vs = idx;
                        while (idx < n && !char.IsWhiteSpace(inner[idx])) idx++;
                        aVal = inner.Substring(vs, idx - vs);
                    }
                }
                list.Add(new KeyValuePair<string, string>(aName, aVal));
            }
            return list;
        }

        private static TidyNodeData NewNode(TidyDoc doc, int type, string name, int line, int col)
        {
            TidyNodeData n = new TidyNodeData();
            n.Owner = doc;
            n.Generation = doc.Generation;
            n.Type = type;
            n.Name = name ?? "";
            n.Line = line;
            n.Column = col;
            n.TagId = -1;
            n.Value = "";
            return n;
        }

        private static void AddChild(TidyNodeData parent, TidyNodeData child)
        {
            if (parent.Children == null) parent.Children = new List<TidyNodeData>();
            child.Parent = parent;
            parent.Children.Add(child);
        }

        private static void TrimWhitespaceNodes(TidyNodeData node, HashSet<string> customInlines, HashSet<string> customPres, HashSet<string> customEmpties)
        {
            if (node.Children == null) return;
            bool isPre = (node.Type == NODETYPE_START && (node.Name == "pre" || node.Name == "textarea" || node.Name == "script" || node.Name == "style" || customPres.Contains(node.Name)));
            if (!isPre)
            {
                bool isContainer = (node.Type == NODETYPE_ROOT || !IsInlineNode(node, customInlines, customEmpties));
                List<TidyNodeData> filtered = new List<TidyNodeData>();
                for (int i = 0; i < node.Children.Count; i++)
                {
                    TidyNodeData ch = node.Children[i];
                    if (ch.Type == NODETYPE_TEXT)
                    {
                        if (isContainer && string.IsNullOrEmpty((ch.Value ?? "").Trim()))
                        {
                            continue;
                        }
                        if (i == node.Children.Count - 1 && !string.IsNullOrEmpty(ch.Value))
                        {
                            ch.Value = ch.Value.TrimEnd('\r', '\n');
                        }
                    }
                    filtered.Add(ch);
                }
                node.Children = filtered.Count > 0 ? filtered : null;
            }
            if (node.Children != null)
            {
                for (int i = 0; i < node.Children.Count; i++)
                {
                    TrimWhitespaceNodes(node.Children[i], customInlines, customPres, customEmpties);
                }
            }
        }

        private static void AssembleHtmlTree(
            TidyDoc doc,
            TidyNodeData root,
            List<TidyNodeData> topNodes,
            bool hasDoctype,
            bool hasXmlDecl,
            bool doClean,
            string doctypeOpt,
            List<string> msgs,
            HashSet<string> customBlocks,
            HashSet<string> customInlines,
            HashSet<string> customEmpties,
            int endLine,
            int endCol)
        {
            TidyNodeData doctypeNode = null;
            TidyNodeData xmlDeclNode = null;
            TidyNodeData htmlNode = null;
            List<TidyNodeData> leadingOutside = new List<TidyNodeData>();
            List<TidyNodeData> looseBody = new List<TidyNodeData>();

            for (int i = 0; i < topNodes.Count; i++)
            {
                TidyNodeData tn = topNodes[i];
                if (tn.Type == NODETYPE_DOCTYPE && doctypeNode == null) doctypeNode = tn;
                else if (tn.Type == NODETYPE_XMLDECL && xmlDeclNode == null) xmlDeclNode = tn;
                else if (tn.Type == NODETYPE_START && tn.Name == "html" && htmlNode == null) htmlNode = tn;
                else if (htmlNode == null && (tn.Type == NODETYPE_ASP || tn.Type == NODETYPE_JSTE || (tn.IsCustom && tn.SelfClosing))) leadingOutside.Add(tn);
                else if (tn.Type == NODETYPE_TEXT && string.IsNullOrEmpty(tn.Value.Trim())) continue;
                else looseBody.Add(tn);
            }

            if (doc.IsXhtml && !hasXmlDecl)
            {
                string outEnc = GetStrOpt(doc.Config, "output-encoding", GetStrOpt(doc.Config, "char-encoding", "utf8")).ToLowerInvariant();
                string encDecl = (outEnc == "latin1") ? "iso-8859-1" : "utf-8";
                xmlDeclNode = NewNode(doc, NODETYPE_XMLDECL, "", 1, 1);
                xmlDeclNode.Value = "<?xml version=\"1.0\" encoding=\"" + encDecl + "\"?>";
            }
            if (xmlDeclNode != null) AddChild(root, xmlDeclNode);

            for (int i = 0; i < leadingOutside.Count; i++) AddChild(root, leadingOutside[i]);

            if (doctypeNode != null)
            {
                if (doctypeOpt != "omit") AddChild(root, doctypeNode);
            }
            else if (doClean && doctypeOpt != "omit")
            {
                TidyNodeData genDt = NewNode(doc, NODETYPE_DOCTYPE, "", 1, 1);
                if (doc.IsXhtml)
                    genDt.Value = "<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Transitional//EN\" \"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd\">";
                else
                    genDt.Value = "<!DOCTYPE html>";
                AddChild(root, genDt);
            }

            if (htmlNode == null)
            {
                htmlNode = NewNode(doc, NODETYPE_START, "html", 1, 1);
                htmlNode.TagId = 48;
            }
            if (doc.IsXhtml)
            {
                if (htmlNode.Attributes == null) htmlNode.Attributes = new List<KeyValuePair<string, string>>();
                bool hasXmlns = false;
                for (int i = 0; i < htmlNode.Attributes.Count; i++)
                {
                    if (htmlNode.Attributes[i].Key == "xmlns") { hasXmlns = true; break; }
                }
                if (!hasXmlns) htmlNode.Attributes.Insert(0, new KeyValuePair<string, string>("xmlns", "http://www.w3.org/1999/xhtml"));
            }

            TidyNodeData headNode = null;
            TidyNodeData bodyNode = null;
            TidyNodeData framesetNode = null;
            List<TidyNodeData> htmlPreserved = new List<TidyNodeData>();
            List<TidyNodeData> extraForBody = new List<TidyNodeData>();

            if (htmlNode.Children != null)
            {
                for (int i = 0; i < htmlNode.Children.Count; i++)
                {
                    TidyNodeData c = htmlNode.Children[i];
                    if (c.Type == NODETYPE_START && c.Name == "head" && headNode == null) headNode = c;
                    else if (c.Type == NODETYPE_START && c.Name == "body" && bodyNode == null) bodyNode = c;
                    else if (c.Type == NODETYPE_START && c.Name == "frameset" && framesetNode == null) framesetNode = c;
                    else if (c.Type == NODETYPE_PHP || c.Type == NODETYPE_ASP || c.Type == NODETYPE_JSTE) htmlPreserved.Add(c);
                    else if (c.Type == NODETYPE_TEXT && string.IsNullOrEmpty(c.Value.Trim())) continue;
                    else extraForBody.Add(c);
                }
            }

            for (int i = 0; i < looseBody.Count; i++)
            {
                TidyNodeData c = looseBody[i];
                if (c.Type == NODETYPE_START && c.Name == "head" && headNode == null) headNode = c;
                else if (c.Type == NODETYPE_START && c.Name == "body" && bodyNode == null) bodyNode = c;
                else if (c.Type == NODETYPE_START && c.Name == "frameset" && framesetNode == null) framesetNode = c;
                else if (c.Type == NODETYPE_TEXT && string.IsNullOrEmpty(c.Value.Trim())) continue;
                else extraForBody.Add(c);
            }

            if (headNode == null)
            {
                int hl = (bodyNode != null) ? bodyNode.Line : htmlNode.Line;
                int hc = (bodyNode != null) ? bodyNode.Column : htmlNode.Column;
                headNode = NewNode(doc, NODETYPE_START, "head", hl, hc);
                headNode.TagId = 46;
            }
            bool hasTitle = false;
            if (headNode.Children != null)
            {
                for (int i = 0; i < headNode.Children.Count; i++)
                {
                    if (headNode.Children[i].Name == "title") { hasTitle = true; break; }
                }
            }
            if (!hasTitle)
            {
                doc.WarningCount++;
                msgs.Add("line " + endLine + " column " + endCol + " - Warning: inserting missing 'title' element");
                TidyNodeData titleNode = NewNode(doc, NODETYPE_START, "title", endLine, endCol);
                titleNode.TagId = 114;
                AddChild(headNode, titleNode);
            }

            htmlNode.Children = new List<TidyNodeData>();
            for (int i = 0; i < htmlPreserved.Count; i++) AddChild(htmlNode, htmlPreserved[i]);
            AddChild(htmlNode, headNode);

            if (framesetNode != null)
            {
                AddChild(htmlNode, framesetNode);
                bodyNode = null;
            }
            else
            {
                if (bodyNode == null)
                {
                    bodyNode = NewNode(doc, NODETYPE_START, "body", htmlNode.Line, htmlNode.Column);
                    bodyNode.TagId = 16;
                }
                for (int i = 0; i < extraForBody.Count; i++) AddChild(bodyNode, extraForBody[i]);
                AddChild(htmlNode, bodyNode);
            }

            AddChild(root, htmlNode);
            doc.HtmlNode = htmlNode;
            doc.HeadNode = headNode;
            doc.BodyNode = bodyNode;
        }

        private static void AssignTreeMeta(TidyNodeData node, TidyNodeData parent, int sibIdx)
        {
            node.Parent = parent;
            node.SiblingIndex = sibIdx;
            if (node.Children != null)
            {
                if (node.Children.Count == 0)
                {
                    node.Children = null;
                    return;
                }
                for (int i = 0; i < node.Children.Count; i++)
                {
                    AssignTreeMeta(node.Children[i], node, i);
                }
            }
        }

        private static bool IsInlineNode(TidyNodeData n, HashSet<string> customInlines, HashSet<string> customEmpties)
        {
            if (n.Type == NODETYPE_TEXT || n.Type == NODETYPE_COMMENT || n.Type == NODETYPE_CDATA ||
                n.Type == NODETYPE_PHP || n.Type == NODETYPE_ASP || n.Type == NODETYPE_JSTE)
                return true;
            if (n.Type == NODETYPE_START)
            {
                return InlineTags.Contains(n.Name) || customInlines.Contains(n.Name) || customEmpties.Contains(n.Name);
            }
            return false;
        }

        private static string FormatAttrs(TidyNodeData n)
        {
            if (n.Attributes == null || n.Attributes.Count == 0) return "";
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < n.Attributes.Count; i++)
            {
                sb.Append(' ');
                sb.Append(n.Attributes[i].Key);
                sb.Append("=\"");
                sb.Append(n.Attributes[i].Value ?? "");
                sb.Append('"');
            }
            return sb.ToString();
        }

        private static void SerializeNodeValues(
            TidyNodeData node,
            Dictionary<string, object> cfg,
            string nl,
            HashSet<string> customInlines,
            HashSet<string> customBlocks,
            HashSet<string> customEmpties)
        {
            if (node.Children != null)
            {
                for (int i = 0; i < node.Children.Count; i++)
                {
                    SerializeNodeValues(node.Children[i], cfg, nl, customInlines, customBlocks, customEmpties);
                }
            }

            if (node.Type == NODETYPE_ROOT)
            {
                StringBuilder rsb = new StringBuilder();
                if (node.Children != null)
                {
                    for (int i = 0; i < node.Children.Count; i++)
                    {
                        TidyNodeData ch = node.Children[i];
                        string v = ch.Value ?? "";
                        rsb.Append(v);
                        if (i + 1 < node.Children.Count && v.Length > 0 && !v.EndsWith(nl))
                        {
                            rsb.Append(nl);
                        }
                    }
                }
                node.Value = rsb.ToString();
                return;
            }

            if (node.Type != NODETYPE_START)
            {
                return;
            }

            bool isXhtml = GetBoolOpt(cfg, "output-xhtml", false);
            string openTag = "<" + node.Name + FormatAttrs(node) + ">";
            if (node.SelfClosing)
            {
                if (isXhtml && VoidTags.Contains(node.Name))
                {
                    node.Value = "<" + node.Name + FormatAttrs(node) + " />";
                }
                else
                {
                    node.Value = openTag;
                }
                return;
            }

            if (node.Name == "html")
            {
                StringBuilder hsb = new StringBuilder();
                hsb.Append(openTag);
                hsb.Append(nl);
                if (node.Children != null)
                {
                    for (int i = 0; i < node.Children.Count; i++)
                    {
                        string cv = node.Children[i].Value ?? "";
                        hsb.Append(cv);
                        if (cv.Length > 0 && !cv.EndsWith(nl)) hsb.Append(nl);
                    }
                }
                hsb.Append("</html>");
                node.Value = hsb.ToString();
                return;
            }

            if (node.Name == "head" || node.Name == "body" || node.Name == "frameset" ||
                customBlocks.Contains(node.Name) || node.Name == "div")
            {
                bool hasChildren = (node.Children != null && node.Children.Count > 0);
                if (!hasChildren && customBlocks.Contains(node.Name))
                {
                    node.Value = openTag + "</" + node.Name + ">";
                    return;
                }
                StringBuilder bsb = new StringBuilder();
                bsb.Append(openTag);
                bool onlySingleText = (hasChildren && node.Children.Count == 1 && node.Children[0].Type == NODETYPE_TEXT);
                if ((!onlySingleText && node.Name != "div") || (onlySingleText && node.Name == "body"))
                {
                    bsb.Append(nl);
                }
                if (hasChildren)
                {
                    for (int i = 0; i < node.Children.Count; i++)
                    {
                        TidyNodeData c = node.Children[i];
                        string cv = c.Value ?? "";
                        if (onlySingleText && node.Name == "body") cv = cv.Trim('\r', '\n');
                        bsb.Append(cv);
                        if (i + 1 < node.Children.Count && !IsInlineNode(c, customInlines, customEmpties) && cv.Length > 0 && !cv.EndsWith(nl))
                        {
                            bsb.Append(nl);
                        }
                    }
                }
                if ((!onlySingleText && node.Name != "div") || (onlySingleText && node.Name == "body"))
                {
                    if (!bsb.ToString().EndsWith(nl)) bsb.Append(nl);
                }
                bsb.Append("</").Append(node.Name).Append('>');
                if (node.Name == "head" || node.Name == "body") bsb.Append(nl);
                node.Value = bsb.ToString();
                return;
            }

            StringBuilder isb = new StringBuilder();
            isb.Append(openTag);
            if (node.Children != null)
            {
                for (int i = 0; i < node.Children.Count; i++)
                {
                    isb.Append(node.Children[i].Value ?? "");
                }
            }
            isb.Append("</").Append(node.Name).Append('>');
            if (node.Name == "title") isb.Append(nl);
            node.Value = isb.ToString();
        }
    }
}
'@

if (-not ('AllPhp.TidyCore.TidyEngine' -as [type])) {
    Import-AllPhpCachedTypeBlock 'tidy' $script:ALLPhpTidyCsCode
}
