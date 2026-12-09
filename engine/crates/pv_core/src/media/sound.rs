//! Audio files ↔ samples, plus the voice-note codec used to measure survival.
//! Pure: bytes in, bytes out, no file system.
//!
//! - **Read:** WAV, MP3, AAC/M4A, FLAC, Ogg Vorbis (symphonia) and Ogg Opus,
//!   the voice-note format of WhatsApp and Telegram (ropus, a bit-exact port
//!   of libopus). Clips longer than [`MAX_SECONDS`] are refused before they
//!   fill memory.
//! - **Write:** always 16-bit PCM WAV, lossless: the file that is shared and
//!   stored.
//! - **Voice note:** [`voice_note`] runs a clip through the real Opus codec at
//!   a given rate and bitrate, the way chat apps re-encode voice messages.

use std::io::Cursor;

use ropus::{Application, Bitrate, Channels, DecodeMode, Decoder, Encoder};
use symphonia::core::audio::SampleBuffer;
use symphonia::core::codecs::{DecoderOptions, CODEC_TYPE_NULL, CODEC_TYPE_OPUS};
use symphonia::core::errors::Error as SymphoniaError;
use symphonia::core::formats::{FormatOptions, FormatReader};
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;
use symphonia::core::probe::Hint;

use super::audio::Pcm;
use crate::error::{Error, Result};

/// Longest clip the app opens: 10 minutes. Keeps a phone's memory safe
/// (10 min of 48 kHz stereo is about 230 MB of samples, decoded once).
pub const MAX_SECONDS: u32 = 600;
/// Opus always decodes at 48 kHz.
const OPUS_RATE: u32 = 48_000;
/// Largest Opus frame (120 ms at 48 kHz), per channel.
const OPUS_MAX_FRAME: usize = 5_760;

fn too_long(frames: usize, rate: u32) -> bool {
    frames as u64 > MAX_SECONDS as u64 * rate as u64
}

/// Decodes an audio file into samples. Unreadable, empty or multichannel
/// (more than 2) files give [`Error::UnreadableMedia`]; long ones [`Error::TooLong`].
pub fn decode(bytes: &[u8]) -> Result<Pcm> {
    let source = MediaSourceStream::new(Box::new(Cursor::new(bytes.to_vec())), Default::default());
    let probed = symphonia::default::get_probe()
        .format(&Hint::new(), source, &FormatOptions::default(), &MetadataOptions::default())
        .map_err(|_| Error::UnreadableMedia)?;
    let mut format = probed.format;
    let track =
        format.tracks().iter().find(|t| t.codec_params.codec != CODEC_TYPE_NULL).ok_or(Error::UnreadableMedia)?;
    let (id, params) = (track.id, track.codec_params.clone());
    let channels = params.channels.map(|c| c.count()).ok_or(Error::UnreadableMedia)?;
    if !(1..=2).contains(&channels) {
        return Err(Error::UnreadableMedia);
    }
    let (rate, samples) = if params.codec == CODEC_TYPE_OPUS {
        (OPUS_RATE, decode_opus(format.as_mut(), id, channels, params.delay.unwrap_or(0) as usize)?)
    } else {
        let rate = params.sample_rate.ok_or(Error::UnreadableMedia)?;
        let mut decoder = symphonia::default::get_codecs()
            .make(&params, &DecoderOptions::default())
            .map_err(|_| Error::UnreadableMedia)?;
        // Reserve once when the length is known: growing a 10-minute buffer
        // by doubling would copy it again and again and peak at twice its size.
        let known = params.n_frames.unwrap_or(0).min(MAX_SECONDS as u64 * rate as u64 + rate as u64);
        let mut out = Vec::with_capacity(known as usize * channels);
        while let Some(packet) = next_packet(format.as_mut(), id)? {
            match decoder.decode(&packet) {
                Ok(buf) => {
                    let mut samples = SampleBuffer::<f32>::new(buf.capacity() as u64, *buf.spec());
                    samples.copy_interleaved_ref(buf);
                    out.extend_from_slice(samples.samples());
                }
                Err(SymphoniaError::DecodeError(_)) => continue,
                Err(_) => return Err(Error::UnreadableMedia),
            }
            if too_long(out.len() / channels, rate) {
                return Err(Error::TooLong { max_seconds: MAX_SECONDS });
            }
        }
        (rate, out)
    };
    if samples.is_empty() {
        return Err(Error::UnreadableMedia);
    }
    Pcm::new(rate, channels as u16, samples).map_err(|_| Error::UnreadableMedia)
}

