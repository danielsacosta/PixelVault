//! # pv_video
//!
//! Video files for PixelVault: MP4 with H.264 in, MP4 with H.264 out. The
//! carrier itself (bits on the luminance of 1 of every 3 frames) is pure and
//! lives in `pv_core::media::video`; this crate only decodes and encodes.
//!
//! Frames stream through one at a time (decode → write bits → encode), so a
//! long video never sits decoded in memory. Sealing re-encodes the clip:
//! long side at most 1280 px, whole macroblocks, upright (the rotation phones
//! record is applied), every carrier frame that holds bits a key frame, the
//! rest predicted (once the message is written, the remaining frames only
//! need to look the same), the audio track copied untouched. Before
//! returning, the sealed file is read back.

pub mod container;
pub mod h264;
pub mod yuv;

use pv_core::api::{self, Found, Inspection, RevealOutput, Sender, Unlock};
use pv_core::frame::PLAIN;
use pv_core::lock::{LockKind, LockSpec};
use pv_core::media::image as qim;
use pv_core::media::video::{self, EVERY};
use pv_core::plan::{self, CarrierMap, SealPlan};
use pv_core::survival::{Channel, Verdict};
use pv_core::{Error, Result, RgbaImage};

use container::{Source, Written};
use h264::{FrameDecoder, FrameEncoder, Quality};
use yuv::Yuv;

/// Long side of the poster the app shows.
pub const POSTER_SIDE: usize = 640;
/// Frames at the start of the clip the app shows as a film strip.
pub const STRIP_FRAMES: usize = 12;
/// Long side of each frame of the strip.
pub const STRIP_SIDE: usize = 160;

/// What the app shows of a video before sealing.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VideoInfo {
    /// Size of the sealed video (upright, fitted).
    pub width: usize,
    pub height: usize,
    pub frames: usize,
    pub duration_ms: u64,
    pub has_audio: bool,
    pub poster: RgbaImage,
    /// The first [`STRIP_FRAMES`] frames (fewer if the clip is shorter), small.
    pub strip: Vec<RgbaImage>,
}

/// Decoded frames in display order, upright, optionally fitted to the cover size.
struct Frames<'s, 'f> {
    src: &'s Source<'f>,
    decoder: FrameDecoder,
    next: usize,
    ready: std::collections::VecDeque<Yuv>,
    fit: bool,
}

impl<'s, 'f> Frames<'s, 'f> {
    fn new(src: &'s Source<'f>, fit: bool) -> Result<Self> {
        Ok(Self { src, decoder: FrameDecoder::new()?, next: 0, ready: Default::default(), fit })
    }

    fn next_frame(&mut self) -> Result<Option<Yuv>> {
        while self.ready.is_empty() {
            if self.next < self.src.units.len() {
                let unit = self.src.unit(self.next)?;
                self.next += 1;
                if let Some(f) = self.decoder.push(&unit)? {
                    self.ready.push_back(f);
                }
            } else if self.next == self.src.units.len() {
                self.next += 1;
                self.ready.extend(self.decoder.finish()?);
            } else {
                return Ok(None);
            }
        }
        let Some(f) = self.ready.pop_front() else { return Ok(None) };
        let f = f.rotate(self.src.quarter_turns);
        Ok(Some(if self.fit { f.fit()? } else { f }))
    }
}

fn upright(src: &Source) -> (usize, usize) {
    if src.quarter_turns % 2 == 1 {
        (src.height, src.width)
    } else {
        (src.width, src.height)
    }
}

/// Reads a video the user picked: size it will have once sealed, length and a poster.
pub fn video_info(file: &[u8]) -> Result<VideoInfo> {
    let src = container::read(file)?;
    let (w, h) = upright(&src);
    let (width, height) = yuv::fitted(w, h).ok_or(Error::UnreadableMedia)?;
    let mut frames = Frames::new(&src, true)?;
    let first = frames.next_frame()?.ok_or(Error::UnreadableMedia)?;
    let mut strip = vec![first.poster(STRIP_SIDE)?];
    while strip.len() < STRIP_FRAMES {
        match frames.next_frame()? {
            Some(f) => strip.push(f.poster(STRIP_SIDE)?),
            None => break,
        }
    }
    Ok(VideoInfo {
        width,
        height,
        frames: src.units.len(),
        duration_ms: src.duration_ms(),
        has_audio: src.audio.is_some(),
        poster: first.poster(POSTER_SIDE)?,
        strip,
    })
}

