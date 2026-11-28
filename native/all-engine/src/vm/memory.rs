//! Configurable `memory_limit` and `max_execution_time` / `set_time_limit()` enforcement
//! for the ALL-owned PHP 8.5 runtime engine.

use std::time::{Duration, Instant};

/// Parse a PHP shorthand byte quantity such as `"128M"`, `"2M"`, `"512K"`, `"1G"`, `"-1"`, or `"1048576"`.
/// Follows PHP `zend_atol` / `zend_ini_parse_quantity` rules.
pub fn parse_php_quantity(raw: &str) -> i64 {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return 0;
    }
    if trimmed == "-1" {
        return -1;
    }
    let bytes = trimmed.as_bytes();
    let mut idx = 0usize;
    let mut neg = false;
    if bytes[0] == b'-' {
        neg = true;
        idx += 1;
    } else if bytes[0] == b'+' {
        idx += 1;
    }
    let mut val: i128 = 0;
    let mut saw_digit = false;
    while idx < bytes.len() && bytes[idx].is_ascii_digit() {
        saw_digit = true;
        val = val
            .saturating_mul(10)
            .saturating_add((bytes[idx] - b'0') as i128);
        idx += 1;
    }
    if !saw_digit {
        return 0;
    }
    while idx < bytes.len() && bytes[idx].is_ascii_whitespace() {
        idx += 1;
    }
    if idx < bytes.len() {
        let mult: i128 = match bytes[idx].to_ascii_lowercase() {
            b'k' => 1024,
            b'm' => 1024 * 1024,
            b'g' => 1024 * 1024 * 1024,
            b't' => 1024_i128 * 1024 * 1024 * 1024,
            _ => 1,
        };
        val = val.saturating_mul(mult);
    }
    if neg {
        val = -val;
    }
    if val < -1 {
        return -1;
    }
    if val > i64::MAX as i128 {
        i64::MAX
    } else {
        val as i64
    }
}

#[derive(Debug, Clone)]
pub struct MemoryExhaustedError {
    pub limit_bytes: usize,
    pub tried_bytes: usize,
}

impl MemoryExhaustedError {
    pub fn format_fatal(&self, file: &str, line: u32) -> String {
        format!(
            "\nFatal error: Allowed memory size of {} bytes exhausted (tried to allocate {} bytes) in {} on line {}\n",
            self.limit_bytes, self.tried_bytes, file, line
        )
    }
}

/// Tracks logical + heap allocations within a single PHP request execution.
#[derive(Debug, Clone)]
pub struct MemoryTracker {
    /// Base engine overhead modeled after Zend MM chunk baseline (~384 KiB)
    base_bytes: usize,
    live_bytes: usize,
    peak_bytes: usize,
    /// `None` means unlimited (`memory_limit = -1`).
    limit_bytes: Option<usize>,
}

impl MemoryTracker {
    pub const DEFAULT_LIMIT_BYTES: usize = 128 * 1024 * 1024; // PHP default 128M
    const BASE_OVERHEAD: usize = 393_216; // 384 KiB baseline

    pub fn new(initial_limit_ini: Option<&str>) -> Self {
        let limit_bytes = match initial_limit_ini {
            Some(s) => Self::limit_from_ini_str(s),
            None => Some(Self::DEFAULT_LIMIT_BYTES),
        };
        Self {
            base_bytes: Self::BASE_OVERHEAD,
            live_bytes: Self::BASE_OVERHEAD,
            peak_bytes: Self::BASE_OVERHEAD,
            limit_bytes,
        }
    }

    fn limit_from_ini_str(s: &str) -> Option<usize> {
        let q = parse_php_quantity(s);
        if q < 0 {
            None
        } else {
            Some(q as usize)
        }
    }

    /// Update `memory_limit` at runtime (`ini_set('memory_limit', ...)`).
    /// Returns `Err` if current usage already exceeds the requested new limit.
    pub fn set_limit_from_str(&mut self, s: &str) -> Result<(), MemoryExhaustedError> {
        let new_limit = Self::limit_from_ini_str(s);
        if let Some(lim) = new_limit {
            if self.live_bytes > lim {
                return Err(MemoryExhaustedError {
                    limit_bytes: lim,
                    tried_bytes: self.live_bytes.saturating_sub(lim).max(4096),
                });
            }
        }
        self.limit_bytes = new_limit;
        Ok(())
    }

