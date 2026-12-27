#include "device-lease.h"
#include "fs-record.h"
#include "fs.h"
#include "dolly-kernel-contracts.h"
#include "process-kernel.h"

#include <dolly/process.h>
#include <dolly/runtime.h>
#include <dolly/pty.h>
#include <dolly/sockets.h>

#include <errno.h>
#include <dirent.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum {
  DOLLY_KERNEL_DESCRIPTOR_LIMIT = 1024,
  DOLLY_KERNEL_PROCESS_FREE = 0,
  DOLLY_KERNEL_PROCESS_PENDING = 1,
  DOLLY_KERNEL_PROCESS_RUNNING = 2,
  DOLLY_KERNEL_PROCESS_EXITED = 3,
  DOLLY_KERNEL_PIPE_CAPACITY = 64 * 1024,
  DOLLY_KERNEL_SHEBANG_LIMIT = 4096,
  DOLLY_KERNEL_SHEBANG_DEPTH = 4,
};

static const uint64_t DOLLY_KERNEL_SPAWN_DEADLINE_LIMIT =
    UINT64_C(24) * 60 * 60 * 1000000000;

/* A pipe: a ring of bytes between its two ends, each a stream whose
 * descriptors are its readers or its writers. It goes with the last
 * descriptor of both. */
typedef struct {
  dolly_kernel_socket ends[2]; /* First, the reader: an end's address finds the pipe. */
  size_t offset;
  size_t size;
  unsigned char bytes[DOLLY_KERNEL_PIPE_CAPACITY];
} dolly_kernel_pipe;

/* A descriptor: a file's kernel descriptor or a stream, and the descriptor's
 * DOLLY_PROCESS_FD_* flags. */
typedef struct {
  int file;                    /* -1 for none. */
  dolly_kernel_socket *stream;
  DIR *directory;              /* A directory's listing, once it is read. */
  /* A file's open file description: duplicates and inherited descriptors
   * share its number. Zero for a stream or none. */
  uint64_t description;
  unsigned char flags;
} dolly_kernel_descriptor;

/* What a process runs: the executable, its arguments and its environment.
 * The executable stays open until the supervisor takes it (-1 then); the image
 * is its head, read to find a Wasm header or a #! line. */
typedef struct {
  char *path;
  char **arguments;
  uint32_t argument_count;
  char **environment;
  uint32_t environment_count;
  int image_descriptor;
  unsigned char *image;
  size_t image_size;
} dolly_kernel_program;
static const dolly_kernel_program no_program = {.image_descriptor = -1};

typedef struct {
  int pid;
  int parent_pid;
  int state;
  int status;
  int exit_signal;
  uint32_t spawn_flags;
  int worker_retired;
  dolly_kernel_descriptor fds[DOLLY_KERNEL_DESCRIPTOR_LIMIT];
  dolly_kernel_program program;
  /* The program EXEC has read, until the supervisor starts or refuses it, and
   * the signal state the old program leaves it. */
  dolly_kernel_program staged;
  dolly_process_exec_state staged_signals;
  /* The signal state the program started with, which EXEC's empty request reads. */
  dolly_process_exec_state start_signals;
  int current_directory;
  uint64_t deadline_nanoseconds;
  uint32_t pending_signals;
  int handling_signal;
  uint64_t alarm_deadline; /* Monotonic SIGALRM time; zero while disarmed. */
  uint64_t alarm_interval;
  /* What the program does with each signal (dolly_process_signal_dispositions). */
  uint32_t ignored_signals;
  uint32_t handled_signals;
  /* The mailbox of the Worker of a process without threads (dolly_process_worker_mailbox). */
  uintptr_t mailbox;
  uint64_t read_deadline; /* When a VMIN 0 terminal read gives up; zero between reads. */
  /* What the host is to do for it (dolly_process_next_event): stop the
   * Workers of a process the kernel ended, answer the blocked call of one a
   * signal reached, prepare a spawned program once. */
  int terminate_pending;
  uint32_t interrupt_signals;
  int launch_announced;
  /* The signal delivered last: a dying ancestor does not give it twice. */
  int last_signal;
  /* A delivered signal the program has not taken by then ends it. */
  uint64_t grace_deadline;
  int grace_signal;
  int grace_at_start;
  /* Spawned by the host, which collects it; an orphan is reaped instead. */
  int host_waits;
  /* Its memory, as the supervisor counts it (dolly_process_memory). */
  uint64_t memory_bytes;
  /* Its address limit (RLIMIT_AS, DOLLY_PROCESS_MEMORY_LIMIT): the ceiling of the memory a program
   * it starts gets. Inherited from its parent; a process the host spawns starts with the page's. */
  uint64_t memory_limit;
  /* The memory the supervisor made its program (dolly_process_memory_ceiling): its ceiling, and
   * whether it is shared, which reserves that ceiling of the browser's room at once. */
  uint64_t memory_ceiling;
  int memory_shared;
  time_t started; /* When it was spawned, which exec keeps. */
  int waiting;    /* Its call is deferred; a process of several threads never says so. */
} dolly_kernel_process;

/* How long a program has to take a delivered signal (a handler acknowledges
 * it, a default action exits) before the signal ends it. */
#define DOLLY_KERNEL_SIGNAL_GRACE_NANOSECONDS (500ull * 1000000ull)

/* The supervisor's own packets: the page's spawn, a refusal or failure line. */
_Alignas(64) static unsigned char supervisor_mailbox[DOLLY_PROCESS_PACKET_LIMIT];
/* The mailbox of the call in progress, DOLLY_PROCESS_PACKET_LIMIT bytes: the
 * one a process Worker fills with its request before the call and reads its
 * response from after it (page/process-worker.mjs), or the supervisor's. Each
 * entry sets it. */
static unsigned char *process_mailbox = supervisor_mailbox;
static dolly_kernel_process process_table[DOLLY_KERNEL_PROCESS_LIMIT];
static int next_process_pid = 100;
/* A pipe's or socket's bytes or ends changed or a lock went, so a deferred call
 * may now complete. */
static int wakeup_pending;
/* While a save runs, changes to files wait (dolly_kernel_hold_calls). */
static int calls_held;
/* The changes processes made to what a save holds since the last one
 * (dolly_kernel_changes): a count that stops at its largest value. */
static uint32_t changes;
/* A change to the regular file DESCRIPTOR names, or with -1 to a path. */
static int changes_file(int descriptor) {
  struct stat metadata;
  return descriptor < 0 || (fstat(descriptor, &metadata) == 0 && S_ISREG(metadata.st_mode));
}
static void changed(int descriptor) {
  if (changes != UINT32_MAX && changes_file(descriptor)) ++changes;
}
int dolly_kernel_change_waits(int descriptor) {
  if (!changes_file(descriptor)) return 0;
  if (!calls_held) changed(-1);
  return calls_held;
}
uint32_t dolly_kernel_changes(int clear) {
  const uint32_t count = changes;
  if (clear) changes = 0;
  return count;
}
static int foreground_pid;

/* An advisory lock on bytes [start, end) of a file. A process owns the ranges
 * it locks (fcntl); a whole-file lock belongs to an open file description
 * instead (flock) and has no pid. The two kinds do not conflict. */
typedef struct {
  dev_t device;
  ino_t inode;
  uint64_t description;
  int pid;
  int exclusive;
  uint64_t start, end;
} dolly_kernel_lock;

/* One past the last byte a lock can cover; a lock that ends here has no end. */
static const uint64_t DOLLY_KERNEL_LOCK_END = (uint64_t)INT64_MAX + 1;
static dolly_kernel_lock *lock_table; /* lock_capacity entries, grown by lock_reserve. */
static size_t lock_count, lock_capacity;
static uint64_t last_description;

extern char **environ;
int dolly_process_signal(int pid, int signal_number);

#define DOLLY_KERNEL_MODULE(name) extern const dolly_kernel_module dolly_##name##_kernel;
#include "dolly-kernel-modules.h"
#undef DOLLY_KERNEL_MODULE
#define DOLLY_KERNEL_MODULE(name) &dolly_##name##_kernel,
static const dolly_kernel_module *const kernel_modules[] = {
#include "dolly-kernel-modules.h"
};
#undef DOLLY_KERNEL_MODULE

const dolly_terminal_output *dolly_kernel_terminal_output_device(void) {
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->terminal_output) return kernel_modules[index]->terminal_output;
  }
  return NULL;
}

const dolly_terminal_input *dolly_kernel_terminal_input_device(void) {
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->terminal_input) return kernel_modules[index]->terminal_input;
  }
  return NULL;
}

static void release_modules(int pid, int tid) {
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    const dolly_kernel_module *module = kernel_modules[index];
    if (module->release) module->release(pid, tid);
    if (module->device && tid == 0) dolly_device_release(module->device, pid);
  }
}

/* The modules' device files, by the module's place in the table. */
static ino_t device_nodes[sizeof(kernel_modules) / sizeof(*kernel_modules)];

int dolly_kernel_make_device(const char *path, int directory, ino_t *node) {
  struct stat devices, made;
  if (stat("/dev", &devices) != 0 || chmod("/dev", 0755) != 0) return -errno;
  int status = 0;
  if (directory) {
    if (mkdir(path, 0755) != 0 && errno != EEXIST) status = -errno;
  } else {
    const int file = open(path, O_WRONLY | O_CREAT, 0644);
    if (file < 0) status = -errno;
    else close(file);
  }
  chmod("/dev", devices.st_mode & 07777);
  if (status == 0 && node != NULL) status = stat(path, &made) == 0 ? (*node = made.st_ino, 0) : -errno;
  return status;
}

int dolly_kernel_devices_boot(void) {
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->device_file == NULL) continue;
    char path[64];
    snprintf(path, sizeof(path), "/dev/%s", kernel_modules[index]->device_file);
    const int status = dolly_kernel_make_device(path, 0, &device_nodes[index]);
    if (status != 0) return status;
  }
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->boot == NULL) continue;
    const int status = kernel_modules[index]->boot();
    if (status != 0) return status;
  }
  return 0;
}

/* The stream an open of a device file gives: a module's device file's, or a node a module's
 * boot made. */
static int device_open(int pid, int kernel_fd, uint32_t flags, dolly_kernel_socket **stream) {
  struct stat opened;
  *stream = NULL;
  if (fstat(kernel_fd, &opened) != 0) return 0;
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->open_device != NULL && device_nodes[index] == opened.st_ino)
      return kernel_modules[index]->open_device(pid, flags, stream);
  }
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    if (kernel_modules[index]->open_node == NULL) continue;
    const int status = kernel_modules[index]->open_node(pid, opened.st_ino, flags, stream);
    if (status != 0) return status;
  }
  return 0;
}

static const dolly_kernel_module *module_for(uint32_t operation) {
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(*kernel_modules); ++index) {
    const dolly_kernel_module *module = kernel_modules[index];
    if ((module->call || module->device) && operation >= module->first_operation &&
        operation <= module->last_operation) return module;
  }
  return NULL;
}

static dolly_kernel_process *find_process(int pid) {
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    if (process_table[index].state != DOLLY_KERNEL_PROCESS_FREE &&
        process_table[index].pid == pid) {
      return &process_table[index];
    }
  }
  return NULL;
}

static uint64_t clock_nanoseconds(clockid_t clock) {
  struct timespec now;
  return clock_gettime(clock, &now) == 0
      ? (uint64_t)now.tv_sec * UINT64_C(1000000000) + (uint64_t)now.tv_nsec : 0;
}

static uint64_t saturating_add(uint64_t time, uint64_t delay) {
  return delay > UINT64_MAX - time ? UINT64_MAX : time + delay;
}

static int process_clock(uint32_t clock_id, clockid_t *clock) {
  if (clock_id == DOLLY_PROCESS_CLOCK_REALTIME) *clock = CLOCK_REALTIME;
  else if (clock_id == DOLLY_PROCESS_CLOCK_MONOTONIC) *clock = CLOCK_MONOTONIC;
  else return -EINVAL;
  return 0;
}

int dolly_process_descends_from(int pid, int ancestor_pid) {
  if (pid <= 0 || ancestor_pid <= 0) return 0;
  dolly_kernel_process *process = find_process(pid);
  for (size_t depth = 0; process != NULL && depth < DOLLY_KERNEL_PROCESS_LIMIT;
       ++depth) {
    if (process->pid == ancestor_pid) return 1;
    if (process->parent_pid == 0) return 0;
    process = find_process(process->parent_pid);
  }
  return 0;
}

/* How many parents up ANCESTOR_PID is, within PID's session; zero for none.
 * What passes down a tree of processes (a parent's fatal signal, Ctrl-C, a
 * deadline) stops at one that leads a session of its own. */
static size_t descent_depth(int pid, int ancestor_pid) {
  const dolly_kernel_process *process = find_process(pid);
  for (size_t depth = 0; process != NULL && depth < DOLLY_KERNEL_PROCESS_LIMIT &&
       (process->spawn_flags & DOLLY_PROCESS_SPAWN_SESSION) == 0; ++depth) {
    if (process->parent_pid == 0) return 0;
    if (process->parent_pid == ancestor_pid) return depth + 1;
    process = find_process(process->parent_pid);
  }
  return 0;
}

/* Whether PID may use the boot terminal as its foreground's. */
static int in_foreground(int pid) {
  return foreground_pid == 0 || pid == foreground_pid || descent_depth(pid, foreground_pid) != 0;
}

static void refresh_foreground(void) {
  dolly_kernel_process *owner = find_process(foreground_pid);
  while (owner != NULL &&
         (owner->worker_retired ||
          (owner->spawn_flags & DOLLY_PROCESS_SPAWN_FOREGROUND) == 0)) {
    owner = find_process(owner->parent_pid);
  }
  foreground_pid = owner == NULL ? 0 : owner->pid;
  // An exited owner keeps the terminal until its Worker has retired, but it
  // is no program to interrupt or to wait on: none is published meanwhile.
  // Termios ISIG: the interrupt character (VINTR) is SIGINT while it is set
  // and input once cleared.
  const int running = owner != NULL && owner->state != DOLLY_KERNEL_PROCESS_EXITED;
  dolly_kernel_foreground_publish(running ? foreground_pid : 0,
      running ? dolly_terminal_interrupt(dolly_kernel_terminal_mode()) : 0);
}

static void dispose_vector(char ***vector, uint32_t *count) {
  if (*vector != NULL) {
    for (uint32_t index = 0; index < *count; ++index) free((*vector)[index]);
  }
  free(*vector);
  *vector = NULL;
  *count = 0;
}

static char *copy_bytes_string(const unsigned char *bytes, size_t size) {
  char *result = malloc(size + 1);
  if (result == NULL) return NULL;
  memcpy(result, bytes, size);
  result[size] = '\0';
  return result;
}

static void dispose_program(dolly_kernel_program *program) {
  dispose_vector(&program->arguments, &program->argument_count);
  dispose_vector(&program->environment, &program->environment_count);
  free(program->path);
  free(program->image);
  if (program->image_descriptor >= 0) close(program->image_descriptor);
  *program = no_program;
}

static int descriptor_is_open(const dolly_kernel_process *process,
                              uint32_t descriptor) {
  return descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT &&
      (process->fds[descriptor].file >= 0 || process->fds[descriptor].stream != NULL);
}

static const dolly_kernel_socket_kind pipe_reader, pipe_writer;

static dolly_kernel_pipe *pipe_of(const dolly_kernel_socket *end) {
  return (dolly_kernel_pipe *)(end - (end->kind == &pipe_writer));
}

static void pipe_close(dolly_kernel_socket *end) {
  dolly_kernel_pipe *pipe = pipe_of(end);
  wakeup_pending = 1;
  if (pipe->ends[0].descriptors != 0 || pipe->ends[1].descriptors != 0) return;
  free(pipe);
}

/* Empty with writers, a read waits; with none, it is the end of the file. */
static int64_t pipe_receive(dolly_kernel_socket *end, unsigned char *bytes, size_t size, int wait) {
  dolly_kernel_pipe *pipe = pipe_of(end);
  if (end->kind != &pipe_reader) return -EBADF;
  if (size == 0) return 0;
  if (pipe->size == 0) {
    return pipe->ends[1].descriptors == 0 ? 0 : wait && !end->nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
  }
  const size_t count = size < pipe->size ? size : pipe->size;
  size_t first = DOLLY_KERNEL_PIPE_CAPACITY - pipe->offset;
  if (first > count) first = count;
  memcpy(bytes, pipe->bytes + pipe->offset, first);
  memcpy(bytes + first, pipe->bytes, count - first);
  pipe->offset = (pipe->offset + count) % DOLLY_KERNEL_PIPE_CAPACITY;
  pipe->size -= count;
  wakeup_pending = 1;
  return (int64_t)count;
}

/* Without readers a write is EPIPE, for which libc raises SIGPIPE; one of at
 * most PIPE_BUF bytes is written whole or waits. */
static int64_t pipe_send(dolly_kernel_socket *end, const unsigned char *bytes, size_t size, int wait) {
  dolly_kernel_pipe *pipe = pipe_of(end);
  if (end->kind != &pipe_writer) return -EBADF;
  if (size == 0) return 0;
  if (pipe->ends[0].descriptors == 0) return -EPIPE;
  const size_t available = DOLLY_KERNEL_PIPE_CAPACITY - pipe->size;
  if (available == 0 || (size <= PIPE_BUF && available < size))
    return wait && !end->nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
  const size_t completed = size < available ? size : available;
  const size_t tail = (pipe->offset + pipe->size) % DOLLY_KERNEL_PIPE_CAPACITY;
  size_t first = DOLLY_KERNEL_PIPE_CAPACITY - tail;
  if (first > completed) first = completed;
  memcpy(pipe->bytes + tail, bytes, first);
  memcpy(pipe->bytes, bytes + first, completed - first);
  pipe->size += completed;
  wakeup_pending = 1;
  return (int64_t)completed;
}

static uint16_t pipe_poll(const dolly_kernel_socket *end, uint16_t requested) {
  const dolly_kernel_pipe *pipe = pipe_of(end);
  if (end->kind == &pipe_reader) {
    /* A hang-up is the reader's news that the writers went (POSIX). */
    return (pipe->size != 0 ? requested & DOLLY_PROCESS_POLL_READ : 0) |
        (pipe->ends[1].descriptors == 0 ? DOLLY_PROCESS_POLL_HANGUP : 0);
  }
  /* With no reader a write fails at once: an error, and no wait. */
  if (pipe->ends[0].descriptors == 0) return DOLLY_PROCESS_POLL_ERROR | (requested & DOLLY_PROCESS_POLL_WRITE);
  /* As pipe_send: with less room than PIPE_BUF a write may have to wait. */
  return DOLLY_KERNEL_PIPE_CAPACITY - pipe->size >= PIPE_BUF ? requested & DOLLY_PROCESS_POLL_WRITE : 0;
}

