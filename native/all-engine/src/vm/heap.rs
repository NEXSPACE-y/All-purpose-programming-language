//! Zval-compatible heap, ordered arrays, LIFO object ID reuse, typed reference cells,
//! and mark-and-sweep cycle collector for the ALL-owned PHP 8.5 VM.

use std::collections::{HashMap, HashSet};
use std::rc::Rc;

use super::bytecode::TypeSpec;
use super::memory::{MemoryExhaustedError, MemoryTracker};

pub type ArrId = u32;
pub type ObjId = u32;
pub type RefId = u32;
pub type ResId = u32;

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum ArrKey {
    Int(i64),
    Str(Vec<u8>),
}

impl ArrKey {
    /// PHP array key coercion for string keys: canonical decimal integers in `i64` range
    /// without leading `+` or leading `0` become `ArrKey::Int`.
    pub fn from_bytes(bytes: &[u8]) -> Self {
        if bytes.is_empty() {
            return ArrKey::Str(Vec::new());
        }
        let s = match std::str::from_utf8(bytes) {
            Ok(v) => v,
            Err(_) => return ArrKey::Str(bytes.to_vec()),
        };
        if s == "0" {
            return ArrKey::Int(0);
        }
        let check = if let Some(rest) = s.strip_prefix('-') {
            rest
        } else {
            s
        };
        if !check.is_empty()
            && !check.starts_with('0')
            && check.bytes().all(|b| b.is_ascii_digit())
        {
            if let Ok(n) = s.parse::<i64>() {
                return ArrKey::Int(n);
            }
        }
        ArrKey::Str(bytes.to_vec())
    }
}

#[derive(Debug, Clone)]
pub enum Val {
    Null,
    Bool(bool),
    Int(i64),
    Float(f64),
    Str(Rc<Vec<u8>>),
    Array(ArrId),
    Obj(ObjId),
    Ref(RefId),
    Res(ResId),
}

impl Val {
    pub fn empty_str() -> Self {
        Val::Str(Rc::new(Vec::new()))
    }

    pub fn from_str_slice(b: &[u8]) -> Self {
        Val::Str(Rc::new(b.to_vec()))
    }
}

#[derive(Debug, Clone)]
pub struct HeapArray {
    pub entries: Vec<(ArrKey, Val)>,
    pub next_index: i64,
    pub cursor: usize,
    pub alive: bool,
}

impl HeapArray {
    pub fn new() -> Self {
        Self {
            entries: Vec::new(),
            next_index: 0,
            cursor: 0,
            alive: true,
        }
    }

    pub fn get(&self, key: &ArrKey) -> Option<&Val> {
        self.entries.iter().find(|(k, _)| k == key).map(|(_, v)| v)
    }

    pub fn set(&mut self, key: ArrKey, val: Val) {
        if let ArrKey::Int(i) = key {
            if i >= self.next_index {
                self.next_index = i.saturating_add(1);
            }
        }
        if let Some((_, slot)) = self.entries.iter_mut().find(|(k, _)| *k == key) {
            *slot = val;
        } else {
            self.entries.push((key, val));
        }
    }

    pub fn append(&mut self, val: Val) -> Result<(), &'static str> {
        if self.next_index == i64::MAX && self.entries.iter().any(|(k, _)| *k == ArrKey::Int(i64::MAX)) {
            return Err("Cannot add element to the array as the next element is already occupied");
        }
        let idx = self.next_index;
        self.next_index = idx.saturating_add(1);
        self.entries.push((ArrKey::Int(idx), val));
        Ok(())
    }

    pub fn remove(&mut self, key: &ArrKey) {
        if let Some(pos) = self.entries.iter().position(|(k, _)| k == key) {
            self.entries.remove(pos);
            if self.cursor > pos && self.cursor > 0 {
                self.cursor -= 1;
            }
        }
    }
}

#[derive(Debug, Clone)]
pub struct TypedRefBinding {
    pub class_name: String,
    pub prop_name: String,
    pub type_spec: TypeSpec,
    pub strict_types: bool,
}

#[derive(Debug, Clone)]
pub struct RefSlot {
    pub value: Val,
    pub typed_bindings: Vec<TypedRefBinding>,
    pub alive: bool,
}

