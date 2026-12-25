#ifndef DOLLY_WINDOW_H
#define DOLLY_WINDOW_H

// A window for a program that draws itself, as an engine's own platform does: one of cher's
// (aretha@0) where a manager started the program, else one on the X server DISPLAY names. Frames of
// pixels go in, and input@0's records come out, so a platform that draws on the page draws in a
// window with the code it has.

#include <dolly/input.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Records a window has beside input@0's: its new size (x and y are the width and height), and the
// request to close it.
#define DOLLY_WINDOW_EVENT_SIZE 64u
#define DOLLY_WINDOW_EVENT_CLOSE 65u

typedef struct dolly_window dolly_window;

// Where a window would open, in words for a message; NULL where the program has the page alone.
const char *dolly_window_place(void);
// Opens a window of width by height pixels, which its manager may answer with another size at once
// (dolly_window_size); NULL with errno set.
dolly_window *dolly_window_open(const char *title, uint32_t width, uint32_t height);
void dolly_window_close(dolly_window *window);
// The next record, waiting at most timeout milliseconds (a negative timeout waits indefinitely):
// one with a record, zero without, a negative errno once the window's connection is gone. A pointer
// that moves is DOLLY_POINTER_ACTION_DRAG, with or without a button.
int dolly_window_next_event(dolly_window *window, dolly_input_event *event, double timeout_milliseconds);
// Shows width by height pixels, rows of stride bytes from the top, four bytes a pixel: red first
// when rgba is nonzero, blue first otherwise. Any thread may call it. In cher's window it returns
// once the frame before is on the screen, or after a tenth of a second (a hidden window's never is).
int dolly_window_present(dolly_window *window, const void *pixels, uint32_t width, uint32_t height, size_t stride, int rgba);
void dolly_window_set_title(dolly_window *window, const char *title);
// A DOLLY_DISPLAY_CURSOR_* shape (<dolly/display.h>).
void dolly_window_set_cursor(dolly_window *window, uint32_t shape);
// Asks for relative pointer motion or ends it, as dolly_input_set_pointer_relative does: while it
// lasts, motion comes as POINTER_MOTION records, its start and end as POINTER_CAPTURE's.
int dolly_window_set_pointer_relative(dolly_window *window, int relative);
void dolly_window_resize(dolly_window *window, uint32_t width, uint32_t height);
// The size last asked of the program, and the screen's: cher's window is given its own there.
void dolly_window_size(dolly_window *window, uint32_t *width, uint32_t *height);
void dolly_window_screen_size(dolly_window *window, uint32_t *width, uint32_t *height);

// The clipboard as text, the one every other window has. write makes length bytes of UTF-8 its
// text; read copies at most capacity bytes of it and returns their number. Else a negative errno.
int dolly_window_clipboard_write(const void *text, size_t length);
int64_t dolly_window_clipboard_read(void *text, size_t capacity);

#ifdef __cplusplus
}
#endif

#endif