static size_t pipe_waiting(const dolly_kernel_socket *end) { return pipe_of(end)->size; }

static const dolly_kernel_socket_kind pipe_reader = {
    DOLLY_PROCESS_FILE_FIFO, DOLLY_PROCESS_FD_STATUS_READ, pipe_close, pipe_receive, pipe_send, pipe_poll, NULL, pipe_waiting};
static const dolly_kernel_socket_kind pipe_writer = {
    DOLLY_PROCESS_FILE_FIFO, DOLLY_PROCESS_FD_STATUS_WRITE, pipe_close, pipe_receive, pipe_send, pipe_poll, NULL, pipe_waiting};

int dolly_kernel_pipe_open(dolly_kernel_socket *ends[2]) {
  dolly_kernel_pipe *pipe = calloc(1, sizeof(*pipe));
  if (pipe == NULL) return -ENOMEM;
  pipe->ends[0] = (dolly_kernel_socket){&pipe_reader, 1, 0};
  pipe->ends[1] = (dolly_kernel_socket){&pipe_writer, 1, 0};
  ends[0] = &pipe->ends[0];
  ends[1] = &pipe->ends[1];
  return 0;
}

void dolly_kernel_socket_release(dolly_kernel_socket *socket) {
  wakeup_pending = 1;
  if (--socket->descriptors == 0) socket->kind->close(socket);
}

static int description_is_open(uint64_t description) {
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    for (size_t descriptor = 0; descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++descriptor) {
      if (process_table[index].fds[descriptor].description == description) return 1;
    }
  }
  return 0;
}

static int has_other_descriptor(const dolly_kernel_process *process, uint32_t closing,
                                const struct stat *file) {
  for (uint32_t descriptor = 0; descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++descriptor) {
    struct stat other;
    if (descriptor != closing && process->fds[descriptor].file >= 0 &&
        fstat(process->fds[descriptor].file, &other) == 0 &&
        other.st_dev == file->st_dev && other.st_ino == file->st_ino) return 1;
  }
  return 0;
}

/* POSIX: closing any descriptor of a file drops every byte-range lock the
 * process holds on that file. A descriptor a libc keeps for itself is not the
 * program's to close, so it leaves them while the process has another. A
 * description's lock goes with its last descriptor, in whichever process. */
static void release_descriptor_locks(dolly_kernel_process *process, uint32_t descriptor) {
  const uint64_t description = process->fds[descriptor].description;
  process->fds[descriptor].description = 0;
  struct stat file;
  if (lock_count == 0 || fstat(process->fds[descriptor].file, &file) != 0) return;
  const int description_closed = !description_is_open(description);
  const int keeps_ranges =
      (process->fds[descriptor].flags & DOLLY_PROCESS_FD_KEEP_LOCKS) != 0 &&
      has_other_descriptor(process, descriptor, &file);
  for (size_t index = lock_count; index-- > 0;) {
    const dolly_kernel_lock *held = &lock_table[index];
    if (held->pid == process->pid
            ? keeps_ranges || held->device != file.st_dev || held->inode != file.st_ino
            : held->description != description || !description_closed) continue;
    lock_table[index] = lock_table[--lock_count];
    wakeup_pending = 1;
  }
}

static void release_descriptor(dolly_kernel_process *process,
                               uint32_t descriptor) {
  if (descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT) return;
  if (process->fds[descriptor].directory != NULL) {
    closedir(process->fds[descriptor].directory);
    process->fds[descriptor].directory = NULL;
  }
  if (process->fds[descriptor].file >= 0) {
    release_descriptor_locks(process, descriptor);
    close(process->fds[descriptor].file);
    process->fds[descriptor].file = -1;
  }
  dolly_kernel_socket *socket = process->fds[descriptor].stream;
  if (socket != NULL) {
    process->fds[descriptor].stream = NULL;
    dolly_kernel_socket_release(socket);
  }
  process->fds[descriptor].flags = 0;
}

static void release_process_resources(dolly_kernel_process *process) {
  release_modules(process->pid, 0);
  for (size_t index = 0; index < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++index) {
    release_descriptor(process, (uint32_t)index);
  }
  dispose_program(&process->program);
  dispose_program(&process->staged);
  if (process->current_directory >= 0) close(process->current_directory);
  process->current_directory = -1;
}

static void dispose_process(dolly_kernel_process *process) {
  release_process_resources(process);
  memset(process, 0, sizeof(*process));
}

static int supported_signal(uint32_t signal_number) {
  return signal_number == 0 ||
      (signal_number < 32 && ((DOLLY_PROCESS_SIGNAL_MASK >> signal_number) & 1u));
}

/* Signals whose delivery does not end the process. */
static uint32_t notification_signals(const dolly_kernel_process *process) {
  return 1u << DOLLY_PROCESS_SIGCHLD | 1u << DOLLY_PROCESS_SIGWINCH |
      process->ignored_signals | process->handled_signals;
}

static int next_signal(const dolly_kernel_process *process) {
  return process->pending_signals ? __builtin_ctz(process->pending_signals) : 0;
}

/* Children outlive their parent, as on POSIX: one whose Worker has not
 * retired loses its parent and is reaped when it ends, as init reaps
 * orphans; one that has retired is waiting to be waited for, and goes with
 * the parent. */
static void mark_process_exited(dolly_kernel_process *process, int status,
                                int signal_number) {
  if (process->state == DOLLY_KERNEL_PROCESS_EXITED) return;
  const int pid = process->pid;
  /* A signal that ends a process passes to its descendants, as a signal to
   * its process group would: Dolly has no groups, so the command of slop -c
   * is the shell's child unless it is exec'd. Each answers it as it handles
   * it; one that has it already, as Ctrl-C gives it to the whole foreground
   * tree, is not given it twice. */
  if (signal_number != 0) {
    for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
      dolly_kernel_process *descendant = &process_table[index];
      if ((descendant->state == DOLLY_KERNEL_PROCESS_PENDING ||
           descendant->state == DOLLY_KERNEL_PROCESS_RUNNING) && descendant->pid != pid &&
          descendant->last_signal != signal_number && descent_depth(descendant->pid, pid) != 0)
        dolly_process_signal(descendant->pid, signal_number);
    }
  }
  process->grace_deadline = 0;
  process->interrupt_signals = 0;
  /* The terminal goes back up the tree, as a shell takes it back when a job
   * ends: an orphan that held it is in the background. */
  if (dolly_process_descends_from(foreground_pid, pid)) foreground_pid = pid;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *child = &process_table[index];
    if (child->state != DOLLY_KERNEL_PROCESS_FREE && child->parent_pid == pid &&
        !child->worker_retired) child->parent_pid = 0;
  }
  release_process_resources(process);
  process->status = status >= 0 && status <= 255 ? status : 126;
  process->exit_signal = signal_number;
  process->state = DOLLY_KERNEL_PROCESS_EXITED;
  /* What the terminal's owner left unread was typed for it. What is typed
   * from now on, while its Worker retires, is its successor's. */
  if (foreground_pid == pid) dolly_kernel_terminal_discard();
  refresh_foreground();
}

/* The kernel ends the process: its Workers are the host's to stop. */
static void terminate_process(dolly_kernel_process *process, int status, int signal_number) {
  if (process->state == DOLLY_KERNEL_PROCESS_EXITED) return;
  mark_process_exited(process, status, signal_number);
  process->terminate_pending = 1;
}

static void arm_grace(dolly_kernel_process *process, int signal_number) {
  if (process->grace_deadline != 0) return;
  process->grace_deadline = saturating_add(clock_nanoseconds(CLOCK_MONOTONIC),
                                           DOLLY_KERNEL_SIGNAL_GRACE_NANOSECONDS);
  process->grace_signal = signal_number;
}

/* What the page chose at boot (dolly_memory_configure): the kernel memory's ceiling; the address
 * limit of a process the host spawns, UINT64_MAX (none) unless the page sets one; the browser's
 * room for shared memories, where the page measured one (zero: not limited). */
uint64_t dolly_kernel_memory_maximum = DOLLY_KERNEL_MEMORY_MAXIMUM;
static uint64_t default_memory_limit = UINT64_MAX;
static uint64_t shared_memory_room;
/* The browser's logical processors, which sysconf and nproc count (/proc/memory). */
static uint32_t processors = 1;

int dolly_memory_configure(uint64_t kernel_maximum, uint64_t process_limit, uint64_t shared_room, uint32_t processor_count) {
  if (kernel_maximum == 0 || kernel_maximum % 65536 != 0 || kernel_maximum > DOLLY_KERNEL_MEMORY_MAXIMUM ||
      process_limit == 0 || processor_count == 0 || processor_count > 1024) return -EINVAL;
  processors = processor_count;
  dolly_kernel_memory_maximum = kernel_maximum;
  default_memory_limit = process_limit;
  shared_memory_room = shared_room;
  return 0;
}

/* `pid`'s address limit, the most its program's memory may have: INT64_MAX for none. */
int64_t dolly_process_memory_limit(int pid) {
  const dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  return process->memory_limit > (uint64_t)INT64_MAX ? INT64_MAX : (int64_t)process->memory_limit;
}

int dolly_process_memory_ceiling(int pid, uint64_t ceiling, int shared) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  process->memory_ceiling = ceiling;
  process->memory_shared = shared != 0;
  return 0;
}

static dolly_kernel_process *allocate_process(void) {
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    if (process->state != DOLLY_KERNEL_PROCESS_FREE) continue;
    memset(process, 0, sizeof(*process));
    process->current_directory = -1;
    for (size_t descriptor = 0; descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT;
         ++descriptor) {
      process->fds[descriptor].file = -1;
    }
    process->program = process->staged = no_program;
    process->pid = next_process_pid++;
    if (next_process_pid <= 0) next_process_pid = 100;
    process->state = DOLLY_KERNEL_PROCESS_PENDING;
    process->started = (time_t)(clock_nanoseconds(CLOCK_REALTIME) / 1000000000);
    return process;
  }
  return NULL;
}

/* Opens the program's file and reads its first bytes, enough for a Wasm
 * header or a #! line, as its image. */
static int open_image(dolly_kernel_program *program) {
  const int descriptor = open(program->path, O_RDONLY);
  if (descriptor < 0) return -errno;
  program->image_descriptor = descriptor;
  struct stat metadata;
  if (fstat(descriptor, &metadata) != 0) return -errno;
  /* POSIX: EACCES for a file that is not regular, as a directory. */
  if (!S_ISREG(metadata.st_mode)) return -EACCES;
  if (metadata.st_size < 8) return -ENOEXEC;
  const size_t head = metadata.st_size < DOLLY_KERNEL_SHEBANG_LIMIT
      ? (size_t)metadata.st_size : DOLLY_KERNEL_SHEBANG_LIMIT;
  program->image = malloc(head);
  if (program->image == NULL) return -ENOMEM;
  if (dolly_fs_read_exact(descriptor, program->image, head) != 0) return -errno;
  program->image_size = head;
  return 0;
}

static int redirect_shebang(dolly_kernel_program *program) {
  if (program->image_size < 4 || program->image[0] != '#' ||
      program->image[1] != '!') return -ENOEXEC;
  const size_t limit = program->image_size < DOLLY_KERNEL_SHEBANG_LIMIT
      ? program->image_size : DOLLY_KERNEL_SHEBANG_LIMIT;
  const unsigned char *line_end = memchr(program->image + 2, '\n', limit - 2);
  if (line_end == NULL) return -ENOEXEC;
  const unsigned char *cursor = program->image + 2;
  while (cursor != line_end && (*cursor == ' ' || *cursor == '\t')) ++cursor;
  const unsigned char *interpreter = cursor;
  while (cursor != line_end && *cursor != ' ' && *cursor != '\t' &&
         *cursor != '\r' && *cursor != '\0') ++cursor;
  const size_t interpreter_size = (size_t)(cursor - interpreter);
  if (interpreter_size == 0 || interpreter[0] != '/' ||
      (cursor != line_end && *cursor == '\0')) return -ENOEXEC;
  while (cursor != line_end && (*cursor == ' ' || *cursor == '\t')) ++cursor;
  const unsigned char *optional = cursor;
  while (line_end != optional &&
         (line_end[-1] == ' ' || line_end[-1] == '\t' ||
          line_end[-1] == '\r')) --line_end;
  if (memchr(optional, '\0', (size_t)(line_end - optional)) != NULL) {
    return -ENOEXEC;
  }
  const size_t optional_size = (size_t)(line_end - optional);
  if (program->argument_count > UINT32_MAX - 1u - (optional_size != 0)) {
    return -E2BIG;
  }
  const uint32_t replacement_count =
      program->argument_count + 1u + (optional_size != 0);
  char **replacement = calloc((size_t)replacement_count + 1,
                              sizeof(*replacement));
  char *replacement_path = copy_bytes_string(interpreter, interpreter_size);
  uint32_t populated = 0;
  if (replacement == NULL || replacement_path == NULL) {
    free(replacement);
    free(replacement_path);
    return -ENOMEM;
  }
  replacement[populated++] = strdup(replacement_path);
  if (optional_size != 0) {
    replacement[populated++] = copy_bytes_string(optional, optional_size);
  }
  replacement[populated++] = strdup(program->path);
  for (uint32_t index = 1;
       index < program->argument_count && populated < replacement_count;
       ++index) {
    replacement[populated++] = strdup(program->arguments[index]);
  }
  for (uint32_t index = 0; index < populated; ++index) {
    if (replacement[index] == NULL) {
      dispose_vector(&replacement, &populated);
      free(replacement_path);
      return -ENOMEM;
    }
  }
  if (populated != replacement_count) {
    dispose_vector(&replacement, &populated);
    free(replacement_path);
    return -EIO;
  }
  dispose_vector(&program->arguments, &program->argument_count);
  program->arguments = replacement;
  program->argument_count = replacement_count;
  free(program->path);
  program->path = replacement_path;
  free(program->image);
  program->image = NULL;
  program->image_size = 0;
  return 0;
}

static int read_image(dolly_kernel_program *program) {
  static const unsigned char wasm_header[8] = {
      0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
  };
  for (unsigned depth = 0; depth <= DOLLY_KERNEL_SHEBANG_DEPTH; ++depth) {
    const int loaded = open_image(program);
    if (loaded != 0) return loaded;
    if (memcmp(program->image, wasm_header, sizeof(wasm_header)) == 0) {
      char *canonical = realpath(program->path, NULL);
      if (canonical == NULL) return -errno;
      free(program->path);
      program->path = canonical;
      free(program->image);
      program->image = NULL;
      program->image_size = 0;
      return 0;
    }
    if (depth == DOLLY_KERNEL_SHEBANG_DEPTH) return -ELOOP;
    close(program->image_descriptor);
    program->image_descriptor = -1;
    const int redirected = redirect_shebang(program);
    if (redirected != 0) return redirected;
  }
  return -ELOOP;
}

static int copy_string_vector(const unsigned char *bytes, size_t size,
                              uint32_t count, char ***output) {
  if ((count == 0) != (size == 0)) return -EINVAL;
  char **vector = calloc((size_t)count + 1, sizeof(*vector));
  if (vector == NULL) return -ENOMEM;
  size_t offset = 0;
  for (uint32_t index = 0; index < count; ++index) {
    if (offset >= size) {
      dispose_vector(&vector, &index);
      return -EINVAL;
    }
    const unsigned char *terminator = memchr(bytes + offset, 0, size - offset);
    if (terminator == NULL) {
      dispose_vector(&vector, &index);
      return -EINVAL;
    }
    const size_t length = (size_t)(terminator - (bytes + offset));
    vector[index] = malloc(length + 1);
    if (vector[index] == NULL) {
      uint32_t populated = index;
      dispose_vector(&vector, &populated);
      return -ENOMEM;
    }
    memcpy(vector[index], bytes + offset, length + 1);
    offset += length + 1;
  }
  if (offset != size) {
    uint32_t populated = count;
    dispose_vector(&vector, &populated);
    return -EINVAL;
  }
  *output = vector;
  return 0;
}

static int copy_current_environment(dolly_kernel_process *process) {
  uint32_t count = 0;
  while (environ != NULL && environ[count] != NULL) {
    if (count == UINT32_MAX) return -E2BIG;
    ++count;
  }
  process->program.environment = calloc((size_t)count + 1,
                                        sizeof(*process->program.environment));
  if (process->program.environment == NULL) return -ENOMEM;
  for (uint32_t index = 0; index < count; ++index) {
    process->program.environment[index] = strdup(environ[index]);
    if (process->program.environment[index] == NULL) {
      process->program.environment_count = index;
      return -ENOMEM;
    }
  }
  process->program.environment_count = count;
  return 0;
}

static void place_stream(dolly_kernel_process *process, dolly_kernel_socket *socket, uint32_t target) {
  ++socket->descriptors;
  release_descriptor(process, target);
  process->fds[target].stream = socket;
}

/* A root process, which has no parent, maps the boot terminal (kernel/dolly.c)
 * from the host's descriptors 0, 1 and 2. */
static int copy_descriptor(dolly_kernel_process *process,
                            const dolly_kernel_process *parent,
                            uint32_t source, uint32_t target) {
  if (target >= DOLLY_KERNEL_DESCRIPTOR_LIMIT ||
      (parent != NULL ? !descriptor_is_open(parent, source) : source > STDERR_FILENO)) return -EBADF;
  dolly_kernel_socket *socket = parent != NULL ? parent->fds[source].stream : dolly_kernel_boot_terminal();
  if (parent == NULL && socket == NULL) return -ENOMEM;
  if (socket != NULL) {
    place_stream(process, socket, target);
    return 0;
  }
  const int duplicate = dup(parent->fds[source].file);
  if (duplicate < 0) return -errno;
  release_descriptor(process, target);
  process->fds[target].file = duplicate;
  process->fds[target].description = parent->fds[source].description;
  return 0;
}

/* The kernel's /dev/stdin, /dev/stdout and /dev/stderr name the opening process's
 * own descriptors 0-2, never the kernel's bootstrap streams. Identity rather
 * than path comparison also covers links and relative paths. */
static int standard_stream(int kernel_fd) {
  static const char *const paths[] = {"/dev/stdin", "/dev/stdout", "/dev/stderr"};
  struct stat opened, standard;
  if (fstat(kernel_fd, &opened) != 0 || !S_ISCHR(opened.st_mode)) return -1;
  for (int stream = 0; stream < 3; ++stream) {
    if (stat(paths[stream], &standard) == 0 && standard.st_dev == opened.st_dev &&
        standard.st_ino == opened.st_ino) return stream;
  }
  return -1;
}

/* /dev/tty names the terminal a process stands on (terminal_stream), or the
 * boot terminal: there are no sessions. */
static int controlling_terminal(int kernel_fd) {
  struct stat opened, terminal;
  return fstat(kernel_fd, &opened) == 0 && stat("/dev/tty", &terminal) == 0 &&
      terminal.st_dev == opened.st_dev &&
      terminal.st_ino == opened.st_ino;
}

