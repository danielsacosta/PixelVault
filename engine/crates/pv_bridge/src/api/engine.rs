//! Dart-facing engine API. Mirrors `pv_core::api` with FFI-friendly types.

use pv_core::{LockKind, LockSpec, RgbaImage};

/// Lock chosen by the user when sealing.
pub enum SealLock {
    Open,
    Password { password: String, hint: String },
}

/// Lock found in a hidden message.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FoundLock {
    Open,
    Password,
    Recipient,
    TimeLock,
    Shares,
}

/// Errors the app can show and react to.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum EngineError {
    CapacityExceeded { needed: u32, available: u32 },
    NotFound,
    Corrupted,
    WrongKey,
    UnsupportedVersion { version: u8 },
    Unsupported { feature: String },
    InvalidInput { reason: String },
}

/// Result of a reveal, with the data that drives the reveal animation.
pub struct RevealResult {
    pub message: String,
    pub hint: String,
    pub lock: FoundLock,
    pub blocks_read: u32,
    pub bits_read: u32,
    pub bytes_corrected: u32,
}

/// Lock and hint, read without opening.
pub struct InspectResult {
    pub lock: FoundLock,
    pub hint: String,
}

impl From<LockKind> for FoundLock {
    fn from(k: LockKind) -> Self {
        match k {
            LockKind::Open => Self::Open,
            LockKind::Password => Self::Password,
            LockKind::Recipient => Self::Recipient,
            LockKind::TimeLock => Self::TimeLock,
            LockKind::Shares => Self::Shares,
        }
    }
}

impl From<pv_core::Error> for EngineError {
    fn from(e: pv_core::Error) -> Self {
        use pv_core::Error as E;
        match e {
            E::CapacityExceeded { needed, available } => {
                Self::CapacityExceeded { needed: needed as u32, available: available as u32 }
            }
            E::NotFound => Self::NotFound,
            E::Corrupted => Self::Corrupted,
            E::WrongKey => Self::WrongKey,
            E::UnsupportedVersion(v) => Self::UnsupportedVersion { version: v },
            E::Unsupported(f) => Self::Unsupported { feature: f.to_string() },
            E::InvalidInput(r) => Self::InvalidInput { reason: r.to_string() },
        }
    }
}

fn image(width: u32, height: u32, rgba: Vec<u8>) -> Result<RgbaImage, EngineError> {
    RgbaImage::new(width, height, rgba).map_err(EngineError::from)
}

/// Maximum message bytes (open lock) for an image of this size.
#[flutter_rust_bridge::frb(sync)]
pub fn capacity_image(width: u32, height: u32) -> u32 {
    pv_core::capacity_image(width, height) as u32
}

/// Hides `message` in the image and returns the new RGBA pixels.
pub fn seal_image(
    width: u32,
    height: u32,
    rgba: Vec<u8>,
    message: String,
    lock: SealLock,
) -> Result<Vec<u8>, EngineError> {
    let spec = match lock {
        SealLock::Open => LockSpec::Open,
        SealLock::Password { password, hint } => LockSpec::Password { password, hint },
    };
    Ok(pv_core::seal_image(&image(width, height, rgba)?, &message, &spec)?.pixels)
}

/// Reads lock kind and hint without opening the message.
pub fn inspect_image(width: u32, height: u32, rgba: Vec<u8>) -> Result<InspectResult, EngineError> {
    let i = pv_core::api::inspect_image(&image(width, height, rgba)?)?;
    Ok(InspectResult { lock: i.lock.into(), hint: i.hint })
}

/// Finds and opens the hidden message.
pub fn reveal_image(
    width: u32,
    height: u32,
    rgba: Vec<u8>,
    password: Option<String>,
) -> Result<RevealResult, EngineError> {
    let out = pv_core::reveal_image(&image(width, height, rgba)?, password.as_deref())?;
    Ok(RevealResult {
        message: out.message,
        hint: out.hint,
        lock: out.report.lock.into(),
        blocks_read: out.report.blocks_read as u32,
        bits_read: out.report.bits_read as u32,
        bytes_corrected: out.report.bytes_corrected as u32,
    })
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cover(w: u32, h: u32) -> Vec<u8> {
        (0..w * h).flat_map(|i| [(i % 200) as u8 + 20, (i / w % 180) as u8 + 30, 120, 255]).collect()
    }

    #[test]
    fn seal_inspect_reveal() {
        let (w, h) = (640, 480);
        let sealed = seal_image(
            w,
            h,
            cover(w, h),
            "hola".into(),
            SealLock::Password { password: "k".into(), hint: "pista".into() },
        )
        .unwrap();
        let info = inspect_image(w, h, sealed.clone()).unwrap();
        assert_eq!(info.lock, FoundLock::Password);
        assert_eq!(info.hint, "pista");
        assert!(matches!(reveal_image(w, h, sealed.clone(), None), Err(EngineError::WrongKey)));
        let out = reveal_image(w, h, sealed, Some("k".into())).unwrap();
        assert_eq!(out.message, "hola");
        assert!(out.bits_read > 0);
    }

    #[test]
    fn errors_translate() {
        assert!(matches!(reveal_image(16, 16, cover(16, 16), None), Err(EngineError::NotFound)));
        assert!(matches!(reveal_image(2, 2, vec![0; 3], None), Err(EngineError::InvalidInput { .. })));
        assert!(matches!(
            seal_image(64, 64, cover(64, 64), "x".repeat(50), SealLock::Open),
            Err(EngineError::CapacityExceeded { .. })
        ));
        assert_eq!(capacity_image(640, 480), pv_core::capacity_image(640, 480) as u32);
        assert_eq!(
            EngineError::from(pv_core::Error::Unsupported("a")),
            EngineError::Unsupported { feature: "a".into() }
        );
        assert_eq!(
            EngineError::from(pv_core::Error::UnsupportedVersion(3)),
            EngineError::UnsupportedVersion { version: 3 }
        );
        assert_eq!(EngineError::from(pv_core::Error::Corrupted), EngineError::Corrupted);
        for k in [LockKind::Open, LockKind::Recipient, LockKind::TimeLock, LockKind::Shares] {
            let _ = FoundLock::from(k);
        }
    }
}
