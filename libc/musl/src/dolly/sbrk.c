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

/* INCREMENT bytes from the break, the first at a multiple of ALIGNMENT. */
void *__dolly_sbrk_aligned(intptr_t increment, uintptr_t alignment)
{
	LOCK(break_lock);
	const uintptr_t old = heap_break, start = (old + alignment - 1) & -alignment, wanted = start + increment;
	void *result = (void *)-1;
	const uintptr_t have = __builtin_wasm_memory_size(0) * PAGESIZE;
	if (increment >= 0 && start >= old && wanted >= start &&
	    (wanted <= have || __builtin_wasm_memory_grow(0, (wanted - have + PAGESIZE - 1) / PAGESIZE) != (size_t)-1)) {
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
