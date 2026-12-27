// See cable.h.
#define _GNU_SOURCE
#include "cable.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

enum { PIECE = 65536, PATIENCE = 400 };  // ms a run may go on when a newer one is wanted: a short one ends, so that a picture comes.

struct box {
  int number, from;
  char *line;
  char out[128];
  pid_t child;
  int feeds, drains, source, keeps;  // Its input's pipe, its output's, the file that is read and the one that is written; -1 none.
  long source_run, began, ended;
  int source_ended, wanted, told, live;
  char piece[PIECE];
  size_t piece_at, piece_size;
  box_state state;
};

static long now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static void shut(int *descriptor) {
  if (*descriptor >= 0) close(*descriptor);
  *descriptor = -1;
}

static void say(int number, const box_state *s, const char *path) {
  char name[128], whole[128];
  snprintf(name, sizeof name, CABLES "/%d/run.new", number);
  snprintf(whole, sizeof whole, CABLES "/%d/run", number);
  FILE *file = fopen(name, "w");
  if (file == NULL) return;
  fprintf(file, "%ld %s %d %ld %ld %s\n", s->run, s->runs ? "runs" : "ended", s->code, s->in, s->out, path);
  fclose(file);
  rename(name, whole);
}

// How NUMBER stands; 0 where it has said nothing yet.
static int hear(int number, long *run, int *ended, char *path, size_t room) {
  char name[128], line[4200], state[16];
  snprintf(name, sizeof name, CABLES "/%d/run", number);
  FILE *file = fopen(name, "r");
  if (file == NULL) return 0;
  const int read = fgets(line, sizeof line, file) != NULL;
  fclose(file);
  int code, at = 0;
  long in, out;
  if (!read || sscanf(line, "%ld %15s %d %ld %ld %n", run, state, &code, &in, &out, &at) < 5 || at == 0) return 0;
  line[strcspn(line, "\n")] = 0;
  snprintf(path, room, "%s", line + at);
  *ended = strcmp(state, "ended") == 0;
  return 1;
}

static void folder(int number) {
  char name[64];
  mkdir(CABLES, 0777);
  snprintf(name, sizeof name, CABLES "/%d", number);
  mkdir(name, 0777);
}

box *box_make(int number) {
  signal(SIGPIPE, SIG_IGN);
  box *b = calloc(1, sizeof *b);
  if (b == NULL) return NULL;
  b->number = number;
  b->line = strdup("");
  b->feeds = b->drains = b->source = b->keeps = -1;
  folder(number);
  return b;
}

static void stop(box *b) {
  shut(&b->feeds);
  shut(&b->drains);
  shut(&b->source);
  shut(&b->keeps);
  if (b->child > 0) {
    const int how = b->live ? SIGKILL : SIGTERM;  // A live one may stand still: it would never end otherwise.
    if (kill(-b->child, how) != 0) kill(b->child, how);
    waitpid(b->child, NULL, 0);
  }
  b->child = b->state.pid = 0;
  b->state.runs = 0;
}

// Whether LINE is one command: the shell then becomes it, and what `ps` shows and `kill` ends is the command.
static int single(const char *line) {
  const size_t first = strcspn(line, " ");
  return strpbrk(line, "|&;<>()$`{}\n") == NULL && memchr(line, '=', first) == NULL;
}

