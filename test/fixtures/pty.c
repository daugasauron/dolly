#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pty.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <utmp.h>
#include <unistd.h>
#include <dolly/process.h>
#include <dolly/pty.h>

#define CHECK(condition) do { if (!(condition)) { \
  fprintf(stderr, "PTY FAIL line %d: %s (errno %d)\n", __LINE__, #condition, errno); \
  exit(1); \
} } while (0)

extern char **environ;
static char *self;

static int64_t pty_call(uint32_t operation, int descriptor, uint32_t flags, uint32_t rows,
                        uint32_t columns, dolly_pty_descriptors *opened) {
  const dolly_pty_request request = {(uint32_t)descriptor, flags, rows, columns};
  return dolly_process_call(operation, &request, sizeof(request), opened, opened ? sizeof(*opened) : 0);
}

/* ends[0] is the master, ends[1] the slave: 24 rows of 80 columns. */
static int64_t pty_open(uint32_t flags, int ends[2]) {
  dolly_pty_descriptors opened;
  const int64_t result = pty_call(DOLLY_PTY_OPEN, 0, flags, 24, 80, &opened);
  if (result != sizeof(opened)) return result;
  ends[0] = (int)opened.master;
  ends[1] = (int)opened.slave;
  return 0;
}

/* Starts this program in `mode` with `slave` as its terminal. */
static pid_t spawn_on(int slave, char *mode) {
  posix_spawn_file_actions_t actions;
  char *arguments[] = {self, mode, NULL};
  pid_t child;
  CHECK(posix_spawn_file_actions_init(&actions) == 0);
  for (int descriptor = 0; descriptor < 3; ++descriptor) {
    CHECK(posix_spawn_file_actions_adddup2(&actions, slave, descriptor) == 0);
  }
  CHECK(posix_spawn(&child, self, &actions, NULL, arguments, environ) == 0);
  posix_spawn_file_actions_destroy(&actions);
  return child;
}

/* The next bytes read are exactly `text`, within five seconds. */
static void expect(int descriptor, const char *text) {
  char bytes[128];
  const size_t wanted = strlen(text);
  size_t size = 0;
  while (size < wanted) {
    struct pollfd query = {descriptor, POLLIN, 0};
    if (poll(&query, 1, 5000) != 1) break;
    const ssize_t count = read(descriptor, bytes + size, wanted - size);
    if (count <= 0) break;
    size += (size_t)count;
  }
  if (size != wanted || memcmp(bytes, text, wanted) != 0) {
    fprintf(stderr, "PTY FAIL: expected \"%s\", read %zu bytes \"%.*s\"\n", text, size, (int)size, bytes);
    exit(1);
  }
}

/* As a full-screen program has it: the slave's input unedited, not echoed. */
static void unedited(int slave) {
  struct termios mode;
  CHECK(tcgetattr(slave, &mode) == 0);
  mode.c_lflag &= ~(tcflag_t)(ICANON | ECHO);
  CHECK(tcsetattr(slave, TCSANOW, &mode) == 0);
}

/* One process holding both ends: bytes cross, both are terminals to isatty,
 * as on Linux, and termios on either end is the pair's mode and size. */
