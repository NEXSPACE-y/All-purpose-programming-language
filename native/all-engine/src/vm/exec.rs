//! Stack-based bytecode VM executor with heap-allocated `CallFrame` stack,
//! zero artificial `MaxSteps`, live `MemoryTracker` (`memory_limit`),
//! `TimeLimitTracker` (`max_execution_time` / `set_time_limit`), output buffering,
//! closures, `goto`, and PHP 8.5 `|>`, `#[\NoDiscard]`, `(void)` support.

use std::collections::HashMap;
use std::rc::Rc;

use super::bytecode::*;
use super::compiler::CompiledProgram;
use super::heap::*;
use super::memory::*;

#[derive(Debug, Clone)]
pub enum ExecOutcome {
    Finished {
        stdout: Vec<u8>,
        stderr: Vec<u8>,
        combined_output: Vec<u8>,
        exit_code: i32,
    },
    Fallback(String),
}

#[derive(Debug, Clone)]
struct StackItem {
    val: Val,
    no_discard_fn: Option<String>,
}

impl StackItem {
    #[inline]
    fn plain(val: Val) -> Self {
        Self {
            val,
            no_discard_fn: None,
        }
    }
}

struct CallFrame {
    chunk_id: usize,
    pc: usize,
    locals: HashMap<String, Val>,
    global_links: std::collections::HashSet<String>,
    eval_stack: Vec<StackItem>,
    #[allow(dead_code)]
    caller_line: u32,
    caller_no_discard: Option<String>,
    discard_return: bool,
}

enum StepSignal {
    Continue,
    Exit(i32),
    Fatal { msg: String },
    Fallback(String),
}

pub struct BytecodeVm {
    pub program: CompiledProgram,
    pub heap: PhpHeap,
    pub mem: MemoryTracker,
    pub timer: TimeLimitTracker,
    pub ini: HashMap<String, String>,
    pub globals: HashMap<String, Val>,
    pub functions: HashMap<String, usize>, // lower_name -> chunk_id
    frames: Vec<CallFrame>,
    stdout: Vec<u8>,
    stderr: Vec<u8>,
    combined: Vec<u8>,
    ob_stack: Vec<Vec<u8>>,
    silence_depth: u32,
    error_reporting: i64,
    max_call_depth: usize,
}

impl BytecodeVm {
    pub fn new(
        program: CompiledProgram,
        ini: &HashMap<String, String>,
        args: &[String],
    ) -> Result<Self, ExecOutcome> {
        let mut ini_map = HashMap::new();
        ini_map.insert("memory_limit".into(), "128M".into());
        ini_map.insert("max_execution_time".into(), "0".into());
        ini_map.insert("error_reporting".into(), "-1".into());
        ini_map.insert("display_errors".into(), "1".into());
        for (k, v) in ini {
            ini_map.insert(k.clone(), v.clone());
        }

        let mem = MemoryTracker::new(ini_map.get("memory_limit").map(|s| s.as_str()));
        let timer = TimeLimitTracker::new(ini_map.get("max_execution_time").map(|s| s.as_str()));
        let err_rep = ini_map
            .get("error_reporting")
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(-1);

        let mut vm = Self {
            program,
            heap: PhpHeap::new(),
            mem,
            timer,
            ini: ini_map,
            globals: HashMap::new(),
            functions: HashMap::new(),
            frames: Vec::with_capacity(64),
            stdout: Vec::new(),
            stderr: Vec::new(),
            combined: Vec::new(),
            ob_stack: Vec::new(),
            silence_depth: 0,
            error_reporting: err_rep,
            max_call_depth: 8192,
        };

        // Hoist top-level function definitions in chunk 0
        let main_code = vm.program.chunks[0].code.clone();
        for ins in &main_code {
            if let Op::DefineFunc(cid) = ins.op {
                let lower = vm.program.chunks[cid].name.to_ascii_lowercase();
                if vm.functions.contains_key(&lower) {
                    let orig_line = vm.program.chunks[vm.functions[&lower]].start_line;
                    let file = vm.program.chunks[0].file.clone();
                    let msg = format!(
                        "\nFatal error: Cannot redeclare {}() (previously declared in {}:{}) in {} on line {}\n",
                        vm.program.chunks[cid].name, file, orig_line, file, ins.line
                    );
                    return Err(ExecOutcome::Finished {
                        stdout: Vec::new(),
                        stderr: msg.as_bytes().to_vec(),
                        combined_output: msg.into_bytes(),
                        exit_code: 255,
                    });
                }
                vm.functions.insert(lower, cid);
            }
        }

        // Populate `$argc` and `$argv`
        let mut argv_arr = HeapArray::new();
        for a in args {
            let _ = argv_arr.append(Val::from_str_slice(a.as_bytes()));
        }
        if let Ok(aid) = vm.heap.alloc_array(&mut vm.mem, argv_arr) {
            vm.globals.insert("argv".into(), Val::Array(aid));
            vm.globals.insert("argc".into(), Val::Int(args.len() as i64));
        }

        Ok(vm)
    }

    pub fn run(&mut self) -> ExecOutcome {
        self.frames.push(CallFrame {
            chunk_id: 0,
            pc: 0,
            locals: HashMap::new(),
            global_links: std::collections::HashSet::new(),
            eval_stack: Vec::with_capacity(16),
            caller_line: 1,
            caller_no_discard: None,
            discard_return: true,
        });

        loop {
            if self.frames.is_empty() {
                break;
            }
            match self.step() {
                StepSignal::Continue => {}
                StepSignal::Exit(code) => {
                    self.flush_all_output_buffers();
                    return ExecOutcome::Finished {
                        stdout: std::mem::take(&mut self.stdout),
                        stderr: std::mem::take(&mut self.stderr),
                        combined_output: std::mem::take(&mut self.combined),
                        exit_code: code,
                    };
                }
                StepSignal::Fatal { msg } => {
                    // Do NOT flush active `ob_start` buffers on Fatal memory/time errors (matches PHP bug45392)!
                    self.ob_stack.clear();
                    self.stderr.extend_from_slice(msg.as_bytes());
                    self.combined.extend_from_slice(msg.as_bytes());
                    return ExecOutcome::Finished {
                        stdout: std::mem::take(&mut self.stdout),
                        stderr: std::mem::take(&mut self.stderr),
                        combined_output: std::mem::take(&mut self.combined),
                        exit_code: 255,
                    };
                }
                StepSignal::Fallback(reason) => {
                    return ExecOutcome::Fallback(reason);
                }
            }
        }

        self.flush_all_output_buffers();
        ExecOutcome::Finished {
            stdout: std::mem::take(&mut self.stdout),
            stderr: std::mem::take(&mut self.stderr),
            combined_output: std::mem::take(&mut self.combined),
            exit_code: 0,
        }
    }

    fn current_file_line(&self) -> (String, u32) {
        if let Some(frame) = self.frames.last() {
            let chunk = &self.program.chunks[frame.chunk_id];
            let idx = frame.pc.saturating_sub(1).min(chunk.code.len().saturating_sub(1));
            let line = chunk.code.get(idx).map(|i| i.line).unwrap_or(chunk.start_line);
            (chunk.file.clone(), line)
        } else {
            (self.program.chunks[0].file.clone(), 1)
        }
    }

    fn write_output(&mut self, bytes: &[u8]) -> Result<(), MemoryExhaustedError> {
        if let Some(top_ob) = self.ob_stack.last_mut() {
            self.mem.try_alloc(bytes.len())?;
            top_ob.extend_from_slice(bytes);
        } else {
            self.stdout.extend_from_slice(bytes);
            self.combined.extend_from_slice(bytes);
        }
        Ok(())
    }

