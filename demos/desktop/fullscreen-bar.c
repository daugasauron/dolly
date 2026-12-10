/* fullscreen-bar: the desktop's way back from fullscreen. While the active
 * window is fullscreen (_NET_WM_STATE_FULLSCREEN, which IceWM sets for
 * Ctrl+Alt+Shift+F or at the program's own request), a note says for a few
 * seconds how to leave it, and the pointer at the screen's top edge brings a
 * bar whose press leaves it. The bar asks the window manager, as a pager does
 * (EWMH's _NET_WM_STATE message); the windows are override-redirect, above
 * the fullscreen one. While a window is fullscreen the pointer is read five
 * times a second: a window at the edge would sit under the fullscreen one
 * whenever the window manager restacks it. */
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <string.h>
#include <sys/select.h>
#include <time.h>

/* Dolly's palette: the ground, the panel and the accent. */
#define GROUND 0x262626
#define PANEL 0x30302e
#define ACCENT 0xf2d45c
#define BAR_HEIGHT 30
#define NOTE_SECONDS 4
#define POINTER_MS 200

static Display *display;
static Window root, active, bar, note;
static Atom activeAtom, stateAtom, fullscreenAtom;
static XFontStruct *font;
static GC gc;
static int width, fullscreen, barShown;
static time_t noteUntil;

/* The window it watches is another client's, and may be gone before a request about it
 * arrives (a window closed while active): Xlib's own handler would end the program at that
 * BadWindow, and the bar with it. Every other error goes to Xlib's handler. */
static XErrorHandler xlibError;

static int onError(Display *errorDisplay, XErrorEvent *error)
{
    return error->error_code == BadWindow ? 0 : xlibError(errorDisplay, error);
}

static const char barText[] = "Leave fullscreen  (Ctrl+Alt+Shift+F)";
static const char noteText[] = "Fullscreen. Ctrl+Alt+Shift+F or the top edge of the screen leaves it.";

static Window activeWindow(void)
{
    Atom type;
    int format;
    unsigned long count, after;
    unsigned char *data = NULL;
    Window window = None;

    if (XGetWindowProperty(display, root, activeAtom, 0, 1, False, XA_WINDOW, &type, &format, &count, &after, &data) == Success
        && data && count == 1)
        window = *(Window *) data;
    if (data)
        XFree(data);
    return window;
}

static int isFullscreen(Window window)
{
    Atom type;
    int format, found = 0;
    unsigned long count, after;
    unsigned char *data = NULL;

    if (window == None)
        return 0;
    if (XGetWindowProperty(display, window, stateAtom, 0, 32, False, XA_ATOM, &type, &format, &count, &after, &data) == Success
        && data) {
        for (unsigned long i = 0; i < count; i++)
            if (((Atom *) data)[i] == fullscreenAtom)
                found = 1;
    }
    if (data)
        XFree(data);
    return found;
}

static Window overlay(int x, int y, int w, int h, long events)
{
    XSetWindowAttributes attributes = { .override_redirect = True, .background_pixel = PANEL, .border_pixel = ACCENT, .event_mask = events };

    return XCreateWindow(display, root, x, y, w, h, 1, CopyFromParent, InputOutput, CopyFromParent,
        CWOverrideRedirect | CWEventMask | CWBackPixel | CWBorderPixel, &attributes);
}

static void drawCentered(Window window, const char *text, int w, int h)
{
    int length = strlen(text), textWidth = XTextWidth(font, text, length);

    XClearWindow(display, window);
    XDrawString(display, window, gc, (w - textWidth) / 2, (h + font->ascent - font->descent) / 2, text, length);
}

static int noteWidth(void) { return XTextWidth(font, noteText, strlen(noteText)) + 40; }

/* The active window and whether it is fullscreen: the note on entering, all
 * gone when it is not. */
static void update(void)
{
    Window now = activeWindow();

    if (now != active) {
        if (active != None)
            XSelectInput(display, active, NoEventMask);
        active = now;
        if (active != None)
            XSelectInput(display, active, PropertyChangeMask);
    }
    int was = fullscreen;
    fullscreen = isFullscreen(active);
    if (fullscreen && !was) {
        XMapRaised(display, note);
        noteUntil = time(NULL) + NOTE_SECONDS;
    } else if (!fullscreen && was) {
        XUnmapWindow(display, bar);
        XUnmapWindow(display, note);
        barShown = 0;
    }
}

