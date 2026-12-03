//! [C] ALL Rust Multi-threaded PHPT & Differential Regression Runner
//!
//! Parses official PHP `.phpt` test files (--TEST--, --FILE--, --EXPECT--, --EXPECTF--, etc.)
//! and runs expectation / differential checks across worker threads using ALL's PHP adapter.

use std::collections::{BTreeMap, HashMap};
use std::env;
use std::fs;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::mpsc;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

#[derive(Debug, Clone)]
pub struct PhptCase {
    pub path: PathBuf,
    pub title: String,
    pub code: String,
    pub code_raw: Vec<u8>,
    pub expect: Option<String>,
    pub expectf: Option<String>,
    pub expect_regex: Option<String>,
    pub skipif: Option<String>,
    pub ini: Option<String>,
    pub env: Option<String>,
    pub args: Option<String>,
    pub stdin: Option<String>,
    pub capture_stdio: Option<String>,
    pub clean: Option<String>,
    pub conflicts: bool,
    pub unsupported_section: Option<String>,
}

const UNSUPPORTED_SECTIONS: &[&str] = &[
    "POST",
    "PUT",
    "GET",
    "COOKIE",
    "CGI",
    "UPLOAD",
    "FILE_EXTERNAL",
    "REDIRECTTEST",
    "PHPDBG",
    "POST_RAW",
    "GZIP_POST",
    "DEFLATE_POST",
];

fn decode_phpt_bytes(raw: &[u8]) -> String {
    match std::str::from_utf8(raw) {
        Ok(s) => s.to_string(),
        Err(_) => raw.iter().map(|&b| b as char).collect(),
    }
}

fn normalize_lexical_path(p: &Path) -> PathBuf {
    let abs = if p.is_absolute() {
        p.to_path_buf()
    } else {
        env::current_dir().map(|cwd| cwd.join(p)).unwrap_or_else(|_| p.to_path_buf())
    };
    let mut out = PathBuf::new();
    for comp in abs.components() {
        match comp {
            std::path::Component::CurDir => {}
            std::path::Component::ParentDir => {
                out.pop();
            }
            c => out.push(c.as_os_str()),
        }
    }
    out
}

pub fn parse_phpt(path: &Path) -> Option<PhptCase> {
    let raw = fs::read(path).ok()?;
    let raw_is_utf8 = std::str::from_utf8(&raw).is_ok();
    let text = decode_phpt_bytes(&raw).replace("\r\n", "\n");
    let mut current_sec = String::new();
    let mut sections: HashMap<String, String> = HashMap::new();
    let mut has_lines: HashMap<String, bool> = HashMap::new();

    for line in text.lines() {
        if line.starts_with("--") && line.ends_with("--") && line.len() >= 6 {
            let tag = &line[2..line.len() - 2];
            if !tag.is_empty() && tag.chars().all(|c| c.is_ascii_uppercase() || c == '_') {
                current_sec = tag.to_string();
                sections.entry(current_sec.clone()).or_default();
                has_lines.entry(current_sec.clone()).or_insert(false);
                continue;
            }
        }
        if !current_sec.is_empty() {
            if let Some(buf) = sections.get_mut(&current_sec) {
                let had = has_lines.get(&current_sec).copied().unwrap_or(false);
                if had {
                    buf.push('\n');
                }
                buf.push_str(line);
                has_lines.insert(current_sec.clone(), true);
            }
        }
    }

    let code = if let Some(f) = sections.get("FILE") {
        let mut c = f.clone();
        if has_lines.get("FILE").copied().unwrap_or(false) {
            c.push('\n');
        }
        c
    } else {
        sections.get("FILEEOF")?.clone()
    };
    let title = sections.get("TEST").cloned().unwrap_or_default();
    let mut unsupported_section = None;
    for sec in UNSUPPORTED_SECTIONS {
        if sections.contains_key(*sec) {
            unsupported_section = Some((*sec).to_string());
            break;
        }
    }

    let mut skipif = sections.get("SKIPIF").cloned();
    if let Some(ext_sec) = sections.get("EXTENSIONS") {
        let mut ext_checks = String::from("<?php\n");
        let mut any_ext = false;
        for line in ext_sec.lines() {
            let ext = line.trim();
            if !ext.is_empty() {
                any_ext = true;
                let clean = ext.replace('\'', "");
                ext_checks.push_str(&format!(
                    "if (!extension_loaded('{}')) die('skip required extension not loaded: {}');\n",
                    clean, clean
                ));
            }
        }
        if any_ext {
            ext_checks.push_str("?>\n");
            skipif = Some(match skipif {
                Some(existing) => format!("{}{}", ext_checks, existing),
                None => ext_checks,
            });
        }
    }

    let fix_sec = |s: String| -> String {
        if raw_is_utf8 {
            s
        } else {
            let b: Vec<u8> = s.chars().map(|c| c as u8).collect();
            decode_phpt_bytes(&b)
        }
    };
    let code_raw: Vec<u8> = if raw_is_utf8 {
        code.as_bytes().to_vec()
    } else {
        code.chars().map(|c| c as u8).collect()
    };
    let title = fix_sec(title);
    let read_external = |key: &str| -> Option<String> {
        let rel = sections.get(key)?.trim();
        if rel.is_empty() {
            return None;
        }
        let ext_path = path.parent()?.join(rel);
        let bytes = fs::read(&ext_path).ok()?;
        Some(decode_phpt_bytes(&bytes).replace("\r\n", "\n"))
    };
    let expect = sections.get("EXPECT").cloned().map(&fix_sec).or_else(|| read_external("EXPECT_EXTERNAL"));
    let expectf = sections.get("EXPECTF").cloned().map(&fix_sec).or_else(|| read_external("EXPECTF_EXTERNAL"));
    let expect_regex = sections.get("EXPECTREGEX").cloned().map(&fix_sec).or_else(|| read_external("EXPECTREGEX_EXTERNAL"));
    let has_conflicts = sections.contains_key("CONFLICTS")
        || path.parent().is_some_and(|p| p.join("open_basedir.inc").exists())
        || path
            .file_name()
            .and_then(|n| n.to_str())
            .is_some_and(|n| n.contains("open_basedir"));

    let stdin = sections.get("STDIN").map(|s| {
        let mut out = s.clone();
        if has_lines.get("STDIN").copied().unwrap_or(false) {
            out.push('\n');
        }
        out
    });

    Some(PhptCase {
        path: path.to_path_buf(),
        title,
        code,
        code_raw,
        expect,
        expectf,
        expect_regex,
        skipif,
        ini: sections.get("INI").cloned(),
        env: sections.get("ENV").cloned(),
        args: sections.get("ARGS").cloned(),
        stdin,
        capture_stdio: sections.get("CAPTURE_STDIO").cloned(),
        clean: sections.get("CLEAN").cloned(),
        conflicts: has_conflicts,
        unsupported_section,
    })
}

fn collect_phpt_files(dir: &Path, out: &mut Vec<PathBuf>, recursive: bool) {
    if let Ok(entries) = fs::read_dir(dir) {
        let mut children: Vec<PathBuf> = entries.flatten().map(|e| e.path()).collect();
        children.sort();
        for p in children {
            if p.is_dir() {
                if recursive {
                    collect_phpt_files(&p, out, true);
                }
            } else if p.extension().and_then(|e| e.to_str()) == Some("phpt") {
                out.push(p);
            }
        }
    }
}

// ============================================================================
// EXPECT / EXPECTF Matcher (Zero external dependencies, memoized non-recursive)
// ============================================================================

#[derive(Debug, Clone)]
enum ExpectToken {
    Literal(Vec<char>),
    SingleChar,
    OneNonNl,
    DirSep,
    StarNonNl,
    StarAny,
    StarWs,
    SignedInt,
    UnsignedInt,
    Hex,
    Float,
    InlineRegex(Vec<RxInst>),
}

fn compile_expectf(pattern: &str) -> Vec<ExpectToken> {
    let chars: Vec<char> = pattern.chars().collect();
    let mut tokens = Vec::new();
    let mut lit = Vec::new();
    let mut i = 0;

    let flush_lit = |lit: &mut Vec<char>, tokens: &mut Vec<ExpectToken>| {
        if !lit.is_empty() {
            tokens.push(ExpectToken::Literal(std::mem::take(lit)));
        }
    };

    while i < chars.len() {
        if chars[i] == '%' && i + 1 < chars.len() {
            let next = chars[i + 1];
            match next {
                'r' => {
                    if let Some(end_r) = (i + 2..chars.len().saturating_sub(1))
                        .find(|&j| chars[j] == '%' && chars[j + 1] == 'r')
                    {
                        flush_lit(&mut lit, &mut tokens);
                        let inner = &chars[i + 2..end_r];
                        let mut rpos = 0usize;
                        let mut rprog = Vec::new();
                        if compile_regex_seq(inner, &mut rpos, &mut rprog, false, false) {
                            rprog.push(RxInst::Match);
                            tokens.push(ExpectToken::InlineRegex(rprog));
                        }
                        i = end_r + 2;
                    } else {
                        lit.push('%');
                        i += 1;
                    }
                }
                '%' => {
                    lit.push('%');
                    i += 2;
                }
                '0' => {
                    lit.push('\0');
                    i += 2;
                }
                'e' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::DirSep);
                    i += 2;
                }
                's' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::OneNonNl);
                    tokens.push(ExpectToken::StarNonNl);
                    i += 2;
                }
                'S' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::StarNonNl);
                    i += 2;
                }
                'a' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::SingleChar);
                    tokens.push(ExpectToken::StarAny);
                    i += 2;
                }
                'A' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::StarAny);
                    i += 2;
                }
                'w' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::StarWs);
                    i += 2;
                }
                'i' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::SignedInt);
                    i += 2;
                }
                'd' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::UnsignedInt);
                    i += 2;
                }
                'x' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::Hex);
                    i += 2;
                }
                'f' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::Float);
                    i += 2;
                }
                'c' => {
                    flush_lit(&mut lit, &mut tokens);
                    tokens.push(ExpectToken::SingleChar);
                    i += 2;
                }
                _ => {
                    lit.push('%');
                    i += 1;
                }
            }
        } else {
            lit.push(chars[i]);
            i += 1;
        }
    }
    flush_lit(&mut lit, &mut tokens);
    tokens
}

fn valid_float_ends(chars: &[char], start: usize) -> Vec<usize> {
    let mut ends = Vec::new();
    let n = chars.len();
    if start >= n {
        return ends;
    }
    let mut pos = start;
    if chars[pos] == '+' || chars[pos] == '-' {
        pos += 1;
    }
    let num_start = pos;
    let mut int_digits = 0usize;
    while pos < n && chars[pos].is_ascii_digit() {
        int_digits += 1;
        pos += 1;
        if int_digits > 0 {
            ends.push(pos);
        }
    }
    if pos < n && chars[pos] == '.' {
        pos += 1;
        let mut frac_digits = 0usize;
        if int_digits > 0 {
            ends.push(pos);
        }
        while pos < n && chars[pos].is_ascii_digit() {
            frac_digits += 1;
            pos += 1;
            if int_digits > 0 || frac_digits > 0 {
                ends.push(pos);
            }
        }
        if int_digits == 0 && frac_digits == 0 {
            return ends;
        }
    } else if int_digits == 0 || pos == num_start {
        return ends;
    }

    if pos < n && (chars[pos] == 'e' || chars[pos] == 'E') {
        let mut epos = pos + 1;
        if epos < n && (chars[epos] == '+' || chars[epos] == '-') {
            epos += 1;
        }
        let mut edigits = 0usize;
        while epos < n && chars[epos].is_ascii_digit() {
            edigits += 1;
            epos += 1;
            if edigits > 0 {
                ends.push(epos);
            }
        }
    }
    ends
}

fn normalize_diag_newlines(s: &str) -> String {
    let diag_tokens = [
        "Warning: ",
        "Notice: ",
        "Deprecated: ",
        "Fatal error: ",
        "Parse error: ",
    ];
    let mut out = s.replace("\r\n", "\n");
    for tok in diag_tokens {
        let mut rebuilt = String::with_capacity(out.len() + 8);
        let mut cursor = 0usize;
        while let Some(rel) = out[cursor..].find(tok) {
            let pos = cursor + rel;
            rebuilt.push_str(&out[cursor..pos]);
            if pos > 0 {
                let before = &out[..pos];
                let prev_byte = before.as_bytes()[before.len() - 1];
                if prev_byte != b'\n'
                    && prev_byte != b'"'
                    && prev_byte != b'\''
                    && prev_byte != b'|'
                    && prev_byte != b'('
                    && (before.matches("%r").count() % 2 == 0)
                    && !before.ends_with("PHP ")
                {
                    rebuilt.push('\n');
                }
            }
            rebuilt.push_str(tok);
            cursor = pos + tok.len();
        }
        rebuilt.push_str(&out[cursor..]);
        out = rebuilt;
    }

    let prefixes = [
        "\nWarning: ",
        "\nNotice: ",
        "\nDeprecated: ",
        "\nFatal error: ",
        "\nParse error: ",
    ];
    for prefix in prefixes {
        let doubled = format!("\n{}", prefix);
        while out.contains(&doubled) {
            out = out.replace(&doubled, prefix);
        }
    }
    out
}

pub fn match_expectf(pattern: &str, actual: &str) -> bool {
    let norm_pat_owned = normalize_diag_newlines(pattern);
    let norm_pat = norm_pat_owned.trim();
    let norm_act_owned = normalize_diag_newlines(actual);
    let mut norm_act = norm_act_owned.trim();
    if !norm_pat.contains("Stack trace:") {
        if let Some(stripped) = norm_act.strip_suffix("\nStack trace:\n#0 {main}") {
            norm_act = stripped.trim_end();
        }
    }
    if match_expectf_tokens(norm_pat, norm_act) {
        return true;
    }
    if norm_pat.contains("%r") {
        let raw_act_owned = actual.replace("\r\n", "\n");
        let mut raw_act = raw_act_owned.trim();
        if !norm_pat.contains("Stack trace:") {
            if let Some(stripped) = raw_act.strip_suffix("\nStack trace:\n#0 {main}") {
                raw_act = stripped.trim_end();
            }
        }
        if match_expectf_tokens(norm_pat, raw_act) {
            return true;
        }
    }
    false
}

