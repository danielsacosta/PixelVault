//! The "Tiempo" lock: a time-lock puzzle (Rivest–Shamir–Wagner, 1996).
//!
//! Opening needs `t` modular squarings in a row: `b = 2^(2^t) mod N`. Each
//! one needs the previous one, so more cores do not help and there is no
//! shortcut without the factors of `N`. Whoever seals knows them and computes
//! `b` at once through `2^t mod φ(N)`. No server and no clock are involved:
//! the time is the work of the phone that opens it.
//!
//! ```text
//! body = t(8) ‖ len(N)(2) ‖ N ‖ AES-GCM(k, payload)
//! k = HKDF-SHA256(salt = N, ikm = b (len(N) bytes), "PixelVault time v1")
//! ```
//! Each puzzle has a fresh `N`, so `k` is used once and the nonce is zero.
//! Opening is resumable: [`step`] advances the squaring by any number of
//! steps, so the app can stop, keep `x` and go on later.

use std::time::{Duration, Instant};

use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use hkdf::Hkdf;
use num_bigint_dig::{BigUint, RandPrime};
use num_traits::One;
use sha2::Sha256;
use zeroize::Zeroizing;

use crate::error::{Error, Result};

/// Size of the modulus. 2048 bits: factoring it is out of reach.
pub const MODULUS_BITS: usize = 2048;
const MODULUS_BYTES: usize = MODULUS_BITS / 8;
const INFO: &[u8] = b"PixelVault time v1";
/// Bytes the lock adds around the payload: squarings, modulus length, modulus, tag.
pub const OVERHEAD: usize = 8 + 2 + MODULUS_BYTES + 16;
/// The value every puzzle starts squaring from.
pub const START: u8 = 2;

/// What the opener needs to start working, read without opening.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Puzzle {
    pub modulus: Vec<u8>,
    pub squarings: u64,
}

fn key(modulus: &[u8], b: &BigUint) -> Zeroizing<[u8; 32]> {
    let mut ikm = Zeroizing::new(vec![0u8; modulus.len()]);
    let bytes = b.to_bytes_be();
    ikm[modulus.len() - bytes.len()..].copy_from_slice(&bytes);
    let mut k = Zeroizing::new([0u8; 32]);
    Hkdf::<Sha256>::new(Some(modulus), &ikm).expand(INFO, k.as_mut()).expect("32 bytes is a valid HKDF length");
    k
}

/// Locks `payload` behind `squarings` sequential squarings.
pub fn seal(payload: &[u8], squarings: u64) -> Result<Vec<u8>> {
    if squarings == 0 {
        return Err(Error::InvalidInput("a time lock needs work"));
    }
    let mut rng = rand::thread_rng();
    let (p, q): (BigUint, BigUint) = loop {
        let p = rng.gen_prime(MODULUS_BITS / 2);
        let q = rng.gen_prime(MODULUS_BITS / 2);
        if p != q && (&p * &q).bits() == MODULUS_BITS {
            break (p, q);
        }
    };
    let n = &p * &q;
    let phi = (&p - 1u32) * (&q - 1u32);
    let e = BigUint::from(2u32).modpow(&BigUint::from(squarings), &phi);
    let b = BigUint::from(START).modpow(&e, &n);
    let modulus = n.to_bytes_be();
    let k = key(&modulus, &b);
    let sealed = Aes256Gcm::new_from_slice(k.as_ref())
        .expect("32-byte key")
        .encrypt(Nonce::from_slice(&[0u8; 12]), payload)
        .map_err(|_| Error::InvalidInput("encrypt"))?;
    let mut out = Vec::with_capacity(OVERHEAD + payload.len());
    out.extend_from_slice(&squarings.to_be_bytes());
    out.extend_from_slice(&(modulus.len() as u16).to_be_bytes());
    out.extend_from_slice(&modulus);
    out.extend_from_slice(&sealed);
    Ok(out)
}

fn split(body: &[u8]) -> Result<(Puzzle, &[u8])> {
    if body.len() < 10 {
        return Err(Error::Corrupted);
    }
    let squarings = u64::from_be_bytes(body[..8].try_into().map_err(|_| Error::Corrupted)?);
    let len = u16::from_be_bytes([body[8], body[9]]) as usize;
    if squarings == 0 || len == 0 || len > MODULUS_BYTES || body.len() < 10 + len + 16 {
        return Err(Error::Corrupted);
    }
    Ok((Puzzle { modulus: body[10..10 + len].to_vec(), squarings }, &body[10 + len..]))
}

