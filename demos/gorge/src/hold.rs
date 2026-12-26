//! The hand: it takes hold of a point of the world, the card feels which numbers of the world's source put the rock there, and as the hand moves
//! the number is worked out that brings the rock along. Meanwhile a small world is made whole for every step, in one go; the full one follows when the hand lets go.
use crate::laws::{IN_JOB, Laws, ROWS};
use crate::render::{B, Kept, Pass, Settings, Sources, View};
use crate::world::{V3, World};
use std::sync::{Arc, atomic::{AtomicBool, Ordering}};
use wgpu::*;

const CHANGES: [f32; 6] = [-0.20, -0.04, -0.004, 0.004, 0.04, 0.20]; // as feel.wgsl tries them
const TRIED: usize = 256;
const ROOM: f32 = 0.35; // metres of air about the eye

#[derive(Clone)]
pub struct Grip { pub far: f32, pub at: V3, /** Which way the rock faces there. */ pub up: V3, /** The numbers that move this place, the strongest first. */ pub which: Vec<usize>, /** How many metres each moves it, by one. */ pub metres: Vec<f32>, pub pick: usize, pub was: f32, /** Where the hand last had the rock, and with which number. */ met: (V3, f32), tried: usize, /** How much air the field says is about who holds it: as it took hold, and now. */ pub air: [f32; 2] }
/// What lies before one who only looks: asked without waiting, first where it is and then which numbers put it there.
struct Sight { eye: V3, way: V3, met: Option<(f32, V3)>, /** None as long as the card has not said it. */ grip: Option<Option<Grip>> }
pub struct Hold {
    feel: Pass, ask: Buffer, told: Buffer, read: Buffer, /** Set once the card has answered; how many answers. */ asked: Option<(Arc<AtomicBool>, usize)>, /** In how many pictures the answer is fetched. */ fetched_in: u32, sight: Option<Sight>, pub laws: Laws,
    worlds: [World; 2], views: [Vec<View>; 2], shown: Option<usize>, /** Which is being made, its next part, and its numbers. */ making: Option<(usize, usize, Vec<f32>)>, pub grip: Option<Grip>, /** The number last asked about, between which values and for a hand where; how often the hand went on and the number did not. */ pulling: Option<(usize, [f32; 2], V3)>, stuck: u32, /** Numbers as they were, to go back to. */ past: Vec<(usize, f32)>,
}
/// How many metres the rock moves for a change of the whole number.
fn slope(d: &[f32]) -> f32 { (d[3] - d[2]) / (CHANGES[3] - CHANGES[2]) }
fn along(eye: V3, way: V3, far: f32) -> V3 { std::array::from_fn(|i| eye[i] + way[i] * far) }
fn same(s: &Sight, eye: V3, way: V3) -> bool { (0..3).all(|i| (s.eye[i] - eye[i]).abs() < 0.03 && (s.way[i] - way[i]).abs() < 0.006) }
impl Grip {
    /// Where a hand wants the rock that has gone so far to the RIGHT and DOWN since it took hold. Down is toward one who stands at EYE: along his gaze where the rock faces him, straight out of a wall he sees from the side, and just down where it is a floor or a roof.
    pub fn wants(&self, eye: V3, side: V3, [right, down]: [f32; 2]) -> V3 {
        let to: V3 = std::array::from_fn(|i| (eye[i] - self.at[i]) / self.far); let dot = |a: V3, b: V3| (0..3).map(|i| a[i] * b[i]).sum::<f32>(); let far = self.far.max(3.0); let faces = dot(to, self.up);
        if self.up[1].abs() > 0.75 { return std::array::from_fn(|i| self.at[i] + side[i] * right * far * 1.5 + if i == 1 { down * far * if self.up[1] > 0.0 { 0.5 } else { -1.0 } } else { 0.0 }); }
        let near = |all: f32| if down > 0.0 { all * (1.0 - (-2.0 * down).exp()) } else { all.max(3.0) * 1.5 * down };
        if faces > 0.5 { return std::array::from_fn(|i| self.at[i] + side[i] * right * far * 1.5 + to[i] * near(self.far) * [1.0, 0.3, 1.0][i]); }
        let out = near(faces.max(0.0) * self.far) + right * far * 1.5 * dot(side, self.up); std::array::from_fn(|i| self.at[i] + self.up[i] * out * [1.0, 0.0, 1.0][i])
    }
}
/// The program that asks a world's field, made with the world's others: one of its own would stop the picture later.
pub struct Feeler { feel: Pass, ask: Buffer, told: Buffer, read: Buffer }
impl Feeler {
    pub fn new(device: &Device, sources: &Sources) -> Feeler {
        let make = |size: u64, usage| device.create_buffer(&BufferDescriptor { label: None, size, usage, mapped_at_creation: false });
        let ask = make(IN_JOB + ROWS as u64 * 16, BufferUsages::UNIFORM | BufferUsages::COPY_DST);
        let size = (sources.laws.all.len() * CHANGES.len() * 5 * 4).max(TRIED * 8) as u64;
        let (told, read) = (make(size, BufferUsages::STORAGE | BufferUsages::COPY_SRC), make(size, BufferUsages::MAP_READ | BufferUsages::COPY_DST));
        let module = device.create_shader_module(ShaderModuleDescriptor { label: Some("feel"), source: ShaderSource::Wgsl(sources.bare(crate::laws::Reader::Feeler, include_str!("wgsl/feel.wgsl")).into()) });
        let feel = Pass::new(device, &module, "feel", &[(0, B::Uniform, ask.as_entire_binding()), (1, B::Write, told.as_entire_binding())]);
        Feeler { feel, ask, told, read }
    }
}
impl Hold {
    pub fn new(device: &Device, settings: &Settings, sources: &Sources, kept: &Kept, Feeler { feel, ask, told, read }: Feeler) -> Hold {
        let few = if settings.cell > 0.05 { 4 } else { 1 };
        let small = Settings { clusters: 60_000 / few, vertices: 4_500_000 / few, quads: 3_600_000 / few, probe: 10.24, ..*settings };
        let worlds = [0, 1].map(|_| { let mut w = World::new(device, &small, sources, &mut kept.programs()); w.hand = true; w });
        Hold { feel, ask, told, read, asked: None, fetched_in: 0, sight: None, laws: sources.laws.clone(), worlds, views: [vec![], vec![]], shown: None, making: None, grip: None, pulling: None, stuck: 0, past: vec![] }
    }
    pub fn shown(&self) -> Option<(&Vec<View>, &World)> { self.shown.map(|n| (&self.views[n], &self.worlds[n])) }
    pub fn worlds(&self) -> &[World; 2] { &self.worlds }
    /// How they are seen in a picture of another size; how they were seen before.
    pub fn seen_by(&mut self, views: [Vec<View>; 2]) -> [Vec<View>; 2] { std::mem::replace(&mut self.views, views) }
    pub fn blind(&self) -> bool { self.views[0].is_empty() }

