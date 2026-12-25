/*
 * Xsdl: the kdrive X server in an SDL window. Revived from xorg-server's
 * hw/kdrive/sdl/sdl.c, removed by commit 52bc6d94 ("kdrive: Purge Xsdl",
 * 2009), and ported to SDL 2 and today's kdrive: the screen is a surface with
 * red in a pixel's third byte, the visual X clients know (some, IceWM's image
 * loaders among them, write pixels for no other); damage is copied from it to
 * the window's surface, whatever its format, at most once a frame, and SDL's
 * scancodes are the evdev keycodes the default keymap expects, while SDL's text
 * that keymap lacks goes as xdotool types it. The pointer is
 * SDL's cursor, which the window's system draws and moves: the server draws
 * none into the screen, so a motion alone is no frame. Input is read by a
 * thread that sleeps in SDL's wait and queues events under the input lock, as
 * Xorg's input thread does a device's: SDL's window has no descriptor the
 * server could wait on with its clients'.
 *
 * Copyright © 2004 PillowElephantBadgerBankPond
 *
 * Permission to use, copy, modify, distribute, and sell this software and its
 * documentation for any purpose is hereby granted without fee, provided that
 * the above copyright notice appear in all copies and that both that
 * copyright notice and this permission notice appear in supporting
 * documentation, and that the name of PillowElephantBadgerBankPond not be used in
 * advertising or publicity pertaining to distribution of the software without
 * specific, written prior permission.  PillowElephantBadgerBankPond makes no
 * representations about the suitability of this software for any purpose.  It
 * is provided "as is" without express or implied warranty.
 *
 * PillowElephantBadgerBankPond DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE,
 * INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS, IN NO
 * EVENT SHALL PillowElephantBadgerBankPond BE LIABLE FOR ANY SPECIAL, INDIRECT OR
 * CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE,
 * DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER
 * TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
 * PERFORMANCE OF THIS SOFTWARE.
 */
#ifdef HAVE_DIX_CONFIG_H
#include <dix-config.h>
#endif
#include "kdrive.h"
#include "damage.h"
#include "mipointer.h"
#include "cursorstr.h"
#include "dixstruct.h"
#include "eventstr.h"
#include "inputstr.h"
#include "mi.h"
#include "windowstr.h"
#include "property.h"
#include "propertyst.h"
#include "registry.h"
#include "misyncstr.h"
#include "xkbsrv.h"
#include <X11/Xatom.h>
#include <X11/Xproto.h>
#include <X11/cursorfont.h>
#include <SDL.h>
#include <fcntl.h>
#include <signal.h>
#include <pthread.h>
#include <termios.h>
#include <unistd.h>

int dix_main(int argc, char *argv[], char *envp[]);

/* The least time between two copies to the window, in milliseconds; and how
 * soon the first copy after a pause may be followed by a second. */
#define FRAME_INTERVAL 16
#define SETTLE_INTERVAL 4
/* The longest the damage of a window whose client is still drawing a frame is
 * held: a whole window reaches the server here in bands tens of milliseconds
 * apart (5.6 MB of PutImage for a maximized one). */
#define FRAME_HOLD 250

static SDL_Window *window;
static const char *firstTitle = "Xsdl"; /* -title: until an X program has one */
static SDL_Surface *screenSurface;
static DamagePtr damage;
static ScreenBlockHandlerProcPtr screenBlockHandler;
static CloseScreenProcPtr screenCloseScreen;
static CARD32 lastCopy;
static Bool mayFollow;
static KdKeyboardInfo *sdlKeyboard;
static KdPointerInfo *sdlPointer;
static unsigned long buttonState;
/* The page's pointer captured while a game holds its grab (below): the event
 * the server sends the input thread to switch SDL's relative mode, and the
 * input thread's word that the browser ended a capture. The pointer's shape
 * goes to the input thread as an event too: SDL shows its current cursor again
 * there as the page's pointer comes and goes, and a shape set meanwhile from
 * the server's thread could be shown before that stale one. */
static Uint32 sdlCaptureEvent, sdlCursorEvent;
static volatile Bool sdlCaptureLost;
/* Whether a game has asked for its grab and its window is there, as the
 * server last saw: the input thread reads it to move the pointer (below). */
static volatile Bool sdlGameAsked;
/* A byte in this pipe wakes the server to dispatch what the input thread queued. */
static int sdlWakePipe[2];

static Bool
sdlScreenInit(KdScreenInfo *screen)
{
    SDL_Surface *surface;

    if (!screen->width || !screen->height) {
        screen->width = 1024;
        screen->height = 768;
    }
    window = SDL_CreateWindow(firstTitle, SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
                              screen->width, screen->height, 0);
    surface = window ? SDL_GetWindowSurface(window) : NULL;
    if (surface)
        surface = screenSurface = SDL_CreateRGBSurfaceWithFormat(0, surface->w, surface->h, 32, SDL_PIXELFORMAT_RGB888);
    if (!surface) {
        ErrorF("Xsdl: %s\n", SDL_GetError());
        return FALSE;
    }
    screen->width = surface->w;
    screen->height = surface->h;
    screen->rate = 60;
    screen->fb.depth = 24;
    screen->fb.bitsPerPixel = 32;
    screen->fb.visuals = 1 << TrueColor;
    screen->fb.redMask = surface->format->Rmask;
    screen->fb.greenMask = surface->format->Gmask;
    screen->fb.blueMask = surface->format->Bmask;
    screen->fb.byteStride = surface->pitch;
    screen->fb.pixelStride = surface->pitch / 4;
    screen->fb.frameBuffer = surface->pixels;
    return TRUE;
}

/* A box of the screen into the window's surface. The screen's pixels are
 * 0x00RRGGBB words, the visual X clients know; Dolly's SDL driver's window is
 * red first in memory. Swapping red and blue in a word is quicker than SDL's
 * blit, which takes each pixel's channels apart by their masks (a third of the
 * server's time, Ladybird maximized, 2026-11-26). Any other window format is
 * SDL's to convert. */
static void
sdlCopyBox(SDL_Surface *to, SDL_Rect *box)
{
    if (to->format->format != SDL_PIXELFORMAT_ABGR8888) {
        SDL_BlitSurface(screenSurface, box, to, box);
        return;
    }
    for (int y = box->y; y < box->y + box->h; y++) {
        const Uint32 *from = (const Uint32 *)((const Uint8 *)screenSurface->pixels + y * screenSurface->pitch) + box->x;
        Uint32 *into = (Uint32 *)((Uint8 *)to->pixels + y * to->pitch) + box->x;

        for (int x = 0; x < box->w; x++) {
            Uint32 pixel = from[x];

            into[x] = 0xff000000 | (pixel & 0xff00) | (pixel & 0xff) << 16 | (pixel >> 16 & 0xff);
        }
    }
}

/* Copies what was drawn since the last copy to the window, but for the held
 * region; whether there was anything to copy. */
static Bool
sdlCopyDamage(RegionPtr held)
{
    RegionRec region;
    int count;
    BoxPtr box;
    SDL_Rect *rects;

    RegionNull(&region);
    RegionSubtract(&region, DamageRegion(damage), held);
    count = RegionNumRects(&region);
    box = RegionRects(&region);
    rects = count ? calloc(count, sizeof(SDL_Rect)) : NULL;
    if (rects) {
        for (int i = 0; i < count; i++) {
            rects[i] = (SDL_Rect) { box[i].x1, box[i].y1, box[i].x2 - box[i].x1, box[i].y2 - box[i].y1 };
            sdlCopyBox(SDL_GetWindowSurface(window), &rects[i]);
        }
        if (SDL_UpdateWindowSurfaceRects(window, rects, count) < 0)
            ErrorF("Xsdl: %s\n", SDL_GetError());
        free(rects);
        DamageSubtract(damage, &region);
        lastCopy = GetTimeInMillis();
    }
    RegionUninit(&region);
    return rects != NULL;
}

/* A client that draws in frames marks them on the extended counter of its
 * top-level's _NET_WM_SYNC_REQUEST_COUNTER (the second): odd while it draws
 * one, even once it is done, as GTK does. Then a frame's pixels may reach the
 * server in many requests (a whole window is megabytes of PutImage), so the
 * damage of a window in the middle of a frame is held, up to FRAME_HOLD, and
 * copied whole. Once a frame is copied, its client is sent
 * _NET_WM_FRAME_DRAWN, as a compositor does: GTK waits for it before its next
 * frame when the window manager lists it in _NET_SUPPORTED. */
