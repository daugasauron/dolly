//! bezel-gpui 0.3.21's platform on Dolly's whitney, in place of bezel-gpui-platform: what differs with
//! GPUI's version. The window, the drawing and the threads are the gpui-whitney crate's (demos/gpui);
//! this file is its types turned into those.

use gpui::{
    Action, ActivityGuard, AnyWindowHandle, AtlasKey, AtlasTextureId, AtlasTextureKind, AtlasTile, BackdropBlur, Background,
    BackgroundExecutor, BackgroundTag, BorderStyle, Bounds, Capslock, ClipboardItem, ColorSpace, ContentMask, Corners,
    CursorStyle, DevicePixels, DispatchEventResult, DummyKeyboardMapper, ForegroundExecutor, GpuSpecs, Hsla,
    KeyDownEvent, KeyUpEvent, Keymap, Keystroke, Menu, MenuItem, Modifiers, ModifiersChangedEvent, MouseButton,
    MouseDownEvent, MouseExitEvent, MouseMoveEvent, MouseUpEvent, NavigationDirection, OwnedMenu, PathPromptOptions,
    Pixels, PlatformAtlas, PlatformDispatcher, PlatformDisplay, PlatformInput, PlatformInputHandler,
    PlatformKeyboardLayout, PlatformKeyboardMapper, PlatformTextSystem, PlatformWindow, Point, PrimitiveBatch, Priority,
    PromptButton, PromptLevel, RequestFrameOptions, Rgba, RunnableVariant, ScaledPixels, Scene, ScrollDelta,
    ScrollWheelEvent, Size, Task, ThermalState, TileId, TouchPhase, TransformationMatrix, WindowAppearance,
    WindowBackgroundAppearance, WindowBounds, WindowControlArea, WindowControls, WindowParams, WindowVisibility, point,
    px, size,
};
pub use gpui::Platform;
use anyhow::{Result, anyhow};
use futures::channel::oneshot;
use gpui_whitney::atlas::{Atlas, Tile};
use gpui_whitney::canvas::{Canvas, Colour, Fill, PathVertex, Quad, Rect, Shadow, ShadowKind};
use gpui_whitney::event::{self, Button, Event};
use gpui_whitney::scheduler::{Job, Scheduler};
use gpui_whitney::window::{self, Window};
use std::borrow::Cow;
use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::rc::Rc;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::{Duration, Instant};

// Upstream's (bezel-gpui-wgpu's), copied here by the staging: that crate's other half is wgpu.
mod cosmic_text_system;
use cosmic_text_system::CosmicTextSystem;

pub fn application() -> gpui::Application {
    gpui::Application::with_platform(current_platform(false))
}

pub fn headless() -> gpui::Application {
    gpui::Application::with_platform(current_platform(true))
}

pub fn background_executor() -> BackgroundExecutor {
    current_platform(true).background_executor()
}

pub fn current_platform(_headless: bool) -> Rc<dyn Platform> {
    Rc::new(WhitneyPlatform::new())
}

struct Runs(RunnableVariant);

impl Job for Runs {
    fn run(self) {
        self.0.run();
    }
}

struct WhitneyDispatcher(Scheduler<Runs>);

impl PlatformDispatcher for WhitneyDispatcher {
    fn is_main_thread(&self) -> bool {
        self.0.is_main_thread()
    }

    fn dispatch(&self, runnable: RunnableVariant, _: Priority) {
        self.0.background(Runs(runnable));
    }

    fn dispatch_on_main_thread(&self, runnable: RunnableVariant, _: Priority) {
        self.0.main(Runs(runnable));
    }

    fn dispatch_after(&self, duration: Duration, runnable: RunnableVariant) {
        self.0.after(duration, Runs(runnable));
    }

    fn spawn_realtime(&self, f: Box<dyn FnOnce() + Send>) {
        std::thread::spawn(f);
    }
}

#[derive(Default)]
struct WhitneyAtlas(Mutex<AtlasState>);

#[derive(Default)]
struct AtlasState {
    atlas: Atlas,
    tiles: HashMap<AtlasKey, (AtlasTile, Tile)>,
}

impl PlatformAtlas for WhitneyAtlas {
    fn get_or_insert_with<'a>(
        &self,
        key: AtlasKey,
        build: &mut dyn FnMut() -> Result<Option<(Size<DevicePixels>, Cow<'a, [u8]>)>>,
    ) -> Result<Option<AtlasTile>> {
        let mut state = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some((tile, _)) = state.tiles.get(&key) {
            return Ok(Some(tile.clone()));
        }
        let Some((size, bytes)) = build()? else { return Ok(None) };
        let (width, height) = (size.width.0, size.height.0);
        let kind = key.texture_kind();
        let tile = match kind {
            // whitney has no subpixel text, and the window says so.
            AtlasTextureKind::Subpixel => return Err(anyhow!("a subpixel glyph")),
            AtlasTextureKind::Monochrome => state.atlas.insert_coverage(width, height, &bytes),
            // GPUI's images are BGRA.
            AtlasTextureKind::Polychrome => state.atlas.insert_pixels(
                width,
                height,
                bytes.chunks_exact(4).map(|pixel| u32::from_le_bytes([pixel[2], pixel[1], pixel[0], pixel[3]])),
            ),
        }
        .ok_or_else(|| anyhow!("no room for a tile of {width} by {height}"))?;
        let shown = AtlasTile {
            texture_id: AtlasTextureId { index: tile.texture, kind },
            tile_id: TileId(tile.serial),
            padding: 0,
            bounds: Bounds { origin: point(DevicePixels(tile.x), DevicePixels(tile.y)), size },
        };
        state.tiles.insert(key, (shown.clone(), tile));
        Ok(Some(shown))
    }