    fn ask(&mut self, device: &Device, queue: &Queue, eye: V3, way: V3, what: u32, which: u32, [low, high]: [f32; 2], rest: [V3; 4], count: usize) {
        while self.asked.is_some() { self.answer(device, true); }
        let mut told = vec![eye[0], eye[1], eye[2], 0.0, way[0], way[1], way[2], 60.0, f32::from_bits(what), f32::from_bits(which), low, high]; for p in rest { told.extend([p[0], p[1], p[2], 0.0]); }
        queue.write_buffer(&self.ask, 0, bytemuck::cast_slice(&told));
        queue.write_buffer(&self.ask, IN_JOB, bytemuck::cast_slice(&self.laws.numbers()));
        let mut e = device.create_command_encoder(&Default::default());
        self.feel.run(&mut e.begin_compute_pass(&Default::default()), (count as u32).div_ceil(64), 1, 1);
        e.copy_buffer_to_buffer(&self.told, 0, &self.read, 0, count as u64 * 4);
        queue.submit([e.finish()]);
        self.asked = Some((Arc::new(AtomicBool::new(false)), count)); self.fetched_in = crate::render::DONE_AFTER;
    }
    /// One more picture is on its way.
    pub fn drawn(&mut self) { if self.fetched_in > 0 { self.fetched_in -= 1; if self.fetched_in == 0 { self.fetch(); } } }
    fn fetch(&mut self) { self.fetched_in = 0; if let Some((done, _)) = &self.asked { let done = done.clone(); self.read.slice(..).map_async(MapMode::Read, move |_| done.store(true, Ordering::Release)); } }
    /// What the card says to the last question, if it has said it or one WAITS.
    fn answer(&mut self, device: &Device, waits: bool) -> Option<Vec<f32>> {
        self.asked.as_ref()?; if self.fetched_in > 0 { if !waits { return None; } self.fetch(); }
        let (done, count) = self.asked.as_ref()?; let _ = device.poll(if waits { PollType::wait_indefinitely() } else { PollType::Poll });
        if !waits && !done.load(Ordering::Acquire) { return None; }
        let count = *count; self.asked = None; let Ok(range) = self.read.slice(..).get_mapped_range() else { return Some(vec![-1.0; count]) };
        let all = range[..count * 4].chunks_exact(4).map(bytemuck::pod_read_unaligned).collect(); drop(range); self.read.unmap(); Some(all)
    }
    fn points(&mut self, device: &Device, queue: &Queue, eye: V3, way: V3) { self.ask(device, queue, eye, way, 0, 0, [0.0; 2], [[0.0; 3]; 4], 4); }
    fn met(told: &[f32]) -> Option<(f32, V3)> { let n = [told[1], told[2], told[3]]; let long = n.iter().map(|v| v * v).sum::<f32>().sqrt().max(1e-6); (told[0] >= 0.0).then(|| (told[0], n.map(|v| v / long))) }
    fn weighs(&mut self, device: &Device, queue: &Queue, at: V3, way: V3) {
        let rest = [[0.0, 0.0, -9.0], [0.0, 0.0, 9.0], [0.0, 2.0, 25.0], [0.0, 2.0, -25.0]].map(|a: V3| std::array::from_fn(|i| at[i] + a[i])); let count = self.laws.all.len();
        self.ask(device, queue, at, way, 1, count as u32, [0.0; 2], rest, count * CHANGES.len() * 5);
    }
    fn chosen(&self, told: &[f32], (far, mut up): (f32, V3), at: V3, way: V3) -> Option<Grip> {
        let (f, others) = told.split_at(self.laws.all.len() * CHANGES.len());
        // The best to pull at moves the rock evenly: twice the change, twice the way.
        let mut found: Vec<(f32, usize)> = f.chunks_exact(CHANGES.len()).enumerate().filter_map(|(n, d)| {
            let slope = slope(d); let here = (d[2] + d[3]) * 0.5;
            let bent = (0..6).filter(|&i| (slope * CHANGES[i]).abs() < 0.8).map(|i| (d[i] - here - slope * CHANGES[i]).abs() / (slope * CHANGES[i]).abs().max(0.02)).fold(0.0, f32::max);
            (slope.abs() > 0.25).then(|| (slope.abs().min(12.0) / (1.0 + 4.0 * bent), n)) // less is not worth a pull
        }).collect();
        // Better one that moves the rest of the land no more than what is held: else the whole world slides away under a hand's width.
        for (score, n) in &mut found {
            let here = slope(&f[*n * CHANGES.len()..]).abs(); let rest = others.chunks_exact(f.len()).map(|d| slope(&d[*n * CHANGES.len()..]).abs()).sum::<f32>() / 4.0;
            *score /= 1.0 + (rest / here - 1.2).max(0.0); if self.laws.all[*n].wave { *score *= 0.05; } if self.laws.all[*n].named { *score *= 1e3; } // what has a name comes first
        }
        // The underside of a ledge stays where it is when its wall comes nearer: what has a name and moves the rock before it is meant all the same, and comes along the gaze.
        let before = |n: usize| slope(&others[(way[2] < 0.0) as usize * f.len()..][n * CHANGES.len()..][..CHANGES.len()]);
        let mut under = false;
        if up[1] < -0.5 && !found.iter().any(|f| self.laws.all[f.1].named) {
            if let Some(n) = (0..self.laws.all.len()).filter(|&n| self.laws.all[n].named && !self.laws.all[n].wave && before(n).abs() > 5.0).max_by(|&a, &b| before(a).abs().total_cmp(&before(b).abs())) { found.push((f32::MAX, n)); up = way.map(|w| -w); under = true; }
        }
        found.sort_by(|a, b| b.0.total_cmp(&a.0)); found.truncate(6);
        let which: Vec<usize> = found.iter().map(|f| f.1).collect(); let was = self.laws.all[*which.first()?].now;
        let metres = which.iter().enumerate().map(|(i, &n)| if under && i == 0 { before(n) } else { slope(&f[n * CHANGES.len()..]) } / self.laws.all[n].now).collect();
        Some(Grip { far, at, up, which, metres, pick: 0, was, met: (at, was), tried: 0, air: [0.0; 2] })
    }
    /// Looks along WAY from EYE once one has held still there, a step a frame, and waits for nothing. What one would take hold of, once it is known.
    pub fn look(&mut self, device: &Device, queue: &Queue, eye: V3, way: V3) -> Option<&Grip> {
        if self.sight.as_ref().is_none_or(|s| !same(s, eye, way)) { if self.asked.is_some() { self.answer(device, false); } if self.asked.is_none() { self.sight = Some(Sight { eye, way, met: None, grip: None }); self.points(device, queue, eye, way); } return None; }
        if self.sight.as_ref()?.grip.is_none() { if let Some(told) = self.answer(device, false) {
            let mut s = self.sight.take()?;
            match s.met { None => match Self::met(&told) { None => s.grip = Some(None), Some(m) => { s.met = Some(m); self.weighs(device, queue, along(eye, way, m.0), way); } }, Some(m) => s.grip = Some(self.chosen(&told, m, along(s.eye, s.way, m.0), way)) }
            self.sight = Some(s);
        } }
        self.sight.as_ref()?.grip.as_ref()?.as_ref()
    }
    /// Whether there is anything to take hold of along WAY from EYE, once `look` knows it.
    pub fn sees(&self, eye: V3, way: V3) -> Option<bool> { Some(self.sight.as_ref().filter(|s| same(s, eye, way))?.grip.as_ref()?.is_some()) }
    /// Takes hold of what lies along WAY from EYE.
    pub fn grasp(&mut self, device: &Device, queue: &Queue, eye: V3, way: V3) -> bool {
        if let Some(g) = self.sight.take().filter(|s| same(s, eye, way)).and_then(|s| s.grip) { self.grip = g; return self.grip.is_some(); }
        self.points(device, queue, eye, way); let Some(m) = self.answer(device, true).and_then(|t| Self::met(&t)) else { return false };
        let at = along(eye, way, m.0); self.weighs(device, queue, at, way); let told = self.answer(device, true).unwrap();
        self.grip = self.chosen(&told, m, at, way); self.grip.is_some()
    }
    /// Another of the numbers that move this place; the one before is again what it was.
    pub fn turn(&mut self, by: i32) { if let Some(g) = &mut self.grip { self.laws.all[g.which[g.pick]].now = g.was; g.pick = (g.pick as i32 + by).rem_euclid(g.which.len() as i32) as usize; g.was = self.laws.all[g.which[g.pick]].now; g.met = (g.at, g.was); } }
    /// The rock is to reach TO, but not to close over who stands at EYE: what its number must be for that, asked in one picture and known in one of the next. Whether it is another one than before.
    pub fn pull(&mut self, device: &Device, queue: &Queue, to: V3, eye: V3) -> bool {
        self.sight = None; if self.pulling.is_none() && self.asked.is_some() && self.answer(device, false).is_none() { return false; } let Some(g) = &self.grip else { return false }; let n = g.which[g.pick]; let now = self.laws.all[n].now; let was = g.was; let far = g.far; let (met, up) = (g.met, g.up); let gone = (0..3).map(|i| (to[i] - g.at[i]).powi(2)).sum::<f32>().sqrt();
        // As far as it goes, but no further at once than one can follow: a wall comes along, and a street of houses is seen to close up.
        let (least, most) = (was.abs() * 0.2, was.abs() * 8.0); let metres = g.metres[g.pick]; let step = (was.abs().max(now.abs()) * 0.15).min((0.6 + g.far * 0.06) / metres.abs().max(1e-3));
        let range = [(now.abs() - step).max(least).min(now.abs()), (now.abs() + step).min(most).max(now.abs())].map(|v| v.copysign(was));
        let told = if self.pulling.is_some() { let Some(told) = self.answer(device, false) else { return false }; Some(told) } else { None };
        let asked = self.pulling.take(); self.ask(device, queue, to, eye, 2, n as u32, range, [[0.0; 3]; 4], TRIED * 2); self.pulling = Some((n, range, to));
        let (Some(told), Some((m, range, to))) = (told, asked) else { return false }; if m != n { return false; } let (d, free) = told.split_at(TRIED);
        // Who stands closer to the rock already keeps what he has.
        let has = ((now - range[0]) / (range[1] - range[0]) * (TRIED - 1) as f32).clamp(0.0, (TRIED - 1) as f32) as usize; let room = ROOM.min(free[has] - 0.02).max(free[has].min(0.12)); // never closer than a hand
        let value = |i: f32| range[0] + (range[1] - range[0]) * i / (TRIED - 1) as f32;
        // How far the hand went out of the rock since it last had it says what the number must be, whatever lies between: a quick hand is beyond the rock's face at once, in the next hollow.
        let went = (0..3).map(|i| (to[i] - met.0[i]) * up[i]).sum::<f32>(); let meant = met.1 - went / metres; let close = 0.6 / metres.abs() + 0.25 * (meant - met.1).abs();
        let crossing = (1..TRIED).filter(|&i| (d[i - 1] < 0.0) != (d[i] < 0.0) && (d[i] > d[i - 1]) == (metres > 0.0) && free[i - 1].min(free[i]) > room).map(|i| value(i as f32 - 1.0 + d[i - 1] / (d[i - 1] - d[i]))).filter(|v| (v - meant).abs() < close).min_by(|a, b| (a - meant).abs().total_cmp(&(b - meant).abs()));
        // Where the rock's face is not found it goes on toward that number, as far as there is air for the eye.
        let index = |v: f32| (v - range[0]) / (range[1] - range[0]) * (TRIED - 1) as f32; let goal = index(meant).clamp(0.0, (TRIED - 1) as f32).round() as usize;
        let last = if goal >= has { (has + 1..=goal).take_while(|&i| free[i] > room).last() } else { (goal..has).rev().take_while(|&i| free[i] > room).last() };
        let new = crossing.unwrap_or_else(|| last.map_or(now, |i| value(i as f32))); if let (Some(v), Some(g)) = (crossing, &mut self.grip) { g.met = (to, v); }
        let at = ((new - range[0]) / (range[1] - range[0]) * (TRIED - 1) as f32).clamp(0.0, (TRIED - 1) as f32) as usize; let air = [free[has], free[at]];
        if let Some(g) = &mut self.grip { if g.air[0] == 0.0 { g.air[0] = air[0]; } g.air[1] = air[1]; }
        let moved = (new - now).abs() > was.abs() * 1e-4; self.laws.all[n].now = new;
        // A number that cannot follow the hand at all gives way to the next.
        if moved || now != was || gone < 0.4 + far * 0.05 { self.stuck = 0; } else { self.stuck += 1; }
        if self.stuck > 6 { self.stuck = 0; if let Some(g) = self.grip.as_mut().filter(|g| g.tried < g.which.len()) { g.tried += 1; self.turn(1); } }
        moved
    }
    /// The small world that is not seen is made with the numbers as they are, round where one STANDS.
    pub fn begin(&mut self, queue: &Queue, stands: V3, rough: bool) { let next = self.shown.map_or(0, |n| 1 - n); let numbers = self.laws.numbers();
        // Finest round what is held, while who holds it still stands within the next ring.
        let stands = self.grip.as_ref().map_or(stands, |g| { let part = ((g.far - 6.0) / g.far).clamp(0.0, 20.0 / g.far); std::array::from_fn(|i| stands[i] + (g.at[i] - stands[i]) * part) }); self.worlds[next].rough = rough; self.worlds[next].begin(queue, stands, &numbers); self.making = Some((next, 0, numbers)); }
    /// The one that is seen was made for a hand that moves.
    pub fn rough(&self) -> bool { self.shown.is_some_and(|n| self.worlds[n].rough) }
    /// What is being made is wanted no more.
    pub fn leave(&mut self) { self.making = None; }
    pub fn part(&self) -> Option<usize> { self.making.as_ref().map(|m| m.1) }
    pub fn making(&self) -> bool { self.making.is_some() }
    /// Its next part; after the last it is the one shown, and here are its numbers.
    pub fn make(&mut self, device: &Device, queue: &Queue) -> Option<Vec<f32>> {
        let (next, part, _) = self.making.as_mut()?; self.worlds[*next].part_of_it(device, queue, *part); *part += 1;
        if *part < crate::world::PARTS[self.worlds[*next].rough as usize].len() { return None; }
        let (next, _, numbers) = self.making.take()?; self.shown = Some(next); Some(numbers)
    }
    pub fn let_go(&mut self) -> Option<usize> { (self.pulling, self.stuck) = (None, 0); let g = self.grip.take()?; let n = g.which[g.pick]; (self.laws.all[n].now != g.was).then(|| { self.past.push((n, g.was)); self.laws.all[n].before = g.was; n }) }
    /// The last change is taken back.
    pub fn back(&mut self) -> bool { let Some((n, was)) = self.past.pop() else { return false }; self.sight = None; self.laws.all[n].now = was; true }
    /// The full world is there again.
    pub fn rest(&mut self) { self.shown = None; }
}
