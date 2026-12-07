//! Password lock: Argon2id key derivation + AES-256-GCM authenticated encryption.
//!
//! Sealed layout: `salt(16) | nonce(12) | ciphertext+tag`.

use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use argon2::{Algorithm, Argon2, Params, Version};
use rand::RngCore;
use zeroize::Zeroizing;

use crate::error::{Error, Result};

const SALT_LEN: usize = 16;
const NONCE_LEN: usize = 12;
/// Bytes the password lock adds around the plaintext: salt, nonce and tag.
pub const OVERHEAD: usize = SALT_LEN + NONCE_LEN + 16;

/// Argon2id cost. Production defaults follow OWASP guidance; tests use a cheap profile.
#[derive(Debug, Clone, Copy)]
pub struct KdfParams {
    pub memory_kib: u32,
    pub iterations: u32,
}

impl KdfParams {
    pub const PRODUCTION: Self = Self { memory_kib: 19 * 1024, iterations: 2 };
    #[cfg(test)]
    pub const FAST: Self = Self { memory_kib: 64, iterations: 1 };
}

fn derive(password: &str, salt: &[u8], p: KdfParams) -> Result<Zeroizing<[u8; 32]>> {
    let params = Params::new(p.memory_kib, p.iterations, 1, Some(32)).map_err(|_| Error::InvalidInput("kdf params"))?;
    let mut key = Zeroizing::new([0u8; 32]);
    Argon2::new(Algorithm::Argon2id, Version::V0x13, params)
        .hash_password_into(password.as_bytes(), salt, key.as_mut())
        .map_err(|_| Error::InvalidInput("kdf"))?;
    Ok(key)
}

/// Encrypts `plaintext` with a key derived from `password`.
pub fn seal(plaintext: &[u8], password: &str, p: KdfParams) -> Result<Vec<u8>> {
    if password.is_empty() {
        return Err(Error::InvalidInput("empty password"));
    }
    let mut salt = [0u8; SALT_LEN];
    let mut nonce = [0u8; NONCE_LEN];
    rand::thread_rng().fill_bytes(&mut salt);
    rand::thread_rng().fill_bytes(&mut nonce);
    let key = derive(password, &salt, p)?;
    let cipher = Aes256Gcm::new_from_slice(key.as_ref()).expect("32-byte key");
    let ct = cipher.encrypt(Nonce::from_slice(&nonce), plaintext).map_err(|_| Error::InvalidInput("encrypt"))?;
    let mut out = Vec::with_capacity(SALT_LEN + NONCE_LEN + ct.len());
    out.extend_from_slice(&salt);
    out.extend_from_slice(&nonce);
    out.extend_from_slice(&ct);
    Ok(out)
}

/// Decrypts data produced by [`seal`]. A wrong password yields [`Error::WrongKey`].
pub fn open(sealed: &[u8], password: &str, p: KdfParams) -> Result<Vec<u8>> {
    if sealed.len() < SALT_LEN + NONCE_LEN + 16 {
        return Err(Error::Corrupted);
    }
    let (salt, rest) = sealed.split_at(SALT_LEN);
    let (nonce, ct) = rest.split_at(NONCE_LEN);
    let key = derive(password, salt, p)?;
    let cipher = Aes256Gcm::new_from_slice(key.as_ref()).expect("32-byte key");
    cipher.decrypt(Nonce::from_slice(nonce), ct).map_err(|_| Error::WrongKey)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip() {
        let s = seal(b"hola", "clave", KdfParams::FAST).unwrap();
        assert_eq!(open(&s, "clave", KdfParams::FAST).unwrap(), b"hola");
    }

    #[test]
    fn wrong_password() {
        let s = seal(b"hola", "clave", KdfParams::FAST).unwrap();
        assert_eq!(open(&s, "otra", KdfParams::FAST), Err(Error::WrongKey));
    }

    #[test]
    fn fresh_salt_and_nonce_each_time() {
        let a = seal(b"hola", "clave", KdfParams::FAST).unwrap();
        let b = seal(b"hola", "clave", KdfParams::FAST).unwrap();
        assert_ne!(a, b);
    }

    #[test]
    fn rejects_empty_password_and_short_input() {
        assert!(seal(b"x", "", KdfParams::FAST).is_err());
        assert_eq!(open(&[0u8; 10], "x", KdfParams::FAST), Err(Error::Corrupted));
    }

    #[test]
    fn tamper_is_detected() {
        let mut s = seal(b"hola", "clave", KdfParams::FAST).unwrap();
        let last = s.len() - 1;
        s[last] ^= 1;
        assert_eq!(open(&s, "clave", KdfParams::FAST), Err(Error::WrongKey));
    }
}
