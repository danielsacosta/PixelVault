//! # pv_core
//!
//! Pure, platform-independent engine of PixelVault. It hides an encrypted,
//! error-corrected message inside media and gets it back, entirely on device.
//!
//! Pipeline (see `spec/02-engine.md`):
//!
//! ```text
//! message ─▶ lock (crypto) ─▶ container ─▶ ecc (Reed-Solomon) ─▶ frame ─▶ carrier (image/audio/video)
//! ```
//!
//! Every module is a small, single-purpose unit with its own tests. Nothing in
//! this crate performs I/O, networking or platform calls.

pub mod api;
pub mod bits;
pub mod container;
pub mod crypto;
pub mod ecc;
pub mod error;
pub mod frame;
pub mod lock;
pub mod media;
pub mod shamir;

pub use api::{capacity_image, reveal_image, seal_image, RevealOutput, RevealReport};
pub use error::{Error, Result};
pub use lock::{LockKind, LockSpec};
pub use media::RgbaImage;
