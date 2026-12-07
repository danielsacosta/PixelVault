//! Reed-Solomon error correction, RS(255,191) over GF(256).
//!
//! Each 255-byte block carries 191 data bytes and 64 parity bytes, so it
//! repairs up to 32 damaged bytes per block (what lossy re-compression breaks).

use reed_solomon::{Decoder, Encoder};

use crate::error::{Error, Result};

pub const BLOCK: usize = 255;
pub const PARITY: usize = 64;
pub const DATA: usize = BLOCK - PARITY;

/// Bytes needed on the carrier to protect `len` data bytes.
pub fn encoded_len(len: usize) -> usize {
    len.div_ceil(DATA) * BLOCK - (DATA - (len % DATA)) % DATA
}

/// Adds parity. The last block is shortened (no zero padding is stored).
pub fn encode(data: &[u8]) -> Vec<u8> {
    let enc = Encoder::new(PARITY);
    data.chunks(DATA).flat_map(|c| enc.encode(c).to_vec()).collect()
}

/// Repairs and strips parity. Returns the data and how many bytes were corrected.
pub fn decode(coded: &[u8], data_len: usize) -> Result<(Vec<u8>, usize)> {
    if coded.len() < encoded_len(data_len) {
        return Err(Error::Corrupted);
    }
    let dec = Decoder::new(PARITY);
    let mut out = Vec::with_capacity(data_len);
    let mut fixed = 0;
    let mut pos = 0;
    let mut left = data_len;
    while left > 0 {
        let n = left.min(DATA);
        let block = &coded[pos..pos + n + PARITY];
        let (buf, errs) = dec.correct_err_count(block, None).map_err(|_| Error::Corrupted)?;
        out.extend_from_slice(buf.data());
        fixed += errs;
        pos += n + PARITY;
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
        let coded = encode(&data);
        assert_eq!(coded.len(), encoded_len(data.len()));
        assert_eq!(decode(&coded, data.len()).unwrap(), (data, 0));
    }

    #[test]
    fn repairs_damage() {
        let data = b"Sabado 7 p.m. en la casa de Juan".to_vec();
        let mut coded = encode(&data);
        for i in [0, 3, 9, 20, 31] {
            coded[i] ^= 0xFF;
        }
        let (out, fixed) = decode(&coded, data.len()).unwrap();
        assert_eq!(out, data);
        assert_eq!(fixed, 5);
    }

    #[test]
    fn too_much_damage_fails() {
        let data = vec![42u8; 100];
        let mut coded = encode(&data);
        for b in coded.iter_mut().take(60) {
            *b ^= 0x5A;
        }
        assert!(decode(&coded, data.len()).is_err());
    }

    #[test]
    fn short_input_fails() {
        assert_eq!(decode(&[0u8; 10], 50), Err(Error::Corrupted));
    }

    #[test]
    fn encoded_len_values() {
        assert_eq!(encoded_len(191), 255);
        assert_eq!(encoded_len(1), 65);
        assert_eq!(encoded_len(192), 255 + 65);
    }
}
