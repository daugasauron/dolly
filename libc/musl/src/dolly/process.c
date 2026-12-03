/* Programs: exec, and waitid over wait4. */
#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include "dolly.h"

/* A relative path names a file from the working directory, as for posix_spawn. */
long __dolly_sys_execve(long path, long arguments, long environment)
{
	static char *const no_environment[] = {NULL};
	const char *program = (const char *)path;
	char *const *argv = (char *const *)arguments, *const *envp = environment ? (char *const *)environment : no_environment;
	if (!program || !argv) return -EFAULT;
	if (!program[0]) return -ENOENT;
	if (!argv[0]) return -EINVAL;
	if (__dolly_vfork_child) return __dolly_vfork_exec(program, argv, envp);
	char absolute[PATH_MAX];
	if (program[0] != '/') {
		char directory[PATH_MAX];
		const long result = __dolly_sys_getcwd((long)directory, sizeof(directory));
		if (result < 0) return result;
		if (snprintf(absolute, sizeof(absolute), "%s/%s", directory, program) >= (int)sizeof(absolute))
			return -ENAMETOOLONG;
		program = absolute;
	}
	size_t argument_bytes = 0, environment_bytes = 0;
	uint32_t argument_count = 0, environment_count = 0;
	for (; argv[argument_count]; ++argument_count) argument_bytes += strlen(argv[argument_count]) + 1;
	for (; envp[environment_count]; ++environment_count) environment_bytes += strlen(envp[environment_count]) + 1;
	const size_t path_size = strlen(program);
	const size_t size = sizeof(dolly_process_exec_request) + path_size + argument_bytes + environment_bytes;
	if (size > DOLLY_PROCESS_PACKET_LIMIT) return -E2BIG;
	unsigned char *packet = malloc(size);
	if (!packet) return -ENOMEM;
	dolly_process_exec_request *request = (dolly_process_exec_request *)packet;
	*request = (dolly_process_exec_request){
		.argument_count = argument_count, .environment_count = environment_count, .path_size = path_size,
		.argument_bytes = argument_bytes, .environment_bytes = environment_bytes,
	};
	char *cursor = mempcpy(packet + sizeof(*request), program, path_size);
	for (uint32_t index = 0; index < argument_count; ++index) cursor = stpcpy(cursor, argv[index]) + 1;
	for (uint32_t index = 0; index < environment_count; ++index) cursor = stpcpy(cursor, envp[index]) + 1;
	const long result = __dolly_exec(request, size);
	free(packet);
	return result;
}

/* wait4's answer for a child, or any (P_ALL), that exits. No child stops or
 * continues, and a child cannot be looked at and left waitable (WNOWAIT). */
long __dolly_sys_waitid(long type, long id, long information, long options, long usage)
{
	if (!information || !(type == P_ALL || (type == P_PID && id > 0 && id <= INT32_MAX)) || !(options & WEXITED) ||
	    (options & ~(WEXITED | WSTOPPED | WCONTINUED | WNOHANG))) return -EINVAL;
	int status;
	const long pid = __dolly_sys_wait4(type == P_PID ? id : -1, (long)&status, options & WNOHANG, usage);
	if (pid < 0) return pid;
	siginfo_t *info = (siginfo_t *)information;
	memset(info, 0, sizeof(*info));
	if (pid == 0) return 0;
	info->si_signo = SIGCHLD;
	info->si_pid = pid;
	info->si_code = WIFSIGNALED(status) ? CLD_KILLED : CLD_EXITED;
	info->si_status = WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status);
	return 0;
}
