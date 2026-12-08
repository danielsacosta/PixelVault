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

/// What a file holds, told by its first bytes (and, for MP4, its tracks).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Image,
    Audio,
    Video,
}

/// Recognises the files PixelVault reads. Anything else is `None`.
pub fn kind(file: &[u8]) -> Option<Kind> {
    let at = |i: usize, tag: &[u8]| file.get(i..i + tag.len()) == Some(tag);
    if at(0, b"\x89PNG") || at(0, &[0xFF, 0xD8, 0xFF]) || (at(0, b"RIFF") && at(8, b"WEBP")) {
        return Some(Kind::Image);
    }
    if (at(0, b"RIFF") && at(8, b"WAVE")) || at(0, b"ID3") || at(0, b"OggS") || at(0, b"fLaC") {
        return Some(Kind::Audio);
    }
    // MPEG audio or ADTS: an 11-bit frame sync.
    if file.len() >= 2 && file[0] == 0xFF && file[1] & 0xE0 == 0xE0 {
        return Some(Kind::Audio);
    }
    if at(4, b"ftyp") {
        // An MP4 is a video if one of its tracks has a video handler.
        let video = file.windows(16).any(|w| &w[..4] == b"hdlr" && &w[12..] == b"vide");
        return Some(if video { Kind::Video } else { Kind::Audio });
    }
    None
}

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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn kinds_by_content() {
        assert_eq!(kind(b"\x89PNG\r\n"), Some(Kind::Image));
        assert_eq!(kind(&[0xFF, 0xD8, 0xFF, 0xE0]), Some(Kind::Image));
        assert_eq!(kind(b"RIFF\0\0\0\0WEBPVP8 "), Some(Kind::Image));
        assert_eq!(kind(b"RIFF\0\0\0\0WAVEfmt "), Some(Kind::Audio));
        assert_eq!(kind(b"ID3\x04"), Some(Kind::Audio));
        assert_eq!(kind(&[0xFF, 0xFB, 0x90]), Some(Kind::Audio));
        assert_eq!(kind(b"OggS\0"), Some(Kind::Audio));
        assert_eq!(kind(b"fLaC"), Some(Kind::Audio));
        let mut mp4 = b"\0\0\0\x18ftypisom".to_vec();
        assert_eq!(kind(&mp4), Some(Kind::Audio), "no video track");
        mp4.extend_from_slice(b"....hdlr\0\0\0\0\0\0\0\0vide");
        assert_eq!(kind(&mp4), Some(Kind::Video));
        assert_eq!(kind(b"hola"), None);
        assert_eq!(kind(b""), None);
    }
}
