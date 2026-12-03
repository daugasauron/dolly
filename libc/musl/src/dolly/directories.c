/* Paths: directories, names, links, the working directory, and the checks
 * that stand for permissions (Dolly has one user and no permission bits). */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "dolly.h"
#include "kstat.h"

static unsigned char directory_type(uint32_t type)
{
	switch (type) {
	case DOLLY_PROCESS_FILE_REGULAR: return DT_REG;
	case DOLLY_PROCESS_FILE_DIRECTORY: return DT_DIR;
	case DOLLY_PROCESS_FILE_SYMBOLIC_LINK: return DT_LNK;
	case DOLLY_PROCESS_FILE_CHARACTER_DEVICE: return DT_CHR;
	case DOLLY_PROCESS_FILE_BLOCK_DEVICE: return DT_BLK;
	case DOLLY_PROCESS_FILE_FIFO: return DT_FIFO;
	case DOLLY_PROCESS_FILE_SOCKET: return DT_SOCK;
	default: return DT_UNKNOWN;
	}
}

/* Each entry as a whole struct dirent, as many as BUFFER holds. */
long __dolly_sys_getdents64(long descriptor, long buffer, long size)
{
	const size_t limit = size / sizeof(struct dirent);
	if (!buffer) return -EFAULT;
	if (!limit) return -EINVAL;
	if (limit > UINT32_MAX) return -E2BIG;
	size_t capacity = limit * (sizeof(dolly_process_directory_entry) + sizeof(((struct dirent *)0)->d_name) - 1);
	if (capacity > DOLLY_PROCESS_PACKET_LIMIT) capacity = DOLLY_PROCESS_PACKET_LIMIT;
	unsigned char *packet = malloc(capacity);
	if (!packet) return -ENOMEM;
	const dolly_process_directory_request request = {(uint32_t)descriptor, (uint32_t)limit, UINT64_MAX, 0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_READ_DIRECTORY, &request, sizeof(request),
	                                          packet, capacity);
	long output = result < 0 ? result : 0;
	for (size_t source = 0; result > 0 && source < (size_t)result;) {
		dolly_process_directory_entry encoded;
		if ((size_t)result - source < sizeof(encoded) || (size_t)size - output < sizeof(struct dirent)) {
			output = -EIO;
			break;
		}
		memcpy(&encoded, packet + source, sizeof(encoded));
		source += sizeof(encoded);
		if (!encoded.name_size || encoded.name_size >= sizeof(((struct dirent *)0)->d_name) ||
		    encoded.name_size > (size_t)result - source) {
			output = -EIO;
			break;
		}
		struct dirent *entry = (struct dirent *)((unsigned char *)buffer + output);
		memset(entry, 0, sizeof(*entry));
		entry->d_ino = encoded.inode;
		entry->d_off = encoded.next_cookie;
		entry->d_reclen = sizeof(*entry);
		entry->d_type = directory_type(encoded.file_type);
		memcpy(entry->d_name, packet + source, encoded.name_size);
		source += encoded.name_size;
		output += sizeof(*entry);
	}
	free(packet);
	return output;
}

static long path_operation(uint32_t operation, long directory, uint32_t flags, long path)
{
	const int64_t result = __dolly_path_call(operation, directory, flags, (const char *)path, NULL, 0);
	return result < 0 ? result : 0;
}

long __dolly_sys_mkdirat(long directory, long path, long mode)
{
	return path_operation(DOLLY_PROCESS_PATH_CREATE_DIRECTORY, directory, 0, path);
}

long __dolly_sys_unlinkat(long directory, long path, long flags)
{
	if (flags & ~AT_REMOVEDIR) return -EINVAL;
	return path_operation(DOLLY_PROCESS_PATH_REMOVE, directory, flags & AT_REMOVEDIR ? DOLLY_PROCESS_PATH_DIRECTORY : 0,
	                      path);
}

long __dolly_sys_chdir(long path)
{
	const long error = __dolly_vfork_child ? __dolly_vfork_directory() : 0;
	if (error) return error;
	return path_operation(DOLLY_PROCESS_PATH_SET_CURRENT_DIRECTORY, AT_FDCWD, 0, path);
}

long __dolly_sys_fchdir(long descriptor)
{
	if (descriptor < 0) return -EBADF;
	const long error = __dolly_vfork_child ? __dolly_vfork_directory() : 0;
	if (error) return error;
	return path_operation(DOLLY_PROCESS_PATH_SET_CURRENT_DIRECTORY, descriptor, 0, (long)".");
}

