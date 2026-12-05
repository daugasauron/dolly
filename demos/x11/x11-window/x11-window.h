#ifndef X11_WINDOW_H
#define X11_WINDOW_H

// A program's one window on the X server DISPLAY names, as the page's canvas
// is its window through display@0 and input@0: frames of pixels go in, and
// what the user does comes out as input@0's records, keys named as a
// browser's KeyboardEvent names them. A platform that draws on the page so
// draws in an X window with the code it has.

#include <stddef.h>
#include <stdint.h>
#include <dolly/input.h>

#ifdef __cplusplus
extern "C" {
#endif

// Records an X window has beside input@0's: its new size (x and y are the
// width and height), and the window manager asking to close it.
#define X11_WINDOW_EVENT_SIZE 64u
#define X11_WINDOW_EVENT_CLOSE 65u

typedef struct x11_window x11_window;

// The X display DISPLAY names ([host]:display[.screen]), or NULL without one.
const char *x11_window_display(void);
// Opens and maps a window of width by height pixels; NULL with errno set when
// there is no X server (DISPLAY names none: ENOENT).
x11_window *x11_window_open(const char *title, uint32_t width, uint32_t height);
void x11_window_close(x11_window *window);
// The next record, waiting at most timeout milliseconds (a negative timeout
// waits indefinitely): one with a record, zero without, a negative errno once
// the connection is gone. Pointer records are DOLLY_POINTER_ACTION_DRAG for a
// move; text arrives in key records, as one character's key.
int x11_window_next_event(x11_window *window, dolly_input_event *event, double timeout_milliseconds);
// Shows width by height pixels, rows of stride bytes from the top, four bytes
// a pixel: red first when rgba is nonzero, blue first otherwise. The window
// shows the last frame again when it is uncovered.
int x11_window_present(x11_window *window, const void *pixels, uint32_t width, uint32_t height,
                       size_t stride, int rgba);
void x11_window_set_title(x11_window *window, const char *title);
// A DOLLY_DISPLAY_CURSOR_* shape (<dolly/display.h>).
void x11_window_set_cursor(x11_window *window, uint32_t shape);
// Asks for relative pointer motion or ends it, as dolly_input_set_pointer_relative
// does: a grab of the pointer confined to the window, which Dolly's Xsdl grants
// from a press in it with the page's capture. While the capture lasts, motion
// comes as POINTER_MOTION records, and its start and end as POINTER_CAPTURE's.
// Zero, or a negative errno.
int x11_window_set_pointer_relative(x11_window *window, int relative);
void x11_window_resize(x11_window *window, uint32_t width, uint32_t height);
// The window's size as the X server last reported it, and its screen's.
void x11_window_size(const x11_window *window, uint32_t *width, uint32_t *height);
void x11_window_screen_size(const x11_window *window, uint32_t *width, uint32_t *height);

// X's CLIPBOARD selection as text, the clipboard of a program whose window is
// on the X server, as clipboard@0 is on the page (x11-clipboard joins the two
// on the desktop). write makes length bytes of UTF-8 the selection's, which a
// thread of this library gives the X programs that ask until another takes
// the selection. read copies at most capacity bytes of the selection's text
// and returns its whole length, zero for none. A negative errno value
// otherwise: ENOENT without an X server, EAGAIN without threads (a program
// built with -pthread, on threads@0), ETIMEDOUT when the selection's owner
// does not answer within two seconds.
int x11_window_clipboard_write(const void *text, size_t length);
int64_t x11_window_clipboard_read(void *text, size_t capacity);

#ifdef __cplusplus
}
#endif

#endif
