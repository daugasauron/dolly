//! whitney.h.

use std::ffi::{c_char, c_int, c_long};

#[repr(C)]
pub struct Handle {
    _private: [u8; 0],
}

/// whitney_vertex.
#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Vertex {
    pub x: f32,
    pub y: f32,
    pub u: f32,
    pub v: f32,
    pub colour: u32,
}

/// whitney_record: aretha@0's 128 bytes.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Record {
    pub kind: u32,
    pub action: u32,
    pub modifiers: u32,
    pub flags: u32,
    pub x: i32,
    pub y: i32,
    pub a: u32,
    pub b: u32,
    pub key_length: u16,
    pub code_length: u16,
    pub text_length: u16,
    pub zero: u16,
    pub data: [u8; 88],
}

const _: () = assert!(size_of::<Record>() == 128);

#[link(name = "whitney")]
extern "C" {
    pub fn whitney_open(title: *const c_char, width: i32, height: i32) -> *mut Handle;
    pub fn whitney_close(window: *mut Handle);
    pub fn whitney_fd(window: *const Handle) -> i32;
    pub fn whitney_width(window: *const Handle) -> i32;
    pub fn whitney_height(window: *const Handle) -> i32;
    pub fn whitney_read(window: *mut Handle, records: *mut Record, capacity: i32) -> i32;
    pub fn whitney_resize(window: *mut Handle, width: i32, height: i32) -> i32;
    pub fn whitney_command(window: *mut Handle, line: *const c_char) -> i32;
    pub fn whitney_image(window: *mut Handle, width: i32, height: i32) -> i32;
    pub fn whitney_image_release(window: *mut Handle, image: i32) -> i32;
    pub fn whitney_image_rows(window: *mut Handle, image: i32, top: i32, rows: i32, pixels: *const u32) -> i32;
    pub fn whitney_clip_read(text: *mut c_char, capacity: usize) -> c_long;
    pub fn whitney_clip_write(text: *const c_char, length: usize) -> c_int;
    pub fn whitney_fill(window: *mut Handle, x: i32, y: i32, width: i32, height: i32, colour: u32);
    pub fn whitney_triangles(
        window: *mut Handle,
        vertices: *const Vertex,
        indices: *const u32,
        count: i32,
        texture: i32,
        clip_x: i32,
        clip_y: i32,
        clip_width: i32,
        clip_height: i32,
    );
    pub fn whitney_present(window: *mut Handle, x: i32, y: i32, width: i32, height: i32) -> i32;
}
