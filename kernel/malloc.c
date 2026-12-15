/* The kernel's allocator: Doug Lea's malloc as the processes' libc builds it
 * (libc/musl/src/malloc/dlmalloc/malloc.c, which the kernel's libc leaves out), with mallinfo,
 * which the files' memory check reads (kernel/fs.c), and no lock: the kernel runs one call at a
 * time. */
#include <errno.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "fs.h"

void *__dolly_sbrk(intptr_t increment);

#define HAVE_MMAP 0
#define MORECORE __dolly_sbrk
#define MORECORE_CANNOT_TRIM 1
#define MALLOC_ALIGNMENT 16
#define malloc_getpagesize 65536
#define ABORT __builtin_trap()
#define LACKS_TIME_H 1
#define LACKS_SYS_PARAM_H 1
#define LACKS_UNISTD_H 1
#define NO_MALLOC_STATS 1
#define USE_DL_PREFIX 1
#define DLMALLOC_EXPORT __attribute__((__visibility__("hidden")))
#define USE_LOCKS 0

/* Doug Lea's file as it is; a counter it keeps only for its debug checks. */
#pragma clang diagnostic ignored "-Wunused-but-set-variable"
#include "upstream/malloc.c"

void *__libc_malloc_impl(size_t size) { return dlmalloc(size); }
void *__libc_realloc(void *pointer, size_t size) { return dlrealloc(pointer, size); }
void __libc_free(void *pointer) { dlfree(pointer); }

size_t dolly_kernel_malloc_free(void) { return dlmallinfo().fordblks; }
