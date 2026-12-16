/* The records of a window's events file (kernel/windows.c) beyond input@0's own, in a
 * dolly_input_event's type. The manager asks the window to close; tells it that its last damage is
 * on the screen, which a program that animates draws its next frame on; and whether the window is
 * shown (action 1) or not (0), which a program may stop drawing for. A resize the manager asks for
 * is input@0's SURFACE record: x and y, the size to take. A finger is a POINTER record with its
 * contact (WIN_CONTACT, from 1) and pressure in thousandths (WIN_PRESSURE), WIN_PRIMARY in flags
 * for the first one down. Back is the key BrowserBack. (66 and 68 are retired.) */
#define WIN_EVENT_CLOSE 64
#define WIN_EVENT_FRAME 65
#define WIN_EVENT_SHOWN 67
#define WIN_CONTACT 0  /* reserved[WIN_CONTACT] */
#define WIN_PRESSURE 1 /* reserved[WIN_PRESSURE] */
#define WIN_PRIMARY 1u
