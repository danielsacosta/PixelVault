//! M4's promise: a secret in an audio clip survives being sent as a voice
//! note. The clip goes through the real Opus codec (ropus, bit-exact with
//! libopus) at each app's settings, then the full reveal runs on what comes out.

use pv_core::api::{audio_survival, reveal_audio, seal_audio, Unlock};
use pv_core::media::audio::Pcm;
use pv_core::media::sound::{self, VoiceCodec};
use pv_core::survival::{Channel, Verdict};
use pv_core::LockSpec;

const RATE: u32 = 44_100;
const SECONDS: f32 = 60.0;
const MSG: &str = "Sábado 7 p.m.";

/// Speech-like: syllables with formants, pitch glides and pauses.
fn speech() -> Pcm {
    let n = (RATE as f32 * SECONDS) as usize;
    let (mut seed, mut phase) = (5u32, 0f32);
    let mut out = Vec::with_capacity(n);
    for t in 0..n {
        let s = t as f32 / RATE as f32;
        let syl = (s * 4.0) as usize;
        let voiced = (s * 4.0).fract() < 0.7 && syl % 7 != 6;
        let f0 = 110.0 + 30.0 * (s * 1.3).sin() + 15.0 * (syl % 5) as f32;
        phase += 2.0 * std::f32::consts::PI * f0 / RATE as f32;
        let formants = [500.0 + 200.0 * (syl % 3) as f32, 1500.0 + 400.0 * (syl % 4) as f32, 2500.0];
        let mut v = 0.0;
        if voiced {
            for h in 1..40 {
                let f = f0 * h as f32;
                let gain: f32 = formants.iter().map(|&fm| 1.0 / (1.0 + ((f - fm) / 150.0).powi(2))).sum();
                v += (phase * h as f32).sin() * gain * 0.04;
            }
        }
        seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12_345);
        v += ((seed >> 16) as f32 / 65_536.0 - 0.5) * if voiced { 0.01 } else { 0.004 };
        out.push(v);
    }
    Pcm::new(RATE, 1, out).unwrap()
}

/// Music-like: chords of harmonic voices, slow swell, a little noise. Stereo.
fn music() -> Pcm {
    let n = (RATE as f32 * SECONDS) as usize;
    let notes = [196.0f32, 246.9, 293.7, 392.0, 523.3, 659.3];
    let mut seed = 99u32;
    let mut out = Vec::with_capacity(n * 2);
    for t in 0..n {
        let s = t as f32 / RATE as f32;
        let chord = (s / 0.75) as usize;
        let mut v = 0.0;
        for (i, f0) in notes.iter().enumerate() {
            let f = f0 * if (chord + i).is_multiple_of(3) { 1.25 } else { 1.0 };
            for h in 1..6 {
                v += (2.0 * std::f32::consts::PI * f * h as f32 * s).sin() * 0.05 / h as f32;
            }
        }
        seed = seed.wrapping_mul(1_103_515_245).wrapping_add(12_345);
        v += ((seed >> 16) as f32 / 65_536.0 - 0.5) * 0.02;
        v *= 0.6 + 0.4 * (2.0 * std::f32::consts::PI * s / 3.0).sin();
        out.extend_from_slice(&[v, v * 0.9]);
    }
    Pcm::new(RATE, 2, out).unwrap()
}

fn survives(clip: Pcm, codecs: &[VoiceCodec]) {
    let sealed = seal_audio(&sound::encode_wav(&clip), MSG, &LockSpec::Open, None).unwrap();
    let pcm = sound::decode(&sealed).unwrap();
    for &codec in codecs {
        let note = sound::encode_wav(&sound::voice_note(&pcm, codec).unwrap());
        let out = reveal_audio(&note, &Unlock::NONE).unwrap_or_else(|e| panic!("{codec:?}: {e:?}"));
        assert_eq!(out.message, MSG, "{codec:?}");
    }
    let report = audio_survival(&sealed).unwrap();
    assert_eq!(
        report,
        vec![
            (Channel::WhatsApp, Verdict::Survives),
            (Channel::Telegram, Verdict::Survives),
            (Channel::Direct, Verdict::Survives)
        ]
    );
}

const VOICE_NOTES: [VoiceCodec; 3] = [
    VoiceCodec { rate: 16_000, bitrate: 16_000 },
    VoiceCodec { rate: 16_000, bitrate: 24_000 },
    VoiceCodec { rate: 48_000, bitrate: 32_000 },
];

#[test]
fn speech_survives_voice_notes() {
    survives(speech(), &VOICE_NOTES);
}

#[test]
fn music_survives_voice_notes() {
    survives(music(), &VOICE_NOTES);
}
