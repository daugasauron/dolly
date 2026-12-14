/* wm: a window manager over /dev/win (kernel/windows.c). It places each window, frames it with a
 * title bar, composes the windows on gpu@0 and routes input@0's records to them: keys to the
 * focused window, the pointer to the window under it, in the window's own pixels. A press focuses
 * and raises a window; its title bar drags it; the bar's boxes minimize and close it; the taskbar
 * at the bottom lists the windows. Usage: wm COMMAND...: runs each command, and ends when they
 * have all ended. */
#include <dolly/display.h>
#include <dolly/gpu.h>
#include <dolly/input.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "win.h"

extern char **environ;

enum { TITLE = 22, BORDER = 2, BAR = 28, BUTTON = 160, BOX = 14, SLOTS = 5 };
/* The terminal's colours (docs/display.md): its background, its accent, bright black. */
static const float desktop[4] = {0x1c / 255.f, 0x1c / 255.f, 0x1c / 255.f, 1}, bar[4] = {0x26 / 255.f, 0x26 / 255.f, 0x26 / 255.f, 1},
                   accent[4] = {0xf2 / 255.f, 0xd4 / 255.f, 0x5c / 255.f, 1}, quiet[4] = {0x77 / 255.f, 0x73 / 255.f, 0x6c / 255.f, 1},
                   shade[4] = {0x3a / 255.f, 0x3a / 255.f, 0x3a / 255.f, 1};

typedef struct {
  uint64_t id;
  int x, y, minimized, damaged, frame, events;
  uint32_t width, height, slot;
  uint32_t rows[2]; /* Rows to upload, top and bottom; none while bottom is 0. */
  uint64_t pixels, groups[SLOTS];
  char title[256];
} window;

static window **windows; /* Bottom to top. */
static size_t count;
static window *focused, *grabbed, *dragged;
static int drag_x, drag_y;
static dolly_gpu gpu;
/* gpu@0's objects, each numbered above the last made. */
static uint64_t next_object = 1, shader, pipeline, uniforms, blank, bar_group;
static uint32_t uniform_slots, screen_width, screen_height;
static uint64_t *releases;
static size_t release_count;
static int dirty = 1;
/* What composing took: frames, the bytes of rows uploaded, and each frame's milliseconds. */
static uint64_t frames, uploaded;
static double *compose_times;

static double now(void) {
  struct timespec time;
  clock_gettime(CLOCK_MONOTONIC, &time);
  return time.tv_sec * 1e3 + time.tv_nsec / 1e6;
}

static int by_value(const void *a, const void *b) {
  const double x = *(const double *)a, y = *(const double *)b;
  return (x > y) - (x < y);
}

static void u32(void *p, size_t at, uint32_t v) { memcpy((char *)p + at, &v, 4); }
static void u64(void *p, size_t at, uint64_t v) { memcpy((char *)p + at, &v, 8); }

static const char *program =
    "struct Draw { rect: vec4f, screen: vec2f, stride: u32, kind: u32, color: vec4f };\n"
    "@group(0) @binding(0) var<uniform> d: Draw;\n"
    "@group(0) @binding(1) var<storage, read> pixels: array<u32>;\n"
    "@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {\n"
    "  let corner = array<vec2f, 6>(vec2f(0, 0), vec2f(1, 0), vec2f(0, 1), vec2f(0, 1), vec2f(1, 0), vec2f(1, 1))[i];\n"
    "  let p = (d.rect.xy + corner * d.rect.zw) / d.screen;\n"
    "  return vec4f(p.x * 2 - 1, 1 - p.y * 2, 0, 1);\n"
    "}\n"
    "@fragment fn fs(@builtin(position) p: vec4f) -> @location(0) vec4f {\n"
    "  if (d.kind == 1u) { return d.color; }\n"
    "  let at = vec2u(p.xy - d.rect.xy);\n"
    "  return vec4f(unpack4x8unorm(pixels[at.y * d.stride + at.x]).rgb, 1);\n"
    "}\n";

static void fail(const char *what) {
  perror(what);
  exit(1);
}

