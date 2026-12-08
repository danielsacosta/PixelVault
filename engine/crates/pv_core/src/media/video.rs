//! Video carrier: the image carrier ([`super::image`]) on the luminance (Y)
//! plane of 1 of every [`EVERY`] frames.
//!
//! The frame's bits are cut across carrier frames in order (frame 0, 3, 6…)
//! and joined again before Reed-Solomon. The encoder makes every carrier
//! frame a key frame (intra), which the codec keeps with the most care
//! (see the `pv_video` crate). Here everything is pure: planes in, planes out.

use super::image::{self, Luma};
use crate::error::{Error, Result};

/// One of every `EVERY` frames carries bits.
pub const EVERY: usize = 3;

/// The luminance plane of a decoded frame (8-bit, row-major).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Plane {
    pub width: usize,
    pub height: usize,
    pub y: Vec<u8>,
}

impl Plane {
    pub fn new(width: usize, height: usize, y: Vec<u8>) -> Result<Self> {
        if width == 0 || height == 0 || y.len() != width * height {
            return Err(Error::InvalidInput("plane does not match dimensions"));
        }
        Ok(Self { width, height, y })
    }
}

impl Luma for Plane {
    fn width(&self) -> usize {
        self.width
    }

    fn height(&self) -> usize {
        self.height
    }

    fn luma(&self, x: usize, y: usize) -> f32 {
        self.y[y * self.width + x] as f32
    }

    fn nudge(&mut self, x: usize, y: usize, d: f32) {
        let p = &mut self.y[y * self.width + x];
        *p = (*p as f32 + d).round().clamp(0.0, 255.0) as u8;
    }
}

/// Frames that carry bits out of `frames`.
pub fn carriers(frames: usize) -> usize {
    frames.div_ceil(EVERY)
}

/// Bits a clip of `frames` frames of `w`×`h` holds.
pub fn capacity_bits(frames: usize, w: usize, h: usize) -> usize {
    carriers(frames) * (w / 8) * (h / 8)
}

/// Writes `bits` across the carrier frames. The caller checks capacity.
pub fn embed(frames: &mut [Plane], bits: &[u8]) {
    let mut rest = bits;
    for plane in frames.iter_mut().step_by(EVERY) {
        if rest.is_empty() {
            break;
        }
        let n = image::capacity_of(plane).min(rest.len());
        image::embed(plane, &rest[..n]);
        rest = &rest[n..];
    }
}

/// Reads the first `count` bits across the carrier frames.
pub fn extract(frames: &[Plane], count: usize) -> Vec<u8> {
    let mut out = Vec::with_capacity(count);
    for plane in frames.iter().step_by(EVERY) {
        if out.len() >= count {
            break;
        }
        let n = image::capacity_of(plane).min(count - out.len());
        out.extend(image::extract(plane, 0, n));
    }
    out
}

/// Number of carrier frames the first `bits` bits touch.
pub fn frames_touched(bits: usize, w: usize, h: usize) -> usize {
    let per = ((w / 8) * (h / 8)).max(1);
    bits.div_ceil(per)
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// A textured moving clip: `n` frames of `w`×`h`.
    pub fn clip(n: usize, w: usize, h: usize) -> Vec<Plane> {
        (0..n)
            .map(|f| {
                let y = (0..w * h)
                    .map(|i| {
                        let (x, y) = (i % w, i / w);
                        (60.0
                            + 80.0 * ((x + 2 * f) as f32 / w as f32)
                            + 40.0 * ((y as f32 / 9.0).sin())
                            + ((x * 7 + y * 13) % 17) as f32) as u8
                    })
                    .collect();
                Plane::new(w, h, y).unwrap()
            })
            .collect()
    }

    #[test]
    fn capacity_counts_one_frame_in_three() {
        assert_eq!(carriers(1), 1);
        assert_eq!(carriers(3), 1);
        assert_eq!(carriers(4), 2);
        assert_eq!(capacity_bits(7, 64, 48), 3 * 48);
        assert_eq!(frames_touched(49, 64, 48), 2);
    }

    #[test]
    fn bits_span_carrier_frames_and_skip_the_rest() {
        let mut frames = clip(7, 64, 48);
        let before = frames.clone();
        let bits: Vec<u8> = (0..90).map(|i| (i % 3 == 0) as u8).collect();
        embed(&mut frames, &bits);
        assert_eq!(extract(&frames, 90), bits);
        assert_ne!(frames[0], before[0]);
        assert_eq!(frames[1], before[1], "only 1 of every 3 frames changes");
        assert_ne!(frames[3], before[3]);
        assert_eq!(frames[6], before[6], "nothing left to write");
        embed(&mut frames, &[]);
    }

    #[test]
    fn plane_checks_dimensions() {
        assert!(Plane::new(4, 4, vec![0; 15]).is_err());
        assert!(Plane::new(0, 4, vec![]).is_err());
    }
}