    fn emit_warning(&mut self, msg: &str, line: u32) {
        if self.silence_depth > 0 || (self.error_reporting & 2) == 0 {
            return;
        }
        let file = self
            .frames
            .last()
            .map(|f| self.program.chunks[f.chunk_id].file.as_str())
            .unwrap_or("-");
        let diag = format!("\nWarning: {} in {} on line {}\n", msg, file, line);
        self.stderr.extend_from_slice(diag.as_bytes());
        if let Some(top_ob) = self.ob_stack.last_mut() {
            top_ob.extend_from_slice(diag.as_bytes());
        } else {
            self.combined.extend_from_slice(diag.as_bytes());
        }
    }

    fn flush_all_output_buffers(&mut self) {
        while let Some(buf) = self.ob_stack.pop() {
            if let Some(parent) = self.ob_stack.last_mut() {
                parent.extend_from_slice(&buf);
            } else {
                self.stdout.extend_from_slice(&buf);
                self.combined.extend_from_slice(&buf);
            }
        }
    }

    fn get_var_slot(&self, name: &str) -> Option<Val> {
        let frame = self.frames.last()?;
        if frame.chunk_id == 0 || frame.global_links.contains(name) {
            self.globals.get(name).cloned()
        } else {
            frame.locals.get(name).cloned()
        }
    }

    fn set_var_val(&mut self, name: &str, new_val: Val) {
        let is_global = self
            .frames
            .last()
            .map(|f| f.chunk_id == 0 || f.global_links.contains(name))
            .unwrap_or(true);
        if is_global {
            if let Some(Val::Ref(rid)) = self.globals.get(name).cloned() {
                self.heap.refs[rid as usize].value = new_val;
                return;
            }
            self.globals.insert(name.to_string(), new_val);
        } else if let Some(frame) = self.frames.last_mut() {
            if let Some(Val::Ref(rid)) = frame.locals.get(name).cloned() {
                self.heap.refs[rid as usize].value = new_val;
                return;
            }
            frame.locals.insert(name.to_string(), new_val);
        }
    }

    fn pop_val(&mut self) -> Val {
        let raw = self
            .frames
            .last_mut()
            .and_then(|f| f.eval_stack.pop())
            .map(|s| s.val)
            .unwrap_or(Val::Null);
        self.heap.deref(&raw)
    }

    fn push_plain(&mut self, val: Val) {
        if let Some(f) = self.frames.last_mut() {
            f.eval_stack.push(StackItem::plain(val));
        }
    }

