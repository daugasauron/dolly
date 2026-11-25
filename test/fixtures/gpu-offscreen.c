// gpu@0's offscreen surface through libdolly-gpu: this program defines dolly_gpu_window_frame, so
// its surface opens offscreen (OPEN_OFFSCREEN) and the page never shows it. A pass clears it to
// red, and the frame comes back to the hook, read by READ of handle 0. That READ is refused on a
// scope without an offscreen surface and before a frame, and the surface's texture and its kept
// frame count in the scope's allocated bytes.
#include <dolly/gpu.h>
#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>

static unsigned frames, frame_width, frame_height, frame_bgra;
static unsigned char first[4];

int dolly_gpu_window_frame(const void *pixels, uint32_t width, uint32_t height, size_t stride, int bgra) {
  (void)stride;
  if (!pixels) return 1;
  frames++;
  frame_width = width;
  frame_height = height;
  frame_bgra = bgra;
  memcpy(first, pixels, 4);
  return 1;
}

static uint64_t allocated(dolly_gpu *g) {
  assert(dolly_gpu_info(g) == 80);
  uint64_t bytes;
  memcpy(&bytes, g->reply + 72, 8);
  return bytes;
}

int main(void) {
  static dolly_gpu plain, offscreen;
  // No surface: the hook is not asked, and READ of handle 0 is refused.
  assert(dolly_gpu_open(&plain, 0, 0) >= 16);
  assert(dolly_gpu_read(&plain, 0, 0, 4) == -1 && errno == EINVAL);
  assert(dolly_gpu_close(&plain) >= 0);

  assert(dolly_gpu_open(&offscreen, 64, 64) >= 16);
  const uint64_t before = allocated(&offscreen);
  assert(dolly_gpu_read(&offscreen, 0, 0, 4) == -1 && errno == EINVAL);
  dolly_gpu_begin(&offscreen);
  unsigned char *p = dolly_gpu_record(&offscreen, DOLLY_GPU_BEGIN_RENDER_PASS, 64);
  const uint32_t size = 64, clear = 1;
  const float red[4] = {1, 0, 0, 1};
  memcpy(p + 24, &size, 4);
  memcpy(p + 28, &size, 4);
  memcpy(p + 32, &clear, 4);
  memcpy(p + 40, red, sizeof(red));
  dolly_gpu_record(&offscreen, DOLLY_GPU_END_RENDER_PASS, 8);
  dolly_gpu_submit(&offscreen);
  assert(dolly_gpu_batch(&offscreen) >= 0);
  assert(frames == 1 && frame_width == 64 && frame_height == 64);
  const unsigned char expected[4] = {frame_bgra ? 0 : 255, 0, frame_bgra ? 255 : 0, 255};
  assert(memcmp(first, expected, 4) == 0);
  // The surface's texture and the kept frame, 64 rows of 256 bytes each.
  assert(allocated(&offscreen) - before == 2 * 64 * 256);
  assert(dolly_gpu_close(&offscreen) >= 0);
  puts("GPU offscreen surface PASS");
  return 0;
}
