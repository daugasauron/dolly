/* A thread has no name on Dolly (pthread_setname_np.c). */
#define _GNU_SOURCE
#include <errno.h>
#include <pthread.h>

int pthread_getname_np(pthread_t thread, char *name, size_t len)
{
	return len < 16 ? ERANGE : ENOSYS;
}
