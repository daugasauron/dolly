/* syscall with int arguments side by side, as oneTBB waits on its futex: each
 * reaches the call as a long (<unistd.h>), so a wait on a word that does not
 * hold the value fails with EAGAIN, not ENOSYS. Built as C and as C++. */
#include <errno.h>
#include <sys/syscall.h>
#include <unistd.h>

static int word;

int main(void)
{
	const int wait_private = 128, expected = 1; /* FUTEX_WAIT | FUTEX_PRIVATE_FLAG */
#ifdef __cplusplus
	const long waited = ::syscall(SYS_futex, &word, wait_private, expected, nullptr, nullptr, 0);
#else
	const long waited = syscall(SYS_futex, &word, wait_private, expected, (void *)0, (void *)0, 0);
#endif
	if (waited != -1 || errno != EAGAIN) return 1;
	return syscall(SYS_getpid) != getpid();
}
