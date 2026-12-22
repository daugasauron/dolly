//! GPUI's primitives as whitney's draws. Straight edges lie on whole pixels and are fills; what is
//! antialiased (corners, borders' curves, shadows, waves, stripes, paths, scaled images) is a tile of
//! coverage, computed once as GPUI's shaders have it, kept in an atlas and drawn as textured
//! triangles one texel a pixel. A glyph is such a tile too, already at its subpixel place.
//!
//! A frame's draws are kept until `present`, which finds where they differ from the frame before by
//! a hash of each block of the window, and gives whitney only the draws that reach that damage.

use crate::atlas::{Atlas, Tile};
use crate::ffi::Vertex;
use crate::shapes;
pub use crate::shapes::PathVertex;
use crate::window::Window;
use std::collections::HashMap;

/// A rectangle in pixels.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

/// Straight alpha, each 0 to 1.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Colour {
    pub r: f32,
    pub g: f32,
    pub b: f32,
    pub a: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Fill {
    Solid(Colour),
    /// From one colour to the other between two places (0 to 1) along a CSS angle in degrees.
    Gradient { angle: f32, stops: [(f32, Colour); 2], oklab: bool },
    /// Diagonal stripes, in pixels.
    Stripes { colour: Colour, width: f32, interval: f32 },
}

/// Top left, top right, bottom right, bottom left.
pub type Corners = [f32; 4];

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Quad {
    pub rect: Rect,
    pub clip: Rect,
    pub fill: Fill,
    pub radii: Corners,
    /// Top, right, bottom, left.
    pub border_widths: [f32; 4],
    pub border: Colour,
    pub dashed: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shadow {
    pub rect: Rect,
    pub clip: Rect,
    pub radii: Corners,
    /// The blur's standard deviation.
    pub blur: f32,
    pub colour: Colour,
    pub kind: ShadowKind,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum ShadowKind {
    /// Under its element, all of it drawn.
    #[default]
    Drop,
    /// Around an element, none of it inside.
    Outside { element: Rect, radii: Corners },
    /// Inside an element, from its edges in.
    Inset { element: Rect, radii: Corners },
}

/// A window's rectangle in whole pixels: left, top, right, bottom.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
struct Box {
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
}

impl Box {
    fn new(left: i32, top: i32, width: i32, height: i32) -> Self {
        Self { left, top, right: left + width, bottom: top + height }
    }

    fn width(&self) -> i32 {
        self.right - self.left
    }

    fn height(&self) -> i32 {
        self.bottom - self.top
    }

    fn is_empty(&self) -> bool {
        self.left >= self.right || self.top >= self.bottom
    }

    fn intersect(&self, other: &Self) -> Self {
        Self {
            left: self.left.max(other.left),
            top: self.top.max(other.top),
            right: self.right.min(other.right),
            bottom: self.bottom.min(other.bottom),
        }
    }

    fn union(&self, other: &Self) -> Self {
        Self {
            left: self.left.min(other.left),
            top: self.top.min(other.top),
            right: self.right.max(other.right),
            bottom: self.bottom.max(other.bottom),
        }
    }

    fn area(&self) -> i64 {
        i64::from(self.width()) * i64::from(self.height())
    }
}

impl Rect {
    /// To the nearest whole pixels.
    fn snapped(&self) -> Box {
        let edge = |value: f32| value.round().clamp(-1e6, 1e6) as i32;
        Box { left: edge(self.x), top: edge(self.y), right: edge(self.x + self.width), bottom: edge(self.y + self.height) }
    }
}

impl Colour {
    fn packed(&self) -> u32 {
        let byte = |value: f32| (value.clamp(0.0, 1.0) * 255.0).round() as u32;
        byte(self.r) | byte(self.g) << 8 | byte(self.b) << 16 | byte(self.a) << 24
    }


    fn mix(&self, other: &Self, t: f32) -> Self {
        let mix = |a: f32, b: f32| a + (b - a) * t;
        Self { r: mix(self.r, other.r), g: mix(self.g, other.g), b: mix(self.b, other.b), a: mix(self.a, other.a) }
    }
    fn mix_oklab(&self, other: &Self, t: f32) -> Self {
        from_oklab(&to_oklab(self).mix(&to_oklab(other), t))
    }
}

fn to_oklab(colour: &Colour) -> Colour {
    let linear = |c: f32| if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) };
    let (r, g, b) = (linear(colour.r), linear(colour.g), linear(colour.b));
    let l = (0.412_221_46 * r + 0.536_332_55 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_85 * g + 0.629_978_7 * b).cbrt();
    Colour {
        r: 0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s,
        g: 1.977_998_5 * l - 2.428_592_2 * m + 0.450_593_7 * s,
        b: 0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s,
        a: colour.a,
    }
}

fn from_oklab(colour: &Colour) -> Colour {
    let (l, a, b) = (colour.r, colour.g, colour.b);
    let x = (l + 0.396_337_78 * a + 0.215_803_76 * b).powi(3);
    let y = (l - 0.105_561_346 * a - 0.063_854_17 * b).powi(3);
    let z = (l - 0.089_484_18 * a - 1.291_485_5 * b).powi(3);
    let encoded = |c: f32| if c <= 0.003_130_8 { c * 12.92 } else { 1.055 * c.powf(1.0 / 2.4) - 0.055 };
    Colour {
        r: encoded(4.076_741_7 * x - 3.307_711_6 * y + 0.230_969_94 * z),
        g: encoded(-1.268_438 * x + 2.609_757_4 * y - 0.341_319_4 * z),
        b: encoded(-0.004_196_086_3 * x - 0.703_418_6 * y + 1.707_614_7 * z),
        a: colour.a,
    }
}