    pub fn try_alloc(&mut self, bytes: usize) -> Result<(), MemoryExhaustedError> {
        if bytes == 0 {
            return Ok(());
        }
        // Account for Zend allocator alignment / header overhead (minimum 16-byte alignment)
        let aligned = (bytes + 15) & !15;
        let next = self.live_bytes.saturating_add(aligned);
        if let Some(lim) = self.limit_bytes {
            if next > lim {
                return Err(MemoryExhaustedError {
                    limit_bytes: lim,
                    tried_bytes: aligned.max(bytes),
                });
            }
        }
        self.live_bytes = next;
        if next > self.peak_bytes {
            self.peak_bytes = next;
        }
        Ok(())
    }

    pub fn free(&mut self, bytes: usize) {
        if bytes == 0 {
            return;
        }
        let aligned = (bytes + 15) & !15;
        self.live_bytes = self.live_bytes.saturating_sub(aligned).max(self.base_bytes);
    }

    pub fn usage(&self, real_usage: bool) -> usize {
        if real_usage {
            // Round up to 2 MiB Zend MM chunk granularity
            let chunk = 2 * 1024 * 1024;
            ((self.live_bytes + chunk - 1) / chunk).max(1) * chunk
        } else {
            self.live_bytes
        }
    }

    pub fn peak_usage(&self, real_usage: bool) -> usize {
        if real_usage {
            let chunk = 2 * 1024 * 1024;
            ((self.peak_bytes + chunk - 1) / chunk).max(1) * chunk
        } else {
            self.peak_bytes
        }
    }

    pub fn limit_bytes(&self) -> Option<usize> {
        self.limit_bytes
    }
}

#[derive(Debug, Clone)]
pub struct TimeLimitExceededError {
    pub seconds: u64,
}

impl TimeLimitExceededError {
    pub fn format_fatal(&self, file: &str, line: u32) -> String {
        let plural = if self.seconds == 1 { "" } else { "s" };
        format!(
            "\nFatal error: Maximum execution time of {} second{} exceeded in {} on line {}\n",
            self.seconds, plural, file, line
        )
    }
}

/// Enforces `max_execution_time` and `set_time_limit($seconds)` without artificial statement caps.
#[derive(Debug, Clone)]
pub struct TimeLimitTracker {
    deadline: Option<(Instant, u64)>,
    tick_counter: u32,
}

impl TimeLimitTracker {
    pub fn new(initial_max_execution_time: Option<&str>) -> Self {
        let mut tracker = Self {
            deadline: None,
            tick_counter: 0,
        };
        if let Some(s) = initial_max_execution_time {
            if let Ok(sec) = s.trim().parse::<i64>() {
                tracker.set_time_limit(sec);
            }
        }
        tracker
    }

    /// Resets the execution timer from now, matching PHP `set_time_limit(int $seconds)`.
    /// `seconds <= 0` means unlimited execution time (CLI default is `0`).
    pub fn set_time_limit(&mut self, seconds: i64) {
        if seconds <= 0 {
            self.deadline = None;
        } else {
            let sec = seconds as u64;
            let dur = Duration::from_secs(sec);
            self.deadline = Instant::now().checked_add(dur).map(|d| (d, sec));
        }
    }

    #[inline]
    pub fn poll(&mut self) -> Result<(), TimeLimitExceededError> {
        let Some((dl, sec)) = self.deadline else {
            return Ok(());
        };
        self.tick_counter = self.tick_counter.wrapping_add(1);
        if (self.tick_counter & 0x3FF) == 0 && Instant::now() >= dl {
            return Err(TimeLimitExceededError { seconds: sec });
        }
        Ok(())
    }

    pub fn check_now(&self) -> Result<(), TimeLimitExceededError> {
        if let Some((dl, sec)) = self.deadline {
            if Instant::now() >= dl {
                return Err(TimeLimitExceededError { seconds: sec });
            }
        }
        Ok(())
    }
}
