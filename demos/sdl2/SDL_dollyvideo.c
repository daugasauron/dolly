/* Dolly platform backend for upstream SDL2. SPDX-License-Identifier: MIT */
#include "../../SDL_internal.h"
#include "../SDL_sysvideo.h"
#include "../../events/SDL_events_c.h"
#include "../../events/SDL_keyboard_c.h"
#include "../../events/SDL_mouse_c.h"
#include "../../events/SDL_touch_c.h"
#include "SDL.h"
#include "SDL_hints.h"
#include <errno.h>
#include <string.h>
#include <dolly/display.h>
#include <dolly/input.h>
#include <dolly/touch.h>
#if SDL_VIDEO_DRIVER_X11
#include "../x11/SDL_x11video.h"
#endif

/* The one touch device: the page's fingers on the canvas. */
#define DOLLY_TOUCH_ID 1

typedef struct {
    dolly_display_surface display;
    uint64_t input;
    uint64_t touch;
    Uint32 touched;
    SDL_Window *window;
    SDL_Surface *pixels;
    SDL_bool relative;
} DollyVideo;

static int DollyError(const char *operation, int error)
{
    // A display another program holds is an X server's on Dolly's desktop: its
    // programs open X windows, as sdl2-x11 builds them.
    if (error == -EBUSY) return SDL_SetError("Dolly display %s: another program holds the display "
                                             "(on an X desktop, link sdl2-x11)", operation);
    return SDL_SetError("Dolly display %s: %s", operation, strerror(-error));
}

static void DollyVideoQuit(_THIS)
{
    DollyVideo *video = _this->driverdata;
    if (video->touch) dolly_touch_release(video->touch);
    if (video->input) dolly_input_release(video->input);
    if (video->display.generation) dolly_display_release(video->display.generation);
    video->input = 0;
    video->touch = 0;
    SDL_zero(video->display);
}

static int DollyVideoInit(_THIS)
{
    DollyVideo *video = _this->driverdata;
    int error = dolly_display_acquire(&video->display);
    if (error) return DollyError("acquire", error);
    error = dolly_input_acquire(&video->input);
    SDL_DisplayMode mode = { SDL_PIXELFORMAT_RGBA32, 800, 600, 60, NULL };
    if (error || SDL_AddBasicVideoDisplay(&mode) < 0) {
        DollyVideoQuit(_this);
        return error ? DollyError("input", error) : -1;
    }
    SDL_AddDisplayMode(&_this->displays[0], &mode);
    // SDL's one renderer here is its software renderer: a program that asks
    // for an accelerated one, as upstream's examples do, gets that. A default,
    // so the variable or a program's own hint still choose.
    SDL_SetHintWithPriority(SDL_HINT_RENDER_DRIVER, "software", SDL_HINT_DEFAULT);
    // Fingers where the page has a touchscreen for the program; without one
    // the program goes on with the mouse and keys. A program with no touch
    // input of its own (the X server) sets SDL_DOLLY_TOUCH to 0: a finger is
    // then its pointer as the page makes it, with the page's long press and zoom.
    if (!SDL_GetHintBoolean("SDL_DOLLY_TOUCH", SDL_TRUE) || dolly_touch_acquire(&video->touch) != 0) video->touch = 0;
    else if (SDL_AddTouch(DOLLY_TOUCH_ID, SDL_TOUCH_DEVICE_DIRECT, "Dolly touchscreen") < 0) {
        dolly_touch_release(video->touch);
        video->touch = 0;
    }
    // SDL_SetCursor returns at once when the cursor equals the current one,
    // and SDL_ShowCursor hides through SDL_SetCursor(NULL): without a cursor
    // object the current one is NULL too and a hide request never reaches
    // DollyShowCursor. A default cursor object, as Android's backend installs.
    SDL_Cursor *cursor = SDL_calloc(1, sizeof(SDL_Cursor));
    if (cursor) SDL_SetDefaultCursor(cursor);
    return 0;
}

