// x-focus: gives the keyboard to the windows of an X server that has no window manager, and keeps them
// on its screen. A window that opens alone gets the whole screen, and again while it asks for its own
// size as it opens. The newest window has the keys, a dialog among them; a press in another moves them
// there; and when the one that has them goes, the one that had them before takes them, where X leaves
// them with none. Runs until the server ends. x-focus FILE makes the file once a window has the keys.
// The rules, with a case for each: test/x-focus.c.
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <string.h>

enum { REMEMBERED = 32, SIZED = 20 };
static Window focused = None, alone = None;
static Window had_keys[REMEMBERED]; // the last to have them first
static int sizings;

static int ignore(Display *display, XErrorEvent *error) { return (void)display, (void)error, 0; }

// A window without the keyboard has its first press held here (XGrabButton), and then replayed to it.
static void focus(Display *display, Window window) {
  if (window == focused) return;
  if (focused != None) XGrabButton(display, AnyButton, AnyModifier, focused, False, ButtonPressMask, GrabModeSync, GrabModeAsync, None, None);
  focused = window;
  if (window == None) return;
  memmove(had_keys + 1, had_keys, sizeof had_keys - sizeof *had_keys);
  had_keys[0] = window;
  XUngrabButton(display, AnyButton, AnyModifier, window);
  XSetInputFocus(display, window, RevertToParent, CurrentTime);
}

// Menus and tooltips (override_redirect) are their own windows' affair.
static int takes_keys(Display *display, Window window) {
  XWindowAttributes is;
  return XGetWindowAttributes(display, window, &is) && is.map_state == IsViewable && is.class == InputOutput && !is.override_redirect;
}

// A dialog asks for its own size and the middle of its program, and may be larger than the screen.
static void bring_inside(Display *display, Window window) {
  XWindowAttributes is;
  if (!XGetWindowAttributes(display, window, &is)) return;
  const int across = is.screen->width, down = is.screen->height;
  const int width = is.width < across ? is.width : across, height = is.height < down ? is.height : down;
  const int x = is.x < 0 ? 0 : is.x + width > across ? across - width : is.x;
  const int y = is.y < 0 ? 0 : is.y + height > down ? down - height : is.y;
  if (x != is.x || y != is.y || width != is.width || height != is.height)
    XMoveResizeWindow(display, window, x, y, (unsigned)width, (unsigned)height);
}

static Window topmost(Display *display) {
  Window root, parent, *windows = NULL, top = None;
  unsigned count = 0;
  if (!XQueryTree(display, DefaultRootWindow(display), &root, &parent, &windows, &count)) return None;
  while (count > 0 && top == None) if (takes_keys(display, windows[--count])) top = windows[count];
  if (windows) XFree(windows);
  return top;
}

static Window next(Display *display) {
  for (int i = 0; i < REMEMBERED; i++) if (had_keys[i] != None && takes_keys(display, had_keys[i])) return had_keys[i];
  return topmost(display);
}

static int is_dialog(Display *display, Window window) {
  Window owner;
  Atom type, *types = NULL;
  int format, dialog = 0;
  unsigned long count = 0, left;
  if (XGetTransientForHint(display, window, &owner)) return 1;
  if (XGetWindowProperty(display, window, XInternAtom(display, "_NET_WM_WINDOW_TYPE", False), 0, 1, False, XA_ATOM, &type, &format, &count, &left, (unsigned char **)&types) == Success && count == 1)
    dialog = types[0] == XInternAtom(display, "_NET_WM_WINDOW_TYPE_DIALOG", False);
  if (types) XFree(types);
  return dialog;
}

static int others(Display *display, Window window) {
  Window root, parent, *windows = NULL;
  unsigned count = 0, found = 0;
  if (!XQueryTree(display, DefaultRootWindow(display), &root, &parent, &windows, &count)) return 0;
  while (count > 0) if (windows[--count] != window && takes_keys(display, windows[count])) found++;
  if (windows) XFree(windows);
  return (int)found;
}

static void fill(Display *display, Window window) {
  XWindowAttributes is;
  if (sizings == 0 || !XGetWindowAttributes(display, window, &is)) return;
  if (is.x == 0 && is.y == 0 && is.width == is.screen->width && is.height == is.screen->height) return;
  sizings--;
  XMoveResizeWindow(display, window, 0, 0, (unsigned)is.screen->width, (unsigned)is.screen->height);
}

static void opened(Display *display, Window window) {
  if (is_dialog(display, window) || others(display, window)) bring_inside(display, window);
  else alone = window, sizings = SIZED, fill(display, window);
  focus(display, window);
}

// The next program's window may have the same number.
static void closed(Window window) {
  if (window == alone) alone = None;
  if (window == focused) focused = None;
  for (int i = 0; i < REMEMBERED; i++) if (had_keys[i] == window) had_keys[i] = None;
}

int main(int count, char **arguments) {
  Display *display = XOpenDisplay(NULL);
  if (display == NULL) return 1;
  XSetErrorHandler(ignore); // a window may be gone before it is asked about
  XSelectInput(display, DefaultRootWindow(display), SubstructureNotifyMask);
  const Window there = topmost(display);
  if (there != None) opened(display, there);
  for (;;) {
    if (count > 1 && focused != None) {
      FILE *ready = fopen(arguments[1], "w");
      if (ready) fclose(ready);
      count = 1;
    }
    XEvent event;
    XNextEvent(display, &event);
    if (event.type == MapNotify && takes_keys(display, event.xmap.window)) opened(display, event.xmap.window);
    if (event.type == ConfigureNotify && event.xconfigure.window == alone) fill(display, alone);
    if (event.type == UnmapNotify) {
      closed(event.xunmap.window);
      if (focused == None) focus(display, next(display));
    }
    if (event.type == ButtonPress) {
      focus(display, event.xbutton.window);
      XAllowEvents(display, ReplayPointer, event.xbutton.time);
    }
  }
}
