//! The renderer: what the card is asked to do each frame. The card itself decides what is drawn.
use crate::hold::Hold;
use crate::laws::{IN_FRAME, Laws, ROWS, Reader};
use crate::things::Thing;
use crate::gate::Place;
use crate::maths::*;
use crate::world::{probe_size, volume_size, Made, World, LOW, V3, VOXEL};
use wgpu::*;

/// How much of it a device can take, and how much of it is worth its time.
#[derive(Clone, Copy, Debug)]
pub struct Settings {
    pub alone: bool,       // one world at a time: the next is made when one goes to it, not behind its gate while one is still here
    pub probe: f32,        // a probe's cell in metres
    pub probes_a_frame: u32,
    pub triangles: u32,    // the most one view may draw
    pub cell: f32,         // the finest triangles' side in metres
    pub clusters: u32, pub vertices: u32, pub quads: u32, // the most the world may have
    pub boughs: [u32; 3],  // of a tree, from near to far
    pub shadow: u32,       // a shadow map's side
    pub part: u32,         // of the window's width and height the picture has: all of it, or one half
}
impl Settings {
    /// From the card's own limits, and whether it is a phone's; the frame time does the rest.
    pub fn of(limits: &Limits, phone: bool) -> Settings {
        if !phone && limits.max_storage_buffer_binding_size as u64 >= 1 << 30 {
            Settings { alone: false, probe: 0.64, probes_a_frame: 32768, triangles: 6_000_000, cell: 0.04, clusters: 560_000, vertices: 58_000_000, quads: 46_000_000, boughs: [260, 130, 56], shadow: 2048, part: 1 }
        } else {
            Settings { alone: true, probe: 1.28, probes_a_frame: 2048, triangles: 1_500_000, cell: 0.08, clusters: 140_000, vertices: 13_800_000, quads: 10_900_000, boughs: [120, 70, 32], shadow: 1024, part: 1 }
        }
    }
    /// What asks for less of the card's memory where this was refused, by what frees the most: a phone's triangles, light and shadows, half the picture, a world twice as coarse. None where there is nothing less.
    pub fn smaller(self) -> Option<Settings> {
        if self.cell < 0.08 { Some(Settings::of(&Limits::default(), true)) }
        else if self.part == 1 { Some(Settings { part: 2, ..self }) }
        else if self.cell < 0.16 { Some(Settings { cell: 0.16, clusters: 40_000, vertices: 4_000_000, quads: 3_200_000, triangles: 700_000, shadow: 512, ..self }) }
        else { None }
    }
    /// For the same programs with nothing to draw.
    pub fn empty(self) -> Settings { Settings { probe: 10.24, triangles: 64, clusters: 64, vertices: 64, quads: 64, shadow: 16, ..self } }
    /// Whether the card has room for a world and its picture, SHOWN in size: as much is asked for and given back.
    pub fn fits(&self, device: &Device, shown: [u32; 2]) -> bool {
        let probes = probe_size(self.probe).iter().map(|n| *n as u64).product::<u64>();
        let rest = self.clusters as u64 * 68 + self.triangles as u64 * 12 + (self.shadow as u64).pow(2) * 12 + probes * 84 + (100 << 20);
        let picture = shown[0] as u64 * shown[1] as u64 * 60; // eight to sixteen bytes a point in each of its stages
        let held = [self.vertices as u64 * 8, self.quads as u64 * 4, rest, picture].map(|size| device.create_buffer(&BufferDescriptor { label: None, size: size.next_multiple_of(4), usage: BufferUsages::STORAGE, mapped_at_creation: false }));
        let _ = device.poll(PollType::wait_indefinitely());
        drop(held);
        !refused(device)
    }
}
static REFUSED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
/// From now on memory the card refuses is no end: `refused` tells of it, and what goes wrong for want of it until then counts for nothing.
pub fn heeds_room(device: &Device) {
    device.on_uncaptured_error(std::sync::Arc::new(|error| match error {
        Error::OutOfMemory { .. } => REFUSED.store(true, std::sync::atomic::Ordering::Relaxed),
        _ if REFUSED.load(std::sync::atomic::Ordering::Relaxed) => (),
        error => panic!("wgpu error: {error}"),
    }));
}
/// Whether the card has refused memory since this was last asked.
pub fn refused(device: &Device) -> bool {
    if !REFUSED.load(std::sync::atomic::Ordering::Relaxed) { return false; }
    let _ = device.poll(PollType::wait_indefinitely()); // the errors that follow from it
    REFUSED.swap(false, std::sync::atomic::Ordering::Relaxed)
}
/// After how many pictures the card has surely done what was asked before the first of them: no more than three are on their way at once.
/// An answer fetched sooner holds up everything that is sent after it, until the card has drawn all that was sent before.
pub const DONE_AFTER: u32 = 4;
/// What BUFFER holds, once the card is done; nothing but zeroes where it found no room.
pub fn fetched(device: &Device, buffer: &Buffer) -> Vec<u8> {
    buffer.slice(..).map_async(MapMode::Read, |_| ());
    let _ = device.poll(PollType::wait_indefinitely());
    let Ok(range) = buffer.slice(..).get_mapped_range() else { return vec![0; buffer.size() as usize] };
    let bytes = range.to_vec(); drop(range);
    buffer.unmap();
    bytes
}

/// What a world's file says to the engine in its lines that begin with an at sign.
#[derive(Clone, Copy, Debug)]
pub struct Site { pub water: f32, pub sun: [f32; 2], pub walk: [f32; 2], pub aside: i32, pub shown: i32, pub gaze: [f32; 3], pub gaze_from: f32, pub grass_from: f32, pub birds: u32, pub shoal: Option<[f32; 2]>, pub rain: bool, pub traced: bool, /** Which picture of its own it opens with: none, the street's, or the temple's. */ pub opens: usize, pub glances: bool, pub taxi: Option<[f32; 2]>, /** One that comes the other way: X, from Z, to Z. */ pub car: Option<[f32; 3]>, pub pigeons: [Option<[f32; 2]>; 4], /** Trains across the way: how high, and at what Z. */ pub trains: [Option<[f32; 2]>; 2], pub dawn: Option<[f32; 2]>, /** Cells of the field its trees stand in, across and along; none where it has no trees. */ pub trees: [u32; 2], pub lift: f32, pub bloom: f32, pub rich: f32, pub snow: bool, pub prints: [f32; 2], pub steady: f32, pub key: f32,
    /// Where one comes in, and the world one goes to with where the way there is.
    pub from: Option<Place>, pub gate: Option<(usize, Place)>,
    /// Where its dark lanterns stand, how many; and whether its gate is a door that opens only when all of them burn.
    pub lights: [[f32; 2]; 8], pub light_count: usize, pub door: bool }
impl Site {
    /// How many pixels each way share a mirrored ray.
    pub fn cell(&self) -> u32 { if self.traced { 2 } else { 1 } }
    /// Where the light comes from when so much of the night is over: where the moon was, until the sun is up.
    pub fn sun_at(&self, morning: f32, moon: V3) -> V3 { match self.dawn { Some(sun) if morning > 0.83 => Site { sun, ..*self }.sunward(), _ => moon } }
    fn cells(&self) -> String { format!("const CELL = {}; fn cell_turn(turn: u32) -> vec2i {{ let t = turn * 3u + (turn >> 2u); return vec2i(vec2u(t, t >> 1u) & vec2u({}u)); }}\n", self.cell(), self.cell() - 1) }
    pub fn sunward(&self) -> V3 { let [turn, high] = self.sun; [turn.sin() * high.cos(), high.sin(), turn.cos() * high.cos()] }
    fn of(text: &str) -> Site {
        let words = |name: &str| -> Option<Vec<f32>> { text.lines().filter_map(|l| l.strip_prefix("//@ ")?.strip_prefix(name)).next().map(|l| l.split_whitespace().filter_map(|w| w.parse().ok()).collect()) };
        let place = |n: &[f32]| (n.len() == 6).then(|| Place { at: [n[0], n[1], n[2]], yaw: n[3], half: [n[4], n[5]] });
        let to = text.lines().find_map(|l| l.strip_prefix("//@ gate ")?.split_whitespace().next()).and_then(|name| WORLDS.iter().position(|w| w.0 == name));
        let get = |name: &str, n: usize, or: f32| words(name).and_then(|w| w.get(n).copied()).unwrap_or(or);
        Site { water: get("water", 0, -1e3), sun: [get("sun", 0, 2.6), get("sun", 1, 0.95)], walk: [get("walk", 0, 8.0), get("walk", 1, 118.0)], aside: (get("walk", 2, 30.0) * 10.0) as i32, shown: (get("walk", 3, get("walk", 2, 30.0)) * 10.0) as i32, gaze: [0, 1, 2].map(|n| get("gaze", n, 0.0)), gaze_from: get("gaze", 3, 1e3),
            grass_from: get("grass", 0, 1e3), birds: get("birds", 0, get("fish", 0, 0.0)) as u32, shoal: words("fish").map(|_| [get("fish", 1, 4.0), get("fish", 2, 60.0)]), rain: words("rain").is_some(), traced: words("traced").is_some(), opens: words("traced").is_some() as usize, glances: words("glances").is_some(), pigeons: { let mut all = places(text, "//@ pigeons "); std::array::from_fn(|_| all.next()) }, trains: { let mut all = places(text, "//@ train "); std::array::from_fn(|_| all.next()) }, taxi: words("taxi").map(|_| [get("taxi", 0, 0.0), get("taxi", 1, 20.0)]), car: words("car").map(|_| [get("car", 0, 0.0), get("car", 1, 100.0), get("car", 2, 0.0)]), dawn: words("dawn").map(|_| [get("dawn", 0, 0.0), get("dawn", 1, 0.2)]), trees: [get("trees", 0, 0.0) as u32, get("trees", 1, 0.0) as u32], lift: get("lift", 0, 2.0), bloom: get("bloom", 0, 0.055), rich: get("rich", 0, 1.0), snow: words("snow").is_some(), steady: get("steady", 0, 0.94), prints: [get("prints", 0, 1.0), get("prints", 1, 0.0)], key: get("key", 0, 0.15),
            from: words("from ").and_then(|n| place(&n)), gate: to.zip(words("gate ").and_then(|n| place(&n))),
            lights: { let all: Vec<[f32; 2]> = text.lines().filter_map(|l| { let mut n = l.strip_prefix("//@ light ")?.split_whitespace().map(|w| w.parse().ok()); Some([n.next()??, n.next()??]) }).collect(); std::array::from_fn(|i| all.get(i).copied().unwrap_or_default()) },
            light_count: text.lines().filter(|l| l.starts_with("//@ light ")).count().min(8), door: text.lines().any(|l| l.trim_end() == "//@ door") }
    }
}
/// The shaders: a world, which is one file of the user's or one this was built with, and the engine's own.
fn places<'a>(text: &'a str, line: &'a str) -> impl Iterator<Item = [f32; 2]> + 'a { text.lines().filter_map(move |l| { let mut n = l.strip_prefix(line)?.split_whitespace().map(|w| w.parse().ok()); Some([n.next()??, n.next()??]) }) }
pub struct Sources { pub site: Site, pub laws: Laws, pub world: String, file: String, time: Option<std::time::SystemTime> }
pub const WORLDS: [(&str, &str); 6] = [("canyon", include_str!("worlds/canyon.wgsl")), ("city", include_str!("worlds/city.wgsl")), ("reef", include_str!("worlds/reef.wgsl")), ("snow", include_str!("worlds/snow.wgsl")), ("cave", include_str!("worlds/cave.wgsl")), ("minster", include_str!("worlds/minster.wgsl"))];
impl Sources {
    fn time(file: &str) -> Option<std::time::SystemTime> { std::fs::metadata(file).and_then(|m| m.modified()).ok() }
    /// FOLDER/WORLD.wgsl, else the world built in by that name.
    pub fn read(folder: &str, world: &str) -> Sources {
        let file = format!("{folder}/{world}.wgsl");
        let own = WORLDS.iter().find(|w| w.0 == world).unwrap_or(&WORLDS[0]).1;
        let time = Self::time(&file);
        let world = std::fs::read_to_string(&file).unwrap_or(own.to_string());
        Sources { site: Site::of(&world), laws: Laws::of(&world), world, file, time }
    }
    fn things(&self) -> String { self.world.lines().filter_map(|l| l.strip_prefix("//@ thing ")).collect::<Vec<_>>().join("\n") }
    /// The colour of its light, as its own file says it.
    pub fn dawn(&self) -> [f32; 3] {
        let mut n = self.world.split_once("const DAWN = vec3f(").map_or("", |d| d.1).split([',', ')']).map(|v| v.trim().parse().unwrap_or(0.5));
        std::array::from_fn(|_| n.next().unwrap_or(0.5))
    }
    /// The world's own file with its numbers as LAWS has them now. What stands here is known, and is not read again.
    pub fn write(&mut self, laws: &Laws) { let _ = std::fs::write(&self.file, laws.source(&self.world)); self.time = Self::time(&self.file); }
    /// The file is as it is now.
    pub fn seen(&mut self) { self.time = Self::time(&self.file); }
    pub fn changed(&self) -> bool { self.time != Self::time(&self.file) }
    /// COMMON, the world, and PART that uses it; NEAR where the picture is drawn, whose fine grain is real.
    pub fn with(&self, near: bool, part: &str) -> String { self.with_rays(near, false, part) }
    /// Without a picture, for one who has the world's numbers elsewhere than in the frame.
    pub fn bare(&self, reader: Reader, part: &str) -> String { self.for_reader(reader, false, false, part) }
    /// The same; COARSE where its mirrors look through the coarse field alone, as on a phone: the exact rays took the card's compiler ten seconds.
    pub fn with_rays(&self, near: bool, coarse: bool, part: &str) -> String { self.for_reader(Reader::Frame, near, coarse, part) }
    fn for_reader(&self, reader: Reader, near: bool, coarse: bool, part: &str) -> String {
        let s = &self.site;
        let said = format!("const WATER = {:?}; const KEY = {:?}; const RAIN = {}; const SNOW = {}; const PRINTS = vec2f({:?}, {:?}); const FISH = {}; const SHOAL = vec2f({:?}, {:?});\n", s.water, s.key, s.rain, s.snow, s.prints[0], s.prints[1], s.shoal.is_some(), s.shoal.unwrap_or_default()[0], s.shoal.unwrap_or_default()[1]);
        let said = format!("{said}const TRACED = {}; const GLANCES = {}; const LIFT = {:?}; const BLOOM = {:?}; const RICH = {:?};\n{}", s.traced, s.glances, s.lift, s.bloom, s.rich, s.cells());
        let part = &if near { format!("{part}\n{}", if s.traced { [if coarse { include_str!("wgsl/glance.wgsl") } else { include_str!("wgsl/strike.wgsl") }, include_str!("wgsl/taxi.wgsl")].concat() } else { ["fn of_car(on: Matter, p: vec3f, q: vec3f, way: vec3f, look: u32, wide: f32) -> Matter { return on; }\nfn in_train(at: vec2f, n: i32) -> vec3f { return vec3f(0); }\n", if s.glances { include_str!("wgsl/glance.wgsl") } else { "fn struck(p: vec3f, way: vec3f, soft: f32, leaves: f32) -> vec4f { return vec4f(-1.0); }\n" }].concat() }) } else { part.to_string() };
        let kept = [("fn shining(", "fn shining() -> vec3f { return SUN; }\n"), ("fn raining(", "fn raining() -> f32 { return 1.0 - burning(); }\n")].iter().filter(|(name, _)| !self.world.contains(name)).map(|k| k.1).collect::<String>();
        [include_str!("wgsl/common.wgsl"), &said, &kept, if near { "" } else { include_str!("wgsl/far.wgsl") }, include_str!("wgsl/kit.wgsl"), &self.laws.text(reader), "\n", part].concat()
    }
}