    fn remove(&self, key: &AtlasKey) {
        let mut state = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some((_, tile)) = state.tiles.remove(key) {
            state.atlas.remove(tile);
        }
    }
}

fn tile_of(tile: &AtlasTile) -> Tile {
    Tile {
        texture: tile.texture_id.index,
        allocation: 0,
        serial: tile.tile_id.0,
        x: tile.bounds.origin.x.0,
        y: tile.bounds.origin.y.0,
        width: tile.bounds.size.width.0,
        height: tile.bounds.size.height.0,
    }
}

fn rect_of(bounds: &Bounds<ScaledPixels>) -> Rect {
    Rect { x: bounds.origin.x.0, y: bounds.origin.y.0, width: bounds.size.width.0, height: bounds.size.height.0 }
}

fn clip_of(mask: &ContentMask<ScaledPixels>) -> Rect {
    rect_of(&mask.bounds)
}

fn colour_of(colour: Hsla) -> Colour {
    let Rgba { r, g, b, a } = colour.into();
    Colour { r, g, b, a }
}

fn corners_of(radii: &Corners<ScaledPixels>) -> [f32; 4] {
    [radii.top_left.0, radii.top_right.0, radii.bottom_right.0, radii.bottom_left.0]
}

fn fill_of(background: &Background) -> Fill {
    match background.tag {
        BackgroundTag::Solid => Fill::Solid(colour_of(background.solid)),
        BackgroundTag::LinearGradient => Fill::Gradient {
            angle: background.gradient_angle_or_pattern_height,
            stops: background.colors.map(|stop| (stop.percentage, colour_of(stop.color))),
            oklab: background.color_space == ColorSpace::Oklab,
        },
        // Its squares would need a draw each: their mean.
        BackgroundTag::Checkerboard => Fill::Solid(colour_of(background.solid.opacity(0.5))),
        // `pattern_slash` packs the two in 255ths.
        BackgroundTag::PatternSlash => Fill::Stripes {
            colour: colour_of(background.solid),
            width: (background.gradient_angle_or_pattern_height / 65535.0).floor() / 255.0,
            interval: (background.gradient_angle_or_pattern_height % 65535.0) / 255.0,
        },
    }
}

/// Frosted glass, without its blur: whitney reads nothing back, so its tint is over what is there.
fn draw_blur(canvas: &mut Canvas, blur: &BackdropBlur) {
    canvas.quad(&Quad {
        rect: rect_of(&blur.bounds),
        clip: clip_of(&blur.content_mask),
        fill: Fill::Solid(colour_of(blur.tint.opacity(blur.opacity))),
        radii: corners_of(&blur.corner_radii),
        border_widths: [0.0; 4],
        border: Colour::default(),
        dashed: false,
    });
}