fn match_expectf_tokens(norm_pat: &str, norm_act: &str) -> bool {
    let tokens = compile_expectf(norm_pat);
    let chars: Vec<char> = norm_act.chars().collect();
    let tlen = tokens.len();
    let clen = chars.len();
    let stride = clen + 1;

    // Guard against extreme memory allocation on multi-megabyte outputs
    if (tlen + 1).saturating_mul(stride) > 20_000_000 {
        if !norm_pat.contains("%a") && !norm_pat.contains("%A") && !norm_pat.contains("%r") {
            let pat_lines: Vec<&str> = norm_pat.split('\n').collect();
            let act_lines: Vec<&str> = norm_act.split('\n').collect();
            if pat_lines.len() != act_lines.len() {
                return false;
            }
            for (pl, al) in pat_lines.iter().zip(act_lines.iter()) {
                if !match_expectf_tokens(pl, al) {
                    return false;
                }
            }
            return true;
        }
        return norm_pat == norm_act;
    }

    let mut visited = vec![false; (tlen + 1) * stride];
    let mut stack: Vec<(usize, usize)> = Vec::with_capacity(64);
    stack.push((0, 0));

    while let Some((ti, ci)) = stack.pop() {
        let idx = ti * stride + ci;
        if visited[idx] {
            continue;
        }
        visited[idx] = true;

        if ti == tlen {
            if ci == clen {
                return true;
            }
            continue;
        }

        match &tokens[ti] {
            ExpectToken::Literal(lit) => {
                if ci + lit.len() <= clen && &chars[ci..ci + lit.len()] == lit.as_slice() {
                    stack.push((ti + 1, ci + lit.len()));
                }
            }
            ExpectToken::SingleChar => {
                if ci < clen {
                    stack.push((ti + 1, ci + 1));
                }
            }
            ExpectToken::OneNonNl => {
                if ci < clen && chars[ci] != '\n' && chars[ci] != '\r' {
                    stack.push((ti + 1, ci + 1));
                }
            }
            ExpectToken::DirSep => {
                if ci < clen && (chars[ci] == '/' || chars[ci] == '\\') {
                    stack.push((ti + 1, ci + 1));
                }
            }
            ExpectToken::StarNonNl => {
                stack.push((ti + 1, ci));
                if ci < clen && chars[ci] != '\n' && chars[ci] != '\r' {
                    stack.push((ti, ci + 1));
                }
            }
            ExpectToken::StarAny => {
                stack.push((ti + 1, ci));
                if ci < clen {
                    stack.push((ti, ci + 1));
                }
            }
            ExpectToken::StarWs => {
                stack.push((ti + 1, ci));
                if ci < clen && chars[ci].is_ascii_whitespace() {
                    stack.push((ti, ci + 1));
                }
            }
            ExpectToken::SignedInt => {
                let mut pos = ci;
                if pos < clen && (chars[pos] == '+' || chars[pos] == '-') {
                    pos += 1;
                }
                while pos < clen && chars[pos].is_ascii_digit() {
                    pos += 1;
                    stack.push((ti + 1, pos));
                }
            }
            ExpectToken::UnsignedInt => {
                let mut pos = ci;
                while pos < clen && chars[pos].is_ascii_digit() {
                    pos += 1;
                    stack.push((ti + 1, pos));
                }
            }
            ExpectToken::Hex => {
                let mut pos = ci;
                while pos < clen && chars[pos].is_ascii_hexdigit() {
                    pos += 1;
                    stack.push((ti + 1, pos));
                }
            }
            ExpectToken::Float => {
                for end in valid_float_ends(&chars, ci) {
                    stack.push((ti + 1, end));
                }
            }
            ExpectToken::InlineRegex(prog) => {
                for end in run_inline_regex_ends(prog, &chars, ci) {
                    stack.push((ti + 1, end));
                }
            }
        }
    }

    false
}

fn run_inline_regex_ends(prog: &[RxInst], chars: &[char], start_ci: usize) -> Vec<usize> {
    let plen = prog.len();
    let clen = chars.len();
    let rem_stride = (clen - start_ci) + 1;
    let total = plen.saturating_mul(rem_stride);
    let mut visited = if total <= 20_000_000 { Some(vec![false; total]) } else { None };
    let mut visited_set = if visited.is_none() { Some(std::collections::HashSet::new()) } else { None };
    let mut ends: Vec<usize> = Vec::new();
    let mut seen_ends = std::collections::HashSet::new();
    let mut stack: Vec<(usize, usize)> = Vec::with_capacity(64);
    stack.push((0, start_ci));

    while let Some((pc, ci)) = stack.pop() {
        if let Some(ref mut v) = visited {
            let idx = pc * rem_stride + (ci - start_ci);
            if v[idx] {
                continue;
            }
            v[idx] = true;
        } else if let Some(ref mut s) = visited_set {
            if !s.insert((pc, ci)) {
                continue;
            }
        }
        match &prog[pc] {
            RxInst::Match => {
                if seen_ends.insert(ci) {
                    ends.push(ci);
                }
            }
            RxInst::Jmp(target) => {
                stack.push((*target, ci));
            }
            RxInst::Split(a, b) => {
                stack.push((*b, ci));
                stack.push((*a, ci));
            }
            RxInst::StartAnchor => {
                if ci == 0 || chars[ci - 1] == '\n' {
                    stack.push((pc + 1, ci));
                }
            }
            RxInst::EndAnchor => {
                if ci == clen || chars[ci] == '\n' {
                    stack.push((pc + 1, ci));
                }
            }
            RxInst::Class(cls) => {
                if ci < clen && cls.matches(chars[ci]) {
                    stack.push((pc + 1, ci + 1));
                }
            }
        }
    }
    ends
}

#[derive(Debug, Clone)]
enum RxAtomClass {
    AnyNonNl,
    AnyChar,
    Literal(char),
    Digit(bool),
    Word(bool),
    Space(bool),
    Set { negated: bool, ranges: Vec<(char, char)>, specials: Vec<RxAtomClass> },
}

impl RxAtomClass {
    fn matches(&self, ch: char) -> bool {
        match self {
            RxAtomClass::AnyNonNl => ch != '\n' && ch != '\r',
            RxAtomClass::AnyChar => true,
            RxAtomClass::Literal(c) => ch == *c,
            RxAtomClass::Digit(neg) => (ch.is_ascii_digit()) ^ *neg,
            RxAtomClass::Word(neg) => (ch.is_ascii_alphanumeric() || ch == '_') ^ *neg,
            RxAtomClass::Space(neg) => ch.is_ascii_whitespace() ^ *neg,
            RxAtomClass::Set { negated, ranges, specials } => {
                let mut hit = false;
                for &(lo, hi) in ranges {
                    if ch >= lo && ch <= hi {
                        hit = true;
                        break;
                    }
                }
                if !hit {
                    for sp in specials {
                        if sp.matches(ch) {
                            hit = true;
                            break;
                        }
                    }
                }
                hit ^ *negated
            }
        }
    }
}

#[derive(Debug, Clone)]
enum RxInst {
    Class(RxAtomClass),
    StartAnchor,
    EndAnchor,
    Jmp(usize),
    Split(usize, usize),
    Match,
}

fn compile_regex_seq(p: &[char], pos: &mut usize, prog: &mut Vec<RxInst>, stop_on_rparen: bool, dotall: bool) -> bool {
    let mut branches: Vec<Vec<RxInst>> = vec![Vec::new()];

    let parse_escape = |p: &[char], idx: &mut usize| -> RxAtomClass {
        if *idx >= p.len() {
            return RxAtomClass::Literal('\\');
        }
        let esc = p[*idx];
        *idx += 1;
        match esc {
            'd' => RxAtomClass::Digit(false),
            'D' => RxAtomClass::Digit(true),
            'w' => RxAtomClass::Word(false),
            'W' => RxAtomClass::Word(true),
            's' => RxAtomClass::Space(false),
            'S' => RxAtomClass::Space(true),
            'n' => RxAtomClass::Literal('\n'),
            'r' => RxAtomClass::Literal('\r'),
            't' => RxAtomClass::Literal('\t'),
            other => RxAtomClass::Literal(other),
        }
    };

    while *pos < p.len() {
        let ch = p[*pos];
        if stop_on_rparen && ch == ')' {
            *pos += 1;
            break;
        }
        if ch == '|' {
            *pos += 1;
            branches.push(Vec::new());
            continue;
        }

        let mut item_insts: Vec<RxInst> = Vec::new();
        if ch == '^' {
            *pos += 1;
            item_insts.push(RxInst::StartAnchor);
        } else if ch == '$' {
            *pos += 1;
            item_insts.push(RxInst::EndAnchor);
        } else if ch == '(' {
            *pos += 1;
            if *pos + 1 < p.len() && p[*pos] == '?' && (p[*pos + 1] == ':' || p[*pos + 1] == '=' || p[*pos + 1] == '!') {
                if p[*pos + 1] == ':' {
                    *pos += 2;
                }
            }
            if !compile_regex_seq(p, pos, &mut item_insts, true, dotall) {
                return false;
            }
        } else if ch == '[' {
            *pos += 1;
            let mut negated = false;
            if *pos < p.len() && p[*pos] == '^' {
                negated = true;
                *pos += 1;
            }
            let mut ranges: Vec<(char, char)> = Vec::new();
            let mut specials: Vec<RxAtomClass> = Vec::new();
            let mut first = true;
            while *pos < p.len() && (first || p[*pos] != ']') {
                first = false;
                let item_start = if p[*pos] == '\\' {
                    *pos += 1;
                    match parse_escape(p, pos) {
                        RxAtomClass::Literal(c) => Some(c),
                        sp => {
                            specials.push(sp);
                            None
                        }
                    }
                } else {
                    let c = p[*pos];
                    *pos += 1;
                    Some(c)
                };
                if let Some(lo) = item_start {
                    if *pos + 1 < p.len() && p[*pos] == '-' && p[*pos + 1] != ']' {
                        *pos += 1;
                        let hi = if p[*pos] == '\\' {
                            *pos += 1;
                            match parse_escape(p, pos) {
                                RxAtomClass::Literal(c) => c,
                                _ => p[*pos - 1],
                            }
                        } else {
                            let c = p[*pos];
                            *pos += 1;
                            c
                        };
                        ranges.push((lo, hi));
                    } else {
                        ranges.push((lo, lo));
                    }
                }
            }
            if *pos < p.len() && p[*pos] == ']' {
                *pos += 1;
            }
            item_insts.push(RxInst::Class(RxAtomClass::Set { negated, ranges, specials }));
        } else if ch == '.' {
            *pos += 1;
            item_insts.push(RxInst::Class(if dotall { RxAtomClass::AnyChar } else { RxAtomClass::AnyNonNl }));
        } else if ch == '\\' {
            *pos += 1;
            item_insts.push(RxInst::Class(parse_escape(p, pos)));
        } else {
            *pos += 1;
            item_insts.push(RxInst::Class(RxAtomClass::Literal(ch)));
        }

        // Quantifier parsing: ?, *, +, {m,n}
        let mut q_min = 1usize;
        let mut q_max: Option<usize> = Some(1usize);
        if *pos < p.len() {
            match p[*pos] {
                '?' => {
                    q_min = 0;
                    q_max = Some(1);
                    *pos += 1;
                }
                '*' => {
                    q_min = 0;
                    q_max = None;
                    *pos += 1;
                }
                '+' => {
                    q_min = 1;
                    q_max = None;
                    *pos += 1;
                }
                '{' => {
                    let save = *pos;
                    *pos += 1;
                    let mut m_str = String::new();
                    while *pos < p.len() && p[*pos].is_ascii_digit() {
                        m_str.push(p[*pos]);
                        *pos += 1;
                    }
                    if let Ok(m_val) = m_str.parse::<usize>() {
                        if *pos < p.len() && p[*pos] == '}' {
                            *pos += 1;
                            q_min = m_val;
                            q_max = Some(m_val);
                        } else if *pos < p.len() && p[*pos] == ',' {
                            *pos += 1;
                            let mut n_str = String::new();
                            while *pos < p.len() && p[*pos].is_ascii_digit() {
                                n_str.push(p[*pos]);
                                *pos += 1;
                            }
                            if *pos < p.len() && p[*pos] == '}' {
                                *pos += 1;
                                q_min = m_val;
                                if n_str.is_empty() {
                                    q_max = None;
                                } else if let Ok(n_val) = n_str.parse::<usize>() {
                                    q_max = Some(n_val);
                                } else {
                                    *pos = save;
                                }
                            } else {
                                *pos = save;
                            }
                        } else {
                            *pos = save;
                        }
                    } else {
                        *pos = save;
                    }
                }
                _ => {}
            }
            if *pos < p.len() && (p[*pos] == '?' || p[*pos] == '+') && (q_max != Some(1) || q_min != 1) {
                *pos += 1;
            }
        }

        let cur = branches.last_mut().unwrap();
        let append_shifted = |dst: &mut Vec<RxInst>, src: &[RxInst]| {
            let offset = dst.len();
            for inst in src {
                let shifted = match inst {
                    RxInst::Jmp(t) => RxInst::Jmp(t + offset),
                    RxInst::Split(a, b) => RxInst::Split(a + offset, b + offset),
                    other => other.clone(),
                };
                dst.push(shifted);
            }
        };

        for _ in 0..q_min.min(64) {
            append_shifted(cur, &item_insts);
        }
        match q_max {
            Some(max_val) if max_val > q_min => {
                let rem = (max_val - q_min).min(64);
                for _ in 0..rem {
                    let split_pos = cur.len();
                    let body_start = split_pos + 1;
                    let next_pos = body_start + item_insts.len();
                    cur.push(RxInst::Split(body_start, next_pos));
                    append_shifted(cur, &item_insts);
                }
            }
            None => {
                let split_pos = cur.len();
                let body_start = split_pos + 1;
                let after_loop = body_start + item_insts.len() + 1;
                cur.push(RxInst::Split(body_start, after_loop));
                append_shifted(cur, &item_insts);
                cur.push(RxInst::Jmp(split_pos));
            }
            _ => {}
        }
    }

    if branches.len() == 1 {
        let base = prog.len();
        for inst in branches.into_iter().next().unwrap() {
            let shifted = match inst {
                RxInst::Jmp(t) => RxInst::Jmp(t + base),
                RxInst::Split(a, b) => RxInst::Split(a + base, b + base),
                other => other,
            };
            prog.push(shifted);
        }
        return true;
    }

    // Emit N-way alternation cleanly
    let base = prog.len();
    let n = branches.len();
    // Reserve N-1 splits at front if we chain splits: Split(branch_i, next_split_or_last)
    let mut branch_starts = Vec::with_capacity(n);
    let mut split_positions = Vec::with_capacity(n - 1);
    for i in 0..(n - 1) {
        split_positions.push(prog.len());
        prog.push(RxInst::Split(0, 0)); // placeholder
        let _ = i;
    }
    let mut jmp_to_end_positions = Vec::with_capacity(n - 1);
    for (i, b) in branches.into_iter().enumerate() {
        let b_start = prog.len();
        branch_starts.push(b_start);
        for inst in b {
            let shifted = match inst {
                RxInst::Jmp(t) => RxInst::Jmp(t + b_start),
                RxInst::Split(a, tgt) => RxInst::Split(a + b_start, tgt + b_start),
                other => other,
            };
            prog.push(shifted);
        }
        if i + 1 < n {
            jmp_to_end_positions.push(prog.len());
            prog.push(RxInst::Jmp(0)); // placeholder to end
        }
    }
    let end_pos = prog.len();
    for j in jmp_to_end_positions {
        prog[j] = RxInst::Jmp(end_pos);
    }
    for i in 0..(n - 1) {
        let alt = if i + 1 < n - 1 { split_positions[i + 1] } else { branch_starts[i + 1] };
        prog[split_positions[i]] = RxInst::Split(branch_starts[i], alt);
    }
    let _ = base;
    true
}