#[derive(Debug, Clone)]
pub enum NativePayload {
    None,
    Closure {
        chunk_id: usize,
        captures: Vec<(String, Val)>,
        bound_this: Option<ObjId>,
        scope_class: Option<String>,
        is_static: bool,
    },
    Exception {
        message: Vec<u8>,
        code: i64,
        file: String,
        line: u32,
        trace: Vec<TraceEntry>,
        previous: Option<ObjId>,
        defined_site: Option<(String, u32)>,
    },
    WeakRef {
        target: Option<ObjId>,
    },
    WeakMap {
        entries: Vec<(ObjId, Val)>,
    },
}

#[derive(Debug, Clone)]
pub struct TraceEntry {
    pub file: String,
    pub line: u32,
    pub function: String,
    pub class: Option<String>,
    pub call_type: Option<String>,
}

#[derive(Debug, Clone)]
pub struct HeapObject {
    /// PHP 1-based object handle ID (`spl_object_id`, `#N` in `var_dump`), reused LIFO on free.
    pub handle_id: u32,
    pub class_name: String,
    /// Public/protected/current-class properties in declaration + dynamic insertion order.
    pub props: Vec<(String, Val)>,
    /// Ancestor private shadowed properties keyed by `(declaring_class_lower, prop_name)`.
    pub private_props: HashMap<(String, String), Val>,
    /// Declared properties currently in `unset` / uninitialized state.
    pub unset_props: HashSet<String>,
    pub payload: NativePayload,
    pub destructor_called: bool,
    pub alive: bool,
}

#[derive(Debug, Clone)]
pub struct ResourceSlot {
    pub kind: String,
    pub buffer: Vec<u8>,
    pub cursor: usize,
    pub closed: bool,
}

/// Unified request heap with memory accounting, LIFO object handle reuse, and cycle GC.
pub struct PhpHeap {
    pub arrays: Vec<HeapArray>,
    pub objects: Vec<HeapObject>,
    pub refs: Vec<RefSlot>,
    pub resources: Vec<ResourceSlot>,
    free_handle_ids: Vec<u32>,
    next_handle_id: u32,
    free_obj_slots: Vec<ObjId>,
    pub gc_enabled: bool,
    pub gc_runs: usize,
    pub gc_collected: usize,
}

impl PhpHeap {
    pub fn new() -> Self {
        Self {
            arrays: Vec::new(),
            objects: Vec::new(),
            refs: Vec::new(),
            resources: Vec::new(),
            free_handle_ids: Vec::new(),
            next_handle_id: 1,
            free_obj_slots: Vec::new(),
            gc_enabled: true,
            gc_runs: 0,
            gc_collected: 0,
        }
    }

    pub fn alloc_str(
        &mut self,
        mem: &mut MemoryTracker,
        bytes: Vec<u8>,
    ) -> Result<Val, MemoryExhaustedError> {
        mem.try_alloc(bytes.len().saturating_add(24))?;
        Ok(Val::Str(Rc::new(bytes)))
    }

    pub fn alloc_array(
        &mut self,
        mem: &mut MemoryTracker,
        arr: HeapArray,
    ) -> Result<ArrId, MemoryExhaustedError> {
        let byte_est = 56usize.saturating_add(arr.entries.len().saturating_mul(32));
        mem.try_alloc(byte_est)?;
        let id = self.arrays.len() as ArrId;
        self.arrays.push(arr);
        Ok(id)
    }

    /// Clone an array cleanly for PHP copy-on-write value semantics (preserving inner `Val::Ref` cells!).
    pub fn clone_array_cow(
        &mut self,
        mem: &mut MemoryTracker,
        src_id: ArrId,
    ) -> Result<ArrId, MemoryExhaustedError> {
        let entries = self.arrays[src_id as usize].entries.clone();
        let next_index = self.arrays[src_id as usize].next_index;
        let cursor = self.arrays[src_id as usize].cursor;
        let mut cloned_entries = Vec::with_capacity(entries.len());
        for (k, v) in entries {
            let cv = match v {
                Val::Array(inner_id) => Val::Array(self.clone_array_cow(mem, inner_id)?),
                other => other,
            };
            cloned_entries.push((k, cv));
        }
        self.alloc_array(
            mem,
            HeapArray {
                entries: cloned_entries,
                next_index,
                cursor,
                alive: true,
            },
        )
    }

    pub fn alloc_ref(
        &mut self,
        mem: &mut MemoryTracker,
        initial: Val,
    ) -> Result<RefId, MemoryExhaustedError> {
        mem.try_alloc(32)?;
        let id = self.refs.len() as RefId;
        self.refs.push(RefSlot {
            value: initial,
            typed_bindings: Vec::new(),
            alive: true,
        });
        Ok(id)
    }

