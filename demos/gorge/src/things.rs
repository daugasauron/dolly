//! What stands and walks about in a world, as its file places it.
use crate::world::V3;

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Thing { pub at: V3, pub shape: u32, pub half: V3, pub round: f32, pub turn: [f32; 4], pub colour: V3, pub glow: f32, pub rough: f32, pub mirror: f32, pub look: u32, pub gait: f32 }
pub const MOST: usize = 16384;
pub const LIGHTS: usize = 18;
pub const PRINTS: usize = 128; // of the eye's own feet, the oldest given up
pub const PEOPLE: usize = 24; // whose feet touch the ground: their contact with it and what it mirrors of them

const SHAPES: [&str; 8] = ["ball", "block", "pill", "drum", "cone", "ring", "person", "umbrella"];
const COLOURS: [(&str, V3); 11] = [("red", [0.65, 0.03, 0.03]), ("orange", [1.0, 0.45, 0.12]), ("yellow", [0.9, 0.7, 0.1]), ("green", [0.08, 0.45, 0.12]), ("blue", [0.08, 0.2, 0.75]), ("violet", [0.4, 0.12, 0.7]),
    ("white", [0.8, 0.8, 0.8]), ("grey", [0.3, 0.3, 0.3]), ("black", [0.02, 0.02, 0.02]), ("brown", [0.28, 0.15, 0.07]), ("gold", [0.95, 0.72, 0.35])];

