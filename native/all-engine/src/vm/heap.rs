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
    pub index: Option<HashMap<ArrKey, usize>>,
    pub next_index: i64,
    pub cursor: usize,
    pub alive: bool,
}

impl HeapArray {
    pub fn new() -> Self {
        Self {
            entries: Vec::new(),
            index: None,
            next_index: 0,
            cursor: 0,
            alive: true,
        }
    }

    #[inline]
    fn ensure_index(&mut self) {
        if self.index.is_none() && self.entries.len() >= 32 {
            let mut map = HashMap::with_capacity(self.entries.len() * 2);
            for (i, (k, _)) in self.entries.iter().enumerate() {
                map.insert(k.clone(), i);
            }
            self.index = Some(map);
        }
    }

    pub fn get(&self, key: &ArrKey) -> Option<&Val> {
        if let Some(ref map) = self.index {
            map.get(key).map(|&i| &self.entries[i].1)
        } else {
            self.entries.iter().find(|(k, _)| k == key).map(|(_, v)| v)
        }
    }

    pub fn get_mut(&mut self, key: &ArrKey) -> Option<&mut Val> {
        if let Some(ref map) = self.index {
            let idx = *map.get(key)?;
            Some(&mut self.entries[idx].1)
        } else {
            self.entries.iter_mut().find(|(k, _)| k == key).map(|(_, v)| v)
        }
    }

    pub fn set(&mut self, key: ArrKey, val: Val) {
        if let ArrKey::Int(i) = key {
            if i >= self.next_index {
                self.next_index = i.saturating_add(1);
            }
        }
        self.ensure_index();
        if let Some(ref mut map) = self.index {
            if let Some(&idx) = map.get(&key) {
                self.entries[idx].1 = val;
            } else {
                let idx = self.entries.len();
                self.entries.push((key.clone(), val));
                map.insert(key, idx);
            }
        } else if let Some((_, slot)) = self.entries.iter_mut().find(|(k, _)| *k == key) {
            *slot = val;
        } else {
            self.entries.push((key, val));
        }
    }

