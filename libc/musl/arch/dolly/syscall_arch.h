/* musl's system calls on Dolly. syscalls.def lists the calls Dolly implements,
 * each a function __dolly_sys_NAME over the process contract (src/dolly/).
 * musl names every call with a constant number, so the switch below folds to a
 * direct call of one function, or to ENOSYS for a call that is not listed:
 * nothing is dispatched at run time and nothing unused is linked. */
#define __SYSCALL_LL_E(x) (x)
#define __SYSCALL_LL_O(x) (x)
#define IPC_64 0

#define __dolly_parameters_0 void
#define __dolly_parameters_1 long
#define __dolly_parameters_2 long, long
#define __dolly_parameters_3 long, long, long
#define __dolly_parameters_4 long, long, long, long
#define __dolly_parameters_5 long, long, long, long, long
#define __dolly_parameters_6 long, long, long, long, long, long
#define __dolly_arguments_0
#define __dolly_arguments_1 a
#define __dolly_arguments_2 a, b
#define __dolly_arguments_3 a, b, c
#define __dolly_arguments_4 a, b, c, d
#define __dolly_arguments_5 a, b, c, d, e
#define __dolly_arguments_6 a, b, c, d, e, f

#define SYSCALL(name, arity) \
	__attribute__((__visibility__("hidden"))) long __dolly_sys_##name(__dolly_parameters_##arity);
#include "syscalls.def"
#undef SYSCALL

static inline __attribute__((__always_inline__))
long __syscall6(long n, long a, long b, long c, long d, long e, long f)
{
	switch (n) {
#define SYSCALL(name, arity) case SYS_##name: return __dolly_sys_##name(__dolly_arguments_##arity);
#include "syscalls.def"
#undef SYSCALL
	}
	return -ENOSYS;
}

static inline __attribute__((__always_inline__)) long __syscall0(long n)
{
	return __syscall6(n, 0, 0, 0, 0, 0, 0);
}
static inline __attribute__((__always_inline__)) long __syscall1(long n, long a)
{
	return __syscall6(n, a, 0, 0, 0, 0, 0);
}
static inline __attribute__((__always_inline__)) long __syscall2(long n, long a, long b)
{
	return __syscall6(n, a, b, 0, 0, 0, 0);
}
static inline __attribute__((__always_inline__)) long __syscall3(long n, long a, long b, long c)
{
	return __syscall6(n, a, b, c, 0, 0, 0);
}
static inline __attribute__((__always_inline__)) long __syscall4(long n, long a, long b, long c, long d)
{
	return __syscall6(n, a, b, c, d, 0, 0);
}
static inline __attribute__((__always_inline__)) long __syscall5(long n, long a, long b, long c, long d, long e)
{
	return __syscall6(n, a, b, c, d, e, 0);
}

/* No thread is cancelled (pthread_cancel refuses), so a cancellation point is
 * the call itself, resolved like any other; src/thread/dolly/__syscall_cp.c
 * replaces musl's run-time one. Hidden, as src/internal/syscall.h then
 * declares it. */
static inline __attribute__((__always_inline__, __visibility__("hidden")))
long __syscall_cp(long n, long a, long b, long c, long d, long e, long f)
{
	return __syscall6(n, a, b, c, d, e, f);
}
