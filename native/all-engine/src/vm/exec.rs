//! Stack-based bytecode VM executor with heap-allocated `CallFrame` stack,
//! zero artificial `MaxSteps`, live `MemoryTracker` (`memory_limit`),
//! `TimeLimitTracker` (`max_execution_time` / `set_time_limit`), output buffering,
//! closures, `goto`, and PHP 8.5 `|>`, `#[\NoDiscard]`, `(void)` support.

use std::collections::{HashMap, HashSet, VecDeque};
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
    skip_gc_root: bool,
}

impl StackItem {
    #[inline]
    fn plain(val: Val) -> Self {
        Self {
            val,
            no_discard_fn: None,
            skip_gc_root: false,
        }
    }

    #[inline]
    fn assign_result(val: Val) -> Self {
        Self {
            val,
            no_discard_fn: None,
            skip_gc_root: true,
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
    destruct_target: Option<ObjId>,
    generator_target: Option<ObjId>,
    foreach_stack: Vec<(Vec<(ArrKey, Val)>, usize)>,
    finally_stack: Vec<usize>,
    pending_return: Option<Val>,
}

enum StepSignal {
    Continue,
    Exit(i32),
    Fatal { msg: String },
    Fallback(String),
    Yielded { val: Val, key: Option<Val> },
}

pub struct BytecodeVm {
    pub program: CompiledProgram,
    pub heap: PhpHeap,
    pub mem: MemoryTracker,
    pub timer: TimeLimitTracker,
    pub ini: HashMap<String, String>,
    pub globals: HashMap<String, Val>,
    pub constants: HashMap<String, Val>,
    pub static_props: HashMap<(String, String), Val>,
    pub functions: HashMap<String, usize>, // lower_name -> chunk_id
    pub classes: HashMap<String, ClassDef>, // lower_name -> ClassDef
    frames: Vec<CallFrame>,
    stdout: Vec<u8>,
    stderr: Vec<u8>,
    combined: Vec<u8>,
    ob_stack: Vec<Vec<u8>>,
    silence_depth: u32,
    error_reporting: i64,
    max_call_depth: usize,
    auto_gc_threshold: usize,
    pending_destructors: VecDeque<ObjId>,
    in_gc_destructors: Vec<ObjId>,
    gc_possible_roots: Vec<GcRoot>,
    gc_possible_root_set: HashSet<GcRoot>,
    gc_threshold: usize,
    gc_buffer_size: usize,
    gc_running: bool,
    gc_protected: bool,
    gc_full: bool,
    app_start: std::time::Instant,
    gc_collector_time: f64,
    gc_destructor_time: f64,
    gc_free_time: f64,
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
        ini_map.insert("zend.enable_gc".into(), "1".into());
        for (k, v) in ini {
            ini_map.insert(k.clone(), v.clone());
        }

        let mem = MemoryTracker::new(ini_map.get("memory_limit").map(|s| s.as_str()));
        let timer = TimeLimitTracker::new(ini_map.get("max_execution_time").map(|s| s.as_str()));
        let err_rep = ini_map
            .get("error_reporting")
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(-1);
        let gc_enabled_init = ini_map
            .get("zend.enable_gc")
            .map(|v| !matches!(v.trim().to_ascii_lowercase().as_str(), "0" | "off" | "false" | "no" | ""))
            .unwrap_or(true);

        let mut heap = PhpHeap::new();
        heap.gc_enabled = gc_enabled_init;

        let mut vm = Self {
            program,
            heap,
            mem,
            timer,
            ini: ini_map,
            globals: HashMap::new(),
            constants: HashMap::new(),
            static_props: HashMap::new(),
            functions: HashMap::new(),
            classes: HashMap::new(),
            frames: Vec::with_capacity(64),
            stdout: Vec::new(),
            stderr: Vec::new(),
            combined: Vec::new(),
            ob_stack: Vec::new(),
            silence_depth: 0,
            error_reporting: err_rep,
            max_call_depth: 8192,
            auto_gc_threshold: 10000,
            pending_destructors: VecDeque::new(),
            in_gc_destructors: Vec::new(),
            gc_possible_roots: Vec::new(),
            gc_possible_root_set: HashSet::new(),
            gc_threshold: 10001,
            gc_buffer_size: 16384,
            gc_running: false,
            gc_protected: false,
            gc_full: false,
            app_start: std::time::Instant::now(),
            gc_collector_time: 0.0,
            gc_destructor_time: 0.0,
            gc_free_time: 0.0,
        };

        // Hoist top-level function and class definitions in chunk 0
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
            } else if let Op::DefineClass(ref def) = ins.op {
                let lower = def.name.to_ascii_lowercase();
                if matches!(lower.as_str(), "reflectionclass" | "reflectionproperty" | "stdclass" | "closure" | "exception" | "error") {
                    return Err(ExecOutcome::Fallback("redeclare_builtin_class".into()));
                }
                vm.classes.entry(lower).or_insert_with(|| def.clone());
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
            destruct_target: None,
            generator_target: None,
            foreach_stack: Vec::new(),
            finally_stack: Vec::new(),
            pending_return: None,
        });