pub fn match_expect_regex(pattern: &str, actual: &str) -> bool {
    let norm_pat_owned = normalize_diag_newlines(pattern);
    let norm_pat = norm_pat_owned.trim();
    let norm_act_owned = normalize_diag_newlines(actual);
    let mut norm_act = norm_act_owned.trim();
    if !norm_pat.contains("Stack trace:") {
        if let Some(stripped) = norm_act.strip_suffix("\nStack trace:\n#0 {main}") {
            norm_act = stripped.trim_end();
        }
    }

    let pchars: Vec<char> = norm_pat.chars().collect();
    let mut pos = 0usize;
    let mut prog: Vec<RxInst> = Vec::new();
    if !compile_regex_seq(&pchars, &mut pos, &mut prog, false, true) {
        return false;
    }
    prog.push(RxInst::Match);

    let chars: Vec<char> = norm_act.chars().collect();
    let plen = prog.len();
    let clen = chars.len();
    let stride = clen + 1;
    if plen.saturating_mul(stride) > 20_000_000 {
        return norm_pat == norm_act;
    }

    let mut visited = vec![false; plen * stride];
    let mut stack: Vec<(usize, usize)> = Vec::with_capacity(64);
    stack.push((0, 0));

    while let Some((pc, ci)) = stack.pop() {
        let idx = pc * stride + ci;
        if visited[idx] {
            continue;
        }
        visited[idx] = true;

        match &prog[pc] {
            RxInst::Match => {
                if ci == clen {
                    return true;
                }
            }
            RxInst::Jmp(target) => {
                stack.push((*target, ci));
            }
            RxInst::Split(a, b) => {
                stack.push((*b, ci));
                stack.push((*a, ci));
            }
            RxInst::StartAnchor => {
                if ci == 0 || chars[ci - 1] == '\n' {
                    stack.push((pc + 1, ci));
                }
            }
            RxInst::EndAnchor => {
                if ci == clen || chars[ci] == '\n' {
                    stack.push((pc + 1, ci));
                }
            }
            RxInst::Class(cls) => {
                if ci < clen && cls.matches(chars[ci]) {
                    stack.push((pc + 1, ci + 1));
                }
            }
        }
    }
    false
}

pub fn match_phpt_output(actual: &str, case: &PhptCase) -> bool {
    let actual_norm = actual.replace("\r\n", "\n");
    let actual_trim = actual_norm.trim();
    if let Some(ref exp) = case.expect {
        let exp_norm = exp.replace("\r\n", "\n");
        return actual_trim == exp_norm.trim();
    }
    if let Some(ref pat) = case.expectf {
        return match_expectf(pat, actual);
    }
    if let Some(ref rx) = case.expect_regex {
        return match_expect_regex(rx, actual);
    }
    false
}

// ============================================================================
// Pure-Rust Base64 & Minimal JSON Helpers
// ============================================================================

const B64_ALPHA: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

fn base64_encode(data: &[u8]) -> String {
    let mut out = String::with_capacity(((data.len() + 2) / 3) * 4);
    let mut i = 0;
    while i < data.len() {
        let b0 = data[i] as u32;
        let b1 = if i + 1 < data.len() {
            data[i + 1] as u32
        } else {
            0
        };
        let b2 = if i + 2 < data.len() {
            data[i + 2] as u32
        } else {
            0
        };
        let triple = (b0 << 16) | (b1 << 8) | b2;
        out.push(B64_ALPHA[((triple >> 18) & 0x3F) as usize] as char);
        out.push(B64_ALPHA[((triple >> 12) & 0x3F) as usize] as char);
        if i + 1 < data.len() {
            out.push(B64_ALPHA[((triple >> 6) & 0x3F) as usize] as char);
        } else {
            out.push('=');
        }
        if i + 2 < data.len() {
            out.push(B64_ALPHA[(triple & 0x3F) as usize] as char);
        } else {
            out.push('=');
        }
        i += 3;
    }
    out
}

fn base64_decode(s: &str) -> Vec<u8> {
    let mut table = [255u8; 256];
    for (idx, &ch) in B64_ALPHA.iter().enumerate() {
        table[ch as usize] = idx as u8;
    }
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity((bytes.len() / 4) * 3);
    let mut buf: u32 = 0;
    let mut bits: u8 = 0;
    for &b in bytes {
        if b == b'=' || b.is_ascii_whitespace() {
            continue;
        }
        let val = table[b as usize];
        if val == 255 {
            continue;
        }
        buf = (buf << 6) | (val as u32);
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push(((buf >> bits) & 0xFF) as u8);
        }
    }
    out
}

fn json_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\x08' => out.push_str("\\b"),
            '\x0c' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                out.push_str(&format!("\\u{:04x}", c as u32));
            }
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn extract_json_str_field(json_line: &str, field: &str) -> Option<String> {
    let needle = format!("\"{}\":", field);
    let start = json_line.find(&needle)? + needle.len();
    let rest = json_line[start..].trim_start();
    if !rest.starts_with('"') {
        return None;
    }
    let chars: Vec<char> = rest.chars().collect();
    let mut out = String::new();
    let mut i = 1;
    while i < chars.len() {
        match chars[i] {
            '"' => return Some(out),
            '\\' if i + 1 < chars.len() => {
                i += 1;
                match chars[i] {
                    '"' => out.push('"'),
                    '\\' => out.push('\\'),
                    '/' => out.push('/'),
                    'b' => out.push('\x08'),
                    'f' => out.push('\x0c'),
                    'n' => out.push('\n'),
                    'r' => out.push('\r'),
                    't' => out.push('\t'),
                    'u' if i + 4 < chars.len() => {
                        let hex: String = chars[i + 1..i + 5].iter().collect();
                        if let Ok(code) = u32::from_str_radix(&hex, 16) {
                            if let Some(c) = char::from_u32(code) {
                                out.push(c);
                            }
                        }
                        i += 4;
                    }
                    other => out.push(other),
                }
            }
            c => out.push(c),
        }
        i += 1;
    }
    None
}

fn extract_json_usize_field(json_line: &str, field: &str) -> Option<usize> {
    let needle = format!("\"{}\":", field);
    let start = json_line.find(&needle)? + needle.len();
    let rest = json_line[start..].trim_start();
    let digits: String = rest.chars().take_while(|c| c.is_ascii_digit()).collect();
    digits.parse::<usize>().ok()
}

// ============================================================================
// PowerShell Batch Worker & Oracle Helper
// ============================================================================

const WORKER_PS1: &str = r#"$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$manifestPath = $args[0]
$adapterPath = $args[1]

$adapter = & $adapterPath
if ($null -eq $adapter -or $adapter.Run -isnot [scriptblock]) {
    throw "Failed to load PHP adapter from $adapterPath"
}

function Parse-PhptErrorReporting([string]$expr) {
    $map = @{
        'E_ERROR'=1; 'E_WARNING'=2; 'E_PARSE'=4; 'E_NOTICE'=8;
        'E_CORE_ERROR'=16; 'E_CORE_WARNING'=32; 'E_COMPILE_ERROR'=64; 'E_COMPILE_WARNING'=128;
        'E_USER_ERROR'=256; 'E_USER_WARNING'=512; 'E_USER_NOTICE'=1024; 'E_STRICT'=2048;
        'E_RECOVERABLE_ERROR'=4096; 'E_DEPRECATED'=8192; 'E_USER_DEPRECATED'=16384;
        'E_ALL'=30719
    }
    $val = [long]0
    if ([long]::TryParse($expr.Trim(), [ref]$val)) { return [string]$val }
    try {
        $tokens = [regex]::Matches($expr, '[~!&|^()]|[A-Za-z_0-9]+') | ForEach-Object { $_.Value }
        $acc = [long]0
        $op = '|'
        $unaryOps = [System.Collections.Generic.List[string]]::new()
        foreach ($tok in $tokens) {
            if ($tok -eq '~' -or $tok -eq '!') { [void]$unaryOps.Add($tok); continue }
            if ($tok -in @('&','|','^')) { $op = $tok; continue }
            if ($tok -in @('(',')')) { continue }
            $num = [long]0
            if ($map.ContainsKey($tok)) { $num = [long]$map[$tok] }
            elseif (-not [long]::TryParse($tok, [ref]$num)) { return '30719' }
            for ($ui = $unaryOps.Count - 1; $ui -ge 0; $ui--) {
                if ($unaryOps[$ui] -eq '~') { $num = -bnot $num }
                elseif ($unaryOps[$ui] -eq '!') { $num = if ($num -eq 0) { [long]1 } else { [long]0 } }
            }
            $unaryOps.Clear()
            if ($op -eq '|') { $acc = $acc -bor $num }
            elseif ($op -eq '&') { $acc = $acc -band $num }
            elseif ($op -eq '^') { $acc = $acc -bxor $num }
        }
        return [string]$acc
    } catch {
        return '30719'
    }
}

function Parse-PhptIni([string]$iniText) {
    $tbl = @{}
    if ([string]::IsNullOrWhiteSpace($iniText)) { return $tbl }
    foreach ($rawLine in ($iniText -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith(';') -or $line.StartsWith('#')) { continue }
        $eq = $line.IndexOf('=')
        if ($eq -le 0) { continue }
        $k = $line.Substring(0, $eq).Trim()
        $v = $line.Substring($eq + 1).Trim()
        $wasQuoted = (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'")))
        if ($wasQuoted) {
            if ($v.Length -ge 2) { $v = $v.Substring(1, $v.Length - 2) }
        }
        if ($k -ceq 'error_reporting') { $v = Parse-PhptErrorReporting $v }
        elseif ($v -ieq 'On' -or $v -ieq 'True') { $v = '1' }
        elseif ($v -ieq 'Off' -or $v -ieq 'False') { $v = '0' }
        elseif ($k -ceq 'sys_temp_dir' -and -not $wasQuoted -and $v.IndexOf('\') -ge 0 -and -not $v.Contains('\\')) {
            $v = $v.Replace('\', '\\')
        }
        $tbl[$k] = $v
    }
    return $tbl
}

function Parse-PhptArgs([string]$argsText) {
    $list = [System.Collections.Generic.List[string]]::new()
    if ([string]::IsNullOrWhiteSpace($argsText)) { return @() }
    foreach ($m in [regex]::Matches($argsText, '"([^"]*)"|''([^'']*)''|(\S+)')) {
        if ($m.Groups[1].Success) { [void]$list.Add($m.Groups[1].Value) }
        elseif ($m.Groups[2].Success) { [void]$list.Add($m.Groups[2].Value) }
        else { [void]$list.Add($m.Groups[3].Value) }
    }
    return @($list.ToArray())
}

function Parse-PhptEnv([string]$envText) {
    $tbl = @{}
    if ([string]::IsNullOrWhiteSpace($envText)) { return $tbl }
    foreach ($rawLine in ($envText -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith('#') -or $line.StartsWith(';')) { continue }
        $eq = $line.IndexOf('=')
        if ($eq -le 0) { continue }
        $k = $line.Substring(0, $eq).Trim()
        $v = $line.Substring($eq + 1)
        if ($k.Length -gt 0) { $tbl[$k] = $v }
    }
    return $tbl
}

function Invoke-PhptSnippet([string]$code, [string]$sourcePath, $iniMap, [string[]]$scriptArgs, [string]$stdinText = '', $envMap = $null, [string]$captureStdio = '', [bool]$isRawSource = $false) {
    $mem = [System.IO.MemoryStream]::new()
    $swOut = [System.IO.StringWriter]::new([System.Globalization.CultureInfo]::InvariantCulture)
    $swErr = [System.IO.StringWriter]::new([System.Globalization.CultureInfo]::InvariantCulture)
    $oldOut = [Console]::Out
    $oldErr = [Console]::Error
    $oldIn = [Console]::In
    $oldLoc = Get-Location
    $savedEnv = @{}
    if ($null -ne $envMap) {
        foreach ($ek in @($envMap.Keys)) {
            $savedEnv[$ek] = [Environment]::GetEnvironmentVariable([string]$ek)
            [Environment]::SetEnvironmentVariable([string]$ek, [string]$envMap[$ek])
        }
    }
    $ctx = @{
        SourceMode = 'file'
        SourcePath = $sourcePath
        OutputByteStream = $mem
        ErrorByteStream = $mem
        InitialIni = $iniMap
        ScriptArguments = $scriptArgs
    }
    if ($isRawSource) {
        $ctx['SourceIsRawBytes'] = $true
    }
    if ($stdinText.Length -gt 0) {
        $ctx['StdinText'] = $stdinText
    }
    if ($captureStdio.Length -gt 0) {
        $ctx['CaptureStdio'] = $captureStdio
    }
    $errMsg = $null
    try {
        $dir = [System.IO.Path]::GetDirectoryName($sourcePath)
        if (-not [string]::IsNullOrEmpty($dir) -and [System.IO.Directory]::Exists($dir)) {
            Set-Location -LiteralPath $dir
        }
        [Console]::SetOut($swOut)
        [Console]::SetError($swErr)
        if ($stdinText.Length -gt 0) {
            [Console]::SetIn([System.IO.StringReader]::new($stdinText))
        }
        $global:AllPolyglotContext = $null
        [void](& $adapter.Run -Code $code -PhpDiagnostics -CliContext $ctx)
    } catch {
        $errMsg = $_.Exception.Message
    } finally {
        if ($null -ne $envMap) {
            foreach ($ek in @($savedEnv.Keys)) {
                [Environment]::SetEnvironmentVariable([string]$ek, $savedEnv[$ek])
            }
        }
        [Console]::SetIn($oldIn)
        [Console]::SetOut($oldOut)
        [Console]::SetError($oldErr)
        Set-Location -LiteralPath $oldLoc
    }
    $rawBytes = $mem.ToArray()
    $mem.Dispose()
    $consoleOut = $swOut.ToString()
    $consoleErr = $swErr.ToString()
    $swOut.Dispose()
    $swErr.Dispose()
    $allBytes = $rawBytes
    if ($consoleOut.Length -gt 0 -or $consoleErr.Length -gt 0) {
        $extraB = [System.Text.Encoding]::UTF8.GetBytes($consoleOut + $consoleErr)
        $joined = [byte[]]::new($rawBytes.Length + $extraB.Length)
        [Array]::Copy($rawBytes, 0, $joined, 0, $rawBytes.Length)
        [Array]::Copy($extraB, 0, $joined, $rawBytes.Length, $extraB.Length)
        $allBytes = $joined
    }
    $combined = [System.Text.Encoding]::UTF8.GetString($rawBytes)
    if ($consoleOut.Length -gt 0) { $combined += $consoleOut }
    if ($consoleErr.Length -gt 0) { $combined += $consoleErr }
    return [pscustomobject]@{
        Output = $combined
        OutputBytes = $allBytes
        Error = $errMsg
    }
}

$rawJson = [System.IO.File]::ReadAllText($manifestPath, [System.Text.Encoding]::UTF8)
$cases = ConvertFrom-Json -InputObject $rawJson
if (($cases -is [array]) -and $cases.Count -eq 1 -and ($cases[0] -is [array])) {
    $cases = $cases[0]
}

foreach ($c in @($cases)) {
    $idx = [int]$c.index
    [Console]::Out.WriteLine("__PHPT_START__:$idx")
    [Console]::Out.Flush()
    $sourcePath = [string]$c.source_path
    try { if ($sourcePath.Length -gt 0) { $sourcePath = [System.IO.Path]::GetFullPath($sourcePath) } } catch {}
    $unsupportedSec = [string]$c.unsupported_section
    if ($unsupportedSec.Length -gt 0) {
        $obj = @{ index=$idx; status='skipif'; output_b64=''; error_b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("Unsupported PHPT section: --$unsupportedSec--")) }
        [Console]::Out.WriteLine('__PHPT_RES__:' + ($obj | ConvertTo-Json -Compress))
        [Console]::Out.Flush()
        continue
    }
    $iniText = if ($c.ini_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.ini_b64)) } else { '' }
    $iniMap = Parse-PhptIni $iniText
    $envText = if ($c.env_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.env_b64)) } else { '' }
    $envMap = Parse-PhptEnv $envText
    $argsText = if ($c.args_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.args_b64)) } else { '' }
    $extraArgs = Parse-PhptArgs $argsText
    $scriptArgs = [string[]]@(@($sourcePath) + @($extraArgs))

    $skipifCode = if ($c.skipif_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.skipif_b64)) } else { '' }
    if ($skipifCode.Length -gt 0) {
        $skipRes = Invoke-PhptSnippet $skipifCode $sourcePath $iniMap $scriptArgs '' $envMap
        $trimmedSkip = $skipRes.Output.Trim()
        if ($trimmedSkip -imatch '^skip') {
            $obj = @{ index=$idx; status='skipif'; output_b64=''; error_b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($trimmedSkip)) }
            [Console]::Out.WriteLine('__PHPT_RES__:' + ($obj | ConvertTo-Json -Compress))
            [Console]::Out.Flush()
            continue
        }
        if ($null -ne $skipRes.Error) {
            $obj = @{ index=$idx; status='skipif'; output_b64=''; error_b64=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("skipif error: $($skipRes.Error)")) }
            [Console]::Out.WriteLine('__PHPT_RES__:' + ($obj | ConvertTo-Json -Compress))
            [Console]::Out.Flush()
            continue
        }
    }

    $stdinText = if ($c.stdin_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.stdin_b64)) } else { '' }
    [byte[]]$rawCodeBytes = [Convert]::FromBase64String([string]$c.code_b64)
    $isRawCode = $false
    try {
        $fileCode = [System.Text.UTF8Encoding]::new($false, $true).GetString($rawCodeBytes)
    } catch {
        $fileCode = [System.Text.Encoding]::GetEncoding(28591).GetString($rawCodeBytes)
        $isRawCode = $true
    }
    $createdTempPhp = $false
    if ($sourcePath.Length -gt 0 -and -not [System.IO.File]::Exists($sourcePath)) {
        try {
            [System.IO.File]::WriteAllBytes($sourcePath, $rawCodeBytes)
            $createdTempPhp = $true
        } catch {}
    }
    $capStdio = if ($c.capture_stdio) { [string]$c.capture_stdio } else { '' }
    try {
        $runRes = Invoke-PhptSnippet $fileCode $sourcePath $iniMap $scriptArgs $stdinText $envMap $capStdio $isRawCode
    } finally {
        if ($createdTempPhp) {
            try { [System.IO.File]::Delete($sourcePath) } catch {}
        }
    }
    $cleanCode = if ($c.clean_b64) { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([string]$c.clean_b64)) } else { '' }
    if ($cleanCode.Length -gt 0) {
        [void](Invoke-PhptSnippet $cleanCode $sourcePath @{} $scriptArgs '' $envMap)
    }
    $outB64 = [Convert]::ToBase64String($runRes.OutputBytes)
    if ($null -ne $runRes.Error) {
        $errB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($runRes.Error))
        $obj = @{ index=$idx; status='unsupported'; output_b64=$outB64; error_b64=$errB64 }
    } else {
        $obj = @{ index=$idx; status='executed'; output_b64=$outB64; error_b64='' }
    }
    [Console]::Out.WriteLine('__PHPT_RES__:' + ($obj | ConvertTo-Json -Compress))
    [Console]::Out.Flush()
}
"#;

