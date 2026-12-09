//! H.264 through OpenH264, plus the two ways NAL units are packed: Annex B
//! (start codes, what OpenH264 speaks) and AVCC (length prefixes, what MP4
//! stores).

use openh264::decoder::{Decoder, DecoderConfig, Flush};
use openh264::encoder::{
    BitRate, Complexity, Encoder, EncoderConfig, FrameRate, IntraFramePeriod, Profile, QpRange, RateControlMode,
    UsageType,
};
use openh264::formats::{YUVBuffer, YUVSource};
use openh264::OpenH264API;
use pv_core::{Error, Result};

use crate::yuv::Yuv;

const START: [u8; 4] = [0, 0, 0, 1];
/// NAL unit types that MP4 keeps in the track header, not in samples.
const SPS: u8 = 7;
const PPS: u8 = 8;
/// Access unit delimiter: dropped, MP4 does not need it.
const AUD: u8 = 9;

/// Turns one MP4 sample (NAL units with `len_size`-byte lengths) into Annex B.
pub fn avcc_to_annexb(sample: &[u8], len_size: usize) -> Result<Vec<u8>> {
    let mut out = Vec::with_capacity(sample.len() + 16);
    let mut at = 0;
    while at < sample.len() {
        if at + len_size > sample.len() {
            return Err(Error::UnreadableMedia);
        }
        let n = sample[at..at + len_size].iter().fold(0usize, |acc, &b| (acc << 8) | b as usize);
        at += len_size;
        if n == 0 || at + n > sample.len() {
            return Err(Error::UnreadableMedia);
        }
        out.extend_from_slice(&START);
        out.extend_from_slice(&sample[at..at + n]);
        at += n;
    }
    Ok(out)
}

/// Splits an Annex B stream into NAL units (without start codes).
pub fn nal_units(stream: &[u8]) -> Vec<&[u8]> {
    let mut starts = Vec::new();
    let mut i = 0;
    while i + 3 <= stream.len() {
        if stream[i] == 0 && stream[i + 1] == 0 && stream[i + 2] == 1 {
            starts.push((i, i + 3));
            i += 3;
        } else {
            i += 1;
        }
    }
    starts
        .iter()
        .enumerate()
        .map(|(k, &(_, from))| {
            let mut to = starts.get(k + 1).map_or(stream.len(), |&(s, _)| s);
            while to > from && stream[to - 1] == 0 {
                to -= 1;
            }
            &stream[from..to]
        })
        .filter(|n| !n.is_empty())
        .collect()
}

fn nal_type(nal: &[u8]) -> u8 {
    nal[0] & 0x1F
}

/// An encoded frame split the MP4 way: parameter sets apart, the rest as one
/// AVCC sample with 4-byte lengths.
#[derive(Debug, Default)]
pub struct Packet {
    pub sps: Option<Vec<u8>>,
    pub pps: Option<Vec<u8>>,
    pub sample: Vec<u8>,
    pub key: bool,
}

/// Splits an Annex B access unit for MP4.
pub fn packetize(stream: &[u8]) -> Packet {
    let mut p = Packet::default();
    for nal in nal_units(stream) {
        match nal_type(nal) {
            SPS => p.sps = Some(nal.to_vec()),
            PPS => p.pps = Some(nal.to_vec()),
            AUD => {}
            t => {
                p.key |= t == 5;
                p.sample.extend_from_slice(&(nal.len() as u32).to_be_bytes());
                p.sample.extend_from_slice(nal);
            }
        }
    }
    p
}

/// Copies a decoded picture into a tightly packed frame.
fn copy(src: &impl YUVSource) -> Result<Yuv> {
    let (w, h) = src.dimensions();
    let (sy, su, sv) = src.strides();
    let (cw, ch) = (w / 2, h / 2);
    let rows = |data: &[u8], stride: usize, width: usize, height: usize| -> Vec<u8> {
        (0..height).flat_map(|r| data[r * stride..r * stride + width].iter().copied()).collect()
    };
    Yuv::new(w & !1, h & !1, rows(src.y(), sy, w & !1, h & !1), rows(src.u(), su, cw, ch), rows(src.v(), sv, cw, ch))
}

/// Decodes access units one by one, in display order.
pub struct FrameDecoder {
    inner: Decoder,
}

impl FrameDecoder {
    pub fn new() -> Result<Self> {
        // No flush after each unit: B-frames need the decoder to hold pictures
        // back for reordering.
        let config = DecoderConfig::new().flush_after_decode(Flush::NoFlush);
        let inner = Decoder::with_api_config(OpenH264API::from_source(), config).map_err(|_| Error::UnreadableMedia)?;
        Ok(Self { inner })
    }

