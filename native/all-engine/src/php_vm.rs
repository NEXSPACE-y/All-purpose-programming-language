//! Pure-Rust PHP 8.5 Fast-Path Lexer, Parser & AST VM (`all_engine::php_vm`)
//!
//! Zero external crates and zero delegation to external `php.exe`.
//! Unsupported or complex language features conservatively return `PhpVmOutcome::Unsupported`
//! so the caller can fall back cleanly to the full ALL PHP adapter.

use std::collections::{HashMap, HashSet};
use std::path::Path;
use std::rc::Rc;

#[derive(Debug, Clone)]
pub enum PhpVmOutcome {
    Executed { output: Vec<u8>, exit_code: i32 },
    Unsupported(String),
}

// ============================================================================
// Runtime Values & Associative Array Model
// ============================================================================

#[derive(Debug, Clone, PartialEq, Eq)]
enum ArrayKey {
    Int(i64),
    Str(Vec<u8>),
}

#[derive(Debug, Clone)]
struct PhpArray {
    entries: Vec<(ArrayKey, PhpVal)>,
    next_index: i64,
    is_packed: bool,
}

impl PhpArray {
    fn new() -> Self {
        Self {
            entries: Vec::new(),
            next_index: 0,
            is_packed: true,
        }
    }

    fn with_capacity(cap: usize) -> Self {
        Self {
            entries: Vec::with_capacity(cap),
            next_index: 0,
            is_packed: true,
        }
    }

    fn get(&self, key: &ArrayKey) -> Option<&PhpVal> {
        if self.is_packed {
            if let ArrayKey::Int(idx) = key {
                if *idx >= 0 && (*idx as usize) < self.entries.len() {
                    return Some(&self.entries[*idx as usize].1);
                }
            }
            return None;
        }
        self.entries.iter().find(|(k, _)| k == key).map(|(_, v)| v)
    }

    fn get_mut(&mut self, key: &ArrayKey) -> Option<&mut PhpVal> {
        if self.is_packed {
            if let ArrayKey::Int(idx) = key {
                if *idx >= 0 && (*idx as usize) < self.entries.len() {
                    return Some(&mut self.entries[*idx as usize].1);
                }
            }
            return None;
        }
        self.entries.iter_mut().find(|(k, _)| k == key).map(|(_, v)| v)
    }

    fn set(&mut self, key: ArrayKey, val: PhpVal) {
        if self.is_packed {
            if let ArrayKey::Int(idx) = key {
                if idx >= 0 {
                    let u = idx as usize;
                    if u < self.entries.len() {
                        self.entries[u].1 = val;
                        return;
                    }
                    if u == self.entries.len() {
                        if idx >= self.next_index {
                            self.next_index = idx.saturating_add(1);
                        }
                        self.entries.push((key, val));
                        return;
                    }
                }
            }
            self.is_packed = false;
        }
        if let ArrayKey::Int(idx) = key {
            if idx >= self.next_index {
                self.next_index = idx.saturating_add(1);
            }
        }
        if let Some((_, slot)) = self.entries.iter_mut().find(|(k, _)| *k == key) {
            *slot = val;
        } else {
            self.entries.push((key, val));
        }
    }

    fn append(&mut self, val: PhpVal) {
        let idx = self.next_index;
        if self.is_packed && idx != self.entries.len() as i64 {
            self.is_packed = false;
        }
        self.next_index = idx.saturating_add(1);
        self.entries.push((ArrayKey::Int(idx), val));
    }

    fn remove(&mut self, key: &ArrayKey) {
        self.is_packed = false;
        if let Some(pos) = self.entries.iter().position(|(k, _)| k == key) {
            self.entries.remove(pos);
        }
    }
}

#[derive(Debug, Clone)]
enum PhpVal {
    Null,
    Bool(bool),
    Int(i64),
    Float(f64),
    Str(Vec<u8>),
    Array(Rc<PhpArray>),
}

impl PhpVal {
    fn is_truthy(&self) -> bool {
        match self {
            PhpVal::Null => false,
            PhpVal::Bool(b) => *b,
            PhpVal::Int(i) => *i != 0,
            PhpVal::Float(f) => *f != 0.0,
            PhpVal::Str(s) => !s.is_empty() && s.as_slice() != b"0",
            PhpVal::Array(a) => !a.entries.is_empty(),
        }
    }

    fn append_bytes_to(&self, out: &mut Vec<u8>) -> Result<(), RuntimeSignal> {
        match self {
            PhpVal::Null => Ok(()),
            PhpVal::Bool(b) => {
                if *b {
                    out.push(b'1');
                }
                Ok(())
            }
            PhpVal::Int(i) => {
                use std::io::Write;
                let _ = write!(out, "{}", i);
                Ok(())
            }
            PhpVal::Float(f) => {
                out.extend_from_slice(format_php_float(*f).as_bytes());
                Ok(())
            }
            PhpVal::Str(s) => {
                out.extend_from_slice(s);
                Ok(())
            }
            PhpVal::Array(_) => Err(RuntimeSignal::Unsupported("array to string conversion".into())),
        }
    }

    fn to_bytes(&self) -> Result<Vec<u8>, RuntimeSignal> {
        match self {
            PhpVal::Null => Ok(Vec::new()),
            PhpVal::Bool(b) => Ok(if *b { b"1".to_vec() } else { Vec::new() }),
            PhpVal::Int(i) => Ok(i.to_string().into_bytes()),
            PhpVal::Float(f) => Ok(format_php_float(*f).into_bytes()),
            PhpVal::Str(s) => Ok(s.clone()),
            PhpVal::Array(_) => Err(RuntimeSignal::Unsupported("array to string conversion".into())),
        }
    }

    fn to_int(&self) -> Result<i64, RuntimeSignal> {
        match self {
            PhpVal::Null => Ok(0),
            PhpVal::Bool(b) => Ok(if *b { 1 } else { 0 }),
            PhpVal::Int(i) => Ok(*i),
            PhpVal::Float(f) => {
                if !f.is_finite() || *f < (i64::MIN as f64) || *f >= 9223372036854775808.0 {
                    Err(RuntimeSignal::Unsupported("float-to-int overflow".into()))
                } else {
                    Ok(*f as i64)
                }
            }
            PhpVal::Str(s) => {
                let text = String::from_utf8_lossy(s);
                let trimmed = text.trim();
                if let Ok(i) = trimmed.parse::<i64>() {
                    Ok(i)
                } else if let Ok(f) = trimmed.parse::<f64>() {
                    Ok(f as i64)
                } else {
                    Err(RuntimeSignal::Unsupported("non-strict numeric string conversion".into()))
                }
            }
            PhpVal::Array(a) => Ok(if a.entries.is_empty() { 0 } else { 1 }),
        }
    }

    fn to_number(&self) -> Result<NumVal, RuntimeSignal> {
        match self {
            PhpVal::Int(i) => Ok(NumVal::Int(*i)),
            PhpVal::Float(f) => Ok(NumVal::Float(*f)),
            PhpVal::Bool(b) => Ok(NumVal::Int(if *b { 1 } else { 0 })),
            PhpVal::Null => Ok(NumVal::Int(0)),
            PhpVal::Str(s) => parse_numeric_bytes(s).ok_or_else(|| {
                RuntimeSignal::Unsupported("non-numeric string arithmetic".into())
            }),
            PhpVal::Array(_) => Err(RuntimeSignal::Unsupported("array arithmetic".into())),
        }
    }

    fn type_name(&self) -> &'static str {
        match self {
            PhpVal::Null => "null",
            PhpVal::Bool(_) => "bool",
            PhpVal::Int(_) => "int",
            PhpVal::Float(_) => "float",
            PhpVal::Str(_) => "string",
            PhpVal::Array(_) => "array",
        }
    }

    fn gettype_name(&self) -> &'static str {
        match self {
            PhpVal::Null => "NULL",
            PhpVal::Bool(_) => "boolean",
            PhpVal::Int(_) => "integer",
            PhpVal::Float(_) => "double",
            PhpVal::Str(_) => "string",
            PhpVal::Array(_) => "array",
        }
    }
}

#[derive(Debug, Clone, Copy)]
enum NumVal {
    Int(i64),
    Float(f64),
}

impl NumVal {
    fn as_f64(self) -> f64 {
        match self {
            NumVal::Int(i) => i as f64,
            NumVal::Float(f) => f,
        }
    }
}

fn parse_numeric_bytes(bytes: &[u8]) -> Option<NumVal> {
    let s = std::str::from_utf8(bytes).ok()?.trim();
    if s.is_empty() {
        return None;
    }
    if let Ok(i) = s.parse::<i64>() {
        return Some(NumVal::Int(i));
    }
    if let Ok(f) = s.parse::<f64>() {
        if f.is_finite() {
            return Some(NumVal::Float(f));
        }
    }
    None
}

fn format_php_float(f: f64) -> String {
    if f.is_nan() {
        return "NAN".to_string();
    }
    if f.is_infinite() {
        return if f.is_sign_positive() { "INF" } else { "-INF" }.to_string();
    }
    if f == 0.0 {
        return if f.is_sign_negative() { "-0" } else { "0" }.to_string();
    }
    let abs = f.abs();
    if abs >= 1e14 || (abs > 0.0 && abs < 1e-4) {
        let s = format!("{:.13E}", f);
        s.replace("E", "E+")
            .replace("E+-", "E-")
            .replace("E+0", "E+")
    } else {
        let mut s = format!("{:.14}", f);
        if s.contains('.') {
            while s.ends_with('0') {
                s.pop();
            }
            if s.ends_with('.') {
                s.pop();
            }
        }
        s
    }
}

fn to_array_key(val: &PhpVal) -> Result<ArrayKey, RuntimeSignal> {
    match val {
        PhpVal::Int(i) => Ok(ArrayKey::Int(*i)),
        PhpVal::Bool(b) => Ok(ArrayKey::Int(if *b { 1 } else { 0 })),
        PhpVal::Float(f) => {
            if !f.is_finite() || *f < (i64::MIN as f64) || *f >= 9223372036854775808.0 {
                return Err(RuntimeSignal::Unsupported("float key out of range".into()));
            }
            Ok(ArrayKey::Int(*f as i64))
        }
        PhpVal::Null => Err(RuntimeSignal::Unsupported("null array key deprecation".into())),
        PhpVal::Str(bytes) => {
            if let Ok(s) = std::str::from_utf8(bytes) {
                if s == "0" || (!s.starts_with('0') && !s.starts_with("-0") && !s.starts_with('+')) {
                    if !s.is_empty()
                        && (s.bytes().all(|b| b.is_ascii_digit())
                            || (s.starts_with('-')
                                && s.len() > 1
                                && s[1..].bytes().all(|b| b.is_ascii_digit())))
                    {
                        if let Ok(parsed) = s.parse::<i64>() {
                            return Ok(ArrayKey::Int(parsed));
                        }
                    }
                }
            }
            Ok(ArrayKey::Str(bytes.clone()))
        }
        PhpVal::Array(_) => Err(RuntimeSignal::Unsupported("illegal offset type array".into())),
    }
}

// ============================================================================
// Lexer
// ============================================================================

#[derive(Debug, Clone, PartialEq)]
enum TokKind {
    InlineHtml(Vec<u8>),
    EchoOpen,
    CloseTag,
    Ident(String),
    Var(String),
    Int(i64),
    Float(f64),
    Str(Vec<u8>),
    DoubleStr(String),
    Op(String),
    Punct(char),
    Eof,
}

#[derive(Debug, Clone)]
struct Token {
    kind: TokKind,
    line: usize,
}

fn is_ident_start(b: u8) -> bool {
    b.is_ascii_alphabetic() || b == b'_' || b >= 0x80
}

fn is_ident_cont(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_' || b >= 0x80
}

const UNSUPPORTED_KEYWORDS: &[&str] = &[
    "class",
    "interface",
    "trait",
    "enum",
    "namespace",
    "use",
    "include_once",
    "require",
    "require_once",
    "eval",
    "goto",
    "clone",
    "new",
    "yield",
    "match",
    "fn",
    "throw",
    "try",
    "catch",
    "finally",
    "declare",
    "abstract",
    "final",
    "readonly",
    "public",
    "protected",
    "private",
    "var",
    "extends",
    "implements",
    "instanceof",
];

enum LexOutcome {
    Tokens(Vec<Token>),
    CompileError { message: String, line: usize },
    Unsupported(String),
}

fn tokenize(src: &str, short_open_tag: bool) -> LexOutcome {
    let bytes = src.as_bytes();
    let len = bytes.len();
    let mut pos = 0usize;
    let mut line = 1usize;
    let mut in_php = false;
    let mut tokens = Vec::new();

    while pos < len {
        if !in_php {
            if bytes[pos..].starts_with(b"<?all")
                && (pos + 5 >= len || bytes[pos + 5].is_ascii_whitespace())
            {
                return LexOutcome::Unsupported("polyglot <?all block".into());
            }
            if bytes[pos..].starts_with(b"<?php")
                && (pos + 5 >= len || bytes[pos + 5].is_ascii_whitespace() || bytes[pos + 5] == b'/')
            {
                in_php = true;
                pos += 5;
                continue;
            }
            if bytes[pos..].starts_with(b"<?=") {
                in_php = true;
                tokens.push(Token {
                    kind: TokKind::EchoOpen,
                    line,
                });
                pos += 3;
                continue;
            }
            if bytes[pos..].starts_with(b"<?") {
                if short_open_tag && !bytes[pos..].starts_with(b"<?xml") {
                    in_php = true;
                    pos += 2;
                    continue;
                }
                return LexOutcome::Unsupported("short open tag".into());
            }
            let start = pos;
            while pos < len && !bytes[pos..].starts_with(b"<?") {
                if bytes[pos] == b'\n' {
                    line += 1;
                }
                pos += 1;
            }
            if pos > start {
                let mut html = &bytes[start..pos];
                // PHP strips a single newline immediately after closing tag, handled at close tag
                let _ = &mut html;
                tokens.push(Token {
                    kind: TokKind::InlineHtml(bytes[start..pos].to_vec()),
                    line,
                });
            }
            continue;
        }

        // Skip whitespace
        while pos < len && bytes[pos].is_ascii_whitespace() {
            if bytes[pos] == b'\n' {
                line += 1;
            }
            pos += 1;
        }
        if pos >= len {
            break;
        }

        // Closing PHP tag ?>
        if bytes[pos..].starts_with(b"?>") {
            tokens.push(Token {
                kind: TokKind::CloseTag,
                line,
            });
            pos += 2;
            if pos < len && bytes[pos] == b'\r' {
                pos += 1;
                if pos < len && bytes[pos] == b'\n' {
                    line += 1;
                    pos += 1;
                }
            } else if pos < len && bytes[pos] == b'\n' {
                line += 1;
                pos += 1;
            }
            in_php = false;
            continue;
        }

        // Comments & attributes
        if bytes[pos..].starts_with(b"//") {
            while pos < len && bytes[pos] != b'\n' && !bytes[pos..].starts_with(b"?>") {
                pos += 1;
            }
            continue;
        }
        if bytes[pos] == b'#' {
            if bytes[pos..].starts_with(b"#[") {
                return LexOutcome::Unsupported("attribute syntax #[".into());
            }
            while pos < len && bytes[pos] != b'\n' && !bytes[pos..].starts_with(b"?>") {
                pos += 1;
            }
            continue;
        }
        if bytes[pos..].starts_with(b"/*") {
            pos += 2;
            while pos < len && !bytes[pos..].starts_with(b"*/") {
                if bytes[pos] == b'\n' {
                    line += 1;
                }
                pos += 1;
            }
            if pos + 2 <= len {
                pos += 2;
            } else {
                return LexOutcome::CompileError {
                    message: "Unterminated comment".into(),
                    line,
                };
            }
            continue;
        }

        // Heredoc / Nowdoc bailout
        if bytes[pos..].starts_with(b"<<<") {
            return LexOutcome::Unsupported("heredoc/nowdoc".into());
        }

        // Single-quoted string
        if bytes[pos] == b'\'' {
            let start_line = line;
            pos += 1;
            let mut buf = Vec::new();
            let mut closed = false;
            while pos < len {
                let b = bytes[pos];
                if b == b'\'' {
                    pos += 1;
                    closed = true;
                    break;
                }
                if b == b'\\' && pos + 1 < len {
                    let next = bytes[pos + 1];
                    if next == b'\'' || next == b'\\' {
                        buf.push(next);
                        pos += 2;
                        continue;
                    }
                }
                if b == b'\n' {
                    line += 1;
                }
                buf.push(b);
                pos += 1;
            }
            if !closed {
                return LexOutcome::CompileError {
                    message: "Unterminated single-quoted string".into(),
                    line: start_line,
                };
            }
            tokens.push(Token {
                kind: TokKind::Str(buf),
                line: start_line,
            });
            continue;
        }

        // Double-quoted string
        if bytes[pos] == b'"' {
            let start_line = line;
            pos += 1;
            let mut raw = String::new();
            let mut closed = false;
            while pos < len {
                let b = bytes[pos];
                if b == b'"' {
                    pos += 1;
                    closed = true;
                    break;
                }
                if b == b'\\' && pos + 1 < len {
                    raw.push('\\');
                    let next = bytes[pos + 1];
                    if next == b'\n' {
                        line += 1;
                    }
                    raw.push(next as char);
                    pos += 2;
                    continue;
                }
                if b == b'\n' {
                    line += 1;
                }
                let ch = src[pos..].chars().next().unwrap_or(b as char);
                raw.push(ch);
                pos += ch.len_utf8();
            }
            if !closed {
                return LexOutcome::CompileError {
                    message: "Unterminated double-quoted string".into(),
                    line: start_line,
                };
            }
            tokens.push(Token {
                kind: TokKind::DoubleStr(raw),
                line: start_line,
            });
            continue;
        }

        // Variable or variable-variable
        if bytes[pos] == b'$' {
            if pos + 1 < len && (bytes[pos + 1] == b'$' || bytes[pos + 1] == b'{') {
                return LexOutcome::Unsupported("variable-variable".into());
            }
            if pos + 1 < len && is_ident_start(bytes[pos + 1]) {
                let start = pos + 1;
                pos += 2;
                while pos < len && is_ident_cont(bytes[pos]) {
                    pos += 1;
                }
                let name = String::from_utf8_lossy(&bytes[start..pos]).into_owned();
                tokens.push(Token {
                    kind: TokKind::Var(name),
                    line,
                });
                continue;
            }
            return LexOutcome::Unsupported("unexpected $".into());
        }

        // Numeric literal
        if bytes[pos].is_ascii_digit()
            || (bytes[pos] == b'.' && pos + 1 < len && bytes[pos + 1].is_ascii_digit())
        {
            let tok_line = line;
            let start = pos;
            if bytes[pos] == b'0' && pos + 1 < len {
                let n = bytes[pos + 1];
                if n == b'x' || n == b'X' {
                    pos += 2;
                    while pos < len && (bytes[pos].is_ascii_hexdigit() || bytes[pos] == b'_') {
                        pos += 1;
                    }
                    let clean: String = String::from_utf8_lossy(&bytes[start + 2..pos])
                        .replace('_', "");
                    if clean.is_empty() {
                        return LexOutcome::CompileError {
                            message: "Invalid numeric literal".into(),
                            line: tok_line,
                        };
                    }
                    if let Ok(v) = i64::from_str_radix(&clean, 16) {
                        tokens.push(Token { kind: TokKind::Int(v), line: tok_line });
                        continue;
                    }
                    return LexOutcome::Unsupported("large hex integer".into());
                }
                if n == b'b' || n == b'B' {
                    pos += 2;
                    while pos < len && (bytes[pos] == b'0' || bytes[pos] == b'1' || bytes[pos] == b'_') {
                        pos += 1;
                    }
                    let clean: String = String::from_utf8_lossy(&bytes[start + 2..pos])
                        .replace('_', "");
                    if clean.is_empty() {
                        return LexOutcome::CompileError {
                            message: "Invalid numeric literal".into(),
                            line: tok_line,
                        };
                    }
                    if let Ok(v) = i64::from_str_radix(&clean, 2) {
                        tokens.push(Token { kind: TokKind::Int(v), line: tok_line });
                        continue;
                    }
                    return LexOutcome::Unsupported("large binary integer".into());
                }
                if n == b'o' || n == b'O' {
                    pos += 2;
                    while pos < len && (bytes[pos].is_ascii_digit() || bytes[pos] == b'_') {
                        pos += 1;
                    }
                    let clean: String = String::from_utf8_lossy(&bytes[start + 2..pos])
                        .replace('_', "");
                    if clean.is_empty() || clean.bytes().any(|c| c < b'0' || c > b'7') {
                        return LexOutcome::CompileError {
                            message: "Invalid numeric literal".into(),
                            line: tok_line,
                        };
                    }
                    if let Ok(v) = i64::from_str_radix(&clean, 8) {
                        tokens.push(Token { kind: TokKind::Int(v), line: tok_line });
                        continue;
                    }
                    return LexOutcome::Unsupported("large octal integer".into());
                }
            }

            let mut is_float = false;
            if bytes[pos] == b'.' {
                is_float = true;
                pos += 1;
            }
            while pos < len && (bytes[pos].is_ascii_digit() || bytes[pos] == b'_') {
                pos += 1;
            }
            if !is_float
                && pos < len
                && bytes[pos] == b'.'
                && !(pos + 1 < len && bytes[pos + 1] == b'.')
            {
                is_float = true;
                pos += 1;
                while pos < len && (bytes[pos].is_ascii_digit() || bytes[pos] == b'_') {
                    pos += 1;
                }
            }
            if pos < len && (bytes[pos] == b'e' || bytes[pos] == b'E') {
                let mut ep = pos + 1;
                if ep < len && (bytes[ep] == b'+' || bytes[ep] == b'-') {
                    ep += 1;
                }
                if ep < len && bytes[ep].is_ascii_digit() {
                    is_float = true;
                    pos = ep;
                    while pos < len && (bytes[pos].is_ascii_digit() || bytes[pos] == b'_') {
                        pos += 1;
                    }
                }
            }

            let raw_num = String::from_utf8_lossy(&bytes[start..pos]).replace('_', "");
            if is_float {
                if let Ok(fv) = raw_num.parse::<f64>() {
                    tokens.push(Token { kind: TokKind::Float(fv), line: tok_line });
                    continue;
                }
                return LexOutcome::Unsupported("float literal parse fallback".into());
            } else if raw_num.starts_with('0') && raw_num.len() > 1 {
                if raw_num.bytes().any(|c| c == b'8' || c == b'9') {
                    return LexOutcome::CompileError {
                        message: "Invalid numeric literal".into(),
                        line: tok_line,
                    };
                }
                if let Ok(ov) = i64::from_str_radix(&raw_num, 8) {
                    tokens.push(Token { kind: TokKind::Int(ov), line: tok_line });
                    continue;
                }
                return LexOutcome::Unsupported("large legacy octal integer".into());
            } else if let Ok(iv) = raw_num.parse::<i64>() {
                tokens.push(Token { kind: TokKind::Int(iv), line: tok_line });
                continue;
            } else {
                return LexOutcome::Unsupported("large decimal integer".into());
            }
        }

        // Identifiers / keywords
        if is_ident_start(bytes[pos]) || (bytes[pos] == b'\\' && pos + 1 < len && is_ident_start(bytes[pos + 1])) {
            let tok_line = line;
            if bytes[pos] == b'\\' {
                return LexOutcome::Unsupported("namespaced identifier".into());
            }
            let start = pos;
            while pos < len && is_ident_cont(bytes[pos]) {
                pos += 1;
            }
            if pos < len && bytes[pos] == b'\\' {
                return LexOutcome::Unsupported("namespaced identifier".into());
            }
            let ident = String::from_utf8_lossy(&bytes[start..pos]).into_owned();
            let lower = ident.to_ascii_lowercase();
            if UNSUPPORTED_KEYWORDS.contains(&lower.as_str()) {
                return LexOutcome::Unsupported(format!("keyword '{}'", lower));
            }
            tokens.push(Token {
                kind: TokKind::Ident(ident),
                line: tok_line,
            });
            continue;
        }

        // Unsupported multi-char tokens
        if bytes[pos..].starts_with(b"?->")
            || bytes[pos..].starts_with(b"->")
            || bytes[pos..].starts_with(b"::")
            || bytes[pos..].starts_with(b"...")
            || bytes[pos..].starts_with(b"??=")
        {
            return LexOutcome::Unsupported("oop/spread operator".into());
        }

        // 3-char operators
        let rem = &bytes[pos..];
        let three = ["===", "!==", "<=>", "<<=", ">>=", "**="];
        if let Some(op) = three.iter().find(|o| rem.starts_with(o.as_bytes())) {
            tokens.push(Token { kind: TokKind::Op((*op).to_string()), line });
            pos += 3;
            continue;
        }
        // 2-char operators
        let two = [
            "==", "!=", "<>", "<=", ">=", "&&", "||", "??", "=>", "**", "++", "--",
            "<<", ">>", "+=", "-=", "*=", "/=", "%=", ".=", "&=", "|=", "^=",
        ];
        if let Some(op) = two.iter().find(|o| rem.starts_with(o.as_bytes())) {
            tokens.push(Token { kind: TokKind::Op((*op).to_string()), line });
            pos += 2;
            continue;
        }

        let ch = bytes[pos] as char;
        let single_ops = ['+', '-', '*', '/', '%', '.', '=', '<', '>', '!', '&', '|', '^', '~', '@'];
        if single_ops.contains(&ch) {
            tokens.push(Token { kind: TokKind::Op(ch.to_string()), line });
            pos += 1;
            continue;
        }
        let puncts = ['(', ')', '{', '}', '[', ']', ';', ',', ':', '?'];
        if puncts.contains(&ch) {
            tokens.push(Token { kind: TokKind::Punct(ch), line });
            pos += 1;
            continue;
        }

        return LexOutcome::Unsupported(format!("unknown token '{}'", ch));
    }

    tokens.push(Token {
        kind: TokKind::Eof,
        line,
    });
    LexOutcome::Tokens(tokens)
}

