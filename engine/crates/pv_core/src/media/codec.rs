//! Image files ↔ pixels. Pure: bytes in, bytes out, no file system.
//!
//! Covers are normalised before sealing ([`fit`]): at most [`COVER_MAX_SIDE`]
//! pixels on the long side, so the usual chat apps do not shrink the photo
//! (shrinking breaks the 8×8 grid the message lives in), and cropped to whole
//! 8×8 blocks so JPEG blocks line up with ours.

use std::io::Cursor;

use image::codecs::jpeg::JpegEncoder;
use image::codecs::png::PngEncoder;
use image::imageops::FilterType;
use image::{DynamicImage, ExtendedColorType, ImageDecoder, ImageEncoder, ImageReader, Limits};

use super::RgbaImage;
use crate::error::{Error, Result};

/// Long side of a prepared cover. WhatsApp keeps photos up to 1600 px and
/// Telegram up to 1280 px, so 1280 survives both without being resized.
pub const COVER_MAX_SIDE: u32 = 1280;
/// Refuse absurd dimensions before allocating (decompression bombs).
const MAX_DIMENSION: u32 = 16_384;
const BLOCK: u32 = 8;

/// Decodes a PNG, JPEG or WebP file into exact pixels, applying its EXIF
/// orientation. Pixels are not resized: this is what reveal reads.
pub fn decode(bytes: &[u8]) -> Result<RgbaImage> {
    let mut reader = ImageReader::new(Cursor::new(bytes)).with_guessed_format().map_err(|_| Error::UnreadableMedia)?;
    let mut limits = Limits::default();
    limits.max_image_width = Some(MAX_DIMENSION);
    limits.max_image_height = Some(MAX_DIMENSION);
    reader.limits(limits);
    let mut decoder = reader.into_decoder().map_err(|_| Error::UnreadableMedia)?;
    let orientation = decoder.orientation().map_err(|_| Error::UnreadableMedia)?;
    let mut img = DynamicImage::from_decoder(decoder).map_err(|_| Error::UnreadableMedia)?;
    img.apply_orientation(orientation);
    let rgba = img.into_rgba8();
    let (w, h) = rgba.dimensions();
    RgbaImage::new(w, h, rgba.into_raw())
}

/// Shrinks `img` so its long side is at most `max_side`, crops it to whole
/// 8×8 blocks (centred) and makes it opaque, so what you see is what survives.
pub fn fit(img: RgbaImage, max_side: u32) -> Result<RgbaImage> {
    let long = img.width.max(img.height);
    // A big photo (12–50 MP) is first averaged down by a whole factor, which
    // is cheap and alias-free, so the slow Lanczos filter only has a small
    // step left to do. Same look, a fraction of the time.
    let img = shrink_by(img, long / max_side.max(1));
    let long = img.width.max(img.height);
    let scaled = if long > max_side {
        let ratio = max_side as f64 / long as f64;
        let w = ((img.width as f64 * ratio).round() as u32).max(1);
        let h = ((img.height as f64 * ratio).round() as u32).max(1);
        let buf = to_buffer(img)?;
        let out = image::imageops::resize(&buf, w, h, FilterType::Lanczos3);
        RgbaImage::new(w, h, out.into_raw())?
    } else {
        img
    };
    let mut out = crop_to_blocks(scaled);
    for px in out.pixels.as_chunks_mut::<4>().0 {
        px[3] = 255;
    }
    Ok(out)
}

/// Averages each `k`×`k` square of pixels into one (box filter). `k` < 2 or
/// an image smaller than `k` comes back as it is. Leftover edge pixels that
/// do not fill a square are dropped (at most `k` − 1 per side).
fn shrink_by(img: RgbaImage, k: u32) -> RgbaImage {
    if k < 2 || img.width < k || img.height < k {
        return img;
    }
    let (w, h) = (img.width / k, img.height / k);
    let (k, src_w) = (k as usize, img.width as usize);
    let mut pixels = Vec::with_capacity(w as usize * h as usize * 4);
    let mut sums = vec![0u32; w as usize * 4];
    for oy in 0..h as usize {
        sums.fill(0);
        for y in oy * k..(oy + 1) * k {
            let row = &img.pixels[y * src_w * 4..(y * src_w + w as usize * k) * 4];
            for (ox, square) in row.chunks_exact(k * 4).enumerate() {
                for px in square.chunks_exact(4) {
                    for c in 0..4 {
                        sums[ox * 4 + c] += px[c] as u32;
                    }
                }
            }
        }
        let n = (k * k) as u32;
        pixels.extend(sums.iter().map(|&v| ((v + n / 2) / n) as u8));
    }
    RgbaImage { width: w, height: h, pixels }
}

fn crop_to_blocks(img: RgbaImage) -> RgbaImage {
    let w = (img.width / BLOCK * BLOCK).max(img.width.min(BLOCK));
    let h = (img.height / BLOCK * BLOCK).max(img.height.min(BLOCK));
    if (w, h) == (img.width, img.height) {
        return img;
    }
    let (x0, y0) = ((img.width - w) / 2, (img.height - h) / 2);
    let src_w = img.width as usize;
    let mut pixels = Vec::with_capacity((w * h * 4) as usize);
    for y in y0..y0 + h {
        let start = (y as usize * src_w + x0 as usize) * 4;
        pixels.extend_from_slice(&img.pixels[start..start + w as usize * 4]);
    }
    RgbaImage { width: w, height: h, pixels }
}

fn to_buffer(img: RgbaImage) -> Result<image::RgbaImage> {
    image::RgbaImage::from_raw(img.width, img.height, img.pixels).ok_or(Error::InvalidInput("pixel buffer"))
}

