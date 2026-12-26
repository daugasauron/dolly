//! The world: made on the card from src/wgsl/field.wgsl, coarse first, a part a frame.
use crate::laws::{IN_JOB, ROWS, Reader};
use crate::render::{Item, Kept, Pass, Settings, Sources, B};
use std::sync::{Arc, atomic::{AtomicBool, Ordering}};
use wgpu::*;

pub type V3 = [f32; 3];
pub const LOW: V3 = [-30.72, -2.56, 0.0];
pub const HIGH: V3 = [30.72, 38.4, 163.84];
/// The coarse field's cell, in metres.
pub const VOXEL: f32 = 0.32;
const LEVELS: u32 = 4;
const BLOCKS: u32 = 1 << 21;

pub fn volume_size() -> [usize; 3] { std::array::from_fn(|i| ((HIGH[i] - LOW[i]) / VOXEL).round() as usize) }
pub fn probe_size(probe: f32) -> [u32; 3] { std::array::from_fn(|i| ((HIGH[i] - LOW[i]) / probe - 1e-3).ceil() as u32) }

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Made { pub chunks: u32, pub blocks: u32, pub clusters: u32, pub vertices: u32, pub quads: u32, pub triangles: u32, none: [u32; 2] }

struct Tools { clear: Pass, chunks: Pass, blocks: Pass, mesh: Pass, fill: Pass, find: Pass, count: Pass }
#[derive(Clone, Copy, PartialEq)]
enum Stage { Field, Choose(u32, usize), Mesh(u32, usize, u32), Made(u32, usize), Done }
/// Which of its buffers the card was asked for.
#[derive(Clone, Copy, PartialEq)]
enum Reading { Volume, Counts }
/// The finer levels are made in rings round where one stands: their outer edges in metres.
const STEPS: [f32; 11] = [0.0, 0.01, 0.06, 0.075, 0.10, 0.16, 0.27, 0.31, 0.42, 0.61, 1.0]; // what is made before each step, of an average world
const RINGS: [f32; 4] = [12.0, 28.0, 60.0, 1e9];
/// Of a small world, how far each level is made: where the hand rests, and while it moves.
const HAND: [[f32; 4]; 2] = [[0.0, 12.0, 28.0, 1e9], [0.0, 7.0, 18.0, 1e9]];
/// What each is made in: a level, from how far to how far. Each part costs the card about the same.
pub const PARTS: [&[(u32, f32, f32, u32)]; 2] = [&[(3, 0.0, 1e9, 1), (3, 0.0, 1e9, 2), (2, 0.0, 20.0, 1), (2, 0.0, 20.0, 2), (2, 20.0, 28.0, 0), (1, 0.0, 8.5, 1), (1, 0.0, 8.5, 2), (1, 8.5, 12.0, 0)], &[(3, 0.0, 1e9, 1), (3, 0.0, 1e9, 2), (2, 0.0, 18.0, 1), (2, 0.0, 18.0, 2), (1, 0.0, 7.0, 1), (1, 0.0, 7.0, 2)]];

pub struct World {
    pub clusters: Buffer, pub vertices: Buffer, pub quads: Buffer, pub made: Buffer, pub open: Buffer, pub volume: Texture,
    pub finest: u32, pub counts: Made,
    /// Where one stands: what is near it is made first. And how far round where the level after the finest is there already.
    pub stand: V3, pub near: [f32; 4],
    /// How far to each side of x = 0 its way may lie, in tenths of a metre.
    aside: i32,
    /// A small one, made whole at every step of a hand: its fine level is one ring.
    pub hand: bool, /** Made in less, for a hand that moves. */ pub rough: bool,
    /// Blocks meshed in a frame: the caller's to raise and lower by the time they take.
    pub pace: u32,
    job: Buffer, volume_bytes: Buffer, read: Buffer, read_volume: Buffer, groups: Buffer,
    tools: Tools, pub settings: Settings, stage: Stage, field: Vec<i8>, /** What the card was asked and has not said yet, and whether that is still of use. */ asked_in: u32, asked: Option<(Arc<AtomicBool>, bool)>, reading: Reading,
}