static long two_paths(uint32_t operation, long old_directory, long old_path, long new_directory, long new_path)
{
	size_t old_size, new_size;
	long checked = __dolly_path_size((const char *)old_path, &old_size);
	if (!checked) checked = __dolly_path_size((const char *)new_path, &new_size);
	if (checked) return checked;
	unsigned char packet[sizeof(dolly_process_two_path_request) + 2 * PATH_MAX];
	const dolly_process_two_path_request request = {
		__dolly_directory(old_directory), __dolly_directory(new_directory), (uint32_t)old_size, (uint32_t)new_size,
	};
	memcpy(packet, &request, sizeof(request));
	memcpy(packet + sizeof(request), (const char *)old_path, old_size);
	memcpy(packet + sizeof(request) + old_size, (const char *)new_path, new_size);
	const int64_t result = dolly_process_call(operation, packet, sizeof(request) + old_size + new_size, NULL, 0);
	return result < 0 ? result : 0;
}

/* RENAME_NOREPLACE, RENAME_EXCHANGE and RENAME_WHITEOUT are not Dolly's. */
long __dolly_sys_renameat2(long old_directory, long old_path, long new_directory, long new_path, long flags)
{
	if (flags) return -EINVAL;
	return two_paths(DOLLY_PROCESS_PATH_RENAME, old_directory, old_path, new_directory, new_path);
}

long __dolly_sys_linkat(long old_directory, long old_path, long new_directory, long new_path, long flags)
{
	if (flags) return -ENOTSUP;
	return two_paths(DOLLY_PROCESS_PATH_LINK, old_directory, old_path, new_directory, new_path);
}

long __dolly_sys_symlinkat(long target, long directory, long path)
{
	return two_paths(DOLLY_PROCESS_PATH_SYMLINK, AT_FDCWD, target, directory, path);
}

long __dolly_sys_readlinkat(long directory, long path, long buffer, long size)
{
	if (!buffer && size) return -EFAULT;
	const int64_t result = __dolly_path_call(DOLLY_PROCESS_PATH_READLINK, directory, 0, (const char *)path,
	                                         (char *)buffer, size);
	return result <= INT_MAX ? result : -EOVERFLOW;
}

/* One user and no permission bits: access is existence, and chmod and chown
 * change nothing of a file that exists. */
static long existing_path(long directory, long path, long flags)
{
	if (flags & ~AT_SYMLINK_NOFOLLOW) return -EINVAL;
	struct kstat metadata;
	return __dolly_stat(directory, (const char *)path, flags ? DOLLY_PROCESS_PATH_NOFOLLOW : 0, &metadata);
}

static long existing_descriptor(long descriptor)
{
	struct kstat metadata;
	return __dolly_fstat(descriptor, &metadata);
}

long __dolly_sys_faccessat2(long directory, long path, long mode, long flags)
{
	if (mode & ~(R_OK | W_OK | X_OK) || flags & ~(AT_SYMLINK_NOFOLLOW | AT_EACCESS)) return -EINVAL;
	return existing_path(directory, path, flags & AT_SYMLINK_NOFOLLOW);
}

long __dolly_sys_faccessat(long directory, long path, long mode)
{
	return __dolly_sys_faccessat2(directory, path, mode, 0);
}

long __dolly_sys_fchmod(long descriptor, long mode)
{
	return existing_descriptor(descriptor);
}

long __dolly_sys_fchmodat2(long directory, long path, long mode, long flags)
{
	return existing_path(directory, path, flags);
}

long __dolly_sys_fchmodat(long directory, long path, long mode)
{
	return existing_path(directory, path, 0);
}

long __dolly_sys_fchown(long descriptor, long user, long group)
{
	return existing_descriptor(descriptor);
}

long __dolly_sys_fchownat(long directory, long path, long user, long group, long flags)
{
	return existing_path(directory, path, flags);
}

long __dolly_sys_getcwd(long buffer, long size)
{
	if (!buffer || !size) return -EINVAL;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_PATH_GET_CURRENT_DIRECTORY, NULL, 0, (char *)buffer, size);
	if (result < 0) return result;
	if (result > size || result == 0 || ((char *)buffer)[result - 1]) return -EIO;
	return result;
}