static void batch(void) {
  if (dolly_gpu_batch(&gpu) < 0) fail("wm: gpu batch");
  dolly_gpu_begin(&gpu);
}

/* Room for a record of BYTES in the packet, sending what it holds first if need be. */
static void room(size_t bytes) {
  if (gpu.length + ((bytes + 7) & ~(size_t)7) > sizeof(gpu.packet) || gpu.count == DOLLY_GPU_MAX_COMMANDS) batch();
}

static void group(uint64_t id, uint32_t slot, uint64_t buffer, uint64_t bytes) {
  room(32 + 48);
  const uint64_t buffers[] = {uniforms, buffer}, sizes[] = {(uint64_t)slot * 256, bytes};
  void *p = dolly_gpu_record(&gpu, DOLLY_GPU_BIND_GROUP, 32 + 48);
  u64(p, 8, id), u64(p, 16, pipeline), u32(p, 24, 2);
  u64(p, 32, buffers[0]), u64(p, 40, sizes[0]), u64(p, 48, 48);
  u64(p, 56, buffers[1]), u64(p, 64, 0), u64(p, 72, sizes[1]);
}

static void release_later(uint64_t object) {
  releases = realloc(releases, (release_count + 1) * sizeof(*releases));
  if (releases == NULL) fail("wm: memory");
  releases[release_count++] = object;
}

/* A window's slots of the uniform buffer: its frame, pixels, taskbar button, close and minimize boxes. */
static uint32_t slot_of(const window *w, int part) { return 1 + w->slot * SLOTS + (uint32_t)part; }

static void make_groups(window *w) {
  for (int part = 0; part < SLOTS; ++part) {
    if (w->groups[part]) release_later(w->groups[part]);
    w->groups[part] = next_object++;
    group(w->groups[part], slot_of(w, part), part == 1 ? w->pixels : blank, part == 1 ? (uint64_t)w->width * w->height * 4 : 16);
  }
}

/* The slots in use: the bar's, then each window's, its slot numbering them. */
static uint32_t slots_in_use(void) {
  uint32_t used = 0;
  for (size_t i = 0; i < count; ++i) used = windows[i]->slot + 1 > used ? windows[i]->slot + 1 : used;
  return 1 + used * SLOTS;
}

/* The uniform buffer, grown to hold every window's slots: the groups over it are made again.
 * Whether it grew. */
static int ensure_uniforms(void) {
  if (slots_in_use() <= uniform_slots) return 0;
  if (uniform_slots) release_later(uniforms);
  uniforms = next_object++;
  uniform_slots = slots_in_use() * 2;
  room(32);
  dolly_gpu_buffer(&gpu, uniforms, (uint64_t)uniform_slots * 256, 64 | 8);
  if (bar_group) release_later(bar_group);
  bar_group = next_object++;
  group(bar_group, 0, blank, 16);
  for (size_t i = 0; i < count; ++i) make_groups(windows[i]);
  return 1;
}

static void allocate_pixels(window *w) {
  if (w->pixels) release_later(w->pixels);
  w->pixels = next_object++;
  room(32);
  dolly_gpu_buffer(&gpu, w->pixels, (uint64_t)w->width * w->height * 4, 128 | 8);
  w->rows[0] = 0, w->rows[1] = w->height;
}

/* The lowest slot no window has. */
static uint32_t free_slot(void) {
  for (uint32_t slot = 0;; ++slot) {
    size_t i = 0;
    while (i < count && windows[i]->slot != slot) ++i;
    if (i == count) return slot;
  }
}

/* A window's place on the taskbar: its age among the windows. */
static size_t button_of(const window *w) {
  size_t place = 0;
  for (size_t i = 0; i < count; ++i) place += windows[i]->id < w->id;
  return place;
}

static window *find(uint64_t id) {
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->id == id) return windows[i];
  return NULL;
}

static void send_event(window *w, dolly_input_event *event) {
  /* A full pipe is a program that does not read; a broken one, a program that has gone. */
  if (w->events >= 0 && write(w->events, event, sizeof(*event)) != sizeof(*event) && errno != EAGAIN && errno != EPIPE)
    fprintf(stderr, "wm: window %llu: events: %s\n", (unsigned long long)w->id, strerror(errno));
}

