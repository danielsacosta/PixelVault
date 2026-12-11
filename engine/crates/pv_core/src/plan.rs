//! Where a carrier keeps each bit, in the order it writes them.
//!
//! Sealing is split in two so the app can show the real thing: [`plan_image`],
//! [`plan_audio`] or [`plan_video`] build the exact bits (encrypted, framed,
//! error-corrected) and say where each one goes; the app draws them going
//! there while the person holds, and then `seal_*_with` writes those same
//! bits. Revealing returns the same map with the bits it read
//! ([`crate::api::RevealReport`]). See `spec/05-design-system.md` §4b–4c.

use crate::api::{check_room, seal_bits, Sender};
use crate::conv;
use crate::error::{Error, Result};
use crate::frame;
use crate::lock::LockSpec;
use crate::media::audio::{self, Layout, CHUNK_BLOCKS};
use crate::media::{image, video};

/// Where the written bits live, in order.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CarrierMap {
    /// One bit per 8×8 block, row by row from the top left, filling `frames`
    /// in order (a photo is frame 0; a video uses 1 of every
    /// [`video::EVERY`] frames, only as many as the bits need).
    Blocks { columns: usize, rows: usize, frames: Vec<usize> },
    /// Audio: written bit `i` moves the energy of band `cells[i].1` in time
    /// block `cells[i].0`. Bands are in Hz; every `pilot_every`-th block is a
    /// pilot that carries nothing; cells are interleaved inside chunks of
    /// `chunk_blocks` blocks.
    Cells { block_ms: u32, bands: Vec<(u32, u32)>, pilot_every: usize, chunk_blocks: usize, cells: Vec<(usize, usize)> },
}

impl CarrierMap {
    /// A photo of `w`×`h`.
    pub fn image(w: usize, h: usize) -> Self {
        Self::Blocks { columns: w / 8, rows: h / 8, frames: vec![0] }
    }

    /// A video of `w`×`h` frames holding `bits` bits.
    pub fn video(w: usize, h: usize, bits: usize) -> Self {
        let per = ((w / 8) * (h / 8)).max(1);
        let used = bits.div_ceil(per).max(1);
        Self::Blocks { columns: w / 8, rows: h / 8, frames: (0..used).map(|i| i * video::EVERY).collect() }
    }

    /// An audio clip written with `layout`, holding `written` coded bits.
    pub fn audio(layout: &Layout, written: usize) -> Self {
        Self::Cells {
            block_ms: layout.block_ms,
            bands: layout.bands.iter().map(|&(lo, hi)| (lo as u32, hi as u32)).collect(),
            pilot_every: layout.pilot_every,
            chunk_blocks: CHUNK_BLOCKS,
            cells: (0..written).map(|i| layout.cell(i)).collect(),
        }
    }
}

/// The bits a seal will write and where.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SealPlan {
    /// The framed bits: length header, container, Reed-Solomon parity.
    pub bits: Vec<u8>,
    /// What lands in the carrier, in order: `bits` in blocks; for audio,
    /// their convolutional code (two cells per bit, plus the tail).
    pub written: Vec<u8>,
    pub map: CarrierMap,
    /// Index of the audio layout in [`audio::LAYOUTS`]; 0 for blocks.
    pub layout: usize,
}

/// The seal of `message` in a `w`×`h` photo.
pub fn plan_image(w: u32, h: u32, message: &str, lock: &LockSpec, sender: Option<&Sender>) -> Result<SealPlan> {
    let bits = seal_bits(message, lock, sender, frame::PLAIN)?;
    check_room(&bits, image::capacity_bits(w, h))?;
    Ok(SealPlan { written: bits.clone(), bits, map: CarrierMap::image(w as usize, h as usize), layout: 0 })
}

/// The seal of `message` in a video of `frames` frames of `w`×`h` (the sealed size).
pub fn plan_video(
    w: usize,
    h: usize,
    frames: usize,
    message: &str,
    lock: &LockSpec,
    sender: Option<&Sender>,
) -> Result<SealPlan> {
    let bits = seal_bits(message, lock, sender, frame::PLAIN)?;
    check_room(&bits, video::capacity_bits(frames, w, h))?;
    let map = CarrierMap::video(w, h, bits.len());
    Ok(SealPlan { written: bits.clone(), bits, map, layout: 0 })
}

/// The seal of `message` in an audio clip of `frames` samples at `rate`:
/// the voice-note-proof layout when the message fits, else the dense one.
pub fn plan_audio(
    frames: usize,
    rate: u32,
    message: &str,
    lock: &LockSpec,
    sender: Option<&Sender>,
) -> Result<SealPlan> {
    let bits = seal_bits(message, lock, sender, frame::CODED)?;
    let room = |l: &Layout| l.capacity_bits(frames, rate);
    let Some(layout) = audio::LAYOUTS.iter().position(|l| bits.len() <= room(l)) else {
        let most = audio::LAYOUTS.iter().map(room).max().unwrap_or(0);
        return Err(Error::CapacityExceeded { needed: bits.len().div_ceil(8), available: most / 8 });
    };
    let written = conv::encode(&bits);
    let map = CarrierMap::audio(&audio::LAYOUTS[layout], written.len());
    Ok(SealPlan { bits, written, map, layout })
}

/// What a carrier mapped by `map` holds for the framed `bits`, in the order
/// of the map: the bits themselves in blocks, their code in audio cells.
pub fn written_of(map: &CarrierMap, bits: &[u8]) -> Vec<u8> {
    match map {
        CarrierMap::Blocks { .. } => bits.to_vec(),
        CarrierMap::Cells { .. } => conv::encode(bits),
    }
}

