/* The window managers' drawing on gpu@0 (compose.h). One pipeline draws every rectangle: its
 * uniforms say where, and whether it is a colour or the pixels of the buffer its group binds,
 * scaled to it. Each window has a buffer and a group over its uniforms' slot; the rectangles of
 * colour have slots and groups of their own, as many as a frame has drawn. A frame's uniforms
 * go in one write, its draws and the SUBMIT that presents them in one packet. */
#include "compose.h"

#include <dolly/display.h>
#include <dolly/gpu.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { UNIFORM = 64, STORAGE = 128, COPY_DST = 8, SLOT = 256, DRAW = 64 };

static dolly_gpu gpu;
/* Composing on the CPU: the display lease's generation and the frame begun, else 0. */
static uint64_t software;
static dolly_display_frame frame;
/* gpu@0's objects, each numbered above the last made. */
static uint64_t next_object = 1, pipeline, uniforms, blank, *rect_groups;
static uint32_t screen_width, screen_height, window_slots, rect_slots, rect_groups_made, rects_drawn;
static compose_window **windows;
static size_t window_count;
static uint64_t *releases;
static size_t release_count;
/* A draw of the frame: a window's, or the rectangle of colour numbered so. Its group is looked
 * up as the frame ends, after any growth of the slots. */
typedef struct {
  compose_window *window;
  uint32_t rect;
} pass;
static pass *passes;
static size_t pass_count;
static unsigned char *uniform_bytes;
/* What composing took: frames, the bytes of rows uploaded, each frame's milliseconds, and those
 * of its drawing alone (to the present, without the wait for the page's frame). */
static uint64_t frames, uploaded;
static double *frame_times, *draw_times, started;

static const char *program =
    "struct Draw { rect: vec4f, source: vec2f, stride: u32, colour: u32, fill: vec4f, screen: vec2f };\n"
    "@group(0) @binding(0) var<uniform> d: Draw;\n"
    "@group(0) @binding(1) var<storage, read> pixels: array<u32>;\n"
    "@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {\n"
    "  let corner = array<vec2f, 6>(vec2f(0, 0), vec2f(1, 0), vec2f(0, 1), vec2f(0, 1), vec2f(1, 0), vec2f(1, 1))[i];\n"
    "  let p = (d.rect.xy + corner * d.rect.zw) / d.screen;\n"
    "  return vec4f(p.x * 2 - 1, 1 - p.y * 2, 0, 1);\n"
    "}\n"
    "@fragment fn fs(@builtin(position) p: vec4f) -> @location(0) vec4f {\n"
    "  if (d.colour == 1u) { return d.fill; }\n"
    "  let at = min(vec2u((p.xy - d.rect.xy) * d.source / d.rect.zw), vec2u(d.source) - 1u);\n"
    "  return vec4f(unpack4x8unorm(pixels[at.y * d.stride + at.x]).rgb, 1);\n"
    "}\n";

static void u32(void *p, size_t at, uint32_t v) { memcpy((char *)p + at, &v, 4); }
static void u64(void *p, size_t at, uint64_t v) { memcpy((char *)p + at, &v, 8); }

static double now(void) {
  struct timespec time;
  clock_gettime(CLOCK_MONOTONIC, &time);
  return time.tv_sec * 1e3 + time.tv_nsec / 1e6;
}

static void fail(const char *what) {
  perror(what);
  exit(1);
}

static void *grow(void *p, size_t bytes) {
  p = realloc(p, bytes);
  if (p == NULL) fail("compose: memory");
  return p;
}

static void batch(void) {
  if (dolly_gpu_batch(&gpu) < 0) fail("compose: gpu batch");
  dolly_gpu_begin(&gpu);
}

/* Room for a record of BYTES, the packet sent first if need be. */
static void room(size_t bytes) {
  if (gpu.length + ((bytes + 7) & ~(size_t)7) > sizeof(gpu.packet) || gpu.count == DOLLY_GPU_MAX_COMMANDS) batch();
}

static void release_later(uint64_t object) {
  if (object == 0) return;
  releases = grow(releases, (release_count + 1) * sizeof(*releases));
  releases[release_count++] = object;
}