static int pair(void) {
  int ends[2];
  struct stat status;
  struct winsize size;
  struct termios mode;
  char byte;
  CHECK(pty_open(DOLLY_PTY_CLOEXEC | DOLLY_PTY_NONBLOCK, ends) == 0);
  CHECK(isatty(ends[0]) && isatty(ends[1]));
  CHECK(fstat(ends[0], &status) == 0 && S_ISCHR(status.st_mode));
  CHECK(fstat(ends[1], &status) == 0 && S_ISCHR(status.st_mode));
  CHECK(ioctl(ends[1], TIOCGWINSZ, &size) == 0 && size.ws_row == 24 && size.ws_col == 80);
  CHECK(ioctl(ends[0], TIOCGWINSZ, &size) == 0 && size.ws_row == 24 && size.ws_col == 80);
  /* A terminal emulator sets the slave's mode through the master (Ghostty's
   * IUTF8, which Dolly's discipline has without asking). */
  CHECK(tcgetattr(ends[0], &mode) == 0 && (mode.c_lflag & ECHO) && mode.c_iflag == ICRNL);
  mode.c_iflag |= IUTF8;
  mode.c_lflag &= ~(tcflag_t)ECHO;
  CHECK(tcsetattr(ends[0], TCSANOW, &mode) == 0);
  CHECK(tcgetattr(ends[1], &mode) == 0 && !(mode.c_lflag & ECHO));
  mode.c_lflag |= ECHO;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0);
  CHECK(read(ends[0], &byte, 1) == -1 && errno == EAGAIN);
  /* The slave's input is a line it edits when it reads, echoing to the master:
   * Enter ends it with a newline, Backspace erases a character and Ctrl+U the
   * line, Ctrl+D on an empty line is end of file. A read takes one line. */
  char line[16];
  struct pollfd typed = {ends[1], POLLIN, 0};
  CHECK(tcgetattr(ends[1], &mode) == 0 && (mode.c_lflag & ICANON) && (mode.c_lflag & ECHO));
  CHECK(write(ends[0], "inx\x7f", 4) == 4 && poll(&typed, 1, 0) == 0);
  CHECK(write(ends[0], "\rgone\x15two\r", 10) == 10 && poll(&typed, 1, 0) == 1);
  CHECK(read(ends[1], line, sizeof(line)) == 3 && memcmp(line, "in\n", 3) == 0);
  CHECK(read(ends[1], line, sizeof(line)) == 4 && memcmp(line, "two\n", 4) == 0);
  expect(ends[0], "inx\b \b\r\ngone\b \b\b \b\b \b\b \btwo\r\n");
  CHECK(write(ends[0], "\4", 1) == 1 && read(ends[1], line, sizeof(line)) == 0);
  /* Unedited, bytes cross as written, those typed before first. */
  CHECK(write(ends[0], "held", 4) == 4);
  unedited(ends[1]);
  CHECK(write(ends[0], "in", 2) == 2);
  expect(ends[1], "heldin");
  /* Input read as a line editor asks: CR as LF and LF as CR (zsh's). */
  CHECK(tcgetattr(ends[1], &mode) == 0);
  mode.c_iflag |= ICRNL | INLCR;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0);
  CHECK(write(ends[0], "a\rb\n", 4) == 4);
  expect(ends[1], "a\nb\r");
  mode.c_iflag &= ~(tcflag_t)(ICRNL | INLCR);
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0);
  CHECK(write(ends[1], "out\n", 4) == 4);
  expect(ends[0], "out\r\n");
  CHECK(tcgetattr(ends[1], &mode) == 0 && (mode.c_oflag & OPOST) && (mode.c_lflag & ISIG));
  mode.c_oflag &= ~(tcflag_t)OPOST;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0);
  CHECK(write(ends[1], "raw\n", 4) == 4);
  expect(ends[0], "raw\n");
  /* Non-canonical VMIN 0: the slave's read ends without a byte, at once or
   * after VTIME tenths of a second, and with the byte typed meanwhile. */
  unsigned char key = 0;
  struct timespec before, after;
  mode.c_lflag &= ~(tcflag_t)(ICANON | ECHO);
  mode.c_cc[VMIN] = 0;
  mode.c_cc[VTIME] = 0;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0 && tcgetattr(ends[1], &mode) == 0 && mode.c_cc[VMIN] == 0);
  CHECK(read(ends[1], &key, 1) == 0);
  mode.c_cc[VTIME] = 2;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0 && clock_gettime(CLOCK_MONOTONIC, &before) == 0);
  CHECK(read(ends[1], &key, 1) == 0 && clock_gettime(CLOCK_MONOTONIC, &after) == 0);
  CHECK((after.tv_sec - before.tv_sec) * 1000 + (after.tv_nsec - before.tv_nsec) / 1000000 >= 150);
  CHECK(write(ends[0], "k", 1) == 1 && read(ends[1], &key, 1) == 1 && key == 'k');
  mode.c_lflag |= ICANON | ECHO;
  mode.c_cc[VMIN] = 1;
  mode.c_cc[VTIME] = 0;
  CHECK(tcsetattr(ends[1], TCSANOW, &mode) == 0);

  /* Either end sizes the pair, as on Linux; a size of zero and a file that is
   * no terminal are refused. */
  struct winsize wanted = {.ws_row = 30, .ws_col = 100};
  CHECK(ioctl(ends[0], TIOCSWINSZ, &wanted) == 0);
  CHECK(ioctl(ends[1], TIOCGWINSZ, &size) == 0 && size.ws_row == 30 && size.ws_col == 100);
  wanted.ws_row = 31;
  CHECK(ioctl(ends[1], TIOCSWINSZ, &wanted) == 0 && ioctl(ends[0], TIOCGWINSZ, &size) == 0 && size.ws_row == 31);
  CHECK(ioctl(200, TIOCSWINSZ, &wanted) == -1 && errno == EBADF);
  wanted.ws_row = 0;
  CHECK(ioctl(ends[0], TIOCSWINSZ, &wanted) == -1 && errno == EINVAL);
  dolly_pty_descriptors opened;
  CHECK(pty_call(DOLLY_PTY_OPEN, 0, 4, 24, 80, &opened) == -EINVAL);
  CHECK(pty_call(DOLLY_PTY_OPEN, 0, 0, 0, 80, &opened) == -EINVAL);

  /* The slave closed: what it wrote is read, then EIO, as on Linux; a write fails. */
  CHECK(write(ends[1], "last", 4) == 4 && close(ends[1]) == 0);
  expect(ends[0], "last");
  struct pollfd query = {ends[0], POLLIN | POLLOUT, 0};
  CHECK(poll(&query, 1, 0) == 1 && (query.revents & POLLHUP));
  CHECK(read(ends[0], &byte, 1) == -1 && errno == EIO);
  CHECK(write(ends[0], "x", 1) == -1 && errno == EIO);
  return 0;
}

