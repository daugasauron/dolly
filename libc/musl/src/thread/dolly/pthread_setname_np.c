/* A thread has no name on Dolly: no kernel keeps one, and the libc has no
 * prctl (omit.txt). */
#define _GNU_SOURCE
#include <errno.h>
#include <pthread.h>
#include <string.h>

int pthread_setname_np(pthread_t thread, const char *name)
{
	return strnlen(name, 16) > 15 ? ERANGE : ENOSYS;
}
