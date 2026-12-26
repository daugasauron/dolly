//! A gate from one world into the next: an opening in each, and the next world's picture where the eye sees through it.
use crate::render::{Camera, Renderer, Site, Sources};
use crate::words::Words;
use crate::world::{World, V3};
use wgpu::*;

/// Where a gate stands: its middle, which way one goes through (0 is along z), half its width and height.
#[derive(Clone, Copy, Debug)]
pub struct Place { pub at: V3, pub yaw: f32, pub half: [f32; 2] }
impl Place {
    fn ahead(&self) -> V3 { [self.yaw.sin(), 0.0, self.yaw.cos()] }
    /// Metres before it; less than none behind.
    pub fn before(&self, p: V3) -> f32 { let n = self.ahead(); (0..3).map(|i| (self.at[i] - p[i]) * n[i]).sum() }
    /// Whether one who goes from P to Q goes through.
    pub fn passed(&self, p: V3, q: V3) -> bool {
        let (a, b) = (self.before(p), self.before(q));
        let aside = (q[0] - self.at[0]) * self.yaw.cos() - (q[2] - self.at[2]) * self.yaw.sin();
        a > 0.0 && b <= 0.0 && aside.abs() < self.half[0] && (q[1] - self.at[1]).abs() < self.half[1]
    }
    /// Whether an eye C may see through it: near enough, before it, and it not all beside the picture.
    pub fn seen(&self, c: &Camera) -> bool {
        let before = self.before(c.eye);
        if !(0.0..60.0).contains(&before) { return false; }
        let across = [self.yaw.cos(), 0.0, -self.yaw.sin()];
        let corners = [[-1.0, -1.0], [1.0, -1.0], [-1.0, 1.0], [1.0, 1.0]].map(|[x, y]: [f32; 2]| {
            let d: V3 = std::array::from_fn(|i| self.at[i] + across[i] * x * self.half[0] - c.eye[i] + if i == 1 { y * self.half[1] } else { 0.0 });
            c.axes.map(|a| (0..3).map(|i| a[i] * d[i]).sum::<f32>())
        });
        !(corners.iter().all(|p| p[0] > p[2] * c.half[0]) || corners.iter().all(|p| p[0] < -p[2] * c.half[0]) || corners.iter().all(|p| p[2] < 0.0))
    }
    /// A place before this gate, as it is before the gate TO of the other world.
    pub fn across(&self, to: &Place, p: V3) -> V3 {
        let d: V3 = std::array::from_fn(|i| p[i] - self.at[i]);
        let turned = turn(to.yaw - self.yaw, d);
        std::array::from_fn(|i| to.at[i] + turned[i])
    }
    pub fn camera(&self, to: &Place, c: &Camera, sun: V3) -> Camera {
        Camera { eye: self.across(to, c.eye), axes: c.axes.map(|a| turn(to.yaw - self.yaw, a)), half: c.half, sun, time: c.time, gate: { let n = to.ahead(); [n[0], n[1], n[2], (0..3).map(|i| n[i] * to.at[i]).sum()] } }
    }
}
fn turn(by: f32, v: V3) -> V3 { let (s, c) = by.sin_cos(); [c * v[0] + s * v[2], v[1], c * v[2] - s * v[0]] }