// ============================================================================
// AST & Parser
// ============================================================================

#[derive(Debug, Clone)]
enum Expr {
    Literal(PhpVal),
    DoubleStr(String, usize),
    ArrayLit(Vec<(Option<Expr>, Expr)>),
    Var(String, usize),
    Const(String, usize),
    MagicConst(String, usize),
    Unary { op: String, arg: Box<Expr>, line: usize },
    PreIncDec { target: Box<Expr>, inc: bool, line: usize },
    PostIncDec { target: Box<Expr>, inc: bool, line: usize },
    Binary { op: String, left: Box<Expr>, right: Box<Expr>, line: usize },
    Ternary { cond: Box<Expr>, yes: Option<Box<Expr>>, no: Box<Expr>, line: usize },
    Index { base: Box<Expr>, key: Option<Box<Expr>>, line: usize },
    Assign { target: Box<Expr>, op: String, value: Box<Expr>, line: usize },
    Call { name: String, args: Vec<Expr>, line: usize },
    Isset(Vec<Expr>),
    Empty(Box<Expr>),
    Include(Box<Expr>, usize),
    Exit(Option<Box<Expr>>, usize),
}

#[derive(Debug, Clone)]
enum Stmt {
    Nop,
    Block(Vec<Stmt>),
    InlineHtml(Vec<u8>),
    Echo(Vec<Expr>, usize),
    ExprStmt(Expr, usize),
    Return(Option<Expr>, usize),
    Break(usize, usize),
    Continue(usize, usize),
    Global(Vec<String>),
    StaticDecl(Vec<(String, Option<Expr>, usize)>),
    Unset(Vec<Expr>, usize),
    If {
        branches: Vec<(Expr, Stmt)>,
        else_branch: Option<Box<Stmt>>,
    },
    While {
        cond: Expr,
        body: Box<Stmt>,
    },
    DoWhile {
        body: Box<Stmt>,
        cond: Expr,
    },
    For {
        init: Vec<Expr>,
        cond: Vec<Expr>,
        step: Vec<Expr>,
        body: Box<Stmt>,
    },
    Foreach {
        iter: Expr,
        key_var: Option<String>,
        val_var: String,
        body: Box<Stmt>,
        line: usize,
    },
    Switch {
        subject: Expr,
        cases: Vec<(Option<Expr>, Vec<Stmt>)>,
    },
    FunctionDef(FuncDef),
}

#[derive(Debug, Clone)]
struct ParamDef {
    name: String,
    default: Option<Expr>,
    type_hint: Option<String>,
}

#[derive(Debug, Clone)]
struct FuncDef {
    name: String,
    params: Vec<ParamDef>,
    return_type: Option<String>,
    body: Vec<Stmt>,
    line: usize,
}

struct Parser<'a> {
    tokens: &'a [Token],
    pos: usize,
    depth: usize,
}

impl<'a> Parser<'a> {
    fn new(tokens: &'a [Token]) -> Self {
        Self { tokens, pos: 0, depth: 0 }
    }

    fn peek(&self) -> &Token {
        &self.tokens[self.pos.min(self.tokens.len() - 1)]
    }

    fn next(&mut self) -> &Token {
        let idx = self.pos.min(self.tokens.len() - 1);
        if self.pos < self.tokens.len() - 1 {
            self.pos += 1;
        }
        &self.tokens[idx]
    }

