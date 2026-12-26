//! Dolly's page: its canvas, keys, mouse and fingers, and a walk through the worlds.
use crate::gate::{Beyond, Gate, Place};
use crate::guide::{Did, Guide};
use crate::render::{Camera, Opening, Renderer, Settings, Sources, WORLDS};
use crate::walk::{Body, Bounds, Even, PACE, RUN};
use crate::words::{Words, STRIDE};
use crate::world::V3;
use std::time::Instant;
use wgpu::*;

#[repr(C)]
#[derive(Default)]
struct Surface { generation: u64, width: u32, height: u32, stride: u32, format: u32 }
#[repr(C)]
#[derive(Clone, Copy)]
struct Event { kind: u32, action: u32, modifiers: u32, flags: u32, x: i32, y: i32, reserved: [u32; 2], key: u16, code: u16, text: u16, none: u16, data: [u8; 88] }
#[repr(C)]
#[derive(Clone, Copy, Default)]
struct Finger { id: u32, phase: u32, x: i32, y: i32, pressure: u32, dropped: u32, time: u32, lease: u32 }
extern "C" {
    fn dolly_display_acquire(surface: *mut Surface) -> i32;
    fn dolly_display_wait_frame(generation: u64, sequence: *mut u32, milliseconds: f64) -> i32;
    fn dolly_display_set_cursor(generation: u64, cursor: u32) -> i32;
    fn dolly_input_acquire(generation: *mut u64) -> i32;
    fn dolly_input_next_event(generation: u64, event: *mut Event, milliseconds: f64) -> i32;
    fn dolly_input_set_pointer_relative(generation: u64, relative: i32) -> i32;
    fn dolly_touch_acquire(generation: *mut u64) -> i32;
    fn dolly_touch_read(generation: u64, records: *mut Finger, capacity: usize, milliseconds: f64) -> i32;
}
const KEY: u32 = 1;
const FOCUS: u32 = 4;
const MOTION: u32 = 8;
const CAPTURE: u32 = 9;
const DROPPED: u32 = 11;
const SURFACE: u32 = 12;

/// The wgpu platform's X11 half, which nothing here calls.
#[no_mangle]
extern "C" fn x11_window_present(_: *mut core::ffi::c_void, _: *const u8, _: u32, _: u32, _: usize, _: i32) -> i32 { -1 }

/// A finger that is down: where it is and where it came down; the left one walks.
struct Touch { id: u32, now: [f32; 2], from: [f32; 2], walks: bool }

#[derive(Default)]
struct Hands {
    keys: Vec<String>, /** Keys that have just gone down. */ pressed: Vec<String>,
    /** How far one has turned, right and up, since this was last asked. */ turn: [f32; 2], /** The mouse has just been taken: its first movement is no movement. */ taken: bool,
    touches: Vec<Touch>, /** Whether one walks by fingers. */ fingers: bool, touched: bool, /** Has looked round, by the mouse or a finger. */ looked: bool,
    /** What the walk that goes by itself has to know. */ did: Did,
    /** The screen's points to one of the page's; the picture's to one of the window's. */ dense: f32, part: f32, size: Option<[u32; 2]>,
}
impl Hands {
    /// The picture's points to one of the page's.
    fn scale(&self) -> f32 { (self.dense * self.part).max(0.5) }
    fn thumbs(&self) -> Option<f32> { self.fingers.then_some(self.scale()) }
    fn held(&self, names: &[&str]) -> f32 { self.keys.iter().any(|k| names.contains(&k.as_str())) as u8 as f32 }
    fn read(&mut self, input: u64, touch: u64, shown: [u32; 2]) {
        const TURN: f32 = 0.0022;
        let mut e: Event = unsafe { std::mem::zeroed() };
        while unsafe { dolly_input_next_event(input, &mut e, 0.0) } == 1 {
            match e.kind {
                KEY => {
                    let start = e.key as usize;
                    let code = std::str::from_utf8(e.data.get(start..start + e.code as usize).unwrap_or(&[])).unwrap_or("").to_string();
                    self.keys.retain(|k| *k != code);
                    if e.action == 0 { continue; }
                    if e.action == 1 { self.pressed.push(code.clone()); }
                    self.keys.push(code); self.fingers = self.touched; // whoever has keys and hasn't touched the screen has a small window, no phone
                }
                FOCUS if e.action == 0 => self.keys.clear(),
                DROPPED => { self.keys.clear(); self.touches.clear(); }
                MOTION if std::mem::take(&mut self.taken) => (),
                MOTION => { self.turn[0] += e.x as f32 / 1000.0 * TURN; self.turn[1] -= e.y as f32 / 1000.0 * TURN; (self.looked, self.did.looked) = (true, true); }
                CAPTURE => { self.taken = e.action == 1; if self.taken { self.did.took = true; } else { self.did.let_go = true; } }
                SURFACE => {
                    let first = self.dense == 0.0; self.size = Some([e.x.max(16) as u32, e.y.max(16) as u32]); self.dense = (e.reserved[0] as f32 / 1000.0).clamp(0.5, 4.0);
                    if first { self.fingers = (e.x.min(e.y) as f32) < 500.0 * self.dense; } // as small as a phone's; a window made small later is a PC's still
                }
                _ => (),
            }
        }
        if touch == 0 { return; }
        let scale = self.scale();
        let mut records = [Finger::default(); 64];
        let count = unsafe { dolly_touch_read(touch, records.as_mut_ptr(), 64, 0.0) }.max(0) as usize;
        for f in &records[..count] {
            let at = [f.x, f.y].map(|v| v as f32 * self.part);
            match f.phase {
                1 => {
                    (self.fingers, self.touched) = (true, true);
                    let [l, t, r, b] = crate::words::button(shown, scale);
                    if at[0] >= l && at[0] <= r && at[1] >= t && at[1] <= b { self.pressed.push("KeyN".into()); continue; }
                    self.touches.push(Touch { id: f.id, now: at, from: at, walks: at[0] < shown[0] as f32 * 0.45 });
                }
                2 => if let Some(t) = self.touches.iter_mut().find(|t| t.id == f.id) {
                    if !t.walks { self.turn[0] -= (at[0] - t.now[0]) / scale * 0.0062; self.turn[1] += (at[1] - t.now[1]) / scale * 0.0062; self.looked = true; }
                    t.now = at;
                },
                _ => self.touches.retain(|t| t.id != f.id),
            }
        }
    }
    fn thumb(&self) -> Option<[[f32; 2]; 2]> { self.touches.iter().find(|t| t.walks).map(|t| [t.from, t.now]) }
    /// Forward and to the right, 1 a walk and RUN a run: keys, or how far the left thumb is from where it came down.
    fn walk(&self) -> [f32; 2] {
        if let Some([from, now]) = self.thumb() {
            let (x, y) = (now[0] - from[0], from[1] - now[1]); let far = x.hypot(y); let much = (far / self.scale() - 6.0).max(0.0) / STRIDE; // a thumb that rests is never quite still
            let much = if much < 1.0 { much } else { (1.0 + (much - 1.0) * 2.0).min(RUN) }; return [y, x].map(|v| v / far.max(1.0) * much);
        }
        let (f, s) = (self.held(&["KeyW", "ArrowUp"]) - self.held(&["KeyS", "ArrowDown"]), self.held(&["KeyD"]) - self.held(&["KeyA"]));
        let much = if self.held(&["ShiftLeft", "ShiftRight"]) > 0.0 { RUN } else { 1.0 } / f.hypot(s).max(1.0); [f * much, s * much]
    }
}

