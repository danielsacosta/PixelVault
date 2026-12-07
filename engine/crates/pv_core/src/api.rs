//! Public engine API. The Flutter bridge (`pv_bridge`) only calls these functions.

use crate::container::Container;
use crate::crypto::{self, KdfParams};
use crate::error::{Error, Result};
use crate::frame;
use crate::lock::{LockKind, LockSpec};
use crate::media::{image, RgbaImage};

/// What happened while revealing; drives the reveal animation with real data.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RevealReport {
    pub lock: LockKind,
    pub blocks_read: usize,
    pub bits_read: usize,
    pub bytes_corrected: usize,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RevealOutput {
    pub message: String,
    pub hint: String,
    pub report: RevealReport,
}

/// Lock and hint of a hidden message, without opening it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inspection {
    pub lock: LockKind,
    pub hint: String,
}

const CONTAINER_OVERHEAD: usize = 13;

/// Maximum message size in bytes for an open lock in a `w`×`h` image.
pub fn capacity_image(w: u32, h: u32) -> usize {
    let bits = image::capacity_bits(w, h);
    if bits <= frame::LEN_BITS {
        return 0;
    }
    let coded = (bits - frame::LEN_BITS) / 8;
    let data =
        coded / crate::ecc::BLOCK * crate::ecc::DATA + (coded % crate::ecc::BLOCK).saturating_sub(crate::ecc::PARITY);
    data.saturating_sub(CONTAINER_OVERHEAD)
}

fn kdf() -> KdfParams {
    KdfParams::PRODUCTION
}

/// Hides `message` in a copy of `cover`.
pub fn seal_image(cover: &RgbaImage, message: &str, lock: &LockSpec) -> Result<RgbaImage> {
    if message.is_empty() {
        return Err(Error::InvalidInput("empty message"));
    }
    let (body, hint) = match lock {
        LockSpec::Open => (message.as_bytes().to_vec(), String::new()),
        LockSpec::Password { password, hint } => (crypto::seal(message.as_bytes(), password, kdf())?, hint.clone()),
    };
    let container = Container { lock: lock.kind(), hint, body }.encode()?;
    let bits = frame::build(&container);
    let available = image::capacity_bits(cover.width, cover.height);
    if bits.len() > available {
        return Err(Error::CapacityExceeded { needed: bits.len().div_ceil(8), available: available / 8 });
    }
    let mut out = cover.clone();
    image::embed(&mut out, &bits);
    Ok(out)
}

fn read(img: &RgbaImage) -> Result<(Container, RevealReport)> {
    let available = image::capacity_bits(img.width, img.height);
    let head = image::extract(img, 0, frame::LEN_BITS.min(available));
    let len = frame::read_len(&head)?;
    let need = frame::frame_bits(len);
    if need > available {
        return Err(Error::NotFound);
    }
    let mut bits = head;
    bits.extend(image::extract(img, frame::LEN_BITS, need - frame::LEN_BITS));
    let parsed = frame::parse(&bits)?;
    let container = Container::decode(&parsed.container)?;
    let report = RevealReport {
        lock: container.lock,
        blocks_read: need,
        bits_read: need,
        bytes_corrected: parsed.bytes_corrected,
    };
    Ok((container, report))
}

/// Reads lock kind and hint so the UI can ask for the right key.
pub fn inspect_image(img: &RgbaImage) -> Result<Inspection> {
    let (c, _) = read(img)?;
    Ok(Inspection { lock: c.lock, hint: c.hint })
}

/// Finds and opens the message hidden in `img`.
pub fn reveal_image(img: &RgbaImage, password: Option<&str>) -> Result<RevealOutput> {
    let (c, report) = read(img)?;
    let bytes = match c.lock {
        LockKind::Open => c.body,
        LockKind::Password => crypto::open(&c.body, password.ok_or(Error::WrongKey)?, kdf())?,
        LockKind::Recipient => return Err(Error::Unsupported("recipient lock")),
        LockKind::TimeLock => return Err(Error::Unsupported("time lock")),
        LockKind::Shares => return Err(Error::Unsupported("shares lock")),
    };
    let message = String::from_utf8(bytes).map_err(|_| Error::Corrupted)?;
    Ok(RevealOutput { message, hint: c.hint, report })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::image::tests::sample;

    const MSG: &str = "Nos vemos donde empezó todo. Sábado, 7 p.m.";

    #[test]
    fn open_roundtrip() {
        let cover = sample(320, 240);
        let sealed = seal_image(&cover, MSG, &LockSpec::Open).unwrap();
        let out = reveal_image(&sealed, None).unwrap();
        assert_eq!(out.message, MSG);
        assert_eq!(out.report.lock, LockKind::Open);
        assert!(out.report.bits_read > 0);
    }

    #[test]
    fn password_roundtrip_and_hint() {
        let cover = sample(640, 480);
        let lock = LockSpec::Password { password: "concierto".into(), hint: "¿Dónde nos conocimos?".into() };
        let sealed = seal_image(&cover, MSG, &lock).unwrap();
        let info = inspect_image(&sealed).unwrap();
        assert_eq!(info.lock, LockKind::Password);
        assert_eq!(info.hint, "¿Dónde nos conocimos?");
        assert_eq!(reveal_image(&sealed, Some("otra")).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, None).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, Some("concierto")).unwrap().message, MSG);
    }

    #[test]
    fn clean_image_has_nothing() {
        assert_eq!(reveal_image(&sample(320, 240), None).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn capacity_is_enforced() {
        let cover = sample(64, 64);
        assert!(matches!(seal_image(&cover, MSG, &LockSpec::Open), Err(Error::CapacityExceeded { .. })));
        assert_eq!(capacity_image(64, 64), 0);
    }

    #[test]
    fn capacity_matches_reality() {
        let (w, h) = (640, 480);
        let cap = capacity_image(w, h);
        assert!(cap > 100);
        let cover = sample(w, h);
        let fits = "x".repeat(cap);
        assert!(seal_image(&cover, &fits, &LockSpec::Open).is_ok());
        let too_big = "x".repeat(cap + 1);
        assert!(seal_image(&cover, &too_big, &LockSpec::Open).is_err());
    }

    #[test]
    fn empty_message_rejected() {
        assert!(seal_image(&sample(320, 240), "", &LockSpec::Open).is_err());
    }

    #[test]
    fn invalid_image_rejected() {
        assert!(RgbaImage::new(2, 2, vec![0; 3]).is_err());
    }
}