typedef struct {
    int64_t answered;           /* the counter value _NET_WM_FRAME_DRAWN last answered */
    Bool drawing;               /* the counter is odd */
    CARD32 since;               /* when it became odd */
} SdlFrame;

typedef struct {
    CARD32 now;
    RegionPtr held;             /* the windows whose frames are drawn now */
    CARD32 wait;                /* until the first of their holds ends */
    Bool answer;                /* send _NET_WM_FRAME_DRAWN for the frames copied */
} SdlFrameWalk;

static DevPrivateKeyRec frameKey;
static Atom syncCounterAtom, frameDrawnAtom, netWmNameAtom, protocolsAtom, deleteWindowAtom;
static RESTYPE counterType;

/* The value of a window's extended frame counter, if it has one. */
static Bool
sdlFrameCounter(WindowPtr pWin, int64_t *value)
{
    PropertyPtr prop;
    SyncCounter *counter;

    if (!counterType)
        for (RESTYPE type = 1; type <= lastResourceType && !counterType; type++)
            if (!strcmp(LookupResourceName(type), "SyncCounter"))
                counterType = type;
    if (!counterType ||
        dixLookupProperty(&prop, pWin, syncCounterAtom, serverClient, DixReadAccess) != Success ||
        prop->format != 32 || prop->size < 2 ||
        dixLookupResourceByType((void **) &counter, ((CARD32 *) prop->data)[1], counterType,
                                serverClient, DixReadAccess) != Success)
        return FALSE;
    *value = counter->value;
    return TRUE;
}

static Bool
sdlDamaged(RegionPtr region)
{
    RegionRec overlap;
    Bool damaged;

    RegionNull(&overlap);
    RegionIntersect(&overlap, DamageRegion(damage), region);
    damaged = RegionNotEmpty(&overlap);
    RegionUninit(&overlap);
    return damaged;
}

static void
sdlFrameDrawn(WindowPtr pWin, int64_t value)
{
    CARD64 now = GetTimeInMicros();
    xEvent event = { .u.clientMessage.window = pWin->drawable.id };

    event.u.u.type = ClientMessage;
    event.u.u.detail = 32;
    event.u.clientMessage.u.l.type = frameDrawnAtom;
    event.u.clientMessage.u.l.longs0 = (CARD32) value;
    event.u.clientMessage.u.l.longs1 = (CARD32) ((uint64_t) value >> 32);
    event.u.clientMessage.u.l.longs2 = (CARD32) now;
    event.u.clientMessage.u.l.longs3 = (CARD32) (now >> 32);
    DeliverEventsToWindow(PickPointer(serverClient), pWin, &event, 1, NoEventMask, NullGrab);
}

/* Each viewable top-level with a frame counter: holds a frame drawn now, or
 * answers one done whose damage has been copied. */
static int
sdlFrameVisit(WindowPtr pWin, void *data)
{
    SdlFrameWalk *walk = data;
    SdlFrame *frame;
    int64_t value;

    if (!pWin->viewable)
        return WT_DONTWALKCHILDREN;
    if (!sdlFrameCounter(pWin, &value))
        return WT_WALKCHILDREN;
    frame = dixLookupPrivate(&pWin->devPrivates, &frameKey);
    if (value & 1) {
        if (!frame->drawing) {
            frame->drawing = TRUE;
            frame->since = walk->now;
        }
        if (walk->now - frame->since < FRAME_HOLD) {
            RegionUnion(walk->held, walk->held, &pWin->borderClip);
            walk->wait = min(walk->wait, FRAME_HOLD - (walk->now - frame->since));
        }
    } else {
        frame->drawing = FALSE;
        if (walk->answer && value != frame->answered && !(damage && sdlDamaged(&pWin->borderClip))) {
            frame->answered = value;
            sdlFrameDrawn(pWin, value);
        }
    }
    return WT_DONTWALKCHILDREN;
}

/* Before the server waits, when it has drawn all its clients asked so far:
 * copy damage once its frame is due, and wake in time for the next copy. A
 * frame is due FRAME_INTERVAL after the last. A toolkit often draws its
 * answer to an event in two parts a few milliseconds apart (GTK's menus):
 * after a pause the second part follows the first without that wait, so the
 * page paints both in one frame of its own. */
/* The server's keyboard takes SDL's as its device, with its keymap, before any
 * client asks: otherwise the first key switches it, XKB tells the clients of a
 * new keyboard, and IceWM ungrabs and grabs its keys again, about 140 of them,
 * while a chord that comes meanwhile finds no grab (2 of 31 loads in Firefox). */
static void sdlFindSpareKeys(XkbDescPtr xkb);

static void
sdlAdoptKeyboard(void)
{
    DeviceIntPtr keyboard = sdlKeyboard ? sdlKeyboard->dixdev : NULL;

    if (!keyboard || inputInfo.keyboard->last.slave == keyboard)
        return;
    sdlFindSpareKeys(keyboard->key->xkbInfo->desc);
    XkbCopyDeviceKeymap(inputInfo.keyboard, keyboard);
    inputInfo.keyboard->last.slave = keyboard;
    inputInfo.keyboard->lastSlave = keyboard;
}

/* The window's title is its X program's: the name of the topmost window shown that has one, a
 * dialog's (WM_TRANSIENT_FOR) apart, under a window manager's frames too. */
static int
sdlTitleVisit(WindowPtr pWin, void *data)
{
    PropertyPtr name, owner;

    if (!pWin->parent)
        return WT_WALKCHILDREN;
    if (!pWin->mapped || pWin->overrideRedirect ||
        dixLookupProperty(&owner, pWin, XA_WM_TRANSIENT_FOR, serverClient, DixReadAccess) == Success)
        return WT_DONTWALKCHILDREN;
    if (dixLookupProperty(&name, pWin, netWmNameAtom, serverClient, DixReadAccess) != Success &&
        dixLookupProperty(&name, pWin, XA_WM_NAME, serverClient, DixReadAccess) != Success)
        return WT_WALKCHILDREN;
    if (name->format != 8 || name->size == 0)
        return WT_WALKCHILDREN;
    *(PropertyPtr *) data = name;
    return WT_STOPWALKING;
}

static void
sdlFollowTitle(ScreenPtr pScreen)
{
    PropertyPtr name = NULL;
    char title[256];

    TraverseTree(pScreen->root, sdlTitleVisit, &name);
    if (!name)
        return;
    snprintf(title, sizeof(title), "%.*s", (int) name->size, (const char *) name->data);
    if (strcmp(title, SDL_GetWindowTitle(window)) != 0)
        SDL_SetWindowTitle(window, title);
}

/* A window manager's close (demos/windows): the window with the keyboard, or else the topmost, is asked, where its program says
 * that it takes WM_DELETE_WINDOW, and ends by itself or puts its question about unsaved work. The
 * server ends, as on SIGTERM, for one that does not take it, and at a second close while the window
 * asked is still there and nothing was pressed since: the program hangs, or its question is passed over. */
#define CLOSE_AGAIN 1000        /* ms: two closes nearer than this are one */
static volatile Bool sdlCloseWanted, sdlUsedSince;

static int
sdlTopVisit(WindowPtr pWin, void *data)
{
    if (!pWin->parent)
        return WT_WALKCHILDREN;
    if (!pWin->mapped || pWin->overrideRedirect || pWin->drawable.class == InputOnly)
        return WT_DONTWALKCHILDREN;
    *(WindowPtr *) data = pWin;
    return WT_STOPWALKING;
}

static Bool
sdlTakesDelete(WindowPtr pWin)
{
    PropertyPtr protocols;

    if (dixLookupProperty(&protocols, pWin, protocolsAtom, serverClient, DixReadAccess) != Success ||
        protocols->format != 32)
        return FALSE;
    for (CARD32 i = 0; i < protocols->size; i++)
        if (((CARD32 *) protocols->data)[i] == deleteWindowAtom)
            return TRUE;
    return FALSE;
}