    fn peek_ident_eq(&self, kw: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Ident(s) if s.eq_ignore_ascii_case(kw))
    }

    fn peek_punct(&self, ch: char) -> bool {
        matches!(self.peek().kind, TokKind::Punct(c) if c == ch)
    }

    fn peek_op(&self, op: &str) -> bool {
        matches!(&self.peek().kind, TokKind::Op(s) if s == op)
    }

    fn expect_punct(&mut self, ch: char) -> Result<(), String> {
        if self.peek_punct(ch) {
            self.next();
            Ok(())
        } else {
            Err(format!("expected '{}' at line {}", ch, self.peek().line))
        }
    }

    fn eat_stmt_end(&mut self) -> Result<(), String> {
        if self.peek_punct(';') {
            self.next();
            Ok(())
        } else if matches!(self.peek().kind, TokKind::CloseTag | TokKind::Eof) {
            if matches!(self.peek().kind, TokKind::CloseTag) {
                self.next();
            }
            Ok(())
        } else {
            Err(format!("expected ';' at line {}", self.peek().line))
        }
    }

    fn parse_program(&mut self) -> Result<Vec<Stmt>, String> {
        let mut stmts = Vec::new();
        while !matches!(self.peek().kind, TokKind::Eof) {
            if matches!(self.peek().kind, TokKind::CloseTag) {
                self.next();
                continue;
            }
            stmts.push(self.parse_stmt()?);
        }
        Ok(stmts)
    }

    fn parse_stmt(&mut self) -> Result<Stmt, String> {
        if self.depth >= 64 {
            return Err("parser nesting depth exceeded".to_string());
        }
        self.depth += 1;
        let res = self.parse_stmt_inner();
        self.depth -= 1;
        res
    }

    fn parse_stmt_inner(&mut self) -> Result<Stmt, String> {
        let tok = self.peek().clone();
        match &tok.kind {
            TokKind::InlineHtml(bytes) => {
                let b = bytes.clone();
                self.next();
                Ok(Stmt::InlineHtml(b))
            }
            TokKind::EchoOpen => {
                let line = tok.line;
                self.next();
                let mut exprs = Vec::new();
                exprs.push(self.parse_expr()?);
                while self.peek_punct(',') {
                    self.next();
                    exprs.push(self.parse_expr()?);
                }
                self.eat_stmt_end()?;
                Ok(Stmt::Echo(exprs, line))
            }
            TokKind::CloseTag => {
                self.next();
                Ok(Stmt::Nop)
            }
            TokKind::Punct(';') => {
                self.next();
                Ok(Stmt::Nop)
            }
            TokKind::Punct('{') => {
                self.next();
                let mut list = Vec::new();
                while !self.peek_punct('}') {
                    if matches!(self.peek().kind, TokKind::Eof) {
                        return Err("unclosed block".into());
                    }
                    list.push(self.parse_stmt()?);
                }
                self.next();
                Ok(Stmt::Block(list))
            }
            TokKind::Ident(s) => {
                let low = s.to_ascii_lowercase();
                match low.as_str() {
                    "echo" => {
                        self.next();
                        let mut exprs = Vec::new();
                        exprs.push(self.parse_expr()?);
                        while self.peek_punct(',') {
                            self.next();
                            exprs.push(self.parse_expr()?);
                        }
                        self.eat_stmt_end()?;
                        Ok(Stmt::Echo(exprs, tok.line))
                    }
                    "return" => {
                        self.next();
                        let val = if self.peek_punct(';') || matches!(self.peek().kind, TokKind::CloseTag | TokKind::Eof) {
                            None
                        } else {
                            Some(self.parse_expr()?)
                        };
                        self.eat_stmt_end()?;
                        Ok(Stmt::Return(val, tok.line))
                    }
                    "break" => {
                        self.next();
                        let levels = if let TokKind::Int(n) = self.peek().kind {
                            self.next();
                            if n < 1 { return Err("break depth invalid".into()); }
                            n as usize
                        } else {
                            1
                        };
                        self.eat_stmt_end()?;
                        Ok(Stmt::Break(levels, tok.line))
                    }
                    "continue" => {
                        self.next();
                        let levels = if let TokKind::Int(n) = self.peek().kind {
                            self.next();
                            if n < 1 { return Err("continue depth invalid".into()); }
                            n as usize
                        } else {
                            1
                        };
                        self.eat_stmt_end()?;
                        Ok(Stmt::Continue(levels, tok.line))
                    }
                    "global" => {
                        self.next();
                        let mut vars = Vec::new();
                        loop {
                            match &self.next().kind {
                                TokKind::Var(v) => vars.push(v.clone()),
                                _ => return Err("expected var in global".into()),
                            }
                            if !self.peek_punct(',') {
                                break;
                            }
                            self.next();
                        }
                        self.eat_stmt_end()?;
                        Ok(Stmt::Global(vars))
                    }
                    "static" => {
                        self.next();
                        let mut decls = Vec::new();
                        loop {
                            let vtok = self.next().clone();
                            let vname = match vtok.kind {
                                TokKind::Var(v) => v,
                                _ => return Err("expected var in static".into()),
                            };
                            let init = if self.peek_op("=") {
                                self.next();
                                Some(self.parse_expr()?)
                            } else {
                                None
                            };
                            decls.push((vname, init, vtok.line));
                            if !self.peek_punct(',') {
                                break;
                            }
                            self.next();
                        }
                        self.eat_stmt_end()?;
                        Ok(Stmt::StaticDecl(decls))
                    }
                    "unset" => {
                        self.next();
                        self.expect_punct('(')?;
                        let mut items = Vec::new();
                        while !self.peek_punct(')') {
                            items.push(self.parse_expr()?);
                            if !self.peek_punct(',') {
                                break;
                            }
                            self.next();
                        }
                        self.expect_punct(')')?;
                        self.eat_stmt_end()?;
                        Ok(Stmt::Unset(items, tok.line))
                    }
                    "if" => self.parse_if(),
                    "while" => self.parse_while(),
                    "do" => self.parse_do_while(),
                    "for" => self.parse_for(),
                    "foreach" => self.parse_foreach(tok.line),
                    "switch" => self.parse_switch(),
                    "function" => self.parse_function(tok.line),
                    _ => {
                        let expr = self.parse_expr()?;
                        self.eat_stmt_end()?;
                        Ok(Stmt::ExprStmt(expr, tok.line))
                    }
                }
            }
            _ => {
                let expr = self.parse_expr()?;
                self.eat_stmt_end()?;
                Ok(Stmt::ExprStmt(expr, tok.line))
            }
        }
    }

    fn parse_colon_block(&mut self, stops: &[&str]) -> Result<Stmt, String> {
        let mut stmts = Vec::new();
        while !matches!(self.peek().kind, TokKind::Eof) {
            if stops.iter().any(|s| self.peek_ident_eq(s)) {
                break;
            }
            stmts.push(self.parse_stmt()?);
        }
        Ok(Stmt::Block(stmts))
    }

    fn parse_if(&mut self) -> Result<Stmt, String> {
        self.next();
        self.expect_punct('(')?;
        let cond = self.parse_expr()?;
        self.expect_punct(')')?;
        if self.peek_punct(':') {
            self.next();
            let mut branches = Vec::new();
            let body = self.parse_colon_block(&["elseif", "else", "endif"])?;
            branches.push((cond, body));
            while self.peek_ident_eq("elseif") {
                self.next();
                self.expect_punct('(')?;
                let c = self.parse_expr()?;
                self.expect_punct(')')?;
                self.expect_punct(':')?;
                let b = self.parse_colon_block(&["elseif", "else", "endif"])?;
                branches.push((c, b));
            }
            let else_branch = if self.peek_ident_eq("else") {
                self.next();
                self.expect_punct(':')?;
                Some(Box::new(self.parse_colon_block(&["endif"])?))
            } else {
                None
            };
            if !self.peek_ident_eq("endif") {
                return Err("expected endif".into());
            }
            self.next();
            self.eat_stmt_end()?;
            Ok(Stmt::If { branches, else_branch })
        } else {
            let mut branches = Vec::new();
            branches.push((cond, self.parse_stmt()?));
            while self.peek_ident_eq("elseif") {
                self.next();
                self.expect_punct('(')?;
                let c = self.parse_expr()?;
                self.expect_punct(')')?;
                branches.push((c, self.parse_stmt()?));
            }
            let else_branch = if self.peek_ident_eq("else") {
                self.next();
                Some(Box::new(self.parse_stmt()?))
            } else {
                None
            };
            Ok(Stmt::If { branches, else_branch })
        }
    }

    fn parse_while(&mut self) -> Result<Stmt, String> {
        self.next();
        self.expect_punct('(')?;
        let cond = self.parse_expr()?;
        self.expect_punct(')')?;
        if self.peek_punct(':') {
            self.next();
            let body = self.parse_colon_block(&["endwhile"])?;
            if !self.peek_ident_eq("endwhile") {
                return Err("expected endwhile".into());
            }
            self.next();
            self.eat_stmt_end()?;
            Ok(Stmt::While { cond, body: Box::new(body) })
        } else {
            let body = self.parse_stmt()?;
            Ok(Stmt::While { cond, body: Box::new(body) })
        }
    }

    fn parse_do_while(&mut self) -> Result<Stmt, String> {
        self.next();
        let body = self.parse_stmt()?;
        if !self.peek_ident_eq("while") {
            return Err("expected while after do".into());
        }
        self.next();
        self.expect_punct('(')?;
        let cond = self.parse_expr()?;
        self.expect_punct(')')?;
        self.eat_stmt_end()?;
        Ok(Stmt::DoWhile { body: Box::new(body), cond })
    }

    fn parse_expr_list(&mut self, stop: char) -> Result<Vec<Expr>, String> {
        let mut out = Vec::new();
        if !self.peek_punct(stop) {
            loop {
                out.push(self.parse_expr()?);
                if !self.peek_punct(',') {
                    break;
                }
                self.next();
            }
        }
        Ok(out)
    }

    fn parse_for(&mut self) -> Result<Stmt, String> {
        self.next();
        self.expect_punct('(')?;
        let init = self.parse_expr_list(';')?;
        self.expect_punct(';')?;
        let cond = self.parse_expr_list(';')?;
        self.expect_punct(';')?;
        let step = self.parse_expr_list(')')?;
        self.expect_punct(')')?;
        if self.peek_punct(':') {
            self.next();
            let body = self.parse_colon_block(&["endfor"])?;
            if !self.peek_ident_eq("endfor") {
                return Err("expected endfor".into());
            }
            self.next();
            self.eat_stmt_end()?;
            Ok(Stmt::For { init, cond, step, body: Box::new(body) })
        } else {
            let body = self.parse_stmt()?;
            Ok(Stmt::For { init, cond, step, body: Box::new(body) })
        }
    }

    fn parse_foreach(&mut self, line: usize) -> Result<Stmt, String> {
        self.next();
        self.expect_punct('(')?;
        let iter = self.parse_expr()?;
        if !self.peek_ident_eq("as") {
            return Err("expected 'as' in foreach".into());
        }
        self.next();
        if self.peek_op("&") {
            return Err("foreach reference not in fast VM".into());
        }
        let first_var = match &self.next().kind {
            TokKind::Var(v) => v.clone(),
            _ => return Err("expected var in foreach".into()),
        };
        let (key_var, val_var) = if self.peek_op("=>") {
            self.next();
            if self.peek_op("&") {
                return Err("foreach reference not in fast VM".into());
            }
            let v2 = match &self.next().kind {
                TokKind::Var(v) => v.clone(),
                _ => return Err("expected value var in foreach".into()),
            };
            (Some(first_var), v2)
        } else {
            (None, first_var)
        };
        self.expect_punct(')')?;
        if self.peek_punct(':') {
            self.next();
            let body = self.parse_colon_block(&["endforeach"])?;
            if !self.peek_ident_eq("endforeach") {
                return Err("expected endforeach".into());
            }
            self.next();
            self.eat_stmt_end()?;
            Ok(Stmt::Foreach { iter, key_var, val_var, body: Box::new(body), line })
        } else {
            let body = self.parse_stmt()?;
            Ok(Stmt::Foreach { iter, key_var, val_var, body: Box::new(body), line })
        }
    }

    fn parse_switch(&mut self) -> Result<Stmt, String> {
        self.next();
        self.expect_punct('(')?;
        let subject = self.parse_expr()?;
        self.expect_punct(')')?;
        let use_colon = self.peek_punct(':');
        if use_colon {
            self.next();
        } else {
            self.expect_punct('{')?;
        }
        let mut cases = Vec::new();
        loop {
            if use_colon && self.peek_ident_eq("endswitch") {
                self.next();
                self.eat_stmt_end()?;
                break;
            }
            if !use_colon && self.peek_punct('}') {
                self.next();
                break;
            }
            let test = if self.peek_ident_eq("case") {
                self.next();
                Some(self.parse_expr()?)
            } else if self.peek_ident_eq("default") {
                self.next();
                None
            } else {
                return Err("expected case or default".into());
            };
            if self.peek_punct(':') {
                self.next();
            } else {
                return Err("switch case delimiter fallback".into());
            }
            let mut body = Vec::new();
            while !self.peek_ident_eq("case")
                && !self.peek_ident_eq("default")
                && !(use_colon && self.peek_ident_eq("endswitch"))
                && !(!use_colon && self.peek_punct('}'))
            {
                if matches!(self.peek().kind, TokKind::Eof) {
                    return Err("unclosed switch".into());
                }
                body.push(self.parse_stmt()?);
            }
            cases.push((test, body));
        }
        Ok(Stmt::Switch { subject, cases })
    }

    fn parse_function(&mut self, line: usize) -> Result<Stmt, String> {
        self.next();
        if self.peek_op("&") {
            return Err("return by reference".into());
        }
        let name = match &self.next().kind {
            TokKind::Ident(s) => s.clone(),
            _ => return Err("expected function name".into()),
        };
        self.expect_punct('(')?;
        let mut params = Vec::new();
        let mut seen_params = HashSet::new();
        if !self.peek_punct(')') {
            loop {
                if self.peek_op("&") {
                    return Err("by-ref param".into());
                }
                let mut type_hint = None;
                if matches!(self.peek().kind, TokKind::Punct('?') | TokKind::Ident(_)) {
                    let mut th = String::new();
                    if self.peek_punct('?') {
                        th.push('?');
                        self.next();
                    }
                    if let TokKind::Ident(t) = &self.next().kind {
                        th.push_str(t);
                    } else {
                        return Err("invalid param type".into());
                    }
                    if self.peek_op("|") || self.peek_op("&") {
                        return Err("union/intersection type".into());
                    }
                    type_hint = Some(th);
                }
                if self.peek_op("&") {
                    return Err("by-ref param".into());
                }
                let pname = match &self.next().kind {
                    TokKind::Var(v) => v.clone(),
                    _ => return Err("expected param name".into()),
                };
                if !seen_params.insert(pname.clone()) {
                    return Err("duplicate param".into());
                }
                let default = if self.peek_op("=") {
                    self.next();
                    Some(self.parse_expr()?)
                } else {
                    None
                };
                params.push(ParamDef { name: pname, default, type_hint });
                if !self.peek_punct(',') {
                    break;
                }
                self.next();
                if self.peek_punct(')') {
                    break;
                }
            }
        }
        self.expect_punct(')')?;
        let mut return_type = None;
        if self.peek_punct(':') {
            self.next();
            let mut rt = String::new();
            if self.peek_punct('?') {
                rt.push('?');
                self.next();
            }
            if let TokKind::Ident(t) = &self.next().kind {
                rt.push_str(t);
            } else {
                return Err("expected return type".into());
            }
            if self.peek_op("|") || self.peek_op("&") {
                return Err("union/intersection return type".into());
            }
            return_type = Some(rt);
        }
        self.expect_punct('{')?;
        let mut body = Vec::new();
        while !self.peek_punct('}') {
            if matches!(self.peek().kind, TokKind::Eof) {
                return Err("unclosed function body".into());
            }
            body.push(self.parse_stmt()?);
        }
        self.next();
        Ok(Stmt::FunctionDef(FuncDef { name, params, return_type, body, line }))
    }

    // Expressions (precedence climbing)
    fn parse_expr(&mut self) -> Result<Expr, String> {
        if self.depth >= 64 {
            return Err("expression nesting depth exceeded".to_string());
        }
        self.depth += 1;
        let res = self.parse_or_word();
        self.depth -= 1;
        res
    }

    fn parse_or_word(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_xor_word()?;
        while self.peek_ident_eq("or") {
            let l = self.next().line;
            let right = self.parse_xor_word()?;
            left = Expr::Binary { op: "||".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_xor_word(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_and_word()?;
        while self.peek_ident_eq("xor") {
            let l = self.next().line;
            let right = self.parse_and_word()?;
            left = Expr::Binary { op: "xor".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_and_word(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_assign()?;
        while self.peek_ident_eq("and") {
            let l = self.next().line;
            let right = self.parse_assign()?;
            left = Expr::Binary { op: "&&".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_assign(&mut self) -> Result<Expr, String> {
        let left = self.parse_ternary()?;
        if let TokKind::Op(op) = &self.peek().kind {
            let assign_ops = [
                "=", "+=", "-=", "*=", "/=", "%=", ".=", "&=", "|=", "^=", "<<=", ">>=", "**=",
            ];
            if assign_ops.contains(&op.as_str()) {
                let op_str = op.clone();
                let l = self.next().line;
                if op_str == "=" && self.peek_op("&") {
                    return Err("assign by reference".into());
                }
                let val = self.parse_assign()?;
                return Ok(Expr::Assign {
                    target: Box::new(left),
                    op: op_str,
                    value: Box::new(val),
                    line: l,
                });
            }
        }
        Ok(left)
    }

    fn parse_ternary(&mut self) -> Result<Expr, String> {
        let cond = self.parse_coalesce()?;
        if self.peek_punct('?') {
            let l = self.next().line;
            let yes = if self.peek_punct(':') {
                None
            } else {
                Some(Box::new(self.parse_expr()?))
            };
            self.expect_punct(':')?;
            let no = self.parse_ternary()?;
            return Ok(Expr::Ternary {
                cond: Box::new(cond),
                yes,
                no: Box::new(no),
                line: l,
            });
        }
        Ok(cond)
    }

    fn parse_coalesce(&mut self) -> Result<Expr, String> {
        let left = self.parse_logical_or()?;
        if self.peek_op("??") {
            let l = self.next().line;
            let right = self.parse_coalesce()?;
            return Ok(Expr::Binary { op: "??".into(), left: Box::new(left), right: Box::new(right), line: l });
        }
        Ok(left)
    }

    fn parse_logical_or(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_logical_and()?;
        while self.peek_op("||") {
            let l = self.next().line;
            let right = self.parse_logical_and()?;
            left = Expr::Binary { op: "||".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_logical_and(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_bit_or()?;
        while self.peek_op("&&") {
            let l = self.next().line;
            let right = self.parse_bit_or()?;
            left = Expr::Binary { op: "&&".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_bit_or(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_bit_xor()?;
        while self.peek_op("|") {
            let l = self.next().line;
            let right = self.parse_bit_xor()?;
            left = Expr::Binary { op: "|".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_bit_xor(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_bit_and()?;
        while self.peek_op("^") {
            let l = self.next().line;
            let right = self.parse_bit_and()?;
            left = Expr::Binary { op: "^".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_bit_and(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_eq()?;
        while self.peek_op("&") {
            let l = self.next().line;
            let right = self.parse_eq()?;
            left = Expr::Binary { op: "&".into(), left: Box::new(left), right: Box::new(right), line: l };
        }
        Ok(left)
    }

    fn parse_eq(&mut self) -> Result<Expr, String> {
        let left = self.parse_rel()?;
        if let TokKind::Op(op) = &self.peek().kind {
            if matches!(op.as_str(), "==" | "!=" | "<>" | "===" | "!==") {
                let op_str = if op == "<>" { "!=".to_string() } else { op.clone() };
                let l = self.next().line;
                let right = self.parse_rel()?;
                return Ok(Expr::Binary { op: op_str, left: Box::new(left), right: Box::new(right), line: l });
            }
        }
        Ok(left)
    }

    fn parse_rel(&mut self) -> Result<Expr, String> {
        let left = self.parse_shift()?;
        if let TokKind::Op(op) = &self.peek().kind {
            if matches!(op.as_str(), "<" | "<=" | ">" | ">=" | "<=>") {
                let op_str = op.clone();
                let l = self.next().line;
                let right = self.parse_shift()?;
                return Ok(Expr::Binary { op: op_str, left: Box::new(left), right: Box::new(right), line: l });
            }
        }
        Ok(left)
    }

    fn parse_shift(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_add()?;
        while let TokKind::Op(op) = &self.peek().kind {
            if op == "<<" || op == ">>" {
                let op_str = op.clone();
                let l = self.next().line;
                let right = self.parse_add()?;
                left = Expr::Binary { op: op_str, left: Box::new(left), right: Box::new(right), line: l };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_add(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_mul()?;
        while let TokKind::Op(op) = &self.peek().kind {
            if op == "+" || op == "-" || op == "." {
                let op_str = op.clone();
                let l = self.next().line;
                let right = self.parse_mul()?;
                left = Expr::Binary { op: op_str, left: Box::new(left), right: Box::new(right), line: l };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_mul(&mut self) -> Result<Expr, String> {
        let mut left = self.parse_unary()?;
        while let TokKind::Op(op) = &self.peek().kind {
            if op == "*" || op == "/" || op == "%" {
                let op_str = op.clone();
                let l = self.next().line;
                let right = self.parse_unary()?;
                left = Expr::Binary { op: op_str, left: Box::new(left), right: Box::new(right), line: l };
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn parse_unary(&mut self) -> Result<Expr, String> {
        let tok = self.peek().clone();
        if let TokKind::Op(op) = &tok.kind {
            match op.as_str() {
                "!" | "+" | "-" | "~" | "@" => {
                    let op_str = op.clone();
                    self.next();
                    let arg = self.parse_unary()?;
                    return Ok(Expr::Unary { op: op_str, arg: Box::new(arg), line: tok.line });
                }
                "++" | "--" => {
                    let inc = op == "++";
                    self.next();
                    let target = self.parse_unary()?;
                    return Ok(Expr::PreIncDec { target: Box::new(target), inc, line: tok.line });
                }
                _ => {}
            }
        }
        // Reject casts (int) etc. gracefully to full adapter if complex, or support simple casts later
        if self.peek_punct('(') {
            // Check cast like (int), (string), (bool), (float), (array), (object)
            if self.pos + 2 < self.tokens.len() {
                if let (TokKind::Ident(cname), TokKind::Punct(')')) =
                    (&self.tokens[self.pos + 1].kind, &self.tokens[self.pos + 2].kind)
                {
                    let cl = cname.to_ascii_lowercase();
                    if matches!(
                        cl.as_str(),
                        "int" | "integer" | "bool" | "boolean" | "float" | "double" | "real" | "string" | "array" | "object" | "unset"
                    ) {
                        return Err("cast fallback".into());
                    }
                }
            }
        }
        self.parse_pow()
    }

    fn parse_pow(&mut self) -> Result<Expr, String> {
        let left = self.parse_postfix()?;
        if self.peek_op("**") {
            let l = self.next().line;
            let right = self.parse_unary()?;
            return Ok(Expr::Binary { op: "**".into(), left: Box::new(left), right: Box::new(right), line: l });
        }
        Ok(left)
    }

    fn parse_postfix(&mut self) -> Result<Expr, String> {
        let mut expr = self.parse_primary()?;
        loop {
            if self.peek_punct('[') {
                let l = self.next().line;
                let key = if self.peek_punct(']') {
                    None
                } else {
                    Some(Box::new(self.parse_expr()?))
                };
                self.expect_punct(']')?;
                expr = Expr::Index { base: Box::new(expr), key, line: l };
            } else if self.peek_op("++") || self.peek_op("--") {
                let inc = self.peek_op("++");
                let l = self.next().line;
                expr = Expr::PostIncDec { target: Box::new(expr), inc, line: l };
            } else {
                break;
            }
        }
        Ok(expr)
    }

    fn parse_args(&mut self) -> Result<Vec<Expr>, String> {
        self.expect_punct('(')?;
        let mut args = Vec::new();
        if !self.peek_punct(')') {
            loop {
                // Named arguments in call: ident : expr
                if matches!(self.peek().kind, TokKind::Ident(_))
                    && self.pos + 1 < self.tokens.len()
                    && matches!(self.tokens[self.pos + 1].kind, TokKind::Punct(':'))
                {
                    return Err("named argument fallback".into());
                }
                args.push(self.parse_expr()?);
                if !self.peek_punct(',') {
                    break;
                }
                self.next();
                if self.peek_punct(')') {
                    break;
                }
            }
        }
        self.expect_punct(')')?;
        Ok(args)
    }

    fn parse_array_literal(&mut self, close: char) -> Result<Expr, String> {
        let mut entries = Vec::new();
        if !self.peek_punct(close) {
            loop {
                if self.peek_punct(',') {
                    return Err("skipped array destructuring".into());
                }
                if self.peek_op("&") {
                    return Err("by-ref array entry".into());
                }
                let first = self.parse_expr()?;
                if self.peek_op("=>") {
                    self.next();
                    if self.peek_op("&") {
                        return Err("by-ref array entry".into());
                    }
                    let val = self.parse_expr()?;
                    entries.push((Some(first), val));
                } else {
                    entries.push((None, first));
                }
                if !self.peek_punct(',') {
                    break;
                }
                self.next();
                if self.peek_punct(close) {
                    break;
                }
            }
        }
        self.expect_punct(close)?;
        Ok(Expr::ArrayLit(entries))
    }

    fn parse_primary(&mut self) -> Result<Expr, String> {
        let tok = self.peek().clone();
        match tok.kind {
            TokKind::Int(i) => {
                self.next();
                Ok(Expr::Literal(PhpVal::Int(i)))
            }
            TokKind::Float(f) => {
                self.next();
                Ok(Expr::Literal(PhpVal::Float(f)))
            }
            TokKind::Str(b) => {
                self.next();
                Ok(Expr::Literal(PhpVal::Str(b)))
            }
            TokKind::DoubleStr(raw) => {
                self.next();
                Ok(Expr::DoubleStr(raw, tok.line))
            }
            TokKind::Var(v) => {
                self.next();
                if self.peek_punct('(') {
                    return Err("dynamic callable var".into());
                }
                Ok(Expr::Var(v, tok.line))
            }
            TokKind::Punct('(') => {
                self.next();
                let inner = self.parse_expr()?;
                self.expect_punct(')')?;
                if self.peek_punct('(') {
                    return Err("immediate invoke fallback".into());
                }
                Ok(inner)
            }
            TokKind::Punct('[') => {
                self.next();
                self.parse_array_literal(']')
            }
            TokKind::Ident(ident) => {
                self.next();
                let low = ident.to_ascii_lowercase();
                if low == "array" && self.peek_punct('(') {
                    self.next();
                    return self.parse_array_literal(')');
                }
                if (low == "exit" || low == "die") && !self.peek_punct('(') {
                    return Ok(Expr::Exit(None, tok.line));
                }
                if (low == "exit" || low == "die") && self.peek_punct('(') {
                    let mut args = self.parse_args()?;
                    if args.len() > 1 {
                        return Err("exit arity".into());
                    }
                    let arg = args.pop().map(Box::new);
                    return Ok(Expr::Exit(arg, tok.line));
                }
                if low == "isset" && self.peek_punct('(') {
                    let args = self.parse_args()?;
                    return Ok(Expr::Isset(args));
                }
                if low == "empty" && self.peek_punct('(') {
                    let mut args = self.parse_args()?;
                    if args.len() != 1 {
                        return Err("empty expects 1 arg".into());
                    }
                    return Ok(Expr::Empty(Box::new(args.remove(0))));
                }
                if low == "print" {
                    let arg = self.parse_expr()?;
                    return Ok(Expr::Call {
                        name: "__internal_print".into(),
                        args: vec![arg],
                        line: tok.line,
                    });
                }
                if low == "include" {
                    let arg = self.parse_expr()?;
                    return Ok(Expr::Include(Box::new(arg), tok.line));
                }
                if self.peek_punct('(') {
                    let args = self.parse_args()?;
                    return Ok(Expr::Call {
                        name: ident,
                        args,
                        line: tok.line,
                    });
                }
                match low.as_str() {
                    "null" => Ok(Expr::Literal(PhpVal::Null)),
                    "true" => Ok(Expr::Literal(PhpVal::Bool(true))),
                    "false" => Ok(Expr::Literal(PhpVal::Bool(false))),
                    "__file__" | "__dir__" | "__line__" | "__function__" => {
                        Ok(Expr::MagicConst(low, tok.line))
                    }
                    _ => Ok(Expr::Const(ident, tok.line)),
                }
            }
            _ => Err(format!("unexpected token at line {}", tok.line)),
        }
    }
}

// ============================================================================
// VM Execution Engine
// ============================================================================

#[derive(Debug)]
enum RuntimeSignal {
    Return(PhpVal),
    Break(usize),
    Continue(usize),
    Exit(i32),
    Unsupported(String),
}

struct Vm<'a> {
    script_path: String,
    ini: &'a HashMap<String, String>,
    argv: &'a [String],
    output: Vec<u8>,
    globals: HashMap<String, PhpVal>,
    statics: HashMap<String, PhpVal>,
    declared_static_scopes: HashSet<String>,
    consts: HashMap<String, PhpVal>,
    functions: HashMap<String, FuncDef>,
    error_reporting: i64,
    steps: usize,
    call_depth: usize,
    eval_depth: usize,
    current_func: String,
    line: usize,
}

impl<'a> Vm<'a> {
    fn new(script_path: &'a str, ini: &'a HashMap<String, String>, argv: &'a [String]) -> Self {
        let mut consts = HashMap::new();
        consts.insert("TRUE".into(), PhpVal::Bool(true));
        consts.insert("FALSE".into(), PhpVal::Bool(false));
        consts.insert("NULL".into(), PhpVal::Null);
        consts.insert("PHP_EOL".into(), PhpVal::Str(b"\r\n".to_vec()));
        consts.insert("PHP_INT_MAX".into(), PhpVal::Int(i64::MAX));
        consts.insert("PHP_INT_MIN".into(), PhpVal::Int(i64::MIN));
        consts.insert("PHP_INT_SIZE".into(), PhpVal::Int(8));
        consts.insert("PHP_OS".into(), PhpVal::Str(b"WINNT".to_vec()));
        consts.insert("PHP_OS_FAMILY".into(), PhpVal::Str(b"Windows".to_vec()));
        consts.insert("PHP_VERSION".into(), PhpVal::Str(b"8.5.12".to_vec()));
        consts.insert("PHP_SAPI".into(), PhpVal::Str(b"cli".to_vec()));
        consts.insert("PHP_DEBUG".into(), PhpVal::Int(0));
        consts.insert("E_ERROR".into(), PhpVal::Int(1));
        consts.insert("E_WARNING".into(), PhpVal::Int(2));
        consts.insert("E_PARSE".into(), PhpVal::Int(4));
        consts.insert("E_NOTICE".into(), PhpVal::Int(8));
        consts.insert("E_USER_ERROR".into(), PhpVal::Int(256));
        consts.insert("E_USER_WARNING".into(), PhpVal::Int(512));
        consts.insert("E_USER_NOTICE".into(), PhpVal::Int(1024));
        consts.insert("E_DEPRECATED".into(), PhpVal::Int(8192));
        consts.insert("E_USER_DEPRECATED".into(), PhpVal::Int(16384));
        consts.insert("E_ALL".into(), PhpVal::Int(30719));
        consts.insert("CASE_LOWER".into(), PhpVal::Int(0));
        consts.insert("CASE_UPPER".into(), PhpVal::Int(1));

        let err_rep = ini
            .get("error_reporting")
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(30719);

        let mut globals = HashMap::new();
        let mut argv_arr = PhpArray::new();
        for a in argv {
            argv_arr.append(PhpVal::Str(a.as_bytes().to_vec()));
        }
        globals.insert("argc".into(), PhpVal::Int(argv.len() as i64));
        globals.insert("argv".into(), PhpVal::Array(Rc::new(argv_arr)));

        Self {
            script_path: script_path.to_string(),
            ini,
            argv,
            output: Vec::new(),
            globals,
            statics: HashMap::new(),
            declared_static_scopes: HashSet::new(),
            consts,
            functions: HashMap::new(),
            error_reporting: err_rep,
            steps: 0,
            call_depth: 0,
            eval_depth: 0,
            current_func: String::new(),
            line: 1,
        }
    }

    fn tick(&mut self) -> Result<(), RuntimeSignal> {
        self.steps += 1;
        if self.steps > 20_000_000 {
            return Err(RuntimeSignal::Unsupported("step limit exceeded".into()));
        }
        Ok(())
    }

    fn resolve_const(&self, name: &str) -> Option<PhpVal> {
        if let Some(v) = self.consts.get(name) {
            return Some(v.clone());
        }
        let upper = name.to_ascii_uppercase();
        if matches!(upper.as_str(), "TRUE" | "FALSE" | "NULL") {
            return self.consts.get(&upper).cloned();
        }
        None
    }

    fn expand_double_string(&self, raw: &str, vars: &HashMap<String, PhpVal>) -> Result<Vec<u8>, RuntimeSignal> {
        let b = raw.as_bytes();
        let mut out = Vec::with_capacity(b.len());
        let mut i = 0usize;
        while i < b.len() {
            if b[i] == b'\\' && i + 1 < b.len() {
                let esc = b[i + 1];
                match esc {
                    b'n' => { out.push(b'\n'); i += 2; }
                    b'r' => { out.push(b'\r'); i += 2; }
                    b't' => { out.push(b'\t'); i += 2; }
                    b'\\' => { out.push(b'\\'); i += 2; }
                    b'$' => { out.push(b'$'); i += 2; }
                    b'"' => { out.push(b'"'); i += 2; }
                    b'x' => {
                        let mut val = 0u8;
                        let mut digits = 0usize;
                        let mut k = i + 2;
                        while k < b.len() && digits < 2 && b[k].is_ascii_hexdigit() {
                            let d = (b[k] as char).to_digit(16).unwrap() as u8;
                            val = val * 16 + d;
                            digits += 1;
                            k += 1;
                        }
                        if digits > 0 {
                            out.push(val);
                            i = k;
                        } else {
                            out.push(b'\\');
                            out.push(b'x');
                            i += 2;
                        }
                    }
                    b'0'..=b'7' => {
                        let mut val = 0u16;
                        let mut digits = 0usize;
                        let mut k = i + 1;
                        while k < b.len() && digits < 3 && (b[k] >= b'0' && b[k] <= b'7') {
                            val = val * 8 + (b[k] - b'0') as u16;
                            digits += 1;
                            k += 1;
                        }
                        if val > 255 {
                            return Err(RuntimeSignal::Unsupported("octal escape overflow".into()));
                        }
                        out.push(val as u8);
                        i = k;
                    }
                    _ => {
                        out.push(b'\\');
                        out.push(esc);
                        i += 2;
                    }
                }
                continue;
            }
            if b[i] == b'$' {
                if i + 1 < b.len() && is_ident_start(b[i + 1]) {
                    let start = i + 1;
                    let mut end = start + 1;
                    while end < b.len() && is_ident_cont(b[end]) {
                        end += 1;
                    }
                    if end < b.len() && (b[end] == b'[' || (end + 1 < b.len() && b[end] == b'-' && b[end + 1] == b'>')) {
                        return Err(RuntimeSignal::Unsupported("complex string interpolation".into()));
                    }
                    let vname = String::from_utf8_lossy(&b[start..end]).into_owned();
                    let val = vars
                        .get(&vname)
                        .ok_or_else(|| RuntimeSignal::Unsupported(format!("undefined var ${} in string", vname)))?;
                    out.extend_from_slice(&val.to_bytes()?);
                    i = end;
                    continue;
                }
                if i + 1 < b.len() && b[i + 1] == b'{' {
                    return Err(RuntimeSignal::Unsupported("braced ${} interpolation".into()));
                }
            }
            if b[i] == b'{' && i + 1 < b.len() && b[i + 1] == b'$' {
                let start = i + 2;
                let mut end = start;
                while end < b.len() && is_ident_cont(b[end]) {
                    end += 1;
                }
                if end > start && end < b.len() && b[end] == b'}' {
                    let vname = String::from_utf8_lossy(&b[start..end]).into_owned();
                    let val = vars
                        .get(&vname)
                        .ok_or_else(|| RuntimeSignal::Unsupported(format!("undefined var ${} in string", vname)))?;
                    out.extend_from_slice(&val.to_bytes()?);
                    i = end + 1;
                    continue;
                }
                return Err(RuntimeSignal::Unsupported("complex {$expr} interpolation".into()));
            }
            out.push(b[i]);
            i += 1;
        }
        Ok(out)
    }

    fn exec_top(&mut self, stmts: &[Stmt]) -> Result<i32, RuntimeSignal> {
        for s in stmts {
            if let Stmt::FunctionDef(fd) = s {
                let low = fd.name.to_ascii_lowercase();
                if self.functions.contains_key(&low) || is_reserved_builtin(&low) {
                    return Err(RuntimeSignal::Unsupported("duplicate/redeclared function".into()));
                }
                self.functions.insert(low, fd.clone());
            }
        }
        let mut top_vars = std::mem::take(&mut self.globals);
        let scope_id = "{main}".to_string();
        let res = self.exec_block(stmts, &mut top_vars, &scope_id, &HashSet::new());
        self.globals = top_vars;
        match res {
            Ok(()) | Err(RuntimeSignal::Return(_)) => Ok(0),
            Err(RuntimeSignal::Exit(code)) => Ok(code),
            Err(RuntimeSignal::Break(_)) | Err(RuntimeSignal::Continue(_)) => {
                Err(RuntimeSignal::Unsupported("break/continue outside loop".into()))
            }
            Err(e) => Err(e),
        }
    }

    fn exec_block(
        &mut self,
        stmts: &[Stmt],
        vars: &mut HashMap<String, PhpVal>,
        scope_id: &str,
        global_links: &HashSet<String>,
    ) -> Result<(), RuntimeSignal> {
        for s in stmts {
            self.exec_stmt(s, vars, scope_id, global_links)?;
        }
        Ok(())
    }

    fn exec_stmt(
        &mut self,
        stmt: &Stmt,
        vars: &mut HashMap<String, PhpVal>,
        scope_id: &str,
        global_links: &HashSet<String>,
    ) -> Result<(), RuntimeSignal> {
        if self.eval_depth >= 64 {
            return Err(RuntimeSignal::Unsupported("eval depth exceeded".into()));
        }
        self.eval_depth += 1;
        let res = self.exec_stmt_inner(stmt, vars, scope_id, global_links);
        self.eval_depth -= 1;
        res
    }

    fn exec_stmt_inner(
        &mut self,
        stmt: &Stmt,
        vars: &mut HashMap<String, PhpVal>,
        scope_id: &str,
        global_links: &HashSet<String>,
    ) -> Result<(), RuntimeSignal> {
        self.tick()?;
        match stmt {
            Stmt::Nop | Stmt::FunctionDef(_) => Ok(()),
            Stmt::InlineHtml(b) => {
                self.output.extend_from_slice(b);
                Ok(())
            }
            Stmt::Block(list) => self.exec_block(list, vars, scope_id, global_links),
            Stmt::Echo(exprs, line) => {
                self.line = *line;
                for e in exprs {
                    let v = self.eval_expr(e, vars)?;
                    let bytes = v.to_bytes()?;
                    self.output.extend_from_slice(&bytes);
                }
                Ok(())
            }
            Stmt::ExprStmt(expr, line) => {
                self.line = *line;
                if let Expr::Assign { target, op, value, line: aline } = expr {
                    if op == ".=" {
                        if let Expr::Var(vname, _) = target.as_ref() {
                            if matches!(vars.get(vname), Some(PhpVal::Str(_))) {
                                self.line = *aline;
                                let rhs = self.eval_expr(value, vars)?;
                                if let Some(PhpVal::Str(buf)) = vars.get_mut(vname) {
                                    rhs.append_bytes_to(buf)?;
                                    return Ok(());
                                } else {
                                    let prev = vars.get(vname).cloned().ok_or_else(|| {
                                        RuntimeSignal::Unsupported(format!("undefined variable ${}", vname))
                                    })?;
                                    let next = self.eval_binary_op(".", prev, rhs)?;
                                    vars.insert(vname.clone(), next);
                                    return Ok(());
                                }
                            }
                        }
                    }
                }
                let _ = self.eval_expr(expr, vars)?;
                Ok(())
            }
            Stmt::Return(opt, line) => {
                self.line = *line;
                let val = match opt {
                    Some(e) => self.eval_expr(e, vars)?,
                    None => PhpVal::Null,
                };
                Err(RuntimeSignal::Return(val))
            }
            Stmt::Break(n, line) => {
                self.line = *line;
                Err(RuntimeSignal::Break(*n))
            }
            Stmt::Continue(n, line) => {
                self.line = *line;
                Err(RuntimeSignal::Continue(*n))
            }
            Stmt::Global(_) => {
                if self.call_depth > 0 {
                    // Explicit reference aliasing to globals is better handled by full adapter for safety
                    return Err(RuntimeSignal::Unsupported("global aliasing inside function".into()));
                }
                Ok(())
            }
            Stmt::StaticDecl(decls) => {
                for (name, init, line) in decls {
                    let decl_key = format!("{}|{}", scope_id, name);
                    if !self.declared_static_scopes.insert(decl_key.clone()) {
                        let msg = format!(
                            "\nFatal error: Duplicate declaration of static variable ${} in {} on line {}\n",
                            name, self.script_path, line
                        );
                        self.output.extend_from_slice(msg.as_bytes());
                        return Err(RuntimeSignal::Exit(255));
                    }
                    if !self.statics.contains_key(&decl_key) {
                        let val = if let Some(expr) = init {
                            self.eval_expr(expr, vars)?
                        } else {
                            PhpVal::Null
                        };
                        self.statics.insert(decl_key.clone(), val.clone());
                        vars.insert(name.clone(), val);
                    } else if let Some(existing) = self.statics.get(&decl_key) {
                        vars.insert(name.clone(), existing.clone());
                    }
                }
                Ok(())
            }
            Stmt::Unset(items, line) => {
                self.line = *line;
                for item in items {
                    self.unset_target(item, vars)?;
                }
                Ok(())
            }
            Stmt::If { branches, else_branch } => {
                for (cond, body) in branches {
                    let c = self.eval_expr(cond, vars)?;
                    if c.is_truthy() {
                        return self.exec_stmt(body, vars, scope_id, global_links);
                    }
                }
                if let Some(eb) = else_branch {
                    self.exec_stmt(eb, vars, scope_id, global_links)?;
                }
                Ok(())
            }
            Stmt::While { cond, body } => {
                loop {
                    let c = self.eval_expr(cond, vars)?;
                    if !c.is_truthy() {
                        break;
                    }
                    match self.exec_stmt(body, vars, scope_id, global_links) {
                        Ok(()) => {}
                        Err(RuntimeSignal::Continue(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Continue(n - 1)); }
                        }
                        Err(RuntimeSignal::Break(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Break(n - 1)); }
                            break;
                        }
                        Err(e) => return Err(e),
                    }
                }
                Ok(())
            }
            Stmt::DoWhile { body, cond } => {
                loop {
                    match self.exec_stmt(body, vars, scope_id, global_links) {
                        Ok(()) => {}
                        Err(RuntimeSignal::Continue(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Continue(n - 1)); }
                        }
                        Err(RuntimeSignal::Break(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Break(n - 1)); }
                            break;
                        }
                        Err(e) => return Err(e),
                    }
                    if !self.eval_expr(cond, vars)?.is_truthy() {
                        break;
                    }
                }
                Ok(())
            }
            Stmt::For { init, cond, step, body } => {
                for e in init {
                    self.eval_expr(e, vars)?;
                }
                loop {
                    if !cond.is_empty() {
                        let mut last = true;
                        for c in cond {
                            last = self.eval_expr(c, vars)?.is_truthy();
                        }
                        if !last {
                            break;
                        }
                    }
                    match self.exec_stmt(body, vars, scope_id, global_links) {
                        Ok(()) => {}
                        Err(RuntimeSignal::Continue(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Continue(n - 1)); }
                        }
                        Err(RuntimeSignal::Break(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Break(n - 1)); }
                            break;
                        }
                        Err(e) => return Err(e),
                    }
                    for s in step {
                        self.eval_expr(s, vars)?;
                    }
                }
                Ok(())
            }
            Stmt::Foreach { iter, key_var, val_var, body, line } => {
                self.line = *line;
                let arr = match self.eval_expr(iter, vars)? {
                    PhpVal::Array(a) => a,
                    _ => return Err(RuntimeSignal::Unsupported("foreach non-array fallback".into())),
                };
                for (k, v) in &arr.entries {
                    if let Some(kv) = key_var {
                        let kval = match k {
                            ArrayKey::Int(i) => PhpVal::Int(*i),
                            ArrayKey::Str(s) => PhpVal::Str(s.clone()),
                        };
                        vars.insert(kv.clone(), kval);
                    }
                    vars.insert(val_var.clone(), v.clone());
                    match self.exec_stmt(body, vars, scope_id, global_links) {
                        Ok(()) => {}
                        Err(RuntimeSignal::Continue(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Continue(n - 1)); }
                        }
                        Err(RuntimeSignal::Break(n)) => {
                            if n > 1 { return Err(RuntimeSignal::Break(n - 1)); }
                            break;
                        }
                        Err(e) => return Err(e),
                    }
                }
                Ok(())
            }
            Stmt::Switch { subject, cases } => {
                let subj = self.eval_expr(subject, vars)?;
                let mut matched_idx = None;
                let mut default_idx = None;
                for (i, (test, _)) in cases.iter().enumerate() {
                    if let Some(expr) = test {
                        let tv = self.eval_expr(expr, vars)?;
                        if self.loose_eq(&subj, &tv)? {
                            matched_idx = Some(i);
                            break;
                        }
                    } else if default_idx.is_none() {
                        default_idx = Some(i);
                    }
                }
                let start = matched_idx.or(default_idx);
                if let Some(si) = start {
                    for (_, body) in &cases[si..] {
                        match self.exec_block(body, vars, scope_id, global_links) {
                            Ok(()) => {}
                            Err(RuntimeSignal::Break(n)) | Err(RuntimeSignal::Continue(n)) => {
                                if n > 1 { return Err(RuntimeSignal::Break(n - 1)); }
                                break;
                            }
                            Err(e) => return Err(e),
                        }
                    }
                }
                Ok(())
            }
        }
    }

    fn unset_target(&mut self, expr: &Expr, vars: &mut HashMap<String, PhpVal>) -> Result<(), RuntimeSignal> {
        match expr {
            Expr::Var(name, _) => {
                vars.remove(name);
                Ok(())
            }
            Expr::Index { base, key, .. } => {
                let Some(kexpr) = key else {
                    return Err(RuntimeSignal::Unsupported("empty key in unset".into()));
                };
                let kval = self.eval_expr(kexpr, vars)?;
                let ak = to_array_key(&kval)?;
                if let Expr::Var(vname, _) = base.as_ref() {
                    if let Some(PhpVal::Array(arr)) = vars.get_mut(vname) {
                        Rc::make_mut(arr).remove(&ak);
                        return Ok(());
                    }
                }
                Err(RuntimeSignal::Unsupported("nested unset fallback".into()))
            }
            _ => Err(RuntimeSignal::Unsupported("complex unset".into())),
        }
    }

    fn eval_expr(&mut self, expr: &Expr, vars: &mut HashMap<String, PhpVal>) -> Result<PhpVal, RuntimeSignal> {
        if self.eval_depth >= 64 {
            return Err(RuntimeSignal::Unsupported("eval depth exceeded".into()));
        }
        self.eval_depth += 1;
        let res = self.eval_expr_inner(expr, vars);
        self.eval_depth -= 1;
        res
    }

    fn eval_expr_inner(&mut self, expr: &Expr, vars: &mut HashMap<String, PhpVal>) -> Result<PhpVal, RuntimeSignal> {
        self.tick()?;
        match expr {
            Expr::Literal(v) => Ok(v.clone()),
            Expr::DoubleStr(raw, line) => {
                self.line = *line;
                Ok(PhpVal::Str(self.expand_double_string(raw, vars)?))
            }
            Expr::ArrayLit(entries) => {
                let mut arr = PhpArray::new();
                for (kopt, vexpr) in entries {
                    if let Some(kexpr) = kopt {
                        let kv = self.eval_expr(kexpr, vars)?;
                        let ak = to_array_key(&kv)?;
                        let val = self.eval_expr(vexpr, vars)?;
                        arr.set(ak, val);
                    } else {
                        let val = self.eval_expr(vexpr, vars)?;
                        arr.append(val);
                    }
                }
                Ok(PhpVal::Array(Rc::new(arr)))
            }
            Expr::Var(name, line) => {
                self.line = *line;
                vars.get(name).cloned().ok_or_else(|| {
                    RuntimeSignal::Unsupported(format!("undefined variable ${}", name))
                })
            }
            Expr::Const(name, line) => {
                self.line = *line;
                self.resolve_const(name).ok_or_else(|| {
                    RuntimeSignal::Unsupported(format!("undefined constant {}", name))
                })
            }
            Expr::MagicConst(low, line) => match low.as_str() {
                "__file__" => Ok(PhpVal::Str(self.script_path.as_bytes().to_vec())),
                "__dir__" => {
                    let dir = Path::new(&self.script_path)
                        .parent()
                        .map(|p| {
                            let s = p.to_string_lossy().into_owned();
                            if s.is_empty() { ".".to_string() } else { s }
                        })
                        .unwrap_or_else(|| ".".into());
                    Ok(PhpVal::Str(dir.into_bytes()))
                }
                "__line__" => Ok(PhpVal::Int(*line as i64)),
                "__function__" => Ok(PhpVal::Str(self.current_func.as_bytes().to_vec())),
                _ => Err(RuntimeSignal::Unsupported("magic const".into())),
            },
            Expr::Unary { op, arg, line } => {
                self.line = *line;
                if op == "@" {
                    if let Expr::Call { name, args, .. } = arg.as_ref() {
                        if name.eq_ignore_ascii_case("unlink") && args.len() == 1 {
                            let pval = self.eval_expr(&args[0], vars)?;
                            let pbytes = pval.to_bytes()?;
                            let Ok(pstr) = std::str::from_utf8(&pbytes) else {
                                return Err(RuntimeSignal::Unsupported("non-utf8 path".into()));
                            };
                            if pstr.is_empty() || pstr.contains('\0') || pstr.contains("://") {
                                return Err(RuntimeSignal::Unsupported("unlink stream fallback".into()));
                            }
                            let cand = Path::new(pstr);
                            let resolved = if cand.is_absolute() {
                                cand.to_path_buf()
                            } else {
                                std::env::current_dir()
                                    .unwrap_or_else(|_| Path::new(".").to_path_buf())
                                    .join(cand)
                            };
                            return Ok(PhpVal::Bool(std::fs::remove_file(&resolved).is_ok()));
                        }
                    }
                    return Err(RuntimeSignal::Unsupported("error control @".into()));
                }
                let v = self.eval_expr(arg, vars)?;
                match op.as_str() {
                    "!" => Ok(PhpVal::Bool(!v.is_truthy())),
                    "+" => match v.to_number()? {
                        NumVal::Int(i) => Ok(PhpVal::Int(i)),
                        NumVal::Float(f) => Ok(PhpVal::Float(f)),
                    },
                    "-" => match v.to_number()? {
                        NumVal::Int(i) => Ok(if i == i64::MIN {
                            PhpVal::Float(-(i as f64))
                        } else {
                            PhpVal::Int(-i)
                        }),
                        NumVal::Float(f) => Ok(PhpVal::Float(-f)),
                    },
                    "~" => match v {
                        PhpVal::Int(i) => Ok(PhpVal::Int(!i)),
                        PhpVal::Str(s) => Ok(PhpVal::Str(s.into_iter().map(|b| !b).collect())),
                        _ => Err(RuntimeSignal::Unsupported("bitwise not type error".into())),
                    },
                    _ => Err(RuntimeSignal::Unsupported(format!("unary {}", op))),
                }
            }
            Expr::PreIncDec { target, inc, line } => {
                self.line = *line;
                let cur = self.eval_expr(target, vars)?;
                let next = match cur {
                    PhpVal::Int(i) => {
                        if *inc {
                            i.checked_add(1).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((i as f64) + 1.0))
                        } else {
                            i.checked_sub(1).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((i as f64) - 1.0))
                        }
                    }
                    PhpVal::Float(f) => PhpVal::Float(if *inc { f + 1.0 } else { f - 1.0 }),
                    _ => return Err(RuntimeSignal::Unsupported("non-numeric inc/dec".into())),
                };
                self.write_target(target, next.clone(), vars)?;
                Ok(next)
            }
            Expr::PostIncDec { target, inc, line } => {
                self.line = *line;
                let cur = self.eval_expr(target, vars)?;
                let next = match &cur {
                    PhpVal::Int(i) => {
                        if *inc {
                            i.checked_add(1).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((*i as f64) + 1.0))
                        } else {
                            i.checked_sub(1).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((*i as f64) - 1.0))
                        }
                    }
                    PhpVal::Float(f) => PhpVal::Float(if *inc { f + 1.0 } else { f - 1.0 }),
                    _ => return Err(RuntimeSignal::Unsupported("non-numeric inc/dec".into())),
                };
                self.write_target(target, next, vars)?;
                Ok(cur)
            }
            Expr::Binary { op, left, right, line } => {
                self.line = *line;
                if op == "&&" {
                    let l = self.eval_expr(left, vars)?;
                    if !l.is_truthy() {
                        return Ok(PhpVal::Bool(false));
                    }
                    return Ok(PhpVal::Bool(self.eval_expr(right, vars)?.is_truthy()));
                }
                if op == "||" {
                    let l = self.eval_expr(left, vars)?;
                    if l.is_truthy() {
                        return Ok(PhpVal::Bool(true));
                    }
                    return Ok(PhpVal::Bool(self.eval_expr(right, vars)?.is_truthy()));
                }
                if op == "??" {
                    let l = match left.as_ref() {
                        Expr::Var(n, _) => vars.get(n).cloned().unwrap_or(PhpVal::Null),
                        Expr::Index { base, key, .. } => {
                            let Some(ke) = key else {
                                return Err(RuntimeSignal::Unsupported("empty index ??".into()));
                            };
                            let kv = self.eval_expr(ke, vars)?;
                            let ak = to_array_key(&kv)?;
                            match base.as_ref() {
                                Expr::Var(vn, _) => match vars.get(vn) {
                                    Some(PhpVal::Array(a)) => a.get(&ak).cloned().unwrap_or(PhpVal::Null),
                                    _ => PhpVal::Null,
                                },
                                _ => return Err(RuntimeSignal::Unsupported("complex ?? fallback".into())),
                            }
                        }
                        _ => self.eval_expr(left, vars)?,
                    };
                    if !matches!(l, PhpVal::Null) {
                        return Ok(l);
                    }
                    return self.eval_expr(right, vars);
                }

                let lv = self.eval_expr(left, vars)?;
                let rv = self.eval_expr(right, vars)?;
                self.eval_binary_op(op, lv, rv)
            }
            Expr::Ternary { cond, yes, no, line } => {
                self.line = *line;
                let cv = self.eval_expr(cond, vars)?;
                if cv.is_truthy() {
                    match yes {
                        Some(y) => self.eval_expr(y, vars),
                        None => Ok(cv),
                    }
                } else {
                    self.eval_expr(no, vars)
                }
            }
            Expr::Index { base, key, line } => {
                self.line = *line;
                let Some(ke) = key else {
                    return Err(RuntimeSignal::Unsupported("cannot use [] for reading".into()));
                };
                if let Expr::Var(vn, _) = base.as_ref() {
                    let kval = self.eval_expr(ke, vars)?;
                    if let Some(PhpVal::Array(arr)) = vars.get(vn) {
                        let ak = to_array_key(&kval)?;
                        return arr.get(&ak).cloned().ok_or_else(|| {
                            RuntimeSignal::Unsupported("undefined array key warning".into())
                        });
                    }
                    let bval = self.eval_expr(base, vars)?;
                    return match bval {
                        PhpVal::Str(bytes) => {
                            let idx = kval.to_int()?;
                            let resolved = if idx < 0 {
                                (bytes.len() as i64) + idx
                            } else {
                                idx
                            };
                            if resolved < 0 || (resolved as usize) >= bytes.len() {
                                return Err(RuntimeSignal::Unsupported("string offset warning".into()));
                            }
                            Ok(PhpVal::Str(vec![bytes[resolved as usize]]))
                        }
                        _ => Err(RuntimeSignal::Unsupported("index read on non-array".into())),
                    };
                }
                let bval = self.eval_expr(base, vars)?;
                let kval = self.eval_expr(ke, vars)?;
                match bval {
                    PhpVal::Array(arr) => {
                        let ak = to_array_key(&kval)?;
                        arr.get(&ak).cloned().ok_or_else(|| {
                            RuntimeSignal::Unsupported("undefined array key warning".into())
                        })
                    }
                    PhpVal::Str(bytes) => {
                        let idx = kval.to_int()?;
                        let resolved = if idx < 0 {
                            (bytes.len() as i64) + idx
                        } else {
                            idx
                        };
                        if resolved < 0 || (resolved as usize) >= bytes.len() {
                            return Err(RuntimeSignal::Unsupported("string offset warning".into()));
                        }
                        Ok(PhpVal::Str(vec![bytes[resolved as usize]]))
                    }
                    _ => Err(RuntimeSignal::Unsupported("index read on non-array".into())),
                }
            }
            Expr::Assign { target, op, value, line } => {
                self.line = *line;
                if op == "=" {
                    let rhs = self.eval_expr(value, vars)?;
                    self.write_target(target, rhs.clone(), vars)?;
                    return Ok(rhs);
                }
                if op == ".=" {
                    if let Expr::Var(vname, _) = target.as_ref() {
                        if matches!(vars.get(vname), Some(PhpVal::Str(_))) {
                            let rhs = self.eval_expr(value, vars)?;
                            if let Some(PhpVal::Str(buf)) = vars.get_mut(vname) {
                                rhs.append_bytes_to(buf)?;
                                return Ok(PhpVal::Str(buf.clone()));
                            } else {
                                let prev = vars.get(vname).cloned().ok_or_else(|| {
                                    RuntimeSignal::Unsupported(format!("undefined variable ${}", vname))
                                })?;
                                let next = self.eval_binary_op(".", prev, rhs)?;
                                vars.insert(vname.clone(), next.clone());
                                return Ok(next);
                            }
                        }
                    }
                }
                let base_op = op.trim_end_matches('=');
                let prev = self.eval_expr(target, vars)?;
                let rhs = self.eval_expr(value, vars)?;
                let next = self.eval_binary_op(base_op, prev, rhs)?;
                self.write_target(target, next.clone(), vars)?;
                Ok(next)
            }
            Expr::Isset(args) => {
                for a in args {
                    if !self.check_isset(a, vars)? {
                        return Ok(PhpVal::Bool(false));
                    }
                }
                Ok(PhpVal::Bool(true))
            }
            Expr::Empty(arg) => Ok(PhpVal::Bool(!match self.check_isset(arg, vars)? {
                false => false,
                true => self.eval_expr(arg, vars)?.is_truthy(),
            })),
            Expr::Exit(opt_arg, line) => {
                self.line = *line;
                let mut code = 0i32;
                if let Some(arg) = opt_arg {
                    let v = self.eval_expr(arg, vars)?;
                    match v {
                        PhpVal::Int(i) => code = (i as u32 & 0xFF) as i32,
                        PhpVal::Str(b) => self.output.extend_from_slice(&b),
                        PhpVal::Null => return Err(RuntimeSignal::Unsupported("exit(null) deprecation".into())),
                        _ => self.output.extend_from_slice(&v.to_bytes()?),
                    }
                }
                Err(RuntimeSignal::Exit(code))
            }
            Expr::Include(path_expr, line) => {
                self.line = *line;
                if self.call_depth > 0 {
                    return Err(RuntimeSignal::Unsupported("include inside function".into()));
                }
                let pv = self.eval_expr(path_expr, vars)?;
                let pbytes = pv.to_bytes()?;
                let Ok(pstr) = std::str::from_utf8(&pbytes) else {
                    return Err(RuntimeSignal::Unsupported("non-utf8 include path".into()));
                };
                if pstr.is_empty() || pstr.contains('\0') || pstr.contains("://") {
                    return Err(RuntimeSignal::Unsupported("include path fallback".into()));
                }
                let cand = Path::new(pstr);
                let resolved = if cand.is_absolute() {
                    cand.to_path_buf()
                } else {
                    Path::new(&self.script_path)
                        .parent()
                        .filter(|p| !p.as_os_str().is_empty())
                        .unwrap_or_else(|| Path::new("."))
                        .join(cand)
                };
                let Ok(inc_src) = std::fs::read_to_string(&resolved) else {
                    return Err(RuntimeSignal::Unsupported("include read failed".into()));
                };
                let short_open = self
                    .ini
                    .get("short_open_tag")
                    .map(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
                    .unwrap_or(false);
                let inc_tokens = match tokenize(&inc_src, short_open) {
                    LexOutcome::Tokens(t) => t,
                    _ => return Err(RuntimeSignal::Unsupported("include lex fallback".into())),
                };
                let mut inc_parser = Parser::new(&inc_tokens);
                let inc_stmts = inc_parser
                    .parse_program()
                    .map_err(|r| RuntimeSignal::Unsupported(format!("include parse: {}", r)))?;
                for s in &inc_stmts {
                    if let Stmt::FunctionDef(fd) = s {
                        let low = fd.name.to_ascii_lowercase();
                        if self.functions.contains_key(&low) || is_reserved_builtin(&low) {
                            return Err(RuntimeSignal::Unsupported("duplicate/redeclared function in include".into()));
                        }
                        self.functions.insert(low, fd.clone());
                    }
                }
                let old_script_path = std::mem::replace(
                    &mut self.script_path,
                    resolved.to_string_lossy().into_owned(),
                );
                let mut inc_res = Ok(PhpVal::Int(1));
                let inc_globals = HashSet::new();
                for s in &inc_stmts {
                    if let Err(sig) = self.exec_stmt(s, vars, "{main}", &inc_globals) {
                        match sig {
                            RuntimeSignal::Return(v) => {
                                inc_res = Ok(v);
                                break;
                            }
                            other => {
                                inc_res = Err(other);
                                break;
                            }
                        }
                    }
                }
                self.script_path = old_script_path;
                inc_res
            }
            Expr::Call { name, args, line } => {
                self.line = *line;
                let mut evals = Vec::with_capacity(args.len());
                for a in args {
                    evals.push(self.eval_expr(a, vars)?);
                }
                self.call_function(name, evals)
            }
        }
    }

    fn check_isset(&mut self, expr: &Expr, vars: &mut HashMap<String, PhpVal>) -> Result<bool, RuntimeSignal> {
        match expr {
            Expr::Var(name, _) => Ok(matches!(vars.get(name), Some(v) if !matches!(v, PhpVal::Null))),
            Expr::Index { base, key, .. } => {
                let Some(ke) = key else {
                    return Err(RuntimeSignal::Unsupported("empty index in isset".into()));
                };
                if let Expr::Var(vn, _) = base.as_ref() {
                    let kval = self.eval_expr(ke, vars)?;
                    let ak = to_array_key(&kval)?;
                    if let Some(PhpVal::Array(a)) = vars.get(vn) {
                        return Ok(matches!(a.get(&ak), Some(v) if !matches!(v, PhpVal::Null)));
                    }
                    return Ok(false);
                }
                Err(RuntimeSignal::Unsupported("nested isset fallback".into()))
            }
            _ => Err(RuntimeSignal::Unsupported("complex isset fallback".into())),
        }
    }

    fn write_target(
        &mut self,
        target: &Expr,
        val: PhpVal,
        vars: &mut HashMap<String, PhpVal>,
    ) -> Result<(), RuntimeSignal> {
        match target {
            Expr::Var(name, _) => {
                vars.insert(name.clone(), val);
                Ok(())
            }
            Expr::Index { base, key, .. } => {
                let ak = match key {
                    Some(kexpr) => Some(to_array_key(&self.eval_expr(kexpr, vars)?)?),
                    None => None,
                };
                match base.as_ref() {
                    Expr::Var(vname, _) => {
                        let entry = vars
                            .entry(vname.clone())
                            .or_insert_with(|| PhpVal::Array(Rc::new(PhpArray::new())));
                        match entry {
                            PhpVal::Null => {
                                *entry = PhpVal::Array(Rc::new(PhpArray::new()));
                                if let PhpVal::Array(rc) = entry {
                                    let arr = Rc::make_mut(rc);
                                    if let Some(k) = ak { arr.set(k, val); } else { arr.append(val); }
                                }
                                Ok(())
                            }
                            PhpVal::Array(rc) => {
                                let arr = Rc::make_mut(rc);
                                if let Some(k) = ak { arr.set(k, val); } else { arr.append(val); }
                                Ok(())
                            }
                            _ => Err(RuntimeSignal::Unsupported("index assign on non-array".into())),
                        }
                    }
                    _ => Err(RuntimeSignal::Unsupported("nested array write fallback".into())),
                }
            }
            _ => Err(RuntimeSignal::Unsupported("invalid assignment target".into())),
        }
    }

    fn loose_eq(&self, a: &PhpVal, b: &PhpVal) -> Result<bool, RuntimeSignal> {
        match (a, b) {
            (PhpVal::Null, PhpVal::Null) => Ok(true),
            (PhpVal::Null, PhpVal::Array(arr)) | (PhpVal::Array(arr), PhpVal::Null) => {
                Ok(arr.entries.is_empty())
            }
            (PhpVal::Bool(_), _) | (_, PhpVal::Bool(_)) | (PhpVal::Null, _) | (_, PhpVal::Null) => {
                Ok(a.is_truthy() == b.is_truthy())
            }
            (PhpVal::Int(x), PhpVal::Int(y)) => Ok(x == y),
            (PhpVal::Float(x), PhpVal::Float(y)) => Ok(x == y),
            (PhpVal::Int(x), PhpVal::Float(y)) | (PhpVal::Float(y), PhpVal::Int(x)) => {
                Ok((*x as f64) == *y)
            }
            (PhpVal::Str(sa), PhpVal::Str(sb)) => {
                if let (Some(na), Some(nb)) = (parse_numeric_bytes(sa), parse_numeric_bytes(sb)) {
                    return Ok(na.as_f64() == nb.as_f64());
                }
                Ok(sa == sb)
            }
            (PhpVal::Int(i), PhpVal::Str(s)) | (PhpVal::Str(s), PhpVal::Int(i)) => {
                if let Some(NumVal::Int(si)) = parse_numeric_bytes(s) {
                    Ok(*i == si)
                } else {
                    Err(RuntimeSignal::Unsupported("non-strict int/string == fallback".into()))
                }
            }
            (PhpVal::Array(_), _) | (_, PhpVal::Array(_)) => {
                Err(RuntimeSignal::Unsupported("array comparison fallback".into()))
            }
            _ => Err(RuntimeSignal::Unsupported("comparison fallback".into())),
        }
    }

    fn strict_eq(&self, a: &PhpVal, b: &PhpVal) -> bool {
        match (a, b) {
            (PhpVal::Null, PhpVal::Null) => true,
            (PhpVal::Bool(x), PhpVal::Bool(y)) => x == y,
            (PhpVal::Int(x), PhpVal::Int(y)) => x == y,
            (PhpVal::Float(x), PhpVal::Float(y)) => x == y,
            (PhpVal::Str(x), PhpVal::Str(y)) => x == y,
            (PhpVal::Array(x), PhpVal::Array(y)) => {
                x.entries.len() == y.entries.len()
                    && x.entries
                        .iter()
                        .zip(y.entries.iter())
                        .all(|((kx, vx), (ky, vy))| kx == ky && self.strict_eq(vx, vy))
            }
            _ => false,
        }
    }

    fn eval_binary_op(&self, op: &str, l: PhpVal, r: PhpVal) -> Result<PhpVal, RuntimeSignal> {
        match op {
            "." => {
                let mut lb = l.to_bytes()?;
                lb.extend_from_slice(&r.to_bytes()?);
                Ok(PhpVal::Str(lb))
            }
            "===" => Ok(PhpVal::Bool(self.strict_eq(&l, &r))),
            "!==" => Ok(PhpVal::Bool(!self.strict_eq(&l, &r))),
            "==" => Ok(PhpVal::Bool(self.loose_eq(&l, &r)?)),
            "!=" => Ok(PhpVal::Bool(!self.loose_eq(&l, &r)?)),
            "xor" => Ok(PhpVal::Bool(l.is_truthy() ^ r.is_truthy())),
            "+" | "-" | "*" | "**" => {
                let (l, r) = match (op, l, r) {
                    ("+", PhpVal::Array(la), PhpVal::Array(ra)) => {
                        let mut out = (*la).clone();
                        for (k, v) in &ra.entries {
                            if out.get(k).is_none() {
                                out.set(k.clone(), v.clone());
                            }
                        }
                        return Ok(PhpVal::Array(Rc::new(out)));
                    }
                    (_, l, r) => (l, r),
                };
                let nl = l.to_number()?;
                let nr = r.to_number()?;
                match (nl, nr) {
                    (NumVal::Int(a), NumVal::Int(b)) => match op {
                        "+" => Ok(a.checked_add(b).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((a as f64) + (b as f64)))),
                        "-" => Ok(a.checked_sub(b).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((a as f64) - (b as f64)))),
                        "*" => Ok(a.checked_mul(b).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((a as f64) * (b as f64)))),
                        "**" if b >= 0 && b <= 62 => Ok((a).checked_pow(b as u32).map(PhpVal::Int).unwrap_or_else(|| PhpVal::Float((a as f64).powf(b as f64)))),
                        "**" => Ok(PhpVal::Float((a as f64).powf(b as f64))),
                        _ => unreachable!(),
                    },
                    (x, y) => {
                        let a = x.as_f64();
                        let b = y.as_f64();
                        Ok(PhpVal::Float(match op {
                            "+" => a + b,
                            "-" => a - b,
                            "*" => a * b,
                            "**" => a.powf(b),
                            _ => unreachable!(),
                        }))
                    }
                }
            }
            "/" => {
                let a = l.to_number()?;
                let b = r.to_number()?;
                let bf = b.as_f64();
                if bf == 0.0 {
                    return Err(RuntimeSignal::Unsupported("division by zero".into()));
                }
                if let (NumVal::Int(ia), NumVal::Int(ib)) = (a, b) {
                    if !(ia == i64::MIN && ib == -1) && ia % ib == 0 {
                        return Ok(PhpVal::Int(ia / ib));
                    }
                }
                Ok(PhpVal::Float(a.as_f64() / bf))
            }
            "%" => {
                if matches!(l, PhpVal::Float(_)) || matches!(r, PhpVal::Float(_)) {
                    return Err(RuntimeSignal::Unsupported("float modulo warning check".into()));
                }
                let a = l.to_int()?;
                let b = r.to_int()?;
                if b == 0 {
                    return Err(RuntimeSignal::Unsupported("modulo by zero".into()));
                }
                Ok(PhpVal::Int(if b == -1 { 0 } else { a % b }))
            }
            "&" | "|" | "^" | "<<" | ">>" => {
                let (l, r) = match (op, l, r) {
                    ("&" | "|" | "^", PhpVal::Str(sa), PhpVal::Str(sb)) => {
                        let n = sa.len().min(sb.len());
                        let mut out = Vec::with_capacity(n);
                        for i in 0..n {
                            out.push(match op {
                                "&" => sa[i] & sb[i],
                                "|" => sa[i] | sb[i],
                                _ => sa[i] ^ sb[i],
                            });
                        }
                        return Ok(PhpVal::Str(out));
                    }
                    (_, l, r) => (l, r),
                };
                if matches!(l, PhpVal::Float(_)) || matches!(r, PhpVal::Float(_)) {
                    return Err(RuntimeSignal::Unsupported("float bitwise diagnostic check".into()));
                }
                let a = l.to_int()?;
                let b = r.to_int()?;
                match op {
                    "&" => Ok(PhpVal::Int(a & b)),
                    "|" => Ok(PhpVal::Int(a | b)),
                    "^" => Ok(PhpVal::Int(a ^ b)),
                    "<<" => {
                        if b < 0 { return Err(RuntimeSignal::Unsupported("negative shift".into())); }
                        Ok(PhpVal::Int(if b >= 64 { 0 } else { a.wrapping_shl(b as u32) }))
                    }
                    ">>" => {
                        if b < 0 { return Err(RuntimeSignal::Unsupported("negative shift".into())); }
                        Ok(PhpVal::Int(if b >= 64 { if a < 0 { -1 } else { 0 } } else { a >> (b as u32) }))
                    }
                    _ => unreachable!(),
                }
            }
            "<=>" => {
                match (&l, &r) {
                    (PhpVal::Int(a), PhpVal::Int(b)) => Ok(PhpVal::Int(match a.cmp(b) {
                        std::cmp::Ordering::Less => -1,
                        std::cmp::Ordering::Equal => 0,
                        std::cmp::Ordering::Greater => 1,
                    })),
                    (PhpVal::Bool(a), PhpVal::Bool(b)) => Ok(PhpVal::Int(match a.cmp(b) {
                        std::cmp::Ordering::Less => -1,
                        std::cmp::Ordering::Equal => 0,
                        std::cmp::Ordering::Greater => 1,
                    })),
                    (PhpVal::Int(_), PhpVal::Float(_))
                    | (PhpVal::Float(_), PhpVal::Int(_))
                    | (PhpVal::Float(_), PhpVal::Float(_)) => {
                        let af = l.to_number()?.as_f64();
                        let bf = r.to_number()?.as_f64();
                        if af.is_nan() || bf.is_nan() {
                            return Err(RuntimeSignal::Unsupported("nan spaceship fallback".into()));
                        }
                        Ok(PhpVal::Int(if af < bf { -1 } else if af > bf { 1 } else { 0 }))
                    }
                    (PhpVal::Str(sa), PhpVal::Str(sb)) => {
                        if parse_numeric_bytes(sa).is_some() && parse_numeric_bytes(sb).is_some() {
                            return Err(RuntimeSignal::Unsupported("numeric string spaceship".into()));
                        }
                        Ok(PhpVal::Int(match sa.cmp(sb) {
                            std::cmp::Ordering::Less => -1,
                            std::cmp::Ordering::Equal => 0,
                            std::cmp::Ordering::Greater => 1,
                        }))
                    }
                    _ => Err(RuntimeSignal::Unsupported("mixed spaceship fallback".into())),
                }
            }
            "<" | "<=" | ">" | ">=" => {
                if matches!((&l, &r), (PhpVal::Array(_), _) | (_, PhpVal::Array(_))) {
                    return Err(RuntimeSignal::Unsupported("array relational fallback".into()));
                }
                let nl = l.to_number();
                let nr = r.to_number();
                if let (Ok(x), Ok(y)) = (nl, nr) {
                    let ord = match (x, y) {
                        (NumVal::Int(ix), NumVal::Int(iy)) => ix.cmp(&iy),
                        _ => x.as_f64().partial_cmp(&y.as_f64()).unwrap_or(std::cmp::Ordering::Equal),
                    };
                    return Ok(PhpVal::Bool(match op {
                        "<" => ord.is_lt(),
                        "<=" => ord.is_le(),
                        ">" => ord.is_gt(),
                        _ => ord.is_ge(),
                    }));
                }
                if let (PhpVal::Str(sa), PhpVal::Str(sb)) = (l, r) {
                    let ord = sa.cmp(&sb);
                    return Ok(PhpVal::Bool(match op {
                        "<" => ord.is_lt(),
                        "<=" => ord.is_le(),
                        ">" => ord.is_gt(),
                        _ => ord.is_ge(),
                    }));
                }
                Err(RuntimeSignal::Unsupported("mixed relational compare".into()))
            }
            _ => Err(RuntimeSignal::Unsupported(format!("operator {}", op))),
        }
    }

    fn call_function(&mut self, name: &str, args: Vec<PhpVal>) -> Result<PhpVal, RuntimeSignal> {
        if self.call_depth >= 128 {
            return Err(RuntimeSignal::Unsupported("call depth exceeded".into()));
        }
        let low = name.to_ascii_lowercase();
        if let Some(def) = self.functions.get(&low).cloned() {
            return self.invoke_user_func(&def, args);
        }

        match low.as_str() {
            "__internal_print" => {
                let bytes = args.first().ok_or_else(|| RuntimeSignal::Unsupported("print arg".into()))?.to_bytes()?;
                self.output.extend_from_slice(&bytes);
                Ok(PhpVal::Int(1))
            }
            "var_dump" => {
                if args.is_empty() {
                    return Err(RuntimeSignal::Unsupported("var_dump arity".into()));
                }
                for a in args {
                    dump_val(&a, 0, &mut self.output);
                }
                Ok(PhpVal::Null)
            }
            "print_r" => {
                if args.is_empty() || args.len() > 2 {
                    return Err(RuntimeSignal::Unsupported("print_r arity".into()));
                }
                let mut buf = Vec::new();
                print_r_val(&args[0], 0, &mut buf);
                if args.get(1).map(|v| v.is_truthy()).unwrap_or(false) {
                    Ok(PhpVal::Str(buf))
                } else {
                    self.output.extend_from_slice(&buf);
                    Ok(PhpVal::Bool(true))
                }
            }
            "var_export" => {
                if args.is_empty() || args.len() > 2 {
                    return Err(RuntimeSignal::Unsupported("var_export arity".into()));
                }
                let mut buf = Vec::new();
                export_val(&args[0], 0, &mut buf);
                if args.get(1).map(|v| v.is_truthy()).unwrap_or(false) {
                    Ok(PhpVal::Str(buf))
                } else {
                    self.output.extend_from_slice(&buf);
                    Ok(PhpVal::Null)
                }
            }
            "strlen" => {
                let [s] = expect_1(args, "strlen")?;
                Ok(PhpVal::Int(s.to_bytes()?.len() as i64))
            }
            "substr" => {
                if args.len() < 2 || args.len() > 3 {
                    return Err(RuntimeSignal::Unsupported("substr arity".into()));
                }
                let s = args[0].to_bytes()?;
                let n = s.len() as i64;
                let mut start = args[1].to_int()?;
                if start < 0 { start = (n + start).max(0); }
                if start >= n { return Ok(PhpVal::Str(Vec::new())); }
                let mut end = n;
                if args.len() == 3 {
                    let l = args[2].to_int()?;
                    if l >= 0 { end = (start + l).min(n); }
                    else { end = (n + l).max(start); }
                }
                Ok(PhpVal::Str(s[start as usize..end as usize].to_vec()))
            }
            "strpos" => {
                if args.len() < 2 || args.len() > 3 {
                    return Err(RuntimeSignal::Unsupported("strpos arity".into()));
                }
                let hay = args[0].to_bytes()?;
                let needle = args[1].to_bytes()?;
                let mut offset = if args.len() == 3 { args[2].to_int()? } else { 0 };
                if offset < 0 { offset += hay.len() as i64; }
                if offset < 0 || (offset as usize) > hay.len() {
                    return Err(RuntimeSignal::Unsupported("strpos offset out of bounds".into()));
                }
                if needle.is_empty() { return Ok(PhpVal::Int(offset)); }
                let found = hay[offset as usize..]
                    .windows(needle.len())
                    .position(|w| w == needle.as_slice());
                Ok(match found {
                    Some(p) => PhpVal::Int(offset + p as i64),
                    None => PhpVal::Bool(false),
                })
            }
            "str_contains" => {
                let (h, n) = expect_2(args, "str_contains")?;
                let hb = h.to_bytes()?;
                let nb = n.to_bytes()?;
                Ok(PhpVal::Bool(nb.is_empty() || hb.windows(nb.len()).any(|w| w == nb.as_slice())))
            }
            "str_starts_with" => {
                let (h, n) = expect_2(args, "str_starts_with")?;
                Ok(PhpVal::Bool(h.to_bytes()?.starts_with(&n.to_bytes()?)))
            }
            "str_ends_with" => {
                let (h, n) = expect_2(args, "str_ends_with")?;
                Ok(PhpVal::Bool(h.to_bytes()?.ends_with(&n.to_bytes()?)))
            }
            "strtoupper" => {
                let [s] = expect_1(args, "strtoupper")?;
                Ok(PhpVal::Str(s.to_bytes()?.into_iter().map(|b| b.to_ascii_uppercase()).collect()))
            }
            "strtolower" => {
                let [s] = expect_1(args, "strtolower")?;
                Ok(PhpVal::Str(s.to_bytes()?.into_iter().map(|b| b.to_ascii_lowercase()).collect()))
            }
            "strrev" => {
                let [s] = expect_1(args, "strrev")?;
                let mut b = s.to_bytes()?;
                b.reverse();
                Ok(PhpVal::Str(b))
            }
            "ucfirst" => {
                let [s] = expect_1(args, "ucfirst")?;
                let mut b = s.to_bytes()?;
                if let Some(first) = b.first_mut() {
                    *first = first.to_ascii_uppercase();
                }
                Ok(PhpVal::Str(b))
            }
            "lcfirst" => {
                let [s] = expect_1(args, "lcfirst")?;
                let mut b = s.to_bytes()?;
                if let Some(first) = b.first_mut() {
                    *first = first.to_ascii_lowercase();
                }
                Ok(PhpVal::Str(b))
            }
            "str_rot13" => {
                let [s] = expect_1(args, "str_rot13")?;
                let b = s
                    .to_bytes()?
                    .into_iter()
                    .map(|c| match c {
                        b'a'..=b'z' => b'a' + (c - b'a' + 13) % 26,
                        b'A'..=b'Z' => b'A' + (c - b'A' + 13) % 26,
                        _ => c,
                    })
                    .collect();
                Ok(PhpVal::Str(b))
            }
            "array_first" => {
                let [a] = expect_1(args, "array_first")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_first non-array".into()));
                };
                Ok(arr.entries.first().map(|(_, v)| v.clone()).unwrap_or(PhpVal::Null))
            }
            "array_last" => {
                let [a] = expect_1(args, "array_last")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_last non-array".into()));
                };
                Ok(arr.entries.last().map(|(_, v)| v.clone()).unwrap_or(PhpVal::Null))
            }
            "array_key_first" => {
                let [a] = expect_1(args, "array_key_first")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_key_first non-array".into()));
                };
                Ok(match arr.entries.first() {
                    Some((ArrayKey::Int(i), _)) => PhpVal::Int(*i),
                    Some((ArrayKey::Str(s), _)) => PhpVal::Str(s.clone()),
                    None => PhpVal::Null,
                })
            }
            "array_key_last" => {
                let [a] = expect_1(args, "array_key_last")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_key_last non-array".into()));
                };
                Ok(match arr.entries.last() {
                    Some((ArrayKey::Int(i), _)) => PhpVal::Int(*i),
                    Some((ArrayKey::Str(s), _)) => PhpVal::Str(s.clone()),
                    None => PhpVal::Null,
                })
            }
            "array_is_list" => {
                let [a] = expect_1(args, "array_is_list")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_is_list non-array".into()));
                };
                let ok = arr
                    .entries
                    .iter()
                    .enumerate()
                    .all(|(idx, (k, _))| matches!(k, ArrayKey::Int(i) if *i == idx as i64));
                Ok(PhpVal::Bool(ok))
            }
            "trim" | "ltrim" | "rtrim" => {
                if args.len() != 1 {
                    return Err(RuntimeSignal::Unsupported("trim multi-arg fallback".into()));
                }
                let s = args[0].to_bytes()?;
                let is_ws = |b: &u8| matches!(b, b' ' | b'\n' | b'\r' | b'\t' | b'\x0B' | b'\0');
                let mut slice = s.as_slice();
                if low != "rtrim" {
                    while let Some(first) = slice.first() {
                        if is_ws(first) { slice = &slice[1..]; } else { break; }
                    }
                }
                if low != "ltrim" {
                    while let Some(last) = slice.last() {
                        if is_ws(last) { slice = &slice[..slice.len() - 1]; } else { break; }
                    }
                }
                Ok(PhpVal::Str(slice.to_vec()))
            }
            "str_repeat" => {
                let (s, cnt) = expect_2(args, "str_repeat")?;
                let bytes = s.to_bytes()?;
                let times = cnt.to_int()?;
                if times < 0 || times > 1_000_000 {
                    return Err(RuntimeSignal::Unsupported("str_repeat bounds".into()));
                }
                let mut out = Vec::with_capacity(bytes.len() * (times as usize));
                for _ in 0..times {
                    out.extend_from_slice(&bytes);
                }
                Ok(PhpVal::Str(out))
            }
            "str_replace" => {
                if args.len() != 3 {
                    return Err(RuntimeSignal::Unsupported("str_replace 4th arg / arity".into()));
                }
                if matches!(&args[0], PhpVal::Array(_)) || matches!(&args[1], PhpVal::Array(_)) || matches!(&args[2], PhpVal::Array(_)) {
                    return Err(RuntimeSignal::Unsupported("str_replace array args".into()));
                }
                let search = args[0].to_bytes()?;
                let replace = args[1].to_bytes()?;
                let subject = args[2].to_bytes()?;
                if search.is_empty() { return Ok(PhpVal::Str(subject)); }
                let mut out = Vec::new();
                let mut i = 0usize;
                while i + search.len() <= subject.len() {
                    if &subject[i..i + search.len()] == search.as_slice() {
                        out.extend_from_slice(&replace);
                        i += search.len();
                    } else {
                        out.push(subject[i]);
                        i += 1;
                    }
                }
                out.extend_from_slice(&subject[i..]);
                Ok(PhpVal::Str(out))
            }
            "explode" => {
                if args.len() != 2 {
                    return Err(RuntimeSignal::Unsupported("explode 3-arg fallback".into()));
                }
                let sep = args[0].to_bytes()?;
                let str_b = args[1].to_bytes()?;
                if sep.is_empty() {
                    return Err(RuntimeSignal::Unsupported("empty separator ValueError".into()));
                }
                let mut arr = PhpArray::new();
                let mut start = 0usize;
                let mut i = 0usize;
                while i + sep.len() <= str_b.len() {
                    if &str_b[i..i + sep.len()] == sep.as_slice() {
                        arr.append(PhpVal::Str(str_b[start..i].to_vec()));
                        i += sep.len();
                        start = i;
                    } else {
                        i += 1;
                    }
                }
                arr.append(PhpVal::Str(str_b[start..].to_vec()));
                Ok(PhpVal::Array(Rc::new(arr)))
            }
            "implode" => {
                let (glue, pieces) = if args.len() == 1 {
                    (Vec::new(), &args[0])
                } else if args.len() == 2 {
                    (args[0].to_bytes()?, &args[1])
                } else {
                    return Err(RuntimeSignal::Unsupported("implode arity".into()));
                };
                let PhpVal::Array(arr) = pieces else {
                    return Err(RuntimeSignal::Unsupported("implode non-array".into()));
                };
                let mut out = Vec::with_capacity(arr.entries.len().saturating_mul(16));
                for (i, (_, v)) in arr.entries.iter().enumerate() {
                    if i > 0 { out.extend_from_slice(&glue); }
                    v.append_bytes_to(&mut out)?;
                }
                Ok(PhpVal::Str(out))
            }
            "count" | "sizeof" => {
                if args.len() != 1 {
                    return Err(RuntimeSignal::Unsupported("count multi-arg fallback".into()));
                }
                match &args[0] {
                    PhpVal::Array(a) => Ok(PhpVal::Int(a.entries.len() as i64)),
                    _ => Err(RuntimeSignal::Unsupported("count non-array TypeError".into())),
                }
            }
            "is_null" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Null))) }
            "is_bool" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Bool(_)))) }
            "is_int" | "is_long" | "is_integer" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Int(_)))) }
            "is_float" | "is_double" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Float(_)))) }
            "is_string" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Str(_)))) }
            "is_array" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(matches!(a, PhpVal::Array(_)))) }
            "is_scalar" => { let [a] = expect_1(args, &low)?; Ok(PhpVal::Bool(!matches!(a, PhpVal::Null | PhpVal::Array(_)))) }
            "is_numeric" => {
                let [a] = expect_1(args, &low)?;
                let ok = match a {
                    PhpVal::Int(_) | PhpVal::Float(_) => true,
                    PhpVal::Str(b) => parse_numeric_bytes(&b).is_some(),
                    _ => false,
                };
                Ok(PhpVal::Bool(ok))
            }
            "intval" => {
                if args.len() != 1 { return Err(RuntimeSignal::Unsupported("intval base fallback".into())); }
                Ok(PhpVal::Int(args[0].to_int()?))
            }
            "floatval" => {
                let [a] = expect_1(args, &low)?;
                Ok(PhpVal::Float(a.to_number()?.as_f64()))
            }
            "strval" => {
                let [a] = expect_1(args, &low)?;
                Ok(PhpVal::Str(a.to_bytes()?))
            }
            "boolval" => {
                let [a] = expect_1(args, &low)?;
                Ok(PhpVal::Bool(a.is_truthy()))
            }
            "gettype" => {
                let [a] = expect_1(args, &low)?;
                Ok(PhpVal::Str(a.gettype_name().as_bytes().to_vec()))
            }
            "get_debug_type" => {
                let [a] = expect_1(args, &low)?;
                Ok(PhpVal::Str(a.type_name().as_bytes().to_vec()))
            }
            "abs" => {
                let [a] = expect_1(args, &low)?;
                match a.to_number()? {
                    NumVal::Int(i) => Ok(if i == i64::MIN { PhpVal::Float(-(i as f64)) } else { PhpVal::Int(i.abs()) }),
                    NumVal::Float(f) => Ok(PhpVal::Float(f.abs())),
                }
            }
            "min" | "max" => {
                let items = if args.len() == 1 {
                    match &args[0] {
                        PhpVal::Array(a) if !a.entries.is_empty() => a.entries.iter().map(|(_, v)| v.clone()).collect(),
                        _ => return Err(RuntimeSignal::Unsupported("min/max fallback".into())),
                    }
                } else if args.len() >= 2 {
                    args
                } else {
                    return Err(RuntimeSignal::Unsupported("min/max arity".into()));
                };
                let mut best = items[0].clone();
                for cand in items.into_iter().skip(1) {
                    let lnum = best.to_number()?.as_f64();
                    let rnum = cand.to_number()?.as_f64();
                    let better = if low == "min" { rnum < lnum } else { rnum > lnum };
                    if better { best = cand; }
                }
                Ok(best)
            }
            "pow" => {
                let (a, b) = expect_2(args, "pow")?;
                self.eval_binary_op("**", a, b)
            }
            "sqrt" => {
                let [a] = expect_1(args, "sqrt")?;
                Ok(PhpVal::Float(a.to_number()?.as_f64().sqrt()))
            }
            "intdiv" => {
                let (a, b) = expect_2(args, "intdiv")?;
                let ia = a.to_int()?;
                let ib = b.to_int()?;
                if ib == 0 || (ia == i64::MIN && ib == -1) {
                    return Err(RuntimeSignal::Unsupported("intdiv error fallback".into()));
                }
                Ok(PhpVal::Int(ia / ib))
            }
            "fdiv" => {
                let (a, b) = expect_2(args, "fdiv")?;
                Ok(PhpVal::Float(a.to_number()?.as_f64() / b.to_number()?.as_f64()))
            }
            "floor" => { let [a] = expect_1(args, "floor")?; Ok(PhpVal::Float(a.to_number()?.as_f64().floor())) }
            "ceil" => { let [a] = expect_1(args, "ceil")?; Ok(PhpVal::Float(a.to_number()?.as_f64().ceil())) }
            "round" => {
                if args.len() != 1 { return Err(RuntimeSignal::Unsupported("round precision fallback".into())); }
                Ok(PhpVal::Float(args[0].to_number()?.as_f64().round()))
            }
            "md5" => {
                if args.is_empty() || args.len() > 2 { return Err(RuntimeSignal::Unsupported("md5 arity".into())); }
                let raw = args.get(1).map(|v| v.is_truthy()).unwrap_or(false);
                let digest = crate::compute_md5(&args[0].to_bytes()?);
                Ok(PhpVal::Str(if raw { digest.to_vec() } else { crate::to_hex_lower(&digest) }))
            }
            "sha1" => {
                if args.is_empty() || args.len() > 2 { return Err(RuntimeSignal::Unsupported("sha1 arity".into())); }
                let raw = args.get(1).map(|v| v.is_truthy()).unwrap_or(false);
                let digest = crate::compute_sha1(&args[0].to_bytes()?);
                Ok(PhpVal::Str(if raw { digest.to_vec() } else { crate::to_hex_lower(&digest) }))
            }
            "crc32" => {
                let [a] = expect_1(args, "crc32")?;
                Ok(PhpVal::Int(crate::compute_crc32(&a.to_bytes()?) as i64))
            }
            "levenshtein" => {
                if args.len() != 2 { return Err(RuntimeSignal::Unsupported("levenshtein cost fallback".into())); }
                Ok(PhpVal::Int(crate::compute_levenshtein(&args[0].to_bytes()?, &args[1].to_bytes()?)))
            }
            "ord" => {
                let [a] = expect_1(args, "ord")?;
                let b = a.to_bytes()?;
                Ok(PhpVal::Int(b.first().copied().unwrap_or(0) as i64))
            }
            "chr" => {
                let [a] = expect_1(args, "chr")?;
                Ok(PhpVal::Str(vec![(a.to_int()? & 0xFF) as u8]))
            }
            "bin2hex" => {
                let [a] = expect_1(args, "bin2hex")?;
                Ok(PhpVal::Str(crate::to_hex_lower(&a.to_bytes()?)))
            }
            "hex2bin" => {
                let [a] = expect_1(args, "hex2bin")?;
                let bytes = a.to_bytes()?;
                if bytes.len() % 2 != 0 {
                    return Err(RuntimeSignal::Unsupported("hex2bin odd length warning".into()));
                }
                let mut out = Vec::with_capacity(bytes.len() / 2);
                for pair in bytes.chunks_exact(2) {
                    let h = (pair[0] as char).to_digit(16);
                    let l = (pair[1] as char).to_digit(16);
                    match (h, l) {
                        (Some(hi), Some(lo)) => out.push(((hi << 4) | lo) as u8),
                        _ => return Err(RuntimeSignal::Unsupported("hex2bin invalid hex".into())),
                    }
                }
                Ok(PhpVal::Str(out))
            }
            "base64_encode" => {
                let [a] = expect_1(args, "base64_encode")?;
                Ok(PhpVal::Str(b64_encode(&a.to_bytes()?)))
            }
            "base64_decode" => {
                if args.len() != 1 { return Err(RuntimeSignal::Unsupported("base64_decode strict fallback".into())); }
                let b = args[0].to_bytes()?;
                b64_decode(&b).map(PhpVal::Str).ok_or_else(|| RuntimeSignal::Unsupported("base64 invalid".into()))
            }
            "array_keys" => {
                if args.len() != 1 { return Err(RuntimeSignal::Unsupported("array_keys filter fallback".into())); }
                let PhpVal::Array(arr) = &args[0] else {
                    return Err(RuntimeSignal::Unsupported("array_keys non-array".into()));
                };
                let mut out = PhpArray::new();
                for (k, _) in &arr.entries {
                    out.append(match k {
                        ArrayKey::Int(i) => PhpVal::Int(*i),
                        ArrayKey::Str(s) => PhpVal::Str(s.clone()),
                    });
                }
                Ok(PhpVal::Array(Rc::new(out)))
            }
            "array_values" => {
                let [a] = expect_1(args, "array_values")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_values non-array".into()));
                };
                let mut out = PhpArray::with_capacity(arr.entries.len());
                for (_, v) in &arr.entries {
                    out.append(v.clone());
                }
                Ok(PhpVal::Array(Rc::new(out)))
            }
            "array_sum" => {
                let [a] = expect_1(args, "array_sum")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_sum non-array".into()));
                };
                let mut is_float = false;
                let mut isum: i64 = 0;
                let mut fsum: f64 = 0.0;
                for (_, v) in &arr.entries {
                    match v.to_number()? {
                        NumVal::Int(i) => {
                            if !is_float {
                                if let Some(s) = isum.checked_add(i) {
                                    isum = s;
                                } else {
                                    is_float = true;
                                    fsum = (isum as f64) + (i as f64);
                                }
                            } else {
                                fsum += i as f64;
                            }
                        }
                        NumVal::Float(f) => {
                            if !is_float {
                                is_float = true;
                                fsum = isum as f64;
                            }
                            fsum += f;
                        }
                    }
                }
                Ok(if is_float { PhpVal::Float(fsum) } else { PhpVal::Int(isum) })
            }
            "array_product" => {
                let [a] = expect_1(args, "array_product")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_product non-array".into()));
                };
                let mut is_float = false;
                let mut iprod: i64 = 1;
                let mut fprod: f64 = 1.0;
                for (_, v) in &arr.entries {
                    match v.to_number()? {
                        NumVal::Int(i) => {
                            if !is_float {
                                if let Some(p) = iprod.checked_mul(i) {
                                    iprod = p;
                                } else {
                                    is_float = true;
                                    fprod = (iprod as f64) * (i as f64);
                                }
                            } else {
                                fprod *= i as f64;
                            }
                        }
                        NumVal::Float(f) => {
                            if !is_float {
                                is_float = true;
                                fprod = iprod as f64;
                            }
                            fprod *= f;
                        }
                    }
                }
                Ok(if is_float { PhpVal::Float(fprod) } else { PhpVal::Int(iprod) })
            }
            "array_merge" => {
                let mut out = PhpArray::new();
                for arg in args {
                    let PhpVal::Array(a) = arg else {
                        return Err(RuntimeSignal::Unsupported("array_merge non-array".into()));
                    };
                    for (k, v) in &a.entries {
                        match k {
                            ArrayKey::Int(_) => out.append(v.clone()),
                            ArrayKey::Str(s) => out.set(ArrayKey::Str(s.clone()), v.clone()),
                        }
                    }
                }
                Ok(PhpVal::Array(Rc::new(out)))
            }
            "array_reverse" => {
                if args.is_empty() || args.len() > 2 {
                    return Err(RuntimeSignal::Unsupported("array_reverse arity".into()));
                }
                let preserve = args.get(1).map(|v| v.is_truthy()).unwrap_or(false);
                let PhpVal::Array(a_rc) = &args[0] else {
                    return Err(RuntimeSignal::Unsupported("array_reverse non-array".into()));
                };
                let mut a = (**a_rc).clone();
                a.entries.reverse();
                a.is_packed = false;
                if preserve {
                    Ok(PhpVal::Array(Rc::new(a)))
                } else {
                    let mut out = PhpArray::with_capacity(a.entries.len());
                    for (k, v) in a.entries {
                        match k {
                            ArrayKey::Int(_) => out.append(v),
                            ArrayKey::Str(s) => out.set(ArrayKey::Str(s), v),
                        }
                    }
                    Ok(PhpVal::Array(Rc::new(out)))
                }
            }
            "array_slice" => {
                if args.len() < 2 || args.len() > 4 {
                    return Err(RuntimeSignal::Unsupported("array_slice arity".into()));
                }
                let PhpVal::Array(a) = &args[0] else {
                    return Err(RuntimeSignal::Unsupported("array_slice non-array".into()));
                };
                let n = a.entries.len() as i64;
                let mut offset = args[1].to_int()?;
                if offset < 0 { offset = (n + offset).max(0); }
                if offset >= n { return Ok(PhpVal::Array(Rc::new(PhpArray::new()))); }
                let mut end = n;
                if args.len() >= 3 && !matches!(args[2], PhpVal::Null) {
                    let l = args[2].to_int()?;
                    if l >= 0 { end = (offset + l).min(n); }
                    else { end = (n + l).max(offset); }
                }
                let preserve = args.get(3).map(|v| v.is_truthy()).unwrap_or(false);
                let mut out = PhpArray::new();
                for (k, v) in &a.entries[offset as usize..end as usize] {
                    match k {
                        ArrayKey::Int(i) if preserve => out.set(ArrayKey::Int(*i), v.clone()),
                        ArrayKey::Int(_) => out.append(v.clone()),
                        ArrayKey::Str(s) => out.set(ArrayKey::Str(s.clone()), v.clone()),
                    }
                }
                Ok(PhpVal::Array(Rc::new(out)))
            }
            "in_array" => {
                if args.len() < 2 || args.len() > 3 {
                    return Err(RuntimeSignal::Unsupported("in_array arity".into()));
                }
                let strict = args.get(2).map(|v| v.is_truthy()).unwrap_or(false);
                let PhpVal::Array(a) = &args[1] else {
                    return Err(RuntimeSignal::Unsupported("in_array non-array".into()));
                };
                for (_, v) in &a.entries {
                    let hit = if strict { self.strict_eq(&args[0], v) } else { self.loose_eq(&args[0], v)? };
                    if hit { return Ok(PhpVal::Bool(true)); }
                }
                Ok(PhpVal::Bool(false))
            }
            "array_key_exists" => {
                let (k, a) = expect_2(args, "array_key_exists")?;
                let PhpVal::Array(arr) = a else {
                    return Err(RuntimeSignal::Unsupported("array_key_exists non-array".into()));
                };
                let ak = match k {
                    PhpVal::Null => ArrayKey::Str(Vec::new()),
                    other => to_array_key(&other)?,
                };
                Ok(PhpVal::Bool(arr.get(&ak).is_some()))
            }
            "array_fill" => {
                if args.len() != 3 {
                    return Err(RuntimeSignal::Unsupported("array_fill arity".into()));
                }
                let start = args[0].to_int()?;
                let count = args[1].to_int()?;
                if count < 0 || count > 1_000_000 {
                    return Err(RuntimeSignal::Unsupported("array_fill bounds".into()));
                }
                if count == 0 {
                    return Ok(PhpVal::Array(Rc::new(PhpArray::new())));
                }
                let val = args[2].clone();
                let mut arr = PhpArray::with_capacity(count as usize);
                if start >= 0 {
                    for i in 0..count {
                        arr.entries.push((ArrayKey::Int(start + i), val.clone()));
                    }
                    arr.next_index = start.saturating_add(count);
                    arr.is_packed = start == 0;
                } else {
                    arr.entries.push((ArrayKey::Int(start), val.clone()));
                    for i in 1..count {
                        arr.entries.push((ArrayKey::Int(i - 1), val.clone()));
                    }
                    arr.next_index = (count - 1).max(0);
                    arr.is_packed = false;
                }
                Ok(PhpVal::Array(Rc::new(arr)))
            }
            "range" => {
                if args.len() != 2 {
                    return Err(RuntimeSignal::Unsupported("range step/char fallback".into()));
                }
                let (PhpVal::Int(s), PhpVal::Int(e)) = (&args[0], &args[1]) else {
                    return Err(RuntimeSignal::Unsupported("range non-int fallback".into()));
                };
                let count = (e - s).abs() + 1;
                if count > 100_000 {
                    return Err(RuntimeSignal::Unsupported("range large".into()));
                }
                let mut out = PhpArray::with_capacity(count as usize);
                if s <= e {
                    for x in *s..=*e { out.append(PhpVal::Int(x)); }
                } else {
                    for x in (*e..=*s).rev() { out.append(PhpVal::Int(x)); }
                }
                Ok(PhpVal::Array(Rc::new(out)))
            }
            "define" => {
                let (n, v) = expect_2(args, "define")?;
                let cname = String::from_utf8_lossy(&n.to_bytes()?).into_owned();
                if cname.contains("::") || self.consts.contains_key(&cname) {
                    return Err(RuntimeSignal::Unsupported("define duplicate/class".into()));
                }
                self.consts.insert(cname, v);
                Ok(PhpVal::Bool(true))
            }
            "defined" => {
                let [n] = expect_1(args, "defined")?;
                let cname = String::from_utf8_lossy(&n.to_bytes()?).into_owned();
                if cname.contains("::") {
                    return Err(RuntimeSignal::Unsupported("defined(::)".into()));
                }
                if cname.starts_with("SODIUM_") || cname.starts_with("PASSWORD_") || cname.starts_with("CURL") || cname.starts_with("UPLOAD_ERR_") {
                    return Err(RuntimeSignal::Unsupported("defined_ext_const".into()));
                }
                Ok(PhpVal::Bool(self.resolve_const(&cname).is_some()))
            }
            "constant" => {
                let [n] = expect_1(args, "constant")?;
                let cname = String::from_utf8_lossy(&n.to_bytes()?).into_owned();
                self.resolve_const(&cname).ok_or_else(|| RuntimeSignal::Unsupported("undefined constant".into()))
            }
            "function_exists" => {
                let [n] = expect_1(args, "function_exists")?;
                let fn_low = String::from_utf8_lossy(&n.to_bytes()?).to_ascii_lowercase();
                let is_rl = matches!(
                    fn_low.as_str(),
                    "readline"
                        | "readline_info"
                        | "readline_add_history"
                        | "readline_clear_history"
                        | "readline_list_history"
                        | "readline_read_history"
                        | "readline_write_history"
                        | "readline_completion_function"
                        | "readline_callback_handler_install"
                        | "readline_callback_read_char"
                        | "readline_callback_handler_remove"
                        | "readline_redisplay"
                        | "readline_on_new_line"
                );
                let is_mb = matches!(
                    fn_low.as_str(),
                    "mb_convert_encoding" | "mb_strlen" | "mb_substr" | "mb_strcut"
                        | "mb_strpos" | "mb_strrpos" | "mb_stripos" | "mb_strripos"
                        | "mb_strstr" | "mb_stristr" | "mb_strrchr" | "mb_strrichr"
                        | "mb_substr_count" | "mb_str_split" | "mb_strwidth" | "mb_strimwidth"
                        | "mb_str_pad" | "mb_trim" | "mb_ltrim" | "mb_rtrim"
                        | "mb_ucfirst" | "mb_lcfirst" | "mb_ord" | "mb_chr" | "mb_scrub"
                        | "mb_check_encoding" | "mb_convert_case" | "mb_strtoupper" | "mb_strtolower"
                        | "mb_convert_kana" | "mb_convert_variables" | "mb_detect_encoding" | "mb_detect_order"
                        | "mb_internal_encoding" | "mb_substitute_character" | "mb_language"
                        | "mb_http_input" | "mb_http_output" | "mb_get_info" | "mb_list_encodings"
                        | "mb_encoding_aliases" | "mb_preferred_mime_name"
                        | "mb_encode_numericentity" | "mb_decode_numericentity"
                        | "mb_encode_mimeheader" | "mb_decode_mimeheader"
                        | "mb_parse_str" | "mb_output_handler" | "mb_send_mail"
                        | "mb_regex_encoding" | "mb_regex_set_options"
                        | "mb_ereg" | "mb_eregi" | "mb_ereg_match"
                        | "mb_ereg_replace" | "mb_eregi_replace" | "mb_ereg_replace_callback" | "mb_split"
                        | "mb_ereg_search" | "mb_ereg_search_init" | "mb_ereg_search_pos"
                        | "mb_ereg_search_regs" | "mb_ereg_search_getpos" | "mb_ereg_search_setpos"
                        | "mb_ereg_search_getregs"
                );
                let is_std_extra = matches!(
                    fn_low.as_str(),
                    "shuffle" | "unpack" | "stream_set_blocking" | "stream_socket_server" | "stream_socket_pair" | "stream_socket_client"
                );
                let is_exif = matches!(
                    fn_low.as_str(),
                    "exif_read_data" | "exif_thumbnail" | "exif_imagetype" | "exif_tagname"
                );
                let is_fileinfo = matches!(
                    fn_low.as_str(),
                    "finfo_open" | "finfo_close" | "finfo_set_flags" | "finfo_file" | "finfo_buffer" | "mime_content_type"
                );
                let is_gettext = matches!(
                    fn_low.as_str(),
                    "textdomain" | "gettext" | "_" | "dgettext" | "dcgettext" | "bindtextdomain" | "ngettext" | "dngettext" | "dcngettext" | "bind_textdomain_codeset"
                );
                let is_shmop = matches!(
                    fn_low.as_str(),
                    "shmop_open" | "shmop_read" | "shmop_close" | "shmop_size" | "shmop_write" | "shmop_delete" | "ftok"
                );
                let is_dba = matches!(
                    fn_low.as_str(),
                    "dba_open" | "dba_popen" | "dba_close" | "dba_exists" | "dba_fetch" | "dba_insert" | "dba_replace" | "dba_delete" | "dba_firstkey" | "dba_nextkey" | "dba_key_split" | "dba_handlers" | "dba_list" | "dba_optimize" | "dba_sync"
                );
                let is_sysv = matches!(
                    fn_low.as_str(),
                    "sem_get" | "sem_acquire" | "sem_release" | "sem_remove" | "msg_get_queue" | "msg_send" | "msg_receive" | "msg_remove_queue" | "msg_stat_queue" | "msg_set_queue" | "msg_queue_exists" | "shm_attach" | "shm_detach" | "shm_has_var" | "shm_put_var" | "shm_get_var" | "shm_remove_var" | "shm_remove" | "getmyuid" | "getmygid" | "getmypid"
                );
                let is_posix = matches!(
                    fn_low.as_str(),
                    "posix_access" | "posix_ctermid" | "posix_eaccess" | "posix_errno" | "posix_fpathconf" | "posix_get_last_error" | "posix_getcwd" | "posix_getegid" | "posix_geteuid" | "posix_getgid" | "posix_getgrgid" | "posix_getgrnam" | "posix_getgroups" | "posix_getlogin" | "posix_getpgid" | "posix_getpgrp" | "posix_getpid" | "posix_getppid" | "posix_getpwnam" | "posix_getpwuid" | "posix_getrlimit" | "posix_getsid" | "posix_getuid" | "posix_initgroups" | "posix_isatty" | "posix_kill" | "posix_mkfifo" | "posix_mknod" | "posix_pathconf" | "posix_setegid" | "posix_seteuid" | "posix_setgid" | "posix_setpgid" | "posix_setrlimit" | "posix_setsid" | "posix_setuid" | "posix_strerror" | "posix_sysconf" | "posix_times" | "posix_ttyname" | "posix_uname"
                );
                let is_sockets = matches!(
                    fn_low.as_str(),
                    "socket_select" | "socket_create_listen" | "socket_accept" | "socket_set_nonblock" | "socket_set_block" | "socket_listen" | "socket_close" | "socket_write" | "socket_read" | "socket_getsockname" | "socket_getpeername" | "socket_create" | "socket_connect" | "socket_strerror" | "socket_bind" | "socket_recv" | "socket_send" | "socket_recvfrom" | "socket_sendto" | "socket_get_option" | "socket_getopt" | "socket_set_option" | "socket_setopt" | "socket_create_pair" | "socket_shutdown" | "socket_last_error" | "socket_clear_error" | "socket_import_stream" | "socket_export_stream" | "socket_sendmsg" | "socket_recvmsg" | "socket_cmsg_space" | "socket_addrinfo_lookup" | "socket_addrinfo_connect" | "socket_addrinfo_bind" | "socket_addrinfo_explain" | "socket_wsaprotocol_info_export" | "socket_wsaprotocol_info_import" | "socket_wsaprotocol_info_release"
                );
                let is_tidy = matches!(
                    fn_low.as_str(),
                    "tidy_parse_string" | "tidy_get_error_buffer" | "tidy_get_output" | "tidy_parse_file" | "tidy_clean_repair" | "tidy_repair_string" | "tidy_repair_file" | "tidy_diagnose" | "tidy_get_release" | "tidy_get_opt_doc" | "tidy_get_config" | "tidy_get_status" | "tidy_get_html_ver" | "tidy_is_xhtml" | "tidy_is_xml" | "tidy_error_count" | "tidy_warning_count" | "tidy_access_count" | "tidy_config_count" | "tidy_getopt" | "tidy_get_root" | "tidy_get_html" | "tidy_get_head" | "tidy_get_body" | "ob_tidyhandler"
                );
                let is_enchant = matches!(
                    fn_low.as_str(),
                    "enchant_broker_init" | "enchant_broker_free" | "enchant_broker_get_error" | "enchant_broker_set_dict_path" | "enchant_broker_get_dict_path" | "enchant_broker_list_dicts" | "enchant_broker_request_dict" | "enchant_broker_request_pwl_dict" | "enchant_broker_free_dict" | "enchant_broker_dict_exists" | "enchant_broker_set_ordering" | "enchant_broker_describe" | "enchant_dict_quick_check" | "enchant_dict_check" | "enchant_dict_suggest" | "enchant_dict_add" | "enchant_dict_remove" | "enchant_dict_add_to_personal" | "enchant_dict_add_to_session" | "enchant_dict_remove_from_session" | "enchant_dict_is_added" | "enchant_dict_is_in_session" | "enchant_dict_store_replacement" | "enchant_dict_get_error" | "enchant_dict_describe"
                );
                let is_gd = matches!(
                    fn_low.as_str(),
                    "gd_info" | "imageloadfont" | "imagesetstyle" | "imagecreatetruecolor" | "imageistruecolor" | "imagetruecolortopalette" | "imagepalettetotruecolor" | "imagecolormatch" | "imagesetthickness" | "imagefilledellipse" | "imagefilledarc" | "imagealphablending" | "imagesavealpha" | "imagelayereffect" | "imagecolorallocatealpha" | "imagecolorresolvealpha" | "imagecolorclosestalpha" | "imagecolorexactalpha" | "imagecopyresampled" | "imagegrabwindow" | "imagegrabscreen" | "imagerotate" | "imagesettile" | "imagesetbrush" | "imagecreate" | "imagetypes" | "imagecreatefromstring" | "imagecreatefromgif" | "imagecreatefromjpeg" | "imagecreatefrompng" | "imagecreatefromxbm" | "imagecreatefromxpm" | "imagecreatefromwbmp" | "imagecreatefromgd" | "imagecreatefromgd2" | "imagecreatefromgd2part" | "imagecreatefrombmp" | "imagecreatefromtga" | "imagexbm" | "imagegif" | "imagepng" | "imagejpeg" | "imagewbmp" | "imagegd" | "imagegd2" | "imagebmp" | "imagedestroy" | "imagecolorallocate" | "imagepalettecopy" | "imagecolorat" | "imagecolorclosest" | "imagecolorclosesthwb" | "imagecolordeallocate" | "imagecolorresolve" | "imagecolorexact" | "imagecolorset" | "imagecolorsforindex" | "imagegammacorrect" | "imagesetpixel" | "imageline" | "imagedashedline" | "imagerectangle" | "imagefilledrectangle" | "imagearc" | "imageellipse" | "imagefilltoborder" | "imagefill" | "imagecolorstotal" | "imagecolortransparent" | "imageinterlace" | "imagepolygon" | "imageopenpolygon" | "imagefilledpolygon" | "imagefontwidth" | "imagefontheight" | "imagechar" | "imagecharup" | "imagestring" | "imagestringup" | "imagecopy" | "imagecopymerge" | "imagecopymergegray" | "imagecopyresized" | "imagesx" | "imagesy" | "imagesetclip" | "imagegetclip" | "imageftbbox" | "imagefttext" | "imagettfbbox" | "imagettftext" | "imagefilter" | "imageconvolution" | "imageflip" | "imageantialias" | "imagecrop" | "imagecropauto" | "imagescale" | "imageaffine" | "imageaffinematrixget" | "imageaffinematrixconcat" | "imagegetinterpolation" | "imagesetinterpolation" | "imageresolution" | "getimagesizefromstring"
                );
                let is_sodium = matches!(
                    fn_low.as_str(),
                    "sodium_crypto_aead_aes256gcm_is_available" | "sodium_crypto_aead_aes256gcm_decrypt" | "sodium_crypto_aead_aes256gcm_encrypt" | "sodium_crypto_aead_aes256gcm_keygen" | "sodium_crypto_aead_aegis128l_decrypt" | "sodium_crypto_aead_aegis128l_encrypt" | "sodium_crypto_aead_aegis128l_keygen" | "sodium_crypto_aead_aegis256_decrypt" | "sodium_crypto_aead_aegis256_encrypt" | "sodium_crypto_aead_aegis256_keygen" | "sodium_crypto_aead_chacha20poly1305_decrypt" | "sodium_crypto_aead_chacha20poly1305_encrypt" | "sodium_crypto_aead_chacha20poly1305_keygen" | "sodium_crypto_aead_chacha20poly1305_ietf_decrypt" | "sodium_crypto_aead_chacha20poly1305_ietf_encrypt" | "sodium_crypto_aead_chacha20poly1305_ietf_keygen" | "sodium_crypto_aead_xchacha20poly1305_ietf_decrypt" | "sodium_crypto_aead_xchacha20poly1305_ietf_keygen" | "sodium_crypto_aead_xchacha20poly1305_ietf_encrypt" | "sodium_crypto_auth" | "sodium_crypto_auth_keygen" | "sodium_crypto_auth_verify" | "sodium_crypto_box" | "sodium_crypto_box_keypair" | "sodium_crypto_box_seed_keypair" | "sodium_crypto_box_keypair_from_secretkey_and_publickey" | "sodium_crypto_box_open" | "sodium_crypto_box_publickey" | "sodium_crypto_box_publickey_from_secretkey" | "sodium_crypto_box_seal" | "sodium_crypto_box_seal_open" | "sodium_crypto_box_secretkey" | "sodium_crypto_core_ristretto255_add" | "sodium_crypto_core_ristretto255_from_hash" | "sodium_crypto_core_ristretto255_is_valid_point" | "sodium_crypto_core_ristretto255_random" | "sodium_crypto_core_ristretto255_scalar_add" | "sodium_crypto_core_ristretto255_scalar_complement" | "sodium_crypto_core_ristretto255_scalar_invert" | "sodium_crypto_core_ristretto255_scalar_mul" | "sodium_crypto_core_ristretto255_scalar_negate" | "sodium_crypto_core_ristretto255_scalar_random" | "sodium_crypto_core_ristretto255_scalar_reduce" | "sodium_crypto_core_ristretto255_scalar_sub" | "sodium_crypto_core_ristretto255_sub" | "sodium_crypto_kx_keypair" | "sodium_crypto_kx_publickey" | "sodium_crypto_kx_secretkey" | "sodium_crypto_kx_seed_keypair" | "sodium_crypto_kx_client_session_keys" | "sodium_crypto_kx_server_session_keys" | "sodium_crypto_generichash" | "sodium_crypto_generichash_keygen" | "sodium_crypto_generichash_init" | "sodium_crypto_generichash_update" | "sodium_crypto_generichash_final" | "sodium_crypto_kdf_derive_from_key" | "sodium_crypto_kdf_keygen" | "sodium_crypto_pwhash" | "sodium_crypto_pwhash_str" | "sodium_crypto_pwhash_str_verify" | "sodium_crypto_pwhash_str_needs_rehash" | "sodium_crypto_pwhash_scryptsalsa208sha256" | "sodium_crypto_pwhash_scryptsalsa208sha256_str" | "sodium_crypto_pwhash_scryptsalsa208sha256_str_verify" | "sodium_crypto_scalarmult" | "sodium_crypto_scalarmult_ristretto255" | "sodium_crypto_scalarmult_ristretto255_base" | "sodium_crypto_secretbox" | "sodium_crypto_secretbox_keygen" | "sodium_crypto_secretbox_open" | "sodium_crypto_secretstream_xchacha20poly1305_keygen" | "sodium_crypto_secretstream_xchacha20poly1305_init_push" | "sodium_crypto_secretstream_xchacha20poly1305_push" | "sodium_crypto_secretstream_xchacha20poly1305_init_pull" | "sodium_crypto_secretstream_xchacha20poly1305_pull" | "sodium_crypto_secretstream_xchacha20poly1305_rekey" | "sodium_crypto_shorthash" | "sodium_crypto_shorthash_keygen" | "sodium_crypto_sign" | "sodium_crypto_sign_detached" | "sodium_crypto_sign_ed25519_pk_to_curve25519" | "sodium_crypto_sign_ed25519_sk_to_curve25519" | "sodium_crypto_sign_keypair" | "sodium_crypto_sign_keypair_from_secretkey_and_publickey" | "sodium_crypto_sign_open" | "sodium_crypto_sign_publickey" | "sodium_crypto_sign_secretkey" | "sodium_crypto_sign_publickey_from_secretkey" | "sodium_crypto_sign_seed_keypair" | "sodium_crypto_sign_verify_detached" | "sodium_crypto_stream" | "sodium_crypto_stream_keygen" | "sodium_crypto_stream_xor" | "sodium_crypto_stream_xchacha20" | "sodium_crypto_stream_xchacha20_keygen" | "sodium_crypto_stream_xchacha20_xor" | "sodium_crypto_stream_xchacha20_xor_ic" | "sodium_add" | "sodium_compare" | "sodium_increment" | "sodium_memcmp" | "sodium_memzero" | "sodium_pad" | "sodium_unpad" | "sodium_bin2hex" | "sodium_hex2bin" | "sodium_bin2base64" | "sodium_base642bin" | "sodium_crypto_scalarmult_base" | "password_hash" | "password_verify" | "password_needs_rehash" | "password_get_info" | "password_algos"
                );
                let is_curl = matches!(
                    fn_low.as_str(),
                    "curl_close" | "curl_copy_handle" | "curl_errno" | "curl_error" | "curl_escape" | "curl_unescape" | "curl_multi_setopt" | "curl_exec" | "curl_file_create" | "curl_getinfo" | "curl_init" | "curl_upkeep" | "curl_multi_add_handle" | "curl_multi_get_handles" | "curl_multi_close" | "curl_multi_errno" | "curl_multi_exec" | "curl_multi_getcontent" | "curl_multi_info_read" | "curl_multi_init" | "curl_multi_remove_handle" | "curl_multi_select" | "curl_multi_strerror" | "curl_pause" | "curl_reset" | "curl_setopt_array" | "curl_setopt" | "curl_share_close" | "curl_share_errno" | "curl_share_init" | "curl_share_setopt" | "curl_share_strerror" | "curl_share_init_persistent" | "curl_strerror" | "curl_version" | "http_response_code"
                );
                Ok(PhpVal::Bool(is_rl || is_mb || is_std_extra || is_exif || is_fileinfo || is_gettext || is_shmop || is_dba || is_sysv || is_posix || is_sockets || is_tidy || is_enchant || is_gd || is_sodium || is_curl || self.functions.contains_key(&fn_low) || is_fast_vm_builtin(&fn_low)))
            }
            "extension_loaded" => {
                let [n] = expect_1(args, "extension_loaded")?;
                let ext = String::from_utf8_lossy(&n.to_bytes()?).to_ascii_lowercase();
                let loaded = matches!(
                    ext.as_str(),
                    "core" | "date" | "pcre" | "reflection" | "spl" | "standard" | "json" | "filter" | "hash" | "random" | "ctype" | "tokenizer" | "uri" | "calendar" | "bcmath" | "xmlwriter" | "iconv" | "libxml" | "xmlreader" | "xml" | "zlib" | "gmp" | "bz2" | "zip" | "simplexml" | "sqlite3" | "pdo" | "pdo_sqlite" | "session" | "readline" | "mbstring" | "exif" | "fileinfo" | "gettext" | "shmop" | "dba" | "sysvmsg" | "sysvsem" | "sysvshm" | "posix" | "sockets" | "tidy" | "enchant" | "gd" | "sodium" | "curl"
                );
                Ok(PhpVal::Bool(loaded))
            }
            "php_sapi_name" => Ok(PhpVal::Str(b"cli".to_vec())),
            "php_uname" => {
                let mode = if let Some(a) = args.first() {
                    String::from_utf8_lossy(&a.to_bytes()?).into_owned()
                } else {
                    "a".into()
                };
                let text = match mode.as_str() {
                    "s" => "Windows NT",
                    _ => "Windows NT ALL-HOST Windows x64",
                };
                Ok(PhpVal::Str(text.as_bytes().to_vec()))
            }
            "getenv" => {
                if args.is_empty() {
                    return Err(RuntimeSignal::Unsupported("getenv() full env fallback".into()));
                }
                let k = String::from_utf8_lossy(&args[0].to_bytes()?).into_owned();
                match std::env::var(&k) {
                    Ok(v) => Ok(PhpVal::Str(v.into_bytes())),
                    Err(_) => Ok(PhpVal::Bool(false)),
                }
            }
            "ini_get" => {
                let [n] = expect_1(args, "ini_get")?;
                let k = String::from_utf8_lossy(&n.to_bytes()?).into_owned();
                Ok(PhpVal::Str(self.ini.get(&k).cloned().unwrap_or_default().into_bytes()))
            }
            "ini_set" => Err(RuntimeSignal::Unsupported("ini_set fallback".into())),
            "error_reporting" => {
                let prev = self.error_reporting;
                if let Some(a) = args.first() {
                    if !matches!(a, PhpVal::Null) {
                        self.error_reporting = a.to_int()?;
                    }
                }
                Ok(PhpVal::Int(prev))
            }
            "zend_version" => Ok(PhpVal::Str(b"4.5.12".to_vec())),
            "microtime" => {
                if args.len() > 1 {
                    return Err(RuntimeSignal::Unsupported("microtime arity".into()));
                }
                let as_float = args.first().map(|v| v.is_truthy()).unwrap_or(false);
                let dur = std::time::SystemTime::now()
                    .duration_since(std::time::UNIX_EPOCH)
                    .unwrap_or_default();
                if as_float {
                    Ok(PhpVal::Float(dur.as_secs() as f64 + (dur.subsec_nanos() as f64) * 1e-9))
                } else {
                    Ok(PhpVal::Str(
                        format!("{:.8} {}", (dur.subsec_nanos() as f64) * 1e-9, dur.as_secs()).into_bytes(),
                    ))
                }
            }
            "sprintf" | "printf" => {
                if args.is_empty() {
                    return Err(RuntimeSignal::Unsupported("sprintf arity".into()));
                }
                let fmt = args[0].to_bytes()?;
                let formatted = format_printf(&fmt, &args[1..])?;
                if low == "printf" {
                    let n = formatted.len() as i64;
                    self.output.extend_from_slice(&formatted);
                    Ok(PhpVal::Int(n))
                } else {
                    Ok(PhpVal::Str(formatted))
                }
            }
            "dechex" => {
                let [a] = expect_1(args, "dechex")?;
                let n = a.to_int()?;
                Ok(PhpVal::Str(format!("{:x}", n as u64).into_bytes()))
            }
            "file_put_contents" => {
                if args.len() != 2 {
                    return Err(RuntimeSignal::Unsupported("file_put_contents flags/context fallback".into()));
                }
                let pbytes = args[0].to_bytes()?;
                let Ok(pstr) = std::str::from_utf8(&pbytes) else {
                    return Err(RuntimeSignal::Unsupported("non-utf8 path".into()));
                };
                if pstr.is_empty() || pstr.contains('\0') || pstr.contains("://") {
                    return Err(RuntimeSignal::Unsupported("file_put_contents stream fallback".into()));
                }
                let data = match &args[1] {
                    PhpVal::Array(_) => return Err(RuntimeSignal::Unsupported("file_put_contents array fallback".into())),
                    other => other.to_bytes()?,
                };
                let cand = Path::new(pstr);
                let resolved = if cand.is_absolute() {
                    cand.to_path_buf()
                } else {
                    std::env::current_dir()
                        .unwrap_or_else(|_| Path::new(".").to_path_buf())
                        .join(cand)
                };
                match std::fs::write(&resolved, &data) {
                    Ok(()) => Ok(PhpVal::Int(data.len() as i64)),
                    Err(_) => Err(RuntimeSignal::Unsupported("file_put_contents write failed".into())),
                }
            }
            "unlink" => {
                if args.len() != 1 {
                    return Err(RuntimeSignal::Unsupported("unlink context fallback".into()));
                }
                let pbytes = args[0].to_bytes()?;
                let Ok(pstr) = std::str::from_utf8(&pbytes) else {
                    return Err(RuntimeSignal::Unsupported("non-utf8 path".into()));
                };
                if pstr.is_empty() || pstr.contains('\0') || pstr.contains("://") {
                    return Err(RuntimeSignal::Unsupported("unlink stream fallback".into()));
                }
                let cand = Path::new(pstr);
                let resolved = if cand.is_absolute() {
                    cand.to_path_buf()
                } else {
                    std::env::current_dir()
                        .unwrap_or_else(|_| Path::new(".").to_path_buf())
                        .join(cand)
                };
                match std::fs::remove_file(&resolved) {
                    Ok(()) => Ok(PhpVal::Bool(true)),
                    Err(_) => Err(RuntimeSignal::Unsupported("unlink failed".into())),
                }
            }
            _ => Err(RuntimeSignal::Unsupported(format!("builtin/func '{}'", name))),
        }
    }

    fn invoke_user_func(&mut self, def: &FuncDef, args: Vec<PhpVal>) -> Result<PhpVal, RuntimeSignal> {
        if self.call_depth >= 64 {
            return Err(RuntimeSignal::Unsupported("call depth >= 64".into()));
        }
        if args.len() > def.params.len() {
            return Err(RuntimeSignal::Unsupported("variadic/func_get_args check fallback".into()));
        }
        let mut local_vars = HashMap::new();
        for (i, p) in def.params.iter().enumerate() {
            let val = if i < args.len() {
                args[i].clone()
            } else if let Some(dexpr) = &p.default {
                self.eval_expr(dexpr, &mut HashMap::new())?
            } else {
                return Err(RuntimeSignal::Unsupported("ArgumentCountError fallback".into()));
            };
            if let Some(th) = &p.type_hint {
                if !matches_simple_type(&val, th) {
                    return Err(RuntimeSignal::Unsupported("typed parameter check fallback".into()));
                }
            }
            local_vars.insert(p.name.clone(), val);
        }

        let old_depth = self.call_depth;
        let old_fn = self.current_func.clone();
        self.call_depth += 1;
        self.current_func = def.name.clone();
        let scope_id = format!("fn|{}", def.name.to_ascii_lowercase());
        let res = self.exec_block(&def.body, &mut local_vars, &scope_id, &HashSet::new());
        self.call_depth = old_depth;
        self.current_func = old_fn;

        let ret = match res {
            Ok(()) => PhpVal::Null,
            Err(RuntimeSignal::Return(v)) => v,
            Err(e) => return Err(e),
        };
        if let Some(rt) = &def.return_type {
            if !matches_simple_type(&ret, rt) {
                return Err(RuntimeSignal::Unsupported("return type check fallback".into()));
            }
        }
        Ok(ret)
    }
}

