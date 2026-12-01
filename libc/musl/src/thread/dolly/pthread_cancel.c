/* No thread is cancelled on Dolly, as with today's libc: a cancellation point
 * is the call itself (arch/dolly/syscall_arch.h), and pthread_cancel refuses. */
#include <errno.h>
#include "pthread_impl.h"

int pthread_cancel(pthread_t thread)
{
	return ENOTSUP;
}
