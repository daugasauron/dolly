// banner: a word that runs across its line, for as long as it lives. It takes its letters from its memory for each line it
// writes; whoever changes them there changes what it says.
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { WIDE = 40, GAP = 5 };
static char word[8] = "HELLO", before[8];

int main(void) {
  FILE *map = fopen("/tmp/banner", "w");  // Where its letters lie, for who wants to see them.
  if (map) fprintf(map, "%zu %zu\n", (size_t)word, strlen(word)), fclose(map);
  for (unsigned tick = 0;; ++tick) {
    if (tick % 16 == 0 || memcmp(word, before, sizeof word)) {
      char line[WIDE + 1];
      const unsigned size = 5 + GAP;
      memcpy(before, word, sizeof word);
      for (unsigned i = 0; i < WIDE; ++i) {
        const unsigned at = (i + tick / 16) % size;
        line[i] = at < 5 ? word[at] : ' ';
      }
      line[WIDE] = '\n';
      if (write(1, line, sizeof line) < 0) return 1;
    }
    nanosleep(&(struct timespec){0, 16000000}, NULL);
  }
}
