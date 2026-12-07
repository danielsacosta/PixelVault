//! Video carrier (planned): image carrier applied to one of every three frames,
//! with the frame stream split across frames. See `spec/02-engine.md#video`.

use crate::error::{Error, Result};

/// Placeholder until the video carrier lands.
pub fn capacity_bits(_frames: usize, _width: u32, _height: u32) -> Result<usize> {
    Err(Error::Unsupported("video carrier"))
}

#[cfg(test)]
mod tests {
    #[test]
    fn not_yet() {
        assert!(super::capacity_bits(300, 1280, 720).is_err());
    }
}
