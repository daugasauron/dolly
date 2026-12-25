// x-focus's rules (../x-focus.c), a case for each, on an X server without a window manager:
//
//   which window has the keys       the newest, a dialog too; never a menu; one that is pressed
//   which has the whole screen      one that opens with no other there, and again if it asks for its own size
//   which keeps its own size        a dialog, and one that opens beside another: moved and shrunk to be inside
//   when the one with the keys goes the one that had them before; if that is gone too, the topmost
//   what is remembered of a window  nothing once it has gone: the next program's may have its number
//
// Usage, on Linux: cc x-focus.c -lX11 -l:libXtst.so.6 -o /tmp/test && cc ../x-focus.c -lX11 -o /tmp/x-focus &&
//   xvfb-run /tmp/test /tmp/x-focus
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int XTestFakeButtonEvent(Display *, unsigned, Bool, unsigned long);
int XTestFakeMotionEvent(Display *, int, int, int, unsigned long);

static Display *display;
static int across, down, failed;
static const char *ready = "/tmp/x-focus-ready";

static Window window_at(int x, int y, int width, int height, int menu) {
  XSetWindowAttributes wanted = {.override_redirect = menu, .event_mask = ButtonPressMask};
  return XCreateWindow(display, DefaultRootWindow(display), x, y, (unsigned)width, (unsigned)height, 0, CopyFromParent, InputOutput, CopyFromParent, CWOverrideRedirect | CWEventMask, &wanted);
}
static Window opened(Window window) { return XMapWindow(display, window), XFlush(display), window; }
static Window open_at(int x, int y, int width, int height) { return opened(window_at(x, y, width, height, False)); }
static void closes(Window window) { XDestroyWindow(display, window), XFlush(display); }

static int has_keys(Window window) {
  Window has;
  int revert;
  return XGetInputFocus(display, &has, &revert), has == window;
}
static int is_at(Window window, int x, int y, int width, int height) {
  XWindowAttributes is;
  return XGetWindowAttributes(display, window, &is) && is.x == x && is.y == y && is.width == width && is.height == height;
}
static int is_whole(Window window) { return is_at(window, 0, 0, across, down); }

static void says(const char *rule, int holds) { printf("%s %s\n", holds ? "ok  " : "FAIL", rule), failed += !holds; }
#define HOLDS(rule, condition) do { int tries = 100; while (!(condition) && --tries) usleep(20000); says(rule, tries > 0); } while (0)
// What must not change: looked at after x-focus has had time for it.
#define STAYS(rule, condition) do { usleep(300000); says(rule, condition); } while (0)

int main(int count, char **arguments) {
  if (count != 2 || !(display = XOpenDisplay(NULL))) return 2;
  across = DisplayWidth(display, 0), down = DisplayHeight(display, 0);
  unlink(ready);
  const pid_t child = fork();
  if (child == 0) execl(arguments[1], arguments[1], ready, (char *)NULL), _exit(127);
  usleep(300000);
  says("no file before a window is there", access(ready, F_OK) != 0);

  Window first = open_at(30, 40, 300, 200);
  HOLDS("one that opens alone has the whole screen", is_whole(first));
  HOLDS("and the keys", has_keys(first));
  HOLDS("and the file is there", access(ready, F_OK) == 0);
  XMoveResizeWindow(display, first, 20, 20, 320, 210);
  HOLDS("asking for its own size it gets the screen again", is_whole(first));

  Window second = open_at(across - 100, down - 100, 200, 150);
  HOLDS("the newest has the keys", has_keys(second));
  HOLDS("beside another it keeps its size, moved inside", is_at(second, across - 200, down - 150, 200, 150));
  Window large = open_at(0, 0, across + 500, 150);
  HOLDS("one larger than the screen is shrunk to it", is_at(large, 0, 0, across, 150));
  closes(large);
  HOLDS("one goes: the one before it has the keys", has_keys(second));

  Window menu = opened(window_at(5, 5, 50, 50, True));
  STAYS("a menu does not get the keys", has_keys(second) && is_at(menu, 5, 5, 50, 50));
  closes(menu);

  XTestFakeMotionEvent(display, 0, 10, down / 2, 0), XTestFakeButtonEvent(display, 1, True, 0), XTestFakeButtonEvent(display, 1, False, 0), XFlush(display);
  HOLDS("a press in another moves the keys there", has_keys(first));
  XEvent press;
  HOLDS("and the window has the press", XCheckWindowEvent(display, first, ButtonPressMask, &press));

  Window dialog = window_at(50, 60, 150, 100, False);
  XSetTransientForHint(display, dialog, first);
  opened(dialog);
  HOLDS("a dialog has the keys", has_keys(dialog));
  closes(dialog);
  HOLDS("a dialog goes: its program has the keys, not the topmost", has_keys(first));

  Window third = window_at(0, 0, 100, 100, False), fourth = window_at(0, 0, 100, 100, False);
  opened(third);
  HOLDS("a third has the keys", has_keys(third));
  opened(fourth);
  HOLDS("a fourth has them", has_keys(fourth));
  XUnmapWindow(display, third), closes(fourth);
  HOLDS("two gone at once: the one before both", has_keys(first));

  closes(first), closes(second);
  usleep(300000);
  Window asks = window_at(50, 60, 150, 100, False);
  const Atom type = XInternAtom(display, "_NET_WM_WINDOW_TYPE_DIALOG", False);
  XChangeProperty(display, asks, XInternAtom(display, "_NET_WM_WINDOW_TYPE", False), XA_ATOM, 32, PropModeReplace, (const unsigned char *)&type, 1);
  opened(asks);
  HOLDS("a dialog alone has the keys", has_keys(asks));
  STAYS("and its own size", is_at(asks, 50, 60, 150, 100));
  closes(asks);

  // A program that ends and one that starts after it: their windows have the same number.
  Display *own = display, *program = XOpenDisplay(NULL);
  display = program;
  const Window before = open_at(30, 40, 300, 200);
  HOLDS("alone after another program: the whole screen", is_whole(before));
  display = own;
  Window beside = open_at(0, 0, 100, 100);
  HOLDS("one opens beside it", has_keys(beside));
  XCloseDisplay(program);
  HOLDS("a program ends: the one left has the keys", has_keys(beside));
  display = XOpenDisplay(NULL);
  const Window after = open_at(30, 40, 300, 200);
  HOLDS("the next program's has the keys", has_keys(after));
  says("under the number of the one before", after == before);
  XMoveResizeWindow(display, after, 20, 20, 320, 210), XFlush(display);
  STAYS("beside the other it keeps its size all the same", is_at(after, 20, 20, 320, 210));
  kill(child, SIGTERM);
  unlink(ready);
  return failed != 0;
}