/* The program the supervisor prepares for a process: the one it was spawned
 * with until it starts, then the one EXEC read. */
static dolly_kernel_program *program_to_launch(dolly_kernel_process *process) {
  if (process == NULL) return NULL;
  if (process->state == DOLLY_KERNEL_PROCESS_PENDING) return &process->program;
  return process->state == DOLLY_KERNEL_PROCESS_RUNNING && process->staged.path != NULL
      ? &process->staged : NULL;
}

/* What the supervisor says about that executable is for whoever reads the
 * process's complaints: it goes to the process's descriptor 2 where that is
 * a terminal (whether it is taken). Never into a file or a pipe, and not onto
 * the display from a process that is not on it: a program that draws the
 * display (tmux) does not know of the lines. */
bool dolly_kernel_launch_diagnostic(int pid, const unsigned char *bytes, size_t size) {
  dolly_kernel_process *process = find_process(pid);
  if (program_to_launch(process) == NULL) return false;
  dolly_kernel_socket *stream = process->fds[STDERR_FILENO].stream;
  const dolly_process_terminal_request request = {DOLLY_PROCESS_TERMINAL_ISATTY, 0, 0, 0, 0};
  dolly_process_terminal_response response = {0};
  if (stream == NULL || stream->kind->terminal == NULL ||
      stream->kind->terminal(stream, &request, &response) != 0 || response.value != 1) return false;
  /* A terminal that takes no more loses the line. */
  (void)stream->kind->send(stream, bytes, size, 0);
  return true;
}

/* The terminal a process stands on: the first of its descriptors 0, 1 and 2
 * that is a terminal stream, or -1. */
static int terminal_stream(const dolly_kernel_process *process) {
  const dolly_process_terminal_request request = {DOLLY_PROCESS_TERMINAL_ISATTY, 0, 0, 0, 0};
  for (int descriptor = 0; descriptor <= STDERR_FILENO; ++descriptor) {
    dolly_kernel_socket *stream = process->fds[descriptor].stream;
    dolly_process_terminal_response response = {0};
    if (stream != NULL && stream->kind->terminal != NULL &&
        stream->kind->terminal(stream, &request, &response) == 0 && response.value == 1) return descriptor;
  }
  return -1;
}

static int configure_descriptors(dolly_kernel_process *process,
                                 const dolly_kernel_process *parent,
                                 const dolly_process_spawn_request *request,
                                 const unsigned char *mapping_bytes) {
  unsigned char mapped[DOLLY_KERNEL_DESCRIPTOR_LIMIT] = {0};
  const uint32_t limit = request->descriptor_inheritance == DOLLY_PROCESS_INHERIT_FDS_ALL
      ? DOLLY_KERNEL_DESCRIPTOR_LIMIT
      : request->descriptor_inheritance == DOLLY_PROCESS_INHERIT_FDS_STDIO ? 3 : 0;
  if (limit != 0 && parent == NULL) return -EINVAL;
  for (uint32_t index = 0; index < request->mapping_count; ++index) {
    dolly_process_fd_mapping mapping;
    memcpy(&mapping, mapping_bytes + index * sizeof(mapping), sizeof(mapping));
    const int closed = mapping.source_descriptor == DOLLY_PROCESS_FD_MAPPING_CLOSED;
    if (mapping.target_descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT ||
        (!closed && mapping.source_descriptor > INT_MAX)) return -EBADF;
    if (mapped[mapping.target_descriptor]) return -EINVAL;
    mapped[mapping.target_descriptor] = 1;
    if (closed) continue;
    if (parent != NULL ? !descriptor_is_open(parent, mapping.source_descriptor)
                       : mapping.source_descriptor > STDERR_FILENO) return -EBADF;
  }
  for (uint32_t index = 0; index < request->mapping_count; ++index) {
    dolly_process_fd_mapping mapping;
    memcpy(&mapping, mapping_bytes + index * sizeof(mapping), sizeof(mapping));
    if (mapping.source_descriptor == DOLLY_PROCESS_FD_MAPPING_CLOSED) continue;
    const int result = copy_descriptor(process, parent,
        mapping.source_descriptor, mapping.target_descriptor);
    if (result != 0) return result;
  }
  for (uint32_t descriptor = 0; descriptor < limit; ++descriptor) {
    if (mapped[descriptor] || !descriptor_is_open(parent, descriptor) ||
        (parent->fds[descriptor].flags & DOLLY_PROCESS_FD_CLOEXEC)) continue;
    const int result = copy_descriptor(process, parent, descriptor, descriptor);
    if (result != 0) return result;
  }
  return 0;
}

/* A spawn deadline is absent (UINT64_MAX) or at most one day away. */
static int valid_spawn_deadline(uint64_t deadline) {
  const uint64_t now = clock_nanoseconds(CLOCK_MONOTONIC);
  return deadline == UINT64_MAX || deadline <= now ||
      deadline - now <= DOLLY_KERNEL_SPAWN_DEADLINE_LIMIT;
}

static int spawn_packet(int parent_pid, size_t size) {
  if (size < sizeof(dolly_process_spawn_request) ||
      size > DOLLY_PROCESS_PACKET_LIMIT) return -EINVAL;
  dolly_process_spawn_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.cwd_size > PATH_MAX || request.argument_count == 0 ||
      request.path_size == 0 || request.path_size > PATH_MAX ||
      request.reserved != 0 ||
      request.descriptor_inheritance > DOLLY_PROCESS_INHERIT_FDS_ALL ||
      request.mapping_count > DOLLY_KERNEL_DESCRIPTOR_LIMIT ||
      (request.flags & ~(DOLLY_PROCESS_SPAWN_INHERIT_ENVIRONMENT |
                        DOLLY_PROCESS_SPAWN_FOREGROUND |
                        DOLLY_PROCESS_SPAWN_INTERACTIVE |
                        DOLLY_PROCESS_SPAWN_SESSION)) != 0 ||
      ((request.flags & DOLLY_PROCESS_SPAWN_INTERACTIVE) != 0 &&
       (request.flags & DOLLY_PROCESS_SPAWN_FOREGROUND) == 0) ||
      ((request.flags & DOLLY_PROCESS_SPAWN_SESSION) != 0 &&
       (request.flags & DOLLY_PROCESS_SPAWN_FOREGROUND) != 0) ||
      request.argument_bytes > SIZE_MAX || request.environment_bytes > SIZE_MAX ||
      !valid_spawn_deadline(request.deadline_nanoseconds) ||
      request.signals.pending_signals != 0 || request.signals.reserved != 0 ||
      ((request.signals.blocked_signals | request.signals.ignored_signals) & 1u) != 0) {
    return -EINVAL;
  }
  const size_t path_size = request.path_size;
  const size_t argument_bytes = (size_t)request.argument_bytes;
  const size_t environment_bytes = (size_t)request.environment_bytes;
  const size_t mapping_bytes = request.mapping_count * sizeof(dolly_process_fd_mapping);
  if (path_size > size - sizeof(request) ||
      argument_bytes > size - sizeof(request) - path_size ||
      environment_bytes > size - sizeof(request) - path_size - argument_bytes ||
      request.cwd_size > size - sizeof(request) - path_size - argument_bytes - environment_bytes ||
      mapping_bytes != size - sizeof(request) - path_size - argument_bytes - environment_bytes - request.cwd_size) {
    return -EINVAL;
  }
  const unsigned char *cursor = process_mailbox + sizeof(request);
  if (memchr(cursor, 0, path_size) != NULL || cursor[0] != '/') return -EINVAL;
  if ((request.flags & DOLLY_PROCESS_SPAWN_FOREGROUND) != 0 &&
      !in_foreground(parent_pid)) return -EBUSY;

  dolly_kernel_process *process = allocate_process();
  if (process == NULL) return -EAGAIN;
  process->parent_pid = parent_pid;
  process->host_waits = parent_pid == 0;
  process->spawn_flags = request.flags;
  process->deadline_nanoseconds = request.deadline_nanoseconds;
  process->start_signals = request.signals;
  process->ignored_signals = request.signals.ignored_signals;
  dolly_kernel_process *parent = parent_pid == 0 ? NULL : find_process(parent_pid);
  process->memory_limit = parent == NULL ? default_memory_limit : parent->memory_limit;
  int result = 0;
  if (parent_pid != 0 && parent == NULL) result = -ESRCH;
  if (result == 0) {
    if (request.cwd_size != 0) {
      const unsigned char *cwd = process_mailbox + size - mapping_bytes - request.cwd_size;
      char directory[PATH_MAX + 1];
      if (cwd[0] != '/' || memchr(cwd, 0, request.cwd_size) != NULL) result = -EINVAL;
      else {
        memcpy(directory, cwd, request.cwd_size);
        directory[request.cwd_size] = 0;
        process->current_directory = open(directory, O_RDONLY | O_DIRECTORY);
      }
    } else if (parent != NULL) {
      process->current_directory = dup(parent->current_directory);
    } else {
      process->current_directory = open(".", O_RDONLY | O_DIRECTORY);
    }
    if (result == 0 && process->current_directory < 0) result = -errno;
  }
  process->program.path = malloc(path_size + 1);
  if (process->program.path == NULL && result == 0) result = -ENOMEM;
  if (result == 0) {
    memcpy(process->program.path, cursor, path_size);
    process->program.path[path_size] = 0;
    cursor += path_size;
    result = copy_string_vector(cursor, argument_bytes,
                                request.argument_count, &process->program.arguments);
    if (result == 0) process->program.argument_count = request.argument_count;
    cursor += argument_bytes;
  }
  if (result == 0 &&
      (request.flags & DOLLY_PROCESS_SPAWN_INHERIT_ENVIRONMENT) != 0) {
    if (request.environment_count != 0 || environment_bytes != 0) {
      result = -EINVAL;
    } else if (parent_pid == 0) {
      result = copy_current_environment(process);
    } else {
      if (parent == NULL) result = -ESRCH;
      else {
        process->program.environment = calloc((size_t)parent->program.environment_count + 1,
                                              sizeof(*process->program.environment));
        if (process->program.environment == NULL) result = -ENOMEM;
        for (uint32_t index = 0;
             result == 0 && index < parent->program.environment_count; ++index) {
          process->program.environment[index] = strdup(parent->program.environment[index]);
          if (process->program.environment[index] == NULL) result = -ENOMEM;
          else process->program.environment_count++;
        }
      }
    }
  } else if (result == 0) {
    result = copy_string_vector(cursor, environment_bytes,
                                request.environment_count,
                                &process->program.environment);
    if (result == 0) process->program.environment_count = request.environment_count;
  }
  if (result == 0) result = configure_descriptors(
      process, parent, &request, process_mailbox + size - mapping_bytes);
  if (result == 0) result = read_image(&process->program);
  if (result != 0) {
    dispose_process(process);
    return result;
  }
  if ((request.flags & DOLLY_PROCESS_SPAWN_FOREGROUND) != 0) {
    foreground_pid = process->pid;
  }
  refresh_foreground();
  return process->pid;
}

static int64_t respond(const void *response, size_t size) {
  memcpy(process_mailbox, response, size);
  return (int64_t)size;
}

/* Reads the program EXEC names into the record beside the running one. The
 * supervisor then compiles and admits it, and the kernel switches to it only
 * when told (dolly_process_exec_commit): until then the old program runs on. */
static int64_t exec_packet(dolly_kernel_process *process, size_t size, uintptr_t capacity) {
  if (size == 0) {
    if (capacity < sizeof(process->start_signals)) return -EINVAL;
    return respond(&process->start_signals, sizeof(process->start_signals));
  }
  dolly_process_exec_request request;
  if (size < sizeof(request) || capacity != 0) return -EINVAL;
  memcpy(&request, process_mailbox, sizeof(request));
  const uint32_t no_signal = 1u;
  if (request.argument_count == 0 || request.path_size == 0 || request.path_size > PATH_MAX ||
      request.path_size > size - sizeof(request) ||
      request.reserved != 0 || request.signals.reserved != 0 ||
      ((request.signals.blocked_signals | request.signals.ignored_signals |
        request.signals.pending_signals) & no_signal) != 0 ||
      request.argument_bytes > size - sizeof(request) - request.path_size ||
      request.environment_bytes != size - sizeof(request) - request.path_size - request.argument_bytes)
    return -EINVAL;
  const unsigned char *path = process_mailbox + sizeof(request);
  const unsigned char *arguments = path + request.path_size;
  if (memchr(path, 0, request.path_size) != NULL || path[0] != '/') return -EINVAL;
  if (process->staged.path != NULL) return -EBUSY;
  dolly_kernel_program program = no_program;
  program.path = copy_bytes_string(path, request.path_size);
  int result = program.path == NULL ? -ENOMEM
      : copy_string_vector(arguments, (size_t)request.argument_bytes,
                           request.argument_count, &program.arguments);
  if (result == 0) {
    program.argument_count = request.argument_count;
    result = copy_string_vector(arguments + request.argument_bytes, (size_t)request.environment_bytes,
                                request.environment_count, &program.environment);
  }
  if (result == 0) {
    program.environment_count = request.environment_count;
    result = read_image(&program);
  }
  if (result != 0) {
    dispose_program(&program);
    return result;
  }
  process->staged = program;
  process->staged_signals = request.signals;
  return 0;
}

static int64_t vector_sizes(char **vector, uint32_t count,
                            uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_vector_sizes)) return -ENOBUFS;
  uint64_t bytes = 0;
  for (uint32_t index = 0; index < count; ++index) {
    size_t length = strlen(vector[index]) + 1;
    if (bytes > UINT64_MAX - length) return -EOVERFLOW;
    bytes += length;
  }
  dolly_process_vector_sizes response = {count, 0, bytes};
  return respond(&response, sizeof(response));
}

static int64_t vector_bytes(char **vector, uint32_t count,
                            uintptr_t response_capacity) {
  size_t offset = 0;
  for (uint32_t index = 0; index < count; ++index) {
    const size_t length = strlen(vector[index]) + 1;
    if (length > response_capacity - offset) return -ENOBUFS;
    memcpy(process_mailbox + offset, vector[index], length);
    offset += length;
  }
  return (int64_t)offset;
}

static int descriptor_for(dolly_kernel_process *process, uint32_t descriptor) {
  if (!descriptor_is_open(process, descriptor)) return -EBADF;
  if (process->fds[descriptor].file < 0) return -ESPIPE;
  return process->fds[descriptor].file;
}

/* Decodes a dolly_process_fd_request that names an open descriptor. */
static int decode_fd_request(const dolly_kernel_process *process,
                             uintptr_t request_size, uint32_t *descriptor) {
  dolly_process_fd_request request;
  if (request_size != sizeof(request)) return -EINVAL;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0) return -EINVAL;
  if (!descriptor_is_open(process, request.descriptor)) return -EBADF;
  *descriptor = request.descriptor;
  return 0;
}

static int unused_descriptor(const dolly_kernel_process *process, uint32_t minimum) {
  for (uint32_t descriptor = minimum;
       descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++descriptor) {
    if (!descriptor_is_open(process, descriptor)) return (int)descriptor;
  }
  return -EMFILE;
}

/* COUNT streams on the lowest free descriptors, all or none (EMFILE). */
static int place_streams(dolly_kernel_process *process, dolly_kernel_socket *const *sockets,
                         uint32_t count, unsigned char flags, uint32_t *descriptors) {
  int descriptor = -1;
  for (uint32_t index = 0; index < count; ++index) {
    descriptor = unused_descriptor(process, (uint32_t)(descriptor + 1));
    if (descriptor < 0) return descriptor;
    descriptors[index] = (uint32_t)descriptor;
  }
  for (uint32_t index = 0; index < count; ++index) {
    process->fds[descriptors[index]].stream = sockets[index];
    process->fds[descriptors[index]].flags = flags;
    ++sockets[index]->descriptors;
  }
  return 0;
}

/* The process that has not exited with the lowest PID above `after`. */
static const dolly_kernel_process *next_live_process(int after) {
  const dolly_kernel_process *next = NULL;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    const dolly_kernel_process *process = &process_table[index];
    if ((process->state == DOLLY_KERNEL_PROCESS_PENDING ||
         process->state == DOLLY_KERNEL_PROCESS_RUNNING) && process->pid > after &&
        (next == NULL || process->pid < next->pid)) next = process;
  }
  return next;
}

/* /proc/processes is an empty file, so that ls and stat find it; each open of
 * it, by any path, gets the table as it is then, in a pipe without a writer.
 * A line is "PID PARENT STATE ARGUMENTS" for a process that has not exited
 * ("starting", "running", or "waiting" in a call that waits), cut so that the lines of every process fit the pipe. */
static int process_list_file(int kernel_fd) {
  struct stat opened, list;
  return fstat(kernel_fd, &opened) == 0 && stat("/proc/processes", &list) == 0 &&
      list.st_dev == opened.st_dev && list.st_ino == opened.st_ino;
}

static int64_t open_process_list(dolly_kernel_process *reader, uint32_t flags) {
  enum { line_limit = 1024 };
  _Static_assert(line_limit * DOLLY_KERNEL_PROCESS_LIMIT <= DOLLY_KERNEL_PIPE_CAPACITY,
                 "every process's line fits the pipe");
  if ((flags & ~(DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_NOFOLLOW |
                 DOLLY_PROCESS_OPEN_CLOEXEC)) != 0) return -EACCES;
  dolly_kernel_socket *ends[2];
  const int made = dolly_kernel_pipe_open(ends);
  if (made != 0) return made;
  dolly_kernel_pipe *list = pipe_of(ends[0]);
  uint32_t descriptor;
  const int placed = place_streams(reader, ends, 1,
      (flags & DOLLY_PROCESS_OPEN_CLOEXEC) ? DOLLY_PROCESS_FD_CLOEXEC : 0, &descriptor);
  for (const dolly_kernel_process *process = placed != 0 ? NULL : next_live_process(0); process != NULL;
       process = next_live_process(process->pid)) {
    char *line = (char *)list->bytes + list->size;
    size_t length = (size_t)snprintf(line, line_limit, "%d %d %s", process->pid, process->parent_pid,
        process->state != DOLLY_KERNEL_PROCESS_RUNNING ? "starting" : process->waiting ? "waiting" : "running");
    for (uint32_t argument = 0; argument < process->program.argument_count; ++argument) {
      if (length < line_limit - 1) line[length++] = ' ';
      for (const char *byte = process->program.arguments[argument];
           *byte != 0 && length < line_limit - 1; ++byte) {
        /* A control byte would end the line or steer the terminal that prints it. */
        line[length++] = (unsigned char)*byte < ' ' || *byte == 0x7f ? '?' : *byte;
      }
    }
    line[length++] = '\n';
    list->size += length;
  }
  /* No writer: the reader reads the list to its end. */
  dolly_kernel_socket_release(ends[1]);
  dolly_kernel_socket_release(ends[0]);
  if (placed != 0) return placed;
  const dolly_process_path_open_response response = {descriptor, 0};
  return respond(&response, sizeof(response));
}

