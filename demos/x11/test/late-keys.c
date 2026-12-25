/* late-keys X [silent|hung]: a window at X whose program is a second late: each time it wakes it sleeps
 * first, and only then reads its keys and looks them up. It takes the keyboard as it opens (white) and at
 * a click (green), and prints what was typed, up to Enter, a letter with Ctrl after a ^. A silent one says
 * it answers no pings; a hung one says it does, but at its first key it makes /tmp/hung and reads nothing more until /tmp/go is there. */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void print_character(KeySym key) {
  const unsigned long character = key & 0xffffff;
  if (character < 0x80) putchar((int)character);
  else if (character < 0x800) printf("%c%c", (int)(0xc0 | character >> 6), (int)(0x80 | (character & 0x3f)));
  else printf("%c%c%c", (int)(0xe0 | character >> 12), (int)(0x80 | (character >> 6 & 0x3f)), (int)(0x80 | (character & 0x3f)));
}

static void take_keys(Display *display, Window window, unsigned long colour) {
  XSetInputFocus(display, window, RevertToParent, CurrentTime);
  XSetWindowBackground(display, window, colour);
  XClearWindow(display, window);
}

int main(int count, char **arguments) {
  const char *kind = count > 2 ? arguments[2] : "";
  int hung = !strcmp(kind, "hung"), opened = 0;
  Display *display = XOpenDisplay(NULL);
  if (!display || count < 2) return 2;
  const Window root = DefaultRootWindow(display), window = XCreateSimpleWindow(display, root, atoi(arguments[1]), 0, 200, 200, 0, 0, 0);
  Atom protocols = XInternAtom(display, "WM_PROTOCOLS", False), ping = XInternAtom(display, "_NET_WM_PING", False);
  if (strcmp(kind, "silent")) XSetWMProtocols(display, window, &ping, 1);
  XSelectInput(display, window, KeyPressMask | ButtonPressMask | ExposureMask);
  XMapWindow(display, window);
  for (XEvent event;;) {
    if (!XPending(display)) {
      XPeekEvent(display, &event);
      sleep(1);
    }
    XNextEvent(display, &event);
    if (event.type == MappingNotify) XRefreshKeyboardMapping(&event.xmapping);
    if (event.type == Expose && !opened++) take_keys(display, window, 0xffffff);
    if (event.type == ButtonPress) take_keys(display, window, 0x00ff00);
    if (event.type == ClientMessage && event.xclient.message_type == protocols && (Atom)event.xclient.data.l[0] == ping) {
      event.xclient.window = root;
      XSendEvent(display, root, False, SubstructureNotifyMask | SubstructureRedirectMask, &event);
    }
    if (event.type != KeyPress) continue;
    if (hung) {
      fclose(fopen("/tmp/hung", "w"));
      while (access("/tmp/go", F_OK)) usleep(100000);
      hung = 0;
    }
    char latin1[8];
    KeySym key = NoSymbol;
    XLookupString(&event.xkey, latin1, sizeof(latin1), &key, NULL);
    if (key == XK_Return) return putchar('\n') < 0;
    if (IsModifierKey(key)) continue;
    if (event.xkey.state & ControlMask) putchar('^');
    print_character(key);
  }
}
