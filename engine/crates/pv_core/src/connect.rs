//! Connecting two phones without a server.
//!
//! - **Connection code:** what the QR carries. `pixelvault:c1:` followed by
//!   base64url(`public(32) ‖ name ‖ crc32(4)`). The checksum catches typos and
//!   bad scans before anything is saved.
//! - **Safety code:** 12 digits both phones compute from the two public keys.
//!   If they match, nobody swapped a key in between.
//! - **QR matrix:** the modules of a QR code for a text, drawn by the app in
//!   pixel style.

use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use qrcode::{EcLevel, QrCode};
use sha2::{Digest, Sha256};

use crate::error::{Error, Result};
use crate::identity::KEY_LEN;

const PREFIX: &str = "pixelvault:c1:";
/// Longest name, in UTF-8 bytes, a code or sender card carries.
pub const MAX_NAME: usize = 40;

/// Checks a display name: trimmed, 1–[`MAX_NAME`] bytes, no control characters.
pub fn check_name(name: &str) -> Result<()> {
    if name.trim() != name || name.is_empty() || name.len() > MAX_NAME || name.chars().any(char::is_control) {
        return Err(Error::InvalidInput("name"));
    }
    Ok(())
}

/// The text a QR code carries for `public` and `name`.
pub fn connection_code(public: &[u8], name: &str) -> Result<String> {
    if public.len() != KEY_LEN {
        return Err(Error::InvalidInput("public key must be 32 bytes"));
    }
    check_name(name)?;
    let mut data = [public, name.as_bytes()].concat();
    data.extend_from_slice(&crc32fast::hash(&data).to_be_bytes());
    Ok(format!("{PREFIX}{}", URL_SAFE_NO_PAD.encode(data)))
}

/// Reads a connection code back. Anything else is [`Error::InvalidInput`].
pub fn parse_connection_code(code: &str) -> Result<([u8; KEY_LEN], String)> {
    let bad = Error::InvalidInput("connection code");
    let data = code.trim().strip_prefix(PREFIX).and_then(|b| URL_SAFE_NO_PAD.decode(b).ok()).ok_or(bad.clone())?;
    if data.len() < KEY_LEN + 1 + 4 {
        return Err(bad);
    }
    let (body, crc) = data.split_at(data.len() - 4);
    if crc32fast::hash(body).to_be_bytes() != crc {
        return Err(bad);
    }
    let name = String::from_utf8(body[KEY_LEN..].to_vec()).map_err(|_| bad.clone())?;
    check_name(&name).map_err(|_| bad)?;
    Ok((body[..KEY_LEN].try_into().expect("checked length"), name))
}

/// 12 digits in three groups, the same on both phones whatever the order.
pub fn safety_code(a: &[u8], b: &[u8]) -> Result<String> {
    if a.len() != KEY_LEN || b.len() != KEY_LEN {
        return Err(Error::InvalidInput("public key must be 32 bytes"));
    }
    let (lo, hi) = if a <= b { (a, b) } else { (b, a) };
    let hash = Sha256::new().chain_update(b"PixelVault safety v1").chain_update(lo).chain_update(hi).finalize();
    let n = u64::from_be_bytes(hash[..8].try_into().expect("8 bytes")) % 1_000_000_000_000;
    let d = format!("{n:012}");
    Ok(format!("{} {} {}", &d[..4], &d[4..8], &d[8..]))
}

/// Side length and row-major dark modules of a QR code (level M) for `text`.
pub fn qr_matrix(text: &str) -> Result<(u32, Vec<bool>)> {
    let code = QrCode::with_error_correction_level(text, EcLevel::M).map_err(|_| Error::InvalidInput("qr"))?;
    let width = code.width() as u32;
    let modules = code.to_colors().into_iter().map(|c| c == qrcode::Color::Dark).collect();
    Ok((width, modules))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::identity::{new_secret, public_key};

    #[test]
    fn code_roundtrip() {
        let public = public_key(&new_secret()).unwrap();
        let code = connection_code(&public, "Ana Pérez").unwrap();
        assert!(code.starts_with("pixelvault:c1:"));
        assert_eq!(parse_connection_code(&format!("  {code}\n")).unwrap(), (public, "Ana Pérez".to_string()));
    }

    #[test]
    fn bad_codes_are_rejected() {
        let public = public_key(&new_secret()).unwrap();
        let code = connection_code(&public, "Ana").unwrap();
        let mut typo = code.clone().into_bytes();
        let i = typo.len() - 3;
        typo[i] = if typo[i] == b'A' { b'B' } else { b'A' };
        for bad in
            [String::from_utf8(typo).unwrap(), "hola".into(), "pixelvault:c1:@@".into(), "pixelvault:c1:AAAA".into()]
        {
            assert!(parse_connection_code(&bad).is_err(), "{bad}");
        }
        assert!(connection_code(&[0u8; 3], "Ana").is_err());
    }

    #[test]
    fn names_are_checked() {
        let public = [9u8; 32];
        for bad in ["", " Ana", "Ana ", "a\nb", &"x".repeat(41)] {
            assert!(connection_code(&public, bad).is_err(), "{bad:?}");
        }
        assert!(check_name(&"x".repeat(40)).is_ok());
        // A code whose name is not valid UTF-8 or is too long is refused too.
        let mut data = [public.as_slice(), &[0xff, 0xfe]].concat();
        data.extend_from_slice(&crc32fast::hash(&data).to_be_bytes());
        assert!(parse_connection_code(&format!("{PREFIX}{}", URL_SAFE_NO_PAD.encode(&data))).is_err());
        let mut data = [public.as_slice(), &[b' '; 3]].concat();
        data.extend_from_slice(&crc32fast::hash(&data).to_be_bytes());
        assert!(parse_connection_code(&format!("{PREFIX}{}", URL_SAFE_NO_PAD.encode(&data))).is_err());
    }

    #[test]
    fn safety_code_is_symmetric_and_distinct() {
        let (a, b, c) = ([1u8; 32], [2u8; 32], [3u8; 32]);
        let ab = safety_code(&a, &b).unwrap();
        assert_eq!(ab, safety_code(&b, &a).unwrap());
        assert_ne!(ab, safety_code(&a, &c).unwrap());
        assert_eq!(ab.len(), 14);
        assert!(ab.chars().all(|ch| ch.is_ascii_digit() || ch == ' '));
        assert!(safety_code(&a, &[0u8; 2]).is_err());
    }

    #[test]
    fn qr_has_square_modules() {
        let (w, m) = qr_matrix("pixelvault:c1:hola").unwrap();
        assert!(w >= 21);
        assert_eq!(m.len(), (w * w) as usize);
        assert!(m[0], "finder pattern corner is dark");
        assert!(qr_matrix(&"x".repeat(5000)).is_err());
    }
}
