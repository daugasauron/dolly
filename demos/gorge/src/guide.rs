//! The walk that goes by itself, from the first picture on: along the way through each world and its gate, until somebody takes over, and again once he has let go of everything.
use crate::render::{Site, WORLDS};
use crate::walk::{free, Body, PACE};
use crate::world::{World, V3};
use std::cmp::Reverse;
use std::collections::{BinaryHeap, HashMap, VecDeque};

const RESTS: f32 = 20.0; // seconds without a key, a finger or the mouse until it goes on
const LOOKS: f32 = 3.0; // and how long it leaves the look to one who only looked round
const CELL: f32 = 0.4;
/// What somebody did since the last picture.
#[derive(Default)]
pub struct Did { /** Walked, took the mouse or put a finger down. */ pub took: bool, pub looked: bool, /** Escape: the mouse is let go. */ pub let_go: bool, /** The key that ends it and begins it. */ pub key: bool }

pub struct Guide {
    pub on: bool, taken: bool, /** Seconds since somebody did something, and since he looked round. */ rests: f32, looks: f32,
    ways: [Vec<V3>; WORLDS.len()], /** How fast it goes, of a walk. */ stride: f32, turns: [f32; 2],
    /** For how long it has not come on, and from where that is reckoned. */ stood: f32, from: V3, /** Round what stands in the way; how often that was sought without coming on, and how long ago. */ round: VecDeque<[f32; 2]>, sought: usize, ago: f32,
}
impl Guide {
    pub fn new(on: bool) -> Guide { Guide { on, taken: false, rests: 0.0, looks: LOOKS, ways: Default::default(), stride: 0.0, turns: [0.0; 2], stood: 0.0, from: [0.0; 3], round: VecDeque::new(), sought: 0, ago: 0.0 } }
    pub fn goes(&self) -> bool { self.on && !self.taken }
    /// Who has the walk from this picture on.
    pub fn heeds(&mut self, did: Did, dt: f32) {
        self.looks = if did.looked { 0.0 } else { self.looks + dt }; self.rests = if did.took || did.looked { 0.0 } else { self.rests + dt };
        let went = self.goes();
        if did.key { (self.on, self.taken) = (!went, false); } else if did.took { self.taken = true; } else if did.let_go || self.rests > RESTS { self.taken = false; }
        if !self.goes() || !went { (self.stride, self.turns, self.stood) = (0.0, [0.0; 2], 0.0); self.round.clear(); }
    }
    /// A few more metres of the way through world AT, before one is there: all at once it would take a picture's time. Whether it is whole.
    pub fn learns(&mut self, at: usize, world: &World, site: &Site, metres: usize) -> bool { crate::gate::longer(&mut self.ways[at], world, site, metres) }
    pub fn anew(&mut self) { self.round.clear(); (self.stood, self.sought) = (0.0, 0); }
    /// Where it goes in world AT, in metres a second, and how far it turns, right and up. TILL is how far the gate is where it is still shut; BARS says whether something that moves stands there.
    pub fn leads(&mut self, at: usize, world: &World, site: &Site, body: &Body, look: [f32; 2], till: Option<f32>, bars: impl Fn(V3) -> bool, dt: f32) -> ([f32; 2], [f32; 2]) {
        while !self.learns(at, world, site, 999) {}
        let way = &self.ways[at]; let [x, y, z] = body.foot; let along = |z: f32| { let z = z.clamp(0.0, way.len() as f32 - 1.01); let (i, f) = (z as usize, z.fract()); let p: V3 = std::array::from_fn(|a| way[i][a] * (1.0 - f) + way[i + 1][a] * f); p };
        if (x - self.from[0]).hypot(z - self.from[2]) > 0.15 { if self.stood == 0.0 { self.sought = 0; } (self.from, self.stood) = (body.foot, 0.0); } else if self.stride > 0.3 { self.stood += dt; }
        let here = along(z); let off = (here[0] - x).abs() > 1.5 || (here[1] - crate::walk::TALL - y).abs() > 1.2;
        // Off the way, or held up by something: round it, as far as the way again. Wedged where that leads nowhere: first a step to where there is room.
        self.ago += dt; let held = self.stood > 0.25;
        if held || self.round.is_empty() && off && (self.stride == 0.0 || self.ago > 4.0) {
            self.round = round(world, site, body.foot, along, bars); (self.stood, self.ago) = (0.0, 0.0);
            if off && self.round.is_empty() { let p = along(z - 8.0); self.round.push_back([p[0], z - 8.0]); } // on top of something: back, and down from it
            if held && self.sought > 0 {
                let mut sides: Vec<_> = (0..8).map(|k| { let (s, c) = (k as f32 * 0.7854).sin_cos(); let p = [x + s * 0.8, z + c * 0.8]; (world.away([(x + p[0]) / 2.0, y + 1.0, (z + p[1]) / 2.0]).min(world.away([p[0], y + 1.0, p[1]])), p) }).collect();
                sides.sort_by(|a, b| b.0.total_cmp(&a.0)); self.round.push_front(sides[(self.sought - 1) % 8].1);
            }
            if held { self.sought += 1; }
        }
        while self.round.front().is_some_and(|p| (p[0] - x).hypot(p[1] - z) < 0.45) { self.round.pop_front(); }
        let to = self.round.front().copied().unwrap_or_else(|| { let p = along(z + 2.5); [p[0], p[2]] });
        let (dx, dz) = (to[0] - x, to[1] - z); let far = dx.hypot(dz).max(0.01);
        // It looks where it goes, or at what there is to see; one who has just looked round himself is left to it.
        let sees = if z > site.gaze_from && z < site.walk[1] - 2.0 { site.gaze } else { let p = along(z + 7.0); [p[0], p[1] + 1.0, p[2]] }; let sees = if self.round.is_empty() { sees } else { [x + dx * 7.0 / far, y + crate::walk::TALL, z + dz * 7.0 / far] };
        let eye = body.eye(); let [ex, ey, ez]: V3 = std::array::from_fn(|i| sees[i] - eye[i]); use std::f32::consts::{PI, TAU};
        let lacks = [(ex.atan2(ez) - look[0] + PI).rem_euclid(TAU) - PI, ey.atan2(ex.hypot(ez)).clamp(-0.5, 0.5) - look[1]];
        let watched = self.looks >= LOOKS; const QUICK: f32 = 1.2;
        for i in 0..2 { self.turns[i] = if watched { self.turns[i] + (QUICK * QUICK * lacks[i] - 2.0 * QUICK * self.turns[i]) * dt.min(0.1) } else { 0.0 }; }
        // It sets out once it sees where to, and comes slowly to a gate that is still shut.
        let ahead = if watched { (dx * look[0].sin() + dz * look[0].cos()) / far } else { 1.0 }; let much = if self.stride == 0.0 && ahead < 0.3 { 0.0 } else { 1.0 };
        let much = much * till.map_or(1.0, |t| ((t - 1.0) / 25.0).clamp(0.0, 1.0));
        self.stride += (much - self.stride).clamp(-1.5 * dt, 0.8 * dt); if much == 0.0 && self.stride < 0.01 { self.stood = 0.0; }
        ([dx / far * PACE * self.stride, dz / far * PACE * self.stride], self.turns.map(|t| t * dt))
    }
}
/// From P over ground one can walk to the way, a metre and more ahead: cell by cell, those first that promise the shortest; or nothing.
fn round(world: &World, site: &Site, p: V3, along: impl Fn(f32) -> V3, bars: impl Fn(V3) -> bool) -> VecDeque<[f32; 2]> {
    let start = (0i32, 0i32); let mut came: HashMap<(i32, i32), (i32, i32)> = HashMap::from([(start, start)]); 
    let place = |c: (i32, i32)| [p[0] + c.0 as f32 * CELL, p[2] + c.1 as f32 * CELL]; let side = (site.aside as f32 * 0.1).min(26.0);
    let gate = site.gate.map_or(site.walk[1], |g| g.1.at[2]); let on = (p[2] + 1.2).min(gate - 1.5);
    let goal = along(on); let far = |c: (i32, i32)| { let [x, z] = place(c); (x - goal[0]).hypot((on - z).max(0.0)) };
    let mut next = BinaryHeap::from([(Reverse(0i32), start, 0i32, p[1].to_bits())]); // by what a way through it comes to, in centimetres
    while let Some((_, c, gone, high)) = next.pop() { let high = f32::from_bits(high);
        let [x, z] = place(c); let way = along(z);
        if z > on && (way[0] - x).abs() < 0.6 && (way[1] - crate::walk::TALL - high).abs() < 0.8 {
            let mut path = VecDeque::new(); let mut c = c; while c != start { path.push_front(place(c)); c = came[&c]; } return path;
        }
        if came.len() > 12000 { break; }
        for (a, b) in [(0, 1), (1, 0), (-1, 0), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)] {
            let to = (c.0 + a, c.1 + b); if came.contains_key(&to) { continue; }
            let [x, z] = place(to); if x.abs() > side || z < site.walk[0] - 4.0 || z > gate + 0.5 { continue; }
            let half = [x - a as f32 * CELL * 0.5, high, z - b as f32 * CELL * 0.5]; let Some(high) = free(world, half) else { continue };
            if let Some(high) = free(world, [x, high, z]).filter(|high| !bars([x, *high, z])) { came.insert(to, c); let gone = gone + if a != 0 && b != 0 { 57 } else { 40 }; next.push((Reverse(gone + (far(to) * 100.0) as i32), to, gone, high.to_bits())); }
        }
    }
    VecDeque::new()
}
