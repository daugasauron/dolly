/* A window whose program is a second late: each time it wakes it sleeps first, and only then reads its
 * keys and looks them up. Prints what was typed, up to Enter. With an argument it answers no pings. */
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <stdio.h>
#include <unistd.h>

static void print_character(KeySym key) {
  const unsigned long character = key & 0xffffff;
  if (character < 0x80) putchar((int)character);
  else if (character < 0x800) printf("%c%c", (int)(0xc0 | character >> 6), (int)(0x80 | (character & 0x3f)));
  else printf("%c%c%c", (int)(0xe0 | character >> 12), (int)(0x80 | (character >> 6 & 0x3f)), (int)(0x80 | (character & 0x3f)));
}

int main(int count, char **arguments) {
  (void)arguments;
  Display *display = XOpenDisplay(NULL);
  if (!display) return 2;
  const Window root = DefaultRootWindow(display), window = XCreateSimpleWindow(display, root, 0, 0, 200, 200, 0, 0, 0);
  Atom protocols = XInternAtom(display, "WM_PROTOCOLS", False), ping = XInternAtom(display, "_NET_WM_PING", False);
  if (count == 1) XSetWMProtocols(display, window, &ping, 1);
  XSelectInput(display, window, KeyPressMask | ExposureMask);
  XMapWindow(display, window);
  for (XEvent event;;) {
    if (!XPending(display)) {
      XPeekEvent(display, &event);
      sleep(1);
    }
    XNextEvent(display, &event);
    if (event.type == MappingNotify) XRefreshKeyboardMapping(&event.xmapping);
    if (event.type == Expose) {
      XSetInputFocus(display, window, RevertToParent, CurrentTime);
      XSetWindowBackground(display, window, 0xffffff); /* White once it has the keys. */
      XClearWindow(display, window);
    }
    if (event.type == ClientMessage && event.xclient.message_type == protocols && (Atom)event.xclient.data.l[0] == ping) {
      event.xclient.window = root;
      XSendEvent(display, root, False, SubstructureNotifyMask | SubstructureRedirectMask, &event);
    }
    if (event.type != KeyPress) continue;
    char latin1[8];
    KeySym key = NoSymbol;
    XLookupString(&event.xkey, latin1, sizeof(latin1), &key, NULL);
    if (key == XK_Return) return putchar('\n') < 0;
    print_character(key);
  }
}