/// An eye, its right, up and ahead, and half of what it sees across and down at a metre's distance.
pub struct Camera { pub eye: V3, pub axes: [V3; 3], pub half: [f32; 2], pub sun: V3, pub time: f32, pub gate: [f32; 4] }
pub const NO_GATE: [f32; 4] = [0.0, 0.0, 0.0, -1e9];
impl Camera {
    /// WIDE is the angle of the picture's longer side, so that an upright phone sees as much.
    pub fn standing(eye: V3, yaw: f32, pitch: f32, wide: f32, shown: [u32; 2], sun: V3, time: f32) -> Camera {
        let ahead = [yaw.sin() * pitch.cos(), pitch.sin(), yaw.cos() * pitch.cos()];
        let right = [yaw.cos(), 0.0, -yaw.sin()];
        let (half, longer) = ((wide * 0.5).tan(), shown[0].max(shown[1]) as f32);
        Camera { eye, axes: [right, cross(ahead, right), ahead], half: shown.map(|s| half * s as f32 / longer), sun, time, gate: NO_GATE }
    }
}

#[derive(Clone, Copy)]
#[allow(dead_code)]
pub enum B { Uniform, Read, Write, Tex2, Tex2Raw, Tex3, Depth, DepthArray, Sampler, Compare, Store2(TextureFormat), Store3(TextureFormat) }
fn entry(binding: u32, visibility: ShaderStages, b: B) -> BindGroupLayoutEntry {
    let tex = |view_dimension, sample_type| BindingType::Texture { sample_type, view_dimension, multisampled: false };
    let float = TextureSampleType::Float { filterable: true };
    let buffer = |ty| BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None };
    let store = |format, view_dimension| BindingType::StorageTexture { access: StorageTextureAccess::WriteOnly, format, view_dimension };
    BindGroupLayoutEntry { binding, visibility, count: None, ty: match b {
        B::Uniform => buffer(BufferBindingType::Uniform),
        B::Read => buffer(BufferBindingType::Storage { read_only: true }),
        B::Write => buffer(BufferBindingType::Storage { read_only: false }),
        B::Tex2 => tex(TextureViewDimension::D2, float),
        B::Tex2Raw => tex(TextureViewDimension::D2, TextureSampleType::Float { filterable: false }),
        B::Tex3 => tex(TextureViewDimension::D3, float),
        B::Depth => tex(TextureViewDimension::D2, TextureSampleType::Depth),
        B::DepthArray => tex(TextureViewDimension::D2Array, TextureSampleType::Depth),
        B::Sampler => BindingType::Sampler(SamplerBindingType::Filtering),
        B::Compare => BindingType::Sampler(SamplerBindingType::Comparison),
        B::Store2(f) => store(f, TextureViewDimension::D2),
        B::Store3(f) => store(f, TextureViewDimension::D3),
    } }
}
pub type Item<'a> = (u32, B, BindingResource<'a>);
pub struct Pass { pub pipe: ComputePipeline, pub group: BindGroup }
// Passes of one name and module differ in what they are bound to, not in their program: it is made once, and kept for every size of the picture until another world is made.
thread_local! { static MADE: std::cell::RefCell<Vec<(ShaderModule, String, BindGroupLayout, ComputePipeline)>> = const { std::cell::RefCell::new(vec![]) }; }
impl Pass {
    pub fn new(device: &Device, module: &ShaderModule, name: &str, items: &[Item]) -> Pass {
        if let Some((layout, pipe)) = MADE.with_borrow(|made| made.iter().find(|m| m.0 == *module && m.1 == name).map(|m| (m.2.clone(), m.3.clone()))) {
            let entries: Vec<_> = items.iter().map(|(n, _, r)| BindGroupEntry { binding: *n, resource: r.clone() }).collect();
            return Pass { pipe, group: device.create_bind_group(&BindGroupDescriptor { label: None, layout: &layout, entries: &entries }) };
        }
        let (bound, group) = grouped(device, ShaderStages::COMPUTE, items);
        let layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: Some(name), bind_group_layouts: &[Some(&bound)], ..Default::default() });
        let pipe = device.create_compute_pipeline(&ComputePipelineDescriptor { label: Some(name), layout: Some(&layout), module, entry_point: Some(name), compilation_options: Default::default(), cache: None });
        MADE.with_borrow_mut(|made| made.push((module.clone(), name.into(), bound, pipe.clone())));
        Pass { pipe, group }
    }
    pub fn run(&self, pass: &mut ComputePass, x: u32, y: u32, z: u32) {
        pass.set_pipeline(&self.pipe);
        pass.set_bind_group(0, &self.group, &[]);
        pass.dispatch_workgroups(x, y, z);
    }
}
pub fn grouped(device: &Device, stage: ShaderStages, items: &[Item]) -> (BindGroupLayout, BindGroup) {
    let entries: Vec<_> = items.iter().map(|(n, b, _)| entry(*n, stage, *b)).collect();
    let layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &entries });
    let entries: Vec<_> = items.iter().map(|(n, _, r)| BindGroupEntry { binding: *n, resource: r.clone() }).collect();
    let group = device.create_bind_group(&BindGroupDescriptor { label: None, layout: &layout, entries: &entries });
    (layout, group)
}
fn tex(view: &TextureView) -> BindingResource<'_> { BindingResource::TextureView(view) }

const HDR: TextureFormat = TextureFormat::Rgba16Float;
const TUFTS: u32 = 8100; // of grass 900, then of trees twelve lists of 600
const GRASS: usize = 900;
/// The plants of a world that has changed, looked for a few milliseconds a picture; the old ones stand until then.
struct Planting { seed: u32, tried: u32, tufts: Vec<[f32; 4]> }
impl Planting { fn new() -> Planting { Planting { seed: 77, tried: 0, tufts: vec![] } } }
const BLADES: u32 = 40;
const BOUGH: [u32; 3] = [72, 36, 12]; // vertices of a tree's bough, from near to far
const WHALE: u32 = 96; // parts of it, where there are fish
const MOTES: u32 = 6000; // of dust or drops of rain; birds after them
const AIR: [u32; 3] = [160, 90, 64];
const CASCADES: [f32; 3] = [7.0, 24.0, 90.0];
const STAGES: [&str; 8] = ["cull and draw", "again", "shadows", "probes", "air", "shade", "resolve", "finish"];

/// What a renderer has on the card, in the order it was made, so that the next one from other sources takes it over.
#[derive(Default)]
pub struct Kept { buffers: Vec<Buffer>, textures: Vec<Texture>, at: [usize; 2], modules: Vec<(String, ShaderModule)>, pub bytes: u64 }
impl Kept {
    pub fn buffer(&mut self, device: &Device, size: u64, usage: BufferUsages) -> Buffer {
        self.bytes += size;
        self.at[0] += 1;
        if self.buffers.len() < self.at[0] { self.buffers.push(device.create_buffer(&BufferDescriptor { label: None, size, usage, mapped_at_creation: false })); }
        self.buffers[self.at[0] - 1].clone()
    }
    pub fn texture(&mut self, make: impl FnOnce() -> Texture) -> Texture {
        self.at[1] += 1;
        if self.textures.len() < self.at[1] { self.textures.push(make()); }
        self.textures[self.at[1] - 1].clone()
    }
    /// The shader TEXT, compiled once.
    pub fn module(&mut self, device: &Device, text: String) -> ShaderModule {
        if let Some((_, module)) = self.modules.iter().find(|m| m.0 == text) { return module.clone(); }
        let module = device.create_shader_module(ShaderModuleDescriptor { label: None, source: ShaderSource::Wgsl(text.as_str().into()) });
        self.modules.push((text, module.clone()));
        module
    }
    /// The same programs, and nothing else.
    pub fn programs(&self) -> Kept { Kept { modules: self.modules.clone(), ..Default::default() } }
    fn again(mut self) -> Kept { self.at = [0; 2]; self.bytes = 0; self }
}
pub fn texture(device: &Device, size: [u32; 3], mips: u32, format: TextureFormat, usage: TextureUsages, three: bool) -> Texture {
    device.create_texture(&TextureDescriptor { label: None, size: Extent3d { width: size[0], height: size[1], depth_or_array_layers: size[2] }, mip_level_count: mips, sample_count: 1,
        dimension: if three { TextureDimension::D3 } else { TextureDimension::D2 }, format, usage, view_formats: &[] })
}
fn whole(t: &Texture) -> TextureView { t.create_view(&Default::default()) }
fn mip(t: &Texture, level: u32) -> TextureView { t.create_view(&TextureViewDescriptor { base_mip_level: level, mip_level_count: Some(1), ..Default::default() }) }

/// One of the card's lists of what to draw: the camera's two and a shadow's.
pub struct View { uniform: Buffer, clear: Pass, weigh: Pass, settle: Pass, cull: Pass, finish: Pass, expand: Pass, draw: BindGroup, things: BindGroup, life: BindGroup }

/// What depends on the size of the picture.
struct Sized_ {
    drawn: [u32; 2], shown: [u32; 2], /** The last two pictures, whole. */ past: [TextureView; 2],
    depth: TextureView, surface: TextureView, colour: TextureView, pyramid: [u32; 3], pyramid_view: TextureView,
    views: Vec<View>, first: Pass, next: Vec<Pass>,
    breathe: [Pass; 2], gather: [Pass; 2], shade: [Pass; 2], mirror: [Pass; 2], polish: [Pass; 2], resolve: [Pass; 2],
    halve: Vec<[Pass; 2]>, widen: Vec<Pass>, measure: Pass, pack: Option<Pass>, show: [BindGroup; 2], glow: Vec<[u32; 2]>,
}

