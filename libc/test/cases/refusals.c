/* What the one user and the memory-resident files answer: one group, no root
 * or group change, no extended attributes, memory always locked, process
 * times, ftw, whose callback takes three arguments, and no threads without
 * -pthread. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <grp.h>
#include <pthread.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/times.h>
#include <sys/xattr.h>
#include <time.h>
#include <unistd.h>
#include "check.h"

static int visited;

static void *nothing(void *argument) { return argument; }

static int visit(const char *path, const struct stat *status, int type)
{
	++visited;
	return 0;
}

int main(void)
{
	gid_t groups[4] = {1, 1, 1, 1};
	CHECK(getgroups(0, NULL) == 1 && getgroups(4, groups) == 1 && groups[0] == 0);
	CHECK(setgroups(1, groups) == -1 && errno == EPERM);
	CHECK(chroot("/") == -1 && errno == EPERM);
	CHECK(setdomainname("dolly", 5) == -1 && errno == EPERM);
	char value[16];
	CHECK(getxattr("/tmp", "user.x", value, sizeof(value)) == -1 && errno == ENOTSUP);
	CHECK(setxattr("/tmp", "user.x", "y", 1, 0) == -1 && errno == ENOTSUP);
	CHECK(listxattr("/tmp", value, sizeof(value)) == -1 && errno == ENOTSUP);
	CHECK(mlock(value, sizeof(value)) == 0 && munlock(value, sizeof(value)) == 0);
	CHECK(mlockall(MCL_CURRENT) == 0 && munlockall() == 0);
	struct tms usage;
	CHECK(times(&usage) != (clock_t)-1 && usage.tms_cutime == 0 && usage.tms_cstime == 0);
	const struct timespec epoch = {0, 0};
	CHECK(clock_settime(CLOCK_REALTIME, &epoch) == -1 && time(NULL) > 1700000000);
	/* A program linked without -pthread has no threads. */
	pthread_t thread;
	CHECK(pthread_create(&thread, NULL, nothing, NULL) == ENOTSUP);

	char directory[] = "/tmp/refusals-XXXXXX", path[64];
	CHECK(mkdtemp(directory) != NULL);
	snprintf(path, sizeof(path), "%s/file", directory);
	CHECK(close(open(path, O_WRONLY | O_CREAT, 0644)) == 0);
	CHECK(ftw(directory, visit, 4) == 0 && visited == 2);
	CHECK(unlink(path) == 0 && rmdir(directory) == 0);
	return failures != 0;
}
