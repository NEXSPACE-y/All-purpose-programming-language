# Phase 3 Batch 3-30: ext/sockets runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock (PS 5.1 .NET 4.x & pwsh 7.7 .NET 8+ compatible).

$script:ALLPhpSocketsCsCode = @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;

namespace AllPhp.SocketsCore
{
    internal sealed class SharedSocketRef
    {
        public Socket NetSocket;
        public int RefCount;
        public bool OsClosed;

        public SharedSocketRef(Socket sock)
        {
            NetSocket = sock;
            RefCount = 1;
            OsClosed = false;
        }
    }

    public sealed class SocketHandle
    {
        internal SharedSocketRef Shared;
        public int Domain;
        public int SockType;
        public int Protocol;
        public bool Blocking;
        public int LastError;
        public string UnixPath;
        public string UnixAbsPath;
        public bool IsBound;
        public bool IsConnected;
        public bool IsListening;

        public int RcvTimeoSec;
        public int RcvTimeoUsec;
        public int SndTimeoSec;
        public int SndTimeoUsec;
        public int LingerOnOff;
        public int LingerSec;

        public int McastTtl;
        public int McastLoop;
        public int McastIf;
        public int Ipv6McastHops;
        public int Ipv6McastLoop;
        public int Ipv6McastIf;

        public bool RecvPktInfo;
        public bool RecvTClass;
        public bool RecvHopLimit;
        public int TClass;
        public int UnicastHops;

        public bool ReuseAddr;
        public bool ExclusiveAddrUse;
        public bool KeepAlive;
        public bool Broadcast;
        public bool DontRoute;
        public bool OobInline;
        public bool NoDelay;
        public int DebugOpt;
        public int LastSockErrOpt;

        public List<object> LinkedStreams;

        internal SocketHandle(SharedSocketRef shared, int domain, int sockType, int protocol)
        {
            Shared = shared;
            Domain = domain;
            SockType = sockType;
            Protocol = protocol;
            Blocking = true;
            LastError = 0;
            McastTtl = 1;
            McastLoop = 1;
            McastIf = 0;
            Ipv6McastHops = 1;
            Ipv6McastLoop = 1;
            Ipv6McastIf = 0;
            UnicastHops = 64;
            LinkedStreams = new List<object>();
        }

        public bool IsOsClosed
        {
            get { return Shared == null || Shared.OsClosed || Shared.NetSocket == null; }
        }

        internal Socket GetSocketOrNull()
        {
            if (Shared == null || Shared.OsClosed) return null;
            return Shared.NetSocket;
        }

        public void CloseReference(bool forceCloseOs)
        {
            if (Shared == null) return;
            SharedSocketRef sr = Shared;
            Shared = null;
            if (forceCloseOs)
            {
                sr.OsClosed = true;
                Socket s = sr.NetSocket;
                sr.NetSocket = null;
                if (s != null)
                {
                    try { s.Dispose(); } catch {}
                }
                return;
            }
            int left = System.Threading.Interlocked.Decrement(ref sr.RefCount);
            if (left <= 0)
            {
                sr.OsClosed = true;
                Socket s = sr.NetSocket;
                sr.NetSocket = null;
                if (s != null)
                {
                    try { s.Dispose(); } catch {}
                }
            }
        }

        public string GetStreamTypeName()
        {
            if (SockType == 2) return "udp_socket";
            if (SockType == 1) return "tcp_socket";
            return "generic_socket";
        }
    }

    public sealed class AddrInfoEntry
    {
        public int Flags;
        public int Family;
        public int SockType;
        public int Protocol;
        public string Address;
        public int Port;
        public string CanonName;
        public int FlowInfo;
        public int ScopeId;
    }

    public sealed class RecvResult
    {
        public bool Success;
        public int ErrorCode;
        public byte[] Data;
        public string FromAddr;
        public int FromPort;
        public int Family;
        public int Flags;
        public int PktIfIndex;
        public string PktAddr;
        public bool HasPktInfo;
        public bool HasTClass;
        public int TClass;
        public bool HasHopLimit;
        public int HopLimit;
    }

    public static class SocketOps
    {
        public const int AF_UNIX = 1;
        public const int AF_INET = 2;
        public const int AF_INET6 = 23;

        public const int SOCK_STREAM = 1;
        public const int SOCK_DGRAM = 2;
        public const int SOCK_RAW = 3;
        public const int SOCK_RDM = 4;
        public const int SOCK_SEQPACKET = 5;

        public const int IPPROTO_IP = 0;
        public const int SOL_TCP = 6;
        public const int SOL_UDP = 17;
        public const int IPPROTO_ICMP = 1;
        public const int IPPROTO_IPV6 = 41;
        public const int IPPROTO_ICMPV6 = 58;
        public const int SOL_SOCKET = 65535;

        public const int WSAEINTR = 10004;
        public const int WSAEBADF = 10009;
        public const int WSAEACCES = 10013;
        public const int WSAEFAULT = 10014;
        public const int WSAEINVAL = 10022;
        public const int WSAEMFILE = 10024;
        public const int WSAEWOULDBLOCK = 10035;
        public const int WSAEINPROGRESS = 10036;
        public const int WSAEALREADY = 10037;
        public const int WSAENOTSOCK = 10038;
        public const int WSAEDESTADDRREQ = 10039;
        public const int WSAEMSGSIZE = 10040;
        public const int WSAEPROTOTYPE = 10041;
        public const int WSAENOPROTOOPT = 10042;
        public const int WSAEPROTONOSUPPORT = 10043;
        public const int WSAESOCKTNOSUPPORT = 10044;
        public const int WSAEOPNOTSUPP = 10045;
        public const int WSAEPFNOSUPPORT = 10046;
        public const int WSAEAFNOSUPPORT = 10047;
        public const int WSAEADDRINUSE = 10048;
        public const int WSAEADDRNOTAVAIL = 10049;
        public const int WSAENETDOWN = 10050;
        public const int WSAENETUNREACH = 10051;
        public const int WSAENETRESET = 10052;
        public const int WSAECONNABORTED = 10053;
        public const int WSAECONNRESET = 10054;
        public const int WSAENOBUFS = 10055;
        public const int WSAEISCONN = 10056;
        public const int WSAENOTCONN = 10057;
        public const int WSAESHUTDOWN = 10058;
        public const int WSAETIMEDOUT = 10060;
        public const int WSAECONNREFUSED = 10061;
        public const int WSAEHOSTDOWN = 10064;
        public const int WSAEHOSTUNREACH = 10065;
        public const int WSAHOST_NOT_FOUND = 11001;
        public const int WSATRY_AGAIN = 11002;
        public const int WSANO_RECOVERY = 11003;
        public const int WSANO_DATA = 11004;

        public static int GlobalLastError;

