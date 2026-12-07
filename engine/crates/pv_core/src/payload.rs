//! What goes inside the (possibly encrypted) body since container v2:
//!
//! ```text
//! flags(1)            bit 0: a sender card follows
//! [public(32) ‖ name_len(1) ‖ name]   sender card, optional
//! message (UTF-8, the rest)
//! ```
//!
//! The card says who sent the secret. With the "Solo para" lock the engine
//! checks that the card's key is the one that actually sealed it; with other
//! locks the card is only a claim (it lets someone invite you from afar).

use crate::connect::{check_name, MAX_NAME};
use crate::error::{Error, Result};
use crate::identity::KEY_LEN;

const HAS_CARD: u8 = 1;

/// Who sent a secret, as written in it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Card {
    pub public: [u8; KEY_LEN],
    pub name: String,
}

/// Bytes the payload adds around a message.
pub fn overhead(card_name_len: Option<usize>) -> usize {
    1 + card_name_len.map_or(0, |n| KEY_LEN + 1 + n)
}

/// Serializes an optional card and the message.
pub fn encode(card: Option<&Card>, message: &str) -> Result<Vec<u8>> {
    let mut out = Vec::with_capacity(overhead(card.map(|c| c.name.len())) + message.len());
    match card {
        Some(c) => {
            check_name(&c.name)?;
            out.push(HAS_CARD);
            out.extend_from_slice(&c.public);
            out.push(c.name.len() as u8);
            out.extend_from_slice(c.name.as_bytes());
        }
        None => out.push(0),
    }
    out.extend_from_slice(message.as_bytes());
    Ok(out)
}

/// Parses a payload. Anything malformed is [`Error::Corrupted`].
pub fn decode(data: &[u8]) -> Result<(Option<Card>, String)> {
    let (&flags, rest) = data.split_first().ok_or(Error::Corrupted)?;
    if flags & !HAS_CARD != 0 {
        return Err(Error::Corrupted);
    }
    let (card, msg) = if flags & HAS_CARD == 0 {
        (None, rest)
    } else {
        if rest.len() < KEY_LEN + 1 {
            return Err(Error::Corrupted);
        }
        let n = rest[KEY_LEN] as usize;
        let name_end = KEY_LEN + 1 + n;
        if n > MAX_NAME || rest.len() < name_end {
            return Err(Error::Corrupted);
        }
        let name = String::from_utf8(rest[KEY_LEN + 1..name_end].to_vec()).map_err(|_| Error::Corrupted)?;
        let public = rest[..KEY_LEN].try_into().expect("checked length");
        (Some(Card { public, name }), &rest[name_end..])
    };
    Ok((card, String::from_utf8(msg.to_vec()).map_err(|_| Error::Corrupted)?))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ana() -> Card {
        Card { public: [7u8; 32], name: "Ana".into() }
    }

    #[test]
    fn roundtrip_with_and_without_card() {
        let with = encode(Some(&ana()), "hola ñandú").unwrap();
        assert_eq!(with.len(), overhead(Some(3)) + "hola ñandú".len());
        assert_eq!(decode(&with).unwrap(), (Some(ana()), "hola ñandú".into()));
        let without = encode(None, "hola").unwrap();
        assert_eq!(without.len(), overhead(None) + 4);
        assert_eq!(decode(&without).unwrap(), (None, "hola".into()));
    }

    #[test]
    fn bad_names_are_refused() {
        assert!(encode(Some(&Card { public: [0; 32], name: String::new() }), "x").is_err());
    }

    #[test]
    fn malformed_is_corrupted() {
        let good = encode(Some(&ana()), "hola").unwrap();
        let mut long_name = good.clone();
        long_name[33] = 200;
        let mut bad_flags = good.clone();
        bad_flags[0] = 4;
        let mut bad_utf8 = encode(None, "hola").unwrap();
        bad_utf8[1] = 0xff;
        let mut bad_name = good.clone();
        bad_name[34] = 0xff;
        for bad in [vec![], good[..20].to_vec(), good[..35].to_vec(), long_name, bad_flags, bad_utf8, bad_name] {
            assert_eq!(decode(&bad), Err(Error::Corrupted), "{bad:?}");
        }
    }
}
