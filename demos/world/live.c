/* live.c: land.c on standard input; on standard output the same with its numbers taken from K, or for `live name` the name of its program,
   or for `live ready N` the text of the Nth land one can have at a press, as it is said where the eye begins. */
#include "live.h"
#include "ready.h"

int main(int count, char **args) {
  static char text[SHAPE];
  static struct live live;
  if (count > 2) {
    const int which = atoi(args[2]);
    if (which < 1 || which >= READIES) return 1;
    ready_text(readies[which].text, -43.9f, 83, 0.06f, text, sizeof text);
    return fputs(text, stdout) < 0;
  }
  text[fread(text, 1, sizeof text - 1, stdin)] = 0;
  live_read(text, &live, count > 1 ? NULL : stdout);
  char name[9];
  live_name(&live, name);
  if (count > 1) puts(name);
  return 0;
}
