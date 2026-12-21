/* drain-input [PROMPT]: drops what was typed for a program that has ended (a window manager's keys,
 * still on their way when it exited), waits a moment for the rest and drops that too; with PROMPT,
 * shows it and waits for a fresh line. So nothing typed for the windows runs in the shell after it. */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <string.h>
#include <termios.h>
#include <time.h>

int main(int argc, char **argv) {
  tcflush(0, TCIFLUSH);
  nanosleep(&(struct timespec){0, 300 * 1000 * 1000}, NULL);
  tcflush(0, TCIFLUSH);
  if (argc < 2) return 0;
  fputs(argv[1], stdout);
  fflush(stdout);
  char line[256];
  while (fgets(line, sizeof(line), stdin) != NULL && strchr(line, '\n') == NULL) {
  }
  return 0;
}
