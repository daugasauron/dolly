//! The next world's programs, made while one still walks in this one. The card's compiler takes seconds over them; a thread with a way to the card of its own waits for it, and the browser
//! has them then when the world is made. Where the browser's side takes one request after another, this world would stand still meanwhile: that is tried with a small program first, and left be.
use crate::render::{Opening, Renderer, Settings, Sources};
use std::sync::atomic::{AtomicU32, Ordering::Relaxed};
use std::sync::{mpsc, Arc};
use std::time::Instant;
use wgpu::*;

pub static DRAWN: AtomicU32 = AtomicU32::new(0); // pictures of the world one walks in
const MAKING: u32 = 0; const MADE: u32 = 1;
pub struct Ahead { pub world: usize, state: Arc<AtomicU32>, _lives: mpsc::Sender<()> }
impl Ahead {
    pub fn begin(world: usize, name: &'static str, sources: Sources, settings: Settings, format: TextureFormat, limits: Limits, shown: [u32; 2]) -> Ahead {
        let (state, (lives, ends)) = (Arc::new(AtomicU32::new(MAKING)), mpsc::channel::<()>());
        let told = state.clone();
        std::thread::spawn(move || {
            let kept = make(name, &sources, settings, format, limits, shown);
            told.store(MADE, Relaxed);
            let _ = ends.recv(); // the browser hands on what somebody still holds
            drop(kept);
        });
        Ahead { world, state, _lives: lives }
    }
    /// Whether there is nothing more to wait for.
    pub fn over(&self) -> bool { self.state.load(Relaxed) != MAKING }
}
fn make(name: &str, sources: &Sources, settings: Settings, format: TextureFormat, limits: Limits, shown: [u32; 2]) -> Option<(Opening, Renderer)> {
    let instance = Instance::new(InstanceDescriptor { backends: Backends::BROWSER_WEBGPU, ..InstanceDescriptor::new_without_display_handle() });
    let adapter = pollster::block_on(instance.request_adapter(&RequestAdapterOptions::default())).ok()?;
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_limits: limits, ..Default::default() })).ok()?;
    device.on_uncaptured_error(Arc::new(|error| eprintln!("gorge, ahead: {error}")));
    let (start, before) = (Instant::now(), DRAWN.load(Relaxed));
    let opening = Opening::new(&device, &queue, format, sources, shown); let _ = device.poll(PollType::wait_indefinitely());
    let (took, drawn) = (start.elapsed().as_secs_f32(), DRAWN.load(Relaxed) - before);
    if took > 0.12 && drawn < 2 { println!("{name}'s programs wait for the gate: this world stood still for {took:.2} s over a small one"); return None; }
    let mut r = Renderer::new(device.clone(), queue, format, settings.empty(), sources, false); r.fit([64; 2], [64; 2]);
    let _ = device.poll(PollType::wait_indefinitely());
    println!("{name}'s programs are made ahead, in {:.2} s and {} MB; {} pictures of this world meanwhile", start.elapsed().as_secs_f32(), r.bytes / 1_000_000, DRAWN.load(Relaxed) - before);
    Some((opening, r))
}