fn matches_simple_type(val: &PhpVal, hint: &str) -> bool {
    let nullable = hint.starts_with('?');
    let base = if nullable { &hint[1..] } else { hint };
    if nullable && matches!(val, PhpVal::Null) {
        return true;
    }
    match base.to_ascii_lowercase().as_str() {
        "mixed" => true,
        "void" => matches!(val, PhpVal::Null),
        "null" => matches!(val, PhpVal::Null),
        "bool" => matches!(val, PhpVal::Bool(_)),
        "int" => matches!(val, PhpVal::Int(_)),
        "float" => matches!(val, PhpVal::Float(_)),
        "string" => matches!(val, PhpVal::Str(_)),
        "array" => matches!(val, PhpVal::Array(_)),
        _ => false,
    }
}

fn is_fast_vm_builtin(low: &str) -> bool {
    matches!(
        low,
        "var_dump" | "print_r" | "var_export" | "strlen" | "substr" | "strpos"
            | "str_contains" | "str_starts_with" | "str_ends_with" | "strtoupper" | "strtolower"
            | "strrev" | "ucfirst" | "lcfirst" | "str_rot13"
            | "trim" | "ltrim" | "rtrim" | "str_repeat" | "str_replace" | "explode" | "implode"
            | "sprintf" | "printf" | "count" | "sizeof" | "is_null" | "is_bool" | "is_int"
            | "is_long" | "is_integer" | "is_float" | "is_double" | "is_numeric" | "is_string"
            | "is_array" | "is_scalar" | "intval" | "floatval" | "strval" | "boolval"
            | "gettype" | "get_debug_type" | "abs" | "min" | "max" | "pow" | "sqrt" | "intdiv"
            | "fdiv" | "floor" | "ceil" | "round" | "md5" | "sha1" | "crc32" | "levenshtein"
            | "ord" | "chr" | "bin2hex" | "hex2bin" | "base64_encode" | "base64_decode"
            | "array_keys" | "array_values" | "array_sum" | "array_product" | "array_merge"
            | "array_reverse" | "array_slice" | "in_array" | "array_key_exists" | "array_fill" | "range"
            | "array_first" | "array_last" | "array_key_first" | "array_key_last" | "array_is_list"
            | "define" | "defined" | "constant" | "function_exists" | "extension_loaded"
            | "php_sapi_name" | "php_uname" | "getenv" | "ini_get" | "error_reporting" | "zend_version" | "microtime"
            | "dechex" | "file_put_contents" | "unlink"
    )
}