static uint64_t group(uint32_t slot, uint64_t buffer, uint64_t bytes) {
  const uint64_t id = next_object++;
  room(32 + 48);
  void *p = dolly_gpu_record(&gpu, DOLLY_GPU_BIND_GROUP, 32 + 48);
  u64(p, 8, id), u64(p, 16, pipeline), u32(p, 24, 2);
  u64(p, 32, uniforms), u64(p, 40, (uint64_t)slot * SLOT), u64(p, 48, DRAW);
  u64(p, 56, buffer), u64(p, 64, 0), u64(p, 72, bytes);
  return id;
}

static void window_group(compose_window *w) {
  release_later(w->group);
  w->group = group(w->slot, w->pixels, (uint64_t)w->width * w->height * 4);
}

/* The uniform buffer with room for every window and as many rectangles, the groups made again. */
static void slots(uint32_t windows_wanted, uint32_t rects_wanted) {
  if (windows_wanted <= window_slots && rects_wanted <= rect_slots) return;
  /* The rectangles' uniforms follow the windows': a frame begun keeps their places. */
  if (windows_wanted > window_slots) window_slots = windows_wanted * 2;
  if (rects_wanted > rect_slots) rect_slots = rects_wanted * 2;
  release_later(uniforms);
  uniforms = next_object++;
  room(32);
  dolly_gpu_buffer(&gpu, uniforms, (uint64_t)(window_slots + rect_slots) * SLOT, UNIFORM | COPY_DST);
  for (uint32_t i = 0; i < rect_groups_made; ++i) release_later(rect_groups[i]);
  rect_groups_made = rect_slots;
  rect_groups = grow(rect_groups, rect_slots * sizeof(*rect_groups));
  for (uint32_t i = 0; i < rect_slots; ++i) rect_groups[i] = group(window_slots + i, blank, 16);
  for (size_t i = 0; i < window_count; ++i) window_group(windows[i]);
  uniform_bytes = grow(uniform_bytes, (size_t)(window_slots + rect_slots) * SLOT);
}

int compose_open(uint32_t width, uint32_t height, uint64_t display) {
  screen_width = width, screen_height = height;
  if (dolly_gpu_open(&gpu, width, height) < 16) {
    if (errno != ENODEV && errno != ENOSYS) return -1;
    software = display;
    return 0;
  }
  dolly_gpu_begin(&gpu);
  const uint64_t shader = next_object++;
  dolly_gpu_shader(&gpu, shader, program);
  dolly_gpu_pipeline(&gpu, pipeline = next_object++, shader, "vs", "fs", 0);
  dolly_gpu_buffer(&gpu, blank = next_object++, 16, STORAGE | COPY_DST);
  slots(8, 32);
  batch();
  return 0;
}

void compose_close(void) {
  if (!software) dolly_gpu_close(&gpu);
}
void compose_resize(uint32_t width, uint32_t height) { screen_width = width, screen_height = height; }
uint32_t compose_width(void) { return screen_width; }
uint32_t compose_height(void) { return screen_height; }

static void allocate(compose_window *w, uint32_t width, uint32_t height) {
  w->width = width, w->height = height;
  w->rows[0] = 0, w->rows[1] = height;
  if (software) {
    return;
  }
  release_later(w->pixels);
  w->pixels = next_object++;
  room(32);
  dolly_gpu_buffer(&gpu, w->pixels, (uint64_t)width * height * 4, STORAGE | COPY_DST);
  w->rows[0] = 0, w->rows[1] = height;
}

static void enter(compose_window *w, uint32_t width, uint32_t height) {
  if (software) {
    allocate(w, width, height);
    windows = grow(windows, (window_count + 1) * sizeof(*windows));
    windows[window_count++] = w;
    return;
  }
  /* The lowest slot no other window has. */
  for (int taken = 1; taken; ++w->slot) {
    taken = 0;
    for (size_t i = 0; i < window_count; ++i) taken |= windows[i]->slot == w->slot;
    if (!taken) break;
  }
  windows = grow(windows, (window_count + 1) * sizeof(*windows));
  windows[window_count++] = w;
  allocate(w, width, height);
  if (w->slot >= window_slots) slots(w->slot + 1, rect_slots);
  else window_group(w);
}

