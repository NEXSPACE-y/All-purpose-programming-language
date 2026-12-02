# Compiled once per session via Import-AllPhpCachedTypeBlock (C# 5.0 compatible).
$script:ALLPhpSessionCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using System.Text;

namespace AllPhp.SessionCore
{
    public sealed class SessionFilesOpResult
    {
        public bool Ok;
        public byte[] Data;
        public string Error;
    }

    public sealed class SessionFilesHandler : IDisposable
    {
        private int _dirDepth;
        private string _fileMode;
        private string _baseDir;
        private bool _isOpen;
        private bool _invalidSavePath;
        private FileStream _lockedStream;
        private string _lockedPath;

        public bool IsOpen
        {
            get { return _isOpen; }
        }

        public string BaseDir
        {
            get { return _baseDir ?? ""; }
        }

        public static bool IsValidSidChar(char c)
        {
            if (c >= 'a' && c <= 'z') return true;
            if (c >= 'A' && c <= 'Z') return true;
            if (c >= '0' && c <= '9') return true;
            return (c == '-' || c == ',');
        }

        public static bool IsValidSid(string id)
        {
            if (string.IsNullOrEmpty(id)) return false;
            if (id.Length > 256) return false;
            for (int i = 0; i < id.Length; i++)
            {
                if (!IsValidSidChar(id[i])) return false;
            }
            return true;
        }

        public static bool IsValidPrefix(string prefix)
        {
            if (prefix == null) return true;
            if (prefix.Length > 256) return false;
            for (int i = 0; i < prefix.Length; i++)
            {
                if (!IsValidSidChar(prefix[i])) return false;
            }
            return true;
        }

        public static string CreateSid(int length, int bitsPerChar)
        {
            if (length < 22) length = 22;
            if (length > 256) length = 256;
            string alphabet;
            if (bitsPerChar == 5)
            {
                alphabet = "0123456789abcdefghijklmnopqrstuv";
            }
            else if (bitsPerChar == 6)
            {
                alphabet = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ,-";
            }
            else
            {
                alphabet = "0123456789abcdef";
            }

            int mask = alphabet.Length - 1;
            byte[] buf = new byte[length];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create())
            {
                rng.GetBytes(buf);
            }
            char[] chars = new char[length];
            for (int i = 0; i < length; i++)
            {
                chars[i] = alphabet[buf[i] & mask];
            }
            return new string(chars);
        }

        public SessionFilesOpResult Open(string savePath, string sessionName)
        {
            SessionFilesOpResult res = new SessionFilesOpResult();
            CloseLockedStream();
            _dirDepth = 0;
            _fileMode = "0600";
            _baseDir = "";
            _isOpen = false;
            _invalidSavePath = false;

            string raw = (savePath ?? "").Trim();
            string dirPart = raw;

            if (raw.IndexOf(';') >= 0)
            {
                string[] parts = raw.Split(';');
                if (parts.Length == 2)
                {
                    int depth;
                    if (!int.TryParse(parts[0], out depth) || depth < 0)
                    {
                        _invalidSavePath = true;
                        _isOpen = true;
                        res.Ok = true;
                        return res;
                    }
                    _dirDepth = depth;
                    dirPart = parts[1];
                }
                else if (parts.Length == 3)
                {
                    int depth;
                    if (!int.TryParse(parts[0], out depth) || depth < 0)
                    {
                        _invalidSavePath = true;
                        _isOpen = true;
                        res.Ok = true;
                        return res;
                    }
                    _dirDepth = depth;
                    _fileMode = parts[1];
                    dirPart = parts[2];
                }
                else
                {
                    _invalidSavePath = true;
                    _isOpen = true;
                    res.Ok = true;
                    return res;
                }
            }

            if (string.IsNullOrEmpty(dirPart))
            {
                dirPart = Path.GetTempPath();
            }

            _baseDir = dirPart.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            if (_baseDir.Length == 2 && _baseDir[1] == ':')
            {
                _baseDir = _baseDir + Path.DirectorySeparatorChar;
            }
            if (string.IsNullOrEmpty(_baseDir))
            {
                _baseDir = dirPart;
            }

            _isOpen = true;
            res.Ok = true;
            return res;
        }

