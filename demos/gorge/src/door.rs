//! A door into the canyon that hangs in another program's room: the canyon as the room's eye sees it through the door.
use crate::render::{Camera, Renderer};
use crate::world::{World, V3};

/// The eye as shakira tells it (demos/shakira/README.md), 32 numbers in the door's own pixels from its middle.
pub type Told = [f32; 32];

/// Where the door's middle is in the canyon, which way one goes through it, and its pixels to a metre.
pub struct Door { pub at: V3, pub yaw: f32, pub metre: f32 }

impl Door {
    /// The door before the temple, the canyon's ground at the room's floor.
    pub fn stand(world: &World, told: &Told) -> Door {
        let (x, z, metre) = (-1.0, 104.5, told[14].max(1.0));
        Door { at: [x, world.floor([x, 1.2, z]) - told[12] / metre, z], yaw: 0.03, metre }
    }
    /// A direction in the room's axes (x right, y up, z out of the door's face) in the canyon's, whose z is ahead.
    fn turned(&self, v: &[f32]) -> V3 {
        let (sin, cos) = self.yaw.sin_cos();
        [cos * v[0] - sin * v[2], v[1], -sin * v[0] - cos * v[2]]
    }
    fn told(&self, at: V3) -> V3 {
        let (sin, cos) = self.yaw.sin_cos();
        let d: V3 = std::array::from_fn(|i| (at[i] - self.at[i]) * self.metre);
        [cos * d[0] - sin * d[2], d[1], -sin * d[0] - cos * d[2]]
    }
    pub fn camera(&self, told: &Told, sun: V3, time: f32) -> Camera {
        let from = self.turned(&told[0..3]);
        Camera { eye: std::array::from_fn(|i| self.at[i] + from[i] / self.metre), axes: [self.turned(&told[16..19]), self.turned(&told[20..23]), self.turned(&told[24..27]).map(|v| -v)],
            half: [told[19] / told[27] * 0.5, told[23] / told[27] * 0.5], sun, time, gate: crate::render::NO_GATE }
    }
    /// Where a window can hang on the rock: its middle, right, up, half its width and height, in the door's axes and pixels.
    pub fn walls(&self, world: &World) -> Vec<[f32; 11]> {
        let mut walls = vec![];
        for z in [109.0, 113.0, 117.0, 121.0] { for side in [1.0f32, -1.0] {
            let mut p: V3 = [0.0, 3.0, z]; // over the boulders
            while p[0].abs() < 20.0 && world.away(p) > 0.05 { p[0] += side * 0.1; }
            let e = 0.8;
            let slope = [world.away([p[0] + e, p[1], p[2]]) - world.away([p[0] - e, p[1], p[2]]), world.away([p[0], p[1], p[2] + e]) - world.away([p[0], p[1], p[2] - e])];
            let long = slope[0].hypot(slope[1]).max(1e-4);
            let face = [slope[0] / long, slope[1] / long]; // out of the rock, level
            p = [p[0] + face[0] * 0.9, world.floor([p[0] + face[0], 1.2, z]).max(-0.1) + 1.9, p[2] + face[1] * 0.9];
            let right = [-face[1], 0.0, face[0]]; // seen from before it
            let (sin, cos) = self.yaw.sin_cos();
            let r = [cos * right[0] - sin * right[2], 0.0, -sin * right[0] - cos * right[2]];
            let c = self.told(p);
            walls.push([c[0], c[1], c[2], r[0], r[1], r[2], 0.0, 1.0, 0.0, 1.3 * self.metre, 0.8 * self.metre]);
        } }
        walls
    }
}

/// The canyon drawn for EYE into what the renderer hands over.
pub fn draw(r: &mut Renderer, door: Option<&Door>, told: &Told, scale: f32, sun: V3, time: f32) {
    let shown = [told[19] as u32, told[23] as u32];
    let door = door.map_or_else(|| Camera::standing([0.0, 1.6, 60.0], 0.0, 0.0, 1.35, shown, sun, time), |d| d.camera(told, sun, time));
    r.draw(&door, None, shown.map(|s| ((s as f32 * scale) as u32).max(16)), shown);
}

#[cfg(target_arch = "wasm64")]
pub use window::run;