static void send_simple(window *w, uint32_t type, uint32_t action) {
  dolly_input_event event = {.type = type, .action = action};
  send_event(w, &event);
}

static void raise_window(window *w) {
  size_t i = 0;
  while (windows[i] != w) ++i;
  memmove(&windows[i], &windows[i + 1], (count - i - 1) * sizeof(*windows));
  windows[count - 1] = w;
  dirty = 1;
}

static void focus(window *w) {
  if (w == focused) return;
  if (focused) send_simple(focused, DOLLY_INPUT_EVENT_FOCUS, 0);
  focused = w;
  if (w) send_simple(w, DOLLY_INPUT_EVENT_FOCUS, 1);
  dirty = 1;
}

/* The top window shown, for the focus when the focused one goes. */
static window *top_shown(void) {
  for (size_t i = count; i-- > 0;)
    if (!windows[i]->minimized) return windows[i];
  return NULL;
}

static void title_of(window *w, const char *line) {
  snprintf(w->title, sizeof(w->title), "%s", line);
}

static void open_window(uint64_t id, uint32_t width, uint32_t height, const char *title) {
  window *w = calloc(1, sizeof(*w));
  window **grown = realloc(windows, (count + 1) * sizeof(*windows));
  if (w == NULL || grown == NULL) fail("wm: memory");
  windows = grown;
  char path[64];
  snprintf(path, sizeof(path), "/dev/win/%llu/frame", (unsigned long long)id);
  w->frame = open(path, O_RDONLY | O_CLOEXEC);
  snprintf(path, sizeof(path), "/dev/win/%llu/events", (unsigned long long)id);
  w->events = open(path, O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  w->id = id, w->width = width, w->height = height;
  /* Cascaded from the top left, a title bar's height apart. */
  w->x = 40 + (int)(count % 10) * (TITLE + 8), w->y = 40 + TITLE + (int)(count % 10) * (TITLE + 8);
  w->slot = free_slot();
  title_of(w, title);
  allocate_pixels(w);
  windows[count++] = w;
  if (!ensure_uniforms()) make_groups(w);
  focus(w);
}

static void close_window(window *w) {
  raise_window(w);
  --count;
  if (focused == w) focused = NULL, focus(top_shown());
  if (grabbed == w) grabbed = NULL;
  if (dragged == w) dragged = NULL;
  release_later(w->pixels);
  for (int part = 0; part < SLOTS; ++part) release_later(w->groups[part]);
  close(w->frame);
  close(w->events);
  free(w);
  dirty = 1;
}

/* A line of /dev/win/wm. */
static void manage(char *line) {
  unsigned long long id;
  unsigned width, height, x, y;
  int title = 0;
  window *w;
  if (sscanf(line, "new %llu %u %u %n", &id, &width, &height, &title) == 3 && title) {
    open_window(id, width, height, line + title);
  } else if (sscanf(line, "ctl %llu %u %u %n", &id, &width, &height, &title) == 3 && title && (w = find(id))) {
    title_of(w, line + title);
    if (width != w->width || height != w->height) w->width = width, w->height = height, allocate_pixels(w), make_groups(w);
    dirty = 1;
  } else if (sscanf(line, "damage %llu %u %u %u %u", &id, &x, &y, &width, &height) == 5 && (w = find(id))) {
    const uint32_t bottom = y + height > w->height ? w->height : y + height;
    if (w->rows[1] == 0) w->rows[0] = y, w->rows[1] = bottom;
    else w->rows[0] = y < w->rows[0] ? y : w->rows[0], w->rows[1] = bottom > w->rows[1] ? bottom : w->rows[1];
    dirty = 1;
  } else if (sscanf(line, "gone %llu", &id) == 1 && (w = find(id))) {
    close_window(w);
  }
}

static void read_manager(int manager) {
  static char lines[65536];
  static size_t held;
  for (;;) {
    const ssize_t n = read(manager, lines + held, sizeof(lines) - held - 1);
    if (n <= 0) return;
    held += (size_t)n;
    char *start = lines, *end;
    while ((end = memchr(start, '\n', held - (size_t)(start - lines))) != NULL) {
      *end = 0;
      manage(start);
      start = end + 1;
    }
    held -= (size_t)(start - lines);
    memmove(lines, start, held);
  }
}

/* The rows of a window's frame that changed, into its buffer on the GPU. */
static void upload(window *w) {
  const size_t row = (size_t)w->width * 4;
  for (uint32_t top = w->rows[0]; top < w->rows[1];) {
    if (sizeof(gpu.packet) - gpu.length < 32 + 8 + row || gpu.count == DOLLY_GPU_MAX_COMMANDS) batch();
    size_t rows = (sizeof(gpu.packet) - gpu.length - 32 - 8) / row;
    if (rows > w->rows[1] - top) rows = w->rows[1] - top;
    const size_t bytes = rows * row;
    void *p = dolly_gpu_record(&gpu, DOLLY_GPU_WRITE_BUFFER, 32 + bytes);
    u64(p, 8, w->pixels), u64(p, 16, (uint64_t)top * row), u32(p, 24, 32), u32(p, 28, (uint32_t)bytes);
    const ssize_t read = pread(w->frame, (char *)p + 32, bytes, (off_t)top * (off_t)row);
    if (read < (ssize_t)bytes) memset((char *)p + 32 + (read > 0 ? read : 0), 0, bytes - (size_t)(read > 0 ? read : 0));
    top += (uint32_t)rows;
    uploaded += bytes;
  }
  w->rows[1] = 0;
  w->damaged = 1;
}

/* The frame's draws: each a rectangle of colour, or of the pixels its group binds, with its
 * uniforms in its slot. They and the uniforms go in one packet, with the SUBMIT that presents them. */
typedef struct {
  uint64_t group;
  uint32_t slot;
} pass;
static pass *passes;
static size_t pass_count, pass_capacity;
static unsigned char *uniform_bytes;
static size_t uniform_capacity;

static void draw(uint64_t draw_group, uint32_t slot, int x, int y, uint32_t width, uint32_t height, uint32_t stride,
                 const float *color) {
  if (pass_count == pass_capacity) {
    pass_capacity = pass_capacity * 2 + 16;
    passes = realloc(passes, pass_capacity * sizeof(*passes));
    if (passes == NULL) fail("wm: memory");
  }
  if ((size_t)(slot + 1) * 256 > uniform_capacity) {
    uniform_capacity = (size_t)uniform_slots * 256;
    uniform_bytes = realloc(uniform_bytes, uniform_capacity);
    if (uniform_bytes == NULL) fail("wm: memory");
  }
  passes[pass_count++] = (pass){draw_group, slot};
  unsigned char *uniform = uniform_bytes + (size_t)slot * 256;
  const float rect[6] = {(float)x, (float)y, (float)width, (float)height, (float)screen_width, (float)screen_height};
  memset(uniform, 0, 48);
  memcpy(uniform, rect, sizeof(rect));
  u32(uniform, 24, stride);
  u32(uniform, 28, color != NULL);
  if (color) memcpy(uniform + 32, color, 16);
}

static void present(void) {
  const size_t uniform_size = (size_t)slots_in_use() * 256, bytes = 32 + uniform_size + pass_count * 64 + 8;
  if (sizeof(gpu.packet) - gpu.length < bytes || gpu.count + pass_count + 2 > DOLLY_GPU_MAX_COMMANDS) batch();
  void *p = dolly_gpu_record(&gpu, DOLLY_GPU_WRITE_BUFFER, 32 + uniform_size);
  u64(p, 8, uniforms), u32(p, 24, 32), u32(p, 28, (uint32_t)uniform_size);
  memcpy((char *)p + 32, uniform_bytes, uniform_size);
  for (size_t i = 0; i < pass_count; ++i) {
    p = dolly_gpu_record(&gpu, DOLLY_GPU_RENDER, 64);
    u64(p, 8, pipeline), u64(p, 16, passes[i].group), u32(p, 24, 6), u32(p, 28, 1);
    u32(p, 32, screen_width), u32(p, 36, screen_height), u32(p, 56, i == 0);
    memcpy((char *)p + 40, desktop, 16);
  }
  pass_count = 0;
  dolly_gpu_submit(&gpu);
  batch();
}

/* A window's frame: its border and title bar, the bar's minimize and close boxes. */
static int title_top(const window *w) { return w->y - TITLE - BORDER; }
static int close_left(const window *w) { return w->x + (int)w->width - BOX - 4; }
static int minimize_left(const window *w) { return close_left(w) - BOX - 6; }
static int box_top(const window *w) { return w->y - TITLE + (TITLE - BOX) / 2; }

static void compose(void) {
  const double started = now();
  for (size_t i = 0; i < release_count; ++i) {
    room(16);
    u64(dolly_gpu_record(&gpu, DOLLY_GPU_RELEASE, 16), 8, releases[i]);
  }
  release_count = 0;
  for (size_t i = 0; i < count; ++i)
    if (windows[i]->rows[1]) upload(windows[i]);
  draw(bar_group, 0, 0, (int)screen_height - BAR, screen_width, BAR, 0, bar);
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    if (w->minimized) continue;
    draw(w->groups[0], slot_of(w, 0), w->x - BORDER, title_top(w), w->width + 2 * BORDER, w->height + TITLE + 2 * BORDER, 0,
         w == focused ? accent : shade);
    draw(w->groups[3], slot_of(w, 3), close_left(w), box_top(w), BOX, BOX, 0, w == focused ? bar : quiet);
    draw(w->groups[4], slot_of(w, 4), minimize_left(w), box_top(w) + BOX - 4, BOX, 4, 0, w == focused ? bar : quiet);
    draw(w->groups[1], slot_of(w, 1), w->x, w->y, w->width, w->height, w->width, NULL);
  }
  for (size_t i = 0; i < count; ++i) {
    window *w = windows[i];
    draw(w->groups[2], slot_of(w, 2), 4 + (int)button_of(w) * (BUTTON + 4), (int)screen_height - BAR + 4, BUTTON, BAR - 8, 0,
         w == focused ? accent : w->minimized ? shade : quiet);
  }
  present();
  if ((frames & (frames - 1)) == 0) compose_times = realloc(compose_times, (frames * 2 + 1) * sizeof(*compose_times));
  if (compose_times) compose_times[frames++] = now() - started;
  for (size_t i = 0; i < count; ++i) {
    if (!windows[i]->damaged) continue;
    windows[i]->damaged = 0;
    send_simple(windows[i], WIN_EVENT_FRAME, 0);
  }
  dirty = 0;
}

