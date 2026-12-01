/* The ABI Dolly's libc headers state, checked at compile time against the
 * process contract (libc/build-host.sh compiles it with -fsyntax-only). */
#include <dolly/process.h>
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stddef.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <time.h>

#define SAME(name) _Static_assert(name == DOLLY_PROCESS_##name, #name " is the contract's");

/* Every error number of the contract, and no other at those numbers. */
SAME(E2BIG) SAME(EACCES) SAME(EADDRINUSE) SAME(EADDRNOTAVAIL) SAME(EAFNOSUPPORT) SAME(EAGAIN)
SAME(EALREADY) SAME(EBADF) SAME(EBADMSG) SAME(EBUSY) SAME(ECANCELED) SAME(ECHILD)
SAME(ECONNABORTED) SAME(ECONNREFUSED) SAME(ECONNRESET) SAME(EDEADLK) SAME(EDESTADDRREQ)
SAME(EDOM) SAME(EDQUOT) SAME(EEXIST) SAME(EFAULT) SAME(EFBIG) SAME(EHOSTUNREACH) SAME(EIDRM)
SAME(EILSEQ) SAME(EINPROGRESS) SAME(EINTR) SAME(EINVAL) SAME(EIO) SAME(EISCONN) SAME(EISDIR)
SAME(ELOOP) SAME(EMFILE) SAME(EMLINK) SAME(EMSGSIZE) SAME(EMULTIHOP) SAME(ENAMETOOLONG)
SAME(ENETDOWN) SAME(ENETRESET) SAME(ENETUNREACH) SAME(ENFILE) SAME(ENOBUFS) SAME(ENODEV)
SAME(ENOENT) SAME(ENOEXEC) SAME(ENOLCK) SAME(ENOLINK) SAME(ENOMEM) SAME(ENOMSG) SAME(ENOPROTOOPT)
SAME(ENOSPC) SAME(ENOSYS) SAME(ENOTCONN) SAME(ENOTDIR) SAME(ENOTEMPTY) SAME(ENOTRECOVERABLE)
SAME(ENOTSOCK) SAME(ENOTTY) SAME(ENXIO) SAME(EOVERFLOW) SAME(EOWNERDEAD) SAME(EPERM) SAME(EPIPE)
SAME(EPROTO) SAME(EPROTONOSUPPORT) SAME(EPROTOTYPE) SAME(ERANGE) SAME(EROFS) SAME(ESPIPE)
SAME(ESRCH) SAME(ESTALE) SAME(ETIMEDOUT) SAME(ETXTBSY) SAME(EXDEV) SAME(ENODATA) SAME(ENOTSUP)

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

/* The widest alignment is long double's: 16 for the WebAssembly C ABI, 8 under
 * the Emscripten triple programs are compiled with until the compiler has
 * Dolly's (DESIGN.md step 10). */
_Static_assert(_Alignof(max_align_t) == _Alignof(long double), "max_align_t is long double's");
