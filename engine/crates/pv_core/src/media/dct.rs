//! Orthonormal 8×8 DCT-II and its inverse.

use std::sync::OnceLock;

fn table() -> &'static [[f32; 8]; 8] {
    static T: OnceLock<[[f32; 8]; 8]> = OnceLock::new();
    T.get_or_init(|| {
        let mut t = [[0f32; 8]; 8];
        for (u, row) in t.iter_mut().enumerate() {
            let a = if u == 0 { (1.0f32 / 8.0).sqrt() } else { (2.0f32 / 8.0).sqrt() };
            for (x, v) in row.iter_mut().enumerate() {
                *v = a * (((2 * x + 1) as f32 * u as f32 * std::f32::consts::PI) / 16.0).cos();
            }
        }
        t
    })
}

/// Forward DCT of an 8×8 block.
pub fn forward(block: &[[f32; 8]; 8]) -> [[f32; 8]; 8] {
    let t = table();
    let mut tmp = [[0f32; 8]; 8];
    let mut out = [[0f32; 8]; 8];
    for y in 0..8 {
        for u in 0..8 {
            tmp[y][u] = (0..8).map(|x| t[u][x] * block[y][x]).sum();
        }
    }
    for v in 0..8 {
        for u in 0..8 {
            out[v][u] = (0..8).map(|y| t[v][y] * tmp[y][u]).sum();
        }
    }
    out
}

/// Value at pixel (x, y) of the basis function for coefficient (u, v).
pub fn basis(u: usize, v: usize, x: usize, y: usize) -> f32 {
    let t = table();
    t[v][y] * t[u][x]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dc_of_flat_block() {
        let b = [[10f32; 8]; 8];
        let c = forward(&b);
        assert!((c[0][0] - 80.0).abs() < 1e-3);
        assert!(c[3][4].abs() < 1e-3);
    }

    #[test]
    fn basis_reconstructs_coefficient() {
        let mut b = [[0f32; 8]; 8];
        for (y, row) in b.iter_mut().enumerate() {
            for (x, v) in row.iter_mut().enumerate() {
                *v = 5.0 * basis(2, 1, x, y);
            }
        }
        let c = forward(&b);
        assert!((c[1][2] - 5.0).abs() < 1e-3);
    }
}
