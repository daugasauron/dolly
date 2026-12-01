/* What malloc.c's dlmalloc gives the members beside it. */
#include <features.h>
#include <stddef.h>

hidden void *dlmemalign(size_t alignment, size_t size);
hidden size_t dlmalloc_usable_size(void *pointer);
