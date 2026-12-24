/* posix_spawn over the SPAWN operation: Dolly starts a program, it copies no
 * process (no clone, no vfork). File actions replay as the child's descriptor
 * mappings over the inherited non-CLOEXEC set: dup2 and close as mappings, an
 * open opened here for the child to take at its descriptor, chdir and fchdir
 * choosing its directory. posix_spawnp (musl's, which sets __fn) searches
 * PATH. Process groups and scheduling are not Dolly's: ENOTSUP. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "../fdop.h"
#include "../../dolly/dolly.h"

/* What the child starts with, as after fork and exec: the caller's mask, or
 * the attributes', and the signals it ignores but those the attributes reset. */
static dolly_process_exec_state child_signals(const posix_spawnattr_t *attributes)
{
	const int flags = attributes ? attributes->__flags : 0;
	uint64_t mask, ignored = __dolly_signals_ignored();
	if (flags & POSIX_SPAWN_SETSIGMASK) memcpy(&mask, &attributes->__mask, sizeof(mask));
	else __dolly_signal_mask(SIG_BLOCK, NULL, &mask);
	if (flags & POSIX_SPAWN_SETSIGDEF) {
		uint64_t defaults;
		memcpy(&defaults, &attributes->__def, sizeof(defaults));
		ignored &= ~defaults;
	}
	dolly_process_exec_state state = {0};
	for (int number = 1; number < 32; ++number) {
		if (number == SIGKILL || number == SIGSTOP) continue;
		if (mask >> (number - 1) & 1) state.blocked_signals |= 1u << number;
		if (ignored >> (number - 1) & 1) state.ignored_signals |= 1u << number;
	}
	return state;
}

/* The SPAWN packet: header, path, arguments, environment, directory, mappings. */
static int spawn_packet(const char *path, char *const argv[], char *const envp[], const char *directory,
                        const dolly_process_fd_mapping *mappings, uint32_t mapping_count,
                        dolly_process_exec_state signals, uint32_t flags)
{
	size_t argument_bytes = 0, environment_bytes = 0;
	uint32_t argument_count = 0, environment_count = 0;
	for (; argv[argument_count]; ++argument_count) argument_bytes += strlen(argv[argument_count]) + 1;
	for (; envp[environment_count]; ++environment_count) environment_bytes += strlen(envp[environment_count]) + 1;
	const size_t path_size = strlen(path), directory_size = strlen(directory);
	const size_t size = sizeof(dolly_process_spawn_request) + path_size + argument_bytes + environment_bytes +
		directory_size + mapping_count * sizeof(*mappings);
	if (size > DOLLY_PROCESS_PACKET_LIMIT) return -E2BIG;
	unsigned char *packet = malloc(size);
	if (!packet) return -ENOMEM;
	*(dolly_process_spawn_request *)packet = (dolly_process_spawn_request){
		.flags = flags, .argument_count = argument_count, .environment_count = environment_count,
		.cwd_size = directory_size, .mapping_count = mapping_count,
		.descriptor_inheritance = DOLLY_PROCESS_INHERIT_FDS_ALL, .path_size = path_size,
		.argument_bytes = argument_bytes, .environment_bytes = environment_bytes,
		.deadline_nanoseconds = UINT64_MAX, .signals = signals,
	};
	char *cursor = (char *)packet + sizeof(dolly_process_spawn_request);
	cursor = mempcpy(cursor, path, path_size);
	for (uint32_t index = 0; index < argument_count; ++index) cursor = stpcpy(cursor, argv[index]) + 1;
	for (uint32_t index = 0; index < environment_count; ++index) cursor = stpcpy(cursor, envp[index]) + 1;
	cursor = mempcpy(cursor, directory, directory_size);
	memcpy(cursor, mappings, mapping_count * sizeof(*mappings));
	dolly_process_spawn_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_SPAWN, packet, size, &response, sizeof(response));
	free(packet);
	if (result < 0) return result;
	return result == sizeof(response) && !response.reserved && response.pid <= INT32_MAX ? (int)response.pid : -EIO;
}

/* PATH, made absolute from DIRECTORY. */
static int absolute(char *target, const char *directory, const char *path)
{
	const int size = path[0] == '/' ? snprintf(target, PATH_MAX, "%s", path)
		: snprintf(target, PATH_MAX, "%s/%s", directory, path);
	return size < PATH_MAX ? 0 : ENAMETOOLONG;
}

