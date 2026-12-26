//! Checks and pictures without a window, for work on the worlds: gorge OUT.png [WORLD] [size=W,H] [scale=S] [at=X,Z] [look=YAW,PITCH] [frames=N] [small] [words] [fingers].
//! gorge room: whether each world fits what the settings give it, on a PC and on a phone. gorge walks: whether one gets through each world, and never into its rock or into a place one cannot leave. They fail where one does not.
use crate::guide::{Did, Guide};
use crate::render::{Camera, Renderer, Settings, Sources, WORLDS};
use crate::walk::{Body, Bounds, PACE, RUN};
use wgpu::*;

fn room(device: &Device, queue: &Queue, format: TextureFormat, limits: &Limits) {
    let mut over = vec![];
    for phone in [false, true] {
        for (n, (name, _)) in WORLDS.iter().enumerate() {
            let s = Settings::of(limits, phone); let most = [s.clusters, s.vertices, s.quads];
            let sources = Sources::of(n); let mut r = Renderer::new(device.clone(), queue.clone(), format, s, &sources, true);
            r.world.stand = [0.0, 1.65, sources.site.walk[0]]; while !r.world.ready() { r.world.grow(device, queue, true); }
            let c = r.made(); let used = [c.clusters, c.vertices, c.quads]; let part = |i: usize| used[i] as f32 * 100.0 / most[i] as f32;
            println!("{name:8} {}: {:.0} % of the clusters, {:.0} % of the vertices, {:.0} % of the quads{}", if phone { "phone" } else { "PC   " }, part(0), part(1), part(2), if r.world.over() { "  NO ROOM" } else { "" });
            if r.world.over() { over.push(name.to_string()); }
        }
    }
    if !over.is_empty() { eprintln!("no room for {}", over.join(", ")); std::process::exit(1); }
}

