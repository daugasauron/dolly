/* tina for C and C++: Dolly's library for programs, the client of aretha@0's windows and of
 * /dev/clip, which a program links (-ltina): its object carries aretha@0's record (tina.c). The
 * mirror of the Mojo side's tina/windows.mojo (space, Window, read_records) and tina/clip.mojo, the
 * same files and the same records (demos/tina/tina.test.mjs pins the two). Each call returns 0 or a
 * count, or -1 with errno, as libc does. A program waits for its records with poll on `events`. */
#ifndef TINA_H
#define TINA_H
#include <dolly/aretha.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* A window's event record (<dolly/aretha.h>'s): what a program reads with tina_window_read. */
typedef dolly_aretha_record tina_record;

typedef struct {
  int ctl, frame, events;
  uint64_t id;
  uint32_t width, height;
} tina_window;

/* The space a program's windows go to: the one its manager names, else the root. */
const char *tina_space(void);

/* A window whose cursor is this asks its manager to hold the pointer (a game's aim): while it is
 * focused, its pointer's moves come as MOTION records and CAPTURE says when the page let go. */
#define TINA_CAPTURED "captured"

/* A ctl line, without its newline (`title TEXT`, `size W H`, `damage X Y W H`, `fill 0|1`,
 * `cursor WORD`); EINVAL where the kernel does not know it. */
int tina_window_command(tina_window *window, const char *line);

/* A new window of the size (1 to DOLLY_ARETHA_SIZE_LIMIT) and title, in the program's space. */
int tina_window_open(tina_window *window, const char *title, uint32_t width, uint32_t height);

/* The window at another size; its pixels black and all of it damaged. */
int tina_window_resize(tina_window *window, uint32_t width, uint32_t height);

/* `rows` rows of RGBA pixels (red in the low byte), the window's width each, from row `top`. */
int tina_window_rows(tina_window *window, uint32_t top, uint32_t rows, const uint32_t *pixels);

/* The rectangle's pixels changed: the manager shows them. */
int tina_window_damage(tina_window *window, uint32_t x, uint32_t y, uint32_t width, uint32_t height);

/* The records that came, up to `capacity`: their count, 0 where none did (without waiting). One
 * pointer: the mouse and the first finger down, further ones left out. */
int tina_window_read(tina_window *window, tina_record *records, int capacity);

/* The same with every finger: a further one's POINTER records have its own contact and are not PRIMARY. */
int tina_window_read_contacts(tina_window *window, tina_record *records, int capacity);

void tina_window_close(tina_window *window);

/* Dolly's clipboard, text: its length read into `text` (at most `capacity`), or -1. */
long tina_clip_read(char *text, size_t capacity);

/* The text the clipboard's (EFBIG past its 262,144 bytes). */
int tina_clip_write(const char *text, size_t length);

#ifdef __cplusplus
}
#endif
#endif