/// Who walks: his body, and which way he looks.
#[derive(Clone, Copy, Default)]
struct Walker { body: Body, yaw: f32, pitch: f32 }
impl Walker {
    /// Where the world's opening picture was taken: on its way at FROM, with the look on what there is to see.
    fn begins(r: &Renderer, from: f32) -> Walker {
        let path = crate::gate::path(&r.world, &r.site); let along = |z: f32| path[(z.max(0.0) as usize).min(path.len() - 1)];
        let eye = along(from); let to = if from > r.site.gaze_from { r.site.gaze } else { let a = along(from + 7.0); [a[0], a[1] + 1.0, a[2]] };
        let [x, y, z] = std::array::from_fn(|i| to[i] - eye[i]);
        Walker { body: Body::standing(&r.world, eye[0], eye[1], eye[2]), yaw: x.atan2(z), pitch: y.atan2(x.hypot(z)) }
    }
    /// In the gate TO, on its way out of it.
    fn enters(r: &Renderer, to: &Place) -> Walker { Walker { body: Body::standing(&r.world, to.at[0], to.at[1], to.at[2]), yaw: to.yaw, pitch: 0.0 } }
    /// From before the gate PLACE to before the gate TO of the other world.
    fn through(&mut self, place: &Place, to: &Place) { let turned = to.yaw - place.yaw; self.body = self.body.moved(|p| place.across(to, p), turned); self.yaw += turned; }
}
/// An upright picture looks seven degrees higher: its lower half would be all road.
fn raised(shown: [u32; 2]) -> f32 { if shown[1] > shown[0] { 0.12 } else { 0.0 } }
fn help(fingers: bool) -> &'static str { if fingers { "LEFT THUMB  WALK    RIGHT THUMB  LOOK" } else { "CLICK  LOOK ROUND    W A S D  WALK    SPACE  STAND OR GO    N  NEXT WORLD" } }

/// For a test, in the folder GORGE_SAYS: where one is in every picture (track), and once a second how fast it goes (numbers).
struct Says { folder: String, track: String, /** When it was last written. */ told: f32 }
impl Says {
    fn at(&mut self, time: f32, world: &str, me: &Walker, lapse: f32, near: f32, wants: f32) {
        let [x, y, z] = me.body.eye(); self.track += &format!("{time:.4} {world} {x:.4} {y:.4} {z:.4} {:.4} {:.4} {lapse:.4} {near:.3} {wants:.2}\n", me.yaw, me.pitch);
        if time - self.told < 0.5 { return; }
        self.told = time; // by time: by length the slow pictures' last two seconds were lost
        use std::io::Write; let _ = std::fs::OpenOptions::new().create(true).append(true).open(format!("{}/track", self.folder)).and_then(|mut f| f.write_all(self.track.as_bytes())); self.track.clear();
    }
    fn numbers(&self, text: String) { let _ = std::fs::write(format!("{}/numbers", self.folder), text); }
}


