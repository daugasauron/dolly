/* <dolly/runtime.h>: Dolly's API above the libc, for its shell, commands and
 * host modules' clients (libdolly-runtime.a). Spawning, waiting, the terminal,
 * deadlines; the POSIX parts are the libc's own calls. */
#define _GNU_SOURCE
#include <dolly/process.h>
#include <dolly/runtime.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

int dolly_deadline(double milliseconds, uint64_t *deadline)
{
	if (milliseconds != milliseconds) return -EINVAL;
	*deadline = milliseconds < 0 ? UINT64_MAX : 0;
	if (milliseconds <= 0) return 0;
	struct timespec value;
	if (clock_gettime(CLOCK_MONOTONIC, &value)) return -EINVAL;
	const uint64_t now = (uint64_t)value.tv_sec * 1000000000u + value.tv_nsec;
	const double delta = milliseconds * 1000000.0;
	if (delta > (double)(UINT64_MAX - now)) return -EINVAL;
	*deadline = now + (uint64_t)delta;
	return 0;
}

int64_t dolly_path_call(uint32_t operation, const char *path, void *reply, size_t capacity)
{
	const size_t size = path ? strnlen(path, 4097) : 0;
	if (!path) return -EFAULT;
	if (!size) return -ENOENT;
	if (size > 4096) return -ENAMETOOLONG;
	unsigned char packet[sizeof(dolly_process_path_request) + 4096];
	const dolly_process_path_request request = {UINT32_MAX, 0, 0, (uint32_t)size};
	memcpy(packet, &request, sizeof(request));
	memcpy(packet + sizeof(request), path, size);
	return dolly_process_call(operation, packet, sizeof(request) + size, reply, capacity);
}

int dolly_spawn_flags(const char *path, int argc, char **argv, char *const envp[], const char *cwd,
                      uint32_t inheritance, const dolly_process_fd_mapping *mappings, uint32_t mapping_count,
                      double timeout_milliseconds, uint32_t flags)
{
	/* A timeout is -1 (none) or a delay the kernel accepts, at most one day. */
	if (!path || !argv || argc <= 0 || inheritance > DOLLY_PROCESS_INHERIT_FDS_ALL || (mapping_count && !mappings) ||
	    !(timeout_milliseconds == -1 || timeout_milliseconds >= 0)) return -EINVAL;
	static char *const no_environment[] = {NULL};
	if (!envp) envp = environ ? environ : no_environment;
	const size_t path_size = strlen(path), cwd_size = cwd ? strlen(cwd) : 0;
	if ((cwd && (!cwd_size || cwd_size > 4096 || cwd[0] != '/')) || !path_size || path_size > 4096 || path[0] != '/')
		return -EINVAL;
	size_t argument_bytes = 0, environment_bytes = 0;
	uint32_t environment_count = 0;
	for (int index = 0; index < argc; ++index) {
		if (!argv[index]) return -EINVAL;
		argument_bytes += strlen(argv[index]) + 1;
	}
	for (; envp[environment_count]; ++environment_count) environment_bytes += strlen(envp[environment_count]) + 1;
	const size_t mapping_bytes = (size_t)mapping_count * sizeof(*mappings);
	const size_t size = sizeof(dolly_process_spawn_request) + path_size + argument_bytes + environment_bytes +
		cwd_size + mapping_bytes;
	if (size > DOLLY_PROCESS_PACKET_LIMIT) return -E2BIG;
	uint64_t deadline;
	if (dolly_deadline(timeout_milliseconds, &deadline)) return -EINVAL;
	unsigned char *packet = malloc(size);
	if (!packet) return -ENOMEM;
	*(dolly_process_spawn_request *)packet = (dolly_process_spawn_request){
		flags, (uint32_t)argc, environment_count, (uint32_t)cwd_size, mapping_count, inheritance, 0,
		(uint32_t)path_size, argument_bytes, environment_bytes, deadline, {0},
	};
	char *cursor = mempcpy(packet + sizeof(dolly_process_spawn_request), path, path_size);
	for (int index = 0; index < argc; ++index) cursor = stpcpy(cursor, argv[index]) + 1;
	for (uint32_t index = 0; index < environment_count; ++index) cursor = stpcpy(cursor, envp[index]) + 1;
	cursor = mempcpy(cursor, cwd ? cwd : "", cwd_size);
	memcpy(cursor, mappings, mapping_bytes);
	dolly_process_spawn_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_SPAWN, packet, size, &response, sizeof(response));
	free(packet);
	if (result < 0) return result;
	return result == sizeof(response) && !response.reserved && response.pid <= INT32_MAX ? (int)response.pid : -EIO;
}