fn draw_scene(canvas: &mut Canvas, atlas: &Atlas, scene: &Scene) {
    let mut blurs = scene.backdrop_blurs.iter().peekable();
    for batch in scene.batches() {
        while let Some(blur) = blurs.next_if(|blur| blur.order <= scene.batch_first_order(&batch)) {
            draw_blur(canvas, blur);
        }
        match batch {
            PrimitiveBatch::Shadows(range) => {
                for shadow in &scene.shadows[range] {
                    let (element, radii) = (rect_of(&shadow.element_bounds), corners_of(&shadow.element_corner_radii));
                    canvas.shadow(&Shadow {
                        rect: rect_of(&shadow.bounds),
                        clip: clip_of(&shadow.content_mask),
                        radii: corners_of(&shadow.corner_radii),
                        blur: shadow.blur_radius.0,
                        colour: colour_of(shadow.color),
                        kind: match shadow.inset {
                            1 => ShadowKind::Inset { element, radii },
                            2 => ShadowKind::Outside { element, radii },
                            _ => ShadowKind::Drop,
                        },
                    });
                }
            }
            PrimitiveBatch::Quads(range) => {
                for quad in &scene.quads[range] {
                    let widths = &quad.border_widths;
                    canvas.quad(&Quad {
                        rect: rect_of(&quad.bounds),
                        clip: clip_of(&quad.content_mask),
                        fill: fill_of(&quad.background),
                        radii: corners_of(&quad.corner_radii),
                        border_widths: [widths.top.0, widths.right.0, widths.bottom.0, widths.left.0],
                        border: colour_of(quad.border_color),
                        dashed: quad.border_style == BorderStyle::Dashed,
                    });
                }
            }
            PrimitiveBatch::Paths(range) => {
                for path in &scene.paths[range] {
                    let vertices: Vec<PathVertex> = path
                        .vertices
                        .iter()
                        .map(|vertex| PathVertex {
                            x: vertex.xy_position.x.0,
                            y: vertex.xy_position.y.0,
                            s: vertex.st_position.x,
                            t: vertex.st_position.y,
                        })
                        .collect();
                    canvas.path(&vertices, rect_of(&path.bounds), clip_of(&path.content_mask), &fill_of(&path.color));
                }
            }
            PrimitiveBatch::Underlines(range) => {
                for line in &scene.underlines[range] {
                    canvas.underline(
                        rect_of(&line.bounds),
                        clip_of(&line.content_mask),
                        colour_of(line.color),
                        line.thickness.0,
                        line.wavy == true.into(),
                    );
                }
            }
            PrimitiveBatch::MonochromeSprites { range, .. } => {
                for sprite in &scene.monochrome_sprites[range] {
                    let (tile, rect) = (tile_of(&sprite.tile), rect_of(&sprite.bounds));
                    let (clip, colour) = (clip_of(&sprite.content_mask), colour_of(sprite.color));
                    let matrix = &sprite.transformation;
                    let transform = (*matrix != TransformationMatrix::unit())
                        .then_some((matrix.rotation_scale, matrix.translation));
                    canvas.sprite(atlas, &tile, rect, transform, clip, [0.0; 4], false, colour);
                }
            }
            PrimitiveBatch::PolychromeSprites { range, .. } => {
                for sprite in &scene.polychrome_sprites[range] {
                    let colour = Colour { r: 1.0, g: 1.0, b: 1.0, a: sprite.opacity };
                    canvas.sprite(
                        atlas,
                        &tile_of(&sprite.tile),
                        rect_of(&sprite.bounds),
                        None,
                        clip_of(&sprite.content_mask),
                        corners_of(&sprite.corner_radii),
                        sprite.grayscale == true.into(),
                        colour,
                    );
                }
            }
            // macOS's video, and the subpixel text the window says it has not.
            PrimitiveBatch::Surfaces(_) | PrimitiveBatch::SubpixelSprites { .. } => {}
        }
    }
    for blur in blurs {
        draw_blur(canvas, blur);
    }
}

#[derive(Default)]
struct WindowCallbacks {
    request_frame: Option<Box<dyn FnMut(RequestFrameOptions)>>,
    input: Option<Box<dyn FnMut(PlatformInput) -> DispatchEventResult>>,
    active: Option<Box<dyn FnMut(bool)>>,
    hovered: Option<Box<dyn FnMut(bool)>>,
    visibility: Option<Box<dyn FnMut(WindowVisibility)>>,
    resize: Option<Box<dyn FnMut(Size<Pixels>, f32)>>,
    should_close: Option<Box<dyn FnMut() -> bool>>,
    close: Option<Box<dyn FnOnce()>>,
}

/// A frame's length where the manager's FRAME does not say when the next is due.
const FRAME: Duration = Duration::from_millis(16);
/// A FRAME that did not come is not waited for longer.
const LATE: Duration = Duration::from_millis(100);

struct WindowState {
    handle: AnyWindowHandle,
    window: RefCell<Window>,
    canvas: RefCell<Canvas>,
    atlas: Arc<WhitneyAtlas>,
    callbacks: RefCell<WindowCallbacks>,
    input_handler: RefCell<Option<PlatformInputHandler>>,
    title: RefCell<String>,
    scale: Cell<f32>,
    active: Cell<bool>,
    hovered: Cell<bool>,
    shown: Cell<bool>,
    fill: Cell<bool>,
    pointer: Cell<Point<Pixels>>,
    modifiers: Cell<Modifiers>,
    /// GPUI drew since its last frame: it may be in an animation, whose next frame is wanted.
    drew: Cell<bool>,
    /// When the next frame may be asked for.
    due: Cell<Instant>,
    /// The first frame is presented whatever GPUI thinks of it.
    presented: Cell<bool>,
    /// What each drawn frame took, from GPUI's layout to the end of whitney's drawing.
    took: RefCell<Vec<Duration>>,
}

macro_rules! call {
    ($state:expr, $name:ident $(, $argument:expr)*) => {{
        // Taken out while it runs: it may come back to this window.
        let callback = $state.callbacks.borrow_mut().$name.take();
        callback.map(|mut callback| {
            let result = callback($($argument),*);
            $state.callbacks.borrow_mut().$name.get_or_insert(callback);
            result
        })
    }};
}

impl WindowState {
    fn size(&self) -> Size<Pixels> {
        let (width, height) = self.window.borrow().size();
        size(px(width as f32 / self.scale.get()), px(height as f32 / self.scale.get()))
    }

    fn point(&self, x: f32, y: f32) -> Point<Pixels> {
        point(px(x / self.scale.get()), px(y / self.scale.get()))
    }

    fn input(&self, input: PlatformInput) -> DispatchEventResult {
        call!(self, input, input).unwrap_or_default()
    }

