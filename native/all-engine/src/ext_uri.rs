//! Pure-Rust RFC 3986 URI & WHATWG URL + RFC 3492 Punycode (IDNA) Engine (`all_engine::ext_uri`)
//!
//! Backs PHP 8.5's bundled `uri` extension (`Uri\Rfc3986\Uri`, `Uri\WhatWg\Url`,
//! `Uri\WhatWg\UrlValidationError`, `Uri\WhatWg\UrlValidationErrorType`, etc.)
//! with zero external dependencies.

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Rfc3986Parts {
    pub scheme: Option<String>,
    pub raw_username: Option<String>,
    pub raw_password: Option<String>,
    pub has_password_colon: bool,
    pub raw_host: Option<String>,
    pub port: Option<u64>,
    pub has_empty_port: bool,
    pub raw_path: String,
    pub raw_query: Option<String>,
    pub raw_fragment: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WhatWgValidationError {
    pub context: String,
    pub error_type: &'static str,
    pub failure: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WhatWgUrlParts {
    pub scheme: String,
    pub username: String,
    pub password: String,
    pub ascii_host: Option<String>,
    pub unicode_host: Option<String>,
    pub port: Option<u16>,
    pub path: String,
    pub query: Option<String>,
    pub fragment: Option<String>,
    pub soft_errors: Vec<WhatWgValidationError>,
}

// ============================================================================
// 1. RFC 3492 Punycode / IDNA Domain Conversion
// ============================================================================

const PUNY_BASE: u32 = 36;
const PUNY_TMIN: u32 = 1;
const PUNY_TMAX: u32 = 26;
const PUNY_SKEW: u32 = 38;
const PUNY_DAMP: u32 = 700;
const PUNY_INITIAL_BIAS: u32 = 72;
const PUNY_INITIAL_N: u32 = 0x80;

fn puny_adapt(mut delta: u32, numpoints: u32, firsttime: bool) -> u32 {
    delta = if firsttime { delta / PUNY_DAMP } else { delta >> 1 };
    delta += delta / numpoints;
    let mut k = 0;
    while delta > ((PUNY_BASE - PUNY_TMIN) * PUNY_TMAX) / 2 {
        delta /= PUNY_BASE - PUNY_TMIN;
        k += PUNY_BASE;
    }
    k + (((PUNY_BASE - PUNY_TMIN + 1) * delta) / (delta + PUNY_SKEW))
}

fn punycode_encode_label(input: &str) -> Option<String> {
    let chars: Vec<u32> = input.chars().map(|c| c as u32).collect();
    let mut n = PUNY_INITIAL_N;
    let mut delta: u32 = 0;
    let mut bias = PUNY_INITIAL_BIAS;
    let mut out = String::new();
    for &cp in &chars {
        if cp < 0x80 {
            out.push(cp as u8 as char);
        }
    }
    let b = out.len() as u32;
    let mut h = b;
    if b > 0 {
        out.push('-');
    }
    let total = chars.len() as u32;
    while h < total {
        let m = chars.iter().copied().filter(|&c| c >= n).min()?;
        delta = delta.checked_add((m - n).checked_mul(h + 1)?)?;
        n = m;
        for &c in &chars {
            if c < n {
                delta = delta.checked_add(1)?;
            }
            if c == n {
                let mut q = delta;
                let mut k = PUNY_BASE;
                loop {
                    let t = if k <= bias {
                        PUNY_TMIN
                    } else if k >= bias + PUNY_TMAX {
                        PUNY_TMAX
                    } else {
                        k - bias
                    };
                    if q < t {
                        break;
                    }
                    let digit = t + ((q - t) % (PUNY_BASE - t));
                    out.push(encode_puny_digit(digit));
                    q = (q - t) / (PUNY_BASE - t);
                    k += PUNY_BASE;
                }
                out.push(encode_puny_digit(q));
                bias = puny_adapt(delta, h + 1, h == b);
                delta = 0;
                h += 1;
            }
        }
        delta += 1;
        n += 1;
    }
    Some(format!("xn--{}", out))
}

fn encode_puny_digit(d: u32) -> char {
    if d < 26 {
        (b'a' + d as u8) as char
    } else {
        (b'0' + (d - 26) as u8) as char
    }
}

fn decode_puny_digit(b: u8) -> Option<u32> {
    match b {
        b'a'..=b'z' => Some((b - b'a') as u32),
        b'A'..=b'Z' => Some((b - b'A') as u32),
        b'0'..=b'9' => Some(26 + (b - b'0') as u32),
        _ => None,
    }
}

fn punycode_decode_label(encoded: &str) -> Option<String> {
    let body = encoded
        .strip_prefix("xn--")
        .or_else(|| encoded.strip_prefix("XN--"))?;
    let mut output: Vec<char> = Vec::new();
    let delim_pos = body.rfind('-');
    let code_bytes = if let Some(pos) = delim_pos {
        for ch in body[..pos].chars() {
            if !ch.is_ascii() {
                return None;
            }
            output.push(ch.to_ascii_lowercase());
        }
        &body.as_bytes()[pos + 1..]
    } else {
        body.as_bytes()
    };

    let mut n = PUNY_INITIAL_N;
    let mut i: u32 = 0;
    let mut bias = PUNY_INITIAL_BIAS;
    let mut idx = 0usize;
    while idx < code_bytes.len() {
        let oldi = i;
        let mut w: u32 = 1;
        let mut k = PUNY_BASE;
        loop {
            if idx >= code_bytes.len() {
                return None;
            }
            let digit = decode_puny_digit(code_bytes[idx])?;
            idx += 1;
            i = i.checked_add(digit.checked_mul(w)?)?;
            let t = if k <= bias {
                PUNY_TMIN
            } else if k >= bias + PUNY_TMAX {
                PUNY_TMAX
            } else {
                k - bias
            };
            if digit < t {
                break;
            }
            w = w.checked_mul(PUNY_BASE - t)?;
            k += PUNY_BASE;
        }
        let out_len = (output.len() as u32) + 1;
        bias = puny_adapt(i - oldi, out_len, oldi == 0);
        n = n.checked_add(i / out_len)?;
        i %= out_len;
        let ch = char::from_u32(n)?;
        output.insert(i as usize, ch);
        i += 1;
    }
    Some(output.into_iter().collect())
}

fn parse_whatwg_ipv4_number(part: &str) -> Result<u64, &'static str> {
    if part.is_empty() {
        return Err("empty");
    }
    let (radix, body) = if let Some(rest) = part.strip_prefix("0x").or_else(|| part.strip_prefix("0X")) {
        (16u32, rest)
    } else if part.len() > 1 && part.starts_with('0') {
        (8u32, &part[1..])
    } else {
        (10u32, part)
    };
    if body.is_empty() {
        return if radix == 16 { Ok(0) } else { Err("invalid") };
    }
    u64::from_str_radix(body, radix).map_err(|_| "invalid")
}

fn try_parse_whatwg_ipv4(ascii_domain: &str) -> Option<Result<String, &'static str>> {
    let mut parts: Vec<&str> = ascii_domain.split('.').collect();
    if parts.last() == Some(&"") && parts.len() > 1 {
        parts.pop();
    }
    if parts.is_empty() || parts.len() > 4 {
        if parts.len() > 4 && parts.iter().all(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_hexdigit() || b == b'x' || b == b'X')) {
            return Some(Err("Ipv4TooManyParts"));
        }
        return None;
    }
    // In WHATWG URL, if the last label starts with an ASCII digit or `0x` / is numeric, treat as IPv4!
    let last = parts[parts.len() - 1];
    let looks_ipv4_last = parse_whatwg_ipv4_number(last).is_ok()
        || (last.starts_with("0x") || last.starts_with("0X"));
    if !looks_ipv4_last {
        return None;
    }
    let mut nums = Vec::with_capacity(parts.len());
    for p in &parts {
        if p.is_empty() {
            return Some(Err("Ipv4EmptyPart"));
        }
        match parse_whatwg_ipv4_number(p) {
            Ok(v) => nums.push(v),
            Err(_) => return None,
        }
    }
    for &n in &nums[..nums.len() - 1] {
        if n > 255 {
            return Some(Err("Ipv4OutOfRangePart"));
        }
    }
    let max_last = 256u64.pow((5 - nums.len()) as u32);
    let last_val = nums[nums.len() - 1];
    if last_val >= max_last {
        return Some(Err("Ipv4OutOfRangePart"));
    }
    let mut ipv4 = last_val;
    for (idx, &n) in nums[..nums.len() - 1].iter().enumerate() {
        ipv4 += n * 256u64.pow((3 - idx) as u32);
    }
    let b0 = (ipv4 >> 24) & 0xFF;
    let b1 = (ipv4 >> 16) & 0xFF;
    let b2 = (ipv4 >> 8) & 0xFF;
    let b3 = ipv4 & 0xFF;
    Some(Ok(format!("{}.{}.{}.{}", b0, b1, b2, b3)))
}

