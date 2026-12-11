//! Dart-facing engine API. Mirrors `pv_core::api` with FFI-friendly types.

use pv_core::api::{Inspection, RevealOutput, Unlock};
use pv_core::plan::CarrierMap;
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
    /// "Tiempo": opening takes this many sequential squarings
    /// (see [`time_lock_squarings`]).
    Time {
        squarings: u64,
    },
}

/// What the opener brings: the answer ("Clave"), this phone's identity
/// ("Solo para") or the finished squaring ("Tiempo").
#[derive(Default)]
pub struct UnlockWith {
    pub password: Option<String>,
    pub identity: Option<Vec<u8>>,
    pub time: Option<Vec<u8>>,
}

/// What a "Tiempo" lock asks for: square from the start this many times modulo `modulus`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TimePuzzle {
    pub modulus: Vec<u8>,
    pub squarings: u64,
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
    TooLong { max_seconds: u32 },
}

/// Decoded pixels of a file: RGBA8, row-major.
pub struct ImageData {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

/// What a file holds.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FileKind {
    Image,
    Audio,
    Video,
}

/// A picked audio clip, described for the hide screen.
pub struct AudioClip {
    pub rate: u32,
    pub channels: u16,
    pub frames: u64,
    pub duration_ms: u64,
    /// `columns` × `rows` levels (0–255), column by column, low band first.
    pub spectrum: Vec<u8>,
    pub columns: u32,
    pub rows: u32,
    /// Real energy per 40 ms block × 16 bands (0–255), block by block, low
    /// band first. Always set; optional so the Dart type takes it as a named extra.
    pub detail: Option<Vec<u8>>,
    /// Real waveform: (min, max) per 20 ms, 0–255, 128 is silence. Always set.
    pub wave: Option<Vec<u8>>,
}

/// Where a carrier keeps each written bit, in order (see `pv_core::plan`).
pub enum CarrierLayout {
    /// One bit per 8×8 block, row by row from the top left, filling `frames` in order.
    Blocks { columns: u32, rows: u32, frames: Vec<u32> },
    /// Audio: written bit `i` lives in time block `cells[2i]`, band `cells[2i+1]`.
    /// `bands` holds (low, high) Hz pairs; every `pilot_every`-th block is a pilot.
    Cells { block_ms: u32, bands: Vec<u32>, pilot_every: u32, chunk_blocks: u32, cells: Vec<u32> },
}

/// The exact bits a seal will write and where; pass `bits` back to `seal_*_with`.
pub struct SealPlan {
    pub bits: Vec<u8>,
    /// What lands in the carrier, in map order (the bits, or their code in audio).
    pub written: Vec<u8>,
    pub map: CarrierLayout,
    pub layout: u32,
}

/// A picked video, described for the hide screen. Size is the sealed one.
pub struct VideoClip {
    pub width: u32,
    pub height: u32,
    pub frames: u32,
    pub duration_ms: u64,
    pub has_audio: bool,
    pub poster: ImageData,
    /// The first frames of the clip, small (12 at most). Always set.
    pub strip: Option<Vec<ImageData>>,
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
    /// The bits read from the carrier, in map order (the code, in audio).
    /// Set whenever `map` is.
    pub written: Option<Vec<u8>>,
    pub map: Option<CarrierLayout>,
}

/// Lock and hint, read without opening; a "Tiempo" lock adds its puzzle.
pub struct InspectResult {
    pub lock: FoundLock,
    pub hint: String,
    pub time: Option<TimePuzzle>,
}

impl From<Inspection> for InspectResult {
    fn from(i: Inspection) -> Self {
        Self {
            lock: i.lock.into(),
            hint: i.hint,
            time: i.time.map(|p| TimePuzzle { modulus: p.modulus, squarings: p.squarings }),
        }
    }
}

