//! whitney's window, safely. It belongs to the thread that opened it.

use crate::event::{Decoder, Event};
use crate::ffi::{self, Record, Vertex};
use std::ffi::CString;
use std::io;
use std::os::fd::RawFd;
use std::ptr::NonNull;

pub struct Window {
    handle: NonNull<ffi::Handle>,
    decoder: Decoder,
}

fn c_line(text: &str) -> CString {
    // A title may hold what a line may not.
    CString::new(text.replace(['\0', '\n', '\r'], " ")).unwrap_or_default()
}

impl Window {
    /// A window of `width` by `height` pixels; its manager may answer with another size.
    pub fn open(title: &str, width: i32, height: i32) -> io::Result<Self> {
        // SAFETY: a C string, read during the call.
        let handle = unsafe { ffi::whitney_open(c_line(title).as_ptr(), width.max(1), height.max(1)) };
        let handle = NonNull::new(handle).ok_or_else(|| io::Error::other("whitney: no window (is a manager running?)"))?;
        Ok(Self { handle, decoder: Decoder::default() })
    }

    /// Ready to read when records came.
    pub fn descriptor(&self) -> RawFd {
        // SAFETY: the handle lives as long as self, here and below.
        unsafe { ffi::whitney_fd(self.handle.as_ptr()) }
    }

    /// Its size in pixels.
    pub fn size(&self) -> (i32, i32) {
        unsafe { (ffi::whitney_width(self.handle.as_ptr()), ffi::whitney_height(self.handle.as_ptr())) }
    }

    /// The events that came, without waiting.
    pub fn read(&mut self) -> Vec<Event> {
        let mut events = Vec::new();
        // SAFETY: a record is numbers and bytes: any value is one.
        let mut records: [Record; 64] = unsafe { std::mem::zeroed() };
        loop {
            let count = unsafe { ffi::whitney_read(self.handle.as_ptr(), records.as_mut_ptr(), records.len() as i32) };
            if count <= 0 {
                return events;
            }
            for record in &records[..count as usize] {
                self.decoder.decode(record, &mut events);
            }
        }
    }

    /// Takes a size its manager asked for; the window is black until drawn whole.
    pub fn resize(&mut self, width: i32, height: i32) {
        unsafe { ffi::whitney_resize(self.handle.as_ptr(), width, height) };
    }

    pub fn set_title(&mut self, title: &str) {
        self.command(&format!("title {title}"));
    }

    /// The cursor over the window, by its CSS name.
    pub fn set_cursor(&mut self, name: &str) {
        self.command(&format!("cursor {name}"));
    }

    /// Asks the manager for the whole screen, or not.
    pub fn set_fill(&mut self, fill: bool) {
        self.command(if fill { "fill 1" } else { "fill 0" });
    }

    fn command(&mut self, line: &str) {
        unsafe { ffi::whitney_command(self.handle.as_ptr(), c_line(line).as_ptr()) };
    }

    pub(crate) fn image(&mut self, width: i32, height: i32) -> i32 {
        unsafe { ffi::whitney_image(self.handle.as_ptr(), width, height) }
    }

    pub(crate) fn release_image(&mut self, image: i32) {
        unsafe { ffi::whitney_image_release(self.handle.as_ptr(), image) };
    }

    /// Whole rows of an image of `width` pixels.
    pub(crate) fn write_rows(&mut self, image: i32, width: usize, top: usize, pixels: &[u32]) {
        let rows = pixels.len() / width;
        unsafe { ffi::whitney_image_rows(self.handle.as_ptr(), image, top as i32, rows as i32, pixels.as_ptr()) };
    }

    pub(crate) fn fill(&mut self, x: i32, y: i32, width: i32, height: i32, colour: u32) {
        unsafe { ffi::whitney_fill(self.handle.as_ptr(), x, y, width, height, colour) };
    }

    pub(crate) fn triangles(&mut self, vertices: &[Vertex], indices: &[u32], texture: i32, clip: [i32; 4]) {
        debug_assert!(indices.iter().all(|&i| (i as usize) < vertices.len()));
        let [x, y, width, height] = clip;
        // SAFETY: the canvas makes the indices of these vertices.
        unsafe {
            ffi::whitney_triangles(
                self.handle.as_ptr(), vertices.as_ptr(), indices.as_ptr(), indices.len() as i32, texture, x, y, width, height,
            )
        };
    }

    pub(crate) fn present(&mut self, x: i32, y: i32, width: i32, height: i32) {
        unsafe { ffi::whitney_present(self.handle.as_ptr(), x, y, width, height) };
    }
}

impl Drop for Window {
    fn drop(&mut self) {
        unsafe { ffi::whitney_close(self.handle.as_ptr()) };
    }
}

/// The clipboard holds this much text at most.
pub const CLIPBOARD_BYTES: usize = 262_144;

pub fn read_clipboard() -> Option<String> {
    let mut text = vec![0u8; CLIPBOARD_BYTES];
    // SAFETY: the buffer is as long as said.
    let length = unsafe { ffi::whitney_clip_read(text.as_mut_ptr().cast(), text.len()) };
    text.truncate(usize::try_from(length).ok()?);
    Some(String::from_utf8_lossy(&text).into_owned()).filter(|text| !text.is_empty())
}

/// Fails past `CLIPBOARD_BYTES`, the clipboard as it was.
pub fn write_clipboard(text: &str) -> io::Result<()> {
    // SAFETY: the text is read during the call.
    match unsafe { ffi::whitney_clip_write(text.as_ptr().cast(), text.len()) } {
        0 => Ok(()),
        _ => Err(io::Error::last_os_error()),
    }
}