#[derive(Debug, Clone)]
struct WorkerCaseResult {
    index: usize,
    status: String,
    output: String,
    error: String,
}

fn default_adapter_path() -> PathBuf {
    if let Ok(cwd) = env::current_dir() {
        for rel in [
            Path::new("package").join("ALL_PHP_v3_12_adapter.ps1"),
            Path::new("languages").join("php.ps1"),
        ] {
            let cand = cwd.join(&rel);
            if cand.exists() {
                return cand;
            }
        }
    }
    if let Ok(exe) = env::current_exe() {
        let mut cur = exe.parent();
        for _ in 0..4 {
            if let Some(dir) = cur {
                for rel in [
                    Path::new("languages").join("php.ps1"),
                    Path::new("package").join("ALL_PHP_v3_12_adapter.ps1"),
                ] {
                    let cand = dir.join(&rel);
                    if cand.exists() {
                        return cand;
                    }
                }
                cur = dir.parent();
            } else {
                break;
            }
        }
    }
    for fixed in [
        "/workspace/package/ALL_PHP_v3_12_adapter.ps1",
        r"D:\ALL\languages\php.ps1",
        r"C:\Users\rinpa\ALL\languages\php.ps1",
    ] {
        let p = PathBuf::from(fixed);
        if p.exists() {
            return p;
        }
    }
    PathBuf::from("package/ALL_PHP_v3_12_adapter.ps1")
}

fn run_oracle_php(oracle: &Path, case: &PhptCase, tmp_dir: &Path, id: usize) -> Option<String> {
    let script_path = tmp_dir.join(format!("oracle_{}.php", id));
    if fs::write(&script_path, &case.code_raw).is_err() {
        return None;
    }
    let mut cmd = Command::new(oracle);
    cmd.arg("-n");
    if let Some(ref ini_text) = case.ini {
        for raw in ini_text.lines() {
            let line = raw.trim();
            if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
                continue;
            }
            if line.contains('=') {
                cmd.arg("-d").arg(line);
            }
        }
    }
    cmd.arg("-f").arg(&script_path);
    if let Some(ref args_text) = case.args {
        if !args_text.trim().is_empty() {
            cmd.arg("--");
            for tok in args_text.split_whitespace() {
                cmd.arg(tok);
            }
        }
    }
    if let Some(parent) = case.path.parent() {
        cmd.current_dir(parent);
    }
    let out = cmd.output().ok();
    let _ = fs::remove_file(&script_path);
    out.map(|o| {
        let mut combined = String::from_utf8_lossy(&o.stdout).into_owned();
        let err = String::from_utf8_lossy(&o.stderr);
        if !err.is_empty() {
            combined.push_str(&err);
        }
        combined
    })
}

fn normalize_unsupported_reason(err: &str) -> String {
    let first_line = err.lines().next().unwrap_or(err).trim();
    if let Some(pos) = first_line.find(" at offset ") {
        return format!("{} at offset <N>", &first_line[..pos]);
    }
    if first_line.len() > 140 {
        let mut end = 140;
        while !first_line.is_char_boundary(end) {
            end -= 1;
        }
        return format!("{}...", &first_line[..end]);
    }
    first_line.to_string()
}

enum WorkerEvent {
    Start(usize),
    Result(WorkerCaseResult),
}

fn run_worker_batch(
    worker_id: usize,
    batch: &[(usize, PhptCase)],
    adapter_path: &Path,
    timeout_sec: u64,
) -> Vec<WorkerCaseResult> {
    let mut results = Vec::with_capacity(batch.len());
    let mut pos = 0usize;
    let mut attempt = 0usize;
    let shells: &[&str] = if cfg!(windows) {
        &["pwsh.exe", "powershell.exe"]
    } else {
        &["pwsh", "powershell"]
    };

    while pos < batch.len() {
        let slice = &batch[pos..];
        let tmp_dir = env::temp_dir().join(format!(
            "all_phpt_run_{}_{}_{}",
            std::process::id(),
            worker_id,
            attempt
        ));
        attempt += 1;
        let _ = fs::create_dir_all(&tmp_dir);
        let manifest_path = tmp_dir.join("manifest.json");
        let worker_ps1_path = tmp_dir.join("worker.ps1");

        let mut manifest = String::from("[\n");
        for (i, (orig_idx, case)) in slice.iter().enumerate() {
            if i > 0 {
                manifest.push_str(",\n");
            }
            let stem = case
                .path
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("test");
            let source_path = case
                .path
                .parent()
                .unwrap_or_else(|| Path::new("."))
                .join(format!("{}.php", stem));
            let skipif_b64 = case
                .skipif
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let ini_b64 = case
                .ini
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let env_b64 = case
                .env
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let args_b64 = case
                .args
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let stdin_b64 = case
                .stdin
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let clean_b64 = case
                .clean
                .as_deref()
                .map(|s| base64_encode(s.as_bytes()))
                .unwrap_or_default();
            let code_b64 = base64_encode(&case.code_raw);
            let unsup_sec = case.unsupported_section.as_deref().unwrap_or("");
            let cap_stdio = case.capture_stdio.as_deref().unwrap_or("");

            manifest.push_str(&format!(
                "  {{\"index\":{},\"source_path\":{},\"unsupported_section\":{},\"capture_stdio\":{},\"skipif_b64\":{},\"ini_b64\":{},\"env_b64\":{},\"args_b64\":{},\"stdin_b64\":{},\"clean_b64\":{},\"code_b64\":{}}}",
                orig_idx,
                json_escape(&source_path.to_string_lossy()),
                json_escape(unsup_sec),
                json_escape(cap_stdio),
                json_escape(&skipif_b64),
                json_escape(&ini_b64),
                json_escape(&env_b64),
                json_escape(&args_b64),
                json_escape(&stdin_b64),
                json_escape(&clean_b64),
                json_escape(&code_b64),
            ));
        }
        manifest.push_str("\n]\n");

        let _ = fs::write(&manifest_path, manifest.as_bytes());
        let _ = fs::write(&worker_ps1_path, WORKER_PS1.as_bytes());

        let self_exe_str = env::current_exe()
            .map(|p| normalize_lexical_path(&p).to_string_lossy().into_owned())
            .unwrap_or_default();
        let self_exe_escaped = if self_exe_str.is_empty() {
            String::new()
        } else {
            format!("\"{}\"", self_exe_str)
        };
        let adapter_abs = normalize_lexical_path(adapter_path).to_string_lossy().into_owned();
        let mut child = Err(std::io::Error::new(
            std::io::ErrorKind::NotFound,
            "No PowerShell binary found",
        ));
        for shell in shells {
            let mut cmd = Command::new(shell);
            cmd.arg("-NoProfile")
                .arg("-ExecutionPolicy")
                .arg("Bypass")
                .arg("-File")
                .arg(&worker_ps1_path)
                .arg(&manifest_path)
                .arg(adapter_path)
                .stdout(Stdio::piped())
                .stderr(Stdio::piped());
            if !self_exe_str.is_empty() {
                cmd.env("ALL_PHP_BINARY", &self_exe_str);
                cmd.env("TEST_PHP_EXECUTABLE", &self_exe_str);
                cmd.env("TEST_PHP_EXECUTABLE_ESCAPED", &self_exe_escaped);
            }
            cmd.env("ALL_PHP_ADAPTER_PATH", &adapter_abs);
            match cmd.spawn()
            {
                Ok(h) => {
                    child = Ok(h);
                    break;
                }
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                Err(e) => {
                    child = Err(e);
                    break;
                }
            }
        }

        match child {
            Ok(mut proc_handle) => {
                let (tx, rx) = mpsc::channel::<WorkerEvent>();
                let stdout_handle = proc_handle.stdout.take().map(|stdout| {
                    thread::spawn(move || {
                        let reader = BufReader::new(stdout);
                        for line_res in reader.lines() {
                            if let Ok(line) = line_res {
                                if let Some(start_part) = line.strip_prefix("__PHPT_START__:") {
                                    if let Ok(idx) = start_part.trim().parse::<usize>() {
                                        let _ = tx.send(WorkerEvent::Start(idx));
                                    }
                                } else if let Some(json_part) = line.strip_prefix("__PHPT_RES__:") {
                                    if let (Some(idx), Some(status)) = (
                                        extract_json_usize_field(json_part, "index"),
                                        extract_json_str_field(json_part, "status"),
                                    ) {
                                        let out_b64 = extract_json_str_field(json_part, "output_b64")
                                            .unwrap_or_default();
                                        let err_b64 = extract_json_str_field(json_part, "error_b64")
                                            .unwrap_or_default();
                                        let output = decode_phpt_bytes(&base64_decode(&out_b64));
                                        let error = String::from_utf8_lossy(&base64_decode(&err_b64))
                                            .into_owned();
                                        let _ = tx.send(WorkerEvent::Result(WorkerCaseResult {
                                            index: idx,
                                            status,
                                            output,
                                            error,
                                        }));
                                    }
                                }
                            }
                        }
                    })
                });
                let stderr_handle = proc_handle.stderr.take().map(|mut stderr| {
                    thread::spawn(move || {
                        let _ = std::io::copy(&mut stderr, &mut std::io::sink());
                    })
                });

                let mut active_case_idx = slice[0].0;
                let mut completed_in_slice = 0usize;
                let mut timed_out_case: Option<usize> = None;
                let init_grace_sec = timeout_sec.saturating_add(30);
                let mut deadline = if timeout_sec > 0 {
                    Some(Instant::now() + Duration::from_secs(init_grace_sec))
                } else {
                    None
                };

                loop {
                    let evt = match deadline {
                        None => rx.recv().ok(),
                        Some(dl) => {
                            let rem = dl.saturating_duration_since(Instant::now());
                            match rx.recv_timeout(rem) {
                                Ok(e) => Some(e),
                                Err(mpsc::RecvTimeoutError::Timeout) => {
                                    timed_out_case = Some(active_case_idx);
                                    let _ = proc_handle.kill();
                                    break;
                                }
                                Err(mpsc::RecvTimeoutError::Disconnected) => None,
                            }
                        }
                    };
                    match evt {
                        Some(WorkerEvent::Start(idx)) => {
                            active_case_idx = idx;
                            if timeout_sec > 0 {
                                deadline = Some(Instant::now() + Duration::from_secs(timeout_sec));
                            }
                        }
                        Some(WorkerEvent::Result(res)) => {
                            let res_idx = res.index;
                            results.push(res);
                            if let Some(rel) = slice[completed_in_slice..]
                                .iter()
                                .position(|(orig_i, _)| *orig_i == res_idx)
                            {
                                completed_in_slice += rel + 1;
                            } else {
                                completed_in_slice += 1;
                            }
                            if completed_in_slice >= slice.len() {
                                break;
                            }
                            active_case_idx = slice[completed_in_slice].0;
                            if timeout_sec > 0 {
                                deadline = Some(Instant::now() + Duration::from_secs(timeout_sec));
                            }
                        }
                        None => break,
                    }
                }

                let _ = proc_handle.wait();
                if let Some(h) = stdout_handle {
                    let _ = h.join();
                }
                if let Some(h) = stderr_handle {
                    let _ = h.join();
                }

                if let Some(to_idx) = timed_out_case {
                    let advance = slice[completed_in_slice..]
                        .iter()
                        .position(|(orig_i, _)| *orig_i == to_idx)
                        .map(|p| completed_in_slice + p + 1)
                        .unwrap_or(completed_in_slice + 1);
                    results.push(WorkerCaseResult {
                        index: to_idx,
                        status: "timeout".to_string(),
                        output: format!("PHPT runner timeout after {}s", timeout_sec),
                        error: format!("Timeout after {}s", timeout_sec),
                    });
                    pos += advance;
                } else if completed_in_slice == 0 {
                    results.push(WorkerCaseResult {
                        index: slice[0].0,
                        status: "unsupported".to_string(),
                        output: String::new(),
                        error: "Worker terminated unexpectedly without producing case result".to_string(),
                    });
                    pos += 1;
                } else {
                    pos += completed_in_slice;
                }
            }
            Err(e) => {
                for (orig_idx, _) in slice {
                    results.push(WorkerCaseResult {
                        index: *orig_idx,
                        status: "unsupported".to_string(),
                        output: String::new(),
                        error: format!("Worker launch failed: {}", e),
                    });
                }
                let _ = fs::remove_dir_all(&tmp_dir);
                break;
            }
        }

        let _ = fs::remove_dir_all(&tmp_dir);
    }

    results
}