pub fn parse_and_format_ipv6(bracketed: &str) -> Result<String, &'static str> {
    let inner = bracketed
        .strip_prefix('[')
        .and_then(|s| s.strip_suffix(']'))
        .ok_or("Ipv6Unclosed")?;
    if inner.is_empty() {
        return Err("Ipv6TooFewPieces");
    }
    if inner.starts_with(':') && !inner.starts_with("::") {
        return Err("Ipv6InvalidCompression");
    }
    if inner.ends_with(':') && !inner.ends_with("::") {
        return Err("Ipv6InvalidCompression");
    }
    let halves: Vec<&str> = inner.split("::").collect();
    if halves.len() > 2 {
        return Err("Ipv6MultipleCompression");
    }
    let parse_side = |s: &str| -> Result<Vec<u16>, &'static str> {
        if s.is_empty() {
            return Ok(Vec::new());
        }
        let mut out = Vec::new();
        let segs: Vec<&str> = s.split(':').collect();
        for (i, seg) in segs.iter().enumerate() {
            if i + 1 == segs.len() && seg.contains('.') {
                let first_part = seg.split('.').next().unwrap_or("");
                if first_part.is_empty() || !first_part.bytes().all(|b| b.is_ascii_digit()) {
                    return Err("Ipv6InvalidCodePoint");
                }
                let v4: Vec<&str> = seg.split('.').collect();
                if v4.len() < 4 {
                    return Err("Ipv4InIpv6TooFewParts");
                }
                if v4.len() > 4 {
                    return Err("Ipv4InIpv6TooManyPieces");
                }
                let mut octs = [0u8; 4];
                for (oi, os) in v4.iter().enumerate() {
                    if os.is_empty() || (os.len() > 1 && os.starts_with('0')) || !os.bytes().all(|b| b.is_ascii_digit()) {
                        return Err("Ipv4InIpv6InvalidCodePoint");
                    }
                    let ov: u16 = os.parse().map_err(|_| "Ipv4InIpv6OutOfRangePart")?;
                    if ov > 255 {
                        return Err("Ipv4InIpv6OutOfRangePart");
                    }
                    octs[oi] = ov as u8;
                }
                out.push(((octs[0] as u16) << 8) | (octs[1] as u16));
                out.push(((octs[2] as u16) << 8) | (octs[3] as u16));
            } else {
                if seg.is_empty() || seg.len() > 4 || !seg.bytes().all(|b| b.is_ascii_hexdigit()) {
                    return Err("Ipv6InvalidCodePoint");
                }
                let v = u16::from_str_radix(seg, 16).map_err(|_| "Ipv6InvalidCodePoint")?;
                out.push(v);
            }
        }
        Ok(out)
    };
    let mut pieces = [0u16; 8];
    if halves.len() == 2 {
        let left = parse_side(halves[0])?;
        let right = parse_side(halves[1])?;
        if left.len() + right.len() >= 8 {
            return Err("Ipv6TooManyPieces");
        }
        for (i, &v) in left.iter().enumerate() {
            pieces[i] = v;
        }
        let r_start = 8 - right.len();
        for (i, &v) in right.iter().enumerate() {
            pieces[r_start + i] = v;
        }
    } else {
        let full = parse_side(halves[0])?;
        if full.len() < 8 {
            return Err("Ipv6TooFewPieces");
        }
        if full.len() > 8 {
            return Err("Ipv6TooManyPieces");
        }
        for (i, &v) in full.iter().enumerate() {
            pieces[i] = v;
        }
    }
    // RFC 5952 longest zero run (>= 2)
    let mut best_start: Option<usize> = None;
    let mut best_len = 0usize;
    let mut i = 0usize;
    while i < 8 {
        if pieces[i] == 0 {
            let mut j = i;
            while j < 8 && pieces[j] == 0 {
                j += 1;
            }
            let len = j - i;
            if len >= 2 && len > best_len {
                best_len = len;
                best_start = Some(i);
            }
            i = j;
        } else {
            i += 1;
        }
    }
    let mut out = String::from("[");
    let mut idx = 0usize;
    let mut ignore0 = false;
    while idx < 8 {
        if best_start == Some(idx) {
            out.push_str("::");
            idx += best_len;
            ignore0 = true;
            continue;
        }
        if idx > 0 && !ignore0 {
            out.push(':');
        }
        ignore0 = false;
        out.push_str(&format!("{:x}", pieces[idx]));
        idx += 1;
    }
    out.push(']');
    Ok(out)
}