/* The window whose frame holds the point, its decorations included, topmost first. */
static window *window_at(int x, int y) {
  for (size_t i = count; i-- > 0;) {
    window *w = windows[i];
    if (!w->minimized && x >= w->x - BORDER && x < w->x + (int)w->width + BORDER && y >= title_top(w) &&
        y < w->y + (int)w->height + BORDER) return w;
  }
  return NULL;
}

static int inside(int x, int y, int left, int top, int width, int height) {
  return x >= left && x < left + width && y >= top && y < top + height;
}

static void forward(window *w, dolly_input_event *event) {
  event->x -= w->x;
  event->y -= w->y;
  send_event(w, event);
}

static void press(dolly_input_event *event) {
  const int x = event->x, y = event->y;
  if (y >= (int)screen_height - BAR) {
    const size_t place = (size_t)(x - 4) / (BUTTON + 4);
    window *w = NULL;
    for (size_t i = 0; i < count && x >= 4; ++i) w = button_of(windows[i]) == place ? windows[i] : w;
    if (w == NULL) return;
    if (w->minimized || w != focused) w->minimized = 0, raise_window(w), focus(w);
    else w->minimized = 1, focus(top_shown());
    dirty = 1;
    return;
  }
  window *w = window_at(x, y);
  if (w == NULL) return;
  raise_window(w);
  focus(w);
  if (y >= w->y) {
    grabbed = w;
    forward(w, event);
  } else if (inside(x, y, close_left(w), box_top(w), BOX, BOX)) {
    send_simple(w, WIN_EVENT_CLOSE, 0);
  } else if (inside(x, y, minimize_left(w), box_top(w), BOX, BOX)) {
    w->minimized = 1;
    focus(top_shown());
  } else {
    dragged = w, drag_x = x - w->x, drag_y = y - w->y;
  }
}

