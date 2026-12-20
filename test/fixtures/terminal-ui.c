#include <dolly/runtime.h>
#include <dolly/display.h>
#include <dolly/input.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

static int check_discipline(void) {
  struct termios saved, mode, observed;
  if (tcgetattr(0, &saved) != 0) return 10;
  for (int fd = 0; fd < 3; ++fd) {
    struct stat metadata;
    if (!isatty(fd) || fstat(fd, &metadata) || !S_ISCHR(metadata.st_mode)) return 15;
  }
  int input_copy = dup(0), output_copy = dup(1), null_fd = open("/dev/null", O_RDONLY);
  if (input_copy < 0 || output_copy < 0 || null_fd < 0) return 16;
  struct winsize before = {0}, after = {0};
  int descriptor_status = ioctl(output_copy, TIOCGWINSZ, &before);
  descriptor_status |= dup2(null_fd, 0) < 0 || isatty(0) || isatty(null_fd);
  descriptor_status |= ioctl(output_copy, TIOCGWINSZ, &after);
  descriptor_status |= before.ws_row != after.ws_row || before.ws_col != after.ws_col;
  descriptor_status |= dup2(input_copy, 0) < 0;
  close(input_copy); close(output_copy); close(null_fd);
  if (descriptor_status) return 17;
  int status = 0;
  const unsigned flags[] = {0, OPOST, ONLCR, OPOST | ONLCR};
  for (unsigned i = 0; i < sizeof(flags) / sizeof(flags[0]); ++i) {
    mode = saved;
    mode.c_lflag &= ~(ICANON | ECHO);
    mode.c_oflag = flags[i];
    if (tcsetattr(0, TCSANOW, &mode) || tcgetattr(0, &observed) ||
        observed.c_oflag != flags[i]) { status = 11; break; }
    fputs("\033[2J\033[HAB\nZ\033[6n", stdout);
    fflush(stdout);
    char response[64];
    size_t length = 0;
    int byte;
    do {
      byte = dolly_terminal_read_raw_timeout(1000);
      if (byte < 0 || length == sizeof(response) - 1) { status = 12; break; }
      response[length++] = (char)byte;
    } while (byte != 'R');
    response[length] = 0;
    unsigned row, column;
    unsigned expected = flags[i] == (OPOST | ONLCR) ? 2 : 4;
    if (status || sscanf(response, "\033[%u;%uR", &row, &column) != 2 ||
        row != 2 || column != expected) { status = 13; break; }
  }
  if (tcsetattr(0, TCSANOW, &saved) != 0) return 14;
  /* The terminal starts reading Enter as LF (ICRNL); no flow control exists. */
  mode = saved;
  mode.c_iflag |= IXON;
  if (status == 0 && (saved.c_iflag != ICRNL || tcsetattr(0, TCSANOW, &mode) != -1 ||
      errno != EINVAL || tcgetattr(0, &observed) || observed.c_iflag != ICRNL)) status = 22;
  return status;
}

static volatile sig_atomic_t resized;
static void on_resize(int number) { (void)number; resized = 1; }

