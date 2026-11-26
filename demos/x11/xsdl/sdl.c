/*
 * Xsdl: the kdrive X server in an SDL window. Revived from xorg-server's
 * hw/kdrive/sdl/sdl.c, removed by commit 52bc6d94 ("kdrive: Purge Xsdl",
 * 2009), and ported to SDL 2 and today's kdrive: the screen is a surface with
 * red in a pixel's third byte, the visual X clients know (some, IceWM's image
 * loaders among them, write pixels for no other); damage is copied from it to
 * the window's surface, whatever its format, at most once a frame, and SDL's
 * scancodes are the evdev keycodes the default keymap expects. The pointer is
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
#include <X11/Xproto.h>
#include <X11/cursorfont.h>
#include <SDL.h>
#include <fcntl.h>
#include <pthread.h>
#include <termios.h>
#include <unistd.h>

int dix_main(int argc, char *argv[], char *envp[]);

/* The least time between two copies to the window, in milliseconds; and how
 * soon the first copy after a pause may be followed by a second. */
#define FRAME_INTERVAL 16
#define SETTLE_INTERVAL 4

static SDL_Window *window;
static SDL_Surface *screenSurface;
static DamagePtr damage;
static ScreenBlockHandlerProcPtr screenBlockHandler;
static CloseScreenProcPtr screenCloseScreen;
static CARD32 lastCopy;
static Bool mayFollow;
static KdKeyboardInfo *sdlKeyboard;
static KdPointerInfo *sdlPointer;
static unsigned long buttonState;