void compose_window_open(compose_window *w, uint64_t id, uint32_t width, uint32_t height) {
  char path[64];
  memset(w, 0, sizeof(*w));
  w->id = id;
  snprintf(path, sizeof(path), "/dev/win/%llu/frame", (unsigned long long)id);
  w->frame = open(path, O_RDONLY | O_CLOEXEC);
  enter(w, width, height);
}

void compose_panel_open(compose_window *w, uint32_t width, uint32_t height) {
  memset(w, 0, sizeof(*w));
  w->frame = -1;
  enter(w, width, height);
}

void compose_panel_write(compose_window *w, const uint32_t *pixels) {
  w->source = pixels;
  w->rows[0] = 0, w->rows[1] = w->height;
}

void compose_window_resize(compose_window *w, uint32_t width, uint32_t height) {
  if (width == w->width && height == w->height) return;
  allocate(w, width, height);
  if (!software) window_group(w);
}

void compose_window_close(compose_window *w) {
  size_t i = 0;
  while (windows[i] != w) ++i;
  windows[i] = windows[--window_count];
  if (!software) release_later(w->pixels), release_later(w->group);
  if (w->frame >= 0) close(w->frame);
}

void compose_damage(compose_window *w, uint32_t top, uint32_t rows) {
  uint32_t bottom = rows > w->height - (top < w->height ? top : w->height) ? w->height : top + rows;
  if (top >= bottom) return;
  if (w->rows[1] == 0) w->rows[0] = top, w->rows[1] = bottom;
  else w->rows[0] = top < w->rows[0] ? top : w->rows[0], w->rows[1] = bottom > w->rows[1] ? bottom : w->rows[1];
}


/* The rows of a window's frame that changed, into its buffer. */
static void upload(compose_window *w) {
  const size_t row = (size_t)w->width * 4;
  for (uint32_t top = w->rows[0]; top < w->rows[1];) {
    if (sizeof(gpu.packet) - gpu.length < 32 + 8 + row || gpu.count == DOLLY_GPU_MAX_COMMANDS) batch();
    size_t rows = (sizeof(gpu.packet) - gpu.length - 32 - 8) / row;
    if (rows > w->rows[1] - top) rows = w->rows[1] - top;
    const size_t bytes = rows * row;
    void *p = dolly_gpu_record(&gpu, DOLLY_GPU_WRITE_BUFFER, 32 + bytes);
    u64(p, 8, w->pixels), u64(p, 16, (uint64_t)top * row), u32(p, 24, 32), u32(p, 28, (uint32_t)bytes);
    ssize_t read = (ssize_t)bytes;
    if (w->frame >= 0) read = pread(w->frame, (char *)p + 32, bytes, (off_t)top * (off_t)row);
    else if (w->source) memcpy((char *)p + 32, (const char *)w->source + (size_t)top * row, bytes);
    else read = 0;
    const size_t got = read > 0 ? (size_t)read : 0;
    if (got < bytes) memset((char *)p + 32 + got, 0, bytes - got);
    top += (uint32_t)rows;
    uploaded += bytes;
  }
  w->rows[1] = 0;
  w->uploaded = 1;
}

void compose_begin(void) {
  started = now();
  if (software) {
    dolly_display_surface surface;
    /* The windows' pixels are read from their files as they are drawn: the CPU keeps no copy. */
    for (size_t i = 0; i < window_count; ++i) {
      windows[i]->uploaded = windows[i]->rows[1] != 0;
      windows[i]->rows[1] = 0;
    }
    if ((frame.width != screen_width || frame.height != screen_height) &&
        dolly_display_set_size(software, screen_width, screen_height, &surface) != 0) fail("compose: display size");
    if (dolly_display_begin_frame(software, &frame) != 0) fail("compose: display frame");
    return;
  }
  for (size_t i = 0; i < release_count; ++i) {
    room(16);
    u64(dolly_gpu_record(&gpu, DOLLY_GPU_RELEASE, 16), 8, releases[i]);
  }
  release_count = 0;
  for (size_t i = 0; i < window_count; ++i) {
    windows[i]->uploaded = 0;
    if (windows[i]->rows[1]) upload(windows[i]);
  }
  rects_drawn = 0;
}

