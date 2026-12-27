/* whitney (abi.mojo): Dolly's native renderer for C. A window (tina's), drawn with aretha on
 * tina's device, under whatever manager runs (cher, phone-shell, or solo where there is none).
 * A pixel or colour is 32-bit RGBA, red in the low byte, straight alpha in the high one.
 * Link: cc ... -lwhitney -lmojo-rt -lmojo-gpu -lm, with tina installed (its archive carries the
 * window system's record). */
#ifndef WHITNEY_H
#define WHITNEY_H
#include <tina.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct whitney_window whitney_window;

/* A vertex of a triangle: its point in the window, its texture's point (pixels), its colour. */
typedef struct {
  float x, y, u, v;
  uint32_t colour;
} whitney_vertex;

/* A record of the window's: tina's (tina.h: its types, actions and modifiers). */
typedef tina_record whitney_record;

/* A window of the size, titled; NULL where it cannot be made. */
whitney_window *whitney_open(const char *title, int32_t width, int32_t height);
void whitney_close(whitney_window *window);
/* Its records' descriptor, to poll; its size. */
int32_t whitney_fd(const whitney_window *window);
int32_t whitney_width(const whitney_window *window);
int32_t whitney_height(const whitney_window *window);
/* Up to capacity records into `records`: their count, 0 where none came, -1 on an error. One
 * pointer: the mouse and the first finger down, further ones left out. */
int32_t whitney_read(whitney_window *window, whitney_record *records, int32_t capacity);
/* The same with every finger, as tina_window_read_contacts gives them. */
int32_t whitney_read_contacts(whitney_window *window, whitney_record *records, int32_t capacity);
/* The window at another size (as a RESIZE asks), black until drawn; 0, or -1. */
int32_t whitney_resize(whitney_window *window, int32_t width, int32_t height);
/* A line for the manager: "title TEXT", "fill 0|1", "cursor WORD"; 0, or -1. */
int32_t whitney_command(whitney_window *window, const char *line);

/* An image's pixels: RGBA with straight alpha, red in the low byte (whitney_image's), or BGRA
 * premultiplied, blue in the low byte and each channel already times the alpha (a browser's bitmap);
 * a blit with alpha of a premultiplied image draws it premultiplied over. */
#define WHITNEY_RGBA 0
#define WHITNEY_BGRA_PREMULTIPLIED 1
/* A new image of the size in the format: its number, or -1 (a format whitney does not know). */
int32_t whitney_image_format(whitney_window *window, int32_t width, int32_t height, int32_t format);
/* An image of the size, black: its number for whitney_blit and textures, or -1. */
int32_t whitney_image(whitney_window *window, int32_t width, int32_t height);
/* Resize a live image, keeping its number and format. Write its pixels again before drawing.
 * Release it after presenting its last frame. A later image may reuse the number.
 * Both return 0 on success or -1 on error. Release the image if its resize fails. */
int32_t whitney_image_resize(whitney_window *window, int32_t image, int32_t width, int32_t height);
int32_t whitney_image_release(whitney_window *window, int32_t image);
/* Rows of an image's pixels, from `top`; 0, or -1. */
int32_t whitney_image_rows(whitney_window *window, int32_t image, int32_t top, int32_t rows, const uint32_t *pixels);
/* The image's pixels another program's gpu@0 buffer, the surface its window's state line names, of the
 * image's size: called again as they change. 0: rows again. 0, or -1; without effect where whitney
 * draws on the CPU, as every program there writes its frame file. */
int32_t whitney_image_surface(whitney_window *window, int32_t image, uint64_t surface);

/* The clipboard (/dev/clip): its text into text, at most capacity bytes, not terminated: its length,
 * or -1 with errno. */
long whitney_clip_read(char *text, size_t capacity);
/* The text the clipboard's, at most 262,144 bytes of UTF-8, which the page offers to the browser's
 * clipboard while the user acts on it: 0, or -1 with errno. */
int whitney_clip_write(const char *text, size_t length);

/* The frame's draws, bottom to top, until whitney_present. A clip of negative width is none. */
void whitney_fill(whitney_window *window, int32_t x, int32_t y, int32_t width, int32_t height, uint32_t colour);
/* The image scaled into the rectangle (nearest); over what is under it by its alpha where `alpha`. */
void whitney_blit(whitney_window *window, int32_t x, int32_t y, int32_t width, int32_t height, int32_t image,
                  int32_t alpha);
/* Triangles, three indices each: their colours interpolated, times the image `texture` (-1: none),
 * over what is under them, inside the clip; an edge's pixels drawn once (the top-left rule). */
void whitney_triangles(whitney_window *window, const whitney_vertex *vertices, const uint32_t *indices,
                       int32_t count, int32_t texture, int32_t clip_x, int32_t clip_y, int32_t clip_width,
                       int32_t clip_height);
/* The text in whitney's font, lines of `pixels`, from the pen at (x, baseline): the pen's x after. */
int32_t whitney_text(whitney_window *window, int32_t x, int32_t baseline, const char *text, uint32_t colour,
                     int32_t pixels);
/* The frame's draws over the damage, shown; the next frame starts empty. 0, or -1. */
int32_t whitney_present(whitney_window *window, int32_t x, int32_t y, int32_t width, int32_t height);

#ifdef __cplusplus
}
#endif

#endif
