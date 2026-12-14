/* The records of a window's events file (kernel/windows.c) beyond input@0's own: the manager
 * asks the window to close, and tells it that its last damage is on the screen, which a program
 * that animates draws its next frame on. In a dolly_input_event's type. */
#define WIN_EVENT_CLOSE 64
#define WIN_EVENT_FRAME 65