static int DollyCreateWindow(_THIS, SDL_Window *window)
{
    DollyVideo *video = _this->driverdata;
    if (video->window) return SDL_SetError("Dolly supports one SDL window");
    int error = dolly_display_set_size(video->display.generation, window->w, window->h, &video->display);
    if (error) return DollyError("size", error);
    video->window = window;
    SDL_SetKeyboardFocus(window);
    SDL_SetMouseFocus(window);
    return 0;
}

static void DollyDestroyFramebuffer(_THIS, SDL_Window *window)
{
    DollyVideo *video = _this->driverdata;
    SDL_FreeSurface(video->pixels);
    video->pixels = NULL;
    (void)window;
}

static void DollyDestroyWindow(_THIS, SDL_Window *window)
{
    DollyVideo *video = _this->driverdata;
    DollyDestroyFramebuffer(_this, window);
    if (video->window == window) video->window = NULL;
}

static int DollyCreateFramebuffer(_THIS, SDL_Window *window, Uint32 *format, void **pixels, int *pitch)
{
    DollyVideo *video = _this->driverdata;
    DollyDestroyFramebuffer(_this, window);
    int error = dolly_display_set_size(video->display.generation, window->w, window->h, &video->display);
    if (error) return DollyError("size", error);
    video->pixels = SDL_CreateRGBSurfaceWithFormat(0, window->w, window->h, 32, SDL_PIXELFORMAT_RGBA32);
    if (!video->pixels) return -1;
    *format = video->pixels->format->format;
    *pixels = video->pixels->pixels;
    *pitch = video->pixels->pitch;
    return 0;
}

static int DollyUpdateFramebuffer(_THIS, SDL_Window *window, const SDL_Rect *rects, int count)
{
    DollyVideo *video = _this->driverdata;
    dolly_display_frame frame;
    if (!video->pixels) return SDL_SetError("Dolly framebuffer is missing");
    int error = dolly_display_begin_frame(video->display.generation, &frame);
    if (error) return DollyError("begin", error);
    if (frame.pixel_format != DOLLY_DISPLAY_PIXEL_RGBA8 || frame.width != (Uint32)window->w ||
        frame.height != (Uint32)window->h || frame.stride < frame.width * 4 ||
        (size_t)frame.stride * frame.height > frame.capacity)
        return SDL_SetError("Dolly framebuffer geometry changed");
    for (Uint32 y = 0; y < frame.height; ++y) {
        Uint8 *row = frame.pixels + (size_t)y * frame.stride;
        /* The fourth byte goes as it is: the page shows a frame opaque. */
        SDL_memcpy(row, (Uint8 *)video->pixels->pixels + (size_t)y * video->pixels->pitch, frame.width * 4);
    }
    error = dolly_display_present(video->display.generation, frame.buffer_index);
    (void)rects;
    (void)count;
    return error ? DollyError("present", error) : 0;
}