/// Next packet of track `id`, or `None` at the end of the stream.
fn next_packet(format: &mut dyn FormatReader, id: u32) -> Result<Option<symphonia::core::formats::Packet>> {
    loop {
        match format.next_packet() {
            Ok(p) if p.track_id() == id => return Ok(Some(p)),
            Ok(_) => continue,
            Err(SymphoniaError::IoError(e)) if e.kind() == std::io::ErrorKind::UnexpectedEof => return Ok(None),
            Err(SymphoniaError::ResetRequired) | Err(_) => return Err(Error::UnreadableMedia),
        }
    }
}

fn opus_channels(channels: usize) -> Channels {
    if channels == 1 {
        Channels::Mono
    } else {
        Channels::Stereo
    }
}

/// Decodes the Opus packets of track `id` at 48 kHz, dropping the encoder's pre-skip.
fn decode_opus(format: &mut dyn FormatReader, id: u32, channels: usize, pre_skip: usize) -> Result<Vec<f32>> {
    let mut decoder = Decoder::new(OPUS_RATE, opus_channels(channels)).map_err(|_| Error::UnreadableMedia)?;
    let mut buf = vec![0i16; OPUS_MAX_FRAME * channels];
    let mut out = Vec::new();
    while let Some(packet) = next_packet(format, id)? {
        let n = decoder.decode(&packet.data, &mut buf, DecodeMode::Normal).map_err(|_| Error::UnreadableMedia)?;
        out.extend(buf[..n * channels].iter().map(|&s| s as f32 / 32_768.0));
        if too_long(out.len() / channels, OPUS_RATE) {
            return Err(Error::TooLong { max_seconds: MAX_SECONDS });
        }
    }
    Ok(out.split_off((pre_skip * channels).min(out.len())))
}

/// Encodes samples as a 16-bit PCM WAV file.
pub fn encode_wav(pcm: &Pcm) -> Vec<u8> {
    let data_len = (pcm.samples.len() * 2) as u32;
    let block_align = pcm.channels * 2;
    let mut out = Vec::with_capacity(44 + data_len as usize);
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data_len).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&pcm.channels.to_le_bytes());
    out.extend_from_slice(&pcm.rate.to_le_bytes());
    out.extend_from_slice(&(pcm.rate * block_align as u32).to_le_bytes());
    out.extend_from_slice(&block_align.to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data_len.to_le_bytes());
    for s in &pcm.samples {
        out.extend_from_slice(&to_i16(*s).to_le_bytes());
    }
    out
}

fn to_i16(s: f32) -> i16 {
    (s * 32_767.0).round().clamp(-32_768.0, 32_767.0) as i16
}

/// Rounds samples to what a 16-bit file stores, so sealing measures what the file will hold.
pub fn quantize(pcm: &mut Pcm) {
    for s in &mut pcm.samples {
        *s = to_i16(*s) as f32 / 32_767.0;
    }
}

/// Half the taps of the resampling kernel.
const TAPS: usize = 24;

fn gcd(a: u32, b: u32) -> u32 {
    if b == 0 {
        a
    } else {
        gcd(b, a % b)
    }
}