/// The world behind the gate one walks towards: made while one is still in this one.
pub struct Beyond { pub world: usize, pub r: Renderer, pub sources: Sources }
/// Puts the two pictures together.
pub struct Gate { pipe: RenderPipeline, told: Buffer, /** The colour behind a gate where the next world is made only when one goes there. */ pub light: Option<V3> }
impl Gate {
    pub fn new(device: &Device, format: TextureFormat) -> Gate {
        let module = device.create_shader_module(ShaderModuleDescriptor { label: Some("gate"), source: ShaderSource::Wgsl(include_str!("wgsl/gate.wgsl").into()) });
        let entry = |binding, ty| BindGroupLayoutEntry { binding, visibility: ShaderStages::FRAGMENT, ty: BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None }, count: None };
        let read = BufferBindingType::Storage { read_only: true };
        let group = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &[entry(0, BufferBindingType::Uniform), entry(1, read), entry(2, read)] });
        let layout = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&group)], ..Default::default() }); // gpu@0 makes none by itself
        let pipe = device.create_render_pipeline(&RenderPipelineDescriptor { label: Some("gate"), layout: Some(&layout),
            vertex: VertexState { module: &module, entry_point: Some("whole"), compilation_options: Default::default(), buffers: &[] }, primitive: Default::default(), depth_stencil: None, multisample: Default::default(),
            fragment: Some(FragmentState { module: &module, entry_point: Some("through"), compilation_options: Default::default(), targets: &[Some(format.into())] }), multiview_mask: None, cache: None });
        let told = device.create_buffer(&BufferDescriptor { label: None, size: 112, usage: BufferUsages::UNIFORM | BufferUsages::COPY_DST, mapped_at_creation: false });
        Gate { pipe, told, light: None }
    }
    /// What C sees from world HERE: into VIEW, and through the gate the world BEYOND where it is made and can be seen.
    pub fn draw(&self, device: &Device, queue: &Queue, here: &mut Renderer, beyond: Option<&mut Beyond>, c: &Camera, view: &TextureView, words: Option<&Words>, drawn: [u32; 2], shown: [u32; 2]) -> bool {
        if let Some(place) = here.site.gate.map(|g| g.1).filter(|g| self.light.is_some() && g.seen(c) && g.before(c.eye) < 26.0) {
            if here.handed().is_none() { here.hand_over(shown); }
            here.draw(c, None, drawn, shown);
            self.show(device, queue, here, here, &place, c, shown, view, words);
            return false;
        }
        let way = here.site.gate.map(|g| g.1).filter(|g| g.seen(c)).zip(beyond).and_then(|(g, b)| Some((g, b.r.site.from?, b)));
        let Some((place, to, there)) = way.filter(|w| w.2.r.world.ready()) else { here.draw(c, Some((view, words)), drawn, shown); return false };
        here.draw(c, None, drawn, shown);
        let sun = there.r.site.sunward();
        there.r.draw(&place.camera(&to, c, sun), None, drawn, shown);
        self.show(device, queue, here, &there.r, &place, c, shown, view, words);
        true
    }
    /// HERE's handed picture into VIEW, THERE's where the eye C sees it through PLACE.
    pub fn show(&self, device: &Device, queue: &Queue, here: &Renderer, there: &Renderer, place: &Place, c: &Camera, shown: [u32; 2], view: &TextureView, words: Option<&Words>) {
        let [right, up, ahead] = c.axes;
        let light = self.light.unwrap_or([0.0; 3]);
        let n: [f32; 28] = [place.at[0], place.at[1], place.at[2], place.yaw, c.eye[0], c.eye[1], c.eye[2], c.time, right[0], right[1], right[2], c.half[0], up[0], up[1], up[2], c.half[1],
            ahead[0], ahead[1], ahead[2], 0.0, shown[0] as f32, shown[1] as f32, place.half[0], place.half[1], light[0], light[1], light[2], self.light.is_some() as u8 as f32];
        queue.write_buffer(&self.told, 0, bytemuck::cast_slice(&n));
        let group = device.create_bind_group(&BindGroupDescriptor { label: None, layout: &self.pipe.get_bind_group_layout(0), entries: &[
            BindGroupEntry { binding: 0, resource: self.told.as_entire_binding() }, BindGroupEntry { binding: 1, resource: here.handed().unwrap().as_entire_binding() }, BindGroupEntry { binding: 2, resource: there.handed().unwrap().as_entire_binding() }] });
        let mut e = device.create_command_encoder(&Default::default());
        {
            let mut p = e.begin_render_pass(&RenderPassDescriptor { color_attachments: &[Some(RenderPassColorAttachment { view, depth_slice: None, resolve_target: None, ops: Operations { load: LoadOp::Clear(Color::BLACK), store: StoreOp::Store } })], ..Default::default() });
            p.set_pipeline(&self.pipe); p.set_bind_group(0, &group, &[]); p.draw(0..3, 0..1);
            if let Some(words) = words { words.ink(&mut p); }
        }
        queue.submit([e.finish()]);
    }
}