        private string ResolveFilePath(string id, out string error)
        {
            error = null;
            if (!IsValidSid(id))
            {
                error = "Session ID is too long or contains illegal characters. Only the A-Z, a-z, 0-9, \"-\", and \",\" characters are allowed";
                return null;
            }
            if (!_isOpen)
            {
                error = "Session files handler is not open";
                return null;
            }
            if (_invalidSavePath)
            {
                error = "Failed to create session data file path. Too short session ID, invalid save_path or path length exceeds 4096 characters";
                return null;
            }
            string dir = _baseDir;
            if (_dirDepth > 0)
            {
                if (id.Length < _dirDepth)
                {
                    error = "Failed to create session data file path. Too short session ID, invalid save_path or path length exceeds 4096 characters";
                    return null;
                }
                for (int i = 0; i < _dirDepth; i++)
                {
                    dir = Path.Combine(dir, id[i].ToString());
                }
            }
            string fileName = "sess_" + id;
            string fullPath = Path.Combine(dir, fileName);
            if (fullPath.Length > 4096)
            {
                error = "Failed to create session data file path. Too short session ID, invalid save_path or path length exceeds 4096 characters";
                return null;
            }
            return fullPath;
        }

        public bool ValidateId(string id)
        {
            string err;
            string path = ResolveFilePath(id, out err);
            if (path == null) return false;
            try
            {
                return File.Exists(path);
            }
            catch
            {
                return false;
            }
        }

        public SessionFilesOpResult Read(string id)
        {
            SessionFilesOpResult res = new SessionFilesOpResult();
            string err;
            string path = ResolveFilePath(id, out err);
            if (path == null)
            {
                res.Ok = false;
                res.Error = err;
                return res;
            }

            if (_lockedStream != null && !string.Equals(_lockedPath, path, StringComparison.OrdinalIgnoreCase))
            {
                CloseLockedStream();
            }

            try
            {
                string parentDir = Path.GetDirectoryName(path);
                if (string.IsNullOrEmpty(parentDir) || !Directory.Exists(parentDir))
                {
                    res.Ok = false;
                    res.Error = "open(" + path + ", O_RDWR) failed: No such file or directory (2)";
                    return res;
                }

                if (_lockedStream == null)
                {
                    _lockedStream = new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
                    _lockedPath = path;
                }
                _lockedStream.Seek(0, SeekOrigin.Begin);
                long len = _lockedStream.Length;
                if (len <= 0)
                {
                    res.Data = new byte[0];
                    res.Ok = true;
                    return res;
                }
                if (len > int.MaxValue)
                {
                    res.Ok = false;
                    res.Error = "Session file too large";
                    return res;
                }
                byte[] buf = new byte[(int)len];
                int readTotal = 0;
                while (readTotal < buf.Length)
                {
                    int n = _lockedStream.Read(buf, readTotal, buf.Length - readTotal);
                    if (n <= 0) break;
                    readTotal += n;
                }
                if (readTotal != buf.Length)
                {
                    byte[] trimmed = new byte[readTotal];
                    Buffer.BlockCopy(buf, 0, trimmed, 0, readTotal);
                    buf = trimmed;
                }
                res.Data = buf;
                res.Ok = true;
                return res;
            }
            catch (Exception ex)
            {
                CloseLockedStream();
                res.Ok = false;
                res.Error = ex.Message;
                return res;
            }
        }

        public SessionFilesOpResult Write(string id, byte[] data)
        {
            SessionFilesOpResult res = new SessionFilesOpResult();
            string err;
            string path = ResolveFilePath(id, out err);
            if (path == null)
            {
                res.Ok = false;
                res.Error = err;
                return res;
            }

            byte[] payload = data ?? new byte[0];
            try
            {
                string parentDir = Path.GetDirectoryName(path);
                if (string.IsNullOrEmpty(parentDir) || !Directory.Exists(parentDir))
                {
                    res.Ok = false;
                    res.Error = "open(" + path + ", O_RDWR) failed: No such file or directory (2)";
                    return res;
                }

                if (_lockedStream != null && string.Equals(_lockedPath, path, StringComparison.OrdinalIgnoreCase))
                {
                    _lockedStream.Seek(0, SeekOrigin.Begin);
                    if (payload.Length > 0)
                    {
                        _lockedStream.Write(payload, 0, payload.Length);
                    }
                    _lockedStream.SetLength(payload.Length);
                    _lockedStream.Flush();
                    res.Ok = true;
                    return res;
                }

                CloseLockedStream();
                _lockedStream = new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
                _lockedPath = path;
                _lockedStream.Seek(0, SeekOrigin.Begin);
                if (payload.Length > 0)
                {
                    _lockedStream.Write(payload, 0, payload.Length);
                }
                _lockedStream.SetLength(payload.Length);
                _lockedStream.Flush();
                res.Ok = true;
                return res;
            }
            catch (Exception ex)
            {
                res.Ok = false;
                res.Error = ex.Message;
                return res;
            }
        }

