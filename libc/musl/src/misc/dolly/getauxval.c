/* musl's __getauxval, which sysconf reads, without the public getauxval:
 * <sys/auxv.h> is not installed (omit.txt), so a configure finds neither. */
#include <sys/auxv.h>
#include <errno.h>
#include "libc.h"

unsigned long __getauxval(unsigned long item)
{
	size_t *auxv = libc.auxv;
	if (item == AT_SECURE) return libc.secure;
	for (; *auxv; auxv+=2)
		if (*auxv==item) return auxv[1];
	errno = ENOENT;
	return 0;
}
