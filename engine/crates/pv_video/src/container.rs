//! MP4 in and out: the H.264 track (frames, timing, rotation) and an AAC
//! track that is copied as is.

use std::cell::RefCell;
use std::io::Cursor;

use bytes::Bytes;
use mp4::{
    AacConfig, AvcConfig, FourCC, MediaConfig, MediaType, Mp4Config, Mp4Reader, Mp4Sample, Mp4Writer, TrackConfig,
    TrackType,
};
use pv_core::{Error, Result};

use crate::h264;

/// Clips longer than this (10 minutes) are refused (memory and time on a phone).
pub const MAX_SECONDS: u32 = 600;
/// Sides beyond this are refused before decoding (decompression bombs).
const MAX_DIMENSION: u16 = 4_096;

/// Where one video sample is and when it plays. Its bytes stay in the file
/// until the decoder asks for them ([`Source::unit`]).
pub struct Unit {
    /// Sample number in the track (1-based).
    sample: u32,
    /// Presentation time and duration, in the track timescale.
    pub pts: u64,
    pub duration: u32,
}

/// The audio track, copied sample by sample.
pub struct AudioTrack {
    pub config: AacConfig,
    pub timescale: u32,
    pub samples: Vec<Mp4Sample>,
}

/// A demuxed MP4: video access units in decode order, plus what is needed to
/// write it back. Samples are read from the file one at a time, so a long
/// video is never copied whole.
pub struct Source<'a> {
    reader: RefCell<Mp4Reader<Cursor<&'a [u8]>>>,
    track: u32,
    /// Bytes of each NAL length prefix in the samples.
    len_size: usize,
    /// SPS and PPS in Annex B, prepended to the first unit.
    header: Vec<u8>,
    pub units: Vec<Unit>,
    pub timescale: u32,
    pub width: usize,
    pub height: usize,
    /// Clockwise quarter turns the player applies (phones film sideways).
    pub quarter_turns: u32,
    pub audio: Option<AudioTrack>,
}

impl Source<'_> {
    /// Unit `i` as an Annex B access unit (parameter sets prepended to the first).
    pub fn unit(&self, i: usize) -> Result<Vec<u8>> {
        let unit = self.units.get(i).ok_or(Error::UnreadableMedia)?;
        let sample = self
            .reader
            .borrow_mut()
            .read_sample(self.track, unit.sample)
            .map_err(|_| Error::UnreadableMedia)?
            .ok_or(Error::UnreadableMedia)?;
        let mut data = if i == 0 { self.header.clone() } else { Vec::new() };
        data.extend(h264::avcc_to_annexb(&sample.bytes, self.len_size)?);
        Ok(data)
    }

    /// Frames per second, from the samples' timing.
    pub fn fps(&self) -> f32 {
        let total: u64 = self.units.iter().map(|u| u.duration as u64).sum();
        if total == 0 {
            return 30.0;
        }
        (self.units.len() as f64 * self.timescale as f64 / total as f64) as f32
    }

    /// Duration in milliseconds.
    pub fn duration_ms(&self) -> u64 {
        let total: u64 = self.units.iter().map(|u| u.duration as u64).sum();
        total * 1000 / self.timescale.max(1) as u64
    }

    /// Presentation times in display order (what decoded frames come out in).
    pub fn display_times(&self) -> Vec<(u64, u32)> {
        let mut t: Vec<(u64, u32)> = self.units.iter().map(|u| (u.pts, u.duration)).collect();
        t.sort_by_key(|&(pts, _)| pts);
        t
    }
}

/// Quarter turns from the first row (a, b) of the track matrix.
fn turns(a: i32, b: i32) -> u32 {
    match (a.signum(), b.signum()) {
        (0, 1) => 1,
        (-1, 0) => 2,
        (0, -1) => 3,
        _ => 0,
    }
}

