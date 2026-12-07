//! Frame: what is written bit by bit on a carrier.
//!
//! ```text
//! [ length: u32, each bit repeated LEN_REPEAT times ] [ RS-encoded container ]
//! ```
//! The length is protected by repetition + majority vote because it must be
//! read before Reed-Solomon can be applied.

use crate::bits::{from_bits, to_bits};
use crate::ecc;
use crate::error::{Error, Result};

pub const LEN_REPEAT: usize = 7;
pub const LEN_BITS: usize = 32 * LEN_REPEAT;
/// Upper bound on a container, protects against garbage lengths.
pub const MAX_CONTAINER: usize = 1 << 20;

/// Number of carrier bits needed to frame `container_len` bytes.
pub fn frame_bits(container_len: usize) -> usize {
    LEN_BITS + ecc::encoded_len(container_len) * 8
}

/// Builds the bit stream for a container.
pub fn build(container: &[u8]) -> Vec<u8> {
    let len = (container.len() as u32).to_be_bytes();
    let mut bits: Vec<u8> = to_bits(&len).into_iter().flat_map(|b| std::iter::repeat(b).take(LEN_REPEAT)).collect();
    bits.extend(to_bits(&ecc::encode(container)));
    bits
}

/// Reads the length header from the first [`LEN_BITS`] bits.
pub fn read_len(bits: &[u8]) -> Result<usize> {
    if bits.len() < LEN_BITS {
        return Err(Error::NotFound);
    }
    let voted: Vec<u8> = bits[..LEN_BITS]
        .chunks(LEN_REPEAT)
        .map(|c| u8::from(c.iter().map(|&b| b as usize).sum::<usize>() * 2 > LEN_REPEAT))
        .collect();
    let len = u32::from_be_bytes(from_bits(&voted).try_into().unwrap()) as usize;
    if len == 0 || len > MAX_CONTAINER {
        return Err(Error::NotFound);
    }
    Ok(len)
}

/// Decoded frame plus repair statistics.
#[derive(Debug)]
pub struct Parsed {
    pub container: Vec<u8>,
    pub bytes_corrected: usize,
}

/// Parses a full bit stream (length header + RS payload).
pub fn parse(bits: &[u8]) -> Result<Parsed> {
    let len = read_len(bits)?;
    let need = frame_bits(len);
    if bits.len() < need {
        return Err(Error::NotFound);
    }
    let coded = from_bits(&bits[LEN_BITS..need]);
    let (container, bytes_corrected) = ecc::decode(&coded, len)?;
    Ok(Parsed { container, bytes_corrected })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let c = b"PV container bytes".to_vec();
        let bits = build(&c);
        assert_eq!(bits.len(), frame_bits(c.len()));
        let p = parse(&bits).unwrap();
        assert_eq!(p.container, c);
        assert_eq!(p.bytes_corrected, 0);
    }

    #[test]
    fn length_survives_flipped_bits() {
        let mut bits = build(b"abc");
        for i in (0..LEN_BITS).step_by(LEN_REPEAT) {
            bits[i] ^= 1; // one wrong vote per bit
            bits[i + 1] ^= 1; // two wrong votes per bit
        }
        assert_eq!(read_len(&bits).unwrap(), 3);
    }

    #[test]
    fn garbage_is_not_found() {
        assert_eq!(read_len(&[0u8; LEN_BITS]).unwrap_err(), Error::NotFound);
        assert_eq!(read_len(&[1u8; LEN_BITS]).unwrap_err(), Error::NotFound);
        assert_eq!(read_len(&[1u8; 3]).unwrap_err(), Error::NotFound);
    }

    #[test]
    fn truncated_payload_is_not_found() {
        let bits = build(b"hello world");
        assert_eq!(parse(&bits[..bits.len() - 16]).unwrap_err(), Error::NotFound);
    }
}
