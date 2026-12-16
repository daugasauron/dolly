/* display@0's kernel API for another module's kernel side: the scanout of one window
 * (host/aretha/kernel.c). The buffer the shown lease of `pid` would draw next, if it is width by
 * height, else NULL; and that buffer presented. */
#ifndef DOLLY_DISPLAY_SCANOUT_H
#define DOLLY_DISPLAY_SCANOUT_H
#include <stdint.h>

unsigned char *dolly_display_scanout_buffer(int pid, uint32_t width, uint32_t height);
void dolly_display_scanout_present(int pid);

#endif