        loop {
            if self.frames.is_empty() {
                // Schedule any remaining live object destructors at request shutdown (LIFO order)
                if self.pending_destructors.is_empty() && self.in_gc_destructors.is_empty() {
                    let mut remaining = Vec::new();
                    for idx in (0..self.heap.objects.len()).rev() {
                        if self.heap.objects[idx].alive && !self.heap.objects[idx].destructor_called {
                            let cls_lower = self.heap.objects[idx].class_name.to_ascii_lowercase();
                            if self
                                .classes
                                .get(&cls_lower)
                                .map(|c| c.methods.iter().any(|m| m.name.eq_ignore_ascii_case("__destruct")))
                                .unwrap_or(false)
                            {
                                self.heap.objects[idx].destructor_called = true;
                                remaining.push(idx as ObjId);
                            }
                        }
                    }
                    self.pending_destructors.extend(remaining);
                }
                if !self.kick_next_destructor() {
                    break;
                }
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
                StepSignal::Yielded { .. } => {
                    return ExecOutcome::Fallback("yield_outside_generator".into());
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

    fn push_assign_result(&mut self, val: Val) {
        if let Some(f) = self.frames.last_mut() {
            f.eval_stack.push(StackItem::assign_result(val));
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
                if let Some(item) = self.frames.last_mut().unwrap().eval_stack.pop() {
                    self.free_if_unique_str(&item.val);
                }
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
                    if !item.skip_gc_root {
                        match &item.val {
                            Val::Obj(oid) => self.record_possible_root(GcRoot::Obj(*oid)),
                            Val::Array(aid) if !self.heap.arrays[*aid as usize].entries.is_empty() => {
                                self.record_possible_root(GcRoot::Arr(*aid));
                            }
                            _ => {}
                        }
                    }
                    self.free_if_unique_str(&item.val);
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
                let old_slot = self.get_var_slot(&name);
                self.set_var_val(&name, v.clone());
                if let Some(old_v) = old_slot {
                    match (old_v, &v) {
                        (Val::Obj(old_oid), Val::Obj(new_oid)) if old_oid != *new_oid => {
                            self.record_possible_root(GcRoot::Obj(old_oid));
                        }
                        (Val::Obj(old_oid), _) => {
                            self.record_possible_root(GcRoot::Obj(old_oid));
                        }
                        (Val::Array(old_aid), Val::Array(new_aid)) if old_aid != *new_aid => {
                            if !self.heap.arrays[old_aid as usize].entries.is_empty() {
                                self.record_possible_root(GcRoot::Arr(old_aid));
                            }
                        }
                        (Val::Array(old_aid), _) => {
                            if !self.heap.arrays[old_aid as usize].entries.is_empty() {
                                self.record_possible_root(GcRoot::Arr(old_aid));
                            }
                        }
                        (Val::Str(old_s), _) => {
                            if Rc::strong_count(&old_s) == 1 {
                                self.mem.free(old_s.len().saturating_add(24));
                            }
                        }
                        _ => {}
                    }
                }
                self.push_assign_result(v);
                StepSignal::Continue
            }
            Op::AssignRefVar(_lhs) => {
                // Delegate reference aliasing edge cases cleanly unless needed
                StepSignal::Fallback("assign_ref_var".into())
            }
            Op::AssignRefVarFrom { lhs, rhs } => {
                let rid = match self.promote_var_to_ref(&rhs) {
                    Ok(r) => r,
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                };
                let old_slot = self.set_var_raw_slot(&lhs, Val::Ref(rid));
                if let Some(ov) = old_slot {
                    if !matches!(ov, Val::Ref(orid) if orid == rid) {
                        self.release_unset_val(ov);
                    }
                }
                let dv = self.heap.deref(&Val::Ref(rid));
                self.push_assign_result(dv);
                StepSignal::Continue
            }
            Op::UnsetVar(name) => {
                let is_global = self
                    .frames
                    .last()
                    .map(|f| f.chunk_id == 0 || f.global_links.contains(&name))
                    .unwrap_or(true);
                let removed = if is_global {
                    self.globals.remove(&name)
                } else if let Some(f) = self.frames.last_mut() {
                    f.locals.remove(&name)
                } else {
                    None
                };
                if let Some(rv) = removed {
                    self.release_unset_val(rv);
                }
                StepSignal::Continue
            }
            Op::IssetGlobalDim => {
                let key_val = self.pop_val();
                let Ok(kb) = self.val_to_bytes(&key_val, line) else {
                    return StepSignal::Fallback("isset_globals_key_type".into());
                };
                let kstr = String::from_utf8_lossy(&kb);
                let ok = self
                    .globals
                    .get(kstr.as_ref())
                    .map(|v| !matches!(self.heap.deref(v), Val::Null))
                    .unwrap_or(false);
                self.push_plain(Val::Bool(ok));
                StepSignal::Continue
            }
            Op::UnsetGlobalDim => {
                let key_val = self.pop_val();
                let Ok(kb) = self.val_to_bytes(&key_val, line) else {
                    return StepSignal::Fallback("unset_globals_key_type".into());
                };
                let kstr = String::from_utf8_lossy(&kb).into_owned();
                if let Some(rv) = self.globals.remove(&kstr) {
                    self.release_unset_val(rv);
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
            Op::StoreVarDim { var_name, append } => {
                let mut val = self.pop_val();
                let key_val = if append { Val::Null } else { self.pop_val() };
                if let Val::Array(vaid) = val {
                    match self.heap.clone_array_cow(&mut self.mem, vaid) {
                        Ok(cid) => val = Val::Array(cid),
                        Err(me) => {
                            let (file, _) = self.current_file_line();
                            return StepSignal::Fatal {
                                msg: me.format_fatal(&file, line),
                            };
                        }
                    }
                }
                let aid = match self.ensure_var_array(&var_name) {
                    Ok(Some(a)) => a,
                    Ok(None) => return StepSignal::Fallback("store_var_dim_non_array".into()),
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                };
                if append {
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    if let Err(e) = self.heap.arrays[aid as usize].append(val.clone()) {
                        return StepSignal::Fallback(e.into());
                    }
                } else {
                    let Some(k) = self.val_to_array_key(&key_val) else {
                        return StepSignal::Fallback("store_var_dim_key".into());
                    };
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    self.heap.arrays[aid as usize].set(k, val.clone());
                }
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::StoreVarDimRef {
                var_name,
                append,
                rhs_var,
            } => {
                let key_val = if append { Val::Null } else { self.pop_val() };
                let rid = match self.promote_var_to_ref(&rhs_var) {
                    Ok(r) => r,
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                };
                let aid = match self.ensure_var_array(&var_name) {
                    Ok(Some(a)) => a,
                    Ok(None) => return StepSignal::Fallback("store_var_dim_ref_non_array".into()),
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                };
                if append {
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    if let Err(e) = self.heap.arrays[aid as usize].append(Val::Ref(rid)) {
                        return StepSignal::Fallback(e.into());
                    }
                } else {
                    let Some(k) = self.val_to_array_key(&key_val) else {
                        return StepSignal::Fallback("store_var_dim_ref_key".into());
                    };
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    self.heap.arrays[aid as usize].set(k, Val::Ref(rid));
                }
                let dv = self.heap.deref(&Val::Ref(rid));
                self.push_assign_result(dv);
                StepSignal::Continue
            }
            Op::StoreVarDim2RefSelf { var_name } => {
                let k2_val = self.pop_val();
                let k1_val = self.pop_val();
                let (Some(k1), Some(k2)) = (self.val_to_array_key(&k1_val), self.val_to_array_key(&k2_val)) else {
                    return StepSignal::Fallback("store_var_dim2_key".into());
                };
                let outer_aid = match self.get_var_slot(&var_name) {
                    Some(v) => match self.heap.deref(&v) {
                        Val::Array(aid) => aid,
                        _ => return StepSignal::Fallback("store_var_dim2_non_array".into()),
                    },
                    None => return StepSignal::Fallback("store_var_dim2_undef".into()),
                };
                let existing_elem = self.heap.arrays[outer_aid as usize].get(&k1).cloned();
                let rid = match existing_elem {
                    Some(Val::Ref(r)) => r,
                    Some(val) => {
                        let r = match self.heap.alloc_ref(&mut self.mem, val) {
                            Ok(r) => r,
                            Err(me) => {
                                let (file, _) = self.current_file_line();
                                return StepSignal::Fatal {
                                    msg: me.format_fatal(&file, line),
                                };
                            }
                        };
                        self.heap.arrays[outer_aid as usize].set(k1, Val::Ref(r));
                        r
                    }
                    None => return StepSignal::Fallback("store_var_dim2_missing".into()),
                };
                let Val::Array(inner_aid) = self.heap.deref(&Val::Ref(rid)) else {
                    return StepSignal::Fallback("store_var_dim2_inner_non_array".into());
                };
                if let Err(me) = self.mem.try_alloc(32) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                self.heap.arrays[inner_aid as usize].set(k2, Val::Ref(rid));
                let dv = self.heap.deref(&Val::Ref(rid));
                self.push_assign_result(dv);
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
                    CastKind::Array => match v {
                        Val::Array(aid) => Val::Array(aid),
                        Val::Null => match self.heap.alloc_array(&mut self.mem, HeapArray::new()) {
                            Ok(aid) => Val::Array(aid),
                            Err(me) => {
                                let (file, _) = self.current_file_line();
                                return StepSignal::Fatal {
                                    msg: me.format_fatal(&file, line),
                                };
                            }
                        },
                        Val::Bool(_) | Val::Int(_) | Val::Float(_) | Val::Str(_) => {
                            let mut arr = HeapArray::new();
                            let _ = arr.append(v);
                            match self.heap.alloc_array(&mut self.mem, arr) {
                                Ok(aid) => Val::Array(aid),
                                Err(me) => {
                                    let (file, _) = self.current_file_line();
                                    return StepSignal::Fatal {
                                        msg: me.format_fatal(&file, line),
                                    };
                                }
                            }
                        }
                        _ => return StepSignal::Fallback("cast_complex".into()),
                    },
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
                let bound_this = if !is_static {
                    self.frames.last().and_then(|f| {
                        f.locals.get("this").and_then(|v| match self.heap.deref(v) {
                            Val::Obj(oid) => Some(oid),
                            _ => None,
                        })
                    })
                } else {
                    None
                };
                match self.heap.alloc_object(
                    &mut self.mem,
                    "Closure".into(),
                    Vec::new(),
                    NativePayload::Closure {
                        chunk_id,
                        captures,
                        bound_this,
                        scope_class: None,
                        is_static,
                    },
                ) {
                    Ok(oid) => {
                        self.push_plain(Val::Obj(oid));
                        self.maybe_trigger_auto_gc();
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
            Op::DefineClass(def) => {
                let lower = def.name.to_ascii_lowercase();
                if matches!(lower.as_str(), "reflectionclass" | "reflectionproperty" | "stdclass" | "closure" | "exception" | "error") {
                    return StepSignal::Fallback("redeclare_builtin_class".into());
                }
                self.classes.entry(lower).or_insert(def);
                StepSignal::Continue
            }
            Op::NewObject {
                class_name,
                argc,
                strict_types,
            } => self.exec_new_object(&class_name, argc, strict_types, line),
            Op::LoadProp { name, nullsafe } => {
                if nullsafe {
                    return StepSignal::Fallback("nullsafe_load_prop".into());
                }
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("load_prop_non_obj".into());
                };
                let obj = &self.heap.objects[oid as usize];
                if obj.lazy.is_some() {
                    return StepSignal::Fallback("load_prop_lazy".into());
                }
                if let Some(v) = obj.get_prop(&name) {
                    let dv = self.heap.deref(v);
                    self.push_plain(dv);
                    StepSignal::Continue
                } else {
                    StepSignal::Fallback("load_prop_undefined".into())
                }
            }
            Op::StoreProp { name } => {
                let val = self.pop_val();
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("store_prop_non_obj".into());
                };
                if self.heap.objects[oid as usize].lazy.is_some() {
                    return StepSignal::Fallback("store_prop_lazy".into());
                }
                self.heap.objects[oid as usize].set_prop(name.clone(), val.clone());
                self.heap.objects[oid as usize].unset_props.remove(&name);
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::StoreDynProp => {
                let val = self.pop_val();
                let name_val = self.pop_val();
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("store_dyn_prop_non_obj".into());
                };
                if self.heap.objects[oid as usize].lazy.is_some() {
                    return StepSignal::Fallback("store_dyn_prop_lazy".into());
                }
                let Ok(nb) = self.val_to_bytes(&name_val, line) else {
                    return StepSignal::Fallback("store_dyn_prop_name".into());
                };
                let Ok(pname) = std::str::from_utf8(&nb) else {
                    return StepSignal::Fallback("store_dyn_prop_utf8".into());
                };
                let pname_owned = pname.to_string();
                self.heap.objects[oid as usize].set_prop(pname_owned.clone(), val.clone());
                self.heap.objects[oid as usize].unset_props.remove(&pname_owned);
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::AppendPropDim { name } => {
                let val = self.pop_val();
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("append_prop_dim_non_obj".into());
                };
                if self.heap.objects[oid as usize].lazy.is_some() {
                    return StepSignal::Fallback("append_prop_dim_lazy".into());
                }
                let aid_opt = self.heap.objects[oid as usize]
                    .get_prop(&name)
                    .and_then(|v| match *v {
                        Val::Array(aid) => Some(aid),
                        _ => None,
                    });
                let Some(aid) = aid_opt else {
                    return StepSignal::Fallback("append_prop_dim_non_array".into());
                };
                if let Err(me) = self.mem.try_alloc(32) {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    };
                }
                if let Err(err_msg) = self.heap.arrays[aid as usize].append(val.clone()) {
                    return StepSignal::Fallback(err_msg.into());
                }
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::StorePropDim { prop_name, append } => {
                let mut val = self.pop_val();
                let key_val = if append { Val::Null } else { self.pop_val() };
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("store_prop_dim_non_obj".into());
                };
                if self.heap.objects[oid as usize].lazy.is_some() {
                    return StepSignal::Fallback("store_prop_dim_lazy".into());
                }
                if let Val::Array(vaid) = val {
                    match self.heap.clone_array_cow(&mut self.mem, vaid) {
                        Ok(cid) => val = Val::Array(cid),
                        Err(me) => {
                            let (file, _) = self.current_file_line();
                            return StepSignal::Fatal {
                                msg: me.format_fatal(&file, line),
                            };
                        }
                    }
                }
                let aid_opt = self.heap.objects[oid as usize]
                    .get_prop(&prop_name)
                    .and_then(|v| match self.heap.deref(v) {
                        Val::Array(aid) => Some(aid),
                        _ => None,
                    });
                let Some(aid) = aid_opt else {
                    return StepSignal::Fallback("store_prop_dim_non_array".into());
                };
                if append {
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    if let Err(e) = self.heap.arrays[aid as usize].append(val.clone()) {
                        return StepSignal::Fallback(e.into());
                    }
                } else {
                    let Some(k) = self.val_to_array_key(&key_val) else {
                        return StepSignal::Fallback("store_prop_dim_key".into());
                    };
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    self.heap.arrays[aid as usize].set(k, val.clone());
                }
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::StorePropDimRefSelf { prop_name, append } => {
                let key_val = if append { Val::Null } else { self.pop_val() };
                let target = self.pop_val();
                let Val::Obj(oid) = target else {
                    return StepSignal::Fallback("store_prop_dim_ref_non_obj".into());
                };
                if self.heap.objects[oid as usize].lazy.is_some() {
                    return StepSignal::Fallback("store_prop_dim_ref_lazy".into());
                }
                let raw_prop = self.heap.objects[oid as usize].get_prop(&prop_name).cloned();
                let rid = match raw_prop {
                    Some(Val::Ref(r)) => r,
                    Some(pv) => {
                        let r = match self.heap.alloc_ref(&mut self.mem, pv) {
                            Ok(r) => r,
                            Err(me) => {
                                let (file, _) = self.current_file_line();
                                return StepSignal::Fatal {
                                    msg: me.format_fatal(&file, line),
                                };
                            }
                        };
                        self.heap.objects[oid as usize].set_prop(prop_name.clone(), Val::Ref(r));
                        r
                    }
                    None => return StepSignal::Fallback("store_prop_dim_ref_missing".into()),
                };
                let Val::Array(aid) = self.heap.deref(&Val::Ref(rid)) else {
                    return StepSignal::Fallback("store_prop_dim_ref_non_array".into());
                };
                if append {
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    if let Err(e) = self.heap.arrays[aid as usize].append(Val::Ref(rid)) {
                        return StepSignal::Fallback(e.into());
                    }
                } else {
                    let Some(k) = self.val_to_array_key(&key_val) else {
                        return StepSignal::Fallback("store_prop_dim_ref_key".into());
                    };
                    if let Err(me) = self.mem.try_alloc(32) {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, line),
                        };
                    }
                    self.heap.arrays[aid as usize].set(k, Val::Ref(rid));
                }
                let dv = self.heap.deref(&Val::Ref(rid));
                self.push_assign_result(dv);
                StepSignal::Continue
            }
            Op::StrReplaceCount { count_var } => {
                let subj_val = self.pop_val();
                let repl_val = self.pop_val();
                let search_val = self.pop_val();
                let (Ok(sb), Ok(rb), Ok(subjb)) = (
                    self.val_to_bytes(&search_val, line),
                    self.val_to_bytes(&repl_val, line),
                    self.val_to_bytes(&subj_val, line),
                ) else {
                    return StepSignal::Fallback("str_replace_non_str".into());
                };
                let mut out = Vec::with_capacity(subjb.len());
                let mut cnt: i64 = 0;
                if sb.is_empty() {
                    out = subjb;
                } else {
                    let mut i = 0;
                    while i < subjb.len() {
                        if i + sb.len() <= subjb.len() && &subjb[i..i + sb.len()] == sb.as_slice() {
                            out.extend_from_slice(&rb);
                            cnt += 1;
                            i += sb.len();
                        } else {
                            out.push(subjb[i]);
                            i += 1;
                        }
                    }
                }
                let old_slot = self.set_var_raw_slot(&count_var, Val::Int(cnt));
                if let Some(ov) = old_slot {
                    self.release_unset_val(ov);
                }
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
            Op::LoadStaticProp {
                class_name,
                prop_name,
            } => {
                let key = (class_name.to_ascii_lowercase(), prop_name);
                if let Some(v) = self.static_props.get(&key).cloned() {
                    let dv = self.heap.deref(&v);
                    self.push_plain(dv);
                    StepSignal::Continue
                } else if self
                    .classes
                    .get(&key.0)
                    .map(|c| c.properties.iter().any(|p| p.is_static && p.name == key.1))
                    .unwrap_or(false)
                {
                    self.push_plain(Val::Null);
                    StepSignal::Continue
                } else {
                    StepSignal::Fallback("static_prop_undefined".into())
                }
            }
            Op::StoreStaticProp {
                class_name,
                prop_name,
            } => {
                let val = self.pop_val();
                let key = (class_name.to_ascii_lowercase(), prop_name);
                if !self
                    .classes
                    .get(&key.0)
                    .map(|c| c.properties.iter().any(|p| p.is_static && p.name == key.1))
                    .unwrap_or(false)
                {
                    return StepSignal::Fallback("static_prop_write_undefined".into());
                }
                let old = self.static_props.insert(key, val.clone());
                if let Some(ov) = old {
                    match ov {
                        Val::Obj(old_oid) => self.record_possible_root(GcRoot::Obj(old_oid)),
                        Val::Array(old_aid) => self.record_possible_root(GcRoot::Arr(old_aid)),
                        _ => {}
                    }
                }
                self.push_assign_result(val);
                StepSignal::Continue
            }
            Op::LoadConst(name) => {
                if let Some(v) = self.constants.get(&name).cloned() {
                    self.push_plain(v);
                    StepSignal::Continue
                } else {
                    StepSignal::Fallback(format!("bare_constant_{}", name))
                }
            }
            Op::ForeachInit => {
                let iter_val = self.pop_val();
                let Val::Array(aid) = iter_val else {
                    return StepSignal::Fallback("foreach_non_array".into());
                };
                let entries = self.heap.arrays[aid as usize].entries.clone();
                if let Some(f) = self.frames.last_mut() {
                    f.foreach_stack.push((entries, 0));
                }
                StepSignal::Continue
            }
            Op::ForeachNext {
                jump_end,
                key_var,
                val_var,
            } => {
                let next_entry = {
                    let frame = self.frames.last_mut().unwrap();
                    if let Some((entries, cursor)) = frame.foreach_stack.last_mut() {
                        if *cursor < entries.len() {
                            let item = entries[*cursor].clone();
                            *cursor += 1;
                            Some(item)
                        } else {
                            None
                        }
                    } else {
                        None
                    }
                };
                if let Some((k, v)) = next_entry {
                    if let Some(ref kv) = key_var {
                        let kval = match k {
                            ArrKey::Int(i) => Val::Int(i),
                            ArrKey::Str(b) => match self.heap.alloc_str(&mut self.mem, b) {
                                Ok(sv) => sv,
                                Err(me) => {
                                    let (file, _) = self.current_file_line();
                                    return StepSignal::Fatal {
                                        msg: me.format_fatal(&file, line),
                                    };
                                }
                            },
                        };
                        self.set_var_val(kv, kval);
                    }
                    let dv = self.heap.deref(&v);
                    self.set_var_val(&val_var, dv);
                } else {
                    let frame = self.frames.last_mut().unwrap();
                    frame.foreach_stack.pop();
                    frame.pc = jump_end;
                }
                StepSignal::Continue
            }
            Op::ForeachPop => {
                if let Some(f) = self.frames.last_mut() {
                    f.foreach_stack.pop();
                }
                StepSignal::Continue
            }
            Op::EnterTry {
                catch_pc: _,
                finally_pc,
            } => {
                if let Some(fpc) = finally_pc {
                    if let Some(f) = self.frames.last_mut() {
                        f.finally_stack.push(fpc);
                    }
                }
                StepSignal::Continue
            }
            Op::LeaveTry => {
                if let Some(f) = self.frames.last_mut() {
                    f.finally_stack.pop();
                }
                StepSignal::Continue
            }
            Op::EndFinally => {
                let next_fin = {
                    let f = self.frames.last_mut().unwrap();
                    if let Some(rv) = f.pending_return.take() {
                        if let Some(outer_fpc) = f.finally_stack.pop() {
                            f.pending_return = Some(rv);
                            f.pc = outer_fpc;
                            None
                        } else {
                            Some(rv)
                        }
                    } else {
                        None
                    }
                };
                if let Some(rv) = next_fin {
                    let finished = self.frames.pop().unwrap();
                    return self.finish_frame_return(finished, rv, true);
                }
                StepSignal::Continue
            }
            Op::CallMethod {
                method_name,
                argc,
                nullsafe,
                strict_types,
            } => {
                if nullsafe {
                    return StepSignal::Fallback("nullsafe_call_method".into());
                }
                let mut args = Vec::with_capacity(argc);
                for _ in 0..argc {
                    args.push(self.pop_val());
                }
                args.reverse();
                let target = self.pop_val();
                self.exec_call_method(target, &method_name, args, strict_types, line)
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
                    self.enter_user_chunk(cid, args, Vec::new(), None, false, strict_types, line)
                } else {
                    self.invoke_builtin(&lower, args, line)
                }
            }
            Op::CallFuncWithRefVar {
                name,
                arg_vars,
                argc,
                strict_types,
            } => {
                let mut args = Vec::with_capacity(argc);
                for _ in 0..argc {
                    args.push(self.pop_val());
                }
                args.reverse();
                let clean = name.trim_start_matches('\\');
                let lower = clean.to_ascii_lowercase();
                if let Some(&cid) = self.functions.get(&lower) {
                    self.enter_user_chunk_with_vars(
                        cid,
                        args,
                        &arg_vars,
                        Vec::new(),
                        None,
                        false,
                        strict_types,
                        line,
                    )
                } else {
                    self.invoke_builtin(&lower, args, line)
                }
            }
            Op::Yield { has_key } => {
                let val = self.pop_val();
                let key = if has_key { Some(self.pop_val()) } else { None };
                StepSignal::Yielded { val, key }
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
                if let Some(fpc) = self.frames.last_mut().and_then(|f| f.finally_stack.pop()) {
                    let cur = self.frames.last_mut().unwrap();
                    cur.pending_return = Some(ret_val);
                    cur.pc = fpc;
                    return StepSignal::Continue;
                }
                let finished = self.frames.pop().unwrap();
                self.finish_frame_return(finished, ret_val, has_val)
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
                    self.enter_user_chunk(cid, args, Vec::new(), None, false, strict_types, line)
                } else {
                    self.invoke_builtin(&clean, args, line)
                }
            }
            Val::Obj(oid) => {
                let payload = self.heap.objects[oid as usize].payload.clone();
                if let NativePayload::Closure {
                    chunk_id, captures, bound_this, ..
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
                    self.enter_user_chunk(chunk_id, args, captures, bound_this, false, strict_types, line)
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
        this_obj: Option<ObjId>,
        discard_return: bool,
        caller_strict: bool,
        caller_line: u32,
    ) -> StepSignal {
        self.enter_user_chunk_with_vars(
            chunk_id,
            args,
            &[],
            captures,
            this_obj,
            discard_return,
            caller_strict,
            caller_line,
        )
    }

    fn enter_user_chunk_with_vars(
        &mut self,
        chunk_id: usize,
        args: Vec<Val>,
        arg_vars: &[Option<String>],
        captures: Vec<(String, Val)>,
        this_obj: Option<ObjId>,
        discard_return: bool,
        caller_strict: bool,
        caller_line: u32,
    ) -> StepSignal {
        if self.frames.len() >= self.max_call_depth {
            return StepSignal::Fallback("stack_overflow_throwable".into());
        }
        let params = self.program.chunks[chunk_id].params.clone();
        let is_gen = self.program.chunks[chunk_id].is_generator;
        let no_discard_tag = self.program.chunks[chunk_id]
            .no_discard
            .as_ref()
            .map(|_| self.program.chunks[chunk_id].name.clone());

        let mut locals = HashMap::new();
        if let Some(tid) = this_obj {
            locals.insert("this".into(), Val::Obj(tid));
        }
        for (ck, cv) in captures {
            locals.insert(ck, cv);
        }

        for (idx, p) in params.iter().enumerate() {
            if p.by_ref {
                let Some(Some(ref var_name)) = arg_vars.get(idx) else {
                    return StepSignal::Fallback("user_func_by_ref".into());
                };
                let rid = match self.promote_var_to_ref(var_name) {
                    Ok(r) => r,
                    Err(me) => {
                        let (file, _) = self.current_file_line();
                        return StepSignal::Fatal {
                            msg: me.format_fatal(&file, caller_line),
                        };
                    }
                };
                locals.insert(p.name.clone(), Val::Ref(rid));
                continue;
            }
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

        if is_gen {
            match self.heap.alloc_object(
                &mut self.mem,
                "Generator".into(),
                Vec::new(),
                NativePayload::Generator {
                    chunk_id,
                    pc: 0,
                    locals,
                    current_key: Val::Int(0),
                    current_val: Val::Null,
                    next_int_key: 0,
                    started: false,
                    finished: false,
                },
            ) {
                Ok(gen_oid) => {
                    if !discard_return {
                        self.push_plain(Val::Obj(gen_oid));
                    }
                    return StepSignal::Continue;
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    return StepSignal::Fatal {
                        msg: me.format_fatal(&file, caller_line),
                    };
                }
            }
        }

        self.frames.push(CallFrame {
            chunk_id,
            pc: 0,
            locals,
            global_links: std::collections::HashSet::new(),
            eval_stack: Vec::with_capacity(16),
            caller_line,
            caller_no_discard: no_discard_tag,
            discard_return,
            destruct_target: None,
            generator_target: None,
            foreach_stack: Vec::new(),
            finally_stack: Vec::new(),
            pending_return: None,
        });
        StepSignal::Continue
    }

    fn set_var_raw_slot(&mut self, name: &str, new_val: Val) -> Option<Val> {
        let is_global = self
            .frames
            .last()
            .map(|f| f.chunk_id == 0 || f.global_links.contains(name))
            .unwrap_or(true);
        if is_global {
            self.globals.insert(name.to_string(), new_val)
        } else if let Some(f) = self.frames.last_mut() {
            f.locals.insert(name.to_string(), new_val)
        } else {
            None
        }
    }

    fn promote_var_to_ref(&mut self, name: &str) -> Result<RefId, MemoryExhaustedError> {
        if let Some(Val::Ref(rid)) = self.get_var_slot(name) {
            return Ok(rid);
        }
        let existing = self.get_var_slot(name).unwrap_or(Val::Null);
        let rid = self.heap.alloc_ref(&mut self.mem, existing)?;
        let _ = self.set_var_raw_slot(name, Val::Ref(rid));
        Ok(rid)
    }

    fn ensure_var_array(&mut self, name: &str) -> Result<Option<ArrId>, MemoryExhaustedError> {
        match self.get_var_slot(name) {
            Some(Val::Array(aid)) => Ok(Some(aid)),
            Some(Val::Ref(rid)) => match self.heap.refs[rid as usize].value {
                Val::Array(aid) => Ok(Some(aid)),
                Val::Null => {
                    let aid = self.heap.alloc_array(&mut self.mem, HeapArray::new())?;
                    self.heap.refs[rid as usize].value = Val::Array(aid);
                    Ok(Some(aid))
                }
                _ => Ok(None),
            },
            Some(Val::Null) | None => {
                let aid = self.heap.alloc_array(&mut self.mem, HeapArray::new())?;
                let _ = self.set_var_raw_slot(name, Val::Array(aid));
                Ok(Some(aid))
            }
            _ => Ok(None),
        }
    }

    fn free_if_unique_str(&mut self, val: &Val) {
        if let Val::Str(s) = val {
            if Rc::strong_count(s) == 1 {
                self.mem.free(s.len().saturating_add(24));
            }
        }
    }

    fn release_unset_val(&mut self, val: Val) {
        match val {
            Val::Obj(oid) => self.record_possible_root(GcRoot::Obj(oid)),
            Val::Str(s) => {
                if Rc::strong_count(&s) == 1 {
                    self.mem.free(s.len().saturating_add(24));
                }
            }
            Val::Ref(rid) => match self.heap.refs[rid as usize].value {
                Val::Obj(oid) => self.record_possible_root(GcRoot::Obj(oid)),
                Val::Array(aid) if !self.heap.arrays[aid as usize].entries.is_empty() => {
                    self.record_possible_root(GcRoot::Arr(aid));
                }
                _ => {}
            },
            Val::Array(aid) => {
                let idx = aid as usize;
                if !self.heap.arrays[idx].alive {
                    return;
                }
                let entries = std::mem::take(&mut self.heap.arrays[idx].entries);
                self.heap.arrays[idx].index = None;
                self.heap.arrays[idx].alive = false;
                self.mem.free(56usize.saturating_add(entries.len().saturating_mul(32)));
                for (_, elem) in entries {
                    self.release_unset_val(elem);
                }
            }
            _ => {}
        }
    }

    fn finish_frame_return(&mut self, finished: CallFrame, ret_val: Val, has_val: bool) -> StepSignal {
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
        if let Some(g_oid) = finished.generator_target {
            if let NativePayload::Generator {
                ref mut locals,
                ref mut current_val,
                ref mut finished,
                ..
            } = self.heap.objects[g_oid as usize].payload
            {
                locals.clear();
                *current_val = Val::Null;
                *finished = true;
            }
        }
        if finished.chunk_id != 0 {
            for (k, v) in &finished.locals {
                if k == "this" || finished.global_links.contains(k) {
                    continue;
                }
                match (v, &ret_val) {
                    (Val::Obj(oid), Val::Obj(roid)) if *oid == *roid => {}
                    (Val::Obj(oid), _) => self.record_possible_root(GcRoot::Obj(*oid)),
                    (Val::Array(aid), Val::Array(raid)) if *aid == *raid => {}
                    (Val::Array(aid), _) if !self.heap.arrays[*aid as usize].entries.is_empty() => {
                        self.record_possible_root(GcRoot::Arr(*aid));
                    }
                    (Val::Ref(rid), _) => match self.heap.refs[*rid as usize].value {
                        Val::Obj(oid) => self.record_possible_root(GcRoot::Obj(oid)),
                        Val::Array(aid) if !self.heap.arrays[aid as usize].entries.is_empty() => {
                            self.record_possible_root(GcRoot::Arr(aid));
                        }
                        _ => {}
                    },
                    _ => {}
                }
            }
        }
        if !finished.discard_return {
            if let Some(caller) = self.frames.last_mut() {
                caller.eval_stack.push(StackItem {
                    val: ret_val,
                    no_discard_fn: finished.caller_no_discard,
                    skip_gc_root: false,
                });
            }
        }
        if let Some(d_oid) = finished.destruct_target {
            self.in_gc_destructors.retain(|&id| id != d_oid);
            let t_free = std::time::Instant::now();
            self.heap.finalize_destructed_object(&mut self.mem, d_oid, false);
            self.gc_free_time += t_free.elapsed().as_secs_f64();
            if !self.gc_running {
                self.kick_next_destructor();
            }
        }
        StepSignal::Continue
    }

    fn record_possible_root(&mut self, root: GcRoot) {
        if !self.heap.gc_enabled || self.gc_running || self.gc_protected {
            return;
        }
        if self.gc_possible_root_set.contains(&root) {
            return;
        }
        if self.gc_possible_roots.len() >= self.gc_threshold.saturating_sub(1) {
            let _ = self.run_gc_collect_cycles_sync(true);
        }
        if self.gc_possible_root_set.insert(root) {
            self.gc_possible_roots.push(root);
        }
    }

    fn run_gc_collect_cycles_sync(&mut self, from_root_buffer: bool) -> usize {
        if self.gc_running {
            return 0;
        }
        self.gc_running = true;
        let t_coll = std::time::Instant::now();
        let cands = std::mem::take(&mut self.gc_possible_roots);
        self.gc_possible_root_set.clear();
        let live_roots = self.collect_roots();
        let classes = &self.classes;
        let (mut total_collected, pending_dtors) = self.heap.collect_possible_roots(
            &mut self.mem,
            &live_roots,
            &cands,
            !from_root_buffer,
            |cls| {
                let lower = cls.to_ascii_lowercase();
                classes
                    .get(&lower)
                    .map(|c| c.methods.iter().any(|m| m.name.eq_ignore_ascii_case("__destruct")))
                    .unwrap_or(false)
            },
        );
        self.heap.gc_runs += 1;
        self.heap.gc_collected += total_collected;

        if !pending_dtors.is_empty() {
            let t_dtor = std::time::Instant::now();
            let base_depth = self.frames.len();
            for d_oid in pending_dtors {
                let idx = d_oid as usize;
                if idx >= self.heap.objects.len() || !self.heap.objects[idx].alive {
                    continue;
                }
                let cls_lower = self.heap.objects[idx].class_name.to_ascii_lowercase();
                let cid_opt = self
                    .classes
                    .get(&cls_lower)
                    .and_then(|c| c.methods.iter().find(|m| m.name.eq_ignore_ascii_case("__destruct")))
                    .map(|m| m.chunk_id);
                if let Some(cid) = cid_opt {
                    self.in_gc_destructors.push(d_oid);
                    let mut locals = HashMap::new();
                    locals.insert("this".into(), Val::Obj(d_oid));
                    self.frames.push(CallFrame {
                        chunk_id: cid,
                        pc: 0,
                        locals,
                        global_links: std::collections::HashSet::new(),
                        eval_stack: Vec::with_capacity(16),
                        caller_line: 1,
                        caller_no_discard: None,
                        discard_return: true,
                        destruct_target: Some(d_oid),
                        generator_target: None,
                        foreach_stack: Vec::new(),
                        finally_stack: Vec::new(),
                        pending_return: None,
                    });
                    while self.frames.len() > base_depth {
                        match self.step() {
                            StepSignal::Continue => {}
                            _ => break,
                        }
                    }
                } else {
                    let t_free = std::time::Instant::now();
                    self.heap.finalize_destructed_object(&mut self.mem, d_oid, false);
                    self.gc_free_time += t_free.elapsed().as_secs_f64();
                }
            }
            self.gc_destructor_time += t_dtor.elapsed().as_secs_f64();

            // Post-destructor 1 rerun pass
            let rerun_cands = std::mem::take(&mut self.gc_possible_roots);
            self.gc_possible_root_set.clear();
            let rerun_live = self.collect_roots();
            let classes2 = &self.classes;
            let (extra_collected, extra_dtors) = self.heap.collect_possible_roots(
                &mut self.mem,
                &rerun_live,
                &rerun_cands,
                false,
                |cls| {
                    let lower = cls.to_ascii_lowercase();
                    classes2
                        .get(&lower)
                        .map(|c| c.methods.iter().any(|m| m.name.eq_ignore_ascii_case("__destruct")))
                        .unwrap_or(false)
                },
            );
            self.heap.gc_runs += 1;
            self.heap.gc_collected += extra_collected;
            total_collected += extra_collected;
            for ed in extra_dtors {
                self.pending_destructors.push_back(ed);
            }
        }
        self.gc_collector_time += t_coll.elapsed().as_secs_f64();
        self.gc_running = false;
        total_collected
    }

    fn collect_roots(&self) -> Vec<Val> {
        let mut roots: Vec<Val> = self.globals.values().cloned().collect();
        roots.extend(self.static_props.values().cloned());
        roots.extend(self.constants.values().cloned());
        for f in &self.frames {
            roots.extend(f.locals.values().cloned());
            roots.extend(f.eval_stack.iter().map(|i| i.val.clone()));
            if let Some(ref prv) = f.pending_return {
                roots.push(prv.clone());
            }
            for (entries, _) in &f.foreach_stack {
                for (_, ev) in entries {
                    roots.push(ev.clone());
                }
            }
        }
        for &oid in &self.pending_destructors {
            roots.push(Val::Obj(oid));
        }
        for &oid in &self.in_gc_destructors {
            roots.push(Val::Obj(oid));
        }
        roots
    }

    fn kick_next_destructor(&mut self) -> bool {
        if !self.in_gc_destructors.is_empty() {
            return false;
        }
        while let Some(d_oid) = self.pending_destructors.pop_front() {
            let idx = d_oid as usize;
            if idx >= self.heap.objects.len() || !self.heap.objects[idx].alive {
                continue;
            }
            let cls_lower = self.heap.objects[idx].class_name.to_ascii_lowercase();
            let Some(cid) = self
                .classes
                .get(&cls_lower)
                .and_then(|c| c.methods.iter().find(|m| m.name.eq_ignore_ascii_case("__destruct")))
                .map(|m| m.chunk_id)
            else {
                self.heap.finalize_destructed_object(&mut self.mem, d_oid, !self.gc_running);
                continue;
            };
            self.in_gc_destructors.push(d_oid);
            let mut locals = HashMap::new();
            locals.insert("this".into(), Val::Obj(d_oid));
            self.frames.push(CallFrame {
                chunk_id: cid,
                pc: 0,
                locals,
                global_links: std::collections::HashSet::new(),
                eval_stack: Vec::with_capacity(16),
                caller_line: 1,
                caller_no_discard: None,
                discard_return: true,
                destruct_target: Some(d_oid),
                generator_target: None,
                foreach_stack: Vec::new(),
                finally_stack: Vec::new(),
                pending_return: None,
            });
            return true;
        }
        false
    }

    fn maybe_trigger_auto_gc(&mut self) {
        if !self.heap.gc_enabled || self.gc_running {
            return;
        }
        if self.gc_possible_roots.len() >= self.gc_threshold.saturating_sub(1) {
            let _ = self.run_gc_collect_cycles_sync(true);
            return;
        }
        if self.heap.alive_objects < self.auto_gc_threshold {
            return;
        }
        // Only trigger fallback alive-object sweep when root buffer has not been actively collecting
        if self.auto_gc_threshold < 100_000 {
            self.auto_gc_threshold = 100_000;
            if self.heap.alive_objects < self.auto_gc_threshold {
                return;
            }
        }
        let roots = self.collect_roots();
        let classes = &self.classes;
        let pending = self.heap.collect_unreachable(&mut self.mem, &roots, |cls| {
            let lower = cls.to_ascii_lowercase();
            classes
                .get(&lower)
                .map(|c| c.methods.iter().any(|m| m.name.eq_ignore_ascii_case("__destruct")))
                .unwrap_or(false)
        });
        self.auto_gc_threshold = self.heap.alive_objects.saturating_mul(2).max(100_000);
        if !pending.is_empty() {
            self.pending_destructors.extend(pending);
            self.kick_next_destructor();
        }
    }

    fn exec_new_object(
        &mut self,
        class_name: &str,
        argc: usize,
        strict_types: bool,
        line: u32,
    ) -> StepSignal {
        let mut args = Vec::with_capacity(argc);
        for _ in 0..argc {
            args.push(self.pop_val());
        }
        args.reverse();
        let clean = class_name.trim_start_matches('\\');
        let lower = clean.to_ascii_lowercase();
        if lower == "reflectionclass" {
            if args.len() != 1 {
                return StepSignal::Fallback("reflection_class_arity".into());
            }
            let target = match &args[0] {
                Val::Obj(toid) => self.heap.objects[*toid as usize].class_name.clone(),
                Val::Str(sb) => match std::str::from_utf8(sb) {
                    Ok(s) => s.trim_start_matches('\\').to_string(),
                    Err(_) => return StepSignal::Fallback("reflection_class_non_utf8".into()),
                },
                _ => return StepSignal::Fallback("reflection_class_arg_type".into()),
            };
            let tlower = target.to_ascii_lowercase();
            let canonical = if let Some(cd) = self.classes.get(&tlower) {
                cd.name.clone()
            } else if tlower == "stdclass" {
                "stdClass".to_string()
            } else {
                return StepSignal::Fallback("reflection_unknown_class".into());
            };
            match self.heap.alloc_object(
                &mut self.mem,
                "ReflectionClass".into(),
                Vec::new(),
                NativePayload::ReflectionClass {
                    target_class: canonical,
                },
            ) {
                Ok(oid) => {
                    self.push_plain(Val::Obj(oid));
                    self.maybe_trigger_auto_gc();
                    StepSignal::Continue
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            }
        } else if lower == "stdclass" {
            if !args.is_empty() {
                return StepSignal::Fallback("stdclass_args".into());
            }
            match self.heap.alloc_object(
                &mut self.mem,
                "stdClass".into(),
                Vec::new(),
                NativePayload::None,
            ) {
                Ok(oid) => {
                    self.push_plain(Val::Obj(oid));
                    self.maybe_trigger_auto_gc();
                    StepSignal::Continue
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            }
        } else if let Some(cdef) = self.classes.get(&lower).cloned() {
            let mut props = Vec::with_capacity(cdef.properties.len());
            for p in &cdef.properties {
                if p.is_static {
                    continue;
                }
                let pval = if let Some(ref dops) = p.default_ops {
                    if dops.len() == 1 && matches!(dops[0].op, Op::NewArray(_)) {
                        match self.heap.alloc_array(&mut self.mem, HeapArray::new()) {
                            Ok(aid) => Val::Array(aid),
                            Err(me) => {
                                let (file, _) = self.current_file_line();
                                return StepSignal::Fatal {
                                    msg: me.format_fatal(&file, line),
                                };
                            }
                        }
                    } else {
                        match self.eval_const_ops(dops) {
                            Some(v) => v,
                            None => return StepSignal::Fallback("complex_prop_default".into()),
                        }
                    }
                } else {
                    Val::Null
                };
                props.push((p.name.clone(), pval));
            }
            match self
                .heap
                .alloc_object(&mut self.mem, cdef.name.clone(), props, NativePayload::None)
            {
                Ok(oid) => {
                    self.push_plain(Val::Obj(oid));
                    if let Some(ctor) = cdef
                        .methods
                        .iter()
                        .find(|m| m.name.eq_ignore_ascii_case("__construct"))
                    {
                        self.enter_user_chunk(
                            ctor.chunk_id,
                            args,
                            Vec::new(),
                            Some(oid),
                            true,
                            strict_types,
                            line,
                        )
                    } else {
                        self.maybe_trigger_auto_gc();
                        StepSignal::Continue
                    }
                }
                Err(me) => {
                    let (file, _) = self.current_file_line();
                    StepSignal::Fatal {
                        msg: me.format_fatal(&file, line),
                    }
                }
            }
        } else {
            StepSignal::Fallback(format!("new_unknown_class_{}", clean))
        }
    }

    fn exec_call_method(
        &mut self,
        target: Val,
        method_name: &str,
        args: Vec<Val>,
        strict_types: bool,
        line: u32,
    ) -> StepSignal {
        let Val::Obj(oid) = target else {
            return StepSignal::Fallback("call_method_non_object".into());
        };
        if self.heap.objects[oid as usize].lazy.is_some() {
            return StepSignal::Fallback("call_method_on_lazy_object".into());
        }
        let payload = self.heap.objects[oid as usize].payload.clone();
        match payload {
            NativePayload::ReflectionClass { target_class } => {
                let mlow = method_name.to_ascii_lowercase();
                match mlow.as_str() {
                    "getname" => {
                        if !args.is_empty() {
                            return StepSignal::Fallback("reflection_getname_args".into());
                        }
                        match self
                            .heap
                            .alloc_str(&mut self.mem, target_class.into_bytes())
                        {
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
                    "newlazyghost" => {
                        if args.is_empty() || args.len() > 2 {
                            return StepSignal::Fallback("newLazyGhost_arity".into());
                        }
                        if args.len() == 2 && !matches!(args[1], Val::Int(0)) {
                            return StepSignal::Fallback("newLazyGhost_options".into());
                        }
                        let Val::Obj(init_oid) = args[0] else {
                            return StepSignal::Fallback("newLazyGhost_callable".into());
                        };
                        if !matches!(
                            self.heap.objects[init_oid as usize].payload,
                            NativePayload::Closure { .. }
                        ) {
                            return StepSignal::Fallback("newLazyGhost_callable".into());
                        }
                        let Some(cdef) = self.classes.get(&target_class.to_ascii_lowercase()).cloned() else {
                            return StepSignal::Fallback("newLazyGhost_non_user_class".into());
                        };
                        let mut lazy_props = HashSet::with_capacity(cdef.properties.len());
                        for p in &cdef.properties {
                            lazy_props.insert(p.name.clone());
                        }
                        match self.heap.alloc_object(
                            &mut self.mem,
                            cdef.name.clone(),
                            Vec::new(),
                            NativePayload::None,
                        ) {
                            Ok(ghost_oid) => {
                                self.heap.objects[ghost_oid as usize].lazy = Some(LazyState {
                                    initializer: Val::Obj(init_oid),
                                    lazy_props,
                                    initialized: false,
                                });
                                self.push_plain(Val::Obj(ghost_oid));
                                self.maybe_trigger_auto_gc();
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
                    "resetaslazyghost" => {
                        if args.len() < 2 || args.len() > 3 {
                            return StepSignal::Fallback("resetAsLazyGhost_arity".into());
                        }
                        if args.len() == 3 && !matches!(args[2], Val::Int(0)) {
                            return StepSignal::Fallback("resetAsLazyGhost_options".into());
                        }
                        let Val::Obj(target_oid) = args[0] else {
                            return StepSignal::Fallback("resetAsLazyGhost_target".into());
                        };
                        let Val::Obj(init_oid) = args[1] else {
                            return StepSignal::Fallback("resetAsLazyGhost_callable".into());
                        };
                        if !matches!(
                            self.heap.objects[init_oid as usize].payload,
                            NativePayload::Closure { .. }
                        ) {
                            return StepSignal::Fallback("resetAsLazyGhost_callable".into());
                        }
                        let Some(cdef) = self.classes.get(&target_class.to_ascii_lowercase()).cloned() else {
                            return StepSignal::Fallback("resetAsLazyGhost_non_user_class".into());
                        };
                        let t_obj = &mut self.heap.objects[target_oid as usize];
                        if !t_obj.class_name.eq_ignore_ascii_case(&cdef.name)
                            || !matches!(t_obj.payload, NativePayload::None)
                        {
                            return StepSignal::Fallback("resetAsLazyGhost_mismatch".into());
                        }
                        let mut lazy_props = HashSet::with_capacity(cdef.properties.len());
                        for p in &cdef.properties {
                            lazy_props.insert(p.name.clone());
                        }
                        t_obj.props.clear();
                        t_obj.prop_index = None;
                        t_obj.private_props.clear();
                        t_obj.unset_props.clear();
                        t_obj.lazy = Some(LazyState {
                            initializer: Val::Obj(init_oid),
                            lazy_props,
                            initialized: false,
                        });
                        self.push_plain(Val::Null);
                        StepSignal::Continue
                    }
                    "getproperty" => {
                        if args.len() != 1 {
                            return StepSignal::Fallback("reflection_getProperty_arity".into());
                        }
                        let Val::Str(pb) = &args[0] else {
                            return StepSignal::Fallback("reflection_getProperty_type".into());
                        };
                        let Ok(pname) = std::str::from_utf8(pb) else {
                            return StepSignal::Fallback("reflection_getProperty_utf8".into());
                        };
                        let Some(cdef) = self.classes.get(&target_class.to_ascii_lowercase()) else {
                            return StepSignal::Fallback("reflection_getProperty_non_user_class".into());
                        };
                        if !cdef.properties.iter().any(|p| p.name == pname) {
                            return StepSignal::Fallback("reflection_getProperty_missing".into());
                        }
                        match self.heap.alloc_object(
                            &mut self.mem,
                            "ReflectionProperty".into(),
                            Vec::new(),
                            NativePayload::ReflectionProperty {
                                target_class,
                                prop_name: pname.to_string(),
                            },
                        ) {
                            Ok(rp_oid) => {
                                self.push_plain(Val::Obj(rp_oid));
                                self.maybe_trigger_auto_gc();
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
                    _ => StepSignal::Fallback(format!("reflection_class_method_{}", method_name)),
                }
            }
            NativePayload::ReflectionProperty {
                target_class,
                prop_name,
            } => {
                if method_name.eq_ignore_ascii_case("setRawValueWithoutLazyInitialization") {
                    if args.len() != 2 {
                        return StepSignal::Fallback("setRawValue_arity".into());
                    }
                    let Val::Obj(target_oid) = args[0] else {
                        return StepSignal::Fallback("setRawValue_target".into());
                    };
                    let t_obj = &mut self.heap.objects[target_oid as usize];
                    if !t_obj.class_name.eq_ignore_ascii_case(&target_class) {
                        return StepSignal::Fallback("setRawValue_class_mismatch".into());
                    }
                    let new_val = args[1].clone();
                    if let Some((_, slot)) = t_obj.props.iter_mut().find(|(k, _)| k == &prop_name) {
                        *slot = new_val;
                    } else {
                        t_obj.props.push((prop_name.clone(), new_val));
                    }
                    t_obj.unset_props.remove(&prop_name);
                    if let Some(ref mut lz) = t_obj.lazy {
                        lz.lazy_props.remove(&prop_name);
                        if lz.lazy_props.is_empty() {
                            t_obj.lazy = None;
                        }
                    }
                    self.push_plain(Val::Null);
                    StepSignal::Continue
                } else {
                    StepSignal::Fallback(format!("reflection_prop_method_{}", method_name))
                }
            }
            NativePayload::Generator {
                started,
                finished,
                ..
            } => {
                let mlow = method_name.to_ascii_lowercase();
                match mlow.as_str() {
                    "current" => {
                        if !started && !finished {
                            let sig = self.advance_generator(oid);
                            if !matches!(sig, StepSignal::Continue) {
                                return sig;
                            }
                        }
                        let v = match &self.heap.objects[oid as usize].payload {
                            NativePayload::Generator { current_val, .. } => self.heap.deref(current_val),
                            _ => Val::Null,
                        };
                        self.push_plain(v);
                        StepSignal::Continue
                    }
                    "key" => {
                        if !started && !finished {
                            let sig = self.advance_generator(oid);
                            if !matches!(sig, StepSignal::Continue) {
                                return sig;
                            }
                        }
                        let v = match &self.heap.objects[oid as usize].payload {
                            NativePayload::Generator { current_key, .. } => self.heap.deref(current_key),
                            _ => Val::Null,
                        };
                        self.push_plain(v);
                        StepSignal::Continue
                    }
                    "valid" => {
                        if !started && !finished {
                            let sig = self.advance_generator(oid);
                            if !matches!(sig, StepSignal::Continue) {
                                return sig;
                            }
                        }
                        let is_val = match &self.heap.objects[oid as usize].payload {
                            NativePayload::Generator { finished, .. } => !*finished,
                            _ => false,
                        };
                        self.push_plain(Val::Bool(is_val));
                        StepSignal::Continue
                    }
                    "next" => {
                        if !started && !finished {
                            let sig = self.advance_generator(oid);
                            if !matches!(sig, StepSignal::Continue) {
                                return sig;
                            }
                        }
                        let is_fin = match &self.heap.objects[oid as usize].payload {
                            NativePayload::Generator { finished, .. } => *finished,
                            _ => true,
                        };
                        if !is_fin {
                            let sig = self.advance_generator(oid);
                            if !matches!(sig, StepSignal::Continue) {
                                return sig;
                            }
                        }
                        self.push_plain(Val::Null);
                        StepSignal::Continue
                    }
                    _ => StepSignal::Fallback(format!("generator_method_{}", method_name)),
                }
            }
            NativePayload::None => {
                let cls_lower = self.heap.objects[oid as usize].class_name.to_ascii_lowercase();
                let cid_opt = self
                    .classes
                    .get(&cls_lower)
                    .and_then(|c| c.methods.iter().find(|m| m.name.eq_ignore_ascii_case(method_name)))
                    .map(|m| m.chunk_id);
                if let Some(cid) = cid_opt {
                    self.enter_user_chunk(cid, args, Vec::new(), Some(oid), false, strict_types, line)
                } else {
                    StepSignal::Fallback(format!("undefined_method_{}", method_name))
                }
            }
            _ => StepSignal::Fallback(format!("native_method_{}", method_name)),
        }
    }

    fn advance_generator(&mut self, gen_oid: ObjId) -> StepSignal {
        let (chunk_id, pc, locals) = match &mut self.heap.objects[gen_oid as usize].payload {
            NativePayload::Generator {
                chunk_id,
                pc,
                locals,
                started,
                finished,
                ..
            } => {
                if *finished {
                    return StepSignal::Continue;
                }
                *started = true;
                (*chunk_id, *pc, std::mem::take(locals))
            }
            _ => return StepSignal::Fallback("not_generator".into()),
        };
        let base_depth = self.frames.len();
        self.frames.push(CallFrame {
            chunk_id,
            pc,
            locals,
            global_links: std::collections::HashSet::new(),
            eval_stack: Vec::with_capacity(16),
            caller_line: 1,
            caller_no_discard: None,
            discard_return: true,
            destruct_target: None,
            generator_target: Some(gen_oid),
            foreach_stack: Vec::new(),
            finally_stack: Vec::new(),
            pending_return: None,
        });
        while self.frames.len() > base_depth {
            match self.step() {
                StepSignal::Continue => {}
                StepSignal::Yielded { val, key } => {
                    let gframe = self.frames.pop().unwrap();
                    if let NativePayload::Generator {
                        ref mut pc,
                        ref mut locals,
                        ref mut current_key,
                        ref mut current_val,
                        ref mut next_int_key,
                        ..
                    } = self.heap.objects[gen_oid as usize].payload
                    {
                        *pc = gframe.pc;
                        *locals = gframe.locals;
                        *current_val = val;
                        if let Some(k) = key {
                            if let Val::Int(ki) = k {
                                if ki >= *next_int_key {
                                    *next_int_key = ki.saturating_add(1);
                                }
                            }
                            *current_key = k;
                        } else {
                            let ki = *next_int_key;
                            *next_int_key = ki.saturating_add(1);
                            *current_key = Val::Int(ki);
                        }
                    }
                    return StepSignal::Continue;
                }
                other => return other,
            }
        }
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
                    _ => match val {
                        Val::Obj(oid) => self.heap.objects[*oid as usize]
                            .class_name
                            .eq_ignore_ascii_case(name),
                        _ => false,
                    },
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
                } else if key == "zend.enable_gc" {
                    self.heap.gc_enabled = !matches!(
                        new_val.trim().to_ascii_lowercase().as_str(),
                        "0" | "off" | "false" | "no" | ""
                    );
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
            "define" => {
                if args.len() != 2 {
                    return StepSignal::Fallback("define_arity".into());
                }
                let Ok(nb) = self.val_to_bytes(&args[0], line) else {
                    return StepSignal::Fallback("define_name".into());
                };
                let cname = String::from_utf8_lossy(&nb).into_owned();
                if cname.is_empty() {
                    return StepSignal::Fallback("define_empty".into());
                }
                self.constants.insert(cname, args[1].clone());
                self.push_plain(Val::Bool(true));
                StepSignal::Continue
            }
            "gc_enabled" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("gc_enabled_arity".into());
                }
                self.push_plain(Val::Bool(self.heap.gc_enabled));
                StepSignal::Continue
            }
            "gc_enable" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("gc_enable_arity".into());
                }
                self.heap.gc_enabled = true;
                self.ini.insert("zend.enable_gc".into(), "1".into());
                self.push_plain(Val::Null);
                StepSignal::Continue
            }
            "gc_disable" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("gc_disable_arity".into());
                }
                self.heap.gc_enabled = false;
                self.ini.insert("zend.enable_gc".into(), "0".into());
                self.push_plain(Val::Null);
                StepSignal::Continue
            }
            "gc_status" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("gc_status_arity".into());
                }
                let mut arr = HeapArray::new();
                arr.set(ArrKey::Str(b"running".to_vec()), Val::Bool(self.gc_running));
                arr.set(ArrKey::Str(b"protected".to_vec()), Val::Bool(self.gc_protected));
                arr.set(ArrKey::Str(b"full".to_vec()), Val::Bool(self.gc_full));
                arr.set(ArrKey::Str(b"runs".to_vec()), Val::Int(self.heap.gc_runs as i64));
                arr.set(ArrKey::Str(b"collected".to_vec()), Val::Int(self.heap.gc_collected as i64));
                arr.set(ArrKey::Str(b"threshold".to_vec()), Val::Int(self.gc_threshold as i64));
                arr.set(ArrKey::Str(b"buffer_size".to_vec()), Val::Int(self.gc_buffer_size as i64));
                arr.set(ArrKey::Str(b"roots".to_vec()), Val::Int(self.gc_possible_roots.len() as i64));
                arr.set(
                    ArrKey::Str(b"application_time".to_vec()),
                    Val::Float(self.app_start.elapsed().as_secs_f64()),
                );
                arr.set(ArrKey::Str(b"collector_time".to_vec()), Val::Float(self.gc_collector_time));
                arr.set(ArrKey::Str(b"destructor_time".to_vec()), Val::Float(self.gc_destructor_time));
                arr.set(ArrKey::Str(b"free_time".to_vec()), Val::Float(self.gc_free_time));
                match self.heap.alloc_array(&mut self.mem, arr) {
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
                }
            }
            "gc_collect_cycles" => {
                if !args.is_empty() {
                    return StepSignal::Fallback("gc_collect_cycles_arity".into());
                }
                let delta = self.run_gc_collect_cycles_sync(false);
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
            "range" => {
                if args.len() != 2 {
                    return StepSignal::Fallback("range_arity".into());
                }
                let (Val::Int(start), Val::Int(end)) = (&args[0], &args[1]) else {
                    return StepSignal::Fallback("range_non_int".into());
                };
                let count_u128 = (*end as i128 - *start as i128).unsigned_abs() + 1;
                if count_u128 > 100_000 {
                    if self.mem.limit_bytes().is_some() {
                        let req_bytes = count_u128.saturating_mul(32).min(usize::MAX as u128) as usize;
                        if let Err(me) = self.mem.try_alloc(req_bytes) {
                            let (file, _) = self.current_file_line();
                            return StepSignal::Fatal {
                                msg: me.format_fatal(&file, line),
                            };
                        }
                    }
                    return StepSignal::Fallback("range_large".into());
                }
                let mut arr = HeapArray::new();
                if *start <= *end {
                    let mut x = *start;
                    loop {
                        let _ = arr.append(Val::Int(x));
                        if x == *end { break; }
                        x += 1;
                    }
                } else {
                    let mut x = *start;
                    loop {
                        let _ = arr.append(Val::Int(x));
                        if x == *end { break; }
                        x -= 1;
                    }
                }
                match self.heap.alloc_array(&mut self.mem, arr) {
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
                }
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
                let mut visiting_objs = HashSet::new();
                let mut visiting_arrs = HashSet::new();
                for a in &args {
                    if !self.dump_val(a, 0, &mut visiting_objs, &mut visiting_arrs, &mut buf) {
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
                    "core" | "date" | "pcre" | "reflection" | "spl" | "standard" | "json" | "filter" | "hash" | "random" | "ctype" | "tokenizer" | "uri" | "calendar" | "bcmath" | "xmlwriter" | "iconv" | "libxml" | "xmlreader" | "xml" | "zlib" | "gmp" | "bz2" | "zip" | "simplexml" | "sqlite3" | "pdo" | "pdo_sqlite" | "session" | "readline" | "mbstring" | "exif" | "fileinfo" | "gettext" | "shmop" | "dba" | "sysvmsg" | "sysvsem" | "sysvshm" | "posix" | "sockets" | "tidy" | "enchant" | "gd" | "sodium" | "curl"
                );
                self.push_plain(Val::Bool(loaded));
                StepSignal::Continue
            }
            _ => StepSignal::Fallback(format!("builtin_{}", lower)),
        }
    }

    fn dump_val(
        &self,
        v: &Val,
        indent: usize,
        visiting_objs: &mut HashSet<ObjId>,
        visiting_arrs: &mut HashSet<ArrId>,
        out: &mut Vec<u8>,
    ) -> bool {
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
                if !visiting_arrs.insert(*aid) {
                    out.extend_from_slice(b"*RECURSION*\n");
                    return true;
                }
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
                    if !self.dump_val(&dv, indent + 1, visiting_objs, visiting_arrs, out) {
                        visiting_arrs.remove(aid);
                        return false;
                    }
                }
                visiting_arrs.remove(aid);
                out.extend_from_slice(format!("{}}}\n", pad).as_bytes());
            }
            Val::Obj(oid) => {
                let obj = &self.heap.objects[*oid as usize];
                if obj.lazy.is_some() || !matches!(obj.payload, NativePayload::None) {
                    return false;
                }
                if !visiting_objs.insert(*oid) {
                    out.extend_from_slice(b"*RECURSION*\n");
                    return true;
                }
                let active_props: Vec<&(String, Val)> = obj
                    .props
                    .iter()
                    .filter(|(k, _)| !obj.unset_props.contains(k))
                    .collect();
                out.extend_from_slice(
                    format!("object({})#{} ({}) {{\n", obj.class_name, obj.handle_id, active_props.len()).as_bytes(),
                );
                for (pname, pval) in active_props {
                    out.extend_from_slice(format!("{}  [\"{}\"]=>\n", pad, pname).as_bytes());
                    let dv = self.heap.deref(pval);
                    if !self.dump_val(&dv, indent + 1, visiting_objs, visiting_arrs, out) {
                        visiting_objs.remove(oid);
                        return false;
                    }
                }
                visiting_objs.remove(oid);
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
                self.free_if_unique_str(&lhs);
                drop(lhs);
                self.free_if_unique_str(&rhs);
                drop(rhs);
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