pub fn constants() -> String {
    let v = |v: V3| format!("vec3f({:?}, {:?}, {:?})", v[0], v[1], v[2]);
    format!("const LOW = {}; const HIGH = {};\n", v(LOW), v(HIGH))
}

impl World {
    pub fn new(device: &Device, settings: &Settings, sources: &Sources, kept: &mut Kept) -> World {
        let mut empty = |size: u64, usage| kept.buffer(device, size, usage);
        let store = BufferUsages::STORAGE;
        let v = volume_size();
        let probes = probe_size(settings.probe).iter().product::<u32>() as u64;
        let clusters = empty(settings.clusters as u64 * 64, store);
        let vertices = empty(settings.vertices as u64 * 8, store);
        let quads = empty(settings.quads as u64 * 4, store);
        let made = empty(32, store | BufferUsages::COPY_SRC | BufferUsages::COPY_DST);
        let open = empty(probes * 4 + 4, store);
        let groups = empty(12, BufferUsages::INDIRECT | BufferUsages::COPY_DST);
        let job = empty(IN_JOB + ROWS as u64 * 16, BufferUsages::UNIFORM | BufferUsages::COPY_DST);
        let volume_bytes = empty((256 * v[1] * v[2]) as u64, store | BufferUsages::COPY_SRC);
        let read = empty(32, BufferUsages::MAP_READ | BufferUsages::COPY_DST);
        let read_volume = empty((256 * v[1] * v[2]) as u64, BufferUsages::MAP_READ | BufferUsages::COPY_DST);
        let chunk_list = empty(32768 * 4, store);
        let block_list = empty(BLOCKS as u64 * 8, store);
        let volume = kept.texture(|| crate::render::texture(device, v.map(|n| n as u32), 1, TextureFormat::R8Snorm, TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, true));
        let source = sources.bare(Reader::Job, &[&constants(), include_str!("wgsl/build.wgsl")].concat());
        let module = kept.module(device, source);
        let tool = |name: &str, used: &[u32]| {
            let all: [Item; 9] = [(0, B::Uniform, job.as_entire_binding()), (1, B::Write, made.as_entire_binding()), (2, B::Write, chunk_list.as_entire_binding()), (3, B::Write, block_list.as_entire_binding()),
                (4, B::Write, clusters.as_entire_binding()), (5, B::Write, vertices.as_entire_binding()), (6, B::Write, quads.as_entire_binding()), (7, B::Write, volume_bytes.as_entire_binding()), (8, B::Write, open.as_entire_binding())];
            Pass::new(device, &module, name, &all.into_iter().filter(|(n, ..)| used.contains(n)).collect::<Vec<_>>())
        };
        let tools = Tools { clear: tool("clear", &[1]), chunks: tool("choose_chunks", &[0, 1, 2]), blocks: tool("choose_blocks", &[0, 1, 2, 3]), mesh: tool("mesh", &[0, 1, 3, 4, 5, 6]),
            fill: tool("fill", &[0, 7]), find: tool("find_open", &[0, 1, 8]), count: tool("count_open", &[1, 8]) };
        World { clusters, vertices, quads, made, open, volume, finest: LEVELS - 1, stand: [0.0, 1.6, 20.0], near: [0.0; 4], hand: false, rough: false, aside: sources.site.shown, counts: Made::default(), pace: 4096, job, volume_bytes, read, read_volume, groups, tools, settings: *settings, stage: Stage::Field, asked_in: 0, asked: None, reading: Reading::Counts, field: vec![] }
    }
    /// Whether there is ground to stand on.
    pub fn standing(&self) -> bool { !self.field.is_empty() }
    /// The coarse field, a signed byte a cell, in rows of 256.
    pub fn field(&self) -> &[i8] { &self.field }
    /// Whether all of it can be drawn, however coarse.
    pub fn begun(&self) -> bool { !matches!(self.stage, Stage::Field) && !matches!(self.stage, Stage::Choose(l, _) | Stage::Mesh(l, ..) | Stage::Made(l, _) if l == LEVELS - 1) }
    pub fn ready(&self) -> bool { self.stage == Stage::Done }
    /// How much of it is made, 0 to 1: the finer the level and the wider the ring, the more there is to do.
    pub fn part(&self) -> f32 {
        let (level, ring, within) = match self.stage { Stage::Field => return 0.0, Stage::Done => return 1.0, Stage::Choose(l, r) => (l, r, 0.0), Stage::Made(l, r) => (l, r, 1.0), Stage::Mesh(l, r, first) => (l, r, first as f32 / self.counts.blocks.max(1) as f32) };
        let step = if level > 1 { (LEVELS - 1 - level) as usize } else { 2 + (1 - level as usize) * RINGS.len() + ring };
        STEPS[step] + (STEPS[step + 1] - STEPS[step]) * within.min(1.0)
    }