        public SessionFilesOpResult UpdateTimestamp(string id, byte[] data)
        {
            SessionFilesOpResult res = new SessionFilesOpResult();
            string err;
            string path = ResolveFilePath(id, out err);
            if (path == null)
            {
                res.Ok = false;
                res.Error = err;
                return res;
            }

            try
            {
                if (!File.Exists(path))
                {
                    return Write(id, data);
                }
                if (_lockedStream != null && string.Equals(_lockedPath, path, StringComparison.OrdinalIgnoreCase))
                {
                    // Releasing lock momentarily guarantees LastWriteTimeUtc updates cleanly on Windows.
                    CloseLockedStream();
                }
                File.SetLastWriteTimeUtc(path, DateTime.UtcNow);
                res.Ok = true;
                return res;
            }
            catch
            {
                return Write(id, data);
            }
        }

        public SessionFilesOpResult Destroy(string id)
        {
            SessionFilesOpResult res = new SessionFilesOpResult();
            string err;
            string path = ResolveFilePath(id, out err);
            if (path == null)
            {
                res.Ok = false;
                res.Error = err;
                return res;
            }

            CloseLockedStream();
            try
            {
                if (File.Exists(path))
                {
                    File.Delete(path);
                }
                res.Ok = true;
                return res;
            }
            catch (Exception ex)
            {
                res.Ok = false;
                res.Error = ex.Message;
                return res;
            }
        }

        public long Gc(long maxLifetime)
        {
            if (!_isOpen || string.IsNullOrEmpty(_baseDir) || !Directory.Exists(_baseDir))
            {
                return -1;
            }

            long deleted = 0;
            DateTime nowUtc = DateTime.UtcNow;
            try
            {
                GcDir(_baseDir, 0, maxLifetime, nowUtc, ref deleted);
            }
            catch
            {
                return -1;
            }
            return deleted;
        }

        private void GcDir(string dir, int currentDepth, long maxLifetime, DateTime nowUtc, ref long deleted)
        {
            if (!Directory.Exists(dir)) return;
            if (currentDepth < _dirDepth)
            {
                string[] subDirs;
                try { subDirs = Directory.GetDirectories(dir); }
                catch { return; }
                for (int i = 0; i < subDirs.Length; i++)
                {
                    GcDir(subDirs[i], currentDepth + 1, maxLifetime, nowUtc, ref deleted);
                }
                return;
            }

            string[] files;
            try { files = Directory.GetFiles(dir, "sess_*"); }
            catch { return; }

            for (int i = 0; i < files.Length; i++)
            {
                string f = files[i];
                if (_lockedPath != null && string.Equals(f, _lockedPath, StringComparison.OrdinalIgnoreCase) && _lockedStream != null)
                {
                    continue;
                }
                try
                {
                    DateTime mtime = File.GetLastWriteTimeUtc(f);
                    double age = (nowUtc - mtime).TotalSeconds;
                    if (age > (double)maxLifetime)
                    {
                        File.Delete(f);
                        deleted++;
                    }
                }
                catch
                {
                    // Skip locked or inaccessible session files
                }
            }
        }

        public void Close()
        {
            CloseLockedStream();
            _isOpen = false;
        }

        private void CloseLockedStream()
        {
            if (_lockedStream != null)
            {
                try { _lockedStream.Dispose(); } catch { }
                _lockedStream = null;
                _lockedPath = null;
            }
        }

        public void Dispose()
        {
            Close();
            GC.SuppressFinalize(this);
        }