    fn type_text(&self, text: &str) {
        let handler = self.input_handler.borrow_mut().take();
        if let Some(mut handler) = handler {
            handler.replace_text_in_range(None, text);
            self.input_handler.borrow_mut().get_or_insert(handler);
        }
    }

    /// GPUI's frame, asked for when something ran since the last, or it drew then.
    fn frame(&self, options: RequestFrameOptions) {
        let first = !self.presented.replace(true);
        self.drew.set(false);
        self.due.set(Instant::now() + FRAME);
        let started = Instant::now();
        call!(self, request_frame, RequestFrameOptions {
            require_presentation: options.require_presentation || first,
            ..options
        });
        if self.drew.get() {
            self.took.borrow_mut().push(started.elapsed());
        }
    }

    /// False once the window is to go.
    fn handle(&self, event: Event) -> bool {
        match event {
            Event::KeyDown { key, text, modifiers, repeat } => {
                let keystroke = Keystroke { modifiers: modifiers_of(modifiers), key, key_char: text.clone() };
                let typed = text.filter(|_| !modifiers.alt);
                let result = self.input(PlatformInput::KeyDown(KeyDownEvent { keystroke, is_held: repeat, prefer_character_input: false, layout: None }));
                if let Some(text) = typed.filter(|_| result.propagate && !result.default_prevented) {
                    self.type_text(&text);
                }
            }
            Event::KeyUp { key, modifiers } => {
                let keystroke = Keystroke { modifiers: modifiers_of(modifiers), key, key_char: None };
                self.input(PlatformInput::KeyUp(KeyUpEvent { keystroke, layout: None }));
            }
            Event::Modifiers(modifiers) => {
                let modifiers = modifiers_of(modifiers);
                self.modifiers.set(modifiers);
                self.input(PlatformInput::ModifiersChanged(ModifiersChangedEvent { modifiers, capslock: Capslock::default() }));
            }
            Event::Text(text) => self.type_text(&text),
            Event::Focus(active) => {
                self.active.set(active);
                call!(self, active, active);
            }
            Event::PointerMove { x, y, pressed, modifiers } => {
                let position = self.point(x, y);
                self.pointer.set(position);
                let (within, modifiers) = (self.size(), modifiers_of(modifiers));
                let inside = position.x >= px(0.) && position.y >= px(0.) && position.x < within.width && position.y < within.height;
                if self.hovered.replace(inside) != inside {
                    call!(self, hovered, inside);
                }
                let pressed_button = pressed.map(button_of);
                self.input(if inside || pressed_button.is_some() {
                    PlatformInput::MouseMove(MouseMoveEvent { position, pressed_button, modifiers })
                } else {
                    PlatformInput::MouseExited(MouseExitEvent { position, pressed_button, modifiers })
                });
            }
            Event::PointerDown { x, y, button, clicks, modifiers } => {
                let position = self.point(x, y);
                self.pointer.set(position);
                self.input(PlatformInput::MouseDown(MouseDownEvent {
                    button: button_of(button),
                    position,
                    modifiers: modifiers_of(modifiers),
                    click_count: clicks,
                    first_mouse: false,
                }));
            }
            Event::PointerUp { x, y, button, clicks, modifiers } => {
                self.input(PlatformInput::MouseUp(MouseUpEvent {
                    button: button_of(button),
                    position: self.point(x, y),
                    modifiers: modifiers_of(modifiers),
                    click_count: clicks,
                }));
            }
            Event::Scroll { x, y, dx, dy, lines, modifiers } => {
                let delta = if lines { ScrollDelta::Lines(point(dx, dy)) } else { ScrollDelta::Pixels(self.point(dx, dy)) };
                self.input(PlatformInput::ScrollWheel(ScrollWheelEvent {
                    position: self.point(x, y),
                    delta,
                    modifiers: modifiers_of(modifiers),
                    touch_phase: TouchPhase::Moved,
                }));
            }
            Event::Resize { width, height, scale } => {
                self.scale.set(scale.unwrap_or(self.scale.get()));
                if self.window.borrow().size() != (width, height) {
                    self.window.borrow_mut().resize(width, height);
                    self.canvas.borrow_mut().invalidate();
                }
                call!(self, resize, self.size(), self.scale.get());
                // Black until drawn: now, not at the next frame.
                self.frame(RequestFrameOptions { require_presentation: true, force_render: true, ..Default::default() });
            }
            Event::Frame => self.due.set(Instant::now()),
            Event::Shown(shown) => {
                if self.shown.replace(shown) != shown {
                    call!(self, visibility, if shown { WindowVisibility::Visible } else { WindowVisibility::Hidden });
                }
            }
            Event::Close => return !call!(self, should_close).unwrap_or(true),
        }
        true
    }
}

fn modifiers_of(modifiers: event::Modifiers) -> Modifiers {
    Modifiers {
        control: modifiers.control,
        alt: modifiers.alt,
        shift: modifiers.shift,
        platform: modifiers.platform,
        function: false,
    }
}

