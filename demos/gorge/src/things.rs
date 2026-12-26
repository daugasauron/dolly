//! What another program places in the world: it writes ~/gorge/things (lib/gorge.h), and reads ~/gorge/here and ~/gorge/field.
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
/// The strokes of a letter as one bends a tube: corners on a field 2 wide and 4 high, a blank between strokes.
pub fn strokes(c: char) -> &'static str {
    match c.to_ascii_uppercase() {
        'A' => "0003142320 0222", 'B' => "0004142312211000 0212", 'C' => "24140403011020", 'D' => "00041423211000", 'E' => "24040020 0212", 'F' => "240400 0212", 'G' => "2414040301102022 2212",
        'H' => "0004 2024 0222", 'I' => "1014", 'J' => "2421100001", 'K' => "0004 240220", 'L' => "040020", 'M' => "0004122420", 'N' => "00042024", 'O' => "01031423211001", 'P' => "000414231202",
        'Q' => "01031423211001 1120", 'R' => "000414231202 1220", 'S' => "241403122110 1000", 'T' => "0424 1410", 'U' => "040110202124", 'V' => "041024", 'W' => "0400122024", 'X' => "0024 0420", 'Y' => "041224 1210", 'Z' => "04240020",
        '0' => "0004242000", '1' => "031410", '2' => "042422020020", '3' => "04242000 0222", '4' => "040222 2420", '5' => "240402222000", '6' => "240400202202", '7' => "042410", '8' => "0004242000 0222", '9' => "2024040222",
        ',' => "1110", '.' => "1011", '-' => "0222", '_' => "0020", '/' => "0024", ':' => "1112 1314", '+' => "0222 1113", '=' => "0121 0323", _ => "",
    }
}
/// COUNT paper lanterns let go around FROM, TIME seconds later: one after another they leave the ground and drift up, and begin again far above.
pub fn rising(count: u32, from: V3, time: f32) -> Vec<Thing> {
    (0..count).filter_map(|i| {
        let part = |k: u32| { let mut h = (i * 7 + k).wrapping_mul(0x9e37_79b1); h ^= h >> 15; h = h.wrapping_mul(0x2c1b_3c6d); h ^= h >> 13; (h & 0xffff) as f32 / 65535.0 };
        let age = time - i as f32 * 0.11 - part(1) * 2.0; if age < 0.0 { return None; }
        let (turn, far, pace) = (part(2) * 6.283, 6.0 + 22.0 * part(3).sqrt(), 0.7 + 0.6 * part(4)); let up = (age * pace) % 46.0;
        let (x, z) = (turn.sin() * far * 0.7, turn.cos() * far + 8.0); let away = (5.0 / x.hypot(z).max(0.1)).max(1.0); // none beside one's face
        let at = [from[0] + x * away + 0.5 * (age * 0.4 + turn).sin() + up * 0.05, from[1] - 1.2 + up, from[2] + z * away + 0.5 * (age * 0.31 + far).sin()];
        let size = (up * 0.8).min(1.0) * ((46.0 - up) * 0.25).min(1.0) * (0.8 + 0.5 * part(5));
        Some(Thing { at, shape: 3, half: [0.21 * size, 0.29 * size, 0.21 * size], round: 0.6, turn: yawed(age * 0.2 + turn), look: 252 + i % 4, ..Default::default() })
    }).collect()
}
/// What lines of text place, one thing each; WHERE tells the middle of the way and its ground at so many metres along it,
/// GROUND how high one stands under a place. What cannot be read is told by its line. (README.md has the words.)
pub fn told(text: &str, way: &dyn Fn(f32) -> V3, ground: &dyn Fn(V3) -> f32) -> (Vec<Thing>, String) {
    let (mut all, mut wrong) = (vec![], String::new());
    for (line, l) in text.lines().enumerate() {
        let words: Vec<&str> = l.split_whitespace().collect();
        if words.is_empty() || l.starts_with('#') { continue; }
        if one(&words, way, ground, &mut all).is_none() { wrong += &format!("line {}: {l}\n", line + 1); }
        if all.len() >= MOST { break; }
    }
    (all, wrong)
}
fn one(words: &[&str], way: &dyn Fn(f32) -> V3, ground: &dyn Fn(V3) -> f32, all: &mut Vec<Thing>) -> Option<()> {
    let name = words[0];
    let number = |i: usize| words.get(i).and_then(|w| w.parse::<f32>().ok()).filter(|n| n.is_finite());
    let (mut at, stands, mut i) = if words.get(1) == Some(&"on") { let w = way(number(2)?); let p = [w[0] + number(3)?, w[1] + 1.2, w[2]]; ([p[0], ground(p), p[2]], true, 4) }
        else { ([number(1)?, number(2)?, number(3)?], false, 4) };
    let plain = Thing { turn: [0.0, 0.0, 0.0, 1.0], rough: 0.6, mirror: 0.04, colour: [0.5; 3], half: [0.25; 3], ..Default::default() };
    let mut t = match name {
        "lamp" => Thing { half: [0.11; 3], glow: 9.0, colour: [1.0, 0.55, 0.2], ..plain },
        "lantern" => Thing { round: 1.0, half: [0.10, 0.13, 0.10], glow: 12.0, colour: [1.0, 0.55, 0.2], ..plain },
        "crate" => Thing { shape: 1, half: [0.35; 3], round: 0.02, colour: [0.34, 0.21, 0.11], rough: 0.8, ..plain },
        "stone" => Thing { half: [0.32, 0.2, 0.26], colour: [0.33, 0.30, 0.27], rough: 0.85, ..plain },
        "rod" => Thing { half: [0.02; 3], colour: [0.05; 3], rough: 0.4, mirror: 0.1, ..plain },
        "bicycle" => Thing { half: [0.3, 0.52, 0.9], colour: [0.03, 0.05, 0.045], rough: 0.35, mirror: 0.12, ..plain },
        "person" => Thing { shape: 6, half: [0.42, 0.9, 0.42], colour: [0.05, 0.05, 0.065], rough: 0.82, ..plain },
        "sign" => Thing { half: [0.07; 3], glow: 5.0, colour: [1.0, 0.55, 0.2], ..plain },
        "umbrella" => Thing { shape: 7, half: [0.95, 1.4, 0.95], colour: [0.62, 0.03, 0.03], rough: 0.35, ..plain },
        "chandelier" | "candles" => plain,
        _ => Thing { shape: SHAPES.iter().position(|s| *s == name)? as u32, ..plain },
    };
    let mut end = at; let mut says = String::new();
    if name == "rod" { end = [number(4)?, number(5)?, number(6)?]; i = 7; }
    let (mut yaw, mut sized) = (0.0, false);
    while i < words.len() {
        let three = || Some([number(i + 1)?, number(i + 2)?, number(i + 3)?]);
        match words[i] {
            "text" => { says = words[i + 1..].join(" "); i = words.len(); }
            "size" => { sized = true; if let Some(s) = three() { t.half = s.map(|v| v * 0.5); i += 3; } else { let k = number(i + 1)? * 0.5 / t.half[1]; t.half = t.half.map(|v| v * k); i += 1; } }
            "yaw" => { yaw = number(i + 1)?; i += 1; }
            "colour" | "color" => { if let Some(c) = three() { t.colour = c; i += 3; } else { let n = words.get(i + 1)?; t.colour = COLOURS.iter().find(|c| c.0 == *n)?.1; i += 1; } }
            key @ ("rough" | "mirror" | "glow" | "round" | "thick" | "walk") => { let v = number(i + 1)?; match key { "rough" => t.rough = v, "mirror" => t.mirror = v, "glow" => t.glow = v, "round" => t.round = v, "walk" => t.gait = -v.clamp(0.0, 3.0), _ => t.half[0] = v } i += 1; }
            _ => return None,
        }
        i += 1;
    }
    let _ = sized; t.turn = yawed(yaw); t.half = t.half.map(|v| v.clamp(0.002, 20.0));
    if stands && name == "sign" { at[1] += 1.68; } else if stands && name != "lantern" { at[1] += if name == "umbrella" { t.half[1] * 0.9 / 1.4 } else { t.half[1] }; }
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
        "lantern" => { // on a post, 1.3 metres up
            let k = t.half[1] / 0.13; let dark = Thing { colour: [0.04; 3], glow: 0.0, rough: 0.4, mirror: 0.1, ..plain };
            let foot = if stands { at[1] } else { at[1] - 1.3 * k };
            t.at[1] = foot + 1.3 * k; all.push(t);
            all.push(bar([at[0], foot - 0.05, at[2]], [at[0], foot + 1.16 * k, at[2]], 0.022 * k, dark));
            all.push(Thing { at: [at[0], foot + 0.02 * k, at[2]], shape: 3, half: [0.13 * k, 0.03 * k, 0.13 * k], round: 0.01, ..dark });
            for y in [1.17, 1.43] { all.push(Thing { at: [at[0], foot + y * k, at[2]], shape: 3, half: [0.075 * k, 0.014 * k, 0.075 * k], ..dark }); }
        }
        "sign" => { // what it says, as lit tubes on a dark board, to be read by one who looks along z; half a letter's height is its size
            let k = t.half[1] / 2.0; let (s, c) = yaw.sin_cos(); let count = says.chars().count().min(40) as f32; let wide = (count * 3.2 - 1.2) * k;
            let put = |x: f32, y: f32, z: f32| -> V3 { [at[0] + c * x + s * z, at[1] + y, at[2] + c * z - s * x] };
            all.push(Thing { at: put(0.0, 0.0, 0.03), shape: 1, half: [wide * 0.5 + 1.2 * k, 3.2 * k, 0.012], round: 0.01, turn: yawed(yaw), colour: [0.02; 3], glow: 0.0, rough: 0.4, mirror: 0.06, ..plain });
            for (n, letter) in says.chars().take(40).enumerate() { for stroke in strokes(letter).split_whitespace() {
                let corners: Vec<V3> = stroke.as_bytes().chunks_exact(2).map(|p| put((n as f32 * 3.2 + (p[0] - b'0') as f32) * k - wide * 0.5, ((p[1] - b'0') as f32 - 2.0) * k, 0.0)).collect();
                for w in corners.windows(2) { all.push(bar(w[0], w[1], 0.22 * k, t)); }
            } }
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
        let new = known.len().min(226) as u32; // past 227 the last look serves; one is a train's glass, twenty are people's and a car's, four the rising lanterns'
        t.look = *known.entry(key).or_insert(new);
        told[t.look as usize * 2] = [t.colour[0], t.colour[1], t.colour[2], t.glow];
        told[t.look as usize * 2 + 1] = [t.rough, t.mirror, 0.0, 0.0];
    }
    for n in 0..4 { told[(252 + n) * 2] = [1.0, 0.30 + 0.05 * n as f32, 0.07, 1.5 + 0.3 * n as f32]; told[(252 + n) * 2 + 1] = [0.8, 0.04, 0.0, 0.0]; }
    // Of people: brown hair, darker, grey, a hat's felt; skin, hair, trousers, shoes; a car's plate; a scarf; a car's dark orange glass, and lips. Then its glass, tyres, chrome, head and tail lights, brakes, blinkers, and what is black on it.
    let own = [([0.10, 0.052, 0.026], 0.0, 0.5, 0.05), ([0.030, 0.022, 0.018], 0.0, 0.5, 0.05), ([0.30, 0.29, 0.28], 0.0, 0.5, 0.05), ([0.045, 0.040, 0.034], 0.0, 0.85, 0.04), ([0.42, 0.24, 0.16], 0.0, 0.55, 0.04), ([0.020, 0.014, 0.011], 0.0, 0.45, 0.05), ([0.035, 0.038, 0.050], 0.0, 0.82, 0.04), ([0.022, 0.017, 0.014], 0.0, 0.25, 0.05), ([0.75, 0.76, 0.74], 0.0, 0.35, 0.05), ([0.36, 0.05, 0.045], 0.0, 0.8, 0.04), ([0.42, 0.13, 0.01], 0.0, 0.12, 0.06), ([0.30, 0.10, 0.085], 0.0, 0.4, 0.05),
        ([0.012, 0.014, 0.016], 0.0, 0.05, 0.07), ([0.018, 0.018, 0.019], 0.0, 0.8, 0.04), ([0.62, 0.63, 0.65], 0.0, 0.24, 0.7), ([1.0, 0.92, 0.74], 26.0, 0.1, 0.06), ([0.9, 0.02, 0.015], 1.6, 0.12, 0.06), ([1.0, 0.03, 0.02], 11.0, 0.12, 0.06), ([1.0, 0.36, 0.03], 14.0, 0.12, 0.06), ([0.012, 0.012, 0.013], 0.0, 0.35, 0.05)];
    for (n, (c, glow, rough, mirror)) in own.into_iter().enumerate() {
        told[(228 + n) * 2] = [c[0], c[1], c[2], glow]; told[(228 + n) * 2 + 1] = [rough, mirror, 0.0, 0.0];
    }
    told[227 * 2] = [0.02, 0.02, 0.02, 0.0]; told[227 * 2 + 1] = [0.1, 0.05, 0.0, 0.0];
    let mut lamps: Vec<(f32, &Thing)> = things.iter().filter(|t| t.glow > 0.0).map(|t| (2.5 * t.glow * t.half[0] * t.half[1].max(t.half[2]), t)).collect();
    lamps.sort_by(|a, b| b.0.total_cmp(&a.0));
    lamps.truncate(LIGHTS - 1 - crate::taxi::LAMPS); // one is the hand's own
    lamps.retain(|l| l.0 > 0.02); // a sign's tubes light too little to count
    told[512][0] = lamps.len() as f32;
    for (i, (much, t)) in lamps.iter().enumerate() {
        told[513 + i * 2] = [t.at[0], t.at[1], t.at[2], t.half[0].max(t.half[1]).max(t.half[2])];
        told[514 + i * 2] = [t.colour[0] * much, t.colour[1] * much, t.colour[2] * much, t.round];
    }
    told
}