static SDL_Scancode DollyScancode(const dolly_input_event *event)
{
    char code[89];
    if ((size_t)event->key_length + event->code_length > sizeof(event->data)) return SDL_SCANCODE_UNKNOWN;
    /* The key a layout with AltGr names AltGraph (the right Alt) is SDL's AltGr, not Alt. */
    if (event->key_length == 8 && !SDL_memcmp(event->data, "AltGraph", 8)) return SDL_SCANCODE_MODE;
    SDL_memcpy(code, event->data + event->key_length, event->code_length);
    code[event->code_length] = 0;
    if (event->code_length == 4 && !SDL_memcmp(code, "Key", 3) && code[3] >= 'A' && code[3] <= 'Z')
        return SDL_SCANCODE_A + code[3] - 'A';
    if (event->code_length == 6 && !SDL_memcmp(code, "Digit", 5)) {
        if (code[5] == '0') return SDL_SCANCODE_0;
        if (code[5] >= '1' && code[5] <= '9') return SDL_SCANCODE_1 + code[5] - '1';
    }
    static const struct { const char *code; SDL_Scancode scan; } keys[] = {
        {"ArrowLeft", SDL_SCANCODE_LEFT}, {"ArrowRight", SDL_SCANCODE_RIGHT},
        {"ArrowUp", SDL_SCANCODE_UP}, {"ArrowDown", SDL_SCANCODE_DOWN},
        {"ShiftLeft", SDL_SCANCODE_LSHIFT}, {"ShiftRight", SDL_SCANCODE_RSHIFT},
        {"ControlLeft", SDL_SCANCODE_LCTRL}, {"ControlRight", SDL_SCANCODE_RCTRL},
        {"AltLeft", SDL_SCANCODE_LALT}, {"AltRight", SDL_SCANCODE_RALT},
        {"MetaLeft", SDL_SCANCODE_LGUI}, {"MetaRight", SDL_SCANCODE_RGUI},
        {"Backquote", SDL_SCANCODE_GRAVE}, {"Minus", SDL_SCANCODE_MINUS},
        {"Equal", SDL_SCANCODE_EQUALS}, {"BracketLeft", SDL_SCANCODE_LEFTBRACKET},
        {"BracketRight", SDL_SCANCODE_RIGHTBRACKET}, {"Backslash", SDL_SCANCODE_BACKSLASH},
        {"Semicolon", SDL_SCANCODE_SEMICOLON}, {"Quote", SDL_SCANCODE_APOSTROPHE},
        {"Comma", SDL_SCANCODE_COMMA}, {"Period", SDL_SCANCODE_PERIOD},
        {"Slash", SDL_SCANCODE_SLASH}, {"Enter", SDL_SCANCODE_RETURN},
        {"NumpadEnter", SDL_SCANCODE_KP_ENTER},
    };
    for (size_t i = 0; i < SDL_arraysize(keys); ++i)
        if (!SDL_strcmp(code, keys[i].code)) return keys[i].scan;
    return SDL_GetScancodeFromName(code);
}

/* Wheel steps: a line is one, 26 CSS pixels (a terminal row at the default
   font) make a line and 30 lines a page. */
static float DollyWheelSteps(const dolly_input_event *event)
{
    float steps = event->y / 1000.0f;
    if (event->action == DOLLY_SCROLL_UNIT_PIXEL) steps /= 26.0f;
    else if (event->action == DOLLY_SCROLL_UNIT_PAGE) steps *= 30.0f;
    return steps;
}

/* SDL lets go of every key and button whose release it may not see. */
static void DollyReleaseHeld(DollyVideo *video)
{
    SDL_ResetKeyboard();
    for (Uint8 button = SDL_BUTTON_LEFT; button <= SDL_BUTTON_X2; ++button)
        SDL_SendMouseButton(video->window, 0, SDL_RELEASED, button);
}

/* A finger's position as SDL has it, a fraction of the window. */
static float DollyTouchFraction(int32_t value, int size)
{
    return size <= 0 ? 0.0f : SDL_clamp(value / (float)size, 0.0f, 1.0f);
}

/* Each touch record is one of SDL's finger events; SDL makes its mouse and
   gestures of them itself. */
static void DollyPumpTouch(DollyVideo *video)
{
    SDL_Window *window = video->window;
    dolly_touch_record records[DOLLY_TOUCH_READ_RECORDS];
    int count;
    do {
        count = dolly_touch_read(video->touch, records, DOLLY_TOUCH_READ_RECORDS, 0);
        if (count < 0) {
            dolly_touch_release(video->touch);
            video->touch = 0;
            return;
        }
        if (count) video->touched = SDL_GetTicks() | 1;
        for (int i = 0; i < count; ++i) {
            const dolly_touch_record *record = &records[i];
            const float x = DollyTouchFraction(record->x, window->w), y = DollyTouchFraction(record->y, window->h);
            const float pressure = SDL_min(record->pressure / 1000.0f, 1.0f);
            if (record->phase == DOLLY_TOUCH_MOVE)
                SDL_SendTouchMotion(DOLLY_TOUCH_ID, record->id, window, x, y, pressure);
            else
                SDL_SendTouch(DOLLY_TOUCH_ID, record->id, window, record->phase == DOLLY_TOUCH_DOWN, x, y, pressure);
        }
    } while (count == DOLLY_TOUCH_READ_RECORDS);
}

