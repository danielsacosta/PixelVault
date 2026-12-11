//! Public engine API. The Flutter bridge (`pv_bridge`) and the video crate
//! (`pv_video`) only call these functions.
//!
//! Every carrier follows the same path: [`seal_bits`] turns a message into a
//! framed bit stream, the carrier writes it; [`read_bits`] finds it again and
//! [`open`] unlocks it. Image and audio files are handled here end to end.

use crate::connect;
use crate::container::{self, Container};
use crate::crypto::{self, KdfParams};
use crate::error::{Error, Result};
use crate::frame::{self, Spec};
use crate::identity::{self, KEY_LEN};
use crate::lock::{LockKind, LockSpec};
use crate::media::audio::{self, Layout, Pcm};
use crate::media::{codec, image, sound, RgbaImage};
use crate::payload::{self, Card};
use crate::plan::CarrierMap;
use crate::survival::{self, Channel, Verdict};
use crate::timelock::{self, Puzzle};

/// What happened while revealing; drives the reveal animation with real data.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RevealReport {
    pub lock: LockKind,
    /// Carrier units read: 8×8 blocks (image, video) or time blocks (audio).
    pub blocks_read: usize,
    pub bits_read: usize,
    pub bytes_corrected: usize,
    /// The framed bits read, before Reed-Solomon repaired them.
    pub bits: Vec<u8>,
    /// Where they were read from; set by each carrier.
    pub map: Option<CarrierMap>,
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

/// Lock and hint of a hidden message, without opening it. A time lock also
/// says what has to be computed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inspection {
    pub lock: LockKind,
    pub hint: String,
    pub time: Option<Puzzle>,
}

/// The sealer's identity: its secret key and the name it signs with.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sender {
    pub secret: [u8; KEY_LEN],
    pub name: String,
}

/// What the opener brings: the answer ("Clave"), this phone's identity
/// ("Solo para") or the finished squaring ("Tiempo").
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Unlock<'a> {
    pub password: Option<&'a str>,
    pub identity: Option<&'a [u8]>,
    pub time: Option<&'a [u8]>,
}

impl<'a> Unlock<'a> {
    /// Nothing: opens "Libre" only.
    pub const NONE: Unlock<'static> = Unlock { password: None, identity: None, time: None };

    pub fn password(password: &'a str) -> Self {
        Self { password: Some(password), ..Default::default() }
    }

    pub fn identity(identity: &'a [u8]) -> Self {
        Self { identity: Some(identity), ..Default::default() }
    }

    pub fn time(solution: &'a [u8]) -> Self {
        Self { time: Some(solution), ..Default::default() }
    }
}

/// A container found in a carrier, before it is opened.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Found {
    pub container: Container,
    pub report: RevealReport,
}

/// Bytes a lock adds around the payload. Locks that cannot seal yet have none.
fn lock_overhead(lock: LockKind) -> Option<usize> {
    match lock {
        LockKind::Open => Some(0),
        LockKind::Password => Some(crypto::OVERHEAD),
        LockKind::Recipient => Some(identity::RECIPIENT_OVERHEAD),
        LockKind::TimeLock => Some(timelock::OVERHEAD),
        LockKind::Shares => None,
    }
}

/// Message bytes (UTF-8) that fit in a container of `container_bytes` with
/// this lock, a hint of `hint_bytes` and, if signing, a sender name.
pub fn message_capacity_in(
    container_bytes: usize,
    lock: LockKind,
    hint_bytes: usize,
    sender_name_bytes: Option<usize>,
) -> usize {
    let Some(lock_bytes) = lock_overhead(lock) else { return 0 };
    let used = container::OVERHEAD + hint_bytes + payload::overhead(sender_name_bytes) + lock_bytes;
    container_bytes.saturating_sub(used)
}

/// Maximum message size in UTF-8 bytes for a `w`×`h` image with this lock,
/// a hint of `hint_bytes` and, if signing, a sender name of `sender_name_bytes`.
pub fn message_capacity(w: u32, h: u32, lock: LockKind, hint_bytes: usize, sender_name_bytes: Option<usize>) -> usize {
    let bits = image::capacity_bits(w, h);
    message_capacity_in(frame::PLAIN.container_capacity(bits), lock, hint_bytes, sender_name_bytes)
}