static volatile sig_atomic_t resized, interrupted;
static void note(int number) {
  if (number == SIGWINCH) resized = 1;
  else interrupted = 1;
}

/* The program of `program`, on a slave: says what its terminal tells it. */
static int terminal(void) {
  struct sigaction action = {.sa_handler = note};
  struct winsize size;
  struct termios mode;
  char bytes[64];
  if (!isatty(0) || !isatty(1) || !isatty(2)) return 3;
  unedited(0);
  sigaction(SIGWINCH, &action, NULL);
  sigaction(SIGINT, &action, NULL);
  write(1, "ready\n", 6);
  /* A handler runs when a system call starts: one that ran during the last
   * write is seen here, before the read that would wait. */
  for (;;) {
    if (resized) {
      resized = 0;
      if (ioctl(0, TIOCGWINSZ, &size) == 0) dprintf(1, "size %dx%d\n", size.ws_col, size.ws_row);
      continue;
    }
    if (interrupted) {
      interrupted = 0;
      write(1, "interrupt\n", 10);
      continue;
    }
    const ssize_t count = read(0, bytes, sizeof(bytes));
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0 || bytes[0] == 'q') return count <= 0 ? 4 : 0;
    if (bytes[0] == 't') {
      const int own = open("/dev/tty", O_RDWR);
      if (own < 0 || !isatty(own) || write(own, "own\n", 4) != 4 || close(own) != 0) return 7;
    } else if (bytes[0] == 'g') {
      if (tcgetpgrp(0) != getpid()) return 8;
      write(1, "group\n", 6);
    } else if (bytes[0] == 'r') {
      if (tcgetattr(0, &mode) != 0) return 5;
      mode.c_lflag &= ~(tcflag_t)ISIG;
      if (tcsetattr(0, TCSANOW, &mode) != 0) return 6;
      write(1, "raw\n", 4);
    } else {
      write(1, bytes[0] == 3 ? "byte 3\n" : "pong\n", bytes[0] == 3 ? 7 : 5);
    }
  }
}

/* A program on the slave reads what the master writes, opens the slave as
 * /dev/tty, is its foreground (tcgetpgrp names the program's own group),
 * hears a resize as SIGWINCH and byte 3 as SIGINT until it clears
 * ISIG, and ends with SIGHUP when the master closes. One that exits is EIO
 * to the master, as on Linux. */