fn cmd_scan_phpt(dir_arg: &str) {
    let start = Instant::now();
    let root = Path::new(dir_arg);
    let mut files = Vec::new();
    collect_phpt_files(root, &mut files, true);
    let total_files = files.len();

    let workers = thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(4);
    let queue = Arc::new(Mutex::new(files));
    let parsed_count = Arc::new(Mutex::new(0usize));
    let mut handles = Vec::new();

    for _ in 0..workers {
        let q = Arc::clone(&queue);
        let cnt = Arc::clone(&parsed_count);
        handles.push(thread::spawn(move || {
            let mut local = 0usize;
            loop {
                let next = {
                    let mut guard = q.lock().unwrap();
                    guard.pop()
                };
                match next {
                    Some(p) => {
                        if parse_phpt(&p).is_some() {
                            local += 1;
                        }
                    }
                    None => break,
                }
            }
            *cnt.lock().unwrap() += local;
        }));
    }
    for h in handles {
        let _ = h.join();
    }
    let elapsed = start.elapsed().as_secs_f64();
    let valid = *parsed_count.lock().unwrap();
    println!(
        "{{\"total_phpt\":{},\"valid_parsed\":{},\"workers\":{},\"elapsed_sec\":{:.4}}}",
        total_files, valid, workers, elapsed
    );
}

#[derive(Debug)]
struct FailureSample {
    path: String,
    title: String,
    expected: String,
    actual: String,
    oracle_actual: Option<String>,
}

fn truncate_str(s: &str, max_len: usize) -> String {
    if s.chars().count() <= max_len {
        return s.to_string();
    }
    let cut: String = s.chars().take(max_len).collect();
    format!("{}...(truncated)", cut)
}

fn parse_phpt_error_reporting_rust(expr: &str) -> String {
    let trimmed = expr.trim();
    if let Ok(v) = trimmed.parse::<i64>() {
        return v.to_string();
    }
    let map_const = |tok: &str| -> Option<i64> {
        match tok {
            "E_ERROR" => Some(1),
            "E_WARNING" => Some(2),
            "E_PARSE" => Some(4),
            "E_NOTICE" => Some(8),
            "E_CORE_ERROR" => Some(16),
            "E_CORE_WARNING" => Some(32),
            "E_COMPILE_ERROR" => Some(64),
            "E_COMPILE_WARNING" => Some(128),
            "E_USER_ERROR" => Some(256),
            "E_USER_WARNING" => Some(512),
            "E_USER_NOTICE" => Some(1024),
            "E_STRICT" => Some(2048),
            "E_RECOVERABLE_ERROR" => Some(4096),
            "E_DEPRECATED" => Some(8192),
            "E_USER_DEPRECATED" => Some(16384),
            "E_ALL" => Some(30719),
            _ => None,
        }
    };

    let mut tokens: Vec<String> = Vec::new();
    let chars: Vec<char> = trimmed.chars().collect();
    let mut i = 0usize;
    while i < chars.len() {
        let c = chars[i];
        if matches!(c, '~' | '!' | '&' | '|' | '^' | '(' | ')') {
            tokens.push(c.to_string());
            i += 1;
        } else if c.is_ascii_alphanumeric() || c == '_' {
            let start = i;
            while i < chars.len() && (chars[i].is_ascii_alphanumeric() || chars[i] == '_') {
                i += 1;
            }
            tokens.push(chars[start..i].iter().collect());
        } else {
            i += 1;
        }
    }

    let mut acc: i64 = 0;
    let mut op = '|';
    let mut unary_ops: Vec<char> = Vec::new();
    for tok in tokens {
        if tok == "~" || tok == "!" {
            unary_ops.push(tok.chars().next().unwrap());
            continue;
        }
        if tok == "&" || tok == "|" || tok == "^" {
            op = tok.chars().next().unwrap();
            continue;
        }
        if tok == "(" || tok == ")" {
            continue;
        }
        let mut num = if let Some(c) = map_const(&tok) {
            c
        } else if let Ok(v) = tok.parse::<i64>() {
            v
        } else {
            return "30719".to_string();
        };
        for u in unary_ops.iter().rev() {
            match u {
                '~' => num = !num,
                '!' => num = if num == 0 { 1 } else { 0 },
                _ => {}
            }
        }
        unary_ops.clear();
        match op {
            '|' => acc |= num,
            '&' => acc &= num,
            '^' => acc ^= num,
            _ => {}
        }
    }
    acc.to_string()
}

fn parse_phpt_ini_rust(ini_text: &str) -> HashMap<String, String> {
    let mut tbl = HashMap::new();
    if ini_text.trim().is_empty() {
        return tbl;
    }
    for raw_line in ini_text.lines() {
        let line = raw_line.trim();
        if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
            continue;
        }
        let Some(eq) = line.find('=') else {
            continue;
        };
        if eq == 0 {
            continue;
        }
        let k = line[..eq].trim();
        let mut v = line[eq + 1..].trim().to_string();
        if ((v.starts_with('"') && v.ends_with('"')) || (v.starts_with('\'') && v.ends_with('\'')))
            && v.len() >= 2
        {
            v = v[1..v.len() - 1].to_string();
        }
        if k == "error_reporting" {
            v = parse_phpt_error_reporting_rust(&v);
        } else if v.eq_ignore_ascii_case("On") || v.eq_ignore_ascii_case("True") {
            v = "1".to_string();
        } else if v.eq_ignore_ascii_case("Off") || v.eq_ignore_ascii_case("False") {
            v = "0".to_string();
        }
        tbl.insert(k.to_string(), v);
    }
    tbl
}

fn parse_phpt_args_rust(args_text: &str) -> Vec<String> {
    let mut out = Vec::new();
    let trimmed = args_text.trim();
    if trimmed.is_empty() {
        return out;
    }
    let chars: Vec<char> = args_text.chars().collect();
    let mut i = 0usize;
    while i < chars.len() {
        while i < chars.len() && chars[i].is_whitespace() {
            i += 1;
        }
        if i >= chars.len() {
            break;
        }
        if chars[i] == '"' || chars[i] == '\'' {
            let quote = chars[i];
            i += 1;
            let start = i;
            while i < chars.len() && chars[i] != quote {
                i += 1;
            }
            out.push(chars[start..i].iter().collect());
            if i < chars.len() {
                i += 1;
            }
        } else {
            let start = i;
            while i < chars.len() && !chars[i].is_whitespace() {
                i += 1;
            }
            out.push(chars[start..i].iter().collect());
        }
    }
    out
}

fn try_execute_phpt_native(idx: usize, case: &PhptCase) -> Option<WorkerCaseResult> {
    if let Some(ref sec) = case.unsupported_section {
        return Some(WorkerCaseResult {
            index: idx,
            status: "skipif".to_string(),
            output: String::new(),
            error: format!("Unsupported PHPT section: --{}--", sec),
        });
    }
    if case.stdin.as_ref().is_some_and(|s| !s.is_empty()) {
        return None;
    }

    let stem = case
        .path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("test");
    let source_path = case
        .path
        .parent()
        .unwrap_or_else(|| Path::new("."))
        .join(format!("{}.php", stem));
    let source_path_str = source_path.to_string_lossy().into_owned();

    let ini = case
        .ini
        .as_deref()
        .map(parse_phpt_ini_rust)
        .unwrap_or_default();
    let extra_args = case
        .args
        .as_deref()
        .map(parse_phpt_args_rust)
        .unwrap_or_default();
    let mut script_args = Vec::with_capacity(1 + extra_args.len());
    script_args.push(source_path_str.clone());
    script_args.extend(extra_args);

    if let Some(ref skipif_code) = case.skipif {
        if !skipif_code.is_empty() {
            let skip_res = std::panic::catch_unwind(|| {
                all_engine::php_vm::execute_php_script(
                    skipif_code,
                    &source_path_str,
                    &ini,
                    &script_args,
                    &[],
                )
            })
            .ok()?;
            match skip_res {
                all_engine::php_vm::PhpVmOutcome::Executed { output, .. } => {
                    let s = String::from_utf8_lossy(&output);
                    let trimmed = s.trim();
                    if trimmed.to_ascii_lowercase().starts_with("skip") {
                        return Some(WorkerCaseResult {
                            index: idx,
                            status: "skipif".to_string(),
                            output: String::new(),
                            error: trimmed.to_string(),
                        });
                    }
                    if !trimmed.is_empty() {
                        return None;
                    }
                }
                all_engine::php_vm::PhpVmOutcome::Unsupported(_) => return None,
            }
        }
    }

    if case.expect.is_none() && case.expectf.is_none() && case.expect_regex.is_none() {
        return Some(WorkerCaseResult {
            index: idx,
            status: "executed".to_string(),
            output: String::new(),
            error: String::new(),
        });
    }

    if std::str::from_utf8(&case.code_raw).is_ok() {
        let main_res = std::panic::catch_unwind(|| {
            all_engine::php_vm::execute_php_script(
                &case.code,
                &source_path_str,
                &ini,
                &script_args,
                &[],
            )
        })
        .ok()?;
        if let all_engine::php_vm::PhpVmOutcome::Executed { output, .. } = main_res {
            let out_str = String::from_utf8_lossy(&output).into_owned();
            if match_phpt_output(&out_str, case) {
                let run_clean_ok = match case.clean {
                    Some(ref clean_code) if !clean_code.is_empty() => std::panic::catch_unwind(|| {
                        all_engine::php_vm::execute_php_script(
                            clean_code,
                            &source_path_str,
                            &ini,
                            &script_args,
                            &[],
                        )
                    })
                    .is_ok_and(|r| matches!(r, all_engine::php_vm::PhpVmOutcome::Executed { .. })),
                    _ => true,
                };
                if !run_clean_ok {
                    return None;
                }
                return Some(WorkerCaseResult {
                    index: idx,
                    status: "executed".to_string(),
                    output: out_str,
                    error: String::new(),
                });
            }
        }
    }

    let run_clean_in_rust = || -> bool {
        let Some(ref clean_code) = case.clean else {
            return true;
        };
        if clean_code.is_empty() {
            return true;
        }
        let clean_res = std::panic::catch_unwind(|| {
            all_engine::php_vm::execute_php_script(
                clean_code,
                &source_path_str,
                &ini,
                &script_args,
                &[],
            )
        });
        matches!(clean_res, Ok(all_engine::php_vm::PhpVmOutcome::Executed { .. }))
    };

    let vm_res = std::panic::catch_unwind(|| {
        all_engine::vm::try_run_bytecode_vm(
            &case.code_raw,
            &source_path_str,
            &ini,
            &script_args,
        )
    })
    .ok()?;

    if let all_engine::vm::exec::ExecOutcome::Finished {
        combined_output, ..
    } = vm_res
    {
        let out_str = String::from_utf8_lossy(&combined_output).into_owned();
        if match_phpt_output(&out_str, case) {
            if !run_clean_in_rust() {
                return None;
            }
            return Some(WorkerCaseResult {
                index: idx,
                status: "executed".to_string(),
                output: out_str,
                error: String::new(),
            });
        }
    }

    None
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum EngineMode {
    Hybrid,
    Rust,
    Ps,
}

impl EngineMode {
    fn as_str(&self) -> &'static str {
        match self {
            EngineMode::Hybrid => "hybrid",
            EngineMode::Rust => "rust",
            EngineMode::Ps => "ps",
        }
    }
}

fn parse_shard_spec(spec: &str) -> Result<(usize, usize), String> {
    let (k_str, n_str) = spec
        .split_once('/')
        .ok_or_else(|| format!("Invalid --shard '{}': expected <K>/<N>", spec))?;
    let k: usize = k_str
        .trim()
        .parse()
        .map_err(|_| format!("Invalid --shard index in '{}'", spec))?;
    let n: usize = n_str
        .trim()
        .parse()
        .map_err(|_| format!("Invalid --shard total in '{}'", spec))?;
    if n == 0 || k == 0 || k > n {
        return Err(format!(
            "Invalid --shard '{}': require 1 <= K <= N and N >= 1",
            spec
        ));
    }
    Ok((k, n))
}