pub struct Renderer {
    device: Device, queue: Queue, format: TextureFormat,
    pub settings: Settings,
    modules: Vec<ShaderModule>,
    frame: Buffer, work: Buffer, list: Buffer, seen: Buffer, indices: Buffer, meter: Buffer, strain: Buffer,
    tufts: Buffer, tuft_count: u32, planting: Option<Planting>, grass: RenderPipeline, grass_shadow: RenderPipeline, flying: RenderPipeline, trees: Option<([RenderPipeline; 2], Pass, Buffer)>, life_layout: BindGroupLayout,
    things: Buffer, looks: Buffer, own: String, pub lit: u32, burning_all: (f32, f32), /** How much of the night is over, 0 to 1, in a world that has a dawn. */ pub morning: f32, pub taxi: Option<crate::taxi::Taxi>, pub other: Option<crate::taxi::Taxi>, pub pigeons: crate::pigeons::Pigeons, pub trains: Vec<crate::train::Train>, last_time: f32, said: String, given: Vec<Thing>, walkers: crate::things::Walkers, moving: Vec<Thing>, standing: Vec<Thing>, thing_count: u32,
    /// Paper lanterns that rise: how many, from around where, and since when.
    pub rising: Option<(u32, V3, f32)>, sky: u32,
    /// Whether the eye carries a lamp, and how many others burn.
    pub lamp: bool, burning: u32,
    /// Where it set its last foot, and how many it has set.
    trod: V3, steps: u32, thing_pipes: [RenderPipeline; 2],
    solid: RenderPipeline, shadow_pipe: RenderPipeline, show_pipe: RenderPipeline,
    shadow_layers: Vec<TextureView>, shadow_map: TextureView,
    probe_size: [u32; 3], probe_views: Vec<TextureView>, sunlight: Pass, trace: Pass, light_out: Pass,
    air_slices: [TextureView; 2], air_sum: TextureView, noise: TextureView, signs: TextureView, hollow: TextureView,
    smoothly: Sampler, again: Sampler, compare: Sampler,
    sized: Option<Sized_>, feeler: Option<crate::hold::Feeler>, /** The picture of the other size, while a hand pulls, and how the small worlds are seen in it. */ spare: Option<(Sized_, [Vec<View>; 2])>,
    pub hold: Option<Hold>, /** A small world stands in for the full one, which is being made. */ pub stands_in: bool, filling: bool, /** How many pictures long the number has stayed; how new the rock in the picture is, 1 as it changes. */ calm: u32, fresh: f32, /** Small worlds made so far. */ turned: u32, /** Pictures since this world is drawn, whatever their size. */ age: u32, /** Somebody has pressed already: the hand comes before the rest of the world. */ pub wanted: bool, /** What the last picture did beside drawing, to say why it took long. */ pub did: String, /** The card has the times of a picture and not said them yet. */ telling: Option<std::sync::Arc<std::sync::atomic::AtomicU32>>, /** In how many pictures they are fetched. */ telling_in: u32, /** How many parts of a small world are made in a frame; how many pictures long it is not tried with one more, and how long after the next late one. */ pub quick: u32, pub careful: [u32; 2],
    hand: Option<(TextureView, Buffer)>, // the picture, and it with its depth for another program
    number: u32, /** Whether the time of day is on its way. */ dawning: bool, last: M4, last_cascades: [M4; 3], light_from: V3, keep: f32, rounds: f32,
    pub world: World, pub site: Site, kept: Kept,
    pub lod_pixels: f32,
    /// How much of what costs the same at every size is left out for a slow card: 0 nothing, 4 the most.
    pub less: u32,
    queries: Option<(QuerySet, Buffer, Buffer)>, period: f32, tally: Buffer,
    /// Whether the next frames are timed and their triangles counted.
    pub measuring: bool,
    /// The last frame's milliseconds of the processor: telling the card its numbers, writing the commands, handing them over.
    pub spent: [f32; 3],
    pub bytes: u64,
}

