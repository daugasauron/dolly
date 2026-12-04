/* Threads over threads@0, a Worker each: today's host/threads/pthreads.c on
 * musl's own struct pthread. A program linked without -pthread has neither
 * dolly_thread_start, which threads@0 calls in the new Worker, nor the
 * threads@0 client: pthread_create refuses (ENOTSUP). */
#define _GNU_SOURCE

#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include "stdio_impl.h"
#include "threads.h"
#include "../../dolly/dolly.h"

weak uint64_t dolly_thread_start(uint32_t tid, uint64_t argument);
void __wasm_init_tls(void *);
weak int __dolly_dso_wait(volatile void *address, uint32_t value, int64_t timeout);

/* As musl's: a program without stdio's streams does not link them for this. */
static FILE *volatile no_file;
weak_alias(no_file, __stdin_used);
weak_alias(no_file, __stdout_used);
weak_alias(no_file, __stderr_used);

static struct thread_block *garbage;
static volatile int thread_list_lock[1];
/* A process that ends wakes its threads that wait on a futex, and they end at
 * once: Chrome ends a Worker it terminates inside a wait, and frees the
 * process's memory, two seconds later, so a program whose idle threads wait
 * (a task pool's) held its memory past its end and into its successor's. */
static volatile int ending;
static volatile void *volatile main_waiting;

struct thread_block *__dolly_block(pthread_t thread)
{
	return (struct thread_block *)((char *)thread - offsetof(struct thread_block, thread));
}

/* The list's lock, an exchange and a wait: musl's LOCK skips locking while
 * the process looks single-threaded, which this lock must not. */
void __tl_lock(void)
{
	while (a_swap(thread_list_lock, 1)) __builtin_wasm_memory_atomic_wait32((int *)thread_list_lock, 1, -1);
}

void __tl_unlock(void)
{
	a_store(thread_list_lock, 0);
	__builtin_wasm_memory_atomic_notify((int *)thread_list_lock, 1);
}

void __tl_sync(pthread_t thread)
{
	__tl_lock();
	__tl_unlock();
}

static volatile void *volatile *waiting_of(pthread_t thread)
{
	return thread->map_base ? &__dolly_block(thread)->waiting : &main_waiting;
}

/* futex.c's: where this thread notes the word it waits on, whether the
 * process ends, and the wait for its end. */
volatile void *volatile *__dolly_waiting_slot(void)
{
	return waiting_of(__pthread_self());
}

int __dolly_threads_ending(void)
{
	return a_fetch_add(&ending, 0);
}

/* A thread of an ending process waits in the kernel for the end, whose answer
 * ends its Worker at once. It does not exit: no joiner sees it return, and no
 * handler runs (a signal's EINTR asks again). */
_Noreturn void __dolly_await_end(void)
{
	const dolly_process_clock_sleep_request forever = {DOLLY_PROCESS_CLOCK_MONOTONIC, 0, UINT64_MAX};
	for (;;) __dolly_process_raw(DOLLY_PROCESS_CLOCK_SLEEP, &forever, sizeof(forever), NULL, 0);
}

/* The process ends (exit.c): its waiting threads wake into the end. The ending
 * thread may hold the list's lock, in a call a signal ends: it does not wait
 * for it, and wakes no one if another holds it. */
void __dolly_threads_end(void)
{
	a_store(&ending, 1);
	if (a_swap(thread_list_lock, 1)) return;
	const pthread_t self = __pthread_self();
	for (pthread_t thread = self->next; thread != self; thread = thread->next) {
		volatile void *address = *waiting_of(thread);
		if (address) __builtin_wasm_memory_atomic_notify((int *)address, -1);
	}
	__tl_unlock();
}

void __dolly_discard(struct thread_block *item)
{
	item->garbage_next = garbage;
	garbage = item;
}

void __dolly_reap_detached(void)
{
	__tl_lock();
	for (struct thread_block **link = &garbage; *link;) {
		struct thread_block *item = *link;
		uint64_t result;
		if (item->host_tid && !dolly_thread_wait(item->host_tid, DOLLY_THREAD_WAIT_NONBLOCK, &result)) {
			*link = item->garbage_next;
			item->thread.self = NULL;
			free(item);
		} else link = &item->garbage_next;
	}
	__tl_unlock();
}

static void init_file_lock(FILE *file)
{
	if (file && file->lock < 0) file->lock = 0;
}

/* The first thread makes the process threaded: stdio and libc lock from now. */
static void become_threaded(void)
{
	for (FILE *file = *__ofl_lock(); file; file = file->next) init_file_lock(file);
	__ofl_unlock();
	init_file_lock(__stdin_used);
	init_file_lock(__stdout_used);
	init_file_lock(__stderr_used);
	if (!__pthread_self()->tsd) __pthread_self()->tsd = (void **)__pthread_tsd_main;
	libc.threaded = 1;
}