/* The memory programs may commit before a spawn waits for one to end, as the
 * supervisor tells it (dolly_process_memory of pid 0). */
static uint64_t memory_budget;

int dolly_process_memory(int pid, uint64_t bytes) {
  if (pid == 0) {
    memory_budget = bytes;
    return 0;
  }
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  process->memory_bytes = bytes;
  return 0;
}

/* /proc/memory, as /proc/processes: an empty file whose every open gets, in a
 * pipe without a writer, the memory as it is then. "budget BYTES", the
 * programs' budget; "kernel BYTES MAXIMUM", the kernel's memory in use and the
 * most it may have; "shared ROOM RESERVED", the browser's room for shared
 * memories (zero where it is not limited) and what the kernel's and the shared
 * programs' ceilings reserve of it; "limit BYTES", the address limit a process
 * the host spawns starts with (UINT64_MAX: none); "files BYTES", what the files'
 * contents take of the kernel's; "processors COUNT", the browser's; then a line "PID BYTES CEILING KIND STARTED"
 * for each process that has not exited: its memory in use, the most it may have,
 * "shared" (reserved at once) or "unshared" (grown as used), and when it was
 * spawned, in seconds since the epoch. */
static int memory_file(int kernel_fd) {
  struct stat opened, list;
  return fstat(kernel_fd, &opened) == 0 && stat("/proc/memory", &list) == 0 &&
      list.st_dev == opened.st_dev && list.st_ino == opened.st_ino;
}

/* The kernel memory in use: below the break, what malloc has handed out. */
static uint64_t kernel_memory_used(void) { return *dolly_kernel_heap_break() - dolly_kernel_malloc_free(); }

static int64_t open_memory_list(dolly_kernel_process *reader, uint32_t flags) {
  enum { line_limit = 96 };
  _Static_assert(line_limit * (DOLLY_KERNEL_PROCESS_LIMIT + 6) <= DOLLY_KERNEL_PIPE_CAPACITY,
                 "every line fits the pipe");
  if ((flags & ~(DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_NOFOLLOW |
                 DOLLY_PROCESS_OPEN_CLOEXEC)) != 0) return -EACCES;
  dolly_kernel_socket *ends[2];
  const int made = dolly_kernel_pipe_open(ends);
  if (made != 0) return made;
  dolly_kernel_pipe *list = pipe_of(ends[0]);
  uint32_t descriptor;
  const int placed = place_streams(reader, ends, 1,
      (flags & DOLLY_PROCESS_OPEN_CLOEXEC) ? DOLLY_PROCESS_FD_CLOEXEC : 0, &descriptor);
  if (placed == 0) {
    char *lines = (char *)list->bytes;
    size_t length = (size_t)snprintf(lines, line_limit, "budget %llu\n",
                                     (unsigned long long)memory_budget);
    length += (size_t)snprintf(lines + length, line_limit, "kernel %llu %llu\n",
        (unsigned long long)kernel_memory_used(), (unsigned long long)dolly_kernel_memory_maximum);
    uint64_t reserved = dolly_kernel_memory_maximum;
    for (const dolly_kernel_process *process = next_live_process(0); process != NULL;
         process = next_live_process(process->pid)) {
      if (process->memory_shared) reserved += process->memory_ceiling;
    }
    length += (size_t)snprintf(lines + length, line_limit, "shared %llu %llu\n",
                               (unsigned long long)shared_memory_room, (unsigned long long)reserved);
    length += (size_t)snprintf(lines + length, line_limit, "limit %llu\n",
                               (unsigned long long)default_memory_limit);
    length += (size_t)snprintf(lines + length, line_limit, "files %llu\n",
                               (unsigned long long)dolly_kernel_file_bytes());
    length += (size_t)snprintf(lines + length, line_limit, "processors %u\n", processors);
    for (const dolly_kernel_process *process = next_live_process(0); process != NULL;
         process = next_live_process(process->pid)) {
      length += (size_t)snprintf(lines + length, line_limit, "%d %llu %llu %s %lld\n", process->pid,
                                 (unsigned long long)process->memory_bytes,
                                 (unsigned long long)process->memory_ceiling,
                                 process->memory_shared ? "shared" : "unshared", (long long)process->started);
    }
    list->size = length;
  }
  /* No writer: the reader reads the list to its end. */
  dolly_kernel_socket_release(ends[1]);
  dolly_kernel_socket_release(ends[0]);
  if (placed != 0) return placed;
  const dolly_process_path_open_response response = {descriptor, 0};
  return respond(&response, sizeof(response));
}

static int path_from_packet(dolly_kernel_process *process,
                            uint32_t directory_descriptor,
                            const unsigned char *bytes, uint32_t size,
                            char **path_out, int *directory_out) {
  if (size == 0 || size > PATH_MAX || memchr(bytes, 0, size) != NULL) {
    return -EINVAL;
  }
  int directory = AT_FDCWD;
  if (bytes[0] != '/') {
    directory = directory_descriptor == UINT32_MAX
        ? process->current_directory : descriptor_for(process, directory_descriptor);
    if (directory < 0) return directory;
  }
  char *path = malloc((size_t)size + 1);
  if (path == NULL) return -ENOMEM;
  memcpy(path, bytes, size);
  path[size] = 0;
  *path_out = path;
  *directory_out = directory;
  return 0;
}

static int directory_path(int descriptor, char *buffer, size_t capacity) {
  const int saved = open(".", O_RDONLY | O_DIRECTORY);
  if (saved < 0) return -errno;
  // Kernel dispatch is serial; restore its cwd before returning to the broker.
  int result = fchdir(descriptor) == 0 ? 0 : -errno;
  if (result == 0 && getcwd(buffer, capacity) == NULL) result = -errno;
  if (fchdir(saved) != 0) result = -errno;
  close(saved);
  return result;
}

/* The links the kernel answers readlink of itself: /proc/self/exe, the
 * caller's executable, and /proc/PID/cwd, the directory a process that has
 * not exited stands in. 1 for any other path. */
static int kernel_link(const dolly_kernel_process *caller, const char *path,
                       char *target, size_t capacity) {
  if (strcmp(path, "/proc/self/exe") == 0) {
    snprintf(target, capacity, "%s", caller->program.path);
    return 0;
  }
  if (strncmp(path, "/proc/", 6) != 0 || path[6] < '1' || path[6] > '9') return 1;
  char *end = NULL;
  const long pid = strtol(path + 6, &end, 10);
  if (strcmp(end, "/cwd") != 0 || pid > INT_MAX) return 1;
  const dolly_kernel_process *process = find_process((int)pid);
  if (process == NULL || process->state == DOLLY_KERNEL_PROCESS_EXITED) return -ENOENT;
  return directory_path(process->current_directory, target, capacity);
}

static int decode_path_request(dolly_kernel_process *process,
                               uintptr_t request_size, uint32_t allowed_flags,
                               dolly_process_path_request *request,
                               char **path, int *directory) {
  if (request_size < sizeof(*request)) return -EINVAL;
  memcpy(request, process_mailbox, sizeof(*request));
  if (request->reserved != 0 ||
      request->path_size != request_size - sizeof(*request)) return -EINVAL;
  int result = path_from_packet(process, request->directory_descriptor,
                                process_mailbox + sizeof(*request),
                                request->path_size, path, directory);
  if (result == 0 && (request->flags & ~allowed_flags) != 0) {
    free(*path);
    *path = NULL;
    result = -EINVAL;
  }
  return result;
}

static int decode_two_path_request(uintptr_t request_size,
                                   dolly_process_two_path_request *request) {
  if (request_size < sizeof(*request)) return -EINVAL;
  memcpy(request, process_mailbox, sizeof(*request));
  const uintptr_t paths_size = request_size - sizeof(*request);
  if (request->old_path_size == 0 || request->new_path_size == 0 ||
      request->old_path_size > paths_size ||
      request->new_path_size != paths_size - request->old_path_size) return -EINVAL;
  return 0;
}

int64_t dolly_kernel_request_path(int pid, uintptr_t request_size,
                                  char *path, size_t capacity) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  dolly_process_path_request request;
  char *requested = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, 0, &request,
                                   &requested, &directory);
  if (result == 0 && directory == AT_FDCWD) {
    if (strlen(requested) >= capacity) result = -ENAMETOOLONG;
    else strcpy(path, requested);
  } else if (result == 0) {
    result = directory_path(directory, path, capacity);
    const size_t prefix = result == 0 ? strlen(path) : 0, length = strlen(requested);
    if (result == 0 && prefix + 1 + length >= capacity) result = -ENAMETOOLONG;
    else if (result == 0) {
      path[prefix] = '/';
      memcpy(path + prefix + 1, requested, length + 1);
    }
  }
  free(requested);
  return result;
}

static uint32_t stable_file_type(mode_t mode) {
  if (dolly_kernel_socket_node(mode)) return DOLLY_PROCESS_FILE_SOCKET;
  if (S_ISREG(mode)) return DOLLY_PROCESS_FILE_REGULAR;
  if (S_ISDIR(mode)) return DOLLY_PROCESS_FILE_DIRECTORY;
  if (S_ISLNK(mode)) return DOLLY_PROCESS_FILE_SYMBOLIC_LINK;
  if (S_ISCHR(mode)) return DOLLY_PROCESS_FILE_CHARACTER_DEVICE;
  if (S_ISBLK(mode)) return DOLLY_PROCESS_FILE_BLOCK_DEVICE;
  if (S_ISFIFO(mode)) return DOLLY_PROCESS_FILE_FIFO;
  if (S_ISSOCK(mode)) return DOLLY_PROCESS_FILE_SOCKET;
  return DOLLY_PROCESS_FILE_UNKNOWN;
}

static void encode_stat(const struct stat *metadata,
                        dolly_process_stat_response *response) {
  memset(response, 0, sizeof(*response));
  response->device = metadata->st_dev;
  response->inode = metadata->st_ino;
  response->size = metadata->st_size;
  response->access_nanoseconds =
      (uint64_t)metadata->st_atim.tv_sec * 1000000000u + metadata->st_atim.tv_nsec;
  response->modification_nanoseconds =
      (uint64_t)metadata->st_mtim.tv_sec * 1000000000u + metadata->st_mtim.tv_nsec;
  response->change_nanoseconds =
      (uint64_t)metadata->st_ctim.tv_sec * 1000000000u + metadata->st_ctim.tv_nsec;
  response->blocks = metadata->st_blocks;
  response->mode = metadata->st_mode &
      (dolly_kernel_socket_node(metadata->st_mode) ? 0777 : 07777);
  response->link_count = metadata->st_nlink;
  response->user = metadata->st_uid;
  response->group = metadata->st_gid;
  response->block_size = metadata->st_blksize;
  response->file_type = stable_file_type(metadata->st_mode);
}

/* Files live in kernel memory: its maximum is the capacity, and memory below
 * the break that malloc has not handed out, or above it, is free. Like btrfs,
 * report the absent inode limit as zero files. */
static void encode_filesystem_stat(dolly_process_filesystem_stat_response *response) {
  const uint64_t block = 4096, capacity = dolly_kernel_memory_maximum;
  const uint64_t used = kernel_memory_used();
  memset(response, 0, sizeof(*response));
  response->block_size = block;
  response->fragment_size = block;
  response->blocks = capacity / block;
  response->blocks_free = used < capacity ? (capacity - used) / block : 0;
  response->blocks_available = response->blocks_free;
  response->maximum_name_length = 255;
#ifdef ST_NOSUID
  response->flags = ST_NOSUID;
#endif
}

static int decode_timestamp(const dolly_process_timestamp *source,
                            struct timespec *target) {
  if ((source->flags & ~(DOLLY_PROCESS_TIME_NOW |
                         DOLLY_PROCESS_TIME_OMIT)) != 0 ||
      source->flags == (DOLLY_PROCESS_TIME_NOW | DOLLY_PROCESS_TIME_OMIT)) {
    return -EINVAL;
  }
  if ((source->flags & DOLLY_PROCESS_TIME_NOW) != 0) {
    target->tv_sec = 0;
    target->tv_nsec = UTIME_NOW;
  } else if ((source->flags & DOLLY_PROCESS_TIME_OMIT) != 0) {
    target->tv_sec = 0;
    target->tv_nsec = UTIME_OMIT;
  } else {
    if (source->nanoseconds >= 1000000000u) return -EINVAL;
    target->tv_sec = source->seconds;
    target->tv_nsec = source->nanoseconds;
  }
  return 0;
}

static int decode_timestamps(const dolly_process_timestamp *access,
                             const dolly_process_timestamp *modification,
                             struct timespec times[2]) {
  int result = decode_timestamp(access, &times[0]);
  return result == 0 ? decode_timestamp(modification, &times[1]) : result;
}

static int open_flags(uint32_t flags) {
  const uint32_t known = DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE |
      DOLLY_PROCESS_OPEN_CREATE | DOLLY_PROCESS_OPEN_EXCLUSIVE |
      DOLLY_PROCESS_OPEN_TRUNCATE | DOLLY_PROCESS_OPEN_APPEND |
      DOLLY_PROCESS_OPEN_DIRECTORY | DOLLY_PROCESS_OPEN_NOFOLLOW |
      DOLLY_PROCESS_OPEN_CLOEXEC;
  if ((flags & ~known) != 0 ||
      (flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE)) == 0) {
    return -EINVAL;
  }
  int result = (flags & DOLLY_PROCESS_OPEN_READ) != 0
      ? ((flags & DOLLY_PROCESS_OPEN_WRITE) != 0 ? O_RDWR : O_RDONLY)
      : O_WRONLY;
  if ((flags & DOLLY_PROCESS_OPEN_CREATE) != 0) result |= O_CREAT;
  if ((flags & DOLLY_PROCESS_OPEN_EXCLUSIVE) != 0) result |= O_EXCL;
  if ((flags & DOLLY_PROCESS_OPEN_TRUNCATE) != 0) result |= O_TRUNC;
  if ((flags & DOLLY_PROCESS_OPEN_APPEND) != 0) result |= O_APPEND;
#ifdef O_DIRECTORY
  if ((flags & DOLLY_PROCESS_OPEN_DIRECTORY) != 0) result |= O_DIRECTORY;
#endif
#ifdef O_NOFOLLOW
  if ((flags & DOLLY_PROCESS_OPEN_NOFOLLOW) != 0) result |= O_NOFOLLOW;
#endif
  return result;
}

/* A terminal read that found no byte, under the terminal's MODE: deferred
 * until one arrives, unless termios VMIN is 0 (DOLLY_TERMINAL_VMIN_ZERO):
 * then it ends with none, at once or once VTIME tenths of a second have
 * passed since the read began (dolly_kernel_deadline_pending wakes it). */
static int64_t terminal_read_waits(dolly_kernel_process *process, uint32_t mode) {
  if ((mode & (DOLLY_TERMINAL_VMIN_ZERO | DOLLY_TERMINAL_CANONICAL)) != DOLLY_TERMINAL_VMIN_ZERO) {
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  const uint64_t tenths = (mode & DOLLY_TERMINAL_VTIME) >> DOLLY_TERMINAL_VTIME_SHIFT;
  if (process->read_deadline == 0 && tenths != 0) {
    process->read_deadline = saturating_add(clock_nanoseconds(CLOCK_MONOTONIC), tenths * UINT64_C(100000000));
  }
  if (process->read_deadline != 0 && dolly_kernel_deadline_pending(process->read_deadline)) {
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  process->read_deadline = 0;
  return 0;
}

/* A terminal read that ended, with bytes or an error: the next one begins anew. */
static int64_t terminal_read_ended(dolly_kernel_process *process, int64_t result) {
  if (result != DOLLY_PROCESS_DISPATCH_DEFERRED) process->read_deadline = 0;
  return result;
}

static int64_t socket_read(dolly_kernel_process *process, dolly_kernel_socket *socket,
                           uint32_t descriptor, size_t size) {
  const int64_t count = socket->kind->receive(socket, process_mailbox, size, 1);
  if (count != DOLLY_PROCESS_DISPATCH_DEFERRED || socket->kind->terminal == NULL) {
    return terminal_read_ended(process, count);
  }
  /* A pseudo-terminal's slave waits as its mode says; its master is no terminal. */
  dolly_process_terminal_request ask = {DOLLY_PROCESS_TERMINAL_ISATTY, descriptor, 0, 0, 0};
  dolly_process_terminal_response answer = {0};
  if (socket->kind->terminal(socket, &ask, &answer) < 0 || answer.value == 0) return count;
  ask.operation = DOLLY_PROCESS_TERMINAL_MODE_GET;
  if (socket->kind->terminal(socket, &ask, &answer) < 0) return count;
  return terminal_read_waits(process, (uint32_t)answer.value);
}

static int64_t fd_read_packet(dolly_kernel_process *process,
                              uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_io_request)) return -EINVAL;
  dolly_process_fd_io_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.size > response_capacity) return -EINVAL;
  if (request.descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT) return -EBADF;
  if (process->fds[request.descriptor].stream != NULL) {
    return socket_read(process, process->fds[request.descriptor].stream, request.descriptor, (size_t)request.size);
  }
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  for (;;) {
    ssize_t count = read(descriptor, process_mailbox, (size_t)request.size);
    if (count < 0 && errno == EINTR) continue;
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      return DOLLY_PROCESS_DISPATCH_DEFERRED;
    }
    return count < 0 ? -errno : count;
  }
}

static int64_t fd_pread_packet(dolly_kernel_process *process,
                               uintptr_t request_size,
                               uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_pread_request)) return -EINVAL;
  dolly_process_fd_pread_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.size > response_capacity ||
      request.offset > INT64_MAX) return -EINVAL;
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  for (;;) {
    const ssize_t count = pread(descriptor, process_mailbox,
                                (size_t)request.size, (off_t)request.offset);
    if (count < 0 && errno == EINTR) continue;
    return count < 0 ? -errno : count;
  }
}

static int64_t fd_pwrite_packet(dolly_kernel_process *process,
                                uintptr_t request_size,
                                uintptr_t response_capacity) {
  if (request_size < sizeof(dolly_process_fd_pread_request) ||
      response_capacity < sizeof(dolly_process_io_result)) return -EINVAL;
  dolly_process_fd_pread_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 ||
      request.size != request_size - sizeof(request) ||
      request.offset > INT64_MAX) return -EINVAL;
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  if (dolly_kernel_change_waits(descriptor)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  const ssize_t count = pwrite(
      descriptor, process_mailbox + sizeof(request),
      (size_t)request.size, (off_t)request.offset);
  if (count < 0) return -errno;
  const dolly_process_io_result response = {(uint64_t)count};
  return respond(&response, sizeof(response));
}

