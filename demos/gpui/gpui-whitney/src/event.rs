//! A window's records as events with GPUI's names for keys.

use crate::ffi::Record;
use std::time::{Duration, Instant};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Modifiers {
    pub shift: bool,
    pub control: bool,
    pub alt: bool,
    pub platform: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Button {
    Left,
    Middle,
    Right,
    Back,
    Forward,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    /// `key` as GPUI's keystrokes name it ("a", "enter", "left"); `text` what it types, if anything.
    KeyDown { key: String, text: Option<String>, modifiers: Modifiers, repeat: bool },
    KeyUp { key: String, modifiers: Modifiers },
    /// A modifier went down or up.
    Modifiers(Modifiers),
    /// Composed or pasted text.
    Text(String),
    Focus(bool),
    PointerMove { x: f32, y: f32, pressed: Option<Button>, modifiers: Modifiers },
    PointerDown { x: f32, y: f32, button: Button, clicks: usize, modifiers: Modifiers },
    PointerUp { x: f32, y: f32, button: Button, clicks: usize, modifiers: Modifiers },
    /// In pixels, or lines where `lines`; the content moves down and right for positive deltas.
    Scroll { x: f32, y: f32, dx: f32, dy: f32, lines: bool, modifiers: Modifiers },
    /// The size to take, in pixels, and the screen's scale where it is known.
    Resize { width: i32, height: i32, scale: Option<f32> },
    /// The last damage is shown: the next frame's time.
    Frame,
    Shown(bool),
    Close,
}

const KEY: u32 = 1;
const TEXT: u32 = 2;
const FOCUS: u32 = 4;
const POINTER: u32 = 6;
const SCROLL: u32 = 7;
const DROPPED: u32 = 11;
const RESIZE: u32 = 12;
const CLOSE: u32 = 64;
const FRAME: u32 = 65;
const SHOWN: u32 = 67;

const DOUBLE_CLICK: Duration = Duration::from_millis(400);
const DOUBLE_CLICK_DISTANCE: f32 = 4.0;

/// What records leave unsaid: where the pointer is, what it holds, which click this is.
#[derive(Default)]
pub struct Decoder {
    x: f32,
    y: f32,
    pressed: Option<Button>,
    click: Option<(Instant, Button, f32, f32, usize)>,
    modifiers: Modifiers,
}

impl Decoder {
    pub(crate) fn decode(&mut self, record: &Record, events: &mut Vec<Event>) {
        let modifiers = Modifiers {
            shift: record.modifiers & 1 != 0,
            control: record.modifiers & 2 != 0,
            alt: record.modifiers & 4 != 0,
            platform: record.modifiers & 8 != 0,
        };
        let key_end = record.key_length as usize;
        let code_end = key_end + record.code_length as usize;
        let text_end = code_end + record.text_length as usize;
        let part = |range: std::ops::Range<usize>| {
            record.data.get(range).map(String::from_utf8_lossy).unwrap_or_default().into_owned()
        };
        match record.kind {
            KEY => {
                let (key, code) = (part(0..key_end), part(key_end..code_end));
                let pressed = record.action != 0;
                if let "Shift" | "Control" | "Alt" | "Meta" | "AltGraph" | "CapsLock" = key.as_str() {
                    // The record says what is held after it, or before it: the key itself settles it.
                    let mut held = modifiers;
                    match key.as_str() {
                        "Shift" => held.shift = pressed,
                        "Control" => held.control = pressed,
                        "Alt" => held.alt = pressed,
                        "Meta" => held.platform = pressed,
                        _ => {}
                    }
                    self.hold(held, events);
                    return;
                }
                self.hold(modifiers, events);
                let Some(name) = key_name(&key, &code) else { return };
                // GPUI's convention: a symbol's own name says its shift.
                let symbol = typed(&key) && key != " " && key.to_lowercase() == key.to_uppercase();
                let modifiers = Modifiers { shift: modifiers.shift && !symbol, ..modifiers };
                if pressed {
                    let text = (typed(&key) && !modifiers.control && !modifiers.platform).then(|| key.clone());
                    events.push(Event::KeyDown { key: name, text, modifiers, repeat: record.action == 2 });
                } else {
                    events.push(Event::KeyUp { key: name, modifiers });
                }
            }
            TEXT => events.push(Event::Text(part(code_end..text_end))),
            FOCUS => {
                if record.action == 0 {
                    self.release(events);
                }
                events.push(Event::Focus(record.action != 0));
            }
            POINTER => {
                (self.x, self.y) = (record.x as f32, record.y as f32);
                let (x, y) = (self.x, self.y);
                self.modifiers = modifiers;
                // A browser's number: primary, middle, secondary, back, forward.
                let button = match record.flags >> 8 {
                    1 => Button::Middle,
                    2 => Button::Right,
                    3 => Button::Back,
                    4 => Button::Forward,
                    _ => Button::Left,
                };
                match record.action {
                    0 => {
                        self.pressed = None;
                        let clicks = self.click.map_or(1, |click| click.4);
                        events.push(Event::PointerUp { x, y, button, clicks, modifiers });
                    }
                    1 => {
                        let now = Instant::now();
                        let clicks = match self.click {
                            Some((when, last, at_x, at_y, clicks))
                                if last == button
                                    && now - when < DOUBLE_CLICK
                                    && (x - at_x).abs().max((y - at_y).abs()) < DOUBLE_CLICK_DISTANCE => clicks + 1,
                            _ => 1,
                        };
                        self.click = Some((now, button, x, y, clicks));
                        self.pressed = Some(button);
                        events.push(Event::PointerDown { x, y, button, clicks, modifiers });
                    }
                    _ => events.push(Event::PointerMove { x, y, pressed: self.pressed, modifiers }),
                }
            }
            SCROLL => {
                // Thousandths of a pixel, a line or a page, down and right positive.
                let page = record.action == 2;
                let per = if page { 1000.0 / 20.0 } else { 1000.0 };
                let (dx, dy) = (-record.x as f32 / per, -record.y as f32 / per);
                events.push(Event::Scroll { x: self.x, y: self.y, dx, dy, lines: record.action != 0, modifiers });
            }
            DROPPED => self.release(events),
            RESIZE if record.x > 0 && record.y > 0 => events.push(Event::Resize {
                width: record.x,
                height: record.y,
                scale: (record.a > 0).then(|| record.a as f32 / 1000.0),
            }),
            CLOSE => events.push(Event::Close),
            FRAME => events.push(Event::Frame),
            SHOWN => events.push(Event::Shown(record.action != 0)),
            _ => {}
        }
    }

    fn hold(&mut self, modifiers: Modifiers, events: &mut Vec<Event>) {
        if self.modifiers != modifiers {
            self.modifiers = modifiers;
            events.push(Event::Modifiers(modifiers));
        }
    }

    /// What was held is no longer: its release went elsewhere, or was lost.
    fn release(&mut self, events: &mut Vec<Event>) {
        self.hold(Modifiers::default(), events);
        if let Some(button) = self.pressed.take() {
            events.push(Event::PointerUp { x: self.x, y: self.y, button, clicks: 1, modifiers: self.modifiers });
        }
    }
}

/// Whether a browser's key is the text it types rather than a name (Enter, F1, ArrowUp).
fn typed(key: &str) -> bool {
    let mut characters = key.chars();
    match (characters.next(), characters.next()) {
        (Some(only), None) => !only.is_control(),
        (Some(_), Some(_)) => !key.bytes().all(|byte| byte.is_ascii_alphanumeric()),
        _ => false,
    }
}

/// GPUI's name for a browser's key; the key's place names a letter typed with a modifier or on a
/// layout without Latin ones, so that its shortcuts work.
fn key_name(key: &str, code: &str) -> Option<String> {
    let named = match key {
        "Enter" => "enter",
        "Backspace" => "backspace",
        "Tab" => "tab",
        "Escape" => "escape",
        "Delete" => "delete",
        "Insert" => "insert",
        "Home" => "home",
        "End" => "end",
        "PageUp" => "pageup",
        "PageDown" => "pagedown",
        "ArrowLeft" => "left",
        "ArrowRight" => "right",
        "ArrowUp" => "up",
        "ArrowDown" => "down",
        "ContextMenu" => "menu",
        "BrowserBack" => "back",
        "BrowserForward" => "forward",
        " " => "space",
        _ => "",
    };
    if !named.is_empty() {
        return Some(named.into());
    }
    if key.len() > 1 && key.starts_with('F') && key[1..].bytes().all(|byte| byte.is_ascii_digit()) {
        return Some(key.to_ascii_lowercase());
    }
    if key.is_ascii() && typed(key) {
        return Some(key.to_ascii_lowercase());
    }
    let place = code.strip_prefix("Key").or_else(|| code.strip_prefix("Digit"));
    place.map(str::to_ascii_lowercase).or_else(|| typed(key).then(|| key.to_lowercase()))
}