/// A made tile's shape: what it is, and the numbers that say how, as bits.
type Key = (u8, [u32; 8]);

const CORNER: u8 = 0;
const CORNER_UNDER: u8 = 1;
const CORNER_RING: u8 = 2;
const SHADOW: u8 = 3;
const WAVE: u8 = 4;
const STRIPES: u8 = 5;
const PATH: u8 = 6;
const SAMPLED: u8 = 7;

enum Draw {
    Fill { at: Box, colour: u32 },
    /// A convex polygon of the frame's vertices, textured or not.
    Polygon { at: Box, first: usize, count: usize, texture: Option<u32> },
}

impl Draw {
    fn at(&self) -> &Box {
        match self {
            Draw::Fill { at, .. } | Draw::Polygon { at, .. } => at,
        }
    }
}

/// A block's side: what a frame's change is found in.
const BLOCK: i32 = 32;
/// The most rectangles a frame's damage is presented as.
const DAMAGES: usize = 4;
/// Made tiles past this many pixels are made anew.
const MADE_AREA: usize = 8 << 20;
/// A triangle is at most 2048 pixels across.
const TRIANGLE_SIDE: i32 = 1024;

#[derive(Default)]
pub struct Canvas {
    size: (i32, i32),
    draws: Vec<Draw>,
    vertices: Vec<Vertex>,
    /// Each block's draws of this frame and the last, hashed in order.
    blocks: Vec<u64>,
    shown: Vec<u64>,
    /// The tiles of shapes, by what they are of; a sprite's tiles are its caller's atlas's.
    made: Atlas,
    keys: HashMap<Key, Tile>,
}

/// Where a polygon's texture comes from.
#[derive(Clone, Copy, PartialEq)]
enum Source {
    Made,
    Sprite,
}

impl Canvas {
    /// A new frame of the size, empty (black where nothing is drawn).
    pub fn begin(&mut self, width: i32, height: i32) {
        if self.size != (width, height) {
            self.size = (width, height);
            self.shown.clear();
        }
        self.draws.clear();
        self.vertices.clear();
        let blocks = (width.max(1) as usize).div_ceil(BLOCK as usize) * (height.max(1) as usize).div_ceil(BLOCK as usize);
        self.blocks.clear();
        self.blocks.resize(blocks, 0xcbf2_9ce4_8422_2325);
        if self.made.area() > MADE_AREA {
            self.made.clear();
            self.keys.clear();
        }
    }

    /// The next frame is drawn whole (a window black after a resize).
    pub fn invalidate(&mut self) {
        self.shown.clear();
    }

    pub fn quad(&mut self, quad: &Quad) {
        let at = quad.rect.snapped();
        let clip = quad.clip.snapped();
        if at.intersect(&clip).is_empty() {
            return;
        }
        // A hairline stays one pixel.
        let widths = quad.border_widths.map(|width| if width > 0.0 { width.round().max(1.0) as i32 } else { 0 });
        let half = at.width().min(at.height()) as f32 / 2.0;
        let radii = quad.radii.map(|radius| (radius.clamp(0.0, half) * 4.0).round() / 4.0);
        let bordered = quad.border.a > 0.0 && widths.iter().any(|&width| width > 0);
        let rounded = radii.iter().any(|&radius| radius > 0.0);
        if !rounded {
            self.patch(at, None, &quad.fill, at, clip);
            if bordered {
                self.border(at, widths, [0; 4], quad, clip);
            }
            return;
        }
        let [top, right, bottom, left] = if bordered { widths } else { [0; 4] };
        // Each corner's cell: its curve and the borders beside it.
        let cells = [(radii[0], left, top), (radii[1], right, top), (radii[2], right, bottom), (radii[3], left, bottom)];
        let sides = cells.map(|(radius, across, down)| if radius > 0.0 { (radius.ceil() as i32).max(across).max(down) } else { 0 });
        // An odd size's middle row and column are the left and upper corners'.
        let place = |index: usize| {
            let side = sides[index];
            let (right, lower) = (index == 1 || index == 2, index >= 2);
            let (beside, above) = (sides[[0, 0, 3, 3][index]], sides[[0, 1, 1, 0][index]]);
            let width = if right { side.min(at.width() - beside) } else { side };
            let height = if lower { side.min(at.height() - above) } else { side };
            let left = if right { at.right - width } else { at.left };
            let top = if lower { at.bottom - height } else { at.top };
            Box::new(left, top, width, height)
        };
        let alpha = (quad.border.a.clamp(0.0, 1.0) * 255.0).round() / 255.0;
        for (index, &(radius, across, down)) in cells.iter().enumerate() {
            let side = sides[index];
            if side == 0 {
                continue;
            }
            let (across, down) = (across as f32, down as f32);
            let ring = move |x: f32, y: f32| {
                if across == 0.0 && down == 0.0 { 0.0 } else { shapes::corner_border(x, y, radius, across, down) }
            };
            // Two draws, the fill and the border over it, that together are the shader's one: the
            // fill's coverage is what is left of the pixel's under the border's.
            let kind = if across == 0.0 && down == 0.0 { CORNER } else { CORNER_UNDER };
            let numbers = [side as u32, radius.to_bits(), across.to_bits(), down.to_bits(), if kind == CORNER { 0 } else { alpha.to_bits() }, 0, 0, 0];
            let under = self.made((kind, numbers), side, side, |x, y| {
                let outer = shapes::corner(x, y, radius);
                let over = ring(x, y) * alpha;
                if outer * over >= 1.0 { 0.0 } else { outer * (1.0 - over) / (1.0 - outer * over) }
            });
            let flip = (index == 1 || index == 2, index >= 2);
            let cell = place(index);
            if let Some(tile) = under {
                self.patch(cell, Some((Tile { width: cell.width(), height: cell.height(), ..tile }, flip)), &quad.fill, at, clip);
            }
            if kind == CORNER_UNDER {
                let numbers = [side as u32, radius.to_bits(), across.to_bits(), down.to_bits(), 0, 0, 0, 0];
                let over = self.made((CORNER_RING, numbers), side, side, |x, y| shapes::corner(x, y, radius) * ring(x, y));
                if let Some(tile) = over {
                    self.patch(cell, Some((Tile { width: cell.width(), height: cell.height(), ..tile }, flip)), &Fill::Solid(quad.border), at, clip);
                }
            }
        }
        // Between the corners: rows cut wherever a corner ends.
        let mut cuts = [at.top, at.top + sides[0], at.top + sides[1], at.bottom - sides[2], at.bottom - sides[3], at.bottom];
        cuts.sort_unstable();
        for rows in cuts.windows(2) {
            let (top, bottom) = (rows[0], rows[1]);
            if top >= bottom {
                continue;
            }
            let edge = |upper: i32, lower: i32| {
                if top < at.top + upper { upper } else if bottom > at.bottom - lower { lower } else { 0 }
            };
            let (from, to) = (at.left + edge(sides[0], sides[3]), at.right - edge(sides[1], sides[2]));
            self.patch(Box { left: from, top, right: to, bottom }, None, &quad.fill, at, clip);
        }
        if bordered {
            self.border(at, widths, sides, quad, clip);
        }
    }

