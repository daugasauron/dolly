/* musl's lite_malloc without its bump allocator, which takes memory with brk
 * and anonymous mmap: dlmalloc (src/malloc/dlmalloc/) serves every allocation,
 * the first included. */
#include <stdlib.h>
#include "libc.h"

void *__libc_malloc(size_t n)
{
	return __libc_malloc_impl(n);
}

static void *default_malloc(size_t n)
{
	return __libc_malloc_impl(n);
}

weak_alias(default_malloc, malloc);
