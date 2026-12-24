/* live.c: land.c on standard input, on standard output the same with its numbers taken from K. */
#include "live.h"

int main(void) {
  static char text[SHAPE];
  static struct live live;
  text[fread(text, 1, sizeof text - 1, stdin)] = 0;
  live_read(text, &live, stdout);
  return 0;
}
