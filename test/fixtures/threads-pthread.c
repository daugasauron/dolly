#define _GNU_SOURCE
#include <pthread.h>
#include <sys/stat.h>
#include <ftw.h>
#include <semaphore.h>
#include <stdatomic.h>
#include <assert.h>
#include <sched.h>
#include <errno.h>
#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>
#include <threads.h>
#include <string.h>
#include <dlfcn.h>
#include <dolly/runtime.h>
#include <signal.h>
#include <fcntl.h>
#include <poll.h>
#include <time.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <spawn.h>

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_barrier_t barrier;
static pthread_once_t once = PTHREAD_ONCE_INIT;
static pthread_key_t key;
static sem_t done;
static atomic_int destroyed;
static int count, initialized;
static int main_tid, main_pid;
static int shared_fd;
static pthread_mutex_t robust, inherited;
static atomic_int busy_ready;
static _Thread_local int local = 17;
static volatile sig_atomic_t caught_tid;
static void caught(int number) { assert(number == SIGTERM); caught_tid = gettid(); }
static void *signal_joiner(void *unused) {
  (void)unused;
  usleep(20000);
  assert(dolly_kill(getpid(), SIGTERM) == 0);
  /* The main thread takes the signal while it waits in pthread_join. */
  for (int i = 0; i < 2000 && !caught_tid; ++i) usleep(1000);
  return caught_tid ? (void *)321 : NULL;
}
static volatile sig_atomic_t child_signals;
static void child_exited(int number) { assert(number == SIGCHLD); child_signals = 1; }
static void *spawn_child(void *unused) {
  (void)unused;
  pid_t child;
  char *argv[] = {"true", NULL};
  assert(posix_spawnp(&child, "true", NULL, NULL, argv, environ) == 0);
  /* The kernel's SIGCHLD also reaches the main thread inside pthread_join. */
  for (int i = 0; i < 2000 && !child_signals; ++i) usleep(1000);
  assert(waitpid(child, NULL, 0) == child);
  return child_signals ? (void *)1 : NULL;
}
static int ping[2], pong[2];
/* Echoes bytes until a zero, waiting in poll like an async runtime's I/O driver. */
static void *echo(void *unused) {
  (void)unused;
  struct pollfd readable = {ping[0], POLLIN, 0};
  unsigned char byte = 1;
  while (byte && poll(&readable, 1, -1) == 1 && read(ping[0], &byte, 1) == 1) assert(write(pong[1], &byte, 1) == 1);
  return NULL;
}
static void *leave_locked(void *unused) { (void)unused; assert(pthread_mutex_lock(&robust) == 0); return NULL; }
static atomic_int robust_held, robust_waiting;
/* Ends holding the robust mutex once two other threads wait for it. */
static void *leave_waited_for(void *unused) {
  (void)unused;
  assert(pthread_mutex_lock(&robust) == 0);
  atomic_store(&robust_held, 1);
  while (atomic_load(&robust_waiting) < 2) usleep(1000);
  usleep(20000);
  return NULL;
}
/* Takes the robust mutex within five seconds, making it consistent if its owner left it. */
static void *take_robust(void *unused) {
  (void)unused;
  struct timespec deadline;
  assert(clock_gettime(CLOCK_REALTIME, &deadline) == 0);
  deadline.tv_sec += 5;
  atomic_fetch_add(&robust_waiting, 1);
  int locked = pthread_mutex_timedlock(&robust, &deadline);
  if (locked == EOWNERDEAD) locked = pthread_mutex_consistent(&robust);
  return locked == 0 && pthread_mutex_unlock(&robust) == 0 ? (void *)1 : NULL;
}
static void *take_inherited(void *unused) {
  (void)unused;
  return pthread_mutex_lock(&inherited) == 0 && pthread_mutex_unlock(&inherited) == 0 ? (void *)1 : NULL;
}
static void *busy(void *unused) {
  (void)unused;
  atomic_fetch_add(&busy_ready, 1);
  for (;;) atomic_signal_fence(memory_order_seq_cst);
}

/* The stack pthread_getattr_np reports holds the caller's frame, the main thread's too (CPython
   sizes its C recursion limit by it). */
static int on_own_stack(void) {
  pthread_attr_t attributes;
  void *stack;
  size_t size;
  char here;
  if (pthread_getattr_np(pthread_self(), &attributes) || pthread_attr_getstack(&attributes, &stack, &size)) return 0;
  pthread_attr_destroy(&attributes);
  return &here >= (char *)stack && &here < (char *)stack + size;
}