    /// A border's straight sides, between its corners' cells.
    fn border(&mut self, at: Box, [top, right, bottom, left]: [i32; 4], corners: [i32; 4], quad: &Quad, clip: Box) {
        // The top and bottom sides have the square corners; the others lie between them.
        let below = |corner: i32| if corner > 0 { corner } else { top };
        let above = |corner: i32| if corner > 0 { corner } else { bottom };
        let sides = [
            (Box { left: at.left + corners[0], top: at.top, right: at.right - corners[1], bottom: at.top + top }, true, top),
            (Box { left: at.left + corners[3], top: at.bottom - bottom, right: at.right - corners[2], bottom: at.bottom }, true, bottom),
            (Box { left: at.left, top: at.top + below(corners[0]), right: at.left + left, bottom: at.bottom - above(corners[3]) }, false, left),
            (Box { left: at.right - right, top: at.top + below(corners[1]), right: at.right, bottom: at.bottom - above(corners[2]) }, false, right),
        ];
        let colour = Fill::Solid(quad.border);
        for (side, across, width) in sides {
            if width == 0 || side.is_empty() {
                continue;
            }
            if !quad.dashed {
                self.patch(side, None, &colour, at, clip);
                continue;
            }
            // Dashes twice the width, a width apart, both ends a dash.
            let length = if across { side.width() } else { side.height() };
            let gaps = ((length - 2 * width) as f32 / (3 * width) as f32).round().max(0.0);
            let period = if gaps > 0.0 { (length - 2 * width) as f32 / gaps } else { length as f32 };
            for dash in 0..=gaps as i32 {
                let start = (dash as f32 * period).round() as i32;
                let end = (start + 2 * width).min(length);
                let part = if across {
                    Box { left: side.left + start, right: side.left + end, ..side }
                } else {
                    Box { top: side.top + start, bottom: side.top + end, ..side }
                };
                self.patch(part, None, &colour, at, clip);
            }
        }
    }

