//! Device identity and the "Solo para" (recipient) lock.
//!
//! Every phone has one X25519 key pair, made on first launch. The secret
//! never leaves the device keystore; the public key travels in connection
//! codes and sender cards.
//!
//! Sealing to a connection follows the Noise "X" one-way pattern, so the
//! recipient learns who sent it without any server:
//!
//! ```text
//! E = e·G (ephemeral)                   R = recipient public, S = sender public
//! k1 = HKDF(salt = E‖R, dh(e, R))       enc_s = AES-GCM(k1, S)   (hides the sender)
//! k2 = HKDF(salt = E‖R, dh(e, R)‖dh(s, R))
//! body = E(32) ‖ enc_s(48) ‖ AES-GCM(k2, message)
//! ```
//!
//! Only `R` can derive `k1`, and only the holder of `s` could have produced
//! `k2`: a body that opens proves both "this is for you" and "this is from S".
//! Each key is used once (fresh `e`), so fixed nonces are safe.

use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use hkdf::Hkdf;
use sha2::Sha256;
use x25519_dalek::{PublicKey, StaticSecret};
use zeroize::Zeroizing;

use crate::error::{Error, Result};

/// Length of X25519 secrets and public keys.
pub const KEY_LEN: usize = 32;
const TAG_LEN: usize = 16;
/// Bytes the recipient lock adds around the message.
pub const RECIPIENT_OVERHEAD: usize = KEY_LEN + (KEY_LEN + TAG_LEN) + TAG_LEN;
const NONCE: [u8; 12] = [0; 12];

/// A fresh random identity secret.
pub fn new_secret() -> [u8; KEY_LEN] {
    StaticSecret::random_from_rng(rand::thread_rng()).to_bytes()
}

/// Public key of an identity secret.
pub fn public_key(secret: &[u8]) -> Result<[u8; KEY_LEN]> {
    Ok(PublicKey::from(&to_secret(secret)?).to_bytes())
}

fn to_secret(bytes: &[u8]) -> Result<StaticSecret> {
    let arr: [u8; KEY_LEN] = bytes.try_into().map_err(|_| Error::InvalidInput("identity key must be 32 bytes"))?;
    Ok(StaticSecret::from(arr))
}

fn to_public(bytes: &[u8]) -> Result<PublicKey> {
    let arr: [u8; KEY_LEN] = bytes.try_into().map_err(|_| Error::InvalidInput("public key must be 32 bytes"))?;
    Ok(PublicKey::from(arr))
}

/// Diffie-Hellman that refuses low-order points (an all-zero shared secret).
fn dh(secret: &StaticSecret, public: &PublicKey) -> Result<Zeroizing<[u8; 32]>> {
    let shared = secret.diffie_hellman(public);
    if !shared.was_contributory() {
        return Err(Error::InvalidInput("weak public key"));
    }
    Ok(Zeroizing::new(shared.to_bytes()))
}

fn derive(salt: &[u8], ikm: &[u8], info: &[u8]) -> Zeroizing<[u8; 32]> {
    let mut key = Zeroizing::new([0u8; 32]);
    Hkdf::<Sha256>::new(Some(salt), ikm).expand(info, key.as_mut()).expect("32 bytes is a valid HKDF length");
    key
}

fn cipher(key: &[u8; 32]) -> Aes256Gcm {
    Aes256Gcm::new_from_slice(key).expect("32-byte key")
}

struct Keys {
    k1: Zeroizing<[u8; 32]>,
    salt: Vec<u8>,
    dh1: Zeroizing<[u8; 32]>,
}

fn first_key(eph: &[u8; KEY_LEN], recipient: &[u8; KEY_LEN], dh1: Zeroizing<[u8; 32]>) -> Keys {
    let salt = [eph.as_slice(), recipient.as_slice()].concat();
    Keys { k1: derive(&salt, dh1.as_ref(), b"PixelVault recipient v1 sender"), salt, dh1 }
}

fn second_key(keys: &Keys, dh2: &Zeroizing<[u8; 32]>) -> Zeroizing<[u8; 32]> {
    let ikm = Zeroizing::new([keys.dh1.as_slice(), dh2.as_slice()].concat());
    derive(&keys.salt, &ikm, b"PixelVault recipient v1 message")
}