static void start(box *b) {
  stop(b);
  if (b->out[0]) unlink(b->out);  // Who still reads it has it open.
  b->wanted = 0;
  b->told = 0;
  b->source_ended = 0;
  b->piece_at = b->piece_size = 0;
  b->state.in = b->state.out = b->state.took = 0;
  b->state.code = 0;
  b->state.run++;
  b->began = now();
  if (!b->live) {
    snprintf(b->out, sizeof b->out, CABLES "/%d/out.%ld", b->number, b->state.run);
    b->keeps = open(b->out, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0666);
  }
  if (b->line[0] == 0) return;
  if (b->from) {
    char path[4096];
    int ended;
    if (!hear(b->from, &b->source_run, &ended, path, sizeof path)) {
      b->source_run = 0;
      return;  // Once it has something.
    }
    b->source = open(path, O_RDONLY | O_CLOEXEC);
    setenv("IN", path, 1);  // For a command that has to seek in it, as a film's: it reads the file, not the pipe.
  }
  int in[2], out[2];
  if (pipe2(in, O_CLOEXEC) != 0) return;
  if (pipe2(out, O_CLOEXEC) != 0) {
    close(in[0]);
    close(in[1]);
    return;
  }
  char said[128];
  snprintf(said, sizeof said, CABLES "/%d/said", b->number);
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, in[0], 0);
  posix_spawn_file_actions_adddup2(&actions, out[1], 1);
  posix_spawn_file_actions_addopen(&actions, 2, said, O_WRONLY | O_CREAT | O_TRUNC, 0666);
  posix_spawnattr_t how;
  posix_spawnattr_init(&how);
  posix_spawnattr_setpgroup(&how, 0);
  sigset_t plain;
  sigemptyset(&plain);
  sigaddset(&plain, SIGPIPE);
  posix_spawnattr_setsigdefault(&how, &plain);
  posix_spawnattr_setflags(&how, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF);
  char *line = NULL;
  if (asprintf(&line, "%s%s", single(b->line) ? "exec " : "", b->line) < 0) return;
  char *arguments[] = {"sh", "-c", line, NULL};
  int failed = posix_spawn(&b->child, "/bin/sh", &actions, &how, arguments, environ);
  if (failed == ENOTSUP) {  // Dolly has no process groups: the shell alone is ended, its commands by their pipes.
    posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSIGDEF);
    failed = posix_spawn(&b->child, "/bin/sh", &actions, &how, arguments, environ);
  }
  posix_spawn_file_actions_destroy(&actions);
  posix_spawnattr_destroy(&how);
  free(line);
  close(in[0]);
  close(out[1]);
  b->feeds = in[1];
  b->drains = out[0];
  fcntl(b->feeds, F_SETFL, O_NONBLOCK);
  fcntl(b->drains, F_SETFL, O_NONBLOCK);
  if (failed) {
    b->child = 0;
    b->state.code = 127;
    shut(&b->feeds);
    shut(&b->drains);
    return;
  }
  b->state.runs = 1;
  b->state.pid = b->child;
  if (b->source < 0 && !b->live) shut(&b->feeds);
}

void box_live(box *b, const char *line) {
  free(b->line);
  b->line = strdup(line);
  b->from = 0;
  b->live = 1;
  start(b);
}

long box_take(box *b, void *into, long most) {
  if (b->drains < 0) return -1;
  const ssize_t got = read(b->drains, into, (size_t)most);
  if (got < 0) return errno == EAGAIN || errno == EINTR ? 0 : -1;
  if (got == 0) {
    shut(&b->drains);
    return -1;
  }
  b->state.out += got;
  return got;
}

long box_put(box *b, const void *from, long size) {
  if (b->feeds < 0) return -1;
  const ssize_t put = write(b->feeds, from, (size_t)size);
  if (put < 0 && (errno == EAGAIN || errno == EINTR)) return 0;
  if (put < 0) {
    shut(&b->feeds);
    return -1;
  }
  b->state.in += put;
  return put;
}

void box_no_input(box *b) { shut(&b->feeds); }

void box_no_reader(box *b) { shut(&b->drains); }

// Whether it has ended since; what it put out before can still be taken.
static int live_turn(box *b) {
  int status;
  if (!b->state.runs) return 0;
  b->state.took = now() - b->began;
  if (waitpid(b->child, &status, WNOHANG) != b->child) return 0;
  b->state.code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
  b->child = b->state.pid = b->state.runs = 0;
  shut(&b->feeds);
  return 1;
}