#[cfg(target_arch = "wasm64")]
mod window {
    use super::*;
    use crate::render::{Settings, Sources};
    use std::io::{Read, Write};
    use std::os::{fd::AsRawFd, unix::fs::{FileExt, OpenOptionsExt}};
    use wgpu::*;

    #[repr(C)]
    struct Poll { fd: i32, events: i16, back: i16 }
    extern "C" { fn poll(fds: *mut Poll, count: u64, milliseconds: i32) -> i32; }
    const NONBLOCK: i32 = 0o4000;

    /// A window of `/dev/win` that is a door: its surface the picture and its depth at the screen's size.
    pub fn run(windows: &str) -> std::io::Result<()> {
        let mut ctl = std::fs::OpenOptions::new().read(true).write(true).open(format!("{windows}/new"))?;
        ctl.write_all(b"title The gorge\n")?;
        ctl.write_all(b"size 1280 720\n")?;
        let mut line = [0u8; 512];
        let n = ctl.read(&mut line)?;
        let id = String::from_utf8_lossy(&line[..n]).split_whitespace().next().unwrap_or("0").to_string();
        let mut events = std::fs::OpenOptions::new().read(true).custom_flags(NONBLOCK).open(format!("{windows}/{id}/events"))?;
        let room = format!("/tmp/shakira/window/{id}");
        std::fs::create_dir_all(&room)?;
        std::fs::write(format!("{room}/kind"), "door\n")?;

        let instance = Instance::new(InstanceDescriptor { backends: Backends::BROWSER_WEBGPU, ..InstanceDescriptor::new_without_display_handle() });
        let adapter = pollster::block_on(instance.request_adapter(&Default::default())).map_err(std::io::Error::other)?;
        let limits = adapter.limits();
        let (device, queue) = pollster::block_on(adapter.request_device(&DeviceDescriptor { required_limits: limits.clone(), ..Default::default() })).map_err(std::io::Error::other)?;
        let mut r = Renderer::new(device, queue, TextureFormat::Rgba8Unorm, Settings::of(&limits, false), &Sources::read(&std::env::var("GORGE").unwrap_or("/home/dolly/gorge".into()), "canyon"), false);
        let scale = std::env::var("GORGE_SCALE").ok().and_then(|v| v.parse().ok()).unwrap_or(0.67f32);
        let high = 0.95f32; let turn = 2.6f32;
        let sun = [turn.sin() * high.cos(), high.sin(), turn.cos() * high.cos()];
        let started = std::time::Instant::now();
        let (mut size, mut door, mut told, mut record) = ([0u32; 2], None::<Door>, [0f32; 32], [0u8; 128]);
        loop {
            if let Ok(file) = std::fs::File::open(format!("{room}/eye")) {
                let mut bytes = [0u8; 128];
                if file.read_at(&mut bytes, 0).unwrap_or(0) == 128 { told = bytemuck::cast(bytes); }
            }
            if told[19] < 16.0 || told[27] < 1.0 { std::thread::sleep(std::time::Duration::from_millis(30)); continue; }
            if door.is_none() && r.world.standing() {
                let d = Door::stand(&r.world, &told);
                let walls: String = d.walls(&r.world).iter().map(|w| w.map(|v| format!("{v:.3}")).join(" ") + "\n").collect();
                std::fs::create_dir_all("/tmp/gorge")?;
                std::fs::write("/tmp/gorge/walls", walls)?;
                door = Some(d);
            }
            let now = [told[19] as u32, told[23] as u32];
            let anew = now != size;
            if anew { size = now; r.hand_over(size); writeln!(ctl, "size {} {}", size[0], size[1])?; }
            draw(&mut r, door.as_ref(), &told, scale, sun, started.elapsed().as_secs_f32());
            let handle = r.handed().unwrap().dolly_surface(); // sends the frame's work first
            if anew { writeln!(ctl, "surface {handle}")?; }
            writeln!(ctl, "damage 0 0 {} {}", size[0], size[1])?;
            // The next once this one is shown.
            'wait: loop {
                while events.read(&mut record).unwrap_or(0) == 128 {
                    match u32::from_ne_bytes(record[..4].try_into().unwrap()) { 64 => return Ok(()), 65 => break 'wait, _ => () }
                }
                if unsafe { poll(&mut Poll { fd: events.as_raw_fd(), events: 1, back: 0 }, 1, 100) } == 0 { break; }
            }
        }
    }
}