/// Coded bits an audio frame of `bits` bits writes.
pub fn audio_written(bits: usize) -> usize {
    conv::coded_len(bits)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::{self, Unlock};
    use crate::media::audio::tests::music;
    use crate::media::image::tests::sample;
    use crate::media::sound;

    #[test]
    fn written_of_matches_what_each_plan_writes() {
        let image = plan_image(320, 240, "hola", &LockSpec::Open, None).unwrap();
        assert_eq!(written_of(&image.map, &image.bits), image.written);
        let pcm = music(16_000, 120.0, 1);
        let audio = plan_audio(pcm.frames(), pcm.rate, "hola", &LockSpec::Open, None).unwrap();
        assert_eq!(written_of(&audio.map, &audio.bits), audio.written);
        assert_eq!(audio.written.len(), audio_written(audio.bits.len()));
    }

    #[test]
    fn image_plan_is_what_the_seal_writes() {
        let cover = sample(320, 240);
        let plan = plan_image(320, 240, "hola", &LockSpec::Open, None).unwrap();
        assert_eq!(plan.map, CarrierMap::Blocks { columns: 40, rows: 30, frames: vec![0] });
        assert_eq!(plan.written, plan.bits);
        let sealed = api::seal_image_with(&cover, &plan.bits).unwrap();
        // The blocks hold exactly the planned bits, in raster order.
        assert_eq!(image::extract(&sealed, 0, plan.bits.len()), plan.bits);
        let out = api::reveal_image(&sealed, &Unlock::NONE).unwrap();
        assert_eq!(out.message, "hola");
        assert_eq!(out.report.bits, plan.bits);
        assert_eq!(out.report.map, Some(plan.map));
    }

    #[test]
    fn image_plan_refuses_what_does_not_fit() {
        let long = "x".repeat(400);
        assert!(matches!(plan_image(64, 64, &long, &LockSpec::Open, None), Err(Error::CapacityExceeded { .. })));
    }

    #[test]
    fn video_map_uses_only_the_carriers_the_bits_need() {
        assert_eq!(CarrierMap::video(64, 64, 64), CarrierMap::Blocks { columns: 8, rows: 8, frames: vec![0] });
        assert_eq!(CarrierMap::video(64, 64, 65), CarrierMap::Blocks { columns: 8, rows: 8, frames: vec![0, 3] });
        assert_eq!(CarrierMap::video(64, 64, 0), CarrierMap::Blocks { columns: 8, rows: 8, frames: vec![0] });
    }

    #[test]
    fn video_plan_checks_room() {
        let plan = plan_video(320, 240, 30, "hola", &LockSpec::Open, None).unwrap();
        assert_eq!(plan.map, CarrierMap::Blocks { columns: 40, rows: 30, frames: vec![0] });
        let long = "x".repeat(4000);
        assert!(plan_video(64, 64, 3, &long, &LockSpec::Open, None).is_err());
    }

    #[test]
    fn audio_plan_cells_are_the_layout_cells_and_the_seal_reads_back() {
        let pcm = music(16_000, 120.0, 1);
        let plan = plan_audio(pcm.frames(), pcm.rate, "hola", &LockSpec::Open, None).unwrap();
        assert_eq!(plan.layout, 0);
        assert_eq!(plan.written, conv::encode(&plan.bits));
        assert_eq!(plan.written.len(), audio_written(plan.bits.len()));
        let CarrierMap::Cells { block_ms, bands, pilot_every, chunk_blocks, cells } = &plan.map else {
            panic!("audio maps to cells")
        };
        assert_eq!((*block_ms, *pilot_every, *chunk_blocks), (120, 4, CHUNK_BLOCKS));
        assert_eq!(bands, &vec![(300, 1000), (1000, 1800), (1800, 2800)]);
        assert_eq!(cells.len(), plan.written.len());
        // No cell sits on a pilot, and each (block, band) is used once.
        assert!(cells.iter().all(|(k, _)| k % pilot_every != 0));
        let mut seen = cells.clone();
        seen.sort();
        seen.dedup();
        assert_eq!(seen.len(), cells.len());
        let file = sound::encode_wav(&pcm);
        let sealed = api::seal_audio_with(&file, &plan.bits, plan.layout).unwrap();
        let out = api::reveal_audio(&sealed, &Unlock::NONE).unwrap();
        assert_eq!(out.message, "hola");
        assert_eq!(out.report.map.as_ref(), Some(&plan.map));
    }

    #[test]
    fn audio_plan_falls_back_to_the_dense_layout_then_refuses() {
        let pcm = music(16_000, 60.0, 1);
        let room = |l: &Layout| {
            api::message_capacity_in(
                frame::CODED.container_capacity(l.capacity_bits(pcm.frames(), pcm.rate)),
                crate::lock::LockKind::Open,
                0,
                None,
            )
        };
        assert!(room(&audio::DENSE) > room(&audio::ROBUST) + 1);
        let message = "x".repeat(room(&audio::ROBUST) + 1);
        let plan = plan_audio(pcm.frames(), pcm.rate, &message, &LockSpec::Open, None).unwrap();
        assert_eq!(plan.layout, 1);
        let huge = "x".repeat(audio::DENSE.capacity_bits(pcm.frames(), pcm.rate));
        assert!(matches!(
            plan_audio(pcm.frames(), pcm.rate, &huge, &LockSpec::Open, None),
            Err(Error::CapacityExceeded { .. })
        ));
    }
}