        private static readonly ConcurrentDictionary<string, SharedSocketRef> WsaExports =
            new ConcurrentDictionary<string, SharedSocketRef>(StringComparer.Ordinal);
        private static readonly ConcurrentDictionary<string, int[]> WsaExportMeta =
            new ConcurrentDictionary<string, int[]>(StringComparer.Ordinal);
        private static long WsaCounter = 0;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern uint FormatMessageW(
            uint dwFlags,
            IntPtr lpSource,
            uint dwMessageId,
            uint dwLanguageId,
            StringBuilder lpBuffer,
            uint nSize,
            IntPtr Arguments);

        public static void SetError(SocketHandle h, int code)
        {
            GlobalLastError = code;
            if (h != null) h.LastError = code;
        }

        public static int GetLastError(SocketHandle h)
        {
            if (h != null) return h.LastError;
            return GlobalLastError;
        }

        public static void ClearError(SocketHandle h)
        {
            GlobalLastError = 0;
            if (h != null) h.LastError = 0;
        }

        public static string GetErrorString(int code)
        {
            switch (code)
            {
                case 0: return "The operation completed successfully.";
                case 1: return "Operation not permitted";
                case 2: return "No such file or directory";
                case 5: return "I/O error";
                case 6: return "No such device or address";
                case 12: return "Not enough space";
                case 16: return "Device or resource busy";
                case 19: return "No such device";
                case 32: return "Broken pipe";
                case 10004: return "A blocking operation was interrupted by a call to WSACancelBlockingCall";
                case 10009: return "The file handle supplied is not valid";
                case 10013: return "An attempt was made to access a socket in a way forbidden by its access permissions";
                case 10014: return "The system detected an invalid pointer address in attempting to use a pointer argument in a call";
                case 10022: return "An invalid argument was supplied";
                case 10024: return "Too many open sockets";
                case 10035: return "A non-blocking socket operation could not be completed immediately";
                case 10036: return "A blocking operation is currently executing";
                case 10037: return "An operation was attempted on a non-blocking socket that already had an operation in progress";
                case 10038: return "An operation was attempted on something that is not a socket";
                case 10039: return "A required address was omitted from an operation on a socket";
                case 10040: return "A message sent on a datagram socket was larger than the internal message buffer or some other network limit";
                case 10041: return "A protocol was specified in the socket function call that does not support the semantics of the socket type requested";
                case 10042: return "An unknown, invalid, or unsupported option or level was specified in a getsockopt or setsockopt call";
                case 10043: return "The requested protocol has not been configured into the system, or no implementation for it exists";
                case 10044: return "The support for the specified socket type does not exist in this address family";
                case 10045: return "The attempted operation is not supported for the type of object referenced";
                case 10046: return "The protocol family has not been configured into the system or no implementation for it exists";
                case 10047: return "An address incompatible with the requested protocol was used";
                case 10048: return "Only one usage of each socket address (protocol/network address/port) is normally permitted";
                case 10049: return "The requested address is not valid in its context";
                case 10050: return "A socket operation encountered a dead network";
                case 10051: return "A socket operation was attempted to an unreachable network";
                case 10052: return "The connection has been broken due to keep-alive activity detecting a failure while the operation was in progress";
                case 10053: return "An established connection was aborted by the software in your host machine";
                case 10054: return "An existing connection was forcibly closed by the remote host";
                case 10055: return "An operation on a socket could not be performed because the system lacked sufficient buffer space or because a queue was full";
                case 10056: return "A connect request was made on an already connected socket";
                case 10057: return "A request to send or receive data was disallowed because the socket is not connected and (when sending on a datagram socket using a sendto call) no address was supplied";
                case 10058: return "A request to send or receive data was disallowed because the socket had already been shut down in that direction with a previous shutdown call";
                case 10060: return "A connection attempt failed because the connected party did not properly respond after a period of time, or established connection failed because connected host has failed to respond";
                case 10061: return "No connection could be made because the target machine actively refused it";
                case 10064: return "A socket operation failed because the destination host was down";
                case 10065: return "A socket operation was attempted to an unreachable host";
                case 10068: return "Ran out of quota";
                case 11001: return "No such host is known";
                case 11002: return "This is usually a temporary error during hostname resolution and means that the local server did not receive a response from an authoritative server";
                case 11003: return "A non-recoverable error occurred during a database lookup";
                case 11004: return "The requested name is valid, but no data of the requested type was found";
            }
            if (code == int.MinValue) return "";
            try
            {
                StringBuilder sb = new StringBuilder(512);
                const uint FORMAT_MESSAGE_FROM_SYSTEM = 0x00001000;
                const uint FORMAT_MESSAGE_IGNORE_INSERTS = 0x00000200;
                uint n = FormatMessageW(
                    FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
                    IntPtr.Zero,
                    unchecked((uint)code),
                    0x0409,
                    sb,
                    (uint)sb.Capacity,
                    IntPtr.Zero);
                if (n > 0)
                {
                    return sb.ToString().TrimEnd('.', '\r', '\n', ' ');
                }
            }
            catch {}
            return "Unknown error (" + code.ToString() + ")";
        }

        private static int ExtractSocketError(Exception ex, int fallback)
        {
            if (ex is SocketException)
            {
                int ec = ((SocketException)ex).ErrorCode;
                return ec != 0 ? ec : fallback;
            }
            if (ex is ObjectDisposedException)
            {
                return WSAENOTSOCK;
            }
            if (ex.InnerException != null)
            {
                return ExtractSocketError(ex.InnerException, fallback);
            }
            return fallback;
        }

        private static AddressFamily MapAddressFamily(int domain, out int err)
        {
            err = 0;
            if (domain == AF_INET) return AddressFamily.InterNetwork;
            if (domain == AF_INET6) return AddressFamily.InterNetworkV6;
            if (domain == AF_UNIX) return AddressFamily.InterNetwork;
            err = WSAEAFNOSUPPORT;
            return AddressFamily.Unspecified;
        }

        private static SocketType MapSocketType(int sockType, out int err)
        {
            err = 0;
            switch (sockType)
            {
                case SOCK_STREAM: return SocketType.Stream;
                case SOCK_DGRAM: return SocketType.Dgram;
                case SOCK_RAW: return SocketType.Raw;
                case SOCK_RDM: return SocketType.Rdm;
                case SOCK_SEQPACKET: return SocketType.Seqpacket;
                default:
                    err = WSAESOCKTNOSUPPORT;
                    return SocketType.Unknown;
            }
        }

        private static ProtocolType MapProtocolType(int protocol, int sockType)
        {
            if (protocol == 0)
            {
                if (sockType == SOCK_DGRAM) return ProtocolType.Udp;
                if (sockType == SOCK_RAW) return ProtocolType.Raw;
                return ProtocolType.Tcp;
            }
            switch (protocol)
            {
                case 1: return ProtocolType.Icmp;
                case 6: return ProtocolType.Tcp;
                case 17: return ProtocolType.Udp;
                case 58: return ProtocolType.IcmpV6;
                default: return (ProtocolType)protocol;
            }
        }

