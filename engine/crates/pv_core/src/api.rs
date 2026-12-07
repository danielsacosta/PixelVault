//! Public engine API. The Flutter bridge (`pv_bridge`) only calls these functions.

use crate::container::Container;
use crate::crypto::{self, KdfParams};
use crate::error::{Error, Result};
use crate::frame;
use crate::lock::{LockKind, LockSpec};
use crate::media::{codec, image, RgbaImage};
use crate::survival::{self, Channel, Verdict};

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

/// Decodes a photo the user picked and prepares it as a cover: EXIF
/// orientation applied, long side at most [`codec::COVER_MAX_SIDE`], whole
/// 8×8 blocks, opaque.
pub fn prepare_cover(file: &[u8]) -> Result<RgbaImage> {
    codec::fit(codec::decode(file)?, codec::COVER_MAX_SIDE)
}

/// Decodes a received file into its exact pixels (no resizing), for reveal.
pub fn decode_image(file: &[u8]) -> Result<RgbaImage> {
    codec::decode(file)
}

/// Encodes a sealed image as PNG, the lossless file that is shared and stored.
pub fn encode_png(img: &RgbaImage) -> Result<Vec<u8>> {
    codec::encode_png(img)
}

/// Whether the message in `sealed` survives each channel, measured by
/// simulating the channel and reading the frame back (no key needed).
pub fn survival(sealed: &RgbaImage) -> Result<Vec<(Channel, Verdict)>> {
    read(sealed)?;
    survival::PROFILES
        .iter()
        .map(|p| Ok((p.channel, survival::simulate(sealed, p, |img| read(img).is_ok())?)))
        .collect()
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
    fn prepared_cover_seals_and_survives_png() {
        let photo = sample(1600, 1200);
        let file = codec::encode_jpeg(&photo, 92).unwrap();
        let cover = prepare_cover(&file).unwrap();
        assert_eq!((cover.width, cover.height), (1280, 960));
        let sealed = seal_image(&cover, MSG, &LockSpec::Open).unwrap();
        let png = encode_png(&sealed).unwrap();
        assert_eq!(reveal_image(&decode_image(&png).unwrap(), None).unwrap().message, MSG);
    }

    #[test]
    fn unreadable_files_are_reported() {
        assert_eq!(prepare_cover(b"nope"), Err(Error::UnreadableMedia));
        assert_eq!(decode_image(b"nope"), Err(Error::UnreadableMedia));
    }

    #[test]
    fn survival_is_measured_per_channel() {
        let cover = prepare_cover(&codec::encode_png(&sample(1280, 960)).unwrap()).unwrap();
        let sealed = seal_image(&cover, MSG, &LockSpec::Open).unwrap();
        let report = survival(&sealed).unwrap();
        let verdict = |c| report.iter().find(|(ch, _)| *ch == c).map(|(_, v)| *v).unwrap();
        assert_eq!(report.len(), 4);
        assert_eq!(verdict(Channel::WhatsApp), Verdict::Survives);
        assert_eq!(verdict(Channel::Telegram), Verdict::Survives);
        assert_eq!(verdict(Channel::Instagram), Verdict::Resized);
        assert_eq!(verdict(Channel::Direct), Verdict::Survives);
    }

    #[test]
    fn survival_needs_a_secret() {
        assert_eq!(survival(&sample(320, 240)).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn invalid_image_rejected() {
        assert!(RgbaImage::new(2, 2, vec![0; 3]).is_err());
    }
}
