//! Words over the picture, in Iosevka: how one walks, until one does.
use wgpu::*;

pub struct Words { pipe: RenderPipeline, told: Buffer, strokes: Buffer, group: BindGroup, said: String, count: u32, wide: f32, shown: bool }
const MOST: usize = 512;
/// How far a thumb goes for a walk, in the page's pixels; further is a run.
pub const STRIDE: f32 = 52.0;
const LETTER: f32 = 2.6; // of the page's pixels: a letter is two of these wide and four high
const NEXT: &str = "NEXT WORLD";
/// The one thing a finger can press, and its box, for a screen with SCALE pixels to one of the page's.
pub fn button(size: [u32; 2], scale: f32) -> [f32; 4] { let (w, edge) = (size[0] as f32, 8.0 * scale); [w - edge - ((NEXT.len() as f32 * 3.2 - 1.2) * LETTER + 24.0) * scale, edge, w - edge, edge + 48.0 * scale] }
type Strokes = Vec<[f32; 8]>;
fn stroke([a, b, c, d]: [f32; 4], strong: f32) -> [f32; 8] { [a, b, c, d, -1.0, strong, 0.0, 0.0] }
/// A letter is as wide as 3.2 of K, and half as wide as its em.
fn write(all: &mut Strokes, line: &str, left: f32, foot: f32, k: f32) {
    all.extend(line.chars().enumerate().filter(|(_, c)| ('!'..='~').contains(c)).map(|(n, c)| [left + n as f32 * k * 3.2, foot, 0.0, 0.0, (c as u32 - 32) as f32, 1.0, 0.0, k * 6.4]));
}
fn ring(all: &mut Strokes, at: [f32; 2], radius: f32, strong: f32) {
    let p = |i: usize| { let a = i as f32 * std::f32::consts::TAU / 20.0; [at[0] + a.cos() * radius, at[1] + a.sin() * radius] };
    all.extend((0..20).map(|i| { let (a, b) = (p(i), p(i + 1)); stroke([a[0], a[1], b[0], b[1]], strong) }));
}
impl Words {
    pub fn new(device: &Device, queue: &Queue, format: TextureFormat) -> Words {
        let module = device.create_shader_module(ShaderModuleDescriptor { label: Some("words"), source: ShaderSource::Wgsl(include_str!("wgsl/words.wgsl").into()) });
        let entry = |binding, visibility, ty| BindGroupLayoutEntry { binding, visibility, ty: BindingType::Buffer { ty, has_dynamic_offset: false, min_binding_size: None }, count: None };
        let layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor { label: None, entries: &[entry(0, ShaderStages::VERTEX_FRAGMENT, BufferBindingType::Uniform), entry(1, ShaderStages::VERTEX_FRAGMENT, BufferBindingType::Storage { read_only: true }),
            BindGroupLayoutEntry { binding: 2, visibility: ShaderStages::FRAGMENT, ty: BindingType::Texture { sample_type: TextureSampleType::Float { filterable: true }, view_dimension: TextureViewDimension::D2, multisampled: false }, count: None },
            BindGroupLayoutEntry { binding: 3, visibility: ShaderStages::FRAGMENT, ty: BindingType::Sampler(SamplerBindingType::Filtering), count: None }] });
        let size = Extent3d { width: 640, height: 408, depth_or_array_layers: 1 };
        let letters = device.create_texture(&TextureDescriptor { label: Some("letters"), size, mip_level_count: 1, sample_count: 1, dimension: TextureDimension::D2, format: TextureFormat::R8Unorm, usage: TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST, view_formats: &[] });
        queue.write_texture(letters.as_image_copy(), include_bytes!("letters.bin"), TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(640), rows_per_image: Some(408) }, size);
        let (letters, smoothly) = (letters.create_view(&Default::default()), device.create_sampler(&SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, ..Default::default() }));
        let whole = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&layout)], ..Default::default() });
        let pipe = device.create_render_pipeline(&RenderPipelineDescriptor { label: Some("words"), layout: Some(&whole),
            vertex: VertexState { module: &module, entry_point: Some("stroke"), compilation_options: Default::default(), buffers: &[] }, primitive: Default::default(), depth_stencil: None, multisample: Default::default(),
            fragment: Some(FragmentState { module: &module, entry_point: Some("ink"), compilation_options: Default::default(), targets: &[Some(ColorTargetState { format, blend: Some(BlendState::PREMULTIPLIED_ALPHA_BLENDING), write_mask: ColorWrites::ALL })] }), multiview_mask: None, cache: None });
        let buffer = |size, usage| device.create_buffer(&BufferDescriptor { label: None, size, usage: usage | BufferUsages::COPY_DST, mapped_at_creation: false });
        let (told, strokes) = (buffer(32, BufferUsages::UNIFORM), buffer(MOST as u64 * 32, BufferUsages::STORAGE));
        let group = device.create_bind_group(&BindGroupDescriptor { label: None, layout: &layout, entries: &[BindGroupEntry { binding: 0, resource: told.as_entire_binding() }, BindGroupEntry { binding: 1, resource: strokes.as_entire_binding() },
            BindGroupEntry { binding: 2, resource: BindingResource::TextureView(&letters) }, BindGroupEntry { binding: 3, resource: BindingResource::Sampler(&smoothly) }] });
        Words { pipe, told, strokes, group, said: String::new(), count: 0, wide: 1.0, shown: false }
    }
    /// Has LINE at the foot of the next picture, in as many rows as it needs, as strong as MUCH. FINGERS is the screen's scale where one walks by fingers:
    /// then there is a button for the next world, and THUMB shows where the left one came down and where it is.
    pub fn say(&mut self, queue: &Queue, size: [u32; 2], line: &str, much: f32, fingers: Option<f32>, thumb: Option<[[f32; 2]; 2]>) {
        let (w, h) = (size[0] as f32, size[1] as f32); let line = if much > 0.0 { line } else { "" };
        self.shown = !line.is_empty() || fingers.is_some(); if !self.shown { return; }
        let now = format!("{line}{size:?}{thumb:?}{fingers:?}");
        if self.said != now {
            let k = fingers.map_or((w.min(h) * 0.0055).clamp(1.9, 4.0), |s| s * LETTER); let room = (w * 0.94 / (3.2 * k)) as usize; self.wide = (k * 0.28).max(0.7);
            let mut rows: Vec<String> = vec![];
            for part in line.split("    ") { match rows.last_mut() { Some(row) if row.len() + 4 + part.len() <= room => { *row += "    "; *row += part; } _ => rows.push(part.into()) } }
            let mut all: Strokes = vec![];
            for (n, row) in rows.iter().enumerate() { // upright the page has a note of its own in the corner
                write(&mut all, row, (w - (row.len() as f32 * 3.2 - 1.2) * k) * 0.5, h - fingers.filter(|_| w < h).map_or(0.0, |s| 40.0 * s) - k * (6.0 + 7.5 * (rows.len() - 1 - n) as f32), k);
            }
            if let Some(s) = fingers {
                let [l, t, r, b] = button(size, s); write(&mut all, NEXT, l + 12.0 * s, (t + b) * 0.5 + 2.0 * LETTER * s, LETTER * s);
                all.extend([[l, t, r, t], [r, t, r, b], [r, b, l, b], [l, b, l, t]].map(|s| stroke(s, 1.0)));
                if let Some([from, now]) = thumb { ring(&mut all, from, STRIDE * s, 0.7); ring(&mut all, now, 18.0 * s, 1.0); }
            }
            all.truncate(MOST); self.count = all.len() as u32; self.said = now;
            queue.write_buffer(&self.strokes, 0, bytemuck::cast_slice(&all));
        }
        // The line fades; the button stays.
        queue.write_buffer(&self.told, 0, bytemuck::cast_slice(&[w, h, if fingers.is_some() { 1.0 } else { much }, self.wide, f32::from_bits(self.count), 0.0, 0.0, 0.0]));
    }
    /// Them and nothing else in VIEW.
    pub fn alone(&self, device: &Device, queue: &Queue, view: &TextureView) {
        let mut e = device.create_command_encoder(&Default::default());
        self.ink(&mut e.begin_render_pass(&RenderPassDescriptor { color_attachments: &[Some(RenderPassColorAttachment { view, depth_slice: None, resolve_target: None, ops: Operations { load: LoadOp::Clear(Color::BLACK), store: StoreOp::Store } })], ..Default::default() }));
        queue.submit([e.finish()]);
    }
    /// Draws them over what PASS has drawn: the picture's own last pass, since Dolly shows each submit that draws on the page as a frame of its own.
    pub fn ink<'a>(&'a self, pass: &mut RenderPass<'a>) {
        if self.shown { pass.set_pipeline(&self.pipe); pass.set_bind_group(0, &self.group, &[]); pass.draw(0..6, 0..self.count * 2); }
    }
}
