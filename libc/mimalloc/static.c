/* mimalloc as one unit, as its src/static.c builds it, with Dolly's
 * primitives (prim.c) in place of the ones its prim/prim.c selects by
 * platform: libmimalloc.a, which a threaded link puts ahead of libc.a so
 * that malloc and its kin are mimalloc's (a heap per thread). */
#define _DEFAULT_SOURCE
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
