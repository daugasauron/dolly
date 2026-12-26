//! The next world's programs, made while one still walks in this one. The card's compiler takes seconds over them; a process of its own, with its own way to the card (each process has one),
//! waits for it, and the browser has them then when the world is made here.
use crate::render::{Opening, Renderer, Settings, Sources, WORLDS};
use std::io::{BufRead, BufReader, Read};
use std::process::{ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::Arc;
use std::time::Instant;
use wgpu::*;

pub struct Ahead { pub world: usize, over: Arc<AtomicBool>, /** The other process ends when this is closed. */ _lives: Option<ChildStdin> }
impl Ahead {
    pub fn begin(world: usize, settings: Settings, format: TextureFormat, shown: [u32; 2]) -> Ahead {
        let over = Arc::new(AtomicBool::new(false)); let told = over.clone(); let name = WORLDS[world].0;
        let args = [name.to_string(), settings.cell.to_string(), settings.part.to_string(), settings.alone.to_string(), (format == TextureFormat::Bgra8Unorm).to_string(), shown[0].to_string(), shown[1].to_string()];
        let child = std::env::current_exe().and_then(|gorge| Command::new(gorge).arg("ahead").args(args).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn());
        let lives = match child {
            Ok(mut child) => {
                let lives = child.stdin.take(); let mut says = BufReader::new(child.stdout.take().expect("its output"));
                std::thread::spawn(move || {
                    let mut line = String::new(); let _ = says.read_line(&mut line); println!("{name}'s programs {}", if line.is_empty() { "were not made ahead" } else { line.trim() });
                    told.store(true, Relaxed); let _ = child.wait();
                });
                lives
            }
            Err(why) => { println!("{name}'s programs were not made ahead: {why}"); over.store(true, Relaxed); None }
        };
        Ahead { world, over, _lives: lives }
    }
    /// Whether there is nothing more to wait for.
    pub fn over(&self) -> bool { self.over.load(Relaxed) }
}
/// The other process: makes what ARGS say, tells it in a line, and holds it until its input ends, for the browser hands on what somebody still holds.
pub fn run(args: &[String]) -> Option<()> {
    let [name, cell, part, alone, bgra, wide, high] = args else { return None };
    let (cell, part): (f32, u32) = (cell.parse().ok()?, part.parse().ok()?); let shown = [wide.parse().ok()?, high.parse().ok()?];
    let instance = Instance::new(InstanceDescriptor { backends: Backends::BROWSER_WEBGPU, ..InstanceDescriptor::new_without_display_handle() });
    let adapter = pollster::block_on(instance.request_adapter(&RequestAdapterOptions::default())).ok()?; let (device, queue, limits) = card(&adapter);
    let mut settings = Settings::of(&limits, false); while (settings.cell, settings.part) != (cell, part) { settings = settings.smaller()?; }
    settings.alone = alone == "true";
    let format = if bgra == "true" { TextureFormat::Bgra8Unorm } else { TextureFormat::Rgba8Unorm }; let sources = Sources::of(WORLDS.iter().position(|w| w.0 == name)?);
    crate::render::spreads(); let start = Instant::now(); let _opening = Opening::new(&device, &queue, format, &sources, shown);
    let mut r = Renderer::new(device.clone(), queue, format, settings.empty(), &sources, device.features().contains(Features::TIMESTAMP_QUERY)); r.fit([64; 2], [64; 2]); let _ = device.poll(PollType::wait_indefinitely());
    println!("are made ahead, in {:.2} s and {} MB", start.elapsed().as_secs_f32(), r.bytes / 1_000_000);
    let _ = std::io::stdin().read_to_end(&mut vec![]); Some(())
}
/// A way to the card with all it can do, or with the least there may be for a test: the same for whoever compiles for another, or the browser would compile again.
pub fn card(adapter: &Adapter) -> (Device, Queue, Limits) {
    let limits = if std::env::var("GORGE_LIMITS").as_deref() == Ok("least") { Limits::default() } else { adapter.limits() };
    let features = adapter.features() & (Features::TIMESTAMP_QUERY | Features::TIMESTAMP_QUERY_INSIDE_ENCODERS);
    let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_features: features, required_limits: limits.clone(), ..Default::default() })).expect("a device");
    (device, queue, limits)
}