static int64_t fd_read_directory_packet(dolly_kernel_process *process,
                                        uintptr_t request_size,
                                        uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_directory_request)) return -EINVAL;
  dolly_process_directory_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.maximum_entries == 0) return -EINVAL;
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  DIR *directory = process->fds[request.descriptor].directory;
  if (directory == NULL) {
    int duplicate = dup(descriptor);
    if (duplicate < 0) return -errno;
    directory = fdopendir(duplicate);
    if (directory == NULL) {
      const int error = errno;
      close(duplicate);
      return -error;
    }
    process->fds[request.descriptor].directory = directory;
  }
  if (request.cookie == 0) rewinddir(directory);
  else if (request.cookie != UINT64_MAX) seekdir(directory, (long)request.cookie);

  size_t offset = 0;
  uint32_t entries = 0;
  while (entries < request.maximum_entries) {
    const long before = telldir(directory);
    errno = 0;
    struct dirent *entry = readdir(directory);
    if (entry == NULL) return errno == 0 ? (int64_t)offset : -errno;
    const size_t name_size = strlen(entry->d_name);
    const size_t record_size = sizeof(dolly_process_directory_entry) + name_size;
    if (record_size > response_capacity - offset) {
      if (before >= 0) seekdir(directory, before);
      return offset == 0 ? -ENOBUFS : (int64_t)offset;
    }
    const long after = telldir(directory);
    uint32_t type = DOLLY_PROCESS_FILE_UNKNOWN;
    switch (entry->d_type) {
      case DT_REG: type = DOLLY_PROCESS_FILE_REGULAR; break;
      case DT_DIR: type = DOLLY_PROCESS_FILE_DIRECTORY; break;
      case DT_LNK: type = DOLLY_PROCESS_FILE_SYMBOLIC_LINK; break;
      case DT_CHR: type = DOLLY_PROCESS_FILE_CHARACTER_DEVICE; break;
      case DT_BLK: type = DOLLY_PROCESS_FILE_BLOCK_DEVICE; break;
      case DT_FIFO: type = DOLLY_PROCESS_FILE_FIFO; break;
      case DT_SOCK: type = DOLLY_PROCESS_FILE_SOCKET; break;
      default: break;
    }
    const dolly_process_directory_entry encoded = {
        entry->d_ino,
        after < 0 ? UINT64_MAX : (uint64_t)after,
        type,
        (uint32_t)name_size,
    };
    memcpy(process_mailbox + offset, &encoded, sizeof(encoded));
    memcpy(process_mailbox + offset + sizeof(encoded), entry->d_name, name_size);
    offset += record_size;
    ++entries;
  }
  return (int64_t)offset;
}

static int64_t fd_write_packet(dolly_kernel_process *process,
                               uintptr_t request_size,
                               uintptr_t response_capacity) {
  if (request_size < sizeof(dolly_process_fd_io_request) ||
      response_capacity < sizeof(dolly_process_io_result)) return -EINVAL;
  dolly_process_fd_io_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.size != request_size - sizeof(request)) return -EINVAL;
  if (request.descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT) return -EBADF;
  if (process->fds[request.descriptor].stream != NULL) {
    dolly_kernel_socket *socket = process->fds[request.descriptor].stream;
    const int64_t sent = socket->kind->send(socket, process_mailbox + sizeof(request),
                                            (size_t)request.size, 1);
    if (sent < 0) return sent;
    const dolly_process_io_result response = {(uint64_t)sent};
    return respond(&response, sizeof(response));
  }
  const int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  if (dolly_kernel_change_waits(descriptor)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  const unsigned char *bytes = process_mailbox + sizeof(request);
  size_t completed = 0;
  while (completed < request.size) {
    ssize_t count = write(descriptor, bytes + completed,
                          (size_t)request.size - completed);
    if (count < 0 && errno == EINTR) continue;
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
      if (completed == 0) return DOLLY_PROCESS_DISPATCH_DEFERRED;
      break;
    }
    if (count < 0) return -errno;
    if (count == 0) break;
    completed += (size_t)count;
  }
  dolly_process_io_result response = {completed};
  return respond(&response, sizeof(response));
}

static const dolly_kernel_lock *conflicting_lock(const dolly_kernel_lock *wanted) {
  for (size_t index = 0; index < lock_count; ++index) {
    const dolly_kernel_lock *held = &lock_table[index];
    if (held->device == wanted->device && held->inode == wanted->inode &&
        (held->description != 0) == (wanted->description != 0) &&
        (held->description != wanted->description || held->pid != wanted->pid) &&
        held->start < wanted->end && wanted->start < held->end &&
        (held->exclusive || wanted->exclusive)) return held;
  }
  return NULL;
}

/* Gives the range of `wanted` one type for its owner, or none: the owner's
 * locks there are split, shortened, removed or, when they have the type and
 * touch the range, merged with it. Returns how many locks that adds to the
 * table and changes nothing unless `commit`. */
static int retype_lock_range(const dolly_kernel_lock *wanted, uint32_t type, int commit) {
  dolly_kernel_lock merged = *wanted;
  int added = type != DOLLY_PROCESS_LOCK_UNLOCK;
  for (size_t index = lock_count; index-- > 0;) {
    dolly_kernel_lock *held = &lock_table[index];
    if (held->device != wanted->device || held->inode != wanted->inode ||
        held->description != wanted->description || held->pid != wanted->pid) continue;
    const int merges = type != DOLLY_PROCESS_LOCK_UNLOCK && held->exclusive == wanted->exclusive;
    if (merges ? held->end < wanted->start || wanted->end < held->start
               : held->end <= wanted->start || wanted->end <= held->start) continue;
    const int before = held->start < wanted->start, after = held->end > wanted->end;
    if (commit) wakeup_pending = 1;
    if (merges) {
      if (before) merged.start = held->start;
      if (after) merged.end = held->end;
    } else if (before && after) {
      ++added;
      if (commit) {
        lock_table[lock_count] = *held;
        lock_table[lock_count++].start = wanted->end;
        held->end = wanted->start;
      }
      continue;
    } else if (before || after) {
      if (commit && before) held->end = wanted->start;
      if (commit && after) held->start = wanted->end;
      continue;
    }
    --added;
    if (commit) *held = lock_table[--lock_count];
  }
  if (commit && type != DOLLY_PROCESS_LOCK_UNLOCK) lock_table[lock_count++] = merged;
  return added;
}

/* Resolves a byte-range request against the descriptor's offset or the
 * file's size. */
static int lock_range(int descriptor, const struct stat *file,
                      const dolly_process_fd_lock_request *request,
                      dolly_kernel_lock *lock) {
  int64_t start = 0;
  if (request->whence == DOLLY_PROCESS_SEEK_CURRENT) {
    start = lseek(descriptor, 0, SEEK_CUR);
    if (start < 0) return -errno;
  } else if (request->whence == DOLLY_PROCESS_SEEK_END) {
    start = file->st_size;
  } else if (request->whence != DOLLY_PROCESS_SEEK_SET) {
    return -EINVAL;
  }
  if (__builtin_add_overflow(start, request->start, &start)) return -EOVERFLOW;
  /* A negative length ends the range before `start`. */
  if (request->length < 0 &&
      __builtin_add_overflow(start, request->length, &start)) return -EINVAL;
  if (start < 0) return -EINVAL;
  const uint64_t length = request->length < 0
      ? 0 - (uint64_t)request->length : (uint64_t)request->length;
  lock->start = (uint64_t)start;
  lock->end = length == 0 ? DOLLY_KERNEL_LOCK_END : lock->start + length;
  return lock->end > DOLLY_KERNEL_LOCK_END ? -EOVERFLOW : 0;
}

static int64_t fd_lock_packet(dolly_kernel_process *process, uintptr_t request_size,
                              uintptr_t response_capacity) {
  dolly_process_fd_lock_request request;
  if (request_size != sizeof(request)) return -EINVAL;
  memcpy(&request, process_mailbox, sizeof(request));
  const int unlock = request.type == DOLLY_PROCESS_LOCK_UNLOCK;
  const int by_description = (request.flags & DOLLY_PROCESS_LOCK_DESCRIPTION) != 0;
  const int test = (request.flags & DOLLY_PROCESS_LOCK_TEST) != 0;
  if ((request.flags & ~(DOLLY_PROCESS_LOCK_DESCRIPTION | DOLLY_PROCESS_LOCK_WAIT |
                         DOLLY_PROCESS_LOCK_TEST)) != 0 ||
      request.type > DOLLY_PROCESS_LOCK_UNLOCK ||
      (test && (unlock || request.flags != DOLLY_PROCESS_LOCK_TEST ||
                response_capacity < sizeof(dolly_process_fd_lock_response))) ||
      (by_description && (request.whence != 0 || request.start != 0 || request.length != 0))) {
    return -EINVAL;
  }
  if (!descriptor_is_open(process, request.descriptor)) return -EBADF;
  const int descriptor = process->fds[request.descriptor].file;
  if (descriptor < 0) return -ENOTSUP;
  struct stat file;
  if (fstat(descriptor, &file) != 0) return -errno;
  dolly_kernel_lock wanted = {
      .device = file.st_dev, .inode = file.st_ino, .end = DOLLY_KERNEL_LOCK_END,
      .exclusive = request.type == DOLLY_PROCESS_LOCK_EXCLUSIVE,
  };
  if (by_description) {
    wanted.description = process->fds[request.descriptor].description;
  } else {
    wanted.pid = process->pid;
    const int invalid = lock_range(descriptor, &file, &request, &wanted);
    if (invalid != 0) return invalid;
    /* POSIX: a shared lock needs a descriptor open for reading, an exclusive
     * one a descriptor open for writing. */
    const int access = unlock || test ? O_RDWR : fcntl(descriptor, F_GETFL);
    if (access < 0) return -errno;
    if ((access & O_ACCMODE) == (wanted.exclusive ? O_RDONLY : O_WRONLY)) return -EBADF;
  }
  const dolly_kernel_lock *conflict = unlock ? NULL : conflicting_lock(&wanted);
  if (test) {
    dolly_process_fd_lock_response response = {.type = DOLLY_PROCESS_LOCK_UNLOCK};
    if (conflict != NULL) {
      response = (dolly_process_fd_lock_response){
          conflict->exclusive ? DOLLY_PROCESS_LOCK_EXCLUSIVE : DOLLY_PROCESS_LOCK_SHARED,
          (uint32_t)conflict->pid, conflict->start,
          conflict->end == DOLLY_KERNEL_LOCK_END ? 0 : conflict->end - conflict->start,
      };
    }
    return respond(&response, sizeof(response));
  }
  if (conflict != NULL) {
    /* As on Linux, a description gives up the lock it converts before it
     * waits, so two shared holders that both ask for exclusive cannot deadlock.
     * A process keeps its range as it was. */
    if (by_description) retype_lock_range(&wanted, DOLLY_PROCESS_LOCK_UNLOCK, 1);
    return (request.flags & DOLLY_PROCESS_LOCK_WAIT) != 0
        ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
  }
  const int added = retype_lock_range(&wanted, request.type, 0);
  if (added > 0 && lock_count + (size_t)added > lock_capacity) {
    const size_t capacity = lock_count + (size_t)added + 64;
    dolly_kernel_lock *grown = realloc(lock_table, capacity * sizeof(*grown));
    if (grown == NULL) return -ENOLCK;
    lock_table = grown;
    lock_capacity = capacity;
  }
  retype_lock_range(&wanted, request.type, 1);
  return 0;
}

static double deferred_milliseconds = -1;

/* tcgetpgrp: every process is its own group. A pseudo-terminal's slave is
 * the foreground of the processes that hold it, as its interrupt key is. The
 * boot terminal is that of its foreground owner and the processes that
 * descend from it, or of every process while it has none; any other is told
 * the owner's. */
static int64_t terminal_foreground(const dolly_kernel_process *process,
                                   dolly_kernel_socket *stream, uint32_t descriptor) {
  if (!descriptor_is_open(process, descriptor)) return -EBADF;
  if (stream == NULL) return -ENOTTY;
  const dolly_process_terminal_request request = {DOLLY_PROCESS_TERMINAL_ISATTY, descriptor, 0, 0, 0};
  dolly_process_terminal_response response = {0};
  const int64_t result = stream->kind->terminal(stream, &request, &response);
  if (result < 0 || response.value != 1) return result < 0 ? result : -ENOTTY;
  return stream != dolly_kernel_boot_terminal() || in_foreground(process->pid) ? process->pid : foreground_pid;
}

static int64_t terminal_packet(dolly_kernel_process *process,
                               uintptr_t request_size,
                               uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_terminal_request) ||
      response_capacity < sizeof(dolly_process_terminal_response)) return -EINVAL;
  dolly_process_terminal_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0) return -EINVAL;
  dolly_process_terminal_response response = {0};
  dolly_kernel_socket *stream = request.descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT
      ? process->fds[request.descriptor].stream : NULL;
  if (stream != NULL && stream->kind->terminal == NULL) stream = NULL;
  if (request.operation == DOLLY_PROCESS_TERMINAL_PUBLISH_RESULT) {
    /* The page follows the shell at the boot terminal, not one at another. */
    if (stream != NULL && stream == dolly_kernel_boot_terminal()) dolly_terminal_publish_result((int)request.flags);
    return respond(&response, sizeof(response));
  }
  if (request.operation == DOLLY_PROCESS_TERMINAL_FOREGROUND) {
    response.value = terminal_foreground(process, stream, request.descriptor);
    return response.value < 0 ? response.value : respond(&response, sizeof(response));
  }
  if (request.operation != DOLLY_PROCESS_TERMINAL_READ &&
      request.operation != DOLLY_PROCESS_TERMINAL_ISATTY &&
      request.operation != DOLLY_PROCESS_TERMINAL_MODE_GET &&
      request.operation != DOLLY_PROCESS_TERMINAL_MODE_SET &&
      request.operation != DOLLY_PROCESS_TERMINAL_SIZE &&
      request.operation != DOLLY_PROCESS_TERMINAL_SIZE_SET) return -EINVAL;
  if (stream != NULL) {
    const int64_t result = stream->kind->terminal(stream, &request, &response);
    if (result < 0) return result;
    /* The page reads the boot terminal's interrupt key with its foreground. */
    if (request.operation == DOLLY_PROCESS_TERMINAL_MODE_SET) refresh_foreground();
    return respond(&response, sizeof(response));
  }
  if (!descriptor_is_open(process, request.descriptor)) return -EBADF;
  if (request.operation != DOLLY_PROCESS_TERMINAL_ISATTY) return -ENOTTY;
  return respond(&response, sizeof(response));
}

int dolly_kernel_deadline_pending(uint64_t deadline_nanoseconds) {
  if (deadline_nanoseconds == 0) return 0;
  if (deadline_nanoseconds == UINT64_MAX) return 1;
  const uint64_t current = clock_nanoseconds(CLOCK_MONOTONIC);
  if (current < deadline_nanoseconds) {
    deferred_milliseconds = (double)(deadline_nanoseconds - current) / 1000000.0;
  }
  return current < deadline_nanoseconds;
}

static uint16_t fd_poll_events(dolly_kernel_process *process,
                               const dolly_process_poll_query *query) {
  const uint16_t requested = query->events;
  if (query->descriptor == DOLLY_PROCESS_POLL_IGNORED_DESCRIPTOR) return 0;
  if (!descriptor_is_open(process, query->descriptor)) {
    return DOLLY_PROCESS_POLL_INVALID;
  }

  if (process->fds[query->descriptor].stream != NULL) {
    const dolly_kernel_socket *socket = process->fds[query->descriptor].stream;
    return socket->kind->poll(socket, requested);
  }

  /* POSIX: regular files always poll true for reading and writing, as do the
   * kernel's other files; their next read or write completes at once. */
  return requested & (DOLLY_PROCESS_POLL_READ | DOLLY_PROCESS_POLL_WRITE);
}

/* What a query with DOLLY_PROCESS_POLL_COUNT asks for besides. */
static uint32_t fd_waiting(const dolly_kernel_process *process, const dolly_process_poll_query *query) {
  if ((query->events & DOLLY_PROCESS_POLL_COUNT) == 0) return 0;
  const dolly_kernel_socket *socket = descriptor_is_open(process, query->descriptor)
      ? process->fds[query->descriptor].stream : NULL;
  return socket != NULL && socket->kind->waiting != NULL ? (uint32_t)socket->kind->waiting(socket)
                                                         : DOLLY_PROCESS_POLL_UNCOUNTED;
}

static int64_t fd_poll_packet(dolly_kernel_process *process,
                              uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size < sizeof(dolly_process_poll_request)) return -EINVAL;
  dolly_process_poll_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 ||
      request.count > (DOLLY_PROCESS_PACKET_LIMIT - sizeof(request)) /
          sizeof(dolly_process_poll_query)) {
    return -EINVAL;
  }
  const size_t queries_size =
      (size_t)request.count * sizeof(dolly_process_poll_query);
  const size_t expected_request = sizeof(request) + queries_size;
  const size_t expected_response = sizeof(dolly_process_poll_response) +
      (size_t)request.count * sizeof(dolly_process_poll_result);
  if (request_size != expected_request || response_capacity < expected_response) {
    return -EINVAL;
  }

  /* Validate every query before changing the shared packet. */
  const uint16_t known = DOLLY_PROCESS_POLL_READ |
      DOLLY_PROCESS_POLL_WRITE | DOLLY_PROCESS_POLL_PRIORITY | DOLLY_PROCESS_POLL_COUNT;
  for (uint32_t index = 0; index < request.count; ++index) {
    dolly_process_poll_query query;
    memcpy(&query, process_mailbox + sizeof(request) +
                       (size_t)index * sizeof(query), sizeof(query));
    if (query.reserved != 0 || (query.events & ~known) != 0) return -EINVAL;
  }
  /* Sample each descriptor once. Until one is ready, leave the request
   * intact for a possible retry. After that the call must answer. Each
   * result overwrites just its own query. Zero the skipped prefix last. */
  uint32_t skipped = 0;
  int answered = 0;
  uint32_t ready = 0;
  for (uint32_t index = 0; index < request.count; ++index) {
    dolly_process_poll_query query;
    memcpy(&query, process_mailbox + sizeof(request) +
                       (size_t)index * sizeof(query), sizeof(query));
    const dolly_process_poll_result result = {fd_poll_events(process, &query), 0, fd_waiting(process, &query)};
    if (result.events != 0) ++ready;
    answered |= result.events != 0 || (query.events & DOLLY_PROCESS_POLL_COUNT) != 0;
    if (!answered) {
      ++skipped;
      continue;
    }
    memcpy(process_mailbox + sizeof(dolly_process_poll_response) +
               (size_t)index * sizeof(result), &result, sizeof(result));
  }
  if (!answered && dolly_kernel_deadline_pending(request.deadline_nanoseconds)) {
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  memset(process_mailbox + sizeof(dolly_process_poll_response), 0,
         (size_t)skipped * sizeof(dolly_process_poll_result));
  const dolly_process_poll_response response = {
      .ready = ready,
      .count = request.count,
      .reserved = 0,
  };
  memcpy(process_mailbox, &response, sizeof(response));
  return (int64_t)expected_response;
}

