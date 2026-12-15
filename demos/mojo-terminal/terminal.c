/* What the Mojo terminal cannot say in Mojo on every target: C's `environ` for the shell, the
 * variadic ioctl and fcntl, and libghostty-vt's GhosttyString, which goes by value. */
#include <fcntl.h>
#include <ghostty/vt.h>
#include <pty.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>

extern char **environ;

/* A shell ($SHELL, or Slop) on a new pty of ROWS by COLUMNS, as TERM=xterm-256color: the pty's
 * master, the shell's pid in *SHELL; -1 when either cannot be made. */
int terminal_shell(int rows, int columns, pid_t *shell) {
  struct winsize size = {(unsigned short)rows, (unsigned short)columns, 0, 0};
  int master, slave;
  if (openpty(&master, &slave, NULL, NULL, &size) != 0) return -1;
  fcntl(master, F_SETFD, FD_CLOEXEC);
  fcntl(slave, F_SETFD, FD_CLOEXEC);
  setenv("TERM", "xterm-256color", 1);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  for (int descriptor = 0; descriptor <= 2; descriptor++) posix_spawn_file_actions_adddup2(&actions, slave, descriptor);
  char *path = getenv("SHELL") ? getenv("SHELL") : "/bin/slop", *arguments[] = {path, NULL};
  const int failed = posix_spawnp(shell, path, &actions, NULL, arguments, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(slave);
  if (failed) {
    close(master);
    return -1;
  }
  return master;
}

/* The pty's size, in cells and pixels: the shell is told by SIGWINCH. */
void terminal_resize(int master, int rows, int columns, int width, int height) {
  struct winsize size = {(unsigned short)rows, (unsigned short)columns, (unsigned short)width, (unsigned short)height};
  ioctl(master, TIOCSWINSZ, &size);
}

void terminal_key_text(GhosttyKeyEvent event, const uint8_t *text, size_t length) {
  ghostty_key_event_set_utf8(event, (GhosttyString){.ptr = text, .len = length});
}
