//! A clip made by another encoder (x264: High profile, B-frames, filmed
//! sideways, AAC sound) goes through the whole path: read, seal, reveal.

use pv_core::api::Unlock;
use pv_core::lock::LockSpec;
use pv_core::survival::{Channel, Verdict};
use pv_video::{container, reveal_video, seal_video, video_info, video_survival};

const CLIP: &[u8] = include_bytes!("fixtures/high_bframes_rotated.mp4");

#[test]
fn foreign_clip_is_read_upright_with_its_sound() {
    let src = container::read(CLIP).unwrap();
    assert_eq!((src.width, src.height), (320, 176));
    assert_eq!(src.quarter_turns, 3, "90° counter-clockwise");
    assert_eq!(src.units.len(), 30);
    assert!(src.audio.is_some());
    assert_eq!(pv_core::media::kind(CLIP), Some(pv_core::media::Kind::Video));
    let info = video_info(CLIP).unwrap();
    assert_eq!((info.width, info.height), (176, 320), "upright");
    assert_eq!(info.duration_ms, 1000);
    assert!(info.has_audio);
    assert_eq!((info.poster.width, info.poster.height), (176, 320));
}

#[test]
fn foreign_clip_seals_and_reveals() {
    let sealed = seal_video(CLIP, "Llevo las fotos", &LockSpec::Open, None).unwrap();
    assert_eq!(reveal_video(&sealed, &Unlock::NONE).unwrap().message, "Llevo las fotos");
    assert_eq!(pv_core::media::kind(&sealed), Some(pv_core::media::Kind::Video));
    let src = container::read(&sealed).unwrap();
    assert_eq!((src.width, src.height, src.quarter_turns), (176, 320, 0), "written upright");
    assert_eq!(src.units.len(), 30, "every frame kept");
    let audio = src.audio.unwrap();
    let original = container::read(CLIP).unwrap().audio.unwrap();
    assert_eq!(audio.samples.len(), original.samples.len(), "sound copied as is");
    assert_eq!(audio.samples[3].bytes, original.samples[3].bytes);
    let verdicts = video_survival(&sealed).unwrap();
    assert_eq!(verdicts.iter().find(|v| v.0 == Channel::Direct).unwrap().1, Verdict::Survives);
}

#[test]
fn other_files_are_refused() {
    assert!(container::read(b"").is_err());
    assert!(container::read(&CLIP[..2000]).is_err());
    assert!(seal_video(b"nope", "x", &LockSpec::Open, None).is_err());
}
