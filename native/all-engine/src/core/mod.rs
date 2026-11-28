//! Shared ALL Core runtime primitives reusable across PHP and future languages.
//!
//! Houses runtime resource enforcement (`memory`), standard diagnostic severity
//! definitions (`DiagnosticLevel`), and bridge types for multi-language execution.

pub mod memory;

/// Standard PHP / ALL runtime diagnostic severity codes matching PHP 8.5 constants.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u32)]
pub enum DiagnosticLevel {
    Error = 1,
    Warning = 2,
    Parse = 4,
    Notice = 8,
    CoreError = 16,
    CoreWarning = 32,
    CompileError = 64,
    CompileWarning = 128,
    UserError = 256,
    UserWarning = 512,
    UserNotice = 1024,
    Deprecated = 8192,
    UserDeprecated = 16384,
}

impl DiagnosticLevel {
    #[inline]
    pub fn bit(self) -> u32 {
        self as u32
    }

    #[inline]
    pub fn label(self) -> &'static str {
        match self {
            DiagnosticLevel::Error | DiagnosticLevel::CoreError | DiagnosticLevel::UserError => "Fatal error",
            DiagnosticLevel::CompileError => "Compile error",
            DiagnosticLevel::Parse => "Parse error",
            DiagnosticLevel::Warning | DiagnosticLevel::CoreWarning | DiagnosticLevel::CompileWarning | DiagnosticLevel::UserWarning => "Warning",
            DiagnosticLevel::Notice | DiagnosticLevel::UserNotice => "Notice",
            DiagnosticLevel::Deprecated | DiagnosticLevel::UserDeprecated => "Deprecated",
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_core_memory_and_diagnostic_levels() {
        assert_eq!(DiagnosticLevel::Warning.bit(), 2);
        assert_eq!(DiagnosticLevel::Deprecated.bit(), 8192);
        assert_eq!(DiagnosticLevel::UserDeprecated.bit(), 16384);
        assert_eq!(memory::parse_php_quantity("64M"), 64 * 1024 * 1024);

        let mut tracker = memory::MemoryTracker::new(Some("2M"));
        assert!(tracker.try_alloc(512 * 1024).is_ok());
        assert!(tracker.try_alloc(3 * 1024 * 1024).is_err());
    }
}
