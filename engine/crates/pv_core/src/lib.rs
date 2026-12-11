//! # pv_core
//!
//! Pure, platform-independent engine of PixelVault. It hides an encrypted,
//! error-corrected message inside media and gets it back, entirely on device.
//!
//! Pipeline (see `spec/03-engine.md`):
//!
//! ```text
//! message ─▶ lock (crypto) ─▶ container ─▶ ecc (Reed-Solomon) ─▶ frame ─▶ carrier (image/audio/video)
//! ```
//!
//! Every module is a small, single-purpose unit with its own tests. Nothing in
//! this crate performs I/O, networking or platform calls.

pub mod api;
pub mod bits;
pub mod connect;
pub mod container;
pub mod conv;
pub mod crypto;
pub mod ecc;
pub mod error;
pub mod frame;
pub mod identity;
pub mod lock;
pub mod media;
pub mod payload;
pub mod plan;
pub mod shamir;
pub mod survival;
pub mod timelock;
pub mod vault;

pub use api::{
    capacity_image, decode_image, encode_png, message_capacity, prepare_cover, reveal_image, seal_image, survival,
    RevealOutput, RevealReport, Sender, SenderInfo, Unlock,
};
pub use error::{Error, Result};
pub use lock::{LockKind, LockSpec};
pub use media::RgbaImage;