pub fn domain_to_ascii(domain: &str) -> Result<(String, String), &'static str> {
    if domain.is_empty() {
        return Ok((String::new(), String::new()));
    }
    let mut mapped_dom = String::with_capacity(domain.len());
    for ch in domain.chars() {
        match ch {
            '\u{3002}' | '\u{FF0E}' | '\u{FF61}' => mapped_dom.push('.'),
            '\u{FF01}'..='\u{FF5E}' => {
                if let Some(ac) = char::from_u32((ch as u32) - 0xFEE0) {
                    mapped_dom.push(ac);
                } else {
                    mapped_dom.push(ch);
                }
            }
            _ => mapped_dom.push(ch),
        }
    }
    let mut ascii_labels = Vec::new();
    let mut unicode_labels = Vec::new();
    for raw_label in mapped_dom.split('.') {
        if raw_label.is_empty() {
            ascii_labels.push(String::new());
            unicode_labels.push(String::new());
            continue;
        }
        let lower: String = raw_label.chars().flat_map(|c| c.to_lowercase()).collect();
        for ch in lower.chars() {
            if ch <= '\x1F'
                || matches!(
                    ch,
                    ' ' | '#' | '%' | '/' | ':' | '<' | '>' | '?' | '@' | '[' | '\\' | ']' | '^' | '|' | '\x7F'
                )
            {
                return Err("DomainInvalidCodePoint");
            }
        }
        if lower.is_ascii() {
            if lower.starts_with("xn--") {
                let uni = punycode_decode_label(&lower).ok_or("DomainToAscii")?;
                ascii_labels.push(lower);
                unicode_labels.push(uni);
            } else {
                ascii_labels.push(lower.clone());
                unicode_labels.push(lower);
            }
        } else {
            let asc = punycode_encode_label(&lower).ok_or("DomainToAscii")?;
            ascii_labels.push(asc);
            unicode_labels.push(lower);
        }
    }
    let asc_joined = ascii_labels.join(".");
    if let Some(v4_res) = try_parse_whatwg_ipv4(&asc_joined) {
        let ip = v4_res?;
        return Ok((ip.clone(), ip));
    }
    Ok((asc_joined, unicode_labels.join(".")))
}

// ============================================================================
// 2. Percent-Encoding & Dot-Segment Removal Helpers
// ============================================================================

pub fn percent_decode_str(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0usize;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let (Some(h), Some(l)) = (hex_val(bytes[i + 1]), hex_val(bytes[i + 2])) {
                out.push((h << 4) | l);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// Normalize RFC 3986 unreserved percent-encodings (`%41` -> `A`, `%7e` -> `~`, uppercasing remaining hex).
pub fn normalize_rfc3986_pct(s: &str, lower_ascii: bool) -> String {
    let bytes = s.as_bytes();
    let mut out = String::with_capacity(bytes.len());
    let mut i = 0usize;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let (Some(h), Some(l)) = (hex_val(bytes[i + 1]), hex_val(bytes[i + 2])) {
                let decoded = (h << 4) | l;
                if is_rfc3986_unreserved(decoded) {
                    let ch = if lower_ascii {
                        (decoded as char).to_ascii_lowercase()
                    } else {
                        decoded as char
                    };
                    out.push(ch);
                } else {
                    out.push('%');
                    out.push((bytes[i + 1] as char).to_ascii_uppercase());
                    out.push((bytes[i + 2] as char).to_ascii_uppercase());
                }
                i += 3;
                continue;
            }
        }
        let ch = bytes[i] as char;
        out.push(if lower_ascii { ch.to_ascii_lowercase() } else { ch });
        i += 1;
    }
    out
}

fn hex_val(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(10 + b - b'a'),
        b'A'..=b'F' => Some(10 + b - b'A'),
        _ => None,
    }
}

#[inline]
fn is_rfc3986_unreserved(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'.' | b'_' | b'~')
}

#[inline]
fn is_rfc3986_sub_delim(b: u8) -> bool {
    matches!(
        b,
        b'!' | b'$' | b'&' | b'\'' | b'(' | b')' | b'*' | b'+' | b',' | b';' | b'='
    )
}

#[inline]
fn is_rfc3986_pchar_byte(b: u8) -> bool {
    is_rfc3986_unreserved(b) || is_rfc3986_sub_delim(b) || b == b':' || b == b'@'
}

fn validate_rfc3986_chars(s: &str, allow_extra: fn(u8) -> bool) -> bool {
    let bytes = s.as_bytes();
    let mut i = 0usize;
    while i < bytes.len() {
        let b = bytes[i];
        if !b.is_ascii() {
            return false;
        }
        if b == b'%' {
            if i + 2 >= bytes.len() || hex_val(bytes[i + 1]).is_none() || hex_val(bytes[i + 2]).is_none() {
                return false;
            }
            i += 3;
            continue;
        }
        if !allow_extra(b) {
            return false;
        }
        i += 1;
    }
    true
}

/// RFC 3986 §5.2.4 `remove_dot_segments`
pub fn remove_dot_segments(path: &str) -> String {
    let mut input = path.to_string();
    let mut output = String::new();
    while !input.is_empty() {
        if let Some(rest) = input.strip_prefix("../") {
            input = rest.to_string();
        } else if let Some(rest) = input.strip_prefix("./") {
            input = rest.to_string();
        } else if let Some(rest) = input.strip_prefix("/./") {
            input = format!("/{}", rest);
        } else if input == "/." {
            input = "/".to_string();
        } else if let Some(rest) = input.strip_prefix("/../") {
            input = format!("/{}", rest);
            if let Some(pos) = output.rfind('/') {
                output.truncate(pos);
            } else {
                output.clear();
            }
        } else if input == "/.." {
            input = "/".to_string();
            if let Some(pos) = output.rfind('/') {
                output.truncate(pos);
            } else {
                output.clear();
            }
        } else if input == "." || input == ".." {
            input.clear();
        } else {
            let next_slash = if input.starts_with('/') {
                input[1..].find('/').map(|p| p + 1)
            } else {
                input.find('/')
            };
            match next_slash {
                Some(pos) => {
                    output.push_str(&input[..pos]);
                    input = input[pos..].to_string();
                }
                None => {
                    output.push_str(&input);
                    input.clear();
                }
            }
        }
    }
    output
}

// ============================================================================
// 3. RFC 3986 Parser & Relative Resolution (`Uri\Rfc3986\Uri`)
// ============================================================================

