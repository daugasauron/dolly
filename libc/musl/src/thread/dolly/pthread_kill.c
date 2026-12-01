/* Signals reach a process, not one of its threads: pthread_kill checks that a
 * thread exists and refuses to send (ENOTSUP), as today. */
#include <errno.h>
#include "pthread_impl.h"

int pthread_kill(pthread_t thread, int signal_number)
{
	if (signal_number) return ENOTSUP;
	return thread && thread->self == thread ? 0 : ESRCH;
}
