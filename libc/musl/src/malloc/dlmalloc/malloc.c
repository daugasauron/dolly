/* Doug Lea's malloc 2.8.6 (upstream/malloc.c, his file unchanged) as musl's
 * allocator: memory from the heap's break (src/dolly/sbrk.c), which only
 * grows, under musl's own lock. */
#include <errno.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "lock.h"

hidden void *__dolly_sbrk(intptr_t);

#define HAVE_MMAP 0
#define MORECORE __dolly_sbrk
#define MORECORE_CANNOT_TRIM 1
#define MALLOC_ALIGNMENT 16
#define malloc_getpagesize 65536
#define ABORT __builtin_trap()
#define LACKS_TIME_H 1
#define LACKS_SYS_PARAM_H 1
#define LACKS_UNISTD_H 1
#define NO_MALLINFO 1
#define NO_MALLOC_STATS 1
#define USE_DL_PREFIX 1
#define DLMALLOC_EXPORT static
#define USE_LOCKS 2
#define MLOCK_T volatile int
#define INITIAL_LOCK(lock) (*(lock) = 0)
#define DESTROY_LOCK(lock) (0)
#define ACQUIRE_LOCK(lock) (__lock(lock), 0)
#define RELEASE_LOCK(lock) __unlock(lock)
#define TRY_LOCK(lock) (__lock(lock), 1)
static MLOCK_T malloc_global_mutex;
/* Declared before Doug Lea's file defines it, so that it stays this file's. */
static size_t dlmalloc_usable_size(void *);

#include "upstream/malloc.c"

void *__libc_malloc_impl(size_t size)
{
	return dlmalloc(size);
}

void *__libc_realloc(void *pointer, size_t size)
{
	return dlrealloc(pointer, size);
}

void __libc_free(void *pointer)
{
	dlfree(pointer);
}

void *aligned_alloc(size_t alignment, size_t size)
{
	return dlmemalign(alignment, size);
}

size_t malloc_usable_size(void *pointer)
{
	return dlmalloc_usable_size(pointer);
}