/// Lossless PNG: the only format a sealed image is exported in.
pub fn encode_png(img: &RgbaImage) -> Result<Vec<u8>> {
    let mut out = Vec::new();
    PngEncoder::new(&mut out)
        .write_image(&img.pixels, img.width, img.height, ExtendedColorType::Rgba8)
        .map_err(|_| Error::InvalidInput("png encode"))?;
    Ok(out)
}

/// Lossy JPEG at `quality` (1–100), as chat apps re-compress photos.
pub fn encode_jpeg(img: &RgbaImage, quality: u8) -> Result<Vec<u8>> {
    let rgb: Vec<u8> = img.pixels.as_chunks::<4>().0.iter().flat_map(|p| [p[0], p[1], p[2]]).collect();
    let mut out = Vec::new();
    JpegEncoder::new_with_quality(&mut out, quality)
        .encode(&rgb, img.width, img.height, ExtendedColorType::Rgb8)
        .map_err(|_| Error::InvalidInput("jpeg encode"))?;
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::media::image::tests::sample;

    #[test]
    fn png_roundtrip_is_exact() {
        let img = sample(40, 24);
        let png = encode_png(&img).unwrap();
        assert_eq!(&png[1..4], b"PNG");
        assert_eq!(decode(&png).unwrap(), img);
    }

    #[test]
    fn jpeg_decodes_to_same_size() {
        let img = sample(64, 48);
        let out = decode(&encode_jpeg(&img, 90).unwrap()).unwrap();
        assert_eq!((out.width, out.height), (64, 48));
    }

    #[test]
    fn garbage_is_unreadable() {
        assert_eq!(decode(b"definitely not an image"), Err(Error::UnreadableMedia));
        assert_eq!(decode(&[]), Err(Error::UnreadableMedia));
        let png = encode_png(&sample(16, 16)).unwrap();
        assert_eq!(decode(&png[..png.len() / 2]), Err(Error::UnreadableMedia));
    }

    #[test]
    fn fit_shrinks_long_side_and_keeps_aspect() {
        let out = fit(sample(2000, 1500), COVER_MAX_SIDE).unwrap();
        assert_eq!((out.width, out.height), (1280, 960));
        let tall = fit(sample(900, 3000), COVER_MAX_SIDE).unwrap();
        assert_eq!(tall.height, 1280);
        assert_eq!(tall.width % 8, 0);
    }

    #[test]
    fn fit_crops_to_whole_blocks_and_makes_opaque() {
        let mut img = sample(103, 50);
        img.pixels[3] = 0;
        let out = fit(img, COVER_MAX_SIDE).unwrap();
        assert_eq!((out.width, out.height), (96, 48));
        assert!(out.pixels.chunks(4).all(|p| p[3] == 255));
    }

    #[test]
    fn big_photos_are_averaged_down_before_the_fine_filter() {
        let flat = RgbaImage::new(9, 6, [10u8, 20, 30, 255].repeat(54)).unwrap();
        let out = shrink_by(flat.clone(), 3);
        assert_eq!((out.width, out.height), (3, 2));
        assert!(out.pixels.chunks(4).all(|p| p == [10, 20, 30, 255]));
        // A 2×2 checker of black and white averages to mid grey.
        let checker =
            RgbaImage::new(2, 2, vec![0, 0, 0, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 255]).unwrap();
        assert_eq!(shrink_by(checker, 2).pixels, vec![128, 128, 128, 255]);
        assert_eq!(shrink_by(flat.clone(), 1), flat);
        assert_eq!(shrink_by(flat.clone(), 10), flat, "smaller than the square");
        let big = fit(sample(5000, 3750), COVER_MAX_SIDE).unwrap();
        assert_eq!((big.width, big.height), (1280, 960));
    }

    #[test]
    fn fit_keeps_small_images() {
        let out = fit(sample(5, 3), COVER_MAX_SIDE).unwrap();
        assert_eq!((out.width, out.height), (5, 3));
        let exact = sample(64, 32);
        assert_eq!(fit(exact.clone(), COVER_MAX_SIDE).unwrap(), exact);
    }

    #[test]
    fn orientation_is_applied() {
        // A JPEG with EXIF orientation 6 (rotate 90° clockwise): 32×16 stored, 16×32 shown.
        let jpg = encode_jpeg(&sample(32, 16), 90).unwrap();
        let rotated = with_exif_orientation(&jpg, 6);
        let out = decode(&rotated).unwrap();
        assert_eq!((out.width, out.height), (16, 32));
    }

    /// Inserts a minimal APP1/EXIF segment carrying `orientation` after SOI.
    fn with_exif_orientation(jpg: &[u8], orientation: u16) -> Vec<u8> {
        let mut tiff = vec![b'M', b'M', 0, 42, 0, 0, 0, 8, 0, 1];
        tiff.extend_from_slice(&[0x01, 0x12, 0, 3, 0, 0, 0, 1]);
        tiff.extend_from_slice(&orientation.to_be_bytes());
        tiff.extend_from_slice(&[0, 0, 0, 0, 0, 0]);
        let mut app1 = b"Exif\0\0".to_vec();
        app1.extend_from_slice(&tiff);
        let len = (app1.len() + 2) as u16;
        let mut out = vec![0xFF, 0xD8, 0xFF, 0xE1];
        out.extend_from_slice(&len.to_be_bytes());
        out.extend_from_slice(&app1);
        out.extend_from_slice(&jpg[2..]);
        out
    }
}
