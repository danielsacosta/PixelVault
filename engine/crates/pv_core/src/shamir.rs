//! Shamir Secret Sharing over GF(256) — the math behind the "Partes" lock.
//! Any `k` of `n` shares rebuild the secret; fewer reveal nothing.

use rand::RngCore;

use crate::error::{Error, Result};

/// One share: its x coordinate (1..=255) and the polynomial values.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Share {
    pub x: u8,
    pub y: Vec<u8>,
}

fn mul(mut a: u8, mut b: u8) -> u8 {
    let mut p = 0u8;
    while b != 0 {
        if b & 1 != 0 {
            p ^= a;
        }
        let carry = a & 0x80;
        a <<= 1;
        if carry != 0 {
            a ^= 0x1b;
        }
        b >>= 1;
    }
    p
}

fn inv(a: u8) -> u8 {
    // a^254 = a^-1 in GF(256)
    let mut r = 1u8;
    let mut base = a;
    let mut e = 254u8;
    while e > 0 {
        if e & 1 == 1 {
            r = mul(r, base);
        }
        base = mul(base, base);
        e >>= 1;
    }
    r
}

/// Splits `secret` into `n` shares, `k` of which are required.
pub fn split(secret: &[u8], k: u8, n: u8) -> Result<Vec<Share>> {
    if k < 2 || n < k || secret.is_empty() {
        return Err(Error::InvalidInput("need 2 <= k <= n and a non-empty secret"));
    }
    let mut rng = rand::thread_rng();
    let mut shares: Vec<Share> = (1..=n).map(|x| Share { x, y: Vec::with_capacity(secret.len()) }).collect();
    let mut coef = vec![0u8; k as usize];
    for &byte in secret {
        coef[0] = byte;
        rng.fill_bytes(&mut coef[1..]);
        for s in &mut shares {
            // Horner evaluation at x
            let v = coef.iter().rev().fold(0u8, |acc, &c| mul(acc, s.x) ^ c);
            s.y.push(v);
        }
    }
    Ok(shares)
}

/// Rebuilds the secret from at least `k` distinct shares (Lagrange at x = 0).
pub fn combine(shares: &[Share]) -> Result<Vec<u8>> {
    if shares.len() < 2 {
        return Err(Error::InvalidInput("need at least two shares"));
    }
    let len = shares[0].y.len();
    let mut xs: Vec<u8> = shares.iter().map(|s| s.x).collect();
    xs.sort_unstable();
    xs.dedup();
    if xs.len() != shares.len() || shares.iter().any(|s| s.y.len() != len || s.x == 0) {
        return Err(Error::InvalidInput("shares are inconsistent"));
    }
    let mut out = vec![0u8; len];
    for (i, si) in shares.iter().enumerate() {
        let mut l = 1u8;
        for (j, sj) in shares.iter().enumerate() {
            if i != j {
                l = mul(l, mul(sj.x, inv(si.x ^ sj.x)));
            }
        }
        for (o, &y) in out.iter_mut().zip(&si.y) {
            *o ^= mul(y, l);
        }
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn field_inverse() {
        for a in 1..=255u8 {
            assert_eq!(mul(a, inv(a)), 1);
        }
    }

    #[test]
    fn any_k_of_n() {
        let secret = b"clave del parche".to_vec();
        let shares = split(&secret, 3, 5).unwrap();
        assert_eq!(combine(&shares[0..3]).unwrap(), secret);
        assert_eq!(combine(&[shares[4].clone(), shares[1].clone(), shares[2].clone()]).unwrap(), secret);
        assert_eq!(combine(&shares).unwrap(), secret);
    }

    #[test]
    fn fewer_than_k_does_not_reveal() {
        let secret = vec![7u8; 32];
        let shares = split(&secret, 3, 5).unwrap();
        assert_ne!(combine(&shares[0..2]).unwrap(), secret);
    }

    #[test]
    fn rejects_bad_input() {
        assert!(split(b"x", 1, 3).is_err());
        assert!(split(b"x", 4, 3).is_err());
        assert!(split(b"", 2, 3).is_err());
        let s = split(b"abc", 2, 3).unwrap();
        assert!(combine(&s[0..1]).is_err());
        assert!(combine(&[s[0].clone(), s[0].clone()]).is_err());
    }
}
