//! gorge: a canyon made and drawn by the graphics card.
#[cfg(target_arch = "wasm64")]
mod ahead;
#[allow(dead_code)]
mod door;
mod gate;
mod hold;
mod laws;
mod maths;
#[cfg(target_arch = "wasm64")]
mod page;
mod render;
mod sound;
mod pigeons;
mod taxi;
mod train;
#[cfg_attr(not(target_arch = "wasm64"), allow(dead_code))]
mod wish;
mod things;
#[cfg(not(target_arch = "wasm64"))]
mod still;
mod words;
mod world;

fn main() {
    #[cfg(target_arch = "wasm64")]
    match std::env::var("DOLLY_WINDOWS") {
        Ok(windows) => door::run(&windows).unwrap_or_else(|error| { eprintln!("gorge: {error}"); std::process::exit(1) }),
        Err(_) => page::run(),
    }
    #[cfg(not(target_arch = "wasm64"))]
    still::run(&std::env::args().skip(1).collect::<Vec<_>>());
}
