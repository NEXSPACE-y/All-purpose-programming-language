        function Import-AllPhpCachedTypeBlock([string]$tag, [string]$csharpSrc, [string[]]$referencedAssemblies = $null) {
            $rtTag = if ($PSVersionTable.PSEdition -eq 'Core') { 'core_' + [Environment]::Version.Major + '_' + [Environment]::Version.Minor } else { 'netfx_' + [Environment]::Version.Major + '_' + [Environment]::Version.Minor }
            $hashInput = $csharpSrc
            $hasRefs = ($null -ne $referencedAssemblies -and $referencedAssemblies.Length -gt 0)
            if ($hasRefs) {
                $hashInput = $csharpSrc + "`n//REFS:" + ($referencedAssemblies -join '|')
            }
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($hashInput))
            } finally {
                $sha.Dispose()
            }
            $hashHex = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant().Substring(0, 16)
            $dllPath = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), ('all_php_types_v1_' + $tag + '_' + $rtTag + '_' + $hashHex + '.dll'))
            try {
                if ([System.IO.File]::Exists($dllPath)) {
                    [void][System.Reflection.Assembly]::LoadFrom($dllPath)
                    return
                }
                $tmpDll = $dllPath + '.' + $PID + '.' + [Guid]::NewGuid().ToString('N') + '.tmp.dll'
                if ($hasRefs) {
                    Add-Type -TypeDefinition $csharpSrc -OutputAssembly $tmpDll -ReferencedAssemblies $referencedAssemblies
                } else {
                    Add-Type -TypeDefinition $csharpSrc -OutputAssembly $tmpDll
                }
                try {
                    if (-not [System.IO.File]::Exists($dllPath)) {
                        [System.IO.File]::Move($tmpDll, $dllPath)
                    }
                } catch {}
                if ([System.IO.File]::Exists($dllPath)) {
                    try { [System.IO.File]::Delete($tmpDll) } catch {}
                    [void][System.Reflection.Assembly]::LoadFrom($dllPath)
                } else {
                    [void][System.Reflection.Assembly]::LoadFrom($tmpDll)
                }
            } catch {
                if ($hasRefs) {
                    Add-Type -TypeDefinition $csharpSrc -ReferencedAssemblies $referencedAssemblies
                } else {
                    Add-Type -TypeDefinition $csharpSrc
                }
            }
        }
        if (-not ('AllPhp.ValidTextSymbols.Comparers' -as [type])) {
            Import-AllPhpCachedTypeBlock 'sym' @'
using System;
namespace AllPhp.ValidTextSymbols
{
    // Equality bridge for already validated UTF-8 text metadata. No Unicode
    // normalization or invariant/current-culture comparisons are permitted.
    // Hashes are internal and are not byte-symbol hashes or Zend ABI hashes.
    public static class Comparers
    {
        public const string Contract = "allphp-valid-utf8-symbols-01";
        public static readonly StringComparer Ascii = new SymbolComparer(false);
        public static readonly StringComparer Constant = new SymbolComparer(true);
        public static string LowerAscii(string value)
        {
            if (value == null) throw new ArgumentNullException("value");
            char[] result = null;
            for (int i = 0; i < value.Length; i++)
                if (value[i] >= 'A' && value[i] <= 'Z')
                {
                    if (result == null) result = value.ToCharArray();
                    result[i] = (char)(value[i] + 32);
                }
            return result == null ? value : new String(result);
        }
        private sealed class SymbolComparer : StringComparer
        {
            private readonly bool constant;
            public SymbolComparer(bool constant) { this.constant = constant; }
            private char At(string value, int offset, int boundary)
            {
                char c = value[offset];
                return offset < boundary && c >= 'A' && c <= 'Z' ? (char)(c + 32) : c;
            }
            public override int Compare(string left, string right)
            {
                if (Object.ReferenceEquals(left, right)) return 0;
                if (left == null) return -1;
                if (right == null) return 1;
                int lb = constant ? left.LastIndexOf((char)92) : left.Length;
                int rb = constant ? right.LastIndexOf((char)92) : right.Length;
                int length = Math.Min(left.Length, right.Length);
                for (int i = 0; i < length; i++)
                {
                    char a = At(left, i, lb), b = At(right, i, rb);
                    if (a != b) return a < b ? -1 : 1;
                }
                return left.Length == right.Length ? 0 : left.Length < right.Length ? -1 : 1;
            }
            public override bool Equals(string left, string right) { return Compare(left, right) == 0; }
            public override int GetHashCode(string value)
            {
                if (value == null) throw new ArgumentNullException("value");
                int boundary = constant ? value.LastIndexOf((char)92) : value.Length;
                unchecked
                {
                    uint hash = 2166136261;
                    for (int i = 0; i < value.Length; i++) hash = (hash ^ At(value, i, boundary)) * 16777619;
                    return (int)hash;
                }
            }
        }
    }
}
'@
        }
        if ([AllPhp.ValidTextSymbols.Comparers]::Contract -cne 'allphp-valid-utf8-symbols-01') {
            throw 'ALL PHP valid-text symbol comparer contract mismatch'
        }
        if (-not ('AllPhp.ObjectIdentity.RefEqComparer' -as [type])) {
            Import-AllPhpCachedTypeBlock 'refeq' @'
using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
namespace AllPhp.ObjectIdentity
{
    public sealed class RefEqComparer : IEqualityComparer<object>
    {
        public static readonly RefEqComparer Instance = new RefEqComparer();
        private RefEqComparer() {}
        public new bool Equals(object x, object y) { return Object.ReferenceEquals(x, y); }
        public int GetHashCode(object obj) { return RuntimeHelpers.GetHashCode(obj); }
    }
}
'@
        }
        if (-not ('AllPhp.Runtime.GeneratorState' -as [type])) {
            Import-AllPhpCachedTypeBlock 'genstate_v2' @'
using System;
using System.Collections.Generic;
namespace AllPhp.Runtime
{
    public sealed class GeneratorState
    {
        public object Definition { get; set; }
        public object Object { get; set; }
        public object Closure { get; set; }
        public object CallPolicy { get; set; }
        public object PassedArgs { get; set; }
        public object ParamNames { get; set; }
        public object CurrentKey { get; set; }
        public object CurrentValue { get; set; }
        public object CurrentRefCell { get; set; }
        public object LastYieldedKey { get; set; }
        public object LastYieldedValue { get; set; }
        public object LastYieldedRefCell { get; set; }
        public object ReturnValue { get; set; }
        public object Delegate { get; set; }
        public string Owner { get; set; }
        public string CalledClass { get; set; }
        public string PropertyHookKey { get; set; }
        public bool Started { get; set; }
        public bool Finished { get; set; }
        public bool Running { get; set; }
        public bool Aborted { get; set; }
        public bool HasAdvanced { get; set; }
        public bool HasYielded { get; set; }
        public bool ForceClosing { get; set; }
        public bool ForceCloseInShutdown { get; set; }
        public bool Returned { get; set; }
        public bool ResumeMuteUntilYieldFrom { get; set; }
        public bool HadDestructibleOnFinish { get; set; }
        public long TargetStep { get; set; }
        public long ActiveYieldFromIdx { get; set; }
        public long LastResumedYieldFromIdx { get; set; }
        public long MemBytes { get; set; }
        public Dictionary<string, object> InitialVars { get; set; }
        public Dictionary<string, object> CapturedGlobals { get; set; }
        public Dictionary<long, object> SentValues { get; set; }
        public Dictionary<long, object> ThrownExceptions { get; set; }
        public Dictionary<long, object> FiberSuspendResults { get; set; }
        public Dictionary<long, object> CapturedTryPendings { get; set; }
        public Dictionary<long, object> CapturedForeachGenerators { get; set; }
        public Dictionary<long, object> YieldFromResults { get; set; }
        public List<object> LiveYieldRefs { get; set; }
        public Dictionary<string, object> LiveYieldVars { get; set; }
        public List<object> Delegators { get; set; }

        public GeneratorState()
        {
            Owner = string.Empty;
            CalledClass = string.Empty;
            PropertyHookKey = string.Empty;
            ActiveYieldFromIdx = -1L;
            LastResumedYieldFromIdx = -1L;
            InitialVars = new Dictionary<string, object>(StringComparer.Ordinal);
            CapturedGlobals = new Dictionary<string, object>(StringComparer.Ordinal);
            SentValues = new Dictionary<long, object>();
            ThrownExceptions = new Dictionary<long, object>();
            FiberSuspendResults = new Dictionary<long, object>();
            CapturedTryPendings = new Dictionary<long, object>();
            CapturedForeachGenerators = new Dictionary<long, object>();
            YieldFromResults = new Dictionary<long, object>();
            LiveYieldRefs = new List<object>();
            Delegators = new List<object>();
        }
    }
}
'@
        }
        function ConvertTo-PhpAsciiLower([string]$name) { return [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($name) }
        function Test-PhpNameEqual([string]$left,[string]$right) { return [AllPhp.ValidTextSymbols.Comparers]::Ascii.Equals($left,$right) }
        function Test-PhpRawNameEqual([string]$left,[string]$right) { return [StringComparer]::Ordinal.Equals($left,$right) }
        function Test-PhpNameIn([string]$name,$names) {
            foreach($other in $names) { if (Test-PhpNameEqual $name $other) { return $true } }
            return $false
        }
        if ([string]::IsNullOrEmpty($phpAdapterDir)) { $phpAdapterDir = $PSScriptRoot }
        if (-not ('AllPhp.ByteValues.PhpBytes' -as [type]) -or -not ('AllPhp.ByteCodecs.PhpBase64' -as [type]) -or -not ('AllPhp.NativeEngine.RustBridge' -as [type])) {
            Import-AllPhpCachedTypeBlock 'core' @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Threading;

namespace AllPhp.ByteValues
{
    // PHP data bytes. Host metadata/text require an explicit encoding boundary.
    // Storage nodes and published data are immutable. CopyTo uses an iterative
    // work stack so composed views do not consume the CLR call stack.
    public sealed class PhpBytes : IEquatable<PhpBytes>
    {
        public const int ChunkSize = 65536;
        public const int ContractVersion = 1;
        private abstract class Store
        {
            internal readonly long Length; internal readonly int Height;
            protected Store(long length, int height) { if (length < 0) throw new ArgumentOutOfRangeException("length"); Length = length; Height = height; }
        }
        private sealed class ArrayStore : Store
        {
            internal readonly byte[] Bytes;
            internal ArrayStore(byte[] bytes) : base(bytes.LongLength, bytes.Length == 0 ? 0 : 1) { Bytes = bytes; }
        }
        private sealed class Branch : Store
        {
            internal readonly Store Left, Right;
            internal Branch(Store left, Store right) : base(checked(left.Length + right.Length), Math.Max(left.Height, right.Height) + 1) { Left = left; Right = right; }
        }
        private sealed class SliceStore : Store
        {
            internal readonly Store Parent; internal readonly long Offset;
            internal SliceStore(Store parent, long offset, long length) : base(length, 1) { Parent = parent; Offset = offset; }
        }
        private sealed class FillStore : Store
        {
            internal readonly byte Byte;
            internal FillStore(byte value, long length) : base(length, length == 0 ? 0 : 1) { Byte = value; }
        }
        private sealed class PatternStore : Store
        {
            internal readonly byte[] Pattern;
            internal PatternStore(byte[] pattern, long length) : base(length, length == 0 ? 0 : 1)
            { if (pattern.Length == 0 && length != 0) throw new ArgumentException("Empty repeat pattern"); Pattern = pattern; }
        }
        private sealed class RepeatStore : Store
        {
            internal readonly Store Unit;
            internal RepeatStore(Store unit, long length) : base(length, 1) { if (unit.Length == 0) throw new ArgumentException("Empty repeat unit"); Unit = unit; }
        }
        private sealed class MapStore : Store
        {
            internal readonly Store Parent; internal readonly byte[] Map;
            internal MapStore(Store parent, byte[] map) : base(parent.Length, 1) { Parent = parent; Map = map; }
        }
        private sealed class BinaryStore : Store
        {
            internal readonly Store Left, Right; internal readonly char Operation;
            internal BinaryStore(Store left, Store right, char operation) : base(operation == '|' ? Math.Max(left.Length, right.Length) : Math.Min(left.Length, right.Length), 1)
            { Left = left; Right = right; Operation = operation; }
        }
        private sealed class Work
        {
            internal Store Source; internal long Position; internal byte[] Buffer, Other, Map;
            internal int Offset, Count, Action; internal char Operation;
            internal static Work Read(Store source, long position, byte[] buffer, int offset, int count)
            { return new Work { Source = source, Position = position, Buffer = buffer, Offset = offset, Count = count }; }
        }

        private static readonly Store EmptyStore = new ArrayStore(new byte[0]);
        public static readonly PhpBytes Empty = new PhpBytes(EmptyStore);
        private static readonly byte[] LowerMap = MakeMap(0), UpperMap = MakeMap(1), NotMap = MakeMap(2);
        private readonly Store store;
        private int cachedHash, hashReady;
        private PhpBytes(Store value) { store = value; }
        public long Length { get { return store.Length; } }
        public long LongLength { get { return store.Length; } }
        public int StorageHeight { get { return store.Height; } }
        public bool Truthy { get { return Length != 0 && !(Length == 1 && GetByte(0) == 48); } }

        private static Store Balance(Store left, Store right)
        {
            if (left.Length == 0) return right; if (right.Length == 0) return left;
            if (left.Height > right.Height + 1)
            {
                Branch l = (Branch)left;
                if (l.Left.Height >= l.Right.Height) return new Branch(l.Left, new Branch(l.Right, right));
                Branch middle = (Branch)l.Right;
                return new Branch(new Branch(l.Left, middle.Left), new Branch(middle.Right, right));
            }
            if (right.Height > left.Height + 1)
            {
                Branch r = (Branch)right;
                if (r.Right.Height >= r.Left.Height) return new Branch(new Branch(left, r.Left), r.Right);
                Branch middle = (Branch)r.Left;
                return new Branch(new Branch(left, middle.Left), new Branch(middle.Right, r.Right));
            }
            return new Branch(left, right);
        }
        private static Store Join(Store left, Store right)
        {
            if (left.Length == 0) return right; if (right.Length == 0) return left;
            if (left.Height > right.Height + 1)
            { Branch l = (Branch)left; return Balance(l.Left, Join(l.Right, right)); }
            if (right.Height > left.Height + 1)
            { Branch r = (Branch)right; return Balance(Join(left, r.Left), r.Right); }
            return new Branch(left, right);
        }
        private static byte[] MakeMap(int operation)
        {
            byte[] map = new byte[256];
            for (int i = 0; i < 256; ++i) map[i] = operation == 0 && i >= 65 && i <= 90 ? (byte)(i + 32) : operation == 1 && i >= 97 && i <= 122 ? (byte)(i - 32) : operation == 2 ? (byte)~i : (byte)i;
            return map;
        }
        private static void FillBuffer(byte[] buffer, int offset, int count, byte value)
        {
            if (count == 0) return; buffer[offset] = value; int filled = 1;
            while (filled < count) { int size = Math.Min(filled, count - filled); Buffer.BlockCopy(buffer, offset, buffer, offset + filled, size); filled += size; }
        }
        private static void CopyPattern(PatternStore pattern, long position, byte[] destination, int offset, int count)
        {
            int phase = (int)(position % pattern.Pattern.Length), seed = Math.Min(count, pattern.Pattern.Length);
            int first = Math.Min(seed, pattern.Pattern.Length - phase);
            Buffer.BlockCopy(pattern.Pattern, phase, destination, offset, first);
            if (seed > first) Buffer.BlockCopy(pattern.Pattern, 0, destination, offset + first, seed - first);
            int filled = seed;
            while (filled < count) { int size = Math.Min(filled, count - filled); Buffer.BlockCopy(destination, offset, destination, offset + filled, size); filled += size; }
        }
        private static void ReadChunk(Store source, long position, byte[] destination, int offset, int count)
        {
            if (count == 0) return;
            Stack<Work> pending = new Stack<Work>(); pending.Push(Work.Read(source, position, destination, offset, count));
            while (pending.Count != 0)
            {
                Work work = pending.Pop();
                if (work.Action == 1)
                { for (int i = 0; i < work.Count; ++i) work.Buffer[work.Offset + i] = work.Map[work.Buffer[work.Offset + i]]; continue; }
                if (work.Action == 2)
                {
                    for (int i = 0; i < work.Count; ++i)
                    {
                        byte a = work.Buffer[work.Offset + i], b = work.Other[i];
                        work.Buffer[work.Offset + i] = work.Operation == '&' ? (byte)(a & b) : work.Operation == '^' ? (byte)(a ^ b) : (byte)(a | b);
                    }
                    continue;
                }
                ArrayStore array = work.Source as ArrayStore;
                if (array != null) { Buffer.BlockCopy(array.Bytes, checked((int)work.Position), work.Buffer, work.Offset, work.Count); continue; }
                FillStore fill = work.Source as FillStore;
                if (fill != null) { FillBuffer(work.Buffer, work.Offset, work.Count, fill.Byte); continue; }
                PatternStore pattern = work.Source as PatternStore;
                if (pattern != null) { CopyPattern(pattern, work.Position, work.Buffer, work.Offset, work.Count); continue; }
                SliceStore slice = work.Source as SliceStore;
                if (slice != null) { pending.Push(Work.Read(slice.Parent, checked(slice.Offset + work.Position), work.Buffer, work.Offset, work.Count)); continue; }
                Branch branch = work.Source as Branch;
                if (branch != null)
                {
                    if (work.Position >= branch.Left.Length) pending.Push(Work.Read(branch.Right, work.Position - branch.Left.Length, work.Buffer, work.Offset, work.Count));
                    else
                    {
                        int leftCount = (int)Math.Min((long)work.Count, branch.Left.Length - work.Position);
                        if (leftCount < work.Count) pending.Push(Work.Read(branch.Right, 0, work.Buffer, work.Offset + leftCount, work.Count - leftCount));
                        pending.Push(Work.Read(branch.Left, work.Position, work.Buffer, work.Offset, leftCount));
                    }
                    continue;
                }
                RepeatStore repeat = work.Source as RepeatStore;
                if (repeat != null)
                {
                    List<Work> pieces = new List<Work>(); int copied = 0; long phase = work.Position % repeat.Unit.Length;
                    while (copied < work.Count)
                    { int amount = (int)Math.Min((long)(work.Count - copied), repeat.Unit.Length - phase); pieces.Add(Work.Read(repeat.Unit, phase, work.Buffer, work.Offset + copied, amount)); copied += amount; phase = 0; }
                    for (int i = pieces.Count - 1; i >= 0; --i) pending.Push(pieces[i]);
                    continue;
                }
                MapStore map = work.Source as MapStore;
                if (map != null)
                {
                    pending.Push(new Work { Action = 1, Buffer = work.Buffer, Offset = work.Offset, Count = work.Count, Map = map.Map });
                    pending.Push(Work.Read(map.Parent, work.Position, work.Buffer, work.Offset, work.Count)); continue;
                }
                BinaryStore binary = work.Source as BinaryStore;
                if (binary != null)
                {
                    Array.Clear(work.Buffer, work.Offset, work.Count); byte[] other = new byte[work.Count];
                    int leftCount = work.Position < binary.Left.Length ? (int)Math.Min((long)work.Count, binary.Left.Length - work.Position) : 0;
                    int rightCount = work.Position < binary.Right.Length ? (int)Math.Min((long)work.Count, binary.Right.Length - work.Position) : 0;
                    pending.Push(new Work { Action = 2, Buffer = work.Buffer, Offset = work.Offset, Count = work.Count, Other = other, Operation = binary.Operation });
                    if (rightCount != 0) pending.Push(Work.Read(binary.Right, work.Position, other, 0, rightCount));
                    if (leftCount != 0) pending.Push(Work.Read(binary.Left, work.Position, work.Buffer, work.Offset, leftCount));
                    continue;
                }
                throw new InvalidOperationException("Unknown immutable byte storage node");
            }
        }
        private static PhpBytes FromOwned(byte[] bytes)
        {
            if (bytes.Length == 0) return Empty;
            Store result = EmptyStore;
            for (int position = 0; position < bytes.Length;)
            {
                int count = Math.Min(ChunkSize, bytes.Length - position);
                byte[] part;
                if (position == 0 && count == bytes.Length) part = bytes;
                else { part = new byte[count]; Buffer.BlockCopy(bytes, position, part, 0, count); }
                result = Join(result, new ArrayStore(part)); position += count;
            }
            return new PhpBytes(result);
        }
        public static PhpBytes FromBytes(byte[] bytes)
        { if (bytes == null) throw new ArgumentNullException("bytes"); return FromOwned((byte[])bytes.Clone()); }
        public static PhpBytes FromBase64(string value) { return FromOwned(Convert.FromBase64String(value)); }
        public static PhpBytes FromUtf8(string value) { return FromOwned(new UTF8Encoding(false, true).GetBytes(value)); }
        public static PhpBytes FromStream(Stream source)
        {
            if (source == null) throw new ArgumentNullException("source"); if (!source.CanRead) throw new ArgumentException("Stream is not readable", "source");
            Store result = EmptyStore;
            while (true)
            {
                byte[] part = new byte[ChunkSize]; int used = 0;
                while (used < part.Length) { int read = source.Read(part, used, part.Length - used); if (read == 0) break; used += read; }
                if (used == 0) break;
                if (used != part.Length) { byte[] shortPart = new byte[used]; Buffer.BlockCopy(part, 0, shortPart, 0, used); part = shortPart; }
                result = Join(result, new ArrayStore(part)); if (used < ChunkSize) break;
            }
            return result.Length == 0 ? Empty : new PhpBytes(result);
        }
        public static PhpBytes Fill(byte value, long length)
        { if (length < 0) throw new ArgumentOutOfRangeException("length"); return length == 0 ? Empty : new PhpBytes(new FillStore(value, length)); }
        public PhpBytes Repeat(long count)
        {
            if (count < 0) throw new ArgumentOutOfRangeException("count"); if (count == 0 || Length == 0) return Empty; if (count == 1) return this;
            long length = checked(Length * count);
            FillStore fill = store as FillStore; if (fill != null) return Fill(fill.Byte, length);
            PatternStore oldPattern = store as PatternStore; if (oldPattern != null) return new PhpBytes(new PatternStore(oldPattern.Pattern, length));
            RepeatStore oldRepeat = store as RepeatStore; if (oldRepeat != null) return new PhpBytes(new RepeatStore(oldRepeat.Unit, length));
            if (Length == 1) return Fill(GetByte(0), length);
            if (Length <= ChunkSize) return new PhpBytes(new PatternStore(ToArray(), length));
            return new PhpBytes(new RepeatStore(store, length));
        }
        public void CopyTo(long sourceOffset, byte[] destination, int destinationOffset, int count)
        {
            if (destination == null) throw new ArgumentNullException("destination");
            if (sourceOffset < 0 || sourceOffset > Length || count < 0 || (long)count > Length - sourceOffset) throw new ArgumentOutOfRangeException("sourceOffset");
            if (destinationOffset < 0 || destinationOffset > destination.Length || count > destination.Length - destinationOffset) throw new ArgumentOutOfRangeException("destinationOffset");
            while (count > 0) { int part = Math.Min(count, ChunkSize); ReadChunk(store, sourceOffset, destination, destinationOffset, part); sourceOffset += part; destinationOffset += part; count -= part; }
        }
        public byte GetByte(long offset)
        { if (offset < 0 || offset >= Length) throw new ArgumentOutOfRangeException("offset"); byte[] b = new byte[1]; ReadChunk(store, offset, b, 0, 1); return b[0]; }
        public byte[] ToArray()
        {
            if (Length > Int32.MaxValue) throw new NotSupportedException("ToArray is a bounded interop API; use CopyTo or WriteTo for long PHP bytes");
            byte[] result = new byte[(int)Length]; CopyTo(0, result, 0, result.Length); return result;
        }
        public string ToBase64() { return Convert.ToBase64String(ToArray()); }
        public void WriteTo(Stream destination) { WriteTo(destination, 0, Length); }
        public void WriteTo(Stream destination, long offset, long count)
        {
            if (destination == null) throw new ArgumentNullException("destination"); if (!destination.CanWrite) throw new ArgumentException("Stream is not writable", "destination");
            if (offset < 0 || offset > Length || count < 0 || count > Length - offset) throw new ArgumentOutOfRangeException("offset");
            byte[] buffer = new byte[ChunkSize];
            while (count > 0) { int part = (int)Math.Min(count, buffer.Length); CopyTo(offset, buffer, 0, part); destination.Write(buffer, 0, part); offset += part; count -= part; }
        }
        public bool TryDecodeUtf8(out string text)
        {
            if (Length > Int32.MaxValue) throw new NotSupportedException("Decoded host text is bounded; preserve long PHP data as bytes");
            try { text = new UTF8Encoding(false, true).GetString(ToArray()); return true; }
            catch (DecoderFallbackException) { text = null; return false; }
        }
        public override string ToString() { throw new InvalidOperationException("PhpBytes requires an explicit raw-byte or strict decoded-text boundary"); }
        public PhpBytes Concat(PhpBytes right)
        { if ((object)right == null) throw new ArgumentNullException("right"); return new PhpBytes(Join(store, right.store)); }
        public PhpBytes Slice(long offset, long? count)
        {
            long start = offset < 0 ? Math.Max(Length + offset, 0) : Math.Min(offset, Length), end = Length;
            if (count.HasValue) end = count.Value < 0 ? Math.Max(start, Length + count.Value) : start + Math.Min(count.Value, Length - start);
            long length = Math.Max(0, end - start); if (length == 0) return Empty; if (start == 0 && length == Length) return this;
            SliceStore old = store as SliceStore; return new PhpBytes(old == null ? new SliceStore(store, start, length) : new SliceStore(old.Parent, checked(old.Offset + start), length));
        }
        public OffsetResult ReadOffset(long offset)
        {
            long position = offset < 0 ? Length + offset : offset;
            if (position < 0 || position >= Length) return new OffsetResult(Empty, "", 2, "Uninitialized string offset " + offset.ToString(CultureInfo.InvariantCulture));
            return new OffsetResult(FromOwned(new byte[] { GetByte(position) }), "", 0, "");
        }
        public OffsetResult WithOffset(long offset, PhpBytes replacement)
        {
            if ((object)replacement == null) throw new ArgumentNullException("replacement");
            long position = offset < 0 ? Length + offset : offset;
            if (position < 0) return new OffsetResult(this, "", 2, "Illegal string offset " + offset.ToString(CultureInfo.InvariantCulture));
            if (replacement.Length == 0) return new OffsetResult(this, "Error", 0, "Cannot assign an empty string to a string offset");
            long required = checked(position + 1); PhpBytes first = FromOwned(new byte[] { replacement.GetByte(0) });
            PhpBytes result = position < Length ? Slice(0, position).Concat(first).Concat(Slice(required, null)) : Concat(Fill(32, position - Length)).Concat(first);
            return new OffsetResult(result, "", replacement.Length > 1 ? 2 : 0, replacement.Length > 1 ? "Only the first byte will be assigned to the string offset" : "");
        }
        public int CompareBinary(PhpBytes right)
        {
            if ((object)right == null) throw new ArgumentNullException("right"); if (Object.ReferenceEquals(store, right.store)) return 0;
            long common = Math.Min(Length, right.Length), position = 0; byte[] a = new byte[ChunkSize], b = new byte[ChunkSize];
            while (position < common)
            {
                int count = (int)Math.Min(common - position, ChunkSize); CopyTo(position, a, 0, count); right.CopyTo(position, b, 0, count);
                for (int i = 0; i < count; ++i) if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
                position += count;
            }
            return Length == right.Length ? 0 : Length < right.Length ? -1 : 1;
        }
        public bool Equals(PhpBytes right)
        { return Object.ReferenceEquals(this, right) || ((object)right != null && Length == right.Length && CompareBinary(right) == 0); }
        public override bool Equals(object other) { return Equals(other as PhpBytes); }
        public override int GetHashCode()
        {
            if (Volatile.Read(ref hashReady) != 0) return cachedHash;
            uint hash = 2166136261; byte[] buffer = new byte[ChunkSize]; long position = 0;
            unchecked { while (position < Length) { int count = (int)Math.Min(Length - position, ChunkSize); CopyTo(position, buffer, 0, count); for (int i = 0; i < count; ++i) hash = (hash ^ buffer[i]) * 16777619; position += count; } }
            cachedHash = (int)hash; Volatile.Write(ref hashReady, 1); return cachedHash;
        }
        private PhpBytes Map(byte[] table)
        {
            if (Length == 0) return this;
            FillStore fill = store as FillStore; if (fill != null) return Fill(table[fill.Byte], Length);
            PatternStore pattern = store as PatternStore;
            if (pattern != null) { byte[] mapped = new byte[pattern.Pattern.Length]; for (int i = 0; i < mapped.Length; ++i) mapped[i] = table[pattern.Pattern[i]]; return new PhpBytes(new PatternStore(mapped, Length)); }
            MapStore old = store as MapStore;
            if (old != null) { byte[] combined = new byte[256]; bool identity = true; for (int i = 0; i < 256; ++i) { combined[i] = table[old.Map[i]]; identity &= combined[i] == i; } return identity ? new PhpBytes(old.Parent) : new PhpBytes(new MapStore(old.Parent, combined)); }
            return new PhpBytes(new MapStore(store, table));
        }
        public PhpBytes LowerAscii() { return Map(LowerMap); }
        public PhpBytes UpperAscii() { return Map(UpperMap); }
        public PhpBytes BitwiseNot() { return Map(NotMap); }
        public PhpBytes Bitwise(PhpBytes right, char operation)
        {
            if ((object)right == null) throw new ArgumentNullException("right"); if (operation != '&' && operation != '^' && operation != '|') throw new ArgumentOutOfRangeException("operation");
            if (Object.ReferenceEquals(store, right.store)) return operation == '^' ? Fill(0, Length) : this;
            long length = operation == '|' ? Math.Max(Length, right.Length) : Math.Min(Length, right.Length);
            if (length == 0) return Empty; if (operation == '|' && Length == 0) return right; if (operation == '|' && right.Length == 0) return this;
            return new PhpBytes(new BinaryStore(store, right.store, operation));
        }
        public bool TryArrayInteger(out long value)
        {
            value = 0; if (Length == 0 || Length > 20) return false; byte[] data = ToArray();
            bool negative = data[0] == 45; int start = negative ? 1 : 0;
            if (start == data.Length) return false; if (data[start] == 48) { if (negative || data.Length != 1) return false; return true; }
            if (data[start] < 49 || data[start] > 57) return false;
            ulong limit = negative ? 9223372036854775808UL : 9223372036854775807UL, magnitude = 0;
            for (int i = start; i < data.Length; ++i) { if (data[i] < 48 || data[i] > 57) return false; uint digit = (uint)(data[i] - 48); if (magnitude > (limit - digit) / 10) return false; magnitude = magnitude * 10 + digit; }
            value = negative ? magnitude == 9223372036854775808UL ? Int64.MinValue : -(long)magnitude : (long)magnitude; return true;
        }
    }
    public sealed class OffsetResult
    {
        public readonly PhpBytes Value; public readonly string ErrorClass, Message; public readonly int WarningLevel;
        internal OffsetResult(PhpBytes value, string errorClass, int warningLevel, string message) { Value = value; ErrorClass = errorClass; WarningLevel = warningLevel; Message = message; }
    }
    public sealed class PhpKey : IEquatable<PhpKey>
    {
        private readonly bool integer; private readonly long number; private readonly PhpBytes bytes;
        private PhpKey(long value) { integer = true; number = value; }
        private PhpKey(PhpBytes value) { if ((object)value == null) throw new ArgumentNullException("value"); integer = false; bytes = value; }
        public bool IsInteger { get { return integer; } }
        public long IntegerValue { get { if (!integer) throw new InvalidOperationException("Key is a PHP byte string"); return number; } }
        public PhpBytes BytesValue { get { if (integer) throw new InvalidOperationException("Key is a PHP integer"); return bytes; } }
        public static PhpKey FromInteger(long value) { return new PhpKey(value); }
        public static long FillIntRange(System.Collections.Specialized.OrderedDictionary items, long start, long end, long step)
        {
            long idx = 0;
            if (start <= end) {
                for (long v = start; v <= end; v += step) {
                    items[new PhpKey(idx)] = v;
                    idx++;
                    if (v > end - step) break;
                }
            } else {
                for (long v = start; v >= end; v -= step) {
                    items[new PhpKey(idx)] = v;
                    idx++;
                    if (v < end + step) break;
                }
            }
            return idx;
        }
        public static bool TryCopyFlatDictionary(System.Collections.Specialized.OrderedDictionary src, System.Collections.Specialized.OrderedDictionary dst)
        {
            foreach (System.Collections.DictionaryEntry de in src) {
                object v = de.Value;
                if (v != null && !(v is long) && !(v is double) && !(v is bool) && !(v is PhpBytes)) {
                    if (v is string) v = PhpBytes.FromUtf8((string)v);
                    else {
                        dst.Clear();
                        return false;
                    }
                }
                dst[de.Key] = v;
            }
            return true;
        }
        public static string ToBase36(long value)
        {
            if (value == 0) return "0";
            const string digits = "0123456789abcdefghijklmnopqrstuvwxyz";
            ulong u = value < 0 ? (ulong)(-(value + 1)) + 1UL : (ulong)value;
            char[] buf = new char[24];
            int idx = buf.Length;
            while (u > 0) {
                buf[--idx] = digits[(int)(u % 36)];
                u /= 36;
            }
            if (value < 0) buf[--idx] = '-';
            return new string(buf, idx, buf.Length - idx);
        }
        public static long BuildUnserializeChunks(System.Collections.Specialized.OrderedDictionary chunks, long start, long endExcl, long chunkSize, int mode)
        {
            long totalAddedBytes = 0;
            if (chunkSize <= 0 || endExcl <= start) return 0;
            long i = start;
            while (i < endExcl) {
                long cIdx = i / chunkSize;
                long nextGroupStart = (cIdx + 1) * chunkSize;
                long groupEnd = nextGroupStart < endExcl ? nextGroupStart : endExcl;
                PhpKey key = new PhpKey(cIdx);
                var sb = new System.Text.StringBuilder((int)System.Math.Min(4096L, (groupEnd - i) * 24));
                long existingLen = 0;
                if (chunks.Contains(key)) {
                    object ex = chunks[key];
                    PhpBytes pb = ex as PhpBytes;
                    if (pb != null) {
                        string s;
                        if (!pb.TryDecodeUtf8(out s)) s = System.Text.Encoding.UTF8.GetString(pb.ToArray());
                        sb.Append(s);
                        existingLen = pb.Length;
                    } else if (ex != null) {
                        string s = ex.ToString();
                        sb.Append(s);
                        existingLen = System.Text.Encoding.UTF8.GetByteCount(s);
                    }
                }
                for (long k = i; k < groupEnd; k++) {
                    string ks = k.ToString(System.Globalization.CultureInfo.InvariantCulture);
                    if (mode == 0) {
                        sb.Append("i:").Append(ks).Append(";i:").Append(ks).Append(';');
                    } else if (mode == 1) {
                        string b = ToBase36(k);
                        sb.Append("i:").Append(ks).Append(";s:").Append(b.Length).Append(":\"").Append(b).Append("\";");
                    } else if (mode == 2) {
                        string b = ToBase36(k);
                        sb.Append("s:").Append(b.Length).Append(":\"").Append(b).Append("\";i:").Append(ks).Append(';');
                    } else if (mode == 3) {
                        string b = ToBase36(k);
                        sb.Append("i:").Append(ks).Append(";S:").Append(b.Length).Append(":\"").Append(b).Append("\";");
                    } else if (mode == 4) {
                        string p = "p" + ks;
                        sb.Append("s:").Append(p.Length).Append(":\"").Append(p).Append("\";i:").Append(ks).Append(';');
                    } else if (mode == 5) {
                        sb.Append("i:").Append(ks).Append(";O:8:\"stdClass\":0:{}");
                    }
                }
                PhpBytes built = PhpBytes.FromUtf8(sb.ToString());
                chunks[key] = built;
                if (built.Length > existingLen) {
                    totalAddedBytes += (built.Length - existingLen);
                }
                i = groupEnd;
            }
            return totalAddedBytes;
        }
        public static long BuildModChunks(System.Collections.Specialized.OrderedDictionary chunks, long start, long endExcl, long chunkSize)
        {
            long totalAddedBytes = 0;
            if (chunkSize <= 0 || endExcl <= start) return 0;
            int cap = (int)System.Math.Min(chunkSize, endExcl - start);
            var builders = new System.Collections.Generic.Dictionary<long, System.Text.StringBuilder>(cap);
            var existingLens = new System.Collections.Generic.Dictionary<long, long>(cap);
            var keyOrder = new System.Collections.Generic.List<long>(cap);
            long approxPerBucket = ((endExcl - start) / chunkSize + 1) * 12;
            int sbCap = (int)System.Math.Min(65536L, System.Math.Max(64L, approxPerBucket));
            for (long i = start; i < endExcl; i++) {
                long idx = i % chunkSize;
                System.Text.StringBuilder sb;
                if (!builders.TryGetValue(idx, out sb)) {
                    sb = new System.Text.StringBuilder(sbCap);
                    PhpKey k = new PhpKey(idx);
                    long exLen = 0;
                    if (chunks.Contains(k)) {
                        object ex = chunks[k];
                        PhpBytes pb = ex as PhpBytes;
                        if (pb != null) {
                            string s;
                            if (!pb.TryDecodeUtf8(out s)) s = System.Text.Encoding.UTF8.GetString(pb.ToArray());
                            sb.Append(s);
                            exLen = pb.Length;
                        } else if (ex != null) {
                            string s = ex.ToString();
                            sb.Append(s);
                            exLen = System.Text.Encoding.UTF8.GetByteCount(s);
                        }
                        if (sb.Length > 0 || ex != null) sb.Append(',');
                    }
                    builders[idx] = sb;
                    existingLens[idx] = exLen;
                    keyOrder.Add(idx);
                } else {
                    sb.Append(',');
                }
                sb.Append("\"k").Append(i.ToString(System.Globalization.CultureInfo.InvariantCulture)).Append("\":0");
            }
            for (int j = 0; j < keyOrder.Count; j++) {
                long idx = keyOrder[j];
                PhpBytes built = PhpBytes.FromUtf8(builders[idx].ToString());
                chunks[new PhpKey(idx)] = built;
                long exLen = existingLens[idx];
                if (built.Length > exLen) {
                    totalAddedBytes += (built.Length - exLen);
                }
            }
            return totalAddedBytes;
        }
        public static long FillInterpAppend(System.Collections.Specialized.OrderedDictionary items, long startIdx, long start, long endExcl, string prefix, string suffix)
        {
            long totalBytes = 0;
            long idx = startIdx;
            string pre = prefix ?? "";
            string suf = suffix ?? "";
            for (long i = start; i < endExcl; i++) {
                string s = pre + i.ToString(System.Globalization.CultureInfo.InvariantCulture) + suf;
                PhpBytes pb = PhpBytes.FromUtf8(s);
                items[new PhpKey(idx)] = pb;
                idx++;
                totalBytes += pb.Length;
            }
            return totalBytes;
        }
        public static long FillObjectIntProps(System.Collections.Generic.Dictionary<string, object> props, long start, long endExcl, object value)
        {
            long count = 0;
            for (long i = start; i < endExcl; i++) {
                props[i.ToString(System.Globalization.CultureInfo.InvariantCulture)] = value;
                count++;
            }
            return count;
        }
        public static long FillArrayIntRange(System.Collections.Specialized.OrderedDictionary items, long start, long count, object val)
        {
            long cur = start;
            for (long i = 0; i < count; i++)
            {
                items[FromInteger(cur)] = val;
                if (i == 0 && start < 0) cur = 0;
                else if (cur < long.MaxValue) cur++;
            }
            return (count > 0 && cur > start) ? cur : (start < long.MaxValue ? start + 1 : long.MaxValue);
        }
        public static PhpKey FromString(PhpBytes value) { long number; return value.TryArrayInteger(out number) ? new PhpKey(number) : new PhpKey(value); }
        public string Protocol { get { return integer ? "i:" + number.ToString(CultureInfo.InvariantCulture) : "s:" + bytes.ToBase64(); } }
        public override string ToString() { throw new InvalidOperationException("Use typed PHP key properties or explicit diagnostic Protocol"); }
        public bool Equals(PhpKey other) { return (object)other != null && integer == other.integer && (integer ? number == other.number : bytes.Equals(other.bytes)); }
        public override bool Equals(object other) { return Equals(other as PhpKey); }
        public override int GetHashCode() { return integer ? number.GetHashCode() ^ 0x15a36 : bytes.GetHashCode() ^ 0x2c6d9; }
    }
    public sealed class ByteEntry
    {
        public readonly PhpKey Key; public readonly PhpBytes Value;
        internal ByteEntry(PhpKey key, PhpBytes value) { Key = key; Value = value; }
    }
    // Byte-valued specialization only. Generic PHP arrays may keep their
    // existing object/refcell values in OrderedDictionary using PhpKey keys.
    public sealed class OrderedByteMap
    {
        private readonly List<ByteEntry> entries = new List<ByteEntry>(); private readonly Dictionary<PhpKey, int> index = new Dictionary<PhpKey, int>();
        public void Set(PhpKey key, PhpBytes value) { int position; if (index.TryGetValue(key, out position)) entries[position] = new ByteEntry(entries[position].Key, value); else { index.Add(key, entries.Count); entries.Add(new ByteEntry(key, value)); } }
        public ByteEntry[] Snapshot() { return entries.ToArray(); }
    }
    public sealed class PhpByteBuilder
    {
        private PhpBytes value = PhpBytes.Empty;
        public long Length { get { return value.Length; } }
        public void Append(PhpBytes bytes) { if ((object)bytes == null) throw new ArgumentNullException("bytes"); value = value.Concat(bytes); }
        public void AppendBytes(byte[] bytes) { Append(PhpBytes.FromBytes(bytes)); }
        public void AppendUtf8(string text) { Append(PhpBytes.FromUtf8(text)); }
        public void AppendAscii(string text) { if (text == null) throw new ArgumentNullException("text"); foreach (char c in text) if (c > 127) throw new ArgumentException("Host text is not ASCII", "text"); Append(PhpBytes.FromUtf8(text)); }
        public PhpBytes ToPhpBytes() { return value; }
        public void Clear() { value = PhpBytes.Empty; }
    }
}

namespace AllPhp.ByteCodecs
{
    using AllPhp.ByteValues;
    // ALL-owned scalar codec. PHP data is never decoded as host text.
    public static class PhpBase64
    {
        public const int ContractVersion = 1;
        private const int ChunkSize = 65536;
        private const string Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

        public static long GetEncodedLength(long length)
        {
            if (length < 0) throw new ArgumentOutOfRangeException("length");
            long groups = length / 3;
            if (length % 3 != 0) ++groups;
            return checked(groups * 4);
        }

        private static void AppendChunk(PhpByteBuilder builder, byte[] bytes, int count)
        {
            if (count == 0) return;
            if (count == bytes.Length) builder.AppendBytes(bytes);
            else
            {
                byte[] tail = new byte[count];
                Buffer.BlockCopy(bytes, 0, tail, 0, count);
                builder.AppendBytes(tail);
            }
        }

        private static void EmitQuartet(byte[] output, ref int count, Action<byte[], int> sink,
            byte first, byte second, byte third, byte fourth)
        {
            if (count > output.Length - 4) { sink(output, count); count = 0; }
            output[count++] = first; output[count++] = second;
            output[count++] = third; output[count++] = fourth;
        }

        private static long EncodeCore(PhpBytes data, Action<byte[], int> sink)
        {
            if ((object)data == null) throw new ArgumentNullException("data");
            if (sink == null) throw new ArgumentNullException("sink");
            long expected = GetEncodedLength(data.Length);
            if (expected == 0) return 0;
            byte[] input = new byte[ChunkSize], output = new byte[ChunkSize];
            long position = 0, written = 0;
            int outputCount = 0, pending = 0;
            uint carry = 0;
            Action<byte[], int> write = delegate(byte[] bytes, int count)
            { sink(bytes, count); written = checked(written + count); };
            while (position < data.Length)
            {
                int count = (int)Math.Min((long)ChunkSize, data.Length - position);
                data.CopyTo(position, input, 0, count);
                for (int index = 0; index < count; ++index)
                {
                    carry = (carry << 8) | input[index]; ++pending;
                    if (pending == 3)
                    {
                        EmitQuartet(output, ref outputCount, write,
                            (byte)Alphabet[(int)((carry >> 18) & 63)],
                            (byte)Alphabet[(int)((carry >> 12) & 63)],
                            (byte)Alphabet[(int)((carry >> 6) & 63)],
                            (byte)Alphabet[(int)(carry & 63)]);
                        carry = 0; pending = 0;
                    }
                }
                position += count;
            }
            if (pending == 1)
            {
                EmitQuartet(output, ref outputCount, write,
                    (byte)Alphabet[(int)(carry >> 2)],
                    (byte)Alphabet[(int)((carry & 3) << 4)], 61, 61);
            }
            else if (pending == 2)
            {
                EmitQuartet(output, ref outputCount, write,
                    (byte)Alphabet[(int)(carry >> 10)],
                    (byte)Alphabet[(int)((carry >> 4) & 63)],
                    (byte)Alphabet[(int)((carry & 15) << 2)], 61);
            }
            if (outputCount != 0) write(output, outputCount);
            if (written != expected) throw new InvalidOperationException("Base64 encoded length invariant failed");
            return written;
        }

        public static PhpBytes Encode(PhpBytes data)
        {
            var builder = new PhpByteBuilder();
            EncodeCore(data, delegate(byte[] bytes, int count) { AppendChunk(builder, bytes, count); });
            return builder.ToPhpBytes();
        }

        // Host component/stream boundary. Write consumes each borrowed buffer
        // synchronously. PHP base64_encode uses Encode and publishes one value.
        public static long EncodeTo(PhpBytes data, Stream destination)
        {
            if (destination == null) throw new ArgumentNullException("destination");
            return EncodeCore(data, delegate(byte[] bytes, int count) { destination.Write(bytes, 0, count); });
        }

        private static int Sextet(byte value)
        {
            if (value >= 65 && value <= 90) return value - 65;
            if (value >= 97 && value <= 122) return value - 97 + 26;
            if (value >= 48 && value <= 57) return value - 48 + 52;
            if (value == 43) return 62;
            if (value == 47) return 63;
            if (value == 9 || value == 10 || value == 13 || value == 32) return -1;
            return -2;
        }

        public static bool TryDecode(PhpBytes data, bool strict, out PhpBytes decoded)
        {
            if ((object)data == null) throw new ArgumentNullException("data");
            decoded = null;
            if (data.Length == 0) { decoded = PhpBytes.Empty; return true; }
            var builder = new PhpByteBuilder();
            byte[] input = new byte[ChunkSize], output = new byte[ChunkSize];
            long position = 0;
            int padding = 0, phase = 0, carryBits = 0, outputCount = 0;
            uint carry = 0;
            while (position < data.Length)
            {
                int count = (int)Math.Min((long)ChunkSize, data.Length - position);
                data.CopyTo(position, input, 0, count);
                for (int index = 0; index < count; ++index)
                {
                    byte raw = input[index];
                    if (raw == 61)
                    {
                        // Only zero/one/two/excess is observable in the validity
                        // rule. Saturation preserves it without a wide counter.
                        if (padding < 3) ++padding;
                        continue;
                    }
                    int value = Sextet(raw);
                    if (value < 0)
                    {
                        if (!strict || value == -1) continue;
                        builder.Clear(); return false;
                    }
                    if (strict && padding != 0) { builder.Clear(); return false; }
                    carry = (carry << 6) | (uint)value; carryBits += 6;
                    phase = (phase + 1) & 3;
                    if (carryBits >= 8)
                    {
                        carryBits -= 8;
                        if (outputCount == output.Length)
                        { AppendChunk(builder, output, outputCount); outputCount = 0; }
                        output[outputCount++] = (byte)((carry >> carryBits) & 255);
                        carry &= carryBits == 0 ? 0u : (1u << carryBits) - 1;
                    }
                }
                position += count;
            }
            if (strict && (phase == 1 || (padding != 0 && (padding > 2 || ((phase + padding) & 3) != 0))))
            { builder.Clear(); return false; }
            // The remaining low bits are intentionally discarded, including
            // nonzero pad bits. No extra canonical-bit restriction is added.
            AppendChunk(builder, output, outputCount);
            decoded = builder.ToPhpBytes(); return true;
        }
    }
}

namespace AllPhp.NativeEngine
{
    using System;
    using System.IO;
    using System.Runtime.InteropServices;
    using System.Text;

    public static class RustBridge
    {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr LoadLibraryW(string lpFileName);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_engine_version();

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_stdlib_md5(byte[] input, int inputLen, int rawOutput, byte[] outBuf);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_stdlib_sha1(byte[] input, int inputLen, int rawOutput, byte[] outBuf);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_stdlib_sha256(byte[] input, int inputLen, int rawOutput, byte[] outBuf);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern long all_stdlib_crc32(byte[] input, int inputLen);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern long all_stdlib_levenshtein(byte[] s1, int s1Len, byte[] s2, int s2Len);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_polyglot_set_json(byte[] nameUtf8, byte[] jsonUtf8);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_polyglot_get_json(byte[] nameUtf8, byte[] outBuf, int bufCap);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern void all_polyglot_clear();

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_php_vm_exec(
            byte[] codeUtf8, int codeLen,
            byte[] pathUtf8, int pathLen,
            byte[] outBuf, int outCap,
            out int outExitCode,
            out ulong outOverflowId,
            out int outOverflowLen);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_php_vm_take_overflow(ulong overflowId, byte[] outBuf, int outCap);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_php_vm_exec_ex(
            byte[] codeBytes, int codeLen,
            byte[] pathUtf8, int pathLen,
            byte[] iniUtf8, int iniLen,
            out int outExitCode,
            out ulong outStdoutId, out int outStdoutLen,
            out ulong outStderrId, out int outStderrLen);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_uri_parse_rfc3986(
            byte[] uriBytes, int uriLen,
            byte[] baseBytes, int baseLen,
            out ulong outId, out int outLen);

        [DllImport("all_engine.dll", CallingConvention = CallingConvention.Cdecl)]
        private static extern int all_uri_parse_whatwg(
            byte[] uriBytes, int uriLen,
            byte[] baseBytes, int baseLen,
            out ulong outId, out int outLen);

        private static bool _loaded = false;
        private static readonly object _lock = new object();

        public static bool EnsureLoaded(string hintDirectory)
        {
            if (_loaded) return true;
            lock (_lock)
            {
                if (_loaded) return true;
                string[] candidates = new string[]
                {
                    string.IsNullOrEmpty(hintDirectory) ? null : Path.Combine(hintDirectory, "all_engine.dll"),
                    string.IsNullOrEmpty(hintDirectory) ? null : Path.Combine(hintDirectory, "..", "all_engine.dll"),
                    @"D:\ALL\all_engine.dll",
                    @"D:\ALL\package\all_engine.dll",
                    @"C:\Users\rinpa\ALL\all_engine.dll"
                };
                foreach (string c in candidates)
                {
                    if (!string.IsNullOrEmpty(c) && File.Exists(c))
                    {
                        IntPtr handle = LoadLibraryW(Path.GetFullPath(c));
                        if (handle != IntPtr.Zero)
                        {
                            _loaded = true;
                            return true;
                        }
                    }
                }
                return false;
            }
        }

        public static byte[] Md5(byte[] input, bool raw, string hintDir)
        {
            if (input == null) input = new byte[0];
            if (EnsureLoaded(hintDir))
            {
                byte[] buf = new byte[raw ? 16 : 32];
                int len = all_stdlib_md5(input, input.Length, raw ? 1 : 0, buf);
                if (len == buf.Length) return buf;
            }
            using (var md5 = System.Security.Cryptography.MD5.Create())
            {
                byte[] hash = md5.ComputeHash(input);
                if (raw) return hash;
                return Encoding.ASCII.GetBytes(BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant());
            }
        }

        public static byte[] Sha1(byte[] input, bool raw, string hintDir)
        {
            if (input == null) input = new byte[0];
            if (EnsureLoaded(hintDir))
            {
                byte[] buf = new byte[raw ? 20 : 40];
                int len = all_stdlib_sha1(input, input.Length, raw ? 1 : 0, buf);
                if (len == buf.Length) return buf;
            }
            using (var sha1 = System.Security.Cryptography.SHA1.Create())
            {
                byte[] hash = sha1.ComputeHash(input);
                if (raw) return hash;
                return Encoding.ASCII.GetBytes(BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant());
            }
        }

        public static byte[] Sha256(byte[] input, bool raw, string hintDir)
        {
            if (input == null) input = new byte[0];
            if (EnsureLoaded(hintDir))
            {
                byte[] buf = new byte[raw ? 32 : 64];
                int len = all_stdlib_sha256(input, input.Length, raw ? 1 : 0, buf);
                if (len == buf.Length) return buf;
            }
            using (var sha256 = System.Security.Cryptography.SHA256.Create())
            {
                byte[] hash = sha256.ComputeHash(input);
                if (raw) return hash;
                return Encoding.ASCII.GetBytes(BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant());
            }
        }

        public static long Crc32(byte[] input, string hintDir)
        {
            if (input == null) input = new byte[0];
            if (EnsureLoaded(hintDir))
            {
                return all_stdlib_crc32(input, input.Length);
            }
            uint crc = 0xFFFFFFFFu;
            for (int i = 0; i < input.Length; i++)
            {
                crc ^= input[i];
                for (int j = 0; j < 8; j++)
                {
                    crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320u : (crc >> 1);
                }
            }
            return (long)(~crc);
        }

        public static long Levenshtein(byte[] s1, byte[] s2, string hintDir)
        {
            if (s1 == null) s1 = new byte[0];
            if (s2 == null) s2 = new byte[0];
            if (EnsureLoaded(hintDir))
            {
                return all_stdlib_levenshtein(s1, s1.Length, s2, s2.Length);
            }
            int m = s1.Length, n = s2.Length;
            if (m == 0) return n;
            if (n == 0) return m;
            int[] prev = new int[n + 1];
            int[] curr = new int[n + 1];
            for (int j = 0; j <= n; j++) prev[j] = j;
            for (int i = 1; i <= m; i++)
            {
                curr[0] = i;
                for (int j = 1; j <= n; j++)
                {
                    int cost = s1[i - 1] == s2[j - 1] ? 0 : 1;
                    curr[j] = Math.Min(Math.Min(prev[j] + 1, curr[j - 1] + 1), prev[j - 1] + cost);
                }
                int[] tmp = prev; prev = curr; curr = tmp;
            }
            return prev[n];
        }

        public static void PolyglotSet(string name, string json, string hintDir)
        {
            if (!EnsureLoaded(hintDir) || string.IsNullOrEmpty(name) || json == null) return;
            byte[] nBytes = Encoding.UTF8.GetBytes(name + "\0");
            byte[] jBytes = Encoding.UTF8.GetBytes(json + "\0");
            all_polyglot_set_json(nBytes, jBytes);
        }

        public static string TryExecutePhpNative(string code, string path, string hintDir, out int exitCode)
        {
            exitCode = 0;
            if (!EnsureLoaded(hintDir) || code == null) return null;
            byte[] codeBytes = Encoding.UTF8.GetBytes(code);
            string effPath = string.IsNullOrEmpty(path) ? "-" : path;
            byte[] pathBytes = Encoding.UTF8.GetBytes(effPath);
            const int cap = 1048576;
            byte[] buf = new byte[cap];
            int ec = 0;
            ulong overflowId = 0;
            int overflowLen = 0;
            int written = all_php_vm_exec(codeBytes, codeBytes.Length, pathBytes, pathBytes.Length, buf, cap, out ec, out overflowId, out overflowLen);
            if (written == -3 && overflowId != 0 && overflowLen > 0)
            {
                byte[] bigBuf = new byte[overflowLen];
                int taken = all_php_vm_take_overflow(overflowId, bigBuf, overflowLen);
                if (taken < 0) return null;
                exitCode = ec;
                return Encoding.UTF8.GetString(bigBuf, 0, taken);
            }
            if (written < 0) return null;
            exitCode = ec;
            return Encoding.UTF8.GetString(buf, 0, written);
        }

        public static bool TryExecutePhpBytecodeEx(
            string code, string path, string iniText, string hintDir,
            out byte[] stdoutBytes, out byte[] stderrBytes, out int exitCode)
        {
            stdoutBytes = null;
            stderrBytes = null;
            exitCode = 0;
            if (!EnsureLoaded(hintDir) || code == null) return false;
            byte[] codeBytes = Encoding.UTF8.GetBytes(code);
            byte[] pathBytes = Encoding.UTF8.GetBytes(string.IsNullOrEmpty(path) ? "-" : path);
            byte[] iniBytes = string.IsNullOrEmpty(iniText) ? new byte[0] : Encoding.UTF8.GetBytes(iniText);
            int ec = 0;
            ulong outId = 0, errId = 0;
            int outLen = 0, errLen = 0;
            int status = all_php_vm_exec_ex(
                codeBytes, codeBytes.Length,
                pathBytes, pathBytes.Length,
                iniBytes, iniBytes.Length,
                out ec, out outId, out outLen, out errId, out errLen);
            if (status != 0) return false;
            exitCode = ec;
            stdoutBytes = new byte[outLen];
            if (outLen > 0 && outId != 0)
            {
                if (all_php_vm_take_overflow(outId, stdoutBytes, outLen) != outLen) return false;
            }
            stderrBytes = new byte[errLen];
            if (errLen > 0 && errId != 0)
            {
                if (all_php_vm_take_overflow(errId, stderrBytes, errLen) != errLen) return false;
            }
            return true;
        }

        public static string ParseUriNative(bool whatwg, byte[] uriBytes, byte[] baseBytes, string hintDir)
        {
            if (!EnsureLoaded(hintDir) || uriBytes == null) return null;
            int bLen = baseBytes == null ? -1 : baseBytes.Length;
            ulong outId = 0;
            int outLen = 0;
            int rc = whatwg
                ? all_uri_parse_whatwg(uriBytes, uriBytes.Length, baseBytes, bLen, out outId, out outLen)
                : all_uri_parse_rfc3986(uriBytes, uriBytes.Length, baseBytes, bLen, out outId, out outLen);
            if (rc != 0 || outId == 0 || outLen <= 0) return null;
            byte[] buf = new byte[outLen];
            if (all_php_vm_take_overflow(outId, buf, outLen) != outLen) return null;
            return Encoding.UTF8.GetString(buf, 0, outLen);
        }
    }
}

'@
        }
        if (-not ('AllPhp.FiberRuntime.FiberChannelV2' -as [type])) {
            Import-AllPhpCachedTypeBlock 'fiber' @'
using System;
using System.Threading;
namespace AllPhp.FiberRuntime
{
    public sealed class FiberChannelV2 : IDisposable
    {
        private readonly ManualResetEventSlim toFiber = new ManualResetEventSlim(false);
        private readonly ManualResetEventSlim toCaller = new ManualResetEventSlim(false);
        public string Action;
        public object Value;
        public object Thrown;
        public object RawError;
        public bool Disposed;
        public void SignalFiber() { toFiber.Set(); }
        public void WaitForFiber() { toCaller.Wait(); toCaller.Reset(); }
        public bool WaitForFiberTimeout(int milliseconds)
        {
            if (toCaller.Wait(milliseconds)) { toCaller.Reset(); return true; }
            return false;
        }
        public void WaitForCaller() { toFiber.Wait(); toFiber.Reset(); }
        public void SignalCaller() { toCaller.Set(); }
        public void Dispose()
        {
            if (Disposed) return;
            Disposed = true;
            try { toFiber.Dispose(); } catch { }
            try { toCaller.Dispose(); } catch { }
        }
    }
}
'@
        }
        if (-not ('AllPhp.ProcessIo.ProcessPipeHelper' -as [type])) {
            Import-AllPhpCachedTypeBlock 'procio' @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Threading;
namespace AllPhp.ProcessIo
{
    public sealed class ProcessPipeBuffer
    {
        private readonly object _sync = new object();
        private readonly List<byte> _buf = new List<byte>();
        private int _pos = 0;
        private bool _eof = false;
        private bool _closed = false;

        public void Write(byte[] data, int count)
        {
            if (data == null || count <= 0) return;
            lock (_sync)
            {
                if (_closed) return;
                for (int i = 0; i < count; i++) _buf.Add(data[i]);
                Monitor.PulseAll(_sync);
            }
        }

        public void MarkEof()
        {
            lock (_sync)
            {
                _eof = true;
                Monitor.PulseAll(_sync);
            }
        }

        public void Close()
        {
            lock (_sync)
            {
                _closed = true;
                _eof = true;
                Monitor.PulseAll(_sync);
            }
        }

        public bool IsEof()
        {
            lock (_sync)
            {
                return (_eof || _closed) && (_pos >= _buf.Count);
            }
        }

        private void CompactIfNeeded()
        {
            if (_pos > 4096)
            {
                _buf.RemoveRange(0, _pos);
                _pos = 0;
            }
        }

        public byte[] ReadLine(int maxBytes, bool blocking)
        {
            lock (_sync)
            {
                while (true)
                {
                    if (_closed) return null;
                    int avail = _buf.Count - _pos;
                    if (avail > 0)
                    {
                        int limit = (maxBytes > 0 && maxBytes < avail) ? maxBytes : avail;
                        int take = 0;
                        bool foundNl = false;
                        while (take < limit)
                        {
                            byte b = _buf[_pos + take];
                            take++;
                            if (b == 10) { foundNl = true; break; }
                        }
                        if (foundNl || (maxBytes > 0 && take >= maxBytes) || _eof || !blocking)
                        {
                            byte[] res = new byte[take];
                            _buf.CopyTo(_pos, res, 0, take);
                            _pos += take;
                            CompactIfNeeded();
                            return res;
                        }
                    }
                    else
                    {
                        if (_eof) return null;
                        if (!blocking) return null;
                    }
                    Monitor.Wait(_sync, 50);
                }
            }
        }

        public byte[] ReadBytes(int maxBytes, bool blocking)
        {
            lock (_sync)
            {
                while (true)
                {
                    if (_closed) return null;
                    int avail = _buf.Count - _pos;
                    if (avail > 0)
                    {
                        int take = (maxBytes > 0 && maxBytes < avail) ? maxBytes : avail;
                        byte[] res = new byte[take];
                        _buf.CopyTo(_pos, res, 0, take);
                        _pos += take;
                        CompactIfNeeded();
                        return res;
                    }
                    if (_eof) return new byte[0];
                    if (!blocking) return new byte[0];
                    Monitor.Wait(_sync, 50);
                }
            }
        }
    }

    public static class ProcessPipeHelper
    {
        public static Process StartWithFileLog(string fileName, string arguments, string workDir, string logPath)
        {
            ProcessPipeBuffer b1, b2;
            return StartWithPipes(fileName, arguments, workDir, logPath, false, false, out b1, out b2);
        }

        public static Process StartWithPipes(
            string fileName,
            string arguments,
            string workDir,
            string logPath,
            bool captureStdout,
            bool captureStderr,
            out ProcessPipeBuffer stdoutBuf,
            out ProcessPipeBuffer stderrBuf)
        {
            stdoutBuf = captureStdout ? new ProcessPipeBuffer() : null;
            stderrBuf = captureStderr ? new ProcessPipeBuffer() : null;
            var psi = new ProcessStartInfo();
            psi.FileName = fileName;
            psi.Arguments = arguments;
            psi.UseShellExecute = false;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.CreateNoWindow = true;
            if (!string.IsNullOrEmpty(workDir) && Directory.Exists(workDir))
                psi.WorkingDirectory = workDir;
            var proc = Process.Start(psi);
            if (proc == null) return null;
            var sync = new object();
            var outRef = stdoutBuf;
            var errRef = stderrBuf;
            Action<Stream, ProcessPipeBuffer> pump = (src, targetBuf) => {
                var buf = new byte[4096];
                try {
                    int n;
                    while ((n = src.Read(buf, 0, buf.Length)) > 0) {
                        if (targetBuf != null) targetBuf.Write(buf, n);
                        if (!string.IsNullOrEmpty(logPath)) {
                            lock (sync) {
                                using (var fs = new FileStream(logPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) {
                                    fs.Write(buf, 0, n);
                                    fs.Flush();
                                }
                            }
                        }
                    }
                } catch { }
                finally {
                    if (targetBuf != null) targetBuf.MarkEof();
                }
            };
            var t1 = new Thread(() => pump(proc.StandardOutput.BaseStream, outRef)) { IsBackground = true };
            var t2 = new Thread(() => pump(proc.StandardError.BaseStream, errRef)) { IsBackground = true };
            t1.Start();
            t2.Start();
            return proc;
        }

        public static void KillProcessTree(Process proc)
        {
            if (proc == null) return;
            try {
                if (!proc.HasExited && Path.DirectorySeparatorChar == '\\') {
                    var tk = new ProcessStartInfo("taskkill", "/T /F /PID " + proc.Id);
                    tk.UseShellExecute = false;
                    tk.CreateNoWindow = true;
                    tk.RedirectStandardOutput = true;
                    tk.RedirectStandardError = true;
                    var tp = Process.Start(tk);
                    if (tp != null) tp.WaitForExit(1500);
                }
            } catch { }
            try { if (!proc.HasExited) proc.Kill(); } catch { }
        }
    }
}
'@
        }
        if (-not ('AllPhp.JsonRuntime.JsonCodec' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace AllPhp.JsonRuntime
{
    public sealed class JsonNode
    {
        public int Kind; // 0=Null, 1=Bool, 2=Int, 3=Float, 4=String, 5=Array, 6=Object
        public bool BoolVal;
        public long IntVal;
        public double FloatVal;
        public byte[] BytesVal;
        public List<JsonNode> ArrayItems;
        public List<KeyValuePair<byte[], JsonNode>> ObjectItems;
    }

    public sealed class JsonParseResult
    {
        public int ErrorCode;
        public string ErrorMessage;
        public JsonNode Root;
    }

    public sealed class JsonStringEncodeResult
    {
        public int ErrorCode;
        public string ErrorMessage;
        public byte[] Bytes;
    }

    public static class JsonCodec
    {
        private const long FLAG_HEX_TAG = 1L;
        private const long FLAG_HEX_AMP = 2L;
        private const long FLAG_HEX_APOS = 4L;
        private const long FLAG_HEX_QUOT = 8L;
        private const long FLAG_UNESCAPED_SLASHES = 64L;
        private const long FLAG_UNESCAPED_UNICODE = 256L;
        private const long FLAG_UNESCAPED_LINE_TERMINATORS = 2048L;
        private const long FLAG_BIGINT_AS_STRING = 2L;
        private const long FLAG_INVALID_UTF8_IGNORE = 1048576L;
        private const long FLAG_INVALID_UTF8_SUBSTITUTE = 2097152L;

        private sealed class Frame
        {
            public bool IsObject;
            public int State; // 0: expect first elem/key or close, 1: expect comma or close, 2: expect elem/key after comma
            public JsonNode Node;
            public byte[] PendingKey;
        }

        private static bool IsUtf8Cont(byte b)
        {
            return b >= 0x80 && b <= 0xBF;
        }

        private static int ValidUtf8CharLenRaw(byte[] src, int i, int len, out int badSubpartLen)
        {
            byte b0 = src[i];
            if (b0 < 0x80)
            {
                badSubpartLen = 0;
                return 1;
            }
            if (b0 >= 0xC2 && b0 <= 0xDF)
            {
                if (i + 1 < len && IsUtf8Cont(src[i + 1]))
                {
                    badSubpartLen = 0;
                    return 2;
                }
                badSubpartLen = 1;
                return 0;
            }
            if (b0 >= 0xE0 && b0 <= 0xEF)
            {
                if (i + 1 < len)
                {
                    byte b1 = src[i + 1];
                    bool b1Ok = (b0 == 0xE0) ? (b1 >= 0xA0 && b1 <= 0xBF)
                              : (b0 == 0xED) ? (b1 >= 0x80 && b1 <= 0x9F)
                              : (b1 >= 0x80 && b1 <= 0xBF);
                    if (b1Ok)
                    {
                        if (i + 2 < len && IsUtf8Cont(src[i + 2]))
                        {
                            badSubpartLen = 0;
                            return 3;
                        }
                        badSubpartLen = 2;
                        return 0;
                    }
                }
                badSubpartLen = 1;
                return 0;
            }
            if (b0 >= 0xF0 && b0 <= 0xF4)
            {
                if (i + 1 < len)
                {
                    byte b1 = src[i + 1];
                    bool b1Ok = (b0 == 0xF0) ? (b1 >= 0x90 && b1 <= 0xBF)
                              : (b0 == 0xF4) ? (b1 >= 0x80 && b1 <= 0x8F)
                              : (b1 >= 0x80 && b1 <= 0xBF);
                    if (b1Ok)
                    {
                        if (i + 2 < len && IsUtf8Cont(src[i + 2]))
                        {
                            if (i + 3 < len && IsUtf8Cont(src[i + 3]))
                            {
                                badSubpartLen = 0;
                                return 4;
                            }
                            badSubpartLen = 3;
                            return 0;
                        }
                        badSubpartLen = 2;
                        return 0;
                    }
                }
                badSubpartLen = 1;
                return 0;
            }
            badSubpartLen = 1;
            return 0;
        }

        private static int ValidUtf8CharLen(byte[] src, int i, int len, bool mergeBadCont, out int badSubpartLen)
        {
            int vLen = ValidUtf8CharLenRaw(src, i, len, out badSubpartLen);
            if (vLen > 0) return vLen;
            if (mergeBadCont)
            {
                while (i + badSubpartLen < len && IsUtf8Cont(src[i + badSubpartLen])) badSubpartLen++;
            }
            return 0;
        }

        private static byte[] SanitizeUtf8(byte[] src, long flags, bool mergeBadCont, out int errCode, out string errMsg)
        {
            if (src == null || src.Length == 0)
            {
                errCode = 0;
                errMsg = "No error";
                return src ?? new byte[0];
            }
            int len = src.Length;
            int i = 0;
            bool hasBad = false;
            while (i < len)
            {
                int badLen;
                int vLen = ValidUtf8CharLen(src, i, len, mergeBadCont, out badLen);
                if (vLen > 0)
                {
                    i += vLen;
                }
                else
                {
                    hasBad = true;
                    break;
                }
            }
            if (!hasBad)
            {
                errCode = 0;
                errMsg = "No error";
                return src;
            }
            bool ignore = (flags & FLAG_INVALID_UTF8_IGNORE) != 0;
            bool substitute = (flags & FLAG_INVALID_UTF8_SUBSTITUTE) != 0;
            if (!ignore && !substitute)
            {
                errCode = 5;
                errMsg = "Malformed UTF-8 characters, possibly incorrectly encoded";
                return null;
            }
            MemoryStream ms = new MemoryStream(len);
            if (i > 0) ms.Write(src, 0, i);
            while (i < len)
            {
                int badLen;
                int vLen = ValidUtf8CharLen(src, i, len, mergeBadCont, out badLen);
                if (vLen > 0)
                {
                    ms.Write(src, i, vLen);
                    i += vLen;
                }
                else
                {
                    if (!ignore && substitute)
                    {
                        ms.WriteByte(0xEF);
                        ms.WriteByte(0xBF);
                        ms.WriteByte(0xBD);
                    }
                    i += badLen;
                }
            }
            errCode = 0;
            errMsg = "No error";
            return ms.ToArray();
        }

        private static void WriteUtf8CodePoint(MemoryStream ms, int cp)
        {
            if (cp <= 0x7F)
            {
                ms.WriteByte((byte)cp);
            }
            else if (cp <= 0x7FF)
            {
                ms.WriteByte((byte)(0xC0 | (cp >> 6)));
                ms.WriteByte((byte)(0x80 | (cp & 0x3F)));
            }
            else if (cp <= 0xFFFF)
            {
                ms.WriteByte((byte)(0xE0 | (cp >> 12)));
                ms.WriteByte((byte)(0x80 | ((cp >> 6) & 0x3F)));
                ms.WriteByte((byte)(0x80 | (cp & 0x3F)));
            }
            else
            {
                ms.WriteByte((byte)(0xF0 | (cp >> 18)));
                ms.WriteByte((byte)(0x80 | ((cp >> 12) & 0x3F)));
                ms.WriteByte((byte)(0x80 | ((cp >> 6) & 0x3F)));
                ms.WriteByte((byte)(0x80 | (cp & 0x3F)));
            }
        }

        private static void WriteHexEscape(MemoryStream ms, int val, bool upper)
        {
            const string hexLower = "0123456789abcdef";
            const string hexUpper = "0123456789ABCDEF";
            string h = upper ? hexUpper : hexLower;
            ms.WriteByte((byte)'\\');
            ms.WriteByte((byte)'u');
            ms.WriteByte((byte)h[(val >> 12) & 0xF]);
            ms.WriteByte((byte)h[(val >> 8) & 0xF]);
            ms.WriteByte((byte)h[(val >> 4) & 0xF]);
            ms.WriteByte((byte)h[val & 0xF]);
        }

        public static JsonStringEncodeResult EncodeString(byte[] rawBytes, long flags)
        {
            int errCode;
            string errMsg;
            byte[] src = SanitizeUtf8(rawBytes, flags, true, out errCode, out errMsg);
            if (errCode != 0)
            {
                return new JsonStringEncodeResult { ErrorCode = errCode, ErrorMessage = errMsg, Bytes = null };
            }
            bool hexTag = (flags & FLAG_HEX_TAG) != 0;
            bool hexAmp = (flags & FLAG_HEX_AMP) != 0;
            bool hexApos = (flags & FLAG_HEX_APOS) != 0;
            bool hexQuot = (flags & FLAG_HEX_QUOT) != 0;
            bool unescapedSlashes = (flags & FLAG_UNESCAPED_SLASHES) != 0;
            bool unescapedUnicode = (flags & FLAG_UNESCAPED_UNICODE) != 0;
            bool unescapedLineTerms = (flags & FLAG_UNESCAPED_LINE_TERMINATORS) != 0;

            MemoryStream ms = new MemoryStream(src.Length + 8);
            ms.WriteByte((byte)'"');
            int i = 0;
            int len = src.Length;
            while (i < len)
            {
                byte b = src[i];
                if (b < 0x80)
                {
                    i++;
                    switch (b)
                    {
                        case (byte)'"':
                            if (hexQuot) WriteHexEscape(ms, 0x0022, true);
                            else { ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'"'); }
                            break;
                        case (byte)'\\':
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'\\');
                            break;
                        case (byte)'/':
                            if (unescapedSlashes) ms.WriteByte((byte)'/');
                            else { ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'/'); }
                            break;
                        case 0x08:
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'b');
                            break;
                        case 0x0C:
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'f');
                            break;
                        case 0x0A:
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'n');
                            break;
                        case 0x0D:
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'r');
                            break;
                        case 0x09:
                            ms.WriteByte((byte)'\\'); ms.WriteByte((byte)'t');
                            break;
                        case (byte)'<':
                            if (hexTag) WriteHexEscape(ms, 0x003C, true);
                            else ms.WriteByte(b);
                            break;
                        case (byte)'>':
                            if (hexTag) WriteHexEscape(ms, 0x003E, true);
                            else ms.WriteByte(b);
                            break;
                        case (byte)'&':
                            if (hexAmp) WriteHexEscape(ms, 0x0026, true);
                            else ms.WriteByte(b);
                            break;
                        case (byte)'\'':
                            if (hexApos) WriteHexEscape(ms, 0x0027, true);
                            else ms.WriteByte(b);
                            break;
                        default:
                            if (b < 0x20)
                            {
                                WriteHexEscape(ms, (int)b, false);
                            }
                            else
                            {
                                ms.WriteByte(b);
                            }
                            break;
                    }
                }
                else
                {
                    int cp;
                    int cLen;
                    if (b >= 0xC2 && b <= 0xDF)
                    {
                        cp = ((b & 0x1F) << 6) | (src[i + 1] & 0x3F);
                        cLen = 2;
                    }
                    else if (b >= 0xE0 && b <= 0xEF)
                    {
                        cp = ((b & 0x0F) << 12) | ((src[i + 1] & 0x3F) << 6) | (src[i + 2] & 0x3F);
                        cLen = 3;
                    }
                    else
                    {
                        cp = ((b & 0x07) << 18) | ((src[i + 1] & 0x3F) << 12) | ((src[i + 2] & 0x3F) << 6) | (src[i + 3] & 0x3F);
                        cLen = 4;
                    }
                    if (unescapedUnicode)
                    {
                        if (!unescapedLineTerms && (cp == 0x2028 || cp == 0x2029))
                        {
                            WriteHexEscape(ms, cp, false);
                        }
                        else
                        {
                            ms.Write(src, i, cLen);
                        }
                    }
                    else
                    {
                        if (cp <= 0xFFFF)
                        {
                            WriteHexEscape(ms, cp, false);
                        }
                        else
                        {
                            int u = cp - 0x10000;
                            int hi = 0xD800 | ((u >> 10) & 0x3FF);
                            int lo = 0xDC00 | (u & 0x3FF);
                            WriteHexEscape(ms, hi, false);
                            WriteHexEscape(ms, lo, false);
                        }
                    }
                    i += cLen;
                }
            }
            ms.WriteByte((byte)'"');
            return new JsonStringEncodeResult { ErrorCode = 0, ErrorMessage = "No error", Bytes = ms.ToArray() };
        }

        private static bool IsJsonWs(byte b)
        {
            return b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D;
        }

        private static int ParseHex4(byte[] buf, int pos, int len)
        {
            if (pos + 4 > len) return -1;
            int val = 0;
            for (int k = 0; k < 4; k++)
            {
                byte c = buf[pos + k];
                int d;
                if (c >= (byte)'0' && c <= (byte)'9') d = c - (byte)'0';
                else if (c >= (byte)'a' && c <= (byte)'f') d = c - (byte)'a' + 10;
                else if (c >= (byte)'A' && c <= (byte)'F') d = c - (byte)'A' + 10;
                else return -1;
                val = (val << 4) | d;
            }
            return val;
        }

        private static bool ParseStringToken(byte[] buf, int len, ref int pos, long flags, bool validateOnly, out byte[] outBytes, out int errCode, out string errMsg)
        {
            pos++;
            int start = pos;
            bool hasEscape = false;
            int scan = pos;
            while (scan < len)
            {
                byte b = buf[scan];
                if (b == (byte)'"')
                {
                    break;
                }
                if (b < 0x20)
                {
                    errCode = 3;
                    errMsg = "Control character error, possibly incorrectly encoded";
                    outBytes = null;
                    return false;
                }
                if (b == (byte)'\\')
                {
                    hasEscape = true;
                    break;
                }
                scan++;
            }
            if (!hasEscape)
            {
                if (scan >= len)
                {
                    errCode = 4;
                    errMsg = "Syntax error";
                    outBytes = null;
                    return false;
                }
                if (validateOnly)
                {
                    outBytes = null;
                }
                else
                {
                    int slen = scan - start;
                    outBytes = new byte[slen];
                    if (slen > 0) Buffer.BlockCopy(buf, start, outBytes, 0, slen);
                }
                pos = scan + 1;
                errCode = 0;
                errMsg = "No error";
                return true;
            }

            bool ignoreUtf8 = (flags & FLAG_INVALID_UTF8_IGNORE) != 0;
            bool subUtf8 = (flags & FLAG_INVALID_UTF8_SUBSTITUTE) != 0;
            MemoryStream ms = validateOnly ? null : new MemoryStream(16);
            if (!validateOnly && scan > start) ms.Write(buf, start, scan - start);
            pos = scan;
            while (pos < len)
            {
                byte b = buf[pos];
                if (b == (byte)'"')
                {
                    pos++;
                    outBytes = validateOnly ? null : ms.ToArray();
                    errCode = 0;
                    errMsg = "No error";
                    return true;
                }
                if (b < 0x20)
                {
                    errCode = 3;
                    errMsg = "Control character error, possibly incorrectly encoded";
                    outBytes = null;
                    return false;
                }
                if (b != (byte)'\\')
                {
                    if (!validateOnly) ms.WriteByte(b);
                    pos++;
                    continue;
                }
                pos++;
                if (pos >= len)
                {
                    errCode = 4;
                    errMsg = "Syntax error";
                    outBytes = null;
                    return false;
                }
                byte esc = buf[pos++];
                switch (esc)
                {
                    case (byte)'"': if (!validateOnly) ms.WriteByte((byte)'"'); break;
                    case (byte)'\\': if (!validateOnly) ms.WriteByte((byte)'\\'); break;
                    case (byte)'/': if (!validateOnly) ms.WriteByte((byte)'/'); break;
                    case (byte)'b': if (!validateOnly) ms.WriteByte(0x08); break;
                    case (byte)'f': if (!validateOnly) ms.WriteByte(0x0C); break;
                    case (byte)'n': if (!validateOnly) ms.WriteByte(0x0A); break;
                    case (byte)'r': if (!validateOnly) ms.WriteByte(0x0D); break;
                    case (byte)'t': if (!validateOnly) ms.WriteByte(0x09); break;
                    case (byte)'u':
                    {
                        int cp1 = ParseHex4(buf, pos, len);
                        if (cp1 < 0)
                        {
                            errCode = 4;
                            errMsg = "Syntax error";
                            outBytes = null;
                            return false;
                        }
                        pos += 4;
                        if (cp1 >= 0xD800 && cp1 <= 0xDBFF)
                        {
                            if (pos + 2 <= len && buf[pos] == (byte)'\\' && buf[pos + 1] == (byte)'u')
                            {
                                int cp2 = ParseHex4(buf, pos + 2, len);
                                if (cp2 < 0)
                                {
                                    errCode = 4;
                                    errMsg = "Syntax error";
                                    outBytes = null;
                                    return false;
                                }
                                if (cp2 >= 0xDC00 && cp2 <= 0xDFFF)
                                {
                                    pos += 6;
                                    int combined = 0x10000 + (((cp1 - 0xD800) << 10) | (cp2 - 0xDC00));
                                    if (!validateOnly) WriteUtf8CodePoint(ms, combined);
                                    break;
                                }
                            }
                            if (ignoreUtf8)
                            {
                                break;
                            }
                            if (subUtf8)
                            {
                                if (!validateOnly) { ms.WriteByte(0xEF); ms.WriteByte(0xBF); ms.WriteByte(0xBD); }
                                break;
                            }
                            errCode = 10;
                            errMsg = "Single unpaired UTF-16 surrogate in unicode escape";
                            outBytes = null;
                            return false;
                        }
                        else if (cp1 >= 0xDC00 && cp1 <= 0xDFFF)
                        {
                            if (ignoreUtf8)
                            {
                                break;
                            }
                            if (subUtf8)
                            {
                                if (!validateOnly) { ms.WriteByte(0xEF); ms.WriteByte(0xBF); ms.WriteByte(0xBD); }
                                break;
                            }
                            errCode = 10;
                            errMsg = "Single unpaired UTF-16 surrogate in unicode escape";
                            outBytes = null;
                            return false;
                        }
                        else
                        {
                            if (!validateOnly) WriteUtf8CodePoint(ms, cp1);
                        }
                        break;
                    }
                    default:
                        errCode = 4;
                        errMsg = "Syntax error";
                        outBytes = null;
                        return false;
                }
            }
            errCode = 4;
            errMsg = "Syntax error";
            outBytes = null;
            return false;
        }

        private static bool ParseNumberToken(byte[] buf, int len, ref int pos, long flags, bool validateOnly, out JsonNode node, out int errCode, out string errMsg)
        {
            int start = pos;
            if (buf[pos] == (byte)'-') pos++;
            if (pos >= len)
            {
                node = null; errCode = 4; errMsg = "Syntax error"; return false;
            }
            if (buf[pos] == (byte)'0')
            {
                pos++;
                if (pos < len && buf[pos] >= (byte)'0' && buf[pos] <= (byte)'9')
                {
                    node = null; errCode = 4; errMsg = "Syntax error"; return false;
                }
            }
            else if (buf[pos] >= (byte)'1' && buf[pos] <= (byte)'9')
            {
                pos++;
                while (pos < len && buf[pos] >= (byte)'0' && buf[pos] <= (byte)'9') pos++;
            }
            else
            {
                node = null; errCode = 4; errMsg = "Syntax error"; return false;
            }

            bool isFloat = false;
            if (pos < len && buf[pos] == (byte)'.')
            {
                isFloat = true;
                pos++;
                if (pos >= len || buf[pos] < (byte)'0' || buf[pos] > (byte)'9')
                {
                    node = null; errCode = 4; errMsg = "Syntax error"; return false;
                }
                while (pos < len && buf[pos] >= (byte)'0' && buf[pos] <= (byte)'9') pos++;
            }
            bool expNeg = false;
            if (pos < len && (buf[pos] == (byte)'e' || buf[pos] == (byte)'E'))
            {
                isFloat = true;
                pos++;
                if (pos < len && (buf[pos] == (byte)'+' || buf[pos] == (byte)'-'))
                {
                    expNeg = (buf[pos] == (byte)'-');
                    pos++;
                }
                if (pos >= len || buf[pos] < (byte)'0' || buf[pos] > (byte)'9')
                {
                    node = null; errCode = 4; errMsg = "Syntax error"; return false;
                }
                while (pos < len && buf[pos] >= (byte)'0' && buf[pos] <= (byte)'9') pos++;
            }

            errCode = 0;
            errMsg = "No error";
            if (validateOnly)
            {
                node = null;
                return true;
            }

            int slen = pos - start;
            string rawStr = Encoding.ASCII.GetString(buf, start, slen);
            if (!isFloat)
            {
                if (slen == 2 && buf[start] == (byte)'-' && buf[start + 1] == (byte)'0')
                {
                    node = new JsonNode { Kind = 3, FloatVal = -0.0 };
                    return true;
                }
                long iv;
                if (long.TryParse(rawStr, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out iv))
                {
                    node = new JsonNode { Kind = 2, IntVal = iv };
                    return true;
                }
                if ((flags & FLAG_BIGINT_AS_STRING) != 0)
                {
                    byte[] rawSlice = new byte[slen];
                    Buffer.BlockCopy(buf, start, rawSlice, 0, slen);
                    node = new JsonNode { Kind = 4, BytesVal = rawSlice };
                    return true;
                }
                double dvBig;
                if (!double.TryParse(rawStr, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out dvBig))
                {
                    dvBig = (buf[start] == (byte)'-') ? double.NegativeInfinity : double.PositiveInfinity;
                }
                node = new JsonNode { Kind = 3, FloatVal = dvBig };
                return true;
            }
            else
            {
                double dv;
                if (!double.TryParse(rawStr, NumberStyles.Float, CultureInfo.InvariantCulture, out dv))
                {
                    if (expNeg) dv = (buf[start] == (byte)'-') ? -0.0 : 0.0;
                    else dv = (buf[start] == (byte)'-') ? double.NegativeInfinity : double.PositiveInfinity;
                }
                node = new JsonNode { Kind = 3, FloatVal = dv };
                return true;
            }
        }

        private static bool AddToParentOrFinish(List<Frame> stack, JsonNode childNode, ref JsonNode root, out bool finished)
        {
            if (stack.Count == 0)
            {
                root = childNode;
                finished = true;
                return true;
            }
            Frame parent = stack[stack.Count - 1];
            if (parent.Node != null)
            {
                if (parent.IsObject)
                {
                    parent.Node.ObjectItems.Add(new KeyValuePair<byte[], JsonNode>(parent.PendingKey, childNode));
                }
                else
                {
                    parent.Node.ArrayItems.Add(childNode);
                }
            }
            parent.PendingKey = null;
            parent.State = 1;
            finished = false;
            return true;
        }

        public static JsonParseResult Parse(byte[] rawBytes, int maxDepth, long flags, bool assoc, bool validateOnly)
        {
            int errCode;
            string errMsg;
            byte[] buf = SanitizeUtf8(rawBytes, flags, false, out errCode, out errMsg);
            if (errCode != 0)
            {
                return new JsonParseResult { ErrorCode = errCode, ErrorMessage = errMsg, Root = null };
            }

            int len = buf.Length;
            int pos = 0;
            while (pos < len && IsJsonWs(buf[pos])) pos++;
            if (pos >= len)
            {
                return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
            }

            List<Frame> stack = new List<Frame>();
            JsonNode root = null;
            bool finished = false;

            while (!finished)
            {
                if (stack.Count > 0)
                {
                    Frame top = stack[stack.Count - 1];
                    while (pos < len && IsJsonWs(buf[pos])) pos++;
                    if (pos >= len)
                    {
                        return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                    }
                    byte cur = buf[pos];
                    if (top.State == 1)
                    {
                        if (top.IsObject)
                        {
                            if (cur == (byte)'}')
                            {
                                pos++;
                                stack.RemoveAt(stack.Count - 1);
                                AddToParentOrFinish(stack, top.Node, ref root, out finished);
                                continue;
                            }
                            if (cur == (byte)']')
                            {
                                return new JsonParseResult { ErrorCode = 2, ErrorMessage = "State mismatch (invalid or malformed JSON)", Root = null };
                            }
                        }
                        else
                        {
                            if (cur == (byte)']')
                            {
                                pos++;
                                stack.RemoveAt(stack.Count - 1);
                                AddToParentOrFinish(stack, top.Node, ref root, out finished);
                                continue;
                            }
                            if (cur == (byte)'}')
                            {
                                return new JsonParseResult { ErrorCode = 2, ErrorMessage = "State mismatch (invalid or malformed JSON)", Root = null };
                            }
                        }
                        if (cur == (byte)',')
                        {
                            pos++;
                            top.State = 2;
                            while (pos < len && IsJsonWs(buf[pos])) pos++;
                            if (pos >= len)
                            {
                                return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                            }
                            cur = buf[pos];
                        }
                        else
                        {
                            if (cur < 0x20)
                            {
                                return new JsonParseResult { ErrorCode = 3, ErrorMessage = "Control character error, possibly incorrectly encoded", Root = null };
                            }
                            return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                        }
                    }
                    else if (top.State == 0)
                    {
                        if (top.IsObject)
                        {
                            if (cur == (byte)'}')
                            {
                                pos++;
                                stack.RemoveAt(stack.Count - 1);
                                AddToParentOrFinish(stack, top.Node, ref root, out finished);
                                continue;
                            }
                            if (cur == (byte)']')
                            {
                                return new JsonParseResult { ErrorCode = 2, ErrorMessage = "State mismatch (invalid or malformed JSON)", Root = null };
                            }
                        }
                        else
                        {
                            if (cur == (byte)']')
                            {
                                pos++;
                                stack.RemoveAt(stack.Count - 1);
                                AddToParentOrFinish(stack, top.Node, ref root, out finished);
                                continue;
                            }
                            if (cur == (byte)'}')
                            {
                                return new JsonParseResult { ErrorCode = 2, ErrorMessage = "State mismatch (invalid or malformed JSON)", Root = null };
                            }
                        }
                    }

                    if (top.IsObject)
                    {
                        if (buf[pos] != (byte)'"')
                        {
                            if (buf[pos] < 0x20)
                            {
                                return new JsonParseResult { ErrorCode = 3, ErrorMessage = "Control character error, possibly incorrectly encoded", Root = null };
                            }
                            return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                        }
                        byte[] keyBytes;
                        if (!ParseStringToken(buf, len, ref pos, flags, validateOnly, out keyBytes, out errCode, out errMsg))
                        {
                            return new JsonParseResult { ErrorCode = errCode, ErrorMessage = errMsg, Root = null };
                        }
                        if (!validateOnly && !assoc && keyBytes.Length > 0 && keyBytes[0] == 0)
                        {
                            return new JsonParseResult { ErrorCode = 9, ErrorMessage = "The decoded property name is invalid", Root = null };
                        }
                        while (pos < len && IsJsonWs(buf[pos])) pos++;
                        if (pos >= len || buf[pos] != (byte)':')
                        {
                            return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                        }
                        pos++;
                        top.PendingKey = keyBytes;
                        while (pos < len && IsJsonWs(buf[pos])) pos++;
                        if (pos >= len)
                        {
                            return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                        }
                    }
                }

                byte vc = buf[pos];
                if (vc == (byte)'[' || vc == (byte)'{')
                {
                    if ((long)stack.Count + 1L >= (long)maxDepth)
                    {
                        return new JsonParseResult { ErrorCode = 1, ErrorMessage = "Maximum stack depth exceeded", Root = null };
                    }
                    bool isObj = (vc == (byte)'{');
                    pos++;
                    if (stack.Count > 0)
                    {
                        stack[stack.Count - 1].State = 1;
                    }
                    JsonNode cNode = null;
                    if (!validateOnly)
                    {
                        if (isObj) cNode = new JsonNode { Kind = 6, ObjectItems = new List<KeyValuePair<byte[], JsonNode>>() };
                        else cNode = new JsonNode { Kind = 5, ArrayItems = new List<JsonNode>() };
                    }
                    stack.Add(new Frame { IsObject = isObj, State = 0, Node = cNode, PendingKey = null });
                    continue;
                }

                JsonNode primNode = null;
                if (vc == (byte)'"')
                {
                    byte[] strBytes;
                    if (!ParseStringToken(buf, len, ref pos, flags, validateOnly, out strBytes, out errCode, out errMsg))
                    {
                        return new JsonParseResult { ErrorCode = errCode, ErrorMessage = errMsg, Root = null };
                    }
                    if (!validateOnly) primNode = new JsonNode { Kind = 4, BytesVal = strBytes };
                }
                else if (vc == (byte)'t')
                {
                    if (pos + 4 <= len && buf[pos + 1] == (byte)'r' && buf[pos + 2] == (byte)'u' && buf[pos + 3] == (byte)'e')
                    {
                        pos += 4;
                        if (!validateOnly) primNode = new JsonNode { Kind = 1, BoolVal = true };
                    }
                    else return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                }
                else if (vc == (byte)'f')
                {
                    if (pos + 5 <= len && buf[pos + 1] == (byte)'a' && buf[pos + 2] == (byte)'l' && buf[pos + 3] == (byte)'s' && buf[pos + 4] == (byte)'e')
                    {
                        pos += 5;
                        if (!validateOnly) primNode = new JsonNode { Kind = 1, BoolVal = false };
                    }
                    else return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                }
                else if (vc == (byte)'n')
                {
                    if (pos + 4 <= len && buf[pos + 1] == (byte)'u' && buf[pos + 2] == (byte)'l' && buf[pos + 3] == (byte)'l')
                    {
                        pos += 4;
                        if (!validateOnly) primNode = new JsonNode { Kind = 0 };
                    }
                    else return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                }
                else if (vc == (byte)'-' || (vc >= (byte)'0' && vc <= (byte)'9'))
                {
                    if (!ParseNumberToken(buf, len, ref pos, flags, validateOnly, out primNode, out errCode, out errMsg))
                    {
                        return new JsonParseResult { ErrorCode = errCode, ErrorMessage = errMsg, Root = null };
                    }
                }
                else
                {
                    if (vc < 0x20)
                    {
                        return new JsonParseResult { ErrorCode = 3, ErrorMessage = "Control character error, possibly incorrectly encoded", Root = null };
                    }
                    return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
                }

                AddToParentOrFinish(stack, primNode, ref root, out finished);
            }

            while (pos < len && IsJsonWs(buf[pos])) pos++;
            if (pos < len)
            {
                if (buf[pos] < 0x20)
                {
                    return new JsonParseResult { ErrorCode = 3, ErrorMessage = "Control character error, possibly incorrectly encoded", Root = null };
                }
                return new JsonParseResult { ErrorCode = 4, ErrorMessage = "Syntax error", Root = null };
            }
            return new JsonParseResult { ErrorCode = 0, ErrorMessage = "No error", Root = root };
        }
    }
}
'@
        }
        if (-not ('AllPhp.TokenizerRuntime.PhpTokenizer' -as [type])) {
            Import-AllPhpCachedTypeBlock 'tokenizer' @'
using System;
using System.Collections.Generic;
using System.Text;

namespace AllPhp.TokenizerRuntime
{
    public sealed class PhpTokenEntry
    {
        public int Id;
        public byte[] Text;
        public int Line;
        public int Pos;
        public string ErrorMessage;
        public int ErrorLine;
    }

    public sealed class TokenizeResult
    {
        public List<PhpTokenEntry> Tokens = new List<PhpTokenEntry>();
        public string ParseErrorMessage;
        public int ParseErrorLine;
        public List<PhpTokenEntry> Warnings = new List<PhpTokenEntry>();
        internal int HaltCountdown = -1;
    }

    public static class PhpTokenizer
    {
        private const int ST_INITIAL = 0;
        private const int ST_IN_SCRIPTING = 1;
        private const int ST_DOUBLE_QUOTES = 2;
        private const int ST_BACKQUOTE = 3;
        private const int ST_HEREDOC = 4;
        private const int ST_NOWDOC = 5;
        private const int ST_VAR_OFFSET = 6;
        private const int ST_LOOKING_FOR_VARNAME = 7;

        public const int T_LNUMBER = 260;
        public const int T_DNUMBER = 261;
        public const int T_STRING = 262;
        public const int T_NAME_FULLY_QUALIFIED = 263;
        public const int T_NAME_RELATIVE = 264;
        public const int T_NAME_QUALIFIED = 265;
        public const int T_VARIABLE = 266;
        public const int T_INLINE_HTML = 267;
        public const int T_ENCAPSED_AND_WHITESPACE = 268;
        public const int T_CONSTANT_ENCAPSED_STRING = 269;
        public const int T_STRING_VARNAME = 270;
        public const int T_NUM_STRING = 271;
        public const int T_INCLUDE = 272;
        public const int T_INCLUDE_ONCE = 273;
        public const int T_EVAL = 274;
        public const int T_REQUIRE = 275;
        public const int T_REQUIRE_ONCE = 276;
        public const int T_LOGICAL_OR = 277;
        public const int T_LOGICAL_XOR = 278;
        public const int T_LOGICAL_AND = 279;
        public const int T_PRINT = 280;
        public const int T_YIELD = 281;
        public const int T_YIELD_FROM = 282;
        public const int T_INSTANCEOF = 283;
        public const int T_NEW = 284;
        public const int T_CLONE = 285;
        public const int T_EXIT = 286;
        public const int T_IF = 287;
        public const int T_ELSEIF = 288;
        public const int T_ELSE = 289;
        public const int T_ENDIF = 290;
        public const int T_ECHO = 291;
        public const int T_DO = 292;
        public const int T_WHILE = 293;
        public const int T_ENDWHILE = 294;
        public const int T_FOR = 295;
        public const int T_ENDFOR = 296;
        public const int T_FOREACH = 297;
        public const int T_ENDFOREACH = 298;
        public const int T_DECLARE = 299;
        public const int T_ENDDECLARE = 300;
        public const int T_AS = 301;
        public const int T_SWITCH = 302;
        public const int T_ENDSWITCH = 303;
        public const int T_CASE = 304;
        public const int T_DEFAULT = 305;
        public const int T_MATCH = 306;
        public const int T_BREAK = 307;
        public const int T_CONTINUE = 308;
        public const int T_GOTO = 309;
        public const int T_FUNCTION = 310;
        public const int T_FN = 311;
        public const int T_CONST = 312;
        public const int T_RETURN = 313;
        public const int T_TRY = 314;
        public const int T_CATCH = 315;
        public const int T_FINALLY = 316;
        public const int T_THROW = 317;
        public const int T_USE = 318;
        public const int T_INSTEADOF = 319;
        public const int T_GLOBAL = 320;
        public const int T_STATIC = 321;
        public const int T_ABSTRACT = 322;
        public const int T_FINAL = 323;
        public const int T_PRIVATE = 324;
        public const int T_PROTECTED = 325;
        public const int T_PUBLIC = 326;
        public const int T_PRIVATE_SET = 327;
        public const int T_PROTECTED_SET = 328;
        public const int T_PUBLIC_SET = 329;
        public const int T_READONLY = 330;
        public const int T_VAR = 331;
        public const int T_UNSET = 332;
        public const int T_ISSET = 333;
        public const int T_EMPTY = 334;
        public const int T_HALT_COMPILER = 335;
        public const int T_CLASS = 336;
        public const int T_TRAIT = 337;
        public const int T_INTERFACE = 338;
        public const int T_ENUM = 339;
        public const int T_EXTENDS = 340;
        public const int T_IMPLEMENTS = 341;
        public const int T_NAMESPACE = 342;
        public const int T_LIST = 343;
        public const int T_ARRAY = 344;
        public const int T_CALLABLE = 345;
        public const int T_LINE = 346;
        public const int T_FILE = 347;
        public const int T_DIR = 348;
        public const int T_CLASS_C = 349;
        public const int T_TRAIT_C = 350;
        public const int T_METHOD_C = 351;
        public const int T_FUNC_C = 352;
        public const int T_PROPERTY_C = 353;
        public const int T_NS_C = 354;
        public const int T_ATTRIBUTE = 355;
        public const int T_PLUS_EQUAL = 356;
        public const int T_MINUS_EQUAL = 357;
        public const int T_MUL_EQUAL = 358;
        public const int T_DIV_EQUAL = 359;
        public const int T_CONCAT_EQUAL = 360;
        public const int T_MOD_EQUAL = 361;
        public const int T_AND_EQUAL = 362;
        public const int T_OR_EQUAL = 363;
        public const int T_XOR_EQUAL = 364;
        public const int T_SL_EQUAL = 365;
        public const int T_SR_EQUAL = 366;
        public const int T_COALESCE_EQUAL = 367;
        public const int T_BOOLEAN_OR = 368;
        public const int T_BOOLEAN_AND = 369;
        public const int T_IS_EQUAL = 370;
        public const int T_IS_NOT_EQUAL = 371;
        public const int T_IS_IDENTICAL = 372;
        public const int T_IS_NOT_IDENTICAL = 373;
        public const int T_IS_SMALLER_OR_EQUAL = 374;
        public const int T_IS_GREATER_OR_EQUAL = 375;
        public const int T_SPACESHIP = 376;
        public const int T_SL = 377;
        public const int T_SR = 378;
        public const int T_INC = 379;
        public const int T_DEC = 380;
        public const int T_INT_CAST = 381;
        public const int T_DOUBLE_CAST = 382;
        public const int T_STRING_CAST = 383;
        public const int T_ARRAY_CAST = 384;
        public const int T_OBJECT_CAST = 385;
        public const int T_BOOL_CAST = 386;
        public const int T_UNSET_CAST = 387;
        public const int T_VOID_CAST = 388;
        public const int T_OBJECT_OPERATOR = 389;
        public const int T_NULLSAFE_OBJECT_OPERATOR = 390;
        public const int T_DOUBLE_ARROW = 391;
        public const int T_COMMENT = 392;
        public const int T_DOC_COMMENT = 393;
        public const int T_OPEN_TAG = 394;
        public const int T_OPEN_TAG_WITH_ECHO = 395;
        public const int T_CLOSE_TAG = 396;
        public const int T_WHITESPACE = 397;
        public const int T_START_HEREDOC = 398;
        public const int T_END_HEREDOC = 399;
        public const int T_DOLLAR_OPEN_CURLY_BRACES = 400;
        public const int T_CURLY_OPEN = 401;
        public const int T_DOUBLE_COLON = 402;
        public const int T_NS_SEPARATOR = 403;
        public const int T_ELLIPSIS = 404;
        public const int T_COALESCE = 405;
        public const int T_POW = 406;
        public const int T_POW_EQUAL = 407;
        public const int T_PIPE = 408;
        public const int T_AMPERSAND_FOLLOWED_BY_VAR_OR_VARARG = 409;
        public const int T_AMPERSAND_NOT_FOLLOWED_BY_VAR_OR_VARARG = 410;
        public const int T_BAD_CHARACTER = 411;

        private static readonly string[] TokenNamesTable = BuildTokenNamesTable();
        private static readonly Dictionary<string, int> KeywordMap = BuildKeywordMap();

        private static string[] BuildTokenNamesTable()
        {
            string[] t = new string[412];
            t[260] = "T_LNUMBER";
            t[261] = "T_DNUMBER";
            t[262] = "T_STRING";
            t[263] = "T_NAME_FULLY_QUALIFIED";
            t[264] = "T_NAME_RELATIVE";
            t[265] = "T_NAME_QUALIFIED";
            t[266] = "T_VARIABLE";
            t[267] = "T_INLINE_HTML";
            t[268] = "T_ENCAPSED_AND_WHITESPACE";
            t[269] = "T_CONSTANT_ENCAPSED_STRING";
            t[270] = "T_STRING_VARNAME";
            t[271] = "T_NUM_STRING";
            t[272] = "T_INCLUDE";
            t[273] = "T_INCLUDE_ONCE";
            t[274] = "T_EVAL";
            t[275] = "T_REQUIRE";
            t[276] = "T_REQUIRE_ONCE";
            t[277] = "T_LOGICAL_OR";
            t[278] = "T_LOGICAL_XOR";
            t[279] = "T_LOGICAL_AND";
            t[280] = "T_PRINT";
            t[281] = "T_YIELD";
            t[282] = "T_YIELD_FROM";
            t[283] = "T_INSTANCEOF";
            t[284] = "T_NEW";
            t[285] = "T_CLONE";
            t[286] = "T_EXIT";
            t[287] = "T_IF";
            t[288] = "T_ELSEIF";
            t[289] = "T_ELSE";
            t[290] = "T_ENDIF";
            t[291] = "T_ECHO";
            t[292] = "T_DO";
            t[293] = "T_WHILE";
            t[294] = "T_ENDWHILE";
            t[295] = "T_FOR";
            t[296] = "T_ENDFOR";
            t[297] = "T_FOREACH";
            t[298] = "T_ENDFOREACH";
            t[299] = "T_DECLARE";
            t[300] = "T_ENDDECLARE";
            t[301] = "T_AS";
            t[302] = "T_SWITCH";
            t[303] = "T_ENDSWITCH";
            t[304] = "T_CASE";
            t[305] = "T_DEFAULT";
            t[306] = "T_MATCH";
            t[307] = "T_BREAK";
            t[308] = "T_CONTINUE";
            t[309] = "T_GOTO";
            t[310] = "T_FUNCTION";
            t[311] = "T_FN";
            t[312] = "T_CONST";
            t[313] = "T_RETURN";
            t[314] = "T_TRY";
            t[315] = "T_CATCH";
            t[316] = "T_FINALLY";
            t[317] = "T_THROW";
            t[318] = "T_USE";
            t[319] = "T_INSTEADOF";
            t[320] = "T_GLOBAL";
            t[321] = "T_STATIC";
            t[322] = "T_ABSTRACT";
            t[323] = "T_FINAL";
            t[324] = "T_PRIVATE";
            t[325] = "T_PROTECTED";
            t[326] = "T_PUBLIC";
            t[327] = "T_PRIVATE_SET";
            t[328] = "T_PROTECTED_SET";
            t[329] = "T_PUBLIC_SET";
            t[330] = "T_READONLY";
            t[331] = "T_VAR";
            t[332] = "T_UNSET";
            t[333] = "T_ISSET";
            t[334] = "T_EMPTY";
            t[335] = "T_HALT_COMPILER";
            t[336] = "T_CLASS";
            t[337] = "T_TRAIT";
            t[338] = "T_INTERFACE";
            t[339] = "T_ENUM";
            t[340] = "T_EXTENDS";
            t[341] = "T_IMPLEMENTS";
            t[342] = "T_NAMESPACE";
            t[343] = "T_LIST";
            t[344] = "T_ARRAY";
            t[345] = "T_CALLABLE";
            t[346] = "T_LINE";
            t[347] = "T_FILE";
            t[348] = "T_DIR";
            t[349] = "T_CLASS_C";
            t[350] = "T_TRAIT_C";
            t[351] = "T_METHOD_C";
            t[352] = "T_FUNC_C";
            t[353] = "T_PROPERTY_C";
            t[354] = "T_NS_C";
            t[355] = "T_ATTRIBUTE";
            t[356] = "T_PLUS_EQUAL";
            t[357] = "T_MINUS_EQUAL";
            t[358] = "T_MUL_EQUAL";
            t[359] = "T_DIV_EQUAL";
            t[360] = "T_CONCAT_EQUAL";
            t[361] = "T_MOD_EQUAL";
            t[362] = "T_AND_EQUAL";
            t[363] = "T_OR_EQUAL";
            t[364] = "T_XOR_EQUAL";
            t[365] = "T_SL_EQUAL";
            t[366] = "T_SR_EQUAL";
            t[367] = "T_COALESCE_EQUAL";
            t[368] = "T_BOOLEAN_OR";
            t[369] = "T_BOOLEAN_AND";
            t[370] = "T_IS_EQUAL";
            t[371] = "T_IS_NOT_EQUAL";
            t[372] = "T_IS_IDENTICAL";
            t[373] = "T_IS_NOT_IDENTICAL";
            t[374] = "T_IS_SMALLER_OR_EQUAL";
            t[375] = "T_IS_GREATER_OR_EQUAL";
            t[376] = "T_SPACESHIP";
            t[377] = "T_SL";
            t[378] = "T_SR";
            t[379] = "T_INC";
            t[380] = "T_DEC";
            t[381] = "T_INT_CAST";
            t[382] = "T_DOUBLE_CAST";
            t[383] = "T_STRING_CAST";
            t[384] = "T_ARRAY_CAST";
            t[385] = "T_OBJECT_CAST";
            t[386] = "T_BOOL_CAST";
            t[387] = "T_UNSET_CAST";
            t[388] = "T_VOID_CAST";
            t[389] = "T_OBJECT_OPERATOR";
            t[390] = "T_NULLSAFE_OBJECT_OPERATOR";
            t[391] = "T_DOUBLE_ARROW";
            t[392] = "T_COMMENT";
            t[393] = "T_DOC_COMMENT";
            t[394] = "T_OPEN_TAG";
            t[395] = "T_OPEN_TAG_WITH_ECHO";
            t[396] = "T_CLOSE_TAG";
            t[397] = "T_WHITESPACE";
            t[398] = "T_START_HEREDOC";
            t[399] = "T_END_HEREDOC";
            t[400] = "T_DOLLAR_OPEN_CURLY_BRACES";
            t[401] = "T_CURLY_OPEN";
            t[402] = "T_DOUBLE_COLON";
            t[403] = "T_NS_SEPARATOR";
            t[404] = "T_ELLIPSIS";
            t[405] = "T_COALESCE";
            t[406] = "T_POW";
            t[407] = "T_POW_EQUAL";
            t[408] = "T_PIPE";
            t[409] = "T_AMPERSAND_FOLLOWED_BY_VAR_OR_VARARG";
            t[410] = "T_AMPERSAND_NOT_FOLLOWED_BY_VAR_OR_VARARG";
            t[411] = "T_BAD_CHARACTER";
            return t;
        }

        private static Dictionary<string, int> BuildKeywordMap()
        {
            var m = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            m["exit"] = T_EXIT;
            m["die"] = T_EXIT;
            m["function"] = T_FUNCTION;
            m["fn"] = T_FN;
            m["const"] = T_CONST;
            m["return"] = T_RETURN;
            m["yield"] = T_YIELD;
            m["try"] = T_TRY;
            m["catch"] = T_CATCH;
            m["finally"] = T_FINALLY;
            m["throw"] = T_THROW;
            m["if"] = T_IF;
            m["elseif"] = T_ELSEIF;
            m["endif"] = T_ENDIF;
            m["else"] = T_ELSE;
            m["while"] = T_WHILE;
            m["endwhile"] = T_ENDWHILE;
            m["do"] = T_DO;
            m["for"] = T_FOR;
            m["endfor"] = T_ENDFOR;
            m["foreach"] = T_FOREACH;
            m["endforeach"] = T_ENDFOREACH;
            m["declare"] = T_DECLARE;
            m["enddeclare"] = T_ENDDECLARE;
            m["instanceof"] = T_INSTANCEOF;
            m["as"] = T_AS;
            m["switch"] = T_SWITCH;
            m["endswitch"] = T_ENDSWITCH;
            m["case"] = T_CASE;
            m["default"] = T_DEFAULT;
            m["break"] = T_BREAK;
            m["continue"] = T_CONTINUE;
            m["goto"] = T_GOTO;
            m["echo"] = T_ECHO;
            m["print"] = T_PRINT;
            m["class"] = T_CLASS;
            m["interface"] = T_INTERFACE;
            m["trait"] = T_TRAIT;
            m["extends"] = T_EXTENDS;
            m["implements"] = T_IMPLEMENTS;
            m["new"] = T_NEW;
            m["clone"] = T_CLONE;
            m["var"] = T_VAR;
            m["eval"] = T_EVAL;
            m["include"] = T_INCLUDE;
            m["include_once"] = T_INCLUDE_ONCE;
            m["require"] = T_REQUIRE;
            m["require_once"] = T_REQUIRE_ONCE;
            m["use"] = T_USE;
            m["insteadof"] = T_INSTEADOF;
            m["global"] = T_GLOBAL;
            m["isset"] = T_ISSET;
            m["empty"] = T_EMPTY;
            m["__halt_compiler"] = T_HALT_COMPILER;
            m["static"] = T_STATIC;
            m["abstract"] = T_ABSTRACT;
            m["final"] = T_FINAL;
            m["private"] = T_PRIVATE;
            m["protected"] = T_PROTECTED;
            m["public"] = T_PUBLIC;
            m["readonly"] = T_READONLY;
            m["unset"] = T_UNSET;
            m["list"] = T_LIST;
            m["array"] = T_ARRAY;
            m["callable"] = T_CALLABLE;
            m["or"] = T_LOGICAL_OR;
            m["and"] = T_LOGICAL_AND;
            m["xor"] = T_LOGICAL_XOR;
            m["namespace"] = T_NAMESPACE;
            m["match"] = T_MATCH;
            m["__class__"] = T_CLASS_C;
            m["__trait__"] = T_TRAIT_C;
            m["__function__"] = T_FUNC_C;
            m["__method__"] = T_METHOD_C;
            m["__property__"] = T_PROPERTY_C;
            m["__line__"] = T_LINE;
            m["__file__"] = T_FILE;
            m["__dir__"] = T_DIR;
            m["__namespace__"] = T_NS_C;
            return m;
        }

        public static string TokenName(int id)
        {
            if (id >= 0 && id < TokenNamesTable.Length && TokenNamesTable[id] != null)
            {
                return TokenNamesTable[id];
            }
            return "UNKNOWN";
        }

        private static bool IsLabelStart(byte b)
        {
            return (b >= (byte)'a' && b <= (byte)'z') || (b >= (byte)'A' && b <= (byte)'Z') || b == (byte)'_' || b >= 0x80;
        }

        private static bool IsLabelChar(byte b)
        {
            return IsLabelStart(b) || (b >= (byte)'0' && b <= (byte)'9');
        }

        private static bool IsSpaceOrTab(byte b)
        {
            return b == (byte)' ' || b == (byte)'\t';
        }

        private static bool IsWhitespace(byte b)
        {
            return b == (byte)' ' || b == (byte)'\t' || b == (byte)'\r' || b == (byte)'\n';
        }

        private static bool IsAsciiDigit(byte b)
        {
            return b >= (byte)'0' && b <= (byte)'9';
        }

        private static bool IsHexDigit(byte b)
        {
            return (b >= (byte)'0' && b <= (byte)'9') || (b >= (byte)'a' && b <= (byte)'f') || (b >= (byte)'A' && b <= (byte)'F');
        }

        private static bool MatchAsciiCI(byte[] src, int pos, string asciiLower)
        {
            if (pos + asciiLower.Length > src.Length) return false;
            for (int i = 0; i < asciiLower.Length; i++)
            {
                byte b = src[pos + i];
                if (b >= (byte)'A' && b <= (byte)'Z') b = (byte)(b + 32);
                if (b != (byte)asciiLower[i]) return false;
            }
            return true;
        }

        private static byte[] Slice(byte[] src, int start, int length)
        {
            byte[] arr = new byte[length];
            if (length > 0) Buffer.BlockCopy(src, start, arr, 0, length);
            return arr;
        }

        private static int CountNewlines(byte[] src, int start, int length)
        {
            int count = 0;
            int end = start + length;
            for (int i = start; i < end; i++)
            {
                byte b = src[i];
                if (b == (byte)'\r')
                {
                    count++;
                    if (i + 1 < end && src[i + 1] == (byte)'\n') i++;
                }
                else if (b == (byte)'\n')
                {
                    count++;
                }
            }
            return count;
        }

        private static void EmitToken(TokenizeResult res, int id, byte[] src, int start, int len, ref int line)
        {
            var entry = new PhpTokenEntry();
            entry.Id = id;
            entry.Text = Slice(src, start, len);
            entry.Line = line;
            entry.Pos = start;
            res.Tokens.Add(entry);
            line += CountNewlines(src, start, len);
            if (res.HaltCountdown > 0 && id != T_WHITESPACE && id != T_COMMENT && id != T_DOC_COMMENT)
            {
                res.HaltCountdown--;
            }
        }

        private sealed class LexFrame
        {
            public int State;
            public byte[] HeredocLabel;
            public bool IsHeredoc;
        }

        private static int SkipTrivia(byte[] src, int pos, int len)
        {
            int p = pos;
            while (p < len)
            {
                byte b = src[p];
                if (IsWhitespace(b))
                {
                    p++;
                    continue;
                }
                if (b == (byte)'/' && p + 1 < len)
                {
                    if (src[p + 1] == (byte)'/')
                    {
                        p += 2;
                        while (p < len && src[p] != (byte)'\n' && src[p] != (byte)'\r')
                        {
                            if (src[p] == (byte)'?' && p + 1 < len && src[p + 1] == (byte)'>') break;
                            p++;
                        }
                        if (p < len && src[p] == (byte)'\r') p += (p + 1 < len && src[p + 1] == (byte)'\n') ? 2 : 1;
                        else if (p < len && src[p] == (byte)'\n') p++;
                        continue;
                    }
                    if (src[p + 1] == (byte)'*')
                    {
                        p += 2;
                        while (p + 1 < len && !(src[p] == (byte)'*' && src[p + 1] == (byte)'/')) p++;
                        p = (p + 1 < len) ? p + 2 : len;
                        continue;
                    }
                }
                if (b == (byte)'#' && !(p + 1 < len && src[p + 1] == (byte)'['))
                {
                    p++;
                    while (p < len && src[p] != (byte)'\n' && src[p] != (byte)'\r')
                    {
                        if (src[p] == (byte)'?' && p + 1 < len && src[p + 1] == (byte)'>') break;
                        p++;
                    }
                    if (p < len && src[p] == (byte)'\r') p += (p + 1 < len && src[p + 1] == (byte)'\n') ? 2 : 1;
                    else if (p < len && src[p] == (byte)'\n') p++;
                    continue;
                }
                break;
            }
            return p;
        }

        private static bool CheckInt64Overflow(byte[] src, int start, int end, int baseVal)
        {
            ulong limit = 9223372036854775807UL;
            ulong acc = 0;
            ulong b = (ulong)baseVal;
            for (int i = start; i < end; i++)
            {
                byte c = src[i];
                if (c == (byte)'_') continue;
                uint d;
                if (c >= (byte)'0' && c <= (byte)'9') d = (uint)(c - (byte)'0');
                else if (c >= (byte)'a' && c <= (byte)'f') d = (uint)(c - (byte)'a' + 10);
                else if (c >= (byte)'A' && c <= (byte)'F') d = (uint)(c - (byte)'A' + 10);
                else break;
                if (d >= b) break;
                if (acc > (limit - d) / b) return true;
                acc = acc * b + d;
            }
            return false;
        }

        private static int ScanDigitsWithUnderscore(byte[] src, int pos, int len, int baseVal, out bool hasBadOctalDigit)
        {
            hasBadOctalDigit = false;
            int p = pos;
            while (p < len)
            {
                byte b = src[p];
                bool ok = false;
                if (baseVal == 16) ok = IsHexDigit(b);
                else if (baseVal == 10) ok = IsAsciiDigit(b);
                else if (baseVal == 8)
                {
                    if (b >= (byte)'0' && b <= (byte)'7') ok = true;
                    else if (b == (byte)'8' || b == (byte)'9') { ok = true; hasBadOctalDigit = true; }
                }
                else if (baseVal == 2) ok = (b == (byte)'0' || b == (byte)'1');

                if (ok) { p++; continue; }
                if (b == (byte)'_' && p + 1 < len)
                {
                    byte n = src[p + 1];
                    bool nok = false;
                    if (baseVal == 16) nok = IsHexDigit(n);
                    else if (baseVal == 10) nok = IsAsciiDigit(n);
                    else if (baseVal == 8) nok = IsAsciiDigit(n);
                    else if (baseVal == 2) nok = (n == (byte)'0' || n == (byte)'1');
                    if (nok) { p++; continue; }
                }
                break;
            }
            return p;
        }

        private static int TryMatchCast(byte[] src, int pos, int len, out int castTokenId, out string nonCanonMsg)
        {
            castTokenId = 0;
            nonCanonMsg = null;
            if (pos >= len || src[pos] != (byte)'(') return -1;
            int p = pos + 1;
            while (p < len && IsSpaceOrTab(src[p])) p++;
            int wordStart = p;
            while (p < len && ((src[p] >= (byte)'a' && src[p] <= (byte)'z') || (src[p] >= (byte)'A' && src[p] <= (byte)'Z'))) p++;
            int wordLen = p - wordStart;
            if (wordLen == 0) return -1;
            while (p < len && IsSpaceOrTab(src[p])) p++;
            if (p >= len || src[p] != (byte)')') return -1;

            string kw = Encoding.ASCII.GetString(src, wordStart, wordLen).ToLowerInvariant();
            if (kw == "int") castTokenId = T_INT_CAST;
            else if (kw == "integer") { castTokenId = T_INT_CAST; nonCanonMsg = "Non-canonical cast (integer) is deprecated, use the (int) cast instead"; }
            else if (kw == "float" || kw == "real") castTokenId = T_DOUBLE_CAST;
            else if (kw == "double") { castTokenId = T_DOUBLE_CAST; nonCanonMsg = "Non-canonical cast (double) is deprecated, use the (float) cast instead"; }
            else if (kw == "string") castTokenId = T_STRING_CAST;
            else if (kw == "binary") { castTokenId = T_STRING_CAST; nonCanonMsg = "Non-canonical cast (binary) is deprecated, use the (string) cast instead"; }
            else if (kw == "array") castTokenId = T_ARRAY_CAST;
            else if (kw == "object") castTokenId = T_OBJECT_CAST;
            else if (kw == "bool") castTokenId = T_BOOL_CAST;
            else if (kw == "boolean") { castTokenId = T_BOOL_CAST; nonCanonMsg = "Non-canonical cast (boolean) is deprecated, use the (bool) cast instead"; }
            else if (kw == "unset") castTokenId = T_UNSET_CAST;
            else if (kw == "void") castTokenId = T_VOID_CAST;
            else return -1;
            return p + 1;
        }

        private static bool CheckDoubleQuoteConstantOnly(byte[] src, int quotePos, int len, out int closeQuoteEnd, out string unicodeErr)
        {
            closeQuoteEnd = -1;
            unicodeErr = null;
            int p = quotePos + 1;
            while (p < len)
            {
                byte b = src[p];
                if (b == (byte)'"')
                {
                    closeQuoteEnd = p + 1;
                    return true;
                }
                if (b == (byte)'\\')
                {
                    if (p + 1 >= len) return false;
                    if (src[p + 1] == (byte)'u' && p + 2 < len && src[p + 2] == (byte)'{')
                    {
                        int uStart = p + 3;
                        int uEnd = uStart;
                        while (uEnd < len && src[uEnd] != (byte)'}' && src[uEnd] != (byte)'"') uEnd++;
                        if (uEnd >= len || src[uEnd] != (byte)'}')
                        {
                            if (unicodeErr == null) unicodeErr = "Invalid UTF-8 codepoint escape sequence";
                        }
                        else
                        {
                            int hexStart = uStart;
                            bool validHex = (uEnd > hexStart);
                            for (int hi = hexStart; hi < uEnd; hi++)
                            {
                                if (!IsHexDigit(src[hi])) { validHex = false; break; }
                            }
                            if (!validHex)
                            {
                                if (unicodeErr == null) unicodeErr = "Invalid UTF-8 codepoint escape sequence";
                            }
                            else
                            {
                                while (hexStart < uEnd && src[hexStart] == (byte)'0') hexStart++;
                                int sigDigits = uEnd - hexStart;
                                bool tooLarge = false;
                                if (sigDigits > 6) tooLarge = true;
                                else if (sigDigits == 6)
                                {
                                    uint cp = 0;
                                    for (int hi = hexStart; hi < uEnd; hi++)
                                    {
                                        byte hc = src[hi];
                                        uint dv = (hc <= (byte)'9') ? (uint)(hc - (byte)'0') : (hc <= (byte)'F' ? (uint)(hc - (byte)'A' + 10) : (uint)(hc - (byte)'a' + 10));
                                        cp = (cp << 4) | dv;
                                    }
                                    if (cp > 0x10FFFFu) tooLarge = true;
                                }
                                if (tooLarge && unicodeErr == null)
                                {
                                    unicodeErr = "Invalid UTF-8 codepoint escape sequence: Codepoint too large";
                                }
                            }
                            p = uEnd + 1;
                            continue;
                        }
                    }
                    p += 2;
                    continue;
                }
                if (b == (byte)'$' && p + 1 < len)
                {
                    byte n = src[p + 1];
                    if (IsLabelStart(n) || n == (byte)'{') return false;
                }
                if (b == (byte)'{' && p + 1 < len && src[p + 1] == (byte)'$')
                {
                    return false;
                }
                p++;
            }
            return false;
        }

        private static bool MatchHeredocClosingLine(byte[] src, int lineStart, int len, byte[] label, out int endPos, out int indentBytes, out bool mixedIndent)
        {
            endPos = lineStart;
            indentBytes = 0;
            mixedIndent = false;
            int p = lineStart;
            byte firstIndent = 0;
            while (p < len && (src[p] == (byte)' ' || src[p] == (byte)'\t'))
            {
                if (firstIndent == 0) firstIndent = src[p];
                else if (src[p] != firstIndent) mixedIndent = true;
                indentBytes++;
                p++;
            }
            if (p + label.Length > len) return false;
            for (int i = 0; i < label.Length; i++)
            {
                if (src[p + i] != label[i]) return false;
            }
            int afterLabel = p + label.Length;
            if (afterLabel < len && IsLabelChar(src[afterLabel])) return false;
            endPos = afterLabel;
            return true;
        }

        private static bool CheckHeredocIndentation(byte[] src, int bodyStart, int closeLineStart, int closeIndentBytes, bool closeMixed, int bodyStartLine, out string errMsg, out int errLine)
        {
            errMsg = null;
            errLine = bodyStartLine;
            if (closeIndentBytes > 0)
            {
                byte closeChar = src[closeLineStart];
                int curLine = bodyStartLine;
                int p = bodyStart;
                while (p < closeLineStart)
                {
                    int ls = p;
                    while (p < closeLineStart && src[p] != (byte)'\n' && src[p] != (byte)'\r') p++;
                    int le = p;
                    if (le > ls)
                    {
                        int ind = 0;
                        bool mix = false;
                        byte firstC = 0;
                        int k = ls;
                        while (k < le && (src[k] == (byte)' ' || src[k] == (byte)'\t'))
                        {
                            if (firstC == 0) firstC = src[k];
                            else if (src[k] != firstC) mix = true;
                            if (src[k] != closeChar && ind < closeIndentBytes) mix = true;
                            ind++;
                            k++;
                        }
                        if (mix)
                        {
                            errMsg = "Invalid indentation - tabs and spaces cannot be mixed";
                            errLine = curLine;
                            return false;
                        }
                        if (ind < closeIndentBytes)
                        {
                            errMsg = "Invalid body indentation level (expecting an indentation level of at least " + closeIndentBytes + ")";
                            errLine = curLine;
                            return false;
                        }
                    }
                    if (p < closeLineStart && src[p] == (byte)'\r') { p += (p + 1 < closeLineStart && src[p + 1] == (byte)'\n') ? 2 : 1; curLine++; }
                    else if (p < closeLineStart && src[p] == (byte)'\n') { p++; curLine++; }
                }
            }
            if (closeMixed)
            {
                int closeLine = bodyStartLine + CountNewlines(src, bodyStart, closeLineStart - bodyStart);
                errMsg = "Invalid indentation - tabs and spaces cannot be mixed";
                errLine = closeLine;
                return false;
            }
            return true;
        }

        public static TokenizeResult Tokenize(byte[] src, bool shortOpenTag, bool tokenParse)
        {
            var res = new TokenizeResult();
            if (src == null || src.Length == 0) return res;

            int len = src.Length;
            int pos = 0;
            int line = 1;
            int state = ST_INITIAL;
            bool lookingForProperty = false;
            var stack = new Stack<LexFrame>();
            byte[] heredocLabel = null;
            bool isHeredoc = false;
            int heredocBodyStart = 0;
            int heredocBodyStartLine = 1;

            while (pos < len)
            {
                if (res.HaltCountdown == 0)
                {
                    EmitToken(res, T_INLINE_HTML, src, pos, len - pos, ref line);
                    pos = len;
                    break;
                }
                if (state == ST_INITIAL)
                {
                    int htmlStart = pos;
                    while (pos < len)
                    {
                        if (src[pos] == (byte)'<' && pos + 1 < len && src[pos + 1] == (byte)'?')
                        {
                            if (pos + 2 < len && src[pos + 2] == (byte)'=')
                            {
                                break;
                            }
                            if (MatchAsciiCI(src, pos, "<?php") && (pos + 5 == len || IsWhitespace(src[pos + 5])))
                            {
                                break;
                            }
                            if (shortOpenTag)
                            {
                                break;
                            }
                        }
                        pos++;
                    }
                    if (pos > htmlStart)
                    {
                        EmitToken(res, T_INLINE_HTML, src, htmlStart, pos - htmlStart, ref line);
                    }
                    if (pos >= len) break;

                    if (src[pos + 2] == (byte)'=')
                    {
                        EmitToken(res, T_OPEN_TAG_WITH_ECHO, src, pos, 3, ref line);
                        pos += 3;
                        state = ST_IN_SCRIPTING;
                        lookingForProperty = false;
                        continue;
                    }
                    if (MatchAsciiCI(src, pos, "<?php") && (pos + 5 == len || IsWhitespace(src[pos + 5])))
                    {
                        int tagLen = 5;
                        if (pos + 5 < len)
                        {
                            byte after = src[pos + 5];
                            if (after == (byte)'\r') tagLen += (pos + 6 < len && src[pos + 6] == (byte)'\n') ? 2 : 1;
                            else if (after == (byte)'\n' || after == (byte)' ' || after == (byte)'\t') tagLen += 1;
                        }
                        EmitToken(res, T_OPEN_TAG, src, pos, tagLen, ref line);
                        pos += tagLen;
                        state = ST_IN_SCRIPTING;
                        lookingForProperty = false;
                        continue;
                    }
                    if (shortOpenTag)
                    {
                        EmitToken(res, T_OPEN_TAG, src, pos, 2, ref line);
                        pos += 2;
                        state = ST_IN_SCRIPTING;
                        lookingForProperty = false;
                        continue;
                    }
                }

                if (state == ST_NOWDOC)
                {
                    int bodyStart = pos;
                    int scan = pos;
                    bool foundClose = false;
                    int closeLineStart = pos;
                    int closeEndPos = pos;
                    int closeIndentBytes = 0;
                    bool closeMixed = false;
                    while (scan < len)
                    {
                        if (scan == heredocBodyStart || src[scan - 1] == (byte)'\n' || (src[scan - 1] == (byte)'\r' && src[scan] != (byte)'\n'))
                        {
                            int ce, ci;
                            bool cm;
                            if (MatchHeredocClosingLine(src, scan, len, heredocLabel, out ce, out ci, out cm))
                            {
                                foundClose = true;
                                closeLineStart = scan;
                                closeEndPos = ce;
                                closeIndentBytes = ci;
                                closeMixed = cm;
                                break;
                            }
                        }
                        scan++;
                    }
                    if (!foundClose)
                    {
                        EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, bodyStart, len - bodyStart, ref line);
                        if (tokenParse && res.ParseErrorMessage == null)
                        {
                            res.ParseErrorMessage = "syntax error, unexpected end of file, expecting variable or heredoc end or \"${\" or \"{$\"";
                            res.ParseErrorLine = line;
                        }
                        pos = len;
                        break;
                    }
                    if (tokenParse && res.ParseErrorMessage == null)
                    {
                        string herr;
                        int herrLn;
                        if (!CheckHeredocIndentation(src, heredocBodyStart, closeLineStart, closeIndentBytes, closeMixed, heredocBodyStartLine, out herr, out herrLn))
                        {
                            res.ParseErrorMessage = herr;
                            res.ParseErrorLine = herrLn;
                        }
                    }
                    if (closeLineStart > bodyStart)
                    {
                        EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, bodyStart, closeLineStart - bodyStart, ref line);
                    }
                    EmitToken(res, T_END_HEREDOC, src, closeLineStart, closeEndPos - closeLineStart, ref line);
                    pos = closeEndPos;
                    state = ST_IN_SCRIPTING;
                    continue;
                }

                if (state == ST_DOUBLE_QUOTES || state == ST_BACKQUOTE || state == ST_HEREDOC)
                {
                    byte endChar = (state == ST_DOUBLE_QUOTES) ? (byte)'"' : (byte)'`';
                    if (state != ST_HEREDOC && src[pos] == endChar)
                    {
                        EmitToken(res, (int)endChar, src, pos, 1, ref line);
                        pos++;
                        state = ST_IN_SCRIPTING;
                        continue;
                    }

                    if (state == ST_HEREDOC && (pos == heredocBodyStart || src[pos - 1] == (byte)'\n' || (src[pos - 1] == (byte)'\r' && src[pos] != (byte)'\n')))
                    {
                        int ce, ci;
                        bool cm;
                        if (MatchHeredocClosingLine(src, pos, len, heredocLabel, out ce, out ci, out cm))
                        {
                            if (tokenParse && res.ParseErrorMessage == null)
                            {
                                string herr;
                                int herrLn;
                                if (!CheckHeredocIndentation(src, heredocBodyStart, pos, ci, cm, heredocBodyStartLine, out herr, out herrLn))
                                {
                                    res.ParseErrorMessage = herr;
                                    res.ParseErrorLine = herrLn;
                                }
                            }
                            EmitToken(res, T_END_HEREDOC, src, pos, ce - pos, ref line);
                            pos = ce;
                            state = ST_IN_SCRIPTING;
                            continue;
                        }
                    }

                    if (src[pos] == (byte)'$' && pos + 1 < len)
                    {
                        byte nb = src[pos + 1];
                        if (nb == (byte)'{')
                        {
                            EmitToken(res, T_DOLLAR_OPEN_CURLY_BRACES, src, pos, 2, ref line);
                            pos += 2;
                            stack.Push(new LexFrame { State = state, HeredocLabel = heredocLabel, IsHeredoc = isHeredoc });
                            state = ST_LOOKING_FOR_VARNAME;
                            continue;
                        }
                        if (IsLabelStart(nb))
                        {
                            int vp = pos + 2;
                            while (vp < len && IsLabelChar(src[vp])) vp++;
                            EmitToken(res, T_VARIABLE, src, pos, vp - pos, ref line);
                            pos = vp;
                            if (pos < len)
                            {
                                if (src[pos] == (byte)'[')
                                {
                                    stack.Push(new LexFrame { State = state, HeredocLabel = heredocLabel, IsHeredoc = isHeredoc });
                                    state = ST_VAR_OFFSET;
                                    continue;
                                }
                                if (src[pos] == (byte)'-' && pos + 2 < len && src[pos + 1] == (byte)'>' && IsLabelStart(src[pos + 2]))
                                {
                                    EmitToken(res, T_OBJECT_OPERATOR, src, pos, 2, ref line);
                                    pos += 2;
                                    int np = pos + 1;
                                    while (np < len && IsLabelChar(src[np])) np++;
                                    EmitToken(res, T_STRING, src, pos, np - pos, ref line);
                                    pos = np;
                                    continue;
                                }
                                if (src[pos] == (byte)'?' && pos + 3 < len && src[pos + 1] == (byte)'-' && src[pos + 2] == (byte)'>' && IsLabelStart(src[pos + 3]))
                                {
                                    EmitToken(res, T_NULLSAFE_OBJECT_OPERATOR, src, pos, 3, ref line);
                                    pos += 3;
                                    int np = pos + 1;
                                    while (np < len && IsLabelChar(src[np])) np++;
                                    EmitToken(res, T_STRING, src, pos, np - pos, ref line);
                                    pos = np;
                                    continue;
                                }
                            }
                            continue;
                        }
                    }

                    if (src[pos] == (byte)'{' && pos + 1 < len && src[pos + 1] == (byte)'$')
                    {
                        EmitToken(res, T_CURLY_OPEN, src, pos, 1, ref line);
                        pos++;
                        stack.Push(new LexFrame { State = state, HeredocLabel = heredocLabel, IsHeredoc = isHeredoc });
                        state = ST_IN_SCRIPTING;
                        continue;
                    }

                    int litStart = pos;
                    while (pos < len)
                    {
                        if (state != ST_HEREDOC && src[pos] == endChar) break;
                        if (state == ST_HEREDOC && pos > litStart && (src[pos - 1] == (byte)'\n' || (src[pos - 1] == (byte)'\r' && src[pos] != (byte)'\n')))
                        {
                            int ce, ci;
                            bool cm;
                            if (MatchHeredocClosingLine(src, pos, len, heredocLabel, out ce, out ci, out cm))
                            {
                                break;
                            }
                        }
                        if (src[pos] == (byte)'\\')
                        {
                            pos += (pos + 1 < len) ? 2 : 1;
                            continue;
                        }
                        if (src[pos] == (byte)'$' && pos + 1 < len && (IsLabelStart(src[pos + 1]) || src[pos + 1] == (byte)'{'))
                        {
                            break;
                        }
                        if (src[pos] == (byte)'{' && pos + 1 < len && src[pos + 1] == (byte)'$')
                        {
                            break;
                        }
                        pos++;
                    }
                    if (pos > litStart)
                    {
                        EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, litStart, pos - litStart, ref line);
                    }
                    if (pos >= len && state == ST_HEREDOC && tokenParse && res.ParseErrorMessage == null)
                    {
                        res.ParseErrorMessage = "syntax error, unexpected end of file, expecting variable or heredoc end or \"${\" or \"{$\"";
                        res.ParseErrorLine = line;
                    }
                    continue;
                }

                if (state == ST_VAR_OFFSET)
                {
                    if (src[pos] == (byte)'[' || src[pos] == (byte)'-')
                    {
                        EmitToken(res, (int)src[pos], src, pos, 1, ref line);
                        pos++;
                        continue;
                    }
                    if (src[pos] == (byte)']')
                    {
                        EmitToken(res, (int)']', src, pos, 1, ref line);
                        pos++;
                        LexFrame prev = stack.Pop();
                        state = prev.State;
                        heredocLabel = prev.HeredocLabel;
                        isHeredoc = prev.IsHeredoc;
                        continue;
                    }
                    if (src[pos] == (byte)'$' && pos + 1 < len && IsLabelStart(src[pos + 1]))
                    {
                        int vp = pos + 2;
                        while (vp < len && IsLabelChar(src[vp])) vp++;
                        EmitToken(res, T_VARIABLE, src, pos, vp - pos, ref line);
                        pos = vp;
                        continue;
                    }
                    if (IsAsciiDigit(src[pos]))
                    {
                        int np = pos + 1;
                        while (np < len && (IsAsciiDigit(src[np]) || (src[np] >= (byte)'a' && src[np] <= (byte)'f') || (src[np] >= (byte)'A' && src[np] <= (byte)'F') || src[np] == (byte)'x' || src[np] == (byte)'X' || src[np] == (byte)'b' || src[np] == (byte)'B' || src[np] == (byte)'o' || src[np] == (byte)'O')) np++;
                        EmitToken(res, T_NUM_STRING, src, pos, np - pos, ref line);
                        pos = np;
                        continue;
                    }
                    if (IsLabelStart(src[pos]))
                    {
                        int ip = pos + 1;
                        while (ip < len && IsLabelChar(src[ip])) ip++;
                        EmitToken(res, T_STRING, src, pos, ip - pos, ref line);
                        pos = ip;
                        continue;
                    }
                    LexFrame fallback = stack.Pop();
                    state = fallback.State;
                    heredocLabel = fallback.HeredocLabel;
                    isHeredoc = fallback.IsHeredoc;
                    continue;
                }

                if (state == ST_LOOKING_FOR_VARNAME)
                {
                    if (IsLabelStart(src[pos]))
                    {
                        int ip = pos + 1;
                        while (ip < len && IsLabelChar(src[ip])) ip++;
                        if (ip < len && (src[ip] == (byte)'[' || src[ip] == (byte)'}'))
                        {
                            EmitToken(res, T_STRING_VARNAME, src, pos, ip - pos, ref line);
                            pos = ip;
                            state = ST_IN_SCRIPTING;
                            continue;
                        }
                    }
                    state = ST_IN_SCRIPTING;
                }

                // ST_IN_SCRIPTING
                byte ch = src[pos];

                if (IsWhitespace(ch))
                {
                    int wsStart = pos;
                    while (pos < len && IsWhitespace(src[pos])) pos++;
                    EmitToken(res, T_WHITESPACE, src, wsStart, pos - wsStart, ref line);
                    continue;
                }

                if (ch == (byte)'?' && pos + 1 < len && src[pos + 1] == (byte)'>')
                {
                    int cLen = 2;
                    if (pos + 2 < len)
                    {
                        if (src[pos + 2] == (byte)'\r') cLen += (pos + 3 < len && src[pos + 3] == (byte)'\n') ? 2 : 1;
                        else if (src[pos + 2] == (byte)'\n') cLen += 1;
                    }
                    EmitToken(res, T_CLOSE_TAG, src, pos, cLen, ref line);
                    pos += cLen;
                    state = ST_INITIAL;
                    lookingForProperty = false;
                    continue;
                }

                // Comments & Attributes
                if (ch == (byte)'#' && pos + 1 < len && src[pos + 1] == (byte)'[')
                {
                    EmitToken(res, T_ATTRIBUTE, src, pos, 2, ref line);
                    pos += 2;
                    lookingForProperty = false;
                    continue;
                }
                if ((ch == (byte)'/' && pos + 1 < len && src[pos + 1] == (byte)'/') || ch == (byte)'#')
                {
                    int cStart = pos;
                    pos += (ch == (byte)'#') ? 1 : 2;
                    while (pos < len && src[pos] != (byte)'\n' && src[pos] != (byte)'\r')
                    {
                        if (src[pos] == (byte)'?' && pos + 1 < len && src[pos + 1] == (byte)'>') break;
                        pos++;
                    }
                    EmitToken(res, T_COMMENT, src, cStart, pos - cStart, ref line);
                    continue;
                }
                if (ch == (byte)'/' && pos + 1 < len && src[pos + 1] == (byte)'*')
                {
                    int cStart = pos;
                    bool isDoc = (pos + 2 < len && src[pos + 2] == (byte)'*' && (pos + 3 == len || IsWhitespace(src[pos + 3])));
                    pos += 2;
                    while (pos + 1 < len && !(src[pos] == (byte)'*' && src[pos + 1] == (byte)'/')) pos++;
                    pos = (pos + 1 < len) ? pos + 2 : len;
                    EmitToken(res, isDoc ? T_DOC_COMMENT : T_COMMENT, src, cStart, pos - cStart, ref line);
                    continue;
                }

                // Heredoc / Nowdoc
                if (ch == (byte)'<' && pos + 2 < len && src[pos + 1] == (byte)'<' && src[pos + 2] == (byte)'<')
                {
                    int hp = pos + 3;
                    while (hp < len && IsSpaceOrTab(src[hp])) hp++;
                    byte quoteType = 0;
                    if (hp < len && (src[hp] == (byte)'\'' || src[hp] == (byte)'"'))
                    {
                        quoteType = src[hp];
                        hp++;
                    }
                    if (hp < len && IsLabelStart(src[hp]))
                    {
                        int lblStart = hp;
                        hp++;
                        while (hp < len && IsLabelChar(src[hp])) hp++;
                        int lblEnd = hp;
                        if (quoteType == 0 || (hp < len && src[hp] == quoteType))
                        {
                            if (quoteType != 0) hp++;
                            if (hp < len && (src[hp] == (byte)'\r' || src[hp] == (byte)'\n'))
                            {
                                int nlLen = (src[hp] == (byte)'\r' && hp + 1 < len && src[hp + 1] == (byte)'\n') ? 2 : 1;
                                int tokEnd = hp + nlLen;
                                EmitToken(res, T_START_HEREDOC, src, pos, tokEnd - pos, ref line);
                                heredocLabel = Slice(src, lblStart, lblEnd - lblStart);
                                isHeredoc = (quoteType != (byte)'\'');
                                heredocBodyStart = tokEnd;
                                heredocBodyStartLine = line;
                                pos = tokEnd;
                                state = isHeredoc ? ST_HEREDOC : ST_NOWDOC;
                                lookingForProperty = false;
                                continue;
                            }
                        }
                    }
                }

                // Casts (only when not following ->/?->)
                if (ch == (byte)'(' && !lookingForProperty)
                {
                    int castId;
                    string nonCanon;
                    int castEnd = TryMatchCast(src, pos, len, out castId, out nonCanon);
                    if (castEnd > 0)
                    {
                        if (tokenParse && nonCanon != null)
                        {
                            var w = new PhpTokenEntry();
                            w.ErrorMessage = nonCanon;
                            w.ErrorLine = line;
                            res.Warnings.Add(w);
                        }
                        EmitToken(res, castId, src, pos, castEnd - pos, ref line);
                        pos = castEnd;
                        continue;
                    }
                }

                // Binary string literal prefix b' / b" / b<<<
                if ((ch == (byte)'b' || ch == (byte)'B') && pos + 1 < len && !lookingForProperty)
                {
                    if (src[pos + 1] == (byte)'\'')
                    {
                        int sp = pos + 2;
                        while (sp < len)
                        {
                            if (src[sp] == (byte)'\\') { sp += (sp + 1 < len) ? 2 : 1; continue; }
                            if (src[sp] == (byte)'\'') { sp++; EmitToken(res, T_CONSTANT_ENCAPSED_STRING, src, pos, sp - pos, ref line); pos = sp; break; }
                            sp++;
                        }
                        if (pos == sp) continue;
                        EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, pos, len - pos, ref line);
                        pos = len;
                        continue;
                    }
                    if (src[pos + 1] == (byte)'"')
                    {
                        int cqEnd;
                        string uErr;
                        if (CheckDoubleQuoteConstantOnly(src, pos + 1, len, out cqEnd, out uErr))
                        {
                            if (tokenParse && uErr != null && res.ParseErrorMessage == null)
                            {
                                res.ParseErrorMessage = uErr;
                                res.ParseErrorLine = line;
                            }
                            EmitToken(res, T_CONSTANT_ENCAPSED_STRING, src, pos, cqEnd - pos, ref line);
                            pos = cqEnd;
                            continue;
                        }
                    }
                }

                // Single quoted string
                if (ch == (byte)'\'')
                {
                    int sp = pos + 1;
                    bool closed = false;
                    while (sp < len)
                    {
                        if (src[sp] == (byte)'\\') { sp += (sp + 1 < len) ? 2 : 1; continue; }
                        if (src[sp] == (byte)'\'') { sp++; closed = true; break; }
                        sp++;
                    }
                    if (closed)
                    {
                        EmitToken(res, T_CONSTANT_ENCAPSED_STRING, src, pos, sp - pos, ref line);
                        pos = sp;
                    }
                    else
                    {
                        EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, pos, len - pos, ref line);
                        pos = len;
                    }
                    lookingForProperty = false;
                    continue;
                }

                // Double quoted string
                if (ch == (byte)'"')
                {
                    int cqEnd;
                    string uErr;
                    if (CheckDoubleQuoteConstantOnly(src, pos, len, out cqEnd, out uErr))
                    {
                        if (tokenParse && uErr != null && res.ParseErrorMessage == null)
                        {
                            res.ParseErrorMessage = uErr;
                            res.ParseErrorLine = line;
                        }
                        EmitToken(res, T_CONSTANT_ENCAPSED_STRING, src, pos, cqEnd - pos, ref line);
                        pos = cqEnd;
                    }
                    else
                    {
                        // Check if closing quote exists or has interpolation
                        bool hasInterp = false;
                        int chk = pos + 1;
                        while (chk < len)
                        {
                            if (src[chk] == (byte)'\\') { chk += (chk + 1 < len) ? 2 : 1; continue; }
                            if (src[chk] == (byte)'$') { if (chk + 1 < len && (IsLabelStart(src[chk + 1]) || src[chk + 1] == (byte)'{')) { hasInterp = true; break; } }
                            if (src[chk] == (byte)'{' && chk + 1 < len && src[chk + 1] == (byte)'$') { hasInterp = true; break; }
                            chk++;
                        }
                        if (hasInterp)
                        {
                            EmitToken(res, (int)'"', src, pos, 1, ref line);
                            pos++;
                            state = ST_DOUBLE_QUOTES;
                        }
                        else
                        {
                            EmitToken(res, T_ENCAPSED_AND_WHITESPACE, src, pos, len - pos, ref line);
                            pos = len;
                        }
                    }
                    lookingForProperty = false;
                    continue;
                }

                // Backquote
                if (ch == (byte)'`')
                {
                    EmitToken(res, (int)'`', src, pos, 1, ref line);
                    pos++;
                    state = ST_BACKQUOTE;
                    lookingForProperty = false;
                    continue;
                }

                // Numbers
                if (IsAsciiDigit(ch) || (ch == (byte)'.' && pos + 1 < len && IsAsciiDigit(src[pos + 1])))
                {
                    if (ch == (byte)'0' && pos + 2 < len)
                    {
                        byte p1 = src[pos + 1];
                        if ((p1 == (byte)'x' || p1 == (byte)'X') && IsHexDigit(src[pos + 2]))
                        {
                            bool dummy;
                            int endP = ScanDigitsWithUnderscore(src, pos + 2, len, 16, out dummy);
                            int id = CheckInt64Overflow(src, pos + 2, endP, 16) ? T_DNUMBER : T_LNUMBER;
                            EmitToken(res, id, src, pos, endP - pos, ref line);
                            pos = endP; lookingForProperty = false; continue;
                        }
                        if ((p1 == (byte)'b' || p1 == (byte)'B') && (src[pos + 2] == (byte)'0' || src[pos + 2] == (byte)'1'))
                        {
                            bool dummy;
                            int endP = ScanDigitsWithUnderscore(src, pos + 2, len, 2, out dummy);
                            int id = CheckInt64Overflow(src, pos + 2, endP, 2) ? T_DNUMBER : T_LNUMBER;
                            EmitToken(res, id, src, pos, endP - pos, ref line);
                            pos = endP; lookingForProperty = false; continue;
                        }
                        if ((p1 == (byte)'o' || p1 == (byte)'O') && src[pos + 2] >= (byte)'0' && src[pos + 2] <= (byte)'7')
                        {
                            bool dummy;
                            int endP = ScanDigitsWithUnderscore(src, pos + 2, len, 8, out dummy);
                            int id = CheckInt64Overflow(src, pos + 2, endP, 8) ? T_DNUMBER : T_LNUMBER;
                            EmitToken(res, id, src, pos, endP - pos, ref line);
                            pos = endP; lookingForProperty = false; continue;
                        }
                    }

                    int numStart = pos;
                    bool isFloat = (ch == (byte)'.');
                    bool badOct = false;
                    bool isLegacyOctal = (!isFloat && ch == (byte)'0' && pos + 1 < len && (IsAsciiDigit(src[pos + 1]) || (src[pos + 1] == (byte)'_' && pos + 2 < len && IsAsciiDigit(src[pos + 2]))));
                    if (!isFloat)
                    {
                        pos = ScanDigitsWithUnderscore(src, pos, len, isLegacyOctal ? 8 : 10, out badOct);
                        if (pos < len && src[pos] == (byte)'.')
                        {
                            if (pos + 1 >= len || src[pos + 1] != (byte)'.')
                            {
                                isFloat = true;
                                pos++;
                                bool d2;
                                if (pos < len && IsAsciiDigit(src[pos])) pos = ScanDigitsWithUnderscore(src, pos, len, 10, out d2);
                            }
                        }
                    }
                    else
                    {
                        bool d2;
                        pos = ScanDigitsWithUnderscore(src, pos + 1, len, 10, out d2);
                    }
                    // Exponent
                    if (pos < len && (src[pos] == (byte)'e' || src[pos] == (byte)'E'))
                    {
                        int ep = pos + 1;
                        if (ep < len && (src[ep] == (byte)'+' || src[ep] == (byte)'-')) ep++;
                        if (ep < len && IsAsciiDigit(src[ep]))
                        {
                            bool d3;
                            pos = ScanDigitsWithUnderscore(src, ep, len, 10, out d3);
                            isFloat = true;
                        }
                    }
                    if (!isFloat && badOct)
                    {
                        if (tokenParse && res.ParseErrorMessage == null)
                        {
                            res.ParseErrorMessage = "Invalid numeric literal";
                            res.ParseErrorLine = line;
                        }
                        int tokId = CheckInt64Overflow(src, numStart, pos, 8) ? T_DNUMBER : T_LNUMBER;
                        EmitToken(res, tokId, src, numStart, pos - numStart, ref line);
                        lookingForProperty = false;
                        continue;
                    }
                    if (isFloat)
                    {
                        EmitToken(res, T_DNUMBER, src, numStart, pos - numStart, ref line);
                    }
                    else
                    {
                        int tokId = CheckInt64Overflow(src, numStart, pos, isLegacyOctal ? 8 : 10) ? T_DNUMBER : T_LNUMBER;
                        EmitToken(res, tokId, src, numStart, pos - numStart, ref line);
                    }
                    lookingForProperty = false;
                    continue;
                }

                // Multi-char operators
                if (pos + 2 < len)
                {
                    byte b0 = src[pos], b1 = src[pos + 1], b2 = src[pos + 2];
                    int tri = 0;
                    if (b0 == (byte)'=' && b1 == (byte)'=' && b2 == (byte)'=') tri = T_IS_IDENTICAL;
                    else if (b0 == (byte)'!' && b1 == (byte)'=' && b2 == (byte)'=') tri = T_IS_NOT_IDENTICAL;
                    else if (b0 == (byte)'<' && b1 == (byte)'=' && b2 == (byte)'>') tri = T_SPACESHIP;
                    else if (b0 == (byte)'<' && b1 == (byte)'<' && b2 == (byte)'=') tri = T_SL_EQUAL;
                    else if (b0 == (byte)'>' && b1 == (byte)'>' && b2 == (byte)'=') tri = T_SR_EQUAL;
                    else if (b0 == (byte)'*' && b1 == (byte)'*' && b2 == (byte)'=') tri = T_POW_EQUAL;
                    else if (b0 == (byte)'?' && b1 == (byte)'?' && b2 == (byte)'=') tri = T_COALESCE_EQUAL;
                    else if (b0 == (byte)'?' && b1 == (byte)'-' && b2 == (byte)'>') tri = T_NULLSAFE_OBJECT_OPERATOR;
                    else if (b0 == (byte)'.' && b1 == (byte)'.' && b2 == (byte)'.') tri = T_ELLIPSIS;
                    if (tri != 0)
                    {
                        EmitToken(res, tri, src, pos, 3, ref line);
                        pos += 3;
                        lookingForProperty = (tri == T_NULLSAFE_OBJECT_OPERATOR);
                        continue;
                    }
                }
                if (pos + 1 < len)
                {
                    byte b0 = src[pos], b1 = src[pos + 1];
                    int dbl = 0;
                    if (b0 == (byte)'=' && b1 == (byte)'=') dbl = T_IS_EQUAL;
                    else if ((b0 == (byte)'!' && b1 == (byte)'=') || (b0 == (byte)'<' && b1 == (byte)'>')) dbl = T_IS_NOT_EQUAL;
                    else if (b0 == (byte)'<' && b1 == (byte)'=') dbl = T_IS_SMALLER_OR_EQUAL;
                    else if (b0 == (byte)'>' && b1 == (byte)'=') dbl = T_IS_GREATER_OR_EQUAL;
                    else if (b0 == (byte)'<' && b1 == (byte)'<') dbl = T_SL;
                    else if (b0 == (byte)'>' && b1 == (byte)'>') dbl = T_SR;
                    else if (b0 == (byte)'+' && b1 == (byte)'+') dbl = T_INC;
                    else if (b0 == (byte)'-' && b1 == (byte)'-') dbl = T_DEC;
                    else if (b0 == (byte)'&' && b1 == (byte)'&') dbl = T_BOOLEAN_AND;
                    else if (b0 == (byte)'|' && b1 == (byte)'|') dbl = T_BOOLEAN_OR;
                    else if (b0 == (byte)'*' && b1 == (byte)'*') dbl = T_POW;
                    else if (b0 == (byte)'?' && b1 == (byte)'?') dbl = T_COALESCE;
                    else if (b0 == (byte)':' && b1 == (byte)':') dbl = T_DOUBLE_COLON;
                    else if (b0 == (byte)'-' && b1 == (byte)'>') dbl = T_OBJECT_OPERATOR;
                    else if (b0 == (byte)'=' && b1 == (byte)'>') dbl = T_DOUBLE_ARROW;
                    else if (b0 == (byte)'|' && b1 == (byte)'>') dbl = T_PIPE;
                    else if (b0 == (byte)'+' && b1 == (byte)'=') dbl = T_PLUS_EQUAL;
                    else if (b0 == (byte)'-' && b1 == (byte)'=') dbl = T_MINUS_EQUAL;
                    else if (b0 == (byte)'*' && b1 == (byte)'=') dbl = T_MUL_EQUAL;
                    else if (b0 == (byte)'/' && b1 == (byte)'=') dbl = T_DIV_EQUAL;
                    else if (b0 == (byte)'.' && b1 == (byte)'=') dbl = T_CONCAT_EQUAL;
                    else if (b0 == (byte)'%' && b1 == (byte)'=') dbl = T_MOD_EQUAL;
                    else if (b0 == (byte)'&' && b1 == (byte)'=') dbl = T_AND_EQUAL;
                    else if (b0 == (byte)'|' && b1 == (byte)'=') dbl = T_OR_EQUAL;
                    else if (b0 == (byte)'^' && b1 == (byte)'=') dbl = T_XOR_EQUAL;
                    if (dbl != 0)
                    {
                        EmitToken(res, dbl, src, pos, 2, ref line);
                        pos += 2;
                        lookingForProperty = (dbl == T_OBJECT_OPERATOR);
                        continue;
                    }
                }

                // Ampersand
                if (ch == (byte)'&')
                {
                    int afterAmp = SkipTrivia(src, pos + 1, len);
                    bool followedByVarOrVararg = false;
                    if (afterAmp < len)
                    {
                        if (src[afterAmp] == (byte)'$') followedByVarOrVararg = true;
                        else if (afterAmp + 2 < len && src[afterAmp] == (byte)'.' && src[afterAmp + 1] == (byte)'.' && src[afterAmp + 2] == (byte)'.') followedByVarOrVararg = true;
                    }
                    EmitToken(res, followedByVarOrVararg ? T_AMPERSAND_FOLLOWED_BY_VAR_OR_VARARG : T_AMPERSAND_NOT_FOLLOWED_BY_VAR_OR_VARARG, src, pos, 1, ref line);
                    pos++;
                    lookingForProperty = false;
                    continue;
                }

                // Variable
                if (ch == (byte)'$' && pos + 1 < len && IsLabelStart(src[pos + 1]))
                {
                    int vp = pos + 2;
                    while (vp < len && IsLabelChar(src[vp])) vp++;
                    EmitToken(res, T_VARIABLE, src, pos, vp - pos, ref line);
                    pos = vp;
                    lookingForProperty = false;
                    continue;
                }

                // Leading namespace backslash: \Foo or \Foo\Bar or standalone \
                if (ch == (byte)'\\')
                {
                    if (pos + 1 < len && IsLabelStart(src[pos + 1]) && !lookingForProperty)
                    {
                        int np = pos + 1;
                        while (np < len && IsLabelStart(src[np]))
                        {
                            np++;
                            while (np < len && IsLabelChar(src[np])) np++;
                            if (np + 1 < len && src[np] == (byte)'\\' && IsLabelStart(src[np + 1]))
                            {
                                np++;
                                continue;
                            }
                            break;
                        }
                        EmitToken(res, T_NAME_FULLY_QUALIFIED, src, pos, np - pos, ref line);
                        pos = np;
                        lookingForProperty = false;
                        continue;
                    }
                    EmitToken(res, T_NS_SEPARATOR, src, pos, 1, ref line);
                    pos++;
                    lookingForProperty = false;
                    continue;
                }

                // Identifiers, keywords, qualified names, asymmetric visibility
                if (IsLabelStart(ch))
                {
                    int idStart = pos;
                    int idEnd = pos + 1;
                    while (idEnd < len && IsLabelChar(src[idEnd])) idEnd++;

                    // Check qualified/relative name Foo\Bar or namespace\Foo
                    if (idEnd + 1 < len && src[idEnd] == (byte)'\\' && IsLabelStart(src[idEnd + 1]) && !lookingForProperty)
                    {
                        string firstSeg = Encoding.ASCII.GetString(src, idStart, idEnd - idStart);
                        bool isNsRel = string.Equals(firstSeg, "namespace", StringComparison.OrdinalIgnoreCase);
                        int np = idEnd + 1;
                        while (np < len && IsLabelStart(src[np]))
                        {
                            np++;
                            while (np < len && IsLabelChar(src[np])) np++;
                            if (np + 1 < len && src[np] == (byte)'\\' && IsLabelStart(src[np + 1]))
                            {
                                np++;
                                continue;
                            }
                            break;
                        }
                        EmitToken(res, isNsRel ? T_NAME_RELATIVE : T_NAME_QUALIFIED, src, idStart, np - idStart, ref line);
                        pos = np;
                        lookingForProperty = false;
                        continue;
                    }

                    string word = Encoding.ASCII.GetString(src, idStart, idEnd - idStart);
                    if (lookingForProperty)
                    {
                        EmitToken(res, T_STRING, src, idStart, idEnd - idStart, ref line);
                        pos = idEnd;
                        lookingForProperty = false;
                        continue;
                    }

                    // yield from
                    if (string.Equals(word, "yield", StringComparison.OrdinalIgnoreCase))
                    {
                        int yp = idEnd;
                        while (yp < len && IsWhitespace(src[yp])) yp++;
                        if (yp > idEnd && yp + 4 <= len && MatchAsciiCI(src, yp, "from") && (yp + 4 == len || !IsLabelChar(src[yp + 4])))
                        {
                            EmitToken(res, T_YIELD_FROM, src, idStart, (yp + 4) - idStart, ref line);
                            pos = yp + 4;
                            continue;
                        }
                    }

                    // private(set) / protected(set) / public(set)
                    if (idEnd + 5 <= len && src[idEnd] == (byte)'(' && MatchAsciiCI(src, idEnd + 1, "set") && src[idEnd + 4] == (byte)')')
                    {
                        if (string.Equals(word, "private", StringComparison.OrdinalIgnoreCase))
                        {
                            EmitToken(res, T_PRIVATE_SET, src, idStart, (idEnd + 5) - idStart, ref line);
                            pos = idEnd + 5; continue;
                        }
                        if (string.Equals(word, "protected", StringComparison.OrdinalIgnoreCase))
                        {
                            EmitToken(res, T_PROTECTED_SET, src, idStart, (idEnd + 5) - idStart, ref line);
                            pos = idEnd + 5; continue;
                        }
                        if (string.Equals(word, "public", StringComparison.OrdinalIgnoreCase))
                        {
                            EmitToken(res, T_PUBLIC_SET, src, idStart, (idEnd + 5) - idStart, ref line);
                            pos = idEnd + 5; continue;
                        }
                    }

                    // enum context check: followed by whitespace+identifier (and not '(' / ':' / '=' / ';')
                    if (string.Equals(word, "enum", StringComparison.OrdinalIgnoreCase))
                    {
                        int ep = idEnd;
                        bool sawWs = false;
                        while (ep < len && IsWhitespace(src[ep])) { sawWs = true; ep++; }
                        bool isEnumKw = sawWs && ep < len && IsLabelStart(src[ep]);
                        EmitToken(res, isEnumKw ? T_ENUM : T_STRING, src, idStart, idEnd - idStart, ref line);
                        pos = idEnd;
                        continue;
                    }

                    // __halt_compiler()
                    if (string.Equals(word, "__halt_compiler", StringComparison.OrdinalIgnoreCase))
                    {
                        EmitToken(res, T_HALT_COMPILER, src, idStart, idEnd - idStart, ref line);
                        pos = idEnd;
                        res.HaltCountdown = 3;
                        continue;
                    }

                    int kwId;
                    if (!KeywordMap.TryGetValue(word, out kwId)) kwId = T_STRING;
                    EmitToken(res, kwId, src, idStart, idEnd - idStart, ref line);
                    pos = idEnd;
                    continue;
                }

                // Single-byte punctuation or T_BAD_CHARACTER
                if (ch == (byte)';' || ch == (byte)':' || ch == (byte)',' || ch == (byte)'.' ||
                    ch == (byte)'[' || ch == (byte)']' || ch == (byte)'(' || ch == (byte)')' ||
                    ch == (byte)'|' || ch == (byte)'^' || ch == (byte)'+' || ch == (byte)'-' ||
                    ch == (byte)'/' || ch == (byte)'*' || ch == (byte)'%' || ch == (byte)'!' ||
                    ch == (byte)'~' || ch == (byte)'=' || ch == (byte)'<' || ch == (byte)'>' ||
                    ch == (byte)'@' || ch == (byte)'?' || ch == (byte)'{' || ch == (byte)'}' ||
                    ch == (byte)'$')
                {
                    EmitToken(res, (int)ch, src, pos, 1, ref line);
                    pos++;
                    if (ch == (byte)'}' && stack.Count > 0)
                    {
                        LexFrame prev = stack.Pop();
                        state = prev.State;
                        heredocLabel = prev.HeredocLabel;
                        isHeredoc = prev.IsHeredoc;
                    }
                    lookingForProperty = false;
                    continue;
                }

                EmitToken(res, T_BAD_CHARACTER, src, pos, 1, ref line);
                pos++;
                lookingForProperty = false;
            }

            if (tokenParse)
            {
                ApplyTokenParseSemiReserved(res.Tokens);
            }
            return res;
        }

        private static bool IsSemiReservedKeyword(int id)
        {
            if (id < 272 || id > 354) return false;
            // Magic constants and language keywords >= T_INCLUDE except those never identifiers? Actually PHP allows almost all keywords as semi-reserved except 'class' for class constants only.
            return true;
        }

        private static void ApplyTokenParseSemiReserved(List<PhpTokenEntry> tokens)
        {
            int n = tokens.Count;
            int prevSigIdx = -1;
            // Track structural scope for class body and trait use adaptation
            var scopeStack = new Stack<string>(); // "class", "enum", "fn", "traituse", "block"
            string pendingClassKind = null;
            bool inTraitUseHeader = false;
            int parenDepth = 0;

            for (int i = 0; i < n; i++)
            {
                int id = tokens[i].Id;
                if (id == T_WHITESPACE || id == T_COMMENT || id == T_DOC_COMMENT || id == T_OPEN_TAG || id == T_OPEN_TAG_WITH_ECHO || id == T_CLOSE_TAG)
                {
                    continue;
                }

                string curScope = scopeStack.Count > 0 ? scopeStack.Peek() : "";

                // Rule 1: After :: (T_DOUBLE_COLON), any semi-reserved keyword (including class) becomes T_STRING
                if (prevSigIdx >= 0 && tokens[prevSigIdx].Id == T_DOUBLE_COLON && IsSemiReservedKeyword(id))
                {
                    tokens[i].Id = T_STRING;
                    id = T_STRING;
                }

                // Rule 2: Inside trait use { ... } adaptation block (trait use Foo { namespace as bar; a insteadof b; })
                if (curScope == "traituse" && IsSemiReservedKeyword(id))
                {
                    int prevId = (prevSigIdx >= 0) ? tokens[prevSigIdx].Id : 0;
                    if (prevId == (int)'{' || prevId == (int)';' || prevId == T_AS || prevId == T_INSTEADOF)
                    {
                        bool isVisibilityModifier = false;
                        if (prevId == T_AS && (id == T_PUBLIC || id == T_PROTECTED || id == T_PRIVATE || id == T_FINAL))
                        {
                            // Look ahead: if followed by semicolon, it's a visibility change or alias name? If followed by identifier/keyword, it's visibility modifier.
                            int j = i + 1;
                            while (j < n && (tokens[j].Id == T_WHITESPACE || tokens[j].Id == T_COMMENT || tokens[j].Id == T_DOC_COMMENT)) j++;
                            if (j < n && tokens[j].Id != (int)';') isVisibilityModifier = true;
                        }
                        if (!isVisibilityModifier)
                        {
                            tokens[i].Id = T_STRING;
                            id = T_STRING;
                        }
                    }
                }

                // Rule 3: Inside class/interface/trait/enum member scope
                if ((curScope == "class" || curScope == "enum") && parenDepth == 0)
                {
                    // Method name: function [&] <kw> (
                    if (IsSemiReservedKeyword(id) && prevSigIdx >= 0 && (tokens[prevSigIdx].Id == T_FUNCTION || tokens[prevSigIdx].Id == T_AMPERSAND_FOLLOWED_BY_VAR_OR_VARARG || tokens[prevSigIdx].Id == T_AMPERSAND_NOT_FOLLOWED_BY_VAR_OR_VARARG))
                    {
                        // Verify preceding was function or function &
                        bool afterFn = tokens[prevSigIdx].Id == T_FUNCTION;
                        if (!afterFn && prevSigIdx > 0)
                        {
                            int k = prevSigIdx - 1;
                            while (k >= 0 && (tokens[k].Id == T_WHITESPACE || tokens[k].Id == T_COMMENT || tokens[k].Id == T_DOC_COMMENT)) k--;
                            if (k >= 0 && tokens[k].Id == T_FUNCTION) afterFn = true;
                        }
                        if (afterFn)
                        {
                            int j = i + 1;
                            while (j < n && (tokens[j].Id == T_WHITESPACE || tokens[j].Id == T_COMMENT || tokens[j].Id == T_DOC_COMMENT)) j++;
                            if (j < n && tokens[j].Id == (int)'(')
                            {
                                tokens[i].Id = T_STRING;
                                id = T_STRING;
                            }
                        }
                    }

                    // Enum case name: case <kw>
                    if (curScope == "enum" && IsSemiReservedKeyword(id) && prevSigIdx >= 0 && tokens[prevSigIdx].Id == T_CASE)
                    {
                        tokens[i].Id = T_STRING;
                        id = T_STRING;
                    }

                    // Class constant name: const [type] <kw> =
                    if (IsSemiReservedKeyword(id) && id != T_CLASS)
                    {
                        int j = i + 1;
                        while (j < n && (tokens[j].Id == T_WHITESPACE || tokens[j].Id == T_COMMENT || tokens[j].Id == T_DOC_COMMENT)) j++;
                        if (j < n && tokens[j].Id == (int)'=')
                        {
                            // Scan backward to previous statement boundary ({, ;, or const)
                            int b = i - 1;
                            bool sawConst = false;
                            while (b >= 0)
                            {
                                int bid = tokens[b].Id;
                                if (bid == (int)';' || bid == (int)'{' || bid == (int)'}') break;
                                if (bid == T_CONST) { sawConst = true; break; }
                                b--;
                            }
                            if (sawConst)
                            {
                                tokens[i].Id = T_STRING;
                                id = T_STRING;
                            }
                        }
                    }
                }

                // Track pending scopes and braces
                if (id == (int)'(') parenDepth++;
                else if (id == (int)')' && parenDepth > 0) parenDepth--;

                if (id == T_CLASS || id == T_TRAIT || id == T_INTERFACE)
                {
                    if (prevSigIdx < 0 || tokens[prevSigIdx].Id != T_DOUBLE_COLON)
                    {
                        pendingClassKind = "class";
                    }
                }
                else if (id == T_ENUM)
                {
                    pendingClassKind = "enum";
                }
                else if (id == T_FUNCTION)
                {
                    pendingClassKind = "fn";
                }
                else if (id == T_USE && (curScope == "class" || curScope == "enum"))
                {
                    inTraitUseHeader = true;
                }
                else if (id == (int)';')
                {
                    inTraitUseHeader = false;
                    pendingClassKind = null;
                }
                else if (id == (int)'{' || id == T_CURLY_OPEN || id == T_DOLLAR_OPEN_CURLY_BRACES)
                {
                    if (inTraitUseHeader)
                    {
                        scopeStack.Push("traituse");
                        inTraitUseHeader = false;
                    }
                    else if (pendingClassKind != null)
                    {
                        scopeStack.Push(pendingClassKind);
                        pendingClassKind = null;
                    }
                    else
                    {
                        scopeStack.Push("block");
                    }
                }
                else if (id == (int)'}')
                {
                    if (scopeStack.Count > 0) scopeStack.Pop();
                }

                prevSigIdx = i;
            }
        }
    }
}
'@
        }
        if ($null -eq $script:ALLPhpFiberBaseFnNames) {
            $baseFns = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($fnItem in (Get-ChildItem -Path 'function:' -ErrorAction SilentlyContinue)) {
                [void]$baseFns.Add([string]$fnItem.Name)
            }
            $script:ALLPhpFiberBaseFnNames = $baseFns
        }
        # PHP-owned strings use PhpBytes. Host names/paths remain explicit text
        # boundaries until their separate symbol/source-byte migration is wired.
        function Is-PhpRefCell($value) {
            return ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                $value.PhpType -ceq 'refcell')
        }
        function Is-PhpBytes($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            return ($value -is [AllPhp.ByteValues.PhpBytes])
        }
        function Is-PhpStringValue($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            # Legacy text from an existing builtin is normalized on value entry.
            # This bridge is temporary and is not a claim all text producers moved.
            return ($value -is [AllPhp.ByteValues.PhpBytes] -or $value -is [string])
        }
        function ConvertTo-PhpOwnedValue($value) {
            if ($value -is [string]) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8($value) }
            return $value
        }
        function Get-PhpHostText($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($value -is [string]) { return $value }
            if ($value -is [AllPhp.ByteValues.PhpBytes]) {
                $text=$null
                if ($value.TryDecodeUtf8([ref]$text)) { return $text }
                throw 'ALL PHP byte migration: this host-text boundary still requires valid UTF-8'
            }
            throw 'ALL PHP byte migration: PHP value was used as host metadata without conversion'
        }
