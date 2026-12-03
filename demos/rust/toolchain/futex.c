// Rust's standard library, built for the Emscripten OS, waits and wakes through
// Emscripten's two futex functions (library/std/src/sys/pal/unix/futex.rs). Dolly's
// libc has the futex system call instead; these give Rust its two names over it.
#define _GNU_SOURCE
#include <errno.h>
#include <stdint.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

enum { FUTEX_WAIT = 0, FUTEX_WAKE = 1 };

// 0 when woken, -EWOULDBLOCK when *address is not value, -ETIMEDOUT after milliseconds.
int emscripten_futex_wait(volatile void *address, uint32_t value, double milliseconds) {
  struct timespec limit;
  const int bounded = milliseconds < 1e15;
  if (bounded) {
    limit.tv_sec = (time_t)(milliseconds / 1000);
    limit.tv_nsec = (long)((milliseconds - (double)limit.tv_sec * 1000) * 1e6);
  }
  // syscall() takes longs: on WebAssembly an int among its variable arguments is not one.
  return syscall(SYS_futex, (long)address, (long)FUTEX_WAIT, (long)value, (long)(bounded ? &limit : NULL), 0L, 0L) == 0 ? 0 : -errno;
}

// The number of waiters woken.
int emscripten_futex_wake(volatile void *address, int count) {
  return (int)syscall(SYS_futex, (long)address, (long)FUTEX_WAKE, (long)count, 0L, 0L, 0L);
}