static void
sdlClose(ScreenPtr pScreen)
{
    static XID asked;
    static CARD32 askedAt;
    CARD32 now = GetTimeInMillis();
    WindowPtr top = inputInfo.keyboard->focus->win, before;
    xEvent event = { .u.clientMessage.window = 0 };

    if (!sdlUsedSince && asked && dixLookupWindow(&before, asked, serverClient, DixReadAccess) == Success &&
        before->mapped) {
        if (now - askedAt >= CLOSE_AGAIN)
            GiveUp(SIGTERM);
        return;
    }
    /* PointerRoot and None are small numbers, not windows. */
    if ((uintptr_t) top <= (uintptr_t) FollowKeyboardWin || top == pScreen->root) {
        top = NULL;
        TraverseTree(pScreen->root, sdlTopVisit, &top);
    }
    while (top && top->parent != pScreen->root)
        top = top->parent;
    if (!top || !sdlTakesDelete(top)) {
        GiveUp(SIGTERM);
        return;
    }
    asked = top->drawable.id;
    askedAt = now;
    sdlUsedSince = FALSE;
    event.u.u.type = ClientMessage;
    event.u.u.detail = 32;
    event.u.clientMessage.window = asked;
    event.u.clientMessage.u.l.type = protocolsAtom;
    event.u.clientMessage.u.l.longs0 = deleteWindowAtom;
    event.u.clientMessage.u.l.longs1 = now;
    DeliverEventsToWindow(PickPointer(serverClient), top, &event, 1, NoEventMask, NullGrab);
}

static void sdlFollowGrab(void);
static void sdlFollowSpareKeys(void);
static void sdlShowCursor(SDL_SystemCursor shape);

static void
sdlBlockHandler(ScreenPtr pScreen, void *timeout)
{
    RegionRec held;
    SdlFrameWalk walk = { .now = GetTimeInMillis(), .held = &held, .wait = FRAME_HOLD };

    /* Each time the server waits: SDL's keyboard is the server's from the first,
     * before any client's request is read; the capture follows the game's grab. */
    sdlAdoptKeyboard();
    sdlFollowGrab();
    sdlFollowSpareKeys();
    sdlFollowTitle(pScreen);
    if (sdlCloseWanted) {
        sdlCloseWanted = FALSE;
        sdlClose(pScreen);
    }
    pScreen->BlockHandler = screenBlockHandler;
    (*pScreen->BlockHandler) (pScreen, timeout);
    screenBlockHandler = pScreen->BlockHandler;
    pScreen->BlockHandler = sdlBlockHandler;

    RegionNull(&held);
    if (damage && RegionNotEmpty(DamageRegion(damage))) {
        CARD32 since = walk.now - lastCopy;

        TraverseTree(pScreen->root, sdlFrameVisit, &walk);
        if (RegionNotEmpty(&held))
            AdjustWaitForDelay(timeout, walk.wait);
        if (since >= FRAME_INTERVAL) {
            if (sdlCopyDamage(&held))
                mayFollow = since >= 2 * FRAME_INTERVAL;
        } else if (mayFollow && since >= SETTLE_INTERVAL) {
            if (sdlCopyDamage(&held))
                mayFollow = FALSE;
        } else
            AdjustWaitForDelay(timeout, (mayFollow ? SETTLE_INTERVAL : FRAME_INTERVAL) - since);
    }
    walk.answer = TRUE;
    TraverseTree(pScreen->root, sdlFrameVisit, &walk);
    RegionUninit(&held);
}

/* SDL's scancodes are USB usages; X's keymap is evdev's, Linux key codes
 * plus 8. SDL's AltGr (the page's AltGraph) is the keymap's <LVL3>, 92, the
 * third level's shift, whatever the layout makes of the right Alt. */
static const unsigned char evdevKeycodes[SDL_NUM_SCANCODES] = {
    [SDL_SCANCODE_A] = 30, [SDL_SCANCODE_B] = 48, [SDL_SCANCODE_C] = 46, [SDL_SCANCODE_D] = 32,
    [SDL_SCANCODE_E] = 18, [SDL_SCANCODE_F] = 33, [SDL_SCANCODE_G] = 34, [SDL_SCANCODE_H] = 35,
    [SDL_SCANCODE_I] = 23, [SDL_SCANCODE_J] = 36, [SDL_SCANCODE_K] = 37, [SDL_SCANCODE_L] = 38,
    [SDL_SCANCODE_M] = 50, [SDL_SCANCODE_N] = 49, [SDL_SCANCODE_O] = 24, [SDL_SCANCODE_P] = 25,
    [SDL_SCANCODE_Q] = 16, [SDL_SCANCODE_R] = 19, [SDL_SCANCODE_S] = 31, [SDL_SCANCODE_T] = 20,
    [SDL_SCANCODE_U] = 22, [SDL_SCANCODE_V] = 47, [SDL_SCANCODE_W] = 17, [SDL_SCANCODE_X] = 45,
    [SDL_SCANCODE_Y] = 21, [SDL_SCANCODE_Z] = 44,
    [SDL_SCANCODE_1] = 2, [SDL_SCANCODE_2] = 3, [SDL_SCANCODE_3] = 4, [SDL_SCANCODE_4] = 5,
    [SDL_SCANCODE_5] = 6, [SDL_SCANCODE_6] = 7, [SDL_SCANCODE_7] = 8, [SDL_SCANCODE_8] = 9,
    [SDL_SCANCODE_9] = 10, [SDL_SCANCODE_0] = 11,
    [SDL_SCANCODE_RETURN] = 28, [SDL_SCANCODE_ESCAPE] = 1, [SDL_SCANCODE_BACKSPACE] = 14,
    [SDL_SCANCODE_TAB] = 15, [SDL_SCANCODE_SPACE] = 57, [SDL_SCANCODE_MINUS] = 12,
    [SDL_SCANCODE_EQUALS] = 13, [SDL_SCANCODE_LEFTBRACKET] = 26, [SDL_SCANCODE_RIGHTBRACKET] = 27,
    [SDL_SCANCODE_BACKSLASH] = 43, [SDL_SCANCODE_NONUSHASH] = 43, [SDL_SCANCODE_SEMICOLON] = 39,
    [SDL_SCANCODE_APOSTROPHE] = 40, [SDL_SCANCODE_GRAVE] = 41, [SDL_SCANCODE_COMMA] = 51,
    [SDL_SCANCODE_PERIOD] = 52, [SDL_SCANCODE_SLASH] = 53, [SDL_SCANCODE_CAPSLOCK] = 58,
    [SDL_SCANCODE_F1] = 59, [SDL_SCANCODE_F2] = 60, [SDL_SCANCODE_F3] = 61, [SDL_SCANCODE_F4] = 62,
    [SDL_SCANCODE_F5] = 63, [SDL_SCANCODE_F6] = 64, [SDL_SCANCODE_F7] = 65, [SDL_SCANCODE_F8] = 66,
    [SDL_SCANCODE_F9] = 67, [SDL_SCANCODE_F10] = 68, [SDL_SCANCODE_F11] = 87, [SDL_SCANCODE_F12] = 88,
    [SDL_SCANCODE_PRINTSCREEN] = 99, [SDL_SCANCODE_SCROLLLOCK] = 70, [SDL_SCANCODE_PAUSE] = 119,
    [SDL_SCANCODE_INSERT] = 110, [SDL_SCANCODE_HOME] = 102, [SDL_SCANCODE_PAGEUP] = 104,
    [SDL_SCANCODE_DELETE] = 111, [SDL_SCANCODE_END] = 107, [SDL_SCANCODE_PAGEDOWN] = 109,
    [SDL_SCANCODE_RIGHT] = 106, [SDL_SCANCODE_LEFT] = 105, [SDL_SCANCODE_DOWN] = 108,
    [SDL_SCANCODE_UP] = 103, [SDL_SCANCODE_NUMLOCKCLEAR] = 69, [SDL_SCANCODE_KP_DIVIDE] = 98,
    [SDL_SCANCODE_KP_MULTIPLY] = 55, [SDL_SCANCODE_KP_MINUS] = 74, [SDL_SCANCODE_KP_PLUS] = 78,
    [SDL_SCANCODE_KP_ENTER] = 96, [SDL_SCANCODE_KP_1] = 79, [SDL_SCANCODE_KP_2] = 80,
    [SDL_SCANCODE_KP_3] = 81, [SDL_SCANCODE_KP_4] = 75, [SDL_SCANCODE_KP_5] = 76,
    [SDL_SCANCODE_KP_6] = 77, [SDL_SCANCODE_KP_7] = 71, [SDL_SCANCODE_KP_8] = 72,
    [SDL_SCANCODE_KP_9] = 73, [SDL_SCANCODE_KP_0] = 82, [SDL_SCANCODE_KP_PERIOD] = 83,
    [SDL_SCANCODE_NONUSBACKSLASH] = 86, [SDL_SCANCODE_APPLICATION] = 127,
    [SDL_SCANCODE_LCTRL] = 29, [SDL_SCANCODE_LSHIFT] = 42, [SDL_SCANCODE_LALT] = 56,
    [SDL_SCANCODE_LGUI] = 125, [SDL_SCANCODE_RCTRL] = 97, [SDL_SCANCODE_RSHIFT] = 54,
    [SDL_SCANCODE_RALT] = 100, [SDL_SCANCODE_RGUI] = 126, [SDL_SCANCODE_MODE] = 84,
};