fn is_reserved_builtin(low: &str) -> bool {
    is_fast_vm_builtin(low)
}

fn expect_1(mut args: Vec<PhpVal>, fn_name: &str) -> Result<[PhpVal; 1], RuntimeSignal> {
    if args.len() != 1 {
        return Err(RuntimeSignal::Unsupported(format!("{} arity", fn_name)));
    }
    Ok([args.remove(0)])
}

fn expect_2(mut args: Vec<PhpVal>, fn_name: &str) -> Result<(PhpVal, PhpVal), RuntimeSignal> {
    if args.len() != 2 {
        return Err(RuntimeSignal::Unsupported(format!("{} arity", fn_name)));
    }
    let second = args.pop().unwrap();
    let first = args.pop().unwrap();
    Ok((first, second))
}

fn dump_val(val: &PhpVal, indent: usize, out: &mut Vec<u8>) {
    let pad = "  ".repeat(indent);
    match val {
        PhpVal::Null => out.extend_from_slice(format!("{}NULL\n", pad).as_bytes()),
        PhpVal::Bool(b) => out.extend_from_slice(format!("{}bool({})\n", pad, if *b { "true" } else { "false" }).as_bytes()),
        PhpVal::Int(i) => out.extend_from_slice(format!("{}int({})\n", pad, i).as_bytes()),
        PhpVal::Float(f) => out.extend_from_slice(format!("{}float({})\n", pad, format_php_float(*f)).as_bytes()),
        PhpVal::Str(b) => {
            out.extend_from_slice(format!("{}string({}) \"", pad, b.len()).as_bytes());
            out.extend_from_slice(b);
            out.extend_from_slice(b"\"\n");
        }
        PhpVal::Array(arr) => {
            out.extend_from_slice(format!("{}array({}) {{\n", pad, arr.entries.len()).as_bytes());
            for (k, v) in &arr.entries {
                match k {
                    ArrayKey::Int(i) => out.extend_from_slice(format!("{}  [{}]=>\n", pad, i).as_bytes()),
                    ArrayKey::Str(s) => {
                        out.extend_from_slice(format!("{}  [\"", pad).as_bytes());
                        out.extend_from_slice(s);
                        out.extend_from_slice(b"\"]=>\n");
                    }
                }
                dump_val(v, indent + 1, out);
            }
            out.extend_from_slice(format!("{}}}\n", pad).as_bytes());
        }
    }
}