/// How sharp a picture is drawn: as many points as the card has time for.
struct Quality {
    scale: f32, fixed: bool, slow: f32, clock: bool, /** Half of what is shown, at least, on a card that is no phone's and not slow. */ large: bool,
    frames: u32, since: Instant, taken: Vec<f32>, busy: f32,
    costs: Vec<[f32; 2]>, // the time of the card for a whole picture's points, and for the rest
    pause: f32, asked: Instant, // seconds between two pictures that are waited for, where the card has no clock
}
impl Quality {
    fn drawn(&self, shown: [u32; 2]) -> [u32; 2] { shown.map(|s| ((s as f32 * self.scale) as u32).max(16)) }
    fn drew(&mut self, lapse: f32, busy: f32) { self.frames += 1; self.taken.push(lapse); if self.taken.len() > 1200 { self.taken.drain(..600); } self.busy += busy; }
    fn anew(&mut self) { (self.frames, self.busy, self.since) = (0, 0.0, Instant::now()); }
    /// TIMES are what each stage took of the card, or ALONE is how long one picture took from asking to done, where it has no clock; both in milliseconds.
    fn judge(&mut self, r: &mut Renderer, times: &[(&'static str, f32)], alone: f32) {
        const STEPS: [f32; 8] = [0.33, 0.4, 0.5, 0.58, 0.67, 0.75, 0.85, 1.0];
        if self.fixed { return; }
        let before = (self.scale, r.less); let rate = self.frames as f32 / self.since.elapsed().as_secs_f32();
        let least = if self.large && r.less < 3 { 2 } else { 0 }; let at = STEPS.iter().position(|s| *s >= self.scale - 0.01).unwrap_or(4);
        let cost: f32 = times.iter().map(|t| t.1 * self.slow).sum(); let alone = alone * self.slow;
        if cost > 0.0 {
            // What a point costs, and what has to be paid whatever the size: as many points as are drawn in what is left of 13 ms.
            let points: f32 = times.iter().filter(|(n, _)| matches!(*n, "shade" | "again")).map(|t| t.1 * self.slow).sum();
            self.costs.push([points / (self.scale * self.scale), cost - points]); if self.costs.len() > 3 { self.costs.remove(0); }
            let eased = [0, 1].map(|k| self.costs.iter().map(|c| c[k]).fold(f32::MAX, f32::min)); // the least of three: another program between two stamps is no cost of ours
            let best = ((13.0 - eased[1]).max(4.0) / eased[0].max(0.05)).sqrt();
            if best < self.scale * 0.94 && at > least { self.scale = STEPS[at - 1]; } else if at < 7 && best > STEPS[at + 1] * 1.08 { self.scale = STEPS[at + 1]; }
            // What costs the same at every size is brought down first: fewer rays for the light, coarser triangles, shadows by turns. Up again only where there is much room, or it would go to and fro.
            if self.costs.len() == 3 { let to = if eased[1] > 7.0 { (r.less + 1).min(4) } else if eased[1] < 2.6 { r.less.saturating_sub(1) } else { r.less }; if to != r.less { r.less = to; self.costs.clear(); } }
        } else if alone > 15.0 { if at > least { self.scale = STEPS[at - 1]; } else { r.less = (r.less + 1).min(4); } }
        else if alone < 7.0 && rate > 45.0 { if r.less > 0 { r.less -= 1; } else if at < 7 { self.scale = STEPS[at + 1]; } }
        r.lod_pixels = (1.3 * 0.67 / self.scale).max(1.0);
        if before != (self.scale, r.less) { self.pause = 1.0; }
    }
}

pub fn run() {
    let called = Instant::now();
    let setting = |name: &str| std::env::var(name).ok(); let number = |name: &str| setting(name).and_then(|v| v.parse::<f32>().ok());
    let mut info = Surface::default();
    let (mut input, mut touch) = (0u64, 0u64);
    unsafe {
        let error = dolly_display_acquire(&mut info);
        if error != 0 { eprintln!("gorge: the page's canvas is not free ({error})"); std::process::exit(1); }
        dolly_input_acquire(&mut input);
        if dolly_touch_acquire(&mut touch) != 0 { touch = 0; }
        dolly_display_set_cursor(info.generation, 1);
        dolly_input_set_pointer_relative(input, 1); // from now on every click gives it the mouse, until Escape
    }
    let instance = Instance::new(InstanceDescriptor { backends: Backends::BROWSER_WEBGPU, ..InstanceDescriptor::new_without_display_handle() });
    let handle = raw_window_handle::DollyWindowHandle::new(info.generation);
    let target = SurfaceTargetUnsafe::RawHandle { raw_display_handle: Some(raw_window_handle::DollyDisplayHandle::new().into()), raw_window_handle: handle.into() };
    let surface = unsafe { instance.create_surface_unsafe(target) }.expect("a surface");
    let Ok(adapter) = pollster::block_on(instance.request_adapter(&RequestAdapterOptions { compatible_surface: Some(&surface), ..Default::default() })) else {
        eprintln!("gorge: this browser gives no WebGPU"); std::process::exit(1);
    };
    let (device, queue, limits) = crate::ahead::card(&adapter); let clock = device.features().contains(Features::TIMESTAMP_QUERY);
    let format = if surface.get_capabilities(&adapter).formats.contains(&TextureFormat::Bgra8Unorm) { TextureFormat::Bgra8Unorm } else { TextureFormat::Rgba8Unorm };
    let mut at_world = WORLDS.iter().position(|w| std::env::args().nth(1).is_some_and(|a| a == w.0)).unwrap_or(1); // the street
    let mut sources = Sources::of(at_world); let from = number("GORGE_FROM").unwrap_or(sources.site.walk[0]);
    let mut window = [info.width.max(16), info.height.max(16)];
    let fit = |s: [u32; 2], part: u32| { let k = (4096.0 / s[0] as f32).min(2304.0 / s[1] as f32).min(1.0) / part as f32; s.map(|n| ((n as f32 * k) as u32).max(16)) };
    // The page says its size once one listens. Where fingers are, it takes its own keys away then, and what is shown grows: the first picture has that size already.
    let mut hands = Hands { part: 1.0, ..Default::default() }; let said = window;
    for _ in 0..20 { hands.read(input, touch, said); if let Some(size) = hands.size.take() { window = size; } if hands.dense > 0.0 && (!hands.fingers || window != said) { break; } std::thread::sleep(std::time::Duration::from_millis(10)); }
    let mut shown = fit(window, 1); hands.part = shown[0] as f32 / window[0] as f32;
    crate::render::heeds_room(&device);
    let configure = |s: [u32; 2]| surface.configure(&device, &SurfaceConfiguration { usage: TextureUsages::RENDER_ATTACHMENT, format, width: s[0], height: s[1], present_mode: PresentMode::Fifo, desired_maximum_frame_latency: 2, alpha_mode: CompositeAlphaMode::Auto, view_formats: vec![], color_space: Default::default() });
    configure(shown);
    let started = Instant::now();
    let mut words = Words::new(&device, &queue, format);
    // The picture that opens a world, seen until all of it stands, however coarse. How one walks is read meanwhile.
    let opens = |words: &mut Words, still: &Opening, shown: [u32; 2], hands: &Hands| if let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() {
        words.say(&queue, shown, help(hands.fingers), 1.0, hands.thumbs(), None);
        still.draw(&device, &queue, &texture.texture.create_view(&Default::default()), 1.0, Some(words)); queue.present(texture);
    };
    let opening = |sources: &Sources, shown: [u32; 2]| Opening::new(&device, &queue, format, sources, shown);
    const VEIL: f32 = 0.6; let mut still = Some(opening(&sources, shown)); let mut veil = VEIL; // for how many seconds more it is seen over the world, fading
    opens(&mut words, still.as_ref().unwrap(), shown, &hands);
    let _ = device.poll(PollType::wait_indefinitely());
    println!("something to look at after {:.2} s, {:.2} from the start", started.elapsed().as_secs_f32(), called.elapsed().as_secs_f32());
    let whole = Settings::of(&limits, hands.fingers); // where there is room for all of it
    // From NEXT on, as much as the card has room for; after the least it is said in the picture's place that there is none, and asked again until another program leaves some.
    let finds_room = |mut next: Option<Settings>, window: &mut [u32; 2], hands: &mut Hands, words: &mut Words| -> (Settings, [u32; 2]) { let (mut shown, mut told) = ([16; 2], false); loop {
        if let Some(settings) = next {
            shown = fit(*window, settings.part); if settings.fits(&device, shown) { configure(shown); hands.part = shown[0] as f32 / window[0] as f32; return (settings, shown); }
            next = settings.smaller(); continue;
        }
        if shown[0] == 16 { shown = fit(*window, 2); }
        configure(shown); if !std::mem::replace(&mut told, true) { eprintln!("gorge: the graphics card has no memory left for it; close another program that uses the card"); }
        for _ in 0..20 {
            if let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() {
                words.say(&queue, shown, "THE GRAPHICS CARD HAS NO MEMORY LEFT FOR THIS    CLOSE ANOTHER PROGRAM    IT GOES ON BY ITSELF", 1.0, None, None);
                words.alone(&device, &queue, &texture.texture.create_view(&Default::default())); queue.present(texture);
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
            hands.read(input, touch, shown); if let Some(size) = hands.size.take() { *window = size; break; }
        }
        crate::render::refused(&device); next = Some(whole);
    } };
    let (mut settings, size) = finds_room(Some(whole), &mut window, &mut hands, &mut words); shown = size;
    let made = |settings: Settings, sources: &Sources| Renderer::new(device.clone(), queue.clone(), format, settings, sources, clock);
    let mut r = made(settings, &sources); if !settings.alone { r.hand_over(shown); } // from the start, or the picture would be made anew on the way to the gate
    let mut q = Quality { scale: number("GORGE_SCALE").unwrap_or(if settings.alone { 0.5 } else { 0.67 }), fixed: setting("GORGE_SCALE").is_some(), slow: number("GORGE_SLOW").unwrap_or(1.0), clock, large: limits.max_storage_buffer_binding_size as u64 >= 1 << 30, frames: 0, since: started, taken: vec![], busy: 0.0, costs: vec![], pause: 1.0, asked: started };
    r.fit(q.drawn(shown), shown);
    let _ = device.poll(PollType::wait_indefinitely());
    println!("the shaders after {:.2} s", started.elapsed().as_secs_f32());
    let dawns = |sources: &Sources, alone: bool| sources.site.gate.filter(|_| alone && !sources.site.traced).map(|(next, _)| Sources::of(next).dawn()); // the light behind a gate where the next world is made only when one goes there
    let mut gate = Gate::new(&device, format); gate.light = dawns(&sources, settings.alone);
    let mut beyond: Option<Beyond> = None; let mut coming: Option<(usize, std::thread::JoinHandle<Beyond>)> = None; // the world behind the gate, and the one a thread still asks the card for
    let (mut most, mut due) = (2048u32, 0.0f32); // blocks of it a picture has time for, and in how many seconds it is to be whole
    let mut top = 65535u32; // blocks of this world a picture has time for: what was too much is remembered
    let mut ahead: Option<crate::ahead::Ahead> = None;
    let mut me: Option<Walker> = None; let mut begins = Some(from); // nowhere until there is ground; then where the first picture was taken
    let mut guide = Guide::new(setting("GORGE_STANDS").is_none()); let (mut stops, mut wants) = (false, 0.0f32); // whether its key was pressed, and how fast one is to go, of a walk
    let mut onward: Option<(usize, Option<Walker>)> = None; let mut leaves = false; // a world to be made in this one's place, and where one is in it if not at its gate; whether its picture is there already
    let mut asked: Option<Instant> = None; // when N was pressed
    let mut says = setting("GORGE_SAYS").map(|folder| Says { folder, track: String::new(), told: 0.0 });
    let mut speaker = crate::sound::Speaker::new();
    let mut even = Even::default(); let (mut sequence, mut last) = (0u32, Instant::now());
    let mut whole_at: Option<f32> = None; let mut stood = 0.0f32; // when this world was whole, and for how long it has been
    let (mut told_for, mut strode, mut helps) = (0.0f32, 0.0f32, 1.0f32); // how long the help was to be seen, how long one has walked, and how strong the help is now
    loop {
        unsafe { dolly_display_wait_frame(info.generation, &mut sequence, 100.0) };
        let lapse = last.elapsed().as_secs_f32(); last = Instant::now(); let dt = even.step(lapse).min(0.25);
        hands.read(input, touch, shown);
        // The card has refused memory: one world at a time from now on, or this one anew with less of everything, and one stands where one stood.
        if crate::render::refusing() {
            let second = coming.take().map(|c| c.1.join()).is_some() | beyond.take().is_some(); let _ = crate::render::refused(&device);
            if second { // it was refused for the second one, or for the picture given to it
                r.keep(); settings.alone = true; gate.light = dawns(&sources, true); println!("the card has no memory for a second world: one at a time from now on");
                if asked.take().is_some() { r.world.pace = 8192; hands.pressed.push("KeyN".into()); }
            } else {
                drop(r); let _ = device.poll(PollType::wait_indefinitely());
                (settings, shown) = finds_room(settings.smaller(), &mut window, &mut hands, &mut words); if !q.fixed { q.scale = 0.5; }
                println!("the card has no memory for this: a world of {} m triangles from now on, in {}", settings.cell, if settings.part > 1 { "half the picture" } else { "the whole picture" });
                still = Some(opening(&sources, shown)); veil = VEIL; opens(&mut words, still.as_ref().unwrap(), shown, &hands);
                r = made(settings, &sources); if !settings.alone { r.hand_over(shown); } whole_at = None; stood = 0.0; q.costs.clear();
            }
            continue;
        }
        if let Some(size) = hands.size.take() { window = size; let s = fit(size, settings.part); if s != shown {
            shown = s; configure(shown); hands.part = shown[0] as f32 / window[0] as f32;
            if let Some(still) = &mut still { *still = opening(&sources, shown); if !r.begun() { opens(&mut words, still, shown, &hands); } }
            if r.handed().is_some() { r.hand_over(shown); }
            if let Some(b) = &mut beyond { r.hand_over(shown); b.r.hand_over(shown); }
        } }
        // Where there is room for one world only: the other's opening picture, until it is made in this one's place.
        if let Some((next, there)) = onward.take() {
            let new = Sources::of(next); if !std::mem::replace(&mut leaves, true) { still = Some(opening(&new, shown)); veil = VEIL; opens(&mut words, still.as_ref().unwrap(), shown, &hands); }
            if ahead.as_ref().is_some_and(|a| a.world == next && !a.over()) { onward = Some((next, there)); continue; } // its programs are on their way
            leaves = false;
            r.other(&new); (sources, at_world, me) = (new, next, there); gate.light = dawns(&sources, settings.alone); whole_at = None; stood = 0.0; q.costs.clear();
        }
        let next = sources.site.gate.map(|g| g.0); let place = sources.site.gate.map(|g| g.1);
        let open = settings.alone || beyond.as_ref().is_some_and(|b| b.r.world.ready() && Some(b.world) == next);
        for key in hands.pressed.drain(..) { match key.as_str() { "KeyN" => { asked.get_or_insert(Instant::now()); } "Space" => stops = true, "Escape" => hands.did.let_go = true, _ => () } }
        if let (Some(since), Some(next)) = (asked, next) {
            if settings.alone { onward = Some((next, None)); asked = None; println!("on into {}", WORLDS[next].0); continue; }
            if open && beyond.is_some() {
                let b = beyond.as_mut().unwrap(); std::mem::swap(&mut r, &mut b.r); std::mem::swap(&mut sources, &mut b.sources); std::mem::swap(&mut at_world, &mut b.world);
                me = sources.site.from.map(|to| Walker::enters(&r, &to)); asked = None; stood = 0.0;
                println!("on into {}, {:.1} s after N", WORLDS[at_world].0, since.elapsed().as_secs_f32()); continue;
            }
        }
        // One walks.
        // What piled up while a picture took long, or a mouse that leaps as it is taken, doesn't throw the look round.
        let turn = std::mem::take(&mut hands.turn).map(|t| t.clamp(-0.3, 0.3));
        if r.world.standing() {
            let mut did = std::mem::take(&mut hands.did); did.took |= hands.walk() != [0.0; 2] || !hands.touches.is_empty(); did.looked |= hands.held(&["ArrowLeft", "ArrowRight"]) > 0.0; did.key = std::mem::take(&mut stops);
            guide.heeds(did, dt);
            let me = me.get_or_insert_with(|| { println!("the ground after {:.2} s", started.elapsed().as_secs_f32()); match sources.site.from { Some(to) if begins.is_none() => Walker::enters(&r, &to), _ => Walker::begins(&r, begins.take().unwrap_or(sources.site.walk[0])) } });
            me.yaw += turn[0] + (hands.held(&["ArrowRight"]) - hands.held(&["ArrowLeft"])) * dt * 1.8; me.pitch = (me.pitch + turn[1]).clamp(-1.5, 1.5);
            let [f, s] = hands.walk(); let (sin, cos) = me.yaw.sin_cos(); if [f, s] != [0.0; 2] { strode += dt; }
            let bounds = Bounds { side: (sources.site.aside as f32 * 0.1).min(26.0), ends: [sources.site.walk[0] - 4.0, place.map_or(sources.site.walk[1], |g| g.at[2] + 0.5)], shut: place.as_ref().filter(|_| !open), dives: sources.site.shoal.is_some() };
            let was = me.body.eye();
            let want = if guide.goes() {
                let till = place.as_ref().filter(|_| !open).map(|g| g.before(was)); let bars = |p: V3| r.taxi.iter().chain(&r.other).any(|car| car.keeps_out(p) != p);
                let (want, turns) = guide.leads(at_world, &r.world, &sources.site, &me.body, [me.yaw, me.pitch], till, bars, dt); me.yaw += turns[0]; me.pitch = (me.pitch + turns[1]).clamp(-1.5, 1.5); want
            } else { [(sin * f + cos * s) * PACE, (cos * f - sin * s) * PACE] };
            wants = want[0].hypot(want[1]) / PACE;
            me.body.go(&r.world, &bounds, want, dt);
            for car in r.taxi.iter().chain(&r.other) { let to = car.keeps_out(me.body.foot); if to != me.body.foot { me.body.foot = to; } }
            // Through the gate: the world behind it is this one now, and the one left makes room for the next.
            if let Some(place) = place.filter(|p| p.passed(was, me.body.eye())) {
                if let Some(to) = beyond.as_ref().filter(|_| open).and_then(|b| b.r.site.from) {
                    let b = beyond.as_mut().unwrap(); me.through(&place, &to); std::mem::swap(&mut r, &mut b.r); std::mem::swap(&mut sources, &mut b.sources); std::mem::swap(&mut at_world, &mut b.world); stood = 0.0;
                    guide.anew(); println!("{:.1} s: through the gate into {}", started.elapsed().as_secs_f32(), WORLDS[at_world].0);
                } else if let Some((next, to)) = next.and_then(|n| Some((n, Sources::of(n).site.from?))) {
                    let mut there = *me; there.through(&place, &to); onward = Some((next, Some(there))); println!("through the gate into {}", WORLDS[next].0); continue;
                }
            }
        }
        // The next world is made for whoever goes toward it, or has looked round this one for a minute: first its programs, by another process, then itself, behind the gate.
        let next = sources.site.gate.map(|g| g.0); let before = match (&me, sources.site.gate) { (Some(me), Some(g)) => g.1.before(me.body.eye()).abs(), _ => 1e3 };
        stood += if whole_at.is_some() { dt } else { 0.0 };
        if let Some(next) = next.filter(|n| whole_at.is_some() && (asked.is_some() || stood > if settings.alone { 60.0 } else { 2.0 } || before < 24.0) && ahead.as_ref().is_none_or(|a| a.over() && a.world != *n)) {
            drop(ahead.take()); ahead = Some(crate::ahead::Ahead::begin(next, settings, format, shown));
        }
        if let Some(next) = next.filter(|n| !settings.alone && r.world.standing() && ahead.as_ref().is_some_and(|a| a.world == *n && a.over())) {
            if coming.is_none() && beyond.as_ref().is_none_or(|b| b.world != next) {
                let (old, new, settings, drawn) = (beyond.take(), Sources::of(next), settings, q.drawn(shown)); let (device, queue) = (device.clone(), queue.clone());
                coming = Some((next, std::thread::spawn(move || {
                    crate::render::spreads(); let start = Instant::now();
                    let mut there = match old { Some(mut b) => { b.r.other(&new); b.r } None => Renderer::new(device, queue, format, settings, &new, clock) };
                    if there.handed().is_none() { there.hand_over(shown); } there.fit(drawn, shown); there.world.pace = 256;
                    println!("{} behind the gate, asked for in {:.2} s", WORLDS[next].0, start.elapsed().as_secs_f32()); Beyond { world: next, r: there, sources: new }
                })));
            }
            if let Some((_, asks)) = coming.take_if(|c| c.1.is_finished()) { let mut b = asks.join().expect("the next world"); if b.r.shown() != shown { b.r.hand_over(shown); } println!("{:.1} s: {} begins", started.elapsed().as_secs_f32(), WORLDS[next].0); beyond = Some(b); (most, due) = (2048, 40.0); }
            // It is made a little in each picture, evenly, so that it is whole a while before whoever walks can be at its gate. Only where that is short does a picture that comes late slow it down.
            // For one who asked it goes as fast as ten pictures a second allow, while this world waits.
            due = (due - dt).min(if wants > 0.1 { before / PACE - 8.0 } else { 40.0 }).max(1.5); let full = beyond.as_ref().is_some_and(|b| b.r.world.pace >= most); most = if lapse < 0.045 { if full { (most + most / 32).min(32768) } else { most } } else { (most * 3 / 4).max(if before < 4.0 { 4096 } else { 2048 }) }; if asked.is_some() { r.world.pace = 0; }
            if let Some(b) = beyond.as_mut().filter(|b| b.world == next && !b.r.world.ready()) {
                if let Some(from) = b.r.site.from { b.r.world.stand = from.at; } if b.r.world.standing() { guide.learns(b.world, &b.r.world, &b.r.site, 4); }
                let pace = b.r.world.pace;
                b.r.world.pace = if asked.is_some() { if lapse < 0.09 { pace * 5 / 4 } else { pace * 3 / 4 }.clamp(32768, 65535) }
                    else { b.r.world.blocks((1.0 - b.r.world.part()).max(0.05) * dt.min(0.034) / due).clamp(256, most) };
                for _ in 0..if asked.is_some() { 2 } else { 1 } { b.r.world.grow(&device, &queue, false); }
                if b.r.world.ready() { println!("{:.1} s: {} stands behind the gate, {before:.0} m ahead", started.elapsed().as_secs_f32(), WORLDS[next].0); }
            }
        }
        if !r.begun() { r.world.stand = me.map_or([0.0, 1.6, from + 10.0], |m| m.body.eye()); r.world.pace = 65535; r.world.grow(&device, &queue, true); (r.world.pace, top) = (4096, 65535); continue; }
        let Some(walker) = &me else { continue }; let (eye, yaw) = (walker.body.eye(), walker.yaw);
        if let Some(says) = &mut says { says.at(started.elapsed().as_secs_f32(), WORLDS[at_world].0, walker, lapse, r.world.away([eye[0], eye[1] - 0.6, eye[2]]), wants); }
        // Before a gate one hears what is behind it, the nearer the more.
        let mut much = [0.0; 6]; let near = 0.6 * (1.0 - before / 24.0).max(0.0).powi(2); much[at_world] = 1.0 - near; if let Some(next) = next { much[next] += near; }
        let sound = &mut speaker.sound;
        sound.hard = crate::render::rain(started.elapsed().as_secs_f32());
        if let Some(there) = r.pigeons.startled.take() { sound.clap(there, eye, yaw); }
        let over = (1..9).map(|k| r.world.away([eye[0], eye[1] + 0.25 * k as f32, eye[2]])).fold(9.0, f32::min); sound.roof = ((0.35 - over) / 0.3).clamp(0.0, 1.0);
        sound.train = r.trains.iter().map(|t| (t.place(), t.speed)).min_by(|a, b| (a.0[2] - eye[2]).abs().total_cmp(&(b.0[2] - eye[2]).abs()));
        let far = |t: &crate::taxi::Taxi| (t.at[0] - eye[0]).hypot(t.at[2] - eye[2]); sound.motor = r.taxi.iter().chain(&r.other).min_by(|a, b| far(a).total_cmp(&far(b))).map(|t| (t.at, t.speed));
        speaker.play(eye, yaw, much);
        let working = Instant::now();
        // One line: how one walks, until one has walked and looked; or how far the world behind the gate is, for one who waits for it.
        if whole_at.is_some() { told_for += dt; }
        let knows = strode > 1.5 && hands.looked || told_for > 25.0; helps = (helps - if knows { dt } else { 0.0 }).max(0.0);
        let line = if next.is_some() && !settings.alone && (asked.is_some() || before < 6.0 && !open) { let part = beyond.as_ref().filter(|b| Some(b.world) == next).map_or(0.0, |b| b.r.world.part()); (format!("THE NEXT WORLD IS BEING MADE    {} OF 100", (part * 100.0) as u32), 1.0) } else { (help(hands.fingers).to_string(), helps) };
        words.say(&queue, shown, &line.0, line.1, hands.thumbs(), hands.thumb());
        let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() else { continue };
        let view = texture.texture.create_view(&Default::default());
        let camera = Camera::standing(eye, yaw, walker.pitch + raised(shown), 1.35, shown, sources.site.sunward(), started.elapsed().as_secs_f32());
        if q.clock { r.measuring = !r.asks_times() && q.since.elapsed().as_secs_f32() > 1.0; }
        gate.draw(&device, &queue, &mut r, beyond.as_mut(), &camera, &view, Some(&words), q.drawn(shown), shown);
        if let Some(over) = &still { over.draw(&device, &queue, &view, (veil / VEIL).clamp(0.0, 0.999) as f64, Some(&words)); veil -= dt; if veil <= 0.0 { still = None; } }
        queue.present(texture);
        q.drew(lapse, working.elapsed().as_secs_f32());
        // The world is made as fast as leaves a picture every fiftieth of a second; and where drawing alone takes longer, it still goes on (4096 blocks: 1 ms of an RTX 5070).
        if !r.world.ready() && asked.is_none() { top = if lapse > 0.03 { (r.world.pace * 3 / 4).max(4096) } else { (top + top / 64).min(65535) }; r.world.pace = if lapse < 0.03 { r.world.pace * 9 / 8 } else { r.world.pace / 2 }.clamp(4096, top); }
        if r.world.ready() && whole_at.is_none() { let t = started.elapsed().as_secs_f32(); whole_at = Some(t); println!("the world after {t:.2} s: {:?}", r.made()); q.anew(); q.taken.clear(); }
        // Once a second: how long the card takes for a picture decides how much it is asked to draw.
        let (mut times, mut alone) = (vec![], 0.0);
        if q.clock {
            if r.measuring { r.measuring = false; r.ask_times(); continue; }
            let Some((told, _)) = r.told_times() else { continue }; times = told;
        } else { // a card without a clock is waited for, ever more seldom as long as nothing changes
            if q.asked.elapsed().as_secs_f32() < q.pause { continue; }
            let _ = device.poll(PollType::wait_indefinitely()); let start = Instant::now();
            if let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() {
                gate.draw(&device, &queue, &mut r, beyond.as_mut(), &camera, &texture.texture.create_view(&Default::default()), Some(&words), q.drawn(shown), shown);
                queue.present(texture); let _ = device.poll(PollType::wait_indefinitely()); alone = start.elapsed().as_secs_f32() * 1000.0;
            }
            (q.asked, q.pause) = (Instant::now(), (q.pause * 2.0).min(30.0));
        }
        if let Some(says) = &says {
            let mut sorted = q.taken.clone(); sorted.sort_by(f32::total_cmp); let part = |k: usize| sorted.get(sorted.len() * k / 1000).map_or(0.0, |t| t * 1000.0); let drawn = q.drawn(shown);
            says.numbers(format!("{} by {} from {} by {}: {:.1} frames a second; of the last {} half took {:.1} ms at most, 95 of a hundred {:.1}, 99 {:.1}, the longest {:.1}; {:.2} ms of the processor a frame; one alone {alone:.1} ms\non the card {:.2} ms: {}\n{} triangles, {} MB on the card, {} of 4 left out\n",
                shown[0], shown[1], drawn[0], drawn[1], q.frames as f32 / q.since.elapsed().as_secs_f32(), sorted.len(), part(500), part(950), part(990), sorted.last().unwrap_or(&0.0) * 1000.0, q.busy * 1000.0 / q.frames.max(1) as f32,
                times.iter().map(|t| t.1).sum::<f32>(), times.iter().map(|(n, t)| format!("{n} {t:.2}")).collect::<Vec<_>>().join(", "), r.made().triangles, r.bytes / 1_000_000 + beyond.as_ref().map_or(0, |b| b.r.bytes / 1_000_000), r.less));
        }
        if whole_at.is_some() { q.judge(&mut r, &times, alone); if let Some(b) = &mut beyond { b.r.less = r.less; } }
        q.anew();
    }
}