/// Maximum message size in bytes for an open lock without a sender card.
pub fn capacity_image(w: u32, h: u32) -> usize {
    message_capacity(w, h, LockKind::Open, 0, None)
}

fn kdf() -> KdfParams {
    KdfParams::PRODUCTION
}

/// The framed bit stream that hides `message` with `lock`. With `sender`, the
/// secret carries your card (public key and name); "Solo para" requires it.
pub fn seal_bits(message: &str, lock: &LockSpec, sender: Option<&Sender>, spec: Spec) -> Result<Vec<u8>> {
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
        LockSpec::TimeLock { squarings } => (timelock::seal(&payload, *squarings)?, String::new()),
    };
    let container = Container { version: container::VERSION, lock: lock.kind(), hint, body }.encode()?;
    if container.len() > spec.max_container() {
        return Err(Error::CapacityExceeded { needed: container.len(), available: spec.max_container() });
    }
    Ok(spec.build(&container))
}

pub(crate) fn check_room(bits: &[u8], available: usize) -> Result<()> {
    if bits.len() > available {
        return Err(Error::CapacityExceeded { needed: bits.len().div_ceil(8), available: available / 8 });
    }
    Ok(())
}

/// Finds the container in a carrier of `available` bits. `read(n)` returns the
/// first `n` bits; it is called twice (the length, then the whole frame).
pub fn read_bits(spec: Spec, available: usize, mut read: impl FnMut(usize) -> Vec<u8>) -> Result<Found> {
    let len = spec.read_len(&read(spec.len_bits().min(available)))?;
    let need = spec.frame_bits(len);
    if need > available {
        return Err(Error::NotFound);
    }
    let bits = read(need);
    let parsed = spec.parse(&bits)?;
    let container = Container::decode(&parsed.container)?;
    let report = RevealReport {
        lock: container.lock,
        blocks_read: need,
        bits_read: need,
        bytes_corrected: parsed.bytes_corrected,
        bits,
        map: None,
    };
    Ok(Found { container, report })
}

/// Lock, hint and (for "Tiempo") the puzzle of a found container.
pub fn inspect(found: &Found) -> Result<Inspection> {
    let c = &found.container;
    let time = if c.lock == LockKind::TimeLock { Some(timelock::puzzle(&c.body)?) } else { None };
    Ok(Inspection { lock: c.lock, hint: c.hint.clone(), time })
}

