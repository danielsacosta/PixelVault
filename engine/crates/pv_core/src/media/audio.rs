//! Audio carrier (planned): phase + echo coding in the 2–6 kHz band.
//! See `spec/02-engine.md#audio`.

use crate::error::{Error, Result};

/// Placeholder until the audio carrier lands.
pub fn capacity_bits(_samples: usize, _sample_rate: u32) -> Result<usize> {
    Err(Error::Unsupported("audio carrier"))
}

#[cfg(test)]
mod tests {
    #[test]
    fn not_yet() {
        assert!(super::capacity_bits(44_100, 44_100).is_err());
    }
}