fn button_of(button: Button) -> MouseButton {
    match button {
        Button::Left => MouseButton::Left,
        Button::Middle => MouseButton::Middle,
        Button::Right => MouseButton::Right,
        Button::Back => MouseButton::Navigate(NavigationDirection::Back),
        Button::Forward => MouseButton::Navigate(NavigationDirection::Forward),
    }
}

struct WhitneyWindow {
    state: Rc<WindowState>,
    platform: Rc<PlatformState>,
}

impl Drop for WhitneyWindow {
    fn drop(&mut self) {
        let mut took = self.state.took.borrow_mut();
        took.sort();
        if let [.., slowest] = took[..] {
            eprintln!("{}: {} frames of {:?} (median), {:?} (95th percentile), {slowest:?} (slowest)",
                self.state.title.borrow(), took.len(), took[took.len() / 2], took[took.len() * 95 / 100]);
        }
        drop(took);
        self.platform.forget(&self.state);
    }
}

impl raw_window_handle::HasWindowHandle for WhitneyWindow {
    fn window_handle(&self) -> Result<raw_window_handle::WindowHandle<'_>, raw_window_handle::HandleError> {
        Err(raw_window_handle::HandleError::NotSupported)
    }
}

impl raw_window_handle::HasDisplayHandle for WhitneyWindow {
    fn display_handle(&self) -> Result<raw_window_handle::DisplayHandle<'_>, raw_window_handle::HandleError> {
        Err(raw_window_handle::HandleError::NotSupported)
    }
}

impl PlatformWindow for WhitneyWindow {
    fn bounds(&self) -> Bounds<Pixels> {
        Bounds { origin: Point::default(), size: self.state.size() }
    }

    fn is_maximized(&self) -> bool {
        false
    }

    fn window_bounds(&self) -> WindowBounds {
        WindowBounds::Windowed(self.bounds())
    }

    fn content_size(&self) -> Size<Pixels> {
        self.state.size()
    }

    /// The manager's to say.
    fn resize(&mut self, _: Size<Pixels>) {}

    fn scale_factor(&self) -> f32 {
        self.state.scale.get()
    }

    fn appearance(&self) -> WindowAppearance {
        WindowAppearance::Dark
    }

    fn display(&self) -> Option<Rc<dyn PlatformDisplay>> {
        None
    }

    fn mouse_position(&self) -> Point<Pixels> {
        self.state.pointer.get()
    }

    fn modifiers(&self) -> Modifiers {
        self.state.modifiers.get()
    }

    fn capslock(&self) -> Capslock {
        Capslock::default()
    }

    fn set_input_handler(&mut self, input_handler: PlatformInputHandler) {
        *self.state.input_handler.borrow_mut() = Some(input_handler);
    }

    fn take_input_handler(&mut self) -> Option<PlatformInputHandler> {
        self.state.input_handler.borrow_mut().take()
    }

    /// None: GPUI draws its own.
    fn prompt(&self, _: PromptLevel, _: &str, _: Option<&str>, _: &[PromptButton]) -> Option<oneshot::Receiver<usize>> {
        None
    }

    fn activate(&self) {}

    fn visibility(&self) -> WindowVisibility {
        if self.state.shown.get() { WindowVisibility::Visible } else { WindowVisibility::Hidden }
    }

    fn background_appearance(&self) -> WindowBackgroundAppearance {
        WindowBackgroundAppearance::Opaque
    }

    fn is_subpixel_rendering_supported(&self) -> bool {
        false
    }

    fn is_active(&self) -> bool {
        self.state.active.get()
    }

    fn is_hovered(&self) -> bool {
        self.state.hovered.get()
    }

    fn set_title(&mut self, title: &str) {
        if *self.state.title.borrow() != title {
            self.state.window.borrow_mut().set_title(title);
            *self.state.title.borrow_mut() = title.into();
        }
    }

    fn get_title(&self) -> String {
        self.state.title.borrow().clone()
    }

    fn set_background_appearance(&self, _: WindowBackgroundAppearance) {}

    fn minimize(&self) {}

    fn zoom(&self) {}

    fn toggle_fullscreen(&self) {
        self.state.fill.set(!self.state.fill.get());
        self.state.window.borrow_mut().set_fill(self.state.fill.get());
    }

    fn is_fullscreen(&self) -> bool {
        self.state.fill.get()
    }

    fn on_request_frame(&self, callback: Box<dyn FnMut(RequestFrameOptions)>) {
        self.state.callbacks.borrow_mut().request_frame = Some(callback);
    }

    fn on_input(&self, callback: Box<dyn FnMut(PlatformInput) -> DispatchEventResult>) {
        self.state.callbacks.borrow_mut().input = Some(callback);
    }

    fn on_active_status_change(&self, callback: Box<dyn FnMut(bool)>) {
        self.state.callbacks.borrow_mut().active = Some(callback);
    }

    fn on_visibility_change(&self, callback: Box<dyn FnMut(WindowVisibility)>) {
        self.state.callbacks.borrow_mut().visibility = Some(callback);
    }

