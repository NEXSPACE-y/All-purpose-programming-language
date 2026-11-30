        function Import-AllPhpCachedTypeBlock([string]$tag, [string]$csharpSrc) {
            $rtTag = if ($PSVersionTable.PSEdition -eq 'Core') { 'core_' + [Environment]::Version.Major + '_' + [Environment]::Version.Minor } else { 'netfx_' + [Environment]::Version.Major + '_' + [Environment]::Version.Minor }
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($csharpSrc))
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
                Add-Type -TypeDefinition $csharpSrc -OutputAssembly $tmpDll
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
                Add-Type -TypeDefinition $csharpSrc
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
using System.Diagnostics;
using System.IO;
using System.Threading;
namespace AllPhp.ProcessIo
{
    public static class ProcessPipeHelper
    {
        public static Process StartWithFileLog(string fileName, string arguments, string workDir, string logPath)
        {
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
            Action<Stream> pump = (src) => {
                var buf = new byte[4096];
                try {
                    int n;
                    while ((n = src.Read(buf, 0, buf.Length)) > 0) {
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
            };
            var t1 = new Thread(() => pump(proc.StandardOutput.BaseStream)) { IsBackground = true };
            var t2 = new Thread(() => pump(proc.StandardError.BaseStream)) { IsBackground = true };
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
