//! Audio carrier: QIM on band energies of the short-time spectrum.
//!
//! Time is cut into blocks ([`Layout::block_ms`]). In each block, the energy
//! of each band (wide mid-frequency bands, where every voice codec keeps the
//! signal) is a number in dB, read relative to untouched pilot blocks around
//! it. A bit moves that number onto one of two interleaved lattices of step
//! [`Layout::step_db`] (QIM). Codecs keep the spectral envelope, so band
//! energies survive voice-note compression; bits go through a rate-1/2
//! convolutional code ([`crate::conv`]) read back by soft decision, and
//! Reed-Solomon repairs the rest.
//!
//! - **Rate independent.** Blocks are measured in milliseconds and energies
//!   are normalised per sample, so the bits survive resampling (44.1 kHz →
//!   16 kHz voice notes).
//! - **Gentle.** Gains are applied through a 75 % overlapped Hann STFT (frames of
//!   [`FRAME_MS`]), so they cross-fade instead of clicking, and a closed loop
//!   corrects them until each band lands on its lattice point.
//! - **Spread.** Bits are interleaved inside chunks of [`CHUNK_BLOCKS`]
//!   blocks, so a quiet stretch damages a few bits of many bytes instead of
//!   whole bytes, and the copies and votes of a bit land in different blocks.
//! - **Never silent.** A block with a silent band gets a faint noise floor
//!   ([`FLOOR_DBFS`], below hearing) so the band can carry its bit.
//! - Every channel gets the same change, so the bits live in the mix (what a
//!   mono voice note keeps).

use std::collections::HashMap;
use std::sync::Arc;

use rustfft::num_complex::Complex32;
use rustfft::{Fft, FftPlanner};

use crate::conv;
use crate::error::{Error, Result};

/// How bits are laid on the spectrum. PixelVault writes [`ROBUST`] when the
/// message fits, else [`DENSE`]; readers try both ([`LAYOUTS`]).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Layout {
    /// Block length in ms. Multiples of 40 ms are a whole number of samples
    /// at every rate that is a multiple of 25 Hz (8, 16, 22.05, 44.1, 48 kHz…).
    pub block_ms: u32,
    /// Bands that carry bits, in Hz.
    pub bands: &'static [(f32, f32)],
    /// QIM lattice step on band energy, in dB. Larger is more robust and more audible.
    pub step_db: f32,
    /// Every `pilot_every`-th block is left untouched: band energies are read
    /// relative to the pilots around them, which cancels what a codec does to
    /// a whole band (it tilts the spectrum by a few dB).
    pub pilot_every: usize,
}

/// Survives voice notes (Opus from 16 kbps up, measured in `tests/voice_notes.rs`):
/// three wide bands where voice codecs spend their bits, a 7 dB lattice. About 9 bits/s.
pub const ROBUST: Layout = Layout {
    block_ms: 120,
    bands: &[(300.0, 1000.0), (1000.0, 1800.0), (1800.0, 2800.0)],
    step_db: 7.0,
    pilot_every: 4,
};

/// Four times the room, gentler (3 dB), but only as a file: voice-note codecs erase it.
pub const DENSE: Layout = Layout {
    block_ms: 80,
    bands: &[
        (300.0, 700.0),
        (700.0, 1_100.0),
        (1_100.0, 1_500.0),
        (1_500.0, 1_900.0),
        (1_900.0, 2_300.0),
        (2_300.0, 2_700.0),
        (2_700.0, 3_100.0),
        (3_100.0, 3_500.0),
    ],
    step_db: 3.0,
    pilot_every: 4,
};

/// Layouts in the order they are tried.
pub const LAYOUTS: [Layout; 2] = [ROBUST, DENSE];