pub fn parse_rfc3986(uri: &str, base: Option<&Rfc3986Parts>) -> Result<Rfc3986Parts, String> {
    if !uri.is_ascii() {
        return Err("URI contains invalid non-ASCII characters".into());
    }
    let mut rest = uri;
    // Extract fragment `#...`
    let raw_fragment = if let Some((before, frag)) = rest.split_once('#') {
        if !validate_rfc3986_chars(frag, |b| is_rfc3986_pchar_byte(b) || b == b'/' || b == b'?') {
            return Err("Invalid fragment characters".into());
        }
        rest = before;
        Some(frag.to_string())
    } else {
        None
    };

    // Extract query `?`
    let raw_query = if let Some((before, q)) = rest.split_once('?') {
        if !validate_rfc3986_chars(q, |b| is_rfc3986_pchar_byte(b) || b == b'/' || b == b'?') {
            return Err("Invalid query characters".into());
        }
        rest = before;
        Some(q.to_string())
    } else {
        None
    };

    // Extract optional scheme `ALPHA *( ALPHA / DIGIT / "+" / "-" / "." ) ":"`
    let mut scheme: Option<String> = None;
    if let Some((cand, after_colon)) = rest.split_once(':') {
        // Must not contain `/` before `:` (e.g. `/page:1` has no scheme, it's a path!)
        if !cand.is_empty()
            && !cand.contains('/')
            && cand.as_bytes()[0].is_ascii_alphabetic()
            && cand
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'+' | b'-' | b'.'))
        {
            scheme = Some(cand.to_string());
            rest = after_colon;
        }
    }

    // Authority `//...`
    let mut raw_username = None;
    let mut raw_password = None;
    let mut has_password_colon = false;
    let mut raw_host = None;
    let mut port = None;
    let mut has_empty_port = false;

    let raw_path = if let Some(after_slashes) = rest.strip_prefix("//") {
        let (auth, path_part) = match after_slashes.find('/') {
            Some(pos) => (&after_slashes[..pos], &after_slashes[pos..]),
            None => (after_slashes, ""),
        };
        let hostport = if let Some((uinfo, hp)) = auth.rsplit_once('@') {
            let (u, p_opt) = match uinfo.split_once(':') {
                Some((u, p)) => (u, Some(p)),
                None => (uinfo, None),
            };
            if !validate_rfc3986_chars(u, |b| is_rfc3986_unreserved(b) || is_rfc3986_sub_delim(b)) {
                return Err("Invalid username in authority".into());
            }
            if let Some(p) = p_opt {
                if !validate_rfc3986_chars(p, |b| is_rfc3986_unreserved(b) || is_rfc3986_sub_delim(b) || b == b':') {
                    return Err("Invalid password in authority".into());
                }
                raw_password = Some(p.to_string());
                has_password_colon = true;
            } else {
                raw_password = Some(String::new());
            }
            raw_username = Some(u.to_string());
            hp
        } else {
            auth
        };

        let (h_str, port_opt) = if hostport.starts_with('[') {
            let Some(close_bracket) = hostport.find(']') else {
                return Err("Unclosed IPv6 literal".into());
            };
            let h = &hostport[..=close_bracket];
            let tail = &hostport[close_bracket + 1..];
            if tail.is_empty() {
                (h, None)
            } else if let Some(p_str) = tail.strip_prefix(':') {
                (h, Some(p_str))
            } else {
                return Err("Invalid characters after IPv6 literal".into());
            }
        } else if let Some((h, p_str)) = hostport.rsplit_once(':') {
            (h, Some(p_str))
        } else {
            (hostport, None)
        };

        if h_str.starts_with('[') {
            let inner = &h_str[1..h_str.len() - 1];
            let is_ipvfuture = if let Some(after_v) = inner.strip_prefix('v').or_else(|| inner.strip_prefix('V')) {
                if let Some((ver, body)) = after_v.split_once('.') {
                    !ver.is_empty()
                        && !body.is_empty()
                        && ver.bytes().all(|b| b.is_ascii_hexdigit())
                        && body.bytes().all(|b| is_rfc3986_unreserved(b) || is_rfc3986_sub_delim(b) || b == b':')
                } else {
                    false
                }
            } else {
                false
            };
            if !is_ipvfuture && parse_and_format_ipv6(h_str).is_err() {
                return Err("Invalid IPv6 host".into());
            }
        } else if !validate_rfc3986_chars(h_str, |b| is_rfc3986_unreserved(b) || is_rfc3986_sub_delim(b)) {
            return Err("Invalid host characters".into());
        }
        raw_host = Some(h_str.to_string());

        if let Some(ps) = port_opt {
            if ps.is_empty() {
                has_empty_port = true;
            } else {
                if !ps.bytes().all(|b| b.is_ascii_digit()) {
                    return Err("Invalid port".into());
                }
                let pv: i64 = ps.parse().map_err(|_| "The port is out of range".to_string())?;
                port = Some(pv as u64);
            }
        }

        path_part.to_string()
    } else {
        // Relative-path reference with colon in first segment is invalid per RFC 3986 §4.2 (`192.168:80/foo` without scheme)
        if scheme.is_none() && !rest.starts_with('/') {
            let first_seg = rest.split('/').next().unwrap_or("");
            if first_seg.contains(':') {
                return Err("Relative path first segment cannot contain ':'".into());
            }
        }
        rest.to_string()
    };

    if !validate_rfc3986_chars(&raw_path, |b| is_rfc3986_pchar_byte(b) || b == b'/') {
        return Err("Invalid path characters".into());
    }

    let parsed = Rfc3986Parts {
        scheme,
        raw_username,
        raw_password,
        has_password_colon,
        raw_host,
        port,
        has_empty_port,
        raw_path,
        raw_query,
        raw_fragment,
    };

    if let Some(b) = base {
        resolve_rfc3986_against_base(b, &parsed)
    } else {
        Ok(parsed)
    }
}

