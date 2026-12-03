//! Standalone ALL-owned PHP 8.5.12 CLI Executable (`all-php` / `all-php.exe`)
//!
//! Supports `-v`, `-m`, `-l`, `-n`, `-d key[=val]`, `-r <code>`, `-f <file>`,
//! positional `<script.php> [-- args...]`, and stdin script execution without
//! delegating to any external `php.exe` binary.

use std::collections::HashMap;
use std::env;
use std::fs;
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};

fn main() -> ExitCode {
    let raw_args: Vec<String> = env::args().skip(1).collect();
    if raw_args.iter().any(|a| a == "-S") {
        let runner_name = if cfg!(windows) { "all_runner.exe" } else { "all_runner" };
        let runner_path = env::current_exe()
            .ok()
            .and_then(|p| p.parent().map(|d| d.join(runner_name)))
            .filter(|p| p.is_file())
            .unwrap_or_else(|| PathBuf::from(runner_name));
        match Command::new(&runner_path)
            .args(&raw_args)
            .stdin(Stdio::inherit())
            .stdout(Stdio::inherit())
            .stderr(Stdio::inherit())
            .status()
        {
            Ok(st) => return ExitCode::from((st.code().unwrap_or(1) & 0xFF) as u8),
            Err(e) => {
                eprintln!("ALL-PHP server delegation failed ({}): {}", runner_path.display(), e);
                return ExitCode::from(1);
            }
        }
    }
    let mut ini: HashMap<String, String> = HashMap::new();
    let mut run_code: Option<String> = None;
    let mut script_file: Option<String> = None;
    let mut lint_only = false;
    let mut script_args: Vec<String> = Vec::new();

    let mut i = 0usize;
    while i < raw_args.len() {
        let arg = &raw_args[i];
        if arg == "--" {
            i += 1;
            while i < raw_args.len() {
                script_args.push(raw_args[i].clone());
                i += 1;
            }
            break;
        }
        if arg == "-v" || arg == "--version" {
            println!("PHP 8.5.12 (cli) (ALL-Engine Native Runtime) (ZTS x64)");
            println!("Copyright (c) ALL (ALMIGHTY) Polyglot Runtime");
            return ExitCode::from(0);
        }
        if arg == "-m" {
            let modules = [
                "bcmath", "calendar", "Core", "ctype", "curl", "date", "dba", "dom", "enchant", "exif", "fileinfo", "filter", "gd", "gettext", "hash",
                "iconv", "json", "libxml", "mbstring", "pcre", "PDO", "pdo_sqlite", "Phar", "posix",
                "random", "Reflection", "session", "shmop", "SimpleXML", "sockets", "sodium", "SPL", "sqlite3", "standard",
                "sysvmsg", "sysvsem", "sysvshm", "tidy", "tokenizer", "uri", "xml", "xmlreader", "xmlwriter", "zlib",
            ];
            println!("[PHP Modules]");
            for m in modules {
                println!("{}", m);
            }
            println!("\n[Zend Modules]");
            return ExitCode::from(0);
        }
        if arg == "--ini" {
            println!("Configuration File (php.ini) Path: (none)");
            println!("Loaded Configuration File:         (none)");
            println!("Scan for additional .ini files in: (none)");
            println!("Additional .ini files parsed:      (none)");
            return ExitCode::from(0);
        }
        if arg == "-n" {
            i += 1;
            continue;
        }
        if arg == "-l" {
            lint_only = true;
            i += 1;
            continue;
        }
        if arg == "-d" {
            i += 1;
            if i < raw_args.len() {
                parse_ini_flag(&raw_args[i], &mut ini);
                i += 1;
            }
            continue;
        }
        if let Some(rest) = arg.strip_prefix("-d") {
            if !rest.is_empty() {
                parse_ini_flag(rest, &mut ini);
                i += 1;
                continue;
            }
        }
        if arg == "-r" {
            i += 1;
            if i < raw_args.len() {
                run_code = Some(raw_args[i].clone());
                i += 1;
                while i < raw_args.len() {
                    if raw_args[i] != "--" {
                        script_args.push(raw_args[i].clone());
                    }
                    i += 1;
                }
                break;
            }
            eprintln!("Usage: all-php -r <code>");
            return ExitCode::from(1);
        }
        if arg == "-f" {
            i += 1;
            if i < raw_args.len() {
                script_file = Some(raw_args[i].clone());
                i += 1;
                while i < raw_args.len() {
                    if raw_args[i] != "--" {
                        script_args.push(raw_args[i].clone());
                    }
                    i += 1;
                }
                break;
            }
            eprintln!("Usage: all-php -f <file>");
            return ExitCode::from(1);
        }
        if !arg.starts_with('-') {
            script_file = Some(arg.clone());
            i += 1;
            while i < raw_args.len() {
                script_args.push(raw_args[i].clone());
                i += 1;
            }
            break;
        }
        i += 1;
    }

    let (source_bytes, source_path, full_argv) = if let Some(code) = run_code {
        let mut wrapped = b"<?php ".to_vec();
        wrapped.extend_from_slice(code.as_bytes());
        let mut av = vec!["Standard input code".to_string()];
        av.extend(script_args);
        (wrapped, "Command line code".to_string(), av)
    } else if let Some(file) = script_file {
        let p = Path::new(&file);
        if !p.is_file() {
            eprintln!("Could not open input file: {}", file);
            return ExitCode::from(1);
        }
        let abs = p.canonicalize().unwrap_or_else(|_| p.to_path_buf());
        let abs_str = strip_win_verbatim(&abs.to_string_lossy());
        match fs::read(&abs) {
            Ok(b) => {
                let mut av = vec![file];
                av.extend(script_args);
                (b, abs_str, av)
            }
            Err(e) => {
                eprintln!("Could not open input file: {} ({})", file, e);
                return ExitCode::from(1);
            }
        }
    } else {
        let mut buf = Vec::new();
        let _ = io::stdin().read_to_end(&mut buf);
        let mut av = vec!["Standard input code".to_string()];
        av.extend(script_args);
        (buf, "Standard input code".to_string(), av)
    };

    if lint_only {
        let short_open = ini
            .get("short_open_tag")
            .map(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
            .unwrap_or(false);
        match all_engine::vm::compiler::compile_source(&source_bytes, &source_path, short_open) {
            all_engine::vm::compiler::CompileOutcome::ParseError { message, line } => {
                eprintln!("Parse error: {} in {} on line {}", message, source_path, line);
                println!("Errors parsing {}", source_path);
                return ExitCode::from(255);
            }
            all_engine::vm::compiler::CompileOutcome::CompileError { message, line } => {
                eprintln!("Fatal error: {} in {} on line {}", message, source_path, line);
                println!("Errors parsing {}", source_path);
                return ExitCode::from(255);
            }
            _ => {
                println!("No syntax errors detected in {}", source_path);
                return ExitCode::from(0);
            }
        }
    }

    // 1. Try native bytecode VM directly (separating stdout & stderr cleanly)
    match all_engine::vm::try_run_bytecode_vm(&source_bytes, &source_path, &ini, &full_argv) {
        all_engine::vm::exec::ExecOutcome::Finished {
            stdout,
            stderr,
            exit_code,
            ..
        } => {
            let _ = io::stdout().write_all(&stdout);
            let _ = io::stdout().flush();
            let _ = io::stderr().write_all(&stderr);
            let _ = io::stderr().flush();
            return ExitCode::from((exit_code & 0xFF) as u8);
        }
        all_engine::vm::exec::ExecOutcome::Fallback(_) => {}
    }

    // 2. Try procedural AST VM fast-path if valid UTF-8
    if let Ok(src_str) = std::str::from_utf8(&source_bytes) {
        if let all_engine::php_vm::PhpVmOutcome::Executed { output, exit_code } =
            all_engine::php_vm::execute_php_script(src_str, &source_path, &ini, &full_argv, &[])
        {
            let _ = io::stdout().write_all(&output);
            let _ = io::stdout().flush();
            return ExitCode::from((exit_code & 0xFF) as u8);
        }
    }

    // 3. Fall back to ALL's own PHP adapter (`languages/php.ps1` / `ALL_PHP_v3_12_adapter.ps1`) — NEVER stock `php.exe`!
    if let Some(adapter) = locate_all_php_adapter() {
        let code_b64 = base64_encode(&source_bytes);
        let is_utf8 = std::str::from_utf8(&source_bytes).is_ok();
        let mut ini_lit = String::from("@{");
        for (k, v) in &ini {
            ini_lit.push_str(&format!("'{}'='{}';", k.replace('\'', "''"), v.replace('\'', "''")));
        }
        ini_lit.push('}');
        let mut args_lit = String::from("@(");
        for (idx, a) in full_argv.iter().enumerate() {
            if idx > 0 {
                args_lit.push(',');
            }
            args_lit.push_str(&format!("'{}'", a.replace('\'', "''")));
        }
        args_lit.push(')');
        let decode_expr = if is_utf8 {
            format!("[System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('{}'))", code_b64)
        } else {
            format!("[System.Text.Encoding]::GetEncoding(28591).GetString([Convert]::FromBase64String('{}'))", code_b64)
        };
        let raw_flag = if is_utf8 { "$false" } else { "$true" };
        let ps_cmd = format!(
            "$ErrorActionPreference='Stop'; \
             $ad = & '{}'; \
             $outMs = [System.IO.MemoryStream]::new(); \
             $errMs = [System.IO.MemoryStream]::new(); \
             $ini = {}; \
             $sargs = [string[]]{}; \
             $ctx = @{{ SourceMode='file'; SourcePath='{}'; OutputByteStream=$outMs; ErrorByteStream=$errMs; InitialIni=$ini; ScriptArguments=$sargs; SourceIsRawBytes={} }}; \
             $src = {}; \
             & $ad.Run -Code $src -PhpDiagnostics -CliContext $ctx; \
             $rawOut = $outMs.ToArray(); if ($rawOut.Length -gt 0) {{ [Console]::OpenStandardOutput().Write($rawOut, 0, $rawOut.Length) }}; \
             $rawErr = $errMs.ToArray(); if ($rawErr.Length -gt 0) {{ [Console]::OpenStandardError().Write($rawErr, 0, $rawErr.Length) }}; \
             exit ([int]$ctx['ExitCode'])",
            adapter.to_string_lossy().replace('\'', "''"),
            ini_lit,
            args_lit,
            source_path.replace('\'', "''"),
            raw_flag,
            decode_expr
        );
        let shells: &[&str] = if cfg!(windows) { &["pwsh.exe", "powershell.exe"] } else { &["pwsh"] };
        for shell in shells {
            match Command::new(shell)
                .args(["-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", &ps_cmd])
                .stdin(Stdio::inherit())
                .stdout(Stdio::inherit())
                .stderr(Stdio::inherit())
                .status()
            {
                Ok(status) => return ExitCode::from((status.code().unwrap_or(1) & 0xFF) as u8),
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                Err(_) => break,
            }
        }
    }

    eprintln!("ALL-PHP runtime error: could not locate internal adapter fallback");
    ExitCode::from(1)
}

fn parse_ini_flag(spec: &str, ini: &mut HashMap<String, String>) {
    if let Some((k, v)) = spec.split_once('=') {
        ini.insert(k.trim().to_string(), v.trim_matches('"').to_string());
    } else {
        ini.insert(spec.trim().to_string(), "1".to_string());
    }
}

fn strip_win_verbatim(s: &str) -> String {
    s.strip_prefix(r"\\?\").unwrap_or(s).to_string()
}

fn locate_all_php_adapter() -> Option<PathBuf> {
    if let Ok(exe) = env::current_exe() {
        if let Some(dir) = exe.parent() {
            for rel in ["languages/php.ps1", "ALL_PHP_v3_12_adapter.ps1", "../package/ALL_PHP_v3_12_adapter.ps1"] {
                let cand = dir.join(rel);
                if cand.is_file() {
                    return Some(cand);
                }
            }
        }
    }
    for fixed in [r"D:\ALL\package\ALL_PHP_v3_12_adapter.ps1", r"D:\ALL\languages\php.ps1"] {
        let p = PathBuf::from(fixed);
        if p.is_file() {
            return Some(p);
        }
    }
    None
}

fn base64_encode(input: &[u8]) -> String {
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
    String::from_utf8(out).unwrap_or_default()
}