/// STFT frame used to apply gains (hop is a quarter of it).
pub const FRAME_MS: u32 = 40;
/// Blocks in an interleaving chunk.
pub const CHUNK_BLOCKS: usize = 16;
/// Level of the noise floor added to silent blocks, in dB below full scale.
pub const FLOOR_DBFS: f32 = -70.0;
/// Band energy (dB) under which a band counts as silent.
const SILENT_DB: f32 = -95.0;
/// Closed-loop passes; three already land every band within a tenth of a dB.
const PASSES: usize = 4;
/// A band never moves more than this, even if the loop asks for it.
const MAX_GAIN_DB: f32 = 12.0;
/// Interleaving stride inside a chunk (coprime with [`CHUNK_BLOCKS`]).
const STRIDE: usize = 5;
/// Extra bits decoded past what was asked, so the last asked bits are as sure as the rest.
const LOOKAHEAD: usize = 32;
/// Rates the carrier accepts.
const MIN_RATE: u32 = 8_000;
const MAX_RATE: u32 = 192_000;

/// Decoded audio: interleaved samples in `[-1, 1]`.
#[derive(Debug, Clone, PartialEq)]
pub struct Pcm {
    pub rate: u32,
    pub channels: u16,
    pub samples: Vec<f32>,
}

impl Pcm {
    /// Checks the rate (a multiple of 25 Hz between 8 and 192 kHz), the
    /// channel count and that samples fill whole frames.
    pub fn new(rate: u32, channels: u16, samples: Vec<f32>) -> Result<Self> {
        if !(MIN_RATE..=MAX_RATE).contains(&rate) || !rate.is_multiple_of(25) {
            return Err(Error::InvalidInput("unsupported sample rate"));
        }
        if channels == 0 || !samples.len().is_multiple_of(channels as usize) {
            return Err(Error::InvalidInput("samples do not fill whole frames"));
        }
        Ok(Self { rate, channels, samples })
    }

    /// Samples per channel.
    pub fn frames(&self) -> usize {
        self.samples.len() / self.channels as usize
    }

    /// Duration in milliseconds.
    pub fn duration_ms(&self) -> u64 {
        self.frames() as u64 * 1000 / self.rate as u64
    }

    /// The mix of all channels.
    pub fn mono(&self) -> Vec<f32> {
        self.mono_head(self.frames())
    }

    /// The mix of all channels over the first `frames` frames (at most all of them).
    pub fn mono_head(&self, frames: usize) -> Vec<f32> {
        let c = self.channels as usize;
        let end = frames.min(self.frames()) * c;
        self.samples[..end].chunks_exact(c).map(|f| f.iter().sum::<f32>() / c as f32).collect()
    }

    /// A copy of the first `frames` frames (at most all of them).
    pub fn head(&self, frames: usize) -> Pcm {
        let end = frames.min(self.frames()) * self.channels as usize;
        Pcm { rate: self.rate, channels: self.channels, samples: self.samples[..end].to_vec() }
    }
}

impl Layout {
    /// Samples in a block at `rate`.
    pub fn block_len(&self, rate: u32) -> usize {
        (rate * self.block_ms / 1000) as usize
    }

    /// Blocks of a chunk that carry bits (the rest are pilots).
    fn data_blocks(&self) -> usize {
        CHUNK_BLOCKS - CHUNK_BLOCKS / self.pilot_every
    }

    /// Cells (one band of one data block) in an interleaving chunk.
    fn chunk_cells(&self) -> usize {
        self.data_blocks() * self.bands.len()
    }

    /// Cells a clip of `frames` samples at `rate` holds: whole chunks, plus
    /// the pilot that closes the last one.
    fn capacity_cells(&self, frames: usize, rate: u32) -> usize {
        (frames / self.block_len(rate)).saturating_sub(1) / CHUNK_BLOCKS * self.chunk_cells()
    }

    /// Bits a clip holds once coded (two cells per bit, plus the code's tail).
    pub fn capacity_bits(&self, frames: usize, rate: u32) -> usize {
        (self.capacity_cells(frames, rate) / 2).saturating_sub(conv::coded_len(0) / 2)
    }