#ifdef SDL_AUDIO_DRIVER_DOLLY
#endif

/* One input@0 record becomes SDL's events. */
static void DollyDispatch(DollyVideo *video, const dolly_input_event *event)
{
    switch (event->type) {
    case DOLLY_INPUT_EVENT_KEY:
        if (event->action != DOLLY_KEY_ACTION_RELEASE) SDL_SetKeyboardFocus(video->window);
        SDL_SendKeyboardKey(event->action == DOLLY_KEY_ACTION_RELEASE ? SDL_RELEASED : SDL_PRESSED,
                            DollyScancode(event));
        if (event->action != DOLLY_KEY_ACTION_RELEASE && !(event->flags & DOLLY_INPUT_FLAG_COMPOSING) &&
            !(event->modifiers & (DOLLY_INPUT_MOD_CONTROL | DOLLY_INPUT_MOD_META))) {
            char text[SDL_TEXTINPUTEVENT_TEXT_SIZE];
            if (event->key_length < sizeof(text)) {
                SDL_memcpy(text, event->data, event->key_length);
                text[event->key_length] = 0;
                if (SDL_utf8strlen(text) == 1) SDL_SendKeyboardText(text);
            }
        }
        break;
    case DOLLY_INPUT_EVENT_TEXT: {
        size_t offset = (size_t)event->key_length + event->code_length;
        if (offset + event->text_length <= sizeof(event->data)) {
            char text[SDL_TEXTINPUTEVENT_TEXT_SIZE];
            const size_t end = offset + event->text_length;
            while (offset < end) {
                size_t count = SDL_min(end - offset, sizeof(text) - 1);
                while (count && offset + count < end && (event->data[offset + count] & 0xc0) == 0x80) --count;
                if (!count) break;
                SDL_memcpy(text, event->data + offset, count);
                text[count] = 0;
                SDL_SendKeyboardText(text);
                offset += count;
            }
        }
        break;
    }
    case DOLLY_INPUT_EVENT_POINTER: {
        static const Uint8 buttons[] = { SDL_BUTTON_LEFT, SDL_BUTTON_MIDDLE,
            SDL_BUTTON_RIGHT, SDL_BUTTON_X1, SDL_BUTTON_X2 };
        unsigned button = (event->flags >> 8) & 7;
        if (button >= SDL_arraysize(buttons)) break;
        if (event->action == DOLLY_POINTER_ACTION_PRESS) SDL_SetKeyboardFocus(video->window);
        if (!video->relative)
            SDL_SendMouseMotion(video->window, 0, SDL_FALSE, event->x, event->y);
        if (event->action != DOLLY_POINTER_ACTION_DRAG)
            SDL_SendMouseButton(video->window, 0,
                event->action == DOLLY_POINTER_ACTION_PRESS ? SDL_PRESSED : SDL_RELEASED, buttons[button]);
        break;
    }
    case DOLLY_INPUT_EVENT_POINTER_MOTION:
        if (video->relative)
            SDL_SendMouseMotion(video->window, 0, SDL_TRUE, event->x / 1000, event->y / 1000);
        break;
    case DOLLY_INPUT_EVENT_POINTER_CAPTURE:
        if (!event->action && video->relative) {
            SDL_SetKeyboardFocus(NULL);
            DollyReleaseHeld(video);
        }
        break;
    case DOLLY_INPUT_EVENT_SCROLL:
        SDL_SendMouseWheel(video->window, 0, 0, -DollyWheelSteps(event), SDL_MOUSEWHEEL_NORMAL);
        break;
    case DOLLY_INPUT_EVENT_FOCUS:
        SDL_SetKeyboardFocus(event->action ? video->window : NULL);
        if (!event->action) {
            SDL_SetMouseFocus(NULL);
            DollyReleaseHeld(video);
        }
        break;
    case DOLLY_INPUT_EVENT_DROPPED:
        DollyReleaseHeld(video);
        break;
    case DOLLY_INPUT_EVENT_POINTER_PRESENCE:
        SDL_SetMouseFocus(event->action ? video->window : NULL);
        break;
    case DOLLY_INPUT_EVENT_SURFACE:
        /* The page resized the canvas: a resizable window follows it. */
        if (SDL_GetWindowFlags(video->window) & SDL_WINDOW_RESIZABLE)
            SDL_SendWindowEvent(video->window, SDL_WINDOWEVENT_RESIZED, event->x, event->y);
        break;
    default:
        break;
    }
}