    fn on_display_changed(&self, _: Box<dyn FnMut()>) {}

    fn on_hover_status_change(&self, callback: Box<dyn FnMut(bool)>) {
        self.state.callbacks.borrow_mut().hovered = Some(callback);
    }

    fn on_resize(&self, callback: Box<dyn FnMut(Size<Pixels>, f32)>) {
        self.state.callbacks.borrow_mut().resize = Some(callback);
    }

    fn on_moved(&self, _: Box<dyn FnMut()>) {}

    fn on_should_close(&self, callback: Box<dyn FnMut() -> bool>) {
        self.state.callbacks.borrow_mut().should_close = Some(callback);
    }

    fn on_hit_test_window_control(&self, _: Box<dyn FnMut() -> Option<WindowControlArea>>) {}

    fn on_close(&self, callback: Box<dyn FnOnce()>) {
        self.state.callbacks.borrow_mut().close = Some(callback);
    }

    fn on_appearance_changed(&self, _: Box<dyn FnMut()>) {}

    fn draw(&self, scene: &Scene) {
        let state = &self.state;
        let mut window = state.window.borrow_mut();
        let mut canvas = state.canvas.borrow_mut();
        let mut atlas = state.atlas.0.lock().unwrap_or_else(PoisonError::into_inner);
        let (width, height) = window.size();
        canvas.begin(width, height);
        draw_scene(&mut canvas, &atlas.atlas, scene);
        state.drew.set(true);
        if canvas.present(&mut window, &mut atlas.atlas) {
            state.due.set(Instant::now() + LATE);
        }
    }

    fn sprite_atlas(&self) -> Arc<dyn PlatformAtlas> {
        self.state.atlas.clone()
    }

    /// The manager's title bar has close, minimize and maximize.
    fn window_controls(&self) -> WindowControls {
        WindowControls { fullscreen: true, maximize: false, minimize: false, window_menu: false }
    }

    fn gpu_specs(&self) -> Option<GpuSpecs> {
        None
    }

    fn update_ime_position(&self, _: Bounds<Pixels>) {}
}

struct PlatformState {
    dispatcher: Arc<WhitneyDispatcher>,
    text_system: Arc<CosmicTextSystem>,
    windows: RefCell<Vec<Rc<WindowState>>>,
    quit: Cell<bool>,
    on_quit: RefCell<Option<Box<dyn FnMut() -> bool>>>,
    menus: RefCell<Vec<OwnedMenu>>,
    cursor: Cell<Option<CursorStyle>>,
}

impl PlatformState {
    fn forget(&self, window: &Rc<WindowState>) {
        let mut windows = self.windows.borrow_mut();
        windows.retain(|open| !Rc::ptr_eq(open, window));
        // The last window's end is the program's, as on Linux.
        if windows.is_empty() {
            self.quit.set(true);
        }
    }

    fn run(&self) {
        let scheduler = &self.dispatcher.0;
        while !self.quit.get() {
            let mut ran = scheduler.run_main() > 0;
            let windows = self.windows.borrow().clone();
            for window in &windows {
                let events = window.window.borrow_mut().read();
                for event in events {
                    // Frames alone wake no one: an idle window asks for none.
                    ran |= event != Event::Frame;
                    if !window.handle(event) {
                        let close = window.callbacks.borrow_mut().close.take();
                        if let Some(close) = close {
                            close();
                        }
                        break;
                    }
                }
            }
            let mut wait: Option<Duration> = None;
            for window in self.windows.borrow().clone() {
                window.drew.set(window.drew.get() || ran || !window.presented.get());
                if !window.drew.get() || !window.shown.get() {
                    continue;
                }
                if Instant::now() >= window.due.get() {
                    window.frame(RequestFrameOptions::default());
                }
                if window.drew.get() {
                    let left = window.due.get().saturating_duration_since(Instant::now());
                    wait = Some(wait.map_or(left, |wait| wait.min(left)));
                }
            }
            if self.quit.get() {
                break;
            }
            let descriptors: Vec<_> = self.windows.borrow().iter().map(|window| window.window.borrow().descriptor()).collect();
            scheduler.wait(&descriptors, wait);
        }
    }
}

/// fontdb finds the installed fonts by /etc/fonts/fonts.conf, which an image may not have.
fn text_system() -> CosmicTextSystem {
    let text_system = CosmicTextSystem::new("JetBrains Mono");
    if text_system.all_font_names().is_empty() {
        let mut folders = vec![PathBuf::from("/usr/share/fonts")];
        let mut fonts = Vec::new();
        while let Some(folder) = folders.pop() {
            for path in std::fs::read_dir(folder).into_iter().flatten().flatten().map(|entry| entry.path()) {
                if path.is_dir() {
                    folders.push(path);
                } else if path.extension().is_some_and(|kind| kind == "ttf" || kind == "otf" || kind == "ttc") {
                    fonts.extend(std::fs::read(path).map(Cow::Owned));
                }
            }
        }
        if let Err(error) = text_system.add_fonts(fonts) {
            log::error!("fonts: {error:#}");
        }
    }
    text_system
}