/* Text the US keymap cannot type (é, an emoji, CJK, an input method's) goes as
 * xdotool types it: each character's keysym is bound to a spare keycode, which
 * is pressed and let go. The spare keys are those above SDL's, which no page
 * can press: the keymap's symbols for them (a multimedia keyboard's) are taken
 * away before any client asks, so that no window manager grabs one.
 * The input thread gives a character the spare key that has its keysym, or the
 * one least recently used, and the server binds it as it reads the press
 * (sdlKeyPress). A client looks a key up when it reads the press, in the
 * server's keymap as it is then, so a key gets no other keysym before the
 * client has read its last press. Its answer to _NET_WM_PING, sent after the
 * press, says so; for a window that takes no pings nothing does, and
 * SPARE_HOLD after its last press stands for it. A text that needs more keys
 * waits, and the keys typed after it behind it (sdlNextEvent). */
#define SPARE_HOLD 250
/* In a ping's fourth word, which its answer repeats: the server's, no window manager's. */
#define SPARE_PING 0x646f6c79
static KeyCode sdlSpareKeys[MAP_LENGTH];
static volatile int sdlSpareCount;
/* By keycode, the input thread's: each spare key's keysym, and the number of its last press. */
static KeySym sdlSpareSyms[MAP_LENGTH];
static CARD32 sdlSparePress[MAP_LENGTH];
/* The presses of spare keys: those queued, delivered, asked about and read by their clients. */
static CARD32 sdlPresses, sdlDelivered, sdlAsked;
static volatile CARD32 sdlRead;
/* The text that waits for a key, and when the window it was typed into lost the keys, or 0. */
static char sdlWaiting[SDL_TEXTINPUTEVENT_TEXT_SIZE];
static volatile Uint32 sdlLeftAt;
static WindowPtr sdlTypedInto;
static OsTimerPtr sdlHoldTimer;

static void
sdlFindSpareKeys(XkbDescPtr xkb)
{
    int above = 0, count = 0;

    for (int scancode = 0; scancode < SDL_NUM_SCANCODES; scancode++)
        above = max(above, evdevKeycodes[scancode] + 8);
    for (int key = max(above + 1, xkb->min_key_code); key <= xkb->max_key_code; key++) {
        if (xkb->map->modmap[key])
            continue;
        xkb->map->key_sym_map[key].group_info = 0;
        sdlSpareKeys[count++] = key;
    }
    sdlSpareCount = count;
}

/* The spare key with the keysym already, or the one least recently used if its client has read it, or 0. */
static KeyCode
sdlSpareKey(KeySym sym)
{
    KeyCode oldest = sdlSpareKeys[0];

    for (int i = 0; i < sdlSpareCount; i++) {
        KeyCode key = sdlSpareKeys[i];

        if (sdlSpareSyms[key] == sym)
            return key;
        if (sdlSparePress[key] < sdlSparePress[oldest])
            oldest = key;
    }
    return sdlSparePress[oldest] <= sdlRead ? oldest : 0;
}

/* The character UTF-8 text starts with, which it is moved past. */
static Uint32
sdlCharacter(const unsigned char **text)
{
    const unsigned char *at = *text;
    int length = *at < 0xc0 ? 1 : *at < 0xe0 ? 2 : *at < 0xf0 ? 3 : 4;
    Uint32 character = length == 1 ? *at : *at & (0x7f >> length);

    for (int i = 1; i < length; i++) {
        if ((at[i] & 0xc0) != 0x80)
            length = i;
        else
            character = character << 6 | (at[i] & 0x3f);
    }
    *text = at + length;
    return character;
}

/* On the input thread. A keysym is Latin-1's character, or 0x1000000 above any other. */
static void
sdlTypeText(const char *text)
{
    const unsigned char *at = (const unsigned char *) text;

    while (*at) {
        const unsigned char *from = at;
        Uint32 character = sdlCharacter(&at);
        KeySym sym = character < 0x100 ? character : 0x1000000 | character;
        KeyCode key;

        if (!sdlKeyboard || !sdlSpareCount || character < 0x20 || (character >= 0x7f && character < 0xa0))
            continue;
        key = sdlSpareKey(sym);
        if (!key) {
            at = from;
            break;
        }
        sdlSpareSyms[key] = sym;
        sdlSparePress[key] = ++sdlPresses;
        KdEnqueueKeyboardEvent(sdlKeyboard, key, FALSE);
        KdEnqueueKeyboardEvent(sdlKeyboard, key, TRUE);
    }
    if (!*sdlWaiting)
        sdlLeftAt = 0;
    memmove(sdlWaiting, at, strlen((const char *) at) + 1);
}

/* The window with the keys, or the one around it, that says it answers pings. */
static WindowPtr
sdlPingedWindow(WindowPtr pWin)
{
    Atom protocols = MakeAtom("WM_PROTOCOLS", 12, TRUE), ping = MakeAtom("_NET_WM_PING", 12, TRUE);
    PropertyPtr prop;

    for (; pWin; pWin = pWin->parent)
        if (dixLookupProperty(&prop, pWin, protocols, serverClient, DixReadAccess) == Success && prop->format == 32)
            for (int i = 0; i < prop->size; i++)
                if (((CARD32 *) prop->data)[i] == ping)
                    return pWin;
    return NULL;
}

static WindowPtr
sdlKeysWindow(void)
{
    WindowPtr focus = inputInfo.keyboard->focus->win;

    return focus == PointerRootWin ? GetSpriteWindow(inputInfo.pointer) : focus == NoneWin ? NULL : focus;
}

static CARD32
sdlHeld(OsTimerPtr timer, CARD32 now, void *data)
{
    sdlRead = sdlAsked;
    return 0;
}

/* Each time the server waits: asks the window with the keys for word that it has read the spare keys'
 * presses. One that lost the keys, or is gone, holds back nothing typed since:
 * should it read its last presses only then, those whose keys the next window needed come out wrong. */
static void
sdlFollowSpareKeys(void)
{
    WindowPtr keys = sdlKeysWindow(), window;
    xEvent event = { .u.clientMessage.window = None };

    if (sdlRead != sdlAsked && keys != sdlTypedInto) {
        sdlLeftAt = SDL_GetTicks();
        sdlRead = sdlAsked;
    }
    if (sdlAsked == sdlDelivered || inputInfo.keyboard->deviceGrab.sync.frozen)
        return;
    sdlAsked = sdlDelivered;
    sdlTypedInto = keys;
    TimerCancel(sdlHoldTimer);
    window = sdlPingedWindow(keys);
    if (!window) {
        sdlHoldTimer = TimerSet(sdlHoldTimer, 0, SPARE_HOLD, sdlHeld, NULL);
        return;
    }
    event.u.clientMessage.window = window->drawable.id;
    event.u.u.type = ClientMessage;
    event.u.u.detail = 32;
    event.u.clientMessage.u.l.type = MakeAtom("WM_PROTOCOLS", 12, TRUE);
    event.u.clientMessage.u.l.longs0 = MakeAtom("_NET_WM_PING", 12, TRUE);
    event.u.clientMessage.u.l.longs1 = sdlAsked;
    event.u.clientMessage.u.l.longs2 = window->drawable.id;
    event.u.clientMessage.u.l.longs3 = SPARE_PING;
    DeliverEventsToWindow(PickPointer(serverClient), window, &event, 1, NoEventMask, NullGrab);
}

