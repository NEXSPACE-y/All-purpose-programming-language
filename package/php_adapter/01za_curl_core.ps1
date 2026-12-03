if (-not ('AllPhp.CurlCore.CurlEngine' -as [type])) {
    Import-AllPhpCachedTypeBlock 'curlcore' @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;

namespace AllPhp.CurlCore
{
    public sealed class CurlPostFieldItem
    {
        public string Name;
        public bool IsFile;
        public bool IsStringFile;
        public string FilePath;
        public string PostFileName;
        public string MimeType;
        public byte[] RawBytes;
    }

    public sealed class CurlCookieEntry
    {
        public string Domain;
        public string Path;
        public string Name;
        public string Value;
        public bool Secure;
    }

    public sealed class CurlShareDataStore
    {
        public int LockFlags = 0; // bitmask of 1 << CURL_LOCK_DATA_*
        public readonly List<CurlCookieEntry> Cookies = new List<CurlCookieEntry>();
        public readonly Dictionary<string, string> DnsCache = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        public readonly HashSet<string> KnownConnections = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    }

    public sealed class CurlShareState
    {
        public readonly CurlShareDataStore Store;
        public readonly bool IsPersistent;
        public int LastErrno = 0;

        public CurlShareState(bool isPersistent, CurlShareDataStore sharedStore)
        {
            IsPersistent = isPersistent;
            Store = sharedStore ?? new CurlShareDataStore();
        }
    }

    public static class CurlPersistentShareRegistry
    {
        private static readonly object _sync = new object();
        private static readonly Dictionary<string, CurlShareDataStore> _stores = new Dictionary<string, CurlShareDataStore>(StringComparer.Ordinal);

        public static CurlShareDataStore GetOrCreate(int[] sortedUniqueOptions)
        {
            var sb = new StringBuilder();
            if (sortedUniqueOptions != null)
            {
                for (int i = 0; i < sortedUniqueOptions.Length; i++)
                {
                    if (i > 0) sb.Append(',');
                    sb.Append(sortedUniqueOptions[i]);
                }
            }
            string key = sb.ToString();
            lock (_sync)
            {
                CurlShareDataStore st;
                if (!_stores.TryGetValue(key, out st))
                {
                    st = new CurlShareDataStore();
                    if (sortedUniqueOptions != null)
                    {
                        for (int i = 0; i < sortedUniqueOptions.Length; i++)
                        {
                            int opt = sortedUniqueOptions[i];
                            if (opt >= 0 && opt < 31) st.LockFlags |= (1 << opt);
                        }
                    }
                    _stores[key] = st;
                }
                return st;
            }
        }
    }

    public sealed class CurlEasyState
    {
        public string Url = "";
        public bool ReturnTransfer = false;
        public bool IncludeHeaderInOutput = false;
        public bool HeaderOutEnabled = false;
        public bool Nobody = false;
        public bool HttpGet = false;
        public bool IsPost = false;
        public bool IsPut = false;
        public bool IsUpload = false;
        public bool FailOnError = false;
        public bool Verbose = false;
        public bool NoProgress = true;
        public bool AutoReferer = false;
        public bool SafeUpload = true;
        public bool ForbidReuse = false;
        public bool FreshConnect = false;
        public bool CookieSession = false;

        public string CustomRequest = null;
        public string UserAgent = null;
        public string Referer = null;
        public string CookieHeader = null;
        public string CookieFile = null;
        public string CookieJar = null;
        public string AcceptEncoding = null;
        public bool HasAcceptEncodingOption = false;

        public byte[] PostFieldsRaw = null;
        public bool HasPostFieldsRaw = false;
        public List<CurlPostFieldItem> PostFieldsMultipart = null;
        public bool HasPostFieldsMultipart = false;
        public long InfileSize = -1;
        public long PostFieldSize = -1;

        public readonly List<string> HttpHeaders = new List<string>();
        public int FollowLocation = 0; // 0, 1(ALL), 2(OBEYCODE), 3(FIRSTONLY)
        public long MaxRedirs = -1;
        public long PostRedir = 0;
        public int HttpVersion = 0; // 0=NONE, 1=1.0, 2=1.1, 3=2.0
        public long TimeoutMs = 0;
        public long ConnectTimeoutMs = 300000;
        public long PortOverride = 0;
        public string RangeSpec = null;
        public long ResumeFrom = 0;

        public string Proxy = null;
        public long ProxyPort = 0;
        public int ProxyType = 0;
        public string ProxyUserPwd = null;
        public string UserPwd = null;
        public string Username = null;
        public string Password = null;
        public long HttpAuth = 1;

        public bool SslVerifyPeer = true;
        public int SslVerifyHost = 2;
        public string CaInfo = "";
        public string CaPath = "";
        public string SslCert = null;
        public string SslKey = null;
        public string SslSigAlgs = null;
        public long ProtocolsBitmask = -1;
        public long RedirProtocolsBitmask = -1;
        public string ProtocolsStr = null;
        public string RedirProtocolsStr = null;

        public CurlShareState ShareState = null;
        public readonly List<CurlCookieEntry> LocalCookies = new List<CurlCookieEntry>();
        public readonly List<string> CookieListEntries = new List<string>();
        public readonly Dictionary<int, object> RawOptionTags = new Dictionary<int, object>();

        public void AddCookieListLine(string line)
        {
            if (string.IsNullOrEmpty(line)) return;
            string trim = line.Trim();
            if (trim.Equals("ALL", StringComparison.OrdinalIgnoreCase) || trim.Equals("SESS", StringComparison.OrdinalIgnoreCase))
            {
                CookieListEntries.Clear();
                LocalCookies.Clear();
                return;
            }
            if (trim.StartsWith("Set-Cookie:", StringComparison.OrdinalIgnoreCase))
            {
                string body = trim.Substring(11).Trim();
                string[] segs = body.Split(';');
                if (segs.Length == 0) return;
                string nv = segs[0].Trim();
                int eq = nv.IndexOf('=');
                if (eq <= 0) return;
                string cname = nv.Substring(0, eq).Trim();
                string cval = nv.Substring(eq + 1).Trim();
                string dom = "";
                string path = "/";
                long exp = 0;
                bool secure = false;
                for (int i = 1; i < segs.Length; i++)
                {
                    string s = segs[i].Trim();
                    if (s.StartsWith("domain=", StringComparison.OrdinalIgnoreCase)) dom = s.Substring(7).Trim();
                    else if (s.StartsWith("path=", StringComparison.OrdinalIgnoreCase)) path = s.Substring(5).Trim();
                    else if (s.Equals("secure", StringComparison.OrdinalIgnoreCase)) secure = true;
                    else if (s.StartsWith("expires=", StringComparison.OrdinalIgnoreCase))
                    {
                        DateTimeOffset dto;
                        if (DateTimeOffset.TryParse(s.Substring(8).Trim(), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out dto))
                        {
                            exp = dto.ToUnixTimeSeconds();
                        }
                    }
                }
                string includeSub = dom.StartsWith(".") ? "TRUE" : "FALSE";
                string netLine = dom + "\t" + includeSub + "\t" + path + "\t" + (secure ? "TRUE" : "FALSE") + "\t" + exp.ToString(CultureInfo.InvariantCulture) + "\t" + cname + "\t" + cval;
                CookieListEntries.Add(netLine);
                LocalCookies.Add(new CurlCookieEntry { Domain = dom.TrimStart('.'), Path = path, Name = cname, Value = cval, Secure = secure });
                return;
            }
            CookieListEntries.Add(trim);
        }

        public bool InExecution = false;
        public int PauseFlags = 0;

        // Result / Info fields
        public int LastErrno = 0;
        public string LastError = "";
        public byte[] LastResponseBody = new byte[0];
        public string LastRequestHeaderOut = null;

        public string InfoEffectiveUrl = "";
        public string InfoContentType = null;
        public long InfoHttpCode = 0;
        public long InfoHeaderSize = 0;
        public long InfoRequestSize = 0;
        public long InfoFileTime = -1;
        public long InfoSslVerifyResult = 0;
        public long InfoRedirectCount = 0;
        public double InfoTotalTime = 0.0;
        public double InfoNameLookupTime = 0.0;
        public double InfoConnectTime = 0.0;
        public double InfoPreTransferTime = 0.0;
        public double InfoSizeUpload = 0.0;
        public double InfoSizeDownload = 0.0;
        public double InfoSpeedDownload = 0.0;
        public double InfoSpeedUpload = 0.0;
        public double InfoDownloadContentLength = -1.0;
        public double InfoUploadContentLength = -1.0;
        public double InfoStartTransferTime = 0.0;
        public double InfoRedirectTime = 0.0;
        public string InfoRedirectUrl = "";
        public string InfoPrimaryIp = "";
        public long InfoPrimaryPort = -1;
        public string InfoLocalIp = "";
        public long InfoLocalPort = -1;
        public long InfoHttpVersion = 0;
        public long InfoProtocol = 0;
        public string InfoScheme = "";
        public long InfoAppConnectTimeUs = 0;
        public long InfoQueueTimeUs = 0;
        public long InfoConnectTimeUs = 0;
        public long InfoNameLookupTimeUs = 0;
        public long InfoPreTransferTimeUs = 0;
        public long InfoRedirectTimeUs = 0;
        public long InfoStartTransferTimeUs = 0;
        public long InfoPostTransferTimeUs = 0;
        public long InfoTotalTimeUs = 0;
        public string InfoEffectiveMethod = "GET";
        public long InfoUsedProxy = 0;
        public long InfoHttpAuthUsed = 0;
        public long InfoProxyAuthUsed = 0;
        public long InfoConnId = -1;

        public void UpdateNormalizedUrl(string rawUrl)
        {
            Url = rawUrl ?? "";
            InfoEffectiveUrl = NormalizeUrlForInfo(Url);
        }

        public static string NormalizeUrlForInfo(string u)
        {
            if (string.IsNullOrEmpty(u)) return "";
            string work = u;
            if (!work.Contains("://") && !work.StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                work = "http://" + work;
            }
            if (work.StartsWith("http://", StringComparison.OrdinalIgnoreCase) || work.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                int schEnd = work.IndexOf("://");
                int slashPos = work.IndexOf('/', schEnd + 3);
                int qPos = work.IndexOf('?', schEnd + 3);
                if (slashPos < 0 && qPos < 0)
                {
                    return work + "/";
                }
            }
            return work;
        }

        public void RefreshEffectiveMethodUnexec()
        {
            if (!string.IsNullOrEmpty(CustomRequest)) InfoEffectiveMethod = CustomRequest;
            else if (Nobody) InfoEffectiveMethod = "HEAD";
            else if (IsUpload || IsPut) InfoEffectiveMethod = "PUT";
            else if (HttpGet) InfoEffectiveMethod = "GET";
            else if (IsPost || HasPostFieldsRaw || HasPostFieldsMultipart) InfoEffectiveMethod = "POST";
            else InfoEffectiveMethod = "GET";
        }

        public void Reset()
        {
            Url = "";
            ReturnTransfer = false;
            IncludeHeaderInOutput = false;
            HeaderOutEnabled = false;
            Nobody = false;
            HttpGet = false;
            IsPost = false;
            IsPut = false;
            IsUpload = false;
            FailOnError = false;
            Verbose = false;
            NoProgress = true;
            AutoReferer = false;
            SafeUpload = true;
            ForbidReuse = false;
            FreshConnect = false;
            CookieSession = false;

            CustomRequest = null;
            UserAgent = null;
            Referer = null;
            CookieHeader = null;
            CookieFile = null;
            CookieJar = null;
            AcceptEncoding = null;
            HasAcceptEncodingOption = false;

            PostFieldsRaw = null;
            HasPostFieldsRaw = false;
            PostFieldsMultipart = null;
            HasPostFieldsMultipart = false;
            InfileSize = -1;
            PostFieldSize = -1;
            HttpHeaders.Clear();
            FollowLocation = 0;
            MaxRedirs = -1;
            PostRedir = 0;
            HttpVersion = 0;
            TimeoutMs = 0;
            ConnectTimeoutMs = 300000;
            PortOverride = 0;
            RangeSpec = null;
            ResumeFrom = 0;
            Proxy = null;
            ProxyPort = 0;
            ProxyType = 0;
            ProxyUserPwd = null;
            UserPwd = null;
            Username = null;
            Password = null;
            HttpAuth = 1;
            SslVerifyPeer = true;
            SslVerifyHost = 2;
            CaInfo = "";
            CaPath = "";
            SslCert = null;
            SslKey = null;
            SslSigAlgs = null;
            ProtocolsBitmask = -1;
            RedirProtocolsBitmask = -1;
            ProtocolsStr = null;
            RedirProtocolsStr = null;
            ShareState = null;
            LocalCookies.Clear();
            CookieListEntries.Clear();
            RawOptionTags.Clear();
            PauseFlags = 0;

            LastErrno = 0;
            LastError = "";
            LastResponseBody = new byte[0];
            LastRequestHeaderOut = null;
            ResetInfoFields();
        }

        public void ResetInfoFields()
        {
            InfoEffectiveUrl = NormalizeUrlForInfo(Url);
            InfoContentType = null;
            InfoHttpCode = 0;
            InfoHeaderSize = 0;
            InfoRequestSize = 0;
            InfoFileTime = -1;
            InfoSslVerifyResult = 0;
            InfoRedirectCount = 0;
            InfoTotalTime = 0.0;
            InfoNameLookupTime = 0.0;
            InfoConnectTime = 0.0;
            InfoPreTransferTime = 0.0;
            InfoSizeUpload = 0.0;
            InfoSizeDownload = 0.0;
            InfoSpeedDownload = 0.0;
            InfoSpeedUpload = 0.0;
            InfoDownloadContentLength = -1.0;
            InfoUploadContentLength = -1.0;
            InfoStartTransferTime = 0.0;
            InfoRedirectTime = 0.0;
            InfoRedirectUrl = "";
            InfoPrimaryIp = "";
            InfoPrimaryPort = -1;
            InfoLocalIp = "";
            InfoLocalPort = -1;
            InfoHttpVersion = 0;
            InfoProtocol = 0;
            InfoScheme = "";
            InfoAppConnectTimeUs = 0;
            InfoQueueTimeUs = 0;
            InfoConnectTimeUs = 0;
            InfoNameLookupTimeUs = 0;
            InfoPreTransferTimeUs = 0;
            InfoRedirectTimeUs = 0;
            InfoStartTransferTimeUs = 0;
            InfoPostTransferTimeUs = 0;
            InfoTotalTimeUs = 0;
            RefreshEffectiveMethodUnexec();
            InfoUsedProxy = 0;
            InfoHttpAuthUsed = 0;
            InfoProxyAuthUsed = 0;
            InfoConnId = -1;
        }

        public CurlEasyState CloneState()
        {
            var c = new CurlEasyState();
            c.Url = Url;
            c.ReturnTransfer = ReturnTransfer;
            c.IncludeHeaderInOutput = IncludeHeaderInOutput;
            c.HeaderOutEnabled = HeaderOutEnabled;
            c.Nobody = Nobody;
            c.HttpGet = HttpGet;
            c.IsPost = IsPost;
            c.IsPut = IsPut;
            c.IsUpload = IsUpload;
            c.FailOnError = FailOnError;
            c.Verbose = Verbose;
            c.NoProgress = NoProgress;
            c.AutoReferer = AutoReferer;
            c.SafeUpload = SafeUpload;
            c.ForbidReuse = ForbidReuse;
            c.FreshConnect = FreshConnect;
            c.CookieSession = CookieSession;
            c.CustomRequest = CustomRequest;
            c.UserAgent = UserAgent;
            c.Referer = Referer;
            c.CookieHeader = CookieHeader;
            c.CookieFile = CookieFile;
            c.CookieJar = CookieJar;
            c.AcceptEncoding = AcceptEncoding;
            c.HasAcceptEncodingOption = HasAcceptEncodingOption;
            if (PostFieldsRaw != null)
            {
                c.PostFieldsRaw = new byte[PostFieldsRaw.Length];
                Buffer.BlockCopy(PostFieldsRaw, 0, c.PostFieldsRaw, 0, PostFieldsRaw.Length);
            }
            c.HasPostFieldsRaw = HasPostFieldsRaw;
            if (PostFieldsMultipart != null)
            {
                c.PostFieldsMultipart = new List<CurlPostFieldItem>(PostFieldsMultipart.Count);
                for (int i = 0; i < PostFieldsMultipart.Count; i++)
                {
                    var s = PostFieldsMultipart[i];
                    var d = new CurlPostFieldItem();
                    d.Name = s.Name;
                    d.IsFile = s.IsFile;
                    d.IsStringFile = s.IsStringFile;
                    d.FilePath = s.FilePath;
                    d.PostFileName = s.PostFileName;
                    d.MimeType = s.MimeType;
                    if (s.RawBytes != null)
                    {
                        d.RawBytes = new byte[s.RawBytes.Length];
                        Buffer.BlockCopy(s.RawBytes, 0, d.RawBytes, 0, s.RawBytes.Length);
                    }
                    c.PostFieldsMultipart.Add(d);
                }
            }
            c.HasPostFieldsMultipart = HasPostFieldsMultipart;
            c.InfileSize = InfileSize;
            c.PostFieldSize = PostFieldSize;
            c.HttpHeaders.AddRange(HttpHeaders);
            c.FollowLocation = FollowLocation;
            c.MaxRedirs = MaxRedirs;
            c.PostRedir = PostRedir;
            c.HttpVersion = HttpVersion;
            c.TimeoutMs = TimeoutMs;
            c.ConnectTimeoutMs = ConnectTimeoutMs;
            c.PortOverride = PortOverride;
            c.RangeSpec = RangeSpec;
            c.ResumeFrom = ResumeFrom;
            c.Proxy = Proxy;
            c.ProxyPort = ProxyPort;
            c.ProxyType = ProxyType;
            c.ProxyUserPwd = ProxyUserPwd;
            c.UserPwd = UserPwd;
            c.Username = Username;
            c.Password = Password;
            c.HttpAuth = HttpAuth;
            c.SslVerifyPeer = SslVerifyPeer;
            c.SslVerifyHost = SslVerifyHost;
            c.CaInfo = CaInfo;
            c.CaPath = CaPath;
            c.SslCert = SslCert;
            c.SslKey = SslKey;
            c.SslSigAlgs = SslSigAlgs;
            c.ProtocolsBitmask = ProtocolsBitmask;
            c.RedirProtocolsBitmask = RedirProtocolsBitmask;
            c.ProtocolsStr = ProtocolsStr;
            c.RedirProtocolsStr = RedirProtocolsStr;
            c.ShareState = ShareState;
            foreach (var ck in LocalCookies) c.LocalCookies.Add(ck);
            foreach (var kv in RawOptionTags) c.RawOptionTags[kv.Key] = kv.Value;

            c.LastErrno = LastErrno;
            c.LastError = LastError;
            c.InfoEffectiveUrl = InfoEffectiveUrl;
            c.InfoEffectiveMethod = InfoEffectiveMethod;
            return c;
        }
    }

    public sealed class CurlMultiMessage
    {
        public int Msg;
        public int Result;
        public object EasyPhpObject;
    }

    public sealed class CurlMultiState
    {
        public readonly List<object> Handles = new List<object>(); // PHP CurlHandle objects
        public readonly Queue<CurlMultiMessage> Messages = new Queue<CurlMultiMessage>();
        public readonly HashSet<object> ExecutedHandles = new HashSet<object>();
        public int LastErrno = 0;
        public long Pipelining = 0;
        public long MaxConnects = -1;
        public long MaxHostConnections = 0;
        public long MaxTotalConnections = 0;
        public long MaxConcurrentStreams = 100;
        public bool RecursiveCallActive = false;
    }

    public sealed class CurlCallbacks
    {
        public Func<byte[], int> OnWrite;
        public Func<byte[], int> OnHeader;
        public Func<int, byte[]> OnRead;
        public bool ReadAborted = false;
        public Func<long, long, long, long, int> OnProgress; // (dltotal, dlnow, ultotal, ulnow) -> 0=ok, non-zero=abort
        public Action<int, byte[]> OnDebug;
        public Func<string, string, int, int, int> OnPrereq; // (primaryIp, localIp, primaryPort, localPort) -> 0=ok, 1=abort
        public Action<byte[]> OnStderr;
        public Action<byte[]> OnDefaultOutput;
    }

    public static class CurlEngine
    {
        private static long _nextConnId = -1;

        public static string UrlEscape(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            byte[] utf = Encoding.UTF8.GetBytes(s);
            var sb = new StringBuilder(utf.Length * 2);
            for (int i = 0; i < utf.Length; i++)
            {
                byte b = utf[i];
                bool unreserved =
                    (b >= 0x41 && b <= 0x5A) ||
                    (b >= 0x61 && b <= 0x7A) ||
                    (b >= 0x30 && b <= 0x39) ||
                    b == 0x2D || b == 0x2E || b == 0x5F || b == 0x7E;
                if (unreserved) sb.Append((char)b);
                else sb.Append('%').Append(b.ToString("X2", CultureInfo.InvariantCulture));
            }
            return sb.ToString();
        }

        public static string UrlUnescape(string s)
        {
            if (string.IsNullOrEmpty(s)) return "";
            var bytes = new List<byte>(s.Length);
            for (int i = 0; i < s.Length; i++)
            {
                char ch = s[i];
                if (ch == '%' && i + 2 < s.Length)
                {
                    int hi = HexVal(s[i + 1]);
                    int lo = HexVal(s[i + 2]);
                    if (hi >= 0 && lo >= 0)
                    {
                        bytes.Add((byte)((hi << 4) | lo));
                        i += 2;
                        continue;
                    }
                }
                bytes.Add((byte)(ch & 0xFF));
            }
            return Encoding.GetEncoding(28591).GetString(bytes.ToArray());
        }

        private static int HexVal(char c)
        {
            if (c >= '0' && c <= '9') return c - '0';
            if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
            if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
            return -1;
        }

        public static bool IsProtocolAllowed(CurlEasyState st, string scheme)
        {
            if (string.IsNullOrEmpty(scheme)) return false;
            string sl = scheme.ToLowerInvariant();
            if (!string.IsNullOrEmpty(st.ProtocolsStr))
            {
                bool anyMatch = false;
                foreach (string p in st.ProtocolsStr.Split(','))
                {
                    string pt = p.Trim().ToLowerInvariant();
                    if (pt == sl || pt == "all") { anyMatch = true; break; }
                }
                if (!anyMatch) return false;
            }
            if (st.ProtocolsBitmask >= 0)
            {
                long bit = SchemeToProtoBit(sl);
                if (bit == 0 || (st.ProtocolsBitmask & bit) == 0) return false;
            }
            return true;
        }

        private static long SchemeToProtoBit(string sl)
        {
            switch (sl)
            {
                case "http": return 1L << 0;
                case "https": return 1L << 1;
                case "ftp": return 1L << 2;
                case "ftps": return 1L << 3;
                case "file": return 1L << 10;
                default: return 0L;
            }
        }

        public static bool Execute(CurlEasyState st, CurlCallbacks cb)
        {
            if (st.InExecution)
            {
                st.LastErrno = 43; // CURLE_BAD_FUNCTION_ARGUMENT
                st.LastError = "A libcurl function was given a bad argument";
                return false;
            }
            st.InExecution = true;
            try
            {
                return ExecuteInner(st, cb);
            }
            finally
            {
                st.InExecution = false;
            }
        }

        private static bool ExecuteInner(CurlEasyState st, CurlCallbacks cb)
        {
            st.LastErrno = 0;
            st.LastError = "";
            st.LastResponseBody = new byte[0];
            st.LastRequestHeaderOut = null;
            st.ResetInfoFields();

            if (string.IsNullOrEmpty(st.Url))
            {
                st.LastErrno = 3;
                st.LastError = "No URL set";
                EmitDebugVerbose(st, cb, 0, "* No URL set!\n");
                return false;
            }

            var totalSw = Stopwatch.StartNew();
            string curUrl = st.Url;
            if (!curUrl.Contains("://") && !curUrl.StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                curUrl = "http://" + curUrl;
            }

            if (curUrl.StartsWith("file://", StringComparison.OrdinalIgnoreCase) || curUrl.StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                if (!IsProtocolAllowed(st, "file"))
                {
                    st.LastErrno = 1;
                    st.LastError = "Protocol \"file\" disabled";
                    return false;
                }
                bool fOk = ExecuteFileProtocol(st, curUrl, cb, totalSw);
                totalSw.Stop();
                st.InfoTotalTime = totalSw.Elapsed.TotalSeconds;
                st.InfoTotalTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);
                return fOk;
            }

            return ExecuteHttpLoop(st, curUrl, cb, totalSw);
        }

        private static string ResolveFileUriToLocalPath(string fileUrl)
        {
            string rest = fileUrl;
            if (rest.StartsWith("file://", StringComparison.OrdinalIgnoreCase))
            {
                rest = rest.Substring(7);
            }
            else if (rest.StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                rest = rest.Substring(5);
            }
            if (rest.StartsWith("localhost/", StringComparison.OrdinalIgnoreCase))
            {
                rest = rest.Substring(9);
            }
            if (Path.DirectorySeparatorChar == '\\')
            {
                // /C:/path -> C:/path
                if (rest.Length >= 3 && rest[0] == '/' && char.IsLetter(rest[1]) && rest[2] == ':')
                {
                    rest = rest.Substring(1);
                }
                rest = rest.Replace('/', '\\');
            }
            return UrlUnescape(rest);
        }

        private static bool ExecuteFileProtocol(CurlEasyState st, string fileUrl, CurlCallbacks cb, Stopwatch totalSw)
        {
            st.InfoScheme = "FILE";
            st.InfoProtocol = 1024;
            st.InfoEffectiveUrl = fileUrl;
            string localPath = ResolveFileUriToLocalPath(fileUrl);

            if (st.IsUpload || st.IsPut)
            {
                st.InfoEffectiveMethod = "PUT";
                try
                {
                    var uploadData = new List<byte>();
                    if (cb != null && cb.OnRead != null)
                    {
                        cb.ReadAborted = false;
                        while (true)
                        {
                            byte[] chunk = cb.OnRead(16384);
                            if (cb.ReadAborted)
                            {
                                st.LastErrno = 42;
                                st.LastError = "Operation was aborted by an application callback";
                                return false;
                            }
                            if (chunk == null || chunk.Length == 0) break;
                            uploadData.AddRange(chunk);
                        }
                    }
                    if (!st.Nobody)
                    {
                        File.WriteAllBytes(localPath, uploadData.ToArray());
                    }
                    st.InfoSizeUpload = uploadData.Count;
                    st.InfoUploadContentLength = uploadData.Count;
                    return true;
                }
                catch (Exception ex)
                {
                    st.LastErrno = 23;
                    st.LastError = "Failed writing file: " + ex.Message;
                    return false;
                }
            }

            st.InfoEffectiveMethod = "GET";
            if (!File.Exists(localPath))
            {
                st.LastErrno = 37;
                st.LastError = "Couldn't open file " + localPath;
                return false;
            }
            byte[] content = File.ReadAllBytes(localPath);
            st.InfoDownloadContentLength = content.Length;
            st.InfoFileTime = new DateTimeOffset(File.GetLastWriteTimeUtc(localPath)).ToUnixTimeSeconds();
            if (st.ResumeFrom > 0 && st.ResumeFrom < content.Length)
            {
                int skip = (int)st.ResumeFrom;
                byte[] trimmed = new byte[content.Length - skip];
                Buffer.BlockCopy(content, skip, trimmed, 0, trimmed.Length);
                content = trimmed;
            }
            if (st.Nobody)
            {
                return true;
            }

            if (cb != null && cb.OnProgress != null && !st.NoProgress)
            {
                if (cb.OnProgress(content.Length, 0, 0, 0) != 0)
                {
                    st.LastErrno = 42;
                    st.LastError = "Operation was aborted by an application callback";
                    return false;
                }
            }

            if (!EmitBodyBytes(st, cb, content, true))
            {
                return false;
            }

            if (cb != null && cb.OnProgress != null && !st.NoProgress)
            {
                if (cb.OnProgress(content.Length, content.Length, 0, 0) != 0)
                {
                    st.LastErrno = 42;
                    st.LastError = "Operation was aborted by an application callback";
                    return false;
                }
            }

            st.InfoSizeDownload = content.Length;
            double secs = Math.Max(0.000001, totalSw.Elapsed.TotalSeconds);
            st.InfoSpeedDownload = content.Length / secs;
            return true;
        }

        private static bool EmitBodyBytes(CurlEasyState st, CurlCallbacks cb, byte[] data, bool isFinalBuffer)
        {
            if (data == null) return true;
            if (cb != null && cb.OnWrite != null)
            {
                int written = cb.OnWrite(data);
                if (written != data.Length)
                {
                    st.LastErrno = 23;
                    st.LastError = "Failure writing output to destination";
                    return false;
                }
                return true;
            }
            if (st.ReturnTransfer)
            {
                if (data.Length > 0)
                {
                    int oldLen = st.LastResponseBody.Length;
                    byte[] next = new byte[oldLen + data.Length];
                    if (oldLen > 0) Buffer.BlockCopy(st.LastResponseBody, 0, next, 0, oldLen);
                    Buffer.BlockCopy(data, 0, next, oldLen, data.Length);
                    st.LastResponseBody = next;
                }
                return true;
            }
            if (cb != null && cb.OnDefaultOutput != null)
            {
                cb.OnDefaultOutput(data);
            }
            return true;
        }

        private static void EmitDebugVerbose(CurlEasyState st, CurlCallbacks cb, int type, string text)
        {
            if (!st.Verbose) return;
            byte[] b = Encoding.GetEncoding(28591).GetBytes(text);
            if (cb != null && cb.OnDebug != null)
            {
                cb.OnDebug(type, b);
            }
            else if (cb != null && cb.OnStderr != null)
            {
                if (type == 0 || type == 2) cb.OnStderr(b);
            }
        }

        private static string BuildEffectiveMethod(CurlEasyState st, bool forceGetOnRedirect)
        {
            if (forceGetOnRedirect) return "GET";
            if (!string.IsNullOrEmpty(st.CustomRequest)) return st.CustomRequest;
            if (st.Nobody) return "HEAD";
            if (st.IsUpload || st.IsPut) return "PUT";
            if (st.HttpGet) return "GET";
            if (st.IsPost || st.HasPostFieldsRaw || st.HasPostFieldsMultipart) return "POST";
            return "GET";
        }

        private static byte[] BuildRequestBody(CurlEasyState st, string method, CurlCallbacks cb, out string defaultContentType)
        {
            defaultContentType = null;
            if (method == "GET" || method == "HEAD") return new byte[0];

            if (st.HasPostFieldsMultipart && st.PostFieldsMultipart != null)
            {
                if (st.PostFieldsMultipart.Count == 0)
                {
                    defaultContentType = "application/x-www-form-urlencoded";
                    return new byte[0];
                }
                string boundary = "----AllPhpCurlBoundary" + Guid.NewGuid().ToString("N");
                defaultContentType = "multipart/form-data; boundary=" + boundary;
                using (var ms = new MemoryStream())
                {
                    for (int i = 0; i < st.PostFieldsMultipart.Count; i++)
                    {
                        var item = st.PostFieldsMultipart[i];
                        byte[] pre = Encoding.UTF8.GetBytes("--" + boundary + "\r\n");
                        ms.Write(pre, 0, pre.Length);
                        string cleanName = (item.Name ?? "").Replace("\"", "\\\"");
                        if (item.IsFile || item.IsStringFile)
                        {
                            byte[] fileBytes;
                            if (item.IsStringFile)
                            {
                                fileBytes = item.RawBytes ?? new byte[0];
                            }
                            else
                            {
                                if (string.IsNullOrEmpty(item.FilePath) || !File.Exists(item.FilePath))
                                {
                                    st.LastErrno = 26;
                                    st.LastError = "Failed to open/read local data from file/application";
                                    return null;
                                }
                                fileBytes = File.ReadAllBytes(item.FilePath);
                            }
                            string fname = item.PostFileName;
                            if (fname == null)
                            {
                                fname = string.IsNullOrEmpty(item.FilePath) ? "" : Path.GetFileName(item.FilePath);
                            }
                            int nulIdx = fname.IndexOf('\0');
                            if (nulIdx >= 0) fname = fname.Substring(0, nulIdx);
                            fname = fname.Replace("\"", "\\\"");

                            string mtype = item.MimeType;
                            if (mtype != null)
                            {
                                int mNul = mtype.IndexOf('\0');
                                if (mNul >= 0) mtype = mtype.Substring(0, mNul);
                            }
                            if (string.IsNullOrEmpty(mtype)) mtype = "application/octet-stream";

                            string disp = "Content-Disposition: form-data; name=\"" + cleanName + "\"; filename=\"" + fname + "\"\r\nContent-Type: " + mtype + "\r\n\r\n";
                            byte[] dispB = Encoding.UTF8.GetBytes(disp);
                            ms.Write(dispB, 0, dispB.Length);
                            if (fileBytes.Length > 0) ms.Write(fileBytes, 0, fileBytes.Length);
                            ms.Write(new byte[] { 13, 10 }, 0, 2);
                        }
                        else
                        {
                            string disp = "Content-Disposition: form-data; name=\"" + cleanName + "\"\r\n\r\n";
                            byte[] dispB = Encoding.UTF8.GetBytes(disp);
                            ms.Write(dispB, 0, dispB.Length);
                            if (item.RawBytes != null && item.RawBytes.Length > 0) ms.Write(item.RawBytes, 0, item.RawBytes.Length);
                            ms.Write(new byte[] { 13, 10 }, 0, 2);
                        }
                    }
                    byte[] endB = Encoding.UTF8.GetBytes("--" + boundary + "--\r\n");
                    ms.Write(endB, 0, endB.Length);
                    return ms.ToArray();
                }
            }

            if (st.HasPostFieldsRaw)
            {
                defaultContentType = "application/x-www-form-urlencoded";
                return st.PostFieldsRaw ?? new byte[0];
            }

            if ((st.IsUpload || st.IsPut) && cb != null && cb.OnRead != null)
            {
                cb.ReadAborted = false;
                var upList = new List<byte>();
                while (true)
                {
                    byte[] ch = cb.OnRead(16384);
                    if (cb.ReadAborted)
                    {
                        st.LastErrno = 42;
                        st.LastError = "Operation was aborted by an application callback";
                        return null;
                    }
                    if (ch == null || ch.Length == 0) break;
                    upList.AddRange(ch);
                }
                return upList.ToArray();
            }

            return new byte[0];
        }

        private static bool ExecuteHttpLoop(CurlEasyState st, string initialUrl, CurlCallbacks cb, Stopwatch totalSw)
        {
            string curUrl = initialUrl;
            string currentReferer = st.Referer;
            int redirCount = 0;
            bool forceGet = false;

            while (true)
            {
                Uri uri;
                try
                {
                    uri = new Uri(curUrl);
                }
                catch
                {
                    st.LastErrno = 3;
                    st.LastError = "URL using bad/illegal format or missing URL";
                    return false;
                }

                string scheme = uri.Scheme.ToLowerInvariant();
                if (!IsProtocolAllowed(st, scheme))
                {
                    st.LastErrno = 1;
                    st.LastError = "Protocol \"" + scheme + "\" disabled";
                    return false;
                }
                if (scheme != "http" && scheme != "https")
                {
                    st.LastErrno = 1;
                    st.LastError = "Protocol \"" + scheme + "\" not supported";
                    return false;
                }

                st.InfoEffectiveUrl = uri.AbsoluteUri;
                st.InfoScheme = scheme.ToUpperInvariant();
                st.InfoProtocol = (scheme == "https") ? 2 : 1;

                string rawHostForError = uri.Host;
                int schSep = curUrl.IndexOf("://", StringComparison.Ordinal);
                if (schSep >= 0)
                {
                    string afterSch = curUrl.Substring(schSep + 3);
                    int endHost = afterSch.IndexOfAny(new char[] { '/', '?', '#' });
                    string authPart = (endHost >= 0) ? afterSch.Substring(0, endHost) : afterSch;
                    int atPos = authPart.LastIndexOf('@');
                    if (atPos >= 0) authPart = authPart.Substring(atPos + 1);
                    if (authPart.StartsWith("["))
                    {
                        int rb = authPart.IndexOf(']');
                        if (rb > 0) rawHostForError = authPart.Substring(1, rb - 1);
                    }
                    else
                    {
                        int colP = authPart.IndexOf(':');
                        rawHostForError = (colP >= 0) ? authPart.Substring(0, colP) : authPart;
                    }
                }

                bool useProxy = !string.IsNullOrEmpty(st.Proxy);
                string connectHost = uri.Host;
                int connectPort = (st.PortOverride > 0) ? (int)st.PortOverride : uri.Port;
                if (useProxy)
                {
                    st.InfoUsedProxy = 1;
                    string px = st.Proxy.Trim();
                    string pxHost = px;
                    int pxPort = (st.ProxyPort > 0) ? (int)st.ProxyPort : 1080;
                    if (px.Contains("://"))
                    {
                        Uri pu;
                        if (Uri.TryCreate(px, UriKind.Absolute, out pu))
                        {
                            pxHost = pu.Host;
                            if (!pu.IsDefaultPort) pxPort = pu.Port;
                        }
                    }
                    else
                    {
                        int col = px.LastIndexOf(':');
                        if (col > 0 && !px.StartsWith("["))
                        {
                            int parsedP;
                            string pStr = px.Substring(col + 1);
                            if (int.TryParse(pStr, out parsedP))
                            {
                                pxHost = px.Substring(0, col);
                                pxPort = parsedP;
                            }
                            else
                            {
                                // Unparseable port or invalid proxy syntax e.g. uniqid():uniqid()
                                st.LastErrno = 5;
                                st.LastError = "Could not resolve proxy: " + px;
                                return false;
                            }
                        }
                    }
                    connectHost = pxHost;
                    connectPort = pxPort;
                }
                else
                {
                    st.InfoUsedProxy = 0;
                }

                // DNS Resolution
                var dnsSw = Stopwatch.StartNew();
                IPAddress[] addrs = null;
                try
                {
                    if (connectHost.Equals("localhost", StringComparison.OrdinalIgnoreCase))
                    {
                        addrs = new IPAddress[] { IPAddress.Loopback };
                    }
                    else
                    {
                        IPAddress directIp;
                        if (IPAddress.TryParse(connectHost, out directIp))
                        {
                            addrs = new IPAddress[] { directIp };
                        }
                        else
                        {
                            addrs = Dns.GetHostAddresses(connectHost);
                        }
                    }
                }
                catch
                {
                    addrs = null;
                }
                dnsSw.Stop();
                st.InfoNameLookupTime = dnsSw.Elapsed.TotalSeconds;
                st.InfoNameLookupTimeUs = (long)(dnsSw.Elapsed.TotalMilliseconds * 1000.0);

                if (addrs == null || addrs.Length == 0)
                {
                    if (useProxy)
                    {
                        st.LastErrno = 5;
                        st.LastError = "Could not resolve proxy: " + connectHost;
                    }
                    else
                    {
                        st.LastErrno = 6;
                        st.LastError = "Could not resolve host: " + rawHostForError;
                    }
                    return false;
                }

                IPAddress chosenIp = addrs[0];
                for (int ai = 0; ai < addrs.Length; ai++)
                {
                    if (addrs[ai].AddressFamily == AddressFamily.InterNetwork) { chosenIp = addrs[ai]; break; }
                }

                // Connect
                var connSw = Stopwatch.StartNew();
                TcpClient client = new TcpClient(chosenIp.AddressFamily);
                int connTimeout = (int)(st.ConnectTimeoutMs > 0 ? st.ConnectTimeoutMs : 30000);
                if (st.TimeoutMs > 0 && st.TimeoutMs < connTimeout) connTimeout = (int)st.TimeoutMs;
                try
                {
                    IAsyncResult ar = client.BeginConnect(chosenIp, connectPort, null, null);
                    if (!ar.AsyncWaitHandle.WaitOne(connTimeout))
                    {
                        try { client.Close(); } catch { }
                        st.LastErrno = 28;
                        st.LastError = "Connection timed out after " + connTimeout + " milliseconds";
                        return false;
                    }
                    client.EndConnect(ar);
                }
                catch (Exception ex)
                {
                    try { client.Close(); } catch { }
                    st.LastErrno = 7;
                    st.LastError = "Failed to connect to " + connectHost + " port " + connectPort + ": " + ex.Message;
                    return false;
                }
                connSw.Stop();

                bool reusedSimulated = false;
                string connCacheKey = connectHost + ":" + connectPort;
                if (st.ShareState != null && (st.ShareState.Store.LockFlags & (1 << 5)) != 0 && !st.FreshConnect)
                {
                    lock (st.ShareState.Store.KnownConnections)
                    {
                        if (st.ShareState.Store.KnownConnections.Contains(connCacheKey))
                        {
                            reusedSimulated = true;
                        }
                        else
                        {
                            st.ShareState.Store.KnownConnections.Add(connCacheKey);
                        }
                    }
                }
                if (reusedSimulated)
                {
                    st.InfoConnectTime = 0.0;
                    st.InfoConnectTimeUs = 0;
                }
                else
                {
                    st.InfoConnectTime = Math.Max(0.000001, connSw.Elapsed.TotalSeconds);
                    st.InfoConnectTimeUs = Math.Max(1, (long)(connSw.Elapsed.TotalMilliseconds * 1000.0));
                }

                st.InfoQueueTimeUs = Math.Max(1L, (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0));
                try
                {
                    int ioTimeout = (int)(st.TimeoutMs > 0 ? st.TimeoutMs : 120000);
                    client.ReceiveTimeout = ioTimeout;
                    client.SendTimeout = ioTimeout;

                    var remEp = client.Client.RemoteEndPoint as IPEndPoint;
                    var locEp = client.Client.LocalEndPoint as IPEndPoint;
                    st.InfoPrimaryIp = remEp != null ? remEp.Address.ToString() : chosenIp.ToString();
                    st.InfoPrimaryPort = remEp != null ? remEp.Port : connectPort;
                    st.InfoLocalIp = locEp != null ? locEp.Address.ToString() : "127.0.0.1";
                    st.InfoLocalPort = locEp != null ? locEp.Port : 0;
                    st.InfoConnId = System.Threading.Interlocked.Increment(ref _nextConnId);

                    EmitDebugVerbose(st, cb, 0, "*   Trying " + st.InfoPrimaryIp + ":" + st.InfoPrimaryPort + "...\n* Connected to " + connectHost + " (" + st.InfoPrimaryIp + ") port " + st.InfoPrimaryPort + "\n");

                    Stream netStream = client.GetStream();
                    if (scheme == "https" && !useProxy)
                    {
                        RemoteCertificateValidationCallback vcb = delegate(object sender, X509Certificate cert, X509Chain chain, SslPolicyErrors errs)
                        {
                            if (!st.SslVerifyPeer || st.SslVerifyHost == 0) return true;
                            return errs == SslPolicyErrors.None;
                        };
                        var ssl = new SslStream(netStream, false, vcb);
                        try
                        {
                            ssl.AuthenticateAsClient(uri.Host);
                            st.InfoSslVerifyResult = 0;
                        }
                        catch (Exception sx)
                        {
                            st.InfoSslVerifyResult = 1;
                            st.LastErrno = 60;
                            st.LastError = "SSL certificate problem: " + sx.Message;
                            return false;
                        }
                        netStream = ssl;
                    }

                    st.InfoAppConnectTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);

                    if (cb != null && cb.OnPrereq != null)
                    {
                        int preRes = cb.OnPrereq(st.InfoPrimaryIp, st.InfoLocalIp, (int)st.InfoPrimaryPort, (int)st.InfoLocalPort);
                        if (preRes != 0)
                        {
                            st.LastErrno = 42;
                            st.LastError = "Operation was aborted by an application callback";
                            return false;
                        }
                    }

                    string method = BuildEffectiveMethod(st, forceGet);
                    st.InfoEffectiveMethod = method;
                    string defCt;
                    byte[] reqBody = BuildRequestBody(st, method, cb, out defCt);
                    if (reqBody == null) return false;

                    st.InfoPreTransferTime = totalSw.Elapsed.TotalSeconds;
                    st.InfoPreTransferTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);
                    st.InfoUploadContentLength = reqBody.Length;

                    string targetPath = useProxy ? uri.AbsoluteUri : uri.PathAndQuery;
                    string verStr = (st.HttpVersion == 1) ? "HTTP/1.0" : "HTTP/1.1";

                    var hdrOrdered = new List<KeyValuePair<string, string>>();
                    string hostHdrVal = uri.IsDefaultPort ? uri.Host : (uri.Host + ":" + uri.Port);
                    hdrOrdered.Add(new KeyValuePair<string, string>("Host", hostHdrVal));
                    if (!string.IsNullOrEmpty(st.UserAgent)) hdrOrdered.Add(new KeyValuePair<string, string>("User-Agent", st.UserAgent));
                    hdrOrdered.Add(new KeyValuePair<string, string>("Accept", "*/*"));
                    if (!string.IsNullOrEmpty(currentReferer)) hdrOrdered.Add(new KeyValuePair<string, string>("Referer", currentReferer));
                    if (st.HasAcceptEncodingOption)
                    {
                        string encVal = string.IsNullOrEmpty(st.AcceptEncoding) ? "deflate, gzip" : st.AcceptEncoding;
                        hdrOrdered.Add(new KeyValuePair<string, string>("Accept-Encoding", encVal));
                    }
                    if (!string.IsNullOrEmpty(st.RangeSpec))
                    {
                        hdrOrdered.Add(new KeyValuePair<string, string>("Range", "bytes=" + st.RangeSpec));
                    }

                    // Basic Auth
                    string cred = st.UserPwd;
                    if (string.IsNullOrEmpty(cred) && (!string.IsNullOrEmpty(st.Username) || !string.IsNullOrEmpty(st.Password)))
                    {
                        cred = (st.Username ?? "") + ":" + (st.Password ?? "");
                    }
                    if (!string.IsNullOrEmpty(cred))
                    {
                        st.InfoHttpAuthUsed = 1;
                        hdrOrdered.Add(new KeyValuePair<string, string>("Authorization", "Basic " + Convert.ToBase64String(Encoding.UTF8.GetBytes(cred))));
                    }

                    // Cookies
                    var cookieParts = new List<string>();
                    if (!string.IsNullOrEmpty(st.CookieHeader)) cookieParts.Add(st.CookieHeader);
                    List<CurlCookieEntry> cookieStore = (st.ShareState != null && (st.ShareState.Store.LockFlags & (1 << 2)) != 0)
                        ? st.ShareState.Store.Cookies
                        : st.LocalCookies;
                    foreach (var ck in cookieStore)
                    {
                        if (uri.Host.EndsWith(ck.Domain, StringComparison.OrdinalIgnoreCase) && uri.AbsolutePath.StartsWith(ck.Path))
                        {
                            cookieParts.Add(ck.Name + "=" + ck.Value);
                        }
                    }
                    if (cookieParts.Count > 0)
                    {
                        hdrOrdered.Add(new KeyValuePair<string, string>("Cookie", string.Join("; ", cookieParts.ToArray())));
                    }

                    if (!string.IsNullOrEmpty(defCt))
                    {
                        hdrOrdered.Add(new KeyValuePair<string, string>("Content-Type", defCt));
                    }
                    if (reqBody.Length > 0 || method == "POST" || method == "PUT")
                    {
                        hdrOrdered.Add(new KeyValuePair<string, string>("Content-Length", reqBody.Length.ToString(CultureInfo.InvariantCulture)));
                    }
                    hdrOrdered.Add(new KeyValuePair<string, string>("Connection", "close"));

                    // Apply user CURLOPT_HTTPHEADER overrides
                    foreach (string rawH in st.HttpHeaders)
                    {
                        if (string.IsNullOrEmpty(rawH)) continue;
                        int cIdx = rawH.IndexOf(':');
                        int sIdx = rawH.IndexOf(';');
                        if (cIdx > 0 && (sIdx < 0 || cIdx < sIdx))
                        {
                            string hn = rawH.Substring(0, cIdx).Trim();
                            string hv = rawH.Substring(cIdx + 1).Trim();
                            for (int ri = hdrOrdered.Count - 1; ri >= 0; ri--)
                            {
                                if (hdrOrdered[ri].Key.Equals(hn, StringComparison.OrdinalIgnoreCase)) hdrOrdered.RemoveAt(ri);
                            }
                            if (!string.IsNullOrEmpty(hv))
                            {
                                hdrOrdered.Add(new KeyValuePair<string, string>(hn, hv));
                            }
                        }
                        else if (sIdx > 0)
                        {
                            string hn = rawH.Substring(0, sIdx).Trim();
                            for (int ri = hdrOrdered.Count - 1; ri >= 0; ri--)
                            {
                                if (hdrOrdered[ri].Key.Equals(hn, StringComparison.OrdinalIgnoreCase)) hdrOrdered.RemoveAt(ri);
                            }
                            hdrOrdered.Add(new KeyValuePair<string, string>(hn, ""));
                        }
                    }

                    var reqSb = new StringBuilder();
                    reqSb.Append(method).Append(' ').Append(targetPath).Append(' ').Append(verStr).Append("\r\n");
                    foreach (var kv in hdrOrdered)
                    {
                        reqSb.Append(kv.Key).Append(':');
                        if (!string.IsNullOrEmpty(kv.Value)) reqSb.Append(' ').Append(kv.Value);
                        reqSb.Append("\r\n");
                    }
                    reqSb.Append("\r\n");
                    string reqHeadText = reqSb.ToString();
                    byte[] reqHeadBytes = Encoding.GetEncoding(28591).GetBytes(reqHeadText);

                    if (st.HeaderOutEnabled) st.LastRequestHeaderOut = reqHeadText;
                    st.InfoRequestSize = reqHeadBytes.Length + reqBody.Length;

                    EmitDebugVerbose(st, cb, 2, reqHeadText);
                    if (reqBody.Length > 0 && st.Verbose && cb != null && cb.OnDebug != null)
                    {
                        cb.OnDebug(4, reqBody);
                    }

                    netStream.Write(reqHeadBytes, 0, reqHeadBytes.Length);
                    if (reqBody.Length > 0)
                    {
                        netStream.Write(reqBody, 0, reqBody.Length);
                        st.InfoSizeUpload = reqBody.Length;
                    }
                    netStream.Flush();
                    st.InfoPostTransferTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);

                    // Read Response
                    var respBuf = new MemoryStream();
                    byte[] rtmp = new byte[16384];
                    int rawHdrEnd = -1;
                    byte[] allRawSoFar = null;
                    int hdrReadPos = 0;

                    while (rawHdrEnd < 0)
                    {
                        int n = netStream.Read(rtmp, 0, rtmp.Length);
                        if (n <= 0) break;
                        respBuf.Write(rtmp, 0, n);
                        allRawSoFar = respBuf.ToArray();
                        for (int p = hdrReadPos; p <= allRawSoFar.Length - 4; p++)
                        {
                            if (allRawSoFar[p] == 13 && allRawSoFar[p + 1] == 10 && allRawSoFar[p + 2] == 13 && allRawSoFar[p + 3] == 10)
                            {
                                rawHdrEnd = p + 4;
                                break;
                            }
                        }
                        hdrReadPos = Math.Max(0, allRawSoFar.Length - 3);
                    }

                    if (rawHdrEnd < 0 || allRawSoFar == null)
                    {
                        st.LastErrno = 52; // CURLE_GOT_NOTHING
                        st.LastError = "Empty reply from server";
                        return false;
                    }

                    st.InfoStartTransferTime = totalSw.Elapsed.TotalSeconds;
                    st.InfoStartTransferTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);
                    st.InfoHeaderSize = rawHdrEnd;

                    string rawHdrBlock = Encoding.GetEncoding(28591).GetString(allRawSoFar, 0, rawHdrEnd);
                    var hdrLines = new List<string>();
                    int lineStart = 0;
                    for (int idx = 0; idx < rawHdrBlock.Length; idx++)
                    {
                        if (rawHdrBlock[idx] == '\n')
                        {
                            hdrLines.Add(rawHdrBlock.Substring(lineStart, idx - lineStart + 1));
                            lineStart = idx + 1;
                        }
                    }

                    int statusCode = 0;
                    long respContentLen = -1;
                    bool respChunked = false;
                    string respContentType = null;
                    string respContentEncoding = null;
                    string respLocation = null;

                    if (hdrLines.Count > 0)
                    {
                        string sl = hdrLines[0].Trim();
                        string[] sp = sl.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
                        if (sp.Length >= 2) int.TryParse(sp[1], out statusCode);
                        if (sp.Length >= 1 && sp[0].StartsWith("HTTP/1.0")) st.InfoHttpVersion = 1;
                        else if (sp.Length >= 1 && sp[0].StartsWith("HTTP/2")) st.InfoHttpVersion = 3;
                        else st.InfoHttpVersion = 2;
                    }

                    EmitDebugVerbose(st, cb, 1, rawHdrBlock);

                    for (int li = 0; li < hdrLines.Count; li++)
                    {
                        string hLine = hdrLines[li];
                        if (cb != null && cb.OnHeader != null)
                        {
                            byte[] hBytes = Encoding.GetEncoding(28591).GetBytes(hLine);
                            int hRet = cb.OnHeader(hBytes);
                            if (hRet != hBytes.Length)
                            {
                                st.LastErrno = 23;
                                st.LastError = "Failed writing header";
                                return false;
                            }
                        }
                        if (st.IncludeHeaderInOutput)
                        {
                            byte[] hBytes = Encoding.GetEncoding(28591).GetBytes(hLine);
                            if (!EmitBodyBytes(st, cb, hBytes, false)) return false;
                        }
                        int col = hLine.IndexOf(':');
                        if (col > 0)
                        {
                            string hn = hLine.Substring(0, col).Trim();
                            string hv = hLine.Substring(col + 1).Trim();
                            if (hn.Equals("Content-Length", StringComparison.OrdinalIgnoreCase)) long.TryParse(hv, out respContentLen);
                            else if (hn.Equals("Transfer-Encoding", StringComparison.OrdinalIgnoreCase) && hv.IndexOf("chunked", StringComparison.OrdinalIgnoreCase) >= 0) respChunked = true;
                            else if (hn.Equals("Content-Type", StringComparison.OrdinalIgnoreCase)) respContentType = hv;
                            else if (hn.Equals("Content-Encoding", StringComparison.OrdinalIgnoreCase)) respContentEncoding = hv;
                            else if (hn.Equals("Location", StringComparison.OrdinalIgnoreCase)) respLocation = hv;
                            else if (hn.Equals("Set-Cookie", StringComparison.OrdinalIgnoreCase))
                            {
                                StoreCookieLine(cookieStore, uri, hv);
                                st.AddCookieListLine("Set-Cookie: " + hv);
                            }
                        }
                    }

                    st.InfoHttpCode = statusCode;
                    st.InfoContentType = respContentType;
                    st.InfoDownloadContentLength = respContentLen;

                    // Read remaining body bytes
                    var rawBodyMs = new MemoryStream();
                    int extraLen = allRawSoFar.Length - rawHdrEnd;
                    if (extraLen > 0) rawBodyMs.Write(allRawSoFar, rawHdrEnd, extraLen);
                    if (method != "HEAD" && statusCode != 204 && statusCode != 304)
                    {
                        if (respContentLen >= 0)
                        {
                            while (rawBodyMs.Length < respContentLen)
                            {
                                int n = netStream.Read(rtmp, 0, rtmp.Length);
                                if (n <= 0) break;
                                rawBodyMs.Write(rtmp, 0, n);
                            }
                        }
                        else
                        {
                            while (true)
                            {
                                int n = netStream.Read(rtmp, 0, rtmp.Length);
                                if (n <= 0) break;
                                rawBodyMs.Write(rtmp, 0, n);
                            }
                        }
                    }

                    byte[] finalBody = rawBodyMs.ToArray();
                    if (respContentLen >= 0 && finalBody.Length > respContentLen)
                    {
                        byte[] tr = new byte[(int)respContentLen];
                        Buffer.BlockCopy(finalBody, 0, tr, 0, tr.Length);
                        finalBody = tr;
                    }
                    if (respChunked)
                    {
                        finalBody = DecodeChunked(finalBody);
                    }
                    if (st.HasAcceptEncodingOption && !string.IsNullOrEmpty(respContentEncoding) && finalBody.Length > 0)
                    {
                        finalBody = DecompressIfNeeded(finalBody, respContentEncoding);
                    }

                    bool willRedirect = (st.FollowLocation != 0) &&
                        (statusCode == 301 || statusCode == 302 || statusCode == 303 || statusCode == 307 || statusCode == 308) &&
                        !string.IsNullOrEmpty(respLocation);

                    if (willRedirect)
                    {
                        if (st.FollowLocation == 3 && redirCount >= 1) // CURLFOLLOW_FIRSTONLY
                        {
                            willRedirect = false;
                        }
                        else if (st.MaxRedirs >= 0 && redirCount >= st.MaxRedirs)
                        {
                            st.LastErrno = 47;
                            st.LastError = "Maximum (" + st.MaxRedirs + ") redirects followed";
                            return false;
                        }
                        else
                        {
                            redirCount++;
                            st.InfoRedirectCount = redirCount;
                            Uri nextUri = new Uri(uri, respLocation);
                            st.InfoRedirectUrl = nextUri.AbsoluteUri;
                            if (st.AutoReferer) currentReferer = curUrl;
                            curUrl = nextUri.AbsoluteUri;
                            if (statusCode == 303 || ((statusCode == 301 || statusCode == 302) && (st.PostRedir == 0)))
                            {
                                if (st.FollowLocation != 2) forceGet = true;
                            }
                            continue;
                        }
                    }

                    if (st.FailOnError && statusCode >= 400)
                    {
                        st.LastErrno = 22;
                        st.LastError = "The requested URL returned error: " + statusCode;
                        return false;
                    }

                    if (cb != null && cb.OnProgress != null && !st.NoProgress)
                    {
                        if (cb.OnProgress(finalBody.Length, 0, reqBody.Length, reqBody.Length) != 0)
                        {
                            st.LastErrno = 42;
                            st.LastError = "Operation was aborted by an application callback";
                            return false;
                        }
                    }

                    if (!EmitBodyBytes(st, cb, finalBody, true))
                    {
                        return false;
                    }

                    if (cb != null && cb.OnProgress != null && !st.NoProgress)
                    {
                        if (cb.OnProgress(finalBody.Length, finalBody.Length, reqBody.Length, reqBody.Length) != 0)
                        {
                            st.LastErrno = 42;
                            st.LastError = "Operation was aborted by an application callback";
                            return false;
                        }
                    }

                    st.InfoSizeDownload = finalBody.Length;
                    totalSw.Stop();
                    st.InfoTotalTime = totalSw.Elapsed.TotalSeconds;
                    st.InfoTotalTimeUs = (long)(totalSw.Elapsed.TotalMilliseconds * 1000.0);
                    double elapsedSec = Math.Max(0.000001, st.InfoTotalTime);
                    st.InfoSpeedDownload = finalBody.Length / elapsedSec;
                    st.InfoSpeedUpload = reqBody.Length / elapsedSec;
                    return true;
                }
                catch (IOException ioEx)
                {
                    SocketException se = ioEx.InnerException as SocketException;
                    if (se != null && se.SocketErrorCode == SocketError.TimedOut)
                    {
                        st.LastErrno = 28;
                        st.LastError = "Operation timed out";
                    }
                    else
                    {
                        st.LastErrno = 56;
                        st.LastError = "Recv failure: " + ioEx.Message;
                    }
                    return false;
                }
                catch (SocketException sockEx)
                {
                    if (sockEx.SocketErrorCode == SocketError.TimedOut)
                    {
                        st.LastErrno = 28;
                        st.LastError = "Operation timed out";
                    }
                    else
                    {
                        st.LastErrno = 56;
                        st.LastError = "Network error: " + sockEx.Message;
                    }
                    return false;
                }
                finally
                {
                    try { client.Close(); } catch { }
                }
            }
        }

        private static void StoreCookieLine(List<CurlCookieEntry> store, Uri uri, string setCookieHeader)
        {
            string[] segs = setCookieHeader.Split(';');
            if (segs.Length == 0) return;
            string nv = segs[0].Trim();
            int eq = nv.IndexOf('=');
            if (eq <= 0) return;
            string name = nv.Substring(0, eq).Trim();
            string val = nv.Substring(eq + 1).Trim();
            string dom = uri.Host;
            string path = "/";
            for (int i = 1; i < segs.Length; i++)
            {
                string s = segs[i].Trim();
                if (s.StartsWith("domain=", StringComparison.OrdinalIgnoreCase)) dom = s.Substring(7).Trim().TrimStart('.');
                else if (s.StartsWith("path=", StringComparison.OrdinalIgnoreCase)) path = s.Substring(5).Trim();
            }
            lock (store)
            {
                for (int i = store.Count - 1; i >= 0; i--)
                {
                    if (store[i].Name == name && store[i].Domain.Equals(dom, StringComparison.OrdinalIgnoreCase) && store[i].Path == path)
                    {
                        store.RemoveAt(i);
                    }
                }
                store.Add(new CurlCookieEntry { Domain = dom, Path = path, Name = name, Value = val });
            }
        }

        private static byte[] DecodeChunked(byte[] raw)
        {
            var ms = new MemoryStream();
            int pos = 0;
            while (pos < raw.Length)
            {
                int crlf = -1;
                for (int i = pos; i <= raw.Length - 2; i++)
                {
                    if (raw[i] == 13 && raw[i + 1] == 10) { crlf = i; break; }
                }
                if (crlf < 0) break;
                string line = Encoding.ASCII.GetString(raw, pos, crlf - pos);
                int semi = line.IndexOf(';');
                if (semi >= 0) line = line.Substring(0, semi);
                int chunkLen = 0;
                if (!int.TryParse(line.Trim(), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out chunkLen)) break;
                pos = crlf + 2;
                if (chunkLen <= 0) break;
                int take = Math.Min(chunkLen, raw.Length - pos);
                if (take > 0) ms.Write(raw, pos, take);
                pos += take + 2;
            }
            return ms.ToArray();
        }

        private static byte[] DecompressIfNeeded(byte[] raw, string enc)
        {
            string el = enc.ToLowerInvariant();
            try
            {
                if (el.Contains("gzip"))
                {
                    using (var ins = new MemoryStream(raw))
                    using (var gz = new GZipStream(ins, CompressionMode.Decompress))
                    using (var outs = new MemoryStream())
                    {
                        gz.CopyTo(outs);
                        return outs.ToArray();
                    }
                }
                if (el.Contains("deflate"))
                {
                    int offset = (raw.Length >= 2 && raw[0] == 0x78) ? 2 : 0;
                    using (var ins = new MemoryStream(raw, offset, raw.Length - offset))
                    using (var df = new DeflateStream(ins, CompressionMode.Decompress))
                    using (var outs = new MemoryStream())
                    {
                        df.CopyTo(outs);
                        return outs.ToArray();
                    }
                }
            }
            catch { }
            return raw;
        }
    }
}
'@
}