    pub fn shadow(&mut self, shadow: &Shadow) {
        let clip = shadow.clip.snapped();
        let rect = shadow.rect.snapped();
        let sigma = (shadow.blur * 4.0).round() / 4.0;
        if sigma <= 0.0 && shadow.kind == ShadowKind::Drop {
            self.quad(&Quad {
                rect: shadow.rect, clip: shadow.clip, fill: Fill::Solid(shadow.colour), radii: shadow.radii,
                border_widths: [0.0; 4], border: Colour::default(), dashed: false,
            });
            return;
        }
        let sigma = sigma.max(0.25);
        let margin = (3.0 * sigma).ceil() as i32;
        let spread = Box { left: rect.left - margin, top: rect.top - margin, right: rect.right + margin, bottom: rect.bottom + margin };
        let clamped = |radii: Corners, of: &Box| {
            let half = (of.width().min(of.height()) as f32 / 2.0).max(0.0);
            radii.map(|radius| radius.clamp(0.0, half))
        };
        let radii = clamped(shadow.radii, &rect);
        let (at, element, element_radii) = match shadow.kind {
            ShadowKind::Drop => (spread, None, [0.0; 4]),
            ShadowKind::Outside { element, radii } => (spread, Some(element.snapped()), clamped(radii, &element.snapped())),
            ShadowKind::Inset { element, radii } => (element.snapped(), Some(element.snapped()), clamped(radii, &element.snapped())),
        };
        if at.intersect(&clip).is_empty() || shadow.colour.a <= 0.0 {
            return;
        }
        // Past `reach` from an edge the coverage changes no more along that axis: the tile has the
        // edges' parts and one column and row between, which are stretched.
        let furthest = |of: &Box| {
            (of.left - at.left).abs().max((of.top - at.top).abs()).max((of.right - at.right).abs()).max((of.bottom - at.bottom).abs())
        };
        let largest = |radii: &Corners| radii.iter().fold(0.0f32, |a, &b| a.max(b)).ceil() as i32;
        let around = element.as_ref().map_or(0, |element| furthest(element) + largest(&element_radii));
        let reach = (furthest(&rect) + margin + largest(&radii)).max(around);
        let (width, height) = (at.width().min(2 * reach + 1), at.height().min(2 * reach + 1));
        let inset = matches!(shadow.kind, ShadowKind::Inset { .. });
        let mut hash = Hash::default();
        // Each shape's place from the edges the tile keeps, not its size where that is stretched.
        for shape in [Some(&rect), element.as_ref()].into_iter().flatten() {
            for edge in [shape.left - at.left, shape.top - at.top, shape.right - at.right, shape.bottom - at.bottom] {
                hash.word(edge as u32);
            }
        }
        for value in radii.iter().chain(&element_radii).chain(&[sigma]) {
            hash.word(value.to_bits());
        }
        hash.word(element.is_some() as u32 * 2 + inset as u32);
        let numbers = [width as u32, height as u32, hash.0 as u32, (hash.0 >> 32) as u32, 0, 0, 0, 0];
        let tile = self.made((SHADOW, numbers), width, height, |x, y| {
            let far = |value: f32, kept: i32, whole: i32| if value > (reach + 1).min(kept) as f32 { value + (whole - kept) as f32 } else { value };
            let (x, y) = (at.left as f32 + far(x, width, at.width()), at.top as f32 + far(y, height, at.height()));
            let blurred = shapes::shadow(
                x - (rect.left + rect.right) as f32 / 2.0,
                y - (rect.top + rect.bottom) as f32 / 2.0,
                rect.width() as f32 / 2.0,
                rect.height() as f32 / 2.0,
                nearest(&radii, &rect, x, y),
                sigma,
            );
            let within = element.map_or(0.0, |element| rounded(&element, &element_radii, x, y));
            if inset { (1.0 - blurred) * within } else { blurred * (1.0 - within) }
        });
        let Some(tile) = tile else { return };
        // The tile's parts along an axis: from, length on the window; from, length in the tile.
        let parts = |whole: i32, kept: i32| {
            if whole == kept {
                return vec![(0, whole, 0, kept)];
            }
            vec![(0, reach, 0, reach), (reach, whole - 2 * reach, reach, 1), (whole - reach, reach, reach + 1, reach)]
        };
        let fill = Fill::Solid(shadow.colour);
        for (top, tall, from_top, tile_tall) in parts(at.height(), height) {
            for &(left, wide, from_left, tile_wide) in &parts(at.width(), width) {
                let part = Tile { x: tile.x + from_left, y: tile.y + from_top, width: tile_wide, height: tile_tall, ..tile };
                self.patch(Box::new(at.left + left, at.top + top, wide, tall), Some((part, (false, false))), &fill, at, clip);
            }
        }
    }

    /// An underline or a line through text.
    pub fn underline(&mut self, rect: Rect, clip: Rect, colour: Colour, thickness: f32, wavy: bool) {
        let clip = clip.snapped();
        let mut at = rect.snapped();
        let fill = Fill::Solid(colour);
        if !wavy {
            at.bottom = at.top + (thickness.round() as i32).max(1);
            self.patch(at, None, &fill, at, clip);
            return;
        }
        let (width, height) = (at.width(), at.height().max(3));
        let tile = self.made((WAVE, [width as u32, height as u32, thickness.to_bits(), 0, 0, 0, 0, 0]), width, height, |x, y| {
            shapes::wave(x, y, height as f32, thickness)
        });
        if let Some(tile) = tile {
            self.patch(Box::new(at.left, at.top, width, height), Some((tile, (false, false))), &fill, at, clip);
        }
    }

    /// Triangles in GPUI's way (a curve's by its (s, t)), as one shape of the fill.
    pub fn path(&mut self, vertices: &[PathVertex], bounds: Rect, clip: Rect, fill: &Fill) {
        let clip = clip.snapped().intersect(&Box::new(0, 0, self.size.0, self.size.1));
        let whole = Box {
            left: bounds.x.floor() as i32,
            top: bounds.y.floor() as i32,
            right: (bounds.x + bounds.width).ceil() as i32,
            bottom: (bounds.y + bounds.height).ceil() as i32,
        };
        let at = whole.intersect(&clip);
        if at.is_empty() {
            return;
        }
        // The same path at another whole pixel is the same tile.
        let (mut low, mut high) = (Hash::default(), Hash::default());
        high.word(1);
        for vertex in vertices {
            for value in [vertex.x - at.left as f32, vertex.y - at.top as f32, vertex.s, vertex.t] {
                low.word(value.to_bits());
                high.word(value.to_bits());
            }
        }
        let (low, high) = (low.0, high.0);
        let numbers = [low as u32, (low >> 32) as u32, high as u32, (high >> 32) as u32, at.width() as u32, at.height() as u32, vertices.len() as u32, 0];
        let key = (PATH, numbers);
        let tile = self.keys.get(&key).copied().or_else(|| {
            let coverage = shapes::path(vertices, at.left, at.top, at.width(), at.height());
            let tile = self.made.insert_coverage(at.width(), at.height(), &coverage)?;
            self.keys.insert(key, tile);
            Some(tile)
        });
        if let Some(tile) = tile {
            self.patch(at, Some((tile, (false, false))), fill, bounds.snapped(), clip);
        }
    }

    /// A coverage tile of `sprites` tinted, its top left at a whole pixel: a glyph.
    pub fn glyph(&mut self, tile: &Tile, x: f32, y: f32, clip: Rect, colour: Colour) {
        let at = Box::new(x.round() as i32, y.round() as i32, tile.width, tile.height);
        self.textured(at, tile, (false, false), colour.packed(), Source::Sprite, clip.snapped());
    }

