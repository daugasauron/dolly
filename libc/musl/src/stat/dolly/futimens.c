/* A descriptor, as POSIX has it: AT_FDCWD is none (EBADF), where the system
 * call reads it as the directory of a NULL path (EFAULT, as Linux does);
 * glibc checks the same. */
#include <sys/stat.h>
#include <errno.h>

int futimens(int fd, const struct timespec times[2])
{
	if (fd < 0) {
		errno = EBADF;
		return -1;
	}
	return utimensat(fd, 0, times, 0);
}
