// x11-clipboard: joins X's CLIPBOARD selection and Dolly's clipboard
// (clipboard@0), a client beside the others, as X's clipboard managers are.
// It holds the page's clipboard, so the user's paste (Ctrl+V) reaches the
// focused X program as that key, and owns CLIPBOARD, so the program's
// request for the selection is answered with the page's text. When an X
// program copies, it asks for the text, writes it to the page's clipboard
// and takes the selection back; a copy that offers more than text (files,
// pictures) stays with its program, and its text is written all the same.
// Usage: x11-clipboard &   (after the X server; DISPLAY names it)
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/extensions/Xfixes.h>
#include <dolly/clipboard.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static Display *display;
static Window window;
static uint64_t generation;
static Atom clipboard, targets, utf8, text_plain, text_plain_utf8, text, transfer;
static char buffer[DOLLY_CLIPBOARD_CAPACITY];
// The text this program last wrote or served: the page's clipboard differing
// from it is a paste the user made since.
static char *known;
static size_t known_length;

static void remember(const char *bytes, size_t length) {
  free(known);
  known = malloc(length + 1);
  if (known != NULL) memcpy(known, bytes, length);
  known_length = known != NULL ? length : 0;
}

static int is_text(Atom target) {
  return target == utf8 || target == XA_STRING || target == text || target == text_plain || target == text_plain_utf8;
}

// Another program asks for the selection: the page's text, or its targets.
static void answer(const XSelectionRequestEvent *request) {
  XSelectionEvent reply = {.type = SelectionNotify, .display = display, .requestor = request->requestor,
    .selection = request->selection, .target = request->target, .time = request->time,
    .property = request->property != None ? request->property : request->target};
  if (request->target == targets) {
    Atom offered[] = {targets, utf8, text_plain_utf8, text_plain, text, XA_STRING};
    XChangeProperty(display, request->requestor, reply.property, XA_ATOM, 32, PropModeReplace,
      (unsigned char *)offered, sizeof(offered) / sizeof(*offered));
  } else if (is_text(request->target)) {
    int64_t length = dolly_clipboard_read(generation, buffer, sizeof(buffer));
    if (length < 0) length = 0;
    if ((size_t)length > sizeof(buffer)) length = sizeof(buffer);
    remember(buffer, (size_t)length);
    XChangeProperty(display, request->requestor, reply.property, request->target, 8, PropModeReplace,
      (unsigned char *)buffer, (int)length);
  } else {
    reply.property = None;
  }
  XSendEvent(display, request->requestor, False, 0, (XEvent *)&reply);
}

// What a conversion this program asked for left in its property.
static unsigned char *converted(const XSelectionEvent *event, Atom *type, unsigned long *count) {
  int format;
  unsigned long left;
  unsigned char *data = NULL;
  *count = 0;
  if (event->property == None || XGetWindowProperty(display, window, event->property, 0, DOLLY_CLIPBOARD_CAPACITY / 4, True,
        AnyPropertyType, type, &format, count, &left, &data) != Success) return NULL;
  return data;
}

int main(void) {
  display = XOpenDisplay(NULL);
  int fixes_event, fixes_error;
  if (display == NULL || !XFixesQueryExtension(display, &fixes_event, &fixes_error)) {
    fputs("x11-clipboard: no X server with XFIXES at DISPLAY\n", stderr);
    return 1;
  }
  const int held = dolly_clipboard_acquire(&generation);
  if (held != 0) {
    fprintf(stderr, "x11-clipboard: the page's clipboard: %s\n", strerror(-held));
    return 1;
  }
  window = XCreateSimpleWindow(display, DefaultRootWindow(display), 0, 0, 1, 1, 0, 0, 0);
  clipboard = XInternAtom(display, "CLIPBOARD", False);
  targets = XInternAtom(display, "TARGETS", False);
  utf8 = XInternAtom(display, "UTF8_STRING", False);
  text = XInternAtom(display, "TEXT", False);
  text_plain = XInternAtom(display, "text/plain", False);
  text_plain_utf8 = XInternAtom(display, "text/plain;charset=utf-8", False);
  transfer = XInternAtom(display, "DOLLY_CLIPBOARD", False);
  XFixesSelectSelectionInput(display, window, clipboard, XFixesSetSelectionOwnerNotifyMask);
  XSetSelectionOwner(display, clipboard, window, CurrentTime);
  int owner = 1, plain = 0;
  for (;;) {
    // While another program keeps the selection, a paste the user made in the
    // page shows as a text this program did not write: the selection is the
    // page's again.
    while (!XPending(display)) {
      struct pollfd wait = {.fd = ConnectionNumber(display), .events = POLLIN};
      if (poll(&wait, 1, owner ? -1 : 200) != 0 || owner) continue;
      const int64_t length = dolly_clipboard_read(generation, buffer, sizeof(buffer));
      if (length >= 0 && (size_t)length <= sizeof(buffer) && ((size_t)length != known_length || memcmp(buffer, known, known_length) != 0)) {
        remember(buffer, (size_t)length);
        XSetSelectionOwner(display, clipboard, window, CurrentTime);
        owner = 1;
      }
    }
    XEvent event;
    XNextEvent(display, &event);
    if (event.type == SelectionRequest) {
      answer(&event.xselectionrequest);
    } else if (event.type == fixes_event + XFixesSelectionNotify) {
      const XFixesSelectionNotifyEvent *changed = (const XFixesSelectionNotifyEvent *)&event;
      owner = changed->owner == window;
      if (!owner && changed->owner != None) XConvertSelection(display, clipboard, targets, transfer, window, changed->selection_timestamp);
    } else if (event.type == SelectionNotify && event.xselection.target == targets) {
      // A copy of text alone becomes the page's; one that offers anything
      // else (a type with a slash that is not text/plain) keeps its selection.
      Atom type;
      unsigned long count;
      Atom *offered = (Atom *)converted(&event.xselection, &type, &count);
      plain = offered != NULL && count != 0;
      for (unsigned long index = 0; offered != NULL && index < count; index++) {
        char *name = XGetAtomName(display, offered[index]);
        if (name != NULL && strchr(name, '/') != NULL && strncmp(name, "text/plain", 10) != 0) plain = 0;
        if (name != NULL) XFree(name);
      }
      if (offered != NULL) XFree(offered);
      XConvertSelection(display, clipboard, utf8, transfer, window, event.xselection.time);
    } else if (event.type == SelectionNotify && event.xselection.target == utf8) {
      Atom type;
      unsigned long count;
      unsigned char *copied = converted(&event.xselection, &type, &count);
      if (copied != NULL && count <= DOLLY_CLIPBOARD_CAPACITY && dolly_clipboard_write(generation, copied, count) == 0) {
        remember((const char *)copied, count);
        if (plain) XSetSelectionOwner(display, clipboard, window, CurrentTime);
      }
      if (copied != NULL) XFree(copied);
    }
  }
}