    /// Frames at the start of a clip that writing or reading `bits` bits
    /// touches: the whole chunks their cells (plus the decoder's look-ahead)
    /// fall in, the pilot that closes the last one, and the STFT frames that
    /// overlap it. Everything after is never read nor changed, so sealing,
    /// verifying and measuring survival only need this part of a long clip.
    pub fn frames_touched(&self, bits: usize, rate: u32) -> usize {
        let chunks = conv::coded_len(bits + LOOKAHEAD).div_ceil(self.chunk_cells());
        let stft = (rate * FRAME_MS / 1000) as usize;
        (chunks * CHUNK_BLOCKS + 1) * self.block_len(rate) + 2 * stft
    }

    /// Where cell `i` lives: (block, band). Neighbouring cells are
    /// [`STRIDE`] data blocks apart; pilots are skipped.
    pub fn cell(&self, i: usize) -> (usize, usize) {
        let (n, d) = (self.chunk_cells(), self.data_blocks());
        let (chunk, j) = (i / n, i % n);
        let band = j / d;
        let m = (j % d * STRIDE + band) % d;
        let per = self.pilot_every - 1;
        (chunk * CHUNK_BLOCKS + m + m / per + 1, band)
    }

    /// Energy of `band` in block `k` relative to the pilots around it.
    fn relative(&self, levels: &[Vec<f32>], k: usize, band: usize) -> f32 {
        let p0 = k / self.pilot_every * self.pilot_every;
        let w = (k - p0) as f32 / self.pilot_every as f32;
        levels[k][band] - ((1.0 - w) * levels[p0][band] + w * levels[p0 + self.pilot_every][band])
    }

    /// Blocks to read for cells up to block `k` (through its closing pilot).
    fn blocks_through(&self, k: usize) -> usize {
        (k / self.pilot_every + 1) * self.pilot_every + 1
    }

    fn lattice(&self, v: f32, bit: u8) -> f32 {
        let d = if bit == 1 { self.step_db / 4.0 } else { -self.step_db / 4.0 };
        self.step_db * ((v - d) / self.step_db).round() + d
    }

    /// Soft decision: positive leans to 1, negative to 0.
    fn soft(&self, v: f32) -> f32 {
        (v - self.lattice(v, 0)).abs() - (v - self.lattice(v, 1)).abs()
    }

    /// Which band each FFT bin of an `n`-point transform at `rate` belongs to.
    fn bin_bands(&self, n: usize, rate: u32) -> Vec<Option<usize>> {
        (0..n)
            .map(|i| {
                let k = if i <= n / 2 { i } else { n - i };
                let f = k as f32 * rate as f32 / n as f32;
                self.bands.iter().position(|&(lo, hi)| f >= lo && f < hi)
            })
            .collect()
    }

    /// Band energies (dB per sample², Hann-weighted) of the first `blocks` blocks.
    fn energies(&self, mono: &[f32], rate: u32, blocks: usize, ffts: &mut Ffts) -> Vec<Vec<f32>> {
        let b = self.block_len(rate);
        let bands = self.bin_bands(b, rate);
        let fft = ffts.forward(b);
        // The window is the same for every block: computed once, not per sample.
        let window: Vec<f32> =
            (0..b).map(|n| (std::f32::consts::PI * (n as f32 + 0.5) / b as f32).sin().powi(2)).collect();
        let mut buf = vec![Complex32::new(0.0, 0.0); b];
        (0..blocks)
            .map(|k| {
                for ((c, &x), &w) in buf.iter_mut().zip(&mono[k * b..(k + 1) * b]).zip(&window) {
                    *c = Complex32::new(x * w, 0.0);
                }
                fft.process(&mut buf);
                let mut e = vec![0f32; self.bands.len()];
                for (c, band) in buf.iter().zip(&bands).take(b / 2 + 1) {
                    if let Some(band) = band {
                        e[*band] += c.norm_sqr();
                    }
                }
                e.into_iter().map(|v| 10.0 * (v / (b as f32 * b as f32) + 1e-12).log10()).collect()
            })
            .collect()
    }