    pub fn alloc_object(
        &mut self,
        mem: &mut MemoryTracker,
        class_name: String,
        props: Vec<(String, Val)>,
        payload: NativePayload,
    ) -> Result<ObjId, MemoryExhaustedError> {
        let byte_est = 64usize.saturating_add(props.len().saturating_mul(32));
        mem.try_alloc(byte_est)?;
        // LIFO object handle reuse matching Zend Engine `zend_objects_store_put`
        let handle_id = if let Some(reused) = self.free_handle_ids.pop() {
            reused
        } else {
            let id = self.next_handle_id;
            self.next_handle_id = self.next_handle_id.saturating_add(1);
            id
        };
        let obj = HeapObject {
            handle_id,
            class_name,
            props,
            private_props: HashMap::new(),
            unset_props: HashSet::new(),
            payload,
            destructor_called: false,
            alive: true,
        };
        if let Some(slot) = self.free_obj_slots.pop() {
            self.objects[slot as usize] = obj;
            Ok(slot)
        } else {
            let slot = self.objects.len() as ObjId;
            self.objects.push(obj);
            Ok(slot)
        }
    }

    pub fn deref(&self, val: &Val) -> Val {
        match val {
            Val::Ref(rid) => self.refs[*rid as usize].value.clone(),
            other => other.clone(),
        }
    }

