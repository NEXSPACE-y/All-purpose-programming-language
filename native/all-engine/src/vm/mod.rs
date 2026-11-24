//! ALL-owned PHP 8.5 Bytecode Virtual Machine (`all_engine::vm`)
//!
//! Provides heap-allocated call frames, exact `memory_limit` and `max_execution_time`
//! tracking, LIFO object ID reuse & cycle GC, `goto` with compile-time scope verification,
//! closures/arrow functions, and PHP 8.5 features (`|>`, `#[\NoDiscard]`, `(void)`, `PHP_BUILD_DATE`).

pub mod bytecode;
pub mod compiler;
pub mod exec;
pub mod heap;
pub mod memory;

use std::collections::HashMap;

use compiler::{compile_source, CompileOutcome};
use exec::{BytecodeVm, ExecOutcome};

pub fn try_run_bytecode_vm(
    source: &[u8],
    source_path: &str,
    ini: &HashMap<String, String>,
    args: &[String],
) -> ExecOutcome {
    let short_open = ini
        .get("short_open_tag")
        .map(|v| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true" | "yes"))
        .unwrap_or(false);

    match compile_source(source, source_path, short_open) {
        CompileOutcome::Unit(prog) => match BytecodeVm::new(prog, ini, args) {
            Ok(mut vm) => vm.run(),
            Err(done) => done,
        },
        CompileOutcome::ParseError { message, line } => {
            let msg = format!("\nParse error: {} in {} on line {}\n", message, source_path, line);
            ExecOutcome::Finished {
                stdout: Vec::new(),
                stderr: msg.as_bytes().to_vec(),
                combined_output: msg.into_bytes(),
                exit_code: 255,
            }
        }
        CompileOutcome::CompileError { message, line } => {
            let msg = format!("\nFatal error: {} in {} on line {}\n", message, source_path, line);
            ExecOutcome::Finished {
                stdout: Vec::new(),
                stderr: msg.as_bytes().to_vec(),
                combined_output: msg.into_bytes(),
                exit_code: 255,
            }
        }
        CompileOutcome::Fallback(reason) => ExecOutcome::Fallback(reason),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use heap::{NativePayload, PhpHeap, Val};
    use memory::MemoryTracker;

    #[test]
    fn test_unbounded_million_loop_no_maxsteps() {
        // Previously blocked at 100,000 steps; now runs 500,000 iterations in milliseconds.
        let code = br#"<?php
$sum = 0;
for ($i = 1; $i <= 500000; $i++) {
    $sum += $i;
}
echo $sum;
"#;
        match try_run_bytecode_vm(code, "loop.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished { stdout, exit_code, .. } => {
                assert_eq!(exit_code, 0);
                assert_eq!(String::from_utf8_lossy(&stdout), "125000250000");
            }
            other => panic!("Expected Finished, got {:?}", other),
        }
    }

    #[test]
    fn test_deep_recursion_heap_frames() {
        // Previously blocked at CallDepth = 64; now runs 500-deep recursion on heap frames cleanly.
        let code = br#"<?php
function sumDown(int $n): int {
    if ($n <= 0) { return 0; }
    return $n + sumDown($n - 1);
}
echo sumDown(500);
"#;
        match try_run_bytecode_vm(code, "rec.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished { stdout, exit_code, .. } => {
                assert_eq!(exit_code, 0);
                assert_eq!(String::from_utf8_lossy(&stdout), "125250");
            }
            other => panic!("Expected Finished, got {:?}", other),
        }
    }

    #[test]
    fn test_bug45392_memory_limit_with_ob_start() {
        let code = br#"<?php
echo __LINE__ . "\n";
ini_set('memory_limit', '2M');
ob_start();
$i = 0;
while ($i++ < 5000) {
    echo str_repeat('may not be displayed ', 42);
}
ob_end_clean();
"#;
        match try_run_bytecode_vm(code, "bug45392.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished {
                stdout,
                stderr,
                combined_output,
                exit_code,
            } => {
                assert_eq!(exit_code, 255);
                assert_eq!(String::from_utf8_lossy(&stdout), "2\n");
                let err_str = String::from_utf8_lossy(&stderr);
                assert!(err_str.contains("Fatal error: Allowed memory size of 2097152 bytes exhausted"));
                let comb_str = String::from_utf8_lossy(&combined_output);
                assert!(!comb_str.contains("may not be displayed"));
            }
            other => panic!("Expected Fatal MemoryExhausted, got {:?}", other),
        }
    }

    #[test]
    fn test_php85_pipe_nodiscard_and_void_cast() {
        let code = br#"<?php
#[\NoDiscard]
function compute(string $s): int {
    return $s |> trim(...) |> strtoupper(...) |> strlen(...);
}
$len = compute('  hello  ');
echo $len . "\n";
(void)compute('ignored safely');
compute('triggers warning');
"#;
        match try_run_bytecode_vm(code, "php85.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished {
                stdout,
                stderr,
                exit_code,
                ..
            } => {
                assert_eq!(exit_code, 0);
                assert_eq!(String::from_utf8_lossy(&stdout), "5\n");
                let warn = String::from_utf8_lossy(&stderr);
                assert!(warn.contains("The return value of function compute() should either be used or intentionally ignored by casting it as (void)"));
                // Only 1 warning (line 9), NOT line 8 which used (void) cast!
                assert_eq!(warn.matches("Warning:").count(), 1);
            }
            other => panic!("Expected Finished, got {:?}", other),
        }
    }

    #[test]
    fn test_goto_valid_and_invalid_loop_jump() {
        let ok_code = br#"<?php
$i = 0;
while ($i < 10) {
    $i++;
    if ($i === 4) { goto out; }
}
out:
echo $i;
"#;
        match try_run_bytecode_vm(ok_code, "goto_ok.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished { stdout, exit_code, .. } => {
                assert_eq!(exit_code, 0);
                assert_eq!(String::from_utf8_lossy(&stdout), "4");
            }
            other => panic!("Expected Finished, got {:?}", other),
        }

        let bad_code = br#"<?php