fn print_r_val(val: &PhpVal, indent: usize, out: &mut Vec<u8>) {
    match val {
        PhpVal::Null => {}
        PhpVal::Bool(true) => out.push(b'1'),
        PhpVal::Bool(false) => {}
        PhpVal::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
        PhpVal::Float(f) => out.extend_from_slice(format_php_float(*f).as_bytes()),
        PhpVal::Str(s) => out.extend_from_slice(s),
        PhpVal::Array(arr) => {
            let pad = "    ".repeat(indent);
            let inner = "    ".repeat(indent + 1);
            out.extend_from_slice(b"Array\n");
            out.extend_from_slice(pad.as_bytes());
            out.extend_from_slice(b"(\n");
            for (k, v) in &arr.entries {
                out.extend_from_slice(inner.as_bytes());
                out.extend_from_slice(b"[");
                match k {
                    ArrayKey::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
                    ArrayKey::Str(s) => out.extend_from_slice(s),
                }
                out.extend_from_slice(b"] => ");
                print_r_val(v, indent + 1, out);
                out.push(b'\n');
            }
            out.extend_from_slice(pad.as_bytes());
            out.extend_from_slice(b")\n");
        }
    }
}

fn export_val(val: &PhpVal, indent: usize, out: &mut Vec<u8>) {
    match val {
        PhpVal::Null => out.extend_from_slice(b"NULL"),
        PhpVal::Bool(true) => out.extend_from_slice(b"true"),
        PhpVal::Bool(false) => out.extend_from_slice(b"false"),
        PhpVal::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
        PhpVal::Float(f) => out.extend_from_slice(format_php_float(*f).as_bytes()),
        PhpVal::Str(s) => {
            out.push(b'\'');
            for &b in s {
                if b == b'\\' || b == b'\'' {
                    out.push(b'\\');
                }
                out.push(b);
            }
            out.push(b'\'');
        }
        PhpVal::Array(arr) => {
            let pad = "  ".repeat(indent);
            out.extend_from_slice(b"array (\n");
            for (k, v) in &arr.entries {
                out.extend_from_slice(format!("{}  ", pad).as_bytes());
                match k {
                    ArrayKey::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
                    ArrayKey::Str(s) => export_val(&PhpVal::Str(s.clone()), 0, out),
                }
                out.extend_from_slice(b" => ");
                export_val(v, indent + 1, out);
                out.extend_from_slice(b",\n");
            }
            out.extend_from_slice(format!("{})", pad).as_bytes());
        }
    }
}