/* A client answers a ping with the same message to the root window. The server's own ends here. */
static int (*sendEvent) (ClientPtr client);

static int
sdlSendEvent(ClientPtr client)
{
    REQUEST(xSendEventReq);
    xEvent *event = &stuff->event;

    if (client->req_len == bytes_to_int32(sizeof(xSendEventReq)) &&
        (event->u.u.type & 0x7f) == ClientMessage && event->u.u.detail == 32 &&
        event->u.clientMessage.u.l.longs3 == SPARE_PING) {
        sdlRead = max(sdlRead, min((CARD32) event->u.clientMessage.u.l.longs1, sdlAsked));
        return Success;
    }
    return (*sendEvent) (client);
}

/* On the server's thread, as it reads a key's press: a spare key's keysym is
 * first bound on SDL's keyboard and the core keyboard, with and without Shift. */
static void
sdlKeyPress(int screen, InternalEvent *event, DeviceIntPtr dev)
{
    KeyCode key = event->device_event.detail.key;
    KeySym sym = sdlSpareSyms[key], syms[] = { sym, sym };
    KeySymsRec map = { .map = syms, .minKeyCode = key, .maxKeyCode = key, .mapWidth = 2 };
    DeviceIntPtr keyboards[] = { dev, inputInfo.keyboard };

    if (sym && sdlKeyboard && dev == sdlKeyboard->dixdev) {
        for (int i = 0; i < 2; i++) {
            XkbDescPtr xkb = keyboards[i]->key->xkbInfo->desc;

            if (!XkbKeyNumGroups(xkb, key) || XkbKeySym(xkb, key, 0) != sym)
                XkbApplyMappingChange(keyboards[i], &map, key, 1, NULL, serverClient);
        }
    }
    dev->public.processInputProc(event, dev);
    /* To the clients it goes as the core keyboard's, for which this is called next. */
    if (sym && sdlKeyboard && IsMaster(dev) && event->device_event.sourceid == sdlKeyboard->dixdev->id)
        sdlDelivered++;
}

/* A key's text, which Dolly's SDL sends right after its press: the next of the
 * keys and buttons, if that is text. */
static Bool
sdlKeyText(SDL_Event *text)
{
    return SDL_PeepEvents(text, 1, SDL_PEEKEVENT, SDL_KEYDOWN, SDL_MOUSEWHEEL) == 1 && text->type == SDL_TEXTINPUT &&
        SDL_PeepEvents(text, 1, SDL_GETEVENT, SDL_TEXTINPUT, SDL_TEXTINPUT) == 1;
}

static Bool
sdlUsText(const char *text)
{
    return text[0] >= ' ' && text[0] <= '~' && !text[1];
}

/* A key goes as its keycode, for the US keymap to type, if it types a
 * printable ASCII character without AltGr, makes a chord (Ctrl, Alt or the
 * logo key held), or is no character's (Enter, an arrow). A character's key
 * that types other text goes as that text (é on a layout's key), and one that
 * typed nothing in the page not at all: a dead key, a key an input method took.
 * The browser's repeat of a held key (SDL's, from input@0's records) goes as
 * the server's own repeat, which the server repeats no key to make
 * (xorg-server-dolly.patch): a second press of a held key it drops. */
static void
sdlKeyDown(const SDL_Keysym *keysym, Bool repeat)
{
    unsigned char code = evdevKeycodes[keysym->scancode];
    Bool character = keysym->sym >= ' ' && keysym->sym <= '~' && !(keysym->mod & (KMOD_CTRL | KMOD_GUI));
    SDL_Event text;
    Bool typed;

    if (!sdlKeyboard || !code)
        return;
    typed = character && sdlKeyText(&text);
    if (character && !(keysym->mod & KMOD_ALT)) {
        if (!typed)
            return;
        if ((keysym->mod & KMOD_MODE) || !sdlUsText(text.text.text)) {
            sdlTypeText(text.text.text);
            return;
        }
    }
    if (repeat && key_is_down(sdlKeyboard->dixdev, code + 8, KEY_POSTED)) {
        int count = GetKeyboardEvents(InputEventList, sdlKeyboard->dixdev, KeyPress, code + 8);

        for (int i = 0; i < count; i++) {
            if (InputEventList[i].any.type == ET_KeyPress)
                InputEventList[i].device_event.key_repeat = TRUE;
            mieqEnqueue(sdlKeyboard->dixdev, &InputEventList[i]);
        }
        return;
    }
    KdEnqueueKeyboardEvent(sdlKeyboard, code + 8, FALSE);
}

/* Where the page's pointer was last told, or -1. While a game has asked for its
 * grab, motion goes to the server as a delta from it, so that it moves the
 * server's pointer from where the game warps it, and the game reading raw
 * motion (SDL's relative mode on X) reads the mouse's motion: the pointer's
 * position read as motion spun its view. Otherwise it goes where the page's
 * pointer is, so that what a game's warps left is gone at the next move. While
 * SDL's mouse is relative (the page's pointer captured, below) the page's
 * motion is the delta, and this is where the capture began. */
static int pageX = -1, pageY;

static void
sdlMove(int *dx, int *dy)
{
    if (*dx || *dy)
        KdEnqueuePointerEvent(sdlPointer, buttonState | KD_MOUSE_DELTA, *dx, *dy, 0);
    *dx = *dy = 0;
}

/* A button is pressed where the page's pointer is, which a client may have
 * warped the server's from; with the pointer captured, where the server's is. */
static void
sdlButton(unsigned long button, Bool pressed, int x, int y)
{
    if (pressed)
        buttonState |= button;
    else
        buttonState &= ~button;
    if (SDL_GetRelativeMouseMode()) {
        KdEnqueuePointerEvent(sdlPointer, buttonState | KD_MOUSE_DELTA, 0, 0, 0);
        return;
    }
    KdEnqueuePointerEvent(sdlPointer, buttonState, x, y, 0);
    pageX = x;
    pageY = y;
}

static unsigned long
sdlButtonBit(Uint8 button)
{
    switch (button) {
    case SDL_BUTTON_LEFT: return KD_BUTTON_1;
    case SDL_BUTTON_MIDDLE: return KD_BUTTON_2;
    case SDL_BUTTON_RIGHT: return KD_BUTTON_3;
    default: return 0;
    }
}

/* A key pressed before the window it was meant for lost the keys is no other window's. */
static int
sdlTypedSince(void *left, SDL_Event *event)
{
    return (event->type != SDL_KEYDOWN && event->type != SDL_TEXTINPUT) || event->common.timestamp > *(Uint32 *) left;
}

/* The next event, if there is one. While a text waits for its keys the keyboard's stay in SDL's queue. */
static Bool
sdlNextEvent(SDL_Event *event)
{
    Uint32 left = sdlLeftAt;

    if (*sdlWaiting && left) {
        *sdlWaiting = '\0';
        SDL_FilterEvents(sdlTypedSince, &left);
    }
    if (*sdlWaiting)
        sdlTypeText(sdlWaiting);
    if (!*sdlWaiting)
        return SDL_PollEvent(event);
    SDL_PumpEvents();
    return SDL_PeepEvents(event, 1, SDL_GETEVENT, SDL_FIRSTEVENT, SDL_KEYDOWN - 1) == 1 ||
        SDL_PeepEvents(event, 1, SDL_GETEVENT, SDL_MOUSEMOTION, SDL_LASTEVENT) == 1;
}

/* SDL's events become the server's, from the one given to the last SDL has.
 * The motions read together go as one, unless a button or a key came between.
 * False once SDL has no more to give. */