static Bool
sdlScreenInit(KdScreenInfo *screen)
{
    SDL_Surface *surface;

    if (!screen->width || !screen->height) {
        screen->width = 1024;
        screen->height = 768;
    }
    window = SDL_CreateWindow("Xsdl", SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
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

/* Copies what was drawn since the last copy to the window. */
static void
sdlCopyDamage(void)
{
    RegionPtr region = DamageRegion(damage);
    int count = RegionNumRects(region);
    BoxPtr box = RegionRects(region);
    SDL_Rect *rects = calloc(count, sizeof(SDL_Rect));

    if (!rects)
        return;
    for (int i = 0; i < count; i++) {
        rects[i] = (SDL_Rect) { box[i].x1, box[i].y1, box[i].x2 - box[i].x1, box[i].y2 - box[i].y1 };
        SDL_BlitSurface(screenSurface, &rects[i], SDL_GetWindowSurface(window), &rects[i]);
    }
    if (SDL_UpdateWindowSurfaceRects(window, rects, count) < 0)
        ErrorF("Xsdl: %s\n", SDL_GetError());
    free(rects);
    DamageEmpty(damage);
    lastCopy = GetTimeInMillis();
}

/* Before the server waits, when it has drawn all its clients asked so far:
 * copy damage once its frame is due, and wake in time for the next copy. A
 * frame is due FRAME_INTERVAL after the last. A toolkit often draws its
 * answer to an event in two parts a few milliseconds apart (GTK's menus):
 * after a pause the second part follows the first without that wait, so the
 * page paints both in one frame of its own. */
static void
sdlBlockHandler(ScreenPtr pScreen, void *timeout)
{
    pScreen->BlockHandler = screenBlockHandler;
    (*pScreen->BlockHandler) (pScreen, timeout);
    screenBlockHandler = pScreen->BlockHandler;
    pScreen->BlockHandler = sdlBlockHandler;

    if (damage && RegionNotEmpty(DamageRegion(damage))) {
        CARD32 since = GetTimeInMillis() - lastCopy;

        if (since >= FRAME_INTERVAL) {
            mayFollow = since >= 2 * FRAME_INTERVAL;
            sdlCopyDamage();
        } else if (mayFollow && since >= SETTLE_INTERVAL) {
            mayFollow = FALSE;
            sdlCopyDamage();
        } else
            AdjustWaitForDelay(timeout, (mayFollow ? SETTLE_INTERVAL : FRAME_INTERVAL) - since);
    }
}

/* SDL's scancodes are USB usages; X's keymap is evdev's, Linux key codes
 * plus 8. */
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
    [SDL_SCANCODE_RALT] = 100, [SDL_SCANCODE_RGUI] = 126,
};

/* A button changes where the page's pointer is, which a client may have
 * warped the server's from. */
static void
sdlButton(unsigned long button, Bool pressed, int x, int y)
{
    if (pressed)
        buttonState |= button;
    else
        buttonState &= ~button;
    KdEnqueuePointerEvent(sdlPointer, buttonState, x, y, 0);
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

/* SDL's events become the server's, from the one given to the last SDL has.
 * Of the motions read together the last is where the pointer is: the ones
 * before it are told to nobody, unless a button or a key came between.
 * False once SDL has no more to give. */
static Bool
sdlQueueEvents(SDL_Event event)
{
    Bool moved = FALSE;
    int x = 0, y = 0;

    do {
        if (event.type == SDL_MOUSEMOTION) {
            moved = TRUE;
            x = event.motion.x;
            y = event.motion.y;
            continue;
        }
        if (moved && sdlPointer)
            KdEnqueuePointerEvent(sdlPointer, buttonState, x, y, 0);
        moved = FALSE;
        switch (event.type) {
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
        case SDL_KEYUP:
            if (sdlKeyboard && evdevKeycodes[event.key.keysym.scancode])
                KdEnqueueKeyboardEvent(sdlKeyboard, evdevKeycodes[event.key.keysym.scancode] + 8,
                                       event.type == SDL_KEYUP);
            break;
        }
    } while (SDL_PollEvent(&event));
    if (moved && sdlPointer)
        KdEnqueuePointerEvent(sdlPointer, buttonState, x, y, 0);
    return TRUE;
}

/* A byte in this pipe wakes the server to dispatch what the thread queued. */
static int sdlWakePipe[2];

static void *
sdlInputThread(void *arg)
{
    SDL_Event event;
    Bool more = TRUE;

    while (more) {
        if (!SDL_WaitEvent(&event))
            break;
        input_lock();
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
 * one is remembered by its id, and the pointer takes SDL's system cursor of
 * that shape. Any other cursor is the arrow. */
#define GLYPH_CURSORS 512
static struct { XID id; unsigned glyph; } glyphCursors[GLYPH_CURSORS];
static unsigned glyphCursorCount;
static int (*createGlyphCursor) (ClientPtr);
static SDL_Cursor *systemCursors[SDL_NUM_SYSTEM_CURSORS];

static int
sdlCreateGlyphCursor(ClientPtr client)
{
    REQUEST(xCreateGlyphCursorReq);
    XID id = client->swapped ? 0 : stuff->cid;
    unsigned glyph = stuff->sourceChar;
    int status = (*createGlyphCursor) (client);

    if (status == Success && id) {
        glyphCursors[glyphCursorCount % GLYPH_CURSORS].id = id;
        glyphCursors[glyphCursorCount++ % GLYPH_CURSORS].glyph = glyph;
    }
    return status;
}

static SDL_SystemCursor
sdlCursorShape(CursorPtr cursor)
{
    unsigned count = glyphCursorCount < GLYPH_CURSORS ? glyphCursorCount : GLYPH_CURSORS;

    for (unsigned i = 0; cursor && i < count; i++) {
        if (glyphCursors[i].id != cursor->id)
            continue;
        switch (glyphCursors[i].glyph) {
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
    SDL_SystemCursor shape = sdlCursorShape(cursor);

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

static Status
sdlMouseEnable(KdPointerInfo *pi)
{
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
 * its window to a press outside it, which goes where it lands, and confines
 * the server's pointer to nothing, so that it stays where the page's is. The
 * game's own way out, its pause menu ungrabbing, is unchanged. Other grabs,
 * the window manager's and menus', confine to nothing and are left alone. */
static struct {
    ClientPtr client;
    xGrabPointerReq request;
} sdlGame;
static int (*grabPointer) (ClientPtr);
static int (*ungrabPointer) (ClientPtr);

static WindowPtr
sdlGameWindow(void)
{
    WindowPtr window = NULL;

    if (sdlGame.client && (clients[sdlGame.client->index] != sdlGame.client ||
                           dixLookupWindow(&window, sdlGame.request.grabWindow, sdlGame.client,
                                           DixGetAttrAccess) != Success))
        sdlGame.client = NULL;
    return sdlGame.client ? window : NULL;
}

static Bool
sdlGameHolds(DeviceIntPtr pointer)
{
    GrabPtr grab = pointer->deviceGrab.grab;

    return grab && sdlGame.client && !pointer->deviceGrab.implicitGrab &&
        SameClient(grab, sdlGame.client);
}

static void
sdlGameGrab(DeviceIntPtr pointer)
{
    xGrabPointerReq *request = &sdlGame.request;
    GrabMask mask = { .core = request->eventMask };
    CARD8 status;

    GrabDevice(sdlGame.client, pointer, request->pointerMode, request->keyboardMode,
               request->grabWindow, request->ownerEvents, CurrentTime, &mask, CORE,
               request->cursor, None, &status);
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

    if (client->swapped || client->req_len != bytes_to_int32(sizeof(xGrabPointerReq)) ||
        stuff->confineTo == None ||
        dixLookupWindow(&window, stuff->grabWindow, client, DixGetAttrAccess) != Success)
        return (*grabPointer) (client);
    stuff->confineTo = None;
    sdlGame.client = client;
    sdlGame.request = *stuff;
    under = GetSpriteWindow(pointer);
    if (sdlGameHolds(pointer) ||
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
    if (client == sdlGame.client)
        sdlGame.client = NULL;
    return (*ungrabPointer) (client);
}

static void
sdlButtonPress(int screen, InternalEvent *event, DeviceIntPtr dev)
{
    WindowPtr window;

    if (IsMaster(dev) && (window = sdlGameWindow())) {
        Bool inside = RegionContainsPoint(&window->borderClip, event->device_event.root_x,
                                          event->device_event.root_y, NULL);

        if (inside && !sdlGameHolds(dev))
            sdlGameGrab(dev);
        else if (!inside && sdlGameHolds(dev))
            DeactivatePointerGrab(dev);
    }
    dev->public.processInputProc(event, dev);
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
    mieqSetHandler(ET_ButtonPress, sdlButtonPress);
    if (!grabPointer) {
        grabPointer = ProcVector[X_GrabPointer];
        ProcVector[X_GrabPointer] = sdlGrabPointer;
        ungrabPointer = ProcVector[X_UngrabPointer];
        ProcVector[X_UngrabPointer] = sdlUngrabPointer;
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
    KdUseMsg();
}

int
ddxProcessArgument(int argc, char **argv, int i)
{
    return KdProcessArgument(argc, argv, i);
}

void
OsVendorInit(void)
{
    if (serverGeneration == 1 && SDL_Init(SDL_INIT_VIDEO) < 0)
        FatalError("Xsdl: %s\n", SDL_GetError());
}
