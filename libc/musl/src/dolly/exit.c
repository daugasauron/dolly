/* Children, signals to processes, and the end. */
#include <errno.h>
#include <limits.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include "dolly.h"

/* pthread_create.c's, in a program with threads: they wake into the end. */
weak void __dolly_threads_end(void);

_Noreturn void __dolly_exit(int status, int signal_number)
{
	if (__dolly_threads_end) __dolly_threads_end();
	const dolly_process_exit_request request = {status & 255u, signal_number};
	__dolly_process_raw(DOLLY_PROCESS_EXIT, &request, sizeof(request), NULL, 0);
	__builtin_trap();
}

/* A vfork child's exit resumes its parent. */
long __dolly_sys_exit_group(long status)
{
	if (__dolly_vfork_child) __dolly_vfork_exit(status);
	__dolly_exit(status, 0);
}

/* A process without threads@0 is its one thread. */
long __dolly_sys_exit(long status)
{
	return __dolly_sys_exit_group(status);
}

/* -1 and 0 wait for any child; -PID for the group of one that PID is, as
 * kill(-PID) signals it. No child stops, so one that asks for stopped
 * children too (WUNTRACED) is told of every change there is, and one that
 * asks for continued children (WCONTINUED) of none more. A child's times are
 * zero, as getrusage reports its children's. */
long __dolly_sys_wait4(long pid, long status, long options, long usage)
{
	if (pid == INT_MIN) return -ECHILD;
	if (options & ~(WNOHANG | WUNTRACED | WCONTINUED)) return -EINVAL;
	if (pid < -1) pid = -pid;
	const dolly_process_wait_request request = {pid > 0 ? (uint32_t)pid : 0,
	                                            options & WNOHANG ? DOLLY_PROCESS_WAIT_NONBLOCK : 0};
	dolly_process_wait_response response;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_WAIT, &request, sizeof(request), &response, sizeof(response));
	if (result == -EAGAIN && (options & WNOHANG)) return 0;
	if (result < 0) return result;
	const uint32_t signal_number = response.signal_number;
	if (result != sizeof(response) || response.reserved || !response.pid || response.pid > INT32_MAX ||
	    (request.pid && response.pid != request.pid) || response.status > 255 ||
	    (signal_number && (signal_number >= 32 || !((DOLLY_PROCESS_SIGNAL_MASK >> signal_number) & 1u) ||
	                       response.status != 128 + signal_number))) return -EIO;
	if (status) *(int *)status = signal_number ? (int)signal_number : (int)response.status << 8;
	if (usage) memset((void *)usage, 0, sizeof(struct rusage));
	return response.pid;
}

/* A group's signal is its one process's; kill(-1)'s every process is not
 * Dolly's to signal. The kernel validates the signal number. */
long __dolly_sys_kill(long pid, long signal_number)
{
	if (pid == INT_MIN) return -ESRCH;
	if (pid == -1) return -ENOTSUP;
	const long self = __dolly_sys_getpid();
	if (pid == 0) pid = self;
	else if (pid < -1) pid = -pid;
	if (pid == self && signal_number) return __dolly_raise(signal_number);
	const dolly_process_signal_request request = {(uint32_t)pid, (uint32_t)signal_number};
	dolly_process_signal_request response;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_SIGNAL, &request, sizeof(request), &response, sizeof(response));
	if (result < 0) return result;
	return result == sizeof(response) && response.pid == request.pid && response.signal_number == request.signal_number
		? 0 : -EIO;
}