int __pthread_create(pthread_t *restrict result, const pthread_attr_t *restrict attributes,
                     void *(*entry)(void *), void *restrict argument)
{
	if (!dolly_thread_start || !dolly_thread_spawn) return ENOTSUP;
	if (!result || !entry) return EINVAL;
	const int c11 = attributes == __ATTRP_C11_THREAD;
	pthread_attr_t attribute = {0};
	if (attributes && !c11) attribute = *attributes;
	else attribute._a_stacksize = __default_stacksize;
	if (attribute._a_sched || attribute._a_policy || attribute._a_prio) return ENOTSUP;
	/* pthread_attr_setstacksize and _setstack bound a size as musl does; an attribute
	 * object never set up reaches here with none. */
	if (attribute._a_stacksize < PTHREAD_STACK_MIN) return EINVAL;
	/* Linear memory has no page protection. */
	if (attribute._a_guardsize) return ENOTSUP;
	if (attribute._a_stackaddr && (attribute._a_stackaddr % 16 || attribute._a_stackaddr < attribute._a_stacksize))
		return EINVAL;
	__dolly_reap_detached();
	size_t alignment = __builtin_wasm_tls_align();
	if (alignment < 16) alignment = 16;
	const size_t header = (sizeof(struct thread_block) + alignment - 1) & -alignment;
	const size_t tls_size = (__builtin_wasm_tls_size() + 15) & -16;
	const size_t tsd_size = (__pthread_tsd_size + 15) & -16;
	const size_t stack_size = (attribute._a_stacksize + 15) & -16;
	const size_t size = header + tls_size + tsd_size + (attribute._a_stackaddr ? 0 : stack_size);
	struct thread_block *item;
	if (posix_memalign((void **)&item, alignment, size)) return EAGAIN;
	/* The header, TLS and TSD start zeroed; the stack needs no zeroing, and a
	 * page of it that the thread never reaches stays untouched. */
	memset(item, 0, header + tls_size + tsd_size);
	item->tls = (char *)item + header;
	item->thread.tsd = (void **)((char *)item->tls + tls_size);
	item->stack_top = attribute._a_stackaddr ? attribute._a_stackaddr : (uintptr_t)item + size;
	item->entry = entry;
	item->c11 = c11;
	item->argument = argument;
	item->detached = attribute._a_detach != 0;
	item->thread.detach_state = item->detached ? DT_DETACHED : DT_JOINABLE;
	item->thread.stack = (void *)item->stack_top;
	item->thread.stack_size = stack_size;
	item->thread.map_base = (void *)item;
	item->thread.map_size = size;
	item->thread.self = &item->thread;
	item->thread.locale = &libc.global_locale;
	item->thread.robust_list.head = &item->thread.robust_list.head;
	__dolly_signal_mask(SIG_BLOCK, NULL, &item->mask);
	if (!libc.threaded) become_threaded();
	const pthread_t self = __pthread_self();
	__tl_lock();
	item->thread.next = self->next;
	item->thread.prev = self;
	self->next->prev = &item->thread;
	self->next = &item->thread;
	libc.need_locks = 1;
	*result = &item->thread;
	const int tid = dolly_thread_spawn((uintptr_t)item);
	if (tid > 0) {
		item->host_tid = item->thread.tid = tid;
		++libc.threads_minus_1;
	} else {
		item->thread.next->prev = self;
		self->next = item->thread.next;
		*result = NULL;
		free(item);
	}
	__tl_unlock();
	return tid > 0 ? 0 : -tid;
}

void __do_cleanup_push(struct __ptcb *callback)
{
	const pthread_t self = __pthread_self();
	callback->__next = self->cancelbuf;
	self->cancelbuf = callback;
}

void __do_cleanup_pop(struct __ptcb *callback)
{
	__pthread_self()->cancelbuf = callback->__next;
}

_Noreturn void __pthread_exit(void *result)
{
	const pthread_t self = __pthread_self();
	self->canceldisable = 1;
	while (self->cancelbuf) {
		struct __ptcb *callback = self->cancelbuf;
		self->cancelbuf = callback->__next;
		callback->__f(callback->__x);
	}
	__pthread_tsd_run_dtors();
	__tl_lock();
	/* The last thread: the process ends, as exit(0) ends it. */
	if (self->next == self) {
		__tl_unlock();
		exit(0);
	}
	/* musl keeps the robust mutexes a thread holds in its own list. */
	volatile void *volatile *head;
	while ((head = self->robust_list.head) && head != &self->robust_list.head) {
		pthread_mutex_t *mutex = (void *)((char *)head - offsetof(pthread_mutex_t, _m_next));
		self->robust_list.head = *head;
		a_swap(&mutex->_m_lock, 0x40000000);
		/* A priority-inheritance mutex marks its waiters in this word, which the swap cleared:
		 * all wake, one takes it and the others mark themselves again. */
		__wake(&mutex->_m_lock, mutex->_m_type & 8 ? -1 : 1, (mutex->_m_type & 128) ^ 128);
	}
	__do_orphaned_stdio_locks();
	self->next->prev = self->prev;
	self->prev->next = self->next;
	--libc.threads_minus_1;
	self->detach_state = DT_EXITED;
	if (self->map_base) {
		struct thread_block *item = __dolly_block(self);
		item->finished = 1;
		if (item->detached) __dolly_discard(item);
	}
	__tl_unlock();
	dolly_thread_exit((uintptr_t)result);
}

/* threads@0 calls the program's dolly_thread_start (thread_start.S) in the new
 * Worker, which sets the stack pointer and calls this. */
uint64_t __dolly_thread_main(uint32_t tid, uint64_t argument)
{
	struct thread_block *item = (void *)(uintptr_t)argument;
	__wasm_init_tls(item->tls);
	__set_thread_area(&item->thread);
	item->thread.tid = tid;
	__dolly_signal_mask(SIG_SETMASK, &item->mask, NULL);
	if (__dolly_dso_wait) __dolly_dso_wait(NULL, 0, 0);
	void *result = item->c11 ? (void *)(intptr_t)((int (*)(void *))item->entry)(item->argument)
	                         : item->entry(item->argument);
	__pthread_exit(result);
}

weak_alias(__pthread_exit, pthread_exit);
weak_alias(__pthread_create, pthread_create);