    pub fn append(&mut self, val: Val) -> Result<(), &'static str> {
        let append_key = ArrKey::Int(self.next_index);
        if self.next_index == i64::MAX && self.get(&append_key).is_some() {
            return Err("Cannot add element to the array as the next element is already occupied");
        }
        let idx = self.next_index;
        self.next_index = idx.saturating_add(1);
        self.ensure_index();
        let pos = self.entries.len();
        let k = ArrKey::Int(idx);
        if let Some(ref mut map) = self.index {
            map.insert(k.clone(), pos);
        }
        self.entries.push((k, val));
        Ok(())
    }

    pub fn remove(&mut self, key: &ArrKey) {
        if let Some(pos) = if let Some(ref map) = self.index {
            map.get(key).copied()
        } else {
            self.entries.iter().position(|(k, _)| k == key)
        } {
            self.entries.remove(pos);
            self.index = None;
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
pub struct LazyState {
    pub initializer: Val,
    pub lazy_props: HashSet<String>,
    pub initialized: bool,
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
    ReflectionClass {
        target_class: String,
    },
    ReflectionProperty {
        target_class: String,
        prop_name: String,
    },
    Generator {
        chunk_id: usize,
        pc: usize,
        locals: HashMap<String, Val>,
        current_key: Val,
        current_val: Val,
        next_int_key: i64,
        started: bool,
        finished: bool,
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
    pub prop_index: Option<HashMap<String, usize>>,
    /// Ancestor private shadowed properties keyed by `(declaring_class_lower, prop_name)`.
    pub private_props: HashMap<(String, String), Val>,
    /// Declared properties currently in `unset` / uninitialized state.
    pub unset_props: HashSet<String>,
    pub lazy: Option<LazyState>,
    pub payload: NativePayload,
    pub destructor_called: bool,
    pub alive: bool,
}

impl HeapObject {
    #[inline]
    pub fn get_prop(&self, name: &str) -> Option<&Val> {
        if let Some(ref map) = self.prop_index {
            map.get(name).map(|&i| &self.props[i].1)
        } else {
            self.props.iter().find(|(k, _)| k == name).map(|(_, v)| v)
        }
    }

    pub fn set_prop(&mut self, name: String, val: Val) {
        if self.prop_index.is_none() && self.props.len() >= 32 {
            let mut map = HashMap::with_capacity(self.props.len() * 2);
            for (i, (k, _)) in self.props.iter().enumerate() {
                map.insert(k.clone(), i);
            }
            self.prop_index = Some(map);
        }
        if let Some(ref mut map) = self.prop_index {
            if let Some(&idx) = map.get(&name) {
                self.props[idx].1 = val;
            } else {
                let idx = self.props.len();
                self.props.push((name.clone(), val));
                map.insert(name, idx);
            }
        } else if let Some((_, slot)) = self.props.iter_mut().find(|(k, _)| k == &name) {
            *slot = val;
        } else {
            self.props.push((name, val));
        }
    }
}

#[derive(Debug, Clone)]
pub struct ResourceSlot {
    pub kind: String,
    pub buffer: Vec<u8>,
    pub cursor: usize,
    pub closed: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum GcRoot {
    Obj(ObjId),
    Arr(ArrId),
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
    pub has_weak_containers: bool,
    pub gc_enabled: bool,
    pub gc_runs: usize,
    pub gc_collected: usize,
    pub alive_objects: usize,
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
            has_weak_containers: false,
            gc_enabled: true,
            gc_runs: 0,
            gc_collected: 0,
            alive_objects: 0,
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
                index: None,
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
        if matches!(
            payload,
            NativePayload::WeakRef { .. } | NativePayload::WeakMap { .. }
        ) {
            self.has_weak_containers = true;
        }
        let obj = HeapObject {
            handle_id,
            class_name,
            props,
            prop_index: None,
            private_props: HashMap::new(),
            unset_props: HashSet::new(),
            lazy: None,
            payload,
            destructor_called: false,
            alive: true,
        };
        self.alive_objects += 1;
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

    fn push_object_children(&self, idx: usize, stack: &mut Vec<Val>) {
        for (_, pval) in &self.objects[idx].props {
            stack.push(pval.clone());
        }
        for pval in self.objects[idx].private_props.values() {
            stack.push(pval.clone());
        }
        if let Some(ref lz) = self.objects[idx].lazy {
            stack.push(lz.initializer.clone());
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
            NativePayload::Generator {
                locals,
                current_key,
                current_val,
                ..
            } => {
                for lv in locals.values() {
                    stack.push(lv.clone());
                }
                stack.push(current_key.clone());
                stack.push(current_val.clone());
            }
            // Note: WeakRef target and WeakMap keys are WEAK and must NOT mark targets!
            // However, WeakMap values for ALREADY reachable keys must be traced in the fixpoint pass below.
            NativePayload::WeakRef { .. }
            | NativePayload::WeakMap { .. }
            | NativePayload::ReflectionClass { .. }
            | NativePayload::ReflectionProperty { .. }
            | NativePayload::None => {}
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
                        self.push_object_children(idx, &mut stack);
                    }
                }
                _ => {}
            }
        }

        // Ephemeron fixpoint pass for WeakMap: if a WeakMap itself is marked and a key ObjId is marked,
        // its associated value becomes reachable.
        if self.has_weak_containers {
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
                            self.push_object_children(idx, &mut stack);
                        }
                    }
                    _ => {}
                }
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
        if self.has_weak_containers && !dead_obj_set.is_empty() {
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
                self.objects[idx].prop_index = None;
                self.objects[idx].private_props.clear();
                self.objects[idx].lazy = None;
                self.objects[idx].payload = NativePayload::None;
                self.alive_objects = self.alive_objects.saturating_sub(1);
                self.free_handle_ids.push(handle);
                self.free_obj_slots.push(oid);
                mem.free(64usize.saturating_add(prop_cnt.saturating_mul(32)));
                self.gc_collected += 1;
            }
        }

        pending_destructors
    }

    pub fn collect_possible_roots(
        &mut self,
        mem: &mut MemoryTracker,
        live_roots: &[Val],
        candidates: &[GcRoot],
        scan_all_if_empty: bool,
        has_destructor: impl Fn(&str) -> bool,
    ) -> (usize, Vec<ObjId>) {
        let mut mark_arr = vec![false; self.arrays.len()];
        let mut mark_obj = vec![false; self.objects.len()];
        let mut mark_ref = vec![false; self.refs.len()];
        let mut stack: Vec<Val> = live_roots.to_vec();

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
                        self.push_object_children(idx, &mut stack);
                    }
                }
                _ => {}
            }
        }

        if self.has_weak_containers {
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
                                self.push_object_children(idx, &mut stack);
                            }
                        }
                        _ => {}
                    }
                }
            }
        }

        #[derive(Clone, Copy, PartialEq, Eq, Hash)]
        enum DeadNode {
            Obj(ObjId),
            Arr(ArrId),
            Ref(RefId),
        }

        let mut dead_nodes: Vec<DeadNode> = Vec::new();
        let mut dead_idx: HashMap<DeadNode, usize> = HashMap::new();
        let mut walk_dead: Vec<Val> = Vec::new();
        if !candidates.is_empty() {
            for &c in candidates {
                match c {
                    GcRoot::Obj(oid) => walk_dead.push(Val::Obj(oid)),
                    GcRoot::Arr(aid) => walk_dead.push(Val::Array(aid)),
                }
            }
        } else if scan_all_if_empty {
            for idx in 0..self.objects.len() {
                if self.objects[idx].alive && !mark_obj[idx] {
                    walk_dead.push(Val::Obj(idx as ObjId));
                }
            }
            for idx in 0..self.arrays.len() {
                if self.arrays[idx].alive && !mark_arr[idx] {
                    walk_dead.push(Val::Array(idx as ArrId));
                }
            }
        }

        while let Some(v) = walk_dead.pop() {
            match v {
                Val::Obj(oid) => {
                    let idx = oid as usize;
                    if idx < self.objects.len() && self.objects[idx].alive && !mark_obj[idx] {
                        let dn = DeadNode::Obj(oid);
                        if !dead_idx.contains_key(&dn) {
                            let id = dead_nodes.len();
                            dead_nodes.push(dn);
                            dead_idx.insert(dn, id);
                            self.push_object_children(idx, &mut walk_dead);
                        }
                    }
                }
                Val::Array(aid) => {
                    let idx = aid as usize;
                    if idx < self.arrays.len() && self.arrays[idx].alive && !mark_arr[idx] {
                        let dn = DeadNode::Arr(aid);
                        if !dead_idx.contains_key(&dn) {
                            let id = dead_nodes.len();
                            dead_nodes.push(dn);
                            dead_idx.insert(dn, id);
                            for (_, ch) in &self.arrays[idx].entries {
                                walk_dead.push(ch.clone());
                            }
                        }
                    }
                }
                Val::Ref(rid) => {
                    let idx = rid as usize;
                    if idx < self.refs.len() && self.refs[idx].alive && !mark_ref[idx] {
                        let dn = DeadNode::Ref(rid);
                        if !dead_idx.contains_key(&dn) {
                            let id = dead_nodes.len();
                            dead_nodes.push(dn);
                            dead_idx.insert(dn, id);
                            walk_dead.push(self.refs[idx].value.clone());
                        }
                    }
                }
                _ => {}
            }
        }

        if dead_nodes.is_empty() {
            return (0, Vec::new());
        }

        // Two-way Kahn peeling (in_deg == 0 || out_deg == 0) to separate cyclic nodes vs non-cyclic leaves
        let n = dead_nodes.len();
        let mut out_edges: Vec<Vec<usize>> = vec![Vec::new(); n];
        let mut in_edges: Vec<Vec<usize>> = vec![Vec::new(); n];
        let mut in_deg: Vec<usize> = vec![0; n];
        let mut out_deg: Vec<usize> = vec![0; n];
        let mut child_buf: Vec<Val> = Vec::new();
        for (u, &dn) in dead_nodes.iter().enumerate() {
            child_buf.clear();
            match dn {
                DeadNode::Obj(oid) => self.push_object_children(oid as usize, &mut child_buf),
                DeadNode::Arr(aid) => {
                    for (_, ch) in &self.arrays[aid as usize].entries {
                        child_buf.push(ch.clone());
                    }
                }
                DeadNode::Ref(rid) => child_buf.push(self.refs[rid as usize].value.clone()),
            }
            for ch in &child_buf {
                let target = match *ch {
                    Val::Obj(oid) => dead_idx.get(&DeadNode::Obj(oid)).copied(),
                    Val::Array(aid) => dead_idx.get(&DeadNode::Arr(aid)).copied(),
                    Val::Ref(rid) => dead_idx.get(&DeadNode::Ref(rid)).copied(),
                    _ => None,
                };
                if let Some(v) = target {
                    out_edges[u].push(v);
                    in_edges[v].push(u);
                    out_deg[u] += 1;
                    in_deg[v] += 1;
                }
            }
        }

        let mut peeled = vec![false; n];
        let mut q: std::collections::VecDeque<usize> = std::collections::VecDeque::new();
        for u in 0..n {
            if in_deg[u] == 0 || out_deg[u] == 0 {
                q.push_back(u);
            }
        }
        while let Some(u) = q.pop_front() {
            if peeled[u] {
                continue;
            }
            peeled[u] = true;
            for &v in &out_edges[u] {
                in_deg[v] = in_deg[v].saturating_sub(1);
                if in_deg[v] == 0 && !peeled[v] {
                    q.push_back(v);
                }
            }
            for &p in &in_edges[u] {
                out_deg[p] = out_deg[p].saturating_sub(1);
                if out_deg[p] == 0 && !peeled[p] {
                    q.push_back(p);
                }
            }
        }

        let mut cyclic_count = 0usize;
        let mut pending_destructors = Vec::new();
        let mut dead_obj_set = HashSet::new();
        let mut dead_arr_ids = Vec::new();
        let mut dead_ref_ids = Vec::new();
        for (u, &dn) in dead_nodes.iter().enumerate() {
            match dn {
                DeadNode::Obj(oid) => {
                    if !peeled[u] {
                        cyclic_count += 1;
                    }
                    let idx = oid as usize;
                    if !self.objects[idx].destructor_called
                        && has_destructor(&self.objects[idx].class_name)
                    {
                        self.objects[idx].destructor_called = true;
                        pending_destructors.push(oid);
                    } else {
                        dead_obj_set.insert(oid);
                    }
                }
                DeadNode::Arr(aid) => {
                    if !peeled[u] {
                        cyclic_count += 1;
                    }
                    dead_arr_ids.push(aid);
                }
                DeadNode::Ref(rid) => {
                    dead_ref_ids.push(rid);
                }
            }
        }

        // Protect arrays/refs still directly referenced by pending destructors during their execution
        let mut dtor_protected_arr = HashSet::new();
        let mut dtor_protected_ref = HashSet::new();
        if !pending_destructors.is_empty() {
            let mut pstack: Vec<Val> = pending_destructors.iter().map(|&o| Val::Obj(o)).collect();
            let mut seen_pobj = HashSet::new();
            while let Some(v) = pstack.pop() {
                match v {
                    Val::Obj(o) => {
                        if seen_pobj.insert(o) {
                            self.push_object_children(o as usize, &mut pstack);
                        }
                    }
                    Val::Array(a) => {
                        if dtor_protected_arr.insert(a) {
                            for (_, ch) in &self.arrays[a as usize].entries {
                                pstack.push(ch.clone());
                            }
                        }
                    }
                    Val::Ref(r) => {
                        if dtor_protected_ref.insert(r) {
                            pstack.push(self.refs[r as usize].value.clone());
                        }
                    }
                    _ => {}
                }
            }
        }

        if self.has_weak_containers && !dead_obj_set.is_empty() {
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

        let mut immediate_dead_sorted: Vec<ObjId> = dead_obj_set.into_iter().collect();
        immediate_dead_sorted.sort_unstable();
        for oid in immediate_dead_sorted {
            let idx = oid as usize;
            let prop_cnt = self.objects[idx].props.len();
            let handle = self.objects[idx].handle_id;
            self.objects[idx].alive = false;
            self.objects[idx].props.clear();
            self.objects[idx].prop_index = None;
            self.objects[idx].private_props.clear();
            self.objects[idx].lazy = None;
            self.objects[idx].payload = NativePayload::None;
            self.alive_objects = self.alive_objects.saturating_sub(1);
            self.free_handle_ids.push(handle);
            self.free_obj_slots.push(oid);
            mem.free(64usize.saturating_add(prop_cnt.saturating_mul(32)));
        }

        for aid in dead_arr_ids {
            if dtor_protected_arr.contains(&aid) {
                continue;
            }
            let idx = aid as usize;
            if self.arrays[idx].alive {
                let ecnt = self.arrays[idx].entries.len();
                self.arrays[idx].alive = false;
                self.arrays[idx].entries.clear();
                self.arrays[idx].index = None;
                mem.free(56usize.saturating_add(ecnt.saturating_mul(32)));
            }
        }

        for rid in dead_ref_ids {
            if dtor_protected_ref.contains(&rid) {
                continue;
            }
            let idx = rid as usize;
            if self.refs[idx].alive {
                self.refs[idx].alive = false;
                self.refs[idx].value = Val::Null;
                mem.free(32);
            }
        }

        (cyclic_count, pending_destructors)
    }

    pub fn finalize_destructed_object(&mut self, mem: &mut MemoryTracker, oid: ObjId, count_collected: bool) {
        let idx = oid as usize;
        if idx < self.objects.len() && self.objects[idx].alive {
            // Invalidate any WeakRef/WeakMap holding this oid
            if self.has_weak_containers {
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
            }
            let prop_cnt = self.objects[idx].props.len();
            let handle = self.objects[idx].handle_id;
            self.objects[idx].alive = false;
            self.objects[idx].props.clear();
            self.objects[idx].prop_index = None;
            self.objects[idx].private_props.clear();
            self.objects[idx].lazy = None;
            self.objects[idx].payload = NativePayload::None;
            self.alive_objects = self.alive_objects.saturating_sub(1);
            self.free_handle_ids.push(handle);
            self.free_obj_slots.push(oid);
            mem.free(64usize.saturating_add(prop_cnt.saturating_mul(32)));
            if count_collected {
                self.gc_collected += 1;
            }
        }
    }
}
