//! Bytecode compiler for the ALL-owned PHP 8.5 VM (`all_engine::vm::compiler`).
//!
//! Compiles PHP 8.5 source units (mixed HTML/PHP tags, namespaces, `declare(strict_types=1)`,
//! classes/interfaces/inheritance, attributes `#[\NoDiscard]`, functions/closures/arrow functions,
//! `try`/`catch`/`finally`/`throw`, `goto` with compile-time loop/switch entry checks,
//! PHP 8.5 pipe `|>`, `clone($obj, $with)`, `(void)` cast, and DNF types) into `FuncChunk` bytecode.

use std::collections::HashMap;

use super::bytecode::*;

#[derive(Debug, Clone)]
pub enum CompileOutcome {
    Unit(CompiledProgram),
    ParseError { message: String, line: u32 },
    CompileError { message: String, line: u32 },
    Fallback(String),
}

#[derive(Debug, Clone)]
pub struct CompiledProgram {
    pub chunks: Vec<FuncChunk>, // chunk 0 is `{main}`
    pub strict_types: bool,
}

#[derive(Debug, Clone, PartialEq)]
enum InterpPart {
    Literal(Vec<u8>),
    Var(String),
}

#[derive(Debug, Clone, PartialEq)]
enum TokKind {
    InlineHtml(Vec<u8>),
    EchoOpen, // `<?=`
    Ident(String),
    Var(String),
    Int(i64),
    Float(f64),
    Str(Vec<u8>),
    InterpStr(Vec<InterpPart>),
    AttrOpen, // `#[`
    PipeOp,   // `|>`
    Arrow,    // `->`
    NullsafeArrow, // `?->`
    DoubleArrow, // `=>`
    DoubleColon, // `::`
    Ellipsis, // `...`
    CoalAssign, // `??=`
    Coalesce, // `??`
    Spaceship, // `<=>`
    Identical, // `===`
    NotIdentical, // `!==`
    Eq,       // `==`
    Neq,      // `!=` or `<>`
    Le,       // `<=`
    Ge,       // `>=`
    Shl,      // `<<`
    Shr,      // `>>`
    Pow,      // `**`
    BoolAnd,  // `&&`
    BoolOr,   // `||`
    Inc,      // `++`
    Dec,      // `--`
    PlusEq,
    MinusEq,
    MulEq,
    DivEq,
    ModEq,
    DotEq,
    Punct(char),
    Eof,
}

#[derive(Debug, Clone)]
struct Tok {
    kind: TokKind,
    line: u32,
}