impl From<RevealOutput> for RevealResult {
    fn from(out: RevealOutput) -> Self {
        Self {
            message: out.message,
            hint: out.hint,
            lock: out.report.lock.into(),
            sender: out.sender.map(|s| RevealSender { public: s.public.to_vec(), name: s.name, verified: s.verified }),
            blocks_read: out.report.blocks_read as u32,
            bits_read: out.report.bits_read as u32,
            bytes_corrected: out.report.bytes_corrected as u32,
            written: out.report.map.as_ref().map(|m| pv_core::plan::written_of(m, &out.report.bits)),
            map: out.report.map.map(Into::into),
        }
    }
}

impl From<CarrierMap> for CarrierLayout {
    fn from(m: CarrierMap) -> Self {
        match m {
            CarrierMap::Blocks { columns, rows, frames } => Self::Blocks {
                columns: columns as u32,
                rows: rows as u32,
                frames: frames.into_iter().map(|f| f as u32).collect(),
            },
            CarrierMap::Cells { block_ms, bands, pilot_every, chunk_blocks, cells } => Self::Cells {
                block_ms,
                bands: bands.into_iter().flat_map(|(lo, hi)| [lo, hi]).collect(),
                pilot_every: pilot_every as u32,
                chunk_blocks: chunk_blocks as u32,
                cells: cells.into_iter().flat_map(|(b, k)| [b as u32, k as u32]).collect(),
            },
        }
    }
}

impl From<pv_core::plan::SealPlan> for SealPlan {
    fn from(p: pv_core::plan::SealPlan) -> Self {
        Self { bits: p.bits, written: p.written, map: p.map.into(), layout: p.layout as u32 }
    }
}

impl UnlockWith {
    fn as_unlock(&self) -> Unlock<'_> {
        Unlock { password: self.password.as_deref(), identity: self.identity.as_deref(), time: self.time.as_deref() }
    }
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
            E::TooLong { max_seconds } => Self::TooLong { max_seconds },
        }
    }
}

fn sealing(lock: SealLock, sender: Option<SealSender>) -> Result<(LockSpec, Option<pv_core::Sender>), EngineError> {
    let spec = match lock {
        SealLock::Open => LockSpec::Open,
        SealLock::Password { password, hint } => LockSpec::Password { password, hint },
        SealLock::Recipient { public } => LockSpec::Recipient { public: key32(&public)? },
        SealLock::Time { squarings } => LockSpec::TimeLock { squarings },
    };
    let sender = match sender {
        Some(s) => Some(pv_core::Sender { secret: key32(&s.secret)?, name: s.name }),
        None => None,
    };
    Ok((spec, sender))
}

fn verdicts(report: Vec<(Channel, Verdict)>) -> Vec<ChannelSurvival> {
    report.into_iter().map(|(c, v)| ChannelSurvival { channel: c.into(), verdict: v.into() }).collect()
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
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_core::seal_image(&image(width, height, rgba)?, &message, &spec, sender.as_ref())?.pixels)
}

/// The exact bits sealing `message` in a `width`×`height` photo writes, and where.
pub fn plan_image(
    width: u32,
    height: u32,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<SealPlan, EngineError> {
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_core::plan::plan_image(width, height, &message, &spec, sender.as_ref())?.into())
}

/// Writes the bits of a [`plan_image`]; returns the new RGBA pixels.
pub fn seal_image_with(width: u32, height: u32, rgba: Vec<u8>, bits: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::api::seal_image_with(&image(width, height, rgba)?, &bits)?.pixels)
}

/// Reads lock kind and hint without opening the message.
pub fn inspect_image(width: u32, height: u32, rgba: Vec<u8>) -> Result<InspectResult, EngineError> {
    Ok(pv_core::api::inspect_image(&image(width, height, rgba)?)?.into())
}