/// Maximum message size in UTF-8 bytes for a sealed video of `frames` frames of `w`×`h`.
pub fn video_message_capacity(
    frames: usize,
    w: usize,
    h: usize,
    lock: LockKind,
    hint_bytes: usize,
    sender_name_bytes: Option<usize>,
) -> usize {
    api::message_capacity_in(
        PLAIN.container_capacity(video::capacity_bits(frames, w, h)),
        lock,
        hint_bytes,
        sender_name_bytes,
    )
}

/// Re-encodes `src` with `q`, writing `bits` on the carrier frames. Only the
/// first `limit` frames are kept (survival tests need just the start).
///
/// With a `tail` quality, the frames after the message switch to it: a new
/// encoder starts with a key frame. It is used only if it writes the same
/// parameter sets (one stream, one header); otherwise `q` goes on to the end.
fn encode(src: &Source, fit: bool, bits: &[u8], q: Quality, tail: Option<Quality>, limit: usize) -> Result<Vec<u8>> {
    let times = src.display_times();
    let start = times.first().map_or(0, |t| t.0);
    let mut frames = Frames::new(src, fit)?;
    let mut encoder = FrameEncoder::new(src.fps(), q)?;
    let mut tail = tail;
    let (mut sps, mut pps) = (None, None);
    let mut written = Vec::new();
    let mut rest = bits;
    let mut size = (0, 0);
    while let Some(mut f) = frames.next_frame()? {
        let i = written.len();
        if i >= limit || i >= times.len() {
            break;
        }
        if i == 0 {
            size = (f.width, f.height);
        } else if (f.width, f.height) != size {
            return Err(Error::UnreadableMedia);
        }
        // Carrier frames that hold bits are key frames: intra coding keeps
        // them with the most care. Past the message, frames are predicted,
        // which is much faster to encode and far smaller.
        let carries = i % EVERY == 0 && !rest.is_empty();
        if carries {
            let mut plane = f.plane();
            let n = qim::capacity_of(&plane).min(rest.len());
            qim::embed(&mut plane, &rest[..n]);
            rest = &rest[n..];
            f.y = plane.y;
        }
        let mut packet = None;
        if let Some(t) = tail.filter(|_| rest.is_empty() && !carries && i > 0) {
            tail = None;
            let mut next = FrameEncoder::new(src.fps(), t)?;
            let p = h264::packetize(&next.push(&f, true)?);
            if p.sps.is_some() && p.sps == sps && p.pps == pps {
                encoder = next;
                packet = Some(p);
            }
        }
        let packet = match packet {
            Some(p) => p,
            None => h264::packetize(&encoder.push(&f, carries && i > 0)?),
        };
        sps = sps.or(packet.sps);
        pps = pps.or(packet.pps);
        if packet.sample.is_empty() {
            continue;
        }
        written.push(Written { sample: packet.sample, key: packet.key, pts: times[i].0 - start, duration: times[i].1 });
    }
    if !rest.is_empty() {
        return Err(Error::CapacityExceeded {
            needed: bits.len().div_ceil(8),
            available: (bits.len() - rest.len()) / 8,
        });
    }
    let (sps, pps) = (sps.ok_or(Error::UnreadableMedia)?, pps.ok_or(Error::UnreadableMedia)?);
    container::write(size.0, size.1, src.timescale, &sps, &pps, &written, src.audio.as_ref())
}

