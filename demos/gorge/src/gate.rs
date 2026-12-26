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

/// The way through a world, an eye's place for each metre: along the widest, and then to its gate and through.
pub fn path(world: &World, site: &Site) -> Vec<V3> { let mut path = vec![]; while !longer(&mut path, world, site, 999) {} path }
/// Up to METRES more of that PATH. Whether it is whole; then it is smooth as well.
pub fn longer(path: &mut Vec<V3>, world: &World, site: &Site, metres: usize) -> bool {
    let end = site.walk[1]; let gate = site.gate.map(|g| g.1); let whole = gate.map_or(end, |g| g.at[2] + 1.0) as usize + 7;
    if path.len() == whole { return true; }
    for z in path.len()..whole.min(path.len() + metres) {
        let z = z as f32; let w = world.way(1.65, z.min(end));
        path.push(match gate {
            Some(g) if z > end - 8.0 => { let f = ((z - end + 8.0) / (g.at[2] - 2.0 - end + 8.0).max(1.0)).clamp(0.0, 1.0); let x = w[0] + (g.at[0] - w[0]) * f; [x, world.floor([x, 2.4, z]) + 1.65, z] }
            _ => w });
    }
    if path.len() < whole { return false; }
    for _ in 0..12 { for i in 1..path.len() - 1 { for a in 0..2 { path[i][a] = path[i][a] * 0.5 + (path[i - 1][a] + path[i + 1][a]) * 0.25; } } }
    true
}
