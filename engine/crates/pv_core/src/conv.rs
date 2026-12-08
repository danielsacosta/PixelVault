//! Convolutional code, rate 1/2, constraint length 7 (generators 171/133,
//! the NASA standard), decoded with a soft-decision Viterbi.
//!
//! Carriers whose bits come back as noisy measurements (audio) protect the
//! frame with it before writing: soft decisions recover far more than voting
//! on copies, at the same cost of two carrier bits per frame bit.

const K: usize = 7;
const STATES: usize = 1 << (K - 1);
const G: [u32; 2] = [0o171, 0o133];

fn parity(x: u32) -> u8 {
    (x.count_ones() & 1) as u8
}

/// The two output bits when `bit` enters a register holding `state`.
fn outputs(state: usize, bit: u8) -> [u8; 2] {
    let reg = ((bit as u32) << (K - 1)) | state as u32;
    [parity(reg & G[0]), parity(reg & G[1])]
}

/// Coded bits for `bits`: two per input bit, plus a zero tail that brings the
/// register back to state 0 (`2·(K-1)` bits).
pub fn encode(bits: &[u8]) -> Vec<u8> {
    let mut state = 0usize;
    let mut out = Vec::with_capacity((bits.len() + K - 1) * 2);
    for &b in bits.iter().chain(std::iter::repeat_n(&0, K - 1)) {
        out.extend_from_slice(&outputs(state, b & 1));
        state = ((b as usize & 1) << (K - 2)) | (state >> 1);
    }
    out
}

/// Coded bits needed for `n` input bits.
pub fn coded_len(n: usize) -> usize {
    (n + K - 1) * 2
}

/// Decodes the first `n` bits from soft values (positive means 1, the larger
/// the surer). `soft` may stop before the tail: the best path wins.
pub fn decode(soft: &[f32], n: usize) -> Vec<u8> {
    let steps = soft.len() / 2;
    let mut metric = vec![f32::NEG_INFINITY; STATES];
    metric[0] = 0.0;
    let mut choices: Vec<[u8; STATES]> = Vec::with_capacity(steps);
    let mut next = vec![0f32; STATES];
    for t in 0..steps {
        let (s0, s1) = (soft[2 * t], soft[2 * t + 1]);
        next.fill(f32::NEG_INFINITY);
        let mut choice = [0u8; STATES];
        for (state, &m) in metric.iter().enumerate() {
            if m == f32::NEG_INFINITY {
                continue;
            }
            for bit in 0..2u8 {
                let o = outputs(state, bit);
                let gain = if o[0] == 1 { s0 } else { -s0 } + if o[1] == 1 { s1 } else { -s1 };
                let to = ((bit as usize) << (K - 2)) | (state >> 1);
                if m + gain > next[to] {
                    next[to] = m + gain;
                    // The bit that leaves the register tells which predecessor it was.
                    choice[to] = (state & 1) as u8;
                }
            }
        }
        std::mem::swap(&mut metric, &mut next);
        choices.push(choice);
    }
    let mut state = (0..STATES).max_by(|&a, &b| metric[a].total_cmp(&metric[b])).unwrap_or(0);
    let mut bits = vec![0u8; steps];
    for t in (0..steps).rev() {
        bits[t] = (state >> (K - 2)) as u8 & 1;
        state = ((state << 1) & (STATES - 1)) | choices[t][state] as usize;
    }
    bits.truncate(n);
    bits
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pattern(n: usize) -> Vec<u8> {
        (0..n).map(|i| ((i * 2_654_435_761usize) >> 9 & 1) as u8).collect()
    }

    fn soft(coded: &[u8]) -> Vec<f32> {
        coded.iter().map(|&b| if b == 1 { 1.0 } else { -1.0 }).collect()
    }

    #[test]
    fn clean_roundtrip() {
        let bits = pattern(300);
        let coded = encode(&bits);
        assert_eq!(coded.len(), coded_len(300));
        assert_eq!(decode(&soft(&coded), 300), bits);
    }

    #[test]
    fn repairs_scattered_errors() {
        let bits = pattern(500);
        let mut s = soft(&encode(&bits));
        for i in (0..s.len()).step_by(13) {
            s[i] = -s[i];
        }
        assert_eq!(decode(&s, 500), bits);
    }

    #[test]
    fn weak_wrong_values_lose_to_strong_right_ones() {
        let bits = pattern(200);
        let mut s = soft(&encode(&bits));
        for i in (0..s.len()).step_by(4) {
            s[i] *= -0.3;
        }
        assert_eq!(decode(&s, 200), bits);
    }

    #[test]
    fn a_prefix_decodes_without_the_tail() {
        let bits = pattern(400);
        let s = soft(&encode(&bits));
        assert_eq!(decode(&s[..2 * 260], 224), bits[..224]);
    }

    #[test]
    fn empty() {
        assert!(decode(&[], 0).is_empty());
        assert_eq!(encode(&[]).len(), 2 * (K - 1));
    }
}
