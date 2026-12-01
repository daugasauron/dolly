#include <stdlib.h>
#include "dlmalloc.h"

void *aligned_alloc(size_t alignment, size_t size)
{
	return dlmemalign(alignment, size);
}
