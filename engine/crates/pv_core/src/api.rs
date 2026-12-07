//! Public engine API. The Flutter bridge (`pv_bridge`) only calls these functions.

use crate::connect;
use crate::container::{self, Container};
use crate::crypto::{self, KdfParams};
use crate::error::{Error, Result};
use crate::frame;
use crate::identity::{self, KEY_LEN};
use crate::lock::{LockKind, LockSpec};
use crate::media::{codec, image, RgbaImage};
use crate::payload::{self, Card};
use crate::survival::{self, Channel, Verdict};

/// What happened while revealing; drives the reveal animation with real data.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RevealReport {
    pub lock: LockKind,
    pub blocks_read: usize,
    pub bits_read: usize,
    pub bytes_corrected: usize,
}

/// Who sent a secret. `verified` is true only when the engine proved it
/// (the "Solo para" lock); otherwise the card is just what the sender wrote.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SenderInfo {
    pub public: [u8; KEY_LEN],
    pub name: String,
    pub verified: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RevealOutput {
    pub message: String,
    pub hint: String,
    pub sender: Option<SenderInfo>,
    pub report: RevealReport,
}

/// Lock and hint of a hidden message, without opening it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inspection {
    pub lock: LockKind,
    pub hint: String,
}

/// The sealer's identity: its secret key and the name it signs with.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sender {
    pub secret: [u8; KEY_LEN],
    pub name: String,
}

/// Container bytes a `w`×`h` image carries after framing and error correction.
fn container_capacity(w: u32, h: u32) -> usize {
    let bits = image::capacity_bits(w, h);
    if bits <= frame::LEN_BITS {
        return 0;
    }
    let coded = (bits - frame::LEN_BITS) / 8;
    coded / crate::ecc::BLOCK * crate::ecc::DATA + (coded % crate::ecc::BLOCK).saturating_sub(crate::ecc::PARITY)
}

/// Bytes a lock adds around the payload.
fn lock_overhead(lock: LockKind) -> Option<usize> {
    match lock {
        LockKind::Open => Some(0),
        LockKind::Password => Some(crypto::OVERHEAD),
        LockKind::Recipient => Some(identity::RECIPIENT_OVERHEAD),
        LockKind::TimeLock | LockKind::Shares => None,
    }
}

/// Maximum message size in UTF-8 bytes for a `w`×`h` image with this lock,
/// a hint of `hint_bytes` and, if signing, a sender name of `sender_name_bytes`.
/// Locks that cannot seal yet have no capacity.
pub fn message_capacity(w: u32, h: u32, lock: LockKind, hint_bytes: usize, sender_name_bytes: Option<usize>) -> usize {
    let Some(lock_bytes) = lock_overhead(lock) else { return 0 };
    let used = container::OVERHEAD + hint_bytes + payload::overhead(sender_name_bytes) + lock_bytes;
    container_capacity(w, h).saturating_sub(used)
}

/// Maximum message size in bytes for an open lock without a sender card.
pub fn capacity_image(w: u32, h: u32) -> usize {
    message_capacity(w, h, LockKind::Open, 0, None)
}

fn kdf() -> KdfParams {
    KdfParams::PRODUCTION
}