int dolly_spawn_mapped(const char *path, int argc, char **argv, char *const envp[], const char *cwd,
                       uint32_t inheritance, const dolly_process_fd_mapping *mappings, uint32_t mapping_count,
                       double timeout_milliseconds)
{
	return dolly_spawn_flags(path, argc, argv, envp, cwd, inheritance, mappings, mapping_count, timeout_milliseconds, 0);
}

int dolly_spawn_foreground(const char *path, int argc, char **argv, int interactive)
{
	if (interactive != 0 && interactive != 1) return -EINVAL;
	const dolly_process_fd_mapping mappings[] = {{0, 0}, {1, 1}, {2, 2}};
	return dolly_spawn_flags(path, argc, argv, environ, NULL, DOLLY_PROCESS_INHERIT_FDS_NONE, mappings, 3, -1,
	                         DOLLY_PROCESS_SPAWN_FOREGROUND | (interactive ? DOLLY_PROCESS_SPAWN_INTERACTIVE : 0));
}

int dolly_spawn_env_cwd(const char *path, int argc, char **argv, char *const envp[], const char *cwd,
                        int stdin_fd, int stdout_fd, int stderr_fd, double timeout_milliseconds)
{
	const dolly_process_fd_mapping mappings[] = {
		{(uint32_t)stdin_fd, 0}, {(uint32_t)stdout_fd, 1}, {(uint32_t)stderr_fd, 2},
	};
	return dolly_spawn_mapped(path, argc, argv, envp, cwd, DOLLY_PROCESS_INHERIT_FDS_NONE, mappings, 3,
	                          timeout_milliseconds);
}

int dolly_spawn(const char *path, int argc, char **argv, int stdin_fd, int stdout_fd, int stderr_fd)
{
	return dolly_spawn_env_cwd(path, argc, argv, environ, NULL, stdin_fd, stdout_fd, stderr_fd, -1);
}

int dolly_spawn_timeout(const char *path, int argc, char **argv, int stdin_fd, int stdout_fd, int stderr_fd,
                        double timeout_milliseconds)
{
	return dolly_spawn_env_cwd(path, argc, argv, environ, NULL, stdin_fd, stdout_fd, stderr_fd, timeout_milliseconds);
}

int dolly_spawn_env_timeout(const char *path, int argc, char **argv, char *const envp[], int stdin_fd,
                            int stdout_fd, int stderr_fd, double timeout_milliseconds)
{
	return dolly_spawn_env_cwd(path, argc, argv, envp, NULL, stdin_fd, stdout_fd, stderr_fd, timeout_milliseconds);
}

/* The shell status: 128 + signal for a child a signal ended. */
int dolly_wait(int pid, int *status)
{
	if (!status) return -EINVAL;
	if (pid <= 0) return -ECHILD;
	int raw;
	if (waitpid(pid, &raw, 0) < 0) return -errno;
	*status = WIFSIGNALED(raw) ? 128 + WTERMSIG(raw) : WEXITSTATUS(raw);
	return 0;
}

pid_t dolly_waitpid(pid_t pid, int *status, int options)
{
	return waitpid(pid, status, options);
}

/* The kernel delivers, this process included: kill() raises a signal to its
 * own process in the calling thread. The kernel validates the number. */
int dolly_kill(pid_t pid, int signal_number)
{
	if (pid <= 0) {
		errno = ENOTSUP;
		return -1;
	}
	const dolly_process_signal_request request = {(uint32_t)pid, (uint32_t)signal_number};
	dolly_process_signal_request response;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_SIGNAL, &request, sizeof(request), &response, sizeof(response));
	if (result < 0) {
		errno = -result;
		return -1;
	}
	if (result != sizeof(response) || response.pid != request.pid || response.signal_number != request.signal_number) {
		errno = EIO;
		return -1;
	}
	return 0;
}

