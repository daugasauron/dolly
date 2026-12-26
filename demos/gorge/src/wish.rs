//! A press that comes before the hand is ready: it is kept, with how far the hand went meanwhile, and answered as soon as the world can be taken hold of.
use crate::world::V3;
use std::time::Instant;

pub const COMES: &str = "YOU HAVE IT    IT COMES IN A MOMENT";
/// Where on the picture it was pressed and how far the hand has gone since, right and down; where the eye was and what it looked at; and whether it was shown that it was heard.
pub struct Wish { pub from: [f32; 2], pub drag: [f32; 2], pub sight: Option<(V3, V3)>, pub since: Instant, pub heard: bool }
impl Wish {
    pub fn new(from: [f32; 2]) -> Wish { Wish { from, drag: [0.0; 2], sight: None, since: Instant::now(), heard: false } }
    /// The hand goes on: by the mouse's turn, or to where the finger is, ONE being as many of the picture's points as a whole step.
    pub fn goes(&mut self, turn: [f32; 2], finger: Option<[f32; 2]>, one: f32) {
        self.drag = match finger { Some(at) => std::array::from_fn(|i| (at[i] - self.from[i]) / one), None => [self.drag[0] + turn[0], self.drag[1] - turn[1]] };
    }
    /// The hand opens before it was answered: whether it had pulled, and what it pulled at is still to come.
    pub fn opens(&self) -> bool { self.drag[0].hypot(self.drag[1]) > 0.02 }
    /// Where on the picture the hand is now.
    pub fn at(&self, one: f32) -> [f32; 2] { std::array::from_fn(|i| self.from[i] + self.drag[i] * one) }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test] fn a_pull_let_go_too_early_is_kept() { let mut w = Wish::new([100.0, 50.0]); for _ in 0..10 { w.goes([0.0, -0.03], None, 260.0); } assert!(w.opens() && (w.drag[1] - 0.3).abs() < 1e-5 && w.at(260.0)[1] > 127.0); }
    #[test] fn a_click_is_no_pull() { let mut w = Wish::new([100.0, 50.0]); w.goes([0.001, 0.0], None, 260.0); assert!(!w.opens()); }
    #[test] fn a_finger_lifted_keeps_what_it_pulled() { let mut w = Wish::new([100.0, 50.0]); w.goes([0.0; 2], Some([100.0, 180.0]), 260.0); w.goes([0.0; 2], None, 260.0); assert_eq!(w.drag, [0.0, 0.5]); }
}
