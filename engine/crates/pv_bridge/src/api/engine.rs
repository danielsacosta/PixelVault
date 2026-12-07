//! Dart-facing engine API. Mirrors `pv_core::api` with FFI-friendly types.

use pv_core::survival::{Channel, Verdict};
use pv_core::{LockKind, LockSpec, RgbaImage};

/// Lock chosen by the user when sealing.
pub enum SealLock {
    Open,
    Password {
        password: String,
        hint: String,
    },
    /// "Solo para": the connection's X25519 public key.
    Recipient {
        public: Vec<u8>,
    },
}

/// Your identity when sealing: secret key (from the keystore) and name.
pub struct SealSender {
    pub secret: Vec<u8>,
    pub name: String,
}

/// Who sent a revealed secret; `verified` only when the engine proved it.
pub struct RevealSender {
    pub public: Vec<u8>,
    pub name: String,
    pub verified: bool,
}

/// What a connection code (QR) carries.
pub struct ConnectionCard {
    pub public: Vec<u8>,
    pub name: String,
}

/// A QR code: side length and row-major modules (1 = dark).
pub struct QrMatrix {
    pub size: u32,
    pub modules: Vec<u8>,
}

/// Lock found in a hidden message.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FoundLock {
    Open,
    Password,
    Recipient,
    TimeLock,
    Shares,
}

/// Errors the app can show and react to.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum EngineError {
    CapacityExceeded { needed: u32, available: u32 },
    NotFound,
    Corrupted,
    WrongKey,
    NotForYou,
    UnsupportedVersion { version: u8 },
    Unsupported { feature: String },
    InvalidInput { reason: String },
    UnreadableMedia,
}

/// Decoded pixels of a file: RGBA8, row-major.
pub struct ImageData {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

/// A way people send photos.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShareChannel {
    WhatsApp,
    Telegram,
    Instagram,
    Direct,
}

/// What a channel does to the hidden message.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShareVerdict {
    Survives,
    Resized,
    Compressed,
}

/// Measured survival of a sealed image on one channel.
pub struct ChannelSurvival {
    pub channel: ShareChannel,
    pub verdict: ShareVerdict,
}

/// Result of a reveal, with the data that drives the reveal animation.
pub struct RevealResult {
    pub message: String,
    pub hint: String,
    pub lock: FoundLock,
    pub sender: Option<RevealSender>,
    pub blocks_read: u32,
    pub bits_read: u32,
    pub bytes_corrected: u32,
}

/// Lock and hint, read without opening.
pub struct InspectResult {
    pub lock: FoundLock,
    pub hint: String,
}

impl From<LockKind> for FoundLock {
    fn from(k: LockKind) -> Self {
        match k {
            LockKind::Open => Self::Open,
            LockKind::Password => Self::Password,
            LockKind::Recipient => Self::Recipient,
            LockKind::TimeLock => Self::TimeLock,
            LockKind::Shares => Self::Shares,
        }
    }
}

impl From<Channel> for ShareChannel {
    fn from(c: Channel) -> Self {
        match c {
            Channel::WhatsApp => Self::WhatsApp,
            Channel::Telegram => Self::Telegram,
            Channel::Instagram => Self::Instagram,
            Channel::Direct => Self::Direct,
        }
    }
}

impl From<Verdict> for ShareVerdict {
    fn from(v: Verdict) -> Self {
        match v {
            Verdict::Survives => Self::Survives,
            Verdict::Resized => Self::Resized,
            Verdict::Compressed => Self::Compressed,
        }
    }
}

impl From<FoundLock> for LockKind {
    fn from(k: FoundLock) -> Self {
        match k {
            FoundLock::Open => Self::Open,
            FoundLock::Password => Self::Password,
            FoundLock::Recipient => Self::Recipient,
            FoundLock::TimeLock => Self::TimeLock,
            FoundLock::Shares => Self::Shares,
        }
    }
}

fn key32(bytes: &[u8]) -> Result<[u8; 32], EngineError> {
    bytes.try_into().map_err(|_| EngineError::InvalidInput { reason: "key must be 32 bytes".into() })
}

impl From<RgbaImage> for ImageData {
    fn from(i: RgbaImage) -> Self {
        Self { width: i.width, height: i.height, rgba: i.pixels }
    }
}