void box_set(box *b, const char *line, int from) {
  if (strcmp(line, b->line) == 0 && from == b->from && b->state.run) return;
  free(b->line);
  b->line = strdup(line);
  b->from = from;
  b->wanted = 1;
  char name[128];
  snprintf(name, sizeof name, CABLES "/%d/line", b->number);
  FILE *file = fopen(name, "w");
  if (file == NULL) return;
  fprintf(file, "%d\n%s\n", from, line);
  fclose(file);
}

void box_again(box *b) { b->wanted = 1; }

// What it reads, from the file into its pipe, as far as the pipe takes it.
static int feed(box *b) {
  int moved = 0;
  while (b->feeds >= 0) {
    if (b->piece_at == b->piece_size) {
      const ssize_t got = read(b->source, b->piece, PIECE);
      if (got <= 0) {
        if (b->source_ended) shut(&b->feeds);
        return moved;
      }
      b->piece_at = 0;
      b->piece_size = (size_t)got;
    }
    const ssize_t put = write(b->feeds, b->piece + b->piece_at, b->piece_size - b->piece_at);
    if (put < 0 && (errno == EAGAIN || errno == EINTR)) return moved;
    if (put < 0) {  // It wants no more: head does that.
      shut(&b->feeds);
      return 1;
    }
    b->piece_at += (size_t)put;
    b->state.in += put;
    moved = 1;
  }
  return moved;
}

static int drain(box *b) {
  static char piece[PIECE];
  int moved = 0;
  for (int n = 0; b->drains >= 0 && n < 64; n++) {
    const ssize_t got = read(b->drains, piece, sizeof piece);
    if (got < 0) return moved;
    if (got == 0) {
      shut(&b->drains);
      return 1;
    }
    for (ssize_t at = 0; at < got;) {
      const ssize_t put = write(b->keeps, piece + at, (size_t)(got - at));
      if (put <= 0) break;
      at += put;
    }
    b->state.out += got;
    moved = 1;
  }
  return moved;
}

int box_turn(box *b) {
  if (b->live) return live_turn(b);
  if (b->from) {
    char path[4096];
    long run;
    int ended;
    if (hear(b->from, &run, &ended, path, sizeof path)) {
      if (run != b->source_run) b->wanted = 1;
      else if (ended) b->source_ended = 1;
    }
  }
  int changed = 0;
  if (b->wanted && (!b->state.runs || now() - b->began > PATIENCE)) {
    start(b);
    changed = 1;
  }
  if (b->state.runs) {
    // Until neither moves any more: a short run is over in one turn.
    for (int n = 0; n < 16; n++) {
      const int fed = feed(b), drained = drain(b);
      if (!fed && !drained) break;
      changed = 1;
    }
    b->state.took = now() - b->began;
    int status;
    if (b->drains < 0 && waitpid(b->child, &status, WNOHANG) == b->child) {
      b->state.code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
      b->child = 0;
      stop(b);
      changed = 1;
    }
  }
  if (changed || !b->told) say(b->number, &b->state, b->out);
  b->told = 1;
  return changed;
}

void box_look(const box *b, box_state *into) { *into = b->state; }

const char *box_out(const box *b) { return b->out; }

void box_end(box *b) {
  stop(b);
  char name[128];
  snprintf(name, sizeof name, CABLES "/%d/run", b->number);
  unlink(name);
  unlink(b->out);
  free(b->line);
  free(b);
}

void box_pours(int number, const char *path) {
  static long run;
  struct stat file;
  if (stat(path, &file) != 0) return;
  folder(number);
  const box_state state = {.run = ++run, .out = file.st_size};
  say(number, &state, path);
}

/* A line of /tmp/shakira/command, for the house that shows this program's window. Whether there is one. */
int house_told(const char *line) {
  FILE *file = fopen("/tmp/shakira/pid", "r");
  int pid = 0;
  if (!file) return 0;
  if (fscanf(file, "%d", &pid) != 1) pid = 0;
  fclose(file);
  if (pid <= 0 || strchr(line, '\n') || !(file = fopen("/tmp/shakira/command", "a"))) return 0;
  fprintf(file, "%s\n", line);
  return fclose(file) == 0 && kill(pid, SIGUSR1) == 0;
}