    /// A tile of `sprites` scaled into the rectangle and moved by `transform` (GPUI's: rows of
    /// rotation and scale, and the move), its corners rounded: an icon, an image.
    #[allow(clippy::too_many_arguments)]
    pub fn sprite(
        &mut self, sprites: &Atlas, tile: &Tile, rect: Rect, transform: Option<([[f32; 2]; 2], [f32; 2])>, clip: Rect,
        radii: Corners, grey: bool, colour: Colour,
    ) {
        let plain = radii.iter().all(|&radius| radius <= 0.0) && !grey && transform.is_none();
        let at = rect.snapped();
        if plain && at.width() == tile.width && at.height() == tile.height {
            self.textured(at, tile, (false, false), colour.packed(), Source::Sprite, clip.snapped());
            return;
        }
        let (matrix, shift) = transform.unwrap_or(([[1.0, 0.0], [0.0, 1.0]], [0.0, 0.0]));
        let place = |x: f32, y: f32| {
            (matrix[0][0] * x + matrix[0][1] * y + shift[0], matrix[1][0] * x + matrix[1][1] * y + shift[1])
        };
        let ends = [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)].map(|(x, y)| place(rect.x + x * rect.width, rect.y + y * rect.height));
        let least = |of: fn(&(f32, f32)) -> f32| ends.iter().map(of).fold(f32::MAX, f32::min);
        let most = |of: fn(&(f32, f32)) -> f32| ends.iter().map(of).fold(f32::MIN, f32::max);
        // An unmoved sprite's edges on whole pixels, a moved one's box around it.
        let at = if transform.is_none() {
            at
        } else {
            Box {
                left: least(|end| end.0).floor() as i32,
                top: least(|end| end.1).floor() as i32,
                right: most(|end| end.0).ceil() as i32,
                bottom: most(|end| end.1).ceil() as i32,
            }
        };
        let rect = if transform.is_none() {
            Rect { x: at.left as f32, y: at.top as f32, width: at.width() as f32, height: at.height() as f32 }
        } else {
            rect
        };
        let determinant = matrix[0][0] * matrix[1][1] - matrix[0][1] * matrix[1][0];
        let whole = Box::new(0, 0, self.size.0, self.size.1);
        if at.intersect(&clip.snapped()).intersect(&whole).is_empty() || determinant == 0.0 {
            return;
        }
        let half = rect.width.min(rect.height) / 2.0;
        let radii = radii.map(|radius| radius.clamp(0.0, half));
        let mut shape = Hash::default();
        let origin = place(rect.x, rect.y);
        for value in [origin.0 - at.left as f32, origin.1 - at.top as f32, rect.width, rect.height].iter().chain(matrix.as_flattened()).chain(&radii) {
            // To a sixteenth, so that a move by whole pixels is the same tile.
            shape.word(((value * 16.0).round() as i32) as u32);
        }
        let numbers = [tile.serial, shape.0 as u32, (shape.0 >> 32) as u32, at.width() as u32, at.height() as u32, u32::from(grey), 0, 0];
        let key = (SAMPLED, numbers);
        if !self.keys.contains_key(&key) {
            let (step_x, step_y) = (tile.width as f32 / rect.width, tile.height as f32 / rect.height);
            let span = (
                (matrix[1][1] / determinant * step_x).hypot(matrix[0][1] / determinant * step_x),
                (matrix[1][0] / determinant * step_y).hypot(matrix[0][0] / determinant * step_y),
            );
            let pixels = (0..at.height()).flat_map(|y| (0..at.width()).map(move |x| (x, y))).map(|(x, y)| {
                let (px, py) = ((at.left + x) as f32 + 0.5 - shift[0], (at.top + y) as f32 + 0.5 - shift[1]);
                let from_x = (matrix[1][1] * px - matrix[0][1] * py) / determinant - rect.x;
                let from_y = (matrix[0][0] * py - matrix[1][0] * px) / determinant - rect.y;
                let mut pixel = averaged(sprites, tile, from_x * step_x, from_y * step_y, span.0, span.1);
                let nearest = match (from_x < rect.width / 2.0, from_y < rect.height / 2.0) {
                    (true, true) => radii[0],
                    (false, true) => radii[1],
                    (false, false) => radii[2],
                    (true, false) => radii[3],
                };
                let (in_x, in_y) = (from_x.min(rect.width - from_x), from_y.min(rect.height - from_y));
                if in_x < nearest && in_y < nearest {
                    pixel.a *= shapes::corner(in_x, in_y, nearest);
                }
                if grey {
                    let level = 0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b;
                    pixel = Colour { r: level, g: level, b: level, a: pixel.a };
                }
                pixel.packed()
            });
            let Some(sampled) = self.made.insert_pixels(at.width(), at.height(), pixels) else { return };
            self.keys.insert(key, sampled);
        }
        let sampled = self.keys[&key];
        self.textured(at, &sampled, (false, false), colour.packed(), Source::Made, clip.snapped());
    }

    /// The tile of a shape, made from its coverage the first time it is asked for.
    fn made(&mut self, key: Key, width: i32, height: i32, coverage: impl Fn(f32, f32) -> f32) -> Option<Tile> {
        if let Some(tile) = self.keys.get(&key) {
            return Some(*tile);
        }
        let mut bytes = Vec::with_capacity((width.max(0) * height.max(0)) as usize);
        for y in 0..height {
            for x in 0..width {
                bytes.push((coverage(x as f32 + 0.5, y as f32 + 0.5).clamp(0.0, 1.0) * 255.0).round() as u8);
            }
        }
        let tile = self.made.insert_coverage(width, height, &bytes)?;
        self.keys.insert(key, tile);
        Some(tile)
    }

    /// A rectangle of a fill that spans `whole`, through a coverage tile, mirrored or not.
    fn patch(&mut self, at: Box, coverage: Option<(Tile, (bool, bool))>, fill: &Fill, whole: Box, clip: Box) {
        let shown = at.intersect(&clip);
        if shown.is_empty() {
            return;
        }
        match *fill {
            Fill::Solid(colour) => {
                let colour = colour.packed();
                if colour >> 24 == 0 {
                    return;
                }
                match coverage {
                    Some((tile, flip)) => self.textured(at, &tile, flip, colour, Source::Made, clip),
                    None => self.fill(shown, colour),
                }
            }
            Fill::Stripes { colour, width, interval } => {
                // The pattern's own tile; a rounded corner's coverage is not taken with it.
                let shown = shown.intersect(&Box::new(0, 0, self.size.0, self.size.1));
                let (from_x, from_y) = ((shown.left - whole.left) as f32, (shown.top - whole.top) as f32);
                let numbers = [
                    shown.width() as u32, shown.height() as u32, from_x.to_bits(), from_y.to_bits(), width.to_bits(), interval.to_bits(), 0, 0,
                ];
                let tile = self.made((STRIPES, numbers), shown.width(), shown.height(), |x, y| {
                    shapes::stripes(from_x + x, from_y + y, width, interval)
                });
                if let Some(tile) = tile {
                    self.textured(shown, &tile, (false, false), colour.packed(), Source::Made, clip);
                }
            }
            Fill::Gradient { angle, stops, oklab } => self.gradient(at, coverage, angle, stops, oklab, whole, clip),
        }
    }

    fn fill(&mut self, at: Box, colour: u32) {
        let at = at.intersect(&Box::new(0, 0, self.size.0, self.size.1));
        if at.is_empty() || colour >> 24 == 0 {
            return;
        }
        if colour >> 24 < 0xFF {
            // whitney's fill replaces what is under it; its triangles go over.
            self.untextured(at, colour);
            return;
        }
        let mut hash = Hash::default();
        for word in [at.left, at.top, at.right, at.bottom, colour as i32] {
            hash.word(word as u32);
        }
        self.push(Draw::Fill { at, colour }, hash);
    }

    fn untextured(&mut self, at: Box, colour: u32) {
        for part in pieces(at) {
            let corner = |x: i32, y: i32| Vertex { x: x as f32, y: y as f32, u: 0.0, v: 0.0, colour };
            let corners = [
                corner(part.left, part.top),
                corner(part.right, part.top),
                corner(part.right, part.bottom),
                corner(part.left, part.bottom),
            ];
            self.polygon(&corners, None, part);
        }
    }

    /// A rectangle through a tile, tinted. A tile of one column or row is stretched along it.
    fn textured(&mut self, at: Box, tile: &Tile, flip: (bool, bool), colour: u32, source: Source, clip: Box) {
        let (mut u0, mut u1) = (tile.x as f32, (tile.x + tile.width) as f32);
        let (mut v0, mut v1) = (tile.y as f32, (tile.y + tile.height) as f32);
        if flip.0 {
            std::mem::swap(&mut u0, &mut u1);
        }
        if flip.1 {
            std::mem::swap(&mut v0, &mut v1);
        }
        for part in pieces(at) {
            let u = |x: i32| u0 + (u1 - u0) * (x - at.left) as f32 / at.width() as f32;
            let v = |y: i32| v0 + (v1 - v0) * (y - at.top) as f32 / at.height() as f32;
            let corner = |x: i32, y: i32| Vertex { x: x as f32, y: y as f32, u: u(x), v: v(y), colour };
            let corners = [
                corner(part.left, part.top),
                corner(part.right, part.top),
                corner(part.right, part.bottom),
                corner(part.left, part.bottom),
            ];
            self.polygon(&corners, Some((tile, source)), part.intersect(&clip));
        }
    }

    fn polygon(&mut self, corners: &[Vertex], tile: Option<(&Tile, Source)>, at: Box) {
        let at = at.intersect(&Box::new(0, 0, self.size.0, self.size.1));
        if at.is_empty() {
            return;
        }
        let mut hash = Hash::default();
        for word in [at.left, at.top, at.right, at.bottom] {
            hash.word(word as u32);
        }
        hash.word(tile.map_or(0, |(tile, source)| tile.serial * 2 + u32::from(source == Source::Made)));
        for corner in corners {
            for value in [corner.x, corner.y, corner.u, corner.v] {
                hash.word(value.to_bits());
            }
            hash.word(corner.colour);
        }
        let first = self.vertices.len();
        self.vertices.extend_from_slice(corners);
        let texture = tile.map(|(tile, source)| tile.texture * 2 + u32::from(source == Source::Made));
        self.push(Draw::Polygon { at, first, count: corners.len(), texture }, hash);
    }

    /// A rectangle of a gradient that spans `whole`: cut where the gradient's colours stop changing
    /// evenly, each part a polygon with the colours at its corners.
    #[allow(clippy::too_many_arguments)]
    fn gradient(
        &mut self, at: Box, coverage: Option<(Tile, (bool, bool))>, angle: f32, stops: [(f32, Colour); 2], oklab: bool, whole: Box, clip: Box,
    ) {
        let (width, height) = (whole.width() as f32, whole.height() as f32);
        let radians = (angle.rem_euclid(360.0) - 90.0).to_radians();
        let (mut dx, mut dy) = (radians.cos(), radians.sin());
        if width > height {
            dy *= height / width;
        } else {
            dx *= width / height;
        }
        let length = dx.hypot(dy);
        let (dx, dy) = (dx / length, dy / length);
        let (extent, half) = if dx.abs() > dy.abs() { (width, width / 2.0) } else { (height, height / 2.0) };
        let [(start, from), (end, to)] = stops;
        let range = if (end - start).abs() < 1e-6 { 1e-6 } else { end - start };
        let along = |x: f32, y: f32| {
            let t = (x - whole.left as f32 - width / 2.0) * dx + (y - whole.top as f32 - height / 2.0) * dy;
            ((t + half) / extent - start) / range
        };
        let shade = |t: f32| {
            let t = t.clamp(0.0, 1.0);
            if oklab { from.mix_oklab(&to, t) } else { from.mix(&to, t) }.packed()
        };
        // Oklab's mix is no straight line in RGB: short ones.
        let bands = if oklab { 16 } else { 1 };
        let mut cuts = vec![f32::NEG_INFINITY];
        cuts.extend((0..=bands).map(|band| band as f32 / bands as f32));
        cuts.push(f32::INFINITY);
        for part in pieces(at) {
            let corners = [(part.left, part.top), (part.right, part.top), (part.right, part.bottom), (part.left, part.bottom)]
                .map(|(x, y)| (x as f32, y as f32));
            for cut in cuts.windows(2) {
                let above = clipped(&corners, |point| along(point.0, point.1) - cut[0]);
                let polygon = clipped(&above, |point| cut[1] - along(point.0, point.1));
                if polygon.len() < 3 {
                    continue;
                }
                let vertices: Vec<Vertex> = polygon
                    .iter()
                    .map(|&(x, y)| {
                        let (u, v) = coverage.map_or((0.0, 0.0), |(tile, (flip_x, flip_y))| {
                            let place = |from: f32, size: i32, tile_at: i32, tile_size: i32, flip: bool| {
                                let t = from / size as f32;
                                tile_at as f32 + if flip { 1.0 - t } else { t } * tile_size as f32
                            };
                            (
                                place(x - at.left as f32, at.width(), tile.x, tile.width, flip_x),
                                place(y - at.top as f32, at.height(), tile.y, tile.height, flip_y),
                            )
                        });
                        Vertex { x, y, u, v, colour: shade(along(x, y)) }
                    })
                    .collect();
                self.polygon(&vertices, coverage.as_ref().map(|(tile, _)| (tile, Source::Made)), part.intersect(&clip));
            }
        }
    }

    fn push(&mut self, draw: Draw, hash: Hash) {
        let at = draw.at();
        let columns = (self.size.0 as usize).div_ceil(BLOCK as usize);
        for row in at.top / BLOCK..=(at.bottom - 1) / BLOCK {
            let start = row as usize * columns;
            for block in &mut self.blocks[start + (at.left / BLOCK) as usize..=start + ((at.right - 1) / BLOCK) as usize] {
                *block = (block.rotate_left(5) ^ hash.0).wrapping_mul(0x517c_c1b7_2722_0a95);
            }
        }
        self.draws.push(draw);
    }

    /// The blocks that differ from the frame shown, as a few rectangles.
    fn damage(&self) -> Vec<Box> {
        let whole = Box::new(0, 0, self.size.0, self.size.1);
        if self.shown.len() != self.blocks.len() {
            return vec![whole];
        }
        let columns = (self.size.0 as usize).div_ceil(BLOCK as usize);
        let mut found: Vec<Box> = Vec::new();
        for (row, (now, before)) in self.blocks.chunks(columns).zip(self.shown.chunks(columns)).enumerate() {
            let Some(first) = now.iter().zip(before).position(|(a, b)| a != b) else { continue };
            let last = now.iter().zip(before).rposition(|(a, b)| a != b).unwrap_or(first);
            let run = Box {
                left: first as i32 * BLOCK,
                top: row as i32 * BLOCK,
                right: (last as i32 + 1) * BLOCK,
                bottom: (row as i32 + 1) * BLOCK,
            };
            match found.last_mut() {
                Some(above) if above.bottom == run.top && above.union(&run).area() <= (above.area() + run.area()) * 3 / 2 => {
                    *above = above.union(&run);
                }
                _ => found.push(run),
            }
        }
        // The two that waste least together, until few are left.
        while found.len() > DAMAGES {
            let waste = |at: usize| found[at].union(&found[at + 1]).area() - found[at].area() - found[at + 1].area();
            let least = (0..found.len() - 1).min_by_key(|&at| waste(at)).unwrap_or(0);
            found[least] = found[least].union(&found[least + 1]);
            found.remove(least + 1);
        }
        found.iter().map(|part| part.intersect(&whole)).collect()
    }

    /// Shows the frame where it differs from the last; false where it does nowhere.
    pub fn present(&mut self, window: &mut Window, sprites: &mut Atlas) -> bool {
        let damage = self.damage();
        if damage.is_empty() {
            return false;
        }
        sprites.take_up(window);
        self.made.take_up(window);
        for part in damage {
            self.draw(window, sprites, &part);
            window.present(part.left, part.top, part.width(), part.height());
        }
        std::mem::swap(&mut self.shown, &mut self.blocks);
        true
    }

    /// The draws that reach the part, those of one texture and clip together.
    fn draw(&self, window: &mut Window, sprites: &Atlas, part: &Box) {
        window.fill(part.left, part.top, part.width(), part.height(), 0xFF00_0000);
        let mut indices: Vec<u32> = Vec::new();
        let mut run: Option<(i32, Box, usize)> = None;
        let flush = |window: &mut Window, run: &mut Option<(i32, Box, usize)>, indices: &mut Vec<u32>| {
            if let Some((texture, clip, first)) = run.take() {
                window.triangles(&self.vertices[first..], indices, texture, [clip.left, clip.top, clip.width(), clip.height()]);
                indices.clear();
            }
        };
        for draw in &self.draws {
            let at = draw.at().intersect(part);
            if at.is_empty() {
                continue;
            }
            match *draw {
                Draw::Fill { colour, .. } => {
                    flush(window, &mut run, &mut indices);
                    window.fill(at.left, at.top, at.width(), at.height(), colour);
                }
                Draw::Polygon { first, count, texture, .. } => {
                    let image = match texture {
                        None => -1,
                        Some(texture) => {
                            let atlas = if texture % 2 == 1 { &self.made } else { sprites };
                            match atlas.image(texture / 2) {
                                -1 => continue,
                                image => image,
                            }
                        }
                    };
                    if !matches!(run, Some((last, clip, _)) if last == image && clip == at) {
                        flush(window, &mut run, &mut indices);
                    }
                    let (_, _, start) = *run.get_or_insert((image, at, first));
                    let base = (first - start) as u32;
                    for third in 2..count as u32 {
                        indices.extend([base, base + third - 1, base + third]);
                    }
                }
            }
        }
        flush(window, &mut run, &mut indices);
    }
}

