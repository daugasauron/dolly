/* The heap's break: the allocators' memory (dlmalloc, and mimalloc in a
 * threaded program), from the end of the program's data up, grown with
 * memory.grow. It never shrinks. */
#include <errno.h>
#include <limits.h>
#include "dolly.h"
#include "lock.h"

extern unsigned char __heap_base;
static uintptr_t heap_break = (uintptr_t)&__heap_base;
static volatile int break_lock[1];

uintptr_t *__dolly_heap_break(void)
{
	return &heap_break;
}

/* Whether memory holds WANTED bytes, grown where it holds HAVE: by at least
 * half again where it can, so that a browser that grows a memory by copying
 * it (WebKit, an unshared memory: a program without threads) copies a program's
 * memory a few times, not at every allocation; by what WANTED needs where that
 * does not fit. */
static int holds(uintptr_t wanted, uintptr_t have)
{
	if (wanted <= have) return 1;
	const size_t needed = (wanted - have + PAGESIZE - 1) / PAGESIZE, ahead = have / 2 / PAGESIZE;
	return (ahead > needed && __builtin_wasm_memory_grow(0, ahead) != (size_t)-1) ||
		__builtin_wasm_memory_grow(0, needed) != (size_t)-1;
}

/* INCREMENT bytes from the break, the first at a multiple of ALIGNMENT. */
void *__dolly_sbrk_aligned(intptr_t increment, uintptr_t alignment)
{
	LOCK(break_lock);
	const uintptr_t old = heap_break, start = (old + alignment - 1) & -alignment, wanted = start + increment;
	void *result = (void *)-1;
	const uintptr_t have = __builtin_wasm_memory_size(0) * PAGESIZE;
	if (increment >= 0 && start >= old && wanted >= start && holds(wanted, have)) {
		heap_break = wanted;
		result = (void *)start;
	}
	UNLOCK(break_lock);
	if (result == (void *)-1) errno = ENOMEM;
	return result;
}

void *__dolly_sbrk(intptr_t increment)
{
	return __dolly_sbrk_aligned(increment, 1);
}
