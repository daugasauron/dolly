/* drain-input [PROMPT]: drops what was typed for a program that has ended (a window manager's keys,
 * still on their way when it exited), waits a moment for the rest and drops that too; with PROMPT,
 * shows it and waits for an empty line, Enter alone, passing over any other. It fails at the end of
 * the input or where the terminal cannot be flushed: a session runs its shell only if it succeeded,
 * so nothing typed for the windows runs there. */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <string.h>
#include <termios.h>
#include <time.h>

int main(int argc, char **argv) {
  if (tcflush(0, TCIFLUSH) != 0) return 1;
  nanosleep(&(struct timespec){0, 300 * 1000 * 1000}, NULL);
  if (tcflush(0, TCIFLUSH) != 0) return 1;
  if (argc < 2) return 0;
  fputs(argv[1], stdout);
  fflush(stdout);
  char line[256];
  /* Whether what fgets reads next starts a line: a long line comes in pieces. */
  for (int starts = 1; fgets(line, sizeof(line), stdin) != NULL; starts = strchr(line, '\n') != NULL) {
    if (starts && strcmp(line, "\n") == 0) return 0;
  }
  return 1;
}