    /// Trace reachable heap entities from roots and reclaim unreachable objects (updating WeakRef/WeakMap and LIFO handle pool).
    /// Returns the list of unreachable `ObjId`s whose `__destruct` should run before final slot release,
    /// or immediately frees objects without custom destructors.
    pub fn collect_unreachable(
        &mut self,
        mem: &mut MemoryTracker,
        roots: &[Val],
        has_destructor: impl Fn(&str) -> bool,
    ) -> Vec<ObjId> {
        let mut mark_arr = vec![false; self.arrays.len()];
        let mut mark_obj = vec![false; self.objects.len()];
        let mut mark_ref = vec![false; self.refs.len()];
        let mut stack: Vec<Val> = roots.to_vec();

        while let Some(v) = stack.pop() {
            match v {
                Val::Array(aid) => {
                    let idx = aid as usize;
                    if idx < mark_arr.len() && !mark_arr[idx] && self.arrays[idx].alive {
                        mark_arr[idx] = true;
                        for (_, child) in &self.arrays[idx].entries {
                            stack.push(child.clone());
                        }
                    }
                }
                Val::Ref(rid) => {
                    let idx = rid as usize;
                    if idx < mark_ref.len() && !mark_ref[idx] && self.refs[idx].alive {
                        mark_ref[idx] = true;
                        stack.push(self.refs[idx].value.clone());
                    }
                }
                Val::Obj(oid) => {
                    let idx = oid as usize;
                    if idx < mark_obj.len() && !mark_obj[idx] && self.objects[idx].alive {
                        mark_obj[idx] = true;
                        for (_, pval) in &self.objects[idx].props {
                            stack.push(pval.clone());
                        }
                        for pval in self.objects[idx].private_props.values() {
                            stack.push(pval.clone());
                        }
                        match &self.objects[idx].payload {
                            NativePayload::Closure {
                                captures,
                                bound_this,
                                ..
                            } => {
                                for (_, cv) in captures {
                                    stack.push(cv.clone());
                                }
                                if let Some(this_id) = bound_this {
                                    stack.push(Val::Obj(*this_id));
                                }
                            }
                            NativePayload::Exception { previous, .. } => {
                                if let Some(prev_id) = previous {
                                    stack.push(Val::Obj(*prev_id));
                                }
                            }
                            // Note: WeakRef target and WeakMap keys are WEAK and must NOT mark targets!
                            // However, WeakMap values for ALREADY reachable keys must be traced in a fixpoint pass below.
                            NativePayload::WeakRef { .. } | NativePayload::WeakMap { .. } | NativePayload::None => {}
                        }
                    }
                }
                _ => {}
            }
        }

        // Ephemeron fixpoint pass for WeakMap: if a WeakMap itself is marked and a key ObjId is marked,
        // its associated value becomes reachable.
        loop {
            let mut progressed = false;
            for idx in 0..self.objects.len() {
                if !mark_obj[idx] || !self.objects[idx].alive {
                    continue;
                }
                if let NativePayload::WeakMap { entries } = &self.objects[idx].payload {
                    for (k_oid, val) in entries {
                        if (*k_oid as usize) < mark_obj.len() && mark_obj[*k_oid as usize] {
                            let needs_trace = match val {
                                Val::Obj(o) => !mark_obj[*o as usize],
                                Val::Array(a) => !mark_arr[*a as usize],
                                Val::Ref(r) => !mark_ref[*r as usize],
                                _ => false,
                            };
                            if needs_trace {
                                stack.push(val.clone());
                                progressed = true;
                            }
                        }
                    }
                }
            }
            if !progressed {
                break;
            }
            while let Some(v) = stack.pop() {
                match v {
                    Val::Array(aid) => {
                        let idx = aid as usize;
                        if idx < mark_arr.len() && !mark_arr[idx] && self.arrays[idx].alive {
                            mark_arr[idx] = true;
                            for (_, child) in &self.arrays[idx].entries {
                                stack.push(child.clone());
                            }
                        }
                    }
                    Val::Ref(rid) => {
                        let idx = rid as usize;
                        if idx < mark_ref.len() && !mark_ref[idx] && self.refs[idx].alive {
                            mark_ref[idx] = true;
                            stack.push(self.refs[idx].value.clone());
                        }
                    }
                    Val::Obj(oid) => {
                        let idx = oid as usize;
                        if idx < mark_obj.len() && !mark_obj[idx] && self.objects[idx].alive {
                            mark_obj[idx] = true;
                            for (_, pval) in &self.objects[idx].props {
                                stack.push(pval.clone());
                            }
                            for pval in self.objects[idx].private_props.values() {
                                stack.push(pval.clone());
                            }
                        }
                    }
                    _ => {}
                }
            }
        }

        self.gc_runs += 1;
        let mut pending_destructors = Vec::new();
        let mut dead_obj_set = HashSet::new();

        for idx in 0..self.objects.len() {
            if self.objects[idx].alive && !mark_obj[idx] {
                if !self.objects[idx].destructor_called && has_destructor(&self.objects[idx].class_name) {
                    self.objects[idx].destructor_called = true;
                    pending_destructors.push(idx as ObjId);
                } else {
                    dead_obj_set.insert(idx as ObjId);
                }
            }
        }

        // Clear WeakRef / WeakMap entries pointing to dead objects before releasing handle IDs
        if !dead_obj_set.is_empty() {
            for idx in 0..self.objects.len() {
                if !self.objects[idx].alive {
                    continue;
                }
                match &mut self.objects[idx].payload {
                    NativePayload::WeakRef { target } => {
                        if let Some(tid) = target {
                            if dead_obj_set.contains(tid) {
                                *target = None;
                            }
                        }
                    }
                    NativePayload::WeakMap { entries } => {
                        entries.retain(|(k, _)| !dead_obj_set.contains(k));
                    }
                    _ => {}
                }
            }
        }

        // Release dead objects in order so LIFO push gives exact Zend handle reuse
        for oid in 0..self.objects.len() as ObjId {
            if dead_obj_set.contains(&oid) {
                let idx = oid as usize;
                let prop_cnt = self.objects[idx].props.len();
                let handle = self.objects[idx].handle_id;
                self.objects[idx].alive = false;
                self.objects[idx].props.clear();
                self.objects[idx].private_props.clear();
                self.objects[idx].payload = NativePayload::None;
                self.free_handle_ids.push(handle);
                self.free_obj_slots.push(oid);
                mem.free(64usize.saturating_add(prop_cnt.saturating_mul(32)));
                self.gc_collected += 1;
            }
        }

        pending_destructors
    }

    pub fn finalize_destructed_object(&mut self, mem: &mut MemoryTracker, oid: ObjId) {
        let idx = oid as usize;
        if idx < self.objects.len() && self.objects[idx].alive {
            // Invalidate any WeakRef/WeakMap holding this oid
            for o in 0..self.objects.len() {
                if !self.objects[o].alive {
                    continue;
                }
                match &mut self.objects[o].payload {
                    NativePayload::WeakRef { target } => {
                        if *target == Some(oid) {
                            *target = None;
                        }
                    }
                    NativePayload::WeakMap { entries } => {
                        entries.retain(|(k, _)| *k != oid);
                    }
                    _ => {}
                }
            }
            let prop_cnt = self.objects[idx].props.len();
            let handle = self.objects[idx].handle_id;
            self.objects[idx].alive = false;
            self.objects[idx].props.clear();
            self.objects[idx].private_props.clear();
            self.objects[idx].payload = NativePayload::None;
            self.free_handle_ids.push(handle);
            self.free_obj_slots.push(oid);
            mem.free(64usize.saturating_add(prop_cnt.saturating_mul(32)));
            self.gc_collected += 1;
        }
    }
}