static Bool
sdlQueueEvents(SDL_Event event)
{
    int dx = 0, dy = 0;

    do {
        if (event.type == SDL_MOUSEMOTION && sdlPointer) {
            if (SDL_GetRelativeMouseMode()) {
                dx += event.motion.xrel;
                dy += event.motion.yrel;
            } else if (pageX < 0 || !sdlGameAsked) {
                KdEnqueuePointerEvent(sdlPointer, buttonState, event.motion.x, event.motion.y, 0);
                pageX = event.motion.x;
                pageY = event.motion.y;
            } else {
                dx += event.motion.x - pageX;
                dy += event.motion.y - pageY;
                pageX = event.motion.x;
                pageY = event.motion.y;
            }
            continue;
        }
        if (sdlPointer)
            sdlMove(&dx, &dy);
        if (event.type == sdlCursorEvent) {
            sdlShowCursor(event.user.code);
            continue;
        }
        if (event.type == sdlCaptureEvent) {
            SDL_SetRelativeMouseMode(event.user.code ? SDL_TRUE : SDL_FALSE);
            /* At the capture's end the browser shows its pointer where the
             * capture took it, and the server's goes there at once, from
             * where the captured motion and the game's warps left it. */
            if (!event.user.code && sdlPointer && pageX >= 0)
                KdEnqueuePointerEvent(sdlPointer, buttonState, pageX, pageY, 0);
            continue;
        }
        if (event.type == SDL_MOUSEBUTTONDOWN || event.type == SDL_KEYDOWN || event.type == SDL_TEXTINPUT)
            sdlUsedSince = TRUE;
        switch (event.type) {
        case SDL_WINDOWEVENT:
            /* The browser ended the capture (its Escape), or the page lost the focus. */
            if (event.window.event == SDL_WINDOWEVENT_FOCUS_LOST && SDL_GetRelativeMouseMode())
                sdlCaptureLost = TRUE;
            if (event.window.event == SDL_WINDOWEVENT_CLOSE)
                sdlCloseWanted = TRUE;
            break;
        case SDL_QUIT:
            return FALSE;
        case SDL_MOUSEBUTTONDOWN:
        case SDL_MOUSEBUTTONUP:
            if (sdlPointer && sdlButtonBit(event.button.button))
                sdlButton(sdlButtonBit(event.button.button), event.type == SDL_MOUSEBUTTONDOWN,
                          event.button.x, event.button.y);
            break;
        case SDL_MOUSEWHEEL:
            if (sdlPointer && event.wheel.y) {
                unsigned long button = event.wheel.y > 0 ? KD_BUTTON_4 : KD_BUTTON_5;

                sdlButton(button, TRUE, event.wheel.mouseX, event.wheel.mouseY);
                sdlButton(button, FALSE, event.wheel.mouseX, event.wheel.mouseY);
            }
            break;
        case SDL_KEYDOWN:
            sdlKeyDown(&event.key.keysym, event.key.repeat);
            break;
        case SDL_KEYUP:
            /* The release of a key sdlKeyDown did not press, the server ignores. */
            if (sdlKeyboard && evdevKeycodes[event.key.keysym.scancode])
                KdEnqueueKeyboardEvent(sdlKeyboard, evdevKeycodes[event.key.keysym.scancode] + 8, TRUE);
            break;
        case SDL_TEXTINPUT:
            sdlTypeText(event.text.text);
            break;
        }
    } while (sdlNextEvent(&event));
    if (sdlPointer)
        sdlMove(&dx, &dy);
    return TRUE;
}

static void *
sdlInputThread(void *arg)
{
    SDL_Event event;
    Bool more = TRUE;

    while (more) {
        Bool waiting = *sdlWaiting;

        /* The server's SDL_PushEvent (the capture) cannot wake a wait in input@0's
         * read, so the wait ends every 50 ms for it: a click that starts a game's
         * grab, with the mouse then still, was captured only at its next motion,
         * after the page's second for the press had passed. A quit from the
         * driver comes as SDL_QUIT. */
        if (waiting)
            SDL_Delay(10);
        else if (!SDL_WaitEventTimeout(&event, 50))
            continue;
        input_lock();
        if (!waiting || sdlNextEvent(&event))
            more = sdlQueueEvents(event);
        input_unlock();
        (void) !write(sdlWakePipe[1], "", 1);
    }
    return NULL;
}

static void
sdlWoken(int fd, int ready, void *data)
{
    char bytes[64];

    (void) !read(fd, bytes, sizeof bytes);
}

/* The damage goes before the damage layer, which closes first among those
 * that wrap the screen when its resources are made. */
static Bool
sdlCloseScreen(ScreenPtr pScreen)
{
    DamageDestroy(damage);
    damage = NULL;
    pScreen->CloseScreen = screenCloseScreen;
    return (*pScreen->CloseScreen) (pScreen);
}

static Bool
sdlCreateResources(ScreenPtr pScreen)
{
    PixmapPtr pixmap = (*pScreen->GetScreenPixmap) (pScreen);

    damage = DamageCreate(NULL, NULL, DamageReportNone, TRUE, pScreen, pScreen);
    if (!damage)
        return FALSE;
    DamageRegister(&pixmap->drawable, damage);
    screenCloseScreen = pScreen->CloseScreen;
    pScreen->CloseScreen = sdlCloseScreen;
    return TRUE;
}

static Bool
sdlFinishInitScreen(ScreenPtr pScreen)
{
    if (!dixRegisterPrivateKey(&frameKey, PRIVATE_WINDOW, sizeof(SdlFrame)))
        return FALSE;
    syncCounterAtom = MakeAtom("_NET_WM_SYNC_REQUEST_COUNTER", strlen("_NET_WM_SYNC_REQUEST_COUNTER"), TRUE);
    netWmNameAtom = MakeAtom("_NET_WM_NAME", strlen("_NET_WM_NAME"), TRUE);
    protocolsAtom = MakeAtom("WM_PROTOCOLS", strlen("WM_PROTOCOLS"), TRUE);
    deleteWindowAtom = MakeAtom("WM_DELETE_WINDOW", strlen("WM_DELETE_WINDOW"), TRUE);
    frameDrawnAtom = MakeAtom("_NET_WM_FRAME_DRAWN", strlen("_NET_WM_FRAME_DRAWN"), TRUE);
    counterType = 0;
    screenBlockHandler = pScreen->BlockHandler;
    pScreen->BlockHandler = sdlBlockHandler;
    return TRUE;
}

static void
sdlScreenFini(KdScreenInfo *screen)
{
    SDL_DestroyWindow(window);
    window = NULL;
}

/* A client's cursor is nearly always a glyph of the cursor font
 * (XCreateFontCursor, and libXcursor without a theme): the request that makes
 * one marks the cursor with its glyph, plus one, and the pointer takes SDL's
 * system cursor of that shape. Any other cursor is the arrow. The mark lives
 * and dies with the cursor: an id outlives it, as the next client to take the
 * departed one's place allocates the same ids. */
static DevPrivateKeyRec glyphKey;
static int (*createGlyphCursor) (ClientPtr);
static SDL_Cursor *systemCursors[SDL_NUM_SYSTEM_CURSORS];

static int
sdlCreateGlyphCursor(ClientPtr client)
{
    REQUEST(xCreateGlyphCursorReq);
    XID id = stuff->cid;
    unsigned glyph = stuff->sourceChar;
    int status = (*createGlyphCursor) (client);
    CursorPtr cursor;

    if (status == Success &&
        dixLookupResourceByType((void **) &cursor, id, RT_CURSOR, client, DixReadAccess) == Success)
        *(unsigned *) dixGetPrivateAddr(&cursor->devPrivates, &glyphKey) = glyph + 1;
    return status;
}

static SDL_SystemCursor
sdlCursorShape(CursorPtr cursor)
{
    if (cursor) {
        switch (*(unsigned *) dixGetPrivateAddr(&cursor->devPrivates, &glyphKey) - 1) {
        case XC_xterm: return SDL_SYSTEM_CURSOR_IBEAM;
        case XC_hand1: case XC_hand2: return SDL_SYSTEM_CURSOR_HAND;
        case XC_watch: return SDL_SYSTEM_CURSOR_WAIT;
        case XC_crosshair: case XC_cross: case XC_tcross: return SDL_SYSTEM_CURSOR_CROSSHAIR;
        case XC_fleur: return SDL_SYSTEM_CURSOR_SIZEALL;
        case XC_sb_h_double_arrow: case XC_left_side: case XC_right_side: return SDL_SYSTEM_CURSOR_SIZEWE;
        case XC_sb_v_double_arrow: case XC_top_side: case XC_bottom_side: return SDL_SYSTEM_CURSOR_SIZENS;
        case XC_top_left_corner: case XC_bottom_right_corner: return SDL_SYSTEM_CURSOR_SIZENWSE;
        case XC_top_right_corner: case XC_bottom_left_corner: return SDL_SYSTEM_CURSOR_SIZENESW;
        }
    }
    return SDL_SYSTEM_CURSOR_ARROW;
}

