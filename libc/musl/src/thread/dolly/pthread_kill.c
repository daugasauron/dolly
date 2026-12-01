/* Signals reach a process, not one of its threads: pthread_kill checks the
 * signal and that the thread exists, sends to the calling thread as raise
 * does, and refuses to send to another (ENOTSUP), as today. */
#include <errno.h>
#include <signal.h>
#include "pthread_impl.h"

int pthread_kill(pthread_t thread, int signal_number)
{
	if ((unsigned)signal_number >= _NSIG) return EINVAL;
	if (!thread || thread->self != thread) return ESRCH;
	if (!signal_number) return 0;
	if (thread != __pthread_self()) return ENOTSUP;
	return raise(signal_number) ? errno : 0;
}