/// Along the way to the gate, and then two hundred who go where chance takes them, at every rate of pictures.
fn walks(device: &Device, queue: &Queue, format: TextureFormat, limits: &Limits) {
    let mut wrong = 0;
    for (n, (name, _)) in WORLDS.iter().enumerate() {
        let sources = Sources::of(n); let site = sources.site; let mut r = Renderer::new(device.clone(), queue.clone(), format, Settings::of(limits, true), &sources, false);
        while !r.world.standing() { r.world.grow(device, queue, true); }
        let world = &r.world; let gate = site.gate.expect("a gate").1; let from = site.from.expect("a way in");
        let bounds = Bounds { side: (site.aside as f32 * 0.1).min(26.0), ends: [site.walk[0] - 4.0, gate.at[2] + 0.5], shut: None, dives: site.shoal.is_some() }; let shut = Bounds { shut: Some(&gate), ..bounds };
        let within = |b: &Body| [1.0, 1.55].iter().map(|h| world.away([b.foot[0], b.foot[1] + h, b.foot[2]])).fold(9.0, f32::min);
        let begins = Body::standing(world, from.at[0], from.at[1], from.at[2]); let path = crate::gate::path(world, &site);
        // By itself: from the gate one comes in by, and from a hundred places somebody has walked to and let go. Nowhere does it stand for a second.
        let goes = |b: &mut Body, look: [f32; 2], dt: f32| { let mut guide = Guide::new(true); let (mut look, mut t, mut still, mut most, mut from) = (look, 0.0f32, 0.0f32, (0.0f32, [0.0f32; 3]), b.foot); let mut slowest = 0.0f32;
            while gate.before(b.eye()) > 0.0 && t < 150.0 {
                let start = std::time::Instant::now(); guide.heeds(Did::default(), dt); let (want, turns) = guide.leads(n, world, &site, b, look, None, |_| false, dt); slowest = slowest.max(start.elapsed().as_secs_f32()); look = [look[0] + turns[0], look[1] + turns[1]];
                b.go(world, &bounds, want, dt); t += dt; if (b.foot[0] - from[0]).hypot(b.foot[2] - from[2]) > 0.15 { (from, still) = (b.foot, 0.0); } else if want != [0.0; 2] { still += dt; } if still > most.0 { most = (still, b.foot); }
            } (t, most, slowest) };
        let mut b = begins; let (t, most, slowest) = goes(&mut b, [from.yaw, 0.0], 1.0 / 60.0); wrong += (most.0 > 1.0) as u32; println!("{name:8} by itself: stood {:.2} s at most, at {:.1?}; {:.0} ms for a step at most", most.0, most.1, slowest * 1000.0);
        let through = gate.before(b.eye()) <= 0.0; wrong += !through as u32;
        println!("{name:8} {} after {t:.0} s, {:.1?}", if through { "through the gate" } else { "NOT THROUGH" }, b.foot);
        let mut seed = 7u32; let mut chance = || { seed = seed.wrapping_mul(1664525).wrapping_add(1013904223); (seed >> 8) as f32 / (1 << 24) as f32 };
        let (mut deepest, mut traps, mut hops, mut held, mut all) = (9.0f32, vec![], 0.0f32, 0u32, 0u32); let (mut ends, mut sides) = ([1e9f32, -1e9], [1e9f32, -1e9]);
        let (mut stands, mut slow) = (0u32, 9.0f32); let mut left = vec![]; let start = std::time::Instant::now(); for walker in 0..100 {
            let rate = [144.0f32, 60.0, 25.0, 6.0][walker % 4]; let at = path[(site.walk[0] + (site.walk[1] - site.walk[0]) * chance()) as usize];
            let mut b = Body::standing(world, at[0], at[1], at[2]); let mut yaw = 0.0;
            for _ in 0..25 {
                let pace; (yaw, pace) = (chance() * 6.2832, if chance() < 0.5 { PACE } else { PACE * RUN }); let want = [yaw.sin() * pace, yaw.cos() * pace];
                let mut still = 0.0;
                for _ in 0..(rate * (0.4 + 2.5 * chance())) as u32 {
                    let was = b; b.go(world, &shut, want, 1.0 / rate); let near = within(&b); if near < deepest { deepest = near; }
                    if near < 0.0 { traps.push(("in the rock", b.foot)); } let went = (b.foot[0] - was.foot[0]).hypot(b.foot[2] - was.foot[2]); all += 1; held += (went < 0.05 * pace / rate) as u32; still = if went < 0.05 * pace / rate { still + 1.0 / rate } else { 0.0 };
                    hops = hops.max((b.eye()[1] - was.eye()[1]).abs() * rate); ends = [ends[0].min(b.foot[2]), ends[1].max(b.foot[2])]; sides = [sides[0].min(b.foot[0]), sides[1].max(b.foot[0])];
                }
                if still > 0.4 { // in a corner: whoever turns away is out of it at once
                    let out = [1.571f32, 3.142, 4.712].map(|a| { let (s, c) = (yaw + a).sin_cos(); let mut c2 = b; for _ in 0..30 { c2.go(world, &shut, [s * PACE, c * PACE], 1.0 / 60.0); } (c2.foot[0] - b.foot[0]).hypot(c2.foot[2] - b.foot[2]) }).into_iter().fold(0.0, f32::max);
                    stands += 1; slow = slow.min(out); if out < 0.5 { traps.push(("turned away and not out at once", b.foot)); }
                }
                let leaves = (0..16).any(|k| { let a = k as f32 * 2.7489; let mut c = b; for _ in 0..90 { c.go(world, &shut, [a.sin() * PACE, a.cos() * PACE], 1.0 / 60.0); } (c.foot[0] - b.foot[0]).hypot(c.foot[2] - b.foot[2]) > 1.5 });
                if !leaves { traps.push(("cannot leave", b.foot)); break; }
            }
            left.push((b, [yaw, 0.0]));
        }
        let (mut late, mut longest, mut slowest) = (0u32, (0.0f32, [0.0f32; 3]), 0.0f32); for (at, look) in left { let mut b = at; let (_, most, slow) = goes(&mut b, look, 1.0 / 30.0); slowest = slowest.max(slow); if most.0 > longest.0 { longest = most; } late += (most.0 > 1.0 || gate.before(b.eye()) > 0.0) as u32; if gate.before(b.eye()) > 0.0 { println!("         from {:.1?} it gets no further than {:.1?}", at.foot, b.foot); } }
        println!("         let go in a hundred places: {late} did not get through or stood for over a second; stood {:.2} s at most, at {:.1?}; {:.0} ms for a step at most", longest.0, longest.1, slowest * 1000.0); wrong += late;
        wrong += traps.len() as u32;
        println!("         {:.1} us of the processor a picture; {stands} stood in a corner, turned away {slow:.1} m in half a second at the least;", start.elapsed().as_secs_f32() * 1e6 / all as f32);
        println!("         {:.2} m from the rock at the nearest, the eye {hops:.1} m/s up or down at most, stopped by something {:.0} % of the time, x {sides:.0?}, z {ends:.0?}; {} wrong {:.1?}", deepest, held as f32 * 100.0 / all as f32, traps.len(), &traps[..traps.len().min(6)]);
        // The same steps at every rate lead to the same place.
        let end = |rate: f32| { let mut b = Body::standing(world, path[40][0], path[40][1], path[40][2]); for i in 0..(6.0 * rate) as u32 { let a = (i as f32 / rate).floor() * 1.1; b.go(world, &shut, [a.sin() * PACE, a.cos() * PACE], 1.0 / rate); } b.foot };
        let (a, b) = (end(120.0), end(6.0)); println!("         six seconds at 120 pictures a second and at 6 end {:.2} m apart", (a[0] - b[0]).hypot(a[2] - b[2]));
    }
    if wrong > 0 { std::process::exit(1); }
}