/// Finds and opens the hidden message.
pub fn reveal_image(width: u32, height: u32, rgba: Vec<u8>, unlock: UnlockWith) -> Result<RevealResult, EngineError> {
    Ok(pv_core::reveal_image(&image(width, height, rgba)?, &unlock.as_unlock())?.into())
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
    Ok(verdicts(pv_core::survival(&image(width, height, rgba)?)?))
}

/// Whether a file is an image, an audio clip or a video; `None` if PixelVault cannot read it.
#[flutter_rust_bridge::frb(sync)]
pub fn media_kind(file: Vec<u8>) -> Option<FileKind> {
    pv_core::media::kind(&file).map(|k| match k {
        pv_core::media::Kind::Image => FileKind::Image,
        pv_core::media::Kind::Audio => FileKind::Audio,
        pv_core::media::Kind::Video => FileKind::Video,
    })
}

// ---------------------------------------------------------------- audio

/// Decodes a picked audio file and describes it (length, spectrogram).
pub fn audio_info(file: Vec<u8>) -> Result<AudioClip, EngineError> {
    let i = pv_core::api::audio_info(&file)?;
    Ok(AudioClip {
        rate: i.rate,
        channels: i.channels,
        frames: i.frames as u64,
        duration_ms: i.duration_ms,
        spectrum: i.spectrum,
        columns: i.columns as u32,
        rows: pv_core::api::SPECTRUM_ROWS as u32,
        detail: Some(i.detail),
        wave: Some(i.wave),
    })
}

/// Maximum message bytes (UTF-8) for a clip of `frames` samples at `rate`.
#[flutter_rust_bridge::frb(sync)]
pub fn audio_message_capacity(
    frames: u64,
    rate: u32,
    lock: FoundLock,
    hint_bytes: u32,
    sender_name_bytes: Option<u32>,
) -> u32 {
    pv_core::api::audio_message_capacity(
        frames as usize,
        rate,
        lock.into(),
        hint_bytes as usize,
        sender_name_bytes.map(|n| n as usize),
    ) as u32
}

/// Hides `message` in an audio file; returns the sealed clip as WAV.
pub fn seal_audio(
    file: Vec<u8>,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<Vec<u8>, EngineError> {
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_core::api::seal_audio(&file, &message, &spec, sender.as_ref())?)
}

/// The exact bits sealing `message` in a clip of `frames` samples at `rate` writes, and where.
pub fn plan_audio(
    frames: u64,
    rate: u32,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<SealPlan, EngineError> {
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_core::plan::plan_audio(frames as usize, rate, &message, &spec, sender.as_ref())?.into())
}

/// Writes the bits of a [`plan_audio`] with its layout; returns the sealed WAV.
pub fn seal_audio_with(file: Vec<u8>, bits: Vec<u8>, layout: u32) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::api::seal_audio_with(&file, &bits, layout as usize)?)
}

/// Lock and hint of the secret in an audio file.
pub fn inspect_audio(file: Vec<u8>) -> Result<InspectResult, EngineError> {
    Ok(pv_core::api::inspect_audio(&file)?.into())
}

/// Finds and opens the message in an audio file.
pub fn reveal_audio(file: Vec<u8>, unlock: UnlockWith) -> Result<RevealResult, EngineError> {
    Ok(pv_core::api::reveal_audio(&file, &unlock.as_unlock())?.into())
}

/// Whether the message in a sealed audio file survives each app's voice notes.
pub fn audio_survival(file: Vec<u8>) -> Result<Vec<ChannelSurvival>, EngineError> {
    Ok(verdicts(pv_core::api::audio_survival(&file)?))
}

// ---------------------------------------------------------------- video

/// Reads a picked video: sealed size, length, sound and a poster frame.
pub fn video_info(file: Vec<u8>) -> Result<VideoClip, EngineError> {
    let i = pv_video::video_info(&file)?;
    Ok(VideoClip {
        width: i.width as u32,
        height: i.height as u32,
        frames: i.frames as u32,
        duration_ms: i.duration_ms,
        has_audio: i.has_audio,
        poster: i.poster.into(),
        strip: Some(i.strip.into_iter().map(Into::into).collect()),
    })
}