pub fn resolve_rfc3986_against_base(
    base: &Rfc3986Parts,
    r: &Rfc3986Parts,
) -> Result<Rfc3986Parts, String> {
    if r.scheme.is_some() {
        return Ok(Rfc3986Parts {
            scheme: r.scheme.clone(),
            raw_username: r.raw_username.clone(),
            raw_password: r.raw_password.clone(),
            has_password_colon: r.has_password_colon,
            raw_host: r.raw_host.clone(),
            port: r.port,
            has_empty_port: r.has_empty_port,
            raw_path: remove_dot_segments(&r.raw_path),
            raw_query: r.raw_query.clone(),
            raw_fragment: r.raw_fragment.clone(),
        });
    }
    if base.scheme.is_none() {
        return Err("The specified base URI must be absolute".into());
    }
    if r.raw_host.is_some() {
        return Ok(Rfc3986Parts {
            scheme: base.scheme.clone(),
            raw_username: r.raw_username.clone(),
            raw_password: r.raw_password.clone(),
            has_password_colon: r.has_password_colon,
            raw_host: r.raw_host.clone(),
            port: r.port,
            has_empty_port: r.has_empty_port,
            raw_path: remove_dot_segments(&r.raw_path),
            raw_query: r.raw_query.clone(),
            raw_fragment: r.raw_fragment.clone(),
        });
    }
    let (target_path, target_query) = if r.raw_path.is_empty() {
        (
            base.raw_path.clone(),
            r.raw_query.clone().or_else(|| base.raw_query.clone()),
        )
    } else {
        let merged = if r.raw_path.starts_with('/') {
            remove_dot_segments(&r.raw_path)
        } else if base.raw_host.is_some() && base.raw_path.is_empty() {
            remove_dot_segments(&format!("/{}", r.raw_path))
        } else if let Some(idx) = base.raw_path.rfind('/') {
            remove_dot_segments(&format!("{}{}", &base.raw_path[..=idx], r.raw_path))
        } else {
            remove_dot_segments(&r.raw_path)
        };
        (merged, r.raw_query.clone())
    };

    Ok(Rfc3986Parts {
        scheme: base.scheme.clone(),
        raw_username: base.raw_username.clone(),
        raw_password: base.raw_password.clone(),
        has_password_colon: base.has_password_colon,
        raw_host: base.raw_host.clone(),
        port: base.port,
        has_empty_port: base.has_empty_port,
        raw_path: target_path,
        raw_query: target_query,
        raw_fragment: r.raw_fragment.clone(),
    })
}

impl Rfc3986Parts {
    pub fn normalized_scheme(&self) -> Option<String> {
        self.scheme.as_ref().map(|s| s.to_ascii_lowercase())
    }

    pub fn normalized_host(&self) -> Option<String> {
        self.raw_host.as_ref().map(|h| {
            if h.starts_with('[') && h.ends_with(']') {
                h.to_ascii_lowercase()
            } else {
                normalize_rfc3986_pct(h, true)
            }
        })
    }

    pub fn eq_host(&self) -> Option<String> {
        self.raw_host.as_ref().map(|h| {
            if h.starts_with('[') && h.ends_with(']') {
                let inner = &h[1..h.len() - 1];
                if inner.starts_with('v') || inner.starts_with('V') {
                    h.to_ascii_lowercase()
                } else {
                    parse_and_format_ipv6(h).unwrap_or_else(|_| h.to_ascii_lowercase())
                }
            } else {
                normalize_rfc3986_pct(h, true)
            }
        })
    }

    pub fn normalized_path(&self) -> String {
        let norm = normalize_rfc3986_pct(&self.raw_path, false);
        if self.scheme.is_some() || self.raw_host.is_some() {
            remove_dot_segments(&norm)
        } else {
            norm
        }
    }

    pub fn normalized_query(&self) -> Option<String> {
        self.raw_query.as_ref().map(|q| normalize_rfc3986_pct(q, false))
    }

    pub fn normalized_fragment(&self) -> Option<String> {
        self.raw_fragment.as_ref().map(|f| normalize_rfc3986_pct(f, false))
    }

    pub fn to_raw_string(&self) -> String {
        let mut s = String::new();
        if let Some(ref sc) = self.scheme {
            s.push_str(sc);
            s.push(':');
        }
        if let Some(ref h) = self.raw_host {
            s.push_str("//");
            if let Some(ref u) = self.raw_username {
                s.push_str(u);
                if let Some(ref p) = self.raw_password {
                    if !p.is_empty() || self.has_password_colon {
                        s.push(':');
                        s.push_str(p);
                    }
                }
                s.push('@');
            }
            s.push_str(h);
            if let Some(pt) = self.port {
                s.push(':');
                s.push_str(&pt.to_string());
            } else if self.has_empty_port {
                s.push(':');
            }
        }
        s.push_str(&self.raw_path);
        if let Some(ref q) = self.raw_query {
            s.push('?');
            s.push_str(q);
        }
        if let Some(ref f) = self.raw_fragment {
            s.push('#');
            s.push_str(f);
        }
        s
    }

    pub fn to_normalized_string(&self) -> String {
        self.format_normalized_with_host(self.normalized_host())
    }

    pub fn to_equals_string(&self) -> String {
        self.format_normalized_with_host(self.eq_host())
    }

    fn format_normalized_with_host(&self, host_opt: Option<String>) -> String {
        let mut s = String::new();
        if let Some(sc) = self.normalized_scheme() {
            s.push_str(&sc);
            s.push(':');
        }
        if let Some(h) = host_opt {
            s.push_str("//");
            if let Some(ref u) = self.raw_username {
                s.push_str(&normalize_rfc3986_pct(u, false));
                if let Some(ref p) = self.raw_password {
                    if !p.is_empty() || self.has_password_colon {
                        s.push(':');
                        s.push_str(&normalize_rfc3986_pct(p, false));
                    }
                }
                s.push('@');
            }
            s.push_str(&h);
            if let Some(pt) = self.port {
                s.push(':');
                s.push_str(&pt.to_string());
            } else if self.has_empty_port {
                s.push(':');
            }
        }
        s.push_str(&self.normalized_path());
        if let Some(q) = self.normalized_query() {
            s.push('?');
            s.push_str(&q);
        }
        if let Some(f) = self.normalized_fragment() {
            s.push('#');
            s.push_str(&f);
        }
        s
    }
}

// ============================================================================
// 4. WHATWG URL Parser & Serializer (`Uri\WhatWg\Url`)
// ============================================================================

fn special_default_port(scheme: &str) -> Option<Option<u16>> {
    match scheme {
        "http" | "ws" => Some(Some(80)),
        "https" | "wss" => Some(Some(443)),
        "ftp" => Some(Some(21)),
        "file" => Some(None),
        _ => None,
    }
}

fn whatwg_pct_encode(input: &str, encode_set: fn(u8) -> bool) -> String {
    let mut out = String::with_capacity(input.len());
    for &b in input.as_bytes() {
        if encode_set(b) {
            out.push_str(&format!("%{:02X}", b));
        } else {
            out.push(b as char);
        }
    }
    out
}

fn is_c0_or_non_ascii(b: u8) -> bool {
    b <= 0x1F || b > 0x7E
}

