//! Locks: how a hidden message is protected.

/// Kind of lock, stored in the container header.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum LockKind {
    /// "Libre": anyone with PixelVault opens it. No encryption.
    Open = 0,
    /// "Clave": AES-256-GCM with a key derived from a password (Argon2id).
    Password = 1,
    /// "Solo para": X25519 to one connection; proves the sender (see `identity`).
    Recipient = 2,
    /// "Tiempo": a time-lock puzzle; opening takes sequential work (see `timelock`).
    TimeLock = 3,
    /// "Partes": the key is split with Shamir Secret Sharing. Planned at API level.
    Shares = 4,
}

impl LockKind {
    /// Parses the header byte.
    pub fn from_u8(v: u8) -> Option<Self> {
        Some(match v {
            0 => Self::Open,
            1 => Self::Password,
            2 => Self::Recipient,
            3 => Self::TimeLock,
            4 => Self::Shares,
            _ => return None,
        })
    }
}

/// What the caller asks for when sealing.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LockSpec {
    Open,
    Password {
        password: String,
        hint: String,
    },
    /// Only the phone with this X25519 public key opens it.
    Recipient {
        public: [u8; 32],
    },
    /// Opens after this many sequential squarings on the phone that opens it.
    TimeLock {
        squarings: u64,
    },
}

impl LockSpec {
    pub fn kind(&self) -> LockKind {
        match self {
            Self::Open => LockKind::Open,
            Self::Password { .. } => LockKind::Password,
            Self::Recipient { .. } => LockKind::Recipient,
            Self::TimeLock { .. } => LockKind::TimeLock,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn kind_roundtrip() {
        for k in [LockKind::Open, LockKind::Password, LockKind::Recipient, LockKind::TimeLock, LockKind::Shares] {
            assert_eq!(LockKind::from_u8(k as u8), Some(k));
        }
        assert_eq!(LockKind::from_u8(9), None);
    }

    #[test]
    fn spec_kind() {
        assert_eq!(LockSpec::Open.kind(), LockKind::Open);
        let p = LockSpec::Password { password: "x".into(), hint: String::new() };
        assert_eq!(p.kind(), LockKind::Password);
        assert_eq!(LockSpec::Recipient { public: [0; 32] }.kind(), LockKind::Recipient);
        assert_eq!(LockSpec::TimeLock { squarings: 9 }.kind(), LockKind::TimeLock);
    }
}