static void route(dolly_input_event *event) {
  window *w;
  switch (event->type) {
  case DOLLY_INPUT_EVENT_KEY:
  case DOLLY_INPUT_EVENT_TEXT:
    if (focused) send_event(focused, event);
    break;
  case DOLLY_INPUT_EVENT_POINTER:
    if (event->action == DOLLY_POINTER_ACTION_PRESS) press(event);
    else if (dragged) {
      dragged->x = event->x - drag_x, dragged->y = event->y - drag_y, dirty = 1;
      if (event->action == DOLLY_POINTER_ACTION_RELEASE) dragged = NULL;
    } else if (grabbed) {
      w = grabbed;
      if (event->action == DOLLY_POINTER_ACTION_RELEASE) grabbed = NULL;
      forward(w, event);
    } else if ((w = window_at(event->x, event->y)) && event->y >= w->y) forward(w, event);
    break;
  case DOLLY_INPUT_EVENT_SCROLL:
    if ((w = grabbed ? grabbed : focused)) forward(w, event);
    break;
  case DOLLY_INPUT_EVENT_SURFACE:
    if (event->x > 0 && event->y > 0) screen_width = (uint32_t)event->x, screen_height = (uint32_t)event->y, dirty = 1;
    break;
  }
}

static pid_t start(const char *command) {
  pid_t pid;
  char *argv[] = {"/bin/sh", "-c", (char *)command, NULL};
  if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) != 0) return -1;
  return pid;
}