int dolly_write_file(const char *path, const void *bytes, size_t length)
{
	const int descriptor = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0666);
	if (descriptor < 0) return -errno;
	for (size_t offset = 0; offset < length;) {
		const ssize_t count = write(descriptor, (const unsigned char *)bytes + offset, length - offset);
		if (count < 0 && errno == EINTR) continue;
		if (count <= 0) {
			const int result = count == 0 ? -EIO : -errno;
			close(descriptor);
			return result;
		}
		offset += count;
	}
	return close(descriptor) == 0 ? 0 : -errno;
}

static int terminal_call(uint32_t operation, int descriptor, uint32_t flags, uint64_t deadline,
                         dolly_process_terminal_response *response)
{
	const dolly_process_terminal_request request = {operation, (uint32_t)descriptor, flags, 0, deadline};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_TERMINAL, &request, sizeof(request), response, sizeof(*response));
	if (result < 0) return result;
	return result == sizeof(*response) ? 0 : -EIO;
}

int dolly_terminal_read_raw_timeout(double milliseconds)
{
	uint64_t deadline;
	if (dolly_deadline(milliseconds, &deadline)) return -1;
	dolly_process_terminal_response response = {0};
	return terminal_call(DOLLY_PROCESS_TERMINAL_READ, STDIN_FILENO, 0, deadline, &response) ? -1 : (int)response.value;
}

uint32_t dolly_terminal_columns(void)
{
	dolly_process_terminal_response response = {0};
	return terminal_call(DOLLY_PROCESS_TERMINAL_SIZE, STDIN_FILENO, 0, 0, &response) ? 80 : response.columns;
}

uint32_t dolly_terminal_rows(void)
{
	dolly_process_terminal_response response = {0};
	return terminal_call(DOLLY_PROCESS_TERMINAL_SIZE, STDIN_FILENO, 0, 0, &response) ? 24 : response.rows;
}

int dolly_isatty(int descriptor)
{
	return isatty(descriptor);
}

int dolly_terminal_mode_get(int descriptor)
{
	dolly_process_terminal_response response = {0};
	const int result = terminal_call(DOLLY_PROCESS_TERMINAL_MODE_GET, descriptor, 0, 0, &response);
	return result ? result : (int)response.value;
}

int dolly_terminal_mode_set(int descriptor, uint32_t flags)
{
	dolly_process_terminal_response response = {0};
	return terminal_call(DOLLY_PROCESS_TERMINAL_MODE_SET, descriptor, flags, 0, &response);
}

void dolly_terminal_publish_result(int status)
{
	dolly_process_terminal_response response = {0};
	(void)terminal_call(DOLLY_PROCESS_TERMINAL_PUBLISH_RESULT, STDOUT_FILENO, (uint32_t)status, 0, &response);
}

/* SIGINT once the kernel has targeted this process: any other signal it hands
 * over is delivered as it would be in a call. */
int dolly_interrupt_poll(void)
{
	int32_t signal_number = 0;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_INTERRUPT_POLL, NULL, 0, &signal_number, sizeof(signal_number));
	if (result != sizeof(signal_number) || !signal_number) return 0;
	if (signal_number != SIGINT) raise(signal_number);
	int32_t remaining;
	(void)dolly_process_call(DOLLY_PROCESS_SIGNAL_ACKNOWLEDGE, &signal_number, sizeof(signal_number),
	                         &remaining, sizeof(remaining));
	return signal_number == SIGINT ? signal_number : 0;
}

/* Ends the process as the signal ends it, whatever its disposition. */
void dolly_exit_signal(int signal_number)
{
	const dolly_process_exit_request request = {128u + signal_number, (uint32_t)signal_number};
	dolly_process_call(DOLLY_PROCESS_EXIT, &request, sizeof(request), NULL, 0);
	__builtin_trap();
}