static Bool
sdlRealizeCursor(DeviceIntPtr dev, ScreenPtr screen, CursorPtr cursor)
{
    return TRUE;
}

static Bool
sdlUnrealizeCursor(DeviceIntPtr dev, ScreenPtr screen, CursorPtr cursor)
{
    return TRUE;
}

static void
sdlSetCursor(DeviceIntPtr dev, ScreenPtr screen, CursorPtr cursor, int x, int y)
{
    SDL_Event event = { .type = sdlCursorEvent };

    event.user.code = sdlCursorShape(cursor);
    if (sdlCursorEvent)
        SDL_PushEvent(&event);
}

/* On the input thread. */
static void
sdlShowCursor(SDL_SystemCursor shape)
{
    if (!systemCursors[shape])
        systemCursors[shape] = SDL_CreateSystemCursor(shape);
    if (systemCursors[shape])
        SDL_SetCursor(systemCursors[shape]);
}

static void
sdlMoveCursor(DeviceIntPtr dev, ScreenPtr screen, int x, int y)
{
}

static Bool
sdlDeviceCursorInitialize(DeviceIntPtr dev, ScreenPtr screen)
{
    return TRUE;
}

static void
sdlDeviceCursorCleanup(DeviceIntPtr dev, ScreenPtr screen)
{
}

static miPointerSpriteFuncRec sdlSpriteFuncs = {
    sdlRealizeCursor,
    sdlUnrealizeCursor,
    sdlSetCursor,
    sdlMoveCursor,
    sdlDeviceCursorInitialize,
    sdlDeviceCursorCleanup
};

static Bool
sdlCursorInit(ScreenPtr screen)
{
    /* Before the first cursor, the root's, is made. */
    if (!dixRegisterPrivateKey(&glyphKey, PRIVATE_CURSOR, sizeof(unsigned)))
        return FALSE;
    if (!createGlyphCursor) {
        createGlyphCursor = ProcVector[X_CreateGlyphCursor];
        ProcVector[X_CreateGlyphCursor] = sdlCreateGlyphCursor;
    }
    return miPointerInitialize(screen, &sdlSpriteFuncs, &kdPointerScreenFuncs, FALSE);
}

static KdCardFuncs sdlFuncs = {
    .scrinit = sdlScreenInit,
    .finishInitScreen = sdlFinishInitScreen,
    .createRes = sdlCreateResources,
    .scrfini = sdlScreenFini,
    .initCursor = sdlCursorInit,
};

static Status
sdlKeyboardInit(KdKeyboardInfo *ki)
{
    ki->minScanCode = 8;
    ki->maxScanCode = 255;
    free(ki->name);
    ki->name = strdup("Xsdl keyboard");
    sdlKeyboard = ki;
    return Success;
}

/* The terminal the server was started at reads no key while SDL has the
 * keyboard, yet its interrupt key would still signal the server and its
 * clients: the key is a client's, so the terminal makes no signal of it
 * until the keyboard is its own again, as kdrive's Linux keyboard sets its
 * console raw. */
static struct termios sdlTerminalMode;
static int sdlTerminal = -1;

static Status
sdlKeyboardEnable(KdKeyboardInfo *ki)
{
    struct termios mode;

    if (sdlTerminal < 0 && (sdlTerminal = open("/dev/tty", O_RDWR | O_NOCTTY)) >= 0) {
        if (tcgetattr(sdlTerminal, &sdlTerminalMode) == 0) {
            mode = sdlTerminalMode;
            mode.c_lflag &= ~ISIG;
            tcsetattr(sdlTerminal, TCSANOW, &mode);
        } else {
            close(sdlTerminal);
            sdlTerminal = -1;
        }
    }
    return Success;
}

static void
sdlKeyboardDisable(KdKeyboardInfo *ki)
{
    if (sdlTerminal >= 0) {
        tcsetattr(sdlTerminal, TCSANOW, &sdlTerminalMode);
        close(sdlTerminal);
        sdlTerminal = -1;
    }
}

static void
sdlKeyboardFini(KdKeyboardInfo *ki)
{
    sdlKeyboard = NULL;
}

static KdKeyboardDriver sdlKeyboardDriver = {
    .name = "sdl",
    .Init = sdlKeyboardInit,
    .Enable = sdlKeyboardEnable,
    .Disable = sdlKeyboardDisable,
    .Fini = sdlKeyboardFini,
};

static Status
sdlMouseInit(KdPointerInfo *pi)
{
    pi->nButtons = 7;
    pi->nAxes = 3;
    free(pi->name);
    pi->name = strdup("Xsdl pointer");
    sdlPointer = pi;
    return Success;
}

/* Motion goes as deltas (sdlMove), which the server would accelerate: the
 * pointer goes as far as the mouse. */
static Status
sdlMouseEnable(KdPointerInfo *pi)
{
    InitPointerAccelerationScheme(pi->dixdev, PtrAccelNoOp);
    return Success;
}

static void
sdlMouseFini(KdPointerInfo *pi)
{
    sdlPointer = NULL;
}

static KdPointerDriver sdlMouseDriver = {
    .name = "sdl",
    .Init = sdlMouseInit,
    .Enable = sdlMouseEnable,
    .Fini = sdlMouseFini,
};

/* A game grabs the pointer confined to its window (SDL's relative mouse mode
 * and its window grab do, as soon as the game has the focus), but the page's
 * pointer goes on wherever it is moved: over the title bar's close button, a
 * press would still be the game's. So a game's grab holds from a press in
 * its window to a press outside it while the page's pointer is not captured,
 * which goes where it lands, and confines
 * the server's pointer to nothing, so that it stays where the page's is. The
 * game's own way out, its pause menu ungrabbing, is unchanged. Other grabs
 * are left alone: menus' and the window manager's confine to nothing, or to
 * the root window (twm's, as it places a new window where the pointer goes).
 * Each game's request is kept, as several run at once, and the press in a
 * game's window goes there first, as any click does: the window manager
 * focuses and raises the game, and its grab follows (sdlFollowGrab). */
#define SDL_GAMES 8
typedef struct {
    ClientPtr client;
    xGrabPointerReq request;
} SdlGame;
static SdlGame sdlGames[SDL_GAMES];
/* The game a press went into, and when: its grab is due. */
static SdlGame *sdlPressed;
static CARD32 sdlPressedAt;
static int (*grabPointer) (ClientPtr);
static int (*ungrabPointer) (ClientPtr);

static WindowPtr
sdlGameWindow(SdlGame *game)
{
    WindowPtr window = NULL;

    if (game->client && (clients[game->client->index] != game->client ||
                         dixLookupWindow(&window, game->request.grabWindow, game->client,
                                         DixGetAttrAccess) != Success))
        game->client = NULL;
    return game->client ? window : NULL;
}

/* The game whose grab holds the pointer, if one's does. */
static SdlGame *
sdlGameHolding(DeviceIntPtr pointer)
{
    GrabPtr grab = pointer->deviceGrab.grab;

    for (SdlGame *game = sdlGames; grab && !pointer->deviceGrab.implicitGrab && game < sdlGames + SDL_GAMES; game++)
        if (game->client && SameClient(grab, game->client))
            return game;
    return NULL;
}

/* The client's game, or a place for it while one is free. */
static SdlGame *
sdlGameOf(ClientPtr client)
{
    SdlGame *free = NULL;

    for (SdlGame *game = sdlGames; game < sdlGames + SDL_GAMES; game++) {
        if (game->client == client)
            return game;
        if (!free && !sdlGameWindow(game))
            free = game;
    }
    return free;
}

static Bool
sdlGameGrab(SdlGame *game, DeviceIntPtr pointer)
{
    xGrabPointerReq *request = &game->request;
    GrabMask mask = { .core = request->eventMask };
    CARD8 status;

    GrabDevice(game->client, pointer, request->pointerMode, request->keyboardMode,
               request->grabWindow, request->ownerEvents, CurrentTime, &mask, CORE,
               request->cursor, None, &status);
    return status == GrabSuccess;
}

/* Granted at once while the game holds the pointer or a press in its window
 * does (the one that asked); otherwise granted from the next press there. */