fn format_printf(fmt: &[u8], args: &[PhpVal]) -> Result<Vec<u8>, RuntimeSignal> {
    let mut out = Vec::new();
    let mut i = 0usize;
    let mut arg_idx = 0usize;
    while i < fmt.len() {
        if fmt[i] != b'%' {
            out.push(fmt[i]);
            i += 1;
            continue;
        }
        if i + 1 >= fmt.len() {
            return Err(RuntimeSignal::Unsupported("dangling % in printf".into()));
        }
        if fmt[i + 1] == b'%' {
            out.push(b'%');
            i += 2;
            continue;
        }
        if fmt[i + 1].is_ascii_digit() || matches!(fmt[i + 1], b'-' | b'+' | b' ' | b'.') {
            return Err(RuntimeSignal::Unsupported("complex format specifier fallback".into()));
        }
        let spec = fmt[i + 1];
        if arg_idx >= args.len() {
            return Err(RuntimeSignal::Unsupported("sprintf argument count fallback".into()));
        }
        let val = &args[arg_idx];
        arg_idx += 1;
        match spec {
            b's' => out.extend_from_slice(&val.to_bytes()?),
            b'd' | b'i' => out.extend_from_slice(val.to_int()?.to_string().as_bytes()),
            b'u' => out.extend_from_slice((val.to_int()? as u64).to_string().as_bytes()),
            b'x' => out.extend_from_slice(format!("{:x}", val.to_int()? as u64).as_bytes()),
            b'X' => out.extend_from_slice(format!("{:X}", val.to_int()? as u64).as_bytes()),
            b'o' => out.extend_from_slice(format!("{:o}", val.to_int()? as u64).as_bytes()),
            b'b' => out.extend_from_slice(format!("{:b}", val.to_int()? as u64).as_bytes()),
            b'c' => out.push((val.to_int()? & 0xFF) as u8),
            b'f' | b'F' => out.extend_from_slice(format!("{:.6}", val.to_number()?.as_f64()).as_bytes()),
            _ => return Err(RuntimeSignal::Unsupported("unknown printf specifier".into())),
        }
        i += 2;
    }
    Ok(out)
}