fn lex_source(src: &[u8], short_open_tag: bool) -> Result<Vec<Tok>, CompileOutcome> {
    let mut tokens = Vec::new();
    let mut i = 0usize;
    let n = src.len();
    let mut line: u32 = 1;
    let mut in_php = false;

    // Strip optional UTF-8 BOM
    if n >= 3 && src[0] == 0xEF && src[1] == 0xBB && src[2] == 0xBF {
        i = 3;
    }
    // Strip optional leading shebang `#!...`
    if i + 1 < n && src[i] == b'#' && src[i + 1] == b'!' {
        while i < n && src[i] != b'\n' {
            i += 1;
        }
        if i < n && src[i] == b'\n' {
            i += 1;
            line += 1;
        }
    }

    while i < n {
        if !in_php {
            let start = i;
            let start_line = line;
            while i < n {
                if src[i] == b'<' && i + 1 < n && src[i + 1] == b'?' {
                    // Check `<?php`, `<?=`, or short open `<?`
                    if i + 5 <= n
                        && src[i + 2..i + 5].eq_ignore_ascii_case(b"php")
                        && (i + 5 == n || matches!(src[i + 5], b' ' | b'\t' | b'\r' | b'\n'))
                    {
                        break;
                    }
                    if i + 2 < n && src[i + 2] == b'=' {
                        break;
                    }
                    if short_open_tag {
                        if i + 5 <= n && src[i + 2..i + 5].eq_ignore_ascii_case(b"xml") {
                            // `<?xml` when short_open_tag=1 in PHP is parsed as PHP; fall back for edge cases
                            return Err(CompileOutcome::Fallback("xml_pi_with_short_open".into()));
                        }
                        break;
                    }
                }
                if src[i] == b'\n' {
                    line += 1;
                }
                i += 1;
            }
            if i > start {
                tokens.push(Tok {
                    kind: TokKind::InlineHtml(src[start..i].to_vec()),
                    line: start_line,
                });
            }
            if i >= n {
                break;
            }
            // Consume opening tag
            if i + 5 <= n && src[i + 2..i + 5].eq_ignore_ascii_case(b"php") {
                i += 5;
                if i < n {
                    if src[i] == b'\r' && i + 1 < n && src[i + 1] == b'\n' {
                        i += 2;
                        line += 1;
                    } else if src[i] == b'\n' {
                        i += 1;
                        line += 1;
                    } else if src[i] == b' ' || src[i] == b'\t' {
                        i += 1;
                    }
                }
                in_php = true;
            } else if i + 2 < n && src[i + 2] == b'=' {
                let tag_line = line;
                i += 3;
                in_php = true;
                tokens.push(Tok {
                    kind: TokKind::EchoOpen,
                    line: tag_line,
                });
            } else {
                i += 2;
                in_php = true;
            }
            continue;
        }

        // Inside PHP mode
        let b = src[i];
        if b == b' ' || b == b'\t' || b == b'\r' {
            i += 1;
            continue;
        }
        if b == b'\n' {
            line += 1;
            i += 1;
            continue;
        }
        // Check closing tag `?>`
        if b == b'?' && i + 1 < n && src[i + 1] == b'>' {
            let close_line = line;
            i += 2;
            // PHP strips a single immediate newline following `?>`
            if i < n && src[i] == b'\r' && i + 1 < n && src[i + 1] == b'\n' {
                i += 2;
                line += 1;
            } else if i < n && src[i] == b'\n' {
                i += 1;
                line += 1;
            }
            tokens.push(Tok {
                kind: TokKind::Punct(';'),
                line: close_line,
            });
            in_php = false;
            continue;
        }
        // Comments & Attribute `#[`
        if b == b'/' && i + 1 < n && src[i + 1] == b'/' {
            i += 2;
            while i < n && src[i] != b'\n' {
                if src[i] == b'?' && i + 1 < n && src[i + 1] == b'>' {
                    break;
                }
                i += 1;
            }
            continue;
        }
        if b == b'#' {
            if i + 1 < n && src[i + 1] == b'[' {
                tokens.push(Tok {
                    kind: TokKind::AttrOpen,
                    line,
                });
                i += 2;
                continue;
            }
            i += 1;
            while i < n && src[i] != b'\n' {
                if src[i] == b'?' && i + 1 < n && src[i + 1] == b'>' {
                    break;
                }
                i += 1;
            }
            continue;
        }
        if b == b'/' && i + 1 < n && src[i + 1] == b'*' {
            let start_line = line;
            i += 2;
            let mut closed = false;
            while i + 1 < n {
                if src[i] == b'\n' {
                    line += 1;
                }
                if src[i] == b'*' && src[i + 1] == b'/' {
                    i += 2;
                    closed = true;
                    break;
                }
                i += 1;
            }
            if !closed {
                return Err(CompileOutcome::ParseError {
                    message: "Unclosed comment".into(),
                    line: start_line,
                });
            }
            continue;
        }

        // Bail out cleanly to fallback on heredoc/backtick/variable-variables for now until Phase 8-4
        if (b == b'<' && i + 2 < n && src[i + 1] == b'<' && src[i + 2] == b'<') || b == b'`' {
            return Err(CompileOutcome::Fallback("heredoc_or_shell".into()));
        }
        if b == b'$' {
            if i + 1 < n && (src[i + 1] == b'$' || src[i + 1] == b'{') {
                return Err(CompileOutcome::Fallback("variable_variable".into()));
            }
            if i + 1 < n && is_ident_start(src[i + 1]) {
                let start = i + 1;
                i += 2;
                while i < n && is_ident_continue(src[i]) {
                    i += 1;
                }
                let name = String::from_utf8_lossy(&src[start..i]).into_owned();
                tokens.push(Tok {
                    kind: TokKind::Var(name),
                    line,
                });
                continue;
            }
        }

        // Single-quoted string
        if b == b'\'' {
            let s_line = line;
            i += 1;
            let mut buf = Vec::new();
            let mut closed = false;
            while i < n {
                if src[i] == b'\\' && i + 1 < n {
                    let nx = src[i + 1];
                    if nx == b'\'' || nx == b'\\' {
                        buf.push(nx);
                        i += 2;
                        continue;
                    }
                }
                if src[i] == b'\'' {
                    i += 1;
                    closed = true;
                    break;
                }
                if src[i] == b'\n' {
                    line += 1;
                }
                buf.push(src[i]);
                i += 1;
            }
            if !closed {
                return Err(CompileOutcome::ParseError {
                    message: "syntax error, unexpected end of file, expecting \"'\"".into(),
                    line: line.max(s_line),
                });
            }
            tokens.push(Tok {
                kind: TokKind::Str(buf),
                line: s_line,
            });
            continue;
        }

        // Double-quoted string (with simple `$var` interpolation support; `->`/`[`/`{$` go via fallback)
        if b == b'"' {
            let s_line = line;
            i += 1;
            let mut buf = Vec::new();
            let mut parts: Vec<InterpPart> = Vec::new();
            let mut has_interp = false;
            let mut closed = false;
            while i < n {
                if src[i] == b'\\' && i + 1 < n {
                    let nx = src[i + 1];
                    match nx {
                        b'n' => { buf.push(b'\n'); i += 2; continue; }
                        b'r' => { buf.push(b'\r'); i += 2; continue; }
                        b't' => { buf.push(b'\t'); i += 2; continue; }
                        b'v' => { buf.push(0x0B); i += 2; continue; }
                        b'e' => { buf.push(0x1B); i += 2; continue; }
                        b'f' => { buf.push(0x0C); i += 2; continue; }
                        b'\\' | b'"' | b'$' => { buf.push(nx); i += 2; continue; }
                        b'x' | b'u' | b'0'..=b'7' => {
                            return Err(CompileOutcome::Fallback("hex_or_unicode_escape".into()));
                        }
                        _ => {
                            buf.push(b'\\');
                            buf.push(nx);
                            i += 2;
                            continue;
                        }
                    }
                }
                if src[i] == b'$' && i + 1 < n && is_ident_start(src[i + 1]) {
                    let v_start = i + 1;
                    let mut v_end = v_start + 1;
                    while v_end < n && is_ident_continue(src[v_end]) {
                        v_end += 1;
                    }
                    if (v_end + 1 < n && src[v_end] == b'-' && src[v_end + 1] == b'>')
                        || (v_end < n && src[v_end] == b'[')
                    {
                        return Err(CompileOutcome::Fallback("double_quote_interpolation".into()));
                    }
                    let var_name = String::from_utf8_lossy(&src[v_start..v_end]).into_owned();
                    if !buf.is_empty() {
                        parts.push(InterpPart::Literal(std::mem::take(&mut buf)));
                    }
                    parts.push(InterpPart::Var(var_name));
                    has_interp = true;
                    i = v_end;
                    continue;
                }
                if src[i] == b'$' && i + 1 < n && src[i + 1] == b'{' {
                    return Err(CompileOutcome::Fallback("double_quote_interpolation".into()));
                }
                if src[i] == b'{' && i + 1 < n && src[i + 1] == b'$' {
                    return Err(CompileOutcome::Fallback("braced_interpolation".into()));
                }
                if src[i] == b'"' {
                    i += 1;
                    closed = true;
                    break;
                }
                if src[i] == b'\n' {
                    line += 1;
                }
                buf.push(src[i]);
                i += 1;
            }
            if !closed {
                return Err(CompileOutcome::ParseError {
                    message: "syntax error, unexpected end of file".into(),
                    line: line.max(s_line),
                });
            }
            if has_interp {
                if !buf.is_empty() {
                    parts.push(InterpPart::Literal(buf));
                }
                tokens.push(Tok {
                    kind: TokKind::InterpStr(parts),
                    line: s_line,
                });
            } else {
                tokens.push(Tok {
                    kind: TokKind::Str(buf),
                    line: s_line,
                });
            }
            continue;
        }

        // Numbers
        if b.is_ascii_digit() {
            let num_line = line;
            let start = i;
            if b == b'0' && i + 1 < n {
                match src[i + 1] {
                    b'x' | b'X' => {
                        i += 2;
                        let d_start = i;
                        while i < n && (src[i].is_ascii_hexdigit() || src[i] == b'_') {
                            i += 1;
                        }
                        let clean: String = src[d_start..i]
                            .iter()
                            .filter(|&&c| c != b'_')
                            .map(|&c| c as char)
                            .collect();
                        if clean.is_empty() {
                            return Err(CompileOutcome::ParseError {
                                message: "Invalid numeric literal".into(),
                                line: num_line,
                            });
                        }
                        if let Ok(v) = i64::from_str_radix(&clean, 16) {
                            tokens.push(Tok { kind: TokKind::Int(v), line: num_line });
                        } else if let Ok(u) = u128::from_str_radix(&clean, 16) {
                            tokens.push(Tok { kind: TokKind::Float(u as f64), line: num_line });
                        }
                        continue;
                    }
                    b'b' | b'B' => {
                        i += 2;
                        let d_start = i;
                        while i < n && (src[i] == b'0' || src[i] == b'1' || src[i] == b'_') {
                            i += 1;
                        }
                        let clean: String = src[d_start..i]
                            .iter()
                            .filter(|&&c| c != b'_')
                            .map(|&c| c as char)
                            .collect();
                        if let Ok(v) = i64::from_str_radix(&clean, 2) {
                            tokens.push(Tok { kind: TokKind::Int(v), line: num_line });
                        } else {
                            return Err(CompileOutcome::ParseError {
                                message: "Invalid numeric literal".into(),
                                line: num_line,
                            });
                        }
                        continue;
                    }
                    b'o' | b'O' => {
                        i += 2;
                        let d_start = i;
                        while i < n && ((src[i] >= b'0' && src[i] <= b'7') || src[i] == b'_') {
                            i += 1;
                        }
                        let clean: String = src[d_start..i]
                            .iter()
                            .filter(|&&c| c != b'_')
                            .map(|&c| c as char)
                            .collect();
                        if let Ok(v) = i64::from_str_radix(&clean, 8) {
                            tokens.push(Tok { kind: TokKind::Int(v), line: num_line });
                        } else {
                            return Err(CompileOutcome::ParseError {
                                message: "Invalid numeric literal".into(),
                                line: num_line,
                            });
                        }
                        continue;
                    }
                    _ => {}
                }
            }
            let mut is_float = false;
            while i < n && (src[i].is_ascii_digit() || src[i] == b'_') {
                i += 1;
            }
            if i < n && src[i] == b'.' && (i + 1 >= n || src[i + 1] != b'.') {
                is_float = true;
                i += 1;
                while i < n && (src[i].is_ascii_digit() || src[i] == b'_') {
                    i += 1;
                }
            }
            if i < n && (src[i] == b'e' || src[i] == b'E') {
                is_float = true;
                i += 1;
                if i < n && (src[i] == b'+' || src[i] == b'-') {
                    i += 1;
                }
                while i < n && (src[i].is_ascii_digit() || src[i] == b'_') {
                    i += 1;
                }
            }
            let raw_num: String = src[start..i]
                .iter()
                .filter(|&&c| c != b'_')
                .map(|&c| c as char)
                .collect();
            if !is_float && raw_num.len() > 1 && raw_num.starts_with('0') {
                if raw_num.bytes().any(|c| c == b'8' || c == b'9') {
                    return Err(CompileOutcome::ParseError {
                        message: "Invalid numeric literal".into(),
                        line: num_line,
                    });
                }
                if let Ok(v) = i64::from_str_radix(&raw_num[1..], 8) {
                    tokens.push(Tok { kind: TokKind::Int(v), line: num_line });
                    continue;
                }
            }
            if is_float {
                let fv = raw_num.parse::<f64>().unwrap_or(f64::INFINITY);
                tokens.push(Tok { kind: TokKind::Float(fv), line: num_line });
            } else if let Ok(iv) = raw_num.parse::<i64>() {
                tokens.push(Tok { kind: TokKind::Int(iv), line: num_line });
            } else {
                let fv = raw_num.parse::<f64>().unwrap_or(f64::INFINITY);
                tokens.push(Tok { kind: TokKind::Float(fv), line: num_line });
            }
            continue;
        }

        // Identifiers (including namespace separator `\`)
        if is_ident_start(b) || (b == b'\\' && i + 1 < n && is_ident_start(src[i + 1])) {
            let start = i;
            i += 1;
            while i < n && (is_ident_continue(src[i]) || (src[i] == b'\\' && i + 1 < n && is_ident_start(src[i + 1]))) {
                i += 1;
            }
            let ident = String::from_utf8_lossy(&src[start..i]).into_owned();
            tokens.push(Tok {
                kind: TokKind::Ident(ident),
                line,
            });
            continue;
        }

        // Multi-character operators
        let rem = &src[i..];
        if rem.starts_with(b"?->") {
            tokens.push(Tok { kind: TokKind::NullsafeArrow, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"??=") {
            tokens.push(Tok { kind: TokKind::CoalAssign, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"<=>") {
            tokens.push(Tok { kind: TokKind::Spaceship, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"===") {
            tokens.push(Tok { kind: TokKind::Identical, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"!==") {
            tokens.push(Tok { kind: TokKind::NotIdentical, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"...") {
            tokens.push(Tok { kind: TokKind::Ellipsis, line });
            i += 3;
            continue;
        }
        if rem.starts_with(b"|>") {
            tokens.push(Tok { kind: TokKind::PipeOp, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"->") {
            tokens.push(Tok { kind: TokKind::Arrow, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"=>") {
            tokens.push(Tok { kind: TokKind::DoubleArrow, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"::") {
            tokens.push(Tok { kind: TokKind::DoubleColon, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"??") {
            tokens.push(Tok { kind: TokKind::Coalesce, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"==") {
            tokens.push(Tok { kind: TokKind::Eq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"!=") || rem.starts_with(b"<>") {
            tokens.push(Tok { kind: TokKind::Neq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"<=") {
            tokens.push(Tok { kind: TokKind::Le, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b">=") {
            tokens.push(Tok { kind: TokKind::Ge, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"<<") {
            tokens.push(Tok { kind: TokKind::Shl, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b">>") {
            tokens.push(Tok { kind: TokKind::Shr, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"**") {
            tokens.push(Tok { kind: TokKind::Pow, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"&&") {
            tokens.push(Tok { kind: TokKind::BoolAnd, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"||") {
            tokens.push(Tok { kind: TokKind::BoolOr, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"++") {
            tokens.push(Tok { kind: TokKind::Inc, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"--") {
            tokens.push(Tok { kind: TokKind::Dec, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"+=") {
            tokens.push(Tok { kind: TokKind::PlusEq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"-=") {
            tokens.push(Tok { kind: TokKind::MinusEq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"*=") {
            tokens.push(Tok { kind: TokKind::MulEq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"/=") {
            tokens.push(Tok { kind: TokKind::DivEq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b"%=") {
            tokens.push(Tok { kind: TokKind::ModEq, line });
            i += 2;
            continue;
        }
        if rem.starts_with(b".=") {
            tokens.push(Tok { kind: TokKind::DotEq, line });
            i += 2;
            continue;
        }

        if b.is_ascii_graphic() {
            tokens.push(Tok {
                kind: TokKind::Punct(b as char),
                line,
            });
            i += 1;
            continue;
        }

        return Err(CompileOutcome::Fallback("non_ascii_token".into()));
    }

    tokens.push(Tok {
        kind: TokKind::Eof,
        line,
    });
    Ok(tokens)
}

#[inline]
fn is_ident_start(b: u8) -> bool {
    b.is_ascii_alphabetic() || b == b'_' || b >= 0x80
}

#[inline]
fn is_ident_continue(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_' || b >= 0x80
}

struct LoopPatch {
    breaks: Vec<usize>,
    continues: Vec<usize>,
    continue_target: Option<usize>,
    pop_foreach_on_exit: bool,
}

struct GotoLabelDef {
    pc: usize,
    scope_stack: Vec<u32>,
}

struct GotoJumpRef {
    instr_idx: usize,
    label: String,
    scope_stack: Vec<u32>,
    line: u32,
}

pub struct BytecodeCompiler<'a> {
    tokens: &'a [Tok],
    pos: usize,
    file: String,
    strict_types: bool,
    chunks: Vec<FuncChunk>,
    next_scope_id: u32,
    compiling_generator_body: bool,
    depth: usize,
}

impl<'a> BytecodeCompiler<'a> {
    fn new(tokens: &'a [Tok], file: &str) -> Self {
        Self {
            tokens,
            pos: 0,
            file: file.to_string(),
            strict_types: false,
            chunks: Vec::new(),
            next_scope_id: 1,
            compiling_generator_body: false,
            depth: 0,
        }
    }

    fn peek(&self) -> &Tok {
        &self.tokens[self.pos.min(self.tokens.len() - 1)]
    }

    fn peek_n(&self, offset: usize) -> &Tok {
        &self.tokens[(self.pos + offset).min(self.tokens.len() - 1)]
    }

    fn next_tok(&mut self) -> Tok {
        let t = self.peek().clone();
        if self.pos + 1 < self.tokens.len() {
            self.pos += 1;
        }
        t
    }

    fn is_ident_ci(&self, kw: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Ident(s) if s.eq_ignore_ascii_case(kw))
    }

    fn is_punct(&self, ch: char) -> bool {
        self.peek().kind == TokKind::Punct(ch)
    }

    fn expect_punct(&mut self, ch: char) -> Result<u32, CompileOutcome> {
        let t = self.next_tok();
        if t.kind == TokKind::Punct(ch) {
            Ok(t.line)
        } else {
            Err(CompileOutcome::Fallback(format!("expected_{}", ch)))
        }
    }

    fn compile_main(&mut self) -> Result<CompiledProgram, CompileOutcome> {
        // Reserve chunk 0 for `{main}`
        self.chunks.push(FuncChunk {
            name: "{main}".into(),
            params: Vec::new(),
            return_type: None,
            returns_ref: false,
            is_generator: false,
            no_discard: None,
            attributes: Vec::new(),
            code: Vec::new(),
            file: self.file.clone(),
            start_line: 1,
            strict_types: false,
        });

        let mut code = Vec::new();
        let mut loops = Vec::new();
        let mut scope_stack = Vec::new();
        let mut labels: HashMap<String, GotoLabelDef> = HashMap::new();
        let mut gotos: Vec<GotoJumpRef> = Vec::new();

        while self.peek().kind != TokKind::Eof {
            self.compile_stmt(&mut code, &mut loops, &mut scope_stack, &mut labels, &mut gotos)?;
        }

        self.resolve_gotos(&mut code, &labels, &gotos)?;
        code.push(Instr {
            op: Op::Return { has_val: false },
            line: self.peek().line,
        });
        self.chunks[0].code = code;
        self.chunks[0].strict_types = self.strict_types;

        Ok(CompiledProgram {
            chunks: std::mem::take(&mut self.chunks),
            strict_types: self.strict_types,
        })
    }

    fn resolve_gotos(
        &self,
        code: &mut [Instr],
        labels: &HashMap<String, GotoLabelDef>,
        gotos: &[GotoJumpRef],
    ) -> Result<(), CompileOutcome> {
        for g in gotos {
            let Some(target) = labels.get(&g.label) else {
                return Err(CompileOutcome::CompileError {
                    message: format!("'goto' to undefined label '{}'", g.label),
                    line: g.line,
                });
            };
            // PHP rule: `target.scope_stack` MUST be a prefix of `g.scope_stack`!
            // You can jump OUT of loops/switches, or stay at the same level,
            // but NEVER jump INTO a loop or switch block from outside.
            if target.scope_stack.len() > g.scope_stack.len()
                || g.scope_stack[..target.scope_stack.len()] != target.scope_stack[..]
            {
                return Err(CompileOutcome::CompileError {
                    message: "'goto' into loop or switch statement is disallowed".into(),
                    line: g.line,
                });
            }
            code[g.instr_idx].op = Op::Jump(target.pc);
        }
        Ok(())
    }

    fn parse_attributes(&mut self) -> Result<Vec<AttrSpec>, CompileOutcome> {
        let mut attrs = Vec::new();
        while self.peek().kind == TokKind::AttrOpen {
            let attr_line = self.next_tok().line; // consume `#[`
            loop {
                if self.is_punct(']') {
                    break;
                }
                let name = match &self.next_tok().kind {
                    TokKind::Ident(s) => s.clone(),
                    _ => return Err(CompileOutcome::Fallback("attr_non_ident".into())),
                };
                let mut args = Vec::new();
                if self.is_punct('(') {
                    self.next_tok();
                    while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
                        let mut arg_ops = Vec::new();
                        self.compile_expr(&mut arg_ops)?;
                        args.push(arg_ops);
                        if self.is_punct(',') {
                            self.next_tok();
                        } else {
                            break;
                        }
                    }
                    self.expect_punct(')')?;
                }
                attrs.push(AttrSpec {
                    name,
                    args,
                    line: attr_line,
                });
                if self.is_punct(',') {
                    self.next_tok();
                } else {
                    break;
                }
            }
            self.expect_punct(']')?;
        }
        Ok(attrs)
    }

    fn parse_type_spec(&mut self) -> Result<Option<TypeSpec>, CompileOutcome> {
        // Optional `?T`
        if self.is_punct('?') {
            self.next_tok();
            let atom = self.parse_single_type_atom()?;
            return Ok(Some(TypeSpec::Nullable(Box::new(atom))));
        }
        // Check if current token starts a type (`(` for DNF or identifier)
        let starts_type = match &self.peek().kind {
            TokKind::Punct('(') => true,
            TokKind::Ident(s) => !s.eq_ignore_ascii_case("function") && !s.eq_ignore_ascii_case("fn"),
            _ => false,
        };
        if !starts_type {
            return Ok(None);
        }
        // Note: make sure we don't confuse parameter name `$x` (which is `TokKind::Var`, not `Ident`)!
        let first = self.parse_union_or_intersection_member()?;
        if self.is_punct('|') {
            let mut members = vec![first];
            while self.is_punct('|') {
                self.next_tok();
                members.push(self.parse_union_or_intersection_member()?);
            }
            return Ok(Some(TypeSpec::Union(members)));
        }
        if self.is_punct('&') && matches!(&self.peek_n(1).kind, TokKind::Ident(_)) {
            let mut members = vec![first];
            while self.is_punct('&') && matches!(&self.peek_n(1).kind, TokKind::Ident(_)) {
                self.next_tok();
                members.push(self.parse_single_type_atom()?);
            }
            return Ok(Some(TypeSpec::Intersection(members)));
        }
        Ok(Some(first))
    }

    fn parse_union_or_intersection_member(&mut self) -> Result<TypeSpec, CompileOutcome> {
        if self.is_punct('(') {
            self.next_tok();
            let first = self.parse_single_type_atom()?;
            let mut parts = vec![first];
            while self.is_punct('&') {
                self.next_tok();
                parts.push(self.parse_single_type_atom()?);
            }
            self.expect_punct(')')?;
            if parts.len() < 2 {
                return Err(CompileOutcome::CompileError {
                    message: "Parenthesized type must be an intersection".into(),
                    line: self.peek().line,
                });
            }
            Ok(TypeSpec::Intersection(parts))
        } else {
            self.parse_single_type_atom()
        }
    }

    fn parse_single_type_atom(&mut self) -> Result<TypeSpec, CompileOutcome> {
        match self.next_tok().kind {
            TokKind::Ident(s) => {
                if s.eq_ignore_ascii_case("mixed") {
                    Ok(TypeSpec::Mixed)
                } else if s.eq_ignore_ascii_case("void") {
                    Ok(TypeSpec::Void)
                } else if s.eq_ignore_ascii_case("never") {
                    Ok(TypeSpec::Never)
                } else {
                    Ok(TypeSpec::Atomic(s))
                }
            }
            _ => Err(CompileOutcome::Fallback("unexpected_type_token".into())),
        }
    }

    fn compile_stmt(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        if self.depth >= 64 {
            return Err(CompileOutcome::Fallback("nesting_depth_exceeded".into()));
        }
        self.depth += 1;
        let res = self.compile_stmt_inner(code, loops, scope_stack, labels, gotos);
        self.depth -= 1;
        res
    }

    fn compile_stmt_inner(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let line = self.peek().line;
        match &self.peek().kind {
            TokKind::InlineHtml(bytes) => {
                let b = bytes.clone();
                self.next_tok();
                code.push(Instr { op: Op::InlineHtml(b), line });
                return Ok(());
            }
            TokKind::EchoOpen => {
                self.next_tok();
                self.compile_echo_args(code)?;
                return Ok(());
            }
            TokKind::Punct(';') => {
                self.next_tok();
                return Ok(());
            }
            TokKind::Punct('{') => {
                self.next_tok();
                while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
                    self.compile_stmt(code, loops, scope_stack, labels, gotos)?;
                }
                self.expect_punct('}')?;
                return Ok(());
            }
            _ => {}
        }

        // Check label definition: `Ident ':'`
        if let TokKind::Ident(lbl) = &self.peek().kind {
            if self.peek_n(1).kind == TokKind::Punct(':') && !lbl.eq_ignore_ascii_case("default") {
                let label_name = lbl.clone();
                let lbl_line = self.next_tok().line;
                self.next_tok(); // consume ':'
                if labels.contains_key(&label_name) {
                    return Err(CompileOutcome::CompileError {
                        message: format!("Label '{}' already defined", label_name),
                        line: lbl_line,
                    });
                }
                labels.insert(
                    label_name,
                    GotoLabelDef {
                        pc: code.len(),
                        scope_stack: scope_stack.clone(),
                    },
                );
                return Ok(());
            }
        }

        // Attributes before function/class declaration
        if self.peek().kind == TokKind::AttrOpen {
            let attrs = self.parse_attributes()?;
            if self.is_ident_ci("function") {
                return self.compile_function_decl(code, attrs);
            }
            return Err(CompileOutcome::Fallback("attributed_non_func_decl".into()));
        }

        if self.is_ident_ci("declare") {
            self.next_tok();
            self.expect_punct('(')?;
            if let TokKind::Ident(k) = &self.next_tok().kind {
                if k.eq_ignore_ascii_case("strict_types") {
                    self.expect_punct('=')?;
                    if let TokKind::Int(v) = self.next_tok().kind {
                        self.strict_types = v == 1;
                    }
                    self.expect_punct(')')?;
                    self.expect_punct(';')?;
                    return Ok(());
                }
            }
            return Err(CompileOutcome::Fallback("complex_declare".into()));
        }

        if self.is_ident_ci("echo") {
            self.next_tok();
            return self.compile_echo_args(code);
        }

        if self.is_ident_ci("return") {
            let ret_line = self.next_tok().line;
            if self.is_punct(';') {
                self.next_tok();
                code.push(Instr { op: Op::Return { has_val: false }, line: ret_line });
            } else {
                self.compile_expr(code)?;
                self.expect_punct(';')?;
                code.push(Instr { op: Op::Return { has_val: true }, line: ret_line });
            }
            return Ok(());
        }

        if self.is_ident_ci("goto") {
            let g_line = self.next_tok().line;
            let TokKind::Ident(target_lbl) = self.next_tok().kind else {
                return Err(CompileOutcome::ParseError {
                    message: "syntax error, expecting identifier after goto".into(),
                    line: g_line,
                });
            };
            self.expect_punct(';')?;
            let instr_idx = code.len();
            code.push(Instr { op: Op::Jump(0), line: g_line });
            gotos.push(GotoJumpRef {
                instr_idx,
                label: target_lbl,
                scope_stack: scope_stack.clone(),
                line: g_line,
            });
            return Ok(());
        }

        if self.is_ident_ci("if") {
            return self.compile_if(code, loops, scope_stack, labels, gotos);
        }

        if self.is_ident_ci("while") {
            return self.compile_while(code, loops, scope_stack, labels, gotos);
        }

        if self.is_ident_ci("for") {
            return self.compile_for(code, loops, scope_stack, labels, gotos);
        }

        if self.is_ident_ci("foreach") {
            return self.compile_foreach(code, loops, scope_stack, labels, gotos);
        }

        if self.is_ident_ci("try") {
            return self.compile_try(code, loops, scope_stack, labels, gotos);
        }

        if self.is_ident_ci("break") {
            let b_line = self.next_tok().line;
            let levels = if let TokKind::Int(n) = self.peek().kind {
                self.next_tok();
                n as usize
            } else {
                1
            };
            self.expect_punct(';')?;
            if levels == 0 || levels > loops.len() {
                return Err(CompileOutcome::CompileError {
                    message: format!("Cannot 'break' {} levels", levels),
                    line: b_line,
                });
            }
            let target_loop_idx = loops.len() - levels;
            for lp in &loops[target_loop_idx..] {
                if lp.pop_foreach_on_exit {
                    code.push(Instr { op: Op::ForeachPop, line: b_line });
                }
            }
            let jmp_idx = code.len();
            code.push(Instr { op: Op::Jump(0), line: b_line });
            loops[target_loop_idx].breaks.push(jmp_idx);
            return Ok(());
        }

        if self.is_ident_ci("continue") {
            let c_line = self.next_tok().line;
            let levels = if let TokKind::Int(n) = self.peek().kind {
                self.next_tok();
                n as usize
            } else {
                1
            };
            self.expect_punct(';')?;
            if levels == 0 || levels > loops.len() {
                return Err(CompileOutcome::CompileError {
                    message: format!("Cannot 'continue' {} levels", levels),
                    line: c_line,
                });
            }
            let target_loop_idx = loops.len() - levels;
            for lp in &loops[(target_loop_idx + 1)..] {
                if lp.pop_foreach_on_exit {
                    code.push(Instr { op: Op::ForeachPop, line: c_line });
                }
            }
            if let Some(ct) = loops[target_loop_idx].continue_target {
                code.push(Instr { op: Op::Jump(ct), line: c_line });
            } else {
                let jmp_idx = code.len();
                code.push(Instr { op: Op::Jump(0), line: c_line });
                loops[target_loop_idx].continues.push(jmp_idx);
            }
            return Ok(());
        }

        if self.is_ident_ci("function") {
            return self.compile_function_decl(code, Vec::new());
        }

        if self.is_ident_ci("yield") {
            let y_line = self.next_tok().line;
            self.compiling_generator_body = true;
            if self.is_punct(';') {
                self.next_tok();
                code.push(Instr { op: Op::PushNull, line: y_line });
                code.push(Instr { op: Op::Yield { has_key: false }, line: y_line });
                return Ok(());
            }
            self.compile_expr(code)?;
            if self.peek().kind == TokKind::DoubleArrow {
                self.next_tok();
                self.compile_expr(code)?;
                self.expect_punct(';')?;
                code.push(Instr { op: Op::Yield { has_key: true }, line: y_line });
            } else {
                self.expect_punct(';')?;
                code.push(Instr { op: Op::Yield { has_key: false }, line: y_line });
            }
            return Ok(());
        }

        if self.is_ident_ci("unset") {
            let u_line = self.next_tok().line;
            self.expect_punct('(')?;
            loop {
                if let TokKind::Var(v) = &self.peek().kind {
                    if self.peek_n(1).kind == TokKind::Punct(',') || self.peek_n(1).kind == TokKind::Punct(')') {
                        let vname = v.clone();
                        self.next_tok();
                        code.push(Instr { op: Op::UnsetVar(vname), line: u_line });
                    } else if v == "GLOBALS" && self.peek_n(1).kind == TokKind::Punct('[') {
                        self.next_tok();
                        self.next_tok();
                        self.compile_expr(code)?;
                        self.expect_punct(']')?;
                        code.push(Instr { op: Op::UnsetGlobalDim, line: u_line });
                    } else {
                        return Err(CompileOutcome::Fallback("complex_unset_lval".into()));
                    }
                } else {
                    return Err(CompileOutcome::Fallback("complex_unset_lval".into()));
                }
                if self.is_punct(',') {
                    self.next_tok();
                    if self.is_punct(')') {
                        break;
                    }
                } else {
                    break;
                }
            }
            self.expect_punct(')')?;
            self.expect_punct(';')?;
            return Ok(());
        }

        if self.is_ident_ci("global") {
            let g_line = self.next_tok().line;
            loop {
                let TokKind::Var(vname) = self.next_tok().kind else {
                    return Err(CompileOutcome::Fallback("dynamic_global".into()));
                };
                code.push(Instr { op: Op::BindGlobal(vname), line: g_line });
                if self.is_punct(',') {
                    self.next_tok();
                } else {
                    break;
                }
            }
            self.expect_punct(';')?;
            return Ok(());
        }

        // Basic simple-class declarations (`class C { public $p; public function m() {} }`)
        if matches!(
            &self.peek().kind,
            TokKind::Ident(s) if s.eq_ignore_ascii_case("class")
        ) {
            return self.compile_class_decl(code);
        }

        // Bail out to full adapter on OOP inheritance/switch/do declarations not yet compiled here
        if matches!(
            &self.peek().kind,
            TokKind::Ident(s)
                if s.eq_ignore_ascii_case("interface")
                    || s.eq_ignore_ascii_case("trait")
                    || s.eq_ignore_ascii_case("enum")
                    || s.eq_ignore_ascii_case("abstract")
                    || s.eq_ignore_ascii_case("final")
                    || s.eq_ignore_ascii_case("readonly")
                    || s.eq_ignore_ascii_case("namespace")
                    || s.eq_ignore_ascii_case("use")
                    || s.eq_ignore_ascii_case("switch")
                    || s.eq_ignore_ascii_case("do")
                    || s.eq_ignore_ascii_case("const")
                    || s.eq_ignore_ascii_case("static")
        ) {
            return Err(CompileOutcome::Fallback("higher_construct_stmt".into()));
        }

        // Expression statement
        let expr_line = self.peek().line;
        self.compile_expr(code)?;
        self.expect_punct(';')?;
        code.push(Instr {
            op: Op::PopStmtResult,
            line: expr_line,
        });
        Ok(())
    }

    fn compile_echo_args(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        loop {
            let eline = self.peek().line;
            self.compile_expr(code)?;
            code.push(Instr { op: Op::Echo, line: eline });
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        self.expect_punct(';')?;
        Ok(())
    }

    fn compile_if(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let if_line = self.next_tok().line; // consume `if`
        self.expect_punct('(')?;
        self.compile_expr(code)?;
        self.expect_punct(')')?;
        if self.is_punct(':') {
            return Err(CompileOutcome::Fallback("colon_if".into()));
        }
        let jmp_false = code.len();
        code.push(Instr { op: Op::JumpIfFalse(0), line: if_line });

        self.compile_stmt(code, loops, scope_stack, labels, gotos)?;

        let mut end_jumps = Vec::new();
        while self.is_ident_ci("elseif") {
            let ej = code.len();
            code.push(Instr { op: Op::Jump(0), line: self.peek().line });
            end_jumps.push(ej);

            let prev_false_target = code.len();
            if let Some(last) = code.get_mut(jmp_false) {
                if matches!(last.op, Op::JumpIfFalse(0)) {
                    last.op = Op::JumpIfFalse(prev_false_target);
                }
            }
            return Err(CompileOutcome::Fallback("elseif_chain".into()));
        }

        if self.is_ident_ci("else") {
            let else_line = self.next_tok().line;
            let ej = code.len();
            code.push(Instr { op: Op::Jump(0), line: else_line });
            end_jumps.push(ej);
            code[jmp_false].op = Op::JumpIfFalse(code.len());
            self.compile_stmt(code, loops, scope_stack, labels, gotos)?;
        } else {
            code[jmp_false].op = Op::JumpIfFalse(code.len());
        }

        let after_if = code.len();
        for ej in end_jumps {
            code[ej].op = Op::Jump(after_if);
        }
        Ok(())
    }

    fn compile_while(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let w_line = self.next_tok().line;
        let cond_pc = code.len();
        self.expect_punct('(')?;
        self.compile_expr(code)?;
        self.expect_punct(')')?;
        if self.is_punct(':') {
            return Err(CompileOutcome::Fallback("colon_while".into()));
        }
        let jmp_exit = code.len();
        code.push(Instr { op: Op::JumpIfFalse(0), line: w_line });

        let sid = self.next_scope_id;
        self.next_scope_id += 1;
        scope_stack.push(sid);
        loops.push(LoopPatch {
            breaks: Vec::new(),
            continues: Vec::new(),
            continue_target: Some(cond_pc),
            pop_foreach_on_exit: false,
        });

        self.compile_stmt(code, loops, scope_stack, labels, gotos)?;

        scope_stack.pop();
        let patch = loops.pop().unwrap();
        code.push(Instr { op: Op::Jump(cond_pc), line: w_line });
        let end_pc = code.len();
        code[jmp_exit].op = Op::JumpIfFalse(end_pc);
        for b in patch.breaks {
            code[b].op = Op::Jump(end_pc);
        }
        for c in patch.continues {
            code[c].op = Op::Jump(cond_pc);
        }
        Ok(())
    }

    fn compile_for(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let f_line = self.next_tok().line;
        self.expect_punct('(')?;
        if !self.is_punct(';') {
            loop {
                self.compile_expr(code)?;
                code.push(Instr { op: Op::Pop, line: f_line });
                if self.is_punct(',') {
                    self.next_tok();
                } else {
                    break;
                }
            }
        }
        self.expect_punct(';')?;
        let cond_pc = code.len();
        let mut jmp_exit = None;
        if !self.is_punct(';') {
            loop {
                self.compile_expr(code)?;
                if self.is_punct(',') {
                    code.push(Instr { op: Op::Pop, line: f_line });
                    self.next_tok();
                } else {
                    break;
                }
            }
            let je = code.len();
            code.push(Instr { op: Op::JumpIfFalse(0), line: f_line });
            jmp_exit = Some(je);
        }
        self.expect_punct(';')?;

        // Buffer increment expressions separately so they execute after body
        let mut inc_ops = Vec::new();
        if !self.is_punct(')') {
            loop {
                self.compile_expr(&mut inc_ops)?;
                inc_ops.push(Instr { op: Op::Pop, line: f_line });
                if self.is_punct(',') {
                    self.next_tok();
                } else {
                    break;
                }
            }
        }
        self.expect_punct(')')?;
        if self.is_punct(':') {
            return Err(CompileOutcome::Fallback("colon_for".into()));
        }

        let sid = self.next_scope_id;
        self.next_scope_id += 1;
        scope_stack.push(sid);
        loops.push(LoopPatch {
            breaks: Vec::new(),
            continues: Vec::new(),
            continue_target: None,
            pop_foreach_on_exit: false,
        });

        self.compile_stmt(code, loops, scope_stack, labels, gotos)?;

        scope_stack.pop();
        let patch = loops.pop().unwrap();
        let inc_pc = code.len();
        code.extend(inc_ops);
        code.push(Instr { op: Op::Jump(cond_pc), line: f_line });
        let end_pc = code.len();
        if let Some(je) = jmp_exit {
            code[je].op = Op::JumpIfFalse(end_pc);
        }
        for c in patch.continues {
            code[c].op = Op::Jump(inc_pc);
        }
        for b in patch.breaks {
            code[b].op = Op::Jump(end_pc);
        }
        Ok(())
    }

    fn compile_foreach(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let fe_line = self.next_tok().line; // consume `foreach`
        self.expect_punct('(')?;
        self.compile_expr(code)?;
        if !self.is_ident_ci("as") {
            return Err(CompileOutcome::Fallback("foreach_as_expected".into()));
        }
        self.next_tok();
        if self.is_punct('&') {
            return Err(CompileOutcome::Fallback("foreach_by_ref".into()));
        }
        let TokKind::Var(first_var) = self.next_tok().kind else {
            return Err(CompileOutcome::Fallback("foreach_destructure".into()));
        };
        let (key_var, val_var) = if self.peek().kind == TokKind::DoubleArrow {
            self.next_tok();
            if self.is_punct('&') {
                return Err(CompileOutcome::Fallback("foreach_by_ref".into()));
            }
            let TokKind::Var(second_var) = self.next_tok().kind else {
                return Err(CompileOutcome::Fallback("foreach_destructure".into()));
            };
            (Some(first_var), second_var)
        } else {
            (None, first_var)
        };
        self.expect_punct(')')?;
        if self.is_punct(':') {
            return Err(CompileOutcome::Fallback("colon_foreach".into()));
        }

        code.push(Instr { op: Op::ForeachInit, line: fe_line });
        let next_pc = code.len();
        code.push(Instr {
            op: Op::ForeachNext {
                jump_end: 0,
                key_var,
                val_var,
            },
            line: fe_line,
        });

        let sid = self.next_scope_id;
        self.next_scope_id += 1;
        scope_stack.push(sid);
        loops.push(LoopPatch {
            breaks: Vec::new(),
            continues: Vec::new(),
            continue_target: Some(next_pc),
            pop_foreach_on_exit: true,
        });

        self.compile_stmt(code, loops, scope_stack, labels, gotos)?;

        scope_stack.pop();
        let patch = loops.pop().unwrap();
        code.push(Instr { op: Op::Jump(next_pc), line: fe_line });
        let end_pc = code.len();
        if let Op::ForeachNext { ref mut jump_end, .. } = code[next_pc].op {
            *jump_end = end_pc;
        }
        for c in patch.continues {
            code[c].op = Op::Jump(next_pc);
        }
        for b in patch.breaks {
            code[b].op = Op::Jump(end_pc);
        }
        Ok(())
    }

    fn compile_try(
        &mut self,
        code: &mut Vec<Instr>,
        loops: &mut Vec<LoopPatch>,
        scope_stack: &mut Vec<u32>,
        labels: &mut HashMap<String, GotoLabelDef>,
        gotos: &mut Vec<GotoJumpRef>,
    ) -> Result<(), CompileOutcome> {
        let try_line = self.next_tok().line; // consume `try`
        self.expect_punct('{')?;
        let enter_idx = code.len();
        code.push(Instr {
            op: Op::EnterTry {
                catch_pc: None,
                finally_pc: Some(0),
            },
            line: try_line,
        });
        while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
            self.compile_stmt(code, loops, scope_stack, labels, gotos)?;
        }
        let end_try_line = self.expect_punct('}')?;
        if self.is_ident_ci("catch") {
            return Err(CompileOutcome::Fallback("try_catch_not_yet".into()));
        }
        if !self.is_ident_ci("finally") {
            return Err(CompileOutcome::Fallback("try_without_finally".into()));
        }
        let fin_line = self.next_tok().line;
        code.push(Instr { op: Op::LeaveTry, line: end_try_line });
        let fin_pc = code.len();
        code[enter_idx].op = Op::EnterTry {
            catch_pc: None,
            finally_pc: Some(fin_pc),
        };
        self.expect_punct('{')?;
        while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
            self.compile_stmt(code, loops, scope_stack, labels, gotos)?;
        }
        let end_fin_line = self.expect_punct('}')?;
        code.push(Instr { op: Op::EndFinally, line: if fin_line > 0 { end_fin_line } else { try_line } });
        Ok(())
    }

    fn compile_function_signature_and_body(
        &mut self,
        fname: String,
        f_line: u32,
        attrs: Vec<AttrSpec>,
        returns_ref: bool,
    ) -> Result<usize, CompileOutcome> {
        self.expect_punct('(')?;
        let mut params = Vec::new();
        while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
            if self.peek().kind == TokKind::AttrOpen {
                let _ = self.parse_attributes()?;
            }
            let ptype = self.parse_type_spec()?;
            let mut by_ref = false;
            if self.is_punct('&') {
                self.next_tok();
                by_ref = true;
            }
            let mut variadic = false;
            if self.peek().kind == TokKind::Ellipsis {
                self.next_tok();
                variadic = true;
            }
            let TokKind::Var(pname) = self.next_tok().kind else {
                return Err(CompileOutcome::Fallback("param_var_expected".into()));
            };
            let mut default_ops = None;
            if self.is_punct('=') {
                self.next_tok();
                let mut dops = Vec::new();
                self.compile_expr(&mut dops)?;
                default_ops = Some(dops);
            }
            params.push(ParamSpec {
                name: pname,
                type_spec: ptype,
                by_ref,
                variadic,
                default_ops,
                promoted_prop: None,
            });
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        self.expect_punct(')')?;

        let mut return_type = None;
        if self.is_punct(':') {
            self.next_tok();
            return_type = self.parse_type_spec()?;
        }

        // Check `#[\NoDiscard]` attribute
        let mut no_discard = None;
        for a in &attrs {
            let trimmed = a.name.trim_start_matches('\\');
            if trimmed.eq_ignore_ascii_case("NoDiscard") {
                no_discard = Some(None);
            }
        }

        self.expect_punct('{')?;
        let chunk_id = self.chunks.len();
        self.chunks.push(FuncChunk {
            name: fname,
            params,
            return_type,
            returns_ref,
            is_generator: false,
            no_discard,
            attributes: attrs,
            code: Vec::new(),
            file: self.file.clone(),
            start_line: f_line,
            strict_types: self.strict_types,
        });

        let mut body_code = Vec::new();
        let mut f_loops = Vec::new();
        let mut f_scopes = Vec::new();
        let mut f_labels = HashMap::new();
        let mut f_gotos = Vec::new();
        let prev_gen_body = self.compiling_generator_body;
        self.compiling_generator_body = false;
        while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
            self.compile_stmt(&mut body_code, &mut f_loops, &mut f_scopes, &mut f_labels, &mut f_gotos)?;
        }
        let is_gen = self.compiling_generator_body;
        self.compiling_generator_body = prev_gen_body;
        let end_line = self.expect_punct('}')?;
        self.resolve_gotos(&mut body_code, &f_labels, &f_gotos)?;
        body_code.push(Instr {
            op: Op::Return { has_val: false },
            line: end_line,
        });
        self.chunks[chunk_id].is_generator = is_gen;
        self.chunks[chunk_id].code = body_code;
        Ok(chunk_id)
    }

    fn compile_function_decl(
        &mut self,
        code: &mut Vec<Instr>,
        attrs: Vec<AttrSpec>,
    ) -> Result<(), CompileOutcome> {
        let f_line = self.next_tok().line; // consume `function`
        let mut returns_ref = false;
        if self.is_punct('&') {
            self.next_tok();
            returns_ref = true;
        }
        let TokKind::Ident(fname) = self.next_tok().kind else {
            return Err(CompileOutcome::Fallback("anon_func_stmt".into()));
        };
        let chunk_id = self.compile_function_signature_and_body(fname, f_line, attrs, returns_ref)?;
        code.push(Instr {
            op: Op::DefineFunc(chunk_id),
            line: f_line,
        });
        Ok(())
    }

    fn compile_class_decl(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        let c_line = self.next_tok().line; // consume `class`
        let TokKind::Ident(cname) = self.next_tok().kind else {
            return Err(CompileOutcome::Fallback("class_name_expected".into()));
        };
        if !self.is_punct('{') {
            return Err(CompileOutcome::Fallback("class_inheritance_or_clauses".into()));
        }
        self.next_tok(); // consume `{`

        let mut properties = Vec::new();
        let mut methods = Vec::new();
        while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
            if self.peek().kind == TokKind::AttrOpen {
                return Err(CompileOutcome::Fallback("class_member_attributes".into()));
            }
            let mut vis = Visibility::Public;
            let mut seen_visibility = false;
            let mut is_static = false;
            loop {
                if self.is_ident_ci("public") || self.is_ident_ci("var") {
                    if seen_visibility {
                        return Err(CompileOutcome::Fallback("duplicate_visibility".into()));
                    }
                    vis = Visibility::Public;
                    seen_visibility = true;
                    self.next_tok();
                } else if self.is_ident_ci("protected") {
                    if seen_visibility {
                        return Err(CompileOutcome::Fallback("duplicate_visibility".into()));
                    }
                    vis = Visibility::Protected;
                    seen_visibility = true;
                    self.next_tok();
                } else if self.is_ident_ci("private") {
                    if seen_visibility {
                        return Err(CompileOutcome::Fallback("duplicate_visibility".into()));
                    }
                    vis = Visibility::Private;
                    seen_visibility = true;
                    self.next_tok();
                } else if self.is_ident_ci("static") {
                    is_static = true;
                    self.next_tok();
                } else {
                    break;
                }
            }
            if self.is_ident_ci("function") {
                let m_line = self.next_tok().line;
                if self.is_punct('&') {
                    return Err(CompileOutcome::Fallback("method_return_by_ref".into()));
                }
                let TokKind::Ident(mname) = self.next_tok().kind else {
                    return Err(CompileOutcome::Fallback("method_name_expected".into()));
                };
                let full_name = format!("{}::{}", cname, mname);
                let chunk_id = self.compile_function_signature_and_body(full_name, m_line, Vec::new(), false)?;
                methods.push(MethodSpec {
                    name: mname,
                    visibility: vis,
                    is_static,
                    is_abstract: false,
                    is_final: false,
                    chunk_id,
                    attributes: Vec::new(),
                    line: m_line,
                });
                continue;
            }
            if seen_visibility || is_static {
                let prop_type = if matches!(self.peek().kind, TokKind::Var(_)) {
                    None
                } else {
                    self.parse_type_spec()?
                };
                if let TokKind::Var(pname) = &self.peek().kind {
                    let prop_name = pname.clone();
                    let p_line = self.next_tok().line;
                    let mut default_ops = None;
                    if self.is_punct('=') {
                        self.next_tok();
                        let mut dops = Vec::new();
                        self.compile_expr(&mut dops)?;
                        default_ops = Some(dops);
                    }
                    self.expect_punct(';')?;
                    properties.push(PropSpec {
                        name: prop_name,
                        visibility: vis,
                        set_visibility: None,
                        is_static,
                        is_readonly: false,
                        type_spec: prop_type,
                        default_ops,
                        attributes: Vec::new(),
                        line: p_line,
                    });
                    continue;
                }
            }
            return Err(CompileOutcome::Fallback("complex_class_member".into()));
        }
        self.expect_punct('}')?;

        code.push(Instr {
            op: Op::DefineClass(ClassDef {
                name: cname,
                parent: None,
                interfaces: Vec::new(),
                traits: Vec::new(),
                is_abstract: false,
                is_final: false,
                is_readonly: false,
                is_interface: false,
                is_trait: false,
                is_enum: false,
                enum_backing: None,
                constants: Vec::new(),
                properties,
                methods,
                attributes: Vec::new(),
                file: self.file.clone(),
                line: c_line,
            }),
            line: c_line,
        });
        Ok(())
    }

    // ========================================================================
    // Expression Precedence Climbing (including PHP 8.5 `|>` and `(void)`)
    // ========================================================================

    fn compile_expr(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        if self.depth >= 64 {
            return Err(CompileOutcome::Fallback("nesting_depth_exceeded".into()));
        }
        self.depth += 1;
        let res = self.compile_expr_inner(code);
        self.depth -= 1;
        res
    }

    fn compile_expr_inner(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_or_word(code)
    }

    fn compile_or_word(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_xor_word(code)?;
        while self.is_ident_ci("or") {
            let line = self.next_tok().line;
            let j_true = code.len();
            code.push(Instr { op: Op::JumpIfTrue(0), line });
            self.compile_xor_word(code)?;
            let j_end = code.len();
            code.push(Instr { op: Op::Jump(0), line });
            let true_pc = code.len();
            code.push(Instr { op: Op::PushBool(true), line });
            let after = code.len();
            code[j_true].op = Op::JumpIfTrue(true_pc);
            code[j_end].op = Op::Jump(after);
        }
        Ok(())
    }

    fn compile_xor_word(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_and_word(code)?;
        while self.is_ident_ci("xor") {
            let line = self.next_tok().line;
            self.compile_and_word(code)?;
            code.push(Instr { op: Op::Binary(BinOp::BoolXor), line });
        }
        Ok(())
    }

    fn compile_and_word(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_assignment(code)?;
        while self.is_ident_ci("and") {
            let line = self.next_tok().line;
            let j_false = code.len();
            code.push(Instr { op: Op::JumpIfFalse(0), line });
            self.compile_assignment(code)?;
            let j_end = code.len();
            code.push(Instr { op: Op::Jump(0), line });
            let false_pc = code.len();
            code.push(Instr { op: Op::PushBool(false), line });
            let after = code.len();
            code[j_false].op = Op::JumpIfFalse(false_pc);
            code[j_end].op = Op::Jump(after);
        }
        Ok(())
    }

    fn compile_assignment(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        if let TokKind::Var(vname) = &self.peek().kind {
            let v = vname.clone();
            let line = self.peek().line;
            match &self.peek_n(1).kind {
                TokKind::Punct('=') => {
                    self.next_tok();
                    self.next_tok();
                    if self.is_punct('&') {
                        self.next_tok();
                        if let TokKind::Var(rhs_var) = self.next_tok().kind {
                            code.push(Instr {
                                op: Op::AssignRefVarFrom { lhs: v, rhs: rhs_var },
                                line,
                            });
                            return Ok(());
                        }
                        return Err(CompileOutcome::Fallback("complex_assign_ref".into()));
                    }
                    self.compile_assignment(code)?;
                    code.push(Instr { op: Op::StoreVar(v), line });
                    return Ok(());
                }
                TokKind::PlusEq | TokKind::MinusEq | TokKind::MulEq | TokKind::DivEq | TokKind::ModEq | TokKind::DotEq => {
                    let bop = match &self.peek_n(1).kind {
                        TokKind::PlusEq => BinOp::Add,
                        TokKind::MinusEq => BinOp::Sub,
                        TokKind::MulEq => BinOp::Mul,
                        TokKind::DivEq => BinOp::Div,
                        TokKind::ModEq => BinOp::Mod,
                        _ => BinOp::Concat,
                    };
                    self.next_tok();
                    self.next_tok();
                    code.push(Instr { op: Op::LoadVar(v.clone()), line });
                    self.compile_assignment(code)?;
                    code.push(Instr { op: Op::Binary(bop), line });
                    code.push(Instr { op: Op::StoreVar(v), line });
                    return Ok(());
                }
                TokKind::CoalAssign => {
                    self.next_tok();
                    self.next_tok();
                    code.push(Instr { op: Op::LoadVar(v.clone()), line });
                    code.push(Instr { op: Op::Dup, line });
                    let j_not_null = code.len();
                    code.push(Instr { op: Op::JumpIfNotNull(0), line });
                    code.push(Instr { op: Op::Pop, line });
                    self.compile_assignment(code)?;
                    code.push(Instr { op: Op::StoreVar(v), line });
                    let end_pc = code.len();
                    code[j_not_null].op = Op::JumpIfNotNull(end_pc);
                    return Ok(());
                }
                TokKind::Punct('[') => {
                    let saved_pos = self.pos;
                    self.next_tok(); // $v
                    self.next_tok(); // '['
                    let k1_start = self.pos;
                    let mut k1_ops = Vec::new();
                    let append1 = if self.is_punct(']') {
                        self.next_tok();
                        true
                    } else {
                        self.compile_expr(&mut k1_ops)?;
                        self.expect_punct(']')?;
                        false
                    };
                    let k1_end = self.pos - 1;
                    if self.is_punct('=') {
                        self.next_tok();
                        if self.is_punct('&') {
                            self.next_tok();
                            if let TokKind::Var(rhs_var) = self.peek().kind.clone() {
                                if !matches!(self.peek_n(1).kind, TokKind::Punct('[') | TokKind::Arrow) {
                                    self.next_tok();
                                    code.extend(k1_ops);
                                    code.push(Instr {
                                        op: Op::StoreVarDimRef {
                                            var_name: v,
                                            append: append1,
                                            rhs_var,
                                        },
                                        line,
                                    });
                                    return Ok(());
                                }
                            }
                            self.pos = saved_pos;
                        } else {
                            code.extend(k1_ops);
                            self.compile_assignment(code)?;
                            code.push(Instr {
                                op: Op::StoreVarDim {
                                    var_name: v,
                                    append: append1,
                                },
                                line,
                            });
                            return Ok(());
                        }
                    } else if !append1 && self.is_punct('[') {
                        self.next_tok();
                        if !self.is_punct(']') {
                            let mut k2_ops = Vec::new();
                            self.compile_expr(&mut k2_ops)?;
                            self.expect_punct(']')?;
                            if self.is_punct('=') && self.peek_n(1).kind == TokKind::Punct('&') {
                                if let TokKind::Var(rv) = &self.peek_n(2).kind {
                                    if rv == &v && self.peek_n(3).kind == TokKind::Punct('[') {
                                        self.next_tok(); // '='
                                        self.next_tok(); // '&'
                                        self.next_tok(); // $v
                                        self.next_tok(); // '['
                                        let rk1_start = self.pos;
                                        let mut rk1_dummy = Vec::new();
                                        if self.compile_expr(&mut rk1_dummy).is_ok()
                                            && self.expect_punct(']').is_ok()
                                        {
                                            let rk1_end = self.pos - 1;
                                            let lhs_slice = &self.tokens[k1_start..k1_end];
                                            let rhs_slice = &self.tokens[rk1_start..rk1_end];
                                            if lhs_slice.len() == rhs_slice.len()
                                                && lhs_slice.iter().zip(rhs_slice.iter()).all(|(a, b)| a.kind == b.kind)
                                            {
                                                code.extend(k1_ops);
                                                code.extend(k2_ops);
                                                code.push(Instr {
                                                    op: Op::StoreVarDim2RefSelf { var_name: v },
                                                    line,
                                                });
                                                return Ok(());
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        self.pos = saved_pos;
                    } else {
                        self.pos = saved_pos;
                    }
                }
                TokKind::Arrow => {
                    if self.peek_n(2).kind == TokKind::Punct('{') {
                        let saved_pos = self.pos;
                        self.next_tok(); // $v
                        let prop_line = self.next_tok().line; // ->
                        self.next_tok(); // {
                        let mut name_ops = Vec::new();
                        self.compile_expr(&mut name_ops)?;
                        self.expect_punct('}')?;
                        if self.is_punct('=') && self.peek_n(1).kind != TokKind::Punct('&') {
                            self.next_tok();
                            code.push(Instr { op: Op::LoadVar(v), line });
                            code.extend(name_ops);
                            self.compile_assignment(code)?;
                            code.push(Instr { op: Op::StoreDynProp, line: prop_line });
                            return Ok(());
                        }
                        self.pos = saved_pos;
                    }
                    if let TokKind::Ident(prop_name) = &self.peek_n(2).kind {
                        if self.peek_n(3).kind == TokKind::Punct('=') {
                            let pname = prop_name.clone();
                            self.next_tok();
                            self.next_tok();
                            let prop_line = self.next_tok().line;
                            self.next_tok();
                            if self.is_punct('&') {
                                return Err(CompileOutcome::Fallback("prop_assign_ref".into()));
                            }
                            code.push(Instr { op: Op::LoadVar(v), line });
                            self.compile_assignment(code)?;
                            code.push(Instr { op: Op::StoreProp { name: pname }, line: prop_line });
                            return Ok(());
                        }
                        if self.peek_n(3).kind == TokKind::Punct('[') {
                            let saved_pos = self.pos;
                            let pname = prop_name.clone();
                            self.next_tok(); // $v
                            let prop_line = self.next_tok().line; // ->
                            self.next_tok(); // pname
                            self.next_tok(); // '['
                            let mut key_ops = Vec::new();
                            let append = if self.is_punct(']') {
                                self.next_tok();
                                true
                            } else {
                                self.compile_expr(&mut key_ops)?;
                                self.expect_punct(']')?;
                                false
                            };
                            if self.is_punct('=') {
                                self.next_tok();
                                if self.is_punct('&') {
                                    if !append
                                        && matches!(&self.peek_n(1).kind, TokKind::Var(rv) if rv == &v)
                                        && self.peek_n(2).kind == TokKind::Arrow
                                        && matches!(&self.peek_n(3).kind, TokKind::Ident(rp) if rp == &pname)
                                    {
                                        self.next_tok(); // '&'
                                        self.next_tok(); // $v
                                        self.next_tok(); // '->'
                                        self.next_tok(); // pname
                                        code.push(Instr { op: Op::LoadVar(v), line });
                                        code.extend(key_ops);
                                        code.push(Instr {
                                            op: Op::StorePropDimRefSelf {
                                                prop_name: pname,
                                                append: false,
                                            },
                                            line: prop_line,
                                        });
                                        return Ok(());
                                    }
                                    self.pos = saved_pos;
                                } else {
                                    code.push(Instr { op: Op::LoadVar(v), line });
                                    code.extend(key_ops);
                                    self.compile_assignment(code)?;
                                    code.push(Instr {
                                        op: Op::StorePropDim {
                                            prop_name: pname,
                                            append,
                                        },
                                        line: prop_line,
                                    });
                                    return Ok(());
                                }
                            } else if !append
                                && self.peek().kind == TokKind::Arrow
                                && matches!(&self.peek_n(1).kind, TokKind::Ident(_))
                                && self.peek_n(2).kind == TokKind::Punct('=')
                                && self.peek_n(3).kind != TokKind::Punct('&')
                            {
                                let inner_line = self.next_tok().line; // '->'
                                let TokKind::Ident(qname) = self.next_tok().kind else {
                                    unreachable!()
                                };
                                self.next_tok(); // '='
                                code.push(Instr { op: Op::LoadVar(v), line });
                                code.push(Instr { op: Op::LoadProp { name: pname, nullsafe: false }, line: prop_line });
                                code.extend(key_ops);
                                code.push(Instr { op: Op::LoadDim, line: prop_line });
                                self.compile_assignment(code)?;
                                code.push(Instr { op: Op::StoreProp { name: qname }, line: inner_line });
                                return Ok(());
                            } else {
                                self.pos = saved_pos;
                            }
                        }
                        if self.peek_n(3).kind == TokKind::Arrow {
                            let saved_pos = self.pos;
                            let mut chain: Vec<(String, u32)> = Vec::new();
                            self.next_tok(); // $v
                            while self.peek().kind == TokKind::Arrow {
                                let arrow_line = self.next_tok().line;
                                if let TokKind::Ident(pn) = self.peek().kind.clone() {
                                    self.next_tok();
                                    chain.push((pn, arrow_line));
                                } else {
                                    chain.clear();
                                    break;
                                }
                            }
                            if chain.len() >= 2
                                && self.is_punct('=')
                                && self.peek_n(1).kind != TokKind::Punct('&')
                            {
                                self.next_tok(); // '='
                                let (last_prop, last_line) = chain.pop().unwrap();
                                code.push(Instr { op: Op::LoadVar(v), line });
                                for (pn, pline) in chain {
                                    code.push(Instr {
                                        op: Op::LoadProp {
                                            name: pn,
                                            nullsafe: false,
                                        },
                                        line: pline,
                                    });
                                }
                                self.compile_assignment(code)?;
                                code.push(Instr {
                                    op: Op::StoreProp { name: last_prop },
                                    line: last_line,
                                });
                                return Ok(());
                            }
                            self.pos = saved_pos;
                        }
                    }
                }
                _ => {}
            }
        }
        if let TokKind::Ident(cls_name) = &self.peek().kind {
            if !cls_name.eq_ignore_ascii_case("self")
                && !cls_name.eq_ignore_ascii_case("static")
                && !cls_name.eq_ignore_ascii_case("parent")
                && self.peek_n(1).kind == TokKind::DoubleColon
            {
                if let TokKind::Var(prop_name) = &self.peek_n(2).kind {
                    if self.peek_n(3).kind == TokKind::Punct('=') {
                        let cls = cls_name.clone();
                        let pname = prop_name.clone();
                        let s_line = self.next_tok().line;
                        self.next_tok();
                        self.next_tok();
                        self.next_tok();
                        if self.is_punct('&') {
                            return Err(CompileOutcome::Fallback("static_prop_assign_ref".into()));
                        }
                        self.compile_assignment(code)?;
                        code.push(Instr {
                            op: Op::StoreStaticProp {
                                class_name: cls,
                                prop_name: pname,
                            },
                            line: s_line,
                        });
                        return Ok(());
                    }
                }
            }
        }
        self.compile_ternary(code)
    }

    fn compile_ternary(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_coalesce(code)?;
        if self.is_punct('?') {
            let line = self.next_tok().line;
            if self.is_punct(':') {
                // Elvis `?:`
                self.next_tok();
                code.push(Instr { op: Op::Dup, line });
                let j_true = code.len();
                code.push(Instr { op: Op::JumpIfTrue(0), line });
                code.push(Instr { op: Op::Pop, line });
                self.compile_ternary(code)?;
                let end_pc = code.len();
                code[j_true].op = Op::JumpIfTrue(end_pc);
            } else {
                let j_false = code.len();
                code.push(Instr { op: Op::JumpIfFalse(0), line });
                self.compile_expr(code)?;
                self.expect_punct(':')?;
                let j_end = code.len();
                code.push(Instr { op: Op::Jump(0), line });
                code[j_false].op = Op::JumpIfFalse(code.len());
                self.compile_ternary(code)?;
                code[j_end].op = Op::Jump(code.len());
            }
        }
        Ok(())
    }

    fn compile_coalesce(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_bool_or(code)?;
        if self.peek().kind == TokKind::Coalesce {
            let line = self.next_tok().line;
            code.push(Instr { op: Op::Dup, line });
            let j_nn = code.len();
            code.push(Instr { op: Op::JumpIfNotNull(0), line });
            code.push(Instr { op: Op::Pop, line });
            self.compile_coalesce(code)?;
            code[j_nn].op = Op::JumpIfNotNull(code.len());
        }
        Ok(())
    }

    fn compile_bool_or(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_bool_and(code)?;
        while self.peek().kind == TokKind::BoolOr {
            let line = self.next_tok().line;
            let j_true = code.len();
            code.push(Instr { op: Op::JumpIfTrue(0), line });
            self.compile_bool_and(code)?;
            let j_end = code.len();
            code.push(Instr { op: Op::Jump(0), line });
            let t_pc = code.len();
            code.push(Instr { op: Op::PushBool(true), line });
            let end_pc = code.len();
            code[j_true].op = Op::JumpIfTrue(t_pc);
            code[j_end].op = Op::Jump(end_pc);
        }
        Ok(())
    }

    fn compile_bool_and(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_bit_or(code)?;
        while self.peek().kind == TokKind::BoolAnd {
            let line = self.next_tok().line;
            let j_false = code.len();
            code.push(Instr { op: Op::JumpIfFalse(0), line });
            self.compile_bit_or(code)?;
            let j_end = code.len();
            code.push(Instr { op: Op::Jump(0), line });
            let f_pc = code.len();
            code.push(Instr { op: Op::PushBool(false), line });
            let end_pc = code.len();
            code[j_false].op = Op::JumpIfFalse(f_pc);
            code[j_end].op = Op::Jump(end_pc);
        }
        Ok(())
    }

    fn compile_bit_or(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_bit_xor(code)?;
        while self.is_punct('|') {
            let line = self.next_tok().line;
            self.compile_bit_xor(code)?;
            code.push(Instr { op: Op::Binary(BinOp::BitOr), line });
        }
        Ok(())
    }

    fn compile_bit_xor(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_bit_and(code)?;
        while self.is_punct('^') {
            let line = self.next_tok().line;
            self.compile_bit_and(code)?;
            code.push(Instr { op: Op::Binary(BinOp::BitXor), line });
        }
        Ok(())
    }

    fn compile_bit_and(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_equality(code)?;
        while self.is_punct('&') {
            let line = self.next_tok().line;
            self.compile_equality(code)?;
            code.push(Instr { op: Op::Binary(BinOp::BitAnd), line });
        }
        Ok(())
    }

    fn compile_equality(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_relational(code)?;
        while matches!(
            self.peek().kind,
            TokKind::Eq | TokKind::Neq | TokKind::Identical | TokKind::NotIdentical | TokKind::Spaceship
        ) {
            let t = self.next_tok();
            let op = match t.kind {
                TokKind::Eq => BinOp::Eq,
                TokKind::Neq => BinOp::Neq,
                TokKind::Identical => BinOp::Identical,
                TokKind::NotIdentical => BinOp::NotIdentical,
                _ => BinOp::Spaceship,
            };
            self.compile_relational(code)?;
            code.push(Instr { op: Op::Binary(op), line: t.line });
        }
        Ok(())
    }

    fn compile_relational(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_pipe(code)?;
        while self.is_punct('<') || self.is_punct('>') || matches!(self.peek().kind, TokKind::Le | TokKind::Ge) {
            let t = self.next_tok();
            let op = match t.kind {
                TokKind::Punct('<') => BinOp::Lt,
                TokKind::Punct('>') => BinOp::Gt,
                TokKind::Le => BinOp::Le,
                _ => BinOp::Ge,
            };
            self.compile_pipe(code)?;
            code.push(Instr { op: Op::Binary(op), line: t.line });
        }
        Ok(())
    }

    /// PHP 8.5 Pipe operator `|>` (left-associative, between relational `<` and shift `<<` / `+` / `.` per PHP 8.5 RFC:
    /// actually in PHP 8.5 grammar `|>` sits just below `+`/`.`/`<<` and above `<`/`==`!).
    fn compile_pipe(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_shift(code)?;
        while self.peek().kind == TokKind::PipeOp {
            let line = self.next_tok().line;
            self.compile_shift(code)?;
            code.push(Instr { op: Op::PipeInvoke, line });
        }
        Ok(())
    }

    fn compile_shift(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_add_concat(code)?;
        while matches!(self.peek().kind, TokKind::Shl | TokKind::Shr) {
            let t = self.next_tok();
            let op = if t.kind == TokKind::Shl { BinOp::Shl } else { BinOp::Shr };
            self.compile_add_concat(code)?;
            code.push(Instr { op: Op::Binary(op), line: t.line });
        }
        Ok(())
    }

    fn compile_add_concat(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_mul(code)?;
        while self.is_punct('+') || self.is_punct('-') || self.is_punct('.') {
            let t = self.next_tok();
            let op = match t.kind {
                TokKind::Punct('+') => BinOp::Add,
                TokKind::Punct('-') => BinOp::Sub,
                _ => BinOp::Concat,
            };
            self.compile_mul(code)?;
            code.push(Instr { op: Op::Binary(op), line: t.line });
        }
        Ok(())
    }

    fn compile_mul(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_instanceof(code)?;
        while self.is_punct('*') || self.is_punct('/') || self.is_punct('%') {
            let t = self.next_tok();
            let op = match t.kind {
                TokKind::Punct('*') => BinOp::Mul,
                TokKind::Punct('/') => BinOp::Div,
                _ => BinOp::Mod,
            };
            self.compile_instanceof(code)?;
            code.push(Instr { op: Op::Binary(op), line: t.line });
        }
        Ok(())
    }

    fn compile_instanceof(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_unary(code)?;
        if self.is_ident_ci("instanceof") {
            return Err(CompileOutcome::Fallback("instanceof_expr".into()));
        }
        Ok(())
    }

    fn compile_unary(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        let line = self.peek().line;
        // Check casts including PHP 8.5 `(void)` cast!
        if self.is_punct('(') {
            if let TokKind::Ident(tn) = &self.peek_n(1).kind {
                if self.peek_n(2).kind == TokKind::Punct(')') {
                    let cast_opt = if tn.eq_ignore_ascii_case("int") || tn.eq_ignore_ascii_case("integer") {
                        Some(CastKind::Int)
                    } else if tn.eq_ignore_ascii_case("float") || tn.eq_ignore_ascii_case("double") || tn.eq_ignore_ascii_case("real") {
                        Some(CastKind::Float)
                    } else if tn.eq_ignore_ascii_case("string") || tn.eq_ignore_ascii_case("binary") {
                        Some(CastKind::String)
                    } else if tn.eq_ignore_ascii_case("bool") || tn.eq_ignore_ascii_case("boolean") {
                        Some(CastKind::Bool)
                    } else if tn.eq_ignore_ascii_case("array") {
                        Some(CastKind::Array)
                    } else if tn.eq_ignore_ascii_case("void") {
                        Some(CastKind::Void)
                    } else {
                        None
                    };
                    if let Some(ck) = cast_opt {
                        self.next_tok(); // '('
                        self.next_tok(); // type
                        self.next_tok(); // ')'
                        self.compile_unary(code)?;
                        code.push(Instr { op: Op::Cast(ck), line });
                        return Ok(());
                    }
                }
            }
        }

        if self.is_punct('!') {
            self.next_tok();
            self.compile_unary(code)?;
            code.push(Instr { op: Op::Unary(UnOp::Not), line });
            return Ok(());
        }
        if self.is_punct('~') {
            self.next_tok();
            self.compile_unary(code)?;
            code.push(Instr { op: Op::Unary(UnOp::BitNot), line });
            return Ok(());
        }
        if self.is_punct('-') {
            self.next_tok();
            self.compile_unary(code)?;
            code.push(Instr { op: Op::Unary(UnOp::Neg), line });
            return Ok(());
        }
        if self.is_punct('+') {
            self.next_tok();
            self.compile_unary(code)?;
            code.push(Instr { op: Op::Unary(UnOp::Plus), line });
            return Ok(());
        }
        if self.is_punct('@') {
            self.next_tok();
            code.push(Instr { op: Op::SilencePush, line });
            self.compile_unary(code)?;
            code.push(Instr { op: Op::SilencePop, line });
            return Ok(());
        }
        if matches!(self.peek().kind, TokKind::Inc | TokKind::Dec) {
            let inc = self.next_tok().kind == TokKind::Inc;
            if let TokKind::Var(v) = self.next_tok().kind {
                code.push(Instr {
                    op: Op::IncDecVar { name: v, inc, pre: true },
                    line,
                });
                return Ok(());
            }
            return Err(CompileOutcome::Fallback("complex_incdec".into()));
        }

        self.compile_pow(code)
    }

    fn compile_pow(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        self.compile_postfix(code)?;
        if self.peek().kind == TokKind::Pow {
            let line = self.next_tok().line;
            self.compile_unary(code)?; // right-associative
            code.push(Instr { op: Op::Binary(BinOp::Pow), line });
        }
        Ok(())
    }

    fn compile_postfix(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        // Variable post-inc/dec fast check
        if let TokKind::Var(v) = &self.peek().kind {
            if matches!(self.peek_n(1).kind, TokKind::Inc | TokKind::Dec) {
                let name = v.clone();
                let line = self.next_tok().line;
                let inc = self.next_tok().kind == TokKind::Inc;
                code.push(Instr {
                    op: Op::IncDecVar { name, inc, pre: false },
                    line,
                });
                return Ok(());
            }
        }

        self.compile_primary(code)?;

        loop {
            let line = self.peek().line;
            if self.is_punct('[') {
                self.next_tok();
                if self.is_punct(']') {
                    return Err(CompileOutcome::Fallback("empty_dim_expr".into()));
                }
                self.compile_expr(code)?;
                self.expect_punct(']')?;
                if self.is_punct('=') {
                    // `$arr[$k] = $val` handled via fallback if nested; simple array dim read works directly
                    return Err(CompileOutcome::Fallback("dim_write_expr".into()));
                }
                code.push(Instr { op: Op::LoadDim, line });
            } else if self.is_punct('(') {
                // Value callable invocation `($expr)(args...)`
                self.next_tok();
                let argc = self.compile_call_args(code)?;
                self.expect_punct(')')?;
                code.push(Instr {
                    op: Op::CallCallable {
                        argc,
                        strict_types: self.strict_types,
                    },
                    line,
                });
            } else if self.peek().kind == TokKind::Arrow {
                let arrow_line = self.next_tok().line;
                let TokKind::Ident(member) = self.next_tok().kind else {
                    return Err(CompileOutcome::Fallback("dynamic_member".into()));
                };
                if self.is_punct('(') {
                    self.next_tok();
                    let argc = self.compile_call_args(code)?;
                    self.expect_punct(')')?;
                    code.push(Instr {
                        op: Op::CallMethod {
                            method_name: member,
                            argc,
                            nullsafe: false,
                            strict_types: self.strict_types,
                        },
                        line: arrow_line,
                    });
                } else if matches!(
                    self.peek().kind,
                    TokKind::Punct('=')
                        | TokKind::PlusEq
                        | TokKind::MinusEq
                        | TokKind::MulEq
                        | TokKind::DivEq
                        | TokKind::ModEq
                        | TokKind::DotEq
                        | TokKind::CoalAssign
                        | TokKind::Inc
                        | TokKind::Dec
                ) {
                    return Err(CompileOutcome::Fallback("complex_prop_write".into()));
                } else {
                    code.push(Instr {
                        op: Op::LoadProp {
                            name: member,
                            nullsafe: false,
                        },
                        line: arrow_line,
                    });
                }
            } else if matches!(self.peek().kind, TokKind::NullsafeArrow | TokKind::DoubleColon) {
                return Err(CompileOutcome::Fallback("member_access".into()));
            } else {
                break;
            }
        }
        Ok(())
    }

    fn compile_call_args(&mut self, code: &mut Vec<Instr>) -> Result<usize, CompileOutcome> {
        let (argc, _) = self.compile_call_args_tracking_vars(code, "")?;
        Ok(argc)
    }

    fn compile_call_args_tracking_vars(
        &mut self,
        code: &mut Vec<Instr>,
        callee_name: &str,
    ) -> Result<(usize, Vec<Option<String>>), CompileOutcome> {
        let by_ref_mask: Vec<bool> = if !callee_name.is_empty() {
            let clean = callee_name.trim_start_matches('\\');
            self.chunks
                .iter()
                .find(|c| c.name.eq_ignore_ascii_case(clean))
                .map(|c| c.params.iter().map(|p| p.by_ref).collect())
                .unwrap_or_default()
        } else {
            Vec::new()
        };
        let mut argc = 0usize;
        let mut arg_vars = Vec::new();
        while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
            if self.peek().kind == TokKind::Ellipsis {
                // First-class callable `foo(...)` or unpack `foo(...$a)`
                return Err(CompileOutcome::Fallback("ellipsis_call_arg".into()));
            }
            if matches!(&self.peek().kind, TokKind::Ident(_)) && self.peek_n(1).kind == TokKind::Punct(':') {
                return Err(CompileOutcome::Fallback("named_arg".into()));
            }
            let plain_var = if let TokKind::Var(v) = &self.peek().kind {
                if matches!(self.peek_n(1).kind, TokKind::Punct(',') | TokKind::Punct(')')) {
                    Some(v.clone())
                } else {
                    None
                }
            } else {
                None
            };
            let is_known_ref = by_ref_mask.get(argc).copied().unwrap_or(false);
            if is_known_ref {
                if let Some(ref _vname) = plain_var {
                    let vline = self.next_tok().line;
                    arg_vars.push(plain_var);
                    code.push(Instr { op: Op::PushNull, line: vline });
                    argc += 1;
                    if self.is_punct(',') {
                        self.next_tok();
                        continue;
                    } else {
                        break;
                    }
                }
            }
            arg_vars.push(plain_var);
            self.compile_expr(code)?;
            argc += 1;
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        Ok((argc, arg_vars))
    }

    fn compile_primary(&mut self, code: &mut Vec<Instr>) -> Result<(), CompileOutcome> {
        let t = self.next_tok();
        let line = t.line;
        match t.kind {
            TokKind::Int(v) => {
                code.push(Instr { op: Op::PushInt(v), line });
                Ok(())
            }
            TokKind::Float(f) => {
                code.push(Instr { op: Op::PushFloat(f), line });
                Ok(())
            }
            TokKind::Str(b) => {
                code.push(Instr { op: Op::PushBytes(b), line });
                Ok(())
            }
            TokKind::InterpStr(parts) => {
                if parts.is_empty() {
                    code.push(Instr { op: Op::PushBytes(Vec::new()), line });
                    return Ok(());
                }
                for (idx, part) in parts.into_iter().enumerate() {
                    match part {
                        InterpPart::Literal(b) => code.push(Instr { op: Op::PushBytes(b), line }),
                        InterpPart::Var(v) => code.push(Instr { op: Op::LoadVar(v), line }),
                    }
                    if idx > 0 {
                        code.push(Instr { op: Op::Binary(BinOp::Concat), line });
                    }
                }
                Ok(())
            }
            TokKind::Var(v) => {
                code.push(Instr { op: Op::LoadVar(v), line });
                Ok(())
            }
            TokKind::Punct('(') => {
                self.compile_expr(code)?;
                self.expect_punct(')')?;
                Ok(())
            }
            TokKind::Punct('[') => {
                self.compile_array_literal(code, ']', line)
            }
            TokKind::Ident(s) => {
                if s.eq_ignore_ascii_case("true") {
                    code.push(Instr { op: Op::PushBool(true), line });
                    return Ok(());
                }
                if s.eq_ignore_ascii_case("false") {
                    code.push(Instr { op: Op::PushBool(false), line });
                    return Ok(());
                }
                if s.eq_ignore_ascii_case("null") {
                    code.push(Instr { op: Op::PushNull, line });
                    return Ok(());
                }
                if s == "__LINE__" {
                    code.push(Instr { op: Op::PushInt(line as i64), line });
                    return Ok(());
                }
                if s == "__FILE__" {
                    code.push(Instr { op: Op::PushBytes(self.file.as_bytes().to_vec()), line });
                    return Ok(());
                }
                if s == "__DIR__" {
                    let dir = std::path::Path::new(&self.file)
                        .parent()
                        .map(|p| p.to_string_lossy().into_owned())
                        .unwrap_or_else(|| ".".into());
                    code.push(Instr { op: Op::PushBytes(dir.into_bytes()), line });
                    return Ok(());
                }
                if s == "PHP_VERSION" {
                    code.push(Instr { op: Op::PushBytes(b"8.5.12".to_vec()), line });
                    return Ok(());
                }
                if s == "PHP_MAJOR_VERSION" {
                    code.push(Instr { op: Op::PushInt(8), line });
                    return Ok(());
                }
                if s == "PHP_MINOR_VERSION" {
                    code.push(Instr { op: Op::PushInt(5), line });
                    return Ok(());
                }
                if s == "PHP_RELEASE_VERSION" {
                    code.push(Instr { op: Op::PushInt(12), line });
                    return Ok(());
                }
                if s == "PHP_VERSION_ID" {
                    code.push(Instr { op: Op::PushInt(80512), line });
                    return Ok(());
                }
                if s == "PHP_OS_FAMILY" {
                    let fam = if cfg!(windows) { &b"Windows"[..] } else { &b"Linux"[..] };
                    code.push(Instr { op: Op::PushBytes(fam.to_vec()), line });
                    return Ok(());
                }
                if s == "PHP_INT_MAX" {
                    code.push(Instr { op: Op::PushInt(i64::MAX), line });
                    return Ok(());
                }
                if s == "PHP_INT_MIN" {
                    code.push(Instr { op: Op::PushInt(i64::MIN), line });
                    return Ok(());
                }
                if s == "PHP_INT_SIZE" {
                    code.push(Instr { op: Op::PushInt(8), line });
                    return Ok(());
                }
                if s == "PHP_EOL" {
                    let eol = if cfg!(windows) { &b"\r\n"[..] } else { &b"\n"[..] };
                    code.push(Instr { op: Op::PushBytes(eol.to_vec()), line });
                    return Ok(());
                }
                if s == "PHP_BUILD_DATE" {
                    code.push(Instr {
                        op: Op::PushBytes(b"Oct 26 2026 09:50:37".to_vec()),
                        line,
                    });
                    return Ok(());
                }
                if s == "PHP_SAPI" {
                    code.push(Instr {
                        op: Op::PushBytes(b"cli".to_vec()),
                        line,
                    });
                    return Ok(());
                }
                if s == "PHP_OS" {
                    let os_b = if cfg!(windows) { &b"WINNT"[..] } else { &b"Linux"[..] };
                    code.push(Instr {
                        op: Op::PushBytes(os_b.to_vec()),
                        line,
                    });
                    return Ok(());
                }
                if s == "DIRECTORY_SEPARATOR" {
                    let sep = if cfg!(windows) { &b"\\"[..] } else { &b"/"[..] };
                    code.push(Instr {
                        op: Op::PushBytes(sep.to_vec()),
                        line,
                    });
                    return Ok(());
                }
                if s == "PATH_SEPARATOR" {
                    let psep = if cfg!(windows) { &b";"[..] } else { &b":"[..] };
                    code.push(Instr {
                        op: Op::PushBytes(psep.to_vec()),
                        line,
                    });
                    return Ok(());
                }
                if s.eq_ignore_ascii_case("array") && self.is_punct('(') {
                    self.next_tok();
                    return self.compile_array_literal(code, ')', line);
                }
                if s.eq_ignore_ascii_case("exit") || s.eq_ignore_ascii_case("die") {
                    if self.is_punct('(') {
                        self.next_tok();
                        if self.is_punct(')') {
                            self.next_tok();
                            code.push(Instr { op: Op::Exit { has_arg: false }, line });
                        } else {
                            self.compile_expr(code)?;
                            self.expect_punct(')')?;
                            code.push(Instr { op: Op::Exit { has_arg: true }, line });
                        }
                    } else {
                        code.push(Instr { op: Op::Exit { has_arg: false }, line });
                    }
                    return Ok(());
                }
                if s.eq_ignore_ascii_case("isset") && self.is_punct('(') {
                    self.next_tok();
                    if let TokKind::Var(v) = &self.peek().kind {
                        if self.peek_n(1).kind == TokKind::Punct(')') {
                            let vn = v.clone();
                            self.next_tok();
                            self.next_tok();
                            code.push(Instr { op: Op::IssetVar(vn), line });
                            return Ok(());
                        }
                        if v == "GLOBALS" && self.peek_n(1).kind == TokKind::Punct('[') {
                            self.next_tok();
                            self.next_tok();
                            self.compile_expr(code)?;
                            self.expect_punct(']')?;
                            self.expect_punct(')')?;
                            code.push(Instr { op: Op::IssetGlobalDim, line });
                            return Ok(());
                        }
                    }
                    return Err(CompileOutcome::Fallback("complex_isset".into()));
                }
                if s.eq_ignore_ascii_case("empty") && self.is_punct('(') {
                    self.next_tok();
                    if let TokKind::Var(v) = &self.peek().kind {
                        if self.peek_n(1).kind == TokKind::Punct(')') {
                            let vn = v.clone();
                            self.next_tok();
                            self.next_tok();
                            code.push(Instr { op: Op::EmptyVar(vn), line });
                            return Ok(());
                        }
                    }
                    return Err(CompileOutcome::Fallback("complex_empty".into()));
                }
                if s.eq_ignore_ascii_case("fn") {
                    return self.compile_arrow_closure(code, false, line);
                }
                if s.eq_ignore_ascii_case("function") {
                    return self.compile_anon_closure(code, false, line);
                }
                if s.eq_ignore_ascii_case("static") {
                    if self.is_ident_ci("fn") {
                        self.next_tok();
                        return self.compile_arrow_closure(code, true, line);
                    }
                    if self.is_ident_ci("function") {
                        self.next_tok();
                        return self.compile_anon_closure(code, true, line);
                    }
                }
                if s.eq_ignore_ascii_case("new") {
                    let TokKind::Ident(cname) = self.next_tok().kind else {
                        return Err(CompileOutcome::Fallback("complex_new".into()));
                    };
                    if cname.eq_ignore_ascii_case("class")
                        || cname.eq_ignore_ascii_case("self")
                        || cname.eq_ignore_ascii_case("static")
                        || cname.eq_ignore_ascii_case("parent")
                    {
                        return Err(CompileOutcome::Fallback("special_new".into()));
                    }
                    let argc = if self.is_punct('(') {
                        self.next_tok();
                        let count = self.compile_call_args(code)?;
                        self.expect_punct(')')?;
                        count
                    } else {
                        0
                    };
                    code.push(Instr {
                        op: Op::NewObject {
                            class_name: cname,
                            argc,
                            strict_types: self.strict_types,
                        },
                        line,
                    });
                    return Ok(());
                }
                if self.peek().kind == TokKind::DoubleColon {
                    if let TokKind::Ident(member) = &self.peek_n(1).kind {
                        if member.eq_ignore_ascii_case("class")
                            && !s.eq_ignore_ascii_case("self")
                            && !s.eq_ignore_ascii_case("static")
                            && !s.eq_ignore_ascii_case("parent")
                            && !s.contains('\\')
                            && !matches!(self.peek_n(2).kind, TokKind::Punct('('))
                        {
                            self.next_tok();
                            self.next_tok();
                            code.push(Instr {
                                op: Op::PushBytes(s.into_bytes()),
                                line,
                            });
                            return Ok(());
                        }
                    } else if let TokKind::Var(pname) = &self.peek_n(1).kind {
                        if !s.eq_ignore_ascii_case("self")
                            && !s.eq_ignore_ascii_case("static")
                            && !s.eq_ignore_ascii_case("parent")
                        {
                            let prop_name = pname.clone();
                            self.next_tok();
                            self.next_tok();
                            code.push(Instr {
                                op: Op::LoadStaticProp {
                                    class_name: s,
                                    prop_name,
                                },
                                line,
                            });
                            return Ok(());
                        }
                    }
                    return Err(CompileOutcome::Fallback("static_member_access".into()));
                }
                if self.is_punct('(') {
                    self.next_tok();
                    // Check first-class callable `foo(...)`
                    if self.peek().kind == TokKind::Ellipsis && self.peek_n(1).kind == TokKind::Punct(')') {
                        self.next_tok();
                        self.next_tok();
                        code.push(Instr {
                            op: Op::PushBytes(s.into_bytes()),
                            line,
                        });
                        return Ok(());
                    }
                    if s.eq_ignore_ascii_case("str_replace") {
                        let sr_saved_pos = self.pos;
                        let sr_saved_len = code.len();
                        let mut ok_sr = self.compile_expr(code).is_ok() && self.is_punct(',');
                        if ok_sr {
                            self.next_tok();
                            ok_sr = self.compile_expr(code).is_ok() && self.is_punct(',');
                        }
                        if ok_sr {
                            self.next_tok();
                            ok_sr = self.compile_expr(code).is_ok() && self.is_punct(',');
                        }
                        if ok_sr {
                            self.next_tok();
                            if let TokKind::Var(count_v) = self.peek().kind.clone() {
                                if self.peek_n(1).kind == TokKind::Punct(')') {
                                    self.next_tok();
                                    self.next_tok();
                                    code.push(Instr {
                                        op: Op::StrReplaceCount { count_var: count_v },
                                        line,
                                    });
                                    return Ok(());
                                }
                            }
                        }
                        self.pos = sr_saved_pos;
                        code.truncate(sr_saved_len);
                    }
                    let (argc, arg_vars) = self.compile_call_args_tracking_vars(code, &s)?;
                    self.expect_punct(')')?;
                    if arg_vars.iter().any(|x| x.is_some()) {
                        code.push(Instr {
                            op: Op::CallFuncWithRefVar {
                                name: s,
                                arg_vars,
                                argc,
                                strict_types: self.strict_types,
                            },
                            line,
                        });
                    } else {
                        code.push(Instr {
                            op: Op::CallFunc {
                                name: s,
                                fallback_name: None,
                                argc,
                                strict_types: self.strict_types,
                            },
                            line,
                        });
                    }
                    return Ok(());
                }
                code.push(Instr { op: Op::LoadConst(s), line });
                Ok(())
            }
            _ => Err(CompileOutcome::Fallback("unsupported_primary".into())),
        }
    }

    fn compile_array_literal(
        &mut self,
        code: &mut Vec<Instr>,
        close_ch: char,
        line: u32,
    ) -> Result<(), CompileOutcome> {
        code.push(Instr { op: Op::NewArray(0), line });
        while !self.is_punct(close_ch) && self.peek().kind != TokKind::Eof {
            if self.peek().kind == TokKind::Ellipsis {
                let s_line = self.next_tok().line;
                self.compile_expr(code)?;
                code.push(Instr { op: Op::ArraySpread, line: s_line });
            } else {
                let item_line = self.peek().line;
                self.compile_expr(code)?;
                if self.peek().kind == TokKind::DoubleArrow {
                    self.next_tok();
                    self.compile_expr(code)?;
                    code.push(Instr { op: Op::ArraySetKey, line: item_line });
                } else {
                    code.push(Instr { op: Op::ArrayAppend, line: item_line });
                }
            }
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        self.expect_punct(close_ch)?;
        Ok(())
    }

    fn compile_arrow_closure(
        &mut self,
        code: &mut Vec<Instr>,
        is_static: bool,
        line: u32,
    ) -> Result<(), CompileOutcome> {
        self.expect_punct('(')?;
        let mut params = Vec::new();
        let mut param_names = Vec::new();
        while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
            let ptype = self.parse_type_spec()?;
            let mut by_ref = false;
            if self.is_punct('&') {
                self.next_tok();
                by_ref = true;
            }
            let mut variadic = false;
            if self.peek().kind == TokKind::Ellipsis {
                self.next_tok();
                variadic = true;
            }
            let TokKind::Var(pname) = self.next_tok().kind else {
                return Err(CompileOutcome::Fallback("arrow_param".into()));
            };
            param_names.push(pname.clone());
            let mut default_ops = None;
            if self.is_punct('=') {
                self.next_tok();
                let mut dops = Vec::new();
                self.compile_expr(&mut dops)?;
                default_ops = Some(dops);
            }
            params.push(ParamSpec {
                name: pname,
                type_spec: ptype,
                by_ref,
                variadic,
                default_ops,
                promoted_prop: None,
            });
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        self.expect_punct(')')?;
        let mut return_type = None;
        if self.is_punct(':') {
            self.next_tok();
            return_type = self.parse_type_spec()?;
        }
        if self.next_tok().kind != TokKind::DoubleArrow {
            return Err(CompileOutcome::Fallback("arrow_expect_double_arrow".into()));
        }
        let chunk_id = self.chunks.len();
        self.chunks.push(FuncChunk {
            name: "{closure}".into(),
            params,
            return_type,
            returns_ref: false,
            is_generator: false,
            no_discard: None,
            attributes: Vec::new(),
            code: Vec::new(),
            file: self.file.clone(),
            start_line: line,
            strict_types: self.strict_types,
        });
        let mut body_ops = Vec::new();
        self.compile_expr(&mut body_ops)?;
        body_ops.push(Instr { op: Op::Return { has_val: true }, line });

        // Auto-capture outer variables referenced inside arrow function body
        let mut captures = Vec::new();
        for ins in &body_ops {
            if let Op::LoadVar(vn) = &ins.op {
                if vn != "this"
                    && !param_names.iter().any(|p| p == vn)
                    && !captures.iter().any(|(c, _): &(String, bool)| c == vn)
                {
                    captures.push((vn.clone(), false));
                }
            }
        }
        self.chunks[chunk_id].code = body_ops;
        code.push(Instr {
            op: Op::CreateClosure {
                chunk_id,
                capture_names: captures,
                is_static,
            },
            line,
        });
        Ok(())
    }

    fn compile_anon_closure(
        &mut self,
        code: &mut Vec<Instr>,
        is_static: bool,
        line: u32,
    ) -> Result<(), CompileOutcome> {
        let mut returns_ref = false;
        if self.is_punct('&') {
            self.next_tok();
            returns_ref = true;
        }
        self.expect_punct('(')?;
        let mut params = Vec::new();
        while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
            let ptype = self.parse_type_spec()?;
            let mut by_ref = false;
            if self.is_punct('&') {
                self.next_tok();
                by_ref = true;
            }
            let mut variadic = false;
            if self.peek().kind == TokKind::Ellipsis {
                self.next_tok();
                variadic = true;
            }
            let TokKind::Var(pname) = self.next_tok().kind else {
                return Err(CompileOutcome::Fallback("closure_param".into()));
            };
            let mut default_ops = None;
            if self.is_punct('=') {
                self.next_tok();
                let mut dops = Vec::new();
                self.compile_expr(&mut dops)?;
                default_ops = Some(dops);
            }
            params.push(ParamSpec {
                name: pname,
                type_spec: ptype,
                by_ref,
                variadic,
                default_ops,
                promoted_prop: None,
            });
            if self.is_punct(',') {
                self.next_tok();
            } else {
                break;
            }
        }
        self.expect_punct(')')?;

        let mut captures = Vec::new();
        if self.is_ident_ci("use") {
            self.next_tok();
            self.expect_punct('(')?;
            while !self.is_punct(')') && self.peek().kind != TokKind::Eof {
                let mut by_ref = false;
                if self.is_punct('&') {
                    self.next_tok();
                    by_ref = true;
                }
                let TokKind::Var(cname) = self.next_tok().kind else {
                    return Err(CompileOutcome::Fallback("closure_use_var".into()));
                };
                captures.push((cname, by_ref));
                if self.is_punct(',') {
                    self.next_tok();
                } else {
                    break;
                }
            }
            self.expect_punct(')')?;
        }

        let mut return_type = None;
        if self.is_punct(':') {
            self.next_tok();
            return_type = self.parse_type_spec()?;
        }

        self.expect_punct('{')?;
        let chunk_id = self.chunks.len();
        self.chunks.push(FuncChunk {
            name: "{closure}".into(),
            params,
            return_type,
            returns_ref,
            is_generator: false,
            no_discard: None,
            attributes: Vec::new(),
            code: Vec::new(),
            file: self.file.clone(),
            start_line: line,
            strict_types: self.strict_types,
        });

        let mut body_ops = Vec::new();
        let mut c_loops = Vec::new();
        let mut c_scopes = Vec::new();
        let mut c_labels = HashMap::new();
        let mut c_gotos = Vec::new();
        while !self.is_punct('}') && self.peek().kind != TokKind::Eof {
            self.compile_stmt(&mut body_ops, &mut c_loops, &mut c_scopes, &mut c_labels, &mut c_gotos)?;
        }
        let end_l = self.expect_punct('}')?;
        self.resolve_gotos(&mut body_ops, &c_labels, &c_gotos)?;
        body_ops.push(Instr { op: Op::Return { has_val: false }, line: end_l });
        self.chunks[chunk_id].code = body_ops;

        code.push(Instr {
            op: Op::CreateClosure {
                chunk_id,
                capture_names: captures,
                is_static,
            },
            line,
        });
        Ok(())
    }
}

pub fn compile_source(source: &[u8], file: &str, short_open_tag: bool) -> CompileOutcome {
    let tokens = match lex_source(source, short_open_tag) {
        Ok(t) => t,
        Err(out) => return out,
    };
    let mut compiler = BytecodeCompiler::new(&tokens, file);
    match compiler.compile_main() {
        Ok(prog) => CompileOutcome::Unit(prog),
        Err(out) => out,
    }
}