/// A rectangle cut into parts a triangle may span.
fn pieces(at: Box) -> impl Iterator<Item = Box> {
    let (across, down) = ((at.width() - 1) / TRIANGLE_SIDE + 1, (at.height() - 1) / TRIANGLE_SIDE + 1);
    (0..down * across).map(move |part| {
        let (column, row) = (part % across, part / across);
        Box::new(at.left + column * TRIANGLE_SIDE, at.top + row * TRIANGLE_SIDE, TRIANGLE_SIDE, TRIANGLE_SIDE).intersect(&at)
    })
}

/// The radius of the corner nearest to a point.
fn nearest(radii: &Corners, of: &Box, x: f32, y: f32) -> f32 {
    match (x * 2.0 < (of.left + of.right) as f32, y * 2.0 < (of.top + of.bottom) as f32) {
        (true, true) => radii[0],
        (false, true) => radii[1],
        (false, false) => radii[2],
        (true, false) => radii[3],
    }
}

/// A rounded rectangle's coverage.
fn rounded(of: &Box, radii: &Corners, x: f32, y: f32) -> f32 {
    let in_x = (x - of.left as f32).min(of.right as f32 - x);
    let in_y = (y - of.top as f32).min(of.bottom as f32 - y);
    let radius = nearest(radii, of, x, y);
    if in_x < 0.0 || in_y < 0.0 {
        0.0
    } else if in_x < radius && in_y < radius {
        shapes::corner(in_x, in_y, radius)
    } else {
        1.0
    }
}