    /// The change that applies `gains_db[block][band]` to `mono` through a 75 %
    /// overlapped STFT with Hann windows on both sides (perfect reconstruction
    /// at 0 dB). Hann leaks little across band edges, so a loud steady note
    /// next to a quiet band does not drown the change made to that band.
    fn delta(&self, mono: &[f32], rate: u32, gains_db: &[Vec<f32>], ffts: &mut Ffts) -> Vec<f32> {
        let f = (rate * FRAME_MS / 1000) as usize;
        let hop = f / 4;
        let b = self.block_len(rate);
        let bands = self.bin_bands(f, rate);
        let window: Vec<f32> = (0..f).map(|n| (std::f32::consts::PI * n as f32 / f as f32).sin().powi(2)).collect();
        // Hann² at 75 % overlap sums to 1.5.
        let norm = 1.5;
        let end = (gains_db.len() * b + f).min(mono.len());
        let mut out = vec![0f32; end];
        let (fwd, inv) = (ffts.forward(f), ffts.inverse(f));
        let mut start = -(hop as isize);
        while start < end as isize {
            let block = ((start + hop as isize).max(0) as usize) / b;
            if let Some(g) = gains_db.get(block).filter(|g| g.iter().any(|&v| v != 0.0)) {
                let lin: Vec<f32> = g.iter().map(|db| 10f32.powf(db / 20.0) - 1.0).collect();
                let mut buf: Vec<Complex32> = (0..f)
                    .map(|n| {
                        let t = start + n as isize;
                        let x = if t >= 0 && (t as usize) < mono.len() { mono[t as usize] } else { 0.0 };
                        Complex32::new(x * window[n], 0.0)
                    })
                    .collect();
                fwd.process(&mut buf);
                for (c, band) in buf.iter_mut().zip(&bands) {
                    *c *= band.map_or(0.0, |band| lin[band]);
                }
                inv.process(&mut buf);
                for (n, c) in buf.iter().enumerate() {
                    let t = start + n as isize;
                    if t >= 0 && (t as usize) < end {
                        out[t as usize] += c.re / f as f32 * window[n] / norm;
                    }
                }
            }
            start += hop as isize;
        }
        out
    }

    /// Deterministic white noise at [`FLOOR_DBFS`] over every block that has a silent band.
    fn floor_noise(&self, levels: &[Vec<f32>], rate: u32, len: usize) -> Vec<f32> {
        let b = self.block_len(rate);
        let amp = 10f32.powf(FLOOR_DBFS / 20.0) * 3f32.sqrt();
        let mut seed: u32 = 0x5EED_A0D1;
        let mut out = vec![0f32; len];
        for (k, e) in levels.iter().enumerate() {
            if e.iter().all(|&v| v > SILENT_DB) {
                continue;
            }
            for v in &mut out[k * b..((k + 1) * b).min(len)] {
                seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                *v = amp * ((seed >> 8) as f32 / (1u32 << 24) as f32 * 2.0 - 1.0);
            }
        }
        out
    }