int main(int argc, char **argv) {
  signal(SIGPIPE, SIG_IGN);
  const int manager = open("/dev/win/wm", O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (manager < 0) fail("wm: /dev/win/wm");
  dolly_display_surface display;
  uint64_t input;
  int status = dolly_display_acquire(&display);
  if (status != 0) errno = -status, fail("wm: display");
  if ((status = dolly_input_acquire(&input)) != 0) errno = -status, fail("wm: input");
  screen_width = display.width, screen_height = display.height;
  if (dolly_gpu_open(&gpu, screen_width, screen_height) < 16) fail("wm: gpu");
  dolly_gpu_begin(&gpu);
  dolly_gpu_shader(&gpu, shader = next_object++, program);
  dolly_gpu_pipeline(&gpu, pipeline = next_object++, shader, "vs", "fs", 0);
  dolly_gpu_buffer(&gpu, blank = next_object++, 16, 128 | 8);
  ensure_uniforms();
  batch();
  int children = 0;
  for (int i = 1; i < argc; ++i) children += start(argv[i]) > 0;
  printf("wm: %ux%u, %d programs\n", screen_width, screen_height, children);
  fflush(stdout);
  while (children > 0) {
    read_manager(manager);
    dolly_input_event event;
    for (double wait = dirty ? 0 : 4; dolly_input_next_event(input, &event, wait) == 1; wait = 0) route(&event);
    read_manager(manager);
    if (dirty) compose();
    while (waitpid(-1, &status, WNOHANG) > 0) --children;
  }
  if (frames && compose_times) {
    qsort(compose_times, frames, sizeof(*compose_times), by_value);
    printf("wm: %llu frames, %llu bytes of rows uploaded, composing took %.2f ms (median), %.2f ms (95th percentile)\n",
           (unsigned long long)frames, (unsigned long long)uploaded, compose_times[frames / 2], compose_times[frames * 95 / 100]);
  }
  dolly_gpu_close(&gpu);
  dolly_input_release(input);
  dolly_display_release(display.generation);
  return 0;
}
