// x-focus: gives the keyboard to the windows of an X server that has no window manager, and keeps them
// on its screen. The newest window has the keys, a dialog among them; a press in another moves them
// there; and when the one that has them goes, the topmost of those left takes them, where X leaves
// them with none. Runs until the server ends.
#include <X11/Xlib.h>

static Window focused = None;

static int ignore(Display *display, XErrorEvent *error) { return (void)display, (void)error, 0; }

// A window without the keyboard has its first press held here (XGrabButton), and then replayed to it.
static void focus(Display *display, Window window) {
  if (window == focused) return;
  if (focused != None) XGrabButton(display, AnyButton, AnyModifier, focused, False, ButtonPressMask, GrabModeSync, GrabModeAsync, None, None);
  focused = window;
  if (window == None) return;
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

int main(void) {
  Display *display = XOpenDisplay(NULL);
  if (display == NULL) return 1;
  XSetErrorHandler(ignore); // a window may be gone before it is asked about
  XSelectInput(display, DefaultRootWindow(display), SubstructureNotifyMask);
  focus(display, topmost(display));
  for (;;) {
    XEvent event;
    XNextEvent(display, &event);
    if (event.type == MapNotify && takes_keys(display, event.xmap.window)) {
      bring_inside(display, event.xmap.window);
      focus(display, event.xmap.window);
    }
    if (event.type == UnmapNotify && event.xunmap.window == focused) focused = None, focus(display, topmost(display));
    if (event.type == ButtonPress) {
      focus(display, event.xbutton.window);
      XAllowEvents(display, ReplayPointer, event.xbutton.time);
    }
  }
}
