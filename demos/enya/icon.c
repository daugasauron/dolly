/* A package's picture for enya (icon.h): size * size RGBA words at PIXELS; 0, or -1 for none. */
#include "icon.h"

int enya_icon(const char *path, int size, uint32_t *pixels) { return icon_read(path, size, pixels); }
