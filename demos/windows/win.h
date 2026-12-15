/* The records of a window's events file (kernel/windows.c) beyond input@0's own, in a
 * dolly_input_event's type. The manager asks the window to close; tells it that its last damage is
 * on the screen, which a program that animates draws its next frame on; that the user went back
 * (a phone's edge swipe), which the program may take; and whether the window is shown (action 1)
 * or not (0), which a program may stop drawing for; and the window's edges that something of the
 * manager's covers (a phone's gesture bar, its on-screen keyboard), four int32 in data: left, top,
 * right and bottom, in pixels. A resize the manager asks for is input@0's SURFACE record: x and y,
 * the size to take. */
#define WIN_EVENT_CLOSE 64
#define WIN_EVENT_FRAME 65
#define WIN_EVENT_BACK 66
#define WIN_EVENT_SHOWN 67
#define WIN_EVENT_INSETS 68