    fn step(&mut self) -> StepSignal {
        if let Err(te) = self.timer.poll() {
            let (file, line) = self.current_file_line();
            return StepSignal::Fatal {
                msg: te.format_fatal(&file, line),
            };
        }

        let (chunk_id, pc) = {
            let f = self.frames.last().unwrap();
            (f.chunk_id, f.pc)
        };
        let instr = self.program.chunks[chunk_id].code[pc].clone();
        self.frames.last_mut().unwrap().pc += 1;
        let line = instr.line;

        match instr.op {
            Op::Nop => StepSignal::Continue,
            Op::Pop => {
                let _ = self.frames.last_mut().unwrap().eval_stack.pop();
                StepSignal::Continue
            }
            Op::PopStmtResult => {
                if let Some(item) = self.frames.last_mut().unwrap().eval_stack.pop() {
                    if let Some(fn_name) = item.no_discard_fn {
                        self.emit_warning(
                            &format!(
                                "The return value of function {}() should either be used or intentionally ignored by casting it as (void)",
                                fn_name
                            ),
                            line,
                        );
                    }
                }
                StepSignal::Continue
            }
            Op::Dup => {
                if let Some(top) = self.frames.last().unwrap().eval_stack.last().cloned() {
                    self.frames.last_mut().unwrap().eval_stack.push(top);
                }
                StepSignal::Continue
            }
            Op::PushNull => {
                self.push_plain(Val::Null);
                StepSignal::Continue
            }
            Op::PushBool(b) => {
                self.push_plain(Val::Bool(b));
                StepSignal::Continue
            }
            Op::PushInt(i) => {
                self.push_plain(Val::Int(i));
                StepSignal::Continue
            }
            Op::PushFloat(f) => {
                self.push_plain(Val::Float(f));
                StepSignal::Continue
            }
            Op::PushBytes(b) => match self.heap.alloc_str(&mut self.mem, b) {
                Ok(v) => {
                    self.push_plain(v);
                    StepSignal::Continue
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            },
            Op::InlineHtml(b) => match self.write_output(&b) {
                Ok(()) => StepSignal::Continue,
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            },
            Op::Echo => {
                let v = self.pop_val();
                let bytes = match self.val_to_bytes(&v, line) {
                    Ok(b) => b,
                    Err(sig) => return sig,
                };
                match self.write_output(&bytes) {
                    Ok(()) => StepSignal::Continue,
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        }
                    }
                }
            }
            Op::LoadVar(name) => {
                if name == "GLOBALS" {
                    return StepSignal::Fallback("superglobal_GLOBALS".into());
                }
                match self.get_var_slot(&name) {
                    Some(v) => {
                        let dv = self.heap.deref(&v);
                        self.push_plain(dv);
                    }
                    None => {
                        self.emit_warning(&format!("Undefined variable ${}", name), line);
                        self.push_plain(Val::Null);
                    }
                }
                StepSignal::Continue
            }
            Op::StoreVar(name) => {
                let mut v = self.pop_val();
                if let Val::Array(aid) = v {
                    match self.heap.clone_array_cow(&mut self.mem, aid) {
                        Ok(cid) => v = Val::Array(cid),
                        Err(me) => {
                            let (file, _) = self.current_file_line();
                            return StepSignal::Fatal {
                                msg: me.format_fatal(&file, line),
                            };
                        }
                    }
                }
                self.set_var_val(&name, v.clone());
                self.push_plain(v);
                StepSignal::Continue
            }
            Op::AssignRefVar(_lhs) => {
                // Delegate reference aliasing edge cases cleanly unless needed
                StepSignal::Fallback("assign_ref_var".into())
            }
            Op::UnsetVar(name) => {
                let is_global = self
                    .frames
                    .last()
                    .map(|f| f.chunk_id == 0 || f.global_links.contains(&name))
                    .unwrap_or(true);
                if is_global {
                    self.globals.remove(&name);
                } else if let Some(f) = self.frames.last_mut() {
                    f.locals.remove(&name);
                }
                StepSignal::Continue
            }
            Op::IssetVar(name) => {
                let ok = self
                    .get_var_slot(&name)
                    .map(|v| !matches!(self.heap.deref(&v), Val::Null))
                    .unwrap_or(false);
                self.push_plain(Val::Bool(ok));
                StepSignal::Continue
            }
            Op::EmptyVar(name) => {
                let empty = self
                    .get_var_slot(&name)
                    .map(|v| !self.is_truthy(&self.heap.deref(&v)))
                    .unwrap_or(true);
                self.push_plain(Val::Bool(empty));
                StepSignal::Continue
            }
            Op::BindGlobal(name) => {
                if let Some(f) = self.frames.last_mut() {
                    if f.chunk_id != 0 {
                        f.global_links.insert(name);
                    }
                }
                StepSignal::Continue
            }
            Op::NewArray(_) => match self.heap.alloc_array(&mut self.mem, HeapArray::new()) {
                Ok(aid) => {
                    self.push_plain(Val::Array(aid));
                    StepSignal::Continue
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            },
            Op::ArrayAppend => {
                let val = self.pop_val();
                let arr_val = self.pop_val();
                let Val::Array(aid) = arr_val else {
                    return StepSignal::Fallback("append_non_array".into());
                };
                if let Err(me) = self.mem.try_alloc(32) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                if let Err(err_msg) = self.heap.arrays[aid as usize].append(val) {
                    return StepSignal::Fallback(err_msg.into());
                }
                self.push_plain(Val::Array(aid));
                StepSignal::Continue
            }
            Op::ArraySetKey => {
                let val = self.pop_val();
                let key_val = self.pop_val();
                let arr_val = self.pop_val();
                let Val::Array(aid) = arr_val else {
                    return StepSignal::Fallback("setkey_non_array".into());
                };
                let key = match self.val_to_array_key(&key_val) {
                    Some(k) => k,
                    None => return StepSignal::Fallback("special_array_key".into()),
                };
                if let Err(me) = self.mem.try_alloc(32) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                self.heap.arrays[aid as usize].set(key, val);
                self.push_plain(Val::Array(aid));
                StepSignal::Continue
            }
            Op::ArraySpread => {
                let spread_val = self.pop_val();
                let arr_val = self.pop_val();
                let Val::Array(aid) = arr_val else {
                    return StepSignal::Fallback("spread_non_array".into());
                };
                let Val::Array(src_id) = spread_val else {
                    return StepSignal::Fallback("spread_non_array_rhs".into());
                };
                let entries = self.heap.arrays[src_id as usize].entries.clone();
                if let Err(me) = self.mem.try_alloc(entries.len().saturating_mul(32)) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                for (k, v) in entries {
                    match k {
                        ArrKey::Int(_) => {
                            let _ = self.heap.arrays[aid as usize].append(v);
                        }
                        ArrKey::Str(s) => {
                            self.heap.arrays[aid as usize].set(ArrKey::Str(s), v);
                        }
                    }
                }
                self.push_plain(Val::Array(aid));
                StepSignal::Continue
            }
            Op::LoadDim => {
                let key_val = self.pop_val();
                let base_val = self.pop_val();
                match base_val {
                    Val::Array(aid) => {
                        let Some(key) = self.val_to_array_key(&key_val) else {
                            return StepSignal::Fallback("dim_key_diagnostic".into());
                        };
                        if let Some(found) = self.heap.arrays[aid as usize].get(&key).cloned() {
                            let dv = self.heap.deref(&found);
                            self.push_plain(dv);
                        } else {
                            return StepSignal::Fallback("undefined_array_key".into());
                        }
                    }
                    Val::Str(s) => {
                        if let Val::Int(idx) = key_val {
                            let eff = if idx < 0 { s.len() as i64 + idx } else { idx };
                            if eff >= 0 && (eff as usize) < s.len() {
                                let ch = vec![s[eff as usize]];
                                self.push_plain(Val::Str(Rc::new(ch)));
                            } else {
                                self.push_plain(Val::empty_str());
                            }
                        } else {
                            return StepSignal::Fallback("str_dim_non_int".into());
                        }
                    }
                    _ => return StepSignal::Fallback("dim_non_array".into()),
                }
                StepSignal::Continue
            }
            Op::IncDecVar { name, inc, pre } => {
                let cur = match self.get_var_slot(&name) {
                    Some(v) => self.heap.deref(&v),
                    None => {
                        self.emit_warning(&format!("Undefined variable ${}", name), line);
                        Val::Null
                    }
                };
                let next = match cur {
                    Val::Int(i) => {
                        if inc {
                            match i.checked_add(1) {
                                Some(ni) => Val::Int(ni),
                                None => Val::Float((i as f64) + 1.0),
                            }
                        } else {
                            match i.checked_sub(1) {
                                Some(ni) => Val::Int(ni),
                                None => Val::Float((i as f64) - 1.0),
                            }
                        }
                    }
                    Val::Float(f) => Val::Float(if inc { f + 1.0 } else { f - 1.0 }),
                    Val::Null => {
                        if inc {
                            Val::Int(1)
                        } else {
                            return StepSignal::Fallback("dec_null_diag".into());
                        }
                    }
                    _ => return StepSignal::Fallback("incdec_non_numeric".into()),
                };
                self.set_var_val(&name, next.clone());
                self.push_plain(if pre { next } else { cur });
                StepSignal::Continue
            }
            Op::Unary(uop) => {
                let v = self.pop_val();
                let res = match uop {
                    UnOp::Not => Val::Bool(!self.is_truthy(&v)),
                    UnOp::Neg => match v {
                        Val::Int(i) => i.checked_neg().map(Val::Int).unwrap_or(Val::Float(-(i as f64))),
                        Val::Float(f) => Val::Float(-f),
                        _ => return StepSignal::Fallback("unary_neg_non_num".into()),
                    },
                    UnOp::Plus => match v {
                        Val::Int(i) => Val::Int(i),
                        Val::Float(f) => Val::Float(f),
                        _ => return StepSignal::Fallback("unary_plus_non_num".into()),
                    },
                    UnOp::BitNot => match v {
                        Val::Int(i) => Val::Int(!i),
                        Val::Str(s) => {
                            let inv: Vec<u8> = s.iter().map(|b| !b).collect();
                            Val::Str(Rc::new(inv))
                        }
                        _ => return StepSignal::Fallback("bitnot_other".into()),
                    },
                };
                self.push_plain(res);
                StepSignal::Continue
            }
            Op::Cast(ck) => {
                // Note: for `(void)`, intentionally discard `no_discard_fn` without warning!
                if ck == CastKind::Void {
                    let _ = self.frames.last_mut().unwrap().eval_stack.pop();
                    self.push_plain(Val::Null);
                    return StepSignal::Continue;
                }
                let v = self.pop_val();
                let out = match ck {
                    CastKind::Bool => Val::Bool(self.is_truthy(&v)),
                    CastKind::Int => match v {
                        Val::Null => Val::Int(0),
                        Val::Bool(b) => Val::Int(if b { 1 } else { 0 }),
                        Val::Int(i) => Val::Int(i),
                        Val::Float(f) if f.is_finite() && f >= (i64::MIN as f64) && f < 9223372036854775808.0 => {
                            Val::Int(f as i64)
                        }
                        _ => return StepSignal::Fallback("cast_int_edge".into()),
                    },
                    CastKind::Float => match v {
                        Val::Null => Val::Float(0.0),
                        Val::Bool(b) => Val::Float(if b { 1.0 } else { 0.0 }),
                        Val::Int(i) => Val::Float(i as f64),
                        Val::Float(f) => Val::Float(f),
                        _ => return StepSignal::Fallback("cast_float_edge".into()),
                    },
                    CastKind::String => {
                        let b = match self.val_to_bytes(&v, line) {
                            Ok(bytes) => bytes,
                            Err(sig) => return sig,
                        };
                        Val::Str(Rc::new(b))
                    }
                    _ => return StepSignal::Fallback("cast_complex".into()),
                };
                self.push_plain(out);
                StepSignal::Continue
            }
            Op::Binary(bop) => {
                let rhs = self.pop_val();
                let lhs = self.pop_val();
                match self.eval_binary(bop, lhs, rhs, line) {
                    Ok(v) => {
                        self.push_plain(v);
                        StepSignal::Continue
                    }
                    Err(sig) => sig,
                }
            }
            Op::PipeInvoke => {
                let callable = self.pop_val();
                let lhs_arg = self.pop_val();
                self.invoke_value_callable(callable, vec![lhs_arg], false, line)
            }
            Op::SilencePush => {
                self.silence_depth += 1;
                StepSignal::Continue
            }
            Op::SilencePop => {
                self.silence_depth = self.silence_depth.saturating_sub(1);
                StepSignal::Continue
            }
            Op::Jump(target) => {
                self.frames.last_mut().unwrap().pc = target;
                StepSignal::Continue
            }
            Op::JumpIfFalse(target) => {
                let v = self.pop_val();
                if !self.is_truthy(&v) {
                    self.frames.last_mut().unwrap().pc = target;
                }
                StepSignal::Continue
            }
            Op::JumpIfTrue(target) => {
                let v = self.pop_val();
                if self.is_truthy(&v) {
                    self.frames.last_mut().unwrap().pc = target;
                }
                StepSignal::Continue
            }
            Op::JumpIfNull(target) => {
                let v = self.pop_val();
                if matches!(v, Val::Null) {
                    self.frames.last_mut().unwrap().pc = target;
                }
                StepSignal::Continue
            }
            Op::JumpIfNotNull(target) => {
                let v = self.pop_val();
                if !matches!(v, Val::Null) {
                    self.frames.last_mut().unwrap().pc = target;
                }
                StepSignal::Continue
            }
            Op::DefineFunc(cid) => {
                let lower = self.program.chunks[cid].name.to_ascii_lowercase();
                self.functions.entry(lower).or_insert(cid);
                StepSignal::Continue
            }
            Op::CreateClosure {
                chunk_id,
                capture_names,
                is_static,
            } => {
                let mut captures = Vec::with_capacity(capture_names.len());
                for (cname, by_ref) in capture_names {
                    if by_ref {
                        return StepSignal::Fallback("closure_use_by_ref".into());
                    }
                    let cv = match self.get_var_slot(&cname) {
                        Some(v) => self.heap.deref(&v),
                        None => {
                            self.emit_warning(&format!("Undefined variable ${}", cname), line);
                            Val::Null
                        }
                    };
                    captures.push((cname, cv));
                }
                match self.heap.alloc_object(
                    &mut self.mem,
                    "Closure".into(),
                    Vec::new(),
                    NativePayload::Closure {
                        chunk_id,
                        captures,
                        bound_this: None,
                        scope_class: None,
                        is_static,
                    },
                ) {
                    Ok(oid) => {
                        self.push_plain(Val::Obj(oid));
                        StepSignal::Continue
                    }
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        }
                    }
                }
            }
            Op::CallFunc {
                name,
                argc,
                strict_types,
                ..
            } => {
                let mut args = Vec::with_capacity(argc);
                for _ in 0..argc {
                    args.push(self.pop_val());
                }
                args.reverse();
                let clean = name.trim_start_matches('\\');
                let lower = clean.to_ascii_lowercase();
                if let Some(&cid) = self.functions.get(&lower) {
                    self.enter_user_chunk(cid, args, Vec::new(), strict_types, line)
                } else {
                    self.invoke_builtin(&lower, args, line)
                }
            }
            Op::CallCallable { argc, strict_types } => {
                let mut args = Vec::with_capacity(argc);
                for _ in 0..argc {
                    args.push(self.pop_val());
                }
                args.reverse();
                let callable = self.pop_val();
                self.invoke_value_callable(callable, args, strict_types, line)
            }
            Op::Return { has_val } => {
                let ret_val = if has_val { self.pop_val() } else { Val::Null };
                let finished = self.frames.pop().unwrap();
                let chunk = &self.program.chunks[finished.chunk_id];
                if let Some(ref rt) = chunk.return_type {
                    if !has_val && *rt != TypeSpec::Void && *rt != TypeSpec::Mixed {
                        return StepSignal::Fallback("return_type_mismatch".into());
                    }
                    if has_val && *rt == TypeSpec::Void {
                        return StepSignal::Fallback("void_return_val_error".into());
                    }
                    if *rt != TypeSpec::Void && !self.matches_type(rt, &ret_val, chunk.strict_types) {
                        return StepSignal::Fallback("return_type_error".into());
                    }
                }
                if !finished.discard_return {
                    if let Some(caller) = self.frames.last_mut() {
                        caller.eval_stack.push(StackItem {
                            val: ret_val,
                            no_discard_fn: finished.caller_no_discard,
                        });
                    }
                }
                StepSignal::Continue
            }
            Op::Exit { has_arg } => {
                if !has_arg {
                    return StepSignal::Exit(0);
                }
                let arg = self.pop_val();
                match arg {
                    Val::Int(code) => StepSignal::Exit((code & 0xFF) as i32),
                    _ => {
                        let bytes = match self.val_to_bytes(&arg, line) {
                            Ok(b) => b,
                            Err(sig) => return sig,
                        };
                        if let Err(me) = self.write_output(&bytes) {
                            let (file, _) = self.current_file_line();
                            return StepSignal::Fatal {
                                msg: me.format_fatal(&file, line),
                            };
                        }
                        StepSignal::Exit(0)
                    }
                }
            }
            _ => StepSignal::Fallback("unimplemented_vm_op".into()),
        }
    }

    fn invoke_value_callable(
        &mut self,
        callable: Val,
        args: Vec<Val>,
        strict_types: bool,
        line: u32,
    ) -> StepSignal {
        match callable {
            Val::Str(s) => {
                let Ok(name_str) = std::str::from_utf8(&s) else {
                    return StepSignal::Fallback("non_utf8_callable_str".into());
                };
                let clean = name_str.trim_start_matches('\\').to_ascii_lowercase();
                if let Some(&cid) = self.functions.get(&clean) {
                    if self.program.chunks[cid].params.first().map(|p| p.by_ref).unwrap_or(false) {
                        return StepSignal::Fallback("pipe_or_val_call_by_ref".into());
                    }
                    self.enter_user_chunk(cid, args, Vec::new(), strict_types, line)
                } else {
                    self.invoke_builtin(&clean, args, line)
                }
            }
            Val::Obj(oid) => {
                let payload = self.heap.objects[oid as usize].payload.clone();
                if let NativePayload::Closure {
                    chunk_id, captures, ..
                } = payload
                {
                    if self.program.chunks[chunk_id]
                        .params
                        .first()
                        .map(|p| p.by_ref)
                        .unwrap_or(false)
                    {
                        return StepSignal::Fallback("closure_by_ref_param".into());
                    }
                    self.enter_user_chunk(chunk_id, args, captures, strict_types, line)
                } else {
                    StepSignal::Fallback("invokable_object".into())
                }
            }
            _ => StepSignal::Fallback("array_or_invalid_callable".into()),
        }
    }

    fn enter_user_chunk(
        &mut self,
        chunk_id: usize,
        args: Vec<Val>,
        captures: Vec<(String, Val)>,
        caller_strict: bool,
        caller_line: u32,
    ) -> StepSignal {
        if self.frames.len() >= self.max_call_depth {
            return StepSignal::Fallback("stack_overflow_throwable".into());
        }
        let params = self.program.chunks[chunk_id].params.clone();
        if params.iter().any(|p| p.by_ref) {
            return StepSignal::Fallback("user_func_by_ref".into());
        }
        let no_discard_tag = self.program.chunks[chunk_id]
            .no_discard
            .as_ref()
            .map(|_| self.program.chunks[chunk_id].name.clone());

        let mut locals = HashMap::new();
        for (ck, cv) in captures {
            locals.insert(ck, cv);
        }

        for (idx, p) in params.iter().enumerate() {
            if p.variadic {
                let mut var_arr = HeapArray::new();
                for extra in args.iter().skip(idx) {
                    if let Some(ref ts) = p.type_spec {
                        if !self.matches_type(ts, extra, caller_strict) {
                            return StepSignal::Fallback("param_type_error".into());
                        }
                    }
                    let _ = var_arr.append(extra.clone());
                }
                match self.heap.alloc_array(&mut self.mem, var_arr) {
                    Ok(aid) => {
                        locals.insert(p.name.clone(), Val::Array(aid));
                    }
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, caller_line),
                        };
                    }
                }
                break;
            }
            let val = if idx < args.len() {
                args[idx].clone()
            } else if let Some(ref dops) = p.default_ops {
                match self.eval_const_ops(dops) {
                    Some(dv) => dv,
                    None => return StepSignal::Fallback("complex_default_param".into()),
                }
            } else {
                return StepSignal::Fallback("too_few_args_error".into());
            };
            if let Some(ref ts) = p.type_spec {
                if !self.matches_type(ts, &val, caller_strict) {
                    return StepSignal::Fallback("param_type_error".into());
                }
            }
            locals.insert(p.name.clone(), val);
        }

        self.frames.push(CallFrame {
            chunk_id,
            pc: 0,
            locals,
            global_links: std::collections::HashSet::new(),
            eval_stack: Vec::with_capacity(16),
            caller_line,
            caller_no_discard: no_discard_tag,
            discard_return: false,
        });
        StepSignal::Continue
    }

    fn eval_const_ops(&mut self, ops: &[Instr]) -> Option<Val> {
        if ops.len() == 1 {
            match &ops[0].op {
                Op::PushNull => Some(Val::Null),
                Op::PushBool(b) => Some(Val::Bool(*b)),
                Op::PushInt(i) => Some(Val::Int(*i)),
                Op::PushFloat(f) => Some(Val::Float(*f)),
                Op::PushBytes(b) => Some(Val::Str(Rc::new(b.clone()))),
                _ => None,
            }
        } else if ops.len() == 2 {
            if let (Op::PushInt(i), Op::Unary(UnOp::Neg)) = (&ops[0].op, &ops[1].op) {
                return Some(Val::Int(i.wrapping_neg()));
            }
            None
        } else {
            None
        }
    }

    fn matches_type(&self, spec: &TypeSpec, val: &Val, strict: bool) -> bool {
        match spec {
            TypeSpec::Mixed => true,
            TypeSpec::Void | TypeSpec::Never => false,
            TypeSpec::Nullable(inner) => matches!(val, Val::Null) || self.matches_type(inner, val, strict),
            TypeSpec::Union(parts) => parts.iter().any(|p| self.matches_type(p, val, strict)),
            TypeSpec::Intersection(parts) => parts.iter().all(|p| self.matches_type(p, val, strict)),
            TypeSpec::Atomic(name) => {
                let n = name.to_ascii_lowercase();
                match n.as_str() {
                    "null" => matches!(val, Val::Null),
                    "bool" => if strict { matches!(val, Val::Bool(_)) } else { !matches!(val, Val::Array(_) | Val::Obj(_)) },
                    "true" => matches!(val, Val::Bool(true)),
                    "false" => matches!(val, Val::Bool(false)),
                    "int" => if strict { matches!(val, Val::Int(_)) } else { matches!(val, Val::Int(_) | Val::Bool(_)) },
                    "float" => matches!(val, Val::Float(_) | Val::Int(_)),
                    "string" => if strict { matches!(val, Val::Str(_)) } else { matches!(val, Val::Str(_) | Val::Int(_) | Val::Float(_) | Val::Bool(_)) },
                    "array" => matches!(val, Val::Array(_)),
                    "object" => matches!(val, Val::Obj(_)),
                    "callable" => match val {
                        Val::Obj(oid) => matches!(self.heap.objects[*oid as usize].payload, NativePayload::Closure { .. }),
                        Val::Str(s) => std::str::from_utf8(s).ok().map(|fnm| self.functions.contains_key(&fnm.to_ascii_lowercase())).unwrap_or(false),
                        _ => false,
                    },
                    _ => false,
                }
            }
        }
    }

    fn invoke_builtin(&mut self, lower: &str, args: Vec<Val>, line: u32) -> StepSignal {
        match lower {
            "ini_set" => {
                if args.len() != 2 {
                    return StepSignal::Fallback("ini_set_arity".into());
                }
                let Ok(k_bytes) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("ini_set_key".into());
                };
                let Ok(v_bytes) = self.val_to_bytes(&args[1], line) else {
                    return StepSignal::Fallback("ini_set_val".into());
                };
                let key = String::from_utf8_lossy(&k_bytes).into_owned();
                let new_val = String::from_utf8_lossy(&v_bytes).into_owned();
                let prev = self.ini.get(&key).cloned();
                if key == "memory_limit" {
                    if let Err(me) = self.mem.set_limit_from_str(&new_val) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                } else if key == "max_execution_time" {
                    if let Ok(sec) = new_val.trim().parse::<i64>() {
                        self.timer.set_time_limit(sec);
                    }
                } else if key == "error_reporting" {
                    if let Ok(er) = new_val.trim().parse::<i64>() {
                        self.error_reporting = er;
                    }
                } else if key == "zend.assertions" {
                    return StepSignal::Fallback("ini_zend_assertions".into());
                }
                self.ini.insert(key, new_val);
                match prev {
                    Some(old) => self.push_plain(Val::from_str_slice(old.as_bytes())),
                    None => self.push_plain(Val::Bool(false)),
                }
                StepSignal::Continue
            }
            "ini_get" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("ini_get_arity".into());
                }
                let Ok(kb) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("ini_get_key".into());
                };
                let key = String::from_utf8_lossy(&kb);
                if let Some(v) = self.ini.get(key.as_ref()) {
                    self.push_plain(Val::from_str_slice(v.as_bytes()));
                } else {
                    self.push_plain(Val::Bool(false));
                }
                StepSignal::Continue
            }
            "set_time_limit" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("set_time_limit_arity".into());
                }
                let Val::Int(sec) = args[0] else {
                    return StepSignal::Fallback("set_time_limit_type".into());
                };
                self.timer.set_time_limit(sec);
                self.ini.insert("max_execution_time".into(), sec.to_string());
                self.push_plain(Val::Bool(true));
                StepSignal::Continue
            }
            "memory_get_usage" => {
                let real = args.first().map(|v| self.is_truthy(v)).unwrap_or(false);
                self.push_plain(Val::Int(self.mem.usage(real) as i64));
                StepSignal::Continue
            }
            "memory_get_peak_usage" => {
                let real = args.first().map(|v| self.is_truthy(v)).unwrap_or(false);
                self.push_plain(Val::Int(self.mem.peak_usage(real) as i64));
                StepSignal::Continue
            }
            "gc_collect_cycles" => {
                let mut roots: Vec<Val> = self.globals.values().cloned().collect();
                for f in &self.frames {
                    roots.extend(f.locals.values().cloned());
                    roots.extend(f.eval_stack.iter().map(|i| i.val.clone()));
                }
                let before = self.heap.gc_collected;
                let _ = self.heap.collect_unreachable(&mut self.mem, &roots, |_| false);
                let delta = self.heap.gc_collected.saturating_sub(before);
                self.push_plain(Val::Int(delta as i64));
                StepSignal::Continue
            }
            "ob_start" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("ob_start_callback".into());
                }
                self.ob_stack.push(Vec::new());
                self.push_plain(Val::Bool(true));
                StepSignal::Continue
            }
            "ob_end_clean" => {
                if let Some(buf) = self.ob_stack.pop() {
                    self.mem.free(buf.len());
                    self.push_plain(Val::Bool(true));
                } else {
                    return StepSignal::Fallback("ob_empty_notice".into());
                }
                StepSignal::Continue
            }
            "ob_get_clean" => {
                if let Some(buf) = self.ob_stack.pop() {
                    self.push_plain(Val::Str(Rc::new(buf)));
                } else {
                    self.push_plain(Val::Bool(false));
                }
                StepSignal::Continue
            }
            "ob_get_contents" => {
                if let Some(buf) = self.ob_stack.last() {
                    self.push_plain(Val::Str(Rc::new(buf.clone())));
                } else {
                    self.push_plain(Val::Bool(false));
                }
                StepSignal::Continue
            }
            "ob_get_length" => {
                if let Some(buf) = self.ob_stack.last() {
                    self.push_plain(Val::Int(buf.len() as i64));
                } else {
                    self.push_plain(Val::Bool(false));
                }
                StepSignal::Continue
            }
            "ob_get_level" => {
                self.push_plain(Val::Int(self.ob_stack.len() as i64));
                StepSignal::Continue
            }
            "strlen" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("strlen_arity".into());
                }
                let Ok(b) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("strlen_type".into());
                };
                self.push_plain(Val::Int(b.len() as i64));
                StepSignal::Continue
            }
            "strtoupper" | "strtolower" | "trim" | "ltrim" | "rtrim" | "strrev" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("str_unary_arity".into());
                }
                let Ok(b) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("str_unary_type".into());
                };
                let out: Vec<u8> = match lower {
                    "strtoupper" => b.iter().map(|c| c.to_ascii_uppercase()).collect(),
                    "strtolower" => b.iter().map(|c| c.to_ascii_lowercase()).collect(),
                    "trim" => trim_ascii(&b, true, true).to_vec(),
                    "ltrim" => trim_ascii(&b, true, false).to_vec(),
                    "rtrim" => trim_ascii(&b, false, true).to_vec(),
                    _ => b.into_iter().rev().collect(),
                };
                match self.heap.alloc_str(&mut self.mem, out) {
                    Ok(v) => {
                        self.push_plain(v);
                        StepSignal::Continue
                    }
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        }
                    }
                }
            }
            "str_repeat" => {
                if args.len() != 2 {
                    return StepSignal::Fallback("str_repeat_arity".into());
                }
                let Ok(pat) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("str_repeat_pat".into());
                };
                let Val::Int(times) = args[1] else {
                    return StepSignal::Fallback("str_repeat_times".into());
                };
                if times < 0 {
                    return StepSignal::Fallback("str_repeat_neg".into());
                }
                let total_len = match pat.len().checked_mul(times as usize) {
                    Some(l) => l,
                    None => {
                        return StepSignal::Fatal {
                            msg: format!(
                                "\nFatal error: Allowed memory size of {} bytes exhausted in - on line {}\n",
                                self.mem.limit_bytes().unwrap_or(usize::MAX),
                                line
                            ),
                        };
                    }
                };
                if let Err(me) = self.mem.try_alloc(total_len.saturating_add(24)) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                let repeated = pat.repeat(times as usize);
                self.push_plain(Val::Str(Rc::new(repeated)));
                StepSignal::Continue
            }
            "count" | "sizeof" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("count_mode".into());
                }
                let Val::Array(aid) = args[0] else {
                    return StepSignal::Fallback("count_non_array".into());
                };
                self.push_plain(Val::Int(self.heap.arrays[aid as usize].entries.len() as i64));
                StepSignal::Continue
            }
            "array_first" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("array_first_arity".into());
                }
                let Val::Array(aid) = args[0] else {
                    return StepSignal::Fallback("array_first_type".into());
                };
                let v = self.heap.arrays[aid as usize]
                    .entries
                    .first()
                    .map(|(_, v)| self.heap.deref(v))
                    .unwrap_or(Val::Null);
                self.push_plain(v);
                StepSignal::Continue
            }
            "array_last" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("array_last_arity".into());
                }
                let Val::Array(aid) = args[0] else {
                    return StepSignal::Fallback("array_last_type".into());
                };
                let v = self.heap.arrays[aid as usize]
                    .entries
                    .last()
                    .map(|(_, v)| self.heap.deref(v))
                    .unwrap_or(Val::Null);
                self.push_plain(v);
                StepSignal::Continue
            }
            "array_sum" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("array_sum_arity".into());
                }
                let Val::Array(aid) = args[0] else {
                    return StepSignal::Fallback("array_sum_type".into());
                };
                let mut is_flt = false;
                let mut isum: i64 = 0;
                let mut fsum: f64 = 0.0;
                let entries = self.heap.arrays[aid as usize].entries.clone();
                for (_, raw_v) in entries {
                    let v = self.heap.deref(&raw_v);
                    match v {
                        Val::Int(i) => {
                            if is_flt {
                                fsum += i as f64;
                            } else if let Some(nx) = isum.checked_add(i) {
                                isum = nx;
                            } else {
                                is_flt = true;
                                fsum = (isum as f64) + (i as f64);
                            }
                        }
                        Val::Float(f) => {
                            if !is_flt {
                                is_flt = true;
                                fsum = isum as f64;
                            }
                            fsum += f;
                        }
                        _ => return StepSignal::Fallback("array_sum_elem".into()),
                    }
                }
                self.push_plain(if is_flt { Val::Float(fsum) } else { Val::Int(isum) });
                StepSignal::Continue
            }
            "var_dump" => {
                if args.is_empty() {
                    return StepSignal::Fallback("var_dump_empty".into());
                }
                let mut buf = Vec::new();
                for a in &args {
                    if !self.dump_val(a, 0, &mut buf) {
                        return StepSignal::Fallback("var_dump_complex".into());
                    }
                }
                match self.write_output(&buf) {
                    Ok(()) => {
                        self.push_plain(Val::Null);
                        StepSignal::Continue
                    }
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        }
                    }
                }
            }
            "php_sapi_name" => {
                self.push_plain(Val::from_str_slice(b"cli"));
                StepSignal::Continue
            }
            "getenv" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("getenv_arity".into());
                }
                let Ok(kb) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("getenv_key".into());
                };
                let key = String::from_utf8_lossy(&kb);
                match std::env::var(key.as_ref()) {
                    Ok(val) => self.push_plain(Val::from_str_slice(val.as_bytes())),
                    Err(_) => self.push_plain(Val::Bool(false)),
                }
                StepSignal::Continue
            }
            "version_compare" => {
                if args.len() < 2 || args.len() > 3 {
                    return StepSignal::Fallback("version_compare_arity".into());
                }
                let Ok(v1b) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("vc_v1".into());
                };
                let Ok(v2b) = self.val_to_bytes(&args[1], line) else {
                    return StepSignal::Fallback("vc_v2".into());
                };
                let v1 = String::from_utf8_lossy(&v1b);
                let v2 = String::from_utf8_lossy(&v2b);
                let ord = compare_php_versions(&v1, &v2);
                if args.len() == 2 {
                    self.push_plain(Val::Int(ord as i64));
                } else {
                    let Ok(opb) = self.val_to_bytes(&args[2], line) else {
                        return StepSignal::Fallback("vc_op".into());
                    };
                    let op = String::from_utf8_lossy(&opb);
                    let ok = match op.as_ref() {
                        "<" | "lt" => ord < 0,
                        "<=" | "le" => ord <= 0,
                        ">" | "gt" => ord > 0,
                        ">=" | "ge" => ord >= 0,
                        "==" | "=" | "eq" => ord == 0,
                        "!=" | "<>" | "ne" => ord != 0,
                        _ => return StepSignal::Fallback("vc_unknown_op".into()),
                    };
                    self.push_plain(Val::Bool(ok));
                }
                StepSignal::Continue
            }
            "extension_loaded" => {
                if args.len() != 1 {
                    return StepSignal::Fallback("ext_loaded_arity".into());
                }
                let Ok(eb) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("ext_loaded_arg".into());
                };
                let ename = String::from_utf8_lossy(&eb).to_ascii_lowercase();
                let loaded = matches!(
                    ename.as_str(),
                    "core" | "date" | "pcre" | "reflection" | "spl" | "standard" | "json" | "hash" | "random" | "ctype" | "tokenizer" | "uri"
                );
                self.push_plain(Val::Bool(loaded));
                StepSignal::Continue
            }
            _ => StepSignal::Fallback(format!("builtin_{}", lower)),
        }
    }

    fn dump_val(&self, v: &Val, indent: usize, out: &mut Vec<u8>) -> bool {
        let pad = "  ".repeat(indent);
        out.extend_from_slice(pad.as_bytes());
        match v {
            Val::Null => out.extend_from_slice(b"NULL\n"),
            Val::Bool(true) => out.extend_from_slice(b"bool(true)\n"),
            Val::Bool(false) => out.extend_from_slice(b"bool(false)\n"),
            Val::Int(i) => out.extend_from_slice(format!("int({})\n", i).as_bytes()),
            Val::Float(f) => out.extend_from_slice(format!("float({})\n", format_php_float(*f)).as_bytes()),
            Val::Str(s) => {
                out.extend_from_slice(format!("string({}) \"", s.len()).as_bytes());
                out.extend_from_slice(s);
                out.extend_from_slice(b"\"\n");
            }
            Val::Array(aid) => {
                let arr = &self.heap.arrays[*aid as usize];
                out.extend_from_slice(format!("array({}) {{\n", arr.entries.len()).as_bytes());
                for (k, ev) in &arr.entries {
                    out.extend_from_slice(format!("{}  [", pad).as_bytes());
                    match k {
                        ArrKey::Int(i) => out.extend_from_slice(i.to_string().as_bytes()),
                        ArrKey::Str(s) => {
                            out.push(b'"');
                            out.extend_from_slice(s);
                            out.push(b'"');
                        }
                    }
                    out.extend_from_slice(b"]=>\n");
                    let dv = self.heap.deref(ev);
                    if !self.dump_val(&dv, indent + 1, out) {
                        return false;
                    }
                }
                out.extend_from_slice(format!("{}}}\n", pad).as_bytes());
            }
            _ => return false,
        }
        true
    }

    fn is_truthy(&self, v: &Val) -> bool {
        match v {
            Val::Null => false,
            Val::Bool(b) => *b,
            Val::Int(i) => *i != 0,
            Val::Float(f) => *f != 0.0 && !f.is_nan(),
            Val::Str(s) => !s.is_empty() && s.as_slice() != b"0",
            Val::Array(aid) => !self.heap.arrays[*aid as usize].entries.is_empty(),
            Val::Obj(_) | Val::Res(_) => true,
            Val::Ref(rid) => self.is_truthy(&self.heap.refs[*rid as usize].value),
        }
    }

    fn val_to_bytes(&self, v: &Val, _line: u32) -> Result<Vec<u8>, StepSignal> {
        match v {
            Val::Null => Ok(Vec::new()),
            Val::Bool(b) => Ok(if *b { b"1".to_vec() } else { Vec::new() }),
            Val::Int(i) => Ok(i.to_string().into_bytes()),
            Val::Float(f) => Ok(format_php_float(*f).into_bytes()),
            Val::Str(s) => Ok((**s).clone()),
            _ => Err(StepSignal::Fallback("non_scalar_to_string".into())),
        }
    }

    fn val_to_array_key(&self, k: &Val) -> Option<ArrKey> {
        match k {
            Val::Int(i) => Some(ArrKey::Int(*i)),
            Val::Bool(b) => Some(ArrKey::Int(if *b { 1 } else { 0 })),
            Val::Str(s) => Some(ArrKey::from_bytes(s)),
            _ => None,
        }
    }

    fn eval_binary(&mut self, op: BinOp, lhs: Val, rhs: Val, line: u32) -> Result<Val, StepSignal> {
        match op {
            BinOp::Concat => {
                let mut lb = self.val_to_bytes(&lhs, line)?;
                let rb = self.val_to_bytes(&rhs, line)?;
                if let Err(me) = self.mem.try_alloc(lb.len().saturating_add(rb.len()).saturating_add(24)) {
                    let (file, _) = self.current_file_line();
                    return Err(StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    });
                }
                lb.extend_from_slice(&rb);
                Ok(Val::Str(Rc::new(lb)))
            }
            BinOp::Identical => Ok(Val::Bool(self.is_identical(&lhs, &rhs))),
            BinOp::NotIdentical => Ok(Val::Bool(!self.is_identical(&lhs, &rhs))),
            BinOp::BoolXor => Ok(Val::Bool(self.is_truthy(&lhs) ^ self.is_truthy(&rhs))),
            BinOp::Add | BinOp::Sub | BinOp::Mul | BinOp::Div | BinOp::Mod | BinOp::Pow => {
                match (&lhs, &rhs) {
                    (Val::Int(a), Val::Int(b)) => match op {
                        BinOp::Add => Ok(a
                            .checked_add(*b)
                            .map(Val::Int)
                            .unwrap_or(Val::Float((*a as f64) + (*b as f64)))),
                        BinOp::Sub => Ok(a
                            .checked_sub(*b)
                            .map(Val::Int)
                            .unwrap_or(Val::Float((*a as f64) - (*b as f64)))),
                        BinOp::Mul => Ok(a
                            .checked_mul(*b)
                            .map(Val::Int)
                            .unwrap_or(Val::Float((*a as f64) * (*b as f64)))),
                        BinOp::Div => {
                            if *b == 0 {
                                return Err(StepSignal::Fallback("div_by_zero".into()));
                            }
                            if *a != i64::MIN && *b == -1 {
                                Ok(Val::Int(-*a))
                            } else if *a == i64::MIN && *b == -1 {
                                Ok(Val::Float(-(i64::MIN as f64)))
                            } else if *a % *b == 0 {
                                Ok(Val::Int(*a / *b))
                            } else {
                                Ok(Val::Float((*a as f64) / (*b as f64)))
                            }
                        }
                        BinOp::Mod => {
                            if *b == 0 {
                                return Err(StepSignal::Fallback("mod_by_zero".into()));
                            }
                            if *a == i64::MIN && *b == -1 {
                                Ok(Val::Int(0))
                            } else {
                                Ok(Val::Int(*a % *b))
                            }
                        }
                        BinOp::Pow => {
                            if *b >= 0 && *b <= 62 {
                                if let Some(iv) = (*a as i128).checked_pow(*b as u32) {
                                    if iv >= i64::MIN as i128 && iv <= i64::MAX as i128 {
                                        return Ok(Val::Int(iv as i64));
                                    }
                                }
                            }
                            Ok(Val::Float((*a as f64).powf(*b as f64)))
                        }
                        _ => unreachable!(),
                    },
                    (Val::Int(_) | Val::Float(_), Val::Int(_) | Val::Float(_)) => {
                        if op == BinOp::Mod {
                            return Err(StepSignal::Fallback("float_mod_diag".into()));
                        }
                        let af = match lhs { Val::Int(i) => i as f64, Val::Float(f) => f, _ => 0.0 };
                        let bf = match rhs { Val::Int(i) => i as f64, Val::Float(f) => f, _ => 0.0 };
                        match op {
                            BinOp::Add => Ok(Val::Float(af + bf)),
                            BinOp::Sub => Ok(Val::Float(af - bf)),
                            BinOp::Mul => Ok(Val::Float(af * bf)),
                            BinOp::Div => {
                                if bf == 0.0 {
                                    return Err(StepSignal::Fallback("div_by_zero".into()));
                                }
                                Ok(Val::Float(af / bf))
                            }
                            BinOp::Pow => Ok(Val::Float(af.powf(bf))),
                            _ => unreachable!(),
                        }
                    }
                    _ => Err(StepSignal::Fallback("non_numeric_arith".into())),
                }
            }
            BinOp::BitAnd | BinOp::BitOr | BinOp::BitXor | BinOp::Shl | BinOp::Shr => match (lhs, rhs) {
                (Val::Int(a), Val::Int(b)) => match op {
                    BinOp::BitAnd => Ok(Val::Int(a & b)),
                    BinOp::BitOr => Ok(Val::Int(a | b)),
                    BinOp::BitXor => Ok(Val::Int(a ^ b)),
                    BinOp::Shl => {
                        if b < 0 {
                            return Err(StepSignal::Fallback("neg_shift".into()));
                        }
                        Ok(Val::Int(if b >= 64 { 0 } else { a.wrapping_shl(b as u32) }))
                    }
                    BinOp::Shr => {
                        if b < 0 {
                            return Err(StepSignal::Fallback("neg_shift".into()));
                        }
                        Ok(Val::Int(if b >= 64 { if a < 0 { -1 } else { 0 } } else { a >> (b as u32) }))
                    }
                    _ => unreachable!(),
                },
                _ => Err(StepSignal::Fallback("bitwise_non_int".into())),
            },
            BinOp::Eq | BinOp::Neq | BinOp::Lt | BinOp::Le | BinOp::Gt | BinOp::Ge | BinOp::Spaceship => {
                match (&lhs, &rhs) {
                    (Val::Int(a), Val::Int(b)) => Ok(match op {
                        BinOp::Eq => Val::Bool(a == b),
                        BinOp::Neq => Val::Bool(a != b),
                        BinOp::Lt => Val::Bool(a < b),
                        BinOp::Le => Val::Bool(a <= b),
                        BinOp::Gt => Val::Bool(a > b),
                        BinOp::Ge => Val::Bool(a >= b),
                        BinOp::Spaceship => Val::Int(if a < b { -1 } else if a > b { 1 } else { 0 }),
                        _ => unreachable!(),
                    }),
                    (Val::Int(_) | Val::Float(_), Val::Int(_) | Val::Float(_)) => {
                        let af = match lhs { Val::Int(i) => i as f64, Val::Float(f) => f, _ => 0.0 };
                        let bf = match rhs { Val::Int(i) => i as f64, Val::Float(f) => f, _ => 0.0 };
                        if af.is_nan() || bf.is_nan() {
                            return Ok(match op {
                                BinOp::Neq => Val::Bool(true),
                                BinOp::Spaceship => Val::Int(1),
                                _ => Val::Bool(false),
                            });
                        }
                        Ok(match op {
                            BinOp::Eq => Val::Bool(af == bf),
                            BinOp::Neq => Val::Bool(af != bf),
                            BinOp::Lt => Val::Bool(af < bf),
                            BinOp::Le => Val::Bool(af <= bf),
                            BinOp::Gt => Val::Bool(af > bf),
                            BinOp::Ge => Val::Bool(af >= bf),
                            BinOp::Spaceship => Val::Int(if af < bf { -1 } else if af > bf { 1 } else { 0 }),
                            _ => unreachable!(),
                        })
                    }
                    (Val::Str(a), Val::Str(b)) if op == BinOp::Identical || op == BinOp::NotIdentical => {
                        Ok(Val::Bool(if op == BinOp::Identical { a == b } else { a != b }))
                    }
                    _ => Err(StepSignal::Fallback("loose_cmp_mixed".into())),
                }
            }
        }
    }

    fn is_identical(&self, a: &Val, b: &Val) -> bool {
        match (a, b) {
            (Val::Null, Val::Null) => true,
            (Val::Bool(x), Val::Bool(y)) => x == y,
            (Val::Int(x), Val::Int(y)) => x == y,
            (Val::Float(x), Val::Float(y)) => x == y,
            (Val::Str(x), Val::Str(y)) => x == y,
            (Val::Obj(x), Val::Obj(y)) => x == y,
            (Val::Array(x), Val::Array(y)) => {
                let ax = &self.heap.arrays[*x as usize].entries;
                let ay = &self.heap.arrays[*y as usize].entries;
                if ax.len() != ay.len() {
                    return false;
                }
                for ((kx, vx), (ky, vy)) in ax.iter().zip(ay.iter()) {
                    if kx != ky || !self.is_identical(&self.heap.deref(vx), &self.heap.deref(vy)) {
                        return false;
                    }
                }
                true
            }
            _ => false,
        }
    }
}

