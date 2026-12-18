/* Presents gpu@0 frames, a colour changing each frame, as fast as gpu@0 takes them, until
 * interrupted. Prints "GPU presenting" once the first frame is submitted. */
#include <dolly/gpu.h>
#include <stdio.h>

static const char code[] =
  "@group(0) @binding(0) var<storage, read> tint: array<f32, 4>;\n"
  "@vertex fn vertex(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {\n"
  "  return vec4f(f32(i & 1u) * 4.0 - 1.0, f32(i >> 1u) * 4.0 - 1.0, 0.0, 1.0);\n}\n"
  "@fragment fn fragment() -> @location(0) vec4f { return vec4f(tint[0], 0.3, 0.5, 1.0); }\n";

int main(void) {
  static dolly_gpu g;
  if (dolly_gpu_open(&g, 640, 400) < 0) return 1;
  dolly_gpu_begin(&g);
  dolly_gpu_shader(&g, 1, code);
  dolly_gpu_pipeline(&g, 2, 1, "vertex", "fragment", 0);
  dolly_gpu_buffer(&g, 3, 16, 128 | 8);
  uint64_t buffers[1] = {3}, sizes[1] = {16};
  dolly_gpu_group(&g, 4, 2, 1, buffers, sizes);
  if (dolly_gpu_batch(&g) < 0) return 1;
  for (unsigned frame = 0;; frame++) {
    float tint[4] = {(frame % 60) / 60.0f, 0, 0, 0};
    dolly_gpu_begin(&g);
    dolly_gpu_write(&g, 3, tint, sizeof tint);
    dolly_gpu_draw(&g, 2, 4, 3, 1, 640, 400, 1);
    dolly_gpu_submit(&g);
    if (dolly_gpu_batch(&g) < 0) return 1;
    if (frame == 0) { puts("GPU presenting"); fflush(stdout); }
  }
}
