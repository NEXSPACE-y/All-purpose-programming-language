# Compiled once per session via Import-AllPhpCachedTypeBlock (C# 5.0 compatible).
$script:ALLPhpSqlite3CsCode = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace AllPhp.Sqlite3Runtime
{
    public enum Sqlite3ValKind
    {
        Null = 5,
        Int64 = 1,
        Double = 2,
        Text = 3,
        Blob = 4
    }

    public sealed class Sqlite3Val
    {
        public Sqlite3ValKind Kind;
        public long IntVal;
        public double DoubleVal;
        public byte[] BytesVal;

        public static Sqlite3Val MakeNull()
        {
            Sqlite3Val v = new Sqlite3Val();
            v.Kind = Sqlite3ValKind.Null;
            return v;
        }

        public static Sqlite3Val MakeInt(long n)
        {
            Sqlite3Val v = new Sqlite3Val();
            v.Kind = Sqlite3ValKind.Int64;
            v.IntVal = n;
            return v;
        }

        public static Sqlite3Val MakeDouble(double d)
        {
            Sqlite3Val v = new Sqlite3Val();
            v.Kind = Sqlite3ValKind.Double;
            v.DoubleVal = d;
            return v;
        }

        public static Sqlite3Val MakeText(byte[] b)
        {
            Sqlite3Val v = new Sqlite3Val();
            v.Kind = Sqlite3ValKind.Text;
            v.BytesVal = b ?? new byte[0];
            return v;
        }

        public static Sqlite3Val MakeBlob(byte[] b)
        {
            Sqlite3Val v = new Sqlite3Val();
            v.Kind = Sqlite3ValKind.Blob;
            v.BytesVal = b ?? new byte[0];
            return v;
        }
    }

    public sealed class Sqlite3OpResult
    {
        public bool Ok;
        public int ErrorCode;
        public int ExtendedErrorCode;
        public int AffectedRows;
        public string ErrorMessage;
        public string RawErrorMessage;
        public Sqlite3Stmt Stmt;
        public Sqlite3Result Result;
        public Sqlite3Blob Blob;
    }

    public sealed class Sqlite3StepRowResult
    {
        public bool HasRow;
        public bool IsError;
        public int ErrorCode;
        public int ExtendedErrorCode;
        public string ErrorMessage;
        public string RawErrorMessage;
        public Sqlite3Val[] Values;
        public int[] ColTypes;
        public string[] ColNames;
    }

    public delegate Sqlite3Val Sqlite3UdfDelegate(int cbId, Sqlite3Val[] args, string[] errBox);
    public delegate void Sqlite3AggStepDelegate(int cbId, long ctxKey, int rowNum, Sqlite3Val[] args, string[] errBox);
    public delegate Sqlite3Val Sqlite3AggFinalDelegate(int cbId, long ctxKey, int rowNum, string[] errBox);
    public delegate int Sqlite3CollationDelegate(int cbId, byte[] a, byte[] b);
    public delegate int Sqlite3AuthorizerDelegate(int cbId, int action, byte[] arg1, byte[] arg2, byte[] dbName, byte[] trigName, string[] errBox);

    public static class Sqlite3Callbacks
    {
        public static Sqlite3UdfDelegate OnUdf;
        public static Sqlite3AggStepDelegate OnAggStep;
        public static Sqlite3AggFinalDelegate OnAggFinal;
        public static Sqlite3CollationDelegate OnCollation;
        public static Sqlite3AuthorizerDelegate OnAuthorizer;
    }

    internal static class Sqlite3Native
    {
        public const string Lib = "winsqlite3.dll";
        public const int SQLITE_OK = 0;
        public const int SQLITE_ERROR = 1;
        public const int SQLITE_BUSY = 5;
        public const int SQLITE_ROW = 100;
        public const int SQLITE_DONE = 101;
        public const int SQLITE_UTF8 = 1;
        public const int SQLITE_DETERMINISTIC = 0x800;
        public const int SQLITE_OPEN_URI = 0x40;
        public const int SQLITE_DBCONFIG_DEFENSIVE = 1010;
        public const int SQLITE_DBCONFIG_ENABLE_LOAD_EXTENSION = 1005;

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        public delegate void NativeFuncDel(IntPtr ctx, int argc, IntPtr argv);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        public delegate void NativeFinalDel(IntPtr ctx);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        public delegate int NativeCompareDel(IntPtr userData, int lenA, IntPtr ptrA, int lenB, IntPtr ptrB);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        public delegate int NativeAuthDel(IntPtr userData, int action, IntPtr a1, IntPtr a2, IntPtr dbName, IntPtr trigName);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_libversion();

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_libversion_number();

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_open_v2(IntPtr filename, out IntPtr db, int flags, IntPtr zVfs);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_close(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_close_v2(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_busy_timeout(IntPtr db, int ms);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_errcode(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_extended_errcode(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_extended_result_codes(IntPtr db, int onoff);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_errmsg(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_changes(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern long sqlite3_last_insert_rowid(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_exec(IntPtr db, IntPtr sql, IntPtr callback, IntPtr arg, out IntPtr errmsg);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_free(IntPtr ptr);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_prepare_v2(IntPtr db, IntPtr zSql, int nByte, out IntPtr ppStmt, out IntPtr pzTail);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_step(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_reset(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_finalize(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_clear_bindings(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_parameter_count(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_parameter_index(IntPtr stmt, IntPtr zName);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_bind_parameter_name(IntPtr stmt, int i);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_null(IntPtr stmt, int i);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_int64(IntPtr stmt, int i, long v);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_double(IntPtr stmt, int i, double v);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_text(IntPtr stmt, int i, IntPtr zData, int nData, IntPtr xDel);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_bind_blob(IntPtr stmt, int i, IntPtr pData, int nData, IntPtr xDel);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_column_count(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_column_type(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_name(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern long sqlite3_column_int64(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern double sqlite3_column_double(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_text(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_blob(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_column_bytes(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_sql(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_expanded_sql(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_stmt_readonly(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_stmt_busy(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_stmt_isexplain(IntPtr stmt);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_stmt_explain(IntPtr stmt, int eMode);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_get_autocommit(IntPtr db);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_decltype(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_table_name(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_column_origin_name(IntPtr stmt, int iCol);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_db_config")]
        public static extern int sqlite3_db_config_int(IntPtr db, int op, int val, IntPtr pUnused);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_create_function_v2(
            IntPtr db, IntPtr zFunctionName, int nArg, int eTextRep, IntPtr pApp,
            NativeFuncDel xFunc, NativeFuncDel xStep, NativeFinalDel xFinal, IntPtr xDestroy);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_user_data(IntPtr ctx);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_aggregate_context(IntPtr ctx, int nBytes);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_value_type(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern long sqlite3_value_int64(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern double sqlite3_value_double(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_value_text(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_value_blob(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_value_bytes(IntPtr val);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_null(IntPtr ctx);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_int64(IntPtr ctx, long v);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_double(IntPtr ctx, double v);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_text(IntPtr ctx, IntPtr zData, int nByte, IntPtr xDel);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_blob(IntPtr ctx, IntPtr pData, int nByte, IntPtr xDel);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern void sqlite3_result_error(IntPtr ctx, IntPtr zMsg, int nByte);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_create_collation_v2(
            IntPtr db, IntPtr zName, int eTextRep, IntPtr pArg,
            NativeCompareDel xCompare, IntPtr xDestroy);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_set_authorizer(IntPtr db, NativeAuthDel xAuth, IntPtr pUserData);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_blob_open(
            IntPtr db, IntPtr zDb, IntPtr zTable, IntPtr zColumn, long iRow, int flags, out IntPtr ppBlob);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_blob_close(IntPtr pBlob);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_blob_bytes(IntPtr pBlob);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_blob_read(IntPtr pBlob, IntPtr Z, int N, int iOffset);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_blob_write(IntPtr pBlob, IntPtr z, int n, int iOffset);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern IntPtr sqlite3_backup_init(IntPtr pDest, IntPtr zDestName, IntPtr pSource, IntPtr zSourceName);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_backup_step(IntPtr p, int nPage);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_backup_finish(IntPtr p);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_enable_load_extension(IntPtr db, int onoff);

        [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
        public static extern int sqlite3_load_extension(IntPtr db, IntPtr zFile, IntPtr zProc, out IntPtr pzErrMsg);
    }

    internal static class MarshalUtil
    {
        public static readonly UTF8Encoding Utf8 = new UTF8Encoding(false, false);

        public static IntPtr AllocZeroTerminated(byte[] b)
        {
            if (b == null) b = new byte[0];
            IntPtr p = Marshal.AllocHGlobal(b.Length + 1);
            if (b.Length > 0) Marshal.Copy(b, 0, p, b.Length);
            Marshal.WriteByte(p, b.Length, 0);
            return p;
        }

        public static IntPtr AllocZeroTerminated(string s)
        {
            byte[] b = string.IsNullOrEmpty(s) ? new byte[0] : Utf8.GetBytes(s);
            return AllocZeroTerminated(b);
        }

        public static byte[] ReadBytes(IntPtr p, int len)
        {
            if (p == IntPtr.Zero || len <= 0) return new byte[0];
            byte[] b = new byte[len];
            Marshal.Copy(p, b, 0, len);
            return b;
        }

        public static string ReadCStringUtf8(IntPtr p)
        {
            if (p == IntPtr.Zero) return null;
            int len = 0;
            while (Marshal.ReadByte(p, len) != 0) len++;
            if (len == 0) return "";
            byte[] b = new byte[len];
            Marshal.Copy(p, b, 0, len);
            return Utf8.GetString(b);
        }

        public static byte[] ReadCStringBytes(IntPtr p)
        {
            if (p == IntPtr.Zero) return null;
            int len = 0;
            while (Marshal.ReadByte(p, len) != 0) len++;
            if (len == 0) return new byte[0];
            byte[] b = new byte[len];
            Marshal.Copy(p, b, 0, len);
            return b;
        }
    }

    public sealed class Sqlite3Blob
    {
        public Sqlite3Db Owner;
        public IntPtr Handle;
        public int Length;
        public long Position;
        public bool ReadOnly;
        public bool Closed;

        public Sqlite3Blob(Sqlite3Db owner, IntPtr handle, bool readOnly)
        {
            this.Owner = owner;
            this.Handle = handle;
            this.Length = Sqlite3Native.sqlite3_blob_bytes(handle);
            this.Position = 0;
            this.ReadOnly = readOnly;
            this.Closed = false;
        }

        public byte[] Read(int count)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return new byte[0];
            if (count <= 0 || this.Position >= this.Length) return new byte[0];
            int avail = this.Length - (int)this.Position;
            int n = count < avail ? count : avail;
            IntPtr buf = Marshal.AllocHGlobal(n);
            try
            {
                int rc = Sqlite3Native.sqlite3_blob_read(this.Handle, buf, n, (int)this.Position);
                if (rc != Sqlite3Native.SQLITE_OK) return new byte[0];
                byte[] res = new byte[n];
                Marshal.Copy(buf, res, 0, n);
                this.Position += n;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(buf);
            }
        }

        public int Write(byte[] data, out string warnMsg)
        {
            warnMsg = null;
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                warnMsg = " supplied resource is not a valid stream resource";
                return -1;
            }
            if (this.ReadOnly)
            {
                warnMsg = "Can't write to blob stream: is open as read only";
                return -1;
            }
            if (data == null) data = new byte[0];
            if (this.Position + data.Length > this.Length)
            {
                warnMsg = "It is not possible to increase the size of a BLOB";
                return -1;
            }
            if (data.Length == 0) return 0;
            IntPtr buf = Marshal.AllocHGlobal(data.Length);
            try
            {
                Marshal.Copy(data, 0, buf, data.Length);
                int rc = Sqlite3Native.sqlite3_blob_write(this.Handle, buf, data.Length, (int)this.Position);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    warnMsg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Owner.Handle)) ?? "Failed to write blob";
                    return -1;
                }
                this.Position += data.Length;
                return data.Length;
            }
            finally
            {
                Marshal.FreeHGlobal(buf);
            }
        }

        public int Seek(long offset, int whence)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            long target = offset;
            if (whence == 1) target = this.Position + offset;
            else if (whence == 2) target = (long)this.Length + offset;
            else if (whence != 0) return -1;
            if (target < 0 || target > this.Length) return -1;
            this.Position = target;
            return 0;
        }

        public bool Eof()
        {
            return this.Closed || this.Position >= this.Length;
        }

        public bool Close()
        {
            if (this.Closed) return true;
            this.Closed = true;
            if (this.Handle != IntPtr.Zero)
            {
                Sqlite3Native.sqlite3_blob_close(this.Handle);
                this.Handle = IntPtr.Zero;
            }
            return true;
        }
    }

    public sealed class Sqlite3Result
    {
        public Sqlite3Stmt Stmt;
        public Sqlite3Db Db;
        public bool Finalized;
        public int NumColumns;
        public string[] ColNames;
        public bool HasBufferedRow;
        public Sqlite3StepRowResult BufferedRow;

        public Sqlite3Result(Sqlite3Db db, Sqlite3Stmt stmt, int numCols, string[] colNames, Sqlite3StepRowResult firstRow)
        {
            this.Db = db;
            this.Stmt = stmt;
            this.Finalized = false;
            this.NumColumns = numCols;
            this.ColNames = colNames ?? new string[0];
            if (firstRow != null && firstRow.HasRow)
            {
                this.HasBufferedRow = true;
                this.BufferedRow = firstRow;
            }
        }

        public string ColumnName(int col)
        {
            if (this.Finalized || col < 0 || col >= this.NumColumns) return null;
            return this.ColNames[col];
        }

        public int ColumnType(int col)
        {
            if (this.Finalized || col < 0 || col >= this.NumColumns) return -1;
            if (this.Stmt != null && this.Stmt.CurrentColTypes != null && col < this.Stmt.CurrentColTypes.Length)
            {
                return this.Stmt.CurrentColTypes[col];
            }
            return -1;
        }

        public Sqlite3StepRowResult FetchRow()
        {
            if (this.Finalized || this.Stmt == null || this.Stmt.Closed)
            {
                Sqlite3StepRowResult empty = new Sqlite3StepRowResult();
                empty.HasRow = false;
                return empty;
            }
            if (this.HasBufferedRow)
            {
                this.HasBufferedRow = false;
                Sqlite3StepRowResult r = this.BufferedRow;
                this.BufferedRow = null;
                this.Stmt.CurrentColTypes = r.ColTypes;
                return r;
            }
            if (this.NumColumns == 0 && this.Stmt.OwnedByQuery)
            {
                Sqlite3StepRowResult empty0 = new Sqlite3StepRowResult();
                empty0.HasRow = false;
                return empty0;
            }
            return this.Stmt.StepInternal();
        }

        public bool Reset()
        {
            if (this.Finalized || this.Stmt == null || this.Stmt.Closed) return false;
            this.HasBufferedRow = false;
            this.BufferedRow = null;
            return this.Stmt.ResetForResult(this);
        }

        public bool FinalizeResult()
        {
            this.HasBufferedRow = false;
            this.BufferedRow = null;
            this.Finalized = true;
            if (this.Stmt != null && this.Stmt.OwnedByQuery && !this.Stmt.Closed)
            {
                this.Stmt.Close();
            }
            return true;
        }
    }

    public sealed class Sqlite3Stmt
    {
        public Sqlite3Db Db;
        public IntPtr Handle;
        public bool Closed;
        public bool OwnedByQuery;
        public int ParamCount;
        public int[] CurrentColTypes;
        public string[] ColNames;
        public Sqlite3StepRowResult PdoBufferedRow;
        public bool PdoHasBufferedRow;

        public Sqlite3Stmt(Sqlite3Db db, IntPtr handle, bool ownedByQuery)
        {
            this.Db = db;
            this.Handle = handle;
            this.Closed = false;
            this.OwnedByQuery = ownedByQuery;
            this.ParamCount = Sqlite3Native.sqlite3_bind_parameter_count(handle);
        }

        public int FindParamIndex(string nameOrNum, out bool invalidIdx)
        {
            invalidIdx = false;
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            if (string.IsNullOrEmpty(nameOrNum)) { invalidIdx = true; return 0; }
            string cand = nameOrNum;
            if (cand[0] != ':' && cand[0] != '@' && cand[0] != '$')
            {
                cand = ":" + cand;
            }
            IntPtr p = MarshalUtil.AllocZeroTerminated(cand);
            try
            {
                int idx = Sqlite3Native.sqlite3_bind_parameter_index(this.Handle, p);
                if (idx > 0) return idx;
            }
            finally { Marshal.FreeHGlobal(p); }

            // Retry with literal name (e.g. if already prefixed or differently formatted)
            if (!string.Equals(cand, nameOrNum, StringComparison.Ordinal))
            {
                IntPtr p2 = MarshalUtil.AllocZeroTerminated(nameOrNum);
                try
                {
                    int idx2 = Sqlite3Native.sqlite3_bind_parameter_index(this.Handle, p2);
                    if (idx2 > 0) return idx2;
                }
                finally { Marshal.FreeHGlobal(p2); }
            }
            return 0;
        }

        public bool BindVal(int idx, Sqlite3Val v)
        {
            if (this.Closed || this.Handle == IntPtr.Zero || idx < 1 || idx > this.ParamCount) return false;
            int rc;
            if (v == null || v.Kind == Sqlite3ValKind.Null)
            {
                rc = Sqlite3Native.sqlite3_bind_null(this.Handle, idx);
            }
            else if (v.Kind == Sqlite3ValKind.Int64)
            {
                rc = Sqlite3Native.sqlite3_bind_int64(this.Handle, idx, v.IntVal);
            }
            else if (v.Kind == Sqlite3ValKind.Double)
            {
                rc = Sqlite3Native.sqlite3_bind_double(this.Handle, idx, v.DoubleVal);
            }
            else if (v.Kind == Sqlite3ValKind.Blob)
            {
                byte[] b = v.BytesVal ?? new byte[0];
                IntPtr p = Marshal.AllocHGlobal(b.Length > 0 ? b.Length : 1);
                try
                {
                    if (b.Length > 0) Marshal.Copy(b, 0, p, b.Length);
                    rc = Sqlite3Native.sqlite3_bind_blob(this.Handle, idx, p, b.Length, new IntPtr(-1));
                }
                finally { Marshal.FreeHGlobal(p); }
            }
            else
            {
                byte[] b = v.BytesVal ?? new byte[0];
                IntPtr p = Marshal.AllocHGlobal(b.Length > 0 ? b.Length : 1);
                try
                {
                    if (b.Length > 0) Marshal.Copy(b, 0, p, b.Length);
                    rc = Sqlite3Native.sqlite3_bind_text(this.Handle, idx, p, b.Length, new IntPtr(-1));
                }
                finally { Marshal.FreeHGlobal(p); }
            }
            return rc == Sqlite3Native.SQLITE_OK;
        }

        public bool ClearBindings()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_clear_bindings(this.Handle) == Sqlite3Native.SQLITE_OK;
        }

        public bool Reset()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            this.CurrentColTypes = null;
            return Sqlite3Native.sqlite3_reset(this.Handle) == Sqlite3Native.SQLITE_OK;
        }

        public bool ReadOnly()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_stmt_readonly(this.Handle) != 0;
        }

        public bool Busy()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_stmt_busy(this.Handle) != 0;
        }

        public int ExplainMode()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_stmt_isexplain(this.Handle);
        }

        public int SetExplainMode(int mode)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            return Sqlite3Native.sqlite3_stmt_explain(this.Handle, mode);
        }

        public string GetSql(bool expanded)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return null;
            if (expanded)
            {
                IntPtr pExp = Sqlite3Native.sqlite3_expanded_sql(this.Handle);
                if (pExp == IntPtr.Zero) return null;
                try { return MarshalUtil.ReadCStringUtf8(pExp); }
                finally { Sqlite3Native.sqlite3_free(pExp); }
            }
            IntPtr pSql = Sqlite3Native.sqlite3_sql(this.Handle);
            return MarshalUtil.ReadCStringUtf8(pSql);
        }

        internal Sqlite3StepRowResult StepInternal()
        {
            Sqlite3StepRowResult rr = new Sqlite3StepRowResult();
            if (this.Closed || this.Handle == IntPtr.Zero || this.Db == null || this.Db.Closed)
            {
                rr.HasRow = false;
                return rr;
            }
            this.Db.LastCallbackError = null;
            int rc = Sqlite3Native.sqlite3_step(this.Handle);
            if (rc == Sqlite3Native.SQLITE_ROW)
            {
                int cols = Sqlite3Native.sqlite3_column_count(this.Handle);
                string[] cNames = new string[cols];
                int[] cTypes = new int[cols];
                Sqlite3Val[] vals = new Sqlite3Val[cols];
                for (int i = 0; i < cols; i++)
                {
                    cNames[i] = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_column_name(this.Handle, i)) ?? "";
                    int ct = Sqlite3Native.sqlite3_column_type(this.Handle, i);
                    cTypes[i] = ct;
                    if (ct == 1)
                    {
                        vals[i] = Sqlite3Val.MakeInt(Sqlite3Native.sqlite3_column_int64(this.Handle, i));
                    }
                    else if (ct == 2)
                    {
                        vals[i] = Sqlite3Val.MakeDouble(Sqlite3Native.sqlite3_column_double(this.Handle, i));
                    }
                    else if (ct == 3)
                    {
                        int nBytes = Sqlite3Native.sqlite3_column_bytes(this.Handle, i);
                        byte[] b = MarshalUtil.ReadBytes(Sqlite3Native.sqlite3_column_text(this.Handle, i), nBytes);
                        vals[i] = Sqlite3Val.MakeText(b);
                    }
                    else if (ct == 4)
                    {
                        int nBytes = Sqlite3Native.sqlite3_column_bytes(this.Handle, i);
                        byte[] b = MarshalUtil.ReadBytes(Sqlite3Native.sqlite3_column_blob(this.Handle, i), nBytes);
                        vals[i] = Sqlite3Val.MakeBlob(b);
                    }
                    else
                    {
                        vals[i] = Sqlite3Val.MakeNull();
                    }
                }
                this.ColNames = cNames;
                this.CurrentColTypes = cTypes;
                rr.HasRow = true;
                rr.ColNames = cNames;
                rr.ColTypes = cTypes;
                rr.Values = vals;
                return rr;
            }
            if (rc == Sqlite3Native.SQLITE_DONE)
            {
                this.CurrentColTypes = null;
                if (Sqlite3Native.sqlite3_column_count(this.Handle) == 0)
                {
                    Sqlite3Native.sqlite3_reset(this.Handle);
                }
                rr.HasRow = false;
                return rr;
            }
            rr.IsError = true;
            rr.ErrorCode = Sqlite3Native.sqlite3_errcode(this.Db.Handle);
            rr.ExtendedErrorCode = Sqlite3Native.sqlite3_extended_errcode(this.Db.Handle);
            string rawErrMsg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Db.Handle)) ?? "";
            rr.RawErrorMessage = rawErrMsg;
            rr.ErrorMessage = rawErrMsg.Length > 0 ? ("Unable to execute statement: " + rawErrMsg) : "Unable to execute statement";
            Sqlite3Native.sqlite3_reset(this.Handle);
            return rr;
        }

        public Sqlite3OpResult Execute()
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero || this.Db == null || this.Db.Closed)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            Sqlite3Native.sqlite3_reset(this.Handle);
            this.CurrentColTypes = null;
            Sqlite3StepRowResult first = StepInternal();
            if (first.IsError)
            {
                res.Ok = false;
                res.ErrorCode = first.ErrorCode;
                res.ExtendedErrorCode = first.ExtendedErrorCode;
                res.ErrorMessage = first.ErrorMessage;
                return res;
            }
            int cols = Sqlite3Native.sqlite3_column_count(this.Handle);
            string[] names = new string[cols];
            for (int i = 0; i < cols; i++)
            {
                names[i] = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_column_name(this.Handle, i)) ?? "";
            }
            this.ColNames = names;
            res.Ok = true;
            if (this.OwnedByQuery)
            {
                res.Result = new Sqlite3Result(this.Db, this, cols, names, first);
            }
            else
            {
                Sqlite3Native.sqlite3_reset(this.Handle);
                this.CurrentColTypes = first.HasRow ? first.ColTypes : null;
                res.Result = new Sqlite3Result(this.Db, this, cols, names, null);
            }
            return res;
        }

        internal bool ResetForResult(Sqlite3Result r)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            Sqlite3Native.sqlite3_reset(this.Handle);
            this.CurrentColTypes = null;
            Sqlite3StepRowResult first = StepInternal();
            if (first.IsError) return false;
            if (first.HasRow)
            {
                r.HasBufferedRow = true;
                r.BufferedRow = first;
            }
            return true;
        }

        public int ColumnCount()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_column_count(this.Handle);
        }

        public string ColumnNameAt(int col)
        {
            if (this.Closed || this.Handle == IntPtr.Zero || col < 0 || col >= ColumnCount()) return null;
            return MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_column_name(this.Handle, col)) ?? "";
        }

        public string ColumnDeclTypeAt(int col)
        {
            if (this.Closed || this.Handle == IntPtr.Zero || col < 0 || col >= ColumnCount()) return null;
            IntPtr p = Sqlite3Native.sqlite3_column_decltype(this.Handle, col);
            return p == IntPtr.Zero ? null : MarshalUtil.ReadCStringUtf8(p);
        }

        public string ColumnTableAt(int col)
        {
            if (this.Closed || this.Handle == IntPtr.Zero || col < 0 || col >= ColumnCount()) return null;
            IntPtr p = Sqlite3Native.sqlite3_column_table_name(this.Handle, col);
            return p == IntPtr.Zero ? null : MarshalUtil.ReadCStringUtf8(p);
        }

        public string ParamNameAt(int idx)
        {
            if (this.Closed || this.Handle == IntPtr.Zero || idx < 1 || idx > this.ParamCount) return null;
            IntPtr p = Sqlite3Native.sqlite3_bind_parameter_name(this.Handle, idx);
            return p == IntPtr.Zero ? null : MarshalUtil.ReadCStringUtf8(p);
        }

        public Sqlite3StepRowResult StepRowPdo()
        {
            if (this.PdoHasBufferedRow)
            {
                this.PdoHasBufferedRow = false;
                Sqlite3StepRowResult br = this.PdoBufferedRow;
                this.PdoBufferedRow = null;
                if (br != null) this.CurrentColTypes = br.ColTypes;
                return br;
            }
            if (ColumnCount() == 0)
            {
                Sqlite3StepRowResult empty0 = new Sqlite3StepRowResult();
                empty0.HasRow = false;
                return empty0;
            }
            return StepInternal();
        }

        public Sqlite3OpResult ExecutePdo(out int affectedRows)
        {
            affectedRows = 0;
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero || this.Db == null || this.Db.Closed)
            {
                res.Ok = false;
                res.ErrorCode = 0;
                res.ErrorMessage = "Statement closed";
                res.RawErrorMessage = "Statement closed";
                return res;
            }
            this.PdoHasBufferedRow = false;
            this.PdoBufferedRow = null;
            Sqlite3Native.sqlite3_reset(this.Handle);
            this.CurrentColTypes = null;
            int cols = Sqlite3Native.sqlite3_column_count(this.Handle);
            Sqlite3StepRowResult first = StepInternal();
            if (first.IsError)
            {
                res.Ok = false;
                res.ErrorCode = first.ErrorCode;
                res.ExtendedErrorCode = first.ExtendedErrorCode;
                res.ErrorMessage = first.RawErrorMessage ?? first.ErrorMessage;
                res.RawErrorMessage = first.RawErrorMessage ?? first.ErrorMessage;
                return res;
            }
            if (cols == 0)
            {
                affectedRows = (this.Db != null && !this.Db.Closed) ? this.Db.Changes() : 0;
                res.AffectedRows = affectedRows;
                res.Ok = true;
                return res;
            }
            string[] names = new string[cols];
            for (int i = 0; i < cols; i++)
            {
                names[i] = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_column_name(this.Handle, i)) ?? "";
            }
            this.ColNames = names;
            if (first.HasRow)
            {
                this.PdoBufferedRow = first;
                this.PdoHasBufferedRow = true;
            }
            res.AffectedRows = 0;
            res.Ok = true;
            return res;
        }

        public bool CloseCursorPdo()
        {
            this.PdoHasBufferedRow = false;
            this.PdoBufferedRow = null;
            return Reset();
        }

        public bool Close()
        {
            if (this.Closed) return true;
            this.Closed = true;
            if (this.Handle != IntPtr.Zero)
            {
                Sqlite3Native.sqlite3_finalize(this.Handle);
                this.Handle = IntPtr.Zero;
            }
            return true;
        }
    }

    public sealed class Sqlite3Db
    {
        public IntPtr Handle;
        public bool Closed;
        public bool EnableExceptions;
        public int CallbackDepth;
        public string LastCallbackError;
        public int CurrentAuthorizerCbId;
        public List<Sqlite3Stmt> OpenStmts = new List<Sqlite3Stmt>();
        public List<Sqlite3Blob> OpenBlobs = new List<Sqlite3Blob>();
        public List<int> RegisteredCallbackIds = new List<int>();

        private static long _nextAggCtxKey = 0;
        private static readonly Dictionary<long, int> _aggRowCounts = new Dictionary<long, int>();
        private static readonly object _cbLock = new object();
        private static readonly Dictionary<int, Sqlite3Db> _cbIdToDb = new Dictionary<int, Sqlite3Db>();
        private static int _nextCbId = 1;

        // Pinned static delegates to prevent GC of native callbacks
        private static readonly Sqlite3Native.NativeFuncDel _nativeUdf = new Sqlite3Native.NativeFuncDel(NativeUdfThunk);
        private static readonly Sqlite3Native.NativeFuncDel _nativeAggStep = new Sqlite3Native.NativeFuncDel(NativeAggStepThunk);
        private static readonly Sqlite3Native.NativeFinalDel _nativeAggFinal = new Sqlite3Native.NativeFinalDel(NativeAggFinalThunk);
        private static readonly Sqlite3Native.NativeCompareDel _nativeCollation = new Sqlite3Native.NativeCompareDel(NativeCollationThunk);
        private static readonly Sqlite3Native.NativeAuthDel _nativeAuth = new Sqlite3Native.NativeAuthDel(NativeAuthThunk);

        public static string LibVersion()
        {
            return MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_libversion()) ?? "";
        }

        public static int LibVersionNumber()
        {
            return Sqlite3Native.sqlite3_libversion_number();
        }

        private static int RegisterCbOwner(Sqlite3Db db)
        {
            lock (_cbLock)
            {
                int id = _nextCbId++;
                _cbIdToDb[id] = db;
                db.RegisteredCallbackIds.Add(id);
                return id;
            }
        }

        private static Sqlite3Db GetCbOwner(int cbId)
        {
            lock (_cbLock)
            {
                Sqlite3Db d;
                return _cbIdToDb.TryGetValue(cbId, out d) ? d : null;
            }
        }

        private static Sqlite3Val[] ExtractNativeArgs(int argc, IntPtr argv)
        {
            Sqlite3Val[] args = new Sqlite3Val[argc];
            for (int i = 0; i < argc; i++)
            {
                IntPtr vp = Marshal.ReadIntPtr(argv, i * IntPtr.Size);
                int vt = Sqlite3Native.sqlite3_value_type(vp);
                if (vt == 1) args[i] = Sqlite3Val.MakeInt(Sqlite3Native.sqlite3_value_int64(vp));
                else if (vt == 2) args[i] = Sqlite3Val.MakeDouble(Sqlite3Native.sqlite3_value_double(vp));
                else if (vt == 3)
                {
                    int nb = Sqlite3Native.sqlite3_value_bytes(vp);
                    args[i] = Sqlite3Val.MakeText(MarshalUtil.ReadBytes(Sqlite3Native.sqlite3_value_text(vp), nb));
                }
                else if (vt == 4)
                {
                    int nb = Sqlite3Native.sqlite3_value_bytes(vp);
                    args[i] = Sqlite3Val.MakeBlob(MarshalUtil.ReadBytes(Sqlite3Native.sqlite3_value_blob(vp), nb));
                }
                else args[i] = Sqlite3Val.MakeNull();
            }
            return args;
        }

        private static void ApplyNativeResult(IntPtr ctx, Sqlite3Val res)
        {
            if (res == null || res.Kind == Sqlite3ValKind.Null)
            {
                Sqlite3Native.sqlite3_result_null(ctx);
                return;
            }
            if (res.Kind == Sqlite3ValKind.Int64)
            {
                Sqlite3Native.sqlite3_result_int64(ctx, res.IntVal);
                return;
            }
            if (res.Kind == Sqlite3ValKind.Double)
            {
                Sqlite3Native.sqlite3_result_double(ctx, res.DoubleVal);
                return;
            }
            byte[] b = res.BytesVal ?? new byte[0];
            IntPtr p = Marshal.AllocHGlobal(b.Length > 0 ? b.Length : 1);
            try
            {
                if (b.Length > 0) Marshal.Copy(b, 0, p, b.Length);
                if (res.Kind == Sqlite3ValKind.Blob)
                {
                    Sqlite3Native.sqlite3_result_blob(ctx, p, b.Length, new IntPtr(-1));
                }
                else
                {
                    Sqlite3Native.sqlite3_result_text(ctx, p, b.Length, new IntPtr(-1));
                }
            }
            finally { Marshal.FreeHGlobal(p); }
        }

        private static void SetNativeError(IntPtr ctx, string msg)
        {
            byte[] b = MarshalUtil.Utf8.GetBytes(msg ?? "Error in callback");
            IntPtr p = Marshal.AllocHGlobal(b.Length > 0 ? b.Length : 1);
            try
            {
                if (b.Length > 0) Marshal.Copy(b, 0, p, b.Length);
                Sqlite3Native.sqlite3_result_error(ctx, p, b.Length);
            }
            finally { Marshal.FreeHGlobal(p); }
        }

        private static void NativeUdfThunk(IntPtr ctx, int argc, IntPtr argv)
        {
            int cbId = Sqlite3Native.sqlite3_user_data(ctx).ToInt32();
            Sqlite3Db db = GetCbOwner(cbId);
            if (db != null) db.CallbackDepth++;
            try
            {
                Sqlite3UdfDelegate h = Sqlite3Callbacks.OnUdf;
                if (h == null) { Sqlite3Native.sqlite3_result_null(ctx); return; }
                Sqlite3Val[] args = ExtractNativeArgs(argc, argv);
                string[] errBox = new string[1];
                Sqlite3Val r = h(cbId, args, errBox);
                string errMsg = errBox[0];
                if (!string.IsNullOrEmpty(errMsg))
                {
                    if (db != null) db.LastCallbackError = errMsg;
                    SetNativeError(ctx, errMsg);
                    return;
                }
                ApplyNativeResult(ctx, r);
            }
            catch (Exception ex)
            {
                if (db != null) db.LastCallbackError = ex.Message;
                SetNativeError(ctx, ex.Message);
            }
            finally
            {
                if (db != null) db.CallbackDepth--;
            }
        }

        private static void NativeAggStepThunk(IntPtr ctx, int argc, IntPtr argv)
        {
            int cbId = Sqlite3Native.sqlite3_user_data(ctx).ToInt32();
            Sqlite3Db db = GetCbOwner(cbId);
            if (db != null) db.CallbackDepth++;
            try
            {
                Sqlite3AggStepDelegate h = Sqlite3Callbacks.OnAggStep;
                if (h == null) return;
                IntPtr aggMem = Sqlite3Native.sqlite3_aggregate_context(ctx, 8);
                if (aggMem == IntPtr.Zero) return;
                long ctxKey = Marshal.ReadInt64(aggMem, 0);
                int rowNum = 1;
                lock (_aggRowCounts)
                {
                    if (ctxKey == 0)
                    {
                        ctxKey = Interlocked.Increment(ref _nextAggCtxKey);
                        Marshal.WriteInt64(aggMem, 0, ctxKey);
                        rowNum = 1;
                    }
                    else
                    {
                        int cur;
                        rowNum = _aggRowCounts.TryGetValue(ctxKey, out cur) ? (cur + 1) : 1;
                    }
                    _aggRowCounts[ctxKey] = rowNum;
                }
                Sqlite3Val[] args = ExtractNativeArgs(argc, argv);
                string[] errBox = new string[1];
                h(cbId, ctxKey, rowNum, args, errBox);
                string errMsg = errBox[0];
                if (!string.IsNullOrEmpty(errMsg))
                {
                    if (db != null) db.LastCallbackError = errMsg;
                    SetNativeError(ctx, errMsg);
                }
            }
            catch (Exception ex)
            {
                if (db != null) db.LastCallbackError = ex.Message;
                SetNativeError(ctx, ex.Message);
            }
            finally
            {
                if (db != null) db.CallbackDepth--;
            }
        }

        private static void NativeAggFinalThunk(IntPtr ctx)
        {
            int cbId = Sqlite3Native.sqlite3_user_data(ctx).ToInt32();
            Sqlite3Db db = GetCbOwner(cbId);
            if (db != null) db.CallbackDepth++;
            try
            {
                Sqlite3AggFinalDelegate h = Sqlite3Callbacks.OnAggFinal;
                if (h == null) { Sqlite3Native.sqlite3_result_null(ctx); return; }
                IntPtr aggMem = Sqlite3Native.sqlite3_aggregate_context(ctx, 0);
                long ctxKey = 0;
                int rowNum = 0;
                if (aggMem != IntPtr.Zero)
                {
                    ctxKey = Marshal.ReadInt64(aggMem, 0);
                    if (ctxKey != 0)
                    {
                        lock (_aggRowCounts)
                        {
                            _aggRowCounts.TryGetValue(ctxKey, out rowNum);
                            _aggRowCounts.Remove(ctxKey);
                        }
                    }
                }
                string[] errBox = new string[1];
                Sqlite3Val r = h(cbId, ctxKey, rowNum, errBox);
                string errMsg = errBox[0];
                if (!string.IsNullOrEmpty(errMsg))
                {
                    if (db != null) db.LastCallbackError = errMsg;
                    SetNativeError(ctx, errMsg);
                    return;
                }
                ApplyNativeResult(ctx, r);
            }
            catch (Exception ex)
            {
                if (db != null) db.LastCallbackError = ex.Message;
                SetNativeError(ctx, ex.Message);
            }
            finally
            {
                if (db != null) db.CallbackDepth--;
            }
        }

        private static int NativeCollationThunk(IntPtr userData, int lenA, IntPtr ptrA, int lenB, IntPtr ptrB)
        {
            int cbId = userData.ToInt32();
            Sqlite3Db db = GetCbOwner(cbId);
            if (db != null) db.CallbackDepth++;
            try
            {
                Sqlite3CollationDelegate h = Sqlite3Callbacks.OnCollation;
                if (h == null) return 0;
                byte[] a = MarshalUtil.ReadBytes(ptrA, lenA);
                byte[] b = MarshalUtil.ReadBytes(ptrB, lenB);
                return h(cbId, a, b);
            }
            catch
            {
                return 0;
            }
            finally
            {
                if (db != null) db.CallbackDepth--;
            }
        }

        private static int NativeAuthThunk(IntPtr userData, int action, IntPtr a1, IntPtr a2, IntPtr dbName, IntPtr trigName)
        {
            int cbId = userData.ToInt32();
            Sqlite3Db db = GetCbOwner(cbId);
            if (db != null) db.CallbackDepth++;
            try
            {
                Sqlite3AuthorizerDelegate h = Sqlite3Callbacks.OnAuthorizer;
                if (h == null) return 0;
                string[] errBox = new string[1];
                int rc = h(cbId, action,
                    MarshalUtil.ReadCStringBytes(a1),
                    MarshalUtil.ReadCStringBytes(a2),
                    MarshalUtil.ReadCStringBytes(dbName),
                    MarshalUtil.ReadCStringBytes(trigName),
                    errBox);
                string errTag = errBox[0];
                if (!string.IsNullOrEmpty(errTag) && db != null)
                {
                    db.LastCallbackError = errTag;
                }
                return rc;
            }
            catch (Exception ex)
            {
                if (db != null) db.LastCallbackError = ex.Message;
                return 1; // SQLITE_DENY
            }
            finally
            {
                if (db != null) db.CallbackDepth--;
            }
        }

        public static Sqlite3OpResult Open(string filename, int flags, bool defensive)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            int effectiveFlags = flags;
            if (!string.IsNullOrEmpty(filename) && filename.StartsWith("file:", StringComparison.OrdinalIgnoreCase))
            {
                effectiveFlags |= Sqlite3Native.SQLITE_OPEN_URI;
            }
            IntPtr pFile = MarshalUtil.AllocZeroTerminated(filename ?? "");
            IntPtr dbPtr = IntPtr.Zero;
            try
            {
                int rc = Sqlite3Native.sqlite3_open_v2(pFile, out dbPtr, effectiveFlags, IntPtr.Zero);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = (dbPtr != IntPtr.Zero) ? (MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(dbPtr)) ?? "Unable to open database") : "Unable to open database";
                    int ext = (dbPtr != IntPtr.Zero) ? Sqlite3Native.sqlite3_extended_errcode(dbPtr) : rc;
                    if (dbPtr != IntPtr.Zero) Sqlite3Native.sqlite3_close_v2(dbPtr);
                    res.Ok = false;
                    res.ErrorCode = rc;
                    res.ExtendedErrorCode = ext;
                    res.ErrorMessage = "Unable to open database: " + msg;
                    return res;
                }
                if (defensive)
                {
                    Sqlite3Native.sqlite3_db_config_int(dbPtr, Sqlite3Native.SQLITE_DBCONFIG_DEFENSIVE, 1, IntPtr.Zero);
                }
                Sqlite3Db d = new Sqlite3Db();
                d.Handle = dbPtr;
                d.Closed = false;
                d.EnableExceptions = false;
                res.Ok = true;
                res.Result = null;
                res.Stmt = null;
                res.Blob = null;
                res.ErrorMessage = null;
                res.ErrorCode = 0;
                // Caller stores db instance separately
                _lastOpenedDb = d;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(pFile);
            }
        }

        [ThreadStatic]
        private static Sqlite3Db _lastOpenedDb;
        public static Sqlite3Db TakeLastOpenedDb()
        {
            Sqlite3Db d = _lastOpenedDb;
            _lastOpenedDb = null;
            return d;
        }

        public bool Close(out string errKind, out string errMsg)
        {
            errKind = null;
            errMsg = null;
            if (this.CallbackDepth > 0)
            {
                errKind = "error";
                errMsg = "Cannot close SQLite3 database while inside a callback";
                return false;
            }
            if (this.Closed) return true;
            for (int i = 0; i < this.OpenBlobs.Count; i++)
            {
                if (!this.OpenBlobs[i].Closed)
                {
                    errKind = "warning";
                    errMsg = "Unable to close database: unable to close due to unfinalized statements or unfinished backups";
                    return false;
                }
            }
            this.OpenBlobs.Clear();
            this.Closed = true;
            for (int i = 0; i < this.OpenStmts.Count; i++)
            {
                this.OpenStmts[i].Close();
            }
            this.OpenStmts.Clear();
            lock (_cbLock)
            {
                for (int i = 0; i < this.RegisteredCallbackIds.Count; i++)
                {
                    _cbIdToDb.Remove(this.RegisteredCallbackIds[i]);
                }
                this.RegisteredCallbackIds.Clear();
            }
            if (this.Handle != IntPtr.Zero)
            {
                Sqlite3Native.sqlite3_close_v2(this.Handle);
                this.Handle = IntPtr.Zero;
            }
            return true;
        }

        public void ForceCloseForShutdown()
        {
            if (this.Closed) return;
            this.Closed = true;
            for (int i = 0; i < this.OpenBlobs.Count; i++)
            {
                this.OpenBlobs[i].Close();
            }
            this.OpenBlobs.Clear();
            for (int i = 0; i < this.OpenStmts.Count; i++)
            {
                this.OpenStmts[i].Close();
            }
            this.OpenStmts.Clear();
            lock (_cbLock)
            {
                for (int i = 0; i < this.RegisteredCallbackIds.Count; i++)
                {
                    _cbIdToDb.Remove(this.RegisteredCallbackIds[i]);
                }
                this.RegisteredCallbackIds.Clear();
            }
            if (this.Handle != IntPtr.Zero)
            {
                Sqlite3Native.sqlite3_close_v2(this.Handle);
                this.Handle = IntPtr.Zero;
            }
        }

        public int LastErrorCode()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_errcode(this.Handle);
        }

        public int LastExtendedErrorCode()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_extended_errcode(this.Handle);
        }

        public string LastErrorMsg()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return "";
            return MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "";
        }

        public int Changes()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_changes(this.Handle);
        }

        public long LastInsertRowID()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return 0;
            return Sqlite3Native.sqlite3_last_insert_rowid(this.Handle);
        }

        public bool BusyTimeout(int ms)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_busy_timeout(this.Handle, ms) == Sqlite3Native.SQLITE_OK;
        }

        public bool EnableExtendedResultCodes(bool enable)
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_extended_result_codes(this.Handle, enable ? 1 : 0) == Sqlite3Native.SQLITE_OK;
        }

        public Sqlite3OpResult Exec(byte[] sqlBytes)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            this.LastCallbackError = null;
            IntPtr pSql = MarshalUtil.AllocZeroTerminated(sqlBytes);
            IntPtr errPtr = IntPtr.Zero;
            try
            {
                int rc = Sqlite3Native.sqlite3_exec(this.Handle, pSql, IntPtr.Zero, IntPtr.Zero, out errPtr);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = (errPtr != IntPtr.Zero) ? MarshalUtil.ReadCStringUtf8(errPtr) : (MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "SQLite error");
                    res.Ok = false;
                    res.ErrorCode = Sqlite3Native.sqlite3_errcode(this.Handle);
                    res.ExtendedErrorCode = Sqlite3Native.sqlite3_extended_errcode(this.Handle);
                    res.ErrorMessage = msg;
                    return res;
                }
                res.Ok = true;
                return res;
            }
            finally
            {
                if (errPtr != IntPtr.Zero) Sqlite3Native.sqlite3_free(errPtr);
                Marshal.FreeHGlobal(pSql);
            }
        }

        public Sqlite3OpResult Prepare(byte[] sqlBytes, bool ownedByQuery)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            this.LastCallbackError = null;
            IntPtr pSql = MarshalUtil.AllocZeroTerminated(sqlBytes);
            IntPtr stmtPtr = IntPtr.Zero;
            IntPtr tail = IntPtr.Zero;
            try
            {
                int nBytes = (sqlBytes != null) ? sqlBytes.Length : 0;
                int rc = Sqlite3Native.sqlite3_prepare_v2(this.Handle, pSql, nBytes, out stmtPtr, out tail);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "Unable to prepare statement";
                    res.Ok = false;
                    res.ErrorCode = Sqlite3Native.sqlite3_errcode(this.Handle);
                    res.ExtendedErrorCode = Sqlite3Native.sqlite3_extended_errcode(this.Handle);
                    res.ErrorMessage = "Unable to prepare statement: " + msg;
                    return res;
                }
                if (stmtPtr == IntPtr.Zero)
                {
                    res.Ok = false;
                    res.ErrorCode = 0;
                    res.ErrorMessage = "";
                    return res;
                }
                Sqlite3Stmt st = new Sqlite3Stmt(this, stmtPtr, ownedByQuery);
                this.OpenStmts.Add(st);
                res.Ok = true;
                res.Stmt = st;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(pSql);
            }
        }

        public bool InTransaction()
        {
            if (this.Closed || this.Handle == IntPtr.Zero) return false;
            return Sqlite3Native.sqlite3_get_autocommit(this.Handle) == 0;
        }

        public static string MapSqliteErrorToSqlState(int errCode)
        {
            if (errCode == 0) return "00000";
            int baseCode = errCode & 0xFF;
            if (baseCode == 19) return "23000";
            return "HY000";
        }

        public Sqlite3OpResult PreparePdo(byte[] sqlBytes)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                res.RawErrorMessage = res.ErrorMessage;
                return res;
            }
            this.LastCallbackError = null;
            IntPtr pSql = MarshalUtil.AllocZeroTerminated(sqlBytes);
            IntPtr stmtPtr = IntPtr.Zero;
            IntPtr tail = IntPtr.Zero;
            try
            {
                int nBytes = (sqlBytes != null) ? sqlBytes.Length : 0;
                int rc = Sqlite3Native.sqlite3_prepare_v2(this.Handle, pSql, nBytes, out stmtPtr, out tail);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "SQL error";
                    res.Ok = false;
                    res.ErrorCode = Sqlite3Native.sqlite3_errcode(this.Handle);
                    res.ExtendedErrorCode = Sqlite3Native.sqlite3_extended_errcode(this.Handle);
                    res.ErrorMessage = msg;
                    res.RawErrorMessage = msg;
                    return res;
                }
                if (stmtPtr == IntPtr.Zero)
                {
                    res.Ok = true;
                    res.Stmt = null;
                    return res;
                }
                Sqlite3Stmt st = new Sqlite3Stmt(this, stmtPtr, false);
                this.OpenStmts.Add(st);
                res.Ok = true;
                res.Stmt = st;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(pSql);
            }
        }

        public Sqlite3OpResult Query(byte[] sqlBytes)
        {
            Sqlite3OpResult prep = Prepare(sqlBytes, true);
            if (!prep.Ok) return prep;
            Sqlite3OpResult execRes = prep.Stmt.Execute();
            if (!execRes.Ok)
            {
                prep.Stmt.Close();
            }
            return execRes;
        }

        public int CreateFunction(string name, int argCount, int flags, out int cbId)
        {
            cbId = 0;
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            cbId = RegisterCbOwner(this);
            IntPtr pName = MarshalUtil.AllocZeroTerminated(name);
            try
            {
                int textRep = Sqlite3Native.SQLITE_UTF8 | ((flags & Sqlite3Native.SQLITE_DETERMINISTIC) != 0 ? Sqlite3Native.SQLITE_DETERMINISTIC : 0);
                int rc = Sqlite3Native.sqlite3_create_function_v2(
                    this.Handle, pName, argCount, textRep, new IntPtr(cbId),
                    _nativeUdf, null, null, IntPtr.Zero);
                return rc;
            }
            finally { Marshal.FreeHGlobal(pName); }
        }

        public int CreateAggregate(string name, int argCount, out int cbId)
        {
            cbId = 0;
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            cbId = RegisterCbOwner(this);
            IntPtr pName = MarshalUtil.AllocZeroTerminated(name);
            try
            {
                int rc = Sqlite3Native.sqlite3_create_function_v2(
                    this.Handle, pName, argCount, Sqlite3Native.SQLITE_UTF8, new IntPtr(cbId),
                    null, _nativeAggStep, _nativeAggFinal, IntPtr.Zero);
                return rc;
            }
            finally { Marshal.FreeHGlobal(pName); }
        }

        public int CreateCollation(string name, out int cbId)
        {
            cbId = 0;
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            cbId = RegisterCbOwner(this);
            IntPtr pName = MarshalUtil.AllocZeroTerminated(name);
            try
            {
                int rc = Sqlite3Native.sqlite3_create_collation_v2(
                    this.Handle, pName, Sqlite3Native.SQLITE_UTF8, new IntPtr(cbId),
                    _nativeCollation, IntPtr.Zero);
                return rc;
            }
            finally { Marshal.FreeHGlobal(pName); }
        }

        public int SetAuthorizer(bool enable, out int cbId)
        {
            cbId = 0;
            if (this.Closed || this.Handle == IntPtr.Zero) return -1;
            if (!enable)
            {
                this.CurrentAuthorizerCbId = 0;
                return Sqlite3Native.sqlite3_set_authorizer(this.Handle, null, IntPtr.Zero);
            }
            cbId = RegisterCbOwner(this);
            this.CurrentAuthorizerCbId = cbId;
            return Sqlite3Native.sqlite3_set_authorizer(this.Handle, _nativeAuth, new IntPtr(cbId));
        }

        public Sqlite3OpResult OpenBlob(string table, string column, long rowid, string dbname, bool readWrite)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            IntPtr pDb = MarshalUtil.AllocZeroTerminated(string.IsNullOrEmpty(dbname) ? "main" : dbname);
            IntPtr pTbl = MarshalUtil.AllocZeroTerminated(table ?? "");
            IntPtr pCol = MarshalUtil.AllocZeroTerminated(column ?? "");
            IntPtr blobPtr = IntPtr.Zero;
            try
            {
                int rc = Sqlite3Native.sqlite3_blob_open(this.Handle, pDb, pTbl, pCol, rowid, readWrite ? 1 : 0, out blobPtr);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "Unable to open blob";
                    res.Ok = false;
                    res.ErrorCode = Sqlite3Native.sqlite3_errcode(this.Handle);
                    res.ExtendedErrorCode = Sqlite3Native.sqlite3_extended_errcode(this.Handle);
                    res.ErrorMessage = "Unable to open blob: " + msg;
                    return res;
                }
                Sqlite3Blob b = new Sqlite3Blob(this, blobPtr, !readWrite);
                this.OpenBlobs.Add(b);
                res.Ok = true;
                res.Blob = b;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(pDb);
                Marshal.FreeHGlobal(pTbl);
                Marshal.FreeHGlobal(pCol);
            }
        }

        public Sqlite3OpResult Backup(Sqlite3Db destination, string sourceDb, string destDb)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero || destination == null || destination.Closed || destination.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            IntPtr pSrcName = MarshalUtil.AllocZeroTerminated(string.IsNullOrEmpty(sourceDb) ? "main" : sourceDb);
            IntPtr pDstName = MarshalUtil.AllocZeroTerminated(string.IsNullOrEmpty(destDb) ? "main" : destDb);
            try
            {
                IntPtr pBak = Sqlite3Native.sqlite3_backup_init(destination.Handle, pDstName, this.Handle, pSrcName);
                if (pBak == IntPtr.Zero)
                {
                    string msg = MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(destination.Handle)) ?? "Backup failed";
                    res.Ok = false;
                    res.ErrorCode = Sqlite3Native.sqlite3_errcode(destination.Handle);
                    res.ErrorMessage = "Backup failed: " + msg;
                    return res;
                }
                int rc = Sqlite3Native.sqlite3_backup_step(pBak, -1);
                Sqlite3Native.sqlite3_backup_finish(pBak);
                if (rc != Sqlite3Native.SQLITE_DONE)
                {
                    string msg = (rc == Sqlite3Native.SQLITE_BUSY || rc == 6)
                        ? "source database is busy"
                        : (MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(destination.Handle)) ?? "source database is busy");
                    res.Ok = false;
                    res.ErrorCode = rc;
                    res.ErrorMessage = "Backup failed: " + msg;
                    return res;
                }
                res.Ok = true;
                return res;
            }
            finally
            {
                Marshal.FreeHGlobal(pSrcName);
                Marshal.FreeHGlobal(pDstName);
            }
        }

        public Sqlite3OpResult LoadExtension(string sharedLib)
        {
            Sqlite3OpResult res = new Sqlite3OpResult();
            if (this.Closed || this.Handle == IntPtr.Zero)
            {
                res.Ok = false;
                res.ErrorMessage = "The SQLite3 object has not been correctly initialised or is already closed";
                return res;
            }
            Sqlite3Native.sqlite3_enable_load_extension(this.Handle, 1);
            IntPtr pLib = MarshalUtil.AllocZeroTerminated(sharedLib ?? "");
            IntPtr pErr = IntPtr.Zero;
            try
            {
                int rc = Sqlite3Native.sqlite3_load_extension(this.Handle, pLib, IntPtr.Zero, out pErr);
                if (rc != Sqlite3Native.SQLITE_OK)
                {
                    string msg = (pErr != IntPtr.Zero) ? MarshalUtil.ReadCStringUtf8(pErr) : (MarshalUtil.ReadCStringUtf8(Sqlite3Native.sqlite3_errmsg(this.Handle)) ?? "Unable to load extension");
                    res.Ok = false;
                    res.ErrorCode = rc;
                    res.ErrorMessage = "Unable to load extension: " + msg;
                    return res;
                }
                res.Ok = true;
                return res;
            }
            finally
            {
                if (pErr != IntPtr.Zero) Sqlite3Native.sqlite3_free(pErr);
                Marshal.FreeHGlobal(pLib);
            }
        }
    }
}
'@

Import-AllPhpCachedTypeBlock 'AllPhp.Sqlite3Runtime.v1' $script:ALLPhpSqlite3CsCode $null