struct WhitneyPlatform(Rc<PlatformState>);

impl WhitneyPlatform {
    fn new() -> Self {
        let scheduler = Scheduler::new().expect("gpui: no threads");
        Self(Rc::new(PlatformState {
            dispatcher: Arc::new(WhitneyDispatcher(scheduler)),
            text_system: Arc::new(text_system()),
            windows: RefCell::default(),
            quit: Cell::new(false),
            on_quit: RefCell::default(),
            menus: RefCell::default(),
            cursor: Cell::new(None),
        }))
    }
}

/// What Dolly has no such thing for says so.
fn unsupported<T>(what: &str) -> Result<T> {
    Err(anyhow!("Dolly has no {what}"))
}

struct Layout;

impl PlatformKeyboardLayout for Layout {
    fn id(&self) -> &str {
        "browser"
    }

    fn name(&self) -> &str {
        "The browser's"
    }
}

impl Platform for WhitneyPlatform {
    fn background_executor(&self) -> BackgroundExecutor {
        BackgroundExecutor::new(self.0.dispatcher.clone())
    }

    fn foreground_executor(&self) -> ForegroundExecutor {
        ForegroundExecutor::new(self.0.dispatcher.clone())
    }

    fn text_system(&self) -> Arc<dyn PlatformTextSystem> {
        self.0.text_system.clone()
    }

    fn run(&self, on_finish_launching: Box<dyn 'static + FnOnce()>) {
        on_finish_launching();
        self.0.run();
        let on_quit = self.0.on_quit.borrow_mut().take();
        if let Some(mut on_quit) = on_quit {
            on_quit();
        }
    }

    fn quit(&self) {
        self.0.quit.set(true);
    }

    fn restart(&self, _: Option<PathBuf>, _: Vec<OsString>) {
        log::error!("Dolly does not restart a program: start it again");
    }

    fn activate(&self, _: bool) {}
    fn hide(&self) {}
    fn hide_other_apps(&self) {}
    fn unhide_other_apps(&self) {}

    fn displays(&self) -> Vec<Rc<dyn PlatformDisplay>> {
        Vec::new()
    }

    fn primary_display(&self) -> Option<Rc<dyn PlatformDisplay>> {
        None
    }

    fn active_window(&self) -> Option<AnyWindowHandle> {
        self.0.windows.borrow().iter().find(|window| window.active.get()).map(|window| window.handle)
    }

    fn open_window(&self, handle: AnyWindowHandle, options: WindowParams) -> Result<Box<dyn PlatformWindow>> {
        let title = options.titlebar.and_then(|titlebar| titlebar.title).unwrap_or_default();
        let size = options.bounds.size;
        let window = Window::open(&title, f32::from(size.width) as i32, f32::from(size.height) as i32)?;
        let state = Rc::new(WindowState {
            handle,
            window: RefCell::new(window),
            canvas: RefCell::default(),
            atlas: Arc::default(),
            callbacks: RefCell::default(),
            input_handler: RefCell::default(),
            title: RefCell::new(title.to_string()),
            scale: Cell::new(1.0),
            active: Cell::new(options.focus),
            hovered: Cell::new(false),
            shown: Cell::new(true),
            fill: Cell::new(false),
            pointer: Cell::default(),
            modifiers: Cell::default(),
            took: RefCell::default(),
            drew: Cell::new(true),
            due: Cell::new(Instant::now()),
            presented: Cell::new(false),
        });
        self.0.windows.borrow_mut().push(state.clone());
        Ok(Box::new(WhitneyWindow { state, platform: self.0.clone() }))
    }

    fn window_appearance(&self) -> WindowAppearance {
        WindowAppearance::Dark
    }

    /// In the browser that Dolly has as a program, where it is installed.
    fn open_url(&self, url: &str) {
        if let Err(error) = std::process::Command::new("ladybird").arg(url).spawn() {
            log::error!("no browser for {url}: {error} (amy install ladybird-whitney)");
        }
    }

    fn on_open_urls(&self, _: Box<dyn FnMut(Vec<String>)>) {}

    fn register_url_scheme(&self, _: &str) -> Task<Result<()>> {
        Task::ready(unsupported("URL schemes"))
    }

    fn prompt_for_paths(&self, _: PathPromptOptions) -> oneshot::Receiver<Result<Option<Vec<PathBuf>>>> {
        let (answer, receiver) = oneshot::channel();
        answer.send(unsupported("file dialog")).ok();
        receiver
    }

    fn prompt_for_new_path(&self, _: &Path, _: Option<&str>) -> oneshot::Receiver<Result<Option<PathBuf>>> {
        let (answer, receiver) = oneshot::channel();
        answer.send(unsupported("file dialog")).ok();
        receiver
    }

    fn can_select_mixed_files_and_dirs(&self) -> bool {
        false
    }

    fn reveal_path(&self, path: &Path) {
        log::error!("Dolly has no file manager to show {} in", path.display());
    }

    fn open_with_system(&self, path: &Path) {
        log::error!("Dolly has no program set to open {}", path.display());
    }

