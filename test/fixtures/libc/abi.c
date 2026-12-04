/* The ABI Dolly's libc headers state, checked at compile time against the
 * process contract (test/cases/libc.json compiles it with -fsyntax-only; the
 * error numbers scripts/build.sh checks). */
#include <dolly/process.h>
#include <pthread.h>
#include <signal.h>
#include <stddef.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <time.h>

#define SAME(name) _Static_assert(name == DOLLY_PROCESS_##name, #name " is the contract's");

/* The signals the kernel numbers. */
SAME(SIGHUP) SAME(SIGINT) SAME(SIGQUIT) SAME(SIGABRT) SAME(SIGKILL) SAME(SIGUSR1) SAME(SIGUSR2)
SAME(SIGPIPE) SAME(SIGALRM) SAME(SIGTERM) SAME(SIGCHLD) SAME(SIGWINCH)

#define SIZE(type, size) _Static_assert(sizeof(type) == size, "sizeof(" #type ") is " #size);

/* musl's generic 64-bit layouts. */
SIZE(void *, 8) SIZE(long, 8) SIZE(wchar_t, 4) SIZE(time_t, 8) SIZE(off_t, 8) SIZE(clock_t, 8)
SIZE(suseconds_t, 8) SIZE(dev_t, 8) SIZE(ino_t, 8) SIZE(nlink_t, 4) SIZE(blksize_t, 4)
SIZE(blkcnt_t, 8) SIZE(struct stat, 128) SIZE(struct timespec, 16) SIZE(struct timeval, 16)
SIZE(pthread_attr_t, 56) SIZE(pthread_mutex_t, 40) SIZE(sigset_t, 128) SIZE(struct rlimit, 16)
_Static_assert((char)-1 < 0, "char is signed");
_Static_assert(offsetof(struct stat, st_size) == 48, "st_size follows the generic layout");

/* The widest alignment is long double's. */
_Static_assert(_Alignof(max_align_t) == _Alignof(long double), "max_align_t is long double's");