/// Maximum message bytes (UTF-8) for a sealed video of `frames` frames of `width`×`height`.
#[flutter_rust_bridge::frb(sync)]
pub fn video_message_capacity(
    frames: u32,
    width: u32,
    height: u32,
    lock: FoundLock,
    hint_bytes: u32,
    sender_name_bytes: Option<u32>,
) -> u32 {
    pv_video::video_message_capacity(
        frames as usize,
        width as usize,
        height as usize,
        lock.into(),
        hint_bytes as usize,
        sender_name_bytes.map(|n| n as usize),
    ) as u32
}

/// Hides `message` in a video; returns the sealed MP4.
pub fn seal_video(
    file: Vec<u8>,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<Vec<u8>, EngineError> {
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_video::seal_video(&file, &message, &spec, sender.as_ref())?)
}

/// The exact bits sealing `message` in a video writes, and where.
pub fn plan_video(
    file: Vec<u8>,
    message: String,
    lock: SealLock,
    sender: Option<SealSender>,
) -> Result<SealPlan, EngineError> {
    let (spec, sender) = sealing(lock, sender)?;
    Ok(pv_video::plan_video(&file, &message, &spec, sender.as_ref())?.into())
}

/// Writes the bits of a [`plan_video`]; returns the sealed MP4.
pub fn seal_video_with(file: Vec<u8>, bits: Vec<u8>) -> Result<Vec<u8>, EngineError> {
    Ok(pv_video::seal_video_with(&file, &bits)?)
}

/// Lock and hint of the secret in a video.
pub fn inspect_video(file: Vec<u8>) -> Result<InspectResult, EngineError> {
    Ok(pv_video::inspect_video(&file)?.into())
}

/// Finds and opens the message in a video.
pub fn reveal_video(file: Vec<u8>, unlock: UnlockWith) -> Result<RevealResult, EngineError> {
    Ok(pv_video::reveal_video(&file, &unlock.as_unlock())?.into())
}

/// Whether the message in a sealed video survives each app.
pub fn video_survival(file: Vec<u8>) -> Result<Vec<ChannelSurvival>, EngineError> {
    Ok(verdicts(pv_video::video_survival(&file)?))
}

// ---------------------------------------------------------------- time lock

/// Squarings that take about `seconds` on this phone (measured now).
pub fn time_lock_squarings(seconds: u32) -> u64 {
    pv_core::api::time_lock_squarings(seconds)
}