static int program(void) {
  int ends[2], status;
  char byte;
  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  pid_t child = spawn_on(ends[1], "terminal");
  CHECK(close(ends[1]) == 0);
  expect(ends[0], "ready\r\n");
  CHECK(write(ends[0], "ping", 4) == 4);
  expect(ends[0], "pong\r\n");
  CHECK(write(ends[0], "t", 1) == 1);
  expect(ends[0], "own\r\n");
  CHECK(write(ends[0], "g", 1) == 1);
  expect(ends[0], "group\r\n");
  CHECK(ioctl(ends[0], TIOCSWINSZ, &(struct winsize){.ws_row = 40, .ws_col = 132}) == 0);
  expect(ends[0], "size 132x40\r\n");
  CHECK(write(ends[0], "\3", 1) == 1);
  expect(ends[0], "interrupt\r\n");
  CHECK(write(ends[0], "r", 1) == 1);
  expect(ends[0], "raw\r\n");
  CHECK(write(ends[0], "\3", 1) == 1);
  expect(ends[0], "byte 3\r\n");
  CHECK(close(ends[0]) == 0);
  CHECK(waitpid(child, &status, 0) == child && WIFSIGNALED(status) && WTERMSIG(status) == SIGHUP);

  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  child = spawn_on(ends[1], "terminal");
  CHECK(close(ends[1]) == 0);
  expect(ends[0], "ready\r\n");
  CHECK(write(ends[0], "q", 1) == 1);
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  CHECK(read(ends[0], &byte, 1) == -1 && errno == EIO);
  return 0;
}

/* login_tty in a vforked child, as terminals start their shells: the slave is the
 * child's descriptors 0 to 2 and its /dev/tty. Only a terminal takes TIOCSCTTY. */
static int login(void) {
  int ends[2], pipes[2], status, waiting = 0;
  CHECK(pipe(pipes) == 0 && ioctl(pipes[0], TIOCSCTTY, 0) == -1 && errno == ENOTTY);
  CHECK(openpty(&ends[0], &ends[1], NULL, NULL, NULL) == 0);
  const pid_t child = vfork();
  if (child == 0) {
    if (login_tty(ends[1]) == 0) execl(self, self, "logged-in", (char *)NULL);
    _exit(127);
  }
  CHECK(child > 0 && close(ends[1]) == 0);
  expect(ends[0], "logged in\r\n");
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  unedited(ends[1]);
  CHECK(write(ends[0], "12345", 5) == 5 && ioctl(ends[1], FIONREAD, &waiting) == 0 && waiting == 5);
  return 0;
}

static int logged_in(void) {
  const int own = open("/dev/tty", O_RDWR);
  CHECK(isatty(0) && isatty(1) && isatty(2) && own >= 0 && tcgetpgrp(0) == getpgrp());
  return write(own, "logged in\n", 10) == 10 ? 0 : 1;
}

/* A program that makes no system call hears no signal: the interrupt key
 * and the hang-up end it all the same, as they do at the display's terminal,
 * but for a signal it ignores. */
static int deaf(void) {
  int ends[2], status;
  const int signals[] = {SIGINT, SIGHUP};
  for (int round = 0; round < 2; ++round) {
    CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
    const pid_t child = spawn_on(ends[1], "spin");
    CHECK(close(ends[1]) == 0);
    expect(ends[0], "spinning\r\n");
    CHECK(round == 0 ? write(ends[0], "\3", 1) == 1 : close(ends[0]) == 0);
    CHECK(waitpid(child, &status, 0) == child && WIFSIGNALED(status) && WTERMSIG(status) == signals[round]);
    if (round == 0) CHECK(close(ends[0]) == 0);
  }
  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  const pid_t child = spawn_on(ends[1], "spin-unhearing");
  CHECK(close(ends[1]) == 0);
  expect(ends[0], "spinning\r\n");
  CHECK(close(ends[0]) == 0);
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  return 0;
}

static double seconds(void) {
  struct timespec now;
  clock_gettime(CLOCK_MONOTONIC, &now);
  return now.tv_sec + now.tv_nsec / 1e9;
}