#[cfg(target_arch = "wasm64")]
pub struct Shared { things: std::fs::File, here: std::fs::File, folder: String, bytes: Vec<u8>, turn: u32, world: u32, pub torn: u32, lines: (String, Option<std::time::SystemTime>) }
#[cfg(target_arch = "wasm64")]
impl Shared {
    pub fn open(folder: &str) -> Option<Shared> {
        let open = |name: &str| std::fs::OpenOptions::new().read(true).write(true).create(true).open(format!("{folder}/{name}")).ok();
        Some(Shared { things: open("things")?, here: open("here")?, folder: folder.into(), bytes: vec![], turn: 0, world: 0, torn: 0, lines: (format!("{folder}/things.txt"), None) })
    }
    /// The things as they are now, where their file says that they changed.
    pub fn read(&mut self) -> Option<Vec<Thing>> {
        use std::os::unix::fs::FileExt;
        // The writer raises the third number before it writes and the second after: where they differ it is at it.
        let head = |file: &std::fs::File| { let mut head = [0u32; 4]; let n = file.read_at(bytemuck::cast_slice_mut(&mut head), 0).unwrap_or(0); if n < 16 { [0; 4] } else { head } };
        let before = head(&self.things);
        if before[1] == self.turn || before[1] != before[2] { return None; }
        self.bytes.resize((before[0] as usize).min(MOST) * 80, 0);
        let got = self.things.read_at(&mut self.bytes, 16).unwrap_or(0) / 80;
        if head(&self.things) != before { self.torn += 1; return None; }
        self.turn = before[1];
        Some(self.bytes.chunks_exact(80).take(got).map(bytemuck::pod_read_unaligned).collect())
    }
    /// The lines of ~/gorge/things.txt, where they changed.
    pub fn lines(&mut self) -> Option<String> {
        let time = std::fs::metadata(&self.lines.0).and_then(|m| m.modified()).ok();
        if time == self.lines.1 { return None; }
        self.lines.1 = time;
        Some(std::fs::read_to_string(&self.lines.0).unwrap_or_default())
    }
    /// Where the eye is, for a program that throws from there.
    pub fn tell(&mut self, eye: V3, yaw: f32, pitch: f32, sun: V3, time: f32) {
        use std::os::unix::fs::FileExt;
        let now = [eye[0], eye[1], eye[2], yaw, pitch, sun[0], sun[1], sun[2], time, f32::from_bits(self.world), 0.0, 0.0];
        let _ = self.here.write_at(bytemuck::cast_slice(&now), 0);
    }
    /// How far the rock is everywhere: written once for each world.
    pub fn stand(&mut self, field: &[i8]) {
        let n = crate::world::volume_size();
        let mut bytes: Vec<u8> = bytemuck::cast_slice(&[n[0] as u32, n[1] as u32, n[2] as u32, 256]).to_vec();
        bytes.extend_from_slice(bytemuck::cast_slice(&[crate::world::LOW[0], crate::world::LOW[1], crate::world::LOW[2], crate::world::VOXEL]));
        bytes.extend_from_slice(bytemuck::cast_slice(field));
        if std::fs::write(format!("{}/field", self.folder), bytes).is_ok() { self.world += 1; }
    }
}