fn encode_userinfo_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b)
        || matches!(
            b,
            b' ' | b'"' | b'#' | b'<' | b'>' | b'?' | b'`' | b'{' | b'}' | b'/' | b':' | b';' | b'=' | b'@' | b'[' | b'\\' | b']' | b'^' | b'|'
        )
}

fn encode_path_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b) || matches!(b, b' ' | b'"' | b'#' | b'<' | b'>' | b'?' | b'^' | b'`' | b'{' | b'}')
}

fn encode_opaque_path_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b)
}

fn encode_query_special_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b) || matches!(b, b' ' | b'"' | b'#' | b'<' | b'>' | b'\'')
}

fn encode_query_nonspecial_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b) || matches!(b, b' ' | b'"' | b'#' | b'<' | b'>')
}

fn encode_fragment_byte(b: u8) -> bool {
    is_c0_or_non_ascii(b) || matches!(b, b' ' | b'"' | b'<' | b'>' | b'`')
}

pub fn parse_whatwg(
    raw_input: &str,
    base: Option<&WhatWgUrlParts>,
) -> Result<WhatWgUrlParts, Vec<WhatWgValidationError>> {
    match parse_whatwg_inner(raw_input, base) {
        Ok(mut w) => {
            w.soft_errors.reverse();
            Ok(w)
        }
        Err(mut errs) => {
            errs.reverse();
            Err(errs)
        }
    }
}

