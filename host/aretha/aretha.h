/* aretha@0's protocol: windows as files (docs/display.md), the one definition of it. Programs and
 * their managers include it through tina (demos/tina/tina.h, tina/windows.mojo); the kernel side is
 * host/aretha/kernel.c. The kernel keeps what a window is and its window manager, a program, does
 * everything else: placement, focus, decorations, composing the windows and routing input to them.
 *
 *   /dev/win/new      opened, a new window; the descriptor is its ctl, and the
 *                     window lasts while one is open. Written: lines "title
 *                     TEXT", "size WIDTH HEIGHT", "damage X Y WIDTH HEIGHT",
 *                     "fill 0|1" (asks for the screen's size), "cursor
 *                     WORD" (display@0's name of the pointer's shape over it)
 *                     and "surface HANDLE" (the pixels are that gpu@0 buffer,
 *                     which the manager imports; 0, the frame file), the last
 *                     three stored for the manager and given no meaning here.
 *                     Read: the state line "ID WIDTH HEIGHT FILL CURSOR
 *                     SURFACE TITLE".
 *   /dev/win/ID/frame the pixels, a file of WIDTH*HEIGHT*4 bytes: RGBA rows top
 *                     to bottom, which the program writes and the manager reads.
 *   /dev/win/ID/events  a pipe of input@0's 128-byte records, which the manager
 *                     writes (opened for writing) and the program reads.
 *   /dev/win/ID/ctl   opened, the state line once, as /proc/processes is read.
 *   /dev/win/wm       opened by one process at a time, the manager: read, lines
 *                     "new ID W H FILL CURSOR SURFACE TITLE", "ctl ID W H FILL
 *                     CURSOR SURFACE TITLE", "damage ID X Y W H" and "gone ID", each window's
 *                     changes merged until read. Written, "scanout ID": while
 *                     the manager's display lease is shown at the window's
 *                     size, the kernel presents each damage of the window
 *                     itself, with no copy through the manager, until the
 *                     window resizes or goes, the manager goes, or "scanout 0"
 *                     (EINVAL where the lease is not at that size).
 *   /dev/win/space    opened, a new window space, /dev/win/sN (N rising), with
 *                     the same files as /dev/win (`new`, `wm`, a directory per
 *                     window) but `scanout`, which is the display's: a program
 *                     runs its children in it (DOLLY_WINDOWS=/dev/win/sN) and
 *                     manages it, composing them into its own window. The
 *                     descriptor is the space's handle; read, its path, once.
 *                     Closed, each window of the space is told CLOSE, and the
 *                     space goes with its last window.
 */
#ifndef DOLLY_ARETHA_H
#define DOLLY_ARETHA_H
#include <stdint.h>

/* The root space, and the variable that names the space a program's windows go to. */
#define DOLLY_ARETHA_ROOT "/dev/win"
#define DOLLY_ARETHA_SPACE_VARIABLE "DOLLY_WINDOWS"

/* A record of a window's events file: input@0's 128-byte record (the kernel side asserts the
 * layout), with the window system's own types from 64. */
typedef struct {
  uint32_t type, action, modifiers, flags;
  int32_t x, y;
  uint32_t a; /* A POINTER's contact (0 the mouse); a RESIZE's scale in thousandths (0 unknown). */
  uint32_t b; /* A POINTER's pressure in thousandths (0 unknown). */
  uint16_t key_length, code_length, text_length, zero;
  unsigned char data[88]; /* key, code and text back to back, UTF-8. */
} dolly_aretha_record;

enum {
  /* Types: input@0's, then the window system's. 66 and 68 are retired; an unknown type is ignored. */
  DOLLY_ARETHA_KEY = 1,      /* action RELEASE, PRESS or REPEAT; modifiers; key and code as a browser's */
  DOLLY_ARETHA_TEXT = 2,     /* typed or composed text */
  DOLLY_ARETHA_FOCUS = 4,    /* action 1 focused, 0 not */
  DOLLY_ARETHA_POINTER = 6,  /* action RELEASE, PRESS or MOVE; x, y; a contact, b pressure; PRIMARY */
  DOLLY_ARETHA_SCROLL = 7,   /* action: the unit (0 pixel, 1 line, 2 page); x, y in thousandths of it */
  DOLLY_ARETHA_MOTION = 8,   /* x, y: the held pointer's move in thousandths of a CSS pixel */
  DOLLY_ARETHA_CAPTURE = 9,  /* action 1 the pointer held, 0 let go */
  DOLLY_ARETHA_DROPPED = 11, /* records were lost: let go of held keys, buttons and contacts */
  DOLLY_ARETHA_RESIZE = 12,  /* x, y: the size to take; a: the screen's scale in thousandths */
  DOLLY_ARETHA_CLOSE = 64,   /* the user asked to close: the program closes its window, or not */
  DOLLY_ARETHA_FRAME = 65,   /* the last damage is on the screen: draw the next frame now */
  DOLLY_ARETHA_SHOWN = 67,   /* action 1 shown, 0 hidden */
  /* Actions. */
  DOLLY_ARETHA_RELEASE = 0,
  DOLLY_ARETHA_PRESS = 1,
  DOLLY_ARETHA_REPEAT = 2, /* a key's */
  DOLLY_ARETHA_MOVE = 2,   /* the pointer's */
  /* A POINTER's flags: the mouse, or the first contact down. */
  DOLLY_ARETHA_PRIMARY = 1,
  /* Modifiers. */
  DOLLY_ARETHA_SHIFT = 1,
  DOLLY_ARETHA_CONTROL = 2,
  DOLLY_ARETHA_ALT = 4,
  DOLLY_ARETHA_META = 8,
  /* Sizes: a record, a title, the longest state line; a window's width and height are 1 to
   * DOLLY_ARETHA_SIZE_LIMIT. */
  DOLLY_ARETHA_RECORD_SIZE = 128,
  DOLLY_ARETHA_TITLE_SIZE = 256,
  DOLLY_ARETHA_STATE_SIZE = 344,
  DOLLY_ARETHA_SIZE_LIMIT = 65535,
};

#ifdef __cplusplus
static_assert(sizeof(dolly_aretha_record) == DOLLY_ARETHA_RECORD_SIZE, "aretha record layout changed");
#else
_Static_assert(sizeof(dolly_aretha_record) == DOLLY_ARETHA_RECORD_SIZE, "aretha record layout changed");
#endif

#endif
