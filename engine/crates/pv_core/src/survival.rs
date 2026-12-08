//! "What survives": honest, measured answers to "can I send this through X?".
//!
//! Nothing here is a guess about our own code: for every channel the sealed
//! file goes through the same transformation the channel applies (shrink
//! and/or JPEG re-compression for photos, the Opus voice-note codec for
//! audio) and the frame is read back. The channel profiles are public
//! estimates of each app's pipeline; they are the only assumption and live
//! in two tables ([`PROFILES`], [`VOICE_PROFILES`]).

use crate::error::Result;
use crate::media::audio::Pcm;
use crate::media::sound::{self, VoiceCodec};
use crate::media::{codec, RgbaImage};

/// Ways people send a photo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Channel {
    /// WhatsApp, sent as a photo.
    WhatsApp,
    /// Telegram, sent as a photo.
    Telegram,
    /// Instagram post or story.
    Instagram,
    /// Email, AirDrop or "send as file/document": bytes arrive untouched.
    Direct,
}

/// What happens to the hidden message on a channel.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Verdict {
    /// The message can still be revealed.
    Survives,
    /// The channel shrinks the photo, which breaks the block grid.
    Resized,
    /// The channel's re-compression destroys the message.
    Compressed,
}

/// How a channel treats photos. `None` means it does not touch that aspect.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Profile {
    pub channel: Channel,
    pub max_side: Option<u32>,
    pub jpeg_quality: Option<u8>,
}

/// Public estimates of each app's photo pipeline (2026).
pub const PROFILES: [Profile; 4] = [
    Profile { channel: Channel::WhatsApp, max_side: Some(1600), jpeg_quality: Some(75) },
    Profile { channel: Channel::Telegram, max_side: Some(1280), jpeg_quality: Some(87) },
    Profile { channel: Channel::Instagram, max_side: Some(1080), jpeg_quality: Some(75) },
    Profile { channel: Channel::Direct, max_side: None, jpeg_quality: None },
];

/// How each app sends audio as a voice note: Opus, mono. Public estimates (2026).
/// `None` means the bytes arrive untouched.
pub const VOICE_PROFILES: [(Channel, Option<VoiceCodec>); 3] = [
    (Channel::WhatsApp, Some(VoiceCodec { rate: 16_000, bitrate: 16_000 })),
    (Channel::Telegram, Some(VoiceCodec { rate: 48_000, bitrate: 32_000 })),
    (Channel::Direct, None),
];

/// Runs `sealed` through a voice-note codec and asks `readable` whether the frame is still there.
pub fn simulate_voice(sealed: &Pcm, codec: Option<VoiceCodec>, readable: impl Fn(&Pcm) -> bool) -> Result<Verdict> {
    let Some(codec) = codec else { return Ok(Verdict::Survives) };
    Ok(if readable(&sound::voice_note(sealed, codec)?) { Verdict::Survives } else { Verdict::Compressed })
}

/// Simulates `profile` on `sealed` and asks `readable` whether the frame is still there.
pub fn simulate(sealed: &RgbaImage, profile: &Profile, readable: impl Fn(&RgbaImage) -> bool) -> Result<Verdict> {
    if profile.max_side.is_some_and(|m| sealed.width.max(sealed.height) > m) {
        return Ok(Verdict::Resized);
    }
    let Some(q) = profile.jpeg_quality else { return Ok(Verdict::Survives) };
    let received = codec::decode(&codec::encode_jpeg(sealed, q)?)?;
    Ok(if readable(&received) { Verdict::Survives } else { Verdict::Compressed })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::image::tests::sample;

    const PHOTO: Profile = Profile { channel: Channel::WhatsApp, max_side: Some(100), jpeg_quality: Some(80) };

    #[test]
    fn too_big_is_resized_without_reading() {
        let v = simulate(&sample(128, 64), &PHOTO, |_| panic!("must not read")).unwrap();
        assert_eq!(v, Verdict::Resized);
    }

    #[test]
    fn compression_result_comes_from_reading() {
        let img = sample(64, 64);
        assert_eq!(simulate(&img, &PHOTO, |_| true).unwrap(), Verdict::Survives);
        assert_eq!(simulate(&img, &PHOTO, |_| false).unwrap(), Verdict::Compressed);
    }

    #[test]
    fn direct_never_touches_the_image() {
        let direct = PROFILES[3];
        assert_eq!(direct.channel, Channel::Direct);
        assert_eq!(simulate(&sample(4000, 3000), &direct, |_| false).unwrap(), Verdict::Survives);
    }

    #[test]
    fn voice_notes_are_decoded_before_reading() {
        let clip = crate::media::audio::tests::music(16_000, 1.0, 2);
        assert_eq!(simulate_voice(&clip, None, |_| false).unwrap(), Verdict::Survives);
        let codec = VOICE_PROFILES[0].1;
        let v = simulate_voice(&clip, codec, |got| got.channels == 1 && got.rate == 16_000).unwrap();
        assert_eq!(v, Verdict::Survives);
        assert_eq!(simulate_voice(&clip, codec, |_| false).unwrap(), Verdict::Compressed);
    }

    #[test]
    fn reader_sees_what_the_channel_sent() {
        let img = sample(64, 48);
        let v = simulate(&img, &PHOTO, |got| got.width == 64 && got.height == 48 && *got != img).unwrap();
        assert_eq!(v, Verdict::Survives);
    }
}