fn parse_whatwg_inner(
    raw_input: &str,
    base: Option<&WhatWgUrlParts>,
) -> Result<WhatWgUrlParts, Vec<WhatWgValidationError>> {
    let mut errors = Vec::new();
    // Trim leading/trailing C0 controls + space, and strip ASCII tab/newline
    let trim_start = raw_input.trim_start_matches(|c: char| c <= ' ');
    if trim_start.len() < raw_input.len() {
        errors.push(WhatWgValidationError {
            context: raw_input.to_string(),
            error_type: "InvalidUrlUnit",
            failure: false,
        });
    }
    let trimmed = trim_start.trim_end_matches(|c: char| c <= ' ');
    if trimmed.len() < trim_start.len() {
        let trail_pos = raw_input.len() - (trim_start.len() - trimmed.len());
        errors.push(WhatWgValidationError {
            context: raw_input[trail_pos..].to_string(),
            error_type: "InvalidUrlUnit",
            failure: false,
        });
    }
    let mut cleaned = String::with_capacity(trimmed.len());
    for (idx, ch) in trimmed.char_indices() {
        if matches!(ch, '\t' | '\r' | '\n') {
            errors.push(WhatWgValidationError {
                context: trimmed[idx..].to_string(),
                error_type: "InvalidUrlUnit",
                failure: false,
            });
        } else {
            cleaned.push(ch);
        }
    }

    if cleaned.is_empty() && base.is_none() {
        errors.push(WhatWgValidationError {
            context: String::new(),
            error_type: "MissingSchemeNonRelativeUrl",
            failure: true,
        });
        return Err(errors);
    }

    let mut rest = cleaned.as_str();
    let mut raw_frag: Option<&str> = None;
    let fragment = if let Some((before, frag)) = rest.split_once('#') {
        rest = before;
        raw_frag = Some(frag);
        Some(whatwg_pct_encode(frag, encode_fragment_byte))
    } else {
        None
    };

    // Detect scheme
    let mut scheme_opt: Option<String> = None;
    if let Some((cand, after_colon)) = rest.split_once(':') {
        if !cand.is_empty()
            && cand.as_bytes()[0].is_ascii_alphabetic()
            && cand
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'+' | b'-' | b'.'))
        {
            scheme_opt = Some(cand.to_ascii_lowercase());
            rest = after_colon;
        }
    }

    if scheme_opt.is_none() && base.is_none() {
        errors.push(WhatWgValidationError {
            context: cleaned.clone(),
            error_type: "MissingSchemeNonRelativeUrl",
            failure: true,
        });
        return Err(errors);
    }

    // Relative resolution when `scheme_opt.is_none()` and `base.is_some()`
    let scheme = match scheme_opt {
        Some(s) => s,
        None => {
            let b = base.unwrap();
            let is_special = special_default_port(&b.scheme).is_some();
            let query_enc = if is_special {
                encode_query_special_byte
            } else {
                encode_query_nonspecial_byte
            };
            let normalized_slashes = if is_special && rest.contains('\\') {
                errors.push(WhatWgValidationError {
                    context: rest.to_string(),
                    error_type: "InvalidReverseSoldius",
                    failure: false,
                });
                rest.replace('\\', "/")
            } else {
                rest.to_string()
            };
            let rel_rest = normalized_slashes.as_str();
            if rel_rest.starts_with("//") {
                let mut sub = parse_whatwg_inner(&format!("{}:{}", b.scheme, rel_rest), None)?;
                errors.extend(sub.soft_errors);
                sub.soft_errors = errors;
                return Ok(sub);
            }
            // Handle Windows drive letter in `file:` relative state (e.g. `c|/x`, `c:/x`)
            if b.scheme == "file" {
                let rb = rel_rest.as_bytes();
                if rb.len() >= 2
                    && rb[0].is_ascii_alphabetic()
                    && (rb[1] == b':' || rb[1] == b'|')
                    && (rb.len() == 2 || matches!(rb[2], b'/' | b'\\' | b'?' | b'#'))
                {
                    if rb[1] == b'|' {
                        errors.push(WhatWgValidationError {
                            context: rel_rest.to_string(),
                            error_type: "FileInvalidWindowsDriveLetter",
                            failure: false,
                        });
                        errors.push(WhatWgValidationError {
                            context: rel_rest[1..].to_string(),
                            error_type: "InvalidUrlUnit",
                            failure: false,
                        });
                    }
                    let (rel_path_raw, rel_query) = match rel_rest.split_once('?') {
                        Some((p, q)) => (p, Some(whatwg_pct_encode(q, query_enc))),
                        None => (rel_rest, None),
                    };
                    let mut normalized_drive = format!("/{}:{}", rel_path_raw.as_bytes()[0] as char, &rel_path_raw[2..]);
                    normalized_drive = remove_dot_segments(&whatwg_pct_encode(&normalized_drive, encode_path_byte));
                    return Ok(WhatWgUrlParts {
                        scheme: b.scheme.clone(),
                        username: b.username.clone(),
                        password: b.password.clone(),
                        ascii_host: b.ascii_host.clone(),
                        unicode_host: b.unicode_host.clone(),
                        port: b.port,
                        path: normalized_drive,
                        query: rel_query,
                        fragment,
                        soft_errors: errors,
                    });
                }
            }
            let (rel_path_raw, rel_query) = match rel_rest.split_once('?') {
                Some((p, q)) => (p, Some(whatwg_pct_encode(q, query_enc))),
                None => (rel_rest, None),
            };
            let final_path = if rel_path_raw.is_empty() {
                b.path.clone()
            } else if rel_path_raw.starts_with('/') {
                remove_dot_segments(&whatwg_pct_encode(rel_path_raw, encode_path_byte))
            } else {
                let enc_rel = whatwg_pct_encode(rel_path_raw, encode_path_byte);
                if let Some(pos) = b.path.rfind('/') {
                    remove_dot_segments(&format!("{}{}", &b.path[..=pos], enc_rel))
                } else {
                    remove_dot_segments(&format!("/{}", enc_rel))
                }
            };
            let final_query = if rel_path_raw.is_empty() && rel_query.is_none() {
                b.query.clone()
            } else {
                rel_query
            };
            return Ok(WhatWgUrlParts {
                scheme: b.scheme.clone(),
                username: b.username.clone(),
                password: b.password.clone(),
                ascii_host: b.ascii_host.clone(),
                unicode_host: b.unicode_host.clone(),
                port: b.port,
                path: final_path,
                query: final_query,
                fragment,
                soft_errors: errors,
            });
        }
    };

    let special = special_default_port(&scheme);
    let is_special = special.is_some();
    let query_enc = if is_special {
        encode_query_special_byte
    } else {
        encode_query_nonspecial_byte
    };

    let mut raw_q: Option<&str> = None;
    let query = if let Some((before, q)) = rest.split_once('?') {
        rest = before;
        raw_q = Some(q);
        Some(whatwg_pct_encode(q, query_enc))
    } else {
        None
    };

    let work_str = if is_special {
        if rest.contains('\\') {
            errors.push(WhatWgValidationError {
                context: rest.to_string(),
                error_type: "InvalidReverseSoldius",
                failure: false,
            });
            rest.replace('\\', "/")
        } else {
            rest.to_string()
        }
    } else {
        rest.to_string()
    };

    if is_special && scheme != "file" {
        let stripped = work_str.trim_start_matches('/');
        if !work_str.starts_with("//") {
            errors.push(WhatWgValidationError {
                context: work_str.clone(),
                error_type: "SpecialSchemeMissingFollowingSolidus",
                failure: false,
            });
        }
        let (auth, raw_p_slice, raw_p) = match stripped.find('/') {
            Some(pos) => (&stripped[..pos], &stripped[pos..], &stripped[pos..]),
            None => (stripped, "", "/"),
        };
        let mut username = String::new();
        let mut password = String::new();
        let hostport = if let Some((uinfo, hp)) = auth.rsplit_once('@') {
            let mut cred_ctx = format!("@{}", hp);
            cred_ctx.push_str(raw_p_slice);
            if let Some(q_orig) = raw_q {
                cred_ctx.push('?');
                cred_ctx.push_str(q_orig);
            }
            if let Some(f_orig) = raw_frag {
                cred_ctx.push('#');
                cred_ctx.push_str(f_orig);
            }
            errors.push(WhatWgValidationError {
                context: cred_ctx,
                error_type: "InvalidCredentials",
                failure: false,
            });
            match uinfo.split_once(':') {
                Some((u, p)) => {
                    username = whatwg_pct_encode(u, encode_userinfo_byte);
                    password = whatwg_pct_encode(p, encode_userinfo_byte);
                }
                None => {
                    username = whatwg_pct_encode(uinfo, encode_userinfo_byte);
                }
            }
            hp
        } else {
            auth
        };

        let (h_raw, port_raw) = if hostport.starts_with('[') {
            let Some(cb) = hostport.find(']') else {
                errors.push(WhatWgValidationError {
                    context: hostport.to_string(),
                    error_type: "Ipv6Unclosed",
                    failure: true,
                });
                return Err(errors);
            };
            let h = &hostport[..=cb];
            let tail = &hostport[cb + 1..];
            if tail.is_empty() {
                (h, None)
            } else if let Some(ps) = tail.strip_prefix(':') {
                (h, Some(ps))
            } else {
                errors.push(WhatWgValidationError {
                    context: tail.to_string(),
                    error_type: "PortInvalid",
                    failure: true,
                });
                return Err(errors);
            }
        } else if let Some((h, ps)) = hostport.rsplit_once(':') {
            (h, Some(ps))
        } else {
            (hostport, None)
        };

        if h_raw.is_empty() {
            errors.push(WhatWgValidationError {
                context: String::new(),
                error_type: "HostMissing",
                failure: true,
            });
            return Err(errors);
        }

        let (ascii_h, unicode_h) = if h_raw.starts_with('[') {
            match parse_and_format_ipv6(h_raw) {
                Ok(canon) => (canon.clone(), canon),
                Err(ek) => {
                    errors.push(WhatWgValidationError {
                        context: h_raw.to_string(),
                        error_type: ek,
                        failure: true,
                    });
                    return Err(errors);
                }
            }
        } else {
            let pct_decoded = percent_decode_str(h_raw);
            match domain_to_ascii(&pct_decoded) {
                Ok(pair) => pair,
                Err(err_kind) => {
                    errors.push(WhatWgValidationError {
                        context: h_raw.to_string(),
                        error_type: err_kind,
                        failure: true,
                    });
                    return Err(errors);
                }
            }
        };

        let mut port_val: Option<u16> = None;
        if let Some(ps) = port_raw {
            if !ps.is_empty() {
                if !ps.bytes().all(|b| b.is_ascii_digit()) {
                    let mut p_ctx = ps.to_string();
                    p_ctx.push_str(raw_p_slice);
                    if let Some(q_orig) = raw_q {
                        p_ctx.push('?');
                        p_ctx.push_str(q_orig);
                    }
                    if let Some(f_orig) = raw_frag {
                        p_ctx.push('#');
                        p_ctx.push_str(f_orig);
                    }
                    errors.push(WhatWgValidationError {
                        context: p_ctx,
                        error_type: "PortInvalid",
                        failure: true,
                    });
                    return Err(errors);
                }
                let pv: u32 = match ps.parse() {
                    Ok(v) if v <= 65535 => v,
                    _ => {
                        errors.push(WhatWgValidationError {
                            context: ps.to_string(),
                            error_type: "PortOutOfRange",
                            failure: true,
                        });
                        return Err(errors);
                    }
                };
                let def_port = special.flatten();
                if def_port != Some(pv as u16) {
                    port_val = Some(pv as u16);
                }
            }
        }

        let enc_path = whatwg_pct_encode(raw_p, encode_path_byte);
        let norm_path = remove_dot_segments(&enc_path);
        return Ok(WhatWgUrlParts {
            scheme,
            username,
            password,
            ascii_host: Some(ascii_h),
            unicode_host: Some(unicode_h),
            port: port_val,
            path: if norm_path.is_empty() { "/".into() } else { norm_path },
            query,
            fragment,
            soft_errors: errors,
        });
    }

    // Non-special or `file:` URLs
    if let Some(after_slashes) = work_str.strip_prefix("//") {
        let (auth, raw_p) = match after_slashes.find('/') {
            Some(pos) => (&after_slashes[..pos], &after_slashes[pos..]),
            None => (after_slashes, if scheme == "file" { "/" } else { "" }),
        };
        let mut username = String::new();
        let mut password = String::new();
        let hostport = if let Some((uinfo, hp)) = auth.rsplit_once('@') {
            match uinfo.split_once(':') {
                Some((u, p)) => {
                    username = whatwg_pct_encode(u, encode_userinfo_byte);
                    password = whatwg_pct_encode(p, encode_userinfo_byte);
                }
                None => {
                    username = whatwg_pct_encode(uinfo, encode_userinfo_byte);
                }
            }
            hp
        } else {
            auth
        };
        let (h_raw, port_raw) = if let Some((h, ps)) = hostport.rsplit_once(':') {
            if !h.contains('[') || hostport.ends_with(']') {
                if hostport.ends_with(']') { (hostport, None) } else { (h, Some(ps)) }
            } else {
                (h, Some(ps))
            }
        } else {
            (hostport, None)
        };
        let (ascii_h, unicode_h) = if h_raw.is_empty() {
            (String::new(), String::new())
        } else {
            match domain_to_ascii(&percent_decode_str(h_raw)) {
                Ok(pair) => pair,
                Err(ek) => {
                    errors.push(WhatWgValidationError {
                        context: h_raw.to_string(),
                        error_type: ek,
                        failure: true,
                    });
                    return Err(errors);
                }
            }
        };
        let mut port_val = None;
        if let Some(ps) = port_raw {
            if !ps.is_empty() {
                let pv: u32 = ps.parse().map_err(|_| {
                    vec![WhatWgValidationError {
                        context: ps.to_string(),
                        error_type: "PortInvalid",
                        failure: true,
                    }]
                })?;
                if pv > 65535 {
                    return Err(vec![WhatWgValidationError {
                        context: ps.to_string(),
                        error_type: "PortOutOfRange",
                        failure: true,
                    }]);
                }
                port_val = Some(pv as u16);
            }
        }
        let norm_path = remove_dot_segments(&whatwg_pct_encode(raw_p, encode_path_byte));
        Ok(WhatWgUrlParts {
            scheme,
            username,
            password,
            ascii_host: Some(ascii_h),
            unicode_host: Some(unicode_h),
            port: port_val,
            path: norm_path,
            query,
            fragment,
            soft_errors: errors,
        })
    } else {
        let mut norm_path = if work_str.starts_with('/') {
            remove_dot_segments(&whatwg_pct_encode(&work_str, encode_path_byte))
        } else {
            whatwg_pct_encode(&work_str, encode_opaque_path_byte)
        };
        if !work_str.starts_with('/') && (raw_q.is_some() || fragment.is_some()) && norm_path.ends_with(' ') {
            norm_path.pop();
            norm_path.push_str("%20");
        }
        Ok(WhatWgUrlParts {
            scheme,
            username: String::new(),
            password: String::new(),
            ascii_host: if work_str.starts_with('/') && is_special {
                Some(String::new())
            } else {
                None
            },
            unicode_host: if work_str.starts_with('/') && is_special {
                Some(String::new())
            } else {
                None
            },
            port: None,
            path: norm_path,
            query,
            fragment,
            soft_errors: errors,
        })
    }
}