impl From<pv_core::Error> for EngineError {
    fn from(e: pv_core::Error) -> Self {
        use pv_core::Error as E;
        match e {
            E::CapacityExceeded { needed, available } => {
                Self::CapacityExceeded { needed: needed as u32, available: available as u32 }
            }
            E::NotFound => Self::NotFound,
            E::Corrupted => Self::Corrupted,
            E::WrongKey => Self::WrongKey,
            E::NotForYou => Self::NotForYou,
            E::UnsupportedVersion(v) => Self::UnsupportedVersion { version: v },
            E::Unsupported(f) => Self::Unsupported { feature: f.to_string() },
            E::InvalidInput(r) => Self::InvalidInput { reason: r.to_string() },
            E::UnreadableMedia => Self::UnreadableMedia,
        }
    }
}

fn image(width: u32, height: u32, rgba: Vec<u8>) -> Result<RgbaImage, EngineError> {
    RgbaImage::new(width, height, rgba).map_err(EngineError::from)
}

/// Maximum message bytes (open lock) for an image of this size.
#[flutter_rust_bridge::frb(sync)]
pub fn capacity_image(width: u32, height: u32) -> u32 {
    pv_core::capacity_image(width, height) as u32
}

/// Maximum message bytes (UTF-8) for this image, lock, hint and sender name.
#[flutter_rust_bridge::frb(sync)]
pub fn message_capacity(
    width: u32,
    height: u32,
    lock: FoundLock,
    hint_bytes: u32,
    sender_name_bytes: Option<u32>,
) -> u32 {
    pv_core::message_capacity(width, height, lock.into(), hint_bytes as usize, sender_name_bytes.map(|n| n as usize))
        as u32
}

/// Hides `message` in the image and returns the new RGBA pixels. With
/// `sender`, the secret carries your card; "Solo para" requires it.
pub fn seal_image(
    width: u32,
    height: u32,
    rgba: Vec<u8>,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<Vec<u8>, EngineError> {
    let spec = match lock {
        SealLock::Open => LockSpec::Open,
        SealLock::Password { password, hint } => LockSpec::Password { password, hint },
        SealLock::Recipient { public } => LockSpec::Recipient { public: key32(&public)? },
    };
    let sender = match sender {
        Some(s) => Some(pv_core::Sender { secret: key32(&s.secret)?, name: s.name }),
        None => None,
    };
    Ok(pv_core::seal_image(&image(width, height, rgba)?, &message, &spec, sender.as_ref())?.pixels)
}

/// Reads lock kind and hint without opening the message.
pub fn inspect_image(width: u32, height: u32, rgba: Vec<u8>) -> Result<InspectResult, EngineError> {
    let i = pv_core::api::inspect_image(&image(width, height, rgba)?)?;
    Ok(InspectResult { lock: i.lock.into(), hint: i.hint })
}

/// Finds and opens the hidden message.
pub fn reveal_image(
    width: u32,
    height: u32,
    rgba: Vec<u8>,
    password: Option<String>,
    identity: Option<Vec<u8>>,
) -> Result<RevealResult, EngineError> {
    let out = pv_core::reveal_image(&image(width, height, rgba)?, password.as_deref(), identity.as_deref())?;
    Ok(RevealResult {
        message: out.message,
        hint: out.hint,
        lock: out.report.lock.into(),
        sender: out.sender.map(|s| RevealSender { public: s.public.to_vec(), name: s.name, verified: s.verified }),
        blocks_read: out.report.blocks_read as u32,
        bits_read: out.report.bits_read as u32,
        bytes_corrected: out.report.bytes_corrected as u32,
    })
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Decodes a picked photo and prepares it as a cover (oriented, ≤ 1280 px, whole 8×8 blocks).
pub fn prepare_cover(file: Vec<u8>) -> Result<ImageData, EngineError> {
    Ok(pv_core::prepare_cover(&file)?.into())
}

/// Decodes a received file into its exact pixels.
pub fn decode_image(file: Vec<u8>) -> Result<ImageData, EngineError> {
    Ok(pv_core::decode_image(&file)?.into())
}

/// Encodes pixels as a lossless PNG file.
pub fn encode_png(width: u32, height: u32, rgba: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::encode_png(&image(width, height, rgba)?)?)
}

/// Measures whether the hidden message survives each sharing channel.
pub fn survival(width: u32, height: u32, rgba: Vec<u8>) -> Result<Vec<ChannelSurvival>, EngineError> {
    let report = pv_core::survival(&image(width, height, rgba)?)?;
    Ok(report.into_iter().map(|(c, v)| ChannelSurvival { channel: c.into(), verdict: v.into() }).collect())
}

/// A fresh random 32-byte vault key, to be kept in the platform keystore.
#[flutter_rust_bridge::frb(sync)]
pub fn vault_new_key() -> Vec<u8> {
    pv_core::vault::new_key()
}

/// Encrypts bytes for the on-device vault.
pub fn vault_seal(key: Vec<u8>, plain: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::vault::seal(&key, &plain)?)
}