impl Renderer {
    pub fn new(device: Device, queue: Queue, format: TextureFormat, settings: Settings, sources: &Sources, timed: bool) -> Renderer {
        let new = Self::with(device, queue, format, settings, sources, timed, Kept::default());
        new.queue.write_buffer(&new.looks, 0, &[0; 16 * (513 + crate::things::LIGHTS * 2 + crate::things::PEOPLE + crate::things::PRINTS)]);
        new
    }
    fn with(device: Device, queue: Queue, format: TextureFormat, settings: Settings, sources: &Sources, timed: bool, mut kept: Kept) -> Renderer {
        MADE.with_borrow_mut(Vec::clear);
        // What is uploaded goes first: it takes packets of its own, and between the programs it would part them into two lots, the second made only after the first.
        let noise = kept.texture(|| make_noise(&device, &queue));
        let signs = whole(&kept.texture(|| {
            let t = texture(&device, [2048, 1152, 1], 1, TextureFormat::R8Unorm, TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, false); fill(&queue, &t, 0, [2048, 1152, 1], 1, include_bytes!("signs.bin")); t
        }));
        let mut source = |text: String| kept.module(&device, text);
        let common = include_str!("wgsl/common.wgsl");
        let modules = vec![
            source([common, include_str!("wgsl/cull.wgsl")].concat()), source(include_str!("wgsl/draw.wgsl").into()), source(include_str!("wgsl/pyramid.wgsl").into()),
            source(sources.with(false, include_str!("wgsl/probes.wgsl"))), source(sources.with_rays(true, settings.alone, include_str!("wgsl/shade.wgsl"))), source(include_str!("wgsl/gather.wgsl").into()),
            source([common, include_str!("wgsl/resolve.wgsl")].concat()), source(sources.with(false, include_str!("wgsl/finish.wgsl"))), source(sources.with(false, include_str!("wgsl/life.wgsl"))),
            source([common, include_str!("wgsl/things.wgsl")].concat()), source([common, &sources.site.cells(), include_str!("wgsl/polish.wgsl")].concat()),
        ];
        let world = World::new(&device, &settings, sources, &mut kept);
        let mut empty = |size: u64, usage| kept.buffer(&device, size, usage);
        let count = settings.clusters as u64;
        let frame = empty(IN_FRAME + ROWS as u64 * 16, BufferUsages::UNIFORM | BufferUsages::COPY_DST);
        let work = empty(96, BufferUsages::STORAGE | BufferUsages::INDIRECT | BufferUsages::COPY_SRC);
        let list = empty(65536 * 8, BufferUsages::STORAGE);
        let seen = empty(count * 4, BufferUsages::STORAGE);
        let indices = empty(settings.triangles as u64 * 12, BufferUsages::STORAGE | BufferUsages::INDEX);
        let meter = empty(16, BufferUsages::STORAGE);
        let tally = empty(20, BufferUsages::COPY_DST | BufferUsages::MAP_READ);
        let strain = empty(16, BufferUsages::STORAGE);

        let smoothly = device.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, ..Default::default() });
        let again = device.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, mipmap_filter: MipmapFilterMode::Linear,
            address_mode_u: AddressMode::Repeat, address_mode_v: AddressMode::Repeat, address_mode_w: AddressMode::Repeat, ..Default::default() });
        let compare = device.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, compare: Some(CompareFunction::GreaterEqual), ..Default::default() });

        // The two ways a cluster is drawn.
        let draw_entries: Vec<_> = [B::Uniform, B::Read, B::Read, B::Read].iter().enumerate().map(|(n, b)| entry(n as u32, ShaderStages::VERTEX, *b)).collect();
        let draw_layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &draw_entries });
        let draw_layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&draw_layout)], ..Default::default() });
        let raster = |name: &str, layout: &PipelineLayout, module: &ShaderModule, vertex: &str, fragment: Option<&str>, format: Option<TextureFormat>, depth: bool| { let targets = [format.map(|format| ColorTargetState { format, blend: None, write_mask: ColorWrites::ALL })]; device.create_render_pipeline(&RenderPipelineDescriptor {
            label: Some(name), layout: Some(layout),
            vertex: VertexState { module, entry_point: Some(vertex), compilation_options: Default::default(), buffers: &[] },
            primitive: PrimitiveState { cull_mode: (fragment.is_some() && depth).then_some(Face::Back), ..Default::default() },
            depth_stencil: depth.then(|| DepthStencilState { format: TextureFormat::Depth32Float, depth_write_enabled: Some(true), depth_compare: Some(CompareFunction::Greater), stencil: Default::default(), bias: Default::default() }),
            multisample: Default::default(),
            fragment: fragment.map(|f| FragmentState { module, entry_point: Some(f), compilation_options: Default::default(), targets: &targets }),
            multiview_mask: None, cache: None,
        }) };
        let solid = raster("solid", &draw_layout, &modules[1], "solid", Some("surface"), Some(TextureFormat::Rgba8Unorm), true);
        let shadow_pipe = raster("shadow", &draw_layout, &modules[1], "shade_only", None, None, true);
        let life_entries = [B::Uniform, B::Uniform, B::Read, B::Tex3, B::Sampler, B::Tex3, B::Tex3, B::Tex3].iter().enumerate().map(|(n, b)| entry(n as u32, ShaderStages::VERTEX_FRAGMENT, *b)).collect::<Vec<_>>();
        let life_layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &life_entries });
        let living = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&life_layout)], ..Default::default() });
        let alive = |vertex: &str, fragment: Option<(&str, TextureFormat, Option<BlendState>)>| { let targets = [fragment.map(|(_, format, blend)| ColorTargetState { format, blend, write_mask: ColorWrites::ALL })]; device.create_render_pipeline(&RenderPipelineDescriptor {
            label: Some(vertex), layout: Some(&living),
            vertex: VertexState { module: &modules[8], entry_point: Some(vertex), compilation_options: Default::default(), buffers: &[] }, primitive: Default::default(),
            depth_stencil: Some(DepthStencilState { format: TextureFormat::Depth32Float, depth_write_enabled: Some(vertex != "flying"), depth_compare: Some(CompareFunction::Greater), stencil: Default::default(), bias: Default::default() }),
            multisample: Default::default(), fragment: fragment.map(|(f, ..)| FragmentState { module: &modules[8], entry_point: Some(f), compilation_options: Default::default(), targets: &targets }), multiview_mask: None, cache: None }) };
        let grass = alive("grass", Some(("grass_surface", TextureFormat::Rgba8Unorm, None)));
        let grass_shadow = alive("grass_shade", None);
        let flying = alive("flying", Some(("speck", HDR, Some(BlendState::PREMULTIPLIED_ALPHA_BLENDING))));
        let tufts = empty(TUFTS as u64 * 16, BufferUsages::STORAGE | BufferUsages::COPY_DST);
        let calls = empty(12 * 16, BufferUsages::STORAGE | BufferUsages::INDIRECT | BufferUsages::COPY_DST);
        let trees = (sources.site.trees[0] > 0).then(|| {
            let module = device.create_shader_module(ShaderModuleDescriptor { label: Some("trees"), source: ShaderSource::Wgsl(sources.with(false, &format!("const TREES = vec2i({}, {}); const BOUGHS = vec3u({});\n{}", sources.site.trees[0], sources.site.trees[1], settings.boughs.map(|b| b.to_string()).join(", "), include_str!("wgsl/trees.wgsl"))).into()) });
            let drawn = [("bough_surface", Some(TextureFormat::Rgba8Unorm)), ("bough_shadow", None)].map(|(name, format)| device.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(name), layout: Some(&living), vertex: VertexState { module: &module, entry_point: Some("bough"), compilation_options: Default::default(), buffers: &[] }, primitive: Default::default(),
                depth_stencil: Some(DepthStencilState { format: TextureFormat::Depth32Float, depth_write_enabled: Some(true), depth_compare: Some(CompareFunction::Greater), stencil: Default::default(), bias: Default::default() }),
                multisample: Default::default(), multiview_mask: None, cache: None,
                fragment: Some(FragmentState { module: &module, entry_point: Some(name), compilation_options: Default::default(), targets: format.map(|f| Some(f.into())).as_slice() }) }));
            (drawn, Pass::new(&device, &module, "pick", &[(0, B::Uniform, frame.as_entire_binding()), (8, B::Write, tufts.as_entire_binding()), (9, B::Write, calls.as_entire_binding())]), calls)
        });
        let things = empty(crate::things::MOST as u64 * 80, BufferUsages::STORAGE | BufferUsages::COPY_DST);
        let looks = empty((513 + crate::things::LIGHTS as u64 * 2 + crate::things::PEOPLE as u64 + crate::things::PRINTS as u64 + 2) * 16, BufferUsages::STORAGE | BufferUsages::COPY_DST);
        let thing_entries: Vec<_> = [B::Uniform, B::Uniform, B::Read].iter().enumerate().map(|(n, b)| entry(n as u32, ShaderStages::VERTEX_FRAGMENT, *b)).collect();
        let thing_layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &thing_entries });
        let thing_layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&thing_layout)], ..Default::default() });
        let thing_pipes = [("thing", Some(TextureFormat::Rgba8Unorm)), ("thing_shade", None)].map(|(name, format)| device.create_render_pipeline(&RenderPipelineDescriptor {
            label: Some(name), layout: Some(&thing_layout), vertex: VertexState { module: &modules[9], entry_point: Some("box"), compilation_options: Default::default(), buffers: &[] },
            primitive: PrimitiveState { cull_mode: Some(Face::Back), ..Default::default() }, // the far sides, so that the eye may be inside the box
            depth_stencil: Some(DepthStencilState { format: TextureFormat::Depth32Float, depth_write_enabled: Some(true), depth_compare: Some(CompareFunction::Greater), stencil: Default::default(), bias: Default::default() }),
            multisample: Default::default(), multiview_mask: None, cache: None,
            fragment: Some(FragmentState { module: &modules[9], entry_point: Some(name), compilation_options: Default::default(), targets: format.map(|f| Some(f.into())).as_slice() }) }));
        let show_entries: Vec<_> = [B::Uniform, B::Tex2, B::Sampler, B::Tex2, B::Read].iter().enumerate().map(|(n, b)| entry(n as u32, ShaderStages::FRAGMENT, *b)).collect();
        let show_layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &show_entries });
        let show_layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&show_layout)], ..Default::default() });
        let show_pipe = raster("show", &show_layout, &modules[7], "screen", Some("show"), Some(format), false);

        let shadow = kept.texture(|| texture(&device, [settings.shadow, settings.shadow, 3], 1, TextureFormat::Depth32Float, TextureUsages::RENDER_ATTACHMENT | TextureUsages::TEXTURE_BINDING, false));
        let shadow_layers = (0..3).map(|n| shadow.create_view(&TextureViewDescriptor { dimension: Some(TextureViewDimension::D2), base_array_layer: n, array_layer_count: Some(1), ..Default::default() })).collect();
        let shadow_map = shadow.create_view(&TextureViewDescriptor { dimension: Some(TextureViewDimension::D2Array), ..Default::default() });
        kept.bytes += (settings.shadow as u64).pow(2) * 12;

        // The probes that hold the light, and the noise all that is small is made of.
        let probe_size = probe_size(settings.probe);
        let probe_count = probe_size.iter().map(|n| *n as u64).product::<u64>();
        let mut probe_views = vec![];
        for _ in 0..4 { probe_views.push(whole(&kept.texture(|| texture(&device, probe_size, 1, HDR, TextureUsages::TEXTURE_BINDING | TextureUsages::STORAGE_BINDING, true)))); }
        let light = kept.buffer(&device, probe_count * 48, BufferUsages::STORAGE);
        kept.bytes += probe_count * 32;
        let (field, noise) = (whole(&world.volume), whole(&noise));
        let f = B::Store3(HDR);
        let s = BindingResource::Sampler(&smoothly);
        let base: [Item; 3] = [(0, B::Uniform, frame.as_entire_binding()), (1, B::Tex3, tex(&field)), (2, B::Sampler, s.clone())];
        let sunlight = Pass::new(&device, &modules[3], "sunlight", &[&base[..], &[(12, f, tex(&probe_views[3]))]].concat());
        let trace = Pass::new(&device, &modules[3], "trace", &[&base[..], &[(3, B::Read, world.open.as_entire_binding()), (4, B::Write, light.as_entire_binding()),
            (5, B::Tex3, tex(&probe_views[0])), (6, B::Tex3, tex(&probe_views[1])), (7, B::Tex3, tex(&probe_views[2])), (8, B::Tex3, tex(&probe_views[3]))]].concat());
        let feeler = crate::hold::Feeler::new(&device, sources);
        let light_out = Pass::new(&device, &modules[3], "show", &[base[0].clone(), (3, B::Read, world.open.as_entire_binding()), (4, B::Write, light.as_entire_binding()),
            (9, f, tex(&probe_views[0])), (10, f, tex(&probe_views[1])), (11, f, tex(&probe_views[2]))]);
        let mut air = || whole(&kept.texture(|| texture(&device, AIR, 1, HDR, TextureUsages::TEXTURE_BINDING | TextureUsages::STORAGE_BINDING, true)));
        let queries = timed.then(|| {
            let n = STAGES.len() as u32 + 1;
            (device.create_query_set(&QuerySetDescriptor { label: None, ty: QueryType::Timestamp, count: n }),
             device.create_buffer(&BufferDescriptor { label: None, size: n as u64 * 8, usage: BufferUsages::QUERY_RESOLVE | BufferUsages::COPY_SRC, mapped_at_creation: false }),
             device.create_buffer(&BufferDescriptor { label: None, size: n as u64 * 8, usage: BufferUsages::MAP_READ | BufferUsages::COPY_DST, mapped_at_creation: false }))
        });
        let period = queue.get_timestamp_period();
        let (air_slices, air_sum) = ([air(), air()], air());
        let bytes = kept.bytes;
        let numbers = sources.laws.numbers(); world.told(&queue, &numbers); queue.write_buffer(&frame, IN_FRAME, bytemuck::cast_slice(&numbers));
        Renderer { air_slices, air_sum, kept, device, queue, format, settings, modules, frame, work, list, seen, indices, meter, strain, tufts, trees, tuft_count: 0, planting: None, things, looks, own: sources.things(), lit: 0, burning_all: (0.0, 0.0), morning: 0.0, taxi: sources.site.taxi.map(|[x, z]| crate::taxi::Taxi::new(x, z, 1.0)), other: sources.site.car.map(|[x, z, _]| crate::taxi::Taxi::new(x, z, -1.0)), last_time: 0.0, trains: sources.site.trains.into_iter().flatten().enumerate().map(|(n, at)| crate::train::Train::new(at, n)).collect(), pigeons: crate::pigeons::Pigeons::new(sources.site.pigeons.into_iter().flatten().collect()), said: String::new(), given: vec![], walkers: Default::default(), moving: vec![], standing: vec![], thing_count: 0, rising: None, sky: 0, lamp: false, burning: 0, trod: [0.0; 3], steps: 0, thing_pipes, grass, grass_shadow, flying, life_layout, solid, shadow_pipe, show_pipe, shadow_layers, shadow_map,
            probe_size, probe_views, sunlight, trace, light_out, noise, signs, hollow: field.clone(), smoothly, again, compare, sized: None, spare: None, feeler: Some(feeler), hold: None, stands_in: false, filling: false, turned: 0, age: 0, wanted: false, did: String::new(), telling: None, telling_in: 0, quick: 1, careful: [0, 40], calm: 0, fresh: 0.0, hand: None, number: 0, dawning: false, last: [0.0; 16], last_cascades: [[0.0; 16]; 3], world, site: sources.site, light_from: [0.0; 3], keep: 0.0, rounds: 0.0, lod_pixels: 1.3, less: 0, queries, period, tally, measuring: false, spent: [0.0; 3], bytes }
    }

    /// A world's five views: the eye's two and the sun's three.
    fn views(&self, world: &World, pyramid_view: &TextureView) -> Vec<View> {
        let d = &self.device;
        (0..5).map(|_| {
            let uniform = d.create_buffer(&BufferDescriptor { label: None, size: 112, usage: BufferUsages::UNIFORM | BufferUsages::COPY_DST, mapped_at_creation: false });
            let u = (1, B::Uniform, uniform.as_entire_binding());
            let w = (3, B::Write, self.work.as_entire_binding());
            let c = (2, B::Read, world.clusters.as_entire_binding());
            let l = (4, B::Write, self.list.as_entire_binding());
            let m = &self.modules[0];
            let entries: Vec<_> = [B::Uniform, B::Read, B::Read, B::Read].iter().enumerate().map(|(n, b)| entry(n as u32, ShaderStages::VERTEX, *b)).collect();
            let layout = d.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &entries });
            let bound = [&uniform, &world.clusters, &self.list, &world.vertices];
            let entries: Vec<_> = bound.iter().enumerate().map(|(n, b)| BindGroupEntry { binding: n as u32, resource: b.as_entire_binding() }).collect();
            View {
                clear: Pass::new(d, m, "clear", &[w.clone()]),
                cull: Pass::new(d, m, "cull", &[(0, B::Uniform, self.frame.as_entire_binding()), u.clone(), c.clone(), w.clone(), l.clone(), (5, B::Write, self.seen.as_entire_binding()), (6, B::Tex2Raw, tex(pyramid_view)), (8, B::Write, self.indices.as_entire_binding()), (9, B::Read, world.made.as_entire_binding()), (10, B::Write, self.strain.as_entire_binding())]),
                weigh: Pass::new(d, m, "weigh", &[(0, B::Uniform, self.frame.as_entire_binding()), u.clone(), c.clone(), w.clone(), (5, B::Write, self.seen.as_entire_binding()), (6, B::Tex2Raw, tex(pyramid_view)), (9, B::Read, world.made.as_entire_binding()), (10, B::Write, self.strain.as_entire_binding())]),
                settle: Pass::new(d, m, "settle", &[u.clone(), w.clone(), (10, B::Write, self.strain.as_entire_binding())]),
                finish: Pass::new(d, m, "finish", &[u, w, (10, B::Write, self.strain.as_entire_binding())]),
                expand: Pass::new(d, m, "expand", &[c, l, (7, B::Read, world.quads.as_entire_binding()), (8, B::Write, self.indices.as_entire_binding())]),
                draw: d.create_bind_group(&BindGroupDescriptor { label: None, layout: &layout, entries: &entries }),
                life: d.create_bind_group(&BindGroupDescriptor { label: None, layout: &self.life_layout, entries: &[self.frame.as_entire_binding(), uniform.as_entire_binding(), self.tufts.as_entire_binding(), tex(&self.probe_views[3]), BindingResource::Sampler(&self.smoothly), tex(&self.probe_views[0]), tex(&self.probe_views[1]), tex(&self.probe_views[2])]
                    .into_iter().enumerate().map(|(n, resource)| BindGroupEntry { binding: n as u32, resource }).collect::<Vec<_>>() }),
                things: d.create_bind_group(&BindGroupDescriptor { label: None, layout: &self.thing_pipes[0].get_bind_group_layout(0), entries: &[&self.frame, &uniform, &self.things].iter().enumerate().map(|(n, b)| BindGroupEntry { binding: n as u32, resource: b.as_entire_binding() }).collect::<Vec<_>>() }),
                uniform,
            }
        }).collect()
    }
    /// PAST: the pictures of another size it goes on from, or the still water, which shows what was drawn before, would be black at first.
    fn size(&self, drawn: [u32; 2], shown: [u32; 2], past: Option<[TextureView; 2]>) -> Sized_ {
        let d = &self.device;
        let read = TextureUsages::TEXTURE_BINDING;
        let store = read | TextureUsages::STORAGE_BINDING;
        let depth = whole(&texture(d, [drawn[0], drawn[1], 1], 1, TextureFormat::Depth32Float, read | TextureUsages::RENDER_ATTACHMENT, false));
        let surface = whole(&texture(d, [drawn[0], drawn[1], 1], 1, TextureFormat::Rgba8Unorm, read | TextureUsages::RENDER_ATTACHMENT, false));
        let half = |n: u32| (n / 2).next_power_of_two().max(2) / if (n / 2).is_power_of_two() { 1 } else { 2 };
        let (pw, ph) = (half(drawn[0]), half(drawn[1]));
        let mips = pw.max(ph).ilog2() + 1;
        let pyramid = texture(d, [pw, ph, 1], mips, TextureFormat::R32Float, store, false);
        let pyramid_view = whole(&pyramid);
        let r32 = B::Store2(TextureFormat::R32Float);
        let first = Pass::new(d, &self.modules[2], "first", &[(0, B::Depth, tex(&depth)), (2, r32, tex(&mip(&pyramid, 0)))]);
        let next = (1..mips).map(|m| Pass::new(d, &self.modules[2], "next", &[(1, B::Tex2Raw, tex(&mip(&pyramid, m - 1))), (2, r32, tex(&mip(&pyramid, m)))])).collect();
        let views = self.views(&self.world, &pyramid_view);
        let frame = (0, B::Uniform, self.frame.as_entire_binding());
        let smoothly = BindingResource::Sampler(&self.smoothly);
        let hdr = |size: [u32; 2]| whole(&texture(d, [size[0], size[1], 1], 1, HDR, store, false));
        let colour = whole(&texture(d, [drawn[0], drawn[1], 1], 1, HDR, store | TextureUsages::RENDER_ATTACHMENT, false));
        let past = past.unwrap_or_else(|| [hdr(shown), hdr(shown)]); let cells = drawn.map(|n| (n / self.site.cell()).max(1));
        let (plain, aims, rays, share, kept) = (hdr(drawn), hdr(drawn), hdr(cells), hdr(drawn), [hdr(drawn), hdr(drawn)]);
        let lights = |air: Option<&TextureView>| -> Vec<Item> {
            let _ = air;
            vec![frame.clone(), (3, B::DepthArray, tex(&self.shadow_map)), (4, B::Compare, BindingResource::Sampler(&self.compare)), (5, B::Sampler, smoothly.clone()),
                (6, B::Tex3, tex(&self.probe_views[0])), (7, B::Tex3, tex(&self.probe_views[1])), (8, B::Tex3, tex(&self.probe_views[2])), (9, B::Tex3, tex(&self.probe_views[3])),
                (10, B::Tex3, tex(&self.noise)), (11, B::Sampler, BindingResource::Sampler(&self.again))]
        };
        let m = &self.modules;
        let store2 = B::Store2(HDR);
        let store3 = B::Store3(HDR);
        let two = |f: &dyn Fn(usize) -> Pass| [f(0), f(1)];
        let breathe = two(&|n| Pass::new(d, &m[4], "breathe", &[lights(None), vec![(14, store3, tex(&self.air_slices[n])), (15, B::Tex3, tex(&self.air_slices[1 - n]))]].concat()));
        let gather = two(&|n| Pass::new(d, &m[5], "gather", &[(0, B::Tex3, tex(&self.air_slices[n])), (1, store3, tex(&self.air_sum))]));
        let shade = two(&|n| Pass::new(d, &m[4], "shade", &[lights(None), vec![(1, B::Depth, tex(&depth)), (2, B::Tex2, tex(&surface)), (12, B::Tex3, tex(&self.air_sum)), (13, store2, tex(&plain)), (16, B::Tex2, tex(&past[1 - n])), (17, B::Read, self.looks.as_entire_binding()),
            (18, B::Tex3, tex(&self.hollow)), (19, B::Tex2, tex(&self.signs)), (20, store2, tex(&aims)), (21, store2, tex(&share))]].concat()));
        let mirror = two(&|n| Pass::new(d, &m[4], "reflect_", &[lights(None), vec![(1, B::Depth, tex(&depth)), (2, B::Tex2, tex(&surface)), (12, B::Tex3, tex(&self.air_sum)), (16, B::Tex2, tex(&past[1 - n])), (17, B::Read, self.looks.as_entire_binding()),
            (18, B::Tex3, tex(&self.hollow)), (19, B::Tex2, tex(&self.signs)), (20, store2, tex(&rays)), (22, B::Tex2, tex(&aims))]].concat()));
        let polish = two(&|n| Pass::new(d, &m[10], "polish", &[frame.clone(), (1, B::Tex2, tex(&plain)), (2, B::Tex2, tex(&rays)), (3, B::Tex2, tex(&share)), (4, B::Depth, tex(&depth)), (5, B::Tex2, tex(&surface)), (6, B::Tex2, tex(&kept[1 - n])), (7, B::Sampler, smoothly.clone()), (8, store2, tex(&kept[n])), (9, store2, tex(&colour))]));
        let resolve = two(&|n| Pass::new(d, &m[6], "resolve", &[frame.clone(), (1, B::Tex2, tex(&colour)), (2, B::Depth, tex(&depth)), (3, B::Tex2, tex(&past[1 - n])), (4, B::Sampler, smoothly.clone()), (5, store2, tex(&past[n]))]));
        let glow: Vec<[u32; 2]> = (1..=6).map(|n| shown.map(|s| (s >> n).max(1))).collect();
        let down: Vec<_> = glow.iter().map(|s| hdr(*s)).collect();
        let up: Vec<_> = glow.iter().map(|s| hdr(*s)).collect();
        let halve = (0..6).map(|n| two(&|k| Pass::new(d, &m[7], "halve", &[(1, B::Tex2, tex(if n == 0 { &past[k] } else { &down[n - 1] })), (2, B::Sampler, smoothly.clone()), (5, store2, tex(&down[n]))]))).collect();
        let widen = (0..5).map(|n| Pass::new(d, &m[7], "widen", &[(1, B::Tex2, tex(&down[n])), (2, B::Sampler, smoothly.clone()), (3, B::Tex2, tex(if n == 4 { &down[5] } else { &up[n + 1] })), (5, store2, tex(&up[n]))])).collect();
        let measure = Pass::new(d, &m[7], "measure", &[frame.clone(), (1, B::Tex2, tex(&down[5])), (6, B::Write, self.meter.as_entire_binding())]);
        let show = [0, 1].map(|k| grouped(d, ShaderStages::FRAGMENT, &[frame.clone(), (1, B::Tex2, tex(&past[k])), (2, B::Sampler, smoothly.clone()), (3, B::Tex2, tex(&up[0])), (4, B::Read, self.meter.as_entire_binding())]).1);
        let pack = self.hand.as_ref().map(|(picture, buffer)| {
            let module = d.create_shader_module(ShaderModuleDescriptor { label: Some("hand"), source: ShaderSource::Wgsl(concat!(include_str!("wgsl/common.wgsl"), include_str!("wgsl/hand.wgsl")).into()) });
            Pass::new(d, &module, "hand", &[frame.clone(), (1, B::Tex2, tex(picture)), (2, B::Depth, tex(&depth)), (3, B::Write, buffer.as_entire_binding())])
        });
        Sized_ { drawn, shown, past, depth, surface, colour, pyramid: [pw, ph, mips], pyramid_view, views, first, next, breathe, gather, shade, mirror, polish, resolve, halve, widen, measure, pack, show, glow }
    }

    /// Everything a picture of that size takes. Before the first wait for the card its programs are made along with the world's, all beside each other.
    pub fn fit(&mut self, drawn: [u32; 2], shown: [u32; 2]) {
        if self.sized.as_ref().is_none_or(|s| s.drawn != drawn || s.shown != shown) {
            let old = self.sized.take(); let past = old.as_ref().filter(|s| s.shown == shown).map(|s| s.past.clone()); if past.is_none() { self.number = 0; } let (new, views) = match self.spare.take().filter(|s| s.0.drawn == drawn && s.0.shown == shown && past.is_some()) { Some(s) => { self.did += "other size, "; s } None => { self.did += "new size, "; (self.size(drawn, shown, past), [vec![], vec![]]) } };
            self.sized = Some(new); let Some(mut h) = self.hold.take() else { return }; let views = if views[0].is_empty() { self.hold_views(&h) } else { views };
            let before = h.seen_by(views); self.spare = old.filter(|s| s.shown == shown && (!self.settings.alone || self.stands_in || h.grip.is_some())).map(|s| (s, before)); self.hold = Some(h);
        }
    }
    /// The picture a moving hand is drawn in, made before it moves. Whether that was still to do.
    pub fn prepare(&mut self, drawn: [u32; 2], shown: [u32; 2]) -> bool {
        if self.settings.alone || self.spare.as_ref().is_some_and(|s| s.0.drawn == drawn && s.0.shown == shown) || self.sized.as_ref().is_none_or(|s| s.drawn == drawn || s.shown != shown) { return false; }
        let Some(h) = &self.hold else { return false }; let new = self.size(drawn, shown, self.sized.as_ref().map(|s| s.past.clone())); let views = h.worlds().each_ref().map(|w| self.views(w, &new.pyramid_view)); self.spare = Some((new, views)); self.did += "size ahead, "; true
    }
    /// Draws the picture in OUT, SHOWN in size, from one of DRAWN pixels.
    pub fn draw(&mut self, camera: &Camera, out: Option<(&TextureView, Option<&crate::words::Words>)>, drawn: [u32; 2], shown: [u32; 2]) {
        let camera = &Camera { sun: self.site.sun_at(self.morning, camera.sun), ..*camera };
        self.fit(drawn, shown);
        self.world.stand = std::array::from_fn(|i| camera.eye[i] + [camera.axes[2][0], 0.0, camera.axes[2][2]][i] * 10.0); let free = self.hold.as_ref().is_none_or(|h| h.grip.is_none());
        if free && (self.filling || self.hold.as_ref().is_some_and(|h| h.making())) { self.follow(); } else if free && !(self.wanted && self.world.begun()) { if !self.world.ready() { self.did += "world, "; } self.world.grow(&self.device, &self.queue, false); }
        if self.stands_in && free && self.world.ready() { self.stands_in = false; self.planting = Some(Planting::new()); if let Some(h) = &mut self.hold { h.rest(); } if self.settings.alone { self.spare = None; } }
        if self.tuft_count == 0 && self.planting.is_none() && self.world.standing() { self.planting = Some(Planting::new()); }
        if let Some(mut p) = self.planting.take() {
            let start = std::time::Instant::now(); let mut done = self.plant(&mut p, 500);
            // Whole pictures made natively have theirs at once.
            while !done && (start.elapsed().as_secs_f32() < 0.003 || cfg!(not(target_arch = "wasm64")) && self.tuft_count == 0) { done = self.plant(&mut p, 500); }
            self.did += &format!("plants {:.0} ms, ", start.elapsed().as_secs_f32() * 1000.0);
            if done { self.tuft_count = p.tufts.len() as u32; self.queue.write_buffer(&self.tufts, 0, bytemuck::cast_slice(&p.tufts)); self.place(); } else { self.planting = Some(p); }
        }
        let begun = std::time::Instant::now();
        let people = crate::things::people(self.moving.iter().chain(&self.standing), camera.eye);
        self.queue.write_buffer(&self.looks, (513 + crate::things::LIGHTS as u64 * 2) * 16, bytemuck::cast_slice(&people));
        // The lamp at arm's length, so that its pool of light lies where one looks; nearer when rock is before one.
        let held = |far: f32| -> V3 { std::array::from_fn(|i| camera.eye[i] + camera.axes[0][i] * 0.35 + camera.axes[2][i] * far - [0.0, 0.25, 0.0][i]) };
        let hand = [1.3, 0.8, 0.25].map(held).into_iter().find(|&p| self.world.away(p) > 0.3).unwrap_or(held(0.0));
        let taxi = if self.taxi.is_some() { crate::taxi::LAMPS as u32 } else { 0 };
        if self.world.standing() { if let Some(taxi) = &mut self.taxi {
            let dark: Vec<V3> = self.site.lights[..self.site.light_count].iter().enumerate().filter(|(n, _)| self.lit >> n & 1 == 0).map(|(_, l)| [l[0], 0.0, l[1]]).collect();
            taxi.go((camera.time - self.last_time).clamp(0.0, 0.1), &dark, camera.eye, |p| self.world.floor(p));
            let mut lamps = taxi.lamps(); let mut at = [0.0, -100.0, 0.0, 0.0f32];
            if let (Some(car), Some([_, _, end])) = (&mut self.other, self.site.car) {
                car.come((camera.time - self.last_time).clamp(0.0, 0.1), end, camera.eye, camera.axes[2][2], |p| self.world.floor(p));
                lamps.extend(car.lamps()); at = [car.at[0], car.at[1], car.at[2], 0.0];
            }
            lamps.resize(crate::taxi::LAMPS * 2, [0.0, -100.0, 0.0, 0.1]);
            self.queue.write_buffer(&self.looks, (513 + self.burning as u64 * 2) * 16, bytemuck::cast_slice(&lamps));
            self.queue.write_buffer(&self.looks, (513 + (crate::things::LIGHTS * 2 + crate::things::PEOPLE + crate::things::PRINTS) as u64) * 16, bytemuck::cast_slice(&at));
            for t in &mut self.trains { t.go((camera.time - self.last_time).clamp(0.0, 0.1)); }
            let off = |n: usize| self.trains.get(n).map_or(0.0, |t| t.along());
            self.queue.write_buffer(&self.looks, (514 + (crate::things::LIGHTS * 2 + crate::things::PEOPLE + crate::things::PRINTS) as u64) * 16, bytemuck::cast_slice(&[off(0), off(1), 0.0, 0.0f32]));
        } }
        if self.world.standing() {
            let mut near = vec![camera.eye]; near.extend(self.taxi.iter().chain(&self.other).filter(|t| t.speed > 0.5).map(|t| t.at)); near.extend(self.walkers.all.iter().map(|w| w.at));
            self.pigeons.go((camera.time - self.last_time).clamp(0.0, 0.1), &near, |p| self.world.floor(p));
            let led = self.led(); for (t, now) in self.moving.iter_mut().rev().zip(led.into_iter().rev()) { let look = t.look; *t = now; t.look = look; }
        }
        self.last_time = camera.time;
        let at = self.taxi.as_ref().map_or([0.0, -100.0, 0.0], |t| t.at); // where the car stands, for what is drawn on it and in it
        self.queue.write_buffer(&self.looks, 512 * 16, bytemuck::cast_slice(&[(self.burning + taxi + self.lamp as u32) as f32, at[0], at[1], at[2]]));
        self.tread(camera.eye);
        if self.lamp { self.queue.write_buffer(&self.looks, (513 + (self.burning + taxi) as u64 * 2) * 16, { let much = (self.world.away(hand) / 1.2).clamp(0.2, 1.0); bytemuck::cast_slice(&[hand[0], hand[1], hand[2], 0.12, 40.0 * much, 15.0 * much, 3.6 * much, 0.0f32]) }); }
        if !self.moving.is_empty() {
            self.walkers.go(camera.time, self.site.walk, camera.eye, &self.world, &mut self.moving);
            self.queue.write_buffer(&self.things, 0, bytemuck::cast_slice(&self.moving));
        }
        if let Some((count, from, since)) = self.rising {
            let up = crate::things::rising(count.min(crate::things::MOST as u32 - self.thing_count), from, camera.time - since); self.sky = up.len() as u32;
            if !up.is_empty() { self.queue.write_buffer(&self.things, self.thing_count as u64 * 80, bytemuck::cast_slice(&up)); }
        }
        let s = self.sized.as_ref().unwrap();
        let handed = out.is_none();
        let (out, words) = out.unwrap_or_else(|| (&self.hand.as_ref().expect("a hand to give to").0, None));
        let halton = |mut i: u32, base: u32| { let (mut f, mut r) = (1.0, 0.0); while i > 0 { f /= base as f32; r += f * (i % base) as f32; i /= base; } r };
        let shake = [halton(self.number % 32 + 1, 2) - 0.5, halton(self.number % 32 + 1, 3) - 0.5];
        let ([hx, hy], [right, up, forward]) = (camera.half, camera.axes);
        let look = looking(camera.eye, right, up, forward);
        let still = multiply(&perspective(hx, hy, 0.05, [0.0; 2]), &look);
        let shaken = multiply(&perspective(hx, hy, 0.05, [shake[0] * 2.0 / drawn[0] as f32, -shake[1] * 2.0 / drawn[1] as f32]), &look);
        let side = self.settings.shadow as f32;
        // The far ones are drawn less often; while it is night all are, by turns, one a frame: a moon behind clouds throws faint ones.
        let turns = if self.less > 2 { [(3, 0), (6, 1), (18, 2)] } else if self.less > 1 || self.site.dawn.is_some() && self.morning < 0.8 { [(2, 0), (4, 1), (12, 3)] } else { [(1, 0), (2, 0), (6, 1)] };
        let fresh = turns.map(|(every, at)| self.number % every == at || self.age < 4);
        for c in 0..3 {
            if fresh[c] {
                let r = CASCADES[c];
                let middle: V3 = std::array::from_fn(|i| camera.eye[i] + forward[i] * r * 0.7);
                self.last_cascades[c] = sun_matrix(camera.sun, middle, r, side);
            }
        }
        // While the sun moves the probes forget sooner, so that the light keeps up with it.
        let moved = (0..3).map(|i| (camera.sun[i] - self.light_from[i]).abs()).sum::<f32>() > 1e-4;
        self.light_from = camera.sun;
        // A new world gathers three times the light for its first pictures, or its walls would be patchy while one looks at them.
        let probes = if self.age < 150 && self.settings.probes_a_frame > 8192 { self.settings.probes_a_frame * 3 } else if self.stands_in { self.settings.probes_a_frame * 2 } else if self.site.traced && !self.dawning && self.rounds > 20.0 { self.settings.probes_a_frame / 2 } else { self.settings.probes_a_frame }; let probes = (probes >> self.less).max(512); // and where the light has come to rest, half of it is enough
        self.rounds = if moved { 0.0 } else { self.rounds + 0.15 * probes as f32 / self.settings.probes_a_frame as f32 }; // about as many times as every probe had its turn
        self.keep = (1.0 - 2.0 / (2.0 + self.rounds)).clamp(0.6, self.site.steady);
        let n = volume_size();
        let mut f: Vec<f32> = vec![];
        f.extend(shaken); f.extend(inverse(&shaken)); f.extend(if self.number == 0 { still } else { self.last });
        f.extend([camera.eye[0], camera.eye[1], camera.eye[2], camera.time, camera.sun[0], camera.sun[1], camera.sun[2], self.number as f32]);
        f.extend([drawn[0], drawn[1], shown[0], shown[1]].map(|n| n as f32));
        f.extend([shake[0], shake[1], self.lod_pixels * [1.0, 1.3, 1.7, 2.3, 3.0][self.less as usize] * 2.0 * hy / shown[1] as f32, probes as f32]);
        f.extend([LOW[0], LOW[1], LOW[2], self.settings.probe]);
        f.extend([self.probe_size[0] as f32, self.probe_size[1] as f32, self.probe_size[2] as f32, self.keep]);
        f.extend([n[0] as f32, n[1] as f32, n[2] as f32, VOXEL]);
        for c in &self.last_cascades { f.extend(c); }
        f.extend([CASCADES[0], CASCADES[1], CASCADES[2], side]);
        f.extend(camera.gate);
        let all = self.site.light_count > 0 && self.lit.count_ones() as usize >= self.site.light_count as usize;
        if self.site.dawn.is_some() { // a part of the way with each lantern, the rest with the last
            let part = self.lit.count_ones() as f32 / self.site.light_count.max(1) as f32; let to = if all { 1.0 } else { part.powf(0.75) * 0.90 }; // each step is to be seen: blue, less rain, stars
            self.dawning = (to - self.morning).abs() > 1e-3;
            self.morning += (to - self.morning).clamp(0.0, 0.07 * (camera.time - self.burning_all.1).clamp(0.0, 0.1));
        }
        self.burning_all = (if all { (self.burning_all.0 + (camera.time - self.burning_all.1).clamp(0.0, 0.1) / 5.0).min(1.0) } else { 0.0 }, camera.time);
        f.extend([self.burning_all.0, self.morning, 0.0, self.fresh]); self.fresh *= 0.6;
        self.queue.write_buffer(&self.frame, 0, bytemuck::cast_slice(&f));
        self.last = still;
        let quick = self.hold.as_ref().and_then(|h| h.shown()); let (views, world) = quick.map_or((&s.views, &self.world), |(v, w)| (v, w));
        for (i, view) in views.iter().enumerate() {
            let (matrix, kind) = if i < 2 { (shaken, i as u32) } else { (self.last_cascades[i - 2], 2) };
            self.queue.write_buffer(&view.uniform, 0, bytemuck::cast_slice(&matrix));
            let least = [0, 0, 0, 1, 2][i]; let near = world.near; let mut rings = world.rings(); rings[..least].fill(0.0);
            self.queue.write_buffer(&view.uniform, 64, bytemuck::cast_slice(&[kind, 0, self.settings.triangles * 3 / [1, 1, 2, 3, 4][self.less as usize], world.settings.clusters, near[0].to_bits(), near[1].to_bits(), near[2].to_bits(), 0, rings[0].to_bits(), rings[1].to_bits(), rings[2].to_bits(), rings[3].to_bits()]));
        }

        let told = begun.elapsed().as_secs_f32();
        let mut e = self.device.create_command_encoder(&Default::default());
        let stamp = |e: &mut CommandEncoder, n: u32| if let (true, Some((set, ..))) = (self.measuring, &self.queries) { e.write_timestamp(set, n) };
        if self.measuring { e.clear_buffer(&self.tally, 0, None); }
        let count = |e: &mut CommandEncoder, n: u64| if self.measuring { e.copy_buffer_to_buffer(&self.work, 0, &self.tally, n * 4, 4) };
        let k = (self.number & 1) as usize;
        stamp(&mut e, 0);
        if let Some((_, pick, calls)) = &self.trees {
            self.queue.write_buffer(calls, 0, bytemuck::cast_slice(&(0..12u32).flat_map(|n| [BOUGH[n as usize % 3] >> (n > 2 && self.less > 1) as u32, 0, n << 16, 0]).collect::<Vec<_>>()));
            pick.run(&mut e.begin_compute_pass(&Default::default()), (self.site.trees[0] * self.site.trees[1]).div_ceil(64), 1, 1);
        }
        let rows = self.settings.clusters.div_ceil(4096);
        let choose = |e: &mut CommandEncoder, v: &View, weighed: bool| {
            let mut p = e.begin_compute_pass(&Default::default());
            v.clear.run(&mut p, 1, 1, 1);
            if weighed { v.weigh.run(&mut p, 64, rows, 1); v.settle.run(&mut p, 1, 1, 1); }
            v.cull.run(&mut p, 64, rows, 1);
            v.finish.run(&mut p, 1, 1, 1);
        };
        let expand = |e: &mut CommandEncoder, v: &View| {
            let mut p = e.begin_compute_pass(&Default::default());
            p.set_pipeline(&v.expand.pipe);
            p.set_bind_group(0, &v.expand.group, &[]);
            p.dispatch_workgroups_indirect(&self.work, 20);
        };
        let raster = |e: &mut CommandEncoder, v: &View, depth: &TextureView, colour: Option<&TextureView>, clear: bool, grass: bool, list: u64| {
            let first = clear && colour.is_some(); // the rest is drawn after what was hidden
            let load = if clear { LoadOp::Clear(0.0) } else { LoadOp::Load };
            let colours = colour.map(|view| Some(RenderPassColorAttachment { view, depth_slice: None, resolve_target: None, ops: Operations { load: if clear { LoadOp::Clear(Color::TRANSPARENT) } else { LoadOp::Load }, store: StoreOp::Store } }));
            let mut p = e.begin_render_pass(&RenderPassDescriptor { label: None, color_attachments: colours.as_slice(),
                depth_stencil_attachment: Some(RenderPassDepthStencilAttachment { view: depth, depth_ops: Some(Operations { load, store: StoreOp::Store }), stencil_ops: None }), ..Default::default() });
            p.set_pipeline(if colour.is_some() { &self.solid } else { &self.shadow_pipe });
            p.set_bind_group(0, &v.draw, &[]);
            p.set_index_buffer(self.indices.slice(..), IndexFormat::Uint32);
            p.draw_indexed_indirect(&self.work, 0);
            if grass {
                p.set_pipeline(if colour.is_some() { &self.grass } else { &self.grass_shadow });
                p.set_bind_group(0, &v.life, &[]);
                p.draw(0..if self.site.shoal.is_some() && colour.is_some() { 27 } else { 15 }, 0..self.tuft_count * BLADES);
            }
            if let (Some((pipes, _, calls)), false) = (&self.trees, first) {
                p.set_pipeline(&pipes[colour.is_none() as usize]); p.set_bind_group(0, &v.life, &[]);
                for n in 0..3 { p.draw_indirect(calls, (list * 3 + n) * 16); }
            }
            if self.thing_count + self.sky > 0 && !first {
                p.set_pipeline(&self.thing_pipes[colour.is_none() as usize]); p.set_bind_group(0, &v.things, &[]);
                p.draw(0..36, 0..self.thing_count + self.sky);
            }
        };
        choose(&mut e, &views[0], false); expand(&mut e, &views[0]);
        raster(&mut e, &views[0], &s.depth, Some(&s.surface), true, false, 0);
        count(&mut e, 0);
        stamp(&mut e, 1);
        {
            let mut p = e.begin_compute_pass(&Default::default());
            let [w, h, _] = s.pyramid;
            s.first.run(&mut p, w.div_ceil(8), h.div_ceil(8), 1);
            for (i, pass) in s.next.iter().enumerate() { pass.run(&mut p, (w >> (i + 1)).max(1).div_ceil(8), (h >> (i + 1)).max(1).div_ceil(8), 1); }
        }
        choose(&mut e, &views[1], true); expand(&mut e, &views[1]);
        raster(&mut e, &views[1], &s.depth, Some(&s.surface), false, true, 0);
        count(&mut e, 1);
        stamp(&mut e, 2);
        for c in 0..3 { if fresh[c] {
            let v = &views[2 + c];
            choose(&mut e, v, false); expand(&mut e, v);
            raster(&mut e, v, &self.shadow_layers[c], None, true, c < 2, 1 + c as u64);
            count(&mut e, 2 + c as u64);
        } }
        stamp(&mut e, 3);
        {
            let mut p = e.begin_compute_pass(&Default::default());
            let [w, h, d] = self.probe_size;
            self.sunlight.run(&mut p, w.div_ceil(4), h.div_ceil(4), d.div_ceil(if self.number < 4 && probes < 8192 { 16 } else { 64 }));
            self.trace.run(&mut p, probes / 64, 1, 1);
            self.light_out.run(&mut p, probes / 64, 1, 1);
        }
        stamp(&mut e, 4);
        let tiles = |n: [u32; 2]| (n[0].div_ceil(8), n[1].div_ceil(8));
        {
            let mut p = e.begin_compute_pass(&Default::default());
            s.breathe[k].run(&mut p, AIR[0].div_ceil(4), AIR[1].div_ceil(4), AIR[2].div_ceil(4));
            s.gather[k].run(&mut p, AIR[0].div_ceil(8), AIR[1].div_ceil(8), 1);
        }
        stamp(&mut e, 5);
        { let mut p = e.begin_compute_pass(&Default::default()); let (x, y) = tiles(drawn); s.shade[k].run(&mut p, x, y, 1); let c = self.site.cell(); if self.less < 2 || self.measuring || self.number % 2 == 0 { s.mirror[k].run(&mut p, drawn[0].div_ceil(c * 8), drawn[1].div_ceil(c * 8), 1); } s.polish[k].run(&mut p, x, y, 1); }
        {
            let mut p = e.begin_render_pass(&RenderPassDescriptor { label: None, color_attachments: &[Some(RenderPassColorAttachment { view: &s.colour, depth_slice: None, resolve_target: None, ops: Operations { load: LoadOp::Load, store: StoreOp::Store } })],
                depth_stencil_attachment: Some(RenderPassDepthStencilAttachment { view: &s.depth, depth_ops: Some(Operations { load: LoadOp::Load, store: StoreOp::Store }), stencil_ops: None }), ..Default::default() });
            p.set_pipeline(&self.flying); p.set_bind_group(0, &views[0].life, &[]); p.draw(0..36, 0..MOTES + self.site.birds + if self.site.shoal.is_some() { WHALE } else { 0 });
        }
        stamp(&mut e, 6);
        { let mut p = e.begin_compute_pass(&Default::default()); let (x, y) = tiles(shown); s.resolve[k].run(&mut p, x, y, 1); }
        stamp(&mut e, 7);
        {
            let mut p = e.begin_compute_pass(&Default::default());
            for (n, pass) in s.halve.iter().enumerate() { let (x, y) = tiles(s.glow[n]); pass[k].run(&mut p, x, y, 1); }
            for n in (0..5).rev() { let (x, y) = tiles(s.glow[n]); s.widen[n].run(&mut p, x, y, 1); }
            s.measure.run(&mut p, 1, 1, 1);
        }
        {
            let mut p = e.begin_render_pass(&RenderPassDescriptor { label: None, color_attachments: &[Some(RenderPassColorAttachment { view: out, depth_slice: None, resolve_target: None, ops: Operations { load: LoadOp::Clear(Color::BLACK), store: StoreOp::Store } })], ..Default::default() });
            p.set_pipeline(&self.show_pipe); p.set_bind_group(0, &s.show[k], &[]); p.draw(0..3, 0..1);
            if let Some(words) = words { words.ink(&mut p); }
        }
        if let (true, Some(pack)) = (handed, &s.pack) { let (x, y) = tiles(shown); pack.run(&mut e.begin_compute_pass(&Default::default()), x, y, 1); }
        stamp(&mut e, 8);
        if let (true, Some((set, resolved, read))) = (self.measuring, &self.queries) {
            e.resolve_query_set(set, 0..9, resolved, 0);
            e.copy_buffer_to_buffer(resolved, 0, read, 0, 72);
        }
        let written = begun.elapsed().as_secs_f32();
        self.queue.submit([e.finish()]);
        self.spent = [told, written - told, begun.elapsed().as_secs_f32() - written].map(|s| s * 1000.0);
        if let Some(h) = &mut self.hold { h.drawn(); }
        self.number += 1; self.age += 1;
    }
    /// SOME more tries at where things grow; whether all are made.
    fn plant(&self, p: &mut Planting, some: u32) -> bool {
        let (shoal, trees) = (self.site.shoal.is_some(), self.site.trees[0] > 0); let all = if shoal { 90_000 } else { 60_000 };
        if !shoal && !trees && self.site.grass_from > 999.0 { p.tufts = vec![[0.0, -99.0, 0.0, 0.0]]; return true; }
        let mut seed = p.seed; let mut random = || { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; seed as f32 / u32::MAX as f32 };
        for _ in 0..some {
            if p.tried == all || p.tufts.len() == GRASS { break; }
            p.tried += 1; p.tufts.extend(if shoal { self.coral(&mut random) } else if trees { self.straw(&mut random) } else { self.reed(&mut random) });
        }
        p.seed = seed; p.tried == all || p.tufts.len() == GRASS
    }
    /// Under water: whips and soft corals on the sand before the rock and on its ledges, in thickets.
    fn coral(&self, random: &mut impl FnMut() -> f32) -> Option<[f32; 4]> {
        let (x, z, high, size, chance) = (random() * 26.0 - 13.0, 6.0 + random() * 140.0, 0.5 + 3.2 * random(), random(), random());
        if self.world.away([x, high, z]) < 0.35 { return None; }
        let y = self.world.floor([x, high, z]); let near = self.world.away([x, y + 0.55, z]);
        if near < 0.12 || near > if y < 0.5 { 0.50 } else { 0.62 } || (x * 0.7 + z * 0.31).sin() + (z * 0.83 - x * 0.4).sin() < 0.2 || chance > 0.45 { return None; }
        Some([x, y - 0.05, z, 0.22 + 0.75 * size * size])
    }
    /// Straw at the lake's edge, and here and there out of the snow.
    fn straw(&self, random: &mut impl FnMut() -> f32) -> Option<[f32; 4]> {
        let (x, z, chance, size) = (random() * 40.0 - 20.0, 14.0 + random() * 122.0, random(), random());
        if self.world.away([x, 3.0, z]) < 0.5 { return None; }
        let y = self.world.floor([x, 3.0, z]); let shore = y > -0.12 && y < 0.34;
        if chance > if shore { 0.55 } else { 0.012 } || (shore && (x * 0.8 + z * 0.35).sin() + (z * 0.9).sin() < 0.1) || self.world.away([x, y + 0.6, z]) < 0.40 { return None; }
        Some([x, y - 0.06, z, if shore { 0.45 + 0.75 * size } else { 0.18 + 0.25 * size }])
    }
    /// Thick at the water's edge, seldom elsewhere, never at a wall.
    fn reed(&self, random: &mut impl FnMut() -> f32) -> Option<[f32; 4]> {
        let (x, z, chance, size) = (random() * 28.0 - 14.0, 8.0 + random() * 122.0, random(), random());
        if self.world.away([x, 1.2, z]) < 0.5 { return None; }
        let y = self.world.floor([x, 1.2, z]);
        if y > 0.9 || self.world.away([x, y + 0.6, z]) < 0.42 { return None; }
        let above = y - self.site.water;
        let shore = z > self.site.grass_from && above > -0.16 && above < 0.12 && (x * 0.9 + z * 0.35).sin() + (z * 1.1).sin() * 0.6 > 0.35;
        if chance < if shore { 0.8 } else if above > 0.1 { 0.012 } else { 0.0 } { return Some([x, y - 0.05, z, if shore { 0.55 + 0.75 * size } else { 0.16 + 0.24 * size }]); }
        None
    }
    #[cfg(not(target_arch = "wasm64"))]
    pub fn walking(&self) -> String { self.walkers.all.iter().map(|w| format!("{:.2} {:.2}", w.at[0], w.at[2])).collect::<Vec<_>>().join(" | ") }
    /// What was placed in the world one left goes along.
    pub fn hand_things(&mut self, left: &mut Renderer) { (self.said, self.given) = (std::mem::take(&mut left.said), std::mem::take(&mut left.given)); self.place(); left.place(); }
    /// The things another program placed, from now on.
    /// The eye is there now: where a foot has come down it leaves a print.
    pub fn tread(&mut self, eye: V3) {
        let (dx, dz) = (eye[0] - self.trod[0], eye[2] - self.trod[2]); let far = dx.hypot(dz);
        if far > 2.5 { self.trod = eye; } else if far > 0.66 {
            let (n, side) = (self.steps as usize % crate::things::PRINTS, if self.steps % 2 == 0 { 0.10 } else { -0.10 }); self.trod = eye; self.turned += 1;
            self.queue.write_buffer(&self.looks, (513 + (crate::things::LIGHTS * 2 + crate::things::PEOPLE + n) as u64) * 16, bytemuck::cast_slice(&[eye[0] + dz / far * side, eye[2] - dx / far * side, dx.atan2(dz), 1.0f32]));
        }
    }
    pub fn put(&mut self, given: Vec<Thing>) { self.given = given; self.place(); }
    /// Those that lines of text place, from now on; what is wrong with the lines.
    pub fn say(&mut self, lines: String) -> String { self.said = lines; self.place() }
    /// Where the lanterns are that one can light: their flames.
    pub fn lights(&self) -> Vec<V3> { self.site.lights[..self.site.light_count].iter().map(|l| [l[0], self.world.floor([l[0], 2.4, l[1]]) + 1.3, l[1]]).collect() }
    /// From now on those of LIT burn, a bit for each.
    pub fn light(&mut self, lit: u32) { self.lit = lit; self.place(); }
    /// What moves by itself and is no walker: the cars, the trains and the pigeons.
    fn led(&self) -> Vec<Thing> { self.taxi.iter().chain(&self.other).flat_map(|t| t.things()).chain(self.trains.iter().flat_map(|t| t.things())).chain(self.pigeons.things()).collect() }
    /// Where the lines leave the ground to the world, they need one that stands.
    fn place(&mut self) -> String {
        if !self.world.standing() { return String::new(); }
        let (way, ground) = (|z: f32| self.world.way(0.0, z), |p: V3| self.world.floor(p));
        let (mut things, _) = crate::things::told(&self.own, &way, &ground);
        let (said, wrong) = crate::things::told(&self.said, &way, &ground);
        let lights: String = self.lights().iter().enumerate().map(|(n, p)| format!("lantern {} {} {} {}\n", p[0], p[1], p[2], if self.lit >> n & 1 == 1 { "size 0.34 glow 14" } else { "size 0.34 colour 0.5 0.16 0.05 glow 0.16" })).collect();
        things.extend(crate::things::told(&lights, &way, &ground).0); things.extend(said); things.extend(&self.given);
        things.truncate(crate::things::MOST);
        self.walkers.found(&mut things);
        let walking: usize = self.walkers.all.iter().map(|w| w.held()).sum(); let cars = self.led(); let moving = walking + cars.len();
        things.splice(walking..walking, cars);
        let looks = crate::things::looks(&mut things);
        self.thing_count = things.len() as u32; self.burning = looks[512][0] as u32;
        self.standing = things.iter().filter(|t| t.shape == 6 && t.gait >= 0.0).copied().collect();
        self.moving = things[..moving].to_vec();
        self.queue.write_buffer(&self.looks, 0, bytemuck::cast_slice(&looks));
        if !things.is_empty() { self.queue.write_buffer(&self.things, 0, bytemuck::cast_slice(&things)); }
        wrong
    }
    /// Whether a hand can be put to this world.
    pub fn handy(&mut self, sources: &Sources) -> bool {
        if !self.world.begun() || self.sized.is_none() { return self.hold.is_some(); }
        if self.hold.is_none() { let feeler = self.feeler.take().unwrap_or_else(|| crate::hold::Feeler::new(&self.device, sources)); self.hold = Some(Hold::new(&self.device, &self.settings, sources, &self.kept, feeler)); } true
    }
    /// Whether one who looks along WAY has something to take hold of, as soon as `look` knows it.
    pub fn sees(&self, eye: V3, way: V3) -> Option<bool> { self.hold.as_ref()?.sees(eye, way) }
    /// The number stays, and all that is near is made as fine as a small world goes.
    pub fn settled(&self) -> bool { self.calm > 12 && !self.filling && self.hold.as_ref().is_some_and(|h| !h.making()) }
    /// Whether there is something to see: this world, or a small one in its place.
    pub fn begun(&self) -> bool { self.world.begun() || self.stands_in || self.hold.as_ref().is_some_and(|h| h.making()) }
    pub fn grasp(&mut self, eye: V3, way: V3) -> bool { self.calm = 0; let Some(h) = &mut self.hold else { return false }; h.grasp(&self.device, &self.queue, eye, way) }
    /// The rock held is to be at TO: once a frame. Whether its number is another one now.
    pub fn pull(&mut self, to: V3, stands: V3) -> bool {
        let Some(h) = &mut self.hold else { return false };
        if h.making() || self.filling { self.follow(); return false; }
        let moved = h.pull(&self.device, &self.queue, to, stands); self.calm = if moved { 0 } else { self.calm + 1 };
        // Once the number stays, all that is near is made as fine as a small world goes.
        if moved { self.make_small(stands, true); } else if self.calm == 12 && self.hold.as_ref().is_some_and(|h| h.rough()) { self.make_small(stands, false); } moved
    }
    /// A picture came in time or LATE: one more part of a small world in the next, or a single one, and longer until more are tried again.
    pub fn came(&mut self, late: bool) {
        let [wait, next] = &mut self.careful;
        if late && self.quick > 1 { self.quick = 1; *wait = *next; *next = (*next * 2).min(1000); } else if *wait > 0 { *wait -= 1; } else if !late { self.quick = (self.quick + 1).min(4); *wait = 4; }
    }
    fn hold_views(&self, h: &Hold) -> [Vec<View>; 2] { let seen = &self.sized.as_ref().unwrap().pyramid_view; h.worlds().each_ref().map(|w| self.views(w, seen)) }
    /// What one who looks along WAY would take hold of, once the card has said it: its number, and what it is called.
    pub fn look(&mut self, eye: V3, way: V3) -> Option<(String, String)> {
        let h = self.hold.as_mut()?; let n = h.look(&self.device, &self.queue, eye, way)?.which[0]; let law = &h.laws.all[n]; Some((law.of.clone(), crate::laws::written(law.now)))
    }
    /// The world as its numbers are now: a small one, a part or more a frame.
    pub fn obey(&mut self, stands: V3) { self.make_small(stands, false); }
    fn make_small(&mut self, stands: V3, rough: bool) {
        let Some(mut h) = self.hold.take() else { return };
        if h.blind() { let views = self.hold_views(&h); h.seen_by(views); }
        h.begin(&self.queue, stands, rough); self.hold = Some(h); self.follow();
    }
    /// The next parts of it, as many as the card is quick for; with the last it is seen and the shaders go by its numbers, and then the light and the feet do.
    fn follow(&mut self) { for _ in 0..self.quick {
        if std::mem::take(&mut self.filling) { self.did += "light field, "; self.world.fill(&self.device, &self.queue); return; }
        if let Some(part) = self.hold.as_ref().and_then(|h| h.part()) { self.did += &format!("part {part}, "); }
        let Some(numbers) = self.hold.as_mut().and_then(|h| h.make(&self.device, &self.queue)) else { continue };
        self.world.told(&self.queue, &numbers); self.queue.write_buffer(&self.frame, IN_FRAME, bytemuck::cast_slice(&numbers));
        self.stands_in = true; self.rounds = 0.0; self.fresh = 1.0; self.turned += 1;
        // The light follows at every third step: a picture more for the rock at the others.
        self.filling = self.turned % 3 == 0 || self.hold.as_ref().is_some_and(|h| !h.rough());
    } }
    /// What was changed last is as it was before.
    pub fn back(&mut self, stands: V3) -> bool {
        if !self.hold.as_mut().is_some_and(|h| h.grip.is_none() && h.back()) { return false; }
        self.obey(stands); self.let_go(); true
    }
    /// The hand is open: the full world is made as it is now.
    pub fn let_go(&mut self) -> Option<usize> { let h = self.hold.as_mut()?; let n = h.let_go(); if n.is_some() || self.stands_in { self.world.pace = self.world.pace.min(6144); self.world.anew(); } else { h.leave(); } n }
    /// Made anew from other sources, or what is wrong with them.
    pub fn try_sources(&mut self, sources: &Sources) -> Result<(), String> {
        let scope = self.device.push_error_scope(ErrorFilter::Validation);
        let kept = std::mem::take(&mut self.kept).again();
        let mut new = Renderer::with(self.device.clone(), self.queue.clone(), self.format, self.settings, sources, self.queries.is_some(), kept);
        if let Some((drawn, shown)) = self.sized.take().filter(|_| self.hand.is_none()).map(|s| (s.drawn, s.shown)) { new.fit(drawn, shown); } // its programs beside the others, in the old picture's place
        if let Some(error) = pollster::block_on(scope.pop()) { self.kept = new.kept; self.kept.modules.truncate(24); return Err(error.to_string()); }
        (new.lod_pixels, new.less) = (self.lod_pixels, self.less);
        new.hand = self.hand.take();
        new.measuring = self.measuring; (new.said, new.given) = (std::mem::take(&mut self.said), std::mem::take(&mut self.given)); new.queue.write_buffer(&new.looks, 0, &[0; 16 * (513 + crate::things::LIGHTS * 2 + crate::things::PEOPLE + crate::things::PRINTS)]);
        *self = new;
        Ok(())
    }
    /// The triangles the last measured frame drew for the eye and for the sun.
    pub fn drawn(&self) -> [u32; 2] {
        let n: Vec<u32> = self.fetch(&self.tally);
        [(n[0] + n[1]) / 3, (n[2] + n[3] + n[4]) / 3]
    }
    /// The triangles of the first and the second pass for the eye.
    pub fn room(&self) -> String {
        let n: Vec<u32> = self.fetch(&self.tally);
        format!("{} then {} of {}", n[0] / 3, n[1] / 3, self.settings.triangles)
    }
    fn fetch<T: bytemuck::Pod>(&self, buffer: &Buffer) -> Vec<T> { fetched(&self.device, buffer).chunks_exact(size_of::<T>()).map(bytemuck::pod_read_unaligned).collect() }
    /// From now on each frame drawn to nowhere goes into a buffer: a picture of that size, then its depth.
    pub fn hand_over(&mut self, shown: [u32; 2]) {
        let picture = whole(&texture(&self.device, [shown[0], shown[1], 1], 1, self.format, TextureUsages::RENDER_ATTACHMENT | TextureUsages::TEXTURE_BINDING, false));
        self.hand = Some((picture, self.device.create_buffer(&BufferDescriptor { label: None, size: shown[0] as u64 * shown[1] as u64 * 8, usage: BufferUsages::STORAGE | BufferUsages::COPY_SRC, mapped_at_creation: false })));
        self.sized = None;
    }
    /// From now on there is no other program or world to give it to.
    pub fn keep(&mut self) { (self.hand, self.sized) = (None, None); }
    pub fn handed(&self) -> Option<&Buffer> { self.hand.as_ref().map(|h| &h.1) }
    pub fn made(&self) -> Made { self.world.counts }
    /// The picture just drawn was measured: its times are asked for, and nobody waits. Whether the card has a clock.
    pub fn ask_times(&mut self) -> bool {
        let Some((_, _, read)) = &self.queries else { return false }; let done = std::sync::Arc::new(std::sync::atomic::AtomicU32::new(0));
        let _ = read; self.telling = Some(done); self.telling_in = DONE_AFTER; true
    }
    pub fn asks_times(&self) -> bool { self.telling.is_some() }
    /// The times of the picture measured last and the triangles it drew for the eye and for the sun, in the first picture that has them.
    pub fn told_times(&mut self) -> Option<(Vec<(&'static str, f32)>, [u32; 2])> {
        if self.telling_in > 0 { self.telling_in -= 1; if self.telling_in > 0 { return None; }
            let done = self.telling.as_ref()?; for b in [&self.queries.as_ref()?.2, &self.tally] { let done = done.clone(); b.slice(..).map_async(MapMode::Read, move |_| { done.fetch_add(1, std::sync::atomic::Ordering::Release); }); } }
        let _ = self.device.poll(PollType::Poll); if self.telling.as_ref()?.load(std::sync::atomic::Ordering::Acquire) < 2 { return None; }
        self.telling = None; let read = &self.queries.as_ref()?.2;
        let taken = |b: &Buffer| { let bytes = b.slice(..).get_mapped_range().map(|r| r.to_vec()); b.unmap(); bytes.ok() }; let (stamps, n) = (taken(read), taken(&self.tally)); let (stamps, n) = (stamps?, n?);
        let stamps: Vec<u64> = stamps.chunks_exact(8).map(bytemuck::pod_read_unaligned).collect(); let n: Vec<u32> = n.chunks_exact(4).map(bytemuck::pod_read_unaligned).collect();
        Some((self.staged(&stamps), [(n[0] + n[1]) / 3, (n[2] + n[3] + n[4]) / 3]))
    }
    fn staged(&self, stamps: &[u64]) -> Vec<(&'static str, f32)> { STAGES.iter().enumerate().map(|(n, name)| (*name, stamps[n + 1].saturating_sub(stamps[n]) as f32 * self.period / 1e6)).collect() }
    /// The last frame's milliseconds on the card, stage by stage. Waits for them.
    pub fn times(&self) -> Vec<(&'static str, f32)> {
        let Some((_, _, read)) = &self.queries else { return vec![] };
        let stamps: Vec<u64> = self.fetch(read);
        self.staged(&stamps)
    }
}

/// A picture at once, by one small shader, for as long as the others take to compile; then it gives way to the world.
pub struct Opening { pipe: RenderPipeline, picture: Option<BindGroup> }
impl Opening {
pub fn new(device: &Device, queue: &Queue, format: TextureFormat, sources: &Sources, shown: [u32; 2]) -> Opening {
    let size = format!("const SHOWN = vec2f({}, {});\n", shown[0], shown[1]);
    let text = if sources.site.opens > 0 { size + include_str!("wgsl/taken.wgsl") } else { sources.bare(Reader::Nobody, &(size + include_str!("wgsl/opening.wgsl"))) };
    let module = device.create_shader_module(ShaderModuleDescriptor { label: None, source: ShaderSource::Wgsl(text.into()) });
    let wide = shown[0] > shown[1]; let size = match (sources.site.opens, wide) { (1, true) => [640u32, 360], (1, false) => [270, 584], (_, true) => [640, 480], _ => [400, 600] };
    let picture = match sources.site.opens { 0 => None, 1 => Some(if wide { &include_bytes!("opening-wide.bin")[..] } else { &include_bytes!("opening-tall.bin")[..] }), _ => Some(if wide { &include_bytes!("temple-wide.bin")[..] } else { &include_bytes!("temple-tall.bin")[..] }) }.map(|p| (p, size));
    let drawn = picture.map(|(packed, [w, h])| { // five, six and five bits a point
        let points: Vec<u8> = packed.chunks_exact(2).flat_map(|b| { let v = u16::from_le_bytes([b[0], b[1]]) as u32; [(v >> 11) * 255 / 31, (v >> 5 & 63) * 255 / 63, (v & 31) * 255 / 31, 255].map(|n| n as u8) }).collect();
        let t = texture(device, [w, h, 1], 1, TextureFormat::Rgba8Unorm, TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, false); fill(queue, &t, 0, [w, h, 1], 4, &points);
        let smoothly = device.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, ..Default::default() });
        grouped(device, ShaderStages::FRAGMENT, &[(0, B::Tex2, tex(&whole(&t))), (1, B::Sampler, BindingResource::Sampler(&smoothly))])
    });
    let layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { bind_group_layouts: &drawn.iter().map(|d| Some(&d.0)).collect::<Vec<_>>(), ..Default::default() });
    let pipe = device.create_render_pipeline(&RenderPipelineDescriptor { label: Some("opening"), layout: Some(&layout),
        vertex: VertexState { module: &module, entry_point: Some("whole"), compilation_options: Default::default(), buffers: &[] }, primitive: Default::default(), depth_stencil: None, multisample: Default::default(),
        fragment: Some(FragmentState { module: &module, entry_point: Some(if drawn.is_some() { "taken" } else { "opening" }), compilation_options: Default::default(), targets: &[Some(ColorTargetState { format, blend: Some(BlendState { color: BlendComponent { src_factor: BlendFactor::Constant, dst_factor: BlendFactor::OneMinusConstant, operation: BlendOperation::Add }, alpha: BlendComponent::REPLACE }), write_mask: ColorWrites::ALL })] }), multiview_mask: None, cache: None });
    Opening { pipe, picture: drawn.map(|d| d.1) }
}
/// Over what VIEW holds, as MUCH of it as is said.
pub fn draw(&self, device: &Device, queue: &Queue, view: &TextureView, much: f64, words: Option<&crate::words::Words>) {
    let mut e = device.create_command_encoder(&Default::default());
    {
        let mut p = e.begin_render_pass(&RenderPassDescriptor { color_attachments: &[Some(RenderPassColorAttachment { view, depth_slice: None, resolve_target: None, ops: Operations { load: if much < 1.0 { LoadOp::Load } else { LoadOp::Clear(Color::BLACK) }, store: StoreOp::Store } })], ..Default::default() });
        p.set_pipeline(&self.pipe); p.set_blend_constant(Color { r: much, g: much, b: much, a: 1.0 }); if let Some(group) = &self.picture { p.set_bind_group(0, group, &[]); } p.draw(0..3, 0..1);
        if let Some(words) = words { words.ink(&mut p); }
    }
    queue.submit([e.finish()]);
}
}
fn fill(queue: &Queue, texture: &Texture, level: u32, size: [u32; 3], texel: u32, data: &[u8]) {
    queue.write_texture(TexelCopyTextureInfo { texture, mip_level: level, origin: Origin3d::ZERO, aspect: TextureAspect::All }, data,
        TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(size[0] * texel), rows_per_image: Some(size[1]) }, Extent3d { width: size[0], height: size[1], depth_or_array_layers: size[2] });
}
/// A cube of noise that repeats: its slope and its height, halved down to one cell.
fn make_noise(device: &Device, queue: &Queue) -> Texture {
    const N: usize = 64;
    let mut seed = 7u32;
    let mut random = || { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; seed as f32 / u32::MAX as f32 };
    let mut height = vec![0.5f32; N * N * N];
    for (cells, much) in [(4usize, 0.62f32), (8, 0.36), (15, 0.23), (23, 0.16)] {
        let slopes: Vec<V3> = (0..cells.pow(3)).map(|_| unit([random() - 0.5, random() - 0.5, random() - 0.5])).collect();
        for z in 0..N { for y in 0..N { for x in 0..N {
            let at = [x, y, z].map(|v| (v as f32 + 0.5) * cells as f32 / N as f32);
            let i = at.map(|v| v as usize);
            let t: V3 = std::array::from_fn(|a| at[a] - i[a] as f32);
            let f = t.map(|t| t * t * (3.0 - 2.0 * t));
            let mut sum = 0.0;
            for n in 0..8 {
                let c = [n & 1, n >> 1 & 1, n >> 2];
                let g = slopes[(((i[2] + c[2]) % cells) * cells + (i[1] + c[1]) % cells) * cells + (i[0] + c[0]) % cells];
                let w: f32 = (0..3).map(|a| if c[a] == 1 { f[a] } else { 1.0 - f[a] }).product();
                sum += w * (0..3).map(|a| g[a] * (t[a] - c[a] as f32)).sum::<f32>();
            }
            height[(z * N + y) * N + x] += sum * much;
        } } }
    }
    let mut texels: Vec<[f32; 4]> = (0..N * N * N).map(|n| {
        let (x, y, z) = (n % N, n / N % N, n / (N * N));
        let h = |x: usize, y: usize, z: usize| height[((z % N) * N + y % N) * N + x % N];
        let e = 9.0;
        [(h(x + 1, y, z) - h(x + N - 1, y, z)) * e + 0.5, (h(x, y + 1, z) - h(x, y + N - 1, z)) * e + 0.5, (h(x, y, z + 1) - h(x, y, z + N - 1)) * e + 0.5, height[n]]
    }).collect();
    let texture = texture(device, [N as u32; 3], 7, TextureFormat::Rgba8Unorm, TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, true);
    let mut side = N;
    for level in 0..7 {
        let bytes: Vec<u8> = texels.iter().flatten().map(|v| (v.clamp(0.0, 1.0) * 255.0) as u8).collect();
        fill(queue, &texture, level, [side as u32; 3], 4, &bytes);
        if side == 1 { break; }
        let half = side / 2;
        texels = (0..half * half * half).map(|n| {
            let (x, y, z) = (n % half * 2, n / half % half * 2, n / (half * half) * 2);
            std::array::from_fn(|c| (0..8).map(|k| texels[((z + (k >> 2)) * side + y + (k >> 1 & 1)) * side + x + (k & 1)][c]).sum::<f32>() / 8.0)
        }).collect();
        side = half;
    }
    texture
}