/// Opens a found container.
pub fn open(found: Found, unlock: &Unlock) -> Result<RevealOutput> {
    let Found { container: c, report } = found;
    let (bytes, proven) = match c.lock {
        LockKind::Open => (c.body, None),
        LockKind::Password => (crypto::open(&c.body, unlock.password.ok_or(Error::WrongKey)?, kdf())?, None),
        LockKind::Recipient => {
            let (from, plain) = identity::open_from(unlock.identity.ok_or(Error::NotForYou)?, &c.body)?;
            (plain, Some(from))
        }
        LockKind::TimeLock => (timelock::open(&c.body, unlock.time.ok_or(Error::WrongKey)?)?, None),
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

// ---------------------------------------------------------------- image

/// Hides `message` in a copy of `cover`.
pub fn seal_image(cover: &RgbaImage, message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<RgbaImage> {
    seal_image_with(cover, &seal_bits(message, lock, sender, frame::PLAIN)?)
}

/// Writes the bits of a [`crate::plan::plan_image`] into a copy of `cover`.
pub fn seal_image_with(cover: &RgbaImage, bits: &[u8]) -> Result<RgbaImage> {
    check_room(bits, image::capacity_bits(cover.width, cover.height))?;
    let mut out = cover.clone();
    image::embed(&mut out, bits);
    Ok(out)
}

fn read_image(img: &RgbaImage) -> Result<Found> {
    let mut found =
        read_bits(frame::PLAIN, image::capacity_bits(img.width, img.height), |n| image::extract(img, 0, n))?;
    found.report.map = Some(CarrierMap::image(img.width as usize, img.height as usize));
    Ok(found)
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
    read_image(sealed)?;
    survival::PROFILES
        .iter()
        .map(|p| Ok((p.channel, survival::simulate(sealed, p, |img| read_image(img).is_ok())?)))
        .collect()
}

/// Reads lock kind and hint so the UI can ask for the right key.
pub fn inspect_image(img: &RgbaImage) -> Result<Inspection> {
    inspect(&read_image(img)?)
}

/// Finds and opens the message hidden in `img`.
pub fn reveal_image(img: &RgbaImage, unlock: &Unlock) -> Result<RevealOutput> {
    open(read_image(img)?, unlock)
}

// ---------------------------------------------------------------- audio

/// Rows of the spectrogram the app draws.
pub const SPECTRUM_ROWS: usize = 16;
/// Most columns of the spectrogram the app draws.
pub const SPECTRUM_COLUMNS: usize = 64;
const PREVIEW: Layout = Layout {
    block_ms: DETAIL_MS,
    bands: &[
        (60.0, 120.0),
        (120.0, 200.0),
        (200.0, 300.0),
        (300.0, 450.0),
        (450.0, 650.0),
        (650.0, 900.0),
        (900.0, 1_200.0),
        (1_200.0, 1_600.0),
        (1_600.0, 2_100.0),
        (2_100.0, 2_700.0),
        (2_700.0, 3_400.0),
        (3_400.0, 4_200.0),
        (4_200.0, 5_200.0),
        (5_200.0, 6_400.0),
        (6_400.0, 7_800.0),
        (7_800.0, 9_600.0),
    ],
    step_db: 1.0,
    pilot_every: 4,
};

/// What the app shows of an audio clip before sealing.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AudioInfo {
    pub rate: u32,
    pub channels: u16,
    pub frames: usize,
    pub duration_ms: u64,
    /// `columns` × [`SPECTRUM_ROWS`] levels (0–255), column by column, low band first.
    pub spectrum: Vec<u8>,
    pub columns: usize,
    /// The whole clip block by block ([`DETAIL_MS`] each): [`SPECTRUM_ROWS`]
    /// levels per block, low band first, on the same scale as `spectrum`.
    pub detail: Vec<u8>,
    /// The waveform: a (lowest, highest) sample pair per [`WAVE_MS`], 0–255 with 128 as silence.
    pub wave: Vec<u8>,
}

/// Length of a block of [`AudioInfo::detail`], in ms.
pub const DETAIL_MS: u32 = 40;
/// Length of a pair of [`AudioInfo::wave`], in ms.
pub const WAVE_MS: u32 = 20;

/// dB to a 0–255 level, 60 dB below the loudest band being 0.
fn level(v: f32, top: f32) -> u8 {
    (((v - top + 60.0) / 60.0).clamp(0.0, 1.0) * 255.0).round() as u8
}

/// The waveform as (min, max) pairs per [`WAVE_MS`].
fn waveform(pcm: &Pcm) -> Vec<u8> {
    let per = (pcm.rate * WAVE_MS / 1000).max(1) as usize;
    let byte = |v: f32| ((v.clamp(-1.0, 1.0) + 1.0) * 127.5).round() as u8;
    pcm.mono()
        .chunks(per)
        .flat_map(|c| {
            let (lo, hi) = c.iter().fold((f32::MAX, f32::MIN), |(lo, hi), &v| (lo.min(v), hi.max(v)));
            [byte(lo), byte(hi)]
        })
        .collect()
}

/// Every block of the clip, [`SPECTRUM_ROWS`] levels each.
fn detail(rows: &[Vec<f32>]) -> Vec<u8> {
    let loudest = rows.iter().flatten().copied().fold(f32::MIN, f32::max);
    rows.iter().flatten().map(|&v| level(v, loudest)).collect()
}

#[cfg(test)]
fn spectrum(pcm: &Pcm) -> (Vec<u8>, usize) {
    spectrum_of(&PREVIEW.spectrogram(pcm))
}

/// The spectrum the hide screen draws, from the clip's block rows.
fn spectrum_of(rows: &[Vec<f32>]) -> (Vec<u8>, usize) {
    if rows.is_empty() {
        return (Vec::new(), 0);
    }
    let columns = rows.len().min(SPECTRUM_COLUMNS);
    let per = rows.len() as f32 / columns as f32;
    let cols: Vec<Vec<f32>> = (0..columns)
        .map(|c| {
            let group =
                &rows[(c as f32 * per) as usize..(((c + 1) as f32 * per) as usize).max((c as f32 * per) as usize + 1)];
            (0..SPECTRUM_ROWS).map(|r| group.iter().map(|b| b[r]).sum::<f32>() / group.len() as f32).collect()
        })
        .collect();
    let top = cols.iter().flatten().copied().fold(f32::MIN, f32::max);
    let levels = cols.iter().flatten().map(|&v| level(v, top)).collect();
    (levels, columns)
}

/// Decodes an audio file the user picked and describes it.
pub fn audio_info(file: &[u8]) -> Result<AudioInfo> {
    let pcm = sound::decode(file)?;
    let rows = PREVIEW.spectrogram(&pcm);
    let (spectrum, columns) = spectrum_of(&rows);
    let detail = detail(&rows);
    Ok(AudioInfo {
        rate: pcm.rate,
        channels: pcm.channels,
        frames: pcm.frames(),
        duration_ms: pcm.duration_ms(),
        spectrum,
        columns,
        detail,
        wave: waveform(&pcm),
    })
}

/// Maximum message size in UTF-8 bytes for a clip of `frames` samples at
/// `rate`, using the layout with the most room.
pub fn audio_message_capacity(
    frames: usize,
    rate: u32,
    lock: LockKind,
    hint_bytes: usize,
    sender_name_bytes: Option<usize>,
) -> usize {
    audio::LAYOUTS
        .iter()
        .map(|l| {
            message_capacity_in(
                frame::CODED.container_capacity(l.capacity_bits(frames, rate)),
                lock,
                hint_bytes,
                sender_name_bytes,
            )
        })
        .max()
        .unwrap_or(0)
}

/// Hides `message` in an audio file. Returns the sealed clip as a WAV file.
/// Uses the voice-note-proof layout when the message fits, else the dense one.
pub fn seal_audio(file: &[u8], message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<Vec<u8>> {
    let pcm = sound::decode(file)?;
    let bits = seal_bits(message, lock, sender, frame::CODED)?;
    Ok(sound::encode_wav(&seal_pcm(pcm, &bits, &audio::LAYOUTS)?))
}

/// Writes the bits of a [`crate::plan::plan_audio`] into an audio file,
/// with its `layout` first (the other one only if that clip cannot read it back).
pub fn seal_audio_with(file: &[u8], bits: &[u8], layout: usize) -> Result<Vec<u8>> {
    let first = *audio::LAYOUTS.get(layout).ok_or(Error::InvalidInput("unknown audio layout"))?;
    let order: Vec<Layout> =
        std::iter::once(first).chain(audio::LAYOUTS.iter().copied().filter(|l| *l != first)).collect();
    Ok(sound::encode_wav(&seal_pcm(sound::decode(file)?, bits, &order)?))
}

/// Writes `bits` with the first of `layouts` they fit in and that reads back;
/// a clip none of them can carry the message in is refused.
///
/// Only the start of the clip that the bits touch ([`Layout::frames_touched`])
/// is copied, written and read back; it then replaces that part of `pcm`. A
/// 10-minute clip is never copied whole.
fn seal_pcm(mut pcm: Pcm, bits: &[u8], layouts: &[Layout]) -> Result<Pcm> {
    let room = |l: &Layout| l.capacity_bits(pcm.frames(), pcm.rate);
    let fitted: Vec<&Layout> = layouts.iter().filter(|l| bits.len() <= room(l)).collect();
    if fitted.is_empty() {
        let most = layouts.iter().map(room).max().unwrap_or(0);
        return Err(Error::CapacityExceeded { needed: bits.len().div_ceil(8), available: most / 8 });
    }
    for layout in fitted {
        let mut head = pcm.head(layout.frames_touched(bits.len(), pcm.rate));
        layout.embed(&mut head, bits);
        sound::quantize(&mut head);
        if read_audio_with(&head, std::slice::from_ref(layout)).is_ok() {
            pcm.samples[..head.samples.len()].copy_from_slice(&head.samples);
            return Ok(pcm);
        }
    }
    Err(Error::Unsupported("this clip cannot carry the message"))
}

/// Finds the frame in `pcm`, trying each layout in turn.
fn read_audio(pcm: &Pcm) -> Result<Found> {
    read_audio_with(pcm, &audio::LAYOUTS).map(|(found, _)| found)
}

/// The frame and the layout it was found with.
fn read_audio_with(pcm: &Pcm, layouts: &[Layout]) -> Result<(Found, Layout)> {
    let mut last = Error::NotFound;
    for layout in layouts {
        let available = layout.capacity_bits(pcm.frames(), pcm.rate);
        match read_bits(frame::CODED, available, |n| layout.extract(pcm, n)) {
            Ok(mut found) => {
                found.report.blocks_read = pcm.frames() / layout.block_len(pcm.rate);
                found.report.map = Some(CarrierMap::audio(layout, crate::plan::audio_written(found.report.bits_read)));
                return Ok((found, *layout));
            }
            Err(Error::NotFound) => {}
            Err(e) => last = e,
        }
    }
    Err(last)
}

/// Reads lock kind and hint of the secret in an audio file.
pub fn inspect_audio(file: &[u8]) -> Result<Inspection> {
    inspect(&read_audio(&sound::decode(file)?)?)
}

/// Finds and opens the message hidden in an audio file.
pub fn reveal_audio(file: &[u8], unlock: &Unlock) -> Result<RevealOutput> {
    open(read_audio(&sound::decode(file)?)?, unlock)
}

/// Whether the message in a sealed audio file survives each app's voice notes.
///
/// Only the part of the clip that holds the message (plus one chunk of margin)
/// goes through each app's codec: the rest cannot change the verdict, and
/// running a 10-minute clip through Opus twice would take far longer.
pub fn audio_survival(file: &[u8]) -> Result<Vec<(Channel, Verdict)>> {
    let pcm = sound::decode(file)?;
    let (found, layout) = read_audio_with(&pcm, &audio::LAYOUTS)?;
    let margin = audio::CHUNK_BLOCKS * layout.block_len(pcm.rate);
    let head = pcm.head(layout.frames_touched(found.report.bits_read, pcm.rate) + margin);
    survival::VOICE_PROFILES
        .iter()
        .map(|&(channel, codec)| Ok((channel, survival::simulate_voice(&head, codec, |got| read_audio(got).is_ok())?)))
        .collect()
}

// ---------------------------------------------------------------- time lock

/// Squarings that take about `seconds` on this phone (its speed measured
/// for a quarter second). The opener's phone may be faster or slower.
pub fn time_lock_squarings(seconds: u32) -> u64 {
    let rate = timelock::rate(std::time::Duration::from_millis(250));
    ((rate * seconds as f64).round() as u64).max(1)
}

/// Advances a time-lock squaring: `x` (the start when `None`) squared
/// `steps` times modulo `modulus`.
pub fn time_lock_step(modulus: &[u8], x: Option<&[u8]>, steps: u64) -> Result<Vec<u8>> {
    timelock::step(modulus, x.unwrap_or(&[timelock::START]), steps)
}

// ---------------------------------------------------------------- identity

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
        let out = reveal_image(&sealed, &Unlock::NONE).unwrap();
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
        assert_eq!(reveal_image(&sealed, &Unlock::password("otra")).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, &Unlock::NONE).unwrap_err(), Error::WrongKey);
        assert_eq!(reveal_image(&sealed, &Unlock::password("concierto")).unwrap().message, MSG);
    }

    #[test]
    fn clean_image_has_nothing() {
        assert_eq!(reveal_image(&sample(320, 240), &Unlock::NONE).unwrap_err(), Error::NotFound);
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
        assert_eq!(reveal_image(&decode_image(&png).unwrap(), &Unlock::NONE).unwrap().message, MSG);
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
        let out = reveal_image(&sealed, &Unlock::identity(&bea)).unwrap();
        assert_eq!(out.message, MSG);
        let from = out.sender.unwrap();
        assert_eq!((from.name.as_str(), from.verified), ("Ana", true));
        assert_eq!(from.public, identity_public(&ana.secret).unwrap());
        assert_eq!(reveal_image(&sealed, &Unlock::identity(&identity_new())).unwrap_err(), Error::NotForYou);
        assert_eq!(reveal_image(&sealed, &Unlock::NONE).unwrap_err(), Error::NotForYou);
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
        let from = reveal_image(&sealed, &Unlock::NONE).unwrap().sender.unwrap();
        assert_eq!((from.name.as_str(), from.verified), ("Ana", false));
        let lock = LockSpec::Password { password: "k".into(), hint: String::new() };
        let sealed = seal_image(&sample(640, 480), MSG, &lock, Some(&ana)).unwrap();
        assert!(!reveal_image(&sealed, &Unlock::password("k")).unwrap().sender.unwrap().verified);
        let plain = seal_image(&sample(640, 480), MSG, &LockSpec::Open, None).unwrap();
        assert_eq!(reveal_image(&plain, &Unlock::NONE).unwrap().sender, None);
    }

    /// Seals a hand-made container, to test what other apps could write.
    fn with_container(c: Container) -> RgbaImage {
        let mut img = sample(640, 480);
        image::embed(&mut img, &frame::PLAIN.build(&c.encode().unwrap()));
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
        let out = reveal_image(&with_container(c), &Unlock::NONE).unwrap();
        assert_eq!((out.message.as_str(), out.sender), (MSG, None));
        let bad = Container { version: container::V1, lock: LockKind::Open, hint: String::new(), body: vec![0xff] };
        assert_eq!(reveal_image(&with_container(bad), &Unlock::NONE).unwrap_err(), Error::Corrupted);
    }

    #[test]
    fn a_recipient_card_must_match_who_sealed_it() {
        let (ana, bea) = (sender("Ana"), identity_new());
        let bea_pub = identity_public(&bea).unwrap();
        let liar = Card { public: identity_public(&identity_new()).unwrap(), name: "Ana".into() };
        let forged = identity::seal_to(&bea_pub, &ana.secret, &payload::encode(Some(&liar), MSG).unwrap()).unwrap();
        let c = Container { version: container::VERSION, lock: LockKind::Recipient, hint: String::new(), body: forged };
        assert_eq!(reveal_image(&with_container(c), &Unlock::identity(&bea)).unwrap_err(), Error::Corrupted);
        let anonymous = identity::seal_to(&bea_pub, &ana.secret, &payload::encode(None, MSG).unwrap()).unwrap();
        let c =
            Container { version: container::VERSION, lock: LockKind::Recipient, hint: String::new(), body: anonymous };
        assert_eq!(reveal_image(&with_container(c), &Unlock::identity(&bea)).unwrap_err(), Error::Corrupted);
    }

    #[test]
    fn shares_cannot_open_or_hold_yet() {
        let c = Container { version: container::VERSION, lock: LockKind::Shares, hint: String::new(), body: vec![0] };
        assert!(matches!(reveal_image(&with_container(c), &Unlock::NONE), Err(Error::Unsupported(_))));
        assert_eq!(message_capacity(640, 480, LockKind::Shares, 0, None), 0);
    }

    #[test]
    fn time_lock_opens_with_the_finished_squaring() {
        let lock = LockSpec::TimeLock { squarings: 200 };
        let sealed = seal_image(&sample(640, 480), MSG, &lock, Some(&sender("Ana"))).unwrap();
        let info = inspect_image(&sealed).unwrap();
        assert_eq!(info.lock, LockKind::TimeLock);
        let puzzle = info.time.unwrap();
        assert_eq!(puzzle.squarings, 200);
        assert_eq!(reveal_image(&sealed, &Unlock::NONE).unwrap_err(), Error::WrongKey);
        let early = time_lock_step(&puzzle.modulus, None, 199).unwrap();
        assert_eq!(reveal_image(&sealed, &Unlock::time(&early)).unwrap_err(), Error::WrongKey);
        let done = time_lock_step(&puzzle.modulus, Some(&early), 1).unwrap();
        let out = reveal_image(&sealed, &Unlock::time(&done)).unwrap();
        assert_eq!(out.message, MSG);
        assert!(!out.sender.unwrap().verified, "a time lock does not prove who sealed it");
        assert!(time_lock_squarings(1) > 100);
        assert!(time_lock_squarings(2) > time_lock_squarings(0));
        assert_eq!(
            inspect_image(&seal_image(&sample(640, 480), MSG, &LockSpec::Open, None).unwrap()).unwrap().time,
            None
        );
    }

    #[test]
    fn capacity_per_lock_matches_reality() {
        let (w, h) = (640, 480);
        let cover = sample(w, h);
        let ana = sender("Ana");
        let bea_pub = identity_public(&identity_new()).unwrap();
        let cases: [(LockSpec, Option<&Sender>); 4] = [
            (LockSpec::Open, Some(&ana)),
            (LockSpec::Password { password: "k".into(), hint: "pista ñ".into() }, None),
            (LockSpec::Recipient { public: bea_pub }, Some(&ana)),
            (LockSpec::TimeLock { squarings: 3 }, None),
        ];
        for (lock, from) in cases {
            let hint = match &lock {
                LockSpec::Password { hint, .. } => hint.len(),
                _ => 0,
            };
            let cap = message_capacity(w, h, lock.kind(), hint, from.map(|s| s.name.len()));
            assert!(cap > 50 && cap < capacity_image(w, h), "{lock:?}");
            assert!(seal_image(&cover, &"x".repeat(cap), &lock, from).is_ok(), "{lock:?}");
            assert!(seal_image(&cover, &"x".repeat(cap + 1), &lock, from).is_err(), "{lock:?}");
        }
    }

    mod audio_files {
        use super::*;
        use crate::media::audio::tests::music;

        fn wav(rate: u32, seconds: f32, channels: u16) -> Vec<u8> {
            sound::encode_wav(&music(rate, seconds, channels))
        }

        fn verdicts(file: &[u8]) -> Vec<(Channel, Verdict)> {
            audio_survival(file).unwrap()
        }

        #[test]
        fn a_ten_minute_clip_seals_only_its_start() {
            // 10 minutes: the longest clip the app takes (8 kHz keeps the test quick).
            let mut pcm = music(8_000, sound::MAX_SECONDS as f32, 1);
            sound::quantize(&mut pcm);
            let file = sound::encode_wav(&pcm);
            let sealed = seal_audio(&file, "Diez minutos", &LockSpec::Open, None).unwrap();
            assert_eq!(reveal_audio(&sealed, &Unlock::NONE).unwrap().message, "Diez minutos");
            let back = sound::decode(&sealed).unwrap();
            assert_eq!(back.frames(), pcm.frames());
            // Past the part the bits touch, the clip is exactly what came in.
            let bits = seal_bits("Diez minutos", &LockSpec::Open, None, frame::CODED).unwrap();
            let touched = audio::ROBUST.frames_touched(bits.len(), 8_000);
            assert!(touched < pcm.frames() / 4, "{touched}");
            let tail_moved =
                pcm.samples[touched..].iter().zip(&back.samples[touched..]).any(|(a, b)| (a - b).abs() > 1e-4);
            assert!(!tail_moved);
            let v = verdicts(&sealed);
            assert_eq!(v.len(), 3);
            assert!(v.contains(&(Channel::Direct, Verdict::Survives)));
        }

        #[test]
        fn a_clip_that_cannot_carry_the_message_is_refused() {
            let pcm = music(16_000, 60.0, 1);
            let bits = seal_bits("hola", &LockSpec::Open, None, frame::CODED).unwrap();
            // Bands above what 16 kHz audio holds: nothing can be written there.
            const DEAF: Layout = Layout {
                block_ms: 120,
                bands: &[(9_000.0, 9_500.0), (9_500.0, 10_000.0), (10_000.0, 10_500.0)],
                step_db: 7.0,
                pilot_every: 4,
            };
            assert_eq!(
                seal_pcm(pcm.clone(), &bits, &[DEAF]).unwrap_err(),
                Error::Unsupported("this clip cannot carry the message")
            );
            assert!(seal_pcm(pcm.clone(), &bits, &[DEAF, audio::ROBUST]).is_ok(), "falls back to the next layout");
        }

        #[test]
        fn short_message_uses_the_voice_note_layout() {
            let file = wav(16_000, 56.0, 1);
            let sealed = seal_audio(&file, "Hola", &LockSpec::Open, None).unwrap();
            assert_eq!(&sealed[..4], b"RIFF");
            assert_eq!(inspect_audio(&sealed).unwrap().lock, LockKind::Open);
            let out = reveal_audio(&sealed, &Unlock::NONE).unwrap();
            assert_eq!(out.message, "Hola");
            assert!(out.report.blocks_read > 400 && out.report.bits_read > 400);
            let v = verdicts(&sealed);
            assert_eq!(v.len(), 3);
            assert!(v.iter().all(|(_, v)| *v == Verdict::Survives), "{v:?}");
        }

        #[test]
        fn longer_message_falls_back_to_dense_and_says_so() {
            let file = wav(22_050, 40.0, 2);
            let lock = LockSpec::Password { password: "parche".into(), hint: "¿Dónde?".into() };
            let sealed = seal_audio(&file, MSG, &lock, None).unwrap();
            let info = inspect_audio(&sealed).unwrap();
            assert_eq!((info.lock, info.hint.as_str()), (LockKind::Password, "¿Dónde?"));
            assert_eq!(reveal_audio(&sealed, &Unlock::password("otra")).unwrap_err(), Error::WrongKey);
            assert_eq!(reveal_audio(&sealed, &Unlock::password("parche")).unwrap().message, MSG);
            let v = verdicts(&sealed);
            assert_eq!(v[0], (Channel::WhatsApp, Verdict::Compressed));
            assert_eq!(v[2], (Channel::Direct, Verdict::Survives));
        }

        #[test]
        fn capacity_matches_reality() {
            let pcm = music(16_000, 30.0, 1);
            let file = sound::encode_wav(&pcm);
            let cap = audio_message_capacity(pcm.frames(), pcm.rate, LockKind::Open, 0, None);
            assert!(cap > 60, "{cap}");
            assert!(seal_audio(&file, &"x".repeat(cap), &LockSpec::Open, None).is_ok());
            let err = seal_audio(&file, &"x".repeat(cap + 1), &LockSpec::Open, None).unwrap_err();
            assert!(matches!(err, Error::CapacityExceeded { .. }), "{err:?}");
            assert_eq!(audio_message_capacity(pcm.frames(), pcm.rate, LockKind::Shares, 0, None), 0);
        }

        #[test]
        fn info_carries_the_real_waveform_and_block_detail() {
            let pcm = Pcm::new(8_000, 1, (0..8_000).map(|i| if i < 4_000 { 0.0 } else { 0.5 }).collect()).unwrap();
            let info = audio_info(&sound::encode_wav(&pcm)).unwrap();
            // 1 s: 50 pairs of 20 ms; the silent half sits on 128, the loud half above it.
            assert_eq!(info.wave.len(), 2 * 50);
            assert_eq!(&info.wave[..2], &[128, 128]);
            assert!(info.wave[98] < info.wave[99] || info.wave[99] >= 190, "{:?}", &info.wave[96..]);
            assert!(info.wave[99] >= 190);
            // 25 blocks of 40 ms, 16 bands each.
            assert_eq!(info.detail.len(), 25 * SPECTRUM_ROWS);
            assert!(info.detail.contains(&255));
        }

        #[test]
        fn info_describes_the_clip() {
            let info = audio_info(&wav(16_000, 3.0, 2)).unwrap();
            assert_eq!((info.rate, info.channels, info.frames, info.duration_ms), (16_000, 2, 48_000, 3_000));
            assert_eq!(info.columns, SPECTRUM_COLUMNS);
            assert_eq!(info.spectrum.len(), info.columns * SPECTRUM_ROWS);
            assert!(info.spectrum.contains(&255));
            let tiny = audio_info(&sound::encode_wav(&Pcm::new(8_000, 1, vec![0.1; 400]).unwrap())).unwrap();
            assert_eq!(tiny.columns, 1);
            let empty = spectrum(&Pcm::new(8_000, 1, vec![0.1; 100]).unwrap());
            assert_eq!(empty, (Vec::new(), 0));
        }

        #[test]
        fn errors_are_clear() {
            assert_eq!(audio_info(b"nope").unwrap_err(), Error::UnreadableMedia);
            let clean = wav(16_000, 20.0, 1);
            assert_eq!(reveal_audio(&clean, &Unlock::NONE).unwrap_err(), Error::NotFound);
            assert_eq!(audio_survival(&clean).unwrap_err(), Error::NotFound);
            let short = wav(16_000, 1.0, 1);
            assert!(matches!(seal_audio(&short, "Hola", &LockSpec::Open, None), Err(Error::CapacityExceeded { .. })));
            assert!(seal_audio(&short, "", &LockSpec::Open, None).is_err());
        }
    }

    #[test]
    fn identity_helpers() {
        let s = identity_new();
        assert_eq!(identity_public(&s).unwrap(), identity::public_key(&s).unwrap());
        assert!(identity_public(&[1, 2]).is_err());
    }
}
