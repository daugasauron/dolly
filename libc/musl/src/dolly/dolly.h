/* Dolly's system-call layer (src/dolly/): what its files share. */
#include <dolly/process.h>
#include <features.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>
#include "syscall.h"

struct kstat;
struct k_sigaction;
struct pollfd;
struct timespec;

/* The process's one import, unwrapped: gate.c's dolly_process_call delivers
 * the signals that interrupt it. */
hidden int64_t __dolly_process_raw(uint32_t operation, const void *request, uint64_t request_size,
                                   void *response, uint64_t capacity)
	__attribute__((import_module("dolly_process_0"), import_name("call")));

/* A path packet: HEADER of HEADER_SIZE, then PATH's bytes without the NUL. */
hidden int64_t __dolly_call_with_path(uint32_t operation, const void *header, size_t header_size,
                                      const char *path, size_t path_size, void *response, size_t capacity);
/* PATH's size, or -ENOENT, -ENAMETOOLONG, -EFAULT. */
hidden int __dolly_path_size(const char *path, size_t *size);
/* A dolly_process_path_request for DIRECTORY (AT_FDCWD or a descriptor), FLAGS and PATH. */
hidden int64_t __dolly_path_call(uint32_t operation, int directory, uint32_t flags, const char *path,
                                 void *response, size_t capacity);
hidden uint32_t __dolly_directory(int directory);

hidden long __dolly_stat(int directory, const char *path, uint32_t flags, struct kstat *metadata);
hidden long __dolly_fstat(int descriptor, struct kstat *metadata);
/* F_SETFL's status flags (O_APPEND and O_NONBLOCK) of DESCRIPTOR. */
hidden long __dolly_set_status_flags(int descriptor, int flags);
/* A descriptor the libc opened for itself: closing it leaves the process's
 * record locks on the file to its other descriptors. */
hidden long __dolly_keep_locks(int descriptor);
hidden long __dolly_poll(struct pollfd *descriptors, unsigned long count, uint64_t deadline);
hidden uint64_t __dolly_monotonic_now(void);
/* An absolute monotonic deadline TIMEOUT from now; UINT64_MAX for none. */
hidden long __dolly_deadline(const struct timespec *timeout, uint64_t *deadline);

/* Signals (gate.c): the exec state, read first; raising one in this thread;
 * the mask a wait sets for its duration (ppoll, pselect6, rt_sigsuspend). */
hidden void __dolly_signal_start(void);
hidden long __dolly_raise(int signal_number);
hidden long __dolly_mask_swap(const uint64_t *mask, uint64_t *previous);
hidden long __dolly_signal_action(int signal_number, const struct k_sigaction *action,
                                  struct k_sigaction *previous);
hidden long __dolly_signal_mask(int how, const uint64_t *set, uint64_t *previous);
hidden uint64_t __dolly_signals_pending(void);
hidden uint64_t __dolly_signals_ignored(void);
/* EXEC with this program's signal state; returns only on failure. */
hidden long __dolly_exec(dolly_process_exec_request *request, uint64_t size);
hidden long __dolly_signal_wait(uint64_t set, siginfo_t *information, uint64_t deadline);
/* A handler is over, by returning or by a jump out of it. */
hidden long __dolly_handler_finished(void);
hidden _Noreturn void __dolly_exit(int status, int signal_number);
hidden void __dolly_start_clocks(void);

/* Startup and the heap (start.c, sbrk.c), which crt1.o calls. */
hidden _Noreturn void __dolly_start(int (*main)(void));
hidden uintptr_t *__dolly_heap_break(void);
hidden void *__dolly_sbrk(intptr_t increment);
hidden void *__dolly_sbrk_aligned(intptr_t increment, uintptr_t alignment);

/* Threads (src/thread/dolly/pthread_create.c), weak where a program may have
 * none: futex.c and exit.c ask them. */
hidden volatile void *volatile *__dolly_waiting_slot(void);
hidden int __dolly_threads_ending(void);
hidden _Noreturn void __dolly_await_end(void);
hidden void __dolly_threads_end(void);
hidden uint64_t __dolly_thread_main(uint32_t tid, uint64_t argument);

/* vfork (src/process/dolly/vfork.c): set while its child runs in this
 * process. The hooks are weak: a program that never calls vfork links none of
 * them, and its flag stays clear. */
extern hidden int __dolly_vfork_child;
/* Before the child closes DESCRIPTOR, duplicates onto it or changes its flag:
 * keeps the parent's. -EBADF for a descriptor libc keeps for the parent. */
weak hidden long __dolly_vfork_keep(long descriptor);
/* After the child made DESCRIPTOR: the parent had none there. */
weak hidden void __dolly_vfork_made(long descriptor);
/* Before the child changes the working directory: remembers the parent's. */
weak hidden long __dolly_vfork_directory(void);
/* The child's setsid: the program it execs is to lead a session. */
weak hidden long __dolly_vfork_session(void);
/* The child's exec, a spawn: on success the parent resumes. */
weak hidden long __dolly_vfork_exec(const char *path, char *const argv[], char *const envp[]);
/* The child's exit without exec: the parent resumes. */
weak hidden _Noreturn void __dolly_vfork_exit(int status);
/* gate.c: the child's signal state begins (1), or the parent's is back (0). */
hidden void __dolly_vfork_signals(int begin);

static inline long __dolly_made(long descriptor)
{
	if (__dolly_vfork_child && descriptor >= 0) __dolly_vfork_made(descriptor);
	return descriptor;
}