    fn on_quit(&self, callback: Box<dyn FnMut() -> bool>) {
        *self.0.on_quit.borrow_mut() = Some(callback);
    }

    fn on_displays_changed(&self, _: Box<dyn FnMut()>) {}
    fn on_system_sleep(&self, _: Box<dyn FnMut()>) {}
    fn on_system_wake(&self, _: Box<dyn FnMut()>) {}
    fn on_thermal_state_change(&self, _: Box<dyn FnMut()>) {}

    fn thermal_state(&self) -> ThermalState {
        ThermalState::Nominal
    }

    fn prevent_idle_sleep(&self, _: &str) -> Task<Result<ActivityGuard>> {
        Task::ready(unsupported("sleep to hold off"))
    }

    fn hide_cursor_until_mouse_moves(&self) {}

    fn is_cursor_visible(&self) -> bool {
        true
    }

    fn on_reopen(&self, _: Box<dyn FnMut()>) {}

    fn set_menus(&self, menus: Vec<Menu>, _: &Keymap) {
        *self.0.menus.borrow_mut() = menus.into_iter().map(Menu::owned).collect();
    }

    fn get_menus(&self) -> Option<Vec<OwnedMenu>> {
        Some(self.0.menus.borrow().clone())
    }

    fn set_dock_menu(&self, _: Vec<MenuItem>, _: &Keymap) {}
    fn on_app_menu_action(&self, _: Box<dyn FnMut(&dyn Action)>) {}
    fn on_will_open_app_menu(&self, _: Box<dyn FnMut()>) {}
    fn on_validate_app_menu_command(&self, _: Box<dyn FnMut(&dyn Action) -> bool>) {}

    fn compositor_name(&self) -> &'static str {
        "whitney"
    }

    fn app_path(&self) -> Result<PathBuf> {
        Ok(std::env::current_exe()?)
    }

    fn path_for_auxiliary_executable(&self, _: &str) -> Result<PathBuf> {
        unsupported("application bundles")
    }

    fn set_cursor_style(&self, style: CursorStyle) {
        if self.0.cursor.replace(Some(style)) == Some(style) {
            return;
        }
        let name = match style {
            CursorStyle::Arrow => "default",
            CursorStyle::IBeam => "text",
            CursorStyle::Crosshair => "crosshair",
            CursorStyle::ClosedHand => "grabbing",
            CursorStyle::OpenHand => "grab",
            CursorStyle::PointingHand => "pointer",
            CursorStyle::ResizeLeft | CursorStyle::ResizeRight | CursorStyle::ResizeLeftRight => "ew-resize",
            CursorStyle::ResizeUp | CursorStyle::ResizeDown | CursorStyle::ResizeUpDown => "ns-resize",
            CursorStyle::ResizeUpLeftDownRight => "nwse-resize",
            CursorStyle::ResizeUpRightDownLeft => "nesw-resize",
            CursorStyle::ResizeColumn => "col-resize",
            CursorStyle::ResizeRow => "row-resize",
            CursorStyle::IBeamCursorForVerticalLayout => "vertical-text",
            CursorStyle::OperationNotAllowed => "not-allowed",
            CursorStyle::DragLink => "alias",
            CursorStyle::DragCopy => "copy",
            CursorStyle::ContextualMenu => "context-menu",
        };
        for window in self.0.windows.borrow().iter() {
            window.window.borrow_mut().set_cursor(name);
        }
    }

    fn should_auto_hide_scrollbars(&self) -> bool {
        false
    }

    #[cfg(any(target_os = "linux", target_os = "freebsd"))]
    fn write_to_primary(&self, _: ClipboardItem) {}

    #[cfg(any(target_os = "linux", target_os = "freebsd"))]
    fn read_from_primary(&self) -> Option<ClipboardItem> {
        None
    }

    fn write_to_clipboard(&self, item: ClipboardItem) {
        // Images have no place there.
        if let Some(text) = item.text() {
            if let Err(error) = window::write_clipboard(&text) {
                log::error!("not copied: {error} (at most {} bytes)", window::CLIPBOARD_BYTES);
            }
        }
    }

    fn read_from_clipboard(&self) -> Option<ClipboardItem> {
        window::read_clipboard().map(ClipboardItem::new_string)
    }

    fn write_credentials(&self, _: &str, _: &str, _: &[u8]) -> Task<Result<()>> {
        Task::ready(unsupported("keyring"))
    }

    fn read_credentials(&self, _: &str) -> Task<Result<Option<(String, Vec<u8>)>>> {
        Task::ready(unsupported("keyring"))
    }

    fn delete_credentials(&self, _: &str) -> Task<Result<()>> {
        Task::ready(unsupported("keyring"))
    }

    fn keyboard_layout(&self) -> Box<dyn PlatformKeyboardLayout> {
        Box::new(Layout)
    }

    fn keyboard_mapper(&self) -> Rc<dyn PlatformKeyboardMapper> {
        Rc::new(DummyKeyboardMapper)
    }

    fn on_keyboard_layout_change(&self, _: Box<dyn FnMut()>) {}
}
