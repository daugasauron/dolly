//! One who walks: a round body that slides along whatever stands in its way, on ground it follows, in steps of its own so that few pictures a second change nothing.
use crate::world::{World, V3};

pub const TALL: f32 = 1.65; // the eye over the ground
pub const PACE: f32 = 3.4; // metres a second; a run is RUN times that
pub const RUN: f32 = 2.4;
const BODY: [(f32, f32); 3] = [(CLIMBS, 0.08), (1.0, 0.29), (1.55, 0.30)]; // how wide one is, so high: the shins brush past what one can climb
const CLIMBS: f32 = 0.6; // the highest step up, and what is no fall down
const SOLID: f32 = 0.02;
const MOMENT: f32 = 1.0 / 120.0;

/// Where one may go at all: so far to each side, from here to there along the way, and up to a gate that is shut.
#[derive(Clone, Copy)]
pub struct Bounds<'a> { pub side: f32, pub ends: [f32; 2], pub shut: Option<&'a crate::gate::Place>, /** Under water one sinks slowly. */ pub dives: bool }

#[derive(Clone, Copy, Default, Debug)]
pub struct Body { pub foot: V3, speed: [f32; 2], falls: f32, eye: f32, rises: f32, /** What one last ran against, how long ago, and to which side one goes along it. */ wall: ([f32; 2], f32, f32) }
impl Body {
    pub fn standing(world: &World, x: f32, high: f32, z: f32) -> Body { let y = world.floor([x, high, z]); Body { foot: [x, y, z], eye: y, ..Default::default() } }
    pub fn eye(&self) -> V3 { [self.foot[0], self.eye + TALL, self.foot[2]] }
    /// The same body, seen from the other side of a gate.
    pub fn moved(&self, to: impl Fn(V3) -> V3, turned: f32) -> Body {
        let (s, c) = turned.sin_cos(); let [x, z] = self.speed; let foot = to(self.foot);
        Body { foot, speed: [c * x + s * z, c * z - s * x], eye: self.eye + foot[1] - self.foot[1], falls: 0.0, rises: self.rises, wall: ([0.0; 2], 1.0, 0.0) }
    }
    /// DT later, going toward WANT metres a second.
    pub fn go(&mut self, world: &World, bounds: &Bounds, want: [f32; 2], dt: f32) {
        let steps = (dt / MOMENT).ceil().max(1.0); let h = dt / steps;
        for _ in 0..steps as u32 {
            let want = self.along(world, want); self.wall.1 += h;
            let soon = 1.0 - (-h * if want == [0.0; 2] { 14.0 } else { 10.0 }).exp();
            for i in 0..2 { self.speed[i] += (want[i] - self.speed[i]) * soon; }
            let from = self.foot; let steep = if self.falls > 0.0 { 0.0 } else { (from[1] - self.eye).abs() }; let on = h * (1.3 - steep / 0.6).clamp(0.0, 1.0); // up and down one is slower, the steeper the more
            let to = [from[0] + self.speed[0] * on, from[1], from[2] + self.speed[1] * on];
            // Wedged in a cleft, one gets out by wherever there is more room for the body; the shins find theirs.
            let room = |p: V3| [1.0, 1.55].map(|high| world.away([p[0], p[1] + high, p[2]])).into_iter().fold(9.0, f32::min);
            self.foot = if room(from) < 0.15 && room(to) > room(from) { to } else { self.kept(world, bounds, to) };
            let under = ground(world, self.foot);
            if under < self.foot[1] - CLIMBS { self.falls = (self.falls + 9.8 * h).min(if bounds.dives { 2.0 } else { 9.0 }); self.foot[1] = (self.foot[1] - self.falls * h).max(under); } else {
                // No step up where the head has no room: the shins go through what is so low.
                self.falls = 0.0; if under < self.foot[1] || world.away([self.foot[0], under + 1.55, self.foot[2]]) > SOLID { self.foot[1] = under; }
            }
            // Whatever led to it: nobody goes into the rock.
            if room(self.foot) < SOLID && room(from) >= SOLID { (self.foot, self.speed) = (from, [0.0; 2]); }
            // The eye comes after the foot without a jerk, as knees and neck let it.
            const STIFF: f32 = 11.0;
            self.rises += (STIFF * STIFF * (self.foot[1] - self.eye) - 2.0 * STIFF * self.rises) * h; self.eye += self.rises * h;
        }
    }
    /// Whoever goes straight at a wall goes along it, to the side where there is more room, instead of standing with nothing but wall to see.
    fn along(&mut self, world: &World, want: [f32; 2]) -> [f32; 2] {
        let ([nx, nz], ago, side) = self.wall; let much = want[0].hypot(want[1]); let into = -(want[0] * nx + want[1] * nz);
        if ago > 0.25 || into < 0.8 * much || much == 0.0 { if ago > 0.25 { self.wall.2 = 0.0; } return want; }
        let along = want[0] * -nz + want[1] * nx;
        let side = if side != 0.0 { side } else if along.abs() > 0.15 * much { along.signum() } else {
            let room = |side: f32| (1..6).map(|k| { let t = 0.4 * k as f32 * side; world.away([self.foot[0] - nz * t + nx * 0.3, self.foot[1] + 1.2, self.foot[2] + nx * t + nz * 0.3]) }).sum::<f32>(); (room(1.0) - room(-1.0)).signum()
        };
        self.wall.2 = side; let on = 0.6 * much * side; [-nz * on - nx * 0.2 * much, nx * on - nz * 0.2 * much]
    }
    /// P where there is room for the body, the speed without what went against that.
    fn kept(&mut self, world: &World, bounds: &Bounds, mut p: V3) -> V3 {
        for _ in 0..4 {
            let mut free = true;
            for (high, wide) in BODY {
                let Some((at, lacks, way)) = touches(world, [p[0], p[1] + high, p[2]], wide) else { continue };
                const E: f32 = 0.1; let slope = |a: usize| { let (mut b, mut c) = (at, at); b[a] += E; c[a] -= E; world.away(b) - world.away(c) };
                let n = [slope(0), slope(2)]; let level = n[0].hypot(n[1]); let n = if level > 0.02 { n.map(|v| v / level) } else { way.map(|v| -v) };
                free = false; let out = lacks * -(way[0] * n[0] + way[1] * n[1]).min(-0.3);
                p[0] += n[0] * out; p[2] += n[1] * out; self.against(n); if high > CLIMBS { (self.wall.0, self.wall.1) = (n, 0.0); }
            }
            if free { break; }
        }
        if p[0].abs() > bounds.side { p[0] = p[0].clamp(-bounds.side, bounds.side); self.speed[0] = 0.0; }
        if p[2] < bounds.ends[0] || p[2] > bounds.ends[1] { p[2] = p[2].clamp(bounds.ends[0], bounds.ends[1]); self.speed[1] = 0.0; }
        if let Some(gate) = bounds.shut { let past = 0.45 - gate.before(p); if past > 0.0 && past < 0.45 { let (s, c) = gate.yaw.sin_cos(); p[0] -= s * past; p[2] -= c * past; self.against([-s, -c]); } }
        p
    }
    fn against(&mut self, n: [f32; 2]) { let into = self.speed[0] * n[0] + self.speed[1] * n[1]; if into < 0.0 { self.speed[0] -= n[0] * into; self.speed[1] -= n[1] * into; } }
}
/// Where something solid comes nearest to P within WIDE, by how much it is too near, and which way it lies. What the field says of free places is no distance:
/// it may be a hand's breadth all through the open, round whatever has a cheap bound. Only where it ends is it to be trusted.
fn touches(world: &World, p: V3, wide: f32) -> Option<(V3, f32, [f32; 2])> {
    const STEEP: f32 = 3.0; // no world's rises faster, so there is nothing nearer than a third of what it says
    if world.away(p) > wide * STEEP { return None; }
    let mut nearest = None; let mut far = wide;
    for k in 0..12 {
        let (s, c) = (k as f32 * std::f32::consts::TAU / 12.0).sin_cos(); let mut t = 0.0;
        while t <= far { let q = [p[0] + s * t, p[1], p[2] + c * t]; let near = world.away(q); if near < SOLID { if t < far { far = t; nearest = Some((q, wide - t, [s, c])); } break; } t += (near / STEEP).max(0.035); }
    }
    nearest
}
/// How high one stands at P, coming from as high as P says, or nothing where there is no room or a step too high; one may fall.
pub fn free(world: &World, p: V3) -> Option<f32> {
    let under = ground(world, p); if world.away([p[0], p[1] + CLIMBS, p[2]]) < SOLID { return None; }
    BODY.iter().all(|(high, wide)| touches(world, [p[0], under + high, p[2]], *wide).is_none()).then_some(under)
}
/// The ground a foot at P finds: no higher than it can step.
fn ground(world: &World, p: V3) -> f32 { let from = [p[0], p[1] + CLIMBS, p[2]]; if world.away(from) < SOLID { p[1] } else { world.floor(from) } }

/// Even steps out of uneven ones: a picture comes a little early or late, what is seen in it must not. Behind by a part of a picture at most.
#[derive(Default)]
pub struct Even { step: f32, owed: f32 }
impl Even {
    pub fn step(&mut self, lapse: f32) -> f32 {
        self.owed += lapse;
        if self.step == 0.0 || lapse > self.step * 2.5 { if self.step == 0.0 { self.step = lapse; } return std::mem::take(&mut self.owed); }
        self.step += (lapse - self.step) * 0.08;
        let step = (self.step + (self.owed - self.step) * 0.15).max(0.0); self.owed -= step; step
    }
}
