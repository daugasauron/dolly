//! The cars of the street. A taxi that shows the way: it waits with its lights blinking by the next dark lantern, and drives on to the one after it when that one burns.
//! And one that comes the other way now and then, all along the street with its lamps on the wet road, and starts again from the far end when nobody would see it.
use crate::{things::Thing, world::V3};

const HALF: V3 = [0.86, 0.73, 2.25];
const SPEED: f32 = 9.0;
pub const LAMPS: usize = 5; // the taxi's three, the other's two
pub struct Taxi { pub at: V3, pub speed: f32, brakes: bool, /** 1 along z, -1 against it. */ pub way: f32, home: f32, waits: f32 }
impl Taxi {
    pub fn new(x: f32, z: f32, way: f32) -> Taxi { Taxi { at: [x, 0.0, z], speed: 0.0, brakes: false, way, home: z, waits: 4.0 } }
    /// The other: from its home down to the END, not into whoever stands before it; it starts anew where EYE, which looks to AHEAD, doesn't see it.
    pub fn come(&mut self, dt: f32, end: f32, eye: V3, ahead: f32, ground: impl Fn(V3) -> f32) {
        if self.speed == 0.0 && (self.at[2] - end) * self.way > -0.1 {
            let unseen = |z: f32| (z - eye[2]).abs() > 48.0 || ((z - eye[2]) * ahead < 0.0 && (z - eye[2]).abs() > 9.0);
            self.waits -= dt; if self.waits < 0.0 && unseen(self.at[2]) && unseen(self.home) { self.at[2] = self.home; self.waits = 9.0; }
        }
        self.drive(dt, end, eye, ground);
    }
    /// DT later: towards a place before the nearest of the DARK lanterns ahead, not into whoever stands before it.
    pub fn go(&mut self, dt: f32, dark: &[V3], eye: V3, ground: impl Fn(V3) -> f32) {
        let next = dark.iter().map(|l| l[2] - 3.5).filter(|z| *z > self.at[2] - 6.0).min_by(f32::total_cmp).unwrap_or(self.at[2]);
        self.drive(dt, next, eye, ground);
    }
    fn drive(&mut self, dt: f32, next: f32, eye: V3, ground: impl Fn(V3) -> f32) {
        let you = (eye[2] - self.at[2]) * self.way; let clear = if (eye[0] - self.at[0]).abs() < 1.5 && you > 0.0 { you - HALF[2] - 1.5 } else { 1e3 };
        let left = ((next - self.at[2]) * self.way).min(clear).max(0.0);
        let want = (2.0 * 2.6 * left).sqrt().min(SPEED); // what it can still brake from
        let was = self.speed; self.speed += (want - self.speed).clamp(-5.0 * dt, 2.4 * dt); if left < 0.02 { self.speed = 0.0; }
        self.brakes = self.speed < was - 0.2 * dt || self.speed == 0.0;
        self.at[2] += self.speed * dt * self.way; self.at[1] = ground([self.at[0], 1.6, self.at[2]]);
    }
    /// How far P has to move aside not to stand in it.
    pub fn keeps_out(&self, p: V3) -> V3 {
        let (x, z) = (p[0] - self.at[0], p[2] - self.at[2]); let (wide, long) = (HALF[0] + 0.35, HALF[2] + 0.35);
        if x.abs() >= wide || z.abs() >= long { return p; }
        if wide - x.abs() < long - z.abs() { [self.at[0] + wide * x.signum(), p[1], p[2]] } else { [p[0], p[1], self.at[2] + long * z.signum()] }
    }
    /// The car and the lit sign on its roof. The gait tells the shader that draws it what burns: 1 the brakes, 2 the blinkers; 4 is one without the taxi's chequers.
    pub fn things(&self) -> Vec<Thing> {
        let like = Thing { turn: [0.0, 0.0, 0.0, 1.0], rough: 0.16, mirror: 0.05, ..Default::default() }; let burns = self.brakes as u32 + 2 * (self.speed == 0.0) as u32;
        if self.way < 0.0 { return vec![Thing { at: [self.at[0], self.at[1] + HALF[1], self.at[2]], shape: 8, half: HALF, turn: [0.0, 1.0, 0.0, 0.0], colour: [0.035, 0.05, 0.075], gait: (4 + self.brakes as u32) as f32, ..like }]; }
        vec![Thing { at: [self.at[0], self.at[1] + HALF[1], self.at[2]], shape: 8, half: HALF, colour: [0.80, 0.36, 0.015], gait: burns as f32, ..like },
         Thing { at: [self.at[0], self.at[1] + 1.53, self.at[2] - 0.25], shape: 1, half: [0.24, 0.075, 0.09], round: 0.04, colour: [1.0, 0.78, 0.45], glow: 7.0, ..like }]
    }
    /// Its lamps for the shader that lights: place and size, light and kind (2 is a beam along the street, 3 one against it, -1 stands behind the car and lights none of it nor what is before it, -2 the same behind the other).
    pub fn lamps(&self) -> Vec<[f32; 4]> {
        let [x, y, z] = self.at; let red = if self.brakes { 2.6 } else { 0.7 };
        if self.way < 0.0 { return vec![[x, y + 0.66, z - 2.4, 0.35], [70.0, 62.0, 48.0, 3.0], [x, y + 0.70, z + 2.75, 0.3], [red, red * 0.03, red * 0.02, -2.0]]; }
        vec![[x, y + 0.66, z + 2.4, 0.35], [46.0, 40.0, 29.0, 2.0], [x, y + 0.70, z - 2.75, 0.3], [red, red * 0.03, red * 0.02, -1.0], [x, y + 1.72, z - 0.25, 0.2], [0.9, 0.62, 0.3, 0.0]]
    }
}
