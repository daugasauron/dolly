// pi-pane: a terminal in a pane of the home planner. The program it runs (Pi) has a
// pseudo-terminal, and its screen is drawn as Dolly's own terminal draws: Ghostty's terminal
// library and the page's display driver (programs/ghostty/display.c), compiled in, render it
// into frames. The app shows them and gives this the keys, pointer and size of its pane.
//
// DIR/frame is the newest frame: a header of five 32-bit words (width, height, its sequence, the
// first row that changed since the frame written before it, and that frame's sequence) and its
// RGBA rows, replaced whole by a rename; DIR/selection the text
// selected on the screen, as the terminal copies it. DIR/input is what the app
// appends, a record a line, fields split by tabs:
//   size W H                  the pane, in pixels
//   key ACTION MODS KEY CODE  a key as a browser names it (KeyboardEvent.key and .code)
//   text HEX                  text typed or composed, as hexadecimal UTF-8
//   paste HEX                 a paste, as hexadecimal UTF-8
//   pointer ACTION BUTTON MODS X Y
//   wheel MILLI X Y           thousandths of a line, negative toward older output
// It ends when the program does. Usage: pi-pane DIR COMMAND [ARGUMENT...]
#include "display.c"

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pty.h>
#include <signal.h>
#include <spawn.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

// The driver gives its decoder to the kernel's input ring; this program decodes the app's records.
int dolly_input_decoder_install(const dolly_input_decoder *installed) {
  (void)installed;
  return 0;
}

enum {
  FRAME_CAPACITY = 1600 * 1600 * 4,
  COPY_CAPACITY = 1 << 20,
  RECORD_CAPACITY = 64 * 1024,
};
static const double FRAME_SECONDS = 1.0 / 30.0;

static dolly_display_mailbox shared;
static int master = -1;
static char frame_path[1024], part_path[1024], input_path[1024], selection_path[1024], selection_part[1024];
static unsigned char *selected; // the selection last written
static uint32_t selected_length;
static off_t input_read;
static unsigned char record[RECORD_CAPACITY];
static size_t record_size;
static uint32_t shown_sequence, shown_width, shown_height, written_sequence;
static unsigned char *shown; // the last frame written, to find its first changed row

static double now(void) {
  struct timespec time;
  clock_gettime(CLOCK_MONOTONIC, &time);
  return (double)time.tv_sec + (double)time.tv_nsec / 1e9;
}

static void send_bytes(const unsigned char *bytes, size_t length) {
  while (length > 0 && master >= 0) {
    const ssize_t written = write(master, bytes, length);
    if (written < 0) {
      if (errno == EINTR) continue;
      if (errno != EAGAIN) return;
      struct pollfd ready = {master, POLLOUT, 0};
      poll(&ready, 1, 50);
      continue;
    }
    bytes += written;
    length -= (size_t)written;
  }
}

// What the terminal owes the program: answers to its queries, reports of the mouse.
static void send_replies(void) {
  unsigned char replies[4096];
  size_t length;
  while ((length = read_replies(replies, sizeof replies)) > 0) send_bytes(replies, length);
}

static void decode(const dolly_input_event *event) {
  unsigned char output[4096];
  size_t length = 0;
  if (decode_record(event, output, sizeof output, &length) == 0 && length > 0) send_bytes(output, length);
  send_replies();
}

static size_t from_hex(const char *hex, unsigned char *bytes, size_t capacity) {
  size_t length = 0;
  for (; hex[0] && hex[1] && length < capacity; hex += 2) {
    unsigned value = 0;
    if (sscanf(hex, "%2x", &value) != 1) break;
    bytes[length++] = (unsigned char)value;
  }
  return length;
}

// The grid the driver laid out for the pane, for the program's TIOCGWINSZ and SIGWINCH.
static void tell_size(void) {
  const struct winsize size = {
      (unsigned short)__c11_atomic_load(&shared.terminal_rows, __ATOMIC_RELAXED),
      (unsigned short)__c11_atomic_load(&shared.terminal_cols, __ATOMIC_RELAXED),
      (unsigned short)framebuffer_width, (unsigned short)framebuffer_height};
  if (master >= 0) ioctl(master, TIOCSWINSZ, &size);
}