    /// Writes `bits` into `pcm`. The caller checks capacity.
    pub fn embed(&self, pcm: &mut Pcm, bits: &[u8]) {
        if bits.is_empty() {
            return;
        }
        let rate = pcm.rate;
        let cells: Vec<((usize, usize), u8)> =
            conv::encode(bits).into_iter().enumerate().map(|(j, b)| (self.cell(j), b)).collect();
        let blocks = self.blocks_through(cells.iter().map(|((k, _), _)| *k).max().unwrap_or(0));
        let mut ffts = Ffts::new();
        // Only the blocks that carry bits (and the STFT frames overlapping
        // them) change: the rest of a long clip is never mixed down.
        let span = blocks * self.block_len(rate) + 2 * (rate * FRAME_MS / 1000) as usize;
        let mut mono = pcm.mono_head(span);
        let noise =
            self.floor_noise(&self.energies(&mono, rate, blocks, &mut ffts), rate, blocks * self.block_len(rate));
        for (m, n) in mono.iter_mut().zip(&noise) {
            *m += n;
        }
        let start = self.energies(&mono, rate, blocks, &mut ffts);
        let mut target: Vec<Vec<Option<f32>>> = vec![vec![None; self.bands.len()]; blocks];
        for &((k, band), bit) in &cells {
            target[k][band] = Some(self.lattice(self.relative(&start, k, band), bit));
        }
        let mut gains = vec![vec![0f32; self.bands.len()]; blocks];
        for _ in 0..PASSES {
            let change = self.delta(&mono, rate, &gains, &mut ffts);
            let moved: Vec<f32> =
                mono.iter().enumerate().map(|(t, a)| a + change.get(t).copied().unwrap_or(0.0)).collect();
            let now = self.energies(&moved, rate, blocks, &mut ffts);
            for k in 0..blocks {
                for band in 0..self.bands.len() {
                    if let Some(t) = target[k][band] {
                        let r = self.relative(&now, k, band);
                        gains[k][band] = (gains[k][band] + t - r).clamp(-MAX_GAIN_DB, MAX_GAIN_DB);
                    }
                }
            }
        }
        let change = self.delta(&mono, rate, &gains, &mut ffts);
        let c = pcm.channels as usize;
        for t in 0..change.len().max(noise.len()) {
            let d = change.get(t).copied().unwrap_or(0.0) + noise.get(t).copied().unwrap_or(0.0);
            for s in &mut pcm.samples[t * c..(t + 1) * c] {
                *s = (*s + d).clamp(-1.0, 1.0);
            }
        }
    }

    /// Reads the first `count` bits. Reading fewer than were written is fine:
    /// the decoder looks a little further ahead when the clip has it.
    pub fn extract(&self, pcm: &Pcm, count: usize) -> Vec<u8> {
        if count == 0 {
            return Vec::new();
        }
        let cells = conv::coded_len(count + LOOKAHEAD).min(self.capacity_cells(pcm.frames(), pcm.rate)).max(2 * count);
        let blocks = self.blocks_through((0..cells).map(|j| self.cell(j).0).max().unwrap_or(0));
        if blocks > pcm.frames() / self.block_len(pcm.rate) {
            return vec![0; count];
        }
        let levels =
            self.energies(&pcm.mono_head(blocks * self.block_len(pcm.rate)), pcm.rate, blocks, &mut Ffts::new());
        let soft: Vec<f32> = (0..cells)
            .map(|j| {
                let (k, band) = self.cell(j);
                self.soft(self.relative(&levels, k, band))
            })
            .collect();
        conv::decode(&soft, count)
    }

    /// Band energies of every whole block, for the spectrogram the reveal animation shows.
    pub fn spectrogram(&self, pcm: &Pcm) -> Vec<Vec<f32>> {
        let blocks = pcm.frames() / self.block_len(pcm.rate);
        self.energies(&pcm.mono(), pcm.rate, blocks, &mut Ffts::new())
    }
}

/// FFTs reused across blocks of the same length.
struct Ffts {
    planner: FftPlanner<f32>,
    forward: HashMap<usize, Arc<dyn Fft<f32>>>,
    inverse: HashMap<usize, Arc<dyn Fft<f32>>>,
}

impl Ffts {
    fn new() -> Self {
        Self { planner: FftPlanner::new(), forward: HashMap::new(), inverse: HashMap::new() }
    }

    fn forward(&mut self, n: usize) -> Arc<dyn Fft<f32>> {
        let p = &mut self.planner;
        self.forward.entry(n).or_insert_with(|| p.plan_fft_forward(n)).clone()
    }