static void DollyPumpEvents(_THIS)
{
    DollyVideo *video = _this->driverdata;
    if (!video->window) return;
    if (video->touch) DollyPumpTouch(video);
    dolly_input_event event;
    for (int n = 0; n < DOLLY_INPUT_EVENT_CAPACITY; ++n) {
        int result = dolly_input_next_event(video->input, &event, 0);
        if (result <= 0) {
            if (result < 0) SDL_SendQuit();
            break;
        }
        DollyDispatch(video, &event);
    }
}

/* SDL_WaitEvent sleeps in input@0's read until a record comes. Touch has no
   wait in common with it: a held touch lease is read between sleeps, short
   ones for a while after a finger. Audio is fed by the pump alone, so with
   audio open SDL polls as it does without this. */
#define DOLLY_TOUCH_ACTIVE_MILLISECONDS 2000
static int DollyWaitEventTimeout(_THIS, int timeout)
{
    DollyVideo *video = _this->driverdata;
    const Uint32 start = SDL_GetTicks();
    if (!video->window || SDL_WasInit(SDL_INIT_AUDIO)) return -1;
    for (;;) {
        double sleep = timeout;
        if (video->touch) {
            const Uint32 now = SDL_GetTicks();
            const double between = video->touched && now - video->touched < DOLLY_TOUCH_ACTIVE_MILLISECONDS ? 4 : 50;
            if (timeout < 0 || between < sleep) sleep = between;
        }
        dolly_input_event event;
        int result = dolly_input_next_event(video->input, &event, sleep);
        if (result < 0) SDL_SendQuit();
        if (result > 0) DollyDispatch(video, &event);
        if (result) return 1;
        if (video->touch) {
            DollyPumpTouch(video);
            if (SDL_HasEvents(SDL_FIRSTEVENT, SDL_LASTEVENT)) return 1;
        }
        if (timeout >= 0 && SDL_GetTicks() - start >= (Uint32)timeout) return 0;
    }
}

/* No thread of SDL's own pushes an event to a waiting one. */
static void DollySendWakeupEvent(_THIS, SDL_Window *window)
{
}

static SDL_Cursor *DollyCreateSystemCursor(SDL_SystemCursor id)
{
    static const uint32_t kinds[SDL_NUM_SYSTEM_CURSORS] = {
        [SDL_SYSTEM_CURSOR_ARROW] = DOLLY_DISPLAY_CURSOR_DEFAULT, [SDL_SYSTEM_CURSOR_IBEAM] = DOLLY_DISPLAY_CURSOR_TEXT,
        [SDL_SYSTEM_CURSOR_WAIT] = DOLLY_DISPLAY_CURSOR_WAIT, [SDL_SYSTEM_CURSOR_CROSSHAIR] = DOLLY_DISPLAY_CURSOR_CROSSHAIR,
        [SDL_SYSTEM_CURSOR_WAITARROW] = DOLLY_DISPLAY_CURSOR_PROGRESS, [SDL_SYSTEM_CURSOR_SIZENWSE] = DOLLY_DISPLAY_CURSOR_NWSE_RESIZE,
        [SDL_SYSTEM_CURSOR_SIZENESW] = DOLLY_DISPLAY_CURSOR_NESW_RESIZE, [SDL_SYSTEM_CURSOR_SIZEWE] = DOLLY_DISPLAY_CURSOR_EW_RESIZE,
        [SDL_SYSTEM_CURSOR_SIZENS] = DOLLY_DISPLAY_CURSOR_NS_RESIZE, [SDL_SYSTEM_CURSOR_SIZEALL] = DOLLY_DISPLAY_CURSOR_MOVE,
        [SDL_SYSTEM_CURSOR_NO] = DOLLY_DISPLAY_CURSOR_NOT_ALLOWED, [SDL_SYSTEM_CURSOR_HAND] = DOLLY_DISPLAY_CURSOR_POINTER };
    SDL_Cursor *cursor = SDL_calloc(1, sizeof(SDL_Cursor));
    if (cursor) cursor->driverdata = (void *)(uintptr_t)(kinds[id] + 1);
    return cursor;
}

