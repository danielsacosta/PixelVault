//! Carriers: the media a frame is written into.
//!
//! Each carrier exposes the same tiny contract: how many bits it holds,
//! write bits, read bits: images ([`image`]), audio ([`audio`]) and video
//! frames ([`video`]). File formats live next to them ([`codec`], [`sound`]).

pub mod audio;
pub mod codec;
pub mod dct;
pub mod image;
pub mod sound;
pub mod video;

/// Raw RGBA8 image, row-major, 4 bytes per pixel.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RgbaImage {
    pub width: u32,
    pub height: u32,
    pub pixels: Vec<u8>,
}

impl RgbaImage {
    pub fn new(width: u32, height: u32, pixels: Vec<u8>) -> crate::Result<Self> {
        if width == 0 || height == 0 || pixels.len() != (width as usize) * (height as usize) * 4 {
            return Err(crate::Error::InvalidInput("pixel buffer does not match dimensions"));
        }
        Ok(Self { width, height, pixels })
    }
}
