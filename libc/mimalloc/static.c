/* mimalloc as one unit, as its src/static.c builds it, with Dolly's
 * primitives (prim.c) in place of the ones its prim/prim.c selects by
 * platform: libmimalloc.a, which a threaded link puts ahead of libc.a so
 * that malloc and its kin are mimalloc's (a heap per thread).
 *
 * The object defines what a program replaces together to bring its own
 * allocator, as musl's does, and nothing else of libc's: mimalloc's own
 * override (MI_MALLOC_OVERRIDE) also defines strdup, memalign,
 * posix_memalign and C++'s new and delete, so a program with its own malloc
 * would pull this object through any of them and define malloc twice.
 * musl's strdup, memalign and the rest call these. Two of mimalloc's globals
 * have no prefix of its own; renamed, they stay out of the program's names. */
#define _DEFAULT_SOURCE
#define heap_main __mi_heap_main_data
#define theap_main __mi_theap_main_data
#include "mimalloc.h"
#include "mimalloc/internal.h"
#include "alloc.c"
#include "alloc-aligned.c"
#include "alloc-posix.c"
#include "arena.c"
#include "arena-meta.c"
#include "bitmap.c"
#include "heap.c"
#include "init.c"
#include "libc.c"
#include "options.c"
#include "os.c"
#include "page.c"
#include "page-map.c"
#include "random.c"
#include "stats.c"
#include "theap.c"
#include "threadlocal.c"
#include "prim.c"

void *malloc(size_t size) { return mi_malloc(size); }
void *calloc(size_t count, size_t size) { return mi_calloc(count, size); }
void *realloc(void *pointer, size_t size) { return mi_realloc(pointer, size); }
void free(void *pointer) { mi_free(pointer); }
void *aligned_alloc(size_t alignment, size_t size) { return mi_aligned_alloc(alignment, size); }
size_t malloc_usable_size(void *pointer) { return mi_usable_size(pointer); }