goto inside;
while (true) {
    inside:
    break;
}
"#;
        match try_run_bytecode_vm(bad_code, "goto_bad.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished {
                combined_output,
                exit_code,
                ..
            } => {
                assert_eq!(exit_code, 255);
                let out = String::from_utf8_lossy(&combined_output);
                assert!(out.contains("'goto' into loop or switch statement is disallowed"));
            }
            other => panic!("Expected CompileError, got {:?}", other),
        }
    }

    #[test]
    fn test_heap_lifo_id_and_weakref_cycle_gc() {
        let mut mem = MemoryTracker::new(None);
        let mut heap = PhpHeap::new();
        let o1 = heap.alloc_object(&mut mem, "Node".into(), Vec::new(), NativePayload::None).unwrap();
        let o2 = heap.alloc_object(&mut mem, "Node".into(), Vec::new(), NativePayload::None).unwrap();
        assert_eq!(heap.objects[o1 as usize].handle_id, 1);
        assert_eq!(heap.objects[o2 as usize].handle_id, 2);
        // Form a cycle o1 <-> o2 and hold a WeakRef from root `wr` to `o1`
        heap.objects[o1 as usize].props.push(("peer".into(), Val::Obj(o2)));
        heap.objects[o2 as usize].props.push(("peer".into(), Val::Obj(o1)));
        let wr = heap
            .alloc_object(&mut mem, "WeakReference".into(), Vec::new(), NativePayload::WeakRef { target: Some(o1) })
            .unwrap();

        let pending = heap.collect_unreachable(&mut mem, &[Val::Obj(wr)], |_| false);
        assert!(pending.is_empty());
        assert_eq!(heap.gc_collected, 2);
        // WeakRef must be automatically cleared when cycle o1<->o2 is collected!
        assert!(matches!(heap.objects[wr as usize].payload, NativePayload::WeakRef { target: None }));
        // Next allocated object reuses handle #2 LIFO!
        let o3 = heap.alloc_object(&mut mem, "Fresh".into(), Vec::new(), NativePayload::None).unwrap();
        assert_eq!(heap.objects[o3 as usize].handle_id, 2);
    }

    #[test]
    fn test_gh20657_001_lazy_ghost_cycle_gc() {
        let code = br#"<?php
class C {
    public $a;
}
$reflector = new ReflectionClass(C::class);
for ($i = 0; $i < 10000; $i++) {
    $obj = $reflector->newLazyGhost(function ($obj) {});
    $obj2 = $obj;
    unset($obj2);
    $reflector->getProperty('a')->setRawValueWithoutLazyInitialization($obj, $obj);
}
var_dump($obj);
"#;
        match try_run_bytecode_vm(code, "gh20657_001.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished { stdout, exit_code, .. } => {
                assert_eq!(exit_code, 0);
                let s = String::from_utf8_lossy(&stdout);
                assert!(s.contains("object(C)#") && s.contains("[\"a\"]=>\n  *RECURSION*"), "got: {}", s);
            }
            other => panic!("Expected Finished, got {:?}", other),
        }
    }

    #[test]
    fn test_gh20657_002_reset_as_lazy_during_gc() {
        let code = br#"<?php
class C {
    public $a;
}
class D {
    public $self;
    public function __construct() {
        $this->self = $this;
    }
    public function __destruct() {
        global $obj, $reflector;
        $reflector->resetAsLazyGhost($obj, function () {});
    }
}
new D();
$reflector = new ReflectionClass(C::class);
for ($i = 0; $i < 10000; $i++) {
    $obj = $reflector->newLazyGhost(function ($obj) {});
    $obj2 = $obj;
    unset($obj2);
    $reflector->getProperty('a')->setRawValueWithoutLazyInitialization($obj, $obj);
}
var_dump($obj);
"#;
        match try_run_bytecode_vm(code, "gh20657_002.php", &HashMap::new(), &[]) {
            ExecOutcome::Finished { stdout, exit_code, .. } => {
                assert_eq!(exit_code, 0);
                let s = String::from_utf8_lossy(&stdout);
                assert!(s.contains("object(C)#") && s.contains("[\"a\"]=>\n  *RECURSION*"), "got: {}", s);
            }
            other => panic!("Expected Finished, got {:?}", other),
        }
    }
}
