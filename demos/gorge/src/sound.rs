//! What the worlds sound like, worked out sample by sample: in the canyon wind, water, ravens, steps in the sand and the rock's echo;
//! in the street the rain; in the reef the sea's rumble, bubbles and the crackling of shrimps. Near a gate one hears both sides.
use crate::world::V3;
use std::f32::consts::TAU;

pub const RATE: f32 = 48000.0;
const POOL: V3 = [-0.8, 0.0, 118.5];

/// A band of noise or of a tone: a filter that rings about one pitch.
#[derive(Default, Clone, Copy)]
struct Band { low: f32, band: f32 }
impl Band {
    fn of(&mut self, x: f32, pitch: f32, ring: f32) -> f32 {
        let f = 2.0 * (std::f32::consts::PI * pitch / RATE).sin();
        self.low += f * self.band;
        self.band += f * (x - self.low - self.band / ring);
        self.band
    }
}
/// Something heard for a while from one side: its age, its length, its pitch and how loud it is in each ear.
#[derive(Clone, Copy)]
struct Heard { age: f32, long: f32, pitch: f32, ears: [f32; 2], phase: f32 }

pub struct Sound {
    seed: u32, time: f32, next_raven: f32, wind: [Band; 4], crunch: [Band; 2], throat: [Band; 2],
    drops: Vec<Heard>, ravens: Vec<Heard>, step: Option<Heard>, walked: f32, last: V3, foot: f32,
    /// How far the rain has stopped.
    pub dry: f32, /** How much of a roof is over one, 0 to 1. */ pub roof: f32, under: f32, rain: [Band; 4], deep: [Band; 2], heard: [f32; 6],
    /// A bell that is to be heard from there: a dark lantern calls. And the bells that ring.
    /** Rock that moves under a hand, 0 to 1. */ pub pulled: f32, grind: f32, grit: [Band; 4], pub call: Option<V3>, /** A car's motor: where, and how fast it goes. */ pub motor: Option<(V3, f32)>, /** A train: where, and how fast it goes. */ pub train: Option<(V3, f32)>, rumble: [Band; 2], rolled: f32, hum: [f32; 3], next_call: f32, bells: Vec<Heard>,
    hoots: Vec<Heard>, next_owl: f32,
    echo: [Vec<f32>; 4], at: usize, dull: [f32; 4],
}
impl Default for Sound {
    fn default() -> Self {
        // The walls' distances there and back, in samples.
        Sound { seed: 9, time: 0.0, next_raven: 4.0, wind: Default::default(), crunch: Default::default(), throat: Default::default(), drops: vec![], ravens: vec![], step: None, walked: 0.0, last: [0.0; 3], foot: 1.0, dry: 0.0, roof: 0.0, under: 0.0, rain: Default::default(), deep: Default::default(), heard: [0.0; 6],
            pulled: 0.0, grind: 0.0, grit: Default::default(), call: None, motor: None, train: None, rumble: Default::default(), rolled: 0.0, hum: [0.0; 3], next_call: 1.0, bells: vec![], hoots: vec![], next_owl: 5.0,
            echo: [3203, 4691, 7307, 10531].map(|n| vec![0.0; n]), at: 0, dull: [0.0; 4] }
    }
}
impl Sound {
    fn random(&mut self) -> f32 { self.seed ^= self.seed << 13; self.seed ^= self.seed >> 17; self.seed ^= self.seed << 5; self.seed as f32 / u32::MAX as f32 }
    fn ears(yaw: f32, to: V3) -> [f32; 2] {
        let side = (to[0].atan2(to[2]) - yaw).sin();
        [(0.5 - 0.42 * side).sqrt(), (0.5 + 0.42 * side).sqrt()]
    }
    /// A lantern takes fire, the N-th: three notes that rise; all of them at the LAST.
    pub fn chime(&mut self, n: usize, last: bool) {
        const NOTES: [f32; 10] = [392.0, 440.0, 523.3, 587.3, 659.3, 784.0, 880.0, 1046.5, 1174.7, 1318.5];
        for k in 0..if last { 8 } else { 3 } { self.bells.push(Heard { age: -(k as f32) * 0.13, long: if last { 4.5 } else { 2.8 }, pitch: NOTES[(n.min(4) * (1 - last as usize) + k).min(9)], ears: [0.075, 0.075], phase: 0.0 }); }
        self.next_call = self.time + if last { 5.0 } else { 2.5 };
    }
    /// A flock takes off THERE: its wings clap.
    pub fn clap(&mut self, there: V3, eye: V3, yaw: f32) {
        let to: V3 = std::array::from_fn(|i| there[i] - eye[i]); let loud = 0.05 / (1.0 + (to[0].hypot(to[2]) / 8.0).powi(2));
        for _ in 0..90 { let (when, pitch) = (self.random().powi(2) * 2.4, 260.0 + 420.0 * self.random()); let ears = Self::ears(yaw, to).map(|e| e * loud * (1.0 - when * 0.35)); self.drops.push(Heard { age: -when, long: 0.035, pitch, ears, phase: 0.0 }); }
    }
    /// The minster's great bells, for as long as one needs to the door.
    pub fn peal(&mut self) {
        for k in 0..36 { let n = k % 4; let side = [0.35, 0.65, 0.45, 0.55][n]; self.bells.push(Heard { age: -1.5 - k as f32 * 0.62 - 0.05 * (k % 3) as f32, long: 6.0, pitch: [293.7, 261.6, 220.0, 174.6][n], ears: [0.085 * (1.0f32 - side).sqrt(), 0.085 * side.sqrt()], phase: 0.0 }); }
    }
    /// The next stretch, left and right by turns, for ears at EYE that look along YAW; MUCH is how much of canyon, street, reef, forest, cavern and minster is heard.
    pub fn fill(&mut self, out: &mut [f32], eye: V3, yaw: f32, much: [f32; 6]) {
        let moved = (eye[0] - self.last[0]).hypot(eye[2] - self.last[2]);
        self.last = eye;
        if moved < 2.0 { self.walked += moved; }
        if self.walked > 0.78 && self.step.is_none() {
            self.walked = 0.0; self.foot = -self.foot;
            let wet = self.heard[2]; let loud = (0.10 + 0.05 * self.random()) * (1.0 - 0.75 * wet); // under water sand gives way almost without a sound
            self.step = Some(Heard { age: 0.0, long: 0.24, pitch: (900.0 + 500.0 * self.random()) * (1.0 - 0.82 * wet), ears: [loud * (1.0 - 0.25 * self.foot), loud * (1.0 + 0.25 * self.foot)], phase: 0.0 });
        }
        let to: V3 = std::array::from_fn(|i| POOL[i] - eye[i]);
        let off = (to[0].hypot(to[2]) - 7.0).max(0.0);
        let (near, pool) = (1.0 / (1.0 + (off / 4.0).powi(2)), Self::ears(yaw, to));
        if let Some(p) = self.call.filter(|_| self.time > self.next_call) {
            let to: V3 = std::array::from_fn(|i| p[i] - eye[i]); let far = to[0].hypot(to[2]); self.next_call = self.time + 1.1 + (far * 0.05).min(1.4); // the nearer, the oftener
            let loud = 0.018 + 0.10 / (1.0 + (far / 7.0).powi(2)); let behind = 1.0 - 0.3 * (0.5 - 0.5 * (to[0].atan2(to[2]) - yaw).cos());
            self.bells.push(Heard { age: 0.0, long: 1.8, pitch: 1174.7, ears: Self::ears(yaw, to).map(|e| e * loud * behind), phase: 0.0 });
        }
        let motor = self.motor.map_or([0.0; 2], |(at, speed)| { let to: V3 = std::array::from_fn(|i| at[i] - eye[i]); let far = to[0].hypot(to[2]); Self::ears(yaw, to).map(|e| e * (0.10 + 0.012 * speed) * much[1] / (1.0 + (far / 6.0).powi(2))) });
        let train = self.train.map_or([0.0; 2], |(at, _)| { let to: V3 = std::array::from_fn(|i| at[i] - eye[i]); let far = to[0].hypot(to[2]); Self::ears(yaw, to).map(|e| e * 0.9 * much[1] / (1.0 + (far / 26.0).powi(2))) });
        // Open sky over the court, a throat of rock before it.
        let open = ((eye[2] - 94.0) / 22.0).clamp(0.0, 1.0);
        for pair in out.chunks_exact_mut(2) {
            self.time += 1.0 / RATE;
            for (h, m) in self.heard.iter_mut().zip(much) { *h += (m - *h) * 0.00004; } // a new world comes in over half a second
            let [canyon, street, reef, forest, cavern, minster] = self.heard; let street = street * (1.0 - 0.93 * self.dry);
            let t = self.time;
            let (a, b) = (self.random() - 0.5, self.random() - 0.5);
            let gust = 0.5 + 0.3 * (t * 0.23).sin() * (t * 0.071 + 1.0).sin() + 0.2 * (t * 0.61 + 2.0).sin() * (t * 0.17).sin();
            let pitch = 170.0 + 330.0 * gust * (1.2 - 0.6 * open);
            let loud = (0.05 + 0.16 * gust * gust) * (canyon + 0.7 * forest);
            let mut ears = [(self.wind[0].of(a, pitch, 3.0) + self.wind[1].of(a, pitch * 2.7, 6.0) * 0.25) * loud, (self.wind[2].of(b, pitch * 1.08, 3.0) + self.wind[3].of(b, pitch * 2.9, 6.0) * 0.25) * loud];
            let mut sent = 0.0;
            self.under += (self.roof - self.under) * 0.0001; let (hiss, drum) = (1.0 - 0.80 * self.under, 1.0 + 0.9 * self.under);
            // Rock on rock: a deep rumble one feels more than hears, and grit that catches and gives.
            self.grind += (self.pulled - self.grind) * if self.pulled > self.grind { 0.0006 } else { 0.00012 };
            if self.grind > 0.001 { let catch = 0.55 + 0.45 * ((t * 31.0).sin() * (t * 12.7).sin() + (t * 5.3).sin()).clamp(-1.0, 1.0); let k = self.grind;
                for (e, (n, x)) in ears.iter_mut().zip([(0, a), (2, b)]) { *e += k * (1.1 * self.grit[n].of(x, 58.0, 1.4) + 0.16 * catch * self.grit[n + 1].of(x, 410.0, 1.1)); } }
            // Rain: a hiss, the gutters' lower murmur, and drops close by. The sea: a rumble, bubbles that rise, and shrimps' small cracks.
            for (e, (n, x)) in ears.iter_mut().zip([(0, a), (2, b)]) { *e += street * (0.050 * hiss * self.rain[n].of(x, 5200.0, 0.8) + 0.10 * drum * self.rain[n + 1].of(x, 620.0 - 260.0 * self.under, 1.2)); }
            let swell = 0.7 + 0.3 * (t * 0.5).sin(); if reef > 0.001 { ears[0] += reef * 0.9 * swell * self.deep[0].of(a, 75.0, 1.0); ears[1] += reef * 0.9 * swell * self.deep[1].of(b, 82.0, 1.0); }
            let chance = self.random() * RATE;
            if chance < 26.0 * street + 30.0 * reef {
                let side = self.random(); let loud = 0.004 + 0.02 * self.random().powi(3); let crack = chance > 26.0 * street;
                let (pitch, long) = if crack { (2600.0 + 3000.0 * self.random(), 0.006) } else { (900.0 + 1900.0 * self.random(), 0.03) };
                self.drops.push(Heard { age: 0.0, long, pitch, ears: [loud * (1.0 - side).sqrt(), loud * side.sqrt()], phase: 0.0 });
            } else if chance > RATE - 1.6 * reef {
                let side = self.random(); let pitch = 260.0 + 300.0 * self.random();
                for n in 0..3 + (self.random() * 5.0) as usize { let loud = 0.015 + 0.02 * self.random(); self.drops.push(Heard { age: -(n as f32) * 0.055, long: 0.09, pitch: pitch * (1.0 + 0.09 * n as f32), ears: [loud * (1.0 - side).sqrt(), loud * side.sqrt()], phase: 0.0 }); }
            }
            if near * canyon > 0.02 && self.random() < 7.0 / RATE {
                let (pitch, loud, long) = (380.0 + 1100.0 * self.random().powi(2), near * canyon * (0.01 + 0.035 * self.random()), 0.05 + 0.08 * self.random());
                self.drops.push(Heard { age: 0.0, long, pitch, ears: pool.map(|e| e * loud), phase: 0.0 });
            }
            if self.random() < 2.6 * cavern / RATE { // water falls into still water, near and far, and the rock gives it back
                let side = self.random(); let loud = 0.012 + 0.075 * self.random().powi(3); let pitch = 620.0 + 900.0 * self.random();
                for (after, high) in [(0.0, 1.0), (0.07, 1.35)] { self.drops.push(Heard { age: -after, long: 0.16, pitch: pitch * high, ears: [loud * (1.0 - side).sqrt(), loud * side.sqrt()], phase: 0.0 }); }
            }
            if let Some((_, speed)) = self.train.filter(|t| t.1 > 0.0) { // it rumbles on the arches, and its wheels go over the joints two and two
                let loud = (speed / 12.0).min(1.0); for (n, (e, m)) in ears.iter_mut().zip(train).enumerate() { *e += self.rumble[n].of([a, b][n], 70.0 + 4.0 * speed, 1.2) * loud * m; }
                let was = self.rolled; self.rolled = (was + speed / (19.0 * RATE)).fract();
                if [0.08, 0.20, 0.80, 0.92].iter().any(|k| was < *k && self.rolled >= *k) { self.drops.push(Heard { age: 0.0, long: 0.05, pitch: 180.0, ears: train.map(|m| m * 0.12 * loud), phase: 0.0 }); }
            }
            if let Some((_, speed)) = self.motor { // four strokes, a little uneven, dull behind its bonnet
                self.hum[0] = (self.hum[0] + (21.0 + 5.5 * speed) / RATE).fract(); let beat = (self.hum[0] * TAU).sin() + 0.6 * (self.hum[0] * TAU * 2.0 + 0.7).sin() + 0.35 * (self.hum[0] * TAU * 4.0).sin() + 0.5 * a;
                self.hum[1] += (beat - self.hum[1]) * 0.02; self.hum[2] += (self.hum[1] - self.hum[2]) * 0.05; for (e, m) in ears.iter_mut().zip(motor) { *e += self.hum[2] * m; }
            }
            if cavern > 0.001 { let hum = cavern * 0.35 * (0.7 + 0.3 * (t * 0.31).sin()); ears[0] += hum * self.deep[0].of(a, 58.0, 2.5); ears[1] += hum * self.deep[1].of(b, 63.0, 2.5); }
            for d in &mut self.drops {
                d.age += 1.0 / RATE; if d.age < 0.0 { continue; }
                d.phase += d.pitch * (1.0 + 5.0 * d.age) / RATE;
                let v = (d.phase * TAU).sin() * (-d.age / d.long * 5.0).exp() * (d.age * 900.0).min(1.0);
                ears[0] += v * d.ears[0]; ears[1] += v * d.ears[1]; sent += v * d.ears[0] * 0.3;
            }
            self.drops.retain(|d| d.age < d.long);
            for b in &mut self.bells {
                b.age += 1.0 / RATE; if b.age < 0.0 { continue; }
                b.phase += b.pitch / RATE;
                let v = [(1.0, 1.0, 1.0), (2.76, 0.35, 2.2), (5.40, 0.16, 4.5)].iter().map(|(k, much, fades)| (b.phase * k * TAU).sin() * much * (-b.age / b.long * 5.0 * fades).exp()).sum::<f32>() * (b.age * 700.0).min(1.0);
                ears[0] += v * b.ears[0]; ears[1] += v * b.ears[1]; sent += v * b.ears[0] * 0.3;
            }
            self.bells.retain(|b| b.age < b.long);
            if let Some(s) = &mut self.step {
                s.age += 1.0 / RATE;
                // The heel, then the sole.
                let shape = (-(s.age - 0.03).abs() * 55.0).exp() + 0.7 * (-(s.age - 0.13).abs() * 28.0).exp();
                let v = (self.crunch[0].of(a, s.pitch, 1.1) + 0.5 * (1.0 - reef) * self.crunch[1].of(b, s.pitch * 3.1, 1.4)) * shape;
                ears[0] += v * s.ears[0]; ears[1] += v * s.ears[1]; sent += v * s.ears[0] * 0.25;
                if s.age > s.long { self.step = None; }
            }
            // An organ, played softly somewhere above: a chord of four pipes, the next after some seconds, each pipe with its own slow beat.
            if minster > 0.001 {
                const CHORDS: [[f32; 4]; 6] = [[73.42, 146.83, 220.0, 293.66], [58.27, 146.83, 233.08, 293.66], [87.31, 130.81, 220.0, 349.23], [65.41, 130.81, 196.0, 329.63], [49.0, 146.83, 196.0, 293.66], [55.0, 138.59, 220.0, 329.63]];
                let at = t / 7.0; let (n, k) = (at as usize, at.fract()); let over = ((k - 0.86) / 0.14).clamp(0.0, 1.0);
                for (n, much) in [(n, 1.0 - over), (n + 1, over)] { if much > 0.0 { for (i, f) in CHORDS[n % 6].iter().enumerate() {
                    let p = t as f64 * *f as f64; let s = |k: f64| ((p * k).fract() as f32 * TAU).sin(); let beat = 1.0 + 0.12 * (t * (0.7 + 0.23 * i as f32) + i as f32).sin();
                    let v = (s(1.0) + 0.42 * s(2.0) + 0.20 * s(3.0) + 0.10 * s(4.003)) * 0.014 * much * beat * minster; ears[i & 1] += v; ears[1 - (i & 1)] += v * 0.6; sent += v * 0.5;
                } } }
            }
            // An owl, far off in the trees: one long call, a rest, then three that belong together.
            if t > self.next_owl && forest > 0.5 {
                let place = self.random() * TAU; let ears = Self::ears(yaw, [place.sin(), 0.0, place.cos()]).map(|e| e * 0.045); let pitch = 330.0 + 50.0 * self.random();
                for (at, long, high) in [(0.0, 0.75, 1.0), (1.9, 0.16, 0.97), (2.15, 0.20, 1.0), (2.45, 0.95, 1.03)] { self.hoots.push(Heard { age: -at, long, pitch: pitch * high, ears, phase: 0.0 }); }
                self.next_owl = t + 11.0 + 15.0 * self.random();
            }
            for h in &mut self.hoots {
                h.age += 1.0 / RATE; if h.age < 0.0 { continue; }
                let k = h.age / h.long; h.phase += h.pitch * (1.0 + 0.05 * (k * 3.1).sin() + 0.012 * (h.age * 38.0).sin()) / RATE;
                let v = ((h.phase * TAU).sin() + 0.16 * (h.phase * 2.0 * TAU).sin()) * (k * std::f32::consts::PI).sin().max(0.0).powf(0.7);
                ears[0] += v * h.ears[0]; ears[1] += v * h.ears[1]; sent += v * h.ears[0] * 1.2;
            }
            self.hoots.retain(|h| h.age < h.long);
            if t > self.next_raven && canyon > 0.5 {
                let (count, place, pitch) = (2 + (self.random() * 3.0) as usize, self.random() * TAU, 430.0 + 130.0 * self.random());
                let ears = Self::ears(yaw, [place.sin(), 0.0, place.cos()]).map(|e| e * 0.05);
                for n in 0..count { self.ravens.push(Heard { age: -(n as f32) * 0.42, long: 0.27, pitch: pitch * (1.0 - 0.03 * n as f32), ears, phase: 0.0 }); }
                self.next_raven = t + 9.0 + 14.0 * self.random();
            }
            for r in &mut self.ravens {
                r.age += 1.0 / RATE;
                if r.age < 0.0 { continue; }
                let k = r.age / r.long;
                r.phase += r.pitch * (1.0 + 0.25 * (k * 3.14).sin()) / RATE;
                let rough = 0.55 + 0.45 * (r.age * TAU * 68.0).sin();
                let x = ((r.phase.fract() * 2.0 - 1.0) * rough + a * 0.7) * ((k * 12.0).min(1.0) * (1.0 - k)).max(0.0);
                let v = self.throat[0].of(x, 1250.0, 4.0) + 0.7 * self.throat[1].of(x, 2300.0, 5.0);
                ears[0] += v * r.ears[0]; ears[1] += v * r.ears[1]; sent += v * 0.06;
            }
            self.ravens.retain(|r| r.age < r.long);
            // Four walls that send back what they get, duller each time.
            let back: [f32; 4] = std::array::from_fn(|n| self.echo[n][self.at % self.echo[n].len()]);
            let sum = back.iter().sum::<f32>() * 0.5;
            for n in 0..4 {
                self.dull[n] += 0.32 * ((back[n] - sum) * 0.72 + sent - self.dull[n]);
                let i = self.at % self.echo[n].len();
                self.echo[n][i] = self.dull[n];
            }
            self.at += 1;
            ears[0] += back[0] + back[2] * 0.8; ears[1] += back[1] + back[3] * 0.8;
            let start = (t * 0.5).min(1.0);
            for (o, e) in pair.iter_mut().zip(ears) { *o = (e * start * 4.5).tanh(); }
        }
    }
}