fn b64_encode(input: &[u8]) -> Vec<u8> {
    const ALPHA: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = Vec::with_capacity((input.len() + 2) / 3 * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as usize;
        let b1 = if chunk.len() > 1 { chunk[1] as usize } else { 0 };
        let b2 = if chunk.len() > 2 { chunk[2] as usize } else { 0 };
        out.push(ALPHA[b0 >> 2]);
        out.push(ALPHA[((b0 & 3) << 4) | (b1 >> 4)]);
        out.push(if chunk.len() > 1 { ALPHA[((b1 & 15) << 2) | (b2 >> 6)] } else { b'=' });
        out.push(if chunk.len() > 2 { ALPHA[b2 & 63] } else { b'=' });
    }
    out
}

fn b64_decode(input: &[u8]) -> Option<Vec<u8>> {
    let clean: Vec<u8> = input.iter().copied().filter(|b| !b.is_ascii_whitespace()).collect();
    if clean.len() % 4 != 0 {
        return None;
    }
    let val = |c: u8| -> Option<u32> {
        match c {
            b'A'..=b'Z' => Some((c - b'A') as u32),
            b'a'..=b'z' => Some((c - b'a' + 26) as u32),
            b'0'..=b'9' => Some((c - b'0' + 52) as u32),
            b'+' => Some(62),
            b'/' => Some(63),
            _ => None,
        }
    };
    let mut out = Vec::with_capacity(clean.len() / 4 * 3);
    for chunk in clean.chunks_exact(4) {
        let a = val(chunk[0])?;
        let b = val(chunk[1])?;
        let c_opt = if chunk[2] == b'=' { None } else { Some(val(chunk[2])?) };
        let d_opt = if chunk[3] == b'=' { None } else { Some(val(chunk[3])?) };
        let n = (a << 18) | (b << 12) | (c_opt.unwrap_or(0) << 6) | d_opt.unwrap_or(0);
        out.push(((n >> 16) & 0xFF) as u8);
        if c_opt.is_some() { out.push(((n >> 8) & 0xFF) as u8); }
        if d_opt.is_some() { out.push((n & 0xFF) as u8); }
    }
    Some(out)
}

pub fn execute_php_script(
    source: &str,
    source_path: &str,
    ini: &HashMap<String, String>,
    args: &[String],
    stdin_bytes: &[u8],
) -> PhpVmOutcome {
    if stdin_bytes.is_empty() {
        match crate::vm::try_run_bytecode_vm(source.as_bytes(), source_path, ini, args) {
            crate::vm::exec::ExecOutcome::Finished {
                combined_output,
                exit_code,
                ..
            } => {
                return PhpVmOutcome::Executed {
                    output: combined_output,
                    exit_code,
                };
            }
            crate::vm::exec::ExecOutcome::Fallback(_) => {}
        }
    }
    let short_open = ini
        .get("short_open_tag")
        .map(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
        .unwrap_or(false);
    let tokens = match tokenize(source, short_open) {
        LexOutcome::Tokens(t) => t,
        LexOutcome::CompileError { message, line } => {
            let msg = format!("\nParse error: {} in {} on line {}\n", message, source_path, line);
            return PhpVmOutcome::Executed {
                output: msg.into_bytes(),
                exit_code: 255,
            };
        }
        LexOutcome::Unsupported(reason) => return PhpVmOutcome::Unsupported(reason),
    };

    let mut parser = Parser::new(&tokens);
    let stmts = match parser.parse_program() {
        Ok(s) => s,
        Err(reason) => return PhpVmOutcome::Unsupported(reason),
    };

    let mut vm = Vm::new(source_path, ini, args);
    match vm.exec_top(&stmts) {
        Ok(code) => PhpVmOutcome::Executed {
            output: vm.output,
            exit_code: code,
        },
        Err(RuntimeSignal::Unsupported(reason)) => PhpVmOutcome::Unsupported(reason),
        Err(RuntimeSignal::Exit(code)) => PhpVmOutcome::Executed {
            output: vm.output,
            exit_code: code,
        },
        Err(RuntimeSignal::Break(_)) | Err(RuntimeSignal::Continue(_)) | Err(RuntimeSignal::Return(_)) => {
            PhpVmOutcome::Unsupported("top-level control signal".into())
        }
    }
}