/// Hides `message` in a video file. Returns the sealed MP4.
pub fn seal_video(file: &[u8], message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<Vec<u8>> {
    seal_video_with(file, &api::seal_bits(message, lock, sender, PLAIN)?)
}

/// The seal of `message` in a video file: the bits and where they go
/// (see [`pv_core::plan`]). Write them with [`seal_video_with`].
pub fn plan_video(file: &[u8], message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<SealPlan> {
    let src = container::read(file)?;
    let (w, h) = upright(&src);
    let (fw, fh) = yuv::fitted(w, h).ok_or(Error::UnreadableMedia)?;
    plan::plan_video(fw, fh, src.units.len(), message, lock, sender)
}

/// Writes the bits of a [`plan_video`] into a video file. Returns the sealed MP4.
pub fn seal_video_with(file: &[u8], bits: &[u8]) -> Result<Vec<u8>> {
    let src = container::read(file)?;
    let (w, h) = upright(&src);
    let (fw, fh) = yuv::fitted(w, h).ok_or(Error::UnreadableMedia)?;
    let available = video::capacity_bits(src.units.len(), fw, fh);
    if bits.len() > available {
        return Err(Error::CapacityExceeded { needed: bits.len().div_ceil(8), available: available / 8 });
    }
    let sealed = encode(&src, true, bits, h264::SEAL, Some(h264::TAIL), usize::MAX)?;
    read_video(&container::read(&sealed)?)?;
    Ok(sealed)
}

/// Finds the frame in a demuxed video, decoding only the frames it needs.
fn read_video(src: &Source) -> Result<Found> {
    let mut frames = Frames::new(src, false)?;
    let first = frames.next_frame()?.ok_or(Error::UnreadableMedia)?;
    let (w, h) = (first.width, first.height);
    let available = video::capacity_bits(src.units.len(), w, h);
    let mut bits: Vec<u8> = qim::extract(&first.plane(), 0, qim::capacity_of(&first.plane()));
    let mut index = 1;
    let mut failure = None;
    let found = api::read_bits(PLAIN, available, |n| {
        while bits.len() < n && failure.is_none() {
            match frames.next_frame() {
                Ok(Some(f)) => {
                    if index % EVERY == 0 && (f.width, f.height) == (w, h) {
                        let plane = f.plane();
                        bits.extend(qim::extract(&plane, 0, qim::capacity_of(&plane)));
                    }
                    index += 1;
                }
                Ok(None) => break,
                Err(e) => failure = Some(e),
            }
        }
        bits[..n.min(bits.len())].to_vec()
    });
    if let Some(e) = failure {
        return Err(e);
    }
    found.map(|mut f| {
        f.report.blocks_read = f.report.bits_read;
        f.report.map = Some(CarrierMap::video(w, h, f.report.bits_read));
        f
    })
}

/// Reads lock kind and hint of the secret in a video file.
pub fn inspect_video(file: &[u8]) -> Result<Inspection> {
    api::inspect(&read_video(&container::read(file)?)?)
}

/// Finds and opens the message hidden in a video file.
pub fn reveal_video(file: &[u8], unlock: &Unlock) -> Result<RevealOutput> {
    api::open(read_video(&container::read(file)?)?, unlock)
}

/// How a chat app treats videos. Public estimates (2026), the only assumption.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct VideoProfile {
    pub channel: Channel,
    /// Long side it shrinks videos to; bigger videos are resized (grid broken).
    pub max_side: Option<usize>,
    /// How it re-encodes; `None` means the bytes arrive untouched.
    pub quality: Option<Quality>,
}

pub const VIDEO_PROFILES: [VideoProfile; 3] = [
    VideoProfile {
        channel: Channel::WhatsApp,
        max_side: Some(848),
        quality: Some(Quality { qp: None, intra_period: 0, bitrate: 1_200_000 }),
    },
    VideoProfile {
        channel: Channel::Telegram,
        max_side: Some(1280),
        quality: Some(Quality { qp: None, intra_period: 0, bitrate: 2_500_000 }),
    },
    VideoProfile { channel: Channel::Direct, max_side: None, quality: None },
];

/// Whether the message in a sealed video survives each app, measured by
/// re-encoding the frames that carry it the way the app would and reading back.
pub fn video_survival(file: &[u8]) -> Result<Vec<(Channel, Verdict)>> {
    let src = container::read(file)?;
    let found = read_video(&src)?;
    let (w, h) = upright(&src);
    let carried = video::frames_touched(found.report.bits_read, w, h);
    let limit = (carried - 1) * EVERY + 1;
    VIDEO_PROFILES
        .iter()
        .map(|p| {
            if p.max_side.is_some_and(|m| w.max(h) > m) {
                return Ok((p.channel, Verdict::Resized));
            }
            let Some(q) = p.quality else { return Ok((p.channel, Verdict::Survives)) };
            let sent = encode(&src, false, &[], q, None, limit)?;
            let ok = read_video(&container::read(&sent)?).is_ok();
            Ok((p.channel, if ok { Verdict::Survives } else { Verdict::Compressed }))
        })
        .collect()
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use pv_core::survival::Channel;

    /// A textured, moving test clip as an MP4 of `n` frames of `w`×`h` at 30 fps.
    pub fn sample_mp4(n: usize, w: usize, h: usize) -> Vec<u8> {
        let mut encoder =
            FrameEncoder::new(30.0, Quality { qp: Some(30), intra_period: 30, bitrate: 4_000_000 }).unwrap();
        let (mut sps, mut pps) = (None, None);
        let mut written = Vec::new();
        for f in 0..n {
            let y = (0..w * h)
                .map(|i| {
                    let (x, y) = (i % w, i / w);
                    (60.0
                        + 80.0 * ((x + 3 * f) as f32 / w as f32)
                        + 40.0 * (y as f32 / 9.0).sin()
                        + ((x * 7 + y * 13) % 17) as f32) as u8
                })
                .collect();
            let c = (w / 2) * (h / 2);
            let frame = Yuv::new(w, h, y, vec![110; c], vec![140; c]).unwrap();
            let p = h264::packetize(&encoder.push(&frame, false).unwrap());
            sps = sps.or(p.sps);
            pps = pps.or(p.pps);
            written.push(Written { sample: p.sample, key: p.key, pts: f as u64 * 512, duration: 512 });
        }
        container::write(w, h, 15_360, &sps.unwrap(), &pps.unwrap(), &written, None).unwrap()
    }

    #[test]
    fn info_reports_size_length_and_poster() {
        let file = sample_mp4(12, 320, 240);
        let info = video_info(&file).unwrap();
        assert_eq!((info.width, info.height, info.frames), (320, 240, 12));
        assert_eq!(info.duration_ms, 400);
        assert!(!info.has_audio);
        assert_eq!((info.poster.width, info.poster.height), (320, 240));
        assert!(video_info(b"not a video").is_err());
    }

    #[test]
    fn sealed_video_reveals_its_message() {
        let file = sample_mp4(30, 320, 240);
        let sealed = seal_video(&file, "Nos vemos en la estación", &LockSpec::Open, None).unwrap();
        let out = reveal_video(&sealed, &Unlock::NONE).unwrap();
        assert_eq!(out.message, "Nos vemos en la estación");
        assert_eq!(inspect_video(&sealed).unwrap().lock, LockKind::Open);
        let info = video_info(&sealed).unwrap();
        assert_eq!((info.width, info.height, info.frames), (320, 240, 30));
        assert!(reveal_video(&file, &Unlock::NONE).is_err(), "a clean video holds nothing");
    }

    #[test]
    fn the_plan_is_what_the_seal_writes_and_the_reveal_reads() {
        let file = sample_mp4(30, 320, 240);
        let plan = plan_video(&file, "Andén 4", &LockSpec::Open, None).unwrap();
        assert_eq!(plan.map, CarrierMap::video(320, 240, plan.bits.len()));
        let sealed = seal_video_with(&file, &plan.bits).unwrap();
        let out = reveal_video(&sealed, &Unlock::NONE).unwrap();
        assert_eq!(out.message, "Andén 4");
        assert_eq!(out.report.bits, plan.bits);
        assert_eq!(out.report.map, Some(plan.map));
        let info = video_info(&file).unwrap();
        assert_eq!(info.strip.len(), STRIP_FRAMES);
        assert_eq!((info.strip[0].width, info.strip[0].height), (STRIP_SIDE as u32, 120));
        assert_eq!(video_info(&sample_mp4(5, 320, 240)).unwrap().strip.len(), 5);
        assert!(plan_video(b"nope", "x", &LockSpec::Open, None).is_err());
    }

    #[test]
    fn password_lock_and_capacity() {
        let file = sample_mp4(9, 320, 240);
        let lock = LockSpec::Password { password: "luna".into(), hint: String::new() };
        let sealed = seal_video(&file, "hola", &lock, None).unwrap();
        assert!(reveal_video(&sealed, &Unlock::password("sol")).is_err());
        assert_eq!(reveal_video(&sealed, &Unlock::password("luna")).unwrap().message, "hola");
        let cap = video_message_capacity(9, 320, 240, LockKind::Open, 0, None);
        assert!(cap > 0);
        let too_long = "x".repeat(cap + 1);
        assert!(matches!(seal_video(&file, &too_long, &LockSpec::Open, None), Err(Error::CapacityExceeded { .. })));
        assert!(seal_video(&file, &"x".repeat(cap), &LockSpec::Open, None).is_ok());
    }

    #[test]
    fn survival_reencodes_like_each_app() {
        let file = sample_mp4(30, 640, 352);
        let sealed = seal_video(&file, "Sábado 7 p.m.", &LockSpec::Open, None).unwrap();
        let verdicts = video_survival(&sealed).unwrap();
        assert_eq!(verdicts.len(), 3);
        assert!(verdicts.contains(&(Channel::Direct, Verdict::Survives)));
        eprintln!("{verdicts:?}");
    }

    /// Which samples of a sealed MP4 are key frames.
    fn key_frames(file: &[u8]) -> Vec<bool> {
        let mut mp4 = mp4::Mp4Reader::read_header(std::io::Cursor::new(file), file.len() as u64).unwrap();
        let id = *mp4.tracks().keys().next().unwrap();
        (1..=mp4.sample_count(id).unwrap()).map(|n| mp4.read_sample(id, n).unwrap().unwrap().is_sync).collect()
    }

    #[test]
    fn only_the_frames_that_hold_bits_are_key_frames_then_the_tail_starts() {
        let file = sample_mp4(60, 320, 240);
        let sealed = seal_video(&file, "hola", &LockSpec::Open, None).unwrap();
        let bits = api::seal_bits("hola", &LockSpec::Open, None, PLAIN).unwrap();
        let carried = video::frames_touched(bits.len(), 320, 240);
        let keys = key_frames(&sealed);
        assert_eq!(keys.len(), 60);
        // The carriers that hold bits, then one key frame where the coarser
        // tail encoder takes over (same parameter sets, one stream).
        let switch = (carried - 1) * EVERY + 1;
        let expected: Vec<bool> = (0..60).map(|i| (i % EVERY == 0 && i / EVERY < carried) || i == switch).collect();
        assert_eq!(keys, expected, "{carried} carrier frames");
        assert!(carried < 20, "a short message leaves most frames predicted");
        assert_eq!(reveal_video(&sealed, &Unlock::NONE).unwrap().message, "hola");
    }

    #[test]
    fn ten_minutes_is_the_longest_video() {
        let clip = |seconds: u64| {
            let file = sample_mp4(2, 64, 64);
            let src = container::read(&file).unwrap();
            let written: Vec<Written> = (0..2)
                .map(|i| Written {
                    sample: h264::packetize(&src.unit(i).unwrap()).sample,
                    key: i == 0,
                    pts: i as u64 * seconds * 15_360 / 2,
                    duration: (seconds * 15_360 / 2) as u32,
                })
                .collect();
            let header = h264::nal_units(&src.unit(0).unwrap()).into_iter().map(|n| n.to_vec()).collect::<Vec<_>>();
            container::write(64, 64, 15_360, &header[0], &header[1], &written, None).unwrap()
        };
        assert!(video_info(&clip(600)).is_ok());
        assert_eq!(video_info(&clip(602)).unwrap_err(), Error::TooLong { max_seconds: container::MAX_SECONDS });
        assert_eq!(container::MAX_SECONDS, 600);
    }
}
