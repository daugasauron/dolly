/* vfork: the child runs in this process, on the parent's kernel state, until
 * it execs or exits. What it changes there (descriptors, their close-on-exec
 * flags, the working directory, the umask) is kept here and put back; its
 * signal state is gate.c's shadow. Its exec is a spawn that inherits the
 * table as the child left it; its exit without one is a child that has ended
 * already (DOLLY_PROCESS_SPAWN_EXITED). <unistd.h> makes vfork() a setjmp in
 * the caller on the buffer held here, which the end of the child resumes with
 * its pid (libc/setjmp.patch). Refused, ENOSYS: a vfork while a child runs,
 * and one in a process with more than one thread. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <setjmp.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
#include "../../dolly/dolly.h"
#include "libc.h"

#undef vfork
/* The function: an address taken, a program's own declaration. A function
 * cannot return twice here; <unistd.h>'s macro can. */
pid_t vfork(void)
{
	errno = ENOSYS;
	return -1;
}

/* What the parent had at a number the child changed: a duplicate of it and
 * its close-on-exec flag, or nothing (copy -1). */
struct kept { int descriptor, copy, close_on_exec; };
enum { COPIES_FROM = 768 }; /* above the numbers a child expects to get */
static struct kept *kept;
static size_t kept_count;
/* A refused vfork calls setjmp too: on a buffer of its own. */
static jmp_buf resume, refused;
static int admitted, failure;
static pid_t child;
static char directory[PATH_MAX];
static mode_t mask;
static int session;

/* The jump itself, whatever <setjmp.h> makes of the name longjmp. */
_Noreturn void __dolly_jump(jmp_buf, int) __asm__("longjmp");

struct __jmp_buf_tag *__dolly_vfork_enter(void)
{
	admitted = !__dolly_vfork_child && !libc.threads_minus_1;
	return admitted ? resume : refused;
}

pid_t __dolly_vfork(int resumed)
{
	if (resumed) {
		const pid_t pid = child;
		const int error = failure;
		__dolly_vfork_signals(0); /* delivers what waited; a handler may vfork */
		if (pid < 0) errno = error;
		return pid;
	}
	if (!admitted) {
		errno = ENOSYS;
		return -1;
	}
	directory[0] = 0;
	session = 0;
	umask(mask = umask(0));
	__dolly_vfork_signals(1);
	__dolly_vfork_child = 1;
	return 0;
}

static struct kept *entry_of(long descriptor, int copy)
{
	for (size_t index = 0; index < kept_count; ++index)
		if ((copy ? kept[index].copy : kept[index].descriptor) == descriptor) return &kept[index];
	return NULL;
}

static long note(long descriptor, long copy, int close_on_exec)
{
	struct kept *grown = realloc(kept, (kept_count + 1) * sizeof(*kept));
	if (!grown) return -ENOMEM;
	kept = grown;
	kept[kept_count++] = (struct kept){descriptor, copy, close_on_exec};
	return 0;
}

long __dolly_vfork_keep(long descriptor)
{
	if (entry_of(descriptor, 1)) return -EBADF;
	if (entry_of(descriptor, 0)) return 0;
	__dolly_vfork_child = 0; /* libc's own calls are not the child's */
	const long flags = __dolly_sys_fcntl(descriptor, F_GETFD, 0);
	long result = 0;
	if (flags >= 0) { /* open: a closed number has nothing to keep */
		const long copy = __dolly_sys_fcntl(descriptor, F_DUPFD_CLOEXEC, COPIES_FROM);
		result = copy < 0 ? copy : __dolly_keep_locks(copy);
		if (!result) result = note(descriptor, copy, flags & FD_CLOEXEC);
		if (result && copy >= 0) __dolly_sys_close(copy);
	}
	__dolly_vfork_child = 1;
	return result;
}

void __dolly_vfork_made(long descriptor)
{
	if (!entry_of(descriptor, 0)) note(descriptor, -1, 0);
}

long __dolly_vfork_directory(void)
{
	if (directory[0]) return 0;
	const long result = __dolly_sys_getcwd((long)directory, sizeof(directory));
	return result < 0 ? result : 0;
}

long __dolly_vfork_session(void)
{
	if (session) return -EPERM;
	session = 1;
	return __dolly_sys_getpid();
}

/* The child is over: the parent's descriptors, directory and umask are back,
 * and vfork returns PID in it, or -1 with ERROR, once its signals are too. */
static _Noreturn void parent_resumes(pid_t pid, int error)
{
	__dolly_vfork_child = 0;
	if (directory[0]) __dolly_sys_chdir((long)directory);
	umask(mask);
	while (kept_count) {
		const struct kept entry = kept[--kept_count];
		__dolly_keep_locks(entry.descriptor); /* closing the child's leaves the parent's locks */
		if (entry.copy >= 0) {
			__dolly_sys_dup3(entry.copy, entry.descriptor, entry.close_on_exec ? O_CLOEXEC : 0);
			__dolly_sys_close(entry.copy);
		} else __dolly_sys_close(entry.descriptor);
	}
	free(kept);
	kept = NULL;
	child = pid;
	failure = error;
	__dolly_jump(resume, 1);
}

long __dolly_vfork_exec(const char *path, char *const argv[], char *const envp[])
{
	pid_t pid;
	const posix_spawnattr_t attributes = {.__flags = session ? POSIX_SPAWN_SETSID : 0};
	const int error = posix_spawn(&pid, path, NULL, &attributes, argv, envp);
	if (error) return -error;
	parent_resumes(pid, 0);
}

_Noreturn void __dolly_vfork_exit(int status)
{
	const dolly_process_exit_request request = {status & 255u, 0};
	dolly_process_spawn_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_SPAWN_EXITED, &request, sizeof(request),
	                                          &response, sizeof(response));
	if (result == sizeof(response) && !response.reserved && response.pid && response.pid <= INT32_MAX)
		parent_resumes(response.pid, 0);
	parent_resumes(-1, result < 0 ? -result : EIO);
}