uintptr_t dolly_process_mailbox_address(void) {
  return (uintptr_t)supervisor_mailbox;
}

double dolly_process_deferred_milliseconds(void) {
  return deferred_milliseconds;
}

int dolly_process_spawn_serialized(uintptr_t request_size) {
  process_mailbox = supervisor_mailbox;
  return spawn_packet(0, (size_t)request_size);
}

/* The operations whose packets need more than a line, one function each; process_dispatch
 * below is the table of every operation. */
static int64_t argument_sizes_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  return vector_sizes(process->program.arguments, process->program.argument_count,
                      response_capacity);
}

static int64_t arguments_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  return vector_bytes(process->program.arguments, process->program.argument_count,
                      response_capacity);
}

static int64_t environment_sizes_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  return vector_sizes(process->program.environment, process->program.environment_count,
                      response_capacity);
}

static int64_t environment_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  return vector_bytes(process->program.environment, process->program.environment_count,
                      response_capacity);
}

static int64_t fd_close_packet(dolly_kernel_process *process, uintptr_t request_size) {
  uint32_t guest;
  const int result = decode_fd_request(process, request_size, &guest);
  if (result == 0) release_descriptor(process, guest);
  return result;
}

static int64_t fd_seek_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_seek_request) ||
      response_capacity < sizeof(dolly_process_fd_seek_response)) return -EINVAL;
  dolly_process_fd_seek_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  static const int whence[] = {
      [DOLLY_PROCESS_SEEK_SET] = SEEK_SET,
      [DOLLY_PROCESS_SEEK_CURRENT] = SEEK_CUR,
      [DOLLY_PROCESS_SEEK_END] = SEEK_END,
  };
  if (request.whence > DOLLY_PROCESS_SEEK_END) return -EINVAL;
  off_t offset = lseek(descriptor, (off_t)request.offset, whence[request.whence]);
  if (offset < 0) return -errno;
  /* A directory set to a position (rewinddir, seekdir) is read on from
   * there, not from the entries the kernel's reader holds. */
  if (request.whence == DOLLY_PROCESS_SEEK_SET && process->fds[request.descriptor].directory != NULL) {
    closedir(process->fds[request.descriptor].directory);
    process->fds[request.descriptor].directory = NULL;
  }
  dolly_process_fd_seek_response response = {(uint64_t)offset};
  return respond(&response, sizeof(response));
}

static int64_t fd_sync_packet(dolly_kernel_process *process, uintptr_t request_size) {
  uint32_t guest;
  int descriptor = decode_fd_request(process, request_size, &guest);
  if (descriptor == 0) descriptor = descriptor_for(process, guest);
  /* A pipe or a socket has nothing to sync or truncate (POSIX: EINVAL). */
  if (descriptor < 0) return descriptor == -ESPIPE ? -EINVAL : descriptor;
  return fsync(descriptor) == 0 ? 0 : -errno;
}

static int64_t fd_truncate_packet(dolly_kernel_process *process, uintptr_t request_size) {
  if (request_size != sizeof(dolly_process_fd_truncate_request)) return -EINVAL;
  dolly_process_fd_truncate_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.size > INT64_MAX) return -EINVAL;
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor == -ESPIPE ? -EINVAL : descriptor;
  if (dolly_kernel_change_waits(descriptor)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  return ftruncate(descriptor, (off_t)request.size) != 0 ? -errno : 0;
}

static int64_t fd_stat_filesystem_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_filesystem_stat_response)) return -EINVAL;
  uint32_t guest;
  int descriptor = decode_fd_request(process, request_size, &guest);
  if (descriptor == 0) descriptor = descriptor_for(process, guest);
  if (descriptor < 0) return descriptor;
  struct stat metadata;
  if (fstat(descriptor, &metadata) != 0) return -errno;
  dolly_process_filesystem_stat_response response;
  encode_filesystem_stat(&response);
  return respond(&response, sizeof(response));
}

static int64_t fd_set_times_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_times_request) ||
      response_capacity != 0) return -EINVAL;
  dolly_process_fd_times_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0) return -EINVAL;
  int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  if (dolly_kernel_change_waits(descriptor)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  struct timespec times[2];
  int result = decode_timestamps(
      &request.access, &request.modification, times);
  if (result == 0 && futimens(descriptor, times) != 0) result = -errno;
  return result;
}

static int64_t fd_dup_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_dup_request) ||
      response_capacity < sizeof(dolly_process_fd_dup_response)) return -EINVAL;
  dolly_process_fd_dup_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if ((request.flags & ~(DOLLY_PROCESS_FD_DUP_MINIMUM | DOLLY_PROCESS_FD_DUP_CLOEXEC)) != 0 ||
      request.reserved != 0) return -EINVAL;
  if (!descriptor_is_open(process, request.source_descriptor)) return -EBADF;
  const int minimum = (request.flags & DOLLY_PROCESS_FD_DUP_MINIMUM) != 0;
  if (minimum && request.target_descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT) {
    return -EINVAL;
  }
  if (!minimum && request.target_descriptor == request.source_descriptor) {
    if (request.flags != 0) return -EINVAL;
    const int target = (int)request.target_descriptor;
    dolly_process_fd_dup_response response = {(uint32_t)target, 0};
    return respond(&response, sizeof(response));
  }
  int target;
  if (minimum) {
    target = unused_descriptor(process, request.target_descriptor);
  } else if (request.target_descriptor == UINT32_MAX) {
    target = unused_descriptor(process, 0);
  } else if (request.target_descriptor >= DOLLY_KERNEL_DESCRIPTOR_LIMIT) {
    return -EBADF;
  } else {
    target = (int)request.target_descriptor;
  }
  if (target < 0) return target;
  const int result = copy_descriptor(process, process, request.source_descriptor, (uint32_t)target);
  if (result != 0) return result;
  process->fds[target].flags = (request.flags & DOLLY_PROCESS_FD_DUP_CLOEXEC)
      ? DOLLY_PROCESS_FD_CLOEXEC : 0;
  dolly_process_fd_dup_response response = {(uint32_t)target, 0};
  return respond(&response, sizeof(response));
}

static int64_t fd_get_descriptor_flags_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_fd_flags)) return -EINVAL;
  uint32_t guest;
  const int result = decode_fd_request(process, request_size, &guest);
  if (result != 0) return result;
  const dolly_process_fd_flags response = {guest, process->fds[guest].flags};
  return respond(&response, sizeof(response));
}

static int64_t fd_set_descriptor_flags_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_flags) || response_capacity != 0) return -EINVAL;
  dolly_process_fd_flags request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (!descriptor_is_open(process, request.descriptor)) return -EBADF;
  if (request.flags & ~(DOLLY_PROCESS_FD_CLOEXEC | DOLLY_PROCESS_FD_KEEP_LOCKS)) return -EINVAL;
  process->fds[request.descriptor].flags = (unsigned char)request.flags;
  return 0;
}

static int64_t fd_get_flags_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_fd_flags)) return -EINVAL;
  uint32_t guest;
  const int result = decode_fd_request(process, request_size, &guest);
  if (result != 0) return result;
  uint32_t flags;
  if (process->fds[guest].stream != NULL) {
    flags = process->fds[guest].stream->kind->access |
        (process->fds[guest].stream->nonblocking ? DOLLY_PROCESS_FD_STATUS_NONBLOCK : 0);
  } else {
    const int descriptor = descriptor_for(process, guest);
    if (descriptor < 0) return descriptor;
    const int status = fcntl(descriptor, F_GETFL);
    if (status < 0) return -errno;
    const int access = status & O_ACCMODE;
    flags = (access != O_WRONLY ? DOLLY_PROCESS_FD_STATUS_READ : 0) |
        (access != O_RDONLY ? DOLLY_PROCESS_FD_STATUS_WRITE : 0) |
        (status & O_APPEND ? DOLLY_PROCESS_FD_STATUS_APPEND : 0) |
        (status & O_NONBLOCK ? DOLLY_PROCESS_FD_STATUS_NONBLOCK : 0);
  }
  const dolly_process_fd_flags response = {guest, flags};
  return respond(&response, sizeof(response));
}

static int64_t fd_set_flags_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_fd_flags) ||
      response_capacity != 0) return -EINVAL;
  dolly_process_fd_flags request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (!descriptor_is_open(process, request.descriptor)) return -EBADF;
  if (request.flags & ~(DOLLY_PROCESS_FD_STATUS_APPEND | DOLLY_PROCESS_FD_STATUS_NONBLOCK)) {
    return -EINVAL;
  }
  const int nonblocking = (request.flags & DOLLY_PROCESS_FD_STATUS_NONBLOCK) != 0;
  if (process->fds[request.descriptor].file < 0) {
    if (request.flags & DOLLY_PROCESS_FD_STATUS_APPEND) return -ENOTSUP;
    process->fds[request.descriptor].stream->nonblocking = (unsigned char)nonblocking;
    return 0;
  }
  const int descriptor = descriptor_for(process, request.descriptor);
  if (descriptor < 0) return descriptor;
  int status = fcntl(descriptor, F_GETFL);
  if (status < 0) return -errno;
  status &= ~(O_APPEND | O_NONBLOCK);
  if (request.flags & DOLLY_PROCESS_FD_STATUS_APPEND) status |= O_APPEND;
  if (nonblocking) status |= O_NONBLOCK;
  return fcntl(descriptor, F_SETFL, status) == 0 ? 0 : -errno;
}

static int64_t fd_pipe_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_pipe_request) ||
      response_capacity < sizeof(dolly_process_pipe_response)) return -EINVAL;
  dolly_process_pipe_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || (request.flags & ~DOLLY_PROCESS_FD_CLOEXEC)) return -EINVAL;
  dolly_kernel_socket *ends[2];
  const int made = dolly_kernel_pipe_open(ends);
  if (made != 0) return made;
  uint32_t descriptors[2];
  const int placed = place_streams(process, ends, 2, (unsigned char)request.flags, descriptors);
  dolly_kernel_socket_release(ends[0]);
  dolly_kernel_socket_release(ends[1]);
  if (placed != 0) return placed;
  dolly_process_pipe_response response = {descriptors[0], descriptors[1]};
  return respond(&response, sizeof(response));
}

static int64_t fd_stat_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_stat_response)) return -EINVAL;
  uint32_t guest;
  const int result = decode_fd_request(process, request_size, &guest);
  if (result != 0) return result;
  dolly_process_stat_response response = {.mode = 0600, .link_count = 1, .block_size = 4096};
  if (process->fds[guest].stream != NULL) {
    response.file_type = process->fds[guest].stream->kind->file_type;
  } else {
    struct stat metadata;
    if (fstat(process->fds[guest].file, &metadata) != 0) return -errno;
    encode_stat(&metadata, &response);
  }
  return respond(&response, sizeof(response));
}

static int64_t path_open_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_path_open_response)) return -ENOBUFS;
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, UINT32_MAX,
                                   &request, &path, &directory);
  int flags = result == 0 ? open_flags(request.flags) : result;
  if (flags >= 0 && (flags & O_TRUNC) != 0 && calls_held) {
    free(path);
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  if (flags < 0) result = flags;
  /* What a slash names is a directory, which open does not create. */
  else if ((request.flags & DOLLY_PROCESS_OPEN_CREATE) != 0 && path[request.path_size - 1] == '/')
    result = -EISDIR;
  int guest_fd = result == 0 ? unused_descriptor(process, 0) : -1;
  if (result == 0 && guest_fd < 0) result = guest_fd;
  int kernel_fd = -1;
  if (result == 0) {
    /* A process makes a file with the mode an image's is restored with
     * (fs-record.h): modes are not permissions, and programs read 0755 as
     * a command, as SCons does to find a compiler. */
    kernel_fd = openat(directory, path, flags, 0777);
    if (kernel_fd < 0) result = kernel_fd = -errno;
    /* A file made or emptied; one that was there and is only opened counts too. */
    if (kernel_fd >= 0 && (flags & (O_CREAT | O_TRUNC)) != 0) changed(kernel_fd);
  }
  free(path);
  if (result != 0) return result;
  if (process_list_file(kernel_fd)) {
    close(kernel_fd);
    return open_process_list(process, request.flags);
  }
  if (memory_file(kernel_fd)) {
    close(kernel_fd);
    return open_memory_list(process, request.flags);
  }
  dolly_kernel_socket *device = NULL;
  const int device_file = device_open(process->pid, kernel_fd, request.flags, &device);
  if (device_file < 0) {
    close(kernel_fd);
    return device_file;
  }
  int stream = device != NULL ? -1 : standard_stream(kernel_fd);
  dolly_kernel_socket *terminal = NULL;
  if (stream < 0 && device == NULL && controlling_terminal(kernel_fd)) {
    stream = terminal_stream(process);
    if (stream < 0 && (terminal = dolly_kernel_boot_terminal()) == NULL) {
      close(kernel_fd);
      return -ENOMEM;
    }
  }
  if (stream >= 0 || terminal != NULL || device != NULL) close(kernel_fd);
  if (stream >= 0) {
    result = copy_descriptor(process, process, (uint32_t)stream, (uint32_t)guest_fd);
    if (result != 0) return result;
  } else if (terminal != NULL) {
    place_stream(process, terminal, (uint32_t)guest_fd);
  } else if (device != NULL) {
    place_stream(process, device, (uint32_t)guest_fd);
    dolly_kernel_socket_release(device);
  } else {
    process->fds[guest_fd].file = kernel_fd;
    process->fds[guest_fd].description = ++last_description;
  }
  process->fds[guest_fd].flags = (request.flags & DOLLY_PROCESS_OPEN_CLOEXEC)
      ? DOLLY_PROCESS_FD_CLOEXEC : 0;
  dolly_process_path_open_response response = {(uint32_t)guest_fd, 0};
  return respond(&response, sizeof(response));
}

static int64_t path_stat_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_stat_response)) return -ENOBUFS;
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size,
                                   DOLLY_PROCESS_PATH_NOFOLLOW,
                                   &request, &path, &directory);
  struct stat metadata;
  if (result == 0 &&
      fstatat(directory, path, &metadata,
              (request.flags & DOLLY_PROCESS_PATH_NOFOLLOW) != 0
                  ? AT_SYMLINK_NOFOLLOW : 0) != 0) result = -errno;
  free(path);
  if (result != 0) return result;
  dolly_process_stat_response response;
  encode_stat(&metadata, &response);
  return respond(&response, sizeof(response));
}

static int64_t path_create_directory_packet(dolly_kernel_process *process, uintptr_t request_size) {
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, 0, &request,
                                   &path, &directory);
  if (result == 0 && mkdirat(directory, path, 0777) != 0) result = -errno;
  if (result == 0) changed(-1);
  free(path);
  return result;
}

static int64_t path_remove_packet(dolly_kernel_process *process, uintptr_t request_size) {
  if (dolly_kernel_change_waits(-1)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size,
                                   DOLLY_PROCESS_PATH_DIRECTORY,
                                   &request, &path, &directory);
  if (result == 0 && unlinkat(
      directory, path,
      (request.flags & DOLLY_PROCESS_PATH_DIRECTORY) != 0 ? AT_REMOVEDIR : 0) != 0) {
    result = -errno;
  }
  free(path);
  return result;
}

static int64_t path_rename_packet(dolly_kernel_process *process, uint32_t operation, uintptr_t request_size) {
  if (operation == DOLLY_PROCESS_PATH_RENAME && dolly_kernel_change_waits(-1)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  dolly_process_two_path_request request;
  const int invalid = decode_two_path_request(request_size, &request);
  if (invalid != 0) return invalid;
  char *old_path = NULL;
  char *new_path = NULL;
  int old_directory = AT_FDCWD;
  int new_directory = AT_FDCWD;
  int result = path_from_packet(
      process, request.old_directory_descriptor,
      process_mailbox + sizeof(request), request.old_path_size,
      &old_path, &old_directory);
  if (result == 0) result = path_from_packet(
      process, request.new_directory_descriptor,
      process_mailbox + sizeof(request) + request.old_path_size,
      request.new_path_size, &new_path, &new_directory);
  if (result == 0) {
    const int call_result = operation == DOLLY_PROCESS_PATH_RENAME
        ? renameat(old_directory, old_path, new_directory, new_path)
        : linkat(old_directory, old_path, new_directory, new_path, 0);
    /* No hard links: EPERM, as Linux says for a filesystem without them, and programs fall back
     * to a copy on it. */
    if (call_result != 0) result = -errno;
    else if (operation == DOLLY_PROCESS_PATH_LINK) changed(-1);
  }
  free(old_path);
  free(new_path);
  return result;
}

static int64_t path_symlink_packet(dolly_kernel_process *process, uintptr_t request_size) {
  dolly_process_two_path_request request;
  const int invalid = decode_two_path_request(request_size, &request);
  if (invalid != 0) return invalid;
  if (request.old_directory_descriptor != UINT32_MAX) return -EINVAL;
  const unsigned char *target_bytes = process_mailbox + sizeof(request);
  if (memchr(target_bytes, 0, request.old_path_size) != NULL) return -EINVAL;
  char *target = malloc((size_t)request.old_path_size + 1);
  if (target == NULL) return -ENOMEM;
  memcpy(target, target_bytes, request.old_path_size);
  target[request.old_path_size] = 0;
  char *link_path = NULL;
  int directory = AT_FDCWD;
  int result = path_from_packet(
      process, request.new_directory_descriptor,
      target_bytes + request.old_path_size, request.new_path_size,
      &link_path, &directory);
  if (result == 0 && symlinkat(target, directory, link_path) != 0) result = -errno;
  if (result == 0) changed(-1);
  free(target);
  free(link_path);
  return result;
}

static int64_t path_readlink_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, 0, &request,
                                   &path, &directory);
  char target[PATH_MAX];
  const int link = result == 0 ? kernel_link(process, path, target, sizeof(target)) : 1;
  if (result == 0 && link <= 0) {
    if (link < 0) result = link;
    else if (response_capacity == 0) result = -EINVAL;
    else {
      size_t count = strlen(target);
      if (count > response_capacity) count = response_capacity;
      memcpy(process_mailbox, target, count);
      result = (int)count;
    }
  } else if (result == 0) {
    ssize_t count = readlinkat(directory, path, (char *)process_mailbox,
                               response_capacity);
    result = count < 0 ? -errno : (int)count;
  }
  free(path);
  return result;
}