/// Band-limited (Hann-windowed sinc) resampling of a mono signal.
///
/// Polyphase: output sample `j` sits at `j·from/to` input samples, so with
/// `up = to/g` and `down = from/g` (g = gcd) only `up` distinct fractional
/// offsets exist. Their kernels are computed once, and each output sample is
/// a plain dot product (no trigonometry per sample): a 10-minute clip
/// resamples in a fraction of a second.
pub fn resample(mono: &[f32], from: u32, to: u32) -> Vec<f32> {
    if from == to {
        return mono.to_vec();
    }
    let g = gcd(from, to);
    let (up, down) = ((to / g) as u64, (from / g) as u64);
    let cutoff = (to as f64 / from as f64).min(1.0) * 0.95;
    let kernels: Vec<[f32; 2 * TAPS]> = (0..up)
        .map(|phase| {
            let frac = phase as f64 / up as f64;
            let mut k = [0f32; 2 * TAPS];
            for (i, v) in k.iter_mut().enumerate() {
                let d = i as f64 - (TAPS as f64 - 1.0) - frac;
                let x = d * cutoff;
                let sinc =
                    if x.abs() < 1e-9 { 1.0 } else { (std::f64::consts::PI * x).sin() / (std::f64::consts::PI * x) };
                let w = 0.5 + 0.5 * (std::f64::consts::PI * d / TAPS as f64).cos();
                *v = (sinc * w * cutoff) as f32;
            }
            k
        })
        .collect();
    let len = (mono.len() as u64 * up / down) as usize;
    (0..len as u64)
        .map(|j| {
            let at = j * down;
            let (base, kernel) = ((at / up) as usize, &kernels[(at % up) as usize]);
            // First input sample under the kernel.
            let first = base as isize - (TAPS as isize - 1);
            if first >= 0 && first as usize + 2 * TAPS <= mono.len() {
                let window = &mono[first as usize..first as usize + 2 * TAPS];
                window.iter().zip(kernel).map(|(a, b)| a * b).sum()
            } else {
                kernel
                    .iter()
                    .enumerate()
                    .filter_map(|(i, b)| mono.get(usize::try_from(first + i as isize).ok()?).map(|a| a * b))
                    .sum()
            }
        })
        .collect()
}

/// How a chat app re-encodes a voice message.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VoiceCodec {
    /// Opus sample rate: 8, 12, 16, 24 or 48 kHz.
    pub rate: u32,
    pub bitrate: u32,
}