        public static SocketHandle Create(int domain, int type, int protocol, out int err)
        {
            err = 0;
            if (domain != AF_UNIX && domain != AF_INET && domain != AF_INET6)
            {
                err = WSAEAFNOSUPPORT;
                SetError(null, err);
                return null;
            }
            int stErr;
            SocketType st = MapSocketType(type, out stErr);
            if (stErr != 0)
            {
                err = stErr;
                SetError(null, err);
                return null;
            }
            int afErr;
            AddressFamily af = MapAddressFamily(domain, out afErr);
            ProtocolType pt = MapProtocolType(protocol, type);
            try
            {
                Socket s = new Socket(af, st, pt);
                SocketHandle h = new SocketHandle(new SharedSocketRef(s), domain, type, protocol == 0 ? (int)pt : protocol);
                ClearError(h);
                return h;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(null, err);
                return null;
            }
        }

        public static SocketHandle CreateListen(int port, int backlog, out int err)
        {
            err = 0;
            try
            {
                Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp);
                try
                {
                    s.ExclusiveAddressUse = true;
                }
                catch {}
                try
                {
                    s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, false);
                }
                catch {}
                s.Bind(new IPEndPoint(IPAddress.Loopback, port));
                int bl = backlog <= 0 ? int.MaxValue : backlog;
                s.Listen(bl);
                SocketHandle h = new SocketHandle(new SharedSocketRef(s), AF_INET, SOCK_STREAM, SOL_TCP);
                h.IsBound = true;
                h.IsListening = true;
                h.ExclusiveAddrUse = true;
                ClearError(h);
                return h;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEADDRINUSE);
                SetError(null, err);
                return null;
            }
        }

        public static bool CreatePair(int domain, int type, int protocol, out SocketHandle s0, out SocketHandle s1, out int err)
        {
            s0 = null;
            s1 = null;
            err = 0;
            if (domain != AF_UNIX && domain != AF_INET && domain != AF_INET6)
            {
                err = WSAEINVAL;
                SetError(null, err);
                return false;
            }
            int effType = (type == 0) ? SOCK_STREAM : type;
            if (effType != SOCK_STREAM && effType != SOCK_DGRAM && effType != SOCK_SEQPACKET && effType != SOCK_RAW && effType != SOCK_RDM)
            {
                err = WSAEINVAL;
                SetError(null, err);
                return false;
            }

            AddressFamily af = (domain == AF_INET6) ? AddressFamily.InterNetworkV6 : AddressFamily.InterNetwork;
            IPAddress loop = (af == AddressFamily.InterNetworkV6) ? IPAddress.IPv6Loopback : IPAddress.Loopback;

            if (effType == SOCK_DGRAM)
            {
                Socket a = null;
                Socket b = null;
                try
                {
                    a = new Socket(af, SocketType.Dgram, ProtocolType.Udp);
                    b = new Socket(af, SocketType.Dgram, ProtocolType.Udp);
                    a.Bind(new IPEndPoint(loop, 0));
                    b.Bind(new IPEndPoint(loop, 0));
                    EndPoint aEp = a.LocalEndPoint;
                    EndPoint bEp = b.LocalEndPoint;
                    a.Connect(bEp);
                    b.Connect(aEp);
                    s0 = new SocketHandle(new SharedSocketRef(a), domain, effType, SOL_UDP);
                    s1 = new SocketHandle(new SharedSocketRef(b), domain, effType, SOL_UDP);
                    s0.IsBound = true; s0.IsConnected = true;
                    s1.IsBound = true; s1.IsConnected = true;
                    ClearError(null);
                    return true;
                }
                catch (Exception ex)
                {
                    if (a != null) { try { a.Dispose(); } catch {} }
                    if (b != null) { try { b.Dispose(); } catch {} }
                    err = ExtractSocketError(ex, WSAEINVAL);
                    SetError(null, err);
                    return false;
                }
            }

            Socket listener = null;
            Socket c0 = null;
            Socket c1 = null;
            try
            {
                listener = new Socket(af, SocketType.Stream, ProtocolType.Tcp);
                listener.Bind(new IPEndPoint(loop, 0));
                listener.Listen(1);
                IPEndPoint listenEp = (IPEndPoint)listener.LocalEndPoint;

                c0 = new Socket(af, SocketType.Stream, ProtocolType.Tcp);
                IAsyncResult ar = c0.BeginConnect(listenEp, null, null);
                c1 = listener.Accept();
                if (!ar.AsyncWaitHandle.WaitOne(5000))
                {
                    throw new SocketException(WSAETIMEDOUT);
                }
                c0.EndConnect(ar);
                try { listener.Dispose(); } catch {}
                listener = null;

                s0 = new SocketHandle(new SharedSocketRef(c0), domain, effType, SOL_TCP);
                s1 = new SocketHandle(new SharedSocketRef(c1), domain, effType, SOL_TCP);
                s0.IsBound = true; s0.IsConnected = true;
                s1.IsBound = true; s1.IsConnected = true;
                ClearError(null);
                return true;
            }
            catch (Exception ex)
            {
                if (listener != null) { try { listener.Dispose(); } catch {} }
                if (c0 != null) { try { c0.Dispose(); } catch {} }
                if (c1 != null) { try { c1.Dispose(); } catch {} }
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(null, err);
                return false;
            }
        }

        private static IPAddress ResolveSingleIp(string addr, int domain, out int err)
        {
            err = 0;
            AddressFamily wantAf = (domain == AF_INET6) ? AddressFamily.InterNetworkV6 : AddressFamily.InterNetwork;
            if (string.IsNullOrEmpty(addr))
            {
                return (wantAf == AddressFamily.InterNetworkV6) ? IPAddress.IPv6Any : IPAddress.Any;
            }
            if (string.Equals(addr, "localhost", StringComparison.OrdinalIgnoreCase))
            {
                return (wantAf == AddressFamily.InterNetworkV6) ? IPAddress.IPv6Loopback : IPAddress.Loopback;
            }
            IPAddress parsed;
            if (IPAddress.TryParse(addr, out parsed))
            {
                if (parsed.AddressFamily == wantAf) return parsed;
                err = WSAEINVAL;
                return null;
            }
            try
            {
                IPAddress[] addrs = Dns.GetHostAddresses(addr);
                for (int i = 0; i < addrs.Length; i++)
                {
                    if (addrs[i].AddressFamily == wantAf) return addrs[i];
                }
                err = WSAHOST_NOT_FOUND;
                return null;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAHOST_NOT_FOUND);
                return null;
            }
        }

        public static bool Bind(SocketHandle h, string address, int port, string cwd, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (h.Domain == AF_UNIX)
            {
                try
                {
                    string rel = address ?? "";
                    string full = Path.IsPathRooted(rel) ? rel : Path.Combine(string.IsNullOrEmpty(cwd) ? Directory.GetCurrentDirectory() : cwd, rel);
                    if (!File.Exists(full))
                    {
                        using (File.Create(full)) {}
                    }
                    if (!h.IsBound)
                    {
                        s.Bind(new IPEndPoint(IPAddress.Loopback, 0));
                    }
                    h.UnixPath = rel;
                    h.UnixAbsPath = full;
                    h.IsBound = true;
                    ClearError(h);
                    return true;
                }
                catch (Exception ex)
                {
                    err = ExtractSocketError(ex, WSAEINVAL);
                    SetError(h, err);
                    return false;
                }
            }
            int ipErr;
            IPAddress ip = ResolveSingleIp(address, h.Domain, out ipErr);
            if (ip == null)
            {
                err = ipErr != 0 ? ipErr : WSAEINVAL;
                SetError(h, err);
                return false;
            }
            try
            {
                s.Bind(new IPEndPoint(ip, port));
                h.IsBound = true;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static bool Listen(SocketHandle h, int backlog, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            try
            {
                int bl = backlog <= 0 ? 128 : backlog;
                s.Listen(bl);
                h.IsListening = true;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static SocketHandle Accept(SocketHandle h, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return null;
            }
            if (!h.IsListening)
            {
                err = WSAEINVAL;
                SetError(h, err);
                return null;
            }
            try
            {
                Socket client = s.Accept();
                SocketHandle ch = new SocketHandle(new SharedSocketRef(client), h.Domain, h.SockType, h.Protocol);
                ch.IsBound = true;
                ch.IsConnected = true;
                ClearError(h);
                return ch;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEWOULDBLOCK);
                SetError(h, err);
                return null;
            }
        }

        public static bool Connect(SocketHandle h, string address, int port, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (h.Domain == AF_UNIX)
            {
                err = WSAECONNREFUSED;
                SetError(h, err);
                return false;
            }
            int ipErr;
            IPAddress ip = ResolveSingleIp(address, h.Domain, out ipErr);
            if (ip == null)
            {
                err = ipErr != 0 ? ipErr : WSAEINVAL;
                SetError(h, err);
                return false;
            }
            try
            {
                if (ip.Equals(IPAddress.Any) || ip.Equals(IPAddress.IPv6Any))
                {
                    if (port <= 0)
                    {
                        err = WSAEADDRNOTAVAIL;
                        SetError(h, err);
                        return false;
                    }
                    // Windows WSAConnect to 0.0.0.0 rejects with WSAEADDRNOTAVAIL (10049)
                    err = WSAEADDRNOTAVAIL;
                    SetError(h, err);
                    return false;
                }
                s.Connect(new IPEndPoint(ip, port));
                h.IsConnected = true;
                h.IsBound = true;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAECONNREFUSED);
                SetError(h, err);
                return false;
            }
        }

        public static bool SetBlocking(SocketHandle h, bool blocking, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            try
            {
                s.Blocking = blocking;
                h.Blocking = blocking;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static bool Read(SocketHandle h, int length, int mode, out byte[] data, out int err)
        {
            data = new byte[0];
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (length <= 0)
            {
                return true;
            }
            if (h.IsListening)
            {
                err = WSAENOTCONN;
                SetError(h, err);
                return false;
            }
            try
            {
                if (mode == 1) // PHP_NORMAL_READ
                {
                    List<byte> acc = new List<byte>();
                    byte[] one = new byte[1];
                    while (acc.Count < length)
                    {
                        int n = s.Receive(one, 0, 1, SocketFlags.None);
                        if (n <= 0) break;
                        acc.Add(one[0]);
                        if (one[0] == (byte)'\n' || one[0] == (byte)'\r') break;
                    }
                    data = acc.ToArray();
                    ClearError(h);
                    return true;
                }
                else
                {
                    int cap = length > 65536 ? 65536 : length;
                    byte[] buf = new byte[cap];
                    int n = s.Receive(buf, 0, cap, SocketFlags.None);
                    if (n <= 0)
                    {
                        data = new byte[0];
                    }
                    else
                    {
                        data = new byte[n];
                        Buffer.BlockCopy(buf, 0, data, 0, n);
                    }
                    ClearError(h);
                    return true;
                }
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAECONNRESET);
                SetError(h, err);
                return false;
            }
        }

        private static SocketFlags MapSocketFlags(int flags)
        {
            SocketFlags sf = SocketFlags.None;
            if ((flags & 1) != 0) sf |= SocketFlags.OutOfBand;
            if ((flags & 2) != 0) sf |= SocketFlags.Peek;
            if ((flags & 4) != 0) sf |= SocketFlags.DontRoute;
            return sf;
        }

        public static int Write(SocketHandle h, byte[] data, int length, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return -1;
            }
            if (data == null) data = new byte[0];
            int sendLen = length < 0 ? data.Length : Math.Min(length, data.Length);
            try
            {
                int sent = s.Send(data, 0, sendLen, SocketFlags.None);
                ClearError(h);
                return sent;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAECONNRESET);
                SetError(h, err);
                return -1;
            }
        }

        public static int Send(SocketHandle h, byte[] data, int length, int flags, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return -1;
            }
            if (data == null) data = new byte[0];
            int sendLen = Math.Min(length, data.Length);
            try
            {
                int sent = s.Send(data, 0, sendLen, MapSocketFlags(flags));
                ClearError(h);
                return sent;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return -1;
            }
        }

        public static int Recv(SocketHandle h, int length, int flags, out byte[] data, out int err)
        {
            data = null;
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return -1;
            }
            if (length <= 0)
            {
                return -1;
            }
            if (h.IsListening)
            {
                err = WSAENOTCONN;
                SetError(h, err);
                return -1;
            }
            try
            {
                int cap = length > 1048576 ? 1048576 : length;
                byte[] buf = new byte[cap];
                int n = s.Receive(buf, 0, cap, MapSocketFlags(flags));
                if (n <= 0)
                {
                    data = new byte[0];
                    return 0;
                }
                data = new byte[n];
                Buffer.BlockCopy(buf, 0, data, 0, n);
                ClearError(h);
                return n;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEWOULDBLOCK);
                SetError(h, err);
                return -1;
            }
        }

        public static int SendTo(SocketHandle h, byte[] data, int length, int flags, string address, int port, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return -1;
            }
            if (data == null) data = new byte[0];
            int sendLen = Math.Min(length, data.Length);
            int ipErr;
            IPAddress ip = ResolveSingleIp(address, h.Domain, out ipErr);
            if (ip == null)
            {
                err = ipErr != 0 ? ipErr : WSAEINVAL;
                SetError(h, err);
                return -1;
            }
            try
            {
                int sent = s.SendTo(data, 0, sendLen, MapSocketFlags(flags), new IPEndPoint(ip, port));
                h.IsBound = true;
                ClearError(h);
                return sent;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return -1;
            }
        }

        public static RecvResult RecvFrom(SocketHandle h, int length, int flags, bool returnPeerInfo)
        {
            RecvResult rr = new RecvResult();
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                rr.ErrorCode = WSAENOTSOCK;
                SetError(h, rr.ErrorCode);
                return rr;
            }
            if (!h.IsBound && !h.IsConnected && h.SockType == SOCK_DGRAM)
            {
                rr.ErrorCode = WSAEINVAL;
                SetError(h, rr.ErrorCode);
                return rr;
            }
            try
            {
                int cap = length <= 0 ? 1 : (length > 1048576 ? 1048576 : length);
                byte[] buf = new byte[cap];
                EndPoint remoteEp = (s.AddressFamily == AddressFamily.InterNetworkV6)
                    ? (EndPoint)new IPEndPoint(IPAddress.IPv6Any, 0)
                    : (EndPoint)new IPEndPoint(IPAddress.Any, 0);
                int n = s.ReceiveFrom(buf, 0, cap, MapSocketFlags(flags), ref remoteEp);
                rr.Success = true;
                rr.Data = new byte[n];
                if (n > 0) Buffer.BlockCopy(buf, 0, rr.Data, 0, n);
                IPEndPoint ipep = remoteEp as IPEndPoint;
                if (ipep != null)
                {
                    rr.FromAddr = ipep.Address.ToString();
                    rr.FromPort = ipep.Port;
                    rr.Family = (ipep.AddressFamily == AddressFamily.InterNetworkV6) ? AF_INET6 : AF_INET;
                }
                if (returnPeerInfo && h.Domain == AF_INET6)
                {
                    if (h.RecvPktInfo)
                    {
                        rr.HasPktInfo = true;
                        IPEndPoint localEp = null;
                        try { localEp = s.LocalEndPoint as IPEndPoint; } catch {}
                        if (localEp != null && !localEp.Address.Equals(IPAddress.IPv6Any))
                        {
                            rr.PktAddr = localEp.Address.ToString();
                        }
                        else if (ipep != null)
                        {
                            rr.PktAddr = ipep.Address.ToString();
                        }
                        else
                        {
                            rr.PktAddr = "::1";
                        }
                        rr.PktIfIndex = GetLoopbackIfIndex(true);
                    }
                    if (h.RecvTClass)
                    {
                        rr.HasTClass = true;
                        rr.TClass = h.TClass;
                    }
                    if (h.RecvHopLimit)
                    {
                        rr.HasHopLimit = true;
                        rr.HopLimit = h.UnicastHops;
                    }
                }
                ClearError(h);
                return rr;
            }
            catch (Exception ex)
            {
                rr.ErrorCode = ExtractSocketError(ex, WSAEWOULDBLOCK);
                SetError(h, rr.ErrorCode);
                return rr;
            }
        }

        private static int GetLoopbackIfIndex(bool ipv6)
        {
            try
            {
                NetworkInterface[] nics = NetworkInterface.GetAllNetworkInterfaces();
                for (int i = 0; i < nics.Length; i++)
                {
                    if (nics[i].NetworkInterfaceType == NetworkInterfaceType.Loopback)
                    {
                        IPInterfaceProperties props = nics[i].GetIPProperties();
                        if (ipv6)
                        {
                            IPv6InterfaceProperties v6 = props.GetIPv6Properties();
                            if (v6 != null && v6.Index > 0) return v6.Index;
                        }
                        else
                        {
                            IPv4InterfaceProperties v4 = props.GetIPv4Properties();
                            if (v4 != null && v4.Index > 0) return v4.Index;
                        }
                    }
                }
            }
            catch {}
            return 1;
        }

        public static bool GetSockName(SocketHandle h, out string addr, out int port, out bool hasPort, out int err)
        {
            addr = null;
            port = 0;
            hasPort = true;
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (h.Domain == AF_UNIX)
            {
                if (!h.IsBound)
                {
                    err = WSAEINVAL;
                    SetError(h, err);
                    return false;
                }
                addr = h.UnixPath ?? "";
                hasPort = false;
                ClearError(h);
                return true;
            }
            try
            {
                IPEndPoint ep = s.LocalEndPoint as IPEndPoint;
                if (ep == null)
                {
                    err = WSAEINVAL;
                    SetError(h, err);
                    return false;
                }
                addr = ep.Address.ToString();
                port = ep.Port;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static bool GetPeerName(SocketHandle h, out string addr, out int port, out bool hasPort, out int err)
        {
            addr = null;
            port = 0;
            hasPort = true;
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (!s.Connected)
            {
                err = WSAENOTCONN;
                SetError(h, err);
                return false;
            }
            try
            {
                IPEndPoint ep = s.RemoteEndPoint as IPEndPoint;
                if (ep == null)
                {
                    err = WSAENOTCONN;
                    SetError(h, err);
                    return false;
                }
                addr = ep.Address.ToString();
                port = ep.Port;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAENOTCONN);
                SetError(h, err);
                return false;
            }
        }

        public static bool Shutdown(SocketHandle h, int how, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (!s.Connected && !h.IsConnected)
            {
                err = WSAENOTCONN;
                SetError(h, err);
                return false;
            }
            if (how != 0 && how != 1 && how != 2)
            {
                err = WSAEINVAL;
                SetError(h, err);
                return false;
            }
            try
            {
                SocketShutdown mode = (how == 0) ? SocketShutdown.Receive : ((how == 1) ? SocketShutdown.Send : SocketShutdown.Both);
                s.Shutdown(mode);
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static int Select(
            List<SocketHandle> readList,
            List<SocketHandle> writeList,
            List<SocketHandle> exceptList,
            long totalMicros,
            bool infinite,
            out List<SocketHandle> readyRead,
            out List<SocketHandle> readyWrite,
            out List<SocketHandle> readyExcept,
            out int err)
        {
            readyRead = new List<SocketHandle>();
            readyWrite = new List<SocketHandle>();
            readyExcept = new List<SocketHandle>();
            err = 0;

            List<Socket> rSocks = new List<Socket>();
            List<Socket> wSocks = new List<Socket>();
            List<Socket> eSocks = new List<Socket>();
            Dictionary<Socket, SocketHandle> rMap = new Dictionary<Socket, SocketHandle>();
            Dictionary<Socket, SocketHandle> wMap = new Dictionary<Socket, SocketHandle>();
            Dictionary<Socket, SocketHandle> eMap = new Dictionary<Socket, SocketHandle>();

            if (readList != null)
            {
                for (int i = 0; i < readList.Count; i++)
                {
                    SocketHandle sh = readList[i];
                    Socket s = (sh != null) ? sh.GetSocketOrNull() : null;
                    if (s == null) { err = WSAENOTSOCK; SetError(sh, err); return -1; }
                    if (!rMap.ContainsKey(s)) { rSocks.Add(s); rMap[s] = sh; }
                }
            }
            if (writeList != null)
            {
                for (int i = 0; i < writeList.Count; i++)
                {
                    SocketHandle sh = writeList[i];
                    Socket s = (sh != null) ? sh.GetSocketOrNull() : null;
                    if (s == null) { err = WSAENOTSOCK; SetError(sh, err); return -1; }
                    if (!wMap.ContainsKey(s)) { wSocks.Add(s); wMap[s] = sh; }
                }
            }
            if (exceptList != null)
            {
                for (int i = 0; i < exceptList.Count; i++)
                {
                    SocketHandle sh = exceptList[i];
                    Socket s = (sh != null) ? sh.GetSocketOrNull() : null;
                    if (s == null) { err = WSAENOTSOCK; SetError(sh, err); return -1; }
                    if (!eMap.ContainsKey(s)) { eSocks.Add(s); eMap[s] = sh; }
                }
            }

            if (rSocks.Count == 0 && wSocks.Count == 0 && eSocks.Count == 0)
            {
                return 0;
            }

            try
            {
                int micro = infinite ? -1 : (totalMicros < 0 ? 0 : (totalMicros > (long)int.MaxValue ? int.MaxValue : (int)totalMicros));
                Socket.Select(rSocks, wSocks, eSocks, micro);
                for (int i = 0; i < rSocks.Count; i++) { readyRead.Add(rMap[rSocks[i]]); }
                for (int i = 0; i < wSocks.Count; i++) { readyWrite.Add(wMap[wSocks[i]]); }
                for (int i = 0; i < eSocks.Count; i++) { readyExcept.Add(eMap[eSocks[i]]); }
                ClearError(null);
                return readyRead.Count + readyWrite.Count + readyExcept.Count;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(null, err);
                return -1;
            }
        }

        public static bool GetOptionInt(SocketHandle h, int level, int option, out int value, out int err)
        {
            value = 0;
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            try
            {
                if (level == SOL_SOCKET)
                {
                    if (option == 4104) { value = h.SockType; ClearError(h); return true; } // SO_TYPE
                    if (option == 4103) // SO_ERROR
                    {
                        object o = s.GetSocketOption(SocketOptionLevel.Socket, SocketOptionName.Error);
                        value = Convert.ToInt32(o);
                        ClearError(h);
                        return true;
                    }
                    if (option == 4) { value = h.ReuseAddr ? 1 : 0; ClearError(h); return true; }
                    if (option == 8) { value = h.KeepAlive ? 1 : 0; ClearError(h); return true; }
                    if (option == 32) { value = h.Broadcast ? 1 : 0; ClearError(h); return true; }
                    if (option == 16) { value = h.DontRoute ? 1 : 0; ClearError(h); return true; }
                    if (option == 256) { value = h.OobInline ? 1 : 0; ClearError(h); return true; }
                    if (option == 1) { value = h.DebugOpt; ClearError(h); return true; }
                    if (option == -5) { value = h.ExclusiveAddrUse ? 1 : 0; ClearError(h); return true; }
                    object raw = s.GetSocketOption(SocketOptionLevel.Socket, (SocketOptionName)option);
                    value = Convert.ToInt32(raw);
                    ClearError(h);
                    return true;
                }
                if (level == IPPROTO_IP)
                {
                    if (option == 10) { value = h.McastTtl; ClearError(h); return true; } // IP_MULTICAST_TTL
                    if (option == 11) { value = h.McastLoop; ClearError(h); return true; } // IP_MULTICAST_LOOP
                    if (option == 9) { value = h.McastIf; ClearError(h); return true; } // IP_MULTICAST_IF
                    object raw = s.GetSocketOption(SocketOptionLevel.IP, (SocketOptionName)option);
                    value = Convert.ToInt32(raw);
                    ClearError(h);
                    return true;
                }
                if (level == IPPROTO_IPV6)
                {
                    if (option == 10) { value = h.Ipv6McastHops; ClearError(h); return true; }
                    if (option == 11) { value = h.Ipv6McastLoop; ClearError(h); return true; }
                    if (option == 9) { value = h.Ipv6McastIf; ClearError(h); return true; }
                    if (option == 19) { value = h.RecvPktInfo ? 1 : 0; ClearError(h); return true; }
                    if (option == 40) { value = h.RecvTClass ? 1 : 0; ClearError(h); return true; }
                    if (option == 21) { value = h.RecvHopLimit ? 1 : 0; ClearError(h); return true; }
                    if (option == 39) { value = h.TClass; ClearError(h); return true; }
                    if (option == 4) { value = h.UnicastHops; ClearError(h); return true; }
                    if (option == 27) { value = s.DualMode ? 0 : 1; ClearError(h); return true; }
                    object raw = s.GetSocketOption(SocketOptionLevel.IPv6, (SocketOptionName)option);
                    value = Convert.ToInt32(raw);
                    ClearError(h);
                    return true;
                }
                if (level == SOL_TCP)
                {
                    if (option == 1) { value = s.NoDelay ? 1 : 0; ClearError(h); return true; }
                    object raw = s.GetSocketOption(SocketOptionLevel.Tcp, (SocketOptionName)option);
                    value = Convert.ToInt32(raw);
                    ClearError(h);
                    return true;
                }
                err = WSAENOPROTOOPT;
                SetError(h, err);
                return false;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAENOPROTOOPT);
                SetError(h, err);
                return false;
            }
        }

        public static bool SetOptionInt(SocketHandle h, int level, int option, int value, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            try
            {
                if (level == SOL_SOCKET)
                {
                    if (option == 4) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, value != 0); h.ReuseAddr = (value != 0); }
                    else if (option == 8) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, value != 0); h.KeepAlive = (value != 0); }
                    else if (option == 32) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.Broadcast, value != 0); h.Broadcast = (value != 0); }
                    else if (option == 16) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.DontRoute, value != 0); h.DontRoute = (value != 0); }
                    else if (option == 256) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.OutOfBandInline, value != 0); h.OobInline = (value != 0); }
                    else if (option == 1) { s.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.Debug, value); h.DebugOpt = value; }
                    else if (option == -5) { s.ExclusiveAddressUse = (value != 0); h.ExclusiveAddrUse = (value != 0); }
                    else { s.SetSocketOption(SocketOptionLevel.Socket, (SocketOptionName)option, value); }
                    ClearError(h);
                    return true;
                }
                if (level == IPPROTO_IP)
                {
                    if (option == 10) // IP_MULTICAST_TTL
                    {
                        s.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.MulticastTimeToLive, value);
                        h.McastTtl = value;
                    }
                    else if (option == 11) // IP_MULTICAST_LOOP
                    {
                        int norm = (value != 0) ? 1 : 0;
                        s.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.MulticastLoopback, norm);
                        h.McastLoop = norm;
                    }
                    else if (option == 9) // IP_MULTICAST_IF
                    {
                        try
                        {
                            s.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.MulticastInterface, IPAddress.HostToNetworkOrder(value));
                        }
                        catch (SocketException sex)
                        {
                            if (value < 0)
                            {
                                err = sex.ErrorCode;
                                SetError(h, err);
                                return false;
                            }
                            if (value > 1)
                            {
                                err = WSAEADDRNOTAVAIL;
                                SetError(h, err);
                                return false;
                            }
                        }
                        h.McastIf = value;
                    }
                    else
                    {
                        s.SetSocketOption(SocketOptionLevel.IP, (SocketOptionName)option, value);
                    }
                    ClearError(h);
                    return true;
                }
                if (level == IPPROTO_IPV6)
                {
                    if (option == 10)
                    {
                        try { s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.MulticastTimeToLive, value); } catch {}
                        h.Ipv6McastHops = value;
                    }
                    else if (option == 11)
                    {
                        int norm = (value != 0) ? 1 : 0;
                        try { s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.MulticastLoopback, norm); } catch {}
                        h.Ipv6McastLoop = norm;
                    }
                    else if (option == 9)
                    {
                        try
                        {
                            s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.MulticastInterface, value);
                        }
                        catch (SocketException sex)
                        {
                            if (value < 0)
                            {
                                err = sex.ErrorCode;
                                SetError(h, err);
                                return false;
                            }
                            if (value > 1)
                            {
                                err = WSAENODEV;
                                SetError(h, err);
                                return false;
                            }
                        }
                        h.Ipv6McastIf = value;
                    }
                    else if (option == 19) { h.RecvPktInfo = (value != 0); try { s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.PacketInformation, value != 0); } catch {} }
                    else if (option == 40) { h.RecvTClass = (value != 0); }
                    else if (option == 21) { h.RecvHopLimit = (value != 0); try { s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.HopLimit, value); } catch {} }
                    else if (option == 39) { h.TClass = value; }
                    else if (option == 4) { h.UnicastHops = value; try { s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.HopLimit, value); } catch {} }
                    else if (option == 27) { s.DualMode = (value == 0); }
                    else { s.SetSocketOption(SocketOptionLevel.IPv6, (SocketOptionName)option, value); }
                    ClearError(h);
                    return true;
                }
                if (level == SOL_TCP)
                {
                    if (option == 1) { s.NoDelay = (value != 0); h.NoDelay = (value != 0); }
                    else { s.SetSocketOption(SocketOptionLevel.Tcp, (SocketOptionName)option, value); }
                    ClearError(h);
                    return true;
                }
                err = WSAENOPROTOOPT;
                SetError(h, err);
                return false;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAENOPROTOOPT);
                SetError(h, err);
                return false;
            }
        }

        private const int WSAENODEV = 19;

        public static bool SetOptionTimeval(SocketHandle h, int option, int sec, int usec, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            int ms = sec * 1000 + (usec / 1000);
            if (ms < 0) ms = 0;
            try
            {
                if (option == 4102) // SO_RCVTIMEO
                {
                    s.ReceiveTimeout = ms;
                    h.RcvTimeoSec = sec;
                    h.RcvTimeoUsec = usec;
                }
                else
                {
                    s.SendTimeout = ms;
                    h.SndTimeoSec = sec;
                    h.SndTimeoUsec = usec;
                }
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static bool GetOptionTimeval(SocketHandle h, int option, out int sec, out int usec, out int err)
        {
            sec = 0; usec = 0; err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            if (option == 4102)
            {
                sec = h.RcvTimeoSec;
                usec = h.RcvTimeoUsec;
            }
            else
            {
                sec = h.SndTimeoSec;
                usec = h.SndTimeoUsec;
            }
            ClearError(h);
            return true;
        }

        public static bool SetOptionLinger(SocketHandle h, int onoff, int lingerSec, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            try
            {
                s.LingerState = new LingerOption(onoff != 0, lingerSec);
                h.LingerOnOff = onoff != 0 ? 1 : 0;
                h.LingerSec = lingerSec;
                ClearError(h);
                return true;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEINVAL);
                SetError(h, err);
                return false;
            }
        }

        public static bool GetOptionLinger(SocketHandle h, out int onoff, out int lingerSec, out int err)
        {
            onoff = 0; lingerSec = 0; err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            onoff = h.LingerOnOff;
            lingerSec = h.LingerSec;
            ClearError(h);
            return true;
        }

        public static bool SetOptionMcastGroup(SocketHandle h, int level, int option, string groupAddr, int ifIndex, out int err)
        {
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                SetError(h, err);
                return false;
            }
            IPAddress grp;
            if (!IPAddress.TryParse(groupAddr ?? "", out grp))
            {
                err = WSAEINVAL;
                SetError(h, err);
                return false;
            }
            try
            {
                if (level == IPPROTO_IP)
                {
                    MulticastOption opt = new MulticastOption(grp, IPAddress.Any);
                    if (ifIndex > 0)
                    {
                        opt = new MulticastOption(grp, ifIndex);
                    }
                    if (option == 41) s.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.AddMembership, opt);
                    else if (option == 42) s.SetSocketOption(SocketOptionLevel.IP, SocketOptionName.DropMembership, opt);
                    ClearError(h);
                    return true;
                }
                if (level == IPPROTO_IPV6)
                {
                    IPv6MulticastOption opt = new IPv6MulticastOption(grp, ifIndex);
                    if (option == 41) s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.AddMembership, opt);
                    else if (option == 42) s.SetSocketOption(SocketOptionLevel.IPv6, SocketOptionName.DropMembership, opt);
                    ClearError(h);
                    return true;
                }
                err = WSAENOPROTOOPT;
                SetError(h, err);
                return false;
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEADDRNOTAVAIL);
                SetError(h, err);
                return false;
            }
        }

        private static int ResolveServicePort(string service)
        {
            if (string.IsNullOrEmpty(service)) return 0;
            int p;
            if (int.TryParse(service, out p)) return p;
            string low = service.ToLowerInvariant();
            if (low == "http") return 80;
            if (low == "https") return 443;
            if (low == "ftp") return 21;
            if (low == "ssh") return 22;
            if (low == "smtp") return 25;
            if (low == "domain") return 53;
            return 0;
        }

        public static List<AddrInfoEntry> AddrInfoLookup(string host, string service, int flags, int family, int socktype, int protocol, out int err)
        {
            err = 0;
            List<AddrInfoEntry> res = new List<AddrInfoEntry>();
            int port = ResolveServicePort(service);
            int effType = socktype == 0 ? SOCK_STREAM : socktype;
            int effProto = protocol;
            if (effProto == 0)
            {
                effProto = (effType == SOCK_DGRAM) ? SOL_UDP : SOL_TCP;
            }

            List<IPAddress> ips = new List<IPAddress>();
            if (string.IsNullOrEmpty(host))
            {
                if (family == 0 || family == AF_INET) ips.Add(IPAddress.Loopback);
                if (family == 0 || family == AF_INET6) ips.Add(IPAddress.IPv6Loopback);
            }
            else
            {
                IPAddress direct;
                if (IPAddress.TryParse(host, out direct))
                {
                    if (family == 0 ||
                        (family == AF_INET && direct.AddressFamily == AddressFamily.InterNetwork) ||
                        (family == AF_INET6 && direct.AddressFamily == AddressFamily.InterNetworkV6))
                    {
                        ips.Add(direct);
                    }
                }
                else
                {
                    try
                    {
                        IPAddress[] resolved = Dns.GetHostAddresses(host);
                        for (int i = 0; i < resolved.Length; i++)
                        {
                            IPAddress ip = resolved[i];
                            if (family == 0 ||
                                (family == AF_INET && ip.AddressFamily == AddressFamily.InterNetwork) ||
                                (family == AF_INET6 && ip.AddressFamily == AddressFamily.InterNetworkV6))
                            {
                                ips.Add(ip);
                            }
                        }
                    }
                    catch (Exception ex)
                    {
                        err = ExtractSocketError(ex, WSAHOST_NOT_FOUND);
                        SetError(null, err);
                        return null;
                    }
                }
            }

            if (ips.Count == 0)
            {
                err = WSAHOST_NOT_FOUND;
                SetError(null, err);
                return null;
            }

            for (int i = 0; i < ips.Count; i++)
            {
                IPAddress ip = ips[i];
                AddrInfoEntry e = new AddrInfoEntry();
                e.Flags = flags;
                e.Family = (ip.AddressFamily == AddressFamily.InterNetworkV6) ? AF_INET6 : AF_INET;
                e.SockType = effType;
                e.Protocol = effProto;
                e.Address = ip.ToString();
                e.Port = port;
                e.CanonName = ((flags & 2) != 0) ? host : null;
                res.Add(e);
            }
            return res;
        }

        public static SocketHandle AddrInfoConnect(AddrInfoEntry entry, out int err)
        {
            err = 0;
            if (entry == null)
            {
                err = WSAEINVAL;
                return null;
            }
            SocketHandle h = Create(entry.Family, entry.SockType, entry.Protocol, out err);
            if (h == null) return null;
            if (!Connect(h, entry.Address, entry.Port, out err))
            {
                h.CloseReference(true);
                return null;
            }
            return h;
        }

        public static SocketHandle AddrInfoBind(AddrInfoEntry entry, out int err)
        {
            err = 0;
            if (entry == null)
            {
                err = WSAEINVAL;
                return null;
            }
            SocketHandle h = Create(entry.Family, entry.SockType, entry.Protocol, out err);
            if (h == null) return null;
            if (!Bind(h, entry.Address, entry.Port, "", out err))
            {
                h.CloseReference(true);
                return null;
            }
            return h;
        }

        public static string WsaExport(SocketHandle h, int targetPid, out int err)
        {
            err = 0;
            if (h == null || h.IsOsClosed)
            {
                err = WSAEINVAL;
                SetError(h, err);
                return null;
            }
            try
            {
                using (Process p = Process.GetProcessById(targetPid))
                {
                    if (p.HasExited)
                    {
                        err = WSAEINVAL;
                        SetError(h, err);
                        return null;
                    }
                }
            }
            catch
            {
                err = WSAEINVAL; // 0x00002726 == 10022
                SetError(h, err);
                return null;
            }

            long seq = System.Threading.Interlocked.Increment(ref WsaCounter);
            string id = "__all_wsa_" + Process.GetCurrentProcess().Id.ToString() + "_" + seq.ToString();
            System.Threading.Interlocked.Increment(ref h.Shared.RefCount);
            WsaExports[id] = h.Shared;
            WsaExportMeta[id] = new int[] { h.Domain, h.SockType, h.Protocol, h.IsBound ? 1 : 0, h.IsConnected ? 1 : 0, h.IsListening ? 1 : 0 };
            ClearError(h);
            return id;
        }

        public static SocketHandle WsaImport(string infoId, out int err)
        {
            err = 0;
            SharedSocketRef sr;
            int[] meta;
            if (string.IsNullOrEmpty(infoId) || !WsaExports.TryGetValue(infoId, out sr) || !WsaExportMeta.TryGetValue(infoId, out meta) || sr.OsClosed || sr.NetSocket == null)
            {
                err = 2; // ERROR_FILE_NOT_FOUND 0x00000002
                SetError(null, err);
                return null;
            }
            System.Threading.Interlocked.Increment(ref sr.RefCount);
            SocketHandle h = new SocketHandle(sr, meta[0], meta[1], meta[2]);
            h.IsBound = (meta[3] != 0);
            h.IsConnected = (meta[4] != 0);
            h.IsListening = (meta[5] != 0);
            ClearError(h);
            return h;
        }

        public static bool WsaRelease(string infoId)
        {
            if (string.IsNullOrEmpty(infoId)) return false;
            SharedSocketRef sr;
            int[] meta;
            WsaExportMeta.TryRemove(infoId, out meta);
            if (WsaExports.TryRemove(infoId, out sr))
            {
                int left = System.Threading.Interlocked.Decrement(ref sr.RefCount);
                if (left <= 0 && !sr.OsClosed)
                {
                    sr.OsClosed = true;
                    Socket s = sr.NetSocket;
                    sr.NetSocket = null;
                    if (s != null) { try { s.Dispose(); } catch {} }
                }
                return true;
            }
            return false;
        }

        public static byte[] StreamRead(SocketHandle h, int maxLen, bool readAll, out bool eof, out int err)
        {
            eof = false;
            err = 0;
            Socket s = (h != null) ? h.GetSocketOrNull() : null;
            if (s == null)
            {
                err = WSAENOTSOCK;
                eof = true;
                return new byte[0];
            }
            try
            {
                if (!readAll)
                {
                    int cap = maxLen <= 0 ? 8192 : (maxLen > 65536 ? 65536 : maxLen);
                    byte[] buf = new byte[cap];
                    int n = s.Receive(buf, 0, cap, SocketFlags.None);
                    if (n <= 0)
                    {
                        eof = true;
                        return new byte[0];
                    }
                    byte[] outArr = new byte[n];
                    Buffer.BlockCopy(buf, 0, outArr, 0, n);
                    return outArr;
                }
                List<byte> all = new List<byte>();
                byte[] chunk = new byte[8192];
                int remaining = maxLen >= 0 ? maxLen : int.MaxValue;
                while (remaining > 0)
                {
                    int want = remaining < chunk.Length ? remaining : chunk.Length;
                    int n = s.Receive(chunk, 0, want, SocketFlags.None);
                    if (n <= 0)
                    {
                        eof = true;
                        break;
                    }
                    for (int i = 0; i < n; i++) all.Add(chunk[i]);
                    remaining -= n;
                }
                return all.ToArray();
            }
            catch (Exception ex)
            {
                err = ExtractSocketError(ex, WSAEWOULDBLOCK);
                return new byte[0];
            }
        }

        public static int StreamWrite(SocketHandle h, byte[] data, out int err)
        {
            return Write(h, data, data != null ? data.Length : 0, out err);
        }
    }
}
'@

if (-not ('AllPhp.SocketsCore.SocketOps' -as [type])) {
    Import-AllPhpCachedTypeBlock 'sockets' $script:ALLPhpSocketsCsCode
}