int main(int argc, char **argv) {
  if (argc > 1 && strcmp(argv[1], "discipline") == 0) return check_discipline();
  if (argc > 1 && strcmp(argv[1], "password") == 0) {
    const char *word = getpass("Password: ");
    return word == NULL || strcmp(word, "hunter2") != 0;
  }
  if (argc > 1 && strcmp(argv[1], "resize") == 0) {
    // Reports the terminal's grid after each of two SIGWINCH, reading keys meanwhile.
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0 || signal(SIGWINCH, on_resize) == SIG_ERR) return 24;
    puts("DOLLY-RESIZE-READY\r");
    fflush(stdout);
    for (int change = 0; change < 2; ++change) {
      for (int waited = 0; !resized; ++waited) {
        if (waited == 100) return 25;
        (void)dolly_terminal_read_raw_timeout(100);
      }
      // A burst of size changes is one change: wait until the grid has settled.
      do {
        resized = 0;
        (void)dolly_terminal_read_raw_timeout(300);
      } while (resized);
      struct winsize size;
      if (ioctl(1, TIOCGWINSZ, &size) != 0) return 26;
      printf("DOLLY-GRID-%d %ux%u\r\n", change, size.ws_col, size.ws_row);
      fflush(stdout);
    }
    return dolly_terminal_mode_set(0, (unsigned)saved) != 0;
  }
  if (argc > 1 && strcmp(argv[1], "keys") == 0) {
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 1;
    fputs("\033[>1uDOLLY-KEYS-READY\r\n", stdout);
    fflush(stdout);
    int status = 0;
    const char expected[] = ":A?_\033[27u";
    for (size_t i = 0; i < sizeof(expected) - 1; ++i) {
      if (dolly_terminal_read_raw_timeout(5000) != expected[i]) {
        status = 2;
        break;
      }
    }
    fputs("\033[<u", stdout);
    fflush(stdout);
    if (dolly_terminal_mode_set(0, (unsigned)saved) != 0) status = 3;
    return status;
  }
  if (argc > 1 && strcmp(argv[1], "raw") == 0) {
    // Raw mode clears ISIG, so Ctrl+C arrives as input instead of SIGINT.
    struct termios saved, raw;
    if (tcgetattr(0, &saved) != 0 || !(saved.c_lflag & ISIG)) return 18;
    raw = saved;
    raw.c_lflag &= ~(ICANON | ECHO | ISIG);
    if (tcsetattr(0, TCSANOW, &raw) != 0) return 19;
    puts("DOLLY-RAW-READY");
    fflush(stdout);
    char byte = 0;
    const int status = read(0, &byte, 1) == 1 && byte == 3 ? 0 : 20;
    return tcsetattr(0, TCSANOW, &saved) != 0 ? 21 : status;
  }
  if (argc > 1 && strcmp(argv[1], "vmin0") == 0) {
    // Non-canonical VMIN 0, as kilo's raw mode reads keys: a read without
    // input returns 0 at once (VTIME 0) or after VTIME tenths of a second,
    // tcgetattr reports both, and a key typed within VTIME ends the read.
    struct termios saved, mode, observed;
    struct timespec before, after;
    char byte = 0;
    if (tcgetattr(0, &saved) != 0) return 24;
    mode = saved;
    mode.c_lflag &= ~(ICANON | ECHO);
    mode.c_cc[VMIN] = 0;
    mode.c_cc[VTIME] = 0;
    if (tcsetattr(0, TCSANOW, &mode) != 0 || tcgetattr(0, &observed) != 0 ||
        observed.c_cc[VMIN] != 0 || observed.c_cc[VTIME] != 0 || read(0, &byte, 1) != 0) return 25;
    mode.c_cc[VTIME] = 3;
    if (tcsetattr(0, TCSANOW, &mode) != 0 || tcgetattr(0, &observed) != 0 || observed.c_cc[VTIME] != 3) return 26;
    clock_gettime(CLOCK_MONOTONIC, &before);
    if (read(0, &byte, 1) != 0) return 27;
    clock_gettime(CLOCK_MONOTONIC, &after);
    const double waited = (after.tv_sec - before.tv_sec) * 1000.0 + (after.tv_nsec - before.tv_nsec) / 1e6;
    if (waited < 250 || waited > 2000) return 28;
    mode.c_cc[VTIME] = 100;
    if (tcsetattr(0, TCSANOW, &mode) != 0) return 29;
    puts("DOLLY-VMIN-READY");
    fflush(stdout);
    const ssize_t count = read(0, &byte, 1);
    if (tcsetattr(0, TCSANOW, &saved) != 0) return 30;
    return count == 1 && byte == 'k' ? 0 : 31;
  }
  if (argc > 1 && strcmp(argv[1], "mouse") == 0) {
    // Asks for every motion in SGR form and reads, in this order and in one
    // cell, the pointer's motion, a press and a release of the primary, the
    // secondary and the middle button and a wheel step down; then prints the
    // cell.
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 1;
    fputs("\033[?1003h\033[?1006hDOLLY-MOUSE-READY\r\n", stdout);
    fflush(stdout);
    const unsigned buttons[] = {35, 0, 0, 2, 2, 1, 1, 65};
    const char finals[] = "MMmMmMmM";
    unsigned column = 0, row = 0;
    int status = 0;
    for (size_t i = 0; i < sizeof(buttons) / sizeof(buttons[0]) && status == 0; ++i) {
      char report[32];
      size_t length = 0;
      int byte;
      do {
        byte = dolly_terminal_read_raw_timeout(20000);
        if (byte < 0 || length == sizeof(report) - 1) { status = 30; break; }
        report[length++] = (char)byte;
      } while (byte != 'M' && byte != 'm');
      report[length] = 0;
      unsigned button, x, y;
      char final;
      if (status == 0 && (sscanf(report, "\033[<%u;%u;%u%c", &button, &x, &y, &final) != 4 ||
          button != buttons[i] || final != finals[i] || (i != 0 && (x != column || y != row)))) status = 31;
      column = x;
      row = y;
    }
    fputs("\033[?1006l\033[?1003l", stdout);
    printf("DOLLY-MOUSE %u;%u\r\n", column, row);
    fflush(stdout);
    // Further wheel steps of the same scroll are not the shell's input.
    if (tcflush(0, TCIFLUSH) != 0) status = 32;
    return dolly_terminal_mode_set(0, (unsigned)saved) != 0 ? 33 : status;
  }
  if (argc > 1 && strcmp(argv[1], "wheel") == 0) {
    // Asks for buttons only (no motion) in SGR form, reads the first report, a wheel step down,
    // and prints its cell.
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 1;
    fputs("\033[?1000h\033[?1006hDOLLY-WHEEL-READY\r\n", stdout);
    fflush(stdout);
    char report[32];
    size_t length = 0;
    int byte, status = 0;
    do {
      byte = dolly_terminal_read_raw_timeout(20000);
      if (byte < 0 || length == sizeof(report) - 1) { status = 40; break; }
      report[length++] = (char)byte;
    } while (byte != 'M' && byte != 'm');
    report[length] = 0;
    unsigned button = 0, x = 0, y = 0;
    if (status == 0 && (sscanf(report, "\033[<%u;%u;%uM", &button, &x, &y) != 3 || button != 65)) status = 41;
    fputs("\033[?1006l\033[?1000l", stdout);
    printf("DOLLY-WHEEL %u;%u\r\n", x, y);
    fflush(stdout);
    if (tcflush(0, TCIFLUSH) != 0) status = 42;
    return dolly_terminal_mode_set(0, (unsigned)saved) != 0 ? 43 : status;
  }
  if (argc > 1 && strcmp(argv[1], "alternate") == 0) {
    // A full-screen program: at its first key it leaves the alternate screen and exits.
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 1;
    fputs("\033[?1049h\033[HDOLLY-ALTERNATE-SCREEN", stdout);
    fflush(stdout);
    const int key = dolly_terminal_read_raw_timeout(20000);
    fputs("\033[?1049lDOLLY-ALTERNATE-LEFT\r\n", stdout);
    fflush(stdout);
    return dolly_terminal_mode_set(0, (unsigned)saved) != 0 || key != 'q';
  }
  if (argc > 1 && strcmp(argv[1], "lease") == 0) {
    // Both leases: every pointer and scroll record is this program's.
    dolly_display_surface surface;
    uint64_t input;
    if (dolly_display_acquire(&surface) != 0 || dolly_input_acquire(&input) != 0) return 7;
    sleep(1);
    const unsigned types[] = {DOLLY_INPUT_EVENT_POINTER, DOLLY_INPUT_EVENT_POINTER,
                              DOLLY_INPUT_EVENT_POINTER, DOLLY_INPUT_EVENT_SCROLL};
    int status = 0;
    for (size_t i = 0; i < sizeof(types) / sizeof(types[0]); ++i) {
      dolly_input_event event;
      int got;
      // The canvas's size comes as the lease is taken (SURFACE), before them.
      while ((got = dolly_input_next_event(input, &event, 1000)) == 1 && event.type == DOLLY_INPUT_EVENT_SURFACE) {}
      if (got != 1 || event.type != types[i]) { status = 8; break; }
    }
    if (dolly_input_release(input) != 0 || dolly_display_release(surface.generation) != 0) status = 9;
    return status;
  }
  if (argc > 1 && strcmp(argv[1], "draw") == 0) {
    // The display alone: the terminal still decodes keys for this program's stdin.
    dolly_display_surface surface;
    if (dolly_display_acquire(&surface) != 0) return 7;
    const int saved = dolly_terminal_mode_get(0);
    if (saved < 0 || dolly_terminal_mode_set(0, 0) != 0) return 1;
    const int status = dolly_terminal_read_raw_timeout(5000) == 'q' ? 0 : 2;
    return dolly_terminal_mode_set(0, (unsigned)saved) != 0 || dolly_display_release(surface.generation) != 0 ? 9 : status;
  }
  if (argc > 1 && strcmp(argv[1], "retire") == 0) {
    // Prints a ruler and exits holding enough memory that its Worker retires late.
    char *volatile memory = malloc((size_t)160 << 20);
    if (memory == NULL) return 23;
    memory[0] = 1;
    fputs("\033[2J\033[H", stdout);
    for (int column = 0; column < 130; ++column) putchar('a' + column % 26);
    putchar('\n');
    return 0;
  }
  if (argc > 1 && strcmp(argv[1], "unread") == 0) {
    // Holds the input for three seconds without reading it, then reports
    // what the ring kept and where the page marked a loss: after how many
    // key records, and how many records it said were lost.
    uint64_t input;
    if (dolly_input_acquire(&input) != 0) return 7;
    sleep(3);
    unsigned keys = 0, motions = 0, marked = 0, lost = 0;
    long moved = 0;
    dolly_input_event event;
    while (dolly_input_next_event(input, &event, 500) == 1) {
      if (event.type == DOLLY_INPUT_EVENT_KEY) ++keys;
      if (event.type == DOLLY_INPUT_EVENT_POINTER_MOTION) {
        ++motions;
        moved += event.x;
      }
      if (event.type == DOLLY_INPUT_EVENT_DROPPED) {
        marked = keys;
        lost = event.action;
      }
    }
    if (dolly_input_release(input) != 0) return 9;
    printf("DOLLY-UNREAD keys=%u motions=%u moved=%ld marked=%u lost=%u\n", keys, motions, moved, marked, lost);
    return 0;
  }
  if (argc > 1 && strcmp(argv[1], "lease-exit") == 0) {
    dolly_display_surface surface;
    uint64_t input;
    return dolly_display_acquire(&surface) == 0 && dolly_input_acquire(&input) == 0 ? 0 : 7;
  }
  const int mode = dolly_terminal_mode_get(STDIN_FILENO);
  if (mode < 0 || dolly_terminal_mode_set(STDIN_FILENO, DOLLY_TERMINAL_ISIG) != 0) return 1;
  const int query = argc > 1 && strcmp(argv[1], "query") == 0;
  const int partial = argc > 1 && strcmp(argv[1], "partial") == 0;
  fputs("\033[?2004lDOLLY-UI-PREFIX\n", stdout);
  if (query) fputs("\033[6n", stdout);
  fflush(stdout);
  int status = 0;
  if (partial) {
    if (dolly_terminal_read_raw_timeout(5000) != 't') status = 6;
    puts("DOLLY-UI-PRIMED");
    fflush(stdout);
  }
  sleep(8);
  if (query) {
    char response[64];
    size_t length = 0;
    do {
      int byte = dolly_terminal_read_raw_timeout(1000);
      if (byte < 0 || length == sizeof(response) - 1) { status = 2; break; }
      response[length++] = (char)byte;
    } while (response[length - 1] != 'R');
    response[length] = 0;
    unsigned row, column;
    if (!status && sscanf(response, "\033[%u;%uR", &row, &column) != 2) status = 3;
  }
  const char expected[] = "typedPASTED";
  for (size_t i = partial ? 1 : 0; !status && i < strlen(expected); ++i) {
    if (dolly_terminal_read_raw_timeout(1000) != expected[i]) status = 4;
  }
  if (dolly_terminal_mode_set(STDIN_FILENO, (unsigned)mode) != 0) status = 5;
  puts("DOLLY-UI-DONE");
  return status;
}
