//! I420 frames and the few things done to them: rotate, shrink to the
//! cover size, crop to whole macroblocks and turn into a poster.

use pv_core::media::video::Plane;
use pv_core::{Error, Result, RgbaImage};

/// An I420 frame: full-size Y, quarter-size U and V, tightly packed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Yuv {
    pub width: usize,
    pub height: usize,
    pub y: Vec<u8>,
    pub u: Vec<u8>,
    pub v: Vec<u8>,
}

/// Long side of a sealed video, like photos: what chat apps keep.
pub const MAX_SIDE: usize = 1280;
/// H.264 macroblock: output sides are whole multiples of it.
const MB: usize = 16;

fn rotate_plane(p: &[u8], w: usize, h: usize, quarter_turns: u32) -> Vec<u8> {
    let mut out = vec![0u8; w * h];
    for y in 0..h {
        for x in 0..w {
            let (nx, ny, nw) = match quarter_turns % 4 {
                1 => (h - 1 - y, x, h),
                2 => (w - 1 - x, h - 1 - y, w),
                3 => (y, w - 1 - x, h),
                _ => (x, y, w),
            };
            out[ny * nw + nx] = p[y * w + x];
        }
    }
    out
}

/// Area-average resample of a plane to `nw`×`nh` (only ever shrinks).
fn shrink_plane(p: &[u8], w: usize, h: usize, nw: usize, nh: usize) -> Vec<u8> {
    let mut out = Vec::with_capacity(nw * nh);
    for ny in 0..nh {
        let (y0, y1) = (ny * h / nh, ((ny + 1) * h / nh).max(ny * h / nh + 1));
        for nx in 0..nw {
            let (x0, x1) = (nx * w / nw, ((nx + 1) * w / nw).max(nx * w / nw + 1));
            let mut sum = 0u32;
            for y in y0..y1 {
                for x in x0..x1 {
                    sum += p[y * w + x] as u32;
                }
            }
            out.push((sum as f32 / ((y1 - y0) * (x1 - x0)) as f32).round() as u8);
        }
    }
    out
}

fn crop_plane(p: &[u8], w: usize, x0: usize, y0: usize, nw: usize, nh: usize) -> Vec<u8> {
    (0..nh).flat_map(|y| p[(y0 + y) * w + x0..(y0 + y) * w + x0 + nw].iter().copied()).collect()
}

/// Output size for a `w`×`h` input: long side at most [`MAX_SIDE`], both
/// sides whole macroblocks. `None` if it would be smaller than one.
pub fn fitted(w: usize, h: usize) -> Option<(usize, usize)> {
    let long = w.max(h);
    let (sw, sh) = if long > MAX_SIDE { (w * MAX_SIDE / long, h * MAX_SIDE / long) } else { (w, h) };
    let (fw, fh) = (sw / MB * MB, sh / MB * MB);
    (fw > 0 && fh > 0).then_some((fw, fh))
}

impl Yuv {
    /// Checks sizes (even sides, planes that match).
    pub fn new(width: usize, height: usize, y: Vec<u8>, u: Vec<u8>, v: Vec<u8>) -> Result<Self> {
        let c = (width / 2) * (height / 2);
        if width == 0
            || height == 0
            || !width.is_multiple_of(2)
            || !height.is_multiple_of(2)
            || y.len() != width * height
            || u.len() != c
            || v.len() != c
        {
            return Err(Error::InvalidInput("yuv planes do not match dimensions"));
        }
        Ok(Self { width, height, y, u, v })
    }

    /// Turns the frame clockwise by `quarter_turns` × 90°.
    pub fn rotate(self, quarter_turns: u32) -> Self {
        if quarter_turns.is_multiple_of(4) {
            return self;
        }
        let (w, h) = (self.width, self.height);
        let (cw, ch) = (w / 2, h / 2);
        let (nw, nh) = if quarter_turns % 2 == 1 { (h, w) } else { (w, h) };
        Self {
            width: nw,
            height: nh,
            y: rotate_plane(&self.y, w, h, quarter_turns),
            u: rotate_plane(&self.u, cw, ch, quarter_turns),
            v: rotate_plane(&self.v, cw, ch, quarter_turns),
        }
    }