/// The puzzle in a sealed body: what the opener must compute.
pub fn puzzle(body: &[u8]) -> Result<Puzzle> {
    split(body).map(|(p, _)| p)
}

/// Squares `x` modulo `modulus`, `steps` times. Start from `[START]`; after
/// `squarings` steps in total the result opens the lock.
pub fn step(modulus: &[u8], x: &[u8], steps: u64) -> Result<Vec<u8>> {
    let n = BigUint::from_bytes_be(modulus);
    if n.bits() < 2 {
        return Err(Error::InvalidInput("modulus"));
    }
    let mut v = BigUint::from_bytes_be(x) % &n;
    for _ in 0..steps {
        v = &v * &v % &n;
    }
    Ok(v.to_bytes_be())
}

/// Opens a sealed body with the finished squaring `solution`. A wrong or
/// unfinished solution gives [`Error::WrongKey`].
pub fn open(body: &[u8], solution: &[u8]) -> Result<Vec<u8>> {
    let (puzzle, sealed) = split(body)?;
    let k = key(&puzzle.modulus, &(BigUint::from_bytes_be(solution) % BigUint::from_bytes_be(&puzzle.modulus)));
    Aes256Gcm::new_from_slice(k.as_ref())
        .expect("32-byte key")
        .decrypt(Nonce::from_slice(&[0u8; 12]), sealed)
        .map_err(|_| Error::WrongKey)
}

/// Squarings per second this device does, measured for about `budget`. The
/// app uses it to turn "10 minutes" into a number of squarings, and to say
/// how long is left. It is the only clock in the engine.
pub fn rate(budget: Duration) -> f64 {
    let mut n = BigUint::one() << (MODULUS_BITS - 1);
    n += 0x2F_u32;
    let mut v = BigUint::from(START);
    let started = Instant::now();
    let mut done: u64 = 0;
    while started.elapsed() < budget || done < 64 {
        for _ in 0..64 {
            v = &v * &v % &n;
        }
        done += 64;
    }
    done as f64 / started.elapsed().as_secs_f64()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn opening_needs_exactly_the_work() {
        let body = seal(b"abre en 300 cuadrados", 300).unwrap();
        assert_eq!(body.len(), OVERHEAD + 21);
        let p = puzzle(&body).unwrap();
        assert_eq!((p.squarings, p.modulus.len()), (300, MODULUS_BYTES));
        let half = step(&p.modulus, &[START], 150).unwrap();
        assert_eq!(open(&body, &half), Err(Error::WrongKey), "half the work opens nothing");
        let done = step(&p.modulus, &half, 150).unwrap();
        assert_eq!(open(&body, &done).unwrap(), b"abre en 300 cuadrados");
        assert_eq!(step(&p.modulus, &[START], 300).unwrap(), done, "resuming equals one run");
    }

    #[test]
    fn each_puzzle_is_new() {
        let a = puzzle(&seal(b"x", 5).unwrap()).unwrap();
        let b = puzzle(&seal(b"x", 5).unwrap()).unwrap();
        assert_ne!(a.modulus, b.modulus);
    }

    #[test]
    fn bad_input() {
        assert!(seal(b"x", 0).is_err());
        assert_eq!(puzzle(&[0u8; 5]), Err(Error::Corrupted));
        let mut zero = vec![0u8; 300];
        zero[9] = 4;
        assert_eq!(puzzle(&zero), Err(Error::Corrupted), "zero squarings");
        let mut long = seal(b"x", 3).unwrap();
        long[8] = 0xFF;
        assert_eq!(puzzle(&long), Err(Error::Corrupted));
        assert!(step(&[1], &[2], 3).is_err());
        let body = seal(b"x", 3).unwrap();
        assert_eq!(open(&body, &[7]), Err(Error::WrongKey));
    }

    #[test]
    fn rate_is_positive() {
        assert!(rate(Duration::from_millis(5)) > 100.0);
    }
}
