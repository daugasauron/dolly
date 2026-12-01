/* Threads over threads@0, a Worker each (host/threads/): what the replaced
 * lifecycle files share (pthread_create.c, pthread_join.c, pthread_detach.c). */
#include <dolly/threads-abi.h>
#include "pthread_impl.h"

/* The threads@0 client (host/threads/client.c), which cc -pthread links. */
weak int dolly_thread_spawn(uint64_t argument);
weak int dolly_thread_wait(uint32_t tid, uint32_t flags, uint64_t *result);
weak _Noreturn void dolly_thread_exit(uint64_t result);

/* A thread's block: its record, its WebAssembly thread-local storage, its
 * thread-specific data and its stack. The main thread has none (map_base 0). */
struct thread_block {
	uintptr_t stack_top; /* The first word, which thread_start.S reads. */
	struct pthread thread;
	void *(*entry)(void *);
	void *argument;
	void *tls;
	uint64_t mask;
	int host_tid, detached, finished, joining, c11;
	struct thread_block *garbage_next;
	/* The futex word this thread waits on, or NULL (__dolly_threads_end). */
	volatile void *volatile waiting;
};

hidden struct thread_block *__dolly_block(pthread_t thread);
/* Frees the blocks of detached threads that have ended. */
hidden void __dolly_reap_detached(void);
/* A detached thread that has ended, freed by __dolly_reap_detached. */
hidden void __dolly_discard(struct thread_block *item);