/// Reads an MP4 with an H.264 video track.
pub fn read(file: &[u8]) -> Result<Source<'_>> {
    let mut mp4 = Mp4Reader::read_header(Cursor::new(file), file.len() as u64).map_err(|_| Error::UnreadableMedia)?;
    let mut video = None;
    let mut audio = None;
    for (&id, track) in mp4.tracks() {
        match (track.track_type(), track.media_type()) {
            (Ok(TrackType::Video), Ok(MediaType::H264)) if video.is_none() => video = Some(id),
            (Ok(TrackType::Audio), Ok(MediaType::AAC)) if audio.is_none() => audio = Some(id),
            _ => {}
        }
    }
    let id = video.ok_or(Error::UnreadableMedia)?;
    let track = &mp4.tracks()[&id];
    let (width, height) = (track.width(), track.height());
    if width == 0 || height == 0 || width > MAX_DIMENSION || height > MAX_DIMENSION {
        return Err(Error::UnreadableMedia);
    }
    let timescale = track.timescale().max(1);
    if track.duration().as_secs() > MAX_SECONDS as u64 {
        return Err(Error::TooLong { max_seconds: MAX_SECONDS });
    }
    let m = &track.trak.tkhd.matrix;
    let quarter_turns = turns(m.a, m.b);
    let len_size =
        track.trak.mdia.minf.stbl.stsd.avc1.as_ref().map_or(4, |a| (a.avcc.length_size_minus_one & 0x3) as usize + 1);
    let mut header = Vec::new();
    for ps in [track.sequence_parameter_set(), track.picture_parameter_set()] {
        header.extend_from_slice(&[0, 0, 0, 1]);
        header.extend_from_slice(ps.map_err(|_| Error::UnreadableMedia)?);
    }
    let count = mp4.sample_count(id).map_err(|_| Error::UnreadableMedia)?;
    // Only the timing is kept; each sample's bytes are dropped right away and
    // read again when the decoder needs them, so only one copy of a long
    // video is ever in memory.
    let mut units = Vec::with_capacity(count as usize);
    for n in 1..=count {
        let Some(s) = mp4.read_sample(id, n).map_err(|_| Error::UnreadableMedia)? else { continue };
        let pts = (s.start_time as i64 + s.rendering_offset as i64).max(0) as u64;
        units.push(Unit { sample: n, pts, duration: s.duration });
    }
    if units.is_empty() {
        return Err(Error::UnreadableMedia);
    }
    let audio = match audio {
        Some(aid) => read_audio(&mut mp4, aid).ok(),
        None => None,
    };
    Ok(Source {
        reader: RefCell::new(mp4),
        track: id,
        len_size,
        header,
        units,
        timescale,
        width: width as usize,
        height: height as usize,
        quarter_turns,
        audio,
    })
}

fn read_audio(mp4: &mut Mp4Reader<Cursor<&[u8]>>, id: u32) -> Result<AudioTrack> {
    let track = &mp4.tracks()[&id];
    let bad = |_| Error::UnreadableMedia;
    let config = AacConfig {
        bitrate: track.bitrate(),
        profile: track.audio_profile().map_err(bad)?,
        freq_index: track.sample_freq_index().map_err(bad)?,
        chan_conf: track.channel_config().map_err(bad)?,
    };
    let timescale = track.timescale();
    let count = mp4.sample_count(id).map_err(bad)?;
    let mut samples = Vec::with_capacity(count as usize);
    for n in 1..=count {
        if let Some(s) = mp4.read_sample(id, n).map_err(bad)? {
            samples.push(s);
        }
    }
    Ok(AudioTrack { config, timescale, samples })
}

/// An encoded video frame to write.
pub struct Written {
    pub sample: Vec<u8>,
    pub key: bool,
    pub pts: u64,
    pub duration: u32,
}

/// Writes an MP4 with one H.264 track (and the copied audio track).
pub fn write(
    width: usize,
    height: usize,
    timescale: u32,
    sps: &[u8],
    pps: &[u8],
    frames: &[Written],
    audio: Option<&AudioTrack>,
) -> Result<Vec<u8>> {
    let failed = |_| Error::InvalidInput("mp4 write");
    let config = Mp4Config {
        major_brand: FourCC::from(*b"isom"),
        minor_version: 512,
        compatible_brands: vec![
            FourCC::from(*b"isom"),
            FourCC::from(*b"iso2"),
            FourCC::from(*b"avc1"),
            FourCC::from(*b"mp41"),
        ],
        timescale: 1000,
    };
    let mut w = Mp4Writer::write_start(Cursor::new(Vec::new()), &config).map_err(failed)?;
    w.add_track(&TrackConfig {
        track_type: TrackType::Video,
        timescale,
        language: "und".into(),
        media_conf: MediaConfig::AvcConfig(AvcConfig {
            width: width as u16,
            height: height as u16,
            seq_param_set: sps.to_vec(),
            pic_param_set: pps.to_vec(),
        }),
    })
    .map_err(failed)?;
    if let Some(a) = audio {
        w.add_track(&TrackConfig {
            track_type: TrackType::Audio,
            timescale: a.timescale,
            language: "und".into(),
            media_conf: MediaConfig::AacConfig(a.config.clone()),
        })
        .map_err(failed)?;
    }
    for f in frames {
        let sample = Mp4Sample {
            start_time: f.pts,
            duration: f.duration,
            rendering_offset: 0,
            is_sync: f.key,
            bytes: Bytes::from(f.sample.clone()),
        };
        w.write_sample(1, &sample).map_err(failed)?;
    }
    if let Some(a) = audio {
        for s in &a.samples {
            w.write_sample(2, s).map_err(failed)?;
        }
    }
    w.write_end().map_err(failed)?;
    Ok(w.into_writer().into_inner())
}