        ~SessionFilesHandler()
        {
            CloseLockedStream();
        }
    }

    public sealed class SessionUrlRewriter
    {
        private static void ParseTagsSpec(string tagsSpec, out Dictionary<string, HashSet<string>> attrTags, out HashSet<string> formTags)
        {
            attrTags = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
            formTags = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            if (string.IsNullOrEmpty(tagsSpec)) return;

            string[] pairs = tagsSpec.Split(',');
            for (int i = 0; i < pairs.Length; i++)
            {
                string p = pairs[i].Trim();
                if (p.Length == 0) continue;
                int eq = p.IndexOf('=');
                if (eq < 0)
                {
                    formTags.Add(p);
                }
                else
                {
                    string tag = p.Substring(0, eq).Trim();
                    string attr = p.Substring(eq + 1).Trim();
                    if (tag.Length == 0) continue;
                    if (attr.Length == 0)
                    {
                        formTags.Add(tag);
                    }
                    else
                    {
                        HashSet<string> set;
                        if (!attrTags.TryGetValue(tag, out set))
                        {
                            set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                            attrTags[tag] = set;
                        }
                        set.Add(attr);
                    }
                }
            }
        }

        private static string BuildQuerySuffix(string[] varNames, string[] varValues)
        {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < varNames.Length; i++)
            {
                if (i > 0) sb.Append('&'); // replaced by caller argSeparator outside if needed
                sb.Append(Uri.EscapeDataString(varNames[i] ?? ""));
                sb.Append('=');
                sb.Append(Uri.EscapeDataString(varValues[i] ?? ""));
            }
            return sb.ToString();
        }

        private static bool ShouldRewriteUrl(string url, HashSet<string> allowedHosts)
        {
            if (string.IsNullOrEmpty(url)) return true;
            string t = url.Trim();
            if (t.StartsWith("#")) return false;
            if (t.StartsWith("javascript:", StringComparison.OrdinalIgnoreCase) ||
                t.StartsWith("mailto:", StringComparison.OrdinalIgnoreCase) ||
                t.StartsWith("data:", StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }
            int schemeIdx = t.IndexOf("://", StringComparison.Ordinal);
            if (schemeIdx >= 0 || t.StartsWith("//"))
            {
                if (allowedHosts == null || allowedHosts.Count == 0) return false;
                Uri u;
                if (!Uri.TryCreate(t.StartsWith("//") ? ("http:" + t) : t, UriKind.Absolute, out u))
                {
                    return false;
                }
                return allowedHosts.Contains(u.Host);
            }
            return true;
        }

        private static string AppendQueryToUrl(string url, string[] varNames, string[] varValues, string argSep)
        {
            int hashIdx = url.IndexOf('#');
            string mainPart = (hashIdx >= 0) ? url.Substring(0, hashIdx) : url;
            string fragPart = (hashIdx >= 0) ? url.Substring(hashIdx) : "";
            string sep = (mainPart.IndexOf('?') >= 0) ? (string.IsNullOrEmpty(argSep) ? "&" : argSep) : "?";
            StringBuilder sb = new StringBuilder();
            sb.Append(mainPart);
            for (int i = 0; i < varNames.Length; i++)
            {
                sb.Append(i == 0 ? sep : (string.IsNullOrEmpty(argSep) ? "&" : argSep));
                sb.Append(Uri.EscapeDataString(varNames[i] ?? ""));
                sb.Append('=');
                sb.Append(Uri.EscapeDataString(varValues[i] ?? ""));
            }
            sb.Append(fragPart);
            return sb.ToString();
        }

        private static string HtmlEscape(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            return s.Replace("&", "&amp;").Replace("\"", "&quot;").Replace("<", "&lt;").Replace(">", "&gt;");
        }

        public static byte[] RewriteHtml(byte[] html, string[] varNames, string[] varValues, string tagsSpec, string argSeparator, string allowedHostsSpec)
        {
            if (html == null || html.Length == 0 || varNames == null || varNames.Length == 0)
            {
                return html ?? new byte[0];
            }

            Dictionary<string, HashSet<string>> attrTags;
            HashSet<string> formTags;
            ParseTagsSpec(tagsSpec, out attrTags, out formTags);
            if (attrTags.Count == 0 && formTags.Count == 0)
            {
                return html;
            }

            HashSet<string> allowedHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            if (!string.IsNullOrEmpty(allowedHostsSpec))
            {
                string[] hParts = allowedHostsSpec.Split(',');
                for (int i = 0; i < hParts.Length; i++)
                {
                    string h = hParts[i].Trim();
                    if (h.Length > 0) allowedHosts.Add(h);
                }
            }

            string text = Encoding.UTF8.GetString(html);
            StringBuilder outSb = new StringBuilder(text.Length + 128);
            int pos = 0;
            int len = text.Length;
            while (pos < len)
            {
                int lt = text.IndexOf('<', pos);
                if (lt < 0)
                {
                    outSb.Append(text, pos, len - pos);
                    break;
                }
                if (lt > pos)
                {
                    outSb.Append(text, pos, lt - pos);
                }

                // Skip closing tags or comments/PI
                if (lt + 1 >= len || text[lt + 1] == '/' || text[lt + 1] == '!' || text[lt + 1] == '?')
                {
                    int gtSkip = text.IndexOf('>', lt);
                    if (gtSkip < 0)
                    {
                        outSb.Append(text, lt, len - lt);
                        break;
                    }
                    outSb.Append(text, lt, gtSkip - lt + 1);
                    pos = gtSkip + 1;
                    continue;
                }

                int nameStart = lt + 1;
                int nameEnd = nameStart;
                while (nameEnd < len && (char.IsLetterOrDigit(text[nameEnd]) || text[nameEnd] == '_' || text[nameEnd] == '-'))
                {
                    nameEnd++;
                }
                string tagName = text.Substring(nameStart, nameEnd - nameStart);
                HashSet<string> targetAttrs = null;
                bool hasAttrTarget = (tagName.Length > 0 && attrTags.TryGetValue(tagName, out targetAttrs));
                bool hasFormTarget = (tagName.Length > 0 && formTags.Contains(tagName));

                // Find closing '>' outside quotes
                int cur = nameEnd;
                char quote = '\0';
                while (cur < len)
                {
                    char c = text[cur];
                    if (quote == '\0')
                    {
                        if (c == '"' || c == '\'') quote = c;
                        else if (c == '>') break;
                    }
                    else if (c == quote)
                    {
                        quote = '\0';
                    }
                    cur++;
                }

                if (cur >= len)
                {
                    outSb.Append(text, lt, len - lt);
                    break;
                }

                string rawTag = text.Substring(lt, cur - lt + 1);
                if (!hasAttrTarget && !hasFormTarget)
                {
                    outSb.Append(rawTag);
                    pos = cur + 1;
                    continue;
                }

                if (hasAttrTarget && targetAttrs != null)
                {
                    outSb.Append(RewriteTagAttributes(rawTag, nameEnd - lt, targetAttrs, varNames, varValues, argSeparator, allowedHosts));
                }
                else
                {
                    outSb.Append(rawTag);
                }

                if (hasFormTarget)
                {
                    bool allowFormRewrite = true;
                    if (string.Equals(tagName, "form", StringComparison.OrdinalIgnoreCase))
                    {
                        string actionVal;
                        if (TryExtractAttrValue(rawTag, nameEnd - lt, "action", out actionVal) && !ShouldRewriteUrl(actionVal, allowedHosts))
                        {
                            allowFormRewrite = false;
                        }
                    }
                    if (allowFormRewrite)
                    {
                        for (int vi = 0; vi < varNames.Length; vi++)
                        {
                            outSb.Append("<input type=\"hidden\" name=\"");
                            outSb.Append(HtmlEscape(varNames[vi]));
                            outSb.Append("\" value=\"");
                            outSb.Append(HtmlEscape(varValues[vi]));
                            outSb.Append("\" />");
                        }
                    }
                }
                pos = cur + 1;
            }

            return Encoding.UTF8.GetBytes(outSb.ToString());
        }

        private static bool TryExtractAttrValue(string rawTag, int startIdx, string targetAttr, out string attrValue)
        {
            attrValue = null;
            int len = rawTag.Length;
            int i = startIdx;
            while (i < len)
            {
                char ch = rawTag[i];
                if (ch == '>' || (ch == '/' && i + 1 < len && rawTag[i + 1] == '>')) break;
                if (char.IsWhiteSpace(ch)) { i++; continue; }
                int aStart = i;
                while (i < len && !char.IsWhiteSpace(rawTag[i]) && rawTag[i] != '=' && rawTag[i] != '>') i++;
                string attrName = rawTag.Substring(aStart, i - aStart);
                while (i < len && char.IsWhiteSpace(rawTag[i])) i++;
                if (i >= len || rawTag[i] != '=') continue;
                i++;
                while (i < len && char.IsWhiteSpace(rawTag[i])) i++;
                if (i >= len) break;
                char q = '\0';
                int valStart, valEnd;
                if (rawTag[i] == '"' || rawTag[i] == '\'')
                {
                    q = rawTag[i];
                    valStart = i + 1;
                    int qClose = rawTag.IndexOf(q, valStart);
                    valEnd = (qClose >= 0) ? qClose : len;
                    i = (qClose >= 0) ? qClose + 1 : len;
                }
                else
                {
                    valStart = i;
                    while (i < len && !char.IsWhiteSpace(rawTag[i]) && rawTag[i] != '>') i++;
                    valEnd = i;
                }
                if (string.Equals(attrName, targetAttr, StringComparison.OrdinalIgnoreCase))
                {
                    attrValue = rawTag.Substring(valStart, valEnd - valStart);
                    return true;
                }
            }
            return false;
        }

        private static string RewriteTagAttributes(string rawTag, int startIdx, HashSet<string> targetAttrs, string[] varNames, string[] varValues, string argSep, HashSet<string> allowedHosts)
        {
            StringBuilder sb = new StringBuilder(rawTag.Length + 64);
            int len = rawTag.Length;
            int i = startIdx;
            sb.Append(rawTag, 0, startIdx);

            while (i < len)
            {
                char ch = rawTag[i];
                if (ch == '>' || (ch == '/' && i + 1 < len && rawTag[i + 1] == '>'))
                {
                    sb.Append(rawTag, i, len - i);
                    break;
                }
                if (char.IsWhiteSpace(ch))
                {
                    sb.Append(ch);
                    i++;
                    continue;
                }

                int aStart = i;
                while (i < len && !char.IsWhiteSpace(rawTag[i]) && rawTag[i] != '=' && rawTag[i] != '>')
                {
                    i++;
                }
                string attrName = rawTag.Substring(aStart, i - aStart);
                sb.Append(attrName);

                while (i < len && char.IsWhiteSpace(rawTag[i]))
                {
                    sb.Append(rawTag[i]);
                    i++;
                }

                if (i >= len || rawTag[i] != '=')
                {
                    continue;
                }
                sb.Append('=');
                i++;
                while (i < len && char.IsWhiteSpace(rawTag[i]))
                {
                    sb.Append(rawTag[i]);
                    i++;
                }
                if (i >= len) break;

                char q = '\0';
                int valStart;
                int valEnd;
                if (rawTag[i] == '"' || rawTag[i] == '\'')
                {
                    q = rawTag[i];
                    valStart = i + 1;
                    int qClose = rawTag.IndexOf(q, valStart);
                    valEnd = (qClose >= 0) ? qClose : len;
                    i = (qClose >= 0) ? qClose + 1 : len;
                }
                else
                {
                    valStart = i;
                    while (i < len && !char.IsWhiteSpace(rawTag[i]) && rawTag[i] != '>')
                    {
                        i++;
                    }
                    valEnd = i;
                }

                string val = rawTag.Substring(valStart, valEnd - valStart);
                if (targetAttrs.Contains(attrName) && ShouldRewriteUrl(val, allowedHosts))
                {
                    val = AppendQueryToUrl(val, varNames, varValues, argSep);
                }
                if (q != '\0')
                {
                    sb.Append(q);
                    sb.Append(val);
                    if (valEnd < len) sb.Append(q);
                }
                else
                {
                    sb.Append(val);
                }
            }
            return sb.ToString();
        }
    }
}
'@

Import-AllPhpCachedTypeBlock 'AllPhp.SessionRuntime.v1' $script:ALLPhpSessionCsCode $null
