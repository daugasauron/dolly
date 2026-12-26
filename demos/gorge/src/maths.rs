//! Matrices by columns, as WGSL has them. Depth is 1 at the near plane and 0 far away.
use crate::world::V3;
pub type M4 = [f32; 16];

pub fn multiply(a: &M4, b: &M4) -> M4 {
    std::array::from_fn(|n| (0..4).map(|k| a[k * 4 + n % 4] * b[n / 4 * 4 + k]).sum())
}
pub fn inverse(m: &M4) -> M4 {
    let mut a: [[f64; 8]; 4] = std::array::from_fn(|r| std::array::from_fn(|c| if c < 4 { m[c * 4 + r] as f64 } else { (c - 4 == r) as u8 as f64 }));
    for i in 0..4 {
        let best = (i..4).max_by(|x, y| a[*x][i].abs().total_cmp(&a[*y][i].abs())).unwrap();
        a.swap(i, best);
        let by = a[i][i];
        a[i].iter_mut().for_each(|v| *v /= by);
        for r in 0..4 { if r != i { let by = a[r][i]; for c in 0..8 { a[r][c] -= by * a[i][c]; } } }
    }
    std::array::from_fn(|n| a[n % 4][4 + n / 4] as f32)
}
/// From half its width and height a metre away; SHIFT moves the picture.
pub fn perspective(hx: f32, hy: f32, near: f32, shift: [f32; 2]) -> M4 {
    [1.0 / hx, 0.0, 0.0, 0.0, 0.0, 1.0 / hy, 0.0, 0.0, shift[0], shift[1], 0.0, 1.0, 0.0, 0.0, near, 0.0]
}
fn dot(a: V3, b: V3) -> f32 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
pub fn cross(a: V3, b: V3) -> V3 { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
pub fn unit(a: V3) -> V3 { let l = dot(a, a).sqrt(); a.map(|v| v / l) }
pub fn looking(eye: V3, right: V3, up: V3, ahead: V3) -> M4 {
    [right[0], up[0], ahead[0], 0.0, right[1], up[1], ahead[1], 0.0, right[2], up[2], ahead[2], 0.0, -dot(right, eye), -dot(up, eye), -dot(ahead, eye), 1.0]
}
/// The sun's view of what is within R of MIDDLE, moved by whole texels so that its shadows' edges stand still.
pub fn sun_matrix(sun: V3, middle: V3, r: f32, side: f32) -> M4 {
    let ahead = sun.map(|v| -v);
    let right = unit(cross([0.0, 1.0, 0.0], ahead));
    let up = cross(ahead, right);
    let texel = 2.0 * r / side;
    let (x, y) = ((dot(middle, right) / texel).round() * texel, (dot(middle, up) / texel).round() * texel);
    let deep = 120.0;
    let z = dot(middle, ahead) - deep;
    let eye: V3 = std::array::from_fn(|i| right[i] * x + up[i] * y + ahead[i] * z);
    let sight = looking(eye, right, up, ahead);
    let flat: M4 = [1.0 / r, 0.0, 0.0, 0.0, 0.0, 1.0 / r, 0.0, 0.0, 0.0, 0.0, -1.0 / (2.0 * deep), 0.0, 0.0, 0.0, 1.0, 1.0];
    multiply(&flat, &sight)
}
