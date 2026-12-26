//! Words over the picture, in Iosevka: what to do, and the line of a world's source one holds.
use wgpu::*;

pub struct Words { pipe: RenderPipeline, told: Buffer, strokes: Buffer, group: BindGroup, thumbed: bool, begin: bool, said: (Vec<String>, [u32; 2], f32), count: u32, wide: f32, shown: bool, /** What a hand would take: where on the picture that is, by a ring, what the number is called, the number, and how strong. */ pub point: Option<([f32; 2], String, String, f32)> }
const MOST: usize = 2048;
/// What a finger can press: each name and its box, for a screen with SCALE pixels to one of the page's.
pub fn buttons(size: [u32; 2], scale: f32) -> [(&'static str, [f32; 4]); 4] {
    let (w, high) = (size[0] as f32, 48.0 * scale); let pad = pad(size, scale); let wide = |name: &str| (name.len() as f32 * 3.2 - 1.2) * LETTER * scale + 2.0 * pad; let edge = 8.0 * scale;
    let (help, next) = (wide("HELP"), wide("NEXT WORLD")); let (lamp, leave) = (wide("LAMP"), wide("LEAVE")); let end = w - edge * 2.0 - leave;
    [("LAMP", [edge, edge, edge + lamp, edge + high]), ("HELP", [edge * 2.0 + lamp, edge, edge * 2.0 + lamp + help, edge + high]), ("NEXT WORLD", [end - next, edge, end, edge + high]), ("LEAVE", [w - edge - leave, edge, w - edge, edge + high])]
}
fn pad(size: [u32; 2], scale: f32) -> f32 { ((size[0] as f32 / scale - 40.0 - 69.0 * LETTER) / 8.0).clamp(4.0, 14.0) * scale } // the four are 69 of a letter's units wide
/// How far a thumb goes for a walk, in the page's pixels; further is a run.
pub const STRIDE: f32 = 52.0;
const LETTER: f32 = 2.6; // of the page's pixels: a letter is two of these wide and four high
/// A small sign that points from AT toward TO, drawn as strong as MUCH.
#[derive(Clone, Copy)]
pub struct Mark { pub at: [f32; 2], pub to: [f32; 2], pub size: f32, pub much: f32, pub far: u32 }
type Strokes = Vec<[f32; 8]>;
const YELLOW: f32 = 0.0;
const WHITE: f32 = 1.0;
fn stroke([a, b, c, d]: [f32; 4], strong: f32) -> [f32; 8] { [a, b, c, d, -1.0, strong, YELLOW, 0.0] }
/// A line of a world's source with the ones before and after it, the place of the number in it and which line it is; what is held on the picture, by which a thread goes to that number; and a line under it.
pub struct Held { pub lines: [String; 3], pub number: [usize; 2], pub row: usize, pub name: String, pub at: [f32; 2], pub foot: String }
/// A letter is as wide as 3.2 of K, and half as wide as its em.
fn write(all: &mut Strokes, line: &str, left: f32, foot: f32, k: f32) { spell(all, line, left, foot, k * 6.4, YELLOW, 1.0) }
fn spell(all: &mut Strokes, line: &str, left: f32, foot: f32, em: f32, white: f32, strong: f32) {
    all.extend(line.chars().enumerate().filter(|(_, c)| ('!'..='~').contains(c)).map(|(n, c)| [left + n as f32 * em * 0.5, foot, 0.0, 0.0, (c as u32 - 32) as f32, strong, white, em]));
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
        Words { pipe, told, strokes, group, thumbed: false, begin: false, said: (vec![], [0; 2], 0.0), count: 0, wide: 1.0, shown: false, point: None }
    }
    /// The hint over an opening picture, where and as large as it is over the world later; there is nothing to press yet.
    pub fn begins(&mut self, queue: &Queue, size: [u32; 2], line: &str, big: f32, fingers: Option<f32>) {
        self.begin = true; self.said.0.clear(); self.say(queue, size, &[line], 1.0, big, fingers, None, None); self.begin = false; self.said.0.clear();
    }
    /// Has LINES at the foot of the next picture, each in the middle, as strong as MUCH, in letters BIG times the usual.
    /// FINGERS is the screen's scale where one walks by fingers: then the letters have a size of their own, and the buttons are there.
    pub fn say(&mut self, queue: &Queue, size: [u32; 2], lines: &[&str], much: f32, big: f32, fingers: Option<f32>, thumb: Option<[[f32; 2]; 2]>, mark: Option<Mark>) {
        let wrapped: Vec<String>; let mut short: Vec<&str> = vec![];
        // Each line's parts, as many beside each other as there is room for; without fingers only where a small window would make the letters lower than eight pixels.
        let unit = fingers.map_or((size[0].min(size[1]) as f32 * 0.0055 * big).clamp(1.9, 2.4), |s| LETTER * s * big); let room = (size[0] as f32 * 0.94 / (3.2 * unit)) as usize;
        let lines = if fingers.is_some() || lines.iter().any(|l| l.len() > room) { let mut all: Vec<String> = vec![];
            for line in lines { for (n, part) in line.split("    ").enumerate() { match all.last_mut() { Some(l) if n > 0 && l.len() + 4 + part.len() <= room => { *l += "    "; *l += part; } _ => all.push(part.trim().into()) } } }
            wrapped = all; short.extend(wrapped.iter().map(|l| l.as_str())); &short[..]
        } else { lines };
        self.shown = much > 0.0; if !self.shown { return; }
        let (w, h) = (size[0] as f32, size[1] as f32);
        let more = thumb.is_some() || mark.is_some() || self.point.is_some();
        if more || self.thumbed || self.said.1 != size || self.said.2 != big || self.said.0 != lines {
            self.thumbed = more;
            let longest = lines.iter().map(|l| l.chars().count()).max().unwrap_or(1) as f32;
            let k = fingers.map_or((h.min(w) * 0.0055 * big).max(1.9), |s| s * LETTER * big).min(w * 0.94 / (longest * 3.2)); self.wide = (k * 0.28).max(0.7); // a letter is 2 wide and 4 high of these
            let mut all: Strokes = vec![];
            for (row, line) in lines.iter().enumerate() {
                let left = (w - (line.chars().count() as f32 * 3.2 - 1.2) * k) * 0.5; let foot = h - fingers.filter(|_| w < h).map_or(0.0, |s| 40.0 * s) - k * (6.0 + 7.5 * (lines.len() - 1 - row) as f32); // upright the page has a note of its own in the corner
                write(&mut all, line, left, foot, k);
            }
            if let Some(s) = fingers.filter(|_| !self.begin) {
                for (name, [l, t, r, b]) in buttons(size, s) {
                    write(&mut all, name, l + pad(size, s), (t + b) * 0.5 + 2.0 * LETTER * s, LETTER * s);
                    all.extend([[l, t, r, t], [r, t, r, b], [r, b, l, b], [l, b, l, t]].map(|s| stroke(s, 1.0)));
                }
                if let Some([from, now]) = thumb { ring(&mut all, from, STRIDE * s, 1.0); ring(&mut all, now, 18.0 * s, 1.0); }
            }
            if let Some((at, name, number, much)) = &self.point {
                let em = fingers.map_or((h * 0.026).max(17.0), |s| 17.0 * s); let r = em * 0.22; ring(&mut all, *at, r, *much);
                let long = (name.len() as f32 * 0.5 + 0.4 + number.len() as f32 * 0.625) * em; let left = if at[0] + em * 0.7 + long < w { at[0] + em * 0.7 } else { at[0] - em * 0.7 - long }; let foot = at[1] + em * 0.25; spell(&mut all, name, left, foot, em, WHITE, *much); spell(&mut all, number, left + (name.len() as f32 * 0.5 + 0.4) * em, foot, em * 1.25, YELLOW, *much);
            }
            all.truncate(MOST - 48);
            if let Some(m) = mark { let [x, y] = m.at; let ([a, b], r) = (m.to, m.size); // two strokes that meet where it points
                for i in 0..4 { let back = i as f32 * r * 0.16; all.extend([1.0, -1.0].map(|s| stroke([x + a * (r - back), y + b * (r - back), x - b * r * s - a * back, y + a * r * s - b * back], m.much))); }
                let line = format!("{} M", m.far); let k = r * 0.2; let up = if b > 0.0 { y - r * 0.6 } else { y + r * 2.4 }; spell(&mut all, &line, x - line.len() as f32 * 1.6 * k, up, k * 6.4, YELLOW, m.much); }
            self.count = all.len() as u32; self.said = (lines.iter().map(|l| l.to_string()).collect(), size, big);
            queue.write_buffer(&self.strokes, 0, bytemuck::cast_slice(&all));
        }
        queue.write_buffer(&self.told, 0, bytemuck::cast_slice(&[w, h, much, self.wide, f32::from_bits(self.count), 0.0, 0.0, 0.0]));
    }
    /// The source line that made what is held, in the picture's upper part between its neighbours: its number large, and a thread from it down to the rock.
    pub fn holds(&mut self, queue: &Queue, size: [u32; 2], held: &Held, scale: f32) {
        const BIG: f32 = 2.1; // the number's letters beside the others
        let (w, h) = (size[0] as f32, size[1] as f32); let letters = |s: &str| s.chars().count() as f32 * 0.5; let [a, b] = held.number; let [before, line, after] = &held.lines;
        let long = letters(line).max(letters(before)).max(letters(after)) + letters(&line[a..b]) * (BIG - 1.0) + 2.5; let em = (w * 0.94 / long).min((h * 0.03).max(17.0 * scale)); self.wide = (em * 0.045).max(0.8);
        let left = ((w - long * em) * 0.5 + 2.5 * em).max(em * 2.8); let foot = h * 0.2; let mut all: Strokes = vec![[left - 2.7 * em, foot - 3.1 * em, (left + (long - 2.1) * em).min(w), foot + 2.5 * em, -2.0, 0.74, 0.0, 0.0]];
        for (n, (text, y)) in [(before, -2.1), (line, 0.0), (after, 1.8)].into_iter().enumerate() {
            let y = foot + y * em; let here = n == 1; let row = format!("{:>4}", held.row + n - 1); spell(&mut all, &row, left - 2.5 * em, y, em, WHITE, if here { 0.8 } else { 0.35 });
            if !here { spell(&mut all, text, left, y, em, WHITE, 0.55); continue; }
            let number = left + letters(&text[..a]) * em; let end = number + letters(&text[a..b]) * em * BIG;
            spell(&mut all, &text[..a], left, y, em, WHITE, 1.0); spell(&mut all, &text[a..b], number, y + 0.2 * em, em * BIG, YELLOW, 1.0); spell(&mut all, &text[b..], end, y, em, WHITE, 1.0);
            let r = 9.0 * scale.max(h / 900.0); let (middle, under) = ((number + end) * 0.5, y + 0.55 * em); let [x, y] = held.at; let (dx, dy) = (middle - x, under - y); let far = dx.hypot(dy).max(r);
            all.extend([stroke([number, under, end, under], 1.0), stroke([middle, under, x + dx / far * r, y + dy / far * r], 0.9)]); ring(&mut all, held.at, r, 1.0);
        }
        spell(&mut all, &held.name, left, foot - 3.5 * em, (em * 0.85).min((w * 0.98 - left) / letters(&held.name).max(1.0)), WHITE, 0.8);
        let small = (em * 0.85).min(w * 0.94 / letters(&held.foot).max(1.0)); spell(&mut all, &held.foot, (w - letters(&held.foot) * small) * 0.5, h - em * 1.6 - if w < h { 40.0 * scale } else { 0.0 }, small, WHITE, 0.9);
        all.truncate(MOST); self.count = all.len() as u32; self.shown = true; self.said.0.clear(); self.thumbed = true;
        queue.write_buffer(&self.strokes, 0, bytemuck::cast_slice(&all));
        queue.write_buffer(&self.told, 0, bytemuck::cast_slice(&[w, h, 1.0, self.wide, f32::from_bits(self.count), 0.0, 0.0, 0.0]));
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