    fn inverse(&mut self, n: usize) -> Arc<dyn Fft<f32>> {
        let p = &mut self.planner;
        self.inverse.entry(n).or_insert_with(|| p.plan_fft_inverse(n)).clone()
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    const LAYOUT: Layout = ROBUST;

    fn capacity_bits(frames: usize, rate: u32) -> usize {
        LAYOUT.capacity_bits(frames, rate)
    }

    fn embed(pcm: &mut Pcm, bits: &[u8]) {
        LAYOUT.embed(pcm, bits)
    }

    fn extract(pcm: &Pcm, count: usize) -> Vec<u8> {
        LAYOUT.extract(pcm, count)
    }

    /// Deterministic music-like clip: a few voices with vibrato, chords and noise.
    pub fn music(rate: u32, seconds: f32, channels: u16) -> Pcm {
        let n = (rate as f32 * seconds) as usize;
        let mut seed: u32 = 99;
        let mut out = Vec::with_capacity(n * channels as usize);
        let notes = [196.0f32, 246.9, 293.7, 392.0, 523.3, 659.3];
        for t in 0..n {
            let s = t as f32 / rate as f32;
            let chord = (s / 0.75) as usize;
            let mut v = 0.0;
            for (i, f0) in notes.iter().enumerate() {
                let f = f0 * if (chord + i).is_multiple_of(3) { 1.25 } else { 1.0 } * (1.0 + 0.004 * (6.0 * s).sin());
                for h in 1..6 {
                    v += (2.0 * std::f32::consts::PI * f * h as f32 * s).sin() * 0.05 / h as f32;
                }
            }
            seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12345);
            v += ((seed >> 16) as f32 / 65536.0 - 0.5) * 0.02;
            let env = 0.6 + 0.4 * (2.0 * std::f32::consts::PI * s / 3.0).sin();
            for c in 0..channels {
                out.push(v * env * if c == 0 { 1.0 } else { 0.9 });
            }
        }
        Pcm::new(rate, channels, out).unwrap()
    }

    fn pattern(n: usize) -> Vec<u8> {
        (0..n).map(|i| ((i * 7 + 3) % 5 < 2) as u8).collect()
    }

    /// Cells in one chunk with [`LAYOUT`].
    fn chunk() -> usize {
        LAYOUT.chunk_cells()
    }

    /// Seconds that hold `chunks` chunks.
    fn seconds(chunks: usize) -> f32 {
        (chunks * CHUNK_BLOCKS + 1) as f32 * LAYOUT.block_ms as f32 / 1000.0 + 0.01
    }

    #[test]
    fn rejects_bad_input() {
        assert!(Pcm::new(44_123, 1, vec![0.0; 4]).is_err());
        assert!(Pcm::new(4_000, 1, vec![0.0; 4]).is_err());
        assert!(Pcm::new(48_000, 2, vec![0.0; 3]).is_err());
        assert!(Pcm::new(48_000, 0, vec![]).is_err());
    }

    #[test]
    fn capacity_counts_whole_chunks() {
        let b = LAYOUT.block_len(48_000);
        assert_eq!(b, 48 * LAYOUT.block_ms as usize);
        assert_eq!(capacity_bits(b * (CHUNK_BLOCKS + 1), 48_000), chunk() / 2 - 6);
        assert_eq!(capacity_bits(b * (CHUNK_BLOCKS + 1) - 1, 48_000), 0);
        let b16 = LAYOUT.block_len(16_000);
        assert_eq!(capacity_bits(b16 * (CHUNK_BLOCKS * 5 + 1), 16_000), 5 * chunk() / 2 - 6);
    }

    #[test]
    fn cells_cover_each_chunk_once_and_spread_copies() {
        let mut seen = std::collections::HashSet::new();
        for j in 0..chunk() * 3 {
            assert!(seen.insert(LAYOUT.cell(j)));
        }
        let blocks: std::collections::HashSet<usize> = (0..14).map(|j| LAYOUT.cell(j).0).collect();
        assert!(blocks.len() >= 7, "neighbouring cells land in different blocks");
        assert!(seen.iter().all(|(k, _)| k % LAYOUT.pilot_every != 0), "pilots carry nothing");
    }

    #[test]
    fn roundtrip_stereo_44k() {
        let mut pcm = music(44_100, seconds(2), 2);
        let bits = pattern(capacity_bits(pcm.frames(), pcm.rate));
        assert_eq!(bits.len(), chunk() - 6);
        embed(&mut pcm, &bits);
        assert_eq!(extract(&pcm, bits.len()), bits);
        assert_eq!(extract(&pcm, 20), bits[..20]);
        assert!(extract(&pcm, 0).is_empty());
        assert_eq!(extract(&pcm, bits.len() * 3), vec![0; bits.len() * 3], "asking past the clip reads nothing");
    }

