//! Frame: what is written bit by bit on a carrier.
//!
//! ```text
//! [ length, each bit repeated `len_repeat` times ] [ RS-encoded container ]
//! ```
//! The length is protected by repetition + majority vote because it must be
//! read before Reed-Solomon can be applied. Two profiles ([`Spec`]):
//!
//! | Profile | Length | Votes | RS parity | Carriers |
//! |---|---|---|---|---|
//! | [`PLAIN`] | u32 | 7 | 64 | image, video |
//! | [`CODED`] | u16 | 3 | 32 | audio (bits already go through [`crate::conv`]) |

use crate::bits::{from_bits, to_bits};
use crate::ecc;
use crate::error::{Error, Result};

/// Upper bound on a container, protects against garbage lengths.
pub const MAX_CONTAINER: usize = 1 << 20;

/// How a carrier frames its container.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Spec {
    /// Bytes of the length header (big endian).
    pub len_bytes: usize,
    /// Copies of each length bit.
    pub len_repeat: usize,
    /// Reed-Solomon parity bytes per 255-byte block.
    pub parity: usize,
}

/// Images and video: bits are read one by one, so the frame carries all the protection.
pub const PLAIN: Spec = Spec { len_bytes: 4, len_repeat: 7, parity: ecc::PARITY };
/// Carriers with an inner code (audio): a lighter frame, since most errors are already gone.
pub const CODED: Spec = Spec { len_bytes: 2, len_repeat: 3, parity: 32 };

impl Spec {
    /// Bits of the length header.
    pub fn len_bits(&self) -> usize {
        self.len_bytes * 8 * self.len_repeat
    }

    /// Largest container this profile can describe.
    pub fn max_container(&self) -> usize {
        MAX_CONTAINER.min((1usize << (8 * self.len_bytes)) - 1)
    }

    /// Number of carrier bits needed to frame `container_len` bytes.
    pub fn frame_bits(&self, container_len: usize) -> usize {
        self.len_bits() + ecc::encoded_len(container_len, self.parity) * 8
    }

    /// Container bytes that fit in `bits` carrier bits.
    pub fn container_capacity(&self, bits: usize) -> usize {
        if bits <= self.len_bits() {
            return 0;
        }
        ecc::data_capacity((bits - self.len_bits()) / 8, self.parity).min(self.max_container())
    }

    /// Builds the bit stream for a container.
    pub fn build(&self, container: &[u8]) -> Vec<u8> {
        let len = (container.len() as u32).to_be_bytes();
        let mut bits: Vec<u8> = to_bits(&len[4 - self.len_bytes..])
            .into_iter()
            .flat_map(|b| std::iter::repeat_n(b, self.len_repeat))
            .collect();
        bits.extend(to_bits(&ecc::encode(container, self.parity)));
        bits
    }

    /// Reads the length header from the first [`Spec::len_bits`] bits.
    pub fn read_len(&self, bits: &[u8]) -> Result<usize> {
        if bits.len() < self.len_bits() {
            return Err(Error::NotFound);
        }
        let voted: Vec<u8> = bits[..self.len_bits()]
            .chunks(self.len_repeat)
            .map(|c| u8::from(c.iter().map(|&b| b as usize).sum::<usize>() * 2 > self.len_repeat))
            .collect();
        let len = from_bits(&voted).iter().fold(0usize, |acc, &b| (acc << 8) | b as usize);
        if len == 0 || len > self.max_container() {
            return Err(Error::NotFound);
        }
        Ok(len)
    }

    /// Parses a full bit stream (length header + RS payload).
    pub fn parse(&self, bits: &[u8]) -> Result<Parsed> {
        let len = self.read_len(bits)?;
        let need = self.frame_bits(len);
        if bits.len() < need {
            return Err(Error::NotFound);
        }
        let coded = from_bits(&bits[self.len_bits()..need]);
        let (container, bytes_corrected) = ecc::decode(&coded, len, self.parity)?;
        Ok(Parsed { container, bytes_corrected })
    }
}

/// Decoded frame plus repair statistics.
#[derive(Debug)]
pub struct Parsed {
    pub container: Vec<u8>,
    pub bytes_corrected: usize,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_both_profiles() {
        let c = b"PV container bytes".to_vec();
        for spec in [PLAIN, CODED] {
            let bits = spec.build(&c);
            assert_eq!(bits.len(), spec.frame_bits(c.len()));
            let p = spec.parse(&bits).unwrap();
            assert_eq!(p.container, c);
            assert_eq!(p.bytes_corrected, 0);
        }
    }

    #[test]
    fn plain_is_the_original_layout() {
        assert_eq!(PLAIN.len_bits(), 224);
        assert_eq!(PLAIN.frame_bits(10), 224 + (10 + 64) * 8);
        assert_eq!(CODED.len_bits(), 48);
        assert_eq!(CODED.max_container(), 65_535);
    }

    #[test]
    fn length_survives_flipped_bits() {
        let mut bits = PLAIN.build(b"abc");
        for i in (0..PLAIN.len_bits()).step_by(PLAIN.len_repeat) {
            bits[i] ^= 1; // one wrong vote per bit
            bits[i + 1] ^= 1; // two wrong votes per bit
        }
        assert_eq!(PLAIN.read_len(&bits).unwrap(), 3);
        let mut bits = CODED.build(b"abc");
        bits[0] ^= 1;
        assert_eq!(CODED.read_len(&bits).unwrap(), 3);
    }

    #[test]
    fn garbage_is_not_found() {
        assert_eq!(PLAIN.read_len(&[0u8; 224]).unwrap_err(), Error::NotFound);
        assert_eq!(PLAIN.read_len(&[1u8; 224]).unwrap_err(), Error::NotFound);
        assert_eq!(PLAIN.read_len(&[1u8; 3]).unwrap_err(), Error::NotFound);
        assert_eq!(CODED.read_len(&[0u8; 48]).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn truncated_payload_is_not_found() {
        let bits = PLAIN.build(b"hello world");
        assert_eq!(PLAIN.parse(&bits[..bits.len() - 16]).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn capacity_matches_framing() {
        for spec in [PLAIN, CODED] {
            for bits in [0, spec.len_bits(), 2_000, 20_000] {
                let cap = spec.container_capacity(bits);
                if cap > 0 {
                    assert!(spec.frame_bits(cap) <= bits);
                    assert!(spec.frame_bits(cap + 1) > bits);
                }
            }
        }
    }
}