static void spin(unsigned long rounds) {
  for (volatile unsigned long round = 0; round < rounds; ++round) {}
}

/* On a slave: ignores SIGHUP, then spins about 1.5 s without a system call,
 * well past the 500 ms in which a program answers a signal it is sent. */
static int unhearing(void) {
  unsigned long rounds = 0;
  if (signal(SIGHUP, SIG_IGN) == SIG_ERR) return 3;
  for (const double started = seconds(); seconds() - started < 0.1; rounds += 100000) spin(100000);
  write(1, "spinning\n", 9);
  spin(rounds * 15);
  return 0;
}

/* On a slave: waits for a program it starts there, as a shell does, and as
 * the script does that the shell runs. */
static int waiter(char *program) {
  int status;
  if (strcmp(program, "script") == 0) write(1, "waiting\n", 8);
  const pid_t child = spawn_on(0, program);
  if (waitpid(child, &status, 0) != child) return 3;
  dprintf(1, "%s ended %d\n", program, WIFSIGNALED(status) ? WTERMSIG(status) : -1);
  return 0;
}

/* The interrupt key is for the programs a shell waits for, the script and
 * what the script runs, not for the shell. */
static int spared(void) {
  int ends[2], status;
  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  const pid_t child = spawn_on(ends[1], "shell");
  CHECK(close(ends[1]) == 0);
  expect(ends[0], "waiting\r\nsleeping\r\n");
  CHECK(write(ends[0], "\3", 1) == 1);
  char line[32];
  snprintf(line, sizeof(line), "script ended %d\r\n", SIGINT);
  expect(ends[0], line);
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  return 0;
}

/* What the libc gives a program: openpty, a master's size through
 * ioctl, the one name a terminal has, and waitpid asked for stopped children
 * too. */
