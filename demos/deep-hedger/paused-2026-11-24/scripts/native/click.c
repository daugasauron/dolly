/* click X Y: a left click at a position of the display in DISPLAY, by XTest. */
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
int XTestFakeMotionEvent(Display *, int, int, int, unsigned long);
int XTestFakeButtonEvent(Display *, unsigned int, int, unsigned long);
int XTestFakeKeyEvent(Display *, unsigned int, int, unsigned long);
int main(int argc, char **argv) {
  Display *display = XOpenDisplay(NULL);
  if (!display || argc < 3) return 1;
  if (!strcmp(argv[1], "type")) {  /* type TEXT: its letters, then Return; "<" is BackSpace */
    for (const char *at = argv[2]; ; at++) {
      char name[2] = {*at, 0};
      KeySym key = !*at ? XK_Return : *at == '<' ? XK_BackSpace : XStringToKeysym(name);
      int shift = *at >= 'A' && *at <= 'Z';
      if (shift) XTestFakeKeyEvent(display, XKeysymToKeycode(display, XK_Shift_L), 1, 0);
      XTestFakeKeyEvent(display, XKeysymToKeycode(display, key), 1, 0);
      XTestFakeKeyEvent(display, XKeysymToKeycode(display, key), 0, 0);
      if (shift) XTestFakeKeyEvent(display, XKeysymToKeycode(display, XK_Shift_L), 0, 0);
      XSync(display, False);
      usleep(80000);
      if (!*at) break;
    }
    XCloseDisplay(display);
    return 0;
  }
  /* No window manager gives the program's window the focus: do it here. */
  Window root, parent, *children;
  unsigned int count;
  Window focused;
  int revert;
  XGetInputFocus(display, &focused, &revert);
  if (XQueryTree(display, DefaultRootWindow(display), &root, &parent, &children, &count) && count && focused != children[count - 1])
    XSetInputFocus(display, children[count - 1], RevertToPointerRoot, CurrentTime);
  XTestFakeMotionEvent(display, -1, atoi(argv[1]), atoi(argv[2]), 0);
  XFlush(display);
  usleep(250000);
  if (argc > 3) return 0;  /* a third argument: move only */
  XTestFakeButtonEvent(display, 1, 1, 0);
  XFlush(display);
  usleep(250000);
  XTestFakeButtonEvent(display, 1, 0, 0);
  XSync(display, False);
  usleep(100000);
  XCloseDisplay(display);
  return 0;
}