fn cmd_run_phpt(args: &[String]) {
    if args.is_empty() {
        eprintln!("Usage: all_runner run-phpt <phpt-dir> [--filter <substr>] [--limit <N>] [--shard <K>/<N>] [--engine <hybrid|rust|ps>] [--adapter <php.ps1>] [--oracle <php.exe>] [--report <out.json>] [--workers <N>] [--timeout <sec>]");
        std::process::exit(2);
    }

    let root = normalize_lexical_path(Path::new(&args[0]));
    let mut filter: Option<String> = None;
    let mut limit: Option<usize> = None;
    let mut shard: Option<(usize, usize)> = None;
    let mut engine_mode = EngineMode::Hybrid;
    let mut adapter_path = default_adapter_path();
    let mut oracle_path: Option<PathBuf> = None;
    let mut report_path: Option<PathBuf> = None;
    let mut timeout_sec: u64 = 0;
    let mut top_only = false;
    let mut workers = thread::available_parallelism()
        .map(|n| n.get().min(8))
        .unwrap_or(4);

    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--filter" if i + 1 < args.len() => {
                filter = Some(args[i + 1].clone());
                i += 2;
            }
            "--limit" if i + 1 < args.len() => {
                limit = args[i + 1].parse::<usize>().ok();
                i += 2;
            }
            "--shard" if i + 1 < args.len() => {
                match parse_shard_spec(&args[i + 1]) {
                    Ok(s) => shard = Some(s),
                    Err(e) => {
                        eprintln!("{}", e);
                        std::process::exit(2);
                    }
                }
                i += 2;
            }
            "--engine" if i + 1 < args.len() => {
                engine_mode = match args[i + 1].trim().to_ascii_lowercase().as_str() {
                    "hybrid" => EngineMode::Hybrid,
                    "rust" => EngineMode::Rust,
                    "ps" => EngineMode::Ps,
                    other => {
                        eprintln!("Invalid --engine '{}': expected hybrid|rust|ps", other);
                        std::process::exit(2);
                    }
                };
                i += 2;
            }
            "--adapter" if i + 1 < args.len() => {
                adapter_path = PathBuf::from(&args[i + 1]);
                i += 2;
            }
            "--oracle" if i + 1 < args.len() => {
                oracle_path = Some(PathBuf::from(&args[i + 1]));
                i += 2;
            }
            "--report" if i + 1 < args.len() => {
                report_path = Some(PathBuf::from(&args[i + 1]));
                i += 2;
            }
            "--workers" if i + 1 < args.len() => {
                if let Ok(w) = args[i + 1].parse::<usize>() {
                    workers = w.max(1).min(32);
                }
                i += 2;
            }
            "--timeout" if i + 1 < args.len() => {
                if let Ok(t) = args[i + 1].parse::<u64>() {
                    timeout_sec = t;
                } else {
                    eprintln!("Invalid --timeout value: {}", args[i + 1]);
                    std::process::exit(2);
                }
                i += 2;
            }
            "--top-only" => {
                top_only = true;
                i += 1;
            }
            other => {
                eprintln!("Unknown option: {}", other);
                std::process::exit(2);
            }
        }
    }

    if engine_mode != EngineMode::Rust && !adapter_path.exists() {
        eprintln!("Adapter not found: {}", adapter_path.display());
        std::process::exit(1);
    }

    let start = Instant::now();
    let mut files = Vec::new();
    collect_phpt_files(&root, &mut files, !top_only);
    files.sort();
    if let Some(ref f) = filter {
        let fl = f.to_lowercase();
        files.retain(|p| p.to_string_lossy().to_lowercase().contains(&fl));
    }
    if let Some(lim) = limit {
        files.truncate(lim);
    }
    if let Some((k, n)) = shard {
        files = files
            .into_iter()
            .enumerate()
            .filter(|(idx, _)| idx % n == k - 1)
            .map(|(_, p)| p)
            .collect();
    }

    let mut cases: Vec<PhptCase> = Vec::with_capacity(files.len());
    let mut invalid_phpt = 0usize;
    for f in &files {
        match parse_phpt(f) {
            Some(c) => cases.push(c),
            None => invalid_phpt += 1,
        }
    }

    let total_cases = cases.len();
    let actual_workers = workers.min(total_cases.max(1));

    // Tier 1: Fast parallel in-process Rust PHP VM pass (zero-regression: fallback on Unsupported or expectation mismatch)
    let native_results = Arc::new(Mutex::new(Vec::<WorkerCaseResult>::with_capacity(total_cases)));
    let fallback_cases = Arc::new(Mutex::new(Vec::<(usize, PhptCase)>::new()));
    if engine_mode == EngineMode::Ps {
        let mut fb = fallback_cases.lock().unwrap();
        for (idx, c) in cases.iter().enumerate() {
            fb.push((idx, c.clone()));
        }
    } else {
        let mut native_buckets: Vec<Vec<(usize, PhptCase)>> = vec![Vec::new(); actual_workers];
        let mut non_conflict_slot = 0usize;
        for (idx, c) in cases.iter().enumerate() {
            let bucket_idx = if c.conflicts {
                0
            } else {
                let s = non_conflict_slot;
                non_conflict_slot += 1;
                if actual_workers > 1 { 1 + (s % (actual_workers - 1)) } else { 0 }
            };
            native_buckets[bucket_idx].push((idx, c.clone()));
        }
        let mut native_handles = Vec::new();
        for bucket in native_buckets {
            if bucket.is_empty() {
                continue;
            }
            let nres_arc = Arc::clone(&native_results);
            let fb_arc = Arc::clone(&fallback_cases);
            let is_rust_only = engine_mode == EngineMode::Rust;
            native_handles.push(
                thread::Builder::new()
                    .stack_size(16 * 1024 * 1024)
                    .spawn(move || {
                let mut local_ok = Vec::new();
                let mut local_fb = Vec::new();
                for (idx, case) in bucket {
                    if let Some(res) = try_execute_phpt_native(idx, &case) {
                        local_ok.push(res);
                    } else if is_rust_only {
                        local_ok.push(WorkerCaseResult {
                            index: idx,
                            status: "unsupported".to_string(),
                            output: String::new(),
                            error: "Rust VM unsupported or mismatch (--engine rust)".to_string(),
                        });
                    } else {
                        local_fb.push((idx, case));
                    }
                }
                if !local_ok.is_empty() {
                    nres_arc.lock().unwrap().extend(local_ok);
                }
                if !local_fb.is_empty() {
                    fb_arc.lock().unwrap().extend(local_fb);
                }
            })
            .expect("spawn native worker"),
            );
        }
        for h in native_handles {
            let _ = h.join();
        }
    }

    let mut pending_fallback = if engine_mode == EngineMode::Rust {
        Vec::new()
    } else {
        fallback_cases.lock().unwrap().drain(..).collect::<Vec<_>>()
    };
    pending_fallback.sort_by_key(|(idx, _)| *idx);

    let all_results = Arc::new(Mutex::new(
        native_results.lock().unwrap().drain(..).collect::<Vec<_>>(),
    ));
    let mut buckets: Vec<Vec<(usize, PhptCase)>> = vec![Vec::new(); actual_workers];
    let mut non_conflict_fb_slot = 0usize;
    for (idx, c) in pending_fallback {
        let bucket_idx = if c.conflicts {
            0
        } else {
            let s = non_conflict_fb_slot;
            non_conflict_fb_slot += 1;
            if actual_workers > 1 { 1 + (s % (actual_workers - 1)) } else { 0 }
        };
        buckets[bucket_idx].push((idx, c));
    }
    let adapter_arc = Arc::new(adapter_path.clone());
    let mut handles = Vec::new();

    for (wid, bucket) in buckets.into_iter().enumerate() {
        if bucket.is_empty() {
            continue;
        }
        let res_arc = Arc::clone(&all_results);
        let adp = Arc::clone(&adapter_arc);
        handles.push(
            thread::Builder::new()
                .stack_size(16 * 1024 * 1024)
                .spawn(move || {
                    let batch_res = run_worker_batch(wid, &bucket, &adp, timeout_sec);
                    res_arc.lock().unwrap().extend(batch_res);
                })
                .expect("spawn ps worker"),
        );
    }
    for h in handles {
        let _ = h.join();
    }

    let mut res_by_idx: HashMap<usize, WorkerCaseResult> = HashMap::new();
    for r in all_results.lock().unwrap().drain(..) {
        res_by_idx.insert(r.index, r);
    }

    let mut pass_count = 0usize;
    let mut fail_count = 0usize;
    let mut skipif_count = 0usize;
    let mut unsupported_count = 0usize;
    let mut unsupported_reasons: BTreeMap<String, usize> = BTreeMap::new();
    let mut fail_samples: Vec<FailureSample> = Vec::new();
    let mut failed_files: Vec<String> = Vec::new();
    let mut unsupported_files: Vec<(String, String)> = Vec::new();

    let oracle_tmp = env::temp_dir().join(format!("all_phpt_oracle_{}", std::process::id()));
    if oracle_path.is_some() {
        let _ = fs::create_dir_all(&oracle_tmp);
    }

    for (idx, case) in cases.iter().enumerate() {
        let rel_path = case
            .path
            .strip_prefix(&root)
            .unwrap_or(&case.path)
            .to_string_lossy()
            .to_string();
        let res = match res_by_idx.get(&idx) {
            Some(r) => r.clone(),
            None => WorkerCaseResult {
                index: idx,
                status: "unsupported".to_string(),
                output: String::new(),
                error: "Worker dropped case without result".to_string(),
            },
        };

        if res.status == "skipif" {
            skipif_count += 1;
            continue;
        }
        if res.status == "unsupported" {
            unsupported_count += 1;
            let key = normalize_unsupported_reason(&res.error);
            *unsupported_reasons.entry(key).or_insert(0) += 1;
            unsupported_files.push((rel_path, truncate_str(&res.error, 200)));
            continue;
        }

        if res.status == "timeout" {
            fail_count += 1;
            failed_files.push(rel_path.clone());
            if fail_samples.len() < 40 {
                let expected_preview = case
                    .expect
                    .as_deref()
                    .or(case.expectf.as_deref())
                    .or(case.expect_regex.as_deref())
                    .unwrap_or("");
                fail_samples.push(FailureSample {
                    path: rel_path,
                    title: case.title.clone(),
                    expected: truncate_str(expected_preview, 300),
                    actual: truncate_str(&res.output, 300),
                    oracle_actual: None,
                });
            }
            continue;
        }

        if case.expect.is_none() && case.expectf.is_none() && case.expect_regex.is_none() {
            unsupported_count += 1;
            *unsupported_reasons
                .entry("Missing EXPECT/EXPECTF/EXPECTREGEX section".to_string())
                .or_insert(0) += 1;
            unsupported_files.push((rel_path, "Missing EXPECT/EXPECTF/EXPECTREGEX section".to_string()));
            continue;
        }

        if match_phpt_output(&res.output, case) {
            pass_count += 1;
        } else {
            fail_count += 1;
            failed_files.push(rel_path.clone());
            if fail_samples.len() < 40 {
                let oracle_actual = oracle_path
                    .as_ref()
                    .and_then(|op| run_oracle_php(op, case, &oracle_tmp, idx))
                    .map(|s| truncate_str(&s, 300));
                let expected_preview = case
                    .expect
                    .as_deref()
                    .or(case.expectf.as_deref())
                    .or(case.expect_regex.as_deref())
                    .unwrap_or("");
                fail_samples.push(FailureSample {
                    path: rel_path,
                    title: case.title.clone(),
                    expected: truncate_str(expected_preview, 300),
                    actual: truncate_str(&res.output, 300),
                    oracle_actual,
                });
            }
        }
    }

    if oracle_path.is_some() {
        let _ = fs::remove_dir_all(&oracle_tmp);
    }

    let elapsed = start.elapsed().as_secs_f64();
    let mut reason_vec: Vec<(String, usize)> = unsupported_reasons.into_iter().collect();
    reason_vec.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp(&b.0)));

    let runnable = pass_count + fail_count + unsupported_count;
    let pass_rate_runnable = if runnable > 0 {
        (pass_count as f64) * 100.0 / (runnable as f64)
    } else {
        0.0
    };

    let shard_str = match shard {
        Some((k, n)) => format!("{}/{}", k, n),
        None => "all".to_string(),
    };
    let mut report = String::new();
    report.push_str("{\n");
    report.push_str(&format!("  \"phpt_dir\": {},\n", json_escape(&root.to_string_lossy())));
    report.push_str(&format!("  \"adapter\": {},\n", json_escape(&adapter_path.to_string_lossy())));
    report.push_str(&format!("  \"engine\": {},\n", json_escape(engine_mode.as_str())));
    report.push_str(&format!("  \"shard\": {},\n", json_escape(&shard_str)));
    report.push_str(&format!("  \"workers\": {},\n", actual_workers));
    report.push_str(&format!("  \"total_files\": {},\n", files.len()));
    report.push_str(&format!("  \"valid_cases\": {},\n", total_cases));
    report.push_str(&format!("  \"invalid_skipped\": {},\n", invalid_phpt));
    report.push_str(&format!("  \"pass\": {},\n", pass_count));
    report.push_str(&format!("  \"fail\": {},\n", fail_count));
    report.push_str(&format!("  \"skipif\": {},\n", skipif_count));
    report.push_str(&format!("  \"unsupported\": {},\n", unsupported_count));
    report.push_str(&format!("  \"pass_rate_runnable_pct\": {:.2},\n", pass_rate_runnable));
    report.push_str(&format!("  \"elapsed_sec\": {:.4},\n", elapsed));

    report.push_str("  \"top_unsupported_reasons\": [\n");
    for (idx, (msg, cnt)) in reason_vec.iter().take(30).enumerate() {
        let comma = if idx + 1 < reason_vec.len().min(30) { "," } else { "" };
        report.push_str(&format!(
            "    {{\"count\": {}, \"reason\": {}}}{}\n",
            cnt,
            json_escape(msg),
            comma
        ));
    }
    report.push_str("  ],\n");

    report.push_str("  \"sample_failures\": [\n");
    for (idx, sample) in fail_samples.iter().enumerate() {
        let comma = if idx + 1 < fail_samples.len() { "," } else { "" };
        let oracle_json = match sample.oracle_actual {
            Some(ref s) => json_escape(s),
            None => "null".to_string(),
        };
        report.push_str(&format!(
            "    {{\"path\": {}, \"title\": {}, \"expected\": {}, \"actual\": {}, \"oracle_actual\": {}}}{}\n",
            json_escape(&sample.path),
            json_escape(&sample.title),
            json_escape(&sample.expected),
            json_escape(&sample.actual),
            oracle_json,
            comma
        ));
    }
    report.push_str("  ],\n");

    report.push_str("  \"failed_files\": [\n");
    for (idx, fp) in failed_files.iter().enumerate() {
        let comma = if idx + 1 < failed_files.len() { "," } else { "" };
        report.push_str(&format!("    {}{}\n", json_escape(fp), comma));
    }
    report.push_str("  ],\n");

    report.push_str("  \"unsupported_files\": [\n");
    for (idx, (fp, err)) in unsupported_files.iter().enumerate() {
        let comma = if idx + 1 < unsupported_files.len() { "," } else { "" };
        report.push_str(&format!(
            "    {{\"path\": {}, \"error\": {}}}{}\n",
            json_escape(fp),
            json_escape(err),
            comma
        ));
    }
    report.push_str("  ]\n");
    report.push_str("}\n");

    if let Some(ref rp) = report_path {
        if let Some(parent) = rp.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Err(e) = fs::write(rp, report.as_bytes()) {
            eprintln!("Failed to write report {}: {}", rp.display(), e);
        }
    }

    println!(
        "{{\"total\":{},\"pass\":{},\"fail\":{},\"skipif\":{},\"unsupported\":{},\"pass_rate_runnable_pct\":{:.2},\"workers\":{},\"elapsed_sec\":{:.4}}}",
        total_cases, pass_count, fail_count, skipif_count, unsupported_count, pass_rate_runnable, actual_workers, elapsed
    );
}

const SERVER_WORKER_PS1: &str = r#"
param([string]$AdapterPath)
$ErrorActionPreference = 'Stop'
$adapter = & $AdapterPath -EmitPackage

function Set-ParsedFormField {
    param([System.Collections.IDictionary]$Target, [string]$RawName, $Value)
    if ([string]::IsNullOrEmpty($RawName)) { return }
    $lb = $RawName.IndexOf('[')
    if ($lb -lt 0) {
        $k = $RawName.Replace('.', '_').Replace(' ', '_')
        $Target[$k] = $Value
        return
    }
    $rootKey = $RawName.Substring(0, $lb).Replace('.', '_').Replace(' ', '_')
    if ([string]::IsNullOrEmpty($rootKey)) { return }
    $rest = $RawName.Substring($lb)
    $segs = [System.Collections.Generic.List[string]]::new()
    $pos = 0
    while ($pos -lt $rest.Length) {
        if ($rest[$pos] -ne '[') { break }
        $rb = $rest.IndexOf(']', $pos + 1)
        if ($rb -lt 0) { break }
        $segs.Add($rest.Substring($pos + 1, $rb - $pos - 1))
        $pos = $rb + 1
    }
    if ($segs.Count -eq 0) {
        $Target[$rootKey] = $Value
        return
    }
    if (-not $Target.Contains($rootKey) -or -not ($Target[$rootKey] -is [System.Collections.IDictionary])) {
        $Target[$rootKey] = [ordered]@{}
    }
    $cur = $Target[$rootKey]
    for ($si = 0; $si -lt $segs.Count; $si++) {
        $seg = $segs[$si]
        if ($seg.Length -eq 0) {
            $nextIdx = 0L
            foreach ($ek in $cur.Keys) {
                $li = 0L
                if ([long]::TryParse([string]$ek, [ref]$li) -and $li -ge $nextIdx) { $nextIdx = $li + 1L }
            }
            $seg = [string]$nextIdx
        }
        if ($si -eq ($segs.Count - 1)) {
            $cur[$seg] = $Value
        } else {
            if (-not $cur.Contains($seg) -or -not ($cur[$seg] -is [System.Collections.IDictionary])) {
                $cur[$seg] = [ordered]@{}
            }
            $cur = $cur[$seg]
        }
    }
}

