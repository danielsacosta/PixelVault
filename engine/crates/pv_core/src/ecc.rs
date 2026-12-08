//! Reed-Solomon error correction over GF(256), in shortened 255-byte blocks.
//!
//! Images and video use RS(255,191): 64 parity bytes per block, repairs up to
//! 32 damaged bytes (what lossy re-compression breaks). Audio, whose bits
//! already come through a convolutional code, uses RS(255,223): 32 parity
//! bytes, 16 repairs per block (see [`crate::frame::Spec`]).

use reed_solomon::{Decoder, Encoder};

use crate::error::{Error, Result};

pub const BLOCK: usize = 255;
/// Parity bytes per block of the image and video frame.
pub const PARITY: usize = 64;
pub const DATA: usize = BLOCK - PARITY;

/// Bytes needed on the carrier to protect `len` data bytes with `parity` bytes per block.
pub fn encoded_len(len: usize, parity: usize) -> usize {
    let data = BLOCK - parity;
    len.div_ceil(data) * BLOCK - (data - (len % data)) % data
}

/// Data bytes that fit in `coded` carrier bytes (inverse of [`encoded_len`]).
pub fn data_capacity(coded: usize, parity: usize) -> usize {
    coded / BLOCK * (BLOCK - parity) + (coded % BLOCK).saturating_sub(parity)
}

/// Adds parity. The last block is shortened (no zero padding is stored).
pub fn encode(data: &[u8], parity: usize) -> Vec<u8> {
    let enc = Encoder::new(parity);
    data.chunks(BLOCK - parity).flat_map(|c| enc.encode(c).to_vec()).collect()
}

/// Repairs and strips parity. Returns the data and how many bytes were corrected.
pub fn decode(coded: &[u8], data_len: usize, parity: usize) -> Result<(Vec<u8>, usize)> {
    if coded.len() < encoded_len(data_len, parity) {
        return Err(Error::Corrupted);
    }
    let dec = Decoder::new(parity);
    let mut out = Vec::with_capacity(data_len);
    let mut fixed = 0;
    let mut pos = 0;
    let mut left = data_len;
    while left > 0 {
        let n = left.min(BLOCK - parity);
        let block = &coded[pos..pos + n + parity];
        let (buf, errs) = dec.correct_err_count(block, None).map_err(|_| Error::Corrupted)?;
        out.extend_from_slice(buf.data());
        fixed += errs;
        pos += n + parity;
        left -= n;
    }
    Ok((out, fixed))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_multi_block() {
        let data: Vec<u8> = (0..500u32).map(|i| (i * 7) as u8).collect();
        let coded = encode(&data, PARITY);
        assert_eq!(coded.len(), encoded_len(data.len(), PARITY));
        assert_eq!(decode(&coded, data.len(), PARITY).unwrap(), (data, 0));
    }

    #[test]
    fn repairs_damage() {
        let data = b"Sabado 7 p.m. en la casa de Juan".to_vec();
        let mut coded = encode(&data, PARITY);
        for i in [0, 3, 9, 20, 31] {
            coded[i] ^= 0xFF;
        }
        let (out, fixed) = decode(&coded, data.len(), PARITY).unwrap();
        assert_eq!(out, data);
        assert_eq!(fixed, 5);
    }

    #[test]
    fn too_much_damage_fails() {
        let data = vec![42u8; 100];
        let mut coded = encode(&data, PARITY);
        for b in coded.iter_mut().take(60) {
            *b ^= 0x5A;
        }
        assert!(decode(&coded, data.len(), PARITY).is_err());
    }

    #[test]
    fn short_input_fails() {
        assert_eq!(decode(&[0u8; 10], 50, PARITY), Err(Error::Corrupted));
    }

    #[test]
    fn encoded_len_values() {
        assert_eq!(encoded_len(191, PARITY), 255);
        assert_eq!(encoded_len(1, PARITY), 65);
        assert_eq!(encoded_len(192, PARITY), 255 + 65);
        assert_eq!(encoded_len(223, 32), 255);
        for n in [1, 50, 191, 192, 500] {
            assert_eq!(data_capacity(encoded_len(n, PARITY), PARITY), n);
            assert_eq!(data_capacity(encoded_len(n, 32), 32), n);
        }
        assert_eq!(data_capacity(64, PARITY), 0);
    }

    #[test]
    fn lighter_parity_roundtrips_and_repairs() {
        let data: Vec<u8> = (0..300u32).map(|i| (i * 13) as u8).collect();
        let mut coded = encode(&data, 32);
        assert_eq!(coded.len(), encoded_len(300, 32));
        for i in [1, 40, 77] {
            coded[i] ^= 0x33;
        }
        assert_eq!(decode(&coded, 300, 32).unwrap(), (data, 3));
    }
}