static void apply(char *line) {
  char *fields[8] = {0};
  int count = 0;
  for (char *field = strtok(line, "\t"); field && count < 8; field = strtok(NULL, "\t")) fields[count++] = field;
  if (count == 0) return;
  dolly_input_event event = {0};
  if (strcmp(fields[0], "size") == 0 && count == 3) {
    if (resize((uint32_t)atoi(fields[1]), (uint32_t)atoi(fields[2]), 1000) == 0) tell_size();
  } else if (strcmp(fields[0], "key") == 0 && count == 5) {
    const size_t key = strlen(fields[3]), code = strlen(fields[4]);
    if (key + code > sizeof event.data) return;
    event.type = DOLLY_INPUT_EVENT_KEY;
    event.action = (uint32_t)atoi(fields[1]);
    event.modifiers = (uint32_t)atoi(fields[2]);
    event.key_length = (uint16_t)key;
    event.code_length = (uint16_t)code;
    memcpy(event.data, fields[3], key);
    memcpy(event.data + key, fields[4], code);
    decode(&event);
  } else if ((strcmp(fields[0], "text") == 0 || strcmp(fields[0], "paste") == 0) && count == 2) {
    static unsigned char text[RECORD_CAPACITY / 2], output[RECORD_CAPACITY];
    const size_t length = from_hex(fields[1], text, sizeof text);
    size_t written = 0;
    if (fields[0][0] == 't') {
      send_bytes(text, length);
    } else if (decode_paste(text, length, output, sizeof output, &written) == 0) {
      send_bytes(output, written);
    }
  } else if (strcmp(fields[0], "pointer") == 0 && count == 6) {
    event.type = DOLLY_INPUT_EVENT_POINTER;
    event.action = (uint32_t)atoi(fields[1]);
    event.flags = (uint32_t)atoi(fields[2]) << 8;
    event.modifiers = (uint32_t)atoi(fields[3]);
    event.x = atoi(fields[4]);
    event.y = atoi(fields[5]);
    decode(&event);
  } else if (strcmp(fields[0], "wheel") == 0 && count == 4) {
    event.type = DOLLY_INPUT_EVENT_POINTER;
    event.action = DOLLY_POINTER_ACTION_DRAG;
    event.x = atoi(fields[2]);
    event.y = atoi(fields[3]);
    decode(&event);
    memset(&event, 0, sizeof event);
    event.type = DOLLY_INPUT_EVENT_SCROLL;
    event.action = DOLLY_SCROLL_UNIT_LINE;
    event.y = atoi(fields[1]);
    decode(&event);
  }
}

// The app's records since the last read, each applied once whole.
static void read_input(void) {
  struct stat status;
  if (stat(input_path, &status) != 0 || status.st_size <= input_read) return;
  const int file = open(input_path, O_RDONLY);
  if (file < 0) return;
  lseek(file, input_read, SEEK_SET);
  ssize_t got;
  while ((got = read(file, record + record_size, sizeof record - record_size)) > 0) {
    input_read += got;
    record_size += (size_t)got;
    size_t start = 0;
    for (size_t index = 0; index < record_size; index++) {
      if (record[index] != '\n') continue;
      record[index] = '\0';
      apply((char *)record + start);
      start = index + 1;
    }
    memmove(record, record + start, record_size - start);
    record_size -= start;
    if (record_size == sizeof record) record_size = 0;
  }
  close(file);
}