    #[test]
    fn roundtrip_through_silence() {
        let mut pcm = music(16_000, seconds(2), 1);
        for s in &mut pcm.samples[..16_000] {
            *s = 0.0;
        }
        let bits = pattern(chunk() - 6);
        embed(&mut pcm, &bits);
        assert_eq!(extract(&pcm, bits.len()), bits);
        let loudest = pcm.samples[..14_000].iter().fold(0f32, |m, s| m.max(s.abs()));
        assert!(loudest < 0.003, "the floor stays faint: {loudest}");
    }

    #[test]
    fn change_is_small() {
        let original = music(48_000, seconds(1), 1);
        let mut pcm = original.clone();
        embed(&mut pcm, &pattern(chunk() / 2 - 6));
        let (mut err, mut sig) = (0f64, 0f64);
        for (a, b) in original.samples.iter().zip(&pcm.samples) {
            err += ((a - b) as f64).powi(2);
            sig += (*a as f64).powi(2);
        }
        let snr = 10.0 * (sig / err).log10();
        assert!(snr > 12.0, "SNR {snr:.1} dB");
    }

    #[test]
    fn dense_holds_more_and_roundtrips() {
        let mut pcm = music(22_050, 4.0, 1);
        let n = DENSE.capacity_bits(pcm.frames(), pcm.rate);
        assert!(n > 3 * ROBUST.capacity_bits(pcm.frames(), pcm.rate), "{n}");
        let bits = pattern(n);
        DENSE.embed(&mut pcm, &bits);
        assert_eq!(DENSE.extract(&pcm, n), bits);
    }

    #[test]
    fn spectrogram_has_one_row_per_block() {
        let pcm = music(16_000, 1.0, 1);
        let s = LAYOUT.spectrogram(&pcm);
        assert_eq!(s.len(), 1000 / LAYOUT.block_ms as usize);
        assert!(s[3].iter().all(|v| *v > -90.0));
        assert_eq!(pcm.duration_ms(), 1000);
        embed(&mut pcm.clone(), &[]);
    }

    /// Steady tones, some right at a band edge (1900 Hz) or next to one, with
    /// nothing else in most bands: the hardest case for band energies.
    fn tones(rate: u32, seconds: f32, edge: bool) -> Pcm {
        let samples = (0..(rate as f32 * seconds) as usize)
            .map(|i| {
                let t = i as f32 / rate as f32;
                let f = [220.0, 330.0, 440.0, 550.0][(t * 2.0) as usize % 4];
                let tau = std::f32::consts::TAU;
                0.2 * (tau * f * t).sin()
                    + 0.1 * (tau * f * 2.5 * t).sin()
                    + if edge { 0.05 * (tau * 1_900.0 * t).sin() } else { 0.0 }
            })
            .collect();
        Pcm::new(rate, 1, samples).unwrap()
    }

    /// The robust layout carries bits next to and on band edges; the dense one
    /// only beside them (a note right on an edge splits between two of its
    /// narrow bands, so sealing checks it and falls back, see `api::seal_audio`).
    #[test]
    fn steady_tones_at_band_edges_still_carry_bits() {
        for edge in [false, true] {
            let pcm = tones(16_000, 12.0, edge);
            for layout in if edge { &LAYOUTS[..1] } else { &LAYOUTS[..] } {
                let n = layout.capacity_bits(pcm.frames(), pcm.rate).min(120);
                let bits: Vec<u8> = (0..n).map(|i| ((i * 7_919) % 13 > 6) as u8).collect();
                let mut sealed = pcm.clone();
                layout.embed(&mut sealed, &bits);
                assert_eq!(layout.extract(&sealed, n), bits, "{} ms blocks, edge tone {edge}", layout.block_ms);
            }
        }
    }
}