/// Where an eye at FROM gets by GO: a shoulder's width from the rock and along it where it is in the way, down nothing he could
/// not get up again, up nothing steeper than a stair, always away from rock that is too near, not out of the world at its ends or sides, and through no gate that is SHUT.
/// A long stride is several short ones: where frames are few it would miss every narrow way.
pub fn step(world: &crate::world::World, site: &crate::render::Site, gates: bool, shut: bool, from: V3, go: [f32; 2]) -> V3 {
    let pieces = (go[0].hypot(go[1]) / 0.06).ceil().clamp(1.0, 16.0);
    (0..pieces as u32).fold(from, |at, _| short(world, site, gates, shut, at, go.map(|g| g / pieces)))
}
fn short(world: &crate::world::World, site: &crate::render::Site, gates: bool, shut: bool, from: V3, go: [f32; 2]) -> V3 {
    let gate = site.gate.as_ref().filter(|_| gates).map(|g| &g.1);
    let side = (site.aside as f32 * 0.1).min(26.0); let here = from[1] - 1.65;
    let (first, last) = (site.walk[0] - 4.0, gate.map_or(site.walk[1], |g| g.at[2] + 0.5));
    let near = |p: V3| world.away([p[0], p[1] - 0.5, p[2]]); let now = near(from);
    for (x, z) in [(go[0], go[1]), (go[0], 0.0), (0.0, go[1])] {
        let to = [from[0] + x, from[1], from[2] + z];
        if (to[2] < first && z < 0.0) || (to[2] > last && z > 0.0) || (to[0].abs() > side && x * from[0] > 0.0) || (shut && gate.is_some_and(|g| g.before(to) < 0.45 && g.before(to) < g.before(from))) { continue; }
        let long = x.hypot(z).max(1e-4) * 2.0; // half a metre further on
        if now > 0.32 && world.floor([from[0] + x / long, from[1] + 0.4, from[2] + z / long]) > here + 0.6 { continue; }
        let stands = world.floor([to[0], to[1] - 0.4, to[2]]) + 1.65; // free where he is now and where he will stand
        if near(to) > now.min(0.32) && near([to[0], stands, to[2]]) > now.min(0.32) && stands > from[1] - 0.6 { return to; }
    }
    from
}

