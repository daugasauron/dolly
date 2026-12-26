//! Dolly's page: its canvas, keys, mouse and fingers, and a walk through the canyon.
use crate::gate::{Beyond, Gate};
use crate::render::{Camera, Renderer, Settings, Sources, WORLDS};
use crate::wish::{COMES, Wish};
use crate::words::STRIDE;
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
const POINTER: u32 = 6;
const SCROLL: u32 = 7;
const MOTION: u32 = 8;
const CAPTURE: u32 = 9;
const SURFACE: u32 = 12;

/// The wgpu platform's X11 half, which nothing here calls.
#[no_mangle]
extern "C" fn x11_window_present(_: *mut core::ffi::c_void, _: *const u8, _: u32, _: u32, _: usize, _: i32) -> i32 { -1 }

/// A finger that is down: where it is, where it came down and when, and whether it has gone any way since.
struct Touch { id: u32, now: [f32; 2], from: [f32; 2], time: u32, since: Instant, moved: bool, walks: bool }

/// How much larger than the other words a phone's first hint is.
const HINT: f32 = 1.32;
#[derive(Default)]
struct Hands { /** Where the mouse is on the picture, as long as the page has not given it away or it still holds what it took there. */ mouse: Option<[f32; 2]>, keys: Vec<String>, turn: [f32; 2], sun: f32, captured: bool, /** When the mouse was asked for and has not come yet; how often in a row it never came. */ asked: Option<Instant>, refusals: u32, touches: Vec<Touch>, /** The screen's points to one of the page's; the picture's to one of the window's; the picture's to one of the page's. */ dense: f32, part: f32, scale: f32, fingers: bool, touched: bool, taps: Vec<[f32; 2]>, size: Option<[u32; 2]>, used: bool, pressed: Vec<String>, /** The mouse's button is down, and has just gone down; how far its wheel went. */ grips: bool, gripped: bool, wheel: i32, /** The finger that holds something, and where it is. */ holds: Option<u32>, aim: Option<[f32; 2]> }

impl Hands {
    /// The screen's scale, where one plays by fingers.
    fn thumbs(&self) -> Option<f32> { self.fingers.then_some(self.scale.max(0.5)) }
    fn held(&self, names: &[&str]) -> f32 { self.keys.iter().any(|k| names.contains(&k.as_str())) as u8 as f32 }
    fn read(&mut self, input: u64, touch: u64, width: f32) {
        let mut e: Event = unsafe { std::mem::zeroed() };
        while unsafe { dolly_input_next_event(input, &mut e, 0.0) } == 1 {
            match e.kind {
                KEY => {
                    let start = e.key as usize;
                    let code = std::str::from_utf8(e.data.get(start..start + e.code as usize).unwrap_or(&[])).unwrap_or("").to_string();
                    self.keys.retain(|k| *k != code);
                    if e.action != 0 { if e.action == 1 { self.pressed.push(code.clone()); } self.keys.push(code); self.used = true; self.fingers = self.touched; } // whoever has keys and hasn't touched the screen has a small window, no phone
                }
                FOCUS if e.action == 0 => { self.keys.clear(); self.grips = false; }
                POINTER if e.action >= 2 => { if !self.captured {
                    // The browser may keep the mouse to itself: a pull follows it all the same.
                    let at = [e.x, e.y].map(|v| v as f32 * self.part); if let (true, Some(was)) = (self.grips, self.mouse) { let one = self.scale.max(0.5); self.turn[0] += (at[0] - was[0]) / one * 0.0022; self.turn[1] -= (at[1] - was[1]) / one * 0.0022; }
                    self.mouse = Some(at);
                } }
                POINTER if e.flags >> 8 == 0 => {
                    if !self.captured { self.mouse = Some([e.x, e.y].map(|v| v as f32 * self.part)); }
                    if e.action == 1 && !self.captured && self.refusals < 2 { self.asked = Some(Instant::now()); unsafe { dolly_input_set_pointer_relative(input, 1) }; }
                    self.grips = e.action == 1; self.gripped |= self.grips; self.used = true;
                }
                SCROLL => self.wheel += e.y.signum(),
                MOTION => { self.turn[0] += e.x as f32 / 1000.0 * 0.0022; self.turn[1] -= e.y as f32 / 1000.0 * 0.0022; }
                CAPTURE => { self.captured = e.action == 1; self.asked = None; if self.captured { self.refusals = 0; } if self.captured && !self.grips { self.mouse = None; } if !self.captured { self.grips = false; unsafe { dolly_input_set_pointer_relative(input, 0) }; } }
                SURFACE => {
                    let first = self.dense == 0.0; self.size = Some([e.x.max(16) as u32, e.y.max(16) as u32]); self.dense = (e.reserved[0] as f32 / 1000.0).clamp(0.5, 4.0);
                    if first { self.fingers = (e.x.min(e.y) as f32) < 500.0 * self.dense; } // as small as a phone's; a window made small later is a PC's still
                }
                _ => (),
            }
        }
        // A browser that refuses the mouse says nothing, and while it is asked for no further press comes: the asking ends.
        if !self.captured && !self.grips && self.asked.is_some_and(|t| t.elapsed().as_secs_f32() > 0.6) { self.asked = None; self.refusals += 1; unsafe { dolly_input_set_pointer_relative(input, 0) }; }
        self.scale = self.dense * self.part;
        if touch == 0 { return; }
        let scale = self.scale.max(0.5);
        let mut records = [Finger::default(); 64];
        let count = unsafe { dolly_touch_read(touch, records.as_mut_ptr(), 64, 0.0) }.max(0) as usize;
        for f in &records[..count] {
            let at = [f.x, f.y].map(|v| v as f32 * self.part);
            match f.phase {
                1 => {
                    self.used = true; (self.fingers, self.touched) = (true, true);
                    self.touches.push(Touch { id: f.id, now: at, from: at, time: f.time, since: Instant::now(), moved: false, walks: at[0] < width * 0.45 });
                }
                2 => if let Some(t) = self.touches.iter_mut().find(|t| t.id == f.id) {
                    let went = [at[0] - t.now[0], at[1] - t.now[1]];
                    if (at[0] - t.from[0]).hypot(at[1] - t.from[1]) > 18.0 * scale { t.moved = true; }
                    if !t.walks && self.holds != Some(f.id) { self.turn[0] -= went[0] / scale * 0.0062; self.turn[1] += went[1] / scale * 0.0062; }
                    t.now = at;
                },
                3 | 4 => { if let Some(t) = self.touches.iter().find(|t| t.id == f.id) { if f.phase == 3 && !t.moved && f.time.wrapping_sub(t.time) < 400 { self.taps.push(t.from); } } self.touches.retain(|t| t.id != f.id); }
                _ => (),
            }
        }
    }
    /// A finger that rests on the picture for a moment takes hold of what is under it, until it is lifted.
    fn rests(&mut self) {
        if let Some(id) = self.holds { match self.touches.iter().find(|t| t.id == id) { Some(t) => self.aim = Some(t.now), None => { (self.holds, self.aim, self.grips) = (None, None, false); } } }
        else if let Some(t) = self.touches.iter_mut().find(|t| !t.walks && !t.moved && t.since.elapsed().as_secs_f32() > 0.35) { t.moved = true; (self.holds, self.aim, self.grips, self.gripped) = (Some(t.id), Some(t.now), true, true); }
    }
    fn thumb(&self) -> Option<&Touch> { self.touches.iter().find(|t| t.walks && t.moved) }
    /// Forward and sideways, 1 a walk and 2.5 a run: keys, or how far the left thumb is from where it came down.
    fn walk(&self) -> [f32; 2] {
        let run = if self.held(&["ShiftLeft", "ShiftRight"]) > 0.0 { 2.5 } else { 1.0 };
        let keys = [self.held(&["KeyW", "ArrowUp"]) - self.held(&["KeyS", "ArrowDown"]), self.held(&["KeyD"]) - self.held(&["KeyA"])].map(|k| k * run);
        let Some(t) = self.thumb() else { return keys };
        let (x, y) = (t.now[0] - t.from[0], t.from[1] - t.now[1]); let far = x.hypot(y).max(1.0); let much = far / (STRIDE * self.scale.max(0.5));
        let much = if much < 1.0 { much } else { (1.0 + (much - 1.0) * 2.0).min(2.5) }; [y / far * much, x / far * much]
    }
}

struct Walker { eye: V3, yaw: f32, pitch: f32, still: f32 }
/// Whether P is a place in the world at all.
/// An upright picture looks seven degrees higher: its lower half would be all road.
/// The size of the picture while a hand moves.
fn halved(shown: [u32; 2], scale: f32) -> [u32; 2] { shown.map(|s| ((s as f32 * (scale * 0.5).max(0.33)) as u32).max(16)) }
fn raised(shown: [u32; 2]) -> f32 { if shown[1] > shown[0] { 0.12 } else { 0.0 } }
fn inside(p: V3) -> bool { use crate::world::{HIGH, LOW}; (0..3).all(|i| p[i].is_finite() && p[i] > LOW[i] - 0.1 && p[i] < HIGH[i] + 0.1) }