/// A tile's pixels averaged over a box around a point: linear between its pixels where the box is
/// one, a mean where a larger image is made smaller. Transparent pixels lend no colour.
fn averaged(atlas: &Atlas, tile: &Tile, x: f32, y: f32, across: f32, down: f32) -> Colour {
    let (across, down) = (across.max(1.0), down.max(1.0));
    let (left, right, top, bottom) = (x - across / 2.0, x + across / 2.0, y - down / 2.0, y + down / 2.0);
    let mut sum = Colour::default();
    let mut weights = 0.0;
    for row in top.floor() as i32..bottom.ceil() as i32 {
        let tall = (bottom.min(row as f32 + 1.0) - top.max(row as f32)).max(0.0);
        for column in left.floor() as i32..right.ceil() as i32 {
            let weight = tall * (right.min(column as f32 + 1.0) - left.max(column as f32)).max(0.0);
            // Past the edge the edge's own pixel.
            let pixel = atlas.pixel(tile, column.clamp(0, tile.width - 1), row.clamp(0, tile.height - 1));
            let outside = column < 0 || row < 0 || column >= tile.width || row >= tile.height;
            let part = |shift: u32| ((pixel >> shift) & 0xFF) as f32 / 255.0;
            let alpha = if outside && (x < 0.0 || y < 0.0 || x > tile.width as f32 || y > tile.height as f32) { 0.0 } else { part(24) } * weight;
            sum.r += part(0) * alpha;
            sum.g += part(8) * alpha;
            sum.b += part(16) * alpha;
            sum.a += alpha;
            weights += weight;
        }
    }
    if sum.a <= 0.0 {
        return Colour::default();
    }
    Colour { r: sum.r / sum.a, g: sum.g / sum.a, b: sum.b / sum.a, a: sum.a / weights }
}

/// The part of a convex polygon where `inside` is not negative.
fn clipped(polygon: &[(f32, f32)], inside: impl Fn((f32, f32)) -> f32) -> Vec<(f32, f32)> {
    let mut kept = Vec::with_capacity(polygon.len() + 1);
    for (index, &point) in polygon.iter().enumerate() {
        let before = polygon[(index + polygon.len() - 1) % polygon.len()];
        let (a, b) = (inside(before), inside(point));
        if (a < 0.0) != (b < 0.0) && a.is_finite() && b.is_finite() {
            let t = a / (a - b);
            kept.push((before.0 + (point.0 - before.0) * t, before.1 + (point.1 - before.1) * t));
        }
        if b >= 0.0 {
            kept.push(point);
        }
    }
    kept
}

/// FNV-1a over words.
struct Hash(u64);

impl Default for Hash {
    fn default() -> Self {
        Self(0xcbf2_9ce4_8422_2325)
    }
}

impl Hash {
    fn word(&mut self, word: u32) {
        self.0 = (self.0 ^ u64::from(word)).wrapping_mul(0x0000_0100_0000_01b3);
        self.0 ^= self.0 >> 29;
    }
}
