#include <malloc.h>
#include "dlmalloc.h"

size_t malloc_usable_size(void *pointer)
{
	return dlmalloc_usable_size(pointer);
}