/// Runs `pcm` through Opus the way a chat app sends a voice note: mono,
/// resampled to the codec rate, 20 ms frames, voice mode.
pub fn voice_note(pcm: &Pcm, codec: VoiceCodec) -> Result<Pcm> {
    let codec_err = |_| Error::InvalidInput("opus codec settings");
    let mono = resample(&pcm.mono(), pcm.rate, codec.rate);
    let mut encoder = Encoder::builder(codec.rate, Channels::Mono, Application::Voip)
        .bitrate(Bitrate::Bits(codec.bitrate))
        .build()
        .map_err(codec_err)?;
    let mut decoder =
        Decoder::new(codec.rate, Channels::Mono).map_err(|_| Error::InvalidInput("opus codec settings"))?;
    let frame = (codec.rate / 50) as usize;
    let skip = encoder.lookahead() as usize;
    let mut packet = vec![0u8; 4_000];
    let mut pcm_in = vec![0i16; frame];
    let mut pcm_out = vec![0i16; frame];
    let mut out = Vec::with_capacity(mono.len() + frame + skip);
    let mut at = 0;
    while at < mono.len() + skip {
        for (i, s) in pcm_in.iter_mut().enumerate() {
            *s = mono.get(at + i).map_or(0, |&v| to_i16(v));
        }
        let n = encoder.encode(&pcm_in, &mut packet).map_err(|_| Error::InvalidInput("opus encode"))?;
        let got = decoder.decode(&packet[..n], &mut pcm_out, DecodeMode::Normal).map_err(|_| Error::Corrupted)?;
        out.extend(pcm_out[..got].iter().map(|&s| s as f32 / 32_768.0));
        at += frame;
    }
    let mut samples = out.split_off(skip.min(out.len()));
    samples.truncate(mono.len());
    Pcm::new(codec.rate, 1, samples)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::audio::tests::music;

    #[test]
    fn wav_roundtrip_is_exact_after_quantize() {
        let mut pcm = music(22_050, 0.5, 2);
        quantize(&mut pcm);
        let back = decode(&encode_wav(&pcm)).unwrap();
        assert_eq!((back.rate, back.channels, back.frames()), (22_050, 2, pcm.frames()));
        let worst = pcm.samples.iter().zip(&back.samples).map(|(a, b)| (a - b).abs()).fold(0f32, f32::max);
        assert!(worst < 1e-4, "{worst}");
    }

    #[test]
    fn garbage_and_empty_are_unreadable() {
        assert_eq!(decode(b"definitely not audio"), Err(Error::UnreadableMedia));
        let empty = Pcm { rate: 16_000, channels: 1, samples: vec![] };
        assert_eq!(decode(&encode_wav(&empty)), Err(Error::UnreadableMedia));
    }

    #[test]
    fn long_clips_are_refused() {
        let pcm = Pcm::new(8_000, 1, vec![0.0; (MAX_SECONDS as usize + 1) * 8_000]).unwrap();
        assert_eq!(decode(&encode_wav(&pcm)), Err(Error::TooLong { max_seconds: MAX_SECONDS }));
    }

    #[test]
    fn resampling_keeps_a_tone() {
        let tone: Vec<f32> =
            (0..44_100).map(|t| (2.0 * std::f32::consts::PI * 1_000.0 * t as f32 / 44_100.0).sin()).collect();
        let down = resample(&tone, 44_100, 16_000);
        assert_eq!(down.len(), 16_000);
        let rms = (down[1_000..15_000].iter().map(|v| v * v).sum::<f32>() / 14_000.0).sqrt();
        assert!((rms - std::f32::consts::FRAC_1_SQRT_2).abs() < 0.02, "{rms}");
        assert_eq!(resample(&tone, 8, 8), tone);
    }

    #[test]
    fn polyphase_resampling_matches_the_direct_kernel() {
        // The kernel evaluated at each output sample, the slow way.
        fn direct(mono: &[f32], from: u32, to: u32) -> Vec<f32> {
            let ratio = to as f64 / from as f64;
            let cutoff = ratio.min(1.0) * 0.95;
            let len = (mono.len() as f64 * ratio).floor() as usize;
            (0..len)
                .map(|j| {
                    let centre = j as f64 * from as f64 / to as f64;
                    let base = centre.floor() as isize;
                    let mut acc = 0.0;
                    for i in base - TAPS as isize + 1..=base + TAPS as isize {
                        let Some(&x) = usize::try_from(i).ok().and_then(|i| mono.get(i)) else { continue };
                        let d = i as f64 - centre;
                        let s = d * cutoff;
                        let sinc = if s.abs() < 1e-9 {
                            1.0
                        } else {
                            (std::f64::consts::PI * s).sin() / (std::f64::consts::PI * s)
                        };
                        acc += x as f64 * sinc * (0.5 + 0.5 * (std::f64::consts::PI * d / TAPS as f64).cos()) * cutoff;
                    }
                    acc as f32
                })
                .collect()
        }
        let clip = music(44_100, 0.2, 1).samples;
        for (from, to) in [(44_100, 16_000), (44_100, 48_000), (16_000, 48_000), (48_000, 16_000)] {
            let input = if from == 44_100 { clip.clone() } else { resample(&clip, 44_100, from) };
            let (fast, slow) = (resample(&input, from, to), direct(&input, from, to));
            assert_eq!(fast.len(), slow.len(), "{from}->{to}");
            let worst = fast.iter().zip(&slow).map(|(a, b)| (a - b).abs()).fold(0f32, f32::max);
            assert!(worst < 1e-4, "{from}->{to}: {worst}");
        }
    }

    #[test]
    fn voice_note_is_mono_at_the_codec_rate_and_aligned() {
        let pcm = music(44_100, 2.0, 2);
        let note = voice_note(&pcm, VoiceCodec { rate: 16_000, bitrate: 24_000 }).unwrap();
        assert_eq!((note.rate, note.channels, note.frames()), (16_000, 1, 32_000));
        let reference = resample(&pcm.mono(), 44_100, 16_000);
        let lag = |l: usize| -> f32 { (2_000..30_000).map(|t| reference[t] * note.samples[t + l]).sum() };
        let best = (0..40).max_by(|&a, &b| lag(a).total_cmp(&lag(b))).unwrap();
        assert!(best <= 2, "decoded voice note is shifted by {best} samples");
        assert!(voice_note(&pcm, VoiceCodec { rate: 44_100, bitrate: 24_000 }).is_err());
    }

    #[test]
    fn opus_files_decode() {
        let note = voice_note(&music(48_000, 1.0, 1), VoiceCodec { rate: 48_000, bitrate: 32_000 }).unwrap();
        let file = tests_support::ogg_opus(&note);
        let back = decode(&file).unwrap();
        assert_eq!((back.rate, back.channels), (48_000, 1));
        assert!((back.frames() as i64 - 48_000).abs() < 1_000, "{}", back.frames());
    }

    /// Builds Ogg Opus files in tests, like the voice notes chat apps send.
    pub mod tests_support {
        use super::*;

        fn crc(data: &[u8]) -> u32 {
            let mut c: u32 = 0;
            for &b in data {
                c ^= (b as u32) << 24;
                for _ in 0..8 {
                    c = if c & 0x8000_0000 != 0 { (c << 1) ^ 0x04C1_1DB7 } else { c << 1 };
                }
            }
            c
        }

        fn page(out: &mut Vec<u8>, flags: u8, granule: u64, seq: u32, packet: &[u8]) {
            let mut lacing: Vec<u8> = vec![255; packet.len() / 255];
            lacing.push((packet.len() % 255) as u8);
            let start = out.len();
            out.extend_from_slice(b"OggS");
            out.push(0);
            out.push(flags);
            out.extend_from_slice(&granule.to_le_bytes());
            out.extend_from_slice(&0x5056u32.to_le_bytes());
            out.extend_from_slice(&seq.to_le_bytes());
            out.extend_from_slice(&0u32.to_le_bytes());
            out.push(lacing.len() as u8);
            out.extend_from_slice(&lacing);
            out.extend_from_slice(packet);
            let sum = crc(&out[start..]);
            out[start + 22..start + 26].copy_from_slice(&sum.to_le_bytes());
        }

        /// Encodes mono `pcm` (any Opus rate) as an Ogg Opus file at 32 kbps.
        pub fn ogg_opus(pcm: &Pcm) -> Vec<u8> {
            let mono = resample(&pcm.mono(), pcm.rate, OPUS_RATE);
            let mut enc = Encoder::builder(OPUS_RATE, Channels::Mono, Application::Voip)
                .bitrate(Bitrate::Bits(32_000))
                .build()
                .unwrap();
            let pre_skip = enc.lookahead() as u16;
            let mut head = b"OpusHead".to_vec();
            head.extend_from_slice(&[1, 1]);
            head.extend_from_slice(&pre_skip.to_le_bytes());
            head.extend_from_slice(&OPUS_RATE.to_le_bytes());
            head.extend_from_slice(&[0, 0, 0]);
            let mut tags = b"OpusTags".to_vec();
            tags.extend_from_slice(&2u32.to_le_bytes());
            tags.extend_from_slice(b"pv");
            tags.extend_from_slice(&0u32.to_le_bytes());
            let mut out = Vec::new();
            page(&mut out, 2, 0, 0, &head);
            page(&mut out, 0, 0, 1, &tags);
            let mut packet = vec![0u8; 4_000];
            let frames: Vec<&[f32]> = mono.chunks(960).collect();
            for (i, chunk) in frames.iter().enumerate() {
                let mut buf = [0i16; 960];
                for (d, s) in buf.iter_mut().zip(chunk.iter()) {
                    *d = to_i16(*s);
                }
                let n = enc.encode(&buf, &mut packet).unwrap();
                let last = i + 1 == frames.len();
                let granule = ((i + 1) * 960) as u64;
                page(&mut out, if last { 4 } else { 0 }, granule, i as u32 + 2, &packet[..n]);
            }
            out
        }
    }
}