static int64_t path_get_current_directory_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  if (response_capacity == 0) return -ENOBUFS;
  const int result = directory_path(process->current_directory,
      (char *)process_mailbox, response_capacity);
  return result < 0 ? result : (int64_t)strlen((char *)process_mailbox) + 1;
}

static int64_t path_set_current_directory_packet(dolly_kernel_process *process, uintptr_t request_size) {
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, 0, &request,
                                   &path, &directory);
  int descriptor = -1;
  if (result == 0) {
    descriptor = openat(directory, path, O_RDONLY | O_DIRECTORY);
    if (descriptor < 0) result = -errno;
  }
  free(path);
  if (result != 0) return result;
  close(process->current_directory);
  process->current_directory = descriptor;
  return 0;
}

static int64_t path_stat_filesystem_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_filesystem_stat_response)) {
    return -ENOBUFS;
  }
  dolly_process_path_request request;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = decode_path_request(process, request_size, 0, &request,
                                   &path, &directory);
  struct stat metadata;
  if (result == 0 && fstatat(directory, path, &metadata, 0) != 0) {
    result = -errno;
  }
  free(path);
  if (result != 0) return result;
  dolly_process_filesystem_stat_response response;
  encode_filesystem_stat(&response);
  return respond(&response, sizeof(response));
}

static int64_t path_set_times_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if (dolly_kernel_change_waits(-1)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  if (request_size < sizeof(dolly_process_path_times_request) ||
      response_capacity != 0) return -EINVAL;
  dolly_process_path_times_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.reserved != 0 || request.path_size == 0 ||
      request.path_size != request_size - sizeof(request) ||
      (request.flags & ~DOLLY_PROCESS_PATH_NOFOLLOW) != 0) return -EINVAL;
  char *path = NULL;
  int directory = AT_FDCWD;
  int result = path_from_packet(
      process, request.directory_descriptor,
      process_mailbox + sizeof(request), request.path_size,
      &path, &directory);
  struct timespec times[2];
  if (result == 0) result = decode_timestamps(
      &request.access, &request.modification, times);
  const int flags = (request.flags & DOLLY_PROCESS_PATH_NOFOLLOW) != 0 ? AT_SYMLINK_NOFOLLOW : 0;
  if (result == 0 && utimensat(directory, path, times, flags) != 0) result = -errno;
  free(path);
  return result;
}

static int64_t spawn_call(int pid, uintptr_t request_size, uintptr_t response_capacity) {
  if (response_capacity < sizeof(dolly_process_spawn_response)) return -ENOBUFS;
  int child = spawn_packet(pid, (size_t)request_size);
  if (child < 0) return child;
  dolly_process_spawn_response response = {(uint32_t)child, 0};
  return respond(&response, sizeof(response));
}

static int64_t wait_packet(int pid, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_wait_request) ||
      response_capacity < sizeof(dolly_process_wait_response)) return -EINVAL;
  dolly_process_wait_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if ((request.flags & ~DOLLY_PROCESS_WAIT_NONBLOCK) != 0) return -EINVAL;
  int children = 0;
  dolly_kernel_process *child = NULL;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT && child == NULL; ++index) {
    dolly_kernel_process *candidate = &process_table[index];
    if (candidate->state == DOLLY_KERNEL_PROCESS_FREE || candidate->parent_pid != pid ||
        (request.pid != 0 && (uint32_t)candidate->pid != request.pid)) continue;
    ++children;
    if (candidate->state == DOLLY_KERNEL_PROCESS_EXITED && candidate->worker_retired) {
      child = candidate;
    }
  }
  if (children == 0) return -ECHILD;
  if (child == NULL) {
    return (request.flags & DOLLY_PROCESS_WAIT_NONBLOCK) != 0
        ? -EAGAIN : DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  const dolly_process_wait_response response = {
      (uint32_t)child->pid, (uint32_t)child->status, (uint32_t)child->exit_signal, 0,
  };
  dispose_process(child);
  return respond(&response, sizeof(response));
}

static int64_t info_packet(dolly_kernel_process *process, int pid, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0 || response_capacity < sizeof(dolly_process_info_response)) return -EINVAL;
  const dolly_process_info_response response = {
      (uint32_t)process->pid, (uint32_t)process->parent_pid,
  };
  return respond(&response, sizeof(response));
}

static int64_t signal_packet(int pid, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_signal_request) ||
      response_capacity < sizeof(dolly_process_signal_request)) return -EINVAL;
  dolly_process_signal_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.pid == 0 || request.pid > INT32_MAX ||
      !supported_signal(request.signal_number)) return -ENOTSUP;
  const int result = dolly_process_signal((int)request.pid, (int)request.signal_number);
  if (result < 0) return result;
  return respond(&request, sizeof(request));
}

static int64_t interrupt_poll_packet(dolly_kernel_process *process, int takes_signals, uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0 || response_capacity < sizeof(int32_t)) return -EINVAL;
  const int32_t response = process->handling_signal || !takes_signals ? 0 : next_signal(process);
  if (response) {
    process->pending_signals &= ~(1u << response);
    process->handling_signal = response;
  }
  return respond(&response, sizeof(response));
}

static int64_t signal_acknowledge_packet(dolly_kernel_process *process, int takes_signals, uintptr_t request_size, uintptr_t response_capacity) {
  if (!takes_signals) return -EPERM;
  if (request_size != sizeof(int32_t) || response_capacity < sizeof(int32_t)) return -EINVAL;
  int32_t number;
  memcpy(&number, process_mailbox, sizeof(number));
  if (!number || number != process->handling_signal) return -EINVAL;
  process->handling_signal = 0;
  const int32_t remaining = next_signal(process);
  if (remaining == 0) process->grace_deadline = 0;
  return respond(&remaining, sizeof(remaining));
}

static int64_t alarm_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if ((request_size != 0 && request_size != sizeof(dolly_process_alarm)) ||
      response_capacity < sizeof(dolly_process_alarm)) return -EINVAL;
  const uint64_t now = clock_nanoseconds(CLOCK_MONOTONIC);
  /* A due timer reports time left until the supervisor raises it. */
  const dolly_process_alarm previous = {
      process->alarm_deadline == 0 ? 0
          : process->alarm_deadline > now ? process->alarm_deadline - now : 1,
      process->alarm_interval,
  };
  if (request_size != 0) {
    dolly_process_alarm request;
    memcpy(&request, process_mailbox, sizeof(request));
    const int armed = request.value_nanoseconds != 0;
    process->alarm_deadline = armed ? saturating_add(now, request.value_nanoseconds) : 0;
    process->alarm_interval = armed ? request.interval_nanoseconds : 0;
  }
  return respond(&previous, sizeof(previous));
}

static int64_t memory_limit_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  if ((request_size != 0 && request_size != sizeof(uint64_t)) || response_capacity < sizeof(uint64_t)) return -EINVAL;
  const uint64_t previous = process->memory_limit;
  if (request_size != 0) {
    uint64_t limit;
    memcpy(&limit, process_mailbox, sizeof(limit));
    if (limit == 0) return -EINVAL;
    process->memory_limit = limit;
  }
  return respond(&previous, sizeof(previous));
}

static int64_t signal_dispositions_packet(dolly_kernel_process *process, uintptr_t request_size, uintptr_t response_capacity) {
  dolly_process_signal_dispositions request;
  if (request_size != sizeof(request) || response_capacity != 0) return -EINVAL;
  memcpy(&request, process_mailbox, sizeof(request));
  if (((request.ignored_signals | request.handled_signals) & 1u) != 0 ||
      (request.ignored_signals & request.handled_signals) != 0) return -EINVAL;
  process->ignored_signals = request.ignored_signals;
  process->handled_signals = request.handled_signals;
  return 0;
}

static int64_t clock_time_packet(uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_clock_request) ||
      response_capacity < sizeof(dolly_process_clock_response)) return -EINVAL;
  dolly_process_clock_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  clockid_t clock;
  if (request.reserved != 0 || process_clock(request.clock_id, &clock) != 0) return -EINVAL;
  const dolly_process_clock_response response = {clock_nanoseconds(clock)};
  return respond(&response, sizeof(response));
}

static int64_t clock_resolution_packet(uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_clock_request) ||
      response_capacity < sizeof(dolly_process_clock_response)) return -EINVAL;
  dolly_process_clock_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  clockid_t clock;
  if (request.reserved != 0 || process_clock(request.clock_id, &clock) != 0 ||
      request.precision_nanoseconds != 0) return -EINVAL;
  struct timespec value;
  if (clock_getres(clock, &value) != 0) return -errno;
  dolly_process_clock_response response = {
      (uint64_t)value.tv_sec * 1000000000u + (uint64_t)value.tv_nsec,
  };
  return respond(&response, sizeof(response));
}

static int64_t clock_sleep_packet(uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_clock_sleep_request) ||
      response_capacity != 0) return -EINVAL;
  dolly_process_clock_sleep_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  clockid_t clock;
  if (request.flags != 0 || process_clock(request.clock_id, &clock) != 0) return -EINVAL;
  const uint64_t now = clock_nanoseconds(clock);
  if (now >= request.deadline_nanoseconds) return 0;
  deferred_milliseconds = (double)(request.deadline_nanoseconds - now) / 1000000.0;
  return DOLLY_PROCESS_DISPATCH_DEFERRED;
}

static int64_t random_packet(uintptr_t request_size, uintptr_t response_capacity) {
  if (request_size != 0) return -EINVAL;
  size_t offset = 0;
  while (offset < response_capacity) {
    const size_t chunk = response_capacity - offset > 256
        ? 256 : response_capacity - offset;
    if (getentropy(process_mailbox + offset, chunk) != 0) return -errno;
    offset += chunk;
  }
  return (int64_t)response_capacity;
}

static int64_t exit_packet(dolly_kernel_process *process, uintptr_t request_size) {
  if (request_size != sizeof(dolly_process_exit_request)) return -EINVAL;
  dolly_process_exit_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.status > 255 || !supported_signal(request.signal_number) ||
      (request.signal_number != 0 && request.status != 128 + request.signal_number)) return -EINVAL;
  /* The program's word: a signal still pending was not taken, and one it
   * ignores or blocks must not turn its exit into a death. */
  mark_process_exited(process, (int)request.status, (int)request.signal_number);
  return 0;
}

/* A child that has ended already, as a vfork child that exits without exec
 * leaves it. It never is pending, so the host never hears of it; its parent
 * is told as dolly_process_worker_retired tells one. */
static int64_t spawn_exited_packet(dolly_kernel_process *parent, uintptr_t request_size,
                                   uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_process_exit_request) ||
      response_capacity < sizeof(dolly_process_spawn_response)) return -EINVAL;
  dolly_process_exit_request request;
  memcpy(&request, process_mailbox, sizeof(request));
  if (request.status > 255 || !supported_signal(request.signal_number) ||
      (request.signal_number != 0 && request.status != 128 + request.signal_number)) return -EINVAL;
  dolly_kernel_process *child = allocate_process();
  if (child == NULL) return -EAGAIN;
  child->parent_pid = parent->pid;
  child->status = (int)request.status;
  child->exit_signal = (int)request.signal_number;
  child->state = DOLLY_KERNEL_PROCESS_EXITED;
  child->worker_retired = 1;
  const dolly_process_spawn_response response = {(uint32_t)child->pid, 0};
  const uint32_t child_signal = 1u << DOLLY_PROCESS_SIGCHLD;
  if (parent->ignored_signals & child_signal) dispose_process(child);
  else parent->pending_signals |= child_signal;
  return respond(&response, sizeof(response));
}

static int64_t process_dispatch(int pid, int tid, int takes_signals, uint32_t operation,
                               uintptr_t mailbox, uintptr_t request_size,
                               uintptr_t response_capacity) {
  deferred_milliseconds = -1;
  if (mailbox == 0) return -EINVAL;
  if (request_size > DOLLY_PROCESS_PACKET_LIMIT ||
      response_capacity > DOLLY_PROCESS_PACKET_LIMIT) return -E2BIG;
  process_mailbox = (unsigned char *)mailbox;
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (process->state != DOLLY_KERNEL_PROCESS_RUNNING &&
      operation != DOLLY_PROCESS_EXIT) return -ESRCH;
  if (takes_signals && process->pending_signals && !process->handling_signal &&
      operation != DOLLY_PROCESS_INTERRUPT_POLL &&
      operation != DOLLY_PROCESS_SIGNAL_ACKNOWLEDGE &&
      operation != DOLLY_PROCESS_EXIT &&
      operation != DOLLY_PROCESS_SIGNAL_DISPOSITIONS &&
      !(operation == DOLLY_PROCESS_EXEC && request_size == 0)) {
    /* A VMIN 0 read the signal interrupts begins anew when made again. */
    process->read_deadline = 0;
    return -EINTR;
  }
  const dolly_kernel_module *module = module_for(operation);
  if (module && module->device) {
    return dolly_device_call(module->device, pid, process_mailbox, request_size, response_capacity);
  }
  if (module) return module->call(pid, tid, operation, process_mailbox, request_size, response_capacity);
  switch (operation) {
    case DOLLY_PROCESS_ARGUMENT_SIZES:
      return argument_sizes_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_ARGUMENTS:
      return arguments_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_ENVIRONMENT_SIZES:
      return environment_sizes_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_ENVIRONMENT:
      return environment_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_READ:
      return fd_read_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_PREAD:
      return fd_pread_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_PWRITE:
      return fd_pwrite_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_WRITE:
      return fd_write_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_CLOSE:
      return fd_close_packet(process, request_size);
    case DOLLY_PROCESS_FD_SEEK:
      return fd_seek_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_SYNC:
      return fd_sync_packet(process, request_size);
    case DOLLY_PROCESS_FD_TRUNCATE:
      return fd_truncate_packet(process, request_size);
    case DOLLY_PROCESS_FD_STAT_FILESYSTEM:
      return fd_stat_filesystem_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_SET_TIMES:
      return fd_set_times_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_DUP:
      return fd_dup_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_GET_DESCRIPTOR_FLAGS:
      return fd_get_descriptor_flags_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_SET_DESCRIPTOR_FLAGS:
      return fd_set_descriptor_flags_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_GET_FLAGS:
      return fd_get_flags_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_SET_FLAGS:
      return fd_set_flags_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_PIPE:
      return fd_pipe_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_READ_DIRECTORY:
      return fd_read_directory_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_STAT:
      return fd_stat_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_OPEN:
      return path_open_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_STAT:
      return path_stat_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_CREATE_DIRECTORY:
      return path_create_directory_packet(process, request_size);
    case DOLLY_PROCESS_PATH_REMOVE:
      return path_remove_packet(process, request_size);
    case DOLLY_PROCESS_PATH_RENAME:
    case DOLLY_PROCESS_PATH_LINK:
      return path_rename_packet(process, operation, request_size);
    case DOLLY_PROCESS_PATH_SYMLINK:
      return path_symlink_packet(process, request_size);
    case DOLLY_PROCESS_PATH_READLINK:
      return path_readlink_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_GET_CURRENT_DIRECTORY:
      return path_get_current_directory_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_SET_CURRENT_DIRECTORY:
      return path_set_current_directory_packet(process, request_size);
    case DOLLY_PROCESS_PATH_STAT_FILESYSTEM:
      return path_stat_filesystem_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_PATH_SET_TIMES:
      return path_set_times_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_SPAWN:
      return spawn_call(pid, request_size, response_capacity);
    case DOLLY_PROCESS_EXEC:
      return exec_packet(process, (size_t)request_size, response_capacity);
    case DOLLY_PROCESS_WAIT:
      return wait_packet(pid, request_size, response_capacity);
    case DOLLY_PROCESS_INFO:
      return info_packet(process, pid, request_size, response_capacity);
    case DOLLY_PROCESS_SIGNAL:
      return signal_packet(pid, request_size, response_capacity);
    case DOLLY_PROCESS_INTERRUPT_POLL:
      return interrupt_poll_packet(process, takes_signals, request_size, response_capacity);
    case DOLLY_PROCESS_SIGNAL_ACKNOWLEDGE:
      return signal_acknowledge_packet(process, takes_signals, request_size, response_capacity);
    case DOLLY_PROCESS_ALARM:
      return alarm_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_MEMORY_LIMIT:
      return memory_limit_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_SIGNAL_DISPOSITIONS:
      return signal_dispositions_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_TERMINAL:
      return terminal_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_CLOCK_TIME:
      return clock_time_packet(request_size, response_capacity);
    case DOLLY_PROCESS_CLOCK_RESOLUTION:
      return clock_resolution_packet(request_size, response_capacity);
    case DOLLY_PROCESS_CLOCK_SLEEP:
      return clock_sleep_packet(request_size, response_capacity);
    case DOLLY_PROCESS_FD_POLL:
      return fd_poll_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_FD_LOCK:
      return fd_lock_packet(process, request_size, response_capacity);
    case DOLLY_PROCESS_RANDOM:
      return random_packet(request_size, response_capacity);
    case DOLLY_PROCESS_EXIT:
      return exit_packet(process, request_size);
    case DOLLY_PROCESS_SPAWN_EXITED:
      return spawn_exited_packet(process, request_size, response_capacity);
    case DOLLY_PTY_OPEN:
      return dolly_kernel_pty_open(pid, process_mailbox, request_size, response_capacity);
    default:
      if (operation >= DOLLY_SOCKET_CREATE && operation <= DOLLY_SOCKET_NAME) {
        return dolly_kernel_sockets_call(pid, operation, process_mailbox, request_size, response_capacity);
      }
      return -ENOSYS;
  }
}

int64_t dolly_process_dispatch(int pid, uint32_t operation,
                               uintptr_t request_size, uintptr_t response_capacity) {
  dolly_kernel_process *process = find_process(pid);
  const int64_t result = process_dispatch(pid, 0, 1, operation, process ? process->mailbox : 0,
                                          request_size, response_capacity);
  if (process != NULL) process->waiting = result == DOLLY_PROCESS_DISPATCH_DEFERRED;
  return result;
}

int dolly_process_worker_mailbox(int pid, int tid, uintptr_t address) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (tid == 0) {
    process->mailbox = address;
    return 0;
  }
  for (size_t index = 0; index < sizeof(kernel_modules) / sizeof(kernel_modules[0]); ++index) {
    if (kernel_modules[index]->mailbox) return kernel_modules[index]->mailbox(pid, tid, address);
  }
  return -ESRCH;
}

int64_t dolly_kernel_dispatch(int pid, int tid, int takes_signals, uint32_t operation,
                              uintptr_t mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  return process_dispatch(pid, tid, takes_signals, operation, mailbox, request_size,
                          response_capacity);
}

int dolly_kernel_process_launching(int pid) {
  const dolly_kernel_process *process = find_process(pid);
  return process != NULL && process->state == DOLLY_KERNEL_PROCESS_PENDING;
}

int dolly_kernel_process_running(int pid) {
  const dolly_kernel_process *process = find_process(pid);
  return process != NULL && process->state == DOLLY_KERNEL_PROCESS_RUNNING;
}