fn trim_ascii(bytes: &[u8], left: bool, right: bool) -> &[u8] {
    let is_ws = |b: u8| matches!(b, b' ' | b'\t' | b'\n' | b'\r' | 0x00 | 0x0B);
    let mut start = 0usize;
    let mut end = bytes.len();
    if left {
        while start < end && is_ws(bytes[start]) {
                            start += 1;
        }
    }
    if right {
        while end > start && is_ws(bytes[end - 1]) {
            end -= 1;
        }
    }
    &bytes[start..end]
}

pub fn format_php_float(f: f64) -> String {
    if f.is_nan() {
        return "NAN".into();
    }
    if f.is_infinite() {
        return if f.is_sign_negative() { "-INF".into() } else { "INF".into() };
    }
    if f == 0.0 {
        return if f.is_sign_negative() { "-0".into() } else { "0".into() };
    }
    let abs = f.abs();
    if abs >= 1e14 || (abs > 0.0 && abs < 1e-4) {
        let s = format!("{:.13E}", f);
        if let Some((mant, exp)) = s.split_once('E') {
            let trimmed = mant.trim_end_matches('0').trim_end_matches('.');
            let exp_num: i32 = exp.parse().unwrap_or(0);
            let sign = if exp_num >= 0 { "+" } else { "-" };
            return format!("{}E{}{}", trimmed, sign, exp_num.abs());
        }
    }
    // Use precision=14 matching PHP default
    let formatted = format!("{:.14}", f);
    let trimmed = formatted.trim_end_matches('0').trim_end_matches('.');
    trimmed.to_string()
}

fn compare_php_versions(v1: &str, v2: &str) -> i32 {
    let split_parts = |s: &str| -> Vec<i64> {
        s.split(|c: char| !c.is_ascii_digit())
            .filter(|p| !p.is_empty())
            .filter_map(|p| p.parse::<i64>().ok())
            .collect()
    };
    let p1 = split_parts(v1);
    let p2 = split_parts(v2);
    let len = p1.len().max(p2.len());
    for idx in 0..len {
        let a = p1.get(idx).copied().unwrap_or(0);
        let b = p2.get(idx).copied().unwrap_or(0);
        if a < b {
            return -1;
        }
        if a > b {
            return 1;
        }
    }
    0
}