/// Hides `message` in a copy of `cover`. With `sender`, the secret carries
/// your card (public key and name); the "Solo para" lock requires it.
pub fn seal_image(cover: &RgbaImage, message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<RgbaImage> {
    if message.is_empty() {
        return Err(Error::InvalidInput("empty message"));
    }
    let card = match sender {
        Some(s) => Some(Card { public: identity::public_key(&s.secret)?, name: s.name.clone() }),
        None => None,
    };
    let payload = payload::encode(card.as_ref(), message)?;
    let (body, hint) = match lock {
        LockSpec::Open => (payload, String::new()),
        LockSpec::Password { password, hint } => (crypto::seal(&payload, password, kdf())?, hint.clone()),
        LockSpec::Recipient { public } => {
            let s = sender.ok_or(Error::InvalidInput("recipient lock needs a sender"))?;
            (identity::seal_to(public, &s.secret, &payload)?, String::new())
        }
    };
    let container = Container { version: container::VERSION, lock: lock.kind(), hint, body }.encode()?;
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

/// Finds and opens the message hidden in `img`. `password` opens "Clave";
/// `identity` (this phone's secret key) opens "Solo para".
pub fn reveal_image(img: &RgbaImage, password: Option<&str>, identity: Option<&[u8]>) -> Result<RevealOutput> {
    let (c, report) = read(img)?;
    let (bytes, proven) = match c.lock {
        LockKind::Open => (c.body, None),
        LockKind::Password => (crypto::open(&c.body, password.ok_or(Error::WrongKey)?, kdf())?, None),
        LockKind::Recipient => {
            let (from, plain) = identity::open_from(identity.ok_or(Error::NotForYou)?, &c.body)?;
            (plain, Some(from))
        }
        LockKind::TimeLock => return Err(Error::Unsupported("time lock")),
        LockKind::Shares => return Err(Error::Unsupported("shares lock")),
    };
    let (card, message) = if c.version == container::V1 {
        (None, String::from_utf8(bytes).map_err(|_| Error::Corrupted)?)
    } else {
        payload::decode(&bytes)?
    };
    let sender = match (card, proven) {
        (Some(card), Some(from)) if card.public != from => return Err(Error::Corrupted),
        (None, Some(_)) => return Err(Error::Corrupted),
        (Some(card), proven) => Some(SenderInfo { public: card.public, name: card.name, verified: proven.is_some() }),
        (None, None) => None,
    };
    Ok(RevealOutput { message, hint: c.hint, sender, report })
}

/// A fresh identity secret for this phone.
pub fn identity_new() -> [u8; KEY_LEN] {
    identity::new_secret()
}

/// The public key of an identity secret.
pub fn identity_public(secret: &[u8]) -> Result<[u8; KEY_LEN]> {
    identity::public_key(secret)
}

pub use connect::{connection_code, parse_connection_code, qr_matrix, safety_code};

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::image::tests::sample;

    const MSG: &str = "Nos vemos donde empezó todo. Sábado, 7 p.m.";

    #[test]
    fn open_roundtrip() {
        let cover = sample(400, 240);
        let sealed = seal_image(&cover, MSG, &LockSpec::Open, None).unwrap();
        let out = reveal_image(&sealed, None, None).unwrap();
        assert_eq!(out.message, MSG);
        assert_eq!(out.report.lock, LockKind::Open);
        assert!(out.report.bits_read > 0);
    }

    #[test]
    fn password_roundtrip_and_hint() {
        let cover = sample(640, 480);
        let lock = LockSpec::Password { password: "concierto".into(), hint: "¿Dónde nos conocimos?".into() };
        let sealed = seal_image(&cover, MSG, &lock, None).unwrap();
        let info = inspect_image(&sealed).unwrap();
        assert_eq!(info.lock, LockKind::Password);
        assert_eq!(info.hint, "¿Dónde nos conocimos?");
        assert_eq!(reveal_image(&sealed, Some("otra"), None).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, None, None).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, Some("concierto"), None).unwrap().message, MSG);
    }

    #[test]
    fn clean_image_has_nothing() {
        assert_eq!(reveal_image(&sample(320, 240), None, None).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn capacity_is_enforced() {
        let cover = sample(64, 64);
        assert!(matches!(seal_image(&cover, MSG, &LockSpec::Open, None), Err(Error::CapacityExceeded { .. })));
        assert_eq!(capacity_image(64, 64), 0);
    }

    #[test]
    fn capacity_matches_reality() {
        let (w, h) = (640, 480);
        let cap = capacity_image(w, h);
        assert!(cap > 100);
        let cover = sample(w, h);
        let fits = "x".repeat(cap);
        assert!(seal_image(&cover, &fits, &LockSpec::Open, None).is_ok());
        let too_big = "x".repeat(cap + 1);
        assert!(seal_image(&cover, &too_big, &LockSpec::Open, None).is_err());
    }

    #[test]
    fn empty_message_rejected() {
        assert!(seal_image(&sample(320, 240), "", &LockSpec::Open, None).is_err());
    }

    #[test]
    fn prepared_cover_seals_and_survives_png() {
        let photo = sample(1600, 1200);
        let file = codec::encode_jpeg(&photo, 92).unwrap();
        let cover = prepare_cover(&file).unwrap();
        assert_eq!((cover.width, cover.height), (1280, 960));
        let sealed = seal_image(&cover, MSG, &LockSpec::Open, None).unwrap();
        let png = encode_png(&sealed).unwrap();
        assert_eq!(reveal_image(&decode_image(&png).unwrap(), None, None).unwrap().message, MSG);
    }

    #[test]
    fn unreadable_files_are_reported() {
        assert_eq!(prepare_cover(b"nope"), Err(Error::UnreadableMedia));
        assert_eq!(decode_image(b"nope"), Err(Error::UnreadableMedia));
    }

    #[test]
    fn survival_is_measured_per_channel() {
        let cover = prepare_cover(&codec::encode_png(&sample(1280, 960)).unwrap()).unwrap();
        let sealed = seal_image(&cover, MSG, &LockSpec::Open, None).unwrap();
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

    fn sender(name: &str) -> Sender {
        Sender { secret: identity_new(), name: name.into() }
    }

    #[test]
    fn recipient_roundtrip_proves_the_sender() {
        let (ana, bea) = (sender("Ana"), identity_new());
        let lock = LockSpec::Recipient { public: identity_public(&bea).unwrap() };
        let sealed = seal_image(&sample(640, 480), MSG, &lock, Some(&ana)).unwrap();
        assert_eq!(inspect_image(&sealed).unwrap().lock, LockKind::Recipient);
        let out = reveal_image(&sealed, None, Some(&bea)).unwrap();
        assert_eq!(out.message, MSG);
        let from = out.sender.unwrap();
        assert_eq!((from.name.as_str(), from.verified), ("Ana", true));
        assert_eq!(from.public, identity_public(&ana.secret).unwrap());
        assert_eq!(reveal_image(&sealed, None, Some(&identity_new())).unwrap_err(), Error::NotForYou);
        assert_eq!(reveal_image(&sealed, None, None).unwrap_err(), Error::NotForYou);
    }

    #[test]
    fn recipient_lock_needs_a_sender() {
        let lock = LockSpec::Recipient { public: identity_public(&identity_new()).unwrap() };
        assert!(matches!(seal_image(&sample(640, 480), MSG, &lock, None), Err(Error::InvalidInput(_))));
    }

    #[test]
    fn open_and_password_carry_an_unverified_card() {
        let ana = sender("Ana");
        let sealed = seal_image(&sample(640, 480), MSG, &LockSpec::Open, Some(&ana)).unwrap();
        let from = reveal_image(&sealed, None, None).unwrap().sender.unwrap();
        assert_eq!((from.name.as_str(), from.verified), ("Ana", false));
        let lock = LockSpec::Password { password: "k".into(), hint: String::new() };
        let sealed = seal_image(&sample(640, 480), MSG, &lock, Some(&ana)).unwrap();
        assert!(!reveal_image(&sealed, Some("k"), None).unwrap().sender.unwrap().verified);
        let plain = seal_image(&sample(640, 480), MSG, &LockSpec::Open, None).unwrap();
        assert_eq!(reveal_image(&plain, None, None).unwrap().sender, None);
    }

    /// Seals a hand-made container, to test what other apps could write.
    fn with_container(c: Container) -> RgbaImage {
        let mut img = sample(640, 480);
        image::embed(&mut img, &frame::build(&c.encode().unwrap()));
        img
    }

    #[test]
    fn version_1_secrets_still_open() {
        let c = Container {
            version: container::V1,
            lock: LockKind::Open,
            hint: String::new(),
            body: MSG.as_bytes().to_vec(),
        };
        let out = reveal_image(&with_container(c), None, None).unwrap();
        assert_eq!((out.message.as_str(), out.sender), (MSG, None));
        let bad = Container { version: container::V1, lock: LockKind::Open, hint: String::new(), body: vec![0xff] };
        assert_eq!(reveal_image(&with_container(bad), None, None).unwrap_err(), Error::Corrupted);
    }

    #[test]
    fn a_recipient_card_must_match_who_sealed_it() {
        let (ana, bea) = (sender("Ana"), identity_new());
        let bea_pub = identity_public(&bea).unwrap();
        let liar = Card { public: identity_public(&identity_new()).unwrap(), name: "Ana".into() };
        let forged = identity::seal_to(&bea_pub, &ana.secret, &payload::encode(Some(&liar), MSG).unwrap()).unwrap();
        let c = Container { version: container::VERSION, lock: LockKind::Recipient, hint: String::new(), body: forged };
        assert_eq!(reveal_image(&with_container(c), None, Some(&bea)).unwrap_err(), Error::Corrupted);
        let anonymous = identity::seal_to(&bea_pub, &ana.secret, &payload::encode(None, MSG).unwrap()).unwrap();
        let c =
            Container { version: container::VERSION, lock: LockKind::Recipient, hint: String::new(), body: anonymous };
        assert_eq!(reveal_image(&with_container(c), None, Some(&bea)).unwrap_err(), Error::Corrupted);
    }

    #[test]
    fn future_locks_cannot_open_or_hold() {
        for lock in [LockKind::TimeLock, LockKind::Shares] {
            let c = Container { version: container::VERSION, lock, hint: String::new(), body: vec![0] };
            assert!(matches!(reveal_image(&with_container(c), None, None), Err(Error::Unsupported(_))));
            assert_eq!(message_capacity(640, 480, lock, 0, None), 0);
        }
    }

    #[test]
    fn capacity_per_lock_matches_reality() {
        let (w, h) = (640, 480);
        let cover = sample(w, h);
        let ana = sender("Ana");
        let bea_pub = identity_public(&identity_new()).unwrap();
        let cases: [(LockSpec, Option<&Sender>); 3] = [
            (LockSpec::Open, Some(&ana)),
            (LockSpec::Password { password: "k".into(), hint: "pista ñ".into() }, None),
            (LockSpec::Recipient { public: bea_pub }, Some(&ana)),
        ];
        for (lock, from) in cases {
            let hint = match &lock {
                LockSpec::Password { hint, .. } => hint.len(),
                _ => 0,
            };
            let cap = message_capacity(w, h, lock.kind(), hint, from.map(|s| s.name.len()));
            assert!(cap > 100 && cap < capacity_image(w, h), "{lock:?}");
            assert!(seal_image(&cover, &"x".repeat(cap), &lock, from).is_ok(), "{lock:?}");
            assert!(seal_image(&cover, &"x".repeat(cap + 1), &lock, from).is_err(), "{lock:?}");
        }
    }

    #[test]
    fn identity_helpers() {
        let s = identity_new();
        assert_eq!(identity_public(&s).unwrap(), identity::public_key(&s).unwrap());
        assert!(identity_public(&[1, 2]).is_err());
    }
}
