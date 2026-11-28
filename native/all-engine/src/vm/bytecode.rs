//! Bytecode instruction set, composite/DNF type model, and compiled unit definitions
//! for the ALL-owned PHP 8.5 VM.

/// Full PHP 8.5 type specification supporting atomic types, nullable `?T`,
/// unions `A|B`, intersections `A&B`, and Disjunctive Normal Form `(A&B)|C|null`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TypeSpec {
    Mixed,
    Void,
    Never,
    Atomic(String),
    Nullable(Box<TypeSpec>),
    Union(Vec<TypeSpec>),
    Intersection(Vec<TypeSpec>),
}

impl TypeSpec {
    pub fn display_name(&self) -> String {
        match self {
            TypeSpec::Mixed => "mixed".to_string(),
            TypeSpec::Void => "void".to_string(),
            TypeSpec::Never => "never".to_string(),
            TypeSpec::Atomic(s) => s.clone(),
            TypeSpec::Nullable(inner) => format!("?{}", inner.display_name()),
            TypeSpec::Union(parts) => parts
                .iter()
                .map(|p| match p {
                    TypeSpec::Intersection(_) => format!("({})", p.display_name()),
                    _ => p.display_name(),
                })
                .collect::<Vec<_>>()
                .join("|"),
            TypeSpec::Intersection(parts) => parts
                .iter()
                .map(|p| p.display_name())
                .collect::<Vec<_>>()
                .join("&"),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Visibility {
    Public,
    Protected,
    Private,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BinOp {
    Add,
    Sub,
    Mul,
    Div,
    Mod,
    Pow,
    Concat,
    BitAnd,
    BitOr,
    BitXor,
    Shl,
    Shr,
    Eq,
    Identical,
    Neq,
    NotIdentical,
    Lt,
    Le,
    Gt,
    Ge,
    Spaceship,
    BoolXor,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnOp {
    Plus,
    Neg,
    Not,
    BitNot,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CastKind {
    Int,
    Float,
    String,
    Bool,
    Array,
    Object,
    Void, // PHP 8.5 `(void)` cast
}

/// Stack-based bytecode instruction with source line metadata.
#[derive(Debug, Clone)]
pub enum Op {
    Nop,
    Pop,
    /// Pop top of stack; if it came from a `#[\NoDiscard]` call and was not `(void)`-cast, emit PHP 8.5 Warning.
    PopStmtResult,
    Dup,

    PushNull,
    PushBool(bool),
    PushInt(i64),
    PushFloat(f64),
    PushBytes(Vec<u8>),

    Echo,
    InlineHtml(Vec<u8>),

    LoadVar(String),
    StoreVar(String),
    AssignRefVar(String),
    AssignRefVarFrom { lhs: String, rhs: String },
    UnsetVar(String),
    IssetVar(String),
    EmptyVar(String),
    BindGlobal(String),
    BindStatic { name: String, init_chunk: Option<usize> },

    NewArray(usize),
    ArrayAppend,
    ArraySetKey,
    ArraySpread,

    LoadDim,
    StoreDim { append: bool },
    StoreVarDim { var_name: String, append: bool },
    StoreVarDimRef {
        var_name: String,
        append: bool,
        rhs_var: String,
    },
    StoreVarDim2RefSelf { var_name: String },
    IssetDim,
    UnsetDim,
    IssetGlobalDim,
    UnsetGlobalDim,

    LoadProp { name: String, nullsafe: bool },
    StoreProp { name: String },
    StoreDynProp,
    AppendPropDim { name: String },
    StorePropDim { prop_name: String, append: bool },
    StorePropDimRefSelf { prop_name: String, append: bool },
    LoadStaticProp { class_name: String, prop_name: String },
    StoreStaticProp { class_name: String, prop_name: String },
    LoadConst(String),
    StrReplaceCount { count_var: String },

    ForeachInit,
    ForeachNext {
        jump_end: usize,
        key_var: Option<String>,
        val_var: String,
    },
    ForeachPop,

    IncDecVar { name: String, inc: bool, pre: bool },
    Binary(BinOp),
    Unary(UnOp),
    Cast(CastKind),
    InstanceOf,

    /// PHP 8.5 Pipe operator `lhs |> rhs`: stack has `[lhs, callable]`, invokes `callable(lhs)`.
    PipeInvoke,
    /// Unary `clone $obj`
    CloneObj,
    /// PHP 8.5 `clone($obj, $withProperties)`
    CloneWith,

    SilencePush,
    SilencePop,

    Jump(usize),
    JumpIfFalse(usize),
    JumpIfTrue(usize),
    JumpIfNull(usize),
    JumpIfNotNull(usize),

    /// Call function `name` with `argc` positional args on stack.
    CallFunc {
        name: String,
        fallback_name: Option<String>,
        argc: usize,
        strict_types: bool,
    },
    CallFuncWithRefVar {
        name: String,
        arg_vars: Vec<Option<String>>,
        argc: usize,
        strict_types: bool,
    },
    /// Call value callable on stack (`[callable, arg0, ..., argN-1]`).
    CallCallable {
        argc: usize,
        strict_types: bool,
    },
    /// Construct `new ClassName(arg0, ..., argN-1)`.
    NewObject {
        class_name: String,
        argc: usize,
        strict_types: bool,
    },
    /// Invoke `$obj->method(arg0, ..., argN-1)`.
    CallMethod {
        method_name: String,
        argc: usize,
        nullsafe: bool,
        strict_types: bool,
    },
    /// Invoke `Class::method(arg0, ..., argN-1)`.
    CallStaticMethod {
        class_name: String,
        method_name: String,
        argc: usize,
        strict_types: bool,
    },

    CreateClosure {
        chunk_id: usize,
        capture_names: Vec<(String, bool)>, // (name, by_ref)
        is_static: bool,
    },

    DefineFunc(usize),
    DefineClass(ClassDef),

    EnterTry {
        catch_pc: Option<usize>,
        finally_pc: Option<usize>,
    },
    LeaveTry,
    EndFinally,
    Throw,

    Yield { has_key: bool },
    Return { has_val: bool },
    Exit { has_arg: bool },
}

#[derive(Debug, Clone)]
pub struct Instr {
    pub op: Op,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct ParamSpec {
    pub name: String,
    pub type_spec: Option<TypeSpec>,
    pub by_ref: bool,
    pub variadic: bool,
    pub default_ops: Option<Vec<Instr>>,
    pub promoted_prop: Option<PropSpec>,
}

#[derive(Debug, Clone)]
pub struct AttrSpec {
    pub name: String,
    pub args: Vec<Vec<Instr>>,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct PropSpec {
    pub name: String,
    pub visibility: Visibility,
    pub set_visibility: Option<Visibility>,
    pub is_static: bool,
    pub is_readonly: bool,
    pub type_spec: Option<TypeSpec>,
    pub default_ops: Option<Vec<Instr>>,
    pub attributes: Vec<AttrSpec>,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct MethodSpec {
    pub name: String,
    pub visibility: Visibility,
    pub is_static: bool,
    pub is_abstract: bool,
    pub is_final: bool,
    pub chunk_id: usize,
    pub attributes: Vec<AttrSpec>,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct ClassConstSpec {
    pub name: String,
    pub visibility: Visibility,
    pub is_final: bool,
    pub type_spec: Option<TypeSpec>,
    pub value_ops: Vec<Instr>,
    pub attributes: Vec<AttrSpec>,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct ClassDef {
    pub name: String,
    pub parent: Option<String>,
    pub interfaces: Vec<String>,
    pub traits: Vec<String>,
    pub is_abstract: bool,
    pub is_final: bool,
    pub is_readonly: bool,
    pub is_interface: bool,
    pub is_trait: bool,
    pub is_enum: bool,
    pub enum_backing: Option<String>,
    pub constants: Vec<ClassConstSpec>,
    pub properties: Vec<PropSpec>,
    pub methods: Vec<MethodSpec>,
    pub attributes: Vec<AttrSpec>,
    pub file: String,
    pub line: u32,
}

#[derive(Debug, Clone)]
pub struct FuncChunk {
    pub name: String,
    pub params: Vec<ParamSpec>,
    pub return_type: Option<TypeSpec>,
    pub returns_ref: bool,
    pub is_generator: bool,
    pub no_discard: Option<Option<String>>, // None = normal, Some(custom_msg) = #[\NoDiscard]
    pub attributes: Vec<AttrSpec>,
    pub code: Vec<Instr>,
    pub file: String,
    pub start_line: u32,
    pub strict_types: bool,
}
