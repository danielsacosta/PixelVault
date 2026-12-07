//! Carriers: the media a frame is written into.
//!
//! Each carrier exposes the same tiny contract: how many bits it holds,
//! write bits, read bits. Image is implemented; audio and video are specified
//! in `spec/02-engine.md` and return [`Error::Unsupported`](crate::Error) for now.

pub mod audio;
pub mod codec;
pub mod dct;
pub mod image;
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