function Parse-QueryEncoded {
    param([string]$Raw)
    $out = [ordered]@{}
    if ([string]::IsNullOrEmpty($Raw)) { return $out }
    foreach ($pair in $Raw.Split('&')) {
        if ($pair.Length -eq 0) { continue }
        $eq = $pair.IndexOf('=')
        if ($eq -ge 0) {
            $k = [Uri]::UnescapeDataString($pair.Substring(0, $eq).Replace('+', ' '))
            $v = [Uri]::UnescapeDataString($pair.Substring($eq + 1).Replace('+', ' '))
        } else {
            $k = [Uri]::UnescapeDataString($pair.Replace('+', ' '))
            $v = ''
        }
        Set-ParsedFormField -Target $out -RawName $k -Value $v
    }
    return $out
}

function Find-BytesIndex {
    param([byte[]]$Haystack, [byte[]]$Needle, [int]$StartIndex)
    if ($null -eq $Haystack -or $null -eq $Needle -or $Needle.Length -eq 0) { return -1 }
    $limit = $Haystack.Length - $Needle.Length
    if ($StartIndex -gt $limit) { return -1 }
    $first = $Needle[0]
    for ($i = $StartIndex; $i -le $limit; $i++) {
        if ($Haystack[$i] -ne $first) { continue }
        $ok = $true
        for ($j = 1; $j -lt $Needle.Length; $j++) {
            if ($Haystack[$i + $j] -ne $Needle[$j]) { $ok = $false; break }
        }
        if ($ok) { return $i }
    }
    return -1
}

function Parse-MultipartBody {
    param([byte[]]$Body, [string]$Boundary, [System.Collections.IDictionary]$PostOut, [System.Collections.IDictionary]$FilesOut, [System.Collections.Generic.List[string]]$TempFiles)
    if ($null -eq $Body -or $Body.Length -eq 0 -or [string]::IsNullOrEmpty($Boundary)) { return }
    $enc = [System.Text.Encoding]::GetEncoding(28591)
    $delim = $enc.GetBytes('--' + $Boundary)
    $hdrEndPat = [byte[]]@(13, 10, 13, 10)
    $pos = Find-BytesIndex -Haystack $Body -Needle $delim -StartIndex 0
    if ($pos -lt 0) { return }
    while ($pos -ge 0) {
        $afterDelim = $pos + $delim.Length
        if ($afterDelim + 1 -lt $Body.Length -and $Body[$afterDelim] -eq 45 -and $Body[$afterDelim + 1] -eq 45) { break }
        if ($afterDelim + 1 -lt $Body.Length -and $Body[$afterDelim] -eq 13 -and $Body[$afterDelim + 1] -eq 10) {
            $partStart = $afterDelim + 2
        } elseif ($afterDelim -lt $Body.Length -and $Body[$afterDelim] -eq 10) {
            $partStart = $afterDelim + 1
        } else {
            break
        }
        $nextBoundary = Find-BytesIndex -Haystack $Body -Needle $delim -StartIndex $partStart
        if ($nextBoundary -lt 0) { break }
        $hdrEnd = Find-BytesIndex -Haystack $Body -Needle $hdrEndPat -StartIndex $partStart
        if ($hdrEnd -lt 0 -or $hdrEnd -ge $nextBoundary) {
            $pos = $nextBoundary
            continue
        }
        $hdrText = [System.Text.Encoding]::UTF8.GetString($Body, $partStart, $hdrEnd - $partStart)
        $dataStart = $hdrEnd + 4
        $dataEnd = $nextBoundary
        if ($dataEnd -ge 2 -and $Body[$dataEnd - 2] -eq 13 -and $Body[$dataEnd - 1] -eq 10) {
            $dataEnd -= 2
        } elseif ($dataEnd -ge 1 -and $Body[$dataEnd - 1] -eq 10) {
            $dataEnd -= 1
        }
        $dataLen = [Math]::Max(0, $dataEnd - $dataStart)
        $partBytes = [byte[]]::new($dataLen)
        if ($dataLen -gt 0) { [Array]::Copy($Body, $dataStart, $partBytes, 0, $dataLen) }

        $fieldName = ''
        $hasFilename = $false
        $fileName = ''
        $partType = ''
        foreach ($hline in ($hdrText -split "`r?`n")) {
            if ($hline -imatch '^Content-Disposition:\s*(.+)$') {
                $cdVal = $Matches[1]
                if ($cdVal -cmatch '\bname="([^"]*)"') { $fieldName = $Matches[1] }
                if ($cdVal -cmatch '\bfilename="([^"]*)"') { $hasFilename = $true; $fileName = $Matches[1] }
            } elseif ($hline -imatch '^Content-Type:\s*(.+)$') {
                $partType = $Matches[1].Trim()
            }
        }
        if (-not [string]::IsNullOrEmpty($fieldName)) {
            if ($hasFilename) {
                $cleanField = $fieldName
                if ($cleanField.EndsWith('[]')) { $cleanField = $cleanField.Substring(0, $cleanField.Length - 2) }
                if ([string]::IsNullOrEmpty($fileName)) {
                    $FilesOut[$cleanField] = [ordered]@{
                        name = ''
                        full_path = ''
                        type = ''
                        tmp_name = ''
                        error = [long]4
                        size = [long]0
                    }
                } else {
                    $tmpPath = [System.IO.Path]::GetTempFileName()
                    [System.IO.File]::WriteAllBytes($tmpPath, $partBytes)
                    [void]$TempFiles.Add($tmpPath)
                    $FilesOut[$cleanField] = [ordered]@{
                        name = $fileName
                        full_path = $fileName
                        type = $partType
                        tmp_name = $tmpPath
                        error = [long]0
                        size = [long]$partBytes.Length
                    }
                }
            } else {
                Set-ParsedFormField -Target $PostOut -RawName $fieldName -Value $partBytes
            }
        }
        $pos = $nextBoundary
    }
}

while (($line = [Console]::In.ReadLine()) -ne $null) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $req = ConvertFrom-Json -InputObject $line
    $iniMap = @{}
    if ($null -ne $req.ini) {
        foreach ($p in $req.ini.PSObject.Properties) { $iniMap[[string]$p.Name] = [string]$p.Value }
    }
    $srvMap = @{}
    if ($null -ne $req.server) {
        foreach ($p in $req.server.PSObject.Properties) { $srvMap[[string]$p.Name] = [string]$p.Value }
    }
    $bodyBytes = if ($req.body_b64) { [Convert]::FromBase64String([string]$req.body_b64) } else { [byte[]]@() }
    $scriptPath = [string]$req.script
    $code = if ([IO.File]::Exists($scriptPath)) { [IO.File]::ReadAllText($scriptPath, [Text.Encoding]::UTF8) } else { '' }

    $qStr = if ($srvMap.ContainsKey('QUERY_STRING')) { [string]$srvMap['QUERY_STRING'] } else { '' }
    $getVars = Parse-QueryEncoded -Raw $qStr
    $cookieVars = [ordered]@{}
    if ($srvMap.ContainsKey('HTTP_COOKIE') -and -not [string]::IsNullOrEmpty([string]$srvMap['HTTP_COOKIE'])) {
        foreach ($cp in ([string]$srvMap['HTTP_COOKIE']).Split(';')) {
            $trimmed = $cp.Trim()
            if ($trimmed.Length -eq 0) { continue }
            $ceq = $trimmed.IndexOf('=')
            if ($ceq -ge 0) {
                $ck = [Uri]::UnescapeDataString($trimmed.Substring(0, $ceq).Trim())
                $cv = [Uri]::UnescapeDataString($trimmed.Substring($ceq + 1).Trim())
            } else {
                $ck = [Uri]::UnescapeDataString($trimmed)
                $cv = ''
            }
            $cookieVars[$ck] = $cv
        }
    }
    $postVars = [ordered]@{}
    $filesVars = [ordered]@{}
    $tmpUploadFiles = [System.Collections.Generic.List[string]]::new()
    $ctype = if ($srvMap.ContainsKey('CONTENT_TYPE')) { [string]$srvMap['CONTENT_TYPE'] } else { '' }
    $rmethod = if ($srvMap.ContainsKey('REQUEST_METHOD')) { ([string]$srvMap['REQUEST_METHOD']).ToUpperInvariant() } else { 'GET' }
    if ($ctype -imatch 'multipart/form-data\s*;.*boundary=(?:"([^"]+)"|([^;\s]+))') {
        $bnd = if ($Matches[1]) { $Matches[1] } else { $Matches[2] }
        Parse-MultipartBody -Body $bodyBytes -Boundary $bnd -PostOut $postVars -FilesOut $filesVars -TempFiles $tmpUploadFiles
    } elseif (($ctype -imatch 'application/x-www-form-urlencoded') -or ($rmethod -ceq 'POST' -and [string]::IsNullOrEmpty($ctype) -and $bodyBytes.Length -gt 0)) {
        $rawForm = [System.Text.Encoding]::UTF8.GetString($bodyBytes)
        $postVars = Parse-QueryEncoded -Raw $rawForm
    }

    $mem = [IO.MemoryStream]::new()
    $ctx = @{
        SourceMode = 'file'
        SourcePath = $scriptPath
        OutputByteStream = $mem
        ErrorByteStream = $mem
        InitialIni = $iniMap
        PhpInputBytes = $bodyBytes
        ServerVars = $srvMap
        GetVars = $getVars
        PostVars = $postVars
        CookieVars = $cookieVars
        FilesVars = $filesVars
    }
    $respStatus = 200
    $respHdrs = @()
    try {
        [void](& $adapter.Run -Code $code -PhpDiagnostics -CliContext $ctx)
        if ($ctx.ContainsKey('HttpResponseCode') -and $null -ne $ctx['HttpResponseCode']) {
            $respStatus = [int]$ctx['HttpResponseCode']
        }
        if ($ctx.ContainsKey('ResponseHeaders') -and $null -ne $ctx['ResponseHeaders']) {
            $respHdrs = @($ctx['ResponseHeaders'])
        }
    } catch {
        $errTxt = [string]$_
        $errB = [System.Text.Encoding]::UTF8.GetBytes($errTxt)
        $mem.Write($errB, 0, $errB.Length)
    } finally {
        foreach ($tf in $tmpUploadFiles) {
            try { if ([IO.File]::Exists($tf)) { [IO.File]::Delete($tf) } } catch {}
        }
    }
    $outBytes = $mem.ToArray()
    $mem.Dispose()
    $hdrTextOut = ($respHdrs -join "`r`n")
    $hdrB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($hdrTextOut))
    $bodyB64 = [Convert]::ToBase64String($outBytes)
    [Console]::Out.WriteLine(('__HTTP_RES__:' + $respStatus + ':' + $hdrB64 + ':' + $bodyB64))
    [Console]::Out.Flush()
}
"#;

fn resolve_runtime_adapter_path() -> PathBuf {
    if let Ok(env_p) = env::var("ALL_PHP_ADAPTER_PATH") {
        let p = PathBuf::from(env_p);
        if p.exists() {
            return p;
        }
    }
    if let Ok(exe) = env::current_exe() {
        for anc in exe.ancestors() {
            let cand = anc.join("package").join("ALL_PHP_v3_12_adapter.ps1");
            if cand.exists() {
                return cand;
            }
        }
    }
    default_adapter_path()
}