/// Encrypts `plain` so only `recipient` can open it, proving it came from `sender_secret`.
pub fn seal_to(recipient: &[u8], sender_secret: &[u8], plain: &[u8]) -> Result<Vec<u8>> {
    let r = to_public(recipient)?;
    let s = to_secret(sender_secret)?;
    let e = StaticSecret::random_from_rng(rand::thread_rng());
    let eph = PublicKey::from(&e).to_bytes();
    let keys = first_key(&eph, r.as_bytes(), dh(&e, &r)?);
    let sender_pub = PublicKey::from(&s).to_bytes();
    let enc_s = cipher(&keys.k1)
        .encrypt(Nonce::from_slice(&NONCE), Payload { msg: &sender_pub, aad: &eph })
        .map_err(|_| Error::InvalidInput("encrypt"))?;
    let k2 = second_key(&keys, &dh(&s, &r)?);
    let aad = [eph.as_slice(), enc_s.as_slice()].concat();
    let ct = cipher(&k2)
        .encrypt(Nonce::from_slice(&NONCE), Payload { msg: plain, aad: &aad })
        .map_err(|_| Error::InvalidInput("encrypt"))?;
    Ok([aad, ct].concat())
}

/// Opens a body made by [`seal_to`] with the recipient's secret. Returns the
/// authenticated sender public key and the plaintext. A body for someone
/// else yields [`Error::NotForYou`]; a tampered one, [`Error::Corrupted`].
pub fn open_from(my_secret: &[u8], body: &[u8]) -> Result<([u8; KEY_LEN], Vec<u8>)> {
    let me = to_secret(my_secret)?;
    if body.len() < RECIPIENT_OVERHEAD {
        return Err(Error::Corrupted);
    }
    let (eph, rest) = body.split_at(KEY_LEN);
    let (enc_s, ct) = rest.split_at(KEY_LEN + TAG_LEN);
    let eph: [u8; KEY_LEN] = eph.try_into().expect("split at KEY_LEN");
    let my_pub = PublicKey::from(&me).to_bytes();
    let dh1 = dh(&me, &PublicKey::from(eph)).map_err(|_| Error::Corrupted)?;
    let keys = first_key(&eph, &my_pub, dh1);
    let sender: [u8; KEY_LEN] = cipher(&keys.k1)
        .decrypt(Nonce::from_slice(&NONCE), Payload { msg: enc_s, aad: &eph })
        .map_err(|_| Error::NotForYou)?
        .try_into()
        .map_err(|_| Error::Corrupted)?;
    let k2 = second_key(&keys, &dh(&me, &PublicKey::from(sender)).map_err(|_| Error::Corrupted)?);
    let aad = &body[..KEY_LEN * 2 + TAG_LEN];
    let plain =
        cipher(&k2).decrypt(Nonce::from_slice(&NONCE), Payload { msg: ct, aad }).map_err(|_| Error::Corrupted)?;
    Ok((sender, plain))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn identities_are_fresh_and_public_keys_stable() {
        let a = new_secret();
        assert_ne!(a, new_secret());
        assert_eq!(public_key(&a).unwrap(), public_key(&a).unwrap());
        assert!(public_key(&[0u8; 5]).is_err());
    }

    #[test]
    fn recipient_opens_and_learns_sender() {
        let (ana, bea) = (new_secret(), new_secret());
        let body = seal_to(&public_key(&bea).unwrap(), &ana, b"hola bea").unwrap();
        assert_eq!(body.len(), RECIPIENT_OVERHEAD + 8);
        let (from, plain) = open_from(&bea, &body).unwrap();
        assert_eq!(from, public_key(&ana).unwrap());
        assert_eq!(plain, b"hola bea");
    }

    #[test]
    fn someone_else_cannot_open() {
        let body = seal_to(&public_key(&new_secret()).unwrap(), &new_secret(), b"x").unwrap();
        assert_eq!(open_from(&new_secret(), &body), Err(Error::NotForYou));
    }

    #[test]
    fn tampering_is_detected() {
        let (ana, bea) = (new_secret(), new_secret());
        let body = seal_to(&public_key(&bea).unwrap(), &ana, b"hola").unwrap();
        let mut last = body.clone();
        let n = last.len() - 1;
        last[n] ^= 1;
        assert_eq!(open_from(&bea, &last), Err(Error::Corrupted));
        let mut sender = body.clone();
        sender[40] ^= 1;
        assert_eq!(open_from(&bea, &sender), Err(Error::NotForYou));
        assert_eq!(open_from(&bea, &body[..20]), Err(Error::Corrupted));
    }

    #[test]
    fn low_order_keys_are_refused() {
        let zero = [0u8; 32];
        assert!(seal_to(&zero, &new_secret(), b"x").is_err());
        let mut body = seal_to(&public_key(&new_secret()).unwrap(), &new_secret(), b"x").unwrap();
        body[..32].fill(0);
        assert_eq!(open_from(&new_secret(), &body), Err(Error::Corrupted));
        assert!(seal_to(&[1u8; 3], &new_secret(), b"x").is_err());
        assert!(seal_to(&public_key(&new_secret()).unwrap(), &[1u8; 3], b"x").is_err());
    }
}
