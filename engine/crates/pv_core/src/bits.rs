//! Bit helpers: bytes ⇄ bits, most significant bit first.

/// Expands bytes into bits (MSB first).
pub fn to_bits(bytes: &[u8]) -> Vec<u8> {
    bytes.iter().flat_map(|b| (0..8).rev().map(move |i| (b >> i) & 1)).collect()
}

/// Packs bits (MSB first) into bytes. Trailing bits that do not fill a byte are dropped.
pub fn from_bits(bits: &[u8]) -> Vec<u8> {
    bits.as_chunks::<8>().0.iter().map(|c| c.iter().fold(0u8, |acc, b| (acc << 1) | (b & 1))).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let data = [0u8, 1, 127, 128, 255, 0xA5];
        assert_eq!(from_bits(&to_bits(&data)), data);
    }

    #[test]
    fn msb_first() {
        assert_eq!(to_bits(&[0b1000_0001]), vec![1, 0, 0, 0, 0, 0, 0, 1]);
    }

    #[test]
    fn drops_incomplete_byte() {
        assert_eq!(from_bits(&[1, 1, 1]), Vec::<u8>::new());
    }
}