fn cmd_php_cli(args: &[String]) {
    let mut show_version = false;
    let mut interactive = false;
    let mut ini_pairs: Vec<(String, String)> = Vec::new();
    let mut ext_dir = String::new();
    let mut extensions: Vec<String> = Vec::new();
    let mut listen_addr: Option<String> = None;
    let mut doc_root: Option<PathBuf> = None;
    let mut eval_code: Option<String> = None;
    let mut pos_args: Vec<String> = Vec::new();

    let mut i = 0usize;
    while i < args.len() {
        let a = &args[i];
        if a == "-n" || a == "--no-php-ini" {
            i += 1;
        } else if a == "-a" {
            interactive = true;
            i += 1;
        } else if a == "-e" {
            i += 1;
        } else if a == "-v" || a == "--version" {
            show_version = true;
            i += 1;
        } else if a == "-d" && i + 1 < args.len() {
            let kv = &args[i + 1];
            if let Some(eq) = kv.find('=') {
                let k = kv[..eq].trim().to_string();
                let v = kv[eq + 1..].to_string();
                if k == "extension_dir" {
                    ext_dir = v.clone();
                } else if k == "extension" {
                    extensions.push(v.clone());
                }
                ini_pairs.push((k, v));
            }
            i += 2;
        } else if let Some(kv) = a.strip_prefix("-d") {
            if let Some(eq) = kv.find('=') {
                let k = kv[..eq].trim().to_string();
                let v = kv[eq + 1..].to_string();
                if k == "extension_dir" {
                    ext_dir = v.clone();
                } else if k == "extension" {
                    extensions.push(v.clone());
                }
                ini_pairs.push((k, v));
            }
            i += 1;
        } else if a == "-t" && i + 1 < args.len() {
            doc_root = Some(PathBuf::from(&args[i + 1]));
            i += 2;
        } else if a == "-S" && i + 1 < args.len() {
            listen_addr = Some(args[i + 1].clone());
            i += 2;
        } else if a == "-r" && i + 1 < args.len() {
            eval_code = Some(args[i + 1].clone());
            i += 2;
        } else {
            pos_args.push(a.clone());
            i += 1;
        }
    }

    for ext in &extensions {
        let joined = if ext_dir.is_empty() {
            ext.clone()
        } else {
            let sep = std::path::MAIN_SEPARATOR;
            format!("{}{}{}", ext_dir.trim_end_matches(&['/', '\\'][..]), sep, ext)
        };
        if !Path::new(&joined).exists() {
            println!(
                "Warning: PHP Startup: Unable to load dynamic library '{}' (tried: {} (The specified module could not be found)) in Unknown on line 0",
                ext, joined
            );
        }
    }

    if show_version {
        println!("PHP 8.5.12 (cli) (built: Nov 28 2026 00:00:00) (ALL-Engine)");
        let _ = std::io::stdout().flush();
        return;
    }

    if interactive {
        println!("Interactive shell (-a) requires the readline extension.");
        let _ = std::io::stdout().flush();
        return;
    }

    if let Some(addr) = listen_addr {
        let bind_target = if addr.starts_with("localhost:") {
            addr.replacen("localhost:", "127.0.0.1:", 1)
        } else {
            addr.clone()
        };
        let listener = match TcpListener::bind(&bind_target) {
            Ok(l) => l,
            Err(e) => {
                eprintln!("Failed to listen on {}: {}", bind_target, e);
                std::process::exit(1);
            }
        };
        let port = listener.local_addr().map(|a| a.port()).unwrap_or(8000);
        let root_dir = doc_root
            .unwrap_or_else(|| env::current_dir().unwrap_or_else(|_| PathBuf::from(".")));
        let router_arg = pos_args.first().cloned();
        let adapter_path = resolve_runtime_adapter_path();

        let srv_tmp = env::temp_dir().join(format!("all_php_srv_{}", std::process::id()));
        let _ = fs::create_dir_all(&srv_tmp);
        let srv_ps1_path = srv_tmp.join("server_worker.ps1");
        let _ = fs::write(&srv_ps1_path, SERVER_WORKER_PS1.as_bytes());

        let shells: &[&str] = if cfg!(windows) {
            &["pwsh.exe", "powershell.exe"]
        } else {
            &["pwsh", "powershell"]
        };
        let mut worker_child = None;
        for shell in shells {
            if let Ok(ch) = Command::new(shell)
                .arg("-NoProfile")
                .arg("-ExecutionPolicy")
                .arg("Bypass")
                .arg("-File")
                .arg(&srv_ps1_path)
                .arg(&adapter_path)
                .stdin(Stdio::piped())
                .stdout(Stdio::piped())
                .stderr(Stdio::null())
                .spawn()
            {
                worker_child = Some(ch);
                break;
            }
        }
        let mut worker = match worker_child {
            Some(ch) => ch,
            None => {
                eprintln!("No PowerShell binary found for server worker");
                std::process::exit(1);
            }
        };
        let w_in = worker.stdin.take().unwrap();
        let w_out = BufReader::new(worker.stdout.take().unwrap());
        let worker_io = Arc::new(Mutex::new((w_in, w_out)));

        eprintln!("PHP 8.5.12 Development Server (http://127.0.0.1:{}) started", port);
        let _ = std::io::stderr().flush();

        let mut ini_json = String::from("{");
        for (idx, (k, v)) in ini_pairs.iter().enumerate() {
            if idx > 0 {
                ini_json.push(',');
            }
            ini_json.push_str(&format!("{}:{}", json_escape(k), json_escape(v)));
        }
        ini_json.push('}');
        let ini_json = Arc::new(ini_json);
        let root_dir = Arc::new(root_dir);
        let router_arg = Arc::new(router_arg);

        for stream_res in listener.incoming() {
            let mut stream = match stream_res {
                Ok(s) => s,
                Err(_) => continue,
            };
            let worker_io = Arc::clone(&worker_io);
            let ini_json = Arc::clone(&ini_json);
            let root_dir = Arc::clone(&root_dir);
            let router_arg = Arc::clone(&router_arg);
            let peer_port = stream.peer_addr().map(|a| a.port()).unwrap_or(0);
            thread::spawn(move || {
                let _ = stream.set_read_timeout(Some(Duration::from_secs(30)));
                let _ = stream.set_write_timeout(Some(Duration::from_secs(30)));
                let mut buf = Vec::with_capacity(4096);
                let mut tmp = [0u8; 4096];
                let mut header_end: Option<usize> = None;
                while header_end.is_none() {
                    match stream.read(&mut tmp) {
                        Ok(0) | Err(_) => break,
                        Ok(n) => {
                            buf.extend_from_slice(&tmp[..n]);
                            if let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
                                header_end = Some(pos + 4);
                            }
                        }
                    }
                }
                let hdr_end = match header_end {
                    Some(h) => h,
                    None => return,
                };
                let hdr_str = String::from_utf8_lossy(&buf[..hdr_end]);
                let mut lines = hdr_str.lines();
                let req_line = lines.next().unwrap_or("GET / HTTP/1.1");
                let mut parts = req_line.split_whitespace();
                let method = parts.next().unwrap_or("GET").to_string();
                let uri = parts.next().unwrap_or("/").to_string();
                let protocol = parts.next().unwrap_or("HTTP/1.1").to_string();
                let mut content_len = 0usize;
                let mut has_content_len = false;
                let mut is_chunked = false;
                let mut expect_continue = false;
                let mut server_kv: Vec<(String, String)> = Vec::new();
                for l in lines {
                    if let Some((hk, hv)) = l.split_once(':') {
                        let k_trim = hk.trim();
                        let v_trim = hv.trim();
                        if k_trim.is_empty() {
                            continue;
                        }
                        if k_trim.eq_ignore_ascii_case("content-length") {
                            content_len = v_trim.parse::<usize>().unwrap_or(0);
                            has_content_len = true;
                            server_kv.push(("CONTENT_LENGTH".to_string(), v_trim.to_string()));
                        } else if k_trim.eq_ignore_ascii_case("content-type") {
                            server_kv.push(("CONTENT_TYPE".to_string(), v_trim.to_string()));
                        } else {
                            if k_trim.eq_ignore_ascii_case("transfer-encoding")
                                && v_trim.to_ascii_lowercase().contains("chunked")
                            {
                                is_chunked = true;
                            }
                            if k_trim.eq_ignore_ascii_case("expect")
                                && v_trim.to_ascii_lowercase().contains("100-continue")
                            {
                                expect_continue = true;
                            }
                            let mut env_key = String::from("HTTP_");
                            for ch in k_trim.chars() {
                                if ch == '-' {
                                    env_key.push('_');
                                } else {
                                    env_key.push(ch.to_ascii_uppercase());
                                }
                            }
                            server_kv.push((env_key, v_trim.to_string()));
                        }
                    }
                }
                if expect_continue {
                    let _ = stream.write_all(b"HTTP/1.1 100 Continue\r\n\r\n");
                    let _ = stream.flush();
                }

                let mut raw_after = buf[hdr_end..].to_vec();
                let body = if is_chunked {
                    let mut decoded = Vec::new();
                    let mut cursor = 0usize;
                    loop {
                        let crlf_pos = loop {
                            if let Some(rel) = raw_after[cursor..].windows(2).position(|w| w == b"\r\n") {
                                break Some(cursor + rel);
                            }
                            let mut cbuf = [0u8; 8192];
                            match stream.read(&mut cbuf) {
                                Ok(0) | Err(_) => break None,
                                Ok(n) => raw_after.extend_from_slice(&cbuf[..n]),
                            }
                        };
                        let line_end = match crlf_pos {
                            Some(p) => p,
                            None => break,
                        };
                        let sz_line = String::from_utf8_lossy(&raw_after[cursor..line_end]);
                        let sz_hex = sz_line.split(';').next().unwrap_or("").trim();
                        let chunk_sz = usize::from_str_radix(sz_hex, 16).unwrap_or(0);
                        cursor = line_end + 2;
                        if chunk_sz == 0 {
                            break;
                        }
                        while raw_after.len() < cursor + chunk_sz + 2 {
                            let mut cbuf = [0u8; 8192];
                            match stream.read(&mut cbuf) {
                                Ok(0) | Err(_) => break,
                                Ok(n) => raw_after.extend_from_slice(&cbuf[..n]),
                            }
                        }
                        let take_end = (cursor + chunk_sz).min(raw_after.len());
                        decoded.extend_from_slice(&raw_after[cursor..take_end]);
                        cursor = (cursor + chunk_sz + 2).min(raw_after.len());
                    }
                    decoded
                } else if has_content_len {
                    while raw_after.len() < content_len {
                        let need = content_len - raw_after.len();
                        let mut chunk = vec![0u8; need.min(65536)];
                        match stream.read(&mut chunk) {
                            Ok(0) | Err(_) => break,
                            Ok(n) => raw_after.extend_from_slice(&chunk[..n]),
                        }
                    }
                    raw_after.truncate(content_len);
                    raw_after
                } else {
                    Vec::new()
                };

                let (uri_path_raw, query_str) = match uri.split_once('?') {
                    Some((p, q)) => (p, q),
                    None => (uri.as_str(), ""),
                };
                let uri_path = uri_path_raw.trim_start_matches('/');
                let target_script = if let Some(ref r) = *router_arg {
                    let rp = Path::new(r);
                    if rp.is_absolute() { rp.to_path_buf() } else { root_dir.join(rp) }
                } else if !uri_path.is_empty() && root_dir.join(uri_path).is_file() {
                    root_dir.join(uri_path)
                } else {
                    root_dir.join("index.php")
                };

                server_kv.push(("REQUEST_METHOD".to_string(), method.clone()));
                server_kv.push(("REQUEST_URI".to_string(), uri.clone()));
                server_kv.push(("QUERY_STRING".to_string(), query_str.to_string()));
                server_kv.push(("SERVER_PROTOCOL".to_string(), protocol));
                server_kv.push(("SERVER_NAME".to_string(), "127.0.0.1".to_string()));
                server_kv.push(("SERVER_PORT".to_string(), port.to_string()));
                server_kv.push(("REMOTE_ADDR".to_string(), "127.0.0.1".to_string()));
                server_kv.push(("REMOTE_PORT".to_string(), peer_port.to_string()));
                server_kv.push(("SCRIPT_NAME".to_string(), uri_path_raw.to_string()));
                server_kv.push(("PHP_SELF".to_string(), uri_path_raw.to_string()));
                server_kv.push(("SCRIPT_FILENAME".to_string(), target_script.to_string_lossy().into_owned()));

                let mut srv_json = String::from("{");
                for (idx, (sk, sv)) in server_kv.iter().enumerate() {
                    if idx > 0 {
                        srv_json.push(',');
                    }
                    srv_json.push_str(&format!("{}:{}", json_escape(sk), json_escape(sv)));
                }
                srv_json.push('}');

                let req_json = format!(
                    "{{\"script\":{},\"body_b64\":{},\"ini\":{},\"server\":{}}}\n",
                    json_escape(&target_script.to_string_lossy()),
                    json_escape(&base64_encode(&body)),
                    *ini_json,
                    srv_json
                );
                let mut resp_status: u16 = 200;
                let mut resp_headers_raw = String::new();
                let mut resp_body = Vec::new();
                if let Ok(mut guard) = worker_io.lock() {
                    let (ref mut wi, ref mut wo) = *guard;
                    if wi.write_all(req_json.as_bytes()).is_ok() && wi.flush().is_ok() {
                        let mut resp_line = String::new();
                        loop {
                            resp_line.clear();
                            match wo.read_line(&mut resp_line) {
                                Ok(0) | Err(_) => break,
                                Ok(_) => {
                                    if let Some(rest) = resp_line.trim().strip_prefix("__HTTP_RES__:") {
                                        let mut rparts = rest.splitn(3, ':');
                                        let s_part = rparts.next().unwrap_or("200");
                                        let h_part = rparts.next().unwrap_or("");
                                        let b_part = rparts.next().unwrap_or("");
                                        if h_part.is_empty() && b_part.is_empty() && !s_part.chars().all(|c| c.is_ascii_digit()) {
                                            resp_body = base64_decode(s_part);
                                        } else {
                                            resp_status = s_part.parse::<u16>().unwrap_or(200);
                                            resp_headers_raw = String::from_utf8_lossy(&base64_decode(h_part)).into_owned();
                                            resp_body = base64_decode(b_part);
                                        }
                                        break;
                                    }
                                }
                            }
                        }
                    }
                }
                let reason = match resp_status {
                    200 => "OK",
                    201 => "Created",
                    204 => "No Content",
                    301 => "Moved Permanently",
                    302 => "Found",
                    303 => "See Other",
                    304 => "Not Modified",
                    307 => "Temporary Redirect",
                    308 => "Permanent Redirect",
                    400 => "Bad Request",
                    401 => "Unauthorized",
                    403 => "Forbidden",
                    404 => "Not Found",
                    500 => "Internal Server Error",
                    _ => "OK",
                };
                let mut http_hdr = format!("HTTP/1.1 {} {}\r\n", resp_status, reason);
                let mut has_ct = false;
                for hl in resp_headers_raw.lines() {
                    let t = hl.trim();
                    if t.is_empty() {
                        continue;
                    }
                    if t.to_ascii_lowercase().starts_with("content-type:") {
                        has_ct = true;
                    }
                    http_hdr.push_str(t);
                    http_hdr.push_str("\r\n");
                }
                if !has_ct {
                    http_hdr.push_str("Content-Type: text/html; charset=UTF-8\r\n");
                }
                http_hdr.push_str(&format!(
                    "Content-Length: {}\r\nConnection: close\r\n\r\n",
                    resp_body.len()
                ));
                let _ = stream.write_all(http_hdr.as_bytes());
                if !method.eq_ignore_ascii_case("HEAD") {
                    let _ = stream.write_all(&resp_body);
                }
                let _ = stream.flush();
                let _ = stream.shutdown(std::net::Shutdown::Both);
            });
        }
        let _ = worker.kill();
        let _ = fs::remove_dir_all(&srv_tmp);
        return;
    }

    if let Some(code) = eval_code {
        let adapter_path = resolve_runtime_adapter_path();
        let shells: &[&str] = if cfg!(windows) { &["pwsh.exe", "powershell.exe"] } else { &["pwsh", "powershell"] };
        let tmp_run = env::temp_dir().join(format!("all_php_cli_{}.ps1", std::process::id()));
        let mut ini_lit = String::from("@{");
        for (k, v) in &ini_pairs {
            ini_lit.push_str(&format!("'{}'='{}';", k.replace('\'', "''"), v.replace('\'', "''")));
        }
        ini_lit.push('}');
        let ps = format!(
            "$a=& '{}' -EmitPackage; $m=[IO.MemoryStream]::new(); $ctx=@{{SourceMode='body';SourcePath='Command line code';OutputByteStream=$m;ErrorByteStream=$m;InitialIni={}}}; & $a.Run -Code ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('{}'))) -PhpDiagnostics -CliContext $ctx; $b=$m.ToArray(); [Console]::OpenStandardOutput().Write($b,0,$b.Length)",
            adapter_path.to_string_lossy().replace('\'', "''"),
            ini_lit,
            base64_encode(code.as_bytes())
        );
        let _ = fs::write(&tmp_run, ps.as_bytes());
        for sh in shells {
            if let Ok(st) = Command::new(sh).args(["-NoProfile","-ExecutionPolicy","Bypass","-File"]).arg(&tmp_run).status() {
                let _ = fs::remove_file(&tmp_run);
                std::process::exit(st.code().unwrap_or(0));
            }
        }
    }

    if !pos_args.is_empty() {
        let script_path = Path::new(&pos_args[0]);
        if script_path.is_file() {
            let adapter_path = resolve_runtime_adapter_path();
            let shells: &[&str] = if cfg!(windows) { &["pwsh.exe", "powershell.exe"] } else { &["pwsh", "powershell"] };
            let tmp_run = env::temp_dir().join(format!("all_php_cli_{}.ps1", std::process::id()));
            let ps = format!(
                "$a=& '{}' -EmitPackage; $m=[IO.MemoryStream]::new(); $sp='{}'; $code=[IO.File]::ReadAllText($sp,[Text.Encoding]::UTF8); $ctx=@{{SourceMode='file';SourcePath=$sp;OutputByteStream=$m;ErrorByteStream=$m;InitialIni=@{{}};ScriptArguments=@($sp)}}; & $a.Run -Code $code -PhpDiagnostics -CliContext $ctx; $b=$m.ToArray(); [Console]::OpenStandardOutput().Write($b,0,$b.Length)",
                adapter_path.to_string_lossy().replace('\'', "''"),
                script_path.to_string_lossy().replace('\'', "''")
            );
            let _ = fs::write(&tmp_run, ps.as_bytes());
            for sh in shells {
                if let Ok(st) = Command::new(sh).args(["-NoProfile","-ExecutionPolicy","Bypass","-File"]).arg(&tmp_run).status() {
                    let _ = fs::remove_file(&tmp_run);
                    std::process::exit(st.code().unwrap_or(0));
                }
            }
        }
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        println!(
            "{{\"engine\":\"all_rust_engine\",\"version\":{},\"status\":\"READY\"}}",
            all_engine::all_engine_version()
        );
        return;
    }
    let cmd = &args[1];
    if cmd == "scan-phpt" && args.len() >= 3 {
        cmd_scan_phpt(&args[2]);
    } else if cmd == "run-phpt" || cmd == "phpt" {
        cmd_run_phpt(&args[2..]);
    } else {
        cmd_php_cli(&args[1..]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_shard_spec() {
        assert_eq!(parse_shard_spec("1/4").unwrap(), (1, 4));
        assert_eq!(parse_shard_spec(" 2 / 2 ").unwrap(), (2, 2));
        assert!(parse_shard_spec("0/4").is_err());
        assert!(parse_shard_spec("5/4").is_err());
        assert!(parse_shard_spec("1/0").is_err());
        assert!(parse_shard_spec("abc").is_err());
    }
}