pub fn run() {
    let called = Instant::now();
    let setting = |name: &str| std::env::var(name).ok();
    let mut surface_info = Surface::default();
    let (mut input, mut touch) = (0u64, 0u64);
    unsafe {
        let error = dolly_display_acquire(&mut surface_info);
        if error != 0 { eprintln!("gorge: the page's canvas is not free ({error})"); std::process::exit(1); }
        dolly_input_acquire(&mut input);
        if dolly_touch_acquire(&mut touch) != 0 { touch = 0; }
        dolly_display_set_cursor(surface_info.generation, 1);
    }
    let instance = Instance::new(InstanceDescriptor { backends: Backends::BROWSER_WEBGPU, ..InstanceDescriptor::new_without_display_handle() });
    let handle = raw_window_handle::DollyWindowHandle::new(surface_info.generation);
    let target = SurfaceTargetUnsafe::RawHandle { raw_display_handle: Some(raw_window_handle::DollyDisplayHandle::new().into()), raw_window_handle: handle.into() };
    let surface = unsafe { instance.create_surface_unsafe(target) }.expect("a surface");
    let Ok(adapter) = pollster::block_on(instance.request_adapter(&RequestAdapterOptions { compatible_surface: Some(&surface), ..Default::default() })) else {
        eprintln!("gorge: this browser gives no WebGPU"); std::process::exit(1);
    };
    let mut limits = adapter.limits();
    if setting("GORGE_LIMITS").as_deref() == Some("least") { limits = Limits::default(); }
    let features = adapter.features() & (Features::TIMESTAMP_QUERY | Features::TIMESTAMP_QUERY_INSIDE_ENCODERS);
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_features: features, required_limits: limits.clone(), ..Default::default() })).expect("a device");
    let format = if surface.get_capabilities(&adapter).formats.contains(&TextureFormat::Bgra8Unorm) { TextureFormat::Bgra8Unorm } else { TextureFormat::Rgba8Unorm };
    let folder = setting("GORGE").unwrap_or_else(|| "/home/dolly/gorge".into());
    let mut at_world = WORLDS.iter().position(|w| std::env::args().nth(1).is_some_and(|a| a == w.0)).unwrap_or(0);
    let mut sources = Sources::read(&folder, WORLDS[at_world].0);
    if at_world == 0 && setting("GORGE_FROM").as_deref() == Some("104") { sources.site.opens = 2; } // taken from there, the temple before one
    let mut window = [surface_info.width.max(16), surface_info.height.max(16)];
    let fit = |s: [u32; 2], part: u32| { let k = (4096.0 / s[0] as f32).min(2304.0 / s[1] as f32).min(1.0) / part as f32; s.map(|n| ((n as f32 * k) as u32).max(16)) };
    // The page says its size once one listens. Where fingers are, it takes its own keys away then, and what is shown grows: the first picture has that size already.
    let mut hands = Hands { part: 1.0, ..Default::default() }; let said = window;
    for _ in 0..20 { hands.read(input, touch, said[0] as f32); if let Some(size) = hands.size.take() { window = size; } if hands.dense > 0.0 && (!hands.fingers || window != said) { break; } std::thread::sleep(std::time::Duration::from_millis(10)); }
    let mut shown = fit(window, 1); hands.part = shown[0] as f32 / window[0] as f32; hands.read(input, touch, shown[0] as f32);
    crate::render::heeds_room(&device);
    let configure = |s: [u32; 2]| surface.configure(&device, &SurfaceConfiguration { usage: TextureUsages::RENDER_ATTACHMENT, format, width: s[0], height: s[1], present_mode: PresentMode::Fifo, desired_maximum_frame_latency: 2, alpha_mode: CompositeAlphaMode::Auto, view_formats: vec![], color_space: Default::default() });
    configure(shown);
    let started = Instant::now();
    // A card that sees the shaders for the first time takes seconds over them: what goes on is said meanwhile.
    let mut words = crate::words::Words::new(&device, &queue, format);
    let hint = |world: &str, fingers: bool| { let what = match world { "canyon" => "THE TEMPLE", "minster" => "A PILLAR", _ => "ANYTHING" }; if fingers { format!("REST A FINGER ON {what}    PULL IT DOWN") } else { format!("HOLD THE MOUSE BUTTON ON {what} AND PULL IT TOWARD YOU") } };
    let waits = |words: &mut crate::words::Words, world: &str, shown: [u32; 2], pulled: bool, thumbs: Option<f32>| if !pulled { words.begins(&queue, shown, &hint(world, thumbs.is_some()), if thumbs.is_some() { HINT } else { 1.6 }, thumbs) } else { words.say(&queue, shown, &["ONE MOMENT", &format!("THE GRAPHICS CARD IS MAKING THE {}", if world == "city" { "STREET".into() } else { world.to_uppercase() }), ""], 1.0, 0.85, None, None, None) };
    let mut still = Some(crate::render::Opening::new(&device, &queue, format, &sources, shown)); let mut veil = 1.6f32; // the opening picture, and for how many seconds more it is seen over the world, the last 0.6 of them fading
    if let (CurrentSurfaceTexture::Success(texture), Some(still)) = (surface.get_current_texture(), &still) {
        waits(&mut words, WORLDS[at_world].0, shown, false, hands.thumbs()); still.draw(&device, &queue, &texture.texture.create_view(&Default::default()), 1.0, Some(&words));
        queue.present(texture);
        let _ = device.poll(PollType::wait_indefinitely());
        println!("something to look at after {:.2} s, {:.2} from the start", started.elapsed().as_secs_f32(), called.elapsed().as_secs_f32());
    }
    // A phone's browser ends a page that takes much memory, whatever its card allows. The lease's first word is the canvas's size.
    let (mut undo, mut other, mut grip_since, mut pulls) = (false, false, Instant::now(), 0);
    let mut pulled = false; // whether one has ever pulled at something: until then that is all that is said
    let mut wish: Option<Wish> = None; let mut owed = false; let mut owed_since = Instant::now(); let mut side = [1.0f32, 0.0, 0.0]; // a press nobody could answer yet; whether what is held is held for a hand that is open already, and since when; and which way was right as it last held
    let (mut pause, mut asked_card) = (1.0f32, Instant::now()); // seconds between two pictures that are waited for, where the card has no clock
    let mut points = 0.0f32; // how strongly the number in the picture's middle is seen
    let mut lifted = 0.0f32; // how much higher the ground is than the full world says, which is not made yet
    let mut usual = 0.0f32; // how long a picture took before a hand came
    let mut held_on = false; let mut took: [Vec<(f32, String)>; 2] = [vec![], vec![]]; // with what they did beside drawing: what the last pictures took: with nothing held, and since something is
    let (mut drag, mut from, mut hauled) = ([0.0f32; 2], [0.0f32; 2], Instant::now()); // how far the hand has gone since it took hold, right and down; where on the picture that was; and when it went last
    let whole = Settings::of(&limits, hands.fingers); // where there is room for all of it
    // From NEXT on, as much as the card has room for; after the least it is said in the picture's place that there is none, and asked again until another program leaves some. None when one leaves meanwhile.
    let finds_room = |mut next: Option<Settings>, window: &mut [u32; 2], hands: &mut Hands, words: &mut crate::words::Words| -> Option<(Settings, [u32; 2])> { let (mut shown, mut told) = ([16; 2], false); loop {
        if let Some(settings) = next {
            shown = fit(*window, settings.part); if settings.fits(&device, shown) { configure(shown); hands.part = shown[0] as f32 / window[0] as f32; return Some((settings, shown)); }
            next = settings.smaller(); continue;
        }
        if shown[0] == 16 { shown = fit(*window, 2); }
        configure(shown); if !std::mem::replace(&mut told, true) { eprintln!("gorge: the graphics card has no memory left for it; close another program that uses the card"); }
        for _ in 0..20 {
            if let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() {
                words.say(&queue, shown, &["THE GRAPHICS CARD HAS NO MEMORY LEFT FOR THIS    CLOSE ANOTHER PROGRAM", "IT GOES ON BY ITSELF AS SOON AS THERE IS ROOM    Q  LEAVE"], 1.0, 1.0, None, None, None);
                words.alone(&device, &queue, &texture.texture.create_view(&Default::default())); queue.present(texture);
            }
            std::thread::sleep(std::time::Duration::from_millis(100));
            hands.read(input, touch, shown[0] as f32); if hands.pressed.iter().any(|k| k == "KeyQ") { return None; } if let Some(size) = hands.size.take() { *window = size; break; }
        }
        crate::render::refused(&device); hands.pressed.clear(); next = Some(whole);
    } };
    let Some((mut settings, size)) = finds_room(Some(whole), &mut window, &mut hands, &mut words) else { return }; shown = size;
    let mut r = Renderer::new(device.clone(), queue.clone(), format, settings, &sources, features.contains(Features::TIMESTAMP_QUERY));
    let fixed = setting("GORGE_SCALE").and_then(|v| v.parse::<f32>().ok()); let mut scale = fixed.unwrap_or(if settings.alone { 0.5 } else { 0.67 });
    let drawn = |shown: [u32; 2], scale: f32| shown.map(|s| ((s as f32 * scale) as u32).max(16)); r.fit(drawn(shown, scale), shown);
    let _ = device.poll(PollType::wait_indefinitely());
    println!("the shaders after {:.2} s", started.elapsed().as_secs_f32());
    // GORGE_APART=2560x1440 draws that size into a texture and clears the canvas: what a frame costs without showing it.
    let apart = setting("GORGE_APART").and_then(|s| { let (w, h) = s.split_once('x')?; Some([w.parse::<u32>().ok()?, h.parse::<u32>().ok()?]) });
    if let Some(size) = apart { r.hand_over(size); shown = size; }
    let mut gate = Gate::new(&device, format); let mut beyond: Option<Beyond> = None; let gates = apart.is_none() && setting("GORGE_GATES").as_deref() != Some("0"); let mut stood = 0.0;
    let dawns = |sources: &Sources, alone: bool| sources.site.gate.filter(|_| gates && alone && !sources.site.traced).map(|(next, _)| Sources::read(&folder, WORLDS[next].0).dawn());
    let place = |name: &str, or: f32| setting(name).and_then(|v| v.parse().ok()).unwrap_or(or);
    let mut me = Walker { eye: [0.0; 3], yaw: 0.0, pitch: 0.06, still: 99.0 };
    let (mut sun, mut sun_high) = (place("GORGE_SUN", sources.site.sun[0]), place("GORGE_HIGH", sources.site.sun[1]));
    let mut tour = Some(place("GORGE_FROM", sources.site.walk[0]));
    let speed = place("GORGE_SPEED", 2.6);
    let slow = place("GORGE_SLOW", 1.0); // as if the card were so many times slower: what it leaves out then can be seen on a fast one
    let (mut sequence, mut last, mut frames, mut since, mut look_at) = (0u32, Instant::now(), 0u32, Instant::now(), Instant::now());
    let (mut card, mut told, mut slowest, mut busy) = (0.0f32, None::<f32>, 0.0f32, 0.0f32); let mut spent = [0.0f32; 4]; let mut taken: Vec<f32> = vec![];
    let mut costs: Vec<[f32; 2]> = vec![]; // the time of the card for a whole picture's points, and for the rest
    let mut path: Vec<V3> = vec![]; let mut path_new = false;
    let mut shared = crate::things::Shared::open(&folder);
    let mut speaker = crate::sound::Speaker::new();
    let mut lit = [0u32; WORLDS.len()]; let mut done = 0u32; let mut lamp = false; let mut going = false; let mut news: (Vec<String>, f32) = (vec![], 0.0); let (mut feast, mut leaving) = (None, false); let mut entered = usize::MAX; // which lanterns burn in each world; what is said of it, and for how long yet
    let worlds = setting("GORGE_ALONE").and_then(|v| v.parse::<u32>().ok()).unwrap_or(0); let alone = worlds > 0; let mut idle = 0.0f32; /* for a test: it walks by itself through so many worlds; and for how long, in seconds of its own, it has lit nothing */ let mut walker = crate::gate::Walker::default(); let mut gazes = 0.0f32; let (mut went, mut walks) = (None::<[f32; 2]>, false); /* where one looked before that, and whether one walked in the last picture */ let (mut footing, mut stood_in) = (crate::gate::Footing::default(), usize::MAX);
    let (mut sought, mut leaves) = (0.0f32, 0.0f32); // for how long one has been looking for the next dark lantern; how long LEAVE waits for its second tap
    let mut onward: Option<(usize, V3, f32)> = None; let mut waited = false; let mut walked = false; let mut goal: Option<([f32; 2], f32, f32)> = None; // where a tap sends one, how near one has come to it, and for how long no nearer
    let mut ahead: Option<crate::ahead::Ahead> = None;
    let mut asked = None::<Instant>; let mut strode = 0.0f32; let mut helped = false; // when N was pressed, and for how long one has walked
    let mut told_for = 0.0f32; // seconds since one first took the keys: how to walk is said until then and a little longer
    loop {
        unsafe { dolly_display_wait_frame(surface_info.generation, &mut sequence, 100.0) };
        let lapse = last.elapsed().as_secs_f32(); let dt = lapse.min(0.1);
        last = Instant::now();
        hands.read(input, touch, shown[0] as f32); hands.rests();
        // A press before the hand is there is kept, and how far one pulled meanwhile.
        let one = 260.0 * hands.scale.max(0.5); let grips = r.hold.as_ref().is_some_and(|h| h.grip.is_some());
        if hands.gripped && !grips { hands.gripped = false; wish = Some(Wish::new(hands.aim.or(hands.mouse).unwrap_or(shown.map(|s| s as f32 * 0.5)))); }
        if let Some(w) = &mut wish { w.goes(std::mem::take(&mut hands.turn), hands.aim, one); if !hands.grips && !w.opens() { wish = None; } } r.wanted = wish.is_some();
        // The card has refused memory: one world at a time from now on, or this one anew with less of everything, and one stands where one stood.
        if crate::render::refused(&device) {
            if beyond.take().is_some() { // it was refused for the second one, or for the picture given to it
                r.keep(); settings.alone = true; gate.light = dawns(&sources, true); println!("the card has no memory for a second world: one at a time from now on");
                if std::mem::take(&mut going) { asked = None; r.world.pace = 8192; hands.pressed.push("KeyN".into()); }
            } else {
                drop(r); let _ = device.poll(PollType::wait_indefinitely()); 
                let Some(found) = finds_room(settings.smaller(), &mut window, &mut hands, &mut words) else { return }; (settings, shown) = found; scale = fixed.unwrap_or(0.5);
                println!("the card has no memory for this: a world of {} m triangles from now on, in {}", settings.cell, if settings.part > 1 { "half the picture" } else { "the whole picture" });
                still = Some(crate::render::Opening::new(&device, &queue, format, &sources, shown)); veil = 1.0; if let (CurrentSurfaceTexture::Success(t), Some(still)) = (surface.get_current_texture(), &still) { waits(&mut words, WORLDS[at_world].0, shown, pulled, hands.thumbs()); still.draw(&device, &queue, &t.texture.create_view(&Default::default()), 1.0, Some(&words)); queue.present(t); }
                r = Renderer::new(device.clone(), queue.clone(), format, settings, &sources, features.contains(Features::TIMESTAMP_QUERY));
                goal = None; path.clear(); told = None; stood = 0.0; walked = hands.used; costs.clear();
            }
            continue;
        }
        // While the opening picture stands there is nothing to walk in or to tap at: what is done then counts for nothing, but a key or a finger still held counts from the first picture of the world on.
        let begun = r.begun(); if begun && still.is_some() { veil -= dt * if hands.used { 4.0 } else { 1.0 }; if veil <= 0.0 { still = None; } }
        let dt = if begun && (veil < 0.6 || hands.used) { dt } else { 0.0 }; // nobody walks behind it
        if !begun { hands.taps.clear(); hands.turn = [0.0; 2]; hands.pressed.retain(|k| k == "KeyQ"); hands.used = false; waited = true; }
        else if std::mem::take(&mut waited) { hands.used |= !hands.keys.is_empty() || !hands.touches.is_empty() || std::mem::take(&mut walked) || wish.is_some(); }
        for at in std::mem::take(&mut hands.taps) { // a button, or a place to go to
            if let Some((name, _)) = crate::words::buttons(shown, hands.scale).iter().find(|b| at[0] >= b.1[0] && at[0] <= b.1[2] && at[1] >= b.1[1] && at[1] <= b.1[3]) {
                hands.pressed.push(match *name { "LAMP" => "KeyF", "HELP" => "KeyH", "LEAVE" => "Leave", _ => "KeyN" }.into()); continue;
            }
            if news.1 > 0.0 && news.0.last().is_some_and(|l| l.starts_with("TAP HERE")) && at[1] > shown[1] as f32 * 0.78 { undo = true; continue; }
            let c = Camera::standing(me.eye, me.yaw, me.pitch + raised(shown), 1.35, shown, [0.0, 1.0, 0.0], 0.0); let (x, y) = ((at[0] / shown[0] as f32 * 2.0 - 1.0) * c.half[0], (1.0 - at[1] / shown[1] as f32 * 2.0) * c.half[1]);
            let to: V3 = std::array::from_fn(|i| c.axes[2][i] + c.axes[0][i] * x + c.axes[1][i] * y); let flat = to[0].hypot(to[2]).max(1e-3);
            let far = if to[1] < -0.05 { (1.65 / -to[1] * flat).min(25.0) } else { 14.0 }; // above the ground: that way for a while
            let there = [me.eye[0] + to[0] / flat * far, me.eye[2] + to[2] / flat * far]; let there = [there[0].clamp(crate::world::LOW[0], crate::world::HIGH[0]), there[1].clamp(crate::world::LOW[2], crate::world::HIGH[2])]; // as far as the world goes: before a gate that is all of it
            if there.iter().all(|v| v.is_finite()) { goal = Some((there, far, 0.0)); }
        }
        for key in std::mem::take(&mut hands.pressed) { match key.as_str() { "KeyQ" => return, "Leave" => { if leaves > 0.0 { return; } leaves = 4.0; } // a finger must mean it
             "KeyN" => { // the next world: the one behind the gate, as soon as it stands
                if let Some((next, _)) = sources.site.gate.filter(|_| gates) {
                    if !settings.alone { going = true; asked.get_or_insert(Instant::now()); continue; }
                    if let Some(to) = Sources::read(&folder, WORLDS[next].0).site.from { tour = None; onward = Some((next, [to.at[0], to.at[1] - to.half[1] + 1.65, to.at[2]], to.yaw)); println!("on into {}", WORLDS[next].0); continue; }
                }
                at_world = (at_world + 1) % WORLDS.len(); sources = Sources::read(&folder, WORLDS[at_world].0);
                if let Err(error) = r.try_sources(&sources) { eprintln!("{error}"); }
                (sun, sun_high) = (sources.site.sun[0], sources.site.sun[1]); tour = Some(sources.site.walk[0]); hands.used = false; path.clear(); told = None; stood = 0.0; me.still = 99.0;
            }
            "KeyH" => { told_for = 0.0; strode = 0.0; helped = true; sought = 1.5; } "KeyF" => lamp = !lamp, "KeyZ" => undo = true, "KeyX" => other = true,
            "KeyT" => { tour = Some(me.eye[2]); hands.used = false; } _ => () } }
        if let Some(s) = hands.size.take() { window = s; let s = apart.unwrap_or(fit(s, settings.part)); if s != shown { shown = s; configure(shown); hands.part = shown[0] as f32 / window[0] as f32;
            if let Some(still) = &mut still { *still = crate::render::Opening::new(&device, &queue, format, &sources, shown); if !begun && apart.is_none() { if let CurrentSurfaceTexture::Success(t) = surface.get_current_texture() { waits(&mut words, WORLDS[at_world].0, shown, pulled, hands.thumbs()); still.draw(&device, &queue, &t.texture.create_view(&Default::default()), 1.0, Some(&words)); queue.present(t); } } } // the opening picture fills the new size too
            if r.handed().is_some() { r.hand_over(shown); }
            if let Some(b) = &mut beyond { r.hand_over(shown); b.r.hand_over(shown); } } }
        if let (true, Some(b)) = (going, &mut beyond) { if let Some(to) = b.r.site.from.filter(|_| b.r.world.ready() && Some(b.world) == sources.site.gate.map(|g| g.0)) {
            std::mem::swap(&mut r, &mut b.r); std::mem::swap(&mut sources, &mut b.sources); std::mem::swap(&mut at_world, &mut b.world); r.hand_things(&mut b.r);
            (sun, sun_high) = (sources.site.sun[0], sources.site.sun[1]); going = false; goal = None; tour = None; path.clear(); stood = 0.0;
            me.eye = [to.at[0], r.world.floor([to.at[0], 2.4, to.at[2]]) + 1.65, to.at[2]]; me.yaw = to.yaw; me.pitch = 0.0;
            println!("on into {}, {:.1} s after N", WORLDS[at_world].0, asked.take().map_or(0.0, |a| a.elapsed().as_secs_f32()));
        } }
        let was = me.eye;
        if r.world.standing() {
            let placed = !path.is_empty() || tour.is_none(); // the tour's first step puts one into the world, whatever has been pressed
            if path.is_empty() {
                path_new = true; let asked_at = Instant::now();
                path = crate::gate::path(&r.world, &sources.site, gates);
                r.did += &format!("way {:.0} ms, ", asked_at.elapsed().as_secs_f32() * 1000.0); println!("the ground after {:.2} s", started.elapsed().as_secs_f32());
            }
            if hands.used && placed { tour = None; }
            let along = |z: f32| -> V3 { let z = z.clamp(0.0, path.len() as f32 - 1.01); let i = z as usize; let f = z.fract(); std::array::from_fn(|a| path[i][a] * (1.0 - f) + path[i + 1][a] * f) };
            if !inside(me.eye) && placed { eprintln!("gorge: at {:?}, which is nowhere", me.eye); me.eye = along(sources.site.walk[0]); goal = None; }
            if let Some(z) = &mut tour {
                // It waits before the gate until there is something behind it.
                let open = settings.alone || beyond.as_ref().is_some_and(|b| b.r.world.ready() && Some(b.world) == sources.site.gate.map(|g| g.0));
                let last = sources.site.gate.filter(|_| gates).map_or(sources.site.walk[1], |g| if open { g.1.at[2] + 0.9 } else { g.1.at[2] - 6.0 });
                if still.is_none() { *z = (*z + dt * speed).min(last.max(*z)); } // not before the picture that opened the world is gone: it was taken from here
                me.eye = along(*z);
                let ahead = if *z > sources.site.gaze_from && (!gates || *z < sources.site.walk[1] - 2.0) { sources.site.gaze } else { let a = along(*z + 7.0); [a[0], a[1] + 1.0, a[2]] };
                let to: V3 = std::array::from_fn(|i| ahead[i] - me.eye[i]);
                let (yaw, pitch) = (to[0].atan2(to[2]), to[1].atan2(to[0].hypot(to[2])));
                let soft = if me.still > 90.0 { 1.0 } else { 1.0 - (-dt * 1.2).exp() };
                me.yaw += (yaw - me.yaw) * soft; me.pitch += (pitch - me.pitch) * soft; me.still = 0.0;
            } else {
                let keys = [hands.held(&["ArrowRight"]) - hands.held(&["ArrowLeft"]), hands.held(&["KeyE"]) - hands.held(&["KeyC"])];
                // The mouse that holds something moves it and not the view.
                if !owed && r.hold.as_ref().is_some_and(|h| h.grip.is_some()) { gazes = 0.0; let t = std::mem::take(&mut hands.turn); if t != [0.0; 2] && hands.aim.is_none() { drag = [drag[0] + t[0], drag[1] - t[1]]; hauled = Instant::now(); } }
                me.yaw += hands.turn[0] + keys[0] * dt * 1.6; me.pitch = (me.pitch + hands.turn[1]).clamp(-1.5, 1.5);
                gazes = (gazes - dt).max(0.0); if leaving && gazes == 0.0 && feast.is_none() { return; }
                let [f, s] = if gazes > 0.0 { // and looks at what the last lantern has changed
                    let (yaw, pitch) = match WORLDS[at_world].0 { "cave" => (std::f32::consts::PI, 0.18), "city" if !leaving => (std::f32::consts::PI - 0.05, 0.05), _ => (0.0, 0.32) };
                    // It turns there and, for one who plays, back to where he was going; a step begun meanwhile brings him back sooner, and whoever looks round himself is left to it.
                    let back = *went.get_or_insert([me.yaw, me.pitch]);
                    if !alone && gazes < 8.5 { if hands.turn != [0.0; 2] { gazes = 0.0; went = None; } else if hands.walk() != [0.0; 2] && !walks { gazes = gazes.min(2.2); } }
                    let ([yaw, pitch], quick) = if !alone && gazes < 2.2 { (back, 2.6) } else { ([yaw, pitch], 1.6) };
                    let round = (yaw - me.yaw + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI; me.yaw += if alone { round } else { round * (1.0 - (-dt * quick).exp()) }; me.pitch += (pitch - me.pitch) * (1.0 - (-dt * 3.0).exp()); [0.0, 0.0]
                } else if alone { went = None; me.pitch *= (-dt * 3.0).exp(); // for a test: it goes to the bell as a player would, and then to the gate
                    let to = speaker.sound.call.map(|c| [c[0], c[2]]).or(sources.site.gate.map(|g| [g.1.at[0], g.1.at[2] + 2.0])).unwrap_or_default();
                    let (yaw, stride) = walker.looks(&r.world, &sources.site, me.eye, to, dt); me.yaw = yaw; [stride, 0.0]
                } else {
                    went = None; let mut w = hands.walk(); if w != [0.0; 2] { goal = None; }
                    if let Some((to, near, hangs)) = &mut goal {
                        let (x, z) = (to[0] - me.eye[0], to[1] - me.eye[2]); let far = x.hypot(z);
                        if far < *near - 0.1 { (*near, *hangs) = (far, 0.0); } else { *hangs += dt; }
                        if far < 0.4 || *hangs > 0.8 { goal = None; } else { let (sin, cos) = me.yaw.sin_cos(); w = [(x * sin + z * cos) / far * 1.7, (x * cos - z * sin) / far * 1.7]; }
                    }
                    w
                };
                walks = hands.walk() != [0.0; 2]; if walks && !alone { strode += dt; }
                let pace = dt * if alone { 10.0 } else { 2.8 };
                let (sin, cos) = me.yaw.sin_cos();
                let go = [(sin * f + cos * s) * pace, (cos * f - sin * s) * pace];
                let open = (settings.alone || beyond.as_ref().is_some_and(|b| b.r.world.ready() && Some(b.world) == sources.site.gate.map(|g| g.0))) && !(sources.site.door && lit[at_world].count_ones() < sources.site.light_count as u32);
                let goes = |at, go| crate::gate::step(&r.world, &sources.site, gates, !open, at, go);
                if stood_in != at_world { stood_in = at_world; footing.at(was); }
                for car in r.taxi.iter().chain(&r.other) { let to = car.keeps_out(me.eye); if to != me.eye { me.eye = to; } } let was = me.eye;
                me.eye = footing.keeps(&r.world, was, goes(was, go), f != 0.0 || s != 0.0, dt, goes);
                if !r.stands_in { lifted = 0.0; } let stand = r.world.floor([me.eye[0], me.eye[1] - lifted - 0.4, me.eye[2]]) + 1.65 + lifted;
                me.eye[1] += (stand - me.eye[1]) * (1.0 - (-dt * 9.0).exp());
            }
        }
        // Through the gate: the world behind it is this one now, and the one left makes room for the next.
        if let (Some((_, place)), Some(b)) = (sources.site.gate, &mut beyond) { if let Some(to) = b.r.site.from.filter(|_| b.r.world.ready() && place.passed(was, me.eye)) {
            goal = None; me.eye = place.across(&to, me.eye); me.yaw += to.yaw - place.yaw;
            std::mem::swap(&mut r, &mut b.r); std::mem::swap(&mut sources, &mut b.sources); std::mem::swap(&mut at_world, &mut b.world); r.hand_things(&mut b.r);
            (sun, sun_high) = (sources.site.sun[0], sources.site.sun[1]); if tour.is_some() { tour = Some(me.eye[2]); } path.clear(); stood = 0.0;
            println!("through the gate into {}", WORLDS[at_world].0);
            leaving = alone && done.count_ones() == worlds; idle = 0.0;
        } }
        if let Some((next, place)) = sources.site.gate.filter(|(_, place)| gates && settings.alone && onward.is_none() && r.world.standing() && place.passed(was, me.eye)) {
            if let Some(to) = Sources::read(&folder, WORLDS[next].0).site.from {
                onward = Some((next, place.across(&to, me.eye), me.yaw + to.yaw - place.yaw)); println!("through the gate into {}", WORLDS[next].0);
                leaving = alone && done.count_ones() == worlds; idle = 0.0;
            }
        }
        // Where there is room for one world only: the other's opening picture, until it is made in this one's place.
        if let Some((next, _, _)) = onward.filter(|(next, ..)| ahead.as_ref().is_some_and(|a| a.world == *next && !a.over())) {
            if still.is_none() {
                let opening = crate::render::Opening::new(&device, &queue, format, &Sources::read(&folder, WORLDS[next].0), shown);
                if let CurrentSurfaceTexture::Success(t) = surface.get_current_texture() { waits(&mut words, WORLDS[next].0, shown, pulled, hands.thumbs()); opening.draw(&device, &queue, &t.texture.create_view(&Default::default()), 1.0, Some(&words)); queue.present(t); }
                still = Some(opening);
            }
            continue;
        }
        if let Some((next, eye, yaw)) = onward.take() {
            let start = Instant::now(); let new = Sources::read(&folder, WORLDS[next].0); let opening = crate::render::Opening::new(&device, &queue, format, &new, shown);
            if let CurrentSurfaceTexture::Success(t) = surface.get_current_texture() { waits(&mut words, WORLDS[next].0, shown, pulled, hands.thumbs()); opening.draw(&device, &queue, &t.texture.create_view(&Default::default()), 1.0, Some(&words)); queue.present(t); }
            (still, veil) = (Some(opening), 1.0);
            if let Err(error) = r.try_sources(&new) { eprintln!("{error}"); }
            (sources, at_world, me.eye, me.yaw) = (new, next, eye, yaw); (sun, sun_high) = (sources.site.sun[0], sources.site.sun[1]);
            if tour.is_some() { tour = Some(me.eye[2]); } goal = None; path.clear(); stood = 0.0; walked = hands.used;
            println!("{} asked for in {:.2} s", WORLDS[next].0, start.elapsed().as_secs_f32());
            continue;
        }
        // The dark lanterns: whoever comes near one lights it.
        if r.world.standing() {
            let lights = r.lights(); let all = (1u32 << lights.len()) - 1; let count = lights.len();
            if r.lit != lit[at_world] { r.light(lit[at_world]); }
            if entered != at_world { gate.light = dawns(&sources, settings.alone); entered = at_world; sought = 0.0; if lit[at_world] != all { news = (vec![if r.taxi.is_some() { format!("{count} LANTERNS ARE DARK HERE    FOLLOW THE TAXI AND LIGHT THEM    THEN IT IS MORNING") } else { format!("{count} LANTERNS ARE DARK HERE    GO TO THE BELL AND LIGHT THEM") }], if r.taxi.is_some() { 9.0 } else { 6.0 }); if WORLDS[at_world].0 == "cave" && !lamp { news.0.push(if hands.fingers { "LAMP  LIGHTS YOUR WAY" } else { "F  LIGHTS A LAMP" }.into()); } }
                if let Some(long) = feast.take() { // all worlds are lit: a sky full of lanterns behind the next gate
                    news = (vec!["EVERY LANTERN OF ALL SIX WORLDS BURNS    LOOK UP".into(), format!("IT TOOK YOU {} MINUTES AND {} SECONDS", long / 60, long % 60)], 25.0);
                    r.rising = Some((220, me.eye, started.elapsed().as_secs_f32())); if leaving { gazes = 16.0; }
                } }
            let far = |p: &V3| (p[0] - me.eye[0]).hypot(p[2] - me.eye[2]);
            if let Some(n) = (0..count).find(|n| lit[at_world] >> n & 1 == 0 && far(&lights[*n]) < if sources.site.dawn.is_some() { 6.0 } else { 2.6 }) {
                sought = 0.0; idle = 0.0; lit[at_world] |= 1 << n; r.light(lit[at_world]); println!("{}: lantern {} of {count} at {:.1} s", WORLDS[at_world].0, lit[at_world].count_ones(), started.elapsed().as_secs_f32()); let burn = lit[at_world].count_ones() as usize; speaker.sound.chime(burn - 1, burn == count); if alone && burn == count && WORLDS[at_world].0 == "cave" { gazes = 6.0; } if burn == count && sources.site.dawn.is_some() { gazes = 10.0; } if burn == count && WORLDS[at_world].0 == "minster" { speaker.sound.peal(); }
                news = (vec![if burn < count { { let after = if sources.site.dawn.is_some() { match count - burn { 3 => "    THE SKY TURNS BLUE", 2 => "    THE RAIN LETS UP", _ => "    STARS COME OUT    ONE MORE AND IT IS MORNING" } } else { "" }; format!("{burn} OF {count} LANTERNS BURN{after}") } } else if sources.site.door { "ALL LANTERNS BURN    THE DOOR IS OPEN".into() } else { format!("ALL LANTERNS BURN    {}", match WORLDS[at_world].0 { "cave" => "LOOK BACK  THE DAY COMES IN", "city" => "LOOK BACK  THE SUN RISES", "snow" => "LOOK UP  THE LIGHTS GROW", "reef" => "THE SUN BREAKS THROUGH", _ => "THE BELLS RING" }) }], if burn == count { 9.0 } else if sources.site.dawn.is_some() { 7.0 } else { 4.0 });
                if burn == count { done |= 1 << at_world; let all = done.count_ones() as usize == WORLDS.len(); if all { feast = Some(started.elapsed().as_secs()); news = (vec!["EVERY LANTERN OF ALL SIX WORLDS BURNS    GO THROUGH THE GATE".into()], 20.0); } r.rising = Some((40, me.eye, started.elapsed().as_secs_f32())); }
            }
            speaker.sound.call = (0..count).filter(|n| lit[at_world] >> n & 1 == 0).map(|n| lights[n]).min_by(|a, b| far(a).total_cmp(&far(b))).filter(|_| tour.is_none());
            news.1 -= if hands.used { dt } else { 0.0 };
        }
        let barred = sources.site.door && tour.is_none() && lit[at_world].count_ones() < sources.site.light_count as u32;
        if alone && r.world.standing() { hands.used = true; idle += dt; if idle > 60.0 { println!("{}: nothing new for a minute, at {:?}", WORLDS[at_world].0, me.eye); return; } }
        stood += if told.is_some() { dt } else { 0.0 };
        // The next world is made for whoever goes toward it: its programs would stop the picture for one who has just taken hold of something.
        let quiet = r.hold.as_ref().is_none_or(|h| h.grip.is_none()) && hauled.elapsed().as_secs_f32() > 4.0;
        let wanted = |place: &crate::gate::Place| going || tour.is_some() || alone || quiet && (stood > 60.0 || lit[at_world] != 0 || place.before(me.eye).abs() < 20.0);
        if let Some((next, _)) = sources.site.gate.filter(|(_, place)| gates && told.is_some() && wanted(place) && ahead.as_ref().is_none_or(|a| a.over())) {
            if ahead.as_ref().is_none_or(|a| a.world != next) { ahead = None; ahead = Some(crate::ahead::Ahead::begin(next, WORLDS[next].0, Sources::read(&folder, WORLDS[next].0), settings, format, limits.clone(), shown)); }
        }
        let programs = |next: usize| ahead.as_ref().is_some_and(|a| a.world == next && a.over());
        if let Some((next, place)) = sources.site.gate.filter(|(next, _)| gates && !settings.alone && (stood > 0.2 || going && r.world.standing()) && programs(*next)) {
            if beyond.as_ref().is_none_or(|b| b.world != next) {
                let start = Instant::now(); let new = Sources::read(&folder, WORLDS[next].0);
                match &mut beyond {
                    Some(b) => { if let Err(error) = b.r.try_sources(&new) { eprintln!("{error}"); } b.sources = new; b.world = next; }
                    None if !settings.fits(&device, shown) => { settings.alone = true; r.keep(); gate.light = dawns(&sources, true); println!("the card has no memory for a second world: one at a time"); if std::mem::take(&mut going) { asked = None; hands.pressed.push("KeyN".into()); } continue; }
                    None => { r.hand_over(shown); let mut there = Renderer::new(device.clone(), queue.clone(), format, settings, &new, features.contains(Features::TIMESTAMP_QUERY)); there.hand_over(shown); there.world.pace = 4096; beyond = Some(Beyond { world: next, r: there, sources: new }); }
                }
                println!("{} behind the gate, asked for in {:.2} s", WORLDS[next].0, start.elapsed().as_secs_f32());
            }
            // While nobody waits for it, it is made in what time the pictures leave; for one who does, as fast as ten pictures a second allow, and this world waits.
            let waits = going || place.before(me.eye).abs() < 16.0; if going { r.world.pace = 0; }
            if let Some(b) = &mut beyond { if !b.r.world.ready() && (quiet || going) {
                if let Some(from) = b.r.site.from { b.r.world.stand = from.at; }
                let (slowest, least, most) = if waits { (0.09, 32768, 65535) } else { (0.045, 8192, 32768) };
                b.r.world.pace = if dt < slowest { b.r.world.pace * 5 / 4 } else { b.r.world.pace * 3 / 4 }.clamp(least, most);
                for _ in 0..if waits { 2 } else { 1 } { b.r.world.grow(&device, &queue, false); }
                if b.r.world.ready() { println!("{} stands behind the gate", WORLDS[next].0); }
            } }
        }
        hands.turn = [0.0; 2];
        // Before a gate one hears what is behind it, the nearer the more.
        let mut much = [0.0; 6]; let through = sources.site.gate.filter(|_| gates).map(|(next, place)| (next, 0.6 * (1.0 - place.before(me.eye) / 24.0).clamp(0.0, 1.0).powi(2)));
        much[at_world] = 1.0 - through.map_or(0.0, |t| t.1); if let Some((next, k)) = through { much[next] += k; }
        let dry = sources.site.light_count > 0 && lit[at_world].count_ones() as usize >= sources.site.light_count as usize; speaker.sound.dry = if sources.site.dawn.is_some() { ((r.morning - 0.35) / 0.45).clamp(0.0, 1.0) } else if dry { (speaker.sound.dry + dt / 5.0).min(1.0) } else { 0.0 };
        if let Some(there) = r.pigeons.startled.take() { speaker.sound.clap(there, me.eye, me.yaw); }
        speaker.sound.roof = if r.world.standing() { let over = (1..9).map(|k| r.world.away([me.eye[0], me.eye[1] + 0.25 * k as f32, me.eye[2]])).fold(9.0, f32::min); ((0.35 - over) / 0.3).clamp(0.0, 1.0) } else { 0.0 };
        speaker.sound.train = r.trains.iter().map(|t| (t.place(), t.speed)).min_by(|a, b| (a.0[2] - me.eye[2]).abs().total_cmp(&(b.0[2] - me.eye[2]).abs()));
        speaker.sound.motor = { let far = |t: &crate::taxi::Taxi| (t.at[0] - me.eye[0]).hypot(t.at[2] - me.eye[2]); r.taxi.iter().chain(&r.other).min_by(|a, b| far(a).total_cmp(&far(b))).map(|t| (t.at, t.speed)) };
        speaker.play(me.eye, me.yaw, much);
        hands.sun = hands.held(&["BracketRight"]) - hands.held(&["BracketLeft"]);
        sun += hands.sun * dt * 0.25;
        sun_high = (sun_high + (hands.held(&["Equal"]) - hands.held(&["Minus"])) * dt * 0.15).clamp(0.15, 1.5);
        let toward = [sun.sin() * sun_high.cos(), sun_high.sin(), sun.cos() * sun_high.cos()];
        let working = Instant::now();
        if let Some(shared) = &mut shared {
            if path_new { shared.stand(r.world.field()); path_new = false; }
            shared.tell(me.eye, me.yaw, me.pitch, toward, started.elapsed().as_secs_f32());
            if let Some(things) = shared.read() { r.put(things); }
            if let Some(lines) = shared.lines() { let wrong = r.say(lines); let _ = std::fs::write(format!("{folder}/errors"), wrong); }
        }
        r.lamp = lamp;
        let camera = Camera::standing(me.eye, me.yaw, me.pitch + raised(shown), 1.35, shown, toward, started.elapsed().as_secs_f32());
        // The hand: what it has taken hold of is to go where it goes, sideways, nearer or farther, and the number that puts it there goes along.
        if r.hold.is_none() && r.world.begun() && ahead.as_ref().is_none_or(|a| a.over()) { let start = Instant::now(); if r.handy(&sources) { println!("a hand for {} in {:.0} ms, {:.2} s after the start", WORLDS[at_world].0, start.elapsed().as_secs_f32() * 1000.0, started.elapsed().as_secs_f32()); } }
        let [w, h] = shown.map(|s| s as f32); let aim = { if hands.captured && !hands.grips { hands.mouse = None; } hands.aim.or(hands.mouse).unwrap_or([w * 0.5, h * 0.5]) };
        let toward_point = |aim: [f32; 2]| -> V3 { let (x, y) = ((aim[0] / w * 2.0 - 1.0) * camera.half[0], (1.0 - aim[1] / h * 2.0) * camera.half[1]); let v: V3 = std::array::from_fn(|i| camera.axes[2][i] + camera.axes[0][i] * x + camera.axes[1][i] * y); let long = v.iter().map(|c| c * c).sum::<f32>().sqrt(); v.map(|c| c / long) }; let way = toward_point(aim);
        // Where the eye was as it was first asked, the hand stays: one who walks meanwhile takes hold of what he pressed at.
        if let Some(w) = wish.as_mut().filter(|_| tour.is_none() && r.begun() && r.hold.is_some()) {
            let (eye, way) = *w.sight.get_or_insert_with(|| (me.eye, toward_point(w.from))); r.look(eye, way);
            if let Some(there) = r.sees(eye, way) {
                if there && r.grasp(eye, way) {
                    grip_since = Instant::now(); if w.since.elapsed().as_secs_f32() > 0.1 { println!("a press answered after {:.2} s", w.since.elapsed().as_secs_f32()); }
                    took[1].clear(); if !r.stands_in { let mut t: Vec<f32> = took[0].iter().map(|t| t.0).collect(); t.sort_by(f32::total_cmp); usual = t.get(t.len() / 2).copied().unwrap_or(0.0); } hauled = grip_since; pulls = 0; drag = w.drag; from = w.from; owed = !hands.grips; owed_since = Instant::now();
                }
                wish = None;
            }
        }
        let (wheel, turned) = (std::mem::take(&mut hands.wheel), std::mem::take(&mut other)); let mut held = None;
        { let holds = r.hold.as_ref().is_some_and(|h| h.grip.is_some()) as usize; let t = &mut took[holds]; t.push((lapse, std::mem::take(&mut r.did))); if holds == 0 && t.len() > 120 { t.remove(0); } }
        if r.hold.as_ref().is_some_and(|h| h.grip.is_some()) {
            let anew = owed && hands.gripped; let opened = std::mem::replace(&mut held_on, hands.grips) && !hands.grips;
            // Who pulls fast and lets go has the whole of it: the rock comes as far as the hand went.
            if opened && !owed && drag != [0.0; 2] && !r.settled() { owed = true; owed_since = Instant::now(); } else if r.settled() || owed_since.elapsed().as_secs_f32() > 3.0 { owed = false; }
            if anew || !hands.grips && !owed {
                owed = false;
                speaker.sound.pulled = 0.0;
                if let Some(n) = r.let_go() {
                    if !std::mem::replace(&mut pulled, true) { (told_for, strode) = (0.0, 0.0); } helped = false; // what else there is to do is said after the first pull
                    let laws = &r.hold.as_ref().unwrap().laws; sources.write(laws); let (was, now) = (crate::laws::written(laws.was(n)), crate::laws::written(laws.all[n].now)); path.clear();
                    let of = |took: &[(f32, String)]| { let mut t: Vec<&(f32, String)> = took.iter().collect(); t.sort_by(|a, b| a.0.total_cmp(&b.0)); if t.is_empty() { "none".into() } else { format!("{}, middle {:.0} ms, longest {}", t.len(), t[t.len() / 2].0 * 1000.0, t[t.len().saturating_sub(6)..].iter().map(|t| format!("{:.0} ({})", t.0 * 1000.0, t.1.trim_end_matches(", "))).collect::<Vec<_>>().join(", ")) } };
                    println!("{}: {was} is {now} now, {pulls} steps in {:.1} s; pictures: {}; before: {}", laws.all[n].of, grip_since.elapsed().as_secs_f32(), of(&took[1]), of(&took[0]));
                    news = (vec![format!("{} IS {} NOW IN {}.WGSL", crate::laws::written(laws.all[n].first), now, WORLDS[at_world].0.to_uppercase()), if hands.fingers { "TAP HERE TO TAKE IT BACK" } else { "THE WHOLE WORLD OBEYS    Z  TAKES IT BACK" }.into()], 8.0);
                }
            } else {
                speaker.sound.pulled = (speaker.sound.pulled - dt * 5.0).max(0.0);
                if wheel != 0 || turned { r.hold.as_mut().unwrap().turn(if wheel < 0 { -1 } else { 1 }); r.obey(me.eye); }
                if let Some(now) = hands.aim { let to = [(now[0] - from[0]) / one, (now[1] - from[1]) / one]; if (to[0] - drag[0]).hypot(to[1] - drag[1]) > 0.004 { drag = to; hauled = Instant::now(); } }
                let g = r.hold.as_ref().unwrap().grip.clone().unwrap(); if !owed { side = camera.axes[0]; } let to = g.wants(me.eye, side, drag);
                r.came(lapse > usual * 1.2 + 0.003);
                if drag != [0.0; 2] && r.pull(to, me.eye) {
                    pulls += 1; speaker.sound.pulled = 1.0; hauled = Instant::now();
                    // Who pulls at the ground stands on it.
                    let g = r.hold.as_ref().unwrap().grip.as_ref().unwrap(); if g.up[1] > 0.75 && g.air[0] > 0.3 { let floor = me.eye[1] - g.air[1] / g.air[0] * 1.65; lifted = floor - r.world.floor([me.eye[0], me.eye[1] - lifted - 0.4, me.eye[2]]); }
                }
                // The thread ends where the hand is.
                let v: V3 = std::array::from_fn(|i| to[i] - me.eye[i]); let [x, y, z] = [0, 1, 2].map(|a| (0..3).map(|i| v[i] * camera.axes[a][i]).sum::<f32>()); let z = z.max(0.05);
                let at = [((x / z / camera.half[0]).clamp(-0.94, 0.94) * 0.5 + 0.5) * w, (0.5 - (y / z / camera.half[1]).clamp(-0.86, 0.45) * 0.5) * h];
                let h = r.hold.as_ref().unwrap(); let (lines, number, row) = h.laws.line(&sources.world, g.which[g.pick], if shown[0] < shown[1] { 34 } else { 74 });
                // Upright there is no room beside the code for what a number is: it stands above it.
                let lines = if shown[0] < shown[1] { lines.map(|l| l.split("//").next().unwrap().trim_end().to_string()) } else { lines };
                held = Some(crate::words::Held { lines, number, row, name: h.laws.says(&sources.world, g.which[g.pick]).filter(|_| shown[0] < shown[1]).unwrap_or_else(|| format!("~/gorge/{}.wgsl", WORLDS[at_world].0)), at, foot: if hands.fingers { "down: nearer   up: away   let go: it stays".into() } else { format!("down: nearer   up: away   wheel: another number, {} of {}   let go: it stays", g.pick + 1, g.which.len()) } });
            }
        }
        if std::mem::take(&mut undo) && r.back(me.eye) { sources.write(&r.hold.as_ref().unwrap().laws); path.clear(); news = (vec!["AS IT WAS BEFORE".into()], 3.0); }
        // Until all of the world stands, however coarse, one goes on seeing the picture that opened it.
        if !r.begun() {
            if let (Some(w), Some(still)) = (wish.as_mut().filter(|w| !w.heard), &still) { w.heard = true; if let CurrentSurfaceTexture::Success(t) = surface.get_current_texture() { // it is heard at once
                words.point = Some((w.at(one), String::new(), String::new(), 1.0)); words.say(&queue, shown, &COMES.split("    ").collect::<Vec<_>>(), 1.0, 1.6, None, None, None); still.draw(&device, &queue, &t.texture.create_view(&Default::default()), 1.0, Some(&words)); queue.present(t); } }
            r.world.stand = if r.world.standing() { me.eye } else { [0.0, 1.6, tour.unwrap_or(20.0) + 10.0] }; r.world.pace = 65535; r.world.grow(&device, &queue, true); continue; }
        let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() else { continue };
        let view = texture.texture.create_view(&Default::default());
        let drawn = if held.is_some() && drag != [0.0; 2] && hauled.elapsed().as_secs_f32() < 0.4 { halved(shown, scale) } else { drawn(shown, scale) }; // sharp again when the hand rests
        // How one walks, at the foot of the picture; and before a gate, that there is nothing behind it yet.
        if told.is_some() { told_for += dt; if hands.fingers && !hands.used { told_for = told_for.min(1.0); } } // fingers are told until they do something
        let closed = sources.site.gate.filter(|_| gates).is_some_and(|(next, place)| !settings.alone && place.before(me.eye).abs() < 16.0 && !beyond.as_ref().is_some_and(|b| b.world == next && b.r.world.ready()));
        let near = sources.site.gate.filter(|_| gates).is_some_and(|(_, place)| place.before(me.eye).abs() < 12.0); let burn = format!("THE DOOR OPENS WHEN ALL LANTERNS BURN    {} OF {}", lit[at_world].count_ones(), sources.site.light_count);
        let telling = news.1 > 0.0 && !news.0.is_empty();
        let keys = ["W A S D  WALK    SHIFT  RUN    CLICK  LOOK ROUND WITH THE MOUSE    HOLD  PULL WHAT IS THERE", "Z  TAKE BACK    F  A LAMP    N  NEXT WORLD    T  BE SHOWN ROUND    H  THIS LINE    Q  LEAVE"];
        let start = [if r.taxi.is_some() { format!("LIGHT THE {} LANTERNS    FOLLOW THE TAXI", sources.site.light_count) } else { format!("LIGHT THE {} LANTERNS    GO TO THE BELL", sources.site.light_count) }, "W A S D  WALK    MOUSE  LOOK    N  NEXT WORLD    H  ALL KEYS".into()];
        // The keys for the first seconds and when H is pressed; then one small line, which says how far one is.
        let thumbs = hands.fingers; let shows_keys = told_for < if helped { 10.0 } else { 20.0 } && strode < 2.5 || thumbs && told_for < 10.0; if !shows_keys { helped = false; } let count = sources.site.light_count; let burning = lit[at_world].count_ones();
        let small = format!("{}{burning} OF {count} LANTERNS{}", if thumbs { "" } else { "H  KEYS    " }, if lamp { "    LAMP" } else { "" });
        let first = if r.taxi.is_some() { "FOLLOW THE TAXI, LIGHT THE LANTERNS".to_string() } else { format!("GO TO THE {count} LANTERNS, LIGHT THEM") }; // three lines are enough for a narrow screen
        let mut together: Vec<&str> = news.0.iter().filter(|_| telling).map(|s| s.as_str()).collect(); let opens = shows_keys && !thumbs && (helped || !telling); let first_pull = if wish.as_ref().is_some_and(|w| w.since.elapsed().as_secs_f32() > 0.1) { COMES.to_string() } else { hint(WORLDS[at_world].0, thumbs) };
        if !pulled && !helped && (burning == 0 || !telling) { together = vec![&first_pull]; if told_for > 25.0 && burning == 0 && !thumbs { together.push(&start[1]); } } else if opens { together = if helped { keys.to_vec() } else { start.iter().map(|s| s.as_str()).collect() }; } else if shows_keys && burning == 0 && !telling { together = vec![&first, "THUMBS  LEFT WALKS, RIGHT LOOKS", "OR TAP WHERE YOU WANT TO GO"]; }
        // Who has looked for long is shown where: a small sign over the lantern, or at the picture's side toward it. The bell alone doesn't help who has no sound.
        sought += if pulled && hands.used && tour.is_none() && !alone { dt } else { 0.0 }; leaves -= dt;
        let mark = speaker.sound.call.or(sources.site.gate.filter(|_| gates).map(|(_, g)| [g.at[0], g.at[1], g.at[2]])).filter(|_| sought > 1.5 && tour.is_none()).map(|p| {
            let v: V3 = [p[0] - me.eye[0], p[1] + 0.75 - me.eye[1], p[2] - me.eye[2]]; let [x, y, z] = [0, 1, 2].map(|a| (0..3).map(|i| v[i] * camera.axes[a][i]).sum::<f32>());
            let (s, much) = (if hands.fingers { hands.scale.max(0.5) } else { (shown[1] as f32 / 600.0).max(1.0) }, ((sought - 1.5) / 1.0).min(1.0) * (0.85 + 0.15 * (sought * 3.0).sin())); let far = v[0].hypot(v[2]) as u32; let [w, h] = shown.map(|s| s as f32); let at = [x / z / camera.half[0], y / z / camera.half[1]];
            if z > 0.1 && at[0].abs() < 0.92 && at[1].abs() < 0.8 { crate::words::Mark { at: [(at[0] * 0.5 + 0.5) * w, (0.5 - at[1] * 0.5) * h - 8.0 * s], to: [0.0, 1.0], size: 10.0 * s, much, far } }
            else { let side = x.signum(); crate::words::Mark { at: [w * 0.5 + side * (w * 0.5 - 40.0 * s), h * 0.45], to: [side, 0.0], size: 15.0 * s, much, far } }
        });
        let coming = match &beyond { Some(b) if Some(b.world) == sources.site.gate.map(|g| g.0) => format!("{}    {} OF 100", if going { "ON TO THE NEXT WORLD" } else { "THE NEXT WORLD IS BEING MADE" }, (b.r.world.part() * 100.0) as u32), _ => "ONE MOMENT    THE NEXT WORLD IS STILL BEING MADE".into() };
        let pulse = 0.8 + 0.2 * (started.elapsed().as_secs_f32() * 4.0).sin();
        let (lines, much, big): (&[&str], f32, f32) = if leaves > 0.0 { (&["LEAVE    TAP IT ONCE MORE"], 1.0, 0.8) } else if going || (closed && !barred) { (&[&coming], pulse, 1.1) } else if barred && near && !telling { (&[&burn], pulse, 0.8) }
            else if !together.is_empty() { (&together, 1.0, if opens { 0.85 } else { 1.6 }) } else { (&[&small], 1.0, 1.24) }; let big = if !thumbs { big } else if !pulled && !helped && together.first() == Some(&first_pull.as_str()) { HINT } else { 1.0 };
        // What lies before one can be taken, and says so by its number.
        let looks = held.is_none() && wish.is_none() && tour.is_none() && !alone && r.hold.is_some(); let seen = if looks { r.look(me.eye, way) } else { None };
        points = (points + if seen.is_some() { dt * 3.0 } else { -dt * 5.0 }).clamp(0.0, 1.0); if let Some((name, number)) = seen { words.point = Some((aim, name, number, points)); } else if points == 0.0 || held.is_some() { words.point = None; } else if let Some(p) = &mut words.point { p.3 = points; }
        // A hand that has pressed is seen at once, and where it pulls to.
        if let Some(w) = wish.as_ref() { let late = w.since.elapsed().as_secs_f32(); words.point = Some((w.at(one), String::new(), String::new(), 0.75 + 0.25 * (late * 9.0).cos())); points = 1.0; }
        // What a hand that moves is drawn in is made while none does.
        if let (true, None, None, true) = (r.hold.is_some(), &held, &wish, hauled.elapsed().as_secs_f32() > 0.5) { r.prepare(halved(shown, scale), shown); }
        if let Some(held) = &held { words.holds(&queue, shown, held, hands.scale.max(0.5)); } else { words.say(&queue, shown, lines, much, big, thumbs.then_some(hands.scale.max(0.5)), hands.thumb().map(|t| [t.from, t.now]), mark); }
        let mut two = false;
        if apart.is_none() { two = gate.draw(&device, &queue, &mut r, beyond.as_mut(), &camera, &view, Some(&words), drawn, shown); } else {
            r.draw(&camera, None, drawn, shown);
            let mut e = device.create_command_encoder(&Default::default());
            e.begin_render_pass(&RenderPassDescriptor { color_attachments: &[Some(RenderPassColorAttachment { view: &view, depth_slice: None, resolve_target: None, ops: Operations { load: LoadOp::Clear(Color::BLACK), store: StoreOp::Store } })], ..Default::default() });
            queue.submit([e.finish()]);
        }
        for i in 0..3 { spent[i] += r.spent[i]; }
        if let Some(still) = &still { still.draw(&device, &queue, &view, (veil / 0.6).clamp(0.0, 0.999) as f64, Some(&words)); }
        let presenting = Instant::now();
        queue.present(texture); crate::ahead::DRAWN.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        spent[3] += presenting.elapsed().as_secs_f32() * 1000.0;
        busy += working.elapsed().as_secs_f32();
        frames += 1;
        slowest = slowest.max(dt);
        taken.push(dt); if taken.len() > 1200 { taken.drain(..600); }
        // The world is made as fast as leaves a picture every twentieth of a second, or while a small one stands in, hardly fewer than there were; and where drawing alone takes longer, it still goes on by a good part (8192 blocks: 2 ms of an RTX 5070).
        if !r.world.ready() && !going { let (slowest, least) = if r.stands_in { ((usual * 1.25).clamp(0.022, 0.05), 3072) } else { (0.05, 8192) }; r.world.pace = if dt < slowest { r.world.pace * 5 / 4 } else { r.world.pace * 3 / 4 }.clamp(least, 65535); }
        if r.world.ready() && told.is_none() { let t = started.elapsed().as_secs_f32(); told = Some(t); println!("the world after {t:.2} s: {:?}", r.made()); frames = 0; taken.clear(); since = Instant::now(); slowest = 0.0; busy = 0.0; }
        // Once a second: how long the card takes for a frame decides how much it is asked to draw.
        let seconds = since.elapsed().as_secs_f32();
        let clock = features.contains(Features::TIMESTAMP_QUERY); let mut told_card = None;
        if clock { if r.measuring { r.measuring = false; r.ask_times(); } else if r.asks_times() { told_card = r.told_times(); } else if r.world.standing() && seconds > 1.0 && held.is_none() && wish.is_none() { r.measuring = true; } }
        else if r.world.standing() && held.is_none() && wish.is_none() && asked_card.elapsed().as_secs_f32() > pause { // a card without one is waited for, ever more seldom as long as nothing changes
            r.did += "waits for the card, "; let _ = device.poll(PollType::wait_indefinitely()); let start = Instant::now();
            if let CurrentSurfaceTexture::Success(texture) = surface.get_current_texture() {
                let view = texture.texture.create_view(&Default::default());
                if apart.is_some() { r.draw(&camera, None, drawn, shown); } else { gate.draw(&device, &queue, &mut r, beyond.as_mut(), &camera, &view, Some(&words), drawn, shown); }
                queue.present(texture); let _ = device.poll(PollType::wait_indefinitely()); card = start.elapsed().as_secs_f32() * 1000.0;
            }
            asked_card = Instant::now(); pause = (pause * 2.0).min(30.0); told_card = Some((vec![], [0; 2]));
        }
        if let Some((times, [eye, sun_drawn])) = told_card { let before = (scale, r.less);
            let mut sorted = taken.clone(); sorted.sort_by(f32::total_cmp); let part = |k: usize| sorted.get(sorted.len() * k / 100).map_or(0.0, |t| t * 1000.0);
            let rate = frames as f32 / seconds; let times: Vec<_> = times.into_iter().map(|(n, t)| (n, t * slow)).collect(); if !clock { card *= slow; }
            let stages = times.iter().map(|(n, t)| format!("{n} {t:.2}")).collect::<Vec<_>>().join(", ");
            let _ = std::fs::write(format!("{folder}/numbers"), format!("{} by {} from {} by {}: {rate:.1} frames a second, the slowest {:.1} ms; of the last {} half took {:.1} ms at most, 95 of a hundred {:.1}; {:.2} ms of the processor a frame ({}); one alone from asking to done {card:.1} ms\n\
                on the card {:.2} ms: {stages}\n{eye} triangles drawn for the eye and {sun_drawn} for the sun, of {} in the world, {} MB on the card{}{}; {} of 4 left out\nat {:?} yaw {:.3} pitch {:.3} sun {sun:.2} {sun_high:.2}\n",
                shown[0], shown[1], drawn[0], drawn[1], slowest * 1000.0, sorted.len(), part(50), part(95), busy * 1000.0 / frames as f32, ["numbers", "commands", "submit", "present"].iter().zip(spent).map(|(n, t)| format!("{n} {:.2}", t / frames as f32)).collect::<Vec<_>>().join(", "), times.iter().map(|t| t.1).sum::<f32>(), r.made().triangles, r.bytes / 1_000_000 + beyond.as_ref().map_or(0, |b| b.r.bytes / 1_000_000), if two { "; the times are this world's, the one behind the gate is drawn too" } else { "" }, if told.is_none() { "; the world still grows finer" } else { "" }, r.less, me.eye, me.yaw, me.pitch));
            if fixed.is_none() && told.is_some() {
                // What a point costs, and what has to be paid whatever the size: as many points as are drawn in what is left of 13 ms.
                let least = if limits.max_storage_buffer_binding_size as u64 >= 1 << 30 && r.less < 3 { 2 } else { 0 }; // half of what is shown, at least, on a card that is no phone's and not slow
                let steps = [0.33f32, 0.4, 0.5, 0.58, 0.67, 0.75, 0.85, 1.0];
                let at = steps.iter().position(|s| *s >= scale - 0.01).unwrap_or(4);
                // The card's own time where it tells it: the time until a picture is done has the browser's and the screen's waiting in it.
                let cost: f32 = times.iter().map(|t| t.1).sum();
                let points: f32 = times.iter().filter(|(n, _)| matches!(*n, "shade" | "again")).map(|t| t.1).sum();
                costs.push([points / (scale * scale), cost - points]); if costs.len() > 3 { costs.remove(0); } let eased = [0, 1].map(|k| costs.iter().map(|c| c[k]).fold(f32::MAX, f32::min)); // the least of three: another program between two stamps is no cost of ours
                if cost > 0.0 { let best = ((13.0 - eased[1]).max(4.0) / eased[0].max(0.05)).sqrt(); if best < scale * 0.94 && at > least { scale = steps[at - 1]; } else if at < 7 && best > steps[at + 1] * 1.08 { scale = steps[at + 1]; } }
                else if card > 15.0 { if at > least { scale = steps[at - 1]; } else { r.less = (r.less + 1).min(4); } } else if card < 7.0 && rate > 45.0 { if r.less > 0 { r.less -= 1; } else if at < 7 { scale = steps[at + 1]; } }
                // What costs the same at every size is brought down first: fewer rays for the light, coarser triangles, shadows by turns. Up again only where there is much room, or it would go to and fro.
                if cost > 0.0 && costs.len() == 3 { let to = if eased[1] > 7.0 { (r.less + 1).min(4) } else if eased[1] < 2.6 { r.less.saturating_sub(1) } else { r.less }; if to != r.less { r.less = to; costs.clear(); } }
                r.lod_pixels = (1.3 * 0.67 / scale).max(1.0); if let Some(b) = &mut beyond { b.r.less = r.less; }
            }
            if before != (scale, r.less) { pause = 1.0; }
            frames = 0; slowest = 0.0; busy = 0.0; spent = [0.0; 4]; since = Instant::now();
        }
        // The canyon's own sources, when one was saved.
        if look_at.elapsed().as_secs_f32() > 0.3 {
            look_at = Instant::now();
            if sources.changed() {
                let new = Sources::read(&folder, WORLDS[at_world].0);
                if r.hold.as_mut().is_some_and(|h| h.grip.is_none() && h.laws.take(&new.laws)) { sources.seen(); r.obey(me.eye); r.let_go(); path.clear(); println!("its numbers from {folder}"); continue; }
                match r.try_sources(&new) {
                    Ok(()) => { println!("made again from {folder}"); path.clear(); told = None; let _ = std::fs::write(format!("{folder}/errors"), ""); }
                    Err(error) => { let _ = std::fs::write(format!("{folder}/errors"), format!("{error}\n")); }
                }
                sources = new;
            }
        }
    }
}