/// Decrypts a vault blob.
pub fn vault_open(key: Vec<u8>, blob: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::vault::open(&key, &blob)?)
}

/// A fresh identity secret for this phone, to be kept in the keystore.
#[flutter_rust_bridge::frb(sync)]
pub fn identity_new() -> Vec<u8> {
    pv_core::api::identity_new().to_vec()
}

/// The public key of an identity secret.
#[flutter_rust_bridge::frb(sync)]
pub fn identity_public(secret: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::api::identity_public(&secret)?.to_vec())
}

/// The text your QR code carries.
#[flutter_rust_bridge::frb(sync)]
pub fn connection_code(public: Vec<u8>, name: String) -> Result<String, EngineError> {
    Ok(pv_core::api::connection_code(&public, &name)?)
}

/// Reads a scanned connection code.
#[flutter_rust_bridge::frb(sync)]
pub fn parse_connection_code(code: String) -> Result<ConnectionCard, EngineError> {
    let (public, name) = pv_core::api::parse_connection_code(&code)?;
    Ok(ConnectionCard { public: public.to_vec(), name })
}

/// 12 digits both phones show to check nobody swapped a key.
#[flutter_rust_bridge::frb(sync)]
pub fn safety_code(a: Vec<u8>, b: Vec<u8>) -> Result<String, EngineError> {
    Ok(pv_core::api::safety_code(&a, &b)?)
}