/// Advances a "Tiempo" puzzle by `steps` squarings; `x` is `None` at the start.
pub fn time_lock_step(modulus: Vec<u8>, x: Option<Vec<u8>>, steps: u64) -> Result<Vec<u8>, EngineError> {
    Ok(pv_core::api::time_lock_step(&modulus, x.as_deref(), steps)?)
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
        assert!(matches!(reveal_image(w, h, sealed.clone(), UnlockWith::default()), Err(EngineError::WrongKey)));
        let out = reveal_image(w, h, sealed, UnlockWith { password: Some("k".into()), ..Default::default() }).unwrap();
        assert_eq!(out.message, "hola");
        assert!(out.bits_read > 0);
    }

    #[test]
    fn errors_translate() {
        assert!(matches!(reveal_image(16, 16, cover(16, 16), UnlockWith::default()), Err(EngineError::NotFound)));
        assert!(matches!(reveal_image(2, 2, vec![0; 3], UnlockWith::default()), Err(EngineError::InvalidInput { .. })));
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
        let out = reveal_image(w, h, sealed.clone(), UnlockWith { identity: Some(bea.clone()), ..Default::default() })
            .unwrap();
        let from = out.sender.unwrap();
        assert_eq!((out.message.as_str(), from.name.as_str(), from.verified), ("hola", "Ana", true));
        assert_eq!(from.public, ana_pub);
        assert!(matches!(
            reveal_image(w, h, sealed, UnlockWith { identity: Some(ana.clone()), ..Default::default() }),
            Err(EngineError::NotForYou)
        ));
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

    /// A 40 s stereo clip with a few moving tones, as a WAV file.
    fn song() -> Vec<u8> {
        let rate = 44_100;
        let samples: Vec<f32> = (0..rate as usize * 40)
            .flat_map(|i| {
                let t = i as f32 / rate as f32;
                let f = [220.0, 330.0, 440.0, 550.0][(t * 2.0) as usize % 4];
                let v = 0.2 * (std::f32::consts::TAU * f * t).sin()
                    + 0.1 * (std::f32::consts::TAU * f * 2.5 * t).sin()
                    + 0.05 * (std::f32::consts::TAU * 1_900.0 * t).sin();
                [v, v * 0.8]
            })
            .collect();
        pv_core::media::sound::encode_wav(&pv_core::media::audio::Pcm::new(rate, 2, samples).unwrap())
    }

    #[test]
    fn audio_seal_inspect_reveal() {
        let file = song();
        let clip = audio_info(file.clone()).unwrap();
        assert_eq!((clip.rate, clip.channels, clip.duration_ms), (44_100, 2, 40_000));
        assert_eq!(clip.spectrum.len() as u32, clip.columns * clip.rows);
        let cap = audio_message_capacity(clip.frames, clip.rate, FoundLock::Password, 5, None);
        assert!(cap > 4, "{cap}");
        let lock = SealLock::Password { password: "k".into(), hint: "pista".into() };
        let sealed = seal_audio(file.clone(), "hola".into(), lock, None).unwrap();
        let info = inspect_audio(sealed.clone()).unwrap();
        assert_eq!((info.lock, info.hint.as_str(), info.time), (FoundLock::Password, "pista", None));
        let out =
            reveal_audio(sealed.clone(), UnlockWith { password: Some("k".into()), ..Default::default() }).unwrap();
        assert_eq!(out.message, "hola");
        assert!(out.blocks_read > 0);
        assert_eq!(audio_survival(sealed).unwrap().len(), 3);
        assert!(matches!(reveal_audio(file, UnlockWith::default()), Err(EngineError::NotFound)));
        assert!(matches!(audio_info(vec![1, 2, 3]), Err(EngineError::UnreadableMedia)));
        assert_eq!(media_kind(song()), Some(FileKind::Audio));
        assert_eq!(media_kind(vec![1, 2, 3]), None);
    }

    #[test]
    fn video_seal_inspect_reveal() {
        let file = include_bytes!("../../../pv_video/tests/fixtures/high_bframes_rotated.mp4").to_vec();
        let clip = video_info(file.clone()).unwrap();
        assert_eq!((clip.width, clip.height, clip.frames, clip.has_audio), (176, 320, 30, true));
        assert_eq!((clip.poster.width, clip.poster.height), (176, 320));
        let cap = video_message_capacity(clip.frames, clip.width, clip.height, FoundLock::Open, 0, None);
        assert!(cap > 100, "{cap}");
        let sealed = seal_video(file.clone(), "hola".into(), SealLock::Open, None).unwrap();
        assert_eq!(inspect_video(sealed.clone()).unwrap().lock, FoundLock::Open);
        assert_eq!(reveal_video(sealed.clone(), UnlockWith::default()).unwrap().message, "hola");
        assert_eq!(video_survival(sealed).unwrap().len(), 3);
        assert!(matches!(reveal_video(file.clone(), UnlockWith::default()), Err(EngineError::NotFound)));
        assert!(matches!(video_info(vec![1, 2, 3]), Err(EngineError::UnreadableMedia)));
        assert_eq!(media_kind(file), Some(FileKind::Video));
        assert_eq!(media_kind(encode_png(8, 8, cover(8, 8)).unwrap()), Some(FileKind::Image));
    }

    #[test]
    fn planned_seals_through_the_bridge() {
        let (w, h) = (320, 240);
        let plan = plan_image(w, h, "hola".into(), SealLock::Open, None).unwrap();
        assert!(matches!(&plan.map, CarrierLayout::Blocks { columns: 40, rows: 30, frames } if frames == &[0]));
        assert_eq!(plan.written, plan.bits);
        let sealed = seal_image_with(w, h, cover(w, h), plan.bits.clone()).unwrap();
        let out = reveal_image(w, h, sealed, UnlockWith::default()).unwrap();
        assert_eq!((out.message.as_str(), out.written.as_ref()), ("hola", Some(&plan.bits)));
        assert!(matches!(out.map, Some(CarrierLayout::Blocks { .. })));
        assert!(matches!(
            plan_image(16, 16, "x".repeat(50), SealLock::Open, None),
            Err(EngineError::CapacityExceeded { .. })
        ));

        let file = song();
        let clip = audio_info(file.clone()).unwrap();
        assert_eq!(clip.wave.unwrap().len(), 2 * 40_000 / 20);
        assert_eq!(clip.detail.unwrap().len(), 16 * 40_000 / 40);
        let plan = plan_audio(clip.frames, clip.rate, "hola".into(), SealLock::Open, None).unwrap();
        let CarrierLayout::Cells { bands, cells, .. } = &plan.map else { panic!("audio maps to cells") };
        assert_eq!(cells.len(), 2 * plan.written.len());
        assert_eq!(bands.len() % 2, 0);
        let sealed = seal_audio_with(file, plan.bits.clone(), plan.layout).unwrap();
        let out = reveal_audio(sealed, UnlockWith::default()).unwrap();
        // What the cells held, as read: the same length, a few bits off that the code repairs.
        let read = out.written.unwrap();
        assert_eq!((out.message.as_str(), read.len()), ("hola", plan.written.len()));
        let off = read.iter().zip(&plan.written).filter(|(a, b)| a != b).count();
        assert!(off * 10 < plan.written.len(), "{off}");
        assert!(matches!(out.map, Some(CarrierLayout::Cells { .. })));

        let file = include_bytes!("../../../pv_video/tests/fixtures/high_bframes_rotated.mp4").to_vec();
        let clip = video_info(file.clone()).unwrap();
        let strip = clip.strip.unwrap();
        assert!(!strip.is_empty() && strip.len() <= 12);
        let plan = plan_video(file.clone(), "hola".into(), SealLock::Open, None).unwrap();
        let sealed = seal_video_with(file, plan.bits.clone()).unwrap();
        let out = reveal_video(sealed, UnlockWith::default()).unwrap();
        assert_eq!((out.message.as_str(), out.written.as_ref()), ("hola", Some(&plan.bits)));
    }

    #[test]
    fn time_lock_through_the_bridge() {
        let (w, h) = (640, 480);
        let sealed = seal_image(w, h, cover(w, h), "hola".into(), SealLock::Time { squarings: 50 }, None).unwrap();
        let puzzle = inspect_image(w, h, sealed.clone()).unwrap().time.unwrap();
        assert_eq!(puzzle.squarings, 50);
        let half = time_lock_step(puzzle.modulus.clone(), None, 20).unwrap();
        let done = time_lock_step(puzzle.modulus, Some(half), 30).unwrap();
        let out = reveal_image(w, h, sealed, UnlockWith { time: Some(done), ..Default::default() }).unwrap();
        assert_eq!((out.message.as_str(), out.lock), ("hola", FoundLock::TimeLock));
        assert!(time_lock_squarings(1) > 0);
        assert!(time_lock_step(vec![], None, 1).is_err());
        assert_eq!(
            EngineError::from(pv_core::Error::TooLong { max_seconds: 60 }),
            EngineError::TooLong { max_seconds: 60 }
        );
    }
}