static int
sdlGrabPointer(ClientPtr client)
{
    REQUEST(xGrabPointerReq);
    DeviceIntPtr pointer = PickPointer(client);
    WindowPtr window, under;
    xGrabPointerReply reply;
    SdlGame *game;

    if (client->swapped || client->req_len != bytes_to_int32(sizeof(xGrabPointerReq)) ||
        stuff->confineTo == None ||
        dixLookupWindow(&window, stuff->grabWindow, client, DixGetAttrAccess) != Success ||
        stuff->confineTo == window->drawable.pScreen->root->drawable.id || !(game = sdlGameOf(client)))
        return (*grabPointer) (client);
    stuff->confineTo = None;
    game->client = client;
    game->request = *stuff;
    under = GetSpriteWindow(pointer);
    if (sdlGameHolding(pointer) == game ||
        (pointer->button->buttonsDown && (under == window || IsParent(window, under))))
        return (*grabPointer) (client);
    reply = (xGrabPointerReply) {
        .type = X_Reply,
        .status = GrabSuccess,
        .sequenceNumber = client->sequence,
    };
    WriteReplyToClient(client, sizeof(reply), &reply);
    return Success;
}

static int
sdlUngrabPointer(ClientPtr client)
{
    for (SdlGame *game = sdlGames; game < sdlGames + SDL_GAMES; game++)
        if (game->client == client)
            game->client = NULL;
    return (*ungrabPointer) (client);
}

/* While a game holds its grab, the page's pointer is captured (input@0's
 * pointer lock), and the server's pointer moves by the mouse's motion: a game
 * that warps it to its window's centre turns as the mouse moves and stops when
 * it stops, and the page's pointer neither leaves the window nor shows. The
 * press in the game's window that starts the grab is the gesture the browser
 * needs. The capture ends when the game lets go, and when the browser ends it
 * with its own Escape (which it announces as the capture starts); its grab
 * ends then too, and a press in its window takes the pointer again. The root
 * window's _DOLLY_POINTER_CAPTURE is 1 while the capture lasts and 0 after:
 * X tells a grab's client of no such end, and x11-window reads it. */
static Bool sdlCaptureAsked;

static void
sdlAnnounceCapture(Bool capture)
{
    static const char name[] = "_DOLLY_POINTER_CAPTURE";
    CARD32 value = capture;

    dixChangeWindowProperty(serverClient, screenInfo.screens[0]->root,
                            MakeAtom(name, sizeof(name) - 1, TRUE), XA_CARDINAL, 32,
                            PropModeReplace, 1, &value, TRUE);
}

static void
sdlFollowGrab(void)
{
    DeviceIntPtr pointer = inputInfo.pointer;
    SdlGame *holding;
    Bool asked = FALSE, capture;

    if (sdlCaptureLost) {
        sdlCaptureLost = FALSE;
        if (sdlGameHolding(pointer))
            DeactivatePointerGrab(pointer);
    }
    /* A pressed game's grab, once no other client's holds the pointer (the
     * window manager's, as it focuses and raises the game): within the second
     * the browser lets a press capture its pointer. */
    if (sdlPressed && (!sdlGameWindow(sdlPressed) || GetTimeInMillis() - sdlPressedAt > 1000 ||
                       sdlGameGrab(sdlPressed, pointer)))
        sdlPressed = NULL;
    for (SdlGame *game = sdlGames; game < sdlGames + SDL_GAMES; game++)
        asked |= sdlGameWindow(game) != NULL;
    sdlGameAsked = asked;
    holding = sdlGameHolding(pointer);
    capture = holding && sdlGameWindow(holding);
    if (capture != sdlCaptureAsked) {
        SDL_Event event = { .type = sdlCaptureEvent };

        sdlCaptureAsked = capture;
        event.user.code = capture;
        SDL_PushEvent(&event);
        sdlAnnounceCapture(capture);
    }
}

static void
sdlButtonPress(int screen, InternalEvent *event, DeviceIntPtr dev)
{
    SdlGame *pressed = NULL, *holding = NULL;

    if (IsMaster(dev)) {
        holding = sdlGameHolding(dev);
        for (SdlGame *game = sdlGames; game < sdlGames + SDL_GAMES; game++) {
            WindowPtr window = sdlGameWindow(game);

            if (window && RegionContainsPoint(&window->borderClip, event->device_event.root_x,
                                              event->device_event.root_y, NULL))
                pressed = game;
        }
        /* With the page's pointer captured the server's is unseen, moved by the mouse's motion
         * and confined to nothing: a press is the game's wherever that took it (the owner,
         * 2026-11-30: Xonotic's shots went to the window behind it). The capture's end, the
         * browser's Escape, ends the grab (sdlFollowGrab). */
        if (holding && holding != pressed && !sdlCaptureAsked)
            DeactivatePointerGrab(dev);
    }
    dev->public.processInputProc(event, dev);
    if (pressed && pressed != holding) {
        sdlPressed = pressed;
        sdlPressedAt = GetTimeInMillis();
    }
}

/* The server's own main takes envp, which WebAssembly's C has no entry for:
 * main(argc, argv) is the one it calls. */
int
main(int argc, char *argv[])
{
    return dix_main(argc, argv, environ);
}

void
InitCard(char *name)
{
    KdCardInfoAdd(&sdlFuncs, 0);
}

void
InitOutput(ScreenInfo *pScreenInfo, int argc, char **argv)
{
    KdInitOutput(pScreenInfo, argc, argv);
}

void
InitInput(int argc, char **argv)
{
    KdKeyboardInfo *ki;
    KdPointerInfo *pi;

    KdAddKeyboardDriver(&sdlKeyboardDriver);
    KdAddPointerDriver(&sdlMouseDriver);
    if (!(ki = KdNewKeyboard()) || !(pi = KdNewPointer()))
        FatalError("Xsdl: no memory for the input devices\n");
    ki->driver = &sdlKeyboardDriver;
    KdAddKeyboard(ki);
    pi->driver = &sdlMouseDriver;
    KdAddPointer(pi);
    KdInitInput();
    if (!sdlCaptureEvent) {
        sdlCaptureEvent = SDL_RegisterEvents(2);
        sdlCursorEvent = sdlCaptureEvent + 1;
    }
    mieqSetHandler(ET_ButtonPress, sdlButtonPress);
    mieqSetHandler(ET_KeyPress, sdlKeyPress);
    if (!grabPointer) {
        grabPointer = ProcVector[X_GrabPointer];
        ProcVector[X_GrabPointer] = sdlGrabPointer;
        ungrabPointer = ProcVector[X_UngrabPointer];
        ProcVector[X_UngrabPointer] = sdlUngrabPointer;
        sendEvent = ProcVector[X_SendEvent];
        ProcVector[X_SendEvent] = sdlSendEvent;
    }
    if (!sdlWakePipe[1]) {
        pthread_t thread;

        if (pipe(sdlWakePipe) < 0 || fcntl(sdlWakePipe[0], F_SETFL, O_NONBLOCK) < 0 ||
            pthread_create(&thread, NULL, sdlInputThread, NULL) != 0)
            FatalError("Xsdl: no input thread\n");
    }
    SetNotifyFd(sdlWakePipe[0], sdlWoken, X_NOTIFY_READ, NULL);
}

/* Xorg's own input thread, which waits on descriptors, is not started. */
void
ddxInputThreadInit(void)
{
}

void
CloseInput(void)
{
    KdCloseInput();
}

#ifdef DDXBEFORERESET
void
ddxBeforeReset(void)
{
}
#endif

void
ddxUseMsg(void)
{
    ErrorF("-title string          the window's title until an X program has one\n");
    KdUseMsg();
}

int
ddxProcessArgument(int argc, char **argv, int i)
{
    if (strcmp(argv[i], "-title") == 0 && i + 1 < argc) {
        firstTitle = argv[i + 1];
        return 2;
    }
    return KdProcessArgument(argc, argv, i);
}

void
OsVendorInit(void)
{
    /* X has no touch input here: Dolly's SDL leaves the page's fingers its pointer. */
    SDL_SetHint("SDL_DOLLY_TOUCH", "0");
    /* The window's close is a program's to answer (sdlClose), not the end of SDL's events. */
    SDL_SetHint(SDL_HINT_QUIT_ON_LAST_WINDOW_CLOSE, "0");
    if (serverGeneration == 1 && SDL_Init(SDL_INIT_VIDEO) < 0)
        FatalError("Xsdl: %s\n", SDL_GetError());
}