pub fn run(args: &[String]) {
    let has = |name: &str| args.iter().any(|a| a == name);
    let of = |name: &str| -> Option<Vec<f32>> { args.iter().find_map(|a| a.strip_prefix(name)?.strip_prefix('=')).map(|v| v.split(',').map(|n| n.parse().expect("a number")).collect()) };
    let instance = Instance::new(InstanceDescriptor::new_without_display_handle());
    let adapter = pollster::block_on(instance.request_adapter(&RequestAdapterOptions { power_preference: PowerPreference::HighPerformance, ..Default::default() })).unwrap();
    let mut limits = if has("small") { Limits { max_storage_buffer_binding_size: 128 << 20, max_buffer_size: 256 << 20, ..Limits::default() } } else { adapter.limits() }; limits.max_storage_textures_per_shader_stage = 4;
    println!("{}", adapter.get_info().name);
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_features: Features::TIMESTAMP_QUERY | Features::TIMESTAMP_QUERY_INSIDE_ENCODERS, required_limits: limits.clone(), ..Default::default() })).unwrap();
    let format = TextureFormat::Rgba8Unorm;
    if has("room") { return room(&device, &queue, format, &limits); }
    if has("walks") { return walks(&device, &queue, format, &limits); }
    let world = WORLDS.iter().position(|w| has(w.0)).unwrap_or(0); let sources = Sources::of(world);
    let mut r = Renderer::new(device.clone(), queue.clone(), format, Settings::of(&limits, false), &sources, true); r.measuring = true;
    let shown = of("size").map_or([1920, 1080], |s| [s[0] as u32, s[1] as u32]); let scale = of("scale").map_or(0.67, |s| s[0]); let drawn = shown.map(|s| (s as f32 * scale) as u32);
    let out = device.create_texture(&TextureDescriptor { label: None, size: Extent3d { width: shown[0], height: shown[1], depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1, dimension: TextureDimension::D2, format, usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::COPY_SRC, view_formats: &[] });
    let view = out.create_view(&Default::default());
    let [x, z] = of("at").map_or([f32::NAN, sources.site.walk[0]], |a| [a[0], a[1]]); r.world.stand = [0.0, 1.65, z];
    while !r.world.ready() { r.world.grow(&device, &queue, true); }
    if let Some(l) = of("less") { r.less = l[0] as u32; }
    let words = has("words").then(|| { let mut w = crate::words::Words::new(&device, &queue, format); let fingers = has("fingers").then_some(2.0); w.say(&queue, shown, if fingers.is_some() { "LEFT THUMB  WALK    RIGHT THUMB  LOOK" } else { "CLICK  LOOK ROUND    W A S D  WALK    SHIFT  RUN    N  NEXT WORLD" }, 1.0, fingers, None); w });
    let way = r.world.way(0.0, z); let eye = Body::standing(&r.world, if x.is_nan() { way[0] } else { x }, way[1] + 1.6, z).eye(); let look = of("look").unwrap_or(vec![0.0, 0.0]);
    let frames = of("frames").map_or(120, |f| f[0] as u32); let mut sum: Vec<(&str, f32)> = vec![];
    for i in 0..frames {
        r.draw(&Camera::standing(eye, look[0], look[1], 1.35, shown, sources.site.sunward(), i as f32 / 60.0), Some((&view, words.as_ref())), drawn, shown);
        let times = r.times(); if i >= frames / 2 { if sum.is_empty() { sum = times } else { for (a, b) in sum.iter_mut().zip(times) { a.1 += b.1 } } }
    }
    let count = (frames - frames / 2) as f32;
    println!("{} at {eye:.1?}: {:.2} ms on the card, {}; {:?} triangles drawn for the eye and the sun, {} of {}", WORLDS[world].0, sum.iter().map(|t| t.1).sum::<f32>() / count, sum.iter().map(|(n, t)| format!("{n} {:.2}", t / count)).collect::<Vec<_>>().join(", "), r.drawn(), r.room(), r.made().triangles);
    save(&device, &queue, &out, &args[0]);
}
fn save(device: &Device, queue: &Queue, out: &Texture, name: &str) {
    let shown = [out.width(), out.height()];
    let row = (shown[0] * 4).next_multiple_of(256);
    let read = device.create_buffer(&BufferDescriptor { label: None, size: row as u64 * shown[1] as u64, usage: BufferUsages::MAP_READ | BufferUsages::COPY_DST, mapped_at_creation: false });
    let mut e = device.create_command_encoder(&Default::default());
    e.copy_texture_to_buffer(out.as_image_copy(), TexelCopyBufferInfo { buffer: &read, layout: TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } }, out.size());
    queue.submit([e.finish()]);
    read.slice(..).map_async(MapMode::Read, |r| r.unwrap());
    device.poll(PollType::wait_indefinitely()).unwrap();
    let data = read.slice(..).get_mapped_range().unwrap();
    let pixels: Vec<u8> = data.chunks(row as usize).flat_map(|l| l[..shown[0] as usize * 4].to_vec()).collect();
    let mut encoder = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(name).unwrap()), shown[0], shown[1]);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    encoder.write_header().unwrap().write_image_data(&pixels).unwrap();
}
