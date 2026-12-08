//! Error type shared by every engine module.

use thiserror::Error as ThisError;

/// Result alias used across the engine.
pub type Result<T> = std::result::Result<T, Error>;

/// Everything that can go wrong while sealing or revealing.
#[derive(Debug, Clone, ThisError, PartialEq, Eq)]
pub enum Error {
    /// The carrier is too small for the message.
    #[error("message needs {needed} bytes but the carrier holds {available}")]
    CapacityExceeded { needed: usize, available: usize },
    /// No PixelVault frame was found in the carrier.
    #[error("no hidden message found")]
    NotFound,
    /// Data was found but is damaged beyond what error correction can repair.
    #[error("hidden message is damaged beyond repair")]
    Corrupted,
    /// The lock needs a key and none (or a wrong one) was given.
    #[error("wrong or missing key")]
    WrongKey,
    /// A "Solo para" secret sealed for another phone.
    #[error("sealed for someone else")]
    NotForYou,
    /// The container was written by a newer, unknown format version.
    #[error("unsupported format version {0}")]
    UnsupportedVersion(u8),
    /// The feature exists in the spec but is not implemented yet.
    #[error("not supported yet: {0}")]
    Unsupported(&'static str),
    /// The file is not an image the engine can read (or it is damaged).
    #[error("unreadable media file")]
    UnreadableMedia,
    /// The clip is longer than the app opens (audio and video).
    #[error("media longer than {max_seconds} seconds")]
    TooLong { max_seconds: u32 },
    /// Input is malformed (bad dimensions, empty message, invalid shares...).
    #[error("invalid input: {0}")]
    InvalidInput(&'static str),
}
