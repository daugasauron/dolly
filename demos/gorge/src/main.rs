//! gorge: six worlds made and drawn by the graphics card, to walk through.
#[cfg(target_arch = "wasm64")]
mod ahead;
mod gate;
mod guide;
mod maths;
#[cfg(target_arch = "wasm64")]
mod page;
mod render;
mod sound;
mod pigeons;
mod taxi;
mod train;
mod things;
#[cfg(not(target_arch = "wasm64"))]
mod still;
mod walk;
mod words;
mod world;

fn main() {
    #[cfg(target_arch = "wasm64")]
    match std::env::args().skip(1).collect::<Vec<_>>().split_first() { Some((what, rest)) if what == "ahead" => { ahead::run(rest); } _ => page::run() }
    #[cfg(not(target_arch = "wasm64"))]
    still::run(&std::env::args().skip(1).collect::<Vec<_>>());
}