int posix_spawn(pid_t *restrict pid, const char *restrict program, const posix_spawn_file_actions_t *actions,
                const posix_spawnattr_t *restrict attributes, char *const argv[restrict], char *const envp[restrict])
{
	const int honored = POSIX_SPAWN_RESETIDS | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK |
		POSIX_SPAWN_USEVFORK | POSIX_SPAWN_SETSID;
	if (attributes && (attributes->__flags & ~honored)) return ENOTSUP;
	if (!program[0]) return ENOENT;
	const int search = attributes && attributes->__fn == (void *)__execvpe && !strchr(program, '/');
	const struct fdop *oldest = NULL;
	size_t count = 0;
	for (const struct fdop *op = actions ? actions->__actions : NULL; op; op = op->next, ++count) oldest = op;
	dolly_process_fd_mapping *mappings = calloc(count + 1, sizeof(*mappings));
	int *opened = calloc(count + 1, sizeof(*opened));
	char directory[PATH_MAX], path[PATH_MAX], file[PATH_MAX];
	int error = !mappings || !opened ? ENOMEM : getcwd(directory, sizeof(directory)) ? 0 : errno;
	uint32_t mapped = 0, open_count = 0;
	for (const struct fdop *op = oldest; op && !error; op = op->prev) {
		if (op->cmd == FDOP_CHDIR || op->cmd == FDOP_FCHDIR) {
			struct stat status;
			if (op->cmd == FDOP_FCHDIR) error = ENOTSUP;
			else if (!(error = absolute(path, directory, op->path)) && (!realpath(path, directory) ||
			         stat(directory, &status))) error = errno;
			else if (!error && !S_ISDIR(status.st_mode)) error = ENOTDIR;
			continue;
		}
		uint32_t source = op->cmd == FDOP_CLOSE ? DOLLY_PROCESS_FD_MAPPING_CLOSED : (uint32_t)op->srcfd;
		if (op->cmd == FDOP_OPEN) {
			int descriptor = -1;
			if (!(error = absolute(path, directory, op->path)) &&
			    (descriptor = open(path, op->oflag | O_CLOEXEC, op->mode)) < 0) error = errno;
			if (error) break;
			opened[open_count++] = descriptor;
			source = descriptor;
		}
		uint32_t slot = mapped;
		for (uint32_t index = 0; index < mapped; ++index) {
			if (op->cmd == FDOP_DUP2 && mappings[index].target_descriptor == (uint32_t)op->srcfd)
				source = mappings[index].source_descriptor;
			if (mappings[index].target_descriptor == (uint32_t)op->fd) slot = index;
		}
		/* The child would duplicate a descriptor an earlier action closed. */
		if (op->cmd == FDOP_DUP2 && source == DOLLY_PROCESS_FD_MAPPING_CLOSED) error = EBADF;
		mappings[slot] = (dolly_process_fd_mapping){source, (uint32_t)op->fd};
		if (slot == mapped) ++mapped;
	}
	const dolly_process_exec_state signals = child_signals(attributes);
	const uint32_t session = attributes && attributes->__flags & POSIX_SPAWN_SETSID ? DOLLY_PROCESS_SPAWN_SESSION : 0;
	const char *entry = search ? getenv("PATH") : NULL;
	if (search && !entry) entry = "/bin:/usr/bin";
	while (!error) {
		const char *end = entry ? strchr(entry, ':') : NULL;
		const int length = entry ? (int)(end ? (size_t)(end - entry) : strlen(entry)) : 0;
		if (entry) error = snprintf(file, sizeof(file), "%.*s%s%s", length, entry, length ? "/" : "", program)
			>= (int)sizeof(file) ? ENAMETOOLONG : 0;
		else error = snprintf(file, sizeof(file), "%s", program) >= (int)sizeof(file) ? ENAMETOOLONG : 0;
		if (!error) error = absolute(path, directory, file);
		if (error) break;
		const int child = spawn_packet(path, argv, envp, directory, mappings, mapped, signals, session);
		if (child > 0) {
			if (pid) *pid = child;
			break;
		}
		error = -child;
		if (!end || (error != ENOENT && error != ENOTDIR)) break;
		entry = end + 1;
		error = 0;
	}
	while (open_count) close(opened[--open_count]);
	free(opened);
	free(mappings);
	return error;
}