    /// Shrinks to fit [`MAX_SIDE`] and crops (centred) to whole macroblocks.
    pub fn fit(self) -> Result<Self> {
        let (fw, fh) = fitted(self.width, self.height).ok_or(Error::UnreadableMedia)?;
        let long = self.width.max(self.height);
        let s = if long > MAX_SIDE {
            let (sw, sh) = ((self.width * MAX_SIDE / long) & !1, (self.height * MAX_SIDE / long) & !1);
            let (cw, ch) = (self.width / 2, self.height / 2);
            Self {
                width: sw,
                height: sh,
                y: shrink_plane(&self.y, self.width, self.height, sw, sh),
                u: shrink_plane(&self.u, cw, ch, sw / 2, sh / 2),
                v: shrink_plane(&self.v, cw, ch, sw / 2, sh / 2),
            }
        } else {
            self
        };
        if (s.width, s.height) == (fw, fh) {
            return Ok(s);
        }
        let (x0, y0) = (((s.width - fw) / 2) & !1, ((s.height - fh) / 2) & !1);
        Ok(Self {
            width: fw,
            height: fh,
            y: crop_plane(&s.y, s.width, x0, y0, fw, fh),
            u: crop_plane(&s.u, s.width / 2, x0 / 2, y0 / 2, fw / 2, fh / 2),
            v: crop_plane(&s.v, s.width / 2, x0 / 2, y0 / 2, fw / 2, fh / 2),
        })
    }

    /// The luminance plane, for the carrier.
    pub fn plane(&self) -> Plane {
        Plane { width: self.width, height: self.height, y: self.y.clone() }
    }

    /// One I420 buffer, as the encoder takes it.
    pub fn packed(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(self.y.len() * 3 / 2);
        out.extend_from_slice(&self.y);
        out.extend_from_slice(&self.u);
        out.extend_from_slice(&self.v);
        out
    }

    /// RGBA preview (BT.601, limited range), at most `max_side` on the long side.
    pub fn poster(&self, max_side: usize) -> Result<RgbaImage> {
        let step = self.width.max(self.height).div_ceil(max_side).max(1);
        let (w, h) = (self.width / step, self.height / step);
        let mut px = Vec::with_capacity(w * h * 4);
        for py in 0..h {
            for pxi in 0..w {
                let (x, y) = (pxi * step, py * step);
                let l = 1.164 * (self.y[y * self.width + x] as f32 - 16.0);
                let ci = (y / 2) * (self.width / 2) + x / 2;
                let (cb, cr) = (self.u[ci] as f32 - 128.0, self.v[ci] as f32 - 128.0);
                let to = |v: f32| v.round().clamp(0.0, 255.0) as u8;
                px.extend_from_slice(&[to(l + 1.596 * cr), to(l - 0.392 * cb - 0.813 * cr), to(l + 2.017 * cb), 255]);
            }
        }
        RgbaImage::new(w as u32, h as u32, px)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frame(w: usize, h: usize) -> Yuv {
        let y = (0..w * h).map(|i| (i % 251) as u8).collect();
        let c = (w / 2) * (h / 2);
        Yuv::new(w, h, y, vec![100; c], vec![150; c]).unwrap()
    }

    #[test]
    fn rotations_compose() {
        let f = frame(6, 4);
        let r = f.clone().rotate(1);
        assert_eq!((r.width, r.height), (4, 6));
        assert_eq!(r.y[3], f.y[0], "top-left goes to top-right");
        assert_eq!(f.clone().rotate(1).rotate(3), f);
        assert_eq!(f.clone().rotate(2).rotate(2), f);
        assert_eq!(f.clone().rotate(4), f);
    }

    #[test]
    fn fit_shrinks_and_crops_to_macroblocks() {
        assert_eq!(fitted(1920, 1080), Some((1280, 720)));
        assert_eq!(fitted(1080, 1920), Some((720, 1280)));
        assert_eq!(fitted(650, 362), Some((640, 352)));
        assert_eq!(fitted(10, 10), None);
        let f = frame(1924, 1082).fit().unwrap();
        assert_eq!((f.width, f.height), (1280, 704));
        assert_eq!(f.u.len(), 640 * 352);
        let same = frame(64, 48);
        assert_eq!(same.clone().fit().unwrap(), same);
        assert!(frame(8, 8).fit().is_err());
    }

    #[test]
    fn poster_and_packing() {
        let f = frame(64, 48);
        assert_eq!(f.packed().len(), 64 * 48 * 3 / 2);
        let p = f.poster(32).unwrap();
        assert_eq!((p.width, p.height), (32, 24));
        assert_eq!(f.plane().y, f.y);
        assert!(Yuv::new(3, 2, vec![0; 6], vec![0; 1], vec![0; 1]).is_err());
    }
}
