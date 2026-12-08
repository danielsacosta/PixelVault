//! The core promise: a message survives lossy re-compression (what chat apps do).

use image::codecs::jpeg::JpegEncoder;
use image::{ImageBuffer, Rgba};
use pv_core::{reveal_image, seal_image, LockSpec, RgbaImage, Unlock};

fn photo(w: u32, h: u32) -> RgbaImage {
    let mut px = Vec::with_capacity((w * h * 4) as usize);
    let mut s: u32 = 7;
    for y in 0..h {
        for x in 0..w {
            s = s.wrapping_mul(1_103_515_245).wrapping_add(12345);
            let n = ((s >> 16) % 20) as f32;
            let fx = x as f32 / w as f32;
            let fy = y as f32 / h as f32;
            let r = 70.0 + 110.0 * fx + 20.0 * (fy * 9.0).sin() + n;
            let g = 60.0 + 90.0 * fy + 15.0 * (fx * 7.0).cos() + n;
            let b = 100.0 + 50.0 * (fx + fy) + n;
            px.extend_from_slice(&[r as u8, g as u8, b as u8, 255]);
        }
    }
    RgbaImage::new(w, h, px).unwrap()
}

fn recompress(img: &RgbaImage, quality: u8) -> RgbaImage {
    let rgb: Vec<u8> = img.pixels.chunks(4).flat_map(|p| [p[0], p[1], p[2]]).collect();
    let mut jpg = Vec::new();
    JpegEncoder::new_with_quality(&mut jpg, quality)
        .encode(&rgb, img.width, img.height, image::ExtendedColorType::Rgb8)
        .unwrap();
    let decoded = image::load_from_memory(&jpg).unwrap().to_rgba8();
    let buf: ImageBuffer<Rgba<u8>, Vec<u8>> = decoded;
    RgbaImage::new(img.width, img.height, buf.into_raw()).unwrap()
}

const MSG: &str = "Sábado 7 p.m. en la casa de Juan. Traigan algo de comer.";

#[test]
fn survives_jpeg_quality_90() {
    let sealed = seal_image(&photo(640, 480), MSG, &LockSpec::Open, None).unwrap();
    let out = reveal_image(&recompress(&sealed, 90), &Unlock::NONE).unwrap();
    assert_eq!(out.message, MSG);
}

#[test]
fn survives_jpeg_quality_75_with_password() {
    let lock = LockSpec::Password { password: "parche".into(), hint: String::new() };
    let sealed = seal_image(&photo(640, 480), MSG, &lock, None).unwrap();
    let out = reveal_image(&recompress(&sealed, 75), &Unlock::password("parche")).unwrap();
    assert_eq!(out.message, MSG);
}