// The newest frame, when there is one the app has not had: written beside, then renamed.
static void write_frame(void) {
  const uint32_t sequence = __c11_atomic_load(&shared.frame_sequence, __ATOMIC_ACQUIRE);
  if (sequence == shown_sequence) return;
  const uint32_t width = __c11_atomic_load(&shared.frame_width, __ATOMIC_RELAXED);
  const uint32_t height = __c11_atomic_load(&shared.frame_height, __ATOMIC_RELAXED);
  const unsigned char *pixels = frames[__c11_atomic_load(&shared.frame_index, __ATOMIC_ACQUIRE) & 1u];
  const size_t bytes = (size_t)width * height * 4;
  uint32_t first = 0;
  if (width == shown_width && height == shown_height) {
    while (first < height && memcmp(pixels + (size_t)first * width * 4, shown + (size_t)first * width * 4, (size_t)width * 4) == 0) first++;
  }
  memcpy(shown, pixels, bytes);
  shown_sequence = sequence;
  shown_width = width;
  shown_height = height;
  if (first == height) return;
  const int file = open(part_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (file < 0) return;
  const uint32_t header[5] = {width, height, sequence, first, written_sequence};
  const int whole = write(file, header, sizeof header) == (ssize_t)sizeof header && write(file, pixels, bytes) == (ssize_t)bytes;
  close(file);
  if (whole && rename(part_path, frame_path) == 0) written_sequence = sequence;
}

// The selection, when it changed, for the app to put on the clipboard.
static void write_selection(void) {
  const uint32_t length = __c11_atomic_load(&shared.copy_length, __ATOMIC_RELAXED);
  if (length > COPY_CAPACITY || (length == selected_length && memcmp(copy_buffer, selected, length) == 0)) return;
  memcpy(selected, copy_buffer, length);
  selected_length = length;
  const int file = open(selection_part, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (file < 0) return;
  const int whole = write(file, selected, length) == (ssize_t)length;
  close(file);
  if (whole) rename(selection_part, selection_path);
}

static pid_t start(char **command) {
  struct winsize size = {30, 100, 0, 0};
  int slave;
  if (openpty(&master, &slave, NULL, NULL, &size) != 0) return -1;
  fcntl(master, F_SETFD, FD_CLOEXEC);
  fcntl(slave, F_SETFD, FD_CLOEXEC);
  setenv("TERM", "xterm-256color", 1);
  setenv("COLORTERM", "truecolor", 1);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  for (int descriptor = 0; descriptor <= 2; descriptor++) posix_spawn_file_actions_adddup2(&actions, slave, descriptor);
  pid_t child = -1;
  const int failed = posix_spawnp(&child, command[0], &actions, NULL, command, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(slave);
  if (failed) {
    errno = failed;
    return -1;
  }
  fcntl(master, F_SETFL, O_NONBLOCK);
  return child;
}

int main(int argc, char **argv) {
  if (argc < 3) {
    fputs("usage: pi-pane DIR COMMAND [ARGUMENT...]\n", stderr);
    return 2;
  }
  snprintf(frame_path, sizeof frame_path, "%s/frame", argv[1]);
  snprintf(part_path, sizeof part_path, "%s/frame.part", argv[1]);
  snprintf(input_path, sizeof input_path, "%s/input", argv[1]);
  snprintf(selection_path, sizeof selection_path, "%s/selection", argv[1]);
  snprintf(selection_part, sizeof selection_part, "%s/selection.part", argv[1]);
  struct stat status;
  input_read = stat(input_path, &status) == 0 ? status.st_size : 0;
  unsigned char *frame_a = calloc(1, FRAME_CAPACITY), *frame_b = calloc(1, FRAME_CAPACITY);
  unsigned char *copied = calloc(1, COPY_CAPACITY);
  shown = calloc(1, FRAME_CAPACITY);
  selected = calloc(1, COPY_CAPACITY);
  // The page's own colours, as it gives them its terminal unset (host/display/display.mjs).
  const uint32_t ground = 0x262626, text = 0xe8e3d7, accent = 0xf2d45c;
  dolly_display_palette palette = {ground, text, accent,
      {ground, text, text, accent, text, text, text, text, 0x77736c, text, text, accent, text, text, text, text}};
  if (!frame_a || !frame_b || !copied || !shown || !selected ||
      initialize(&shared, frame_a, frame_b, FRAME_CAPACITY, copied, COPY_CAPACITY) != 0) {
    fputs("pi-pane: the terminal could not start\n", stderr);
    return 1;
  }
  set_palette(&palette);
  read_input();
  const pid_t program = start(argv + 2);
  if (program < 0) {
    fprintf(stderr, "pi-pane: %s: %s\n", argv[2], strerror(errno));
    return 1;
  }
  tell_size();
  unsigned char bytes[65536];
  double drawn = 0.0;
  for (;;) {
    struct pollfd ready = {master, POLLIN, 0};
    poll(&ready, 1, 8);
    ssize_t got;
    while ((got = read(master, bytes, sizeof bytes)) > 0) {
      write_terminal(bytes, (size_t)got);
      send_replies();
    }
    const bool ended = got == 0 || (got < 0 && errno != EAGAIN && errno != EINTR);
    read_input();
    if (now() - drawn >= FRAME_SECONDS || ended) {
      present();
      write_frame();
      write_selection();
      drawn = now();
    }
    if (ended || waitpid(program, NULL, WNOHANG) == program) break;
  }
  return 0;
}