static void DollyFreeCursor(SDL_Cursor *cursor)
{
    SDL_free(cursor);
}

static int DollyShowCursor(SDL_Cursor *cursor)
{
    SDL_VideoDevice *device = SDL_GetVideoDevice();
    DollyVideo *video = device->driverdata;
    /* A crosshair asks for the click that lets the page capture the pointer.
       A system cursor is the page's cursor of that shape (its kind, plus one,
       is the cursor's driver data); any other is the page's default. */
    int error = dolly_display_set_cursor(video->display.generation,
        video->relative ? DOLLY_DISPLAY_CURSOR_CROSSHAIR :
        !SDL_GetMouse()->cursor_shown ? DOLLY_DISPLAY_CURSOR_HIDDEN :
        cursor && cursor->driverdata ? (uint32_t)(uintptr_t)cursor->driverdata - 1 : DOLLY_DISPLAY_CURSOR_DEFAULT);
    return error ? DollyError("cursor", error) : 0;
}

static int DollySetRelativeMouseMode(SDL_bool enabled)
{
    SDL_VideoDevice *device = SDL_GetVideoDevice();
    DollyVideo *video = device->driverdata;
    int error = dolly_input_set_pointer_relative(video->input, enabled);
    if (error) return DollyError("relative mouse", error);
    video->relative = enabled;
    return DollyShowCursor(SDL_GetMouse()->cur_cursor);
}

static void DollyWarpMouse(SDL_Window *window, int x, int y)
{
    SDL_VideoDevice *device = SDL_GetVideoDevice();
    DollyVideo *video = device->driverdata;
    if (!video->relative) SDL_SendMouseMotion(window, 0, SDL_FALSE, x, y);
}

static void DollyDeleteDevice(SDL_VideoDevice *device)
{
    SDL_free(device->driverdata);
    SDL_free(device);
}

static SDL_VideoDevice *DollyCreateDevice(void)
{
    SDL_VideoDevice *device = SDL_calloc(1, sizeof(*device));
    DollyVideo *video = SDL_calloc(1, sizeof(*video));
    if (!device || !video) {
        SDL_free(device);
        SDL_free(video);
        SDL_OutOfMemory();
        return NULL;
    }
    device->driverdata = video;
    device->VideoInit = DollyVideoInit;
    device->VideoQuit = DollyVideoQuit;
    device->CreateSDLWindow = DollyCreateWindow;
    device->DestroyWindow = DollyDestroyWindow;
    device->CreateWindowFramebuffer = DollyCreateFramebuffer;
    device->UpdateWindowFramebuffer = DollyUpdateFramebuffer;
    device->DestroyWindowFramebuffer = DollyDestroyFramebuffer;
    device->PumpEvents = DollyPumpEvents;
    device->WaitEventTimeout = DollyWaitEventTimeout;
    device->SendWakeupEvent = DollySendWakeupEvent;
    device->free = DollyDeleteDevice;
    SDL_GetMouse()->CreateSystemCursor = DollyCreateSystemCursor;
    SDL_GetMouse()->FreeCursor = DollyFreeCursor;
    SDL_GetMouse()->ShowCursor = DollyShowCursor;
    SDL_GetMouse()->SetRelativeMouseMode = DollySetRelativeMouseMode;
    SDL_GetMouse()->WarpMouse = DollyWarpMouse;
    return device;
}