impl WhatWgUrlParts {
    pub fn serialize(&self, unicode_host_mode: bool) -> String {
        let mut s = format!("{}:", self.scheme);
        let host_ref = if unicode_host_mode {
            self.unicode_host.as_ref()
        } else {
            self.ascii_host.as_ref()
        };
        if let Some(h) = host_ref {
            s.push_str("//");
            if !self.username.is_empty() || !self.password.is_empty() {
                s.push_str(&self.username);
                if !self.password.is_empty() {
                    s.push(':');
                    s.push_str(&self.password);
                }
                s.push('@');
            }
            if h.starts_with('[') {
                s.push_str(&h.to_ascii_lowercase());
            } else {
                s.push_str(h);
            }
            if let Some(pt) = self.port {
                s.push(':');
                s.push_str(&pt.to_string());
            }
        } else if !self.path.starts_with("//") && self.path.starts_with("/.") {
            s.push_str("/.");
        }
        s.push_str(&self.path);
        if let Some(ref q) = self.query {
            s.push('?');
            s.push_str(q);
        }
        if let Some(ref f) = self.fragment {
            s.push('#');
            s.push_str(f);
        }
        s
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_punycode_and_whatwg_003() {
        // Exact case from ext/uri/tests/003.phpt!
        let input = "http://username:password@héééostname:9090/gah/../path?arg=vaéue#anchor";
        assert!(parse_rfc3986(input, None).is_err());
        let w = parse_whatwg(input, None).expect("whatwg valid");
        assert_eq!(w.scheme, "http");
        assert_eq!(w.username, "username");
        assert_eq!(w.password, "password");
        assert_eq!(w.ascii_host.as_deref(), Some("xn--hostname-b1aaa"));
        assert_eq!(w.unicode_host.as_deref(), Some("héééostname"));
        assert_eq!(w.port, Some(9090));
        assert_eq!(w.path, "/path");
        assert_eq!(w.query.as_deref(), Some("arg=va%C3%A9ue"));
        assert_eq!(w.fragment.as_deref(), Some("anchor"));
    }

    #[test]
    fn test_rfc3986_special_cases() {
        let u1 = parse_rfc3986("//host123/", None).unwrap();
        assert_eq!(u1.scheme, None);
        assert_eq!(u1.raw_host.as_deref(), Some("host123"));
        assert_eq!(u1.raw_path, "/");

        let u2 = parse_rfc3986("///foo/", None).unwrap();
        assert_eq!(u2.raw_host.as_deref(), Some(""));
        assert_eq!(u2.raw_path, "/foo/");

        let u3 = parse_rfc3986("/page:1", None).unwrap();
        assert_eq!(u3.scheme, None);
        assert_eq!(u3.raw_host, None);
        assert_eq!(u3.raw_path, "/page:1");
        assert!(parse_whatwg("/page:1", None).is_err());
    }
}