void dolly_kernel_thread_released(int pid, int tid) {
  release_modules(pid, tid);
}

int dolly_kernel_socket_descriptor(int pid, uint32_t descriptor, const dolly_kernel_socket_kind *kind,
                                   dolly_kernel_socket **socket) {
  const dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (!descriptor_is_open(process, descriptor)) return -EBADF;
  *socket = process->fds[descriptor].stream;
  return *socket != NULL && (*socket)->kind == kind ? 0 : -ENOTSOCK;
}

int dolly_kernel_socket_open(int pid, dolly_kernel_socket *const *sockets, uint32_t count,
                             int close_on_exec, uint32_t *descriptors) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  return place_streams(process, sockets, count, close_on_exec ? DOLLY_PROCESS_FD_CLOEXEC : 0, descriptors);
}

int dolly_kernel_process_directory(int pid) {
  const dolly_kernel_process *process = find_process(pid);
  return process != NULL ? process->current_directory : -ESRCH;
}

void dolly_kernel_wake(void) { wakeup_pending = 1; }

void dolly_kernel_hold_calls(int held) {
  calls_held = held;
  if (!held) dolly_kernel_wake();
}

/* A process that has not started holds what it inherits. */
static int holds_socket(const dolly_kernel_process *process, const dolly_kernel_socket *socket) {
  if (process->state != DOLLY_KERNEL_PROCESS_PENDING &&
      process->state != DOLLY_KERNEL_PROCESS_RUNNING) return 0;
  for (size_t descriptor = 0; descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++descriptor) {
    if (process->fds[descriptor].stream == socket) return 1;
  }
  return 0;
}

void dolly_kernel_socket_holders(const dolly_kernel_socket *socket, int foreground,
                                 void (*each)(int pid, int argument), int argument) {
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    const dolly_kernel_process *holder = &process_table[index];
    if (!holds_socket(holder, socket)) continue;
    int first = 1, waits = 0;
    for (size_t other = 0; foreground && other < DOLLY_KERNEL_PROCESS_LIMIT; ++other) {
      if (other == index || !holds_socket(&process_table[other], socket)) continue;
      if (dolly_process_descends_from(holder->pid, process_table[other].pid)) first = 0;
      if (dolly_process_descends_from(process_table[other].pid, holder->pid)) waits = 1;
    }
    if (!(foreground && first && waits)) each(holder->pid, argument);
  }
}


/* The size of the executable's bytes, or a negative errno: -EFBIG past what
 * the supervisor compiles. */
int64_t dolly_process_image_size(int pid) {
  const dolly_kernel_program *program = program_to_launch(find_process(pid));
  if (program == NULL || program->image_descriptor < 0) return -EINVAL;
  struct stat metadata;
  if (fstat(program->image_descriptor, &metadata) != 0) return -errno;
  return metadata.st_size;
}

/* The address of block `index` of the executable's bytes, in the file's own
 * blocks (DOLLY_FS_BLOCK_SIZE each, the last short): no copy. 0 past them. */
uintptr_t dolly_process_image_block(int pid, uintptr_t index) {
  const dolly_kernel_program *program = program_to_launch(find_process(pid));
  if (program == NULL || program->image_descriptor < 0) return 0;
  return dolly_fs_block(program->image_descriptor, index);
}

/* The version of the executable's bytes as they are now (dolly_fs_version):
 * the supervisor runs a module it compiled from that version before without
 * asking for the bytes. Zero when unknown. */
uint64_t dolly_process_image_version(int pid) {
  const dolly_kernel_program *program = program_to_launch(find_process(pid));
  return program != NULL && program->image_descriptor >= 0
      ? dolly_fs_version(program->image_descriptor) : 0;
}

int dolly_process_image_consumed(int pid) {
  dolly_kernel_program *program = program_to_launch(find_process(pid));
  if (program == NULL || program->image_descriptor < 0) return -EINVAL;
  close(program->image_descriptor);
  program->image_descriptor = -1;
  return 0;
}

/* Writes the line of `size` bytes in the mailbox to the process's descriptor 2. */
static int write_diagnostic(dolly_kernel_process *process, uintptr_t size) {
  const dolly_process_fd_io_request request = {STDERR_FILENO, 0, size};
  if (size > DOLLY_PROCESS_PACKET_LIMIT - sizeof(request)) return -EINVAL;
  memmove(process_mailbox + sizeof(request), process_mailbox, size);
  memcpy(process_mailbox, &request, sizeof(request));
  /* A closed descriptor or a full pipe loses the line, never the status. */
  (void)fd_write_packet(process, sizeof(request) + size, sizeof(dolly_process_io_result));
  return 0;
}

/* The point of no return of EXEC: the process drops the old program's
 * descriptors with CLOEXEC, its threads and what host modules hold for it, and
 * starts again with the staged program. The lowest signal already pending that
 * the new program must answer, or zero. */
int dolly_process_exec_commit(int pid) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL || process->state != DOLLY_KERNEL_PROCESS_RUNNING ||
      process->staged.path == NULL || process->staged.image_descriptor >= 0) return -EINVAL;
  release_modules(pid, 0);
  for (uint32_t descriptor = 0; descriptor < DOLLY_KERNEL_DESCRIPTOR_LIMIT; ++descriptor) {
    if (process->fds[descriptor].flags & DOLLY_PROCESS_FD_CLOEXEC)
      release_descriptor(process, descriptor);
  }
  dispose_program(&process->program);
  process->program = process->staged;
  process->staged = no_program;
  process->start_signals = process->staged_signals;
  memset(&process->staged_signals, 0, sizeof(process->staged_signals));
  process->handling_signal = 0;
  process->ignored_signals = process->start_signals.ignored_signals;
  process->handled_signals = 0;
  process->pending_signals &= ~process->ignored_signals;
  process->state = DOLLY_KERNEL_PROCESS_PENDING;
  process->interrupt_signals = 0;
  process->grace_deadline = 0;
  /* A signal pending across EXEC is the new program's to answer, in time. */
  const uint32_t answered = process->pending_signals & ~notification_signals(process);
  process->grace_at_start = answered ? __builtin_ctz(answered) : 0;
  return process->grace_at_start;
}

/* The supervisor refused the staged program, or a signal interrupted EXEC: the
 * old program goes on. A diagnostic line of `size` bytes in the mailbox goes to
 * the process's descriptor 2. */
int dolly_process_exec_refused(int pid, uintptr_t size) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL || process->state != DOLLY_KERNEL_PROCESS_RUNNING ||
      process->staged.path == NULL) return -EINVAL;
  process_mailbox = supervisor_mailbox;
  if (size != 0 && write_diagnostic(process, size) != 0) return -EINVAL;
  dispose_program(&process->staged);
  memset(&process->staged_signals, 0, sizeof(process->staged_signals));
  return 0;
}

int dolly_process_worker_started(int pid) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL || process->state != DOLLY_KERNEL_PROCESS_PENDING ||
      process->program.image_descriptor >= 0) return -EINVAL;
  process->state = DOLLY_KERNEL_PROCESS_RUNNING;
  if (process->grace_at_start) arm_grace(process, process->grace_at_start);
  process->grace_at_start = 0;
  return 0;
}

int dolly_process_worker_exited(int pid, int status, int signal_number) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (!supported_signal((uint32_t)signal_number) ||
      (signal_number != 0 && status != 128 + signal_number)) return -EINVAL;
  if (process->state == DOLLY_KERNEL_PROCESS_EXITED) return 0;
  mark_process_exited(process, status, signal_number);
  return 0;
}

int dolly_process_worker_failed(int pid, uintptr_t size) {
  dolly_kernel_process *process = find_process(pid);
  process_mailbox = supervisor_mailbox;
  if (process == NULL) return -ESRCH;
  if (process->state == DOLLY_KERNEL_PROCESS_EXITED) return 0;
  if (write_diagnostic(process, size) != 0) return -EINVAL;
  mark_process_exited(process, 126, 0);
  return 0;
}

int dolly_process_exited(int pid) {
  const dolly_kernel_process *process = find_process(pid);
  return process == NULL || process->state == DOLLY_KERNEL_PROCESS_EXITED;
}

int dolly_process_worker_retired(int pid) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (process->state != DOLLY_KERNEL_PROCESS_EXITED) return -EINVAL;
  if (process->worker_retired) return 0;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    const dolly_kernel_process *child = &process_table[index];
    if (child->state != DOLLY_KERNEL_PROCESS_FREE &&
        child->parent_pid == pid && !child->worker_retired) return -EAGAIN;
  }
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *child = &process_table[index];
    if (child->state != DOLLY_KERNEL_PROCESS_FREE && child->parent_pid == pid) {
      dispose_process(child);
    }
  }
  process->worker_retired = 1;
  /* WAIT must see the child as waitable before its parent's handler runs. A
   * parent that ignores SIGCHLD waits for none: the child is reaped now, once
   * the terminal has gone back up past it. So is an orphan nobody waits for,
   * as init would reap it; the host collects the processes it spawned. */
  dolly_kernel_process *parent = find_process(process->parent_pid);
  const uint32_t child_signal = 1u << DOLLY_PROCESS_SIGCHLD;
  const int reaped = parent != NULL ? (parent->ignored_signals & child_signal) != 0 : !process->host_waits;
  if (parent != NULL && parent->state != DOLLY_KERNEL_PROCESS_EXITED && !reaped)
    parent->pending_signals |= child_signal;
  refresh_foreground();
  if (reaped) dispose_process(process);
  return 0;
}

int dolly_process_spawn_flags(int pid) {
  dolly_kernel_process *process = find_process(pid);
  return process == NULL ? -ESRCH : (int)process->spawn_flags;
}

/* 1 when the process ignores the signal, which is then discarded: there is
 * nothing to deliver. */
int dolly_process_signal(int pid, int signal_number) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (!supported_signal((uint32_t)signal_number)) return -ENOTSUP;
  /* One that has exited is there until it is waited for, and takes nothing. */
  if (signal_number == 0 || process->state == DOLLY_KERNEL_PROCESS_EXITED) return 0;
  const uint32_t signal = 1u << signal_number;
  process->last_signal = signal_number;
  if (signal_number == DOLLY_PROCESS_SIGKILL) {
    terminate_process(process, 128 + signal_number, signal_number);
  } else if (process->ignored_signals & signal) {
    return 1;
  } else if (process->state == DOLLY_KERNEL_PROCESS_RUNNING) {
    /* Its blocked call returns EINTR, and a program that does not take the
     * signal in time is ended by it; a resize ends nothing. */
    process->pending_signals |= signal;
    process->interrupt_signals |= signal;
    if (signal_number != DOLLY_PROCESS_SIGWINCH) arm_grace(process, signal_number);
  } else if ((process->start_signals.blocked_signals & signal) != 0) {
    process->pending_signals |= signal;
  } else if (signal_number != DOLLY_PROCESS_SIGWINCH) {
    /* A program not yet entered runs no handler. It blocks what it starts
     * with blocked, and ignores a resize; any other signal ends it. */
    terminate_process(process, 128 + signal_number, signal_number);
  }
  return 0;
}

/* Signals raised for the supervisor to deliver as it delivers a kill
 * (dolly-supervisor-0.wat take_raised): an alarm no handler takes, and what a
 * module raises, such as a pseudo-terminal's interrupt key, resize or hang-up. */
static struct { int pid, number; } raised[256];
static size_t raised_count;

void dolly_kernel_raise(int pid, int number) {
  if (raised_count == sizeof(raised) / sizeof(*raised)) return;
  raised[raised_count].pid = pid;
  raised[raised_count++].number = number;
}

static void raise_due_alarms(void) {
  const uint64_t now = clock_nanoseconds(CLOCK_MONOTONIC);
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    if (process->state != DOLLY_KERNEL_PROCESS_RUNNING || process->alarm_deadline == 0 ||
        now < process->alarm_deadline) continue;
    /* Late or missed periods collapse into one signal; the phase is kept. */
    const uint64_t interval = process->alarm_interval;
    process->alarm_deadline = interval == 0 ? 0
        : saturating_add(now, interval - (now - process->alarm_deadline) % interval);
    const uint32_t alarm = 1u << DOLLY_PROCESS_SIGALRM;
    if (process->ignored_signals & alarm) continue;
    if (!(process->handled_signals & alarm)) dolly_kernel_raise(process->pid, DOLLY_PROCESS_SIGALRM);
    else process->pending_signals |= alarm;
  }
}

static void deliver_raised(void) {
  raise_due_alarms();
  for (size_t index = 0; index < raised_count; ++index) dolly_process_signal(raised[index].pid, raised[index].number);
  raised_count = 0;
}

static int live(const dolly_kernel_process *process) {
  return process->state == DOLLY_KERNEL_PROCESS_PENDING || process->state == DOLLY_KERNEL_PROCESS_RUNNING;
}

/* Ctrl-C: like a job-control shell, an interactive owner's running commands
 * take SIGINT in its place; without any it takes SIGINT itself, with its
 * descendants. */
void dolly_kernel_interrupt_tree(int pid) {
  dolly_kernel_process *owner = find_process(pid);
  if (owner == NULL || !live(owner)) return;
  int commands = 0;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index)
    commands |= live(&process_table[index]) && descent_depth(process_table[index].pid, pid) != 0;
  const int in_place = (owner->spawn_flags & DOLLY_PROCESS_SPAWN_INTERACTIVE) != 0 && commands;
  if (!in_place) dolly_process_signal(pid, DOLLY_PROCESS_SIGINT);
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    const dolly_kernel_process *process = &process_table[index];
    if (live(process) && descent_depth(process->pid, pid) != 0) dolly_process_signal(process->pid, DOLLY_PROCESS_SIGINT);
  }
}

/* A timed command's deadline ends its tree, deepest first, as timeout(1)
 * signals the command's process group: its descendants by SIGKILL, itself
 * with status 124. */
static void end_tree(dolly_kernel_process *root) {
  for (size_t depth = DOLLY_KERNEL_PROCESS_LIMIT; depth != 0; --depth) {
    for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
      dolly_kernel_process *process = &process_table[index];
      if (live(process) && descent_depth(process->pid, root->pid) == depth)
        terminate_process(process, 128 + DOLLY_PROCESS_SIGKILL, DOLLY_PROCESS_SIGKILL);
    }
  }
  terminate_process(root, 124, 0);
}

/* What is due now: raised signals and alarms, the terminal's Ctrl-C, signals
 * not taken in time and deadlines. */
static void service(void) {
  deliver_raised();
  const int interrupted = dolly_kernel_take_interrupt();
  if (interrupted > 0) dolly_kernel_interrupt_tree(interrupted);
  /* The clock is read once a process has a deadline: the host services the kernel after every
   * call, and most calls leave none. */
  uint64_t now = 0;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    if ((process->state != DOLLY_KERNEL_PROCESS_RUNNING || process->grace_deadline == 0) &&
        (!live(process) || process->deadline_nanoseconds == UINT64_MAX)) continue;
    if (now == 0) now = clock_nanoseconds(CLOCK_MONOTONIC);
    if (process->state == DOLLY_KERNEL_PROCESS_RUNNING && process->grace_deadline != 0 &&
        now >= process->grace_deadline)
      terminate_process(process, 128 + process->grace_signal, process->grace_signal);
    if (live(process) && process->deadline_nanoseconds != UINT64_MAX && now >= process->deadline_nanoseconds)
      end_tree(process);
  }
}

/* The host's next task, its kind, a value and a pid packed at the contract's
 * shifts, or zero for none (abi/dolly-supervisor-0.wat). */
static int64_t event(uint32_t kind, uint32_t value, int pid) {
  return (int64_t)kind << DOLLY_PROCESS_EVENT_KIND_SHIFT | (int64_t)value << DOLLY_PROCESS_EVENT_VALUE_SHIFT | (uint32_t)pid;
}

int64_t dolly_process_next_event(void) {
  service();
  const int64_t none = 0;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    if (process->state == DOLLY_KERNEL_PROCESS_FREE || !process->terminate_pending) continue;
    process->terminate_pending = 0;
    return event(DOLLY_PROCESS_EVENT_TERMINATE, 0, process->pid);
  }
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    const uint32_t signals = process->interrupt_signals;
    if (signals == 0) continue;
    process->interrupt_signals = 0;
    if (process->state != DOLLY_KERNEL_PROCESS_RUNNING) continue;
    /* A resize interrupts the call alone; any other signal also an exec. */
    const uint32_t ending = signals & ~(1u << DOLLY_PROCESS_SIGWINCH);
    const int number = __builtin_ctz(ending ? ending : signals);
    return event(DOLLY_PROCESS_EVENT_INTERRUPT, (uint32_t)number, process->pid);
  }
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    dolly_kernel_process *process = &process_table[index];
    if (process->state != DOLLY_KERNEL_PROCESS_PENDING || process->program.image_descriptor < 0 ||
        process->launch_announced) continue;
    process->launch_announced = 1;
    return event(DOLLY_PROCESS_EVENT_LAUNCH, 0, process->pid);
  }
  if (wakeup_pending) {
    wakeup_pending = 0;
    return event(DOLLY_PROCESS_EVENT_WAKE, 0, 0);
  }
  return none;
}

/* Milliseconds until the kernel next has something due (a signal's grace, a
 * deadline, an alarm), zero when it has now, -1 for nothing. */
double dolly_process_service_milliseconds(void) {
  uint64_t next = UINT64_MAX;
  for (size_t index = 0; index < DOLLY_KERNEL_PROCESS_LIMIT; ++index) {
    const dolly_kernel_process *process = &process_table[index];
    if (!live(process)) continue;
    if (process->deadline_nanoseconds < next) next = process->deadline_nanoseconds;
    /* A grace and an alarm run only while a program does (service). */
    if (process->state != DOLLY_KERNEL_PROCESS_RUNNING) continue;
    if (process->grace_deadline != 0 && process->grace_deadline < next) next = process->grace_deadline;
    if (process->alarm_deadline != 0 && process->alarm_deadline < next) next = process->alarm_deadline;
  }
  if (raised_count != 0) return 0;
  if (next == UINT64_MAX) return -1;
  const uint64_t now = clock_nanoseconds(CLOCK_MONOTONIC);
  return now >= next ? 0 : (double)(next - now) / 1000000.0;
}

/* The exit status and, above its byte, the signal that ended the process. */
int dolly_process_collect(int pid) {
  dolly_kernel_process *process = find_process(pid);
  if (process == NULL) return -ESRCH;
  if (process->state != DOLLY_KERNEL_PROCESS_EXITED || !process->worker_retired) return -EAGAIN;
  const int ending = process->status | process->exit_signal << 8;
  dispose_process(process);
  return ending;
}

int dolly_process_parent(int pid) {
  dolly_kernel_process *process = find_process(pid);
  return process == NULL ? -ESRCH : process->parent_pid;
}