    fn tell(&self, queue: &Queue, level: u32, ring: usize, first: u32) {
        let cell = self.settings.cell * (1 << level) as f32;
        let chunks: [u32; 3] = std::array::from_fn(|i| ((HIGH[i] - LOW[i]) / (cell * 64.0) - 1e-3).ceil() as u32);
        let v = volume_size().map(|n| n as u32);
        let s = &self.settings;
        queue.write_buffer(&self.job, 0, bytemuck::cast_slice(&[cell.to_bits(), level, 0, 0, chunks[0], chunks[1], chunks[2], first, v[0], v[1], v[2], VOXEL.to_bits(), BLOCKS, s.clusters, s.vertices, s.quads, s.probe.to_bits(), 1331, 4, 0,
            self.near[0].to_bits(), self.near[1].to_bits(), self.near[2].to_bits(), if self.hand { PARTS[self.rough as usize][ring].1 } else if ring == 0 { 0.0 } else { RINGS[ring - 1] }.to_bits(), if self.hand { PARTS[self.rough as usize][ring].2 } else if level > 1 { 1e9 } else { RINGS[ring] }.to_bits(), if self.hand { PARTS[self.rough as usize][ring].3 } else { 0 }, 0, 0]));
    }
    /// Whether it needs more than the settings give it.
    pub fn over(&self) -> bool { let (c, s) = (&self.counts, &self.settings); c.clusters > s.clusters || c.vertices > s.vertices || c.quads > s.quads }
    /// The numbers of its source: what is made from now on is made with them.
    pub fn told(&self, queue: &Queue, numbers: &[f32]) { queue.write_buffer(&self.job, IN_JOB, bytemuck::cast_slice(numbers)); }
    /// All of it once more, a part a frame.
    pub fn anew(&mut self) { self.stage = Stage::Field; if let Some(a) = &mut self.asked { a.1 = false; } }
    /// The coarse field alone and which probes lie in the open, for the light: the feet have it when all is made anew.
    pub fn fill(&self, device: &Device, queue: &Queue) {
        let v = volume_size().map(|n| n as u32); queue.write_buffer(&self.made, 0, &[0; 32]); self.tell(queue, 0, 0, 0);
        let mut e = device.create_command_encoder(&Default::default()); self.measure(&mut e);
        e.copy_buffer_to_texture(TexelCopyBufferInfo { buffer: &self.volume_bytes, layout: TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(256), rows_per_image: Some(v[1]) } }, self.volume.as_image_copy(), self.volume.size());
        queue.submit([e.finish()]);
    }
    /// How far round where it was begun each level is made.
    pub fn rings(&self) -> [f32; 4] {
        if self.hand { return HAND[self.rough as usize]; }
        std::array::from_fn(|l| if l as u32 >= self.finest { 1e9 } else if l as u32 + 1 == self.finest { self.near[3] } else { 0.0 })
    }
    fn measure(&self, e: &mut CommandEncoder) {
        let v = volume_size().map(|n| n as u32); let mut p = e.begin_compute_pass(&Default::default());
        self.tools.fill.run(&mut p, v[0].div_ceil(16), v[1].div_ceil(4), v[2].div_ceil(4));
        let probes = probe_size(self.settings.probe).iter().product::<u32>();
        self.tools.find.run(&mut p, probes.min(65536) / 64, probes.div_ceil(65536), 1);
        self.tools.count.run(&mut p, 1, 1, 1);
    }
    /// A small one is made anew round STAND, a part at a time from the coarsest, and nobody waits for the card.
    pub fn begin(&mut self, queue: &Queue, stand: V3, numbers: &[f32]) {
        self.told(queue, numbers); queue.write_buffer(&self.made, 0, &[0; 32]); queue.write_buffer(&self.groups, 0, bytemuck::cast_slice(&[0u32, 1, 1]));
        self.near = [stand[0], stand[1], stand[2], 0.0]; self.stage = Stage::Done;
    }
    pub fn part_of_it(&self, device: &Device, queue: &Queue, part: usize) {
        self.tell(queue, PARTS[self.rough as usize][part].0, part, 0);
        let mut e = device.create_command_encoder(&Default::default());
        { let mut p = e.begin_compute_pass(&Default::default()); self.tools.clear.run(&mut p, 1, 1, 1); self.tools.chunks.run(&mut p, 512, 1, 1); }
        // The card itself says how many: no more than 65535, or it leaves them all out.
        for (count, tool) in [(24, &self.tools.blocks), (4, &self.tools.mesh)] {
            e.copy_buffer_to_buffer(&self.made, count, &self.groups, 0, 4);
            let mut p = e.begin_compute_pass(&Default::default()); p.set_pipeline(&tool.pipe); p.set_bind_group(0, &tool.group, &[]); p.dispatch_workgroups_indirect(&self.groups, 0);
        }
        queue.submit([e.finish()]);
    }
    pub fn count(&self, device: &Device, queue: &Queue) -> Made {
        let mut e = device.create_command_encoder(&Default::default()); e.copy_buffer_to_buffer(&self.made, 0, &self.read, 0, 32); queue.submit([e.finish()]);
        bytemuck::pod_read_unaligned(&crate::render::fetched(device, &self.read))
    }
    /// The next part of the work.
    pub fn grow(&mut self, device: &Device, queue: &Queue, waits: bool) {
        // What the card had to say is taken up in the picture after it has said it, or now if one WAITS.
        if let Some((done, wanted)) = self.asked.clone() {
            if self.asked_in > 0 { self.asked_in -= 1; if self.asked_in > 0 && !waits { return; } self.fetch(done.clone()); }
            let _ = device.poll(if waits { PollType::wait_indefinitely() } else { PollType::Poll }); if !done.load(Ordering::Acquire) { return; }
            self.asked = None; let volume = matches!(self.reading, Reading::Volume); let buffer = if volume { &self.read_volume } else { &self.read };
            let bytes = buffer.slice(..).get_mapped_range().map(|r| r.to_vec()); buffer.unmap(); let Ok(bytes) = bytes else { return };
            if wanted { if volume { self.field = bytemuck::cast_slice(&bytes).to_vec(); } else { self.counts = bytemuck::pod_read_unaligned(&bytes); if let Stage::Made(level, ring) = self.stage { self.made_of(level, ring); } } }
            if self.stage == Stage::Done { return; }
        }
        let mut e = device.create_command_encoder(&Default::default());
        let v = volume_size().map(|n| n as u32);
        match self.stage {
            Stage::Done | Stage::Made(..) => (),
            Stage::Field => {
                queue.write_buffer(&self.made, 0, &[0; 32]);
                self.tell(queue, 0, 0, 0);
                self.measure(&mut e);
                let size = self.volume.size();
                e.copy_buffer_to_texture(TexelCopyBufferInfo { buffer: &self.volume_bytes, layout: TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(256), rows_per_image: Some(v[1]) } }, self.volume.as_image_copy(), size);
                e.copy_buffer_to_buffer(&self.volume_bytes, 0, &self.read_volume, 0, self.read_volume.size());
                queue.submit([e.finish()]);
                self.hear(Reading::Volume);
                self.finest = LEVELS - 1;
                self.stage = Stage::Choose(LEVELS - 1, 0);
            }
            Stage::Choose(level, ring) => {
                if ring == 0 { self.near = [self.stand[0], self.stand[1], self.stand[2], 0.0]; }
                self.tell(queue, level, ring, 0);
                {
                    let mut p = e.begin_compute_pass(&Default::default());
                    self.tools.clear.run(&mut p, 1, 1, 1);
                    self.tools.chunks.run(&mut p, 512, 1, 1);
                    self.tools.blocks.run(&mut p, 32768, 8, 1);
                }
                e.copy_buffer_to_buffer(&self.made, 0, &self.read, 0, 32);
                queue.submit([e.finish()]);
                self.hear(Reading::Counts);
                self.stage = Stage::Mesh(level, ring, 0);
            }
            Stage::Mesh(level, ring, first) => {
                let count = (self.counts.blocks.min(BLOCKS) - first).min(self.pace);
                self.tell(queue, level, ring, first);
                self.tools.mesh.run(&mut e.begin_compute_pass(&Default::default()), count, 1, 1);
                let last = first + count >= self.counts.blocks.min(BLOCKS);
                if last { e.copy_buffer_to_buffer(&self.made, 0, &self.read, 0, 32); }
                queue.submit([e.finish()]);
                self.stage = if last { self.hear(Reading::Counts); Stage::Made(level, ring) } else { Stage::Mesh(level, ring, first + count) };
            }
        }
    }
    fn hear(&mut self, what: Reading) {
        let done = Arc::new(AtomicBool::new(false)); self.asked = Some((done, true)); self.asked_in = crate::render::DONE_AFTER; self.reading = what;
    }
    fn fetch(&mut self, done: Arc<AtomicBool>) { self.asked_in = 0; let buffer = if matches!(self.reading, Reading::Volume) { &self.read_volume } else { &self.read }; buffer.slice(..).map_async(MapMode::Read, move |_| done.store(true, Ordering::Release)); }
    /// A ring of LEVEL is made: what comes after it.
    fn made_of(&mut self, level: u32, ring: usize) {
        let c = &self.counts;
        if self.over() { // what found no room would be a hole: from there on the coarser level is drawn
            self.near[3] = if level > 1 || ring == 0 { 0.0 } else { RINGS[ring - 1] }; self.stage = Stage::Done;
            println!("no room for all of this world: level {level} ends {} m from where it began, {c:?}", self.near[3]); return;
        }
        if level > 1 || ring + 1 == RINGS.len() { self.finest = level; self.near[3] = 0.0; } else { self.near[3] = RINGS[ring]; }
        self.stage = if self.finest > level { Stage::Choose(level, ring + 1) } else if level > 0 { Stage::Choose(level - 1, 0) } else { Stage::Done };
    }

    /// Metres from the rock, to about a hand.
    pub fn away(&self, p: V3) -> f32 {
        let n = volume_size();
        let at: V3 = std::array::from_fn(|i| ((p[i] - LOW[i]) / VOXEL - 0.5).clamp(0.0, n[i] as f32 - 1.001));
        let mut sum = 0.0;
        for k in 0..8 {
            let c: [usize; 3] = std::array::from_fn(|i| at[i] as usize + (k >> i & 1));
            let w: f32 = (0..3).map(|i| if k >> i & 1 == 1 { at[i].fract() } else { 1.0 - at[i].fract() }).product();
            sum += self.field[(c[2] * n[1] + c[1]) * 256 + c[0]] as f32 * w;
        }
        sum / 127.0 * VOXEL * 4.0
    }
    /// How high one stands under P.
    pub fn floor(&self, p: V3) -> f32 {
        let mut y = p[1];
        for _ in 0..200 { let d = self.away([p[0], y, p[2]]); if d < 0.02 || y < LOW[1] { break; } y -= d.max(0.02) * 0.7; }
        y
    }
    /// The place most in the open across the canyon, HIGH metres over its sand.
    pub fn way(&self, high: f32, z: f32) -> V3 {
        // The middle of the widest gap at a man's height.
        let (mut best, mut run) = ((0.0, 0), 0);
        for i in -self.aside..=self.aside { let x = i as f32 * 0.1; if self.away([x, 2.2, z]) > 0.05 { run += 1; if run > best.1 { best = (x - run as f32 * 0.05, run); } } else { run = 0; } }
        let x = best.0;
        [x, self.floor([x, 2.2, z]) + high, z]
    }
}