/// The turn by YAW about what is up.
fn yawed(yaw: f32) -> [f32; 4] { [0.0, (yaw * 0.5).sin(), 0.0, (yaw * 0.5).cos()] }
/// A straight round bar from A to B.
fn bar(a: V3, b: V3, thick: f32, like: Thing) -> Thing {
    let d: V3 = std::array::from_fn(|i| b[i] - a[i]); let long = (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt().max(1e-4); let u = d.map(|v| v / long);
    let q = if u[1] < -0.9999 { [1.0, 0.0, 0.0, 0.0] } else { let w = 1.0 + u[1]; let l = (w * w + u[2] * u[2] + u[0] * u[0]).sqrt(); [u[2] / l, 0.0, -u[0] / l, w / l] };
    Thing { at: std::array::from_fn(|i| (a[i] + b[i]) * 0.5), shape: 2, half: [thick, long * 0.5 + thick, thick], turn: q, ..like }
}
/// What lines of text place, one thing each; WAY tells the middle of the way and its ground at so many metres along it, GROUND how high one stands under a place.
pub fn told(text: &str, way: &dyn Fn(f32) -> V3, ground: &dyn Fn(V3) -> f32) -> Vec<Thing> {
    let mut all = vec![];
    for line in text.lines() { one(&line.split_whitespace().collect::<Vec<_>>(), way, ground, &mut all).unwrap_or_else(|| panic!("a thing nobody knows: {line}")); }
    all
}
fn one(words: &[&str], way: &dyn Fn(f32) -> V3, ground: &dyn Fn(V3) -> f32, all: &mut Vec<Thing>) -> Option<()> {
    let name = words[0];
    let number = |i: usize| words.get(i).and_then(|w| w.parse::<f32>().ok()).filter(|n| n.is_finite());
    let (mut at, stands, mut i) = if words.get(1) == Some(&"on") { let w = way(number(2)?); let p = [w[0] + number(3)?, w[1] + 1.2, w[2]]; ([p[0], ground(p), p[2]], true, 4) }
        else { ([number(1)?, number(2)?, number(3)?], false, 4) };
    let plain = Thing { turn: [0.0, 0.0, 0.0, 1.0], rough: 0.6, mirror: 0.04, colour: [0.5; 3], half: [0.25; 3], ..Default::default() };
    let mut t = match name {
        "rod" => Thing { half: [0.02; 3], colour: [0.05; 3], rough: 0.4, mirror: 0.1, ..plain },
        "bicycle" => Thing { half: [0.3, 0.52, 0.9], colour: [0.03, 0.05, 0.045], rough: 0.35, mirror: 0.12, ..plain },
        "person" => Thing { shape: 6, half: [0.42, 0.9, 0.42], colour: [0.05, 0.05, 0.065], rough: 0.82, ..plain },
        "umbrella" => Thing { shape: 7, half: [0.95, 1.4, 0.95], colour: [0.62, 0.03, 0.03], rough: 0.35, ..plain },
        "chandelier" | "candles" => plain,
        _ => Thing { shape: SHAPES.iter().position(|s| *s == name)? as u32, ..plain },
    };
    let mut end = at;
    if name == "rod" { end = [number(4)?, number(5)?, number(6)?]; i = 7; }
    let (mut yaw, mut sized) = (0.0, false);
    while i < words.len() {
        let three = || Some([number(i + 1)?, number(i + 2)?, number(i + 3)?]);
        match words[i] {
            "size" => { sized = true; if let Some(s) = three() { t.half = s.map(|v| v * 0.5); i += 3; } else { let k = number(i + 1)? * 0.5 / t.half[1]; t.half = t.half.map(|v| v * k); i += 1; } }
            "yaw" => { yaw = number(i + 1)?; i += 1; }
            "colour" | "color" => { if let Some(c) = three() { t.colour = c; i += 3; } else { let n = words.get(i + 1)?; t.colour = COLOURS.iter().find(|c| c.0 == *n)?.1; i += 1; } }
            key @ ("rough" | "mirror" | "glow" | "round" | "thick" | "walk") => { let v = number(i + 1)?; match key { "rough" => t.rough = v, "mirror" => t.mirror = v, "glow" => t.glow = v, "round" => t.round = v, "walk" => t.gait = -v.clamp(0.0, 3.0), _ => t.half[0] = v } i += 1; }
            _ => return None,
        }
        i += 1;
    }
    let _ = sized; t.turn = yawed(yaw); t.half = t.half.map(|v| v.clamp(0.002, 20.0));
    if stands { at[1] += if name == "umbrella" { t.half[1] * 0.9 / 1.4 } else { t.half[1] }; }
    t.at = at;
    match name {
        "rod" => all.push(bar(at, end, t.half[0], t)),
        "chandelier" | "candles" => { // a wheel of iron on its chain, or a stand on three feet; candles burnt down unevenly
            let iron = Thing { colour: [0.035, 0.030, 0.026], rough: 0.45, mirror: 0.12, ..plain }; let hangs = name == "chandelier"; let (wide, many) = if hangs { (1.05, 14) } else { (0.24, 7) };
            let mut wheel = Thing { shape: 5, at, half: [wide, 0.03, wide], ..iron }; all.push(wheel); wheel.half = [wide * 0.55, 0.022, wide * 0.55]; if hangs { wheel.at[1] += 0.5; all.push(wheel); }
            if hangs { all.push(bar([at[0], at[1] + 1.5, at[2]], [at[0], at[1] + 11.5, at[2]], 0.016, iron)); } else { all.push(bar([at[0], at[1] - 1.15, at[2]], at, 0.02, iron)); all.push(Thing { shape: 3, at: [at[0], at[1] - 0.02, at[2]], half: [wide * 0.9, 0.008, wide * 0.9], ..iron }); }
            for k in 0..3 { let a = k as f32 * 2.094 + 0.4; let (x, z) = (a.cos(), a.sin()); all.push(if hangs { bar([at[0] + x * wide, at[1], at[2] + z * wide], [at[0], at[1] + 1.5, at[2]], 0.012, iron) } else { bar([at[0] + x * 0.22, at[1] - 1.18, at[2] + z * 0.22], [at[0], at[1] - 0.95, at[2]], 0.014, iron) }); }
            for k in 0..many { let a = k as f32 * 6.2832 / many as f32; let high = 0.05 + 0.05 * (k as f32 * 2.7 + at[2]).sin().abs(); let (x, z) = (at[0] + wide * 0.97 * a.cos(), at[2] + wide * 0.97 * a.sin()); let foot = at[1] + 0.03;
                all.push(Thing { shape: 3, at: [x, foot, z], half: [0.042, 0.008, 0.042], ..iron }); all.push(Thing { shape: 3, at: [x, foot + high, z], half: [0.016, high, 0.016], round: 0.004, colour: [0.80, 0.70, 0.52], glow: 0.25, ..plain });
                all.push(Thing { at: [x, foot + 2.0 * high + 0.030, z], half: [0.009, 0.026, 0.009], colour: [1.0, 0.56, 0.18], glow: 26.0, ..plain }); }
        }
        "bicycle" => { // wheels, frame, bar, saddle: Y is the middle of its height
            let (s, c) = yaw.sin_cos(); let k = t.half[1] / 0.52;
            let put = |p: [f32; 3]| -> V3 { let x = p[0] - 0.12 * (p[1] - 0.34); [at[0] + (c * x + s * p[2]) * k, at[1] + (p[1] - 0.52) * k, at[2] + (c * p[2] - s * x) * k] };
            let q = { let (a, b) = (yawed(yaw), (std::f32::consts::FRAC_PI_4 + 0.06).sin_cos()); let r = [0.0, 0.0, b.0, b.1]; [a[1] * r[2], a[1] * r[3], a[3] * r[2], a[3] * r[3]] };
            for z in [-0.52, 0.52] {
                all.push(Thing { at: put([0.0, 0.34, z]), shape: 5, half: [0.335 * k, 0.014 * k, 0.335 * k], turn: q, colour: [0.02; 3], rough: 0.7, ..t });
                for n in 0..7 { let (s, c) = (n as f32 * std::f32::consts::PI / 7.0).sin_cos(); all.push(bar(put([0.0, 0.34 + 0.32 * s, z + 0.32 * c]), put([0.0, 0.34 - 0.32 * s, z - 0.32 * c]), 0.0022 * k, Thing { colour: [0.5; 3], mirror: 0.8, rough: 0.3, ..t })); }
            }
            for (a, b, r) in [([0.0, 0.30, -0.06], [0.0, 0.84, -0.20], 0.014), ([0.0, 0.30, -0.06], [0.0, 0.80, 0.34], 0.016), ([0.0, 0.76, -0.18], [0.0, 0.80, 0.34], 0.014), ([0.0, 0.34, -0.52], [0.0, 0.30, -0.06], 0.010), ([0.0, 0.34, -0.52], [0.0, 0.78, -0.185], 0.009),
                ([0.0, 0.34, 0.52], [0.0, 0.98, 0.31], 0.013), ([-0.25, 1.0, 0.26], [0.25, 1.0, 0.26], 0.012), ([-0.07, 0.30, -0.06], [0.07, 0.30, -0.06], 0.012), ([0.07, 0.30, -0.06], [0.07, 0.15, 0.0], 0.009), ([-0.07, 0.30, -0.06], [-0.07, 0.45, -0.12], 0.009)] { all.push(bar(put(a), put(b), r * k, t)); }
            all.push(Thing { at: put([0.0, 0.88, -0.22]), shape: 0, half: [0.075 * k, 0.035 * k, 0.13 * k], turn: yawed(yaw), colour: [0.10, 0.05, 0.02], ..t });
            all.push(Thing { at: put([0.0, 0.90, 0.46]), shape: 1, half: [0.14 * k, 0.09 * k, 0.11 * k], round: 0.02, turn: yawed(yaw), colour: [0.22, 0.13, 0.06], rough: 0.9, mirror: 0.04, ..t });
        }
        _ => all.push(t),
    }
    Some(())
}

/// One who goes up and down the way, with the umbrella held: round what stands there, and waiting where there is no way round.
pub struct Walker { home: [f32; 3], held: Vec<(usize, f32)>, pub at: V3, aim: f32, along: f32, yaw: f32, step: f32, go: f32, stood: f32 }
/// What stands in the way: where, how wide, from how low to how high.
pub struct Block { at: [f32; 2], wide: f32, from: f32, to: f32 }
#[derive(Default)]
pub struct Walkers { pub all: Vec<Walker>, blocks: Vec<Block>, time: f32 }
impl Walker { pub fn held(&self) -> usize { self.held.len() } }
impl Walkers {
    /// Those of THINGS that walk are brought to its front, and go on from where they were.
    pub fn found(&mut self, things: &mut [Thing]) {
        things.sort_by_key(|t| t.gait >= 0.0);
        let mut old = std::mem::take(&mut self.all);
        for (n, t) in things.iter().enumerate().take_while(|(_, t)| t.gait < 0.0) {
            let home = [t.at[0], t.at[2], -t.gait]; let rise = t.at[1];
            if let Some(w) = self.all.iter_mut().find(|w| w.home == home) { w.held.push((n, rise)); continue; }
            let mut w = match old.iter().position(|w| w.home == home) { Some(k) => old.swap_remove(k), None => {
                let yaw = 2.0 * t.turn[1].atan2(t.turn[3]);
                Walker { home, held: vec![], at: [t.at[0], t.at[1] - t.half[1], t.at[2]], aim: t.at[0], along: if yaw.cos() < 0.0 { -1.0 } else { 1.0 }, yaw, step: (t.at[2] * 0.37).fract().abs(), go: 1.0, stood: 0.0 } } };
            w.held = vec![(n, rise)]; self.all.push(w);
        }
        self.blocks = things.iter().filter(|t| t.gait >= 0.0 && t.shape < 7).map(|t| {
            let [x, y, z, w] = t.turn; let h = t.half; // how far it reaches along each axis
            let r = [[1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y - z * w), 2.0 * (x * z + y * w)], [2.0 * (x * y + z * w), 1.0 - 2.0 * (x * x + z * z), 2.0 * (y * z - x * w)], [2.0 * (x * z - y * w), 2.0 * (y * z + x * w), 1.0 - 2.0 * (x * x + y * y)]];
            let e = r.map(|r| (r[0] * h[0]).abs() + (r[1] * h[1]).abs() + (r[2] * h[2]).abs());
            Block { at: [t.at[0], t.at[2]], wide: if t.shape == 6 { 0.3 } else { e[0].max(e[2]) }, from: t.at[1] - e[1], to: t.at[1] + e[1] }
        }).collect();
    }
    /// All of them a moment on, at TIME, between ENDS of the way; one steps round the EYE too. THINGS gets where they are.
    pub fn go(&mut self, time: f32, ends: [f32; 2], eye: V3, world: &crate::world::World, things: &mut [Thing]) {
        let dt = (time - self.time).clamp(0.0, 0.1); self.time = time;
        for n in 0..self.all.len() {
            let w = &self.all[n]; let (at, along) = (w.at, w.along);
            // Those near and ahead: place, half width with room to pass, how far ahead.
            let mut near: Vec<[f32; 3]> = self.blocks.iter().filter(|b| b.from < at[1] + 1.8 && b.to > at[1] + 0.2).map(|b| [b.at[0], b.wide + 0.36, (b.at[1] - at[2]) * along])
                .filter(|b| b[2] > -b[1] && b[2] < b[1] + 3.0).collect();
            near.extend(self.all.iter().enumerate().filter(|(k, _)| *k != n).map(|(_, o)| [o.at[0], 0.7, (o.at[2] - at[2]) * along]).filter(|b| b[2] > -0.7 && b[2] < 5.0));
            let you = [eye[0], 0.7, (eye[2] - at[2]) * along]; if you[2] > -0.7 && you[2] < 4.0 { near.push(you); }
            let clear = |p: V3| world.away([p[0], p[1] + 0.45, p[2]]).min(world.away([p[0], p[1] + 1.0, p[2]])); // of the rock, at the knee and the belt
            let open = |x: f32| near.iter().all(|b| (x - b[0]).abs() > b[1]) && [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0].iter().all(|k| clear([x, at[1], at[2] + along * k]) > 0.28);
            // The place across the way that costs least: near one's own line, near where one is going already, rather to the right.
            let best = (-20..=20).map(|k| w.home[0] + k as f32 * 0.15).filter(|x| open(*x))
                .map(|x| ((x - w.home[0]).abs() + 0.7 * (x - w.aim).abs() + 0.5 * (x - at[0]).abs() + if (x - w.home[0]) * along < 0.0 { 0.2 } else { 0.0 }, x)).min_by(|a, b| a.0.total_cmp(&b.0));
            let stopped = near.iter().any(|b| (at[0] - b[0]).abs() < b[1] - 0.06 && b[2] > 0.0 && b[2] < b[1] + 0.25);
            let w = &mut self.all[n];
            if let Some((_, x)) = best { w.aim = x; }
            let want = if stopped || best.is_none() { 0.0 } else { 1.0 };
            w.go += (want - w.go).clamp(-3.0 * dt, 2.0 * dt);
            let aside = (w.aim - w.at[0]).clamp(-0.55, 0.55) * if best.is_some() { 1.0 } else { 0.0 };
            let [vx, vz] = [aside, w.along * w.home[2] * w.go];
            // No step into what stands there: along it, or none; who has stood for three seconds goes back.
            let now = clear(w.at); let from = w.at;
            for [x, z] in [[vx, vz], [vx, 0.0], [0.0, vz]] { let to = [from[0] + x * dt, from[1], from[2] + z * dt]; let c = clear(to); if c > 0.22 || c > now { w.at = to; break; } }
            let [vx, vz] = [(w.at[0] - from[0]) / dt.max(1e-4), (w.at[2] - from[2]) / dt.max(1e-4)];
            w.stood = if vz.abs() < 0.1 { w.stood + dt } else { 0.0 }; if w.stood > 3.0 { w.along = -w.along; w.stood = 0.0; }
            if (w.at[2] - ends[0]) * w.along < 0.0 && w.at[2] < ends[0] { w.along = 1.0; } else if w.at[2] > ends[1] { w.along = -1.0; }
            let pace = (vx * vx + vz * vz).sqrt();
            let under = world.floor([w.at[0], w.at[1] + 0.35, w.at[2]]); w.at[1] += (under - w.at[1]) * (dt * 12.0).min(1.0);
            let to = if pace > 0.15 { vx.atan2(vz) } else { w.yaw }; let turn = (to - w.yaw + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
            w.yaw += turn.clamp(-3.0 * dt, 3.0 * dt); w.step = (w.step + pace * dt / 1.35).fract();
            let gait = (pace / w.home[2].max(0.3)).clamp(0.0, 1.0).mul_add(64.0, 0.0).floor() + w.step.min(0.999);
            for (k, _) in &w.held { let t = &mut things[*k]; let up = if t.shape == 7 { t.half[1] * 0.9 / 1.4 } else { t.half[1] }; t.at = [w.at[0], w.at[1] + up, w.at[2]]; t.turn = yawed(w.yaw); t.gait = gait; }
        }
    }
}

/// Those of THINGS who stand or walk, the nearest to EYE first: where, and how tall.
pub fn people<'a>(things: impl Iterator<Item = &'a Thing>, eye: V3) -> [[f32; 4]; PEOPLE] {
    let mut all: Vec<[f32; 4]> = things.filter(|t| t.shape == 6).map(|t| [t.at[0], t.at[1] - t.half[1], t.at[2], t.half[1] * 2.0]).collect();
    let far = |p: &[f32; 4]| (p[0] - eye[0]).hypot(p[2] - eye[2]);
    all.sort_by(|a, b| far(a).total_cmp(&far(b)));
    std::array::from_fn(|i| all.get(i).copied().unwrap_or([0.0, 0.0, 0.0, 0.0]))
}
/// What the shader that lights the picture has to know of them: 256 looks, then the brightest as lamps.
pub fn looks(things: &mut [Thing]) -> Vec<[f32; 4]> {
    let mut told = vec![[0f32; 4]; 512 + 1 + LIGHTS * 2];
    let mut known: std::collections::HashMap<[u8; 6], u32> = Default::default();
    for t in things.iter_mut() {
        let byte = |v: f32| (v.clamp(0.0, 1.0) * 31.0) as u8;
        let key = [byte(t.colour[0]), byte(t.colour[1]), byte(t.colour[2]), byte(t.rough), byte(t.mirror), (t.glow.max(0.0) + 1.0).log2().mul_add(16.0, 0.0) as u8];
        let new = known.len().min(226) as u32; // past 227 the last look serves; one is a train's glass, twenty are people's and a car's
        t.look = *known.entry(key).or_insert(new);
        told[t.look as usize * 2] = [t.colour[0], t.colour[1], t.colour[2], t.glow];
        told[t.look as usize * 2 + 1] = [t.rough, t.mirror, 0.0, 0.0];
    }
    // Of people: brown hair, darker, grey, a hat's felt; skin, hair, trousers, shoes; a car's plate; a scarf; a car's dark orange glass, and lips. Then its glass, tyres, chrome, head and tail lights, brakes, blinkers, and what is black on it.
    let own = [([0.10, 0.052, 0.026], 0.0, 0.5, 0.05), ([0.030, 0.022, 0.018], 0.0, 0.5, 0.05), ([0.30, 0.29, 0.28], 0.0, 0.5, 0.05), ([0.045, 0.040, 0.034], 0.0, 0.85, 0.04), ([0.42, 0.24, 0.16], 0.0, 0.55, 0.04), ([0.020, 0.014, 0.011], 0.0, 0.45, 0.05), ([0.035, 0.038, 0.050], 0.0, 0.82, 0.04), ([0.022, 0.017, 0.014], 0.0, 0.25, 0.05), ([0.75, 0.76, 0.74], 0.0, 0.35, 0.05), ([0.36, 0.05, 0.045], 0.0, 0.8, 0.04), ([0.42, 0.13, 0.01], 0.0, 0.12, 0.06), ([0.30, 0.10, 0.085], 0.0, 0.4, 0.05),
        ([0.012, 0.014, 0.016], 0.0, 0.05, 0.07), ([0.018, 0.018, 0.019], 0.0, 0.8, 0.04), ([0.62, 0.63, 0.65], 0.0, 0.24, 0.7), ([1.0, 0.92, 0.74], 26.0, 0.1, 0.06), ([0.9, 0.02, 0.015], 1.6, 0.12, 0.06), ([1.0, 0.03, 0.02], 11.0, 0.12, 0.06), ([1.0, 0.36, 0.03], 14.0, 0.12, 0.06), ([0.012, 0.012, 0.013], 0.0, 0.35, 0.05)];
    for (n, (c, glow, rough, mirror)) in own.into_iter().enumerate() {
        told[(228 + n) * 2] = [c[0], c[1], c[2], glow]; told[(228 + n) * 2 + 1] = [rough, mirror, 0.0, 0.0];
    }
    told[227 * 2] = [0.02, 0.02, 0.02, 0.0]; told[227 * 2 + 1] = [0.1, 0.05, 0.0, 0.0];
    let mut lamps: Vec<(f32, &Thing)> = things.iter().filter(|t| t.glow > 0.0).map(|t| (2.5 * t.glow * t.half[0] * t.half[1].max(t.half[2]), t)).collect();
    lamps.sort_by(|a, b| b.0.total_cmp(&a.0));
    lamps.truncate(LIGHTS - crate::taxi::LAMPS);
    lamps.retain(|l| l.0 > 0.02); // a sign's tubes light too little to count
    told[512][0] = lamps.len() as f32;
    for (i, (much, t)) in lamps.iter().enumerate() {
        told[513 + i * 2] = [t.at[0], t.at[1], t.at[2], t.half[0].max(t.half[1]).max(t.half[2])];
        told[514 + i * 2] = [t.colour[0] * much, t.colour[1] * much, t.colour[2] * much, t.round];
    }
    told
}

