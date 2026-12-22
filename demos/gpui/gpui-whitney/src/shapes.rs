//! Coverage of GPUI's shapes at a pixel's centre, as its shaders have it: distances to edges, a
//! blurred rounded rectangle, a wave, stripes, and a path's triangles.

/// Coverage half a pixel either side of an edge, by the signed distance to it (positive outside).
fn soft(distance: f32) -> f32 {
    (0.5 - distance).clamp(0.0, 1.0)
}

/// A corner's coverage: a quarter circle of `radius`, the point from the corner's outer point.
pub fn corner(x: f32, y: f32, radius: f32) -> f32 {
    soft((radius - x).hypot(radius - y) - radius)
}

/// How much of a corner's pixel its border has: outside the ellipse the border's widths leave.
pub fn corner_border(x: f32, y: f32, radius: f32, width: f32, height: f32) -> f32 {
    let (inner_x, inner_y) = (radius - width, radius - height);
    if inner_x <= 0.0 || inner_y <= 0.0 {
        return if x < width || y < height { 1.0 } else { 0.0 };
    }
    let (dx, dy) = (radius - x, radius - y);
    let distance = ((dx / inner_x).hypot(dy / inner_y) - 1.0) * (inner_x + inner_y) * 0.5;
    1.0 - soft(distance)
}

fn erf(value: f32) -> f32 {
    let a = value.abs();
    let r = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;
    value.signum() * (1.0 - 1.0 / (r * r * r * r))
}

/// A rounded rectangle's shadow at a point from its centre: a gaussian's integral over it, exact
/// along x and summed along y.
pub fn shadow(x: f32, y: f32, half_width: f32, half_height: f32, radius: f32, sigma: f32) -> f32 {
    const SAMPLES: usize = 8;
    let (low, high) = (y - half_height, y + half_height);
    let (start, end) = ((-3.0 * sigma).clamp(low, high), (3.0 * sigma).clamp(low, high));
    let step = (end - start) / SAMPLES as f32;
    let scale = std::f32::consts::FRAC_1_SQRT_2 / sigma;
    let mut sum = 0.0;
    for sample in 0..SAMPLES {
        let at = start + step * (sample as f32 + 0.5);
        let past = (half_height - radius - (y - at).abs()).min(0.0);
        let curved = half_width - radius + (radius * radius - past * past).max(0.0).sqrt();
        let across = 0.5 * (erf((x + curved) * scale) - erf((x - curved) * scale));
        let weight = (-at * at / (2.0 * sigma * sigma)).exp() / ((2.0 * std::f32::consts::PI).sqrt() * sigma);
        sum += across * weight * step;
    }
    sum.clamp(0.0, 1.0)
}

/// A wavy underline of `thickness` in a box `height` tall.
pub fn wave(x: f32, y: f32, height: f32, thickness: f32) -> f32 {
    let frequency = std::f32::consts::PI * 2.0 * thickness / height;
    let amplitude = thickness * 0.8 / height;
    let (s, t) = (x / height, y / height - 0.5);
    let slope = (s * frequency).cos() * amplitude * frequency;
    let distance = (t - (s * frequency).sin() * amplitude) / (1.0 + slope * slope).sqrt() * height;
    soft(distance.abs() - thickness * 0.5)
}

/// Diagonal stripes `width` wide, `interval` apart, the point from the pattern's origin.
pub fn stripes(x: f32, y: f32, width: f32, interval: f32) -> f32 {
    let height = width + interval;
    let period = height * std::f32::consts::FRAC_1_SQRT_2;
    let along = ((x + y) * std::f32::consts::FRAC_1_SQRT_2).rem_euclid(period);
    soft(along.min(period - along) - period * (width / height) / 2.0)
}

/// A path's vertex: its point, and its curve's (s, t), inside where s * s < t.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PathVertex {
    pub x: f32,
    pub y: f32,
    pub s: f32,
    pub t: f32,
}

/// A path's coverage in a box of pixels at (left, top), each of 4 by 4 samples inside any triangle.
pub fn path(vertices: &[PathVertex], left: i32, top: i32, width: i32, height: i32) -> Vec<u8> {
    const SIDE: i32 = 4;
    let mut samples = vec![0u16; (width * height) as usize];
    for triangle in vertices.chunks_exact(3) {
        let [a, b, c] = [triangle[0], triangle[1], triangle[2]];
        let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
        if area == 0.0 {
            continue;
        }
        let low_x = a.x.min(b.x).min(c.x).floor() as i32 - left;
        let high_x = a.x.max(b.x).max(c.x).ceil() as i32 - left;
        let low_y = a.y.min(b.y).min(c.y).floor() as i32 - top;
        let high_y = a.y.max(b.y).max(c.y).ceil() as i32 - top;
        for y in low_y.max(0)..high_y.min(height) {
            for x in low_x.max(0)..high_x.min(width) {
                let mut covered = 0;
                for sample in 0..SIDE * SIDE {
                    let px = (left + x) as f32 + ((sample % SIDE) as f32 + 0.5) / SIDE as f32;
                    let py = (top + y) as f32 + ((sample / SIDE) as f32 + 0.5) / SIDE as f32;
                    let wb = ((px - a.x) * (c.y - a.y) - (py - a.y) * (c.x - a.x)) / area;
                    let wc = ((b.x - a.x) * (py - a.y) - (b.y - a.y) * (px - a.x)) / area;
                    let wa = 1.0 - wb - wc;
                    let s = wa * a.s + wb * b.s + wc * c.s;
                    let t = wa * a.t + wb * b.t + wc * c.t;
                    if wa >= 0.0 && wb >= 0.0 && wc >= 0.0 && s * s <= t {
                        covered |= 1 << sample;
                    }
                }
                samples[(y * width + x) as usize] |= covered;
            }
        }
    }
    samples.iter().map(|covered| (covered.count_ones() * 255 / 16) as u8).collect()
}
