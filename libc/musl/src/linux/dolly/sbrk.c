/* sbrk moves the break the allocators share (src/dolly/sbrk.c); brk, which
 * sets it outright, is not Dolly's. */
#define _GNU_SOURCE
#include <unistd.h>
#include "../../dolly/dolly.h"

void *sbrk(intptr_t increment)
{
	return __dolly_sbrk(increment);
}
