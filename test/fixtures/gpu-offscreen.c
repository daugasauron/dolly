// gpu@0's offscreen surface through libdolly-gpu: this program defines dolly_gpu_window_frame, so
// its surface opens offscreen (OPEN_OFFSCREEN) and the page never shows it. A pass clears it to
// red, and the frame comes back to the hook, read by READ of handle 0. That READ is refused on a
// scope without an offscreen surface and before a frame. Two more frames, green and blue, come
// back as kept frames: each the newest the GPU has copied, so one of the colours drawn. The
// surface's texture and its two kept frames count in the scope's allocated bytes. While the
// program says its window covers the screen (dolly_gpu_window_covers), the library shows the
// surface on the page (SHOW) and hands the hook no frame; SHOW is refused on a scope without an
// offscreen surface. Shown its newest (SHOW_NEWEST, as a window manager's screen) its presents are
// done at the page's frames; a value past it is refused. With --hold, it stops while shown, for the
// page's check and an interrupt. With --once, it draws one frame, waits until the GPU has done it,
// asks for SHOW and draws no more: that frame is what the page shows.
#include <dolly/gpu.h>
#include <assert.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static unsigned frames, frame_width, frame_height, frame_bgra;
static int covering;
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

int dolly_gpu_window_covers(void) { return covering; }

// A frame cleared to the colour, presented: the library reads it back to the hook.
static void present(dolly_gpu *g, const float colour[4]) {
  dolly_gpu_begin(g);
  unsigned char *p = dolly_gpu_record(g, DOLLY_GPU_BEGIN_RENDER_PASS, 64);
  const uint32_t size = 64, clear = 1;
  memcpy(p + 24, &size, 4);
  memcpy(p + 28, &size, 4);
  memcpy(p + 32, &clear, 4);
  memcpy(p + 40, colour, 16);
  dolly_gpu_record(g, DOLLY_GPU_END_RENDER_PASS, 8);
  dolly_gpu_submit(g);
  assert(dolly_gpu_batch(g) >= 0);
}

// Whether the hook's first pixel is the colour, in the surface's byte order.
static int shows(const float colour[4]) {
  const unsigned char r = colour[0] * 255, g = colour[1] * 255, b = colour[2] * 255;
  const unsigned char expected[4] = {frame_bgra ? b : r, g, frame_bgra ? r : b, 255};
  return memcmp(first, expected, 4) == 0;
}

// Shown by now: said for the page's check, until its interrupt.
static void hold(void) {
  puts("GPU_OFFSCREEN_SHOWN");
  fflush(stdout);
  for (;;) pause();
}

int main(int argc, char **argv) {
  static dolly_gpu plain, offscreen;
  const float red[4] = {1, 0, 0, 1}, green[4] = {0, 1, 0, 1}, blue[4] = {0, 0, 1, 1};
  if (argc > 1 && strcmp(argv[1], "--once") == 0) {
    assert(dolly_gpu_open(&offscreen, 64, 64) >= 16);
    present(&offscreen, red);
    assert(dolly_gpu_wait(&offscreen) >= 0);
    assert(dolly_gpu_show(&offscreen, DOLLY_GPU_SHOW_NEWEST) >= 0);
    hold();
  }
  // No surface: the hook is not asked, and READ of handle 0 and SHOW are refused.
  assert(dolly_gpu_open(&plain, 0, 0) >= 16);
  assert(dolly_gpu_read(&plain, 0, 0, 4) == -1 && errno == EINVAL);
  assert(dolly_gpu_show(&plain, 1) == -1 && errno == EINVAL);
  assert(dolly_gpu_close(&plain) >= 0);

  assert(dolly_gpu_open(&offscreen, 64, 64) >= 16);
  const uint64_t before = allocated(&offscreen);
  assert(dolly_gpu_read(&offscreen, 0, 0, 4) == -1 && errno == EINVAL);
  present(&offscreen, red);
  assert(frames == 1 && frame_width == 64 && frame_height == 64 && shows(red));
  // The surface's texture and the kept frame, 64 rows of 256 bytes each.
  assert(allocated(&offscreen) - before == 2 * 64 * 256);
  present(&offscreen, green);
  assert(frames == 2 && (shows(red) || shows(green)));
  present(&offscreen, blue);
  assert(frames == 3 && (shows(red) || shows(green) || shows(blue)));
  // Two kept frames at most, both in the quota.
  assert(allocated(&offscreen) - before == 3 * 64 * 256);
  // Covering the screen: the frame that asks is still kept (red), the ones after are shown, and
  // none comes back.
  covering = 1;
  present(&offscreen, red);
  present(&offscreen, green);
  assert(frames == 3);
  assert(dolly_gpu_show(&offscreen, DOLLY_GPU_SHOW_NEWEST) >= 0);
  present(&offscreen, red);
  present(&offscreen, green);
  assert(frames == 3);
  assert(dolly_gpu_show(&offscreen, DOLLY_GPU_SHOW_NEWEST + 1) == -1 && errno == EINVAL);
  if (argc > 1 && strcmp(argv[1], "--hold") == 0) hold();
  // Uncovered: kept for READ again. The first READ takes a frame kept before, the newest mapped (red,
  // kept as covering began, or blue); then frames of a colour no earlier one had come back, within
  // 120 frames.
  covering = 0;
  present(&offscreen, red);
  assert(frames == 4 && (shows(red) || shows(blue)));
  const float yellow[4] = {1, 1, 0, 1};
  unsigned tries = 0;
  do present(&offscreen, yellow); while (!shows(yellow) && ++tries < 120);
  assert(shows(yellow));
  assert(dolly_gpu_close(&offscreen) >= 0);
  puts("GPU offscreen surface PASS");
  return 0;
}
