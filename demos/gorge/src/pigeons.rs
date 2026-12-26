//! Pigeons that peck in the street until somebody, or the taxi, comes too near; then they fly up and away over the roofs, and are back when nobody looks.
use crate::{things::Thing, world::V3};

const EACH: usize = 9;
struct Bird { at: V3, home: V3, yaw: f32, flown: f32, wing: f32, seed: f32 }
pub struct Pigeons { all: Vec<Bird>, places: Vec<[f32; 2]>, away: Vec<f32>, time: f32, pub startled: Option<V3> }
fn part(n: usize) -> f32 { let mut h = (n as u32 + 11).wrapping_mul(0x9e37_79b1); h ^= h >> 15; h = h.wrapping_mul(0x2c1b_3c6d); h ^= h >> 13; (h & 0xffff) as f32 / 65535.0 }
impl Pigeons {
    pub fn new(places: Vec<[f32; 2]>) -> Pigeons {
        let all = (0..places.len() * EACH).map(|n| { let p = places[n / EACH]; let (a, r) = (part(n * 5) * 6.283, 1.5 * part(n * 5 + 1).sqrt() + 0.15);
            let home = [p[0] + a.sin() * r, 0.0, p[1] + a.cos() * r * 1.4]; Bird { at: home, home, yaw: part(n * 5 + 2) * 6.283, flown: 0.0, wing: part(n * 5 + 3), seed: part(n * 5 + 4) } }).collect();
        Pigeons { all, away: vec![0.0; places.len()], places, time: 0.0, startled: None }
    }
    /// DT later: NEAR are those they are afraid of.
    pub fn go(&mut self, dt: f32, near: &[V3], ground: impl Fn(V3) -> f32) {
        self.time += dt; self.startled = None;
        for (k, place) in self.places.iter().enumerate() {
            let far = near.iter().map(|p| (p[0] - place[0]).hypot(p[2] - place[1])).fold(1e3, f32::min);
            if self.away[k] == 0.0 { if far < 4.6 { self.away[k] = 1e-3; self.startled = Some([place[0], 0.5, place[1]]); } } else { self.away[k] += dt; if self.away[k] > 20.0 && (near[0][2] - place[1]).abs() > 32.0 { self.away[k] = 0.0; } }
        }
        let from = near[0];
        for (n, b) in self.all.iter_mut().enumerate() {
            let away = self.away[n / EACH];
            if away == 0.0 { // it walks a step, stands, pecks
                if b.flown > 0.0 { b.flown = 0.0; b.at = b.home; }
                let beat = self.time * 0.5 + b.seed * 9.0; let turn = (part(n * 31 + beat as usize) - 0.5) * 2.4; b.yaw += turn * dt * 1.2;
                let steps = part(n * 17 + beat as usize) > 0.55; if steps { b.at[0] += b.yaw.sin() * 0.22 * dt; b.at[2] += b.yaw.cos() * 0.22 * dt; }
                let off = [b.home[0] - b.at[0], b.home[2] - b.at[2]]; if off[0].hypot(off[1]) > 0.7 { let want = off[0].atan2(off[1]); let d = (want - b.yaw + 3.1416).rem_euclid(6.2832) - 3.1416; b.yaw += d * dt * 3.0; }
                b.at[1] = ground([b.at[0], 1.0, b.at[2]]); b.wing = if steps { 0.3 } else if part(n * 13 + beat as usize) > 0.4 { 0.6 } else { 0.0 };
            } else if away > b.seed * 0.45 {
                if b.flown == 0.0 { let to = (b.at[0] - from[0] + (b.seed - 0.5) * 3.0).atan2(b.at[2] - from[2]); b.yaw = to; }
                b.flown += dt; let t = b.flown; let speed = (1.0 + 2.6 * t).min(6.5) * (0.85 + 0.3 * b.seed);
                b.yaw += (b.seed - 0.5) * 0.5 * dt; // the street is narrow: they keep to it until they are over the roofs
                let side = b.yaw.sin() * speed; let x = b.at[0] + side * dt; b.at[0] = if b.at[1] < 16.0 { x.clamp(-5.0, 5.0) } else { x };
                b.at[2] += b.yaw.cos() * speed * dt; b.at[1] += (4.8 * (1.0 - (-t * 2.5).exp()) + 0.4 * (t * 2.0 + b.seed * 6.0).sin()) * dt; b.wing = (b.wing + dt * (9.5 - (t * 0.8).min(3.5))).fract();
            }
        }
    }
    /// The gait tells the shader how the bird holds itself: under 1 it stands, its head down from 0.6 on; from 1 on it flies, the part after the point being its wings' beat.
    pub fn things(&self) -> Vec<Thing> {
        self.all.iter().map(|b| {
            let colour = [[0.20, 0.22, 0.26], [0.42, 0.42, 0.43], [0.09, 0.10, 0.12], [0.24, 0.17, 0.13]][(b.seed * 3.99) as usize]; let gone = b.flown > 14.0; let flies = b.flown > 0.0;
            Thing { at: [b.at[0], if gone { -50.0 } else { b.at[1] + if flies { 0.12 } else { 0.10 } }, b.at[2]], shape: 9, half: if flies { [0.34, 0.24, 0.19] } else { [0.07, 0.12, 0.19] }, turn: [0.0, (b.yaw * 0.5).sin(), 0.0, (b.yaw * 0.5).cos()], colour, rough: 0.55, mirror: 0.04, gait: if flies { 1.0 + b.wing.min(0.999) } else { b.wing }, ..Default::default() }
        }).collect()
    }
}