static void initialize(void) { ++initialized; }
static void destroy(void *value) { assert(value == (void *)29); atomic_fetch_add(&destroyed, 1); }
static void *detached(void *argument) {
  assert(sem_post(&done) == 0);
  return argument;
}
static int c11(void *argument) { return (int)(long)argument; }
static void *last_thread(void *argument) {
  (void)argument;
  usleep(10000);
  FILE *file = fopen("/tmp/last-thread", "w");
  assert(file);
  fputs("survived main", file);
  assert(fclose(file) == 0);
  return NULL;
}

static void *work(void *argument) {
  long id = (long)argument;
  assert(local == 17);
  local = (int)id;
  errno = (int)id + 100;
  assert(gettid() != main_tid && getpid() == main_pid && on_own_stack());
  assert(pthread_once(&once, initialize) == 0);
  assert(pthread_setspecific(key, (void *)29) == 0);
  unsigned char *mapped = mmap(NULL, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  assert(mapped != MAP_FAILED);
  memset(mapped, id, 65536);
  if (id == 1) assert(chdir("/tmp") == 0);
  int rc = pthread_barrier_wait(&barrier);
  assert(rc == 0 || rc == PTHREAD_BARRIER_SERIAL_THREAD);
  char cwd[32];
  assert(getcwd(cwd, sizeof(cwd)) && !strcmp(cwd, "/tmp"));
  for (int i = 0; i < 16; ++i) { unsigned char byte = id; assert(write(shared_fd, &byte, 1) == 1); }
  assert(mapped[0] == id && mapped[65535] == id && munmap(mapped, 65536) == 0);
  errno = (int)id + 100;
  for (int i = 0; i < 1000; ++i) {
    size_t size = 65536 + (size_t)i;
    unsigned char *memory = malloc(size);
    assert(memory);
    memory[0] = id; memory[size - 1] = id + 1;
    pthread_mutex_lock(&lock);
    ++count;
    pthread_mutex_unlock(&lock);
    assert(memory[0] == id && memory[size - 1] == id + 1);
    free(memory);
  }
  assert(local == id && errno == id + 100);
  assert(sem_post(&done) == 0);
  return (void *)(id + 30);
}

static int walked;
static int count_walked(const char *path, const struct stat *status, int type) {
  (void)path; (void)status; (void)type;
  return ++walked > 2;
}

/* This process's memory in use, as /proc/memory gives it, or 0. */
static unsigned long long memory_in_use(void) {
  FILE *list = fopen("/proc/memory", "r");
  unsigned long long bytes = 0;
  int pid;
  for (char line[64]; list != NULL && fgets(line, sizeof(line), list) != NULL;) {
    if (sscanf(line, "%d %llu", &pid, &bytes) == 2 && pid == getpid()) break;
    bytes = 0;
  }
  if (list != NULL) fclose(list);
  return bytes;
}

/* /proc/memory's figure for this process once it is at least `least`, which the page hands the
   kernel once a second; 0 if it is not within five seconds. */
static unsigned long long memory_reaching(unsigned long long least) {
  for (int tenth = 0; tenth < 50; ++tenth) {
    unsigned long long bytes = memory_in_use();
    if (bytes >= least && bytes > 0) return bytes;
    usleep(100000);
  }
  return 0;
}

// A frame larger than the 256 MiB the libc once capped a thread's stack at.
static void *deep_stack(void *unused) {
  (void)unused;
  volatile char frame[384 << 20];
  frame[0] = 1;
  frame[sizeof frame - 1] = 2;
  return (void *)(uintptr_t)(frame[0] + frame[sizeof frame - 1]);
}

int main(int argc, char **argv) {
  main_tid = gettid(); main_pid = getpid();
  assert(sched_yield() == 0);
  if (argc > 1 && strcmp(argv[1], "--main-exit") == 0) {
    pthread_t child;
    assert(pthread_create(&child, NULL, last_thread, NULL) == 0);
    pthread_exit(NULL);
  }
  if (argc > 1 && strcmp(argv[1], "--busy") == 0) {
    pthread_t children[2];
    for (int i = 0; i < 2; ++i) assert(pthread_create(children + i, NULL, busy, NULL) == 0);
    while (atomic_load(&busy_ready) != 2) {}
    puts("THREADS-BUSY");fflush(stdout);
    pthread_join(children[0], NULL);
    abort();
  }
  assert(sysconf(_SC_NPROCESSORS_ONLN) > 1 && on_own_stack());
  shared_fd = open("/tmp/thread-shared-fd", O_CREAT | O_TRUNC | O_RDWR, 0600);
  assert(shared_fd >= 0);
  pthread_t workers[4];
  assert(pthread_barrier_init(&barrier, NULL, 4) == 0);
  assert(pthread_key_create(&key, destroy) == 0);
  assert(sem_init(&done, 0, 0) == 0);
  for (long i = 0; i < 4; ++i) assert(pthread_create(&workers[i], NULL, work, (void *)(i + 1)) == 0);
  for (long i = 0; i < 4; ++i) {
    assert(sem_wait(&done) == 0);
    void *result;
    assert(pthread_join(workers[i], &result) == 0 && result == (void *)(i + 31));
  }
  assert(count == 4000 && initialized == 1 && atomic_load(&destroyed) == 4 && local == 17);
  assert(lseek(shared_fd, 0, SEEK_CUR) == 64 && lseek(shared_fd, 0, SEEK_SET) == 0);
  unsigned char bytes[64]; int counts[5] = {0};
  assert(read(shared_fd, bytes, sizeof(bytes)) == sizeof(bytes) && close(shared_fd) == 0);
  for (int i = 0; i < 64; ++i) { assert(bytes[i] >= 1 && bytes[i] <= 4); ++counts[bytes[i]]; }
  for (int i = 1; i <= 4; ++i) assert(counts[i] == 16);
  assert(pthread_key_delete(key) == 0);
  assert(pthread_barrier_destroy(&barrier) == 0);
  pthread_attr_t attr;
  assert(pthread_attr_init(&attr) == 0 && pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED) == 0);
  uintptr_t before = (uintptr_t)sbrk(0);
  for (int i = 0; i < 300; ++i) {
    pthread_t child;
    assert(pthread_create(&child, &attr, detached, NULL) == 0);
    assert(sem_wait(&done) == 0);
  }
  assert((uintptr_t)sbrk(0) - before < 64 * 1024 * 1024);
  assert(pthread_attr_destroy(&attr) == 0 && sem_destroy(&done) == 0);
  // A stack as large as memory allows, with no cap of the libc's own.
  pthread_t deep;
  void *deep_result;
  assert(pthread_attr_init(&attr) == 0 && pthread_attr_setstacksize(&attr, (size_t)512 << 20) == 0);
  assert(pthread_create(&deep, &attr, deep_stack, NULL) == 0 && pthread_attr_destroy(&attr) == 0);
  assert(pthread_join(deep, &deep_result) == 0 && deep_result == (void *)3);
  thrd_t thread;
  int result;
  assert(thrd_create(&thread, c11, (void *)123) == thrd_success);
  assert(thrd_join(thread, &result) == thrd_success && result == 123);
  assert(thrd_sleep(&(struct timespec){.tv_nsec = 1000000}, NULL) == 0);
  struct sigaction action = {.sa_handler = caught};
  assert(sigaction(SIGTERM, &action, NULL) == 0);
  pthread_t sender;
  void *joined;
  assert(pthread_create(&sender, NULL, signal_joiner, NULL) == 0);
  assert(pthread_join(sender, &joined) == 0 && joined == (void *)321);
  assert(caught_tid == main_tid);
  struct sigaction on_child = {.sa_handler = child_exited};
  assert(sigaction(SIGCHLD, &on_child, NULL) == 0);
  assert(pthread_create(&sender, NULL, spawn_child, NULL) == 0);
  assert(pthread_join(sender, &joined) == 0 && joined);
  /* A robust mutex its owner left, without and with priority inheritance. */
  for (int protocol = PTHREAD_PRIO_NONE; protocol <= PTHREAD_PRIO_INHERIT; ++protocol) {
    pthread_mutexattr_t mutex_attr;
    assert(pthread_mutexattr_init(&mutex_attr) == 0);
    assert(pthread_mutexattr_setrobust(&mutex_attr, PTHREAD_MUTEX_ROBUST) == 0);
    assert(pthread_mutexattr_setprotocol(&mutex_attr, protocol) == 0);
    assert(pthread_mutex_init(&robust, &mutex_attr) == 0);
    assert(pthread_create(&sender, NULL, leave_locked, NULL) == 0 && pthread_join(sender, NULL) == 0);
    assert(pthread_mutex_lock(&robust) == EOWNERDEAD && pthread_mutex_consistent(&robust) == 0);
    assert(pthread_mutex_unlock(&robust) == 0 && pthread_mutex_destroy(&robust) == 0);
    /* Its owner ends while two threads wait for it: each takes it in turn. */
    pthread_t takers[2];
    atomic_store(&robust_held, 0);
    atomic_store(&robust_waiting, 0);
    assert(pthread_mutex_init(&robust, &mutex_attr) == 0);
    assert(pthread_create(&sender, NULL, leave_waited_for, NULL) == 0);
    while (!atomic_load(&robust_held)) usleep(1000);
    for (int i = 0; i < 2; ++i) assert(pthread_create(&takers[i], NULL, take_robust, NULL) == 0);
    assert(pthread_join(sender, NULL) == 0);
    for (int i = 0; i < 2; ++i) assert(pthread_join(takers[i], &joined) == 0 && joined);
    assert(pthread_mutex_destroy(&robust) == 0);
    assert(pthread_mutexattr_destroy(&mutex_attr) == 0);
  }
  /* A priority-inheritance mutex another thread waits for. */
  pthread_mutexattr_t inheriting;
  assert(pthread_mutexattr_init(&inheriting) == 0);
  assert(pthread_mutexattr_setprotocol(&inheriting, PTHREAD_PRIO_INHERIT) == 0);
  assert(pthread_mutex_init(&inherited, &inheriting) == 0 && pthread_mutex_lock(&inherited) == 0);
  assert(pthread_create(&sender, NULL, take_inherited, NULL) == 0);
  usleep(20000);
  assert(pthread_mutex_trylock(&inherited) == EBUSY);
  assert(pthread_mutex_unlock(&inherited) == 0 && pthread_join(sender, &joined) == 0 && joined);
  /* A pipe write wakes the thread blocked on it at once, not at a scheduler tick. */
  assert(pipe(ping) == 0 && pipe(pong) == 0);
  assert(pthread_create(&sender, NULL, echo, NULL) == 0);
  /* A vfork child would rewrite the descriptors the other threads use. */
  errno = 0;
  assert(vfork() == -1 && errno == ENOSYS);
  struct timespec started, finished;
  assert(clock_gettime(CLOCK_MONOTONIC, &started) == 0);
  for (unsigned char byte = 100; byte; --byte) {
    unsigned char echoed;
    assert(write(ping[1], &byte, 1) == 1 && read(pong[0], &echoed, 1) == 1 && echoed == byte);
  }
  assert(clock_gettime(CLOCK_MONOTONIC, &finished) == 0);
  assert(write(ping[1], "", 1) == 1 && pthread_join(sender, NULL) == 0);
  assert((finished.tv_sec - started.tv_sec) * 1000 + (finished.tv_nsec - started.tv_nsec) / 1000000 < 500);
  errno = 0;
  assert(dlopen(NULL, RTLD_NOW) == NULL && errno == ENOSYS);
  /* Dolly keeps no thread names, and a thread has no affinity to read. */
  char name[16];
  assert(pthread_getname_np(pthread_self(), name, sizeof(name)) == ENOSYS &&
         pthread_setname_np(pthread_self(), "named") == ENOSYS);
  cpu_set_t cpus;
  CPU_ZERO(&cpus);
  CPU_SET(1, &cpus);
  CPU_SET(3, &cpus);
  assert(CPU_COUNT(&cpus) == 2 && pthread_getaffinity_np(pthread_self(), sizeof(cpus), &cpus) == ENOSYS);
  /* ftw calls its three-argument callback for the directory and its entry. */
  assert(mkdir("/tmp/threads-ftw", 0700) == 0 || errno == EEXIST);
  FILE *entry = fopen("/tmp/threads-ftw/entry", "w");
  assert(entry && fclose(entry) == 0 && ftw("/tmp/threads-ftw", count_walked, 4) == 0 && walked == 2);
  {
    /* /proc/memory gives a threaded program's heap break, not its memory's size, which is
       its maximum: once the break moves 16 MiB, the figure reaches it. */
    unsigned long long first = memory_reaching(1);
    assert(first > 0 && first < (1ull << 30));
    assert(sbrk(16 << 20) != (void *)-1);
    unsigned long long now = (uintptr_t)sbrk(0);
    assert(memory_reaching(now) >= now);
  }
  puts("PTHREAD-OK mutex barrier semaphore once TLS errno TSD allocator detach C11");
  return 0;
}
