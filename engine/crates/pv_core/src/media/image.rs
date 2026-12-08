//! Image carrier: DCT-QIM on 8×8 luminance blocks.
//!
//! One bit per block. The bit is written into two mid-low frequency DCT
//! coefficients with Quantization Index Modulation (two interleaved lattices of
//! step [`STEP`]). JPEG re-compression moves coefficients less than `STEP / 4`
//! at usual qualities, so the bit survives; Reed-Solomon repairs the rest.
//! The luminance change is added equally to R, G and B, which keeps colour.
//! The same blocks work on the Y plane of a video frame ([`Luma`]).

use super::dct;
use super::RgbaImage;

/// QIM lattice step. Larger is more robust and more visible.
pub const STEP: f32 = 28.0;
const COEFFS: [(usize, usize); 2] = [(2, 1), (1, 2)];

/// Bits the image can hold (one per full 8×8 block).
pub fn capacity_bits(w: u32, h: u32) -> usize {
    (w as usize / 8) * (h as usize / 8)
}

/// A picture whose luminance can be read and nudged in 8×8 blocks: an RGBA
/// image, or the Y plane of a video frame.
pub trait Luma {
    fn width(&self) -> usize;
    fn height(&self) -> usize;
    /// Luminance of a pixel, 0–255.
    fn luma(&self, x: usize, y: usize) -> f32;
    /// Adds `d` to the luminance of a pixel (clamped).
    fn nudge(&mut self, x: usize, y: usize, d: f32);
}

impl Luma for RgbaImage {
    fn width(&self) -> usize {
        self.width as usize
    }

    fn height(&self) -> usize {
        self.height as usize
    }

    fn luma(&self, x: usize, y: usize) -> f32 {
        let p = &self.pixels[(y * self.width as usize + x) * 4..];
        0.299 * p[0] as f32 + 0.587 * p[1] as f32 + 0.114 * p[2] as f32
    }

    /// The same delta on R, G and B moves luminance by it and keeps the colour.
    fn nudge(&mut self, x: usize, y: usize, d: f32) {
        let i = (y * self.width as usize + x) * 4;
        for c in &mut self.pixels[i..i + 3] {
            *c = (*c as f32 + d).round().clamp(0.0, 255.0) as u8;
        }
    }
}

/// Bits a `w`×`h` picture can hold (one per full 8×8 block).
pub fn capacity_of(pic: &impl Luma) -> usize {
    (pic.width() / 8) * (pic.height() / 8)
}

fn block_luma(pic: &impl Luma, bx: usize, by: usize) -> [[f32; 8]; 8] {
    let mut b = [[0f32; 8]; 8];
    for (y, row) in b.iter_mut().enumerate() {
        for (x, v) in row.iter_mut().enumerate() {
            *v = pic.luma(bx * 8 + x, by * 8 + y) - 128.0;
        }
    }
    b
}

fn lattice(c: f32, bit: u8) -> f32 {
    let d = if bit == 1 { STEP / 4.0 } else { -STEP / 4.0 };
    STEP * ((c - d) / STEP).round() + d
}

/// Writes `bits` into the first blocks, in raster order. Caller checks capacity.
pub fn embed(pic: &mut impl Luma, bits: &[u8]) {
    let bw = pic.width() / 8;
    for (i, &bit) in bits.iter().enumerate() {
        let (bx, by) = (i % bw, i / bw);
        let c = dct::forward(&block_luma(pic, bx, by));
        let deltas: Vec<f32> = COEFFS.iter().map(|&(u, v)| lattice(c[v][u], bit) - c[v][u]).collect();
        for y in 0..8 {
            for x in 0..8 {
                let dy: f32 = COEFFS.iter().zip(&deltas).map(|(&(u, v), d)| d * dct::basis(u, v, x, y)).sum();
                pic.nudge(bx * 8 + x, by * 8 + y, dy);
            }
        }
    }
}

/// Reads `count` bits starting at block `from`.
pub fn extract(pic: &impl Luma, from: usize, count: usize) -> Vec<u8> {
    let bw = pic.width() / 8;
    (from..from + count)
        .map(|i| {
            let c = dct::forward(&block_luma(pic, i % bw, i / bw));
            let score: f32 = COEFFS
                .iter()
                .map(|&(u, v)| (c[v][u] - lattice(c[v][u], 0)).abs() - (c[v][u] - lattice(c[v][u], 1)).abs())
                .sum();
            u8::from(score > 0.0)
        })
        .collect()
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// Deterministic photo-like test image: gradients plus texture.
    pub fn sample(w: u32, h: u32) -> RgbaImage {
        let mut px = Vec::with_capacity((w * h * 4) as usize);
        let mut s: u32 = 12345;
        for y in 0..h {
            for x in 0..w {
                s = s.wrapping_mul(1_103_515_245).wrapping_add(12345);
                let n = ((s >> 16) % 24) as f32;
                let r = 60.0 + 120.0 * (x as f32 / w as f32) + n;
                let g = 50.0 + 100.0 * (y as f32 / h as f32) + n;
                let b = 90.0 + 60.0 * ((x + y) as f32 / (w + h) as f32).sin() + n;
                px.extend_from_slice(&[r as u8, g as u8, b as u8, 255]);
            }
        }
        RgbaImage::new(w, h, px).unwrap()
    }

    #[test]
    fn capacity() {
        assert_eq!(capacity_bits(16, 16), 4);
        assert_eq!(capacity_bits(23, 9), 2);
    }

    #[test]
    fn roundtrip_lossless() {
        let mut img = sample(128, 64);
        let bits: Vec<u8> = (0..capacity_bits(128, 64)).map(|i| ((i * 5 + 1) % 3 == 0) as u8).collect();
        embed(&mut img, &bits);
        assert_eq!(extract(&img, 0, bits.len()), bits);
    }

    #[test]
    fn change_is_small() {
        let original = sample(64, 64);
        let mut img = original.clone();
        embed(&mut img, &vec![1; capacity_bits(64, 64)]);
        let max = original.pixels.iter().zip(&img.pixels).map(|(a, b)| (*a as i32 - *b as i32).abs()).max().unwrap();
        assert!(max <= 12, "max pixel change {max}");
    }
}