    /// Feeds one Annex B access unit; returns the frame it completes, if any.
    pub fn push(&mut self, unit: &[u8]) -> Result<Option<Yuv>> {
        match self.inner.decode(unit) {
            Ok(Some(f)) => copy(&f).map(Some),
            Ok(None) => Ok(None),
            Err(_) => Err(Error::UnreadableMedia),
        }
    }

    /// Frames still held back for reordering at the end of the stream.
    pub fn finish(&mut self) -> Result<Vec<Yuv>> {
        let held = self.inner.flush_remaining().map_err(|_| Error::UnreadableMedia)?;
        held.iter().map(copy).collect()
    }
}

/// How hard the encoder squeezes.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Quality {
    /// Fixed quantizer (0 best – 51 worst); `None` lets the bitrate decide.
    pub qp: Option<u8>,
    /// Frames between key frames; 0 means only the first.
    pub intra_period: u32,
    pub bitrate: u32,
}

/// What PixelVault writes: the quantizer is fixed at 16. H.264 rounds small
/// residuals to zero, so on flat footage the bits vanish from QP 18 up (about
/// half flip); at 16 they come back untouched on flat, textured and noisy
/// footage alike. Key frames are not periodic: sealing forces one on each
/// carrier frame that holds bits (see `encode` in the crate root) and
/// predicts every other frame.
pub const SEAL: Quality = Quality { qp: Some(16), intra_period: 0, bitrate: 20_000_000 };

/// What PixelVault writes once the message is in: the frames after it only
/// need to look the same, so a coarser fixed quantizer (24) keeps the file
/// close to what a phone records instead of several times bigger. Same
/// nominal bitrate as [`SEAL`], so both encoders write the same parameter
/// sets and the switch is a plain key frame in one stream.
pub const TAIL: Quality = Quality { qp: Some(24), intra_period: 0, bitrate: SEAL.bitrate };

/// Encodes frames of one size into Annex B access units.
pub struct FrameEncoder {
    inner: Encoder,
}

impl FrameEncoder {
    pub fn new(fps: f32, q: Quality) -> Result<Self> {
        let config = EncoderConfig::new()
            .bitrate(BitRate::from_bps(q.bitrate))
            .max_frame_rate(FrameRate::from_hz(fps))
            .rate_control_mode(if q.qp.is_some() { RateControlMode::Quality } else { RateControlMode::Bitrate })
            .usage_type(UsageType::CameraVideoRealTime)
            .profile(Profile::Baseline)
            .complexity(Complexity::Medium)
            .qp(q.qp.map_or(QpRange::new(0, 51), |qp| QpRange::new(qp, qp)))
            .skip_frames(q.qp.is_none())
            .scene_change_detect(false)
            .adaptive_quantization(false)
            .background_detection(false)
            .intra_frame_period(IntraFramePeriod::from_num_frames(q.intra_period));
        let inner = Encoder::with_api_config(OpenH264API::from_source(), config)
            .map_err(|_| Error::InvalidInput("h264 encoder"))?;
        Ok(Self { inner })
    }

    /// Encodes one frame; `key` forces a key frame.
    pub fn push(&mut self, frame: &Yuv, key: bool) -> Result<Vec<u8>> {
        if key {
            self.inner.force_intra_frame();
        }
        let buf = YUVBuffer::from_vec(frame.packed(), frame.width, frame.height);
        let out = self.inner.encode(&buf).map_err(|_| Error::InvalidInput("h264 encode"))?;
        Ok(out.to_vec())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn annexb_and_avcc_roundtrip() {
        let sample = [0, 0, 0, 2, 0x65, 0xAA, 0, 0, 0, 3, 0x41, 1, 2];
        let annexb = avcc_to_annexb(&sample, 4).unwrap();
        let units = nal_units(&annexb);
        assert_eq!(units, vec![&[0x65, 0xAA][..], &[0x41, 1, 2][..]]);
        let p = packetize(&annexb);
        assert!(p.key);
        assert_eq!(p.sample, sample);
        assert!(avcc_to_annexb(&[0, 0, 0, 9, 1], 4).is_err());
        assert!(avcc_to_annexb(&[0, 0], 4).is_err());
    }

    #[test]
    fn parameter_sets_and_delimiters_leave_the_sample() {
        let stream = [0, 0, 0, 1, 0x67, 1, 0, 0, 1, 0x68, 2, 0, 0, 1, 0x09, 0xF0, 0, 0, 0, 1, 0x41, 7];
        let p = packetize(&stream);
        assert_eq!(p.sps.unwrap(), vec![0x67, 1]);
        assert_eq!(p.pps.unwrap(), vec![0x68, 2]);
        assert!(!p.key);
        assert_eq!(p.sample, vec![0, 0, 0, 2, 0x41, 7]);
    }
}
