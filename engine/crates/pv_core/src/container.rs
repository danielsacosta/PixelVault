//! Container: the self-describing envelope around a (possibly encrypted) body.
//!
//! ```text
//! offset size field
//! 0      2    magic "PV"
//! 2      1    version (1 or 2)
//! 3      1    lock kind
//! 4      1    hint length H
//! 5      H    hint (UTF-8, plaintext, optional)
//! 5+H    4    body length L (big endian)
//! 9+H    L    body
//! 9+H+L  4    CRC-32 of everything before
//! ```
//!
//! The layout is the same in both versions. What changes is the body once
//! opened: in v1 it is the message; in v2 it is a [`crate::payload`] (an
//! optional sender card, then the message). New secrets are always v2.

use crate::error::{Error, Result};
use crate::lock::LockKind;

pub const MAGIC: [u8; 2] = *b"PV";
/// Version written by this engine.
pub const VERSION: u8 = 2;
/// The first format, still read.
pub const V1: u8 = 1;
/// Bytes a container adds around its body and hint.
pub const OVERHEAD: usize = 13;

/// Decoded container.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Container {
    pub version: u8,
    pub lock: LockKind,
    pub hint: String,
    pub body: Vec<u8>,
}

impl Container {
    pub fn encode(&self) -> Result<Vec<u8>> {
        let hint = self.hint.as_bytes();
        if hint.len() > u8::MAX as usize {
            return Err(Error::InvalidInput("hint longer than 255 bytes"));
        }
        if self.version != VERSION && self.version != V1 {
            return Err(Error::InvalidInput("container version"));
        }
        let mut out = Vec::with_capacity(OVERHEAD + hint.len() + self.body.len());
        out.extend_from_slice(&MAGIC);
        out.push(self.version);
        out.push(self.lock as u8);
        out.push(hint.len() as u8);
        out.extend_from_slice(hint);
        out.extend_from_slice(&(self.body.len() as u32).to_be_bytes());
        out.extend_from_slice(&self.body);
        let crc = crc32fast::hash(&out);
        out.extend_from_slice(&crc.to_be_bytes());
        Ok(out)
    }

    pub fn decode(data: &[u8]) -> Result<Self> {
        if data.len() < OVERHEAD || data[0..2] != MAGIC {
            return Err(Error::NotFound);
        }
        let version = data[2];
        if version != VERSION && version != V1 {
            return Err(Error::UnsupportedVersion(data[2]));
        }
        let lock = LockKind::from_u8(data[3]).ok_or(Error::Corrupted)?;
        let h = data[4] as usize;
        let body_at = 5 + h + 4;
        if data.len() < body_at + 4 {
            return Err(Error::Corrupted);
        }
        let len = u32::from_be_bytes(data[5 + h..body_at].try_into().unwrap()) as usize;
        let end = body_at.checked_add(len).ok_or(Error::Corrupted)?;
        if data.len() < end + 4 {
            return Err(Error::Corrupted);
        }
        let crc = u32::from_be_bytes(data[end..end + 4].try_into().unwrap());
        if crc32fast::hash(&data[..end]) != crc {
            return Err(Error::Corrupted);
        }
        let hint = String::from_utf8(data[5..5 + h].to_vec()).map_err(|_| Error::Corrupted)?;
        Ok(Self { version, lock, hint, body: data[body_at..end].to_vec() })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> Container {
        Container {
            version: VERSION,
            lock: LockKind::Password,
            hint: "¿Dónde nos conocimos?".into(),
            body: b"secret".to_vec(),
        }
    }

    #[test]
    fn roundtrip() {
        let c = sample();
        assert_eq!(Container::decode(&c.encode().unwrap()).unwrap(), c);
    }

    #[test]
    fn trailing_bytes_are_ignored() {
        let mut bytes = sample().encode().unwrap();
        bytes.extend_from_slice(&[0, 0, 0]);
        assert_eq!(Container::decode(&bytes).unwrap(), sample());
    }

    #[test]
    fn rejects_bad_magic() {
        assert_eq!(Container::decode(&[0u8; 20]), Err(Error::NotFound));
    }

    #[test]
    fn rejects_flipped_bit() {
        let mut bytes = sample().encode().unwrap();
        bytes[10] ^= 1;
        assert_eq!(Container::decode(&bytes), Err(Error::Corrupted));
    }

    #[test]
    fn rejects_future_version() {
        let mut bytes = sample().encode().unwrap();
        bytes[2] = 9;
        assert_eq!(Container::decode(&bytes), Err(Error::UnsupportedVersion(9)));
    }

    #[test]
    fn rejects_truncated() {
        let bytes = sample().encode().unwrap();
        assert_eq!(Container::decode(&bytes[..bytes.len() - 6]), Err(Error::Corrupted));
    }

    #[test]
    fn rejects_long_hint() {
        let c = Container { version: VERSION, lock: LockKind::Open, hint: "x".repeat(300), body: vec![] };
        assert!(c.encode().is_err());
    }

    #[test]
    fn v1_is_still_read_and_unknown_versions_not_written() {
        let v1 = Container { version: V1, ..sample() };
        assert_eq!(Container::decode(&v1.encode().unwrap()).unwrap().version, V1);
        assert!(Container { version: 3, ..sample() }.encode().is_err());
    }
}