/// QR modules for `text`, drawn by the app in pixel style.
#[flutter_rust_bridge::frb(sync)]
pub fn qr_matrix(text: String) -> Result<QrMatrix, EngineError> {
    let (size, modules) = pv_core::api::qr_matrix(&text)?;
    Ok(QrMatrix { size, modules: modules.into_iter().map(u8::from).collect() })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cover(w: u32, h: u32) -> Vec<u8> {
        (0..w * h).flat_map(|i| [(i % 200) as u8 + 20, (i / w % 180) as u8 + 30, 120, 255]).collect()
    }

    #[test]
    fn seal_inspect_reveal() {
        let (w, h) = (640, 480);
        let sealed = seal_image(
            w,
            h,
            cover(w, h),
            "hola".into(),
            SealLock::Password { password: "k".into(), hint: "pista".into() },
            None,
        )
        .unwrap();
        let info = inspect_image(w, h, sealed.clone()).unwrap();
        assert_eq!(info.lock, FoundLock::Password);
        assert_eq!(info.hint, "pista");
        assert!(matches!(reveal_image(w, h, sealed.clone(), None, None), Err(EngineError::WrongKey)));
        let out = reveal_image(w, h, sealed, Some("k".into()), None).unwrap();
        assert_eq!(out.message, "hola");
        assert!(out.bits_read > 0);
    }

    #[test]
    fn errors_translate() {
        assert!(matches!(reveal_image(16, 16, cover(16, 16), None, None), Err(EngineError::NotFound)));
        assert!(matches!(reveal_image(2, 2, vec![0; 3], None, None), Err(EngineError::InvalidInput { .. })));
        assert!(matches!(
            seal_image(64, 64, cover(64, 64), "x".repeat(50), SealLock::Open, None),
            Err(EngineError::CapacityExceeded { .. })
        ));
        assert_eq!(capacity_image(640, 480), pv_core::capacity_image(640, 480) as u32);
        assert_eq!(
            EngineError::from(pv_core::Error::Unsupported("a")),
            EngineError::Unsupported { feature: "a".into() }
        );
        assert_eq!(
            EngineError::from(pv_core::Error::UnsupportedVersion(3)),
            EngineError::UnsupportedVersion { version: 3 }
        );
        assert_eq!(EngineError::from(pv_core::Error::Corrupted), EngineError::Corrupted);
        for k in [LockKind::Open, LockKind::Recipient, LockKind::TimeLock, LockKind::Shares] {
            let _ = FoundLock::from(k);
        }
    }

    #[test]
    fn files_and_survival() {
        let (w, h) = (320, 240);
        let png = encode_png(w, h, cover(w, h)).unwrap();
        let prepared = prepare_cover(png).unwrap();
        assert_eq!((prepared.width, prepared.height), (w, h));
        let sealed = seal_image(w, h, prepared.rgba, "hola".into(), SealLock::Open, None).unwrap();
        let file = encode_png(w, h, sealed.clone()).unwrap();
        let decoded = decode_image(file).unwrap();
        assert_eq!(decoded.rgba, sealed);
        let report = survival(w, h, sealed).unwrap();
        assert_eq!(report.len(), 4);
        assert_eq!(report[3].channel, ShareChannel::Direct);
        assert_eq!(report[3].verdict, ShareVerdict::Survives);
        assert!(matches!(decode_image(vec![1, 2, 3]), Err(EngineError::UnreadableMedia)));
        assert!(matches!(survival(16, 16, cover(16, 16)), Err(EngineError::NotFound)));
        for c in [Channel::WhatsApp, Channel::Telegram, Channel::Instagram] {
            let _ = ShareChannel::from(c);
        }
        assert_eq!(ShareVerdict::from(Verdict::Resized), ShareVerdict::Resized);
        assert_eq!(ShareVerdict::from(Verdict::Compressed), ShareVerdict::Compressed);
    }

    #[test]
    fn vault_roundtrip_and_errors() {
        let key = vault_new_key();
        assert_eq!(key.len(), 32);
        let blob = vault_seal(key.clone(), b"hola".to_vec()).unwrap();
        assert_eq!(vault_open(key, blob.clone()).unwrap(), b"hola");
        assert!(matches!(vault_open(vault_new_key(), blob), Err(EngineError::WrongKey)));
        assert!(matches!(vault_seal(vec![1], vec![]), Err(EngineError::InvalidInput { .. })));
    }

    #[test]
    fn recipient_and_connections() {
        let (w, h) = (640, 480);
        let (ana, bea) = (identity_new(), identity_new());
        let (ana_pub, bea_pub) = (identity_public(ana.clone()).unwrap(), identity_public(bea.clone()).unwrap());
        let lock = SealLock::Recipient { public: bea_pub.clone() };
        let sender = SealSender { secret: ana.clone(), name: "Ana".into() };
        let sealed = seal_image(w, h, cover(w, h), "hola".into(), lock, Some(sender)).unwrap();
        let out = reveal_image(w, h, sealed.clone(), None, Some(bea.clone())).unwrap();
        let from = out.sender.unwrap();
        assert_eq!((out.message.as_str(), from.name.as_str(), from.verified), ("hola", "Ana", true));
        assert_eq!(from.public, ana_pub);
        assert!(matches!(reveal_image(w, h, sealed, None, Some(ana.clone())), Err(EngineError::NotForYou)));
        let bad = SealLock::Recipient { public: vec![1] };
        assert!(matches!(seal_image(w, h, cover(w, h), "x".into(), bad, None), Err(EngineError::InvalidInput { .. })));
        let bad_sender = SealSender { secret: vec![1], name: "Ana".into() };
        assert!(matches!(
            seal_image(w, h, cover(w, h), "x".into(), SealLock::Open, Some(bad_sender)),
            Err(EngineError::InvalidInput { .. })
        ));

        let code = connection_code(ana_pub.clone(), "Ana".into()).unwrap();
        let card = parse_connection_code(code).unwrap();
        assert_eq!((card.public, card.name.as_str()), (ana_pub.clone(), "Ana"));
        assert!(parse_connection_code("hola".into()).is_err());
        assert!(connection_code(vec![1], "Ana".into()).is_err());
        assert_eq!(safety_code(ana_pub.clone(), bea_pub.clone()).unwrap(), safety_code(bea_pub, ana_pub).unwrap());
        assert!(safety_code(vec![], vec![]).is_err());
        assert!(identity_public(vec![1]).is_err());
        let qr = qr_matrix("pixelvault".into()).unwrap();
        assert_eq!(qr.modules.len() as u32, qr.size * qr.size);
        assert!(qr_matrix("x".repeat(5000)).is_err());
        let open = message_capacity(w, h, FoundLock::Open, 0, None);
        assert_eq!(open, capacity_image(w, h));
        assert!(message_capacity(w, h, FoundLock::Recipient, 0, Some(3)) < open);
        for k in [FoundLock::Password, FoundLock::TimeLock, FoundLock::Shares] {
            let _ = LockKind::from(k);
        }
        assert_eq!(EngineError::from(pv_core::Error::NotForYou), EngineError::NotForYou);
    }
}
