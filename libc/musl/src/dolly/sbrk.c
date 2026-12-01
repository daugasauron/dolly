/* The heap's break: the allocator's memory (src/malloc/dlmalloc/), from the
 * end of the program's data up, grown with memory.grow. It never shrinks. */
#include <errno.h>
#include <limits.h>
#include "dolly.h"

extern unsigned char __heap_base;
static uintptr_t heap_break = (uintptr_t)&__heap_base;

uintptr_t *__dolly_heap_break(void)
{
	return &heap_break;
}

void *__dolly_sbrk(intptr_t increment)
{
	const uintptr_t old = heap_break, wanted = old + increment;
	if (increment < 0 || wanted < old) {
		errno = ENOMEM;
		return (void *)-1;
	}
	const uintptr_t have = __builtin_wasm_memory_size(0) * PAGESIZE;
	if (wanted > have && __builtin_wasm_memory_grow(0, (wanted - have + PAGESIZE - 1) / PAGESIZE) == (size_t)-1) {
		errno = ENOMEM;
		return (void *)-1;
	}
	heap_break = wanted;
	return (void *)old;
}
