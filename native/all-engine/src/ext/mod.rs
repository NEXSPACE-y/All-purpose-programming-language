//! Modular PHP Extension Plugin Interface & Registry (`all_engine::ext`).
//!
//! Each PHP extension (e.g., `uri`, `standard`, `json`, `date`, `pcre`, `openssl`)
//! implements [`PhpExtension`] as an isolated submodule and registers into
//! [`ExtensionRegistry`].

pub mod uri;

use std::collections::HashMap;
use std::sync::Arc;

#[derive(Debug, Clone, PartialEq)]
pub enum ExtValue {
    Null,
    Bool(bool),
    Int(i64),
    Float(f64),
    Bytes(Vec<u8>),
    Array(Vec<(Option<String>, ExtValue)>),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ExtError {
    InvalidArgs(String),
    RuntimeWarning(String),
    FatalError(String),
    Unsupported(String),
}

/// Unified extension module contract for ALL-owned Rust PHP extensions.
pub trait PhpExtension: Send + Sync {
    fn name(&self) -> &'static str;
    fn version(&self) -> &'static str {
        "8.5.12"
    }
    fn functions(&self) -> &'static [&'static str];
    fn invoke(&self, fn_name: &str, args: &[ExtValue]) -> Result<ExtValue, ExtError>;
}

pub struct ExtensionRegistry {
    modules: HashMap<String, Arc<dyn PhpExtension>>,
    fn_index: HashMap<String, Arc<dyn PhpExtension>>,
}

impl ExtensionRegistry {
    pub fn new() -> Self {
        Self {
            modules: HashMap::new(),
            fn_index: HashMap::new(),
        }
    }

    pub fn with_default_builtins() -> Self {
        let mut reg = Self::new();
        reg.register(Arc::new(uri::UriExtension));
        reg
    }

    pub fn register(&mut self, ext: Arc<dyn PhpExtension>) {
        let mod_key = ext.name().to_ascii_lowercase();
        for &fn_name in ext.functions() {
            self.fn_index.insert(fn_name.to_ascii_lowercase(), Arc::clone(&ext));
        }
        self.modules.insert(mod_key, ext);
    }

    pub fn has_extension(&self, name: &str) -> bool {
        self.modules.contains_key(&name.to_ascii_lowercase())
    }

    pub fn has_function(&self, fn_name: &str) -> bool {
        self.fn_index.contains_key(&fn_name.to_ascii_lowercase())
    }

    pub fn loaded_extensions(&self) -> Vec<&'static str> {
        let mut out: Vec<&'static str> = self.modules.values().map(|m| m.name()).collect();
        out.sort_unstable();
        out
    }

    pub fn invoke(&self, fn_name: &str, args: &[ExtValue]) -> Result<ExtValue, ExtError> {
        let key = fn_name.to_ascii_lowercase();
        match self.fn_index.get(&key) {
            Some(ext) => ext.invoke(&key, args),
            None => Err(ExtError::Unsupported(format!(
                "Unregistered extension function: {}",
                fn_name
            ))),
        }
    }
}

impl Default for ExtensionRegistry {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_extension_registry_and_uri_dispatch() {
        let reg = ExtensionRegistry::with_default_builtins();
        assert!(reg.has_extension("URI"));
        assert!(reg.has_function("all_uri_parse_rfc3986"));
        assert_eq!(reg.loaded_extensions(), vec!["uri"]);

        let res = reg
            .invoke(
                "ALL_URI_PARSE_RFC3986",
                &[ExtValue::Bytes(b"https://example.com:8443/a/b?x=1#frag".to_vec())],
            )
            .expect("RFC3986 parse should succeed");

        match res {
            ExtValue::Array(items) => {
                let scheme = items.iter().find(|(k, _)| k.as_deref() == Some("scheme"));
                assert_eq!(
                    scheme,
                    Some(&(Some("scheme".to_string()), ExtValue::Bytes(b"https".to_vec())))
                );
            }
            other => panic!("Expected Array, got {:?}", other),
        }
    }
}
