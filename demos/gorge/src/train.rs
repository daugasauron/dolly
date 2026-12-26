//! A train on the arches that close the street: it stands with its windows lit, leaves, and after a while another comes.
use crate::{things::Thing, world::V3};

const CAR: f32 = 19.0;
const GONE: f32 = 80.0; // from the street's middle: behind the houses
const PULL: f32 = 0.9; // metres a second, each second
pub struct Train { at: V3, /** Which way it goes along x. */ way: f32, pub speed: f32, leaves: bool, waits: f32 }
impl Train {
    pub fn new([y, z]: [f32; 2], n: usize) -> Train { Train { at: [0.0, y, z], way: if n % 2 == 0 { 1.0 } else { -1.0 }, speed: 0.0, leaves: false, waits: 9.0 + 8.0 * n as f32 } }
    pub fn go(&mut self, dt: f32) {
        self.waits -= dt; if self.waits > 0.0 { return; }
        if self.leaves {
            self.speed += PULL * dt; self.at[0] += self.way * self.speed * dt;
            if self.at[0].abs() > GONE { self.at[0] = -self.way * GONE; self.leaves = false; self.waits = 7.0; self.speed = 0.0; }
        } else {
            let left = (-self.at[0] * self.way).max(0.0); self.speed = (2.0 * PULL * left).sqrt().min(12.0); self.at[0] += self.way * self.speed * dt;
            if left < 0.03 { self.at[0] = 0.0; self.speed = 0.0; self.leaves = true; self.waits = 13.0; }
        }
    }
    /// How far its middle is along x.
    pub fn along(&self) -> f32 { self.at[0] }
    pub fn place(&self) -> V3 { self.at }
    pub fn things(&self) -> impl Iterator<Item = Thing> + '_ {
        (-1..=1).map(|k| Thing { at: [self.at[0] + k as f32 * CAR, self.at[1], self.at[2]], shape: 10, half: [9.46, 1.72, 1.42], turn: [0.0, 0.0, 0.0, 1.0], colour: [0.30, 0.32, 0.31], rough: 0.3, mirror: 0.1, ..Default::default() })
    }
}
