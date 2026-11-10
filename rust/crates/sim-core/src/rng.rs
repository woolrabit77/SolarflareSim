//! Compatibility with the pinned Godot standard-precision PCG32/float interface.
//! Algorithm references and independent Godot output fixtures are recorded in docs.
use crate::RngState;
#[derive(Clone, Debug)]
pub struct GodotRng {
    state: u64,
}
impl GodotRng {
    const INC: u64 = (1442695040888963407_u64 << 1) | 1;
    pub fn seeded(seed: u64) -> Self {
        let mut rng = Self { state: 0 };
        rng.next_u32();
        rng.state = rng.state.wrapping_add(seed);
        rng.next_u32();
        rng
    }
    pub fn state(&self) -> RngState {
        RngState(self.state as i64)
    }
    pub fn restore(state: RngState) -> Self {
        Self {
            state: state.0 as u64,
        }
    }
    pub fn next_u32(&mut self) -> u32 {
        let before = self.state;
        self.state = before
            .wrapping_mul(6364136223846793005)
            .wrapping_add(Self::INC);
        let bits = (((before >> 18) ^ before) >> 27) as u32;
        bits.rotate_right((before >> 59) as u32)
    }
    fn uniform32(&mut self) -> f32 {
        let exponent = self.next_u32();
        if exponent == 0 {
            return 0.0;
        }
        let significand = (self.next_u32() | 0x80000001) as f32;
        significand * 2.0_f32.powi(-32 - exponent.leading_zeros() as i32)
    }
    pub fn range(&mut self, from: f64, to: f64) -> f64 {
        let from = from as f32;
        let to = to as f32;
        (self.uniform32() * (to - from) + from) as f64
    }
    pub fn normal(&mut self, mean: f64, deviation: f64) -> f64 {
        let mut u = self.uniform32();
        if u < 0.00001_f32 {
            u += 0.00001_f32;
        }
        let angle = std::f32::consts::TAU * self.uniform32();
        // Godot's -2.0 literal promotes the square-root path and product to double.
        let cosine = angle.cos();
        let logarithm = u.ln();
        (((mean as f32) as f64)
            + ((deviation as f32) as f64) * ((cosine as f64) * (-2.0 * (logarithm as f64)).sqrt()))
            as f32 as f64
    }
}
