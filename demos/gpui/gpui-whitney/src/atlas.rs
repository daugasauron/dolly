//! Tiles of pixels packed into textures, kept here and taken up to whitney's images when a frame is
//! drawn. A coverage tile is white with the coverage as its alpha: a vertex's colour tints it.

use crate::window::Window;
use etagere::{size2, AllocId, BucketedAtlasAllocator};

/// A texture's side; a larger tile has a texture of its own.
const SIDE: i32 = 1024;

/// A tile: its texture, its place there, and a number no other tile has had (the pixels at a place
/// change when another tile takes it).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Tile {
    pub texture: u32,
    pub allocation: u32,
    pub serial: u32,
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
}

struct Texture {
    allocator: BucketedAtlasAllocator,
    width: usize,
    pixels: Vec<u32>,
    /// Rows changed since the image was written.
    stale: Option<(usize, usize)>,
    image: Option<i32>,
    tiles: usize,
}

#[derive(Default)]
pub struct Atlas {
    textures: Vec<Option<Texture>>,
    /// Images whose textures went, to release at the next frame.
    released: Vec<i32>,
    serial: u32,
}

impl Atlas {
    /// Coverage, a byte a pixel.
    pub fn insert_coverage(&mut self, width: i32, height: i32, coverage: &[u8]) -> Option<Tile> {
        self.insert(width, height, coverage.iter().map(|&alpha| u32::from(alpha) << 24 | 0xFF_FFFF))
    }

    /// Pixels in RGBA with straight alpha, red in the low byte.
    pub fn insert_pixels(&mut self, width: i32, height: i32, pixels: impl IntoIterator<Item = u32>) -> Option<Tile> {
        self.insert(width, height, pixels.into_iter())
    }

    fn insert(&mut self, width: i32, height: i32, mut pixels: impl Iterator<Item = u32>) -> Option<Tile> {
        if width <= 0 || height <= 0 {
            return None;
        }
        let (texture, allocation) = self.allocate(width, height)?;
        self.serial += 1;
        let place = allocation.rectangle.min;
        let to = self.textures[texture].as_mut()?;
        to.tiles += 1;
        for row in place.y as usize..(place.y + height) as usize {
            let start = row * to.width + place.x as usize;
            for (pixel, from) in to.pixels[start..start + width as usize].iter_mut().zip(&mut pixels) {
                *pixel = from;
            }
        }
        let (top, bottom) = to.stale.unwrap_or((usize::MAX, 0));
        to.stale = Some((top.min(place.y as usize), bottom.max((place.y + height) as usize)));
        Some(Tile {
            texture: texture as u32,
            allocation: allocation.id.serialize(),
            serial: self.serial,
            x: place.x,
            y: place.y,
            width,
            height,
        })
    }

    fn allocate(&mut self, width: i32, height: i32) -> Option<(usize, etagere::Allocation)> {
        let size = size2(width, height);
        for (index, texture) in self.textures.iter_mut().enumerate() {
            if let Some(allocation) = texture.as_mut().and_then(|texture| texture.allocator.allocate(size)) {
                return Some((index, allocation));
            }
        }
        let side = size2(width.max(SIDE), height.max(SIDE));
        let mut texture = Texture {
            allocator: BucketedAtlasAllocator::new(side),
            width: side.width as usize,
            pixels: vec![0; side.area() as usize],
            stale: None,
            image: None,
            tiles: 0,
        };
        let allocation = texture.allocator.allocate(size)?;
        let index = self.textures.iter().position(Option::is_none).unwrap_or_else(|| {
            self.textures.push(None);
            self.textures.len() - 1
        });
        self.textures[index] = Some(texture);
        Some((index, allocation))
    }

    pub fn remove(&mut self, tile: Tile) {
        let Some(slot) = self.textures.get_mut(tile.texture as usize) else { return };
        let Some(texture) = slot else { return };
        texture.allocator.deallocate(AllocId::deserialize(tile.allocation));
        texture.tiles -= 1;
        if texture.tiles == 0 {
            self.released.extend(texture.image);
            *slot = None;
        }
    }

    pub fn clear(&mut self) {
        self.released.extend(self.textures.drain(..).flatten().filter_map(|texture| texture.image));
    }

    /// The textures' pixels in all.
    pub fn area(&self) -> usize {
        self.textures.iter().flatten().map(|texture| texture.pixels.len()).sum()
    }

    /// A pixel of a tile; what is outside it is clear.
    pub(crate) fn pixel(&self, tile: &Tile, x: i32, y: i32) -> u32 {
        if x < 0 || y < 0 || x >= tile.width || y >= tile.height {
            return 0;
        }
        self.textures[tile.texture as usize]
            .as_ref()
            .map_or(0, |texture| texture.pixels[(tile.y + y) as usize * texture.width + (tile.x + x) as usize])
    }

    /// Each texture's changed rows up to its image, made at its first use.
    pub(crate) fn take_up(&mut self, window: &mut Window) {
        for image in self.released.drain(..) {
            window.release_image(image);
        }
        for texture in self.textures.iter_mut().flatten() {
            let Some((top, bottom)) = texture.stale.take() else { continue };
            let height = texture.pixels.len() / texture.width;
            let image = *texture.image.get_or_insert_with(|| window.image(texture.width as i32, height as i32));
            window.write_rows(image, texture.width, top, &texture.pixels[top * texture.width..bottom * texture.width]);
        }
    }

    pub(crate) fn image(&self, texture: u32) -> i32 {
        self.textures.get(texture as usize).and_then(Option::as_ref).and_then(|texture| texture.image).unwrap_or(-1)
    }
}
