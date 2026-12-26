//! Pictures without a window, for work on the renderer: gorge OUT.png WIDTH HEIGHT SCALE FRAMES X Y Z YAW PITCH [SUN-TURN SUN-HEIGHT] [small]
//! gorge room: whether each world fits what the settings give it, on a PC and on a phone; it fails where one does not.
use crate::render::{Camera, Renderer, Settings, Sources, WORLDS};
use crate::world::V3;
use wgpu::*;

fn room(device: &Device, queue: &Queue, format: TextureFormat, limits: &Limits) {
    let mut over = vec![];
    for phone in [false, true] {
        for (name, ..) in WORLDS.iter() {
            let s = Settings::of(limits, phone); let most = [s.clusters, s.vertices, s.quads];
            let sources = Sources::read("", name); let mut r = Renderer::new(device.clone(), queue.clone(), format, s, &sources, true);
            r.world.stand = [0.0, 1.65, sources.site.walk[0]]; while !r.world.ready() { r.world.grow(device, queue, true); }
            let c = r.made(); let used = [c.clusters, c.vertices, c.quads]; let part = |i: usize| used[i] as f32 * 100.0 / most[i] as f32;
            println!("{name:8} {}: {:.0} % of the clusters, {:.0} % of the vertices, {:.0} % of the quads{}", if phone { "phone" } else { "PC   " }, part(0), part(1), part(2), if r.world.over() { "  NO ROOM" } else { "" });
            if r.world.over() { over.push(name.to_string()); }
        }
    }
    if !over.is_empty() { eprintln!("no room for {}", over.join(", ")); std::process::exit(1); }
}
pub fn run(args: &[String]) {
    let n = |i: usize, or: f32| args.get(i).and_then(|a| a.parse().ok()).unwrap_or(or);
    if args.iter().any(|a| a == "sound") { return sound(&args[0]); }
    if args.iter().any(|a| a == "walk-sound") { return walk_sound(&args[0], args[1].parse().unwrap(), args[2].parse().unwrap(), args[3].parse().unwrap()); }
    let instance = Instance::new(InstanceDescriptor::new_without_display_handle());
    let adapter = pollster::block_on(instance.request_adapter(&RequestAdapterOptions { power_preference: PowerPreference::HighPerformance, ..Default::default() })).unwrap();
    let mut limits = adapter.limits();
    println!("{}", adapter.get_info().name);
    let features = Features::TIMESTAMP_QUERY | Features::TIMESTAMP_QUERY_INSIDE_ENCODERS;
    if args.iter().any(|a| a == "small") { limits = Limits { max_storage_buffer_binding_size: 128 << 20, max_buffer_size: 256 << 20, ..Limits::default() }; }
    let mut settings = Settings::of(&limits, false); for _ in 0..args.iter().find_map(|a| a.strip_prefix("room=")?.parse().ok()).unwrap_or(0) { settings = settings.smaller().unwrap(); } // as the page after so many refusals
    limits.max_storage_textures_per_shader_stage = 4; let limits_ = limits.clone();
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_features: features, required_limits: limits, ..Default::default() })).unwrap();
    let format = TextureFormat::Rgba8Unorm;
    if args.iter().any(|a| a == "room") { return room(&device, &queue, format, &limits_); }
    let sources = Sources::read("", WORLDS.iter().map(|w| w.0).find(|w| args.iter().any(|a| a == w)).unwrap_or("canyon"));
    // laws=FILE: the world's text for each reader of its numbers, for a check of the shaders elsewhere.
    if let Some(file) = args.iter().find_map(|a| a.strip_prefix("laws=")) { use crate::laws::Reader; for (n, r) in [("nobody", Reader::Nobody), ("job", Reader::Job), ("frame", Reader::Frame), ("feeler", Reader::Feeler)] { std::fs::write(format!("{file}.{n}"), sources.laws.text(r)).unwrap(); } return; }
    let mut r = Renderer::new(device.clone(), queue.clone(), format, settings, &sources, true);
    r.measuring = true; if let Some(l) = args.iter().find_map(|a| a.strip_prefix("lod=")?.parse().ok()) { r.lod_pixels = l; } if let Some(l) = args.iter().find_map(|a| a.strip_prefix("less=")?.parse().ok()) { r.less = l; } // the page asks for 1.0 where it draws in full
    let shown = [n(1, 2560.0) as u32, n(2, 1440.0) as u32];
    let drawn = shown.map(|s| (s as f32 * n(3, 0.67)) as u32);
    let (turn, high) = (n(10, sources.site.sun[0]), n(11, sources.site.sun[1]));
    let sun = [turn.sin() * high.cos(), high.sin(), turn.cos() * high.cos()];
    let out = device.create_texture(&TextureDescriptor { label: None, size: Extent3d { width: shown[0], height: shown[1], depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1, dimension: TextureDimension::D2, format, usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::COPY_SRC, view_formats: &[] });
    let view = out.create_view(&Default::default());
    // half=N: a picture of the world while it grows, after so many parts of the work; parts: what each made, and when.
    let half: Option<usize> = args.iter().find_map(|a| a.strip_prefix("half=")?.parse().ok()); let mut parts = 0;
    r.world.stand = [0.0, 1.65, sources.site.walk[0]]; // as one who has walked there sees it: what has no room is missing far from here
    let start = std::time::Instant::now();
    let early = args.iter().any(|a| a == "early");
    while !(r.world.ready() || early && r.world.standing()) && half.is_none_or(|h| parts < h) {
        r.world.grow(&device, &queue, true); parts += 1;
        if args.iter().any(|a| a == "parts") { device.poll(PollType::wait_indefinitely()).unwrap(); println!("{parts}: {:.0} ms, finest {}, near {:.0}, {} blocks", start.elapsed().as_secs_f32() * 1000.0, r.world.finest, r.world.near[3], r.world.counts.blocks); }
    }
    if half.is_some() { r.world.pace = 0; }
    device.poll(PollType::wait_indefinitely()).unwrap();
    println!("the world in {:.2} s: {:?}", start.elapsed().as_secs_f32(), r.made());
    if args.iter().any(|a| a == "map") { for y in (0..12).rev() { println!("{}", (-60..60).map(|x| if r.world.away([x as f32 * 0.5, y as f32, n(7, 12.0)]) > 0.0 { '.' } else { '#' }).collect::<String>()); } }
    if let Some(files) = args.iter().find_map(|a| a.strip_prefix("walk=")) { let (pictures, sound) = files.split_once(',').unwrap(); return walk(r, &device, &queue, sources, shown, n(4, 72.0), args.iter().find_map(|a| a.strip_prefix("from=")?.parse().ok()), pictures, sound); }
    // enters: who only holds W after coming in by this world's gate, from twenty places across it: where he stands still, for how long, and when he has the first lantern.
    if args.iter().any(|a| a == "enters") {
        let to = sources.site.from.unwrap(); let lights = r.lights(); println!("in at {to:?}; lanterns {lights:.1?}");
        for rate in [60.0f32, 20.0] { for k in 0..20 {
            let x = to.at[0] + (k as f32 / 19.0 * 2.0 - 1.0) * (to.half[0] - 0.35); let yaw = 0.01f32;
            let mut eye = [x, r.world.floor([x, 2.4, to.at[2] + 0.05]) + 1.65, to.at[2] + 0.05]; let mut footing = crate::gate::Footing::default(); footing.at(eye);
            let (mut still, mut longest, mut stood, mut mark, mut lit) = (0.0f32, 0.0f32, eye, eye, None);
            for i in 0..(rate * 25.0) as usize {
                let go = [yaw.sin() * 2.8 / rate, yaw.cos() * 2.8 / rate]; let was = eye;
                let goes = |at, go| crate::gate::step(&r.world, &sources.site, true, true, at, go);
                eye = footing.keeps(&r.world, was, goes(was, go), true, 1.0 / rate, goes);
                let stand = r.world.floor([eye[0], eye[1] - 0.4, eye[2]]) + 1.65; eye[1] += (stand - eye[1]) * (1.0 - (-9.0 / rate).exp());
                if (eye[0] - mark[0]).hypot(eye[2] - mark[2]) > 0.25 { mark = eye; still = 0.0; } else { still += 1.0 / rate; if still > longest { longest = still; stood = eye; } }
                if (eye[0] - lights[0][0]).hypot(eye[2] - lights[0][2]) < 2.6 { lit = lit.or(Some(i as f32 / rate)); }
                if lit.is_some_and(|t| i as f32 / rate > t + 4.0) { break; }
            }
            println!("{rate:.0} a second, in at x {x:.2}: {} the longest stand {longest:.1} s at {stood:.1?}, ends at {eye:.1?}", lit.map_or("NO LANTERN".into(), |t| format!("lantern after {t:.1} s")));
        } }
        for z in 0..34 { let z = 18.0 + z as f32 * 0.6; println!("{z:5.1} {}", (-20..=60).map(|i| if r.world.away([i as f32 * 0.15, 1.2, z]) > 0.32 { '.' } else { '#' }).collect::<String>()); }
        return;
    }
    if args.iter().any(|a| a == "door") { return door(&mut r, &device, &queue, &args[0], shown, sun, n(3, 0.67)); }
    if let Some(file) = args.iter().find_map(|a| a.strip_prefix("things=")) { let bytes = std::fs::read(file).unwrap(); r.put(bytes[16..].chunks_exact(80).map(bytemuck::pod_read_unaligned).collect()); }
    if let Some(file) = args.iter().find_map(|a| a.strip_prefix("lines=")) { let said = std::fs::read_to_string(file).unwrap(); r.draw(&Camera::standing([0.0; 3], 0.0, 0.0, 1.0, shown, sun, 0.0), Some((&view, None)), drawn, shown); print!("{}", r.say(said)); }
    if args.iter().any(|a| a == "gate") { return gate(&mut r, &device, &queue, &args[0], shown, n(3, 0.67), &sources, [n(5, 0.0), n(6, 1.65), n(7, 12.0)], [n(8, 0.0), n(9, 0.0)], args.iter().find_map(|a| a.strip_prefix("film="))); }
    if args.iter().any(|a| a == "light") { // a gate with nothing made behind it yet
        let mut both = crate::gate::Gate::new(&device, format); both.light = Some(Sources::read("", WORLDS[sources.site.gate.expect("a gate").0].0).dawn());
        for i in 0..150 { both.draw(&device, &queue, &mut r, None, &Camera::standing([n(5, 0.0), n(6, 1.65), n(7, 12.0)], n(8, 0.0), n(9, 0.0), 1.35, shown, sun, i as f32 / 60.0), &view, None, drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); }
        return save(&device, &queue, &out, &args[0]);
    }
    if args.iter().any(|a| a == "opening") {
        let start = std::time::Instant::now();
        crate::render::Opening::new(&device, &queue, TextureFormat::Rgba8Unorm, &sources, shown).draw(&device, &queue, &view, 1.0, None);
        device.poll(PollType::wait_indefinitely()).unwrap();
        println!("the opening in {:.0} ms", start.elapsed().as_secs_f32() * 1000.0);
    }
    if args.iter().any(|a| a == "again") {
        let start = std::time::Instant::now();
        let said = r.try_sources(&sources);
        println!("the same sources again: {said:?} after {:.0} ms", start.elapsed().as_secs_f32() * 1000.0);
        let other = Sources::read("", "city");
        let said = r.try_sources(&other);
        println!("other sources: {said:?} after {:.0} ms", start.elapsed().as_secs_f32() * 1000.0);
        while !r.world.ready() { r.world.grow(&device, &queue, true); }
        device.poll(PollType::wait_indefinitely()).unwrap();
        println!("whole after {:.0} ms", start.elapsed().as_secs_f32() * 1000.0);
    }
    if let Some(file) = args.iter().find_map(|a| a.strip_prefix("field=")) {
        let n = crate::world::volume_size(); let l = crate::world::LOW;
        let mut b: Vec<u8> = bytemuck::cast_slice(&[n[0] as u32, n[1] as u32, n[2] as u32, 256]).to_vec(); b.extend_from_slice(bytemuck::cast_slice(&[l[0], l[1], l[2], crate::world::VOXEL])); b.extend_from_slice(bytemuck::cast_slice(r.world.field())); std::fs::write(file, b).unwrap();
    }
    if args.iter().any(|a| a == "ways") { for z in 14..150 { print!("{z}:{:.1} ", r.world.way(0.0, z as f32)[0]); } println!(); }
    if let Some(m) = args.iter().find_map(|a| a.strip_prefix("morning=")?.parse().ok()) { r.morning = m; }
    if let Some(l) = args.iter().find_map(|a| a.strip_prefix("lit=")?.parse().ok()) { r.light(l); }
    if let Some(n) = args.iter().find_map(|a| a.strip_prefix("rising=")?.parse().ok()) { r.rising = Some((n, r.world.way(1.65, 0.0_f32.max(args.get(7).and_then(|a| a.parse().ok()).unwrap_or(12.0))), -30.0)); }
    r.lamp = args.iter().any(|a| a == "lamp");
    if args.iter().any(|a| a == "trail") { let at = r.world.way(1.65, n(7, 12.0)); for i in 0..90 { let d = i as f32 * 0.1; r.tread([at[0] + 0.6 * (d * 0.8).sin(), at[1], at[2] + 9.0 - d]); } }
    // straight: how long one goes on who holds W and nothing else.
    if args.iter().any(|a| a == "straight") {
        let from = sources.site.from.map_or([0.0; 3], |f| f.at); let mut p = [from[0], r.world.floor([from[0], from[1], from[2]]) + 1.65, from[2]]; let mut stuck = 0;
        for i in 0..6000 { let q = crate::gate::step(&r.world, &sources.site, true, true, p, [0.0, 2.8 / 60.0]); stuck = if q[2] - p[2] < 0.01 { stuck + 1 } else { 0 }; p = q; p[1] = r.world.floor([p[0], p[1] - 0.4, p[2]]) + 1.65; if stuck == 60 { println!("stands still after {:.1} s at {p:?}", i as f32 / 60.0 - 1.0); break; } }
        return;
    }
    // alone: the round of a walker who lights every lantern, from where one comes in to the gate; how long it takes him.
    if args.iter().any(|a| a == "alone") {
        let site = &sources.site; let gate = site.gate.expect("a gate").1; let lights = r.lights(); let mut dark: Vec<V3> = lights.clone(); let from = site.from.map_or([0.0, 0.0, n(7, 12.0)], |f| f.at);
        for dt in [0.012f32, 0.017, 0.022, 0.03, 0.05] {
            dark.clone_from(&lights); let mut eye = [from[0], r.world.floor([from[0], 2.4, from[2]]) + 1.65, from[2]]; let mut walker = crate::gate::Walker::default(); let mut t = 0.0;
            while t < 200.0 && gate.before(eye) > 0.0 { t += dt;
                let to = dark.iter().min_by(|a, b| (a[0] - eye[0]).hypot(a[2] - eye[2]).total_cmp(&(b[0] - eye[0]).hypot(b[2] - eye[2]))).map_or([gate.at[0], gate.at[2] + 2.0], |l| [l[0], l[2]]);
                let (yaw, stride) = walker.looks(&r.world, site, eye, to, dt); let (sin, cos) = yaw.sin_cos(); let pace = dt * 10.0 * stride;
                eye = crate::gate::step(&r.world, site, true, site.door && !dark.is_empty(), eye, [sin * pace, cos * pace]);
                let stand = r.world.floor([eye[0], eye[1] - 0.4, eye[2]]) + 1.65; eye[1] += (stand - eye[1]) * (1.0 - (-dt * 9.0).exp());
                let was = dark.len(); dark.retain(|l| (l[0] - eye[0]).hypot(l[2] - eye[2]) > 2.6); if dark.len() < was { print!("{t:.0} s, "); }
            }
            println!("alone, {dt} s a frame: {} dark, {} after {t:.0} s, at {eye:.1?}", dark.len(), if gate.before(eye) <= 0.0 { "through the gate" } else { "NOT THROUGH" });
        }
        return;
    }
    // roam: everywhere one gets by foot from Z, the gate shut; how far that reaches.
    if args.iter().any(|a| a == "roam") {
        let site = &sources.site; let start = r.world.way(1.65, n(7, 12.0)); let start = args.iter().find_map(|a| { let (x, z) = a.strip_prefix("start=")?.split_once(",")?; let (x, z) = (x.parse().ok()?, z.parse().ok()?); Some([x, r.world.floor([x, 2.4, z]) + 1.65, z]) }).unwrap_or(start); let key = |p: V3| ((p[0] * 5.0).round() as i32, (p[2] * 5.0).round() as i32);
        let seen: std::collections::HashMap<_, _> = crate::gate::reach(start, |p, go| crate::gate::step(&r.world, site, true, !args.iter().any(|a| a == "open"), p, go), |p| r.world.floor(p), |_| false).0.into_iter().map(|(k, (p, _))| (k, p)).collect();
        for a in 0..3 { let v = |f: fn(f32, f32) -> f32, s: f32| seen.values().fold(s, |m, p| f(m, p[a])); println!("{} from {:.1} to {:.1}", ["across", "eye's height", "along"][a], v(f32::min, 1e9), v(f32::max, -1e9)); }
        println!("{} places; behind the gate: {}", seen.len(), site.gate.map_or(0, |g| seen.values().filter(|p| g.1.before(**p) < 0.0).count()));
        for (n, l) in r.lights().iter().enumerate() { println!("lantern {n} at {l:.1?}: {:.2} from where one gets, {:.2} from the rock", seen.values().map(|p| (p[0] - l[0]).hypot(p[2] - l[2])).fold(99.0, f32::min), r.world.away(*l)); }
        // Traps: whoever runs from one of these places until he is stopped must be able to turn and leave.
        if args.iter().any(|a| a.starts_with("start=")) { return; }
        let shut = !args.iter().any(|a| a == "open"); let mut traps = std::collections::HashMap::<_, (u32, u32)>::new();
        let run = |p: V3, a: f32, steps: usize, dt: f32, speed: f32| { let mut p = p; for _ in 0..steps { p = crate::gate::step(&r.world, site, true, shut, p, [a.sin() * speed * dt, a.cos() * speed * dt]); let stand = r.world.floor([p[0], p[1] - 0.4, p[2]]) + 1.65; p[1] += (stand - p[1]) * (1.0 - (-dt * 9.0).exp()); } p };
        for p in seen.values().step_by(1 + seen.len() / 1200) { for a in 0..16 { for dt in [0.012, 0.05] {
            let turn = a as f32 * 0.3927; let end = run(*p, turn, (2.0 / dt) as usize, dt, 7.0); let gone = |q: V3, from: V3| (q[0] - from[0]).hypot(q[2] - from[2]) > 0.05;
            if (0..16).any(|b| gone(run(end, b as f32 * 0.3927, (0.5 / dt) as usize, dt, 2.8), end)) { continue; }
            // Held there, and the footing must bring him out.
            let mut footing = crate::gate::Footing::default(); footing.at(*p); let mut at = end; for _ in 0..(2.2 / dt) as usize { at = footing.keeps(&r.world, at, at, true, dt, |from, go| crate::gate::step(&r.world, site, true, shut, from, go)); }
            let free = (0..16).any(|b| gone(run(at, b as f32 * 0.3927, (0.5 / dt) as usize, dt, 2.8), at));
            let one = traps.entry(key(end)).or_insert((0, 0)); one.0 += 1; if !free { one.1 += 1; println!("for good: from {p:.2?} to {end:.2?}, lifted to {at:.2?}, {:.2} from the rock where he began, {dt} s a frame", r.world.away([p[0], p[1] - 0.5, p[2]])); }
        } } }
        println!("traps: {} places, {} for good, {:?}", traps.len(), traps.values().filter(|t| t.1 > 0).count(), traps.iter().take(12).map(|(k, n)| (k.0 as f32 / 5.0, k.1 as f32 / 5.0, n.0)).collect::<Vec<_>>());
        for z in (0..164).rev().step_by(8) { println!("{z:3} {}", (-75..=75).map(|x| if (0..8).any(|d| (0..2).any(|e| seen.contains_key(&(x * 2 + e, (z - d) * 5)))) { '.' } else { ' ' }).collect::<String>()); }
        return;
    }
    let words = args.iter().any(|a| a == "words").then(|| { let mut w = crate::words::Words::new(&device, &queue, format); w.say(&queue, shown, &["W A S D  WALK    SHIFT  RUN    CLICK  LOOK ROUND WITH THE MOUSE", "N  NEXT WORLD    T  BE SHOWN ROUND    H  THIS LINE    Q  LEAVE"], 1.0, 1.0, args.iter().any(|a| a == "fingers").then_some(3.0), Some([[180.0, 900.0], [260.0, 800.0]]), Some(crate::words::Mark { at: [shown[0] as f32 - 80.0, shown[1] as f32 * 0.45], to: [1.0, 0.0], size: 30.0, much: 1.0, far: 42 })); w });
    let eye = r.world.way(n(6, 1.7), n(7, 12.0));
    println!("at {eye:?}, {} away", r.world.away(eye));
    let mut eye = [eye[0] + n(5, 0.0), eye[1], eye[2]];
    // begin: from the very place and with the very look the page begins with at Z.
    if args.iter().any(|a| a == "begin") { eye = crate::gate::path(&r.world, &sources.site, true)[n(7, 12.0) as usize]; let to: V3 = std::array::from_fn(|i| sources.site.gaze[i] - eye[i]); println!("look {:.4} {:.4} from {eye:?}", to[0].atan2(to[2]), to[1].atan2(to[0].hypot(to[2]))); }
    let frames = n(4, 120.0) as usize;
    let mut sum: Vec<(&str, f32)> = vec![];
    for i in 0..frames {
        let t = i as f32 / 60.0;
        r.draw(&Camera::standing(eye, n(8, 0.0), n(9, 0.0), 1.35, shown, sun, t), Some((&view, words.as_ref())), drawn, shown);
        if i % 30 == 0 && args.iter().any(|a| a == "track") { println!("{t:.1} {}", r.walking()); }
        let times = r.times();
        if let (true, Some(dir)) = (i % 2 == 0, args.iter().find_map(|a| a.strip_prefix("film="))) { save(&device, &queue, &out, &format!("{dir}/{:04}.png", i / 2)); }
        if i >= frames / 2 { if sum.is_empty() { sum = times } else { for (a, b) in sum.iter_mut().zip(times) { a.1 += b.1 } } }
    }
    // turn=N: then it looks back as the page does at the sunrise, N pictures a second, and each of the first pictures is kept.
    if let Some(rate) = args.iter().find_map(|a| a.strip_prefix("turn=")?.parse::<f32>().ok()) {
        let mut yaw = n(8, 0.0);
        for i in 0..24 {
            yaw += (std::f32::consts::PI - 0.05 - yaw) * (1.0 - (-1.6 / rate).exp());
            r.draw(&Camera::standing(eye, yaw, 0.05, 1.35, shown, sun, frames as f32 / 60.0 + i as f32 / rate), Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap();
            println!("{i}: yaw {yaw:.2} {}", r.room());
            if i % 2 == 0 || rate < 4.0 { save(&device, &queue, &out, &args[0].replace(".png", &format!("-{:02}.png", i))); }
        }
        return;
    }
    // early: pressed at in the first picture, long before the world is whole: how long until the hand has it, and what the world was then.
    if early {
        r = Renderer::new(device.clone(), queue.clone(), format, r.settings, &sources, false); r.fit(drawn, shown); let _ = device.poll(PollType::wait_indefinitely()); let start = std::time::Instant::now(); let ms = || start.elapsed().as_secs_f32() * 1000.0;
        let c = |t: f32| Camera::standing(eye, n(8, 0.0), n(9, 0.0), 1.35, shown, sun, t); r.world.stand = [eye[0], eye[1], eye[2] + 10.0]; r.wanted = true;
        while !r.begun() { r.world.pace = 65535; r.world.grow(&device, &queue, true); } println!("something stands after {:.0} ms", ms());
        println!("a hand: {} after {:.0} ms", r.handy(&sources), ms()); let mut pictures = 0;
        while r.sees(eye, c(0.0).axes[2]).is_none() && pictures < 300 { r.look(eye, c(0.0).axes[2]); r.draw(&c(pictures as f32 / 60.0), Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); pictures += 1; }
        println!("held: {} after {pictures} pictures and {:.0} ms, with {:.0} of 100 of the world made", r.grasp(eye, c(0.0).axes[2]), ms(), r.world.part() * 100.0); if r.hold.as_ref().unwrap().grip.is_none() { return; }
        // The hand has pulled and is open already: what it pulled at comes all the same.
        for i in 0..400 { let g = r.hold.as_ref().unwrap().grip.clone().unwrap(); let c = c(1.0 + i as f32 / 60.0); r.pull(g.wants(eye, c.axes[0], [0.0, 0.5]), eye); r.draw(&c, Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); if [8, 20, 40].contains(&i) { save(&device, &queue, &out, &args[0].replace(".png", &format!("-at{i}.png"))); } if r.settled() { println!("it stays after {i} pictures"); break; } }
        let number = { let h = r.hold.as_ref().unwrap(); let g = h.grip.as_ref().unwrap(); (h.laws.all[g.which[g.pick]].of.clone(), g.was, h.laws.all[g.which[g.pick]].now) }; println!("{number:?}"); save(&device, &queue, &out, &args[0].replace(".png", "-1.png"));
        r.let_go(); r.wanted = false; let (mut drawn_so, t) = (0, ms()); let mut did: Vec<(f32, String)> = vec![]; let mut after = 0; while after < 8 { if r.world.ready() { after += 1; } let one = ms(); assert!(r.begun(), "nothing to draw"); r.draw(&c(9.0), Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); drawn_so += 1; did.push((ms() - one, std::mem::take(&mut r.did))); } println!("the whole world {:.0} ms and {drawn_so} pictures later, each of them drawn", ms() - t); did.sort_by(|a, b| b.0.total_cmp(&a.0)); println!("the longest: {}", did.iter().take(8).map(|d| format!("{:.0} ({})", d.0, d.1)).collect::<Vec<_>>().join(", "));
        let t = ms(); let way: Vec<V3> = (0..=140).map(|z| r.world.way(1.65, z as f32)).collect(); println!("the way {} long in {:.1} ms", way.len(), ms() - t); let t = ms(); std::fs::write("/home/daug/dev/dolly/work/swarm/scratch-05/tmp/field", bytemuck::cast_slice::<i8, u8>(r.world.field())).unwrap(); println!("the field written in {:.1} ms", ms() - t);
        save(&device, &queue, &out, &args[0].replace(".png", "-2.png")); return;
    }
    // pull=RIGHT,DOWN,PICK: looks at what lies in the middle, takes hold of it and moves it so far in ninety steps, as page.rs does, and lets go. Pictures before, half way, at the end, and of the full world after.
    // quick: a hand that is at once where it goes, nearer and away; which way the number went, against a slow hand's.
    if args.iter().any(|a| a == "quick") {
        r.handy(&sources); let c = Camera::standing(eye, n(8, 0.0), n(9, 0.0), 1.35, shown, sun, 1.0);
        for down in [0.1f32, 0.26, 0.5, -0.1, -0.2, -0.4] {
            if !r.grasp(c.eye, c.axes[2]) { println!("nothing there"); return; } let g = r.hold.as_ref().unwrap().grip.clone().unwrap(); let number = |r: &Renderer| r.hold.as_ref().unwrap().laws.all[g.which[0]].now; let was = number(&r); let mut steps = vec![];
            for slow in [true, false] {
                for i in 0..160 { let k = if slow { (i as f32 / 80.0).min(1.0) } else { 1.0 }; r.pull(g.wants(c.eye, c.axes[0], [0.0, down * k]), c.eye); r.draw(&c, Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); }
                steps.push(number(&r)); r.let_go(); r.back(c.eye); for _ in 0..20 { r.draw(&c, Some((&view, None)), drawn, shown); device.poll(PollType::wait_indefinitely()).unwrap(); } if slow { r.grasp(c.eye, c.axes[2]); }
            }
            println!("{:.1} m away, up {:.1}, {} by {down}: from {was:.2} slowly to {:.2}, at once to {:.2}{}", g.far, g.up[1], r.hold.as_ref().unwrap().laws.all[g.which[0]].of, steps[0], steps[1], { let away = -down.signum() * g.metres[0].signum(); let [a, b] = [0, 1].map(|i| (steps[i] - was) * away); if a < 0.0 || b < 0.0 { "  THE OTHER WAY" } else if b < was.abs() * 1e-3 { "  NOTHING" } else if b < a * 0.7 || a < b * 0.7 { "  SHORT" } else { "" } });
        }
        return;
    }
    // resize: the first picture in another size, and the one after.
    if args.iter().any(|a| a == "resize") {
        let c = |t: f32| Camera::standing(eye, n(8, 0.0), n(9, 0.0), 1.35, shown, sun, t); for i in 0..60 { r.draw(&c(i as f32 / 60.0), Some((&view, None)), drawn, shown); } save(&device, &queue, &out, &args[0].replace(".png", "-0.png"));
        for i in 1..=2 { r.draw(&c(1.0 + i as f32 / 60.0), Some((&view, None)), [drawn[0] * 3 / 4, drawn[1] * 3 / 4], shown); save(&device, &queue, &out, &args[0].replace(".png", &format!("-{i}.png"))); }
        return;
    }
    if let Some(to) = args.iter().find_map(|a| a.strip_prefix("pull=")) {
        let to: Vec<f32> = to.split(',').map(|v| v.parse().unwrap()).collect(); let camera = |t: f32| Camera::standing(eye, n(8, 0.0), n(9, 0.0), 1.35, shown, sun, t);
        let rest = |device: &Device| device.poll(PollType::wait_indefinitely()).unwrap(); let start = std::time::Instant::now(); let ms = || start.elapsed().as_secs_f32() * 1000.0;
        println!("{} numbers; the hand is ready: {} after {:.0} ms", sources.laws.all.len(), r.handy(&sources), ms());
        let mut words = crate::words::Words::new(&device, &queue, format); let c = camera(0.0); let t = ms(); let mut looks = 0;
        let seen = loop { looks += 1; if let Some(s) = r.look(c.eye, c.axes[2]) { break Some(s); } r.draw(&c, Some((&view, None)), drawn, shown); if looks > 200 { break None; } };
        println!("seen after {looks} pictures, {:.0} ms: {seen:?}", ms() - t); words.point = seen.map(|(name, number)| ([shown[0] as f32 * 0.5, shown[1] as f32 * 0.5], name, number, 1.0)); words.say(&queue, shown, &["HOLD THE MOUSE BUTTON ON ANYTHING AND PULL IT TOWARD YOU", "W A S D  WALK    MOUSE  LOOK    N  NEXT WORLD    H  ALL KEYS"], 1.0, 0.85, None, None, None);
        r.draw(&c, Some((&view, Some(&words))), drawn, shown); save(&device, &queue, &out, &args[0].replace(".png", "-1.png"));
        let t = ms(); let got = r.grasp(c.eye, c.axes[2]); println!("grasp: {got} in {:.1} ms", ms() - t); if !got { return; }
        { let h = r.hold.as_mut().unwrap(); if to.len() > 2 { h.turn(to[2] as i32); } let g = h.grip.as_ref().unwrap(); println!("{:.2} m away at {:.1?}, facing {:.1?}", g.far, g.at, g.up);
            for (i, l) in g.which.iter().enumerate() { let l = &h.laws.all[*l]; let line = sources.world[..l.at.start].rfind('\n').map_or(0, |i| i + 1); println!("{} {} in {}: {}", if i == g.pick { ">" } else { " " }, l.now, l.of, sources.world[line..].lines().next().unwrap().trim().chars().take(170).collect::<String>()); } }
        let small = [drawn[0] / 2, drawn[1] / 2]; let name = args.iter().find(|a| WORLDS.iter().any(|w| w.0 == **a)).unwrap();
        for (what, drawn) in [("sharp", drawn), ("as while pulling", small)] { let mut t: Vec<f32> = (0..60).map(|i| { let t = ms(); r.draw(&camera(1.0 + i as f32 / 60.0), Some((&view, None)), drawn, shown); rest(&device); ms() - t }).collect(); t.sort_by(f32::total_cmp); println!("nothing pulled, {what}: middle {:.1} ms, 95 of a hundred {:.1}, worst {:.1}", t[30], t[56], t[59]); }
        for part in 1..=2 {
            let (mut makes, mut draws) = (vec![], vec![]); let mut did: Vec<(f32, String)> = vec![]; let mut steps = 0;
            for i in 1..=100 {
                let k = ((part - 1) as f32 + (i as f32 / 45.0).min(1.0)) * 0.5; let c = camera(2.0 + part as f32 + i as f32 / 60.0); let g = r.hold.as_ref().unwrap().grip.clone().unwrap(); let t = ms();
                let moved = r.pull(g.wants(eye, c.axes[0], [to[0] * k, to[1] * k]), eye); steps += moved as u32; rest(&device); let u = ms(); makes.push(u - t);
                r.draw(&c, Some((&view, None)), small, shown); rest(&device); draws.push(ms() - u); let last = ms() - t; r.came(last > 17.0); did.push((last, format!("{} {}", std::mem::take(&mut r.did), if moved { "moved" } else { "" })));
                if moved && i % 6 == 1 { let h = r.hold.as_ref().unwrap(); println!("{part} {i:2}: {:.4}", h.laws.all[g.which[g.pick]].now); }
            }
            let of = |f: &[f32]| { let mut f = f.to_vec(); f.sort_by(f32::total_cmp); format!("middle {:.1} ms, 95 of a hundred {:.1}, worst {:.1}", f[f.len() / 2], f[f.len() * 95 / 100], f[f.len() - 1]) };
            let both: Vec<f32> = makes.iter().zip(&draws).map(|(a, b)| a + b).collect(); println!("{steps} steps in 100 pictures, {:.0} ms; a picture: {}; making: {}; drawing: {}", both.iter().sum::<f32>(), of(&both), of(&makes), of(&draws));
            did.sort_by(|a, b| b.0.total_cmp(&a.0)); println!("the longest: {}", did.iter().take(8).map(|d| format!("{:.0} ({})", d.0, d.1)).collect::<Vec<_>>().join(", "));
            for w in r.hold.as_ref().unwrap().worlds() { println!("a small world: {:?}", w.count(&device, &queue)); }
            { let h = r.hold.as_ref().unwrap(); let g = h.grip.as_ref().unwrap(); let (lines, number, row) = h.laws.line(&sources.world, g.which[g.pick], if shown[0] < shown[1] { 34 } else { 74 });
                words.holds(&queue, shown, &crate::words::Held { lines, number, row, name: format!("~/gorge/{name}.wgsl"), at: [shown[0] as f32 * 0.5, shown[1] as f32 * 0.55], foot: format!("down: nearer   up: away   wheel: another number, {} of {}   let go: it stays", g.pick + 1, g.which.len()) }, if shown[0] < shown[1] { shown[0] as f32 / 390.0 } else { 1.0 }); }
            let t = ms(); r.draw(&camera(5.0), Some((&view, Some(&words))), drawn, shown); rest(&device); println!("sharp again: {:.1} ms", ms() - t);
            for i in 0..50 { r.draw(&camera(5.0 + i as f32 / 60.0), Some((&view, Some(&words))), drawn, shown); } save(&device, &queue, &out, &args[0].replace(".png", &format!("-{}.png", part + 1)));
        }
        let t = ms(); let n = r.let_go(); println!("let go of {n:?}"); while !r.world.ready() { r.draw(&camera(6.0), Some((&view, None)), drawn, shown); } rest(&device); println!("the full world {:.0} ms later", ms() - t);
        for i in 0..90 { r.draw(&camera(6.0 + i as f32 / 60.0), Some((&view, None)), drawn, shown); } save(&device, &queue, &out, &args[0].replace(".png", "-4.png"));
        return;
    }
    let count = (frames - frames / 2) as f32;
    println!("{:?} triangles drawn for the eye and the sun", r.drawn());
    println!("{} MB on the card; ms a frame: {:.2} = {}", r.bytes / 1_000_000, sum.iter().map(|t| t.1).sum::<f32>() / count, sum.iter().map(|(n, t)| format!("{n} {:.2}", t / count)).collect::<Vec<_>>().join(", "));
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

/// The walk of one who only holds W, from the start through the lanterns, the sunrise and the gate into the next world: SECONDS of it at sixty pictures a second,
/// each a sixtieth of a second after the one before however long it took. Raw RGBA into PICTURES, 32-bit stereo samples into SOUND. The steps are the page's (page.rs).
fn walk(mut r: Renderer, device: &Device, queue: &Queue, mut sources: Sources, shown: [u32; 2], seconds: f32, from: Option<f32>, pictures: &str, sound_file: &str) {
    use std::io::Write;
    const DT: f32 = 1.0 / 60.0;
    let next = sources.site.gate.expect("a gate").0;
    let other = Sources::read("", WORLDS[next].0);
    let mut there = Renderer::new(device.clone(), queue.clone(), TextureFormat::Rgba8Unorm, Settings::of(&device.limits(), false), &other, false);
    if let Some(from) = there.site.from { there.world.stand = from.at; }
    while !there.world.ready() { there.world.grow(device, queue, true); }
    r.hand_over(shown); there.hand_over(shown); r.lod_pixels = 1.0; there.lod_pixels = 1.0; r.measuring = false;
    let mut beyond = Some(crate::gate::Beyond { world: next, r: there, sources: other });
    let gate = crate::gate::Gate::new(device, TextureFormat::Rgba8Unorm);
    let mut words = crate::words::Words::new(device, queue, TextureFormat::Rgba8Unorm);
    let out = device.create_texture(&TextureDescriptor { label: None, size: Extent3d { width: shown[0], height: shown[1], depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1, dimension: TextureDimension::D2, format: TextureFormat::Rgba8Unorm, usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::COPY_SRC, view_formats: &[] });
    let view = out.create_view(&Default::default());
    let row = (shown[0] * 4).next_multiple_of(256);
    let read = device.create_buffer(&BufferDescriptor { label: None, size: row as u64 * shown[1] as u64, usage: BufferUsages::MAP_READ | BufferUsages::COPY_DST, mapped_at_creation: false });
    let (mut film, mut samples) = (std::fs::File::create(pictures).unwrap(), std::fs::File::create(sound_file).unwrap());
    let mut at_world = WORLDS.iter().position(|w| w.0 == "city").unwrap();
    let mut eye = r.world.way(1.65, from.unwrap_or(sources.site.walk[0])); eye[1] = r.world.floor([eye[0], 2.4, eye[2]]) + 1.65;
    let (mut yaw, mut pitch) = (0.0f32, 0.142f32); // as in the browser, where the look back leaves 0.010 of it
    let mut sound = crate::sound::Sound::default(); let mut footing = crate::gate::Footing::default(); footing.at(eye); let mut walker = crate::gate::Walker::default();
    let (mut lit, mut gazes, mut went, mut sought) = (0u32, 0.0f32, None::<[f32; 2]>, 0.0f32);
    let mut news = (format!("{} LANTERNS ARE DARK HERE    FOLLOW THE TAXI AND LIGHT THEM    THEN IT IS MORNING", sources.site.light_count), 7.0f32);
    let before = 150; // pictures nobody sees, in which the light settles
    let whole = (seconds * 60.0) as usize;
    for i in 0..before + whole {
        let time = i as f32 * DT; let filmed = i >= before; let dt = if i >= before + 60 { DT } else { 0.0 }; // one stands for a second, then goes
        let was = eye; gazes = (gazes - dt).max(0.0);
        let f = if gazes > 0.0 {
            let back = *went.get_or_insert([yaw, pitch]);
            let ([to, high], quick) = if gazes < 2.2 { (back, 2.6) } else { ([std::f32::consts::PI - 0.05, 0.05], 1.6) };
            let round = (to - yaw + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
            yaw += round * (1.0 - (-dt * quick).exp()); pitch += (high - pitch) * (1.0 - (-dt * 3.0).exp()); 0.0
        } else { went = None; 1.0 };
        let mut ways = yaw;
        if beyond.is_none() { // in the next world straight ahead is a rock: the test's walker leads to the next lantern, and the view follows
            if let Some(to) = sound.call { ways = walker.looks(&r.world, &sources.site, eye, [to[0], to[2]], dt).0; let round = (ways - yaw + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI; yaw += round * (1.0 - (-dt * 1.5).exp()); }
        }
        let (sin, cos) = ways.sin_cos(); let go = [sin * f * dt * 2.8, cos * f * dt * 2.8];
        for car in r.taxi.iter().chain(&r.other) { eye = car.keeps_out(eye); }
        let from = eye; let goes = |at, go| crate::gate::step(&r.world, &sources.site, true, beyond.is_none(), at, go);
        eye = footing.keeps(&r.world, from, goes(from, go), f != 0.0, dt, goes);
        let stand = r.world.floor([eye[0], eye[1] - 0.4, eye[2]]) + 1.65; eye[1] += (stand - eye[1]) * (1.0 - (-dt * 9.0).exp());
        let passed = sources.site.gate.map(|g| g.1).filter(|g| g.passed(was, eye));
        if let Some((place, mut b)) = passed.and_then(|g| beyond.take().map(|b| (g, b))) {
            let to = b.r.site.from.unwrap(); eye = place.across(&to, eye); yaw += to.yaw - place.yaw;
            std::mem::swap(&mut r, &mut b.r); std::mem::swap(&mut sources, &mut b.sources); std::mem::swap(&mut at_world, &mut b.world); r.hand_things(&mut b.r);
            footing.at(eye); lit = 0; sought = 0.0; news = (format!("{} LANTERNS ARE DARK HERE    GO TO THE BELL AND LIGHT THEM", sources.site.light_count), 6.0);
            println!("{:.1} s: through the gate into {}", (i - before) as f32 * DT, WORLDS[at_world].0);
        }
        if i % 60 == 0 { println!("{:.0} s: at {eye:.1?} yaw {yaw:.2}", (i as f32 - before as f32) * DT); }
        // The lanterns.
        let lights = r.lights(); let count = lights.len(); let far = |p: &V3| (p[0] - eye[0]).hypot(p[2] - eye[2]);
        if r.lit != lit { r.light(lit); }
        if let Some(n) = (0..count).find(|n| filmed && lit >> n & 1 == 0 && far(&lights[*n]) < if sources.site.dawn.is_some() { 6.0 } else { 2.6 }) {
            lit |= 1 << n; r.light(lit); sought = 0.0; let burn = lit.count_ones() as usize; sound.chime(burn - 1, burn == count);
            println!("{:.1} s: lantern {burn} of {count}", (i - before) as f32 * DT);
            news = if burn < count { (format!("{burn} OF {count} LANTERNS BURN{}", if sources.site.dawn.is_none() { "" } else { match count - burn { 3 => "    THE SKY TURNS BLUE", 2 => "    THE RAIN LETS UP", _ => "    STARS COME OUT    ONE MORE AND IT IS MORNING" } }), 7.0) }
                else { ("ALL LANTERNS BURN    LOOK BACK  THE SUN RISES".into(), 9.0) };
            if burn == count { gazes = 10.0; r.rising = Some((40, eye, time)); }
        }
        sound.call = (0..count).filter(|n| lit >> n & 1 == 0).map(|n| lights[n]).min_by(|a, b| far(a).total_cmp(&far(b)));
        let camera = Camera::standing(eye, yaw, pitch, 1.35, shown, sources.site.sunward(), time);
        // The words, and the sign over what is next.
        sought += dt; let telling = news.1 > 0.0; news.1 -= dt;
        let small = format!("{} OF {count} LANTERNS", lit.count_ones()); let line: &str = if telling { &news.0 } else { &small };
        let mark = sound.call.or(sources.site.gate.map(|(_, g)| g.at)).filter(|_| sought > 1.5).map(|p| {
            let v: V3 = [p[0] - eye[0], p[1] + 0.75 - eye[1], p[2] - eye[2]]; let [x, y, z] = [0, 1, 2].map(|a| (0..3).map(|i| v[i] * camera.axes[a][i]).sum::<f32>());
            let (s, much) = ((shown[1] as f32 / 600.0).max(1.0), (sought - 1.5).min(1.0) * (0.85 + 0.15 * (sought * 3.0).sin())); let far = v[0].hypot(v[2]) as u32; let [w, h] = shown.map(|s| s as f32); let at = [x / z / camera.half[0], y / z / camera.half[1]];
            if z > 0.1 && at[0].abs() < 0.92 && at[1].abs() < 0.8 { crate::words::Mark { at: [(at[0] * 0.5 + 0.5) * w, (0.5 - at[1] * 0.5) * h - 8.0 * s], to: [0.0, 1.0], size: 10.0 * s, much, far } }
            else { let side = x.signum(); crate::words::Mark { at: [w * 0.5 + side * (w * 0.5 - 40.0 * s), h * 0.45], to: [side, 0.0], size: 15.0 * s, much, far } }
        });
        words.say(queue, shown, &[line], 1.0, if telling { 1.6 } else { 1.24 }, None, None, mark);
        gate.draw(device, queue, &mut r, beyond.as_mut(), &camera, &view, Some(&words), shown, shown);
        // What is heard, for just this picture's time.
        let mut much = [0.0; 6]; let through = beyond.as_ref().and(sources.site.gate).map(|(next, place)| (next, 0.6 * (1.0 - place.before(eye) / 24.0).clamp(0.0, 1.0).powi(2)));
        much[at_world] = 1.0 - through.map_or(0.0, |t| t.1); if let Some((next, k)) = through { much[next] += k; }
        sound.dry = if sources.site.dawn.is_some() { ((r.morning - 0.35) / 0.45).clamp(0.0, 1.0) } else { 0.0 };
        if let Some(there) = r.pigeons.startled.take() { sound.clap(there, eye, yaw); }
        sound.roof = { let over = (1..9).map(|k| r.world.away([eye[0], eye[1] + 0.25 * k as f32, eye[2]])).fold(9.0, f32::min); ((0.35 - over) / 0.3).clamp(0.0, 1.0) };
        sound.train = r.trains.iter().map(|t| (t.place(), t.speed)).min_by(|a, b| (a.0[2] - eye[2]).abs().total_cmp(&(b.0[2] - eye[2]).abs()));
        sound.motor = { let far = |t: &crate::taxi::Taxi| (t.at[0] - eye[0]).hypot(t.at[2] - eye[2]); r.taxi.iter().chain(&r.other).min_by(|a, b| far(a).total_cmp(&far(b))).map(|t| (t.at, t.speed)) };
        let mut stretch = [0f32; 1600]; sound.fill(&mut stretch, eye, yaw, much);
        if !filmed { device.poll(PollType::wait_indefinitely()).unwrap(); continue; }
        samples.write_all(bytemuck::cast_slice(&stretch)).unwrap();
        let mut e = device.create_command_encoder(&Default::default());
        e.copy_texture_to_buffer(out.as_image_copy(), TexelCopyBufferInfo { buffer: &read, layout: TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } }, out.size());
        queue.submit([e.finish()]);
        read.slice(..).map_async(MapMode::Read, |r| r.unwrap()); device.poll(PollType::wait_indefinitely()).unwrap();
        { let data = read.slice(..).get_mapped_range().unwrap(); for line in data.chunks(row as usize) { film.write_all(&line[..shown[0] as usize * 4]).unwrap(); } }
        read.unmap();
    }
}

/// What one sees who stands at EYE before this world's gate, the next world behind it.
fn gate(r: &mut Renderer, device: &Device, queue: &Queue, name: &str, shown: [u32; 2], scale: f32, sources: &Sources, eye: V3, [yaw, pitch]: [f32; 2], film: Option<&str>) {
    let (next, place) = sources.site.gate.expect("a gate");
    let other = Sources::read("", WORLDS[next].0);
    let limits = device.limits();
    let there = Renderer::new(device.clone(), queue.clone(), TextureFormat::Rgba8Unorm, Settings::of(&limits, false), &other, false);
    let mut there = crate::gate::Beyond { world: next, r: there, sources: other };
    while !there.r.world.ready() { there.r.world.grow(device, queue, true); }
    let to = there.sources.site.from.expect("a way in");
    println!("floors: {} at the gate, {} where it leads; the way there {:?}", r.world.floor([place.at[0], place.at[1], place.at[2]]), there.r.world.floor(to.at), there.r.world.way(1.65, to.at[2]));
    r.hand_over(shown); there.r.hand_over(shown);
    let both = crate::gate::Gate::new(device, TextureFormat::Rgba8Unorm);
    let out = device.create_texture(&TextureDescriptor { label: None, size: Extent3d { width: shown[0], height: shown[1], depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1, dimension: TextureDimension::D2, format: TextureFormat::Rgba8Unorm, usage: TextureUsages::RENDER_ATTACHMENT | TextureUsages::COPY_SRC, view_formats: &[] });
    let view = out.create_view(&Default::default());
    let drawn = shown.map(|s| (s as f32 * scale) as u32);
    // film=FOLDER: the walk from EYE through the gate and on, thirty pictures a second.
    if let Some(folder) = film {
        let speed = 1.9 / 30.0; let mut at = eye; let mut gone = false; let mut n = 0;
        for i in 0..900 {
            let was = at; at[2] += speed * (i as f32 / 40.0).min(1.0);
            let time = i as f32 / 30.0; let bob = 0.018 * (time * 11.0).sin();
            if !gone {
                let f = ((at[2] - eye[2]) / (place.at[2] - 3.0 - eye[2])).clamp(0.0, 1.0); let f = f * f * (3.0 - 2.0 * f); at[0] = eye[0] + (place.at[0] + 1.1 * (1.0 - (2.0 * f - 1.0).powi(2)) - eye[0]) * f.max(0.001);
                at[1] = r.world.floor([at[0], 2.4, at[2]]) + 1.65;
                if place.passed(was, at) { at = place.across(&to, at); gone = true; println!("through at {n}"); }
            } else { let w = there.r.world.way(1.65, at[2]); at[0] += (w[0] - at[0]) * 0.012; at[1] += (there.r.world.floor([at[0], at[1] - 0.4, at[2]]) + 1.65 - at[1]) * 0.15; }
            let look = [at[0], at[1] + bob, at[2]];
            // Two draws a picture: what gathers over frames does so as at sixty.
            for half in 0..2 {
                let t = time + half as f32 / 60.0;
                if gone { let c = Camera::standing(look, yaw, pitch, 1.35, shown, there.sources.site.sunward(), t); there.r.draw(&c, Some((&view, None)), drawn, shown); }
                else { let c = Camera::standing(look, yaw, pitch, 1.35, shown, sources.site.sunward(), t); both.draw(device, queue, r, Some(&mut there), &c, &view, None, drawn, shown); }
                device.poll(PollType::wait_indefinitely()).unwrap();
            }
            save(device, queue, &out, &format!("{folder}/{n:04}.png")); n += 1;
            if gone && at[2] > to.at[2] + 14.0 { break; }
        }
        return;
    }
    for i in 0..150 {
        let c = Camera::standing(eye, yaw, pitch, 1.35, shown, sources.site.sunward(), i as f32 / 60.0);
        both.draw(device, queue, r, Some(&mut there), &c, &view, None, drawn, shown);
        device.poll(PollType::wait_indefinitely()).unwrap();
    }
    save(device, queue, &out, name);
}

/// A stand-in for shakira's room: the door hung in the dark, seen from before it, from beside it and from inside, and a window on the rock.
fn door(r: &mut Renderer, device: &Device, queue: &Queue, name: &str, shown: [u32; 2], sun: V3, scale: f32) {
    let (w, h) = (shown[0] as f32, shown[1] as f32);
    let floor = -h * 0.95; let metre = h / 1.7;
    let mut pixels = vec![];
    r.hand_over(shown);
    for (n, (eye, look, inside)) in [([0.0, 0.0, w * 0.95], 0.0f32, false), ([-w * 0.62, 0.0, w * 0.75], 0.62, false), ([w * 0.15, 0.0, -w * 0.9], 0.85, true)].into_iter().enumerate() {
        let (sin, cos) = look.sin_cos();
        let mut told = [0f32; 32];
        told[0..3].copy_from_slice(&eye); told[3] = w; told[7] = h; told[12] = floor; told[14] = metre;
        told[16..19].copy_from_slice(&[cos, 0.0, sin]); told[19] = w; told[20..23].copy_from_slice(&[0.0, 1.0, 0.0]); told[23] = h;
        told[24..27].copy_from_slice(&[-sin, 0.0, cos]); told[27] = w * 0.8;
        let door = crate::door::Door::stand(&r.world, &told);
        let walls = door.walls(&r.world);
        for i in 0..200 { crate::door::draw(r, Some(&door), &told, scale, sun, (n * 200 + i) as f32 / 60.0); }
        let buffer = r.handed().unwrap();
        let read = device.create_buffer(&BufferDescriptor { label: None, size: buffer.size(), usage: BufferUsages::MAP_READ | BufferUsages::COPY_DST, mapped_at_creation: false });
        let mut e = device.create_command_encoder(&Default::default());
        e.copy_buffer_to_buffer(buffer, 0, &read, 0, buffer.size());
        queue.submit([e.finish()]);
        read.slice(..).map_async(MapMode::Read, |r| r.unwrap());
        device.poll(PollType::wait_indefinitely()).unwrap();
        let words: Vec<u32> = bytemuck::cast_slice(&read.slice(..).get_mapped_range().unwrap()).to_vec();
        for y in 0..shown[1] { for x in 0..shown[0] {
            let at = (y * shown[0] + x) as usize;
            let v = [(x as f32 + 0.5 - w * 0.5) / told[27], (h * 0.5 - y as f32 - 0.5) / told[27]];
            let ray: V3 = std::array::from_fn(|i| told[16 + i] * v[0] + told[20 + i] * v[1] - told[24 + i]);
            let long = (ray[0] * ray[0] + ray[1] * ray[1] + ray[2] * ray[2]).sqrt();
            let far = -eye[2] / ray[2]; let on = [eye[0] + ray[0] * far, eye[1] + ray[1] * far];
            let edge = (w * 0.5 - on[0].abs()).min(h * 0.5 - on[1].abs());
            let through = inside || (far > 0.0 && edge > 0.0);
            let mut colour = [9u8, 9, 11, 255];
            if through { colour = words[at].to_le_bytes(); }
            if !inside && far > 0.0 && edge.abs() < 3.0 { colour = [242, 212, 92, 255]; }
            let depth = f32::from_bits(words[at + (shown[0] * shown[1]) as usize]) * metre / long;
            for wall in &walls {
                let (c, right) = (&wall[0..3], &wall[3..6]);
                let face = [-right[2], 0.0, right[0]];
                let k = ((c[0] - eye[0]) * face[0] + (c[2] - eye[2]) * face[2]) / (ray[0] * face[0] + ray[2] * face[2]);
                if k <= 0.0 || k > depth || !through || (!inside && k < far) { continue; }
                let p: V3 = std::array::from_fn(|i| eye[i] + ray[i] * k - c[i]);
                let (a, b) = (p[0] * right[0] + p[2] * right[2], p[1]);
                if a.abs() > wall[9] || b.abs() > wall[10] { continue; }
                let edge = (wall[9] - a.abs()).min(wall[10] - b.abs());
                let letters = b % 40.0 > 14.0 && a % 22.0 > 6.0 && b.abs() < wall[10] - 60.0 && a + wall[9] > 40.0 && a < wall[9] * (0.2 + 0.7 * ((b / 40.0).floor() * 1.7).sin().abs());
                colour = if edge < 6.0 { [242, 212, 92, 255] } else if letters { [222, 200, 130, 255] } else { [14, 13, 12, 255] };
            }
            pixels.extend(colour);
        } }
    }
    let mut encoder = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(name).unwrap()), shown[0], shown[1] * 3);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    encoder.write_header().unwrap().write_image_data(&pixels).unwrap();
}

/// Forty seconds of the walk from the passage to the water, as 32-bit samples.
fn sound(name: &str) {
    let mut sound = crate::sound::Sound::default();
    let mut all: Vec<f32> = vec![];
    let start = std::time::Instant::now();
    for n in 0..3750 { sound.call = Some([3.0, 1.4, 110.0]);
        let mut stretch = [0f32; 2048];
        sound.fill(&mut stretch, [0.0, 1.6, 84.0 + n as f32 * 1024.0 / 48000.0 * 0.8], 0.0, std::array::from_fn(|w| (w == n / 625) as u32 as f32));
        all.extend(stretch);
    }
    println!("{:.1} ms of the processor a second of sound", start.elapsed().as_secs_f32() * 1000.0 / 40.0);
    std::fs::write(name, bytemuck::cast_slice(&all)).unwrap();
}

/// What one hears on the film's walk of COUNT pictures from Z through the street's gate, which is THROUGH pictures in.
fn walk_sound(name: &str, z: f32, through: u32, count: u32) {
    let mut sound = crate::sound::Sound::default();
    let (mut all, mut at): (Vec<f32>, f32) = (vec![], z); let gate = 157.6;
    let mut i = 0.0f32; // the picture this stretch belongs to
    while (i as u32) < count {
        let step = 1024.0 / 48000.0 * 30.0; at += 1.9 / 30.0 * (i / 40.0).min(1.0) * step; i += step;
        let near = 0.6 * (1.0 - (gate - at) / 24.0).clamp(0.0, 1.0).powi(2);
        let mut stretch = [0f32; 2048];
        sound.fill(&mut stretch, [0.0, 1.65, at], 0.0, if (i as u32) < through { [0.0, 1.0 - near, near, 0.0, 0.0, 0.0] } else { [0.0, 0.0, 1.0, 0.0, 0.0, 0.0] });
        all.extend(stretch);
    }
    std::fs::write(name, bytemuck::cast_slice(&all)).unwrap();
}
