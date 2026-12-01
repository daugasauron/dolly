/* mimalloc's primitives on Dolly, after its own WebAssembly (wasi) and unix
 * ones (MIT): memory from the heap's break (src/dolly/sbrk.c, which dlmalloc
 * shares and nothing gives back), aligned in one step, and a thread's heap
 * released by a thread-specific destructor when the thread ends. */
#include <errno.h>
#include <pthread.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <time.h>
#include <unistd.h>

void *__dolly_sbrk_aligned(intptr_t increment, uintptr_t alignment);

void _mi_prim_mem_init(mi_os_mem_config_t *config)
{
	config->page_size = 64 * MI_KiB;
	config->alloc_granularity = 16;
	config->has_overcommit = false;
	config->has_partial_free = false;
	config->has_virtual_reserve = false;
}

int _mi_prim_free(void *address, size_t size) { return 0; }

int _mi_prim_alloc(void *hint, size_t size, size_t alignment, bool commit, bool allow_large, bool *is_large,
                   bool *is_zero, void **address)
{
	*is_large = false;
	*is_zero = false;
	*address = __dolly_sbrk_aligned(size, alignment > 1 ? alignment : 1);
	if (*address == (void *)-1) *address = NULL;
	return *address ? 0 : ENOMEM;
}

int _mi_prim_commit(void *address, size_t size, bool *is_zero) { *is_zero = false; return 0; }
int _mi_prim_decommit(void *address, size_t size, bool *needs_recommit) { *needs_recommit = false; return 0; }
int _mi_prim_reset(void *address, size_t size) { return 0; }
int _mi_prim_reuse(void *address, size_t size) { return 0; }
int _mi_prim_protect(void *address, size_t size, bool protect) { return 0; }

int _mi_prim_alloc_huge_os_pages(void *hint, size_t size, int numa_node, bool *is_zero, void **address)
{
	*is_zero = true;
	*address = NULL;
	return ENOSYS;
}

size_t _mi_prim_numa_node(void) { return 0; }
size_t _mi_prim_numa_node_count(void) { return 1; }

mi_msecs_t _mi_prim_clock_now(void)
{
	struct timespec now;
	clock_gettime(CLOCK_MONOTONIC, &now);
	return (mi_msecs_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

void _mi_prim_process_info(mi_process_info_t *info) {}

void _mi_prim_out_stderr(const char *message)
{
	fputs(message, stderr);
}

int _mi_prim_getenv(const char *name, char *result, size_t size)
{
	if (_mi_preloading()) return -1;
	const char *value = getenv(name);
	if (!value || _mi_strnlen(value, size) >= size) return 0;
	_mi_strlcpy(result, value, size);
	return 1;
}

bool _mi_prim_random_buf(void *buffer, size_t size)
{
	return getrandom(buffer, size, 0) == (ssize_t)size;
}

static pthread_key_t heap_key = (pthread_key_t)-1;

static void thread_done(void *theap)
{
	if (theap) _mi_thread_done(theap);
}

void _mi_prim_thread_init_auto_done(void)
{
	if (pthread_key_create(&heap_key, thread_done)) heap_key = (pthread_key_t)-1;
}

void _mi_prim_thread_done_auto_done(void)
{
	if (heap_key != (pthread_key_t)-1) pthread_key_delete(heap_key);
}

void _mi_prim_thread_associate_default_theap(mi_theap_t *theap)
{
	if (heap_key != (pthread_key_t)-1) pthread_setspecific(heap_key, theap);
}

bool _mi_prim_thread_is_in_threadpool(void) { return false; }

void _mi_prim_thread_yield(void)
{
	sched_yield();
}

/* As mimalloc's prim/prim.c does for every platform: start and end with the process. */
__attribute__((constructor(101))) static void process_attach(void) { _mi_auto_process_init(); }
__attribute__((destructor(101))) static void process_detach(void) { _mi_auto_process_done(); }

bool _mi_is_redirected(void) { return false; }

bool _mi_allocator_init(const char **message)
{
	if (message) *message = NULL;
	return true;
}

void _mi_allocator_done(void) {}