static void draw(compose_window *window, uint32_t rect, uint32_t slot, int x, int y, uint32_t width, uint32_t height,
                 uint32_t source_width, uint32_t source_height, const float *colour) {
  static size_t pass_capacity;
  if (pass_count == pass_capacity) passes = grow(passes, (pass_capacity = pass_capacity * 2 + 16) * sizeof(*passes));
  passes[pass_count++] = (pass){window, rect};
  unsigned char *uniform = uniform_bytes + (size_t)slot * SLOT;
  const float place[6] = {(float)x, (float)y, (float)width, (float)height, (float)source_width, (float)source_height};
  const float screen[2] = {(float)screen_width, (float)screen_height};
  memset(uniform, 0, DRAW);
  memcpy(uniform, place, sizeof(place));
  u32(uniform, 24, source_width);
  u32(uniform, 28, colour != NULL);
  if (colour) memcpy(uniform + 32, colour, 16);
  memcpy(uniform + 48, screen, sizeof(screen));
}

/* The part of a rectangle on the frame: its left, top, right and bottom; empty where right <= left. */
static void clip(int x, int y, uint32_t width, uint32_t height, int box[4]) {
  box[0] = x < 0 ? 0 : x, box[1] = y < 0 ? 0 : y;
  box[2] = x + (int)width > (int)frame.width ? (int)frame.width : x + (int)width;
  box[3] = y + (int)height > (int)frame.height ? (int)frame.height : y + (int)height;
}

static void software_rect(int x, int y, uint32_t width, uint32_t height, const float colour[4]) {
  int box[4];
  clip(x, y, width, height, box);
  const uint32_t pixel = 0xff000000u | (uint32_t)(colour[2] * 255 + .5f) << 16 | (uint32_t)(colour[1] * 255 + .5f) << 8 |
                         (uint32_t)(colour[0] * 255 + .5f);
  for (int row = box[1]; row < box[3]; ++row) {
    uint32_t *line = (uint32_t *)(frame.pixels + (size_t)row * frame.stride);
    for (int column = box[0]; column < box[2]; ++column) line[column] = pixel;
  }
}

/* A window's pixels, scaled to the rectangle, the nearest for each. A window's are read from its
 * frame file: drawn at their size, straight into the frame, in one read where its rows are the
 * frame's; scaled, a row at a time through a row of the compositor's. */
static void software_pixels(const compose_window *w, int x, int y, uint32_t width, uint32_t height) {
  static uint32_t *line_buffer;
  static size_t line_capacity;
  const size_t row_bytes = (size_t)w->width * 4;
  int box[4];
  clip(x, y, width, height, box);
  if (box[2] <= box[0] || box[3] <= box[1]) return;
  if (w->frame >= 0 && width == w->width && height == w->height) {
    const size_t span = (size_t)(box[2] - box[0]) * 4;
    if (x == 0 && span == row_bytes && frame.stride == row_bytes) {
      const ssize_t got = pread(w->frame, frame.pixels + (size_t)box[1] * frame.stride, (size_t)(box[3] - box[1]) * row_bytes,
                                (off_t)(box[1] - y) * (off_t)row_bytes);
      if (got > 0) uploaded += (uint64_t)got;
      return;
    }
    for (int row = box[1]; row < box[3]; ++row) {
      const ssize_t got = pread(w->frame, frame.pixels + (size_t)row * frame.stride + (size_t)box[0] * 4, span,
                                (off_t)(row - y) * (off_t)row_bytes + (off_t)(box[0] - x) * 4);
      if (got > 0) uploaded += (uint64_t)got;
    }
    return;
  }
  if (w->frame >= 0 && row_bytes > line_capacity) {
    line_buffer = realloc(line_buffer, line_capacity = row_bytes);
    if (line_buffer == NULL) fail("compose: memory");
  }
  for (int row = box[1]; row < box[3]; ++row) {
    uint32_t *line = (uint32_t *)(frame.pixels + (size_t)row * frame.stride);
    const size_t source_row = (size_t)((uint64_t)(row - y) * w->height / height);
    const uint32_t *from = w->frame < 0 ? (const uint32_t *)w->source + source_row * w->width : line_buffer;
    if (from == NULL) return;
    if (w->frame >= 0 && pread(w->frame, line_buffer, row_bytes, (off_t)(source_row * row_bytes)) != (ssize_t)row_bytes) continue;
    for (int column = box[0]; column < box[2]; ++column) line[column] = from[(uint64_t)(column - x) * w->width / width];
  }
}

