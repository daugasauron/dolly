/* What the window managers draw with (wm.c, phone-shell.c): each window's frame file read where it
 * changed into a buffer of its own on gpu@0, and a frame of rectangles in order, each one colour
 * or a window's pixels scaled to it, presented on gpu@0's surface. Without an adapter the same,
 * on the CPU into the display's frames. */
#include <stdint.h>

typedef struct {
  uint64_t id;
  uint32_t width, height;
  int frame;        /* /dev/win/ID/frame, read; -1 for a panel. */
  const void *source; /* A panel's pixels, until uploaded. */
  uint32_t rows[2]; /* Rows changed and not yet uploaded, top and bottom; none while bottom is 0. */
  int uploaded;     /* Rows uploaded since the frame before. */
  uint32_t slot;    /* Its uniforms' place, among the windows'. */
  uint64_t pixels, group;
  uint32_t *cpu; /* Its pixels, where the CPU composes. */
} compose_window;

/* The surface, as large as the screen, gpu@0's; without it the frames of the display lease
 * DISPLAY (its generation). 0, or -1 with errno. */
int compose_open(uint32_t width, uint32_t height, uint64_t display);
void compose_close(void);
void compose_resize(uint32_t width, uint32_t height);
uint32_t compose_width(void), compose_height(void);

/* A window to draw, at its size: its frame file opened and all of it to upload. */
void compose_window_open(compose_window *w, uint64_t id, uint32_t width, uint32_t height);
void compose_window_resize(compose_window *w, uint32_t width, uint32_t height);
void compose_window_close(compose_window *w);
void compose_damage(compose_window *w, uint32_t top, uint32_t rows);
/* A panel: pixels of the manager's own (a title bar, a label), drawn as a window's are. Its pixels,
 * all its rows, stay the manager's to keep until the next frame has begun. */
void compose_panel_open(compose_window *w, uint32_t width, uint32_t height);
void compose_panel_write(compose_window *w, const uint32_t *pixels);

/* A frame: the windows' changed rows uploaded, then rectangles bottom to top, then presented. A
 * window is drawn once a frame at most. */
void compose_begin(void);
void compose_rect(int x, int y, uint32_t width, uint32_t height, const float colour[4]);
void compose_pixels(compose_window *w, int x, int y, uint32_t width, uint32_t height);
void compose_end(void);

/* What composing took, as a line for the manager to print when it ends. */
void compose_report(const char *name);