static int libc(void) {
  int master, slave, status;
  char name[64];
  struct winsize size = {7, 9, 0, 0};
  CHECK(openpty(&master, &slave, name, NULL, &size) == 0 && strncmp(name, "/dev/pts/", 9) == 0);
  CHECK(ioctl(slave, TIOCGWINSZ, &size) == 0 && size.ws_row == 7 && size.ws_col == 9);
  size.ws_row = 11;
  size.ws_col = 13;
  CHECK(ioctl(master, TIOCSWINSZ, &size) == 0);
  CHECK(ioctl(slave, TIOCGWINSZ, &size) == 0 && size.ws_row == 11 && size.ws_col == 13);
  CHECK(ioctl(STDIN_FILENO, TIOCSWINSZ, &size) == -1 && errno == EPERM);
  /* A terminal has no name: a program that got one would open it for a
   * description of its own (libuv does, to set O_NONBLOCK), and a slave is
   * one open file. */
  CHECK(ttyname(slave) == NULL && ttyname(STDIN_FILENO) == NULL);
  const pid_t child = spawn_on(slave, "terminal");
  CHECK(close(slave) == 0);
  expect(master, "ready\r\n");
  CHECK(write(master, "q", 1) == 1);
  CHECK(waitpid(child, &status, WUNTRACED) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  return 0;
}

enum { FLOOD_BYTES = 4 * DOLLY_PTY_OUTPUT_BYTES + 5 };

/* On a slave: writes more than the master's side holds. */
static int flood(void) {
  char bytes[1000];
  for (size_t written = 0; written < FLOOD_BYTES;) {
    const size_t count = FLOOD_BYTES - written < sizeof(bytes) ? FLOOD_BYTES - written : sizeof(bytes);
    for (size_t index = 0; index < count; ++index) bytes[index] = (char)('a' + (written + index) % 26);
    if (write(1, bytes, count) != (ssize_t)count) return 3;
    written += count;
  }
  return 0;
}

/* Neither direction loses a byte: the slave's input takes what it holds and
 * refuses the rest of a master that does not wait, and a program that writes
 * more than the master's side holds waits for its reader. */
static int flow(void) {
  int ends[2], status;
  char block[DOLLY_PTY_INPUT_BYTES + 100];
  struct pollfd query;
  CHECK(pty_open(DOLLY_PTY_CLOEXEC | DOLLY_PTY_NONBLOCK, ends) == 0);
  unedited(ends[1]);
  memset(block, 'i', sizeof(block));
  CHECK(write(ends[0], block, sizeof(block)) == DOLLY_PTY_INPUT_BYTES);
  CHECK(write(ends[0], block, 1) == -1 && errno == EAGAIN);
  query = (struct pollfd){ends[0], POLLOUT, 0};
  CHECK(poll(&query, 1, 0) == 0);
  for (size_t size = 0; size < DOLLY_PTY_INPUT_BYTES;) {
    const ssize_t count = read(ends[1], block, sizeof(block));
    CHECK(count > 0 && block[0] == 'i');
    size += (size_t)count;
  }
  CHECK(poll(&query, 1, 0) == 1 && write(ends[0], block, 1) == 1);

  const pid_t child = spawn_on(ends[1], "flood");
  CHECK(close(ends[1]) == 0);
  size_t size = 0;
  for (;;) {
    query = (struct pollfd){ends[0], POLLIN, 0};
    CHECK(poll(&query, 1, 5000) == 1);
    const ssize_t count = read(ends[0], block, sizeof(block));
    if (count == -1 && errno == EIO) break; /* the slave is gone */
    CHECK(count > 0);
    for (ssize_t index = 0; index < count; ++index) CHECK(block[index] == (char)('a' + (size + (size_t)index) % 26));
    size += (size_t)count;
  }
  CHECK(size == FLOOD_BYTES);
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  return 0;
}

/* Output poured until an interrupt, then "stopped". */
static volatile sig_atomic_t stop;
static void stopping(int number) { (void)number; stop = 1; }
static int pour(void) {
  struct sigaction action = {.sa_handler = stopping};
  char bytes[1000];
  sigaction(SIGINT, &action, NULL);
  memset(bytes, 'x', sizeof(bytes));
  while (!stop) write(1, bytes, sizeof(bytes));
  write(1, "stopped\n", 8);
  return 0;
}

/* The bytes of a pouring program's output the master reads after the interrupt key, typed once
 * the master's side is full, and before "stopped". */
static size_t poured(int noflush) {
  int ends[2], status;
  struct termios mode;
  char block[4096];
  size_t size = 0, poured = 0;
  CHECK(pty_open(DOLLY_PTY_CLOEXEC, ends) == 0);
  CHECK(tcgetattr(ends[0], &mode) == 0);
  if (noflush) mode.c_lflag |= NOFLSH;
  else mode.c_lflag &= ~(tcflag_t)NOFLSH;
  CHECK(tcsetattr(ends[0], TCSANOW, &mode) == 0);
  const pid_t child = spawn_on(ends[1], "pour");
  CHECK(close(ends[1]) == 0);
  sleep(1); /* Its 64 writes fill the master's side in milliseconds; then it waits for room. */
  CHECK(write(ends[0], "\3", 1) == 1);
  for (;;) {
    const ssize_t count = read(ends[0], block + size, sizeof(block) - 1 - size);
    CHECK(count > 0);
    size += (size_t)count;
    block[size] = 0;
    if (strstr(block, "stopped\r\n")) break;
    /* Keep the bytes a "stopped" split across reads may begin with. */
    const size_t keep = size < 8 ? size : 8;
    for (size_t index = 0; index < size - keep; ++index) CHECK(block[index] == 'x');
    poured += size - keep;
    memmove(block, block + size - keep, keep);
    size = keep;
  }
  poured += (size_t)(strstr(block, "stopped\r\n") - block);
  CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
  CHECK(close(ends[0]) == 0);
  return poured;
}

/* The interrupt key discards what the master has not read, as POSIX's termios has it (and Linux's
 * line discipline): what a pouring program wrote before it is not shown after it, but for a write
 * the interrupt finds under way. With NOFLSH all of it is. */
static int discard(void) {
  CHECK(poured(0) < DOLLY_PTY_OUTPUT_BYTES);
  CHECK(poured(1) >= DOLLY_PTY_OUTPUT_BYTES);
  return 0;
}

/* Takes every pseudo-terminal the kernel holds; however this ends gives them back. */
static int quota(const char *end) {
  int ends[2], count = 0;
  int64_t result;
  while ((result = pty_open(0, ends)) == 0) ++count;
  CHECK(result == -ENFILE && count == DOLLY_PTY_LIMIT);
  if (strcmp(end, "trap") == 0) __builtin_trap();
  while (strcmp(end, "spin") == 0) {}
  return 0;
}

/* Slop writes the newline after a blank line together with its next prompt: a terminal that shows
 * each read at once (the Mojo terminal) never shows the empty line before the prompt. Two writes
 * made Enter flicker (16 December 2026): the first read after an Enter was the newline alone. */
static int prompt(void) {
  struct winsize rows = {24, 80, 0, 0};
  int master, slave;
  CHECK(openpty(&master, &slave, NULL, NULL, &rows) == 0);
  posix_spawn_file_actions_t actions;
  CHECK(posix_spawn_file_actions_init(&actions) == 0);
  for (int descriptor = 0; descriptor < 3; ++descriptor) {
    CHECK(posix_spawn_file_actions_adddup2(&actions, slave, descriptor) == 0);
  }
  char *arguments[] = {"/bin/slop", NULL};
  pid_t shell;
  CHECK(posix_spawn(&shell, "/bin/slop", &actions, NULL, arguments, environ) == 0);
  posix_spawn_file_actions_destroy(&actions);
  close(slave);
  char bytes[4096];
  size_t size = 0;
  while (size < 2 || memcmp(bytes + size - 2, "$ ", 2) != 0) {
    struct pollfd query = {master, POLLIN, 0};
    CHECK(poll(&query, 1, 5000) == 1);
    const ssize_t count = read(master, bytes + size, sizeof(bytes) - size);
    CHECK(count > 0 && size + (size_t)count < sizeof(bytes));
    size += (size_t)count;
  }
  for (int enter = 0; enter < 20; ++enter) {
    CHECK(write(master, "\r", 1) == 1);
    struct pollfd query = {master, POLLIN, 0};
    CHECK(poll(&query, 1, 5000) == 1);
    const ssize_t count = read(master, bytes, sizeof(bytes) - 1);
    CHECK(count > 0);
    bytes[count] = '\0';
    if (strstr(bytes, "\r\n") == NULL || strstr(bytes, "$ ") == NULL) {
      fprintf(stderr, "PTY FAIL: Enter %d's first read is \"%s\", not the newline with the prompt\n", enter, bytes);
      kill(shell, SIGKILL);
      return 1;
    }
  }
  kill(shell, SIGKILL);
  CHECK(waitpid(shell, NULL, 0) == shell);
  return 0;
}

int main(int argc, char **argv) {
  self = argv[0];
  const char *mode = argc > 1 ? argv[1] : "";
  if (strcmp(mode, "pair") == 0) return pair();
  if (strcmp(mode, "program") == 0) return program();
  if (strcmp(mode, "login") == 0) return login();
  if (strcmp(mode, "logged-in") == 0) return logged_in();
  if (strcmp(mode, "terminal") == 0) return terminal();
  if (strcmp(mode, "libc") == 0) return libc();
  if (strcmp(mode, "flow") == 0) return flow();
  if (strcmp(mode, "flood") == 0) return flood();
  if (strcmp(mode, "discard") == 0) return discard();
  if (strcmp(mode, "pour") == 0) return pour();
  if (strcmp(mode, "prompt") == 0) return prompt();
  if (strcmp(mode, "spared") == 0) return spared();
  if (strcmp(mode, "shell") == 0) return waiter("script");
  if (strcmp(mode, "script") == 0) return waiter("sleeper");
  if (strcmp(mode, "sleeper") == 0) return write(1, "sleeping\n", 9), sleep(30), 5;
  if (strcmp(mode, "deaf") == 0) return deaf();
  if (strcmp(mode, "spin") == 0) for (write(1, "spinning\n", 9);;) {}
  if (strcmp(mode, "spin-unhearing") == 0) return unhearing();
  if (strcmp(mode, "quota") == 0 && argc > 2) return quota(argv[2]);
  return 2;
}
