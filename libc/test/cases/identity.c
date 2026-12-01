/* The process: ids, its one user, limits, entropy, and a descriptor that is
 * not a terminal. */
#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/random.h>
#include <sys/resource.h>
#include <sys/utsname.h>
#include <termios.h>
#include <unistd.h>
#include "check.h"

int main(void)
{
	CHECK(getpid() > 0 && getppid() > 0 && getpid() != getppid());
	CHECK(getuid() == 0 && geteuid() == 0 && getgid() == 0 && getegid() == 0);
	CHECK(setuid(0) == 0 && setuid(1) == -1 && errno == EPERM);
	CHECK(getpgrp() == getpid() && getsid(0) == getpid());
	CHECK(setpgid(0, 0) == 0 && setsid() == -1 && errno == EPERM);
	CHECK(kill(getpid(), 0) == 0);

	struct utsname name;
	CHECK(uname(&name) == 0 && !strcmp(name.sysname, "Dolly") && !strcmp(name.machine, "wasm64"));

	struct rlimit limit;
	CHECK(getrlimit(RLIMIT_NOFILE, &limit) == 0 && limit.rlim_cur == 1024);
	CHECK(setrlimit(RLIMIT_NOFILE, &limit) == 0);
	limit.rlim_cur = 10;
	CHECK(setrlimit(RLIMIT_NOFILE, &limit) == -1 && errno == EPERM);
	CHECK(getpriority(PRIO_PROCESS, 0) == 0 && setpriority(PRIO_PROCESS, 0, 0) == 0);
	struct rusage usage;
	CHECK(getrusage(RUSAGE_SELF, &usage) == 0 && getrusage(RUSAGE_CHILDREN, &usage) == 0);

	unsigned char bytes[64] = {0}, zero[64] = {0};
	CHECK(getrandom(bytes, sizeof(bytes), 0) == sizeof(bytes) && memcmp(bytes, zero, sizeof(bytes)));
	CHECK(sysconf(_SC_PHYS_PAGES) > 0 && sysconf(_SC_NPROCESSORS_ONLN) >= 1);
	double load[3];
	CHECK(getloadavg(load, 3) == -1);
	CHECK(getentropy(bytes, 32) == 0);

	CHECK(umask(077) == 022 && umask(022) == 077);

	int ends[2];
	struct termios attributes;
	CHECK(pipe(ends) == 0);
	CHECK(!isatty(ends[0]) && errno == ENOTTY);
	CHECK(tcgetattr(ends[0], &attributes) == -1 && errno == ENOTTY);
	CHECK(!isatty(99) && errno == EBADF);
	return failures != 0;
}