static void leaveFullscreen(void)
{
    XEvent event = { .xclient = { .type = ClientMessage, .window = active, .message_type = stateAtom, .format = 32 } };

    event.xclient.data.l[0] = 0; /* _NET_WM_STATE_REMOVE */
    event.xclient.data.l[1] = fullscreenAtom;
    event.xclient.data.l[3] = 2; /* asked by a pager */
    XSendEvent(display, root, False, SubstructureRedirectMask | SubstructureNotifyMask, &event);
}

int main(void)
{
    if (!(display = XOpenDisplay(NULL))) {
        fprintf(stderr, "fullscreen-bar: cannot open the display\n");
        return 1;
    }
    xlibError = XSetErrorHandler(onError);
    root = DefaultRootWindow(display);
    width = DisplayWidth(display, DefaultScreen(display));
    activeAtom = XInternAtom(display, "_NET_ACTIVE_WINDOW", False);
    stateAtom = XInternAtom(display, "_NET_WM_STATE", False);
    fullscreenAtom = XInternAtom(display, "_NET_WM_STATE_FULLSCREEN", False);
    if (!(font = XLoadQueryFont(display, "fixed"))) {
        fprintf(stderr, "fullscreen-bar: no font\n");
        return 1;
    }
    gc = XCreateGC(display, root, 0, NULL);
    XSetFont(display, gc, font->fid);
    XSetForeground(display, gc, ACCENT);
    XSetBackground(display, gc, GROUND);

    bar = overlay(-1, -1, width, BAR_HEIGHT, ExposureMask | ButtonPressMask);
    note = overlay((width - noteWidth()) / 2, BAR_HEIGHT + 8, noteWidth(), BAR_HEIGHT, ExposureMask);
    XSelectInput(display, root, PropertyChangeMask | SubstructureNotifyMask);
    update();

    for (int fd = ConnectionNumber(display);;) {
        while (XPending(display)) {
            XEvent event;

            XNextEvent(display, &event);
            switch (event.type) {
            case PropertyNotify:
                if (event.xproperty.atom == activeAtom || event.xproperty.atom == stateAtom)
                    update();
                break;
            case ConfigureNotify:
            case MapNotify:
                /* A window raised above ours: ours go back on top. */
                if (fullscreen && event.xany.window == root && event.xconfigure.window != bar && event.xconfigure.window != note) {
                    XRaiseWindow(display, bar);
                    XRaiseWindow(display, note);
                }
                break;
            case ButtonPress:
                if (event.xbutton.window == bar) {
                    XUnmapWindow(display, bar);
                    barShown = 0;
                    leaveFullscreen();
                }
                break;
            case Expose:
                if (event.xexpose.count == 0) {
                    if (event.xexpose.window == bar)
                        drawCentered(bar, barText, width, BAR_HEIGHT);
                    else if (event.xexpose.window == note)
                        drawCentered(note, noteText, noteWidth(), BAR_HEIGHT);
                }
                break;
            }
        }
        if (noteUntil && time(NULL) >= noteUntil) {
            XUnmapWindow(display, note);
            noteUntil = 0;
        }
        /* The pointer at the top edge brings the bar; below it, the bar goes. */
        if (fullscreen) {
            Window rootReturn, child;
            int x, y, windowX, windowY;
            unsigned int buttons;

            if (XQueryPointer(display, root, &rootReturn, &child, &x, &y, &windowX, &windowY, &buttons)) {
                if (y <= 1 && !barShown) {
                    XMapRaised(display, bar);
                    barShown = 1;
                } else if (y > BAR_HEIGHT + 8 && barShown) {
                    XUnmapWindow(display, bar);
                    barShown = 0;
                }
            }
        }
        XFlush(display);
        fd_set readable;
        FD_ZERO(&readable);
        FD_SET(fd, &readable);
        struct timeval wait = { .tv_usec = POINTER_MS * 1000 };
        select(fd + 1, &readable, NULL, NULL, fullscreen || noteUntil ? &wait : NULL);
    }
}