#[cfg(target_arch = "wasm64")]
pub use speaker::Speaker;
#[cfg(target_arch = "wasm64")]
mod speaker {
    use super::*;
    #[repr(C)]
    #[derive(Default)]
    struct Status { queued: u32, state: u32, played: u64 }
    extern "C" {
        fn dolly_audio_open(audio: *mut u64) -> i32;
        fn dolly_audio_write(audio: *mut u64, stereo: *const f32, frames: u32) -> i32;
        fn dolly_audio_get_status(audio: *mut u64, status: *mut Status) -> i32;
    }
    /// The page's sound, filled a tenth of a second ahead; none where there is none.
    pub struct Speaker { audio: Vec<u64>, open: bool, pub sound: Sound }
    impl Speaker {
        pub fn new() -> Speaker {
            let mut audio = vec![0u64; 5120]; // dolly_audio: 32,840 bytes
            let open = unsafe { dolly_audio_open(audio.as_mut_ptr()) } == 0;
            Speaker { audio, open, sound: Sound::default() }
        }
        pub fn play(&mut self, eye: V3, yaw: f32, much: [f32; 6]) {
            let mut status = Status::default();
            if !self.open || unsafe { dolly_audio_get_status(self.audio.as_mut_ptr(), &mut status) } != 0 { return; }
            let mut stretch = [0f32; 2048];
            for _ in 0..(5120u32.saturating_sub(status.queued) / 1024) {
                self.sound.fill(&mut stretch, eye, yaw, much);
                if unsafe { dolly_audio_write(self.audio.as_mut_ptr(), stretch.as_ptr(), 1024) } != 0 { break; }
            }
        }
    }
}
