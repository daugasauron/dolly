/* The kernel's allocator: Doug Lea's malloc as the processes' libc builds it
 * (libc/musl/src/malloc/dlmalloc/malloc.c, which the kernel's libc leaves out), with a count of
 * the bytes in use, which the files' memory check reads (kernel/fs.c), and no lock: the kernel
 * runs one call at a time. */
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
#define NO_MALLINFO 1
#define USE_DL_PREFIX 1
#define DLMALLOC_EXPORT __attribute__((__visibility__("hidden")))
#define USE_LOCKS 0

/* Doug Lea's file as it is; a counter it keeps only for its debug checks. */
#pragma clang diagnostic ignored "-Wunused-but-set-variable"
#include "upstream/malloc.c"

/* The bytes of the chunks in use. Counted, as mallinfo walks the whole heap: a file's every growth asks. */
static size_t in_use;

static size_t held(void *pointer) { return pointer == NULL ? 0 : dlmalloc_usable_size(pointer) + CHUNK_OVERHEAD; }

void *__libc_malloc_impl(size_t size) {
  void *made = dlmalloc(size);
  in_use += held(made);
  return made;
}

void *__libc_realloc(void *pointer, size_t size) {
  const size_t before = held(pointer);
  void *resized = dlrealloc(pointer, size);
  if (resized != NULL) in_use += held(resized) - before;
  return resized;
}

void __libc_free(void *pointer) {
  in_use -= held(pointer);
  dlfree(pointer);
}

size_t dolly_kernel_malloc_free(void) { return dlmalloc_footprint() - in_use; }