void compose_rect(int x, int y, uint32_t width, uint32_t height, const float colour[4]) {
  if (software) {
    software_rect(x, y, width, height, colour);
    return;
  }
  if (rects_drawn == rect_slots) {
    /* More than any frame before: the passes so far keep their slots. */
    slots(window_slots, rect_slots + 1);
  }
  draw(NULL, rects_drawn, window_slots + rects_drawn, x, y, width, height, 1, 1, colour);
  ++rects_drawn;
}

void compose_pixels(compose_window *w, int x, int y, uint32_t width, uint32_t height) {
  if (software) {
    software_pixels(w, x, y, width, height);
    return;
  }
  draw(w, 0, w->slot, x, y, width, height, w->width, w->height, NULL);
}

void compose_end(void) {
  if (software) {
    /* Paced as a program on the display is: a frame shown each animation frame. */
    static uint32_t sequence;
    if ((frames & (frames + 1)) == 0) {
      frame_times = grow(frame_times, (frames * 2 + 2) * sizeof(*frame_times));
      draw_times = grow(draw_times, (frames * 2 + 2) * sizeof(*draw_times));
    }
    draw_times[frames] = now() - started;
    if (dolly_display_present(software, frame.buffer_index) != 0) fail("compose: display present");
    dolly_display_wait_frame(software, &sequence, 100);
    frame_times[frames++] = now() - started;
    return;
  }
  const size_t uniform_size = (size_t)(window_slots + rect_slots) * SLOT;
  if (sizeof(gpu.packet) - gpu.length < 32 + uniform_size + pass_count * 64 + 64 ||
      gpu.count + pass_count + 2 > DOLLY_GPU_MAX_COMMANDS) batch();
  void *p = dolly_gpu_record(&gpu, DOLLY_GPU_WRITE_BUFFER, 32 + uniform_size);
  u64(p, 8, uniforms), u32(p, 24, 32), u32(p, 28, (uint32_t)uniform_size);
  memcpy((char *)p + 32, uniform_bytes, uniform_size);
  static const float clear[4] = {0, 0, 0, 1};
  for (size_t i = 0; i < pass_count; ++i) {
    p = dolly_gpu_record(&gpu, DOLLY_GPU_RENDER, 64);
    const uint64_t draw_group = passes[i].window ? passes[i].window->group : rect_groups[passes[i].rect];
    u64(p, 8, pipeline), u64(p, 16, draw_group), u32(p, 24, 6), u32(p, 28, 1);
    u32(p, 32, screen_width), u32(p, 36, screen_height), u32(p, 56, i == 0);
    memcpy((char *)p + 40, clear, 16);
  }
  pass_count = 0;
  dolly_gpu_submit(&gpu);
  batch();
  if ((frames & (frames + 1)) == 0) {
    frame_times = grow(frame_times, (frames * 2 + 2) * sizeof(*frame_times));
    draw_times = grow(draw_times, (frames * 2 + 2) * sizeof(*draw_times));
  }
  draw_times[frames] = frame_times[frames] = now() - started;
  ++frames;
}

static int by_value(const void *a, const void *b) {
  const double x = *(const double *)a, y = *(const double *)b;
  return (x > y) - (x < y);
}

void compose_report(const char *name) {
  if (frames == 0) return;
  qsort(frame_times, frames, sizeof(*frame_times), by_value);
  qsort(draw_times, frames, sizeof(*draw_times), by_value);
  printf("%s: %llu frames, %llu bytes of rows uploaded, composing took %.2f ms (median), %.2f ms (95th percentile); "
         "drawing %.2f ms (median), %.2f ms (95th percentile)\n", name, (unsigned long long)frames, (unsigned long long)uploaded,
         frame_times[frames / 2], frame_times[frames * 95 / 100], draw_times[frames / 2], draw_times[frames * 95 / 100]);
}
