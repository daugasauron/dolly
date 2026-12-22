//! What a GPUI platform on Dolly's whitney needs, whatever GPUI's version: whitney's window and its
//! records (`window`, `event`), an atlas of tiles in whitney's images (`atlas`), GPUI's primitives
//! drawn as whitney's fills and textured triangles over a frame's damage (`canvas`), and the
//! main thread's queue, workers and timers (`scheduler`).
//!
//! GPUI's own types stay out: a version's adapter (demos/gpui/gpui-0.2.2) turns them into these.

pub mod atlas;
pub mod canvas;
pub mod event;
mod ffi;
pub mod scheduler;
mod shapes;
pub mod window;