/// Whoever pushes for two seconds and gets nowhere, in no direction, is lifted back to where he last stood freely.
#[derive(Default)]
pub struct Footing { free: V3, held: f32 }
impl Footing {
    pub fn at(&mut self, place: V3) { *self = Footing { free: place, held: 0.0 }; }
    pub fn keeps(&mut self, world: &crate::world::World, was: V3, eye: V3, pushes: bool, dt: f32, goes: impl Fn(V3, [f32; 2]) -> V3) -> V3 {
        if !pushes || (eye[0] - was[0]).hypot(eye[2] - was[2]) > 0.1 * dt { self.held = 0.0; if world.away([eye[0], eye[1] - 0.5, eye[2]]) > 0.5 { self.free = eye; } return eye; }
        self.held += dt;
        if self.held < 2.0 { return eye; }
        self.held = 0.0;
        // Asked with his own steps: a longer stride gets out of corners his own never leave.
        let pace = 2.8 * dt; let steps = (0.3 / pace).ceil().clamp(1.0, 60.0) as u32;
        let leaves = (0..16).any(|i| { let (s, c) = (i as f32 * 0.3927).sin_cos(); let to = (0..steps).fold(eye, |at, _| goes(at, [s * pace, c * pace])); (to[0] - eye[0]).hypot(to[2] - eye[2]) > 0.15 });
        if leaves { eye } else { self.free }
    }
}
/// Everywhere one gets by foot from START, each place with the one before it, until one is at an END.
pub fn reach(start: V3, step: impl Fn(V3, [f32; 2]) -> V3, floor: impl Fn(V3) -> f32, end: impl Fn(V3) -> bool) -> (std::collections::HashMap<(i32, i32), (V3, (i32, i32))>, Option<(i32, i32)>) {
    let key = |p: V3| ((p[0] * 5.0).round() as i32, (p[2] * 5.0).round() as i32);
    let mut seen = std::collections::HashMap::from([(key(start), (start, key(start)))]); let mut next = std::collections::VecDeque::from([start]);
    while let Some(p) = next.pop_front() {
        if end(p) { return (seen, Some(key(p))); }
        for (x, z) in [(0.1, 0.0), (-0.1, 0.0), (0.0, 0.1), (0.0, -0.1)] {
            let mut q = p; for _ in 0..2 { q = step(q, [x, z]); q[1] = floor([q[0], q[1] - 0.4, q[2]]) + 1.65; }
            if (q[0] - p[0]).abs() + (q[2] - p[2]).abs() < 0.15 { continue; }
            if let std::collections::hash_map::Entry::Vacant(e) = seen.entry(key(q)) { e.insert((q, key(p))); next.push_back(q); }
        }
    }
    (seen, None)
}
/// One who walks by himself, for tests, with a player's own steps along a way he has looked for.
#[derive(Default)]
pub struct Walker { exact: f32, sent: [f32; 2], way: Vec<V3>, since: f32 }
impl Walker {
    /// Which way he looks to get from EYE to TO, and how much of a full stride he takes: never past the next piece of his way.
    pub fn looks(&mut self, world: &crate::world::World, site: &crate::render::Site, eye: V3, to: [f32; 2], dt: f32) -> (f32, f32) {
        self.since += dt; self.exact -= dt;
        if self.since > 0.7 { self.exact = 2.0; } // it hangs on a corner
        if self.sent != to || self.since > 1.5 {
            (self.sent, self.since) = (to, 0.0);
            let last = site.gate.as_ref().map_or(to[1], |g| to[1].min(g.1.at[2])); // what lies behind the gate is another world
            let (seen, end) = reach(eye, |p, go| step(world, site, true, false, p, go), |p| world.floor(p), |p| (p[0] - to[0]).hypot(p[2] - last) < 1.0);
            self.way.clear(); let mut at = end;
            while let Some((p, before)) = at.and_then(|k| seen.get(&k)) { self.way.push(*p); if Some(*before) == at { break; } at = Some(*before); }
        }
        while self.way.last().is_some_and(|p| (p[0] - eye[0]).hypot(p[2] - eye[2]) < if self.exact > 0.0 { 0.05 } else { (6.0 * dt).clamp(0.06, 0.24) }) { self.way.pop(); self.since = 0.0; }
        let to = self.way.last().map_or(to, |p| [p[0], p[2]]);
        let (x, z) = (to[0] - eye[0], to[1] - eye[2]); let wiggles = if self.exact > 0.0 && self.since > 0.2 { 0.9 * (self.since * 23.0).sin() } else { 0.0 }; (x.atan2(z) + wiggles, (x.hypot(z) / (10.0 * dt).max(1e-4)).min(1.0))
    }
}
/// The way through a world, an eye's place for each metre: along the widest; then, where there is a gate, to it and through.
pub fn path(world: &World, site: &Site, gates: bool) -> Vec<V3> {
    let (end, gate) = (site.walk[1], site.gate.filter(|_| gates).map(|g| g.1)); let to = gate.map_or(end, |g| g.at[2] + 1.0);
    let mut path: Vec<V3> = (0..=(to as i32 + 6)).map(|z| { let z = z as f32; let w = world.way(1.65, z.min(end)); match gate {
        Some(g) if z > end - 8.0 => { let f = ((z - end + 8.0) / (g.at[2] - 2.0 - end + 8.0).max(1.0)).clamp(0.0, 1.0); let x = w[0] + (g.at[0] - w[0]) * f; [x, world.floor([x, 2.4, z]) + 1.65, z] }
        _ => w } }).collect();
    for _ in 0..12 { for i in 1..path.len() - 1 { for a in 0..2 { path[i][a] = path[i][a] * 0.5 + (path[i - 1][a] + path[i + 1][a]) * 0.25; } } }
    path
}