VideoBootStrap DOLLY_bootstrap = { "dolly", "Dolly in-Wasm framebuffer", DollyCreateDevice, NULL };

/* libdolly-gpu's read-back present (dolly/gpu.h, which this file need not include): under
 * another video driver than this one, such as X11's, a program's gpu@0 frames come here and go
 * into its first window through the window's surface. Under this driver the page shows them. */
int dolly_gpu_window_frame(const void *pixels, Uint32 width, Uint32 height, size_t stride, int bgra)
{
    SDL_VideoDevice *video = SDL_GetVideoDevice();
    SDL_Window *window = video ? video->windows : NULL;
    if (!window || SDL_strcmp(video->name, "dolly") == 0) {
        return 0;
    }
    if (pixels) {
        SDL_Surface *frame = SDL_CreateRGBSurfaceWithFormatFrom((void *)pixels, (int)width, (int)height, 32, (int)stride,
                                                                bgra ? SDL_PIXELFORMAT_ARGB8888 : SDL_PIXELFORMAT_ABGR8888);
        SDL_Surface *surface = SDL_GetWindowSurface(window);
        if (frame && surface && SDL_BlitSurface(frame, NULL, surface, NULL) == 0) {
            SDL_UpdateWindowSurface(window);
        }
        SDL_FreeSurface(frame);
    }
    return 1;
}

/* libdolly-gpu asks before it reads a frame back: nonzero while the first window is an X window
 * that covers the screen, its top-level window the topmost one shown, so nothing is over it. Then
 * the page shows the program's frames itself (gpu@0's SHOW), over the X display, which would show
 * the same pixels. The X server is asked at most every 100 ms: a window opened over it, such as
 * the desktop's bar at the top edge, has its frames back in the window from the next frame after. */
int dolly_gpu_window_covers(void)
{
#if SDL_VIDEO_DRIVER_X11
    static Uint32 asked;
    static int covers;
    SDL_VideoDevice *video = SDL_GetVideoDevice();
    SDL_Window *window = video ? video->windows : NULL;
    SDL_WindowData *data;
    Display *display;
    XWindowAttributes attributes, root;
    Window top, parent, child, rootWindow, *children = NULL;
    unsigned count, i;
    int x, y;
    if (!window || SDL_strcmp(video->name, "x11") != 0) {
        return 0;
    }
    if (asked && SDL_GetTicks() - asked < 100) {
        return covers;
    }
    asked = SDL_GetTicks();
    covers = 0;
    data = (SDL_WindowData *)window->driverdata;
    display = data->videodata->display;
    if (!X11_XGetWindowAttributes(display, data->xwindow, &attributes) || attributes.map_state != IsViewable ||
        !X11_XGetWindowAttributes(display, attributes.root, &root) ||
        !X11_XTranslateCoordinates(display, data->xwindow, attributes.root, 0, 0, &x, &y, &child) ||
        x != 0 || y != 0 || attributes.width != root.width || attributes.height != root.height) {
        return 0;
    }
    for (top = data->xwindow;; top = parent) {
        if (!X11_XQueryTree(display, top, &rootWindow, &parent, &children, &count)) {
            return 0;
        }
        X11_XFree(children);
        if (parent == rootWindow) {
            break;
        }
    }
    if (!X11_XQueryTree(display, rootWindow, &rootWindow, &parent, &children, &count)) {
        return 0;
    }
    for (i = count; i-- > 0;) {
        if (X11_XGetWindowAttributes(display, children[i], &attributes) && attributes.class == InputOutput &&
            attributes.map_state == IsViewable) {
            covers = children[i] == top;
            break;
        }
    }
    X11_XFree(children);
    return covers;
#else
    return 0;
#endif
}
