//! PHP 8.5 `uri` extension adapter implementing [`crate::ext::PhpExtension`].

use crate::ext::{ExtError, ExtValue, PhpExtension};
use crate::ext_uri;

pub struct UriExtension;

impl PhpExtension for UriExtension {
    fn name(&self) -> &'static str {
        "uri"
    }

    fn functions(&self) -> &'static [&'static str] {
        &["all_uri_parse_rfc3986", "all_uri_parse_whatwg"]
    }

    fn invoke(&self, fn_name: &str, args: &[ExtValue]) -> Result<ExtValue, ExtError> {
        let uri_bytes = match args.first() {
            Some(ExtValue::Bytes(b)) => b,
            _ => {
                return Err(ExtError::InvalidArgs(
                    "Expected URI byte string argument #1".to_string(),
                ))
            }
        };
        let uri_str = std::str::from_utf8(uri_bytes)
            .map_err(|_| ExtError::InvalidArgs("URI must be valid UTF-8".to_string()))?;
        let base_str = match args.get(1) {
            Some(ExtValue::Bytes(b)) => Some(
                std::str::from_utf8(b)
                    .map_err(|_| ExtError::InvalidArgs("Base URI must be valid UTF-8".to_string()))?,
            ),
            Some(ExtValue::Null) | None => None,
            _ => {
                return Err(ExtError::InvalidArgs(
                    "Base URI argument #2 must be ?string".to_string(),
                ))
            }
        };

        match fn_name {
            "all_uri_parse_rfc3986" => {
                let base_parts = match base_str {
                    Some(bs) => Some(
                        ext_uri::parse_rfc3986(bs, None)
                            .map_err(ExtError::RuntimeWarning)?,
                    ),
                    None => None,
                };
                let parts = ext_uri::parse_rfc3986(uri_str, base_parts.as_ref())
                    .map_err(ExtError::RuntimeWarning)?;
                let opt_bytes = |v: Option<String>| match v {
                    Some(s) => ExtValue::Bytes(s.into_bytes()),
                    None => ExtValue::Null,
                };
                Ok(ExtValue::Array(vec![
                    (Some("scheme".to_string()), opt_bytes(parts.scheme)),
                    (Some("host".to_string()), opt_bytes(parts.raw_host)),
                    (
                        Some("port".to_string()),
                        parts.port.map(|p| ExtValue::Int(p as i64)).unwrap_or(ExtValue::Null),
                    ),
                    (Some("path".to_string()), ExtValue::Bytes(parts.raw_path.into_bytes())),
                    (Some("query".to_string()), opt_bytes(parts.raw_query)),
                    (Some("fragment".to_string()), opt_bytes(parts.raw_fragment)),
                ]))
            }
            "all_uri_parse_whatwg" => {
                let base_parts = match base_str {
                    Some(bs) => Some(ext_uri::parse_whatwg(bs, None).map_err(|errs| {
                        let msg = errs.first().map(|e| e.error_type).unwrap_or("InvalidUrlUnit");
                        ExtError::RuntimeWarning(msg.to_string())
                    })?),
                    None => None,
                };
                let w = ext_uri::parse_whatwg(uri_str, base_parts.as_ref()).map_err(|errs| {
                    let msg = errs
                        .iter()
                        .find(|e| e.failure)
                        .or_else(|| errs.first())
                        .map(|e| e.error_type)
                        .unwrap_or("InvalidUrlUnit");
                    ExtError::RuntimeWarning(msg.to_string())
                })?;
                Ok(ExtValue::Array(vec![
                    (Some("scheme".to_string()), ExtValue::Bytes(w.scheme.clone().into_bytes())),
                    (
                        Some("ascii_host".to_string()),
                        w.ascii_host
                            .clone()
                            .map(|h| ExtValue::Bytes(h.into_bytes()))
                            .unwrap_or(ExtValue::Null),
                    ),
                    (
                        Some("port".to_string()),
                        w.port.map(|p| ExtValue::Int(p as i64)).unwrap_or(ExtValue::Null),
                    ),
                    (Some("path".to_string()), ExtValue::Bytes(w.path.clone().into_bytes())),
                    (Some("ascii_str".to_string()), ExtValue::Bytes(w.serialize(false).into_bytes())),
                ]))
            }
            _ => Err(ExtError::Unsupported(format!("Unknown uri fn: {}", fn_name))),
        }
    }
}
