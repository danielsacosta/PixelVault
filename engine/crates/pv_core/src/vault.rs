//! Device vault encryption. Everything the app stores on disk (secrets you
//! made or received, settings) is sealed with one random 256-bit key that the
//! platform keystore keeps (Keychain on iOS, Keystore on Android).
//!
//! Layout: `version(1) | nonce(12) | ciphertext+tag`, AES-256-GCM with a
//! fixed associated-data label so vault blobs cannot pass as other formats.

use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use rand::RngCore;

use crate::error::{Error, Result};

/// Vault key length in bytes.
pub const KEY_LEN: usize = 32;
const VERSION: u8 = 1;
const NONCE_LEN: usize = 12;
const TAG_LEN: usize = 16;
const AAD: &[u8] = b"PixelVault vault v1";

/// A fresh random vault key.
pub fn new_key() -> Vec<u8> {
    let mut key = vec![0u8; KEY_LEN];
    rand::thread_rng().fill_bytes(&mut key);
    key
}

fn cipher(key: &[u8]) -> Result<Aes256Gcm> {
    if key.len() != KEY_LEN {
        return Err(Error::InvalidInput("vault key must be 32 bytes"));
    }
    Aes256Gcm::new_from_slice(key).map_err(|_| Error::InvalidInput("vault key"))
}

/// Encrypts `plain` for the vault.
pub fn seal(key: &[u8], plain: &[u8]) -> Result<Vec<u8>> {
    let c = cipher(key)?;
    let mut nonce = [0u8; NONCE_LEN];
    rand::thread_rng().fill_bytes(&mut nonce);
    let ct = c
        .encrypt(Nonce::from_slice(&nonce), Payload { msg: plain, aad: AAD })
        .map_err(|_| Error::InvalidInput("encrypt"))?;
    let mut out = Vec::with_capacity(1 + NONCE_LEN + ct.len());
    out.push(VERSION);
    out.extend_from_slice(&nonce);
    out.extend_from_slice(&ct);
    Ok(out)
}

/// Decrypts a blob made by [`seal`]. Another key or a tampered blob yields
/// [`Error::WrongKey`]; a truncated blob or unknown version, [`Error::Corrupted`].
pub fn open(key: &[u8], blob: &[u8]) -> Result<Vec<u8>> {
    let c = cipher(key)?;
    if blob.len() < 1 + NONCE_LEN + TAG_LEN || blob[0] != VERSION {
        return Err(Error::Corrupted);
    }
    let (nonce, ct) = blob[1..].split_at(NONCE_LEN);
    c.decrypt(Nonce::from_slice(nonce), Payload { msg: ct, aad: AAD }).map_err(|_| Error::WrongKey)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let key = new_key();
        let blob = seal(&key, b"mi boveda").unwrap();
        assert_eq!(open(&key, &blob).unwrap(), b"mi boveda");
        assert_eq!(open(&key, &seal(&key, b"").unwrap()).unwrap(), b"");
    }

    #[test]
    fn keys_and_nonces_are_fresh() {
        assert_ne!(new_key(), new_key());
        let key = new_key();
        assert_ne!(seal(&key, b"x").unwrap(), seal(&key, b"x").unwrap());
    }

    #[test]
    fn other_key_or_tamper_is_wrong_key() {
        let blob = seal(&new_key(), b"hola").unwrap();
        assert_eq!(open(&new_key(), &blob), Err(Error::WrongKey));
        let key = new_key();
        let mut blob = seal(&key, b"hola").unwrap();
        let last = blob.len() - 1;
        blob[last] ^= 1;
        assert_eq!(open(&key, &blob), Err(Error::WrongKey));
    }

    #[test]
    fn truncated_or_unknown_version_is_corrupted() {
        let key = new_key();
        let mut blob = seal(&key, b"hola").unwrap();
        assert_eq!(open(&key, &blob[..10]), Err(Error::Corrupted));
        blob[0] = 9;
        assert_eq!(open(&key, &blob), Err(Error::Corrupted));
    }

    #[test]
    fn bad_key_length_is_rejected() {
        assert!(matches!(seal(&[0u8; 5], b"x"), Err(Error::InvalidInput(_))));
        assert!(matches!(open(&[0u8; 5], b"x"), Err(Error::InvalidInput(_))));
    }
}
