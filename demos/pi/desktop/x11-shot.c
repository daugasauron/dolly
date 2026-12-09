// x11-shot FILE: the screen of the X server DISPLAY names, as a PNG, for Pi's desktop tools
// (desktop.js). Each pixel is read through the server's visual masks and written as RGB rows.
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

static void big_endian(unsigned char *bytes, uint32_t value) {
  bytes[0] = value >> 24, bytes[1] = value >> 16, bytes[2] = value >> 8, bytes[3] = value;
}

static void chunk(FILE *out, const char *type, const unsigned char *data, uint32_t length) {
  unsigned char word[4];
  big_endian(word, length);
  fwrite(word, 1, 4, out);
  fwrite(type, 1, 4, out);
  fwrite(data, 1, length, out);
  big_endian(word, crc32(crc32(0, (const Bytef *)type, 4), data, length));
  fwrite(word, 1, 4, out);
}

// A colour channel of a pixel, to 8 bits, by its mask.
static unsigned channel(unsigned long pixel, unsigned long mask) {
  if (!mask) return 0;
  int shift = __builtin_ctzl(mask);
  unsigned long top = mask >> shift;
  return (unsigned)(((pixel & mask) >> shift) * 255 / top);
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "--help") == 0) {
    puts("usage: x11-shot FILE\nWrites the screen of the X server DISPLAY names to FILE as a PNG, at the screen's own size.");
    return 0;
  }
  // A name starting with '-' is an option mistyped, not a file to write (`x11-shot --help` wrote one).
  if (argc != 2 || argv[1][0] == '-') {
    fprintf(stderr, "usage: x11-shot FILE\n");
    return 2;
  }
  Display *display = XOpenDisplay(NULL);
  if (!display) {
    fprintf(stderr, "x11-shot: no X server to open (DISPLAY)\n");
    return 1;
  }
  Window root = DefaultRootWindow(display);
  XWindowAttributes screen;
  XGetWindowAttributes(display, root, &screen);
  XImage *image = XGetImage(display, root, 0, 0, screen.width, screen.height, AllPlanes, ZPixmap);
  if (!image) {
    fprintf(stderr, "x11-shot: the server gave no image of the screen\n");
    return 1;
  }
  // Each row: PNG's filter byte (none), then red, green and blue.
  size_t row = 1 + (size_t)screen.width * 3;
  unsigned char *rows = malloc(row * screen.height);
  uLongf packed = compressBound(row * screen.height);
  unsigned char *compressed = malloc(packed);
  if (!rows || !compressed) {
    fprintf(stderr, "x11-shot: no memory for a %dx%d screen\n", screen.width, screen.height);
    return 1;
  }
  for (int y = 0; y < screen.height; y++) {
    unsigned char *out = rows + y * row;
    *out++ = 0;
    for (int x = 0; x < screen.width; x++) {
      unsigned long pixel = XGetPixel(image, x, y);
      *out++ = channel(pixel, image->red_mask);
      *out++ = channel(pixel, image->green_mask);
      *out++ = channel(pixel, image->blue_mask);
    }
  }
  if (compress2(compressed, &packed, rows, row * screen.height, 6) != Z_OK) {
    fprintf(stderr, "x11-shot: zlib could not compress the screen\n");
    return 1;
  }
  FILE *out = fopen(argv[1], "wb");
  if (!out) {
    perror(argv[1]);
    return 1;
  }
  static const unsigned char signature[8] = { 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n' };
  fwrite(signature, 1, 8, out);
  unsigned char header[13] = { 0 };
  big_endian(header, screen.width);
  big_endian(header + 4, screen.height);
  header[8] = 8;  // bits a channel
  header[9] = 2;  // RGB
  chunk(out, "IHDR", header, sizeof header);
  chunk(out, "IDAT", compressed, packed);
  chunk(out, "IEND", (const unsigned char *)"", 0);
  if (fclose(out) != 0) {
    perror(argv[1]);
    return 1;
  }
  return 0;
}
