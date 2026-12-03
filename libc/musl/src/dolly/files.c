#define _GNU_SOURCE
/* Files and their descriptors: reads, writes, opening, metadata, sizes. */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/uio.h>
#include "dolly.h"
#include "kstat.h"

/* What one write packet carries. */
#define IO_CHUNK 16384u

_Static_assert(SEEK_SET == DOLLY_PROCESS_SEEK_SET && SEEK_CUR == DOLLY_PROCESS_SEEK_CURRENT &&
               SEEK_END == DOLLY_PROCESS_SEEK_END, "seek whence encoding");

uint32_t __dolly_directory(int directory)
{
	return directory == AT_FDCWD ? UINT32_MAX : (uint32_t)directory;
}

int __dolly_path_size(const char *path, size_t *size)
{
	if (!path) return -EFAULT;
	*size = strnlen(path, PATH_MAX + 1u);
	if (*size == 0) return -ENOENT;
	return *size > PATH_MAX ? -ENAMETOOLONG : 0;
}

int64_t __dolly_call_with_path(uint32_t operation, const void *header, size_t header_size,
                               const char *path, size_t path_size, void *response, size_t capacity)
{
	unsigned char packet[64 + PATH_MAX];
	memcpy(packet, header, header_size);
	memcpy(packet + header_size, path, path_size);
	return dolly_process_call(operation, packet, header_size + path_size, response, capacity);
}

int64_t __dolly_path_call(uint32_t operation, int directory, uint32_t flags, const char *path,
                          void *response, size_t capacity)
{
	size_t path_size;
	const int checked = __dolly_path_size(path, &path_size);
	if (checked) return checked;
	const dolly_process_path_request request = {__dolly_directory(directory), flags, 0, (uint32_t)path_size};
	return __dolly_call_with_path(operation, &request, sizeof(request), path, path_size, response, capacity);
}

static long read_one(int descriptor, void *buffer, size_t size)
{
	if (size > DOLLY_PROCESS_PACKET_LIMIT) size = DOLLY_PROCESS_PACKET_LIMIT;
	const dolly_process_fd_io_request request = {(uint32_t)descriptor, 0, size};
	return dolly_process_call(DOLLY_PROCESS_FD_READ, &request, sizeof(request), buffer, size);
}

static int is_regular_file(int descriptor)
{
	struct kstat metadata;
	return !__dolly_fstat(descriptor, &metadata) && S_ISREG(metadata.st_mode);
}

/* A packet is bounded to DOLLY_PROCESS_PACKET_LIMIT. POSIX read() permits a
 * short result, but Linux fills a read of a regular file up to end of file and
 * much software assumes so (DarkPlaces loads whole files with one read); a
 * pipe or terminal keeps returning what is there, since a second packet could
 * block after the first delivered all available data. Only a full first
 * packet costs the one stat that tells the two apart. An error or handled
 * signal after some bytes were read returns those bytes, as Linux does. */
static long read_full(int descriptor, unsigned char *buffer, size_t size)
{
	size_t completed = 0;
	int regular = -1;
	while (completed < size) {
		const size_t wanted = size - completed;
		const long result = read_one(descriptor, buffer + completed, wanted);
		if (result < 0) return completed ? (long)completed : result;
		completed += result;
		if ((size_t)result != (wanted > DOLLY_PROCESS_PACKET_LIMIT ? DOLLY_PROCESS_PACKET_LIMIT : wanted))
			break;
		if (regular < 0) regular = is_regular_file(descriptor);
		if (!regular) break;
	}
	return completed;
}

long __dolly_sys_read(long descriptor, long buffer, long size)
{
	return read_full(descriptor, (unsigned char *)buffer, size);
}

/* Several buffers read as one, so that a pipe yields what is there once. */
long __dolly_sys_readv(long descriptor, long vectors, long count)
{
	const struct iovec *vector = (const struct iovec *)vectors;
	if (count < 0 || count > IOV_MAX) return -EINVAL;
	if (count == 0) return 0;
	size_t size = 0;
	for (long index = 0; index < count; ++index) {
		if (vector[index].iov_len > SSIZE_MAX - size) return -EINVAL;
		size += vector[index].iov_len;
	}
	if (count == 1 || size == vector[0].iov_len) return read_full(descriptor, vector[0].iov_base, vector[0].iov_len);
	unsigned char *bytes = malloc(size);
	if (!bytes) return -ENOMEM;
	const long result = read_full(descriptor, bytes, size);
	for (long index = 0, offset = 0; result > offset && index < count; ++index) {
		const size_t part = vector[index].iov_len < (size_t)(result - offset) ? vector[index].iov_len : result - offset;
		memcpy(vector[index].iov_base, bytes + offset, part);
		offset += part;
	}
	free(bytes);
	return result;
}

/* Gathers VECTORS into packets until all is written or one fails after some
 * bytes went (which returns those). The kernel takes what fits: a blocking
 * pipe or terminal then waits for room, so a write returns its whole count as
 * POSIX has it, and a nonblocking one fails EAGAIN. A write to a pipe nobody
 * reads raises SIGPIPE, as on Linux. */
static long write_vectors(int descriptor, const struct iovec *vector, long count)
{
	struct { dolly_process_fd_io_request header; unsigned char bytes[IO_CHUNK]; } packet;
	size_t completed = 0, offset = 0;
	while (count > 0) {
		size_t size = 0;
		for (long index = 0; index < count && size < IO_CHUNK; ++index) {
			const size_t start = index == 0 ? offset : 0;
			const size_t part = vector[index].iov_len - start < IO_CHUNK - size
				? vector[index].iov_len - start : IO_CHUNK - size;
			memcpy(packet.bytes + size, (const unsigned char *)vector[index].iov_base + start, part);
			size += part;
		}
		if (size == 0 && completed) break;
		packet.header = (dolly_process_fd_io_request){(uint32_t)descriptor, 0, size};
		dolly_process_io_result response = {0};
		const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_WRITE, &packet,
		                                          sizeof(packet.header) + size, &response, sizeof(response));
		if (result == -EPIPE) __dolly_raise(SIGPIPE);
		if (result < 0) return completed ? (long)completed : result;
		if (result != sizeof(response) || response.size > size) return -EIO;
		completed += response.size;
		if (response.size == 0) break;
		size_t written = response.size;
		while (count > 0 && written >= vector[0].iov_len - offset) {
			written -= vector[0].iov_len - offset;
			++vector;
			--count;
			offset = 0;
		}
		offset += written;
	}
	return completed;
}

long __dolly_sys_write(long descriptor, long buffer, long size)
{
	const struct iovec vector = {(void *)buffer, size};
	return write_vectors(descriptor, &vector, 1);
}

long __dolly_sys_writev(long descriptor, long vectors, long count)
{
	if (count < 0 || count > IOV_MAX) return -EINVAL;
	return write_vectors(descriptor, (const struct iovec *)vectors, count);
}

static long pread_vectors(int descriptor, const struct iovec *vector, long count, off_t offset)
{
	if (offset < 0) return -EINVAL;
	size_t completed = 0;
	for (long index = 0; index < count; ++index) {
		unsigned char *cursor = vector[index].iov_base;
		size_t remaining = vector[index].iov_len;
		while (remaining) {
			const size_t chunk = remaining > DOLLY_PROCESS_PACKET_LIMIT ? DOLLY_PROCESS_PACKET_LIMIT : remaining;
			const dolly_process_fd_pread_request request = {(uint32_t)descriptor, 0, offset + completed, chunk};
			const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_PREAD, &request, sizeof(request),
			                                          cursor, chunk);
			if (result < 0) return completed ? (long)completed : result;
			completed += result;
			cursor += result;
			remaining -= result;
			if ((size_t)result != chunk) return completed;
		}
	}
	return completed;
}

static long pwrite_vectors(int descriptor, const struct iovec *vector, long count, off_t offset)
{
	if (offset < 0) return -EINVAL;
	struct { dolly_process_fd_pread_request header; unsigned char bytes[IO_CHUNK]; } packet;
	size_t completed = 0;
	for (long index = 0; index < count; ++index) {
		const unsigned char *cursor = vector[index].iov_base;
		size_t remaining = vector[index].iov_len;
		while (remaining) {
			const size_t chunk = remaining > IO_CHUNK ? IO_CHUNK : remaining;
			packet.header = (dolly_process_fd_pread_request){(uint32_t)descriptor, 0, offset + completed, chunk};
			memcpy(packet.bytes, cursor, chunk);
			dolly_process_io_result response = {0};
			const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_PWRITE, &packet,
			                                          sizeof(packet.header) + chunk, &response, sizeof(response));
			if (result < 0) return completed ? (long)completed : result;
			if (result != sizeof(response) || response.size > chunk) return -EIO;
			completed += response.size;
			cursor += response.size;
			remaining -= response.size;
			if (response.size == 0) return completed;
		}
	}
	return completed;
}

long __dolly_sys_pread64(long descriptor, long buffer, long size, long offset)
{
	const struct iovec vector = {(void *)buffer, size};
	return pread_vectors(descriptor, &vector, 1, offset);
}

long __dolly_sys_pwrite64(long descriptor, long buffer, long size, long offset)
{
	const struct iovec vector = {(void *)buffer, size};
	return pwrite_vectors(descriptor, &vector, 1, offset);
}

/* The offset's high half, Linux's fifth argument, is zero on a 64-bit target. */
long __dolly_sys_preadv(long descriptor, long vectors, long count, long offset, long high)
{
	if (count < 0 || count > IOV_MAX) return -EINVAL;
	return pread_vectors(descriptor, (const struct iovec *)vectors, count, offset);
}

long __dolly_sys_pwritev(long descriptor, long vectors, long count, long offset, long high)
{
	if (count < 0 || count > IOV_MAX) return -EINVAL;
	return pwrite_vectors(descriptor, (const struct iovec *)vectors, count, offset);
}

static uint32_t open_flags(int flags)
{
	uint32_t result = 0;
	switch (flags & O_ACCMODE) {
	case O_RDONLY: result = DOLLY_PROCESS_OPEN_READ; break;
	case O_WRONLY: result = DOLLY_PROCESS_OPEN_WRITE; break;
	case O_RDWR: result = DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE; break;
	default: return 0;
	}
	if (flags & O_CREAT) result |= DOLLY_PROCESS_OPEN_CREATE;
	if (flags & O_EXCL) result |= DOLLY_PROCESS_OPEN_EXCLUSIVE;
	if (flags & O_TRUNC) result |= DOLLY_PROCESS_OPEN_TRUNCATE;
	if (flags & O_APPEND) result |= DOLLY_PROCESS_OPEN_APPEND;
	if (flags & O_CLOEXEC) result |= DOLLY_PROCESS_OPEN_CLOEXEC;
	if (flags & O_DIRECTORY) result |= DOLLY_PROCESS_OPEN_DIRECTORY;
	if (flags & O_NOFOLLOW) result |= DOLLY_PROCESS_OPEN_NOFOLLOW;
	return result;
}

/* The mode is not part of Dolly's ABI: there is no permission model. */
long __dolly_sys_openat(long directory, long path, long flags, long mode)
{
	const uint32_t translated = open_flags(flags);
	if (!translated) return -EINVAL;
	dolly_process_path_open_response response = {0};
	const int64_t result = __dolly_path_call(DOLLY_PROCESS_PATH_OPEN, directory, translated,
	                                         (const char *)path, &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response) || response.reserved) return -EIO;
	const int descriptor = __dolly_made(response.descriptor);
	if (flags & O_NONBLOCK) {
		const long error = __dolly_set_status_flags(descriptor, O_NONBLOCK);
		if (error) {
			__dolly_sys_close(descriptor);
			return error;
		}
	}
	return descriptor;
}

long __dolly_sys_close(long descriptor)
{
	if (__dolly_vfork_child) {
		/* The parent's descriptor is kept; closing it is the parent's
		 * process closing one, which must leave its locks. */
		const long error = __dolly_vfork_keep(descriptor);
		if (error) return error;
		__dolly_keep_locks(descriptor);
	}
	const dolly_process_fd_request request = {(uint32_t)descriptor, 0};
	return dolly_process_call(DOLLY_PROCESS_FD_CLOSE, &request, sizeof(request), NULL, 0);
}

long __dolly_sys_lseek(long descriptor, long offset, long whence)
{
	const dolly_process_fd_seek_request request = {(uint32_t)descriptor, (uint32_t)whence, offset};
	dolly_process_fd_seek_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_SEEK, &request, sizeof(request),
	                                          &response, sizeof(response));
	if (result < 0) return result;
	return result == sizeof(response) ? (long)response.offset : -EIO;
}

static mode_t file_type_mode(uint32_t type)
{
	switch (type) {
	case DOLLY_PROCESS_FILE_REGULAR: return S_IFREG;
	case DOLLY_PROCESS_FILE_DIRECTORY: return S_IFDIR;
	case DOLLY_PROCESS_FILE_SYMBOLIC_LINK: return S_IFLNK;
	case DOLLY_PROCESS_FILE_CHARACTER_DEVICE: return S_IFCHR;
	case DOLLY_PROCESS_FILE_BLOCK_DEVICE: return S_IFBLK;
	case DOLLY_PROCESS_FILE_FIFO: return S_IFIFO;
	case DOLLY_PROCESS_FILE_SOCKET: return S_IFSOCK;
	default: return 0;
	}
}

static long decode_stat(int64_t result, const dolly_process_stat_response *source, struct kstat *target)
{
	if (result < 0) return result;
	if (result != sizeof(*source) || source->reserved[0] || source->reserved[1] || (source->mode & ~07777u))
		return -EIO;
	*target = (struct kstat){
		.st_dev = source->device,
		.st_ino = source->inode,
		.st_mode = file_type_mode(source->file_type) | source->mode,
		.st_nlink = source->link_count,
		.st_uid = source->user,
		.st_gid = source->group,
		.st_size = source->size,
		.st_blksize = source->block_size,
		.st_blocks = source->blocks,
		.st_atime_sec = source->access_nanoseconds / 1000000000u,
		.st_atime_nsec = source->access_nanoseconds % 1000000000u,
		.st_mtime_sec = source->modification_nanoseconds / 1000000000u,
		.st_mtime_nsec = source->modification_nanoseconds % 1000000000u,
		.st_ctime_sec = source->change_nanoseconds / 1000000000u,
		.st_ctime_nsec = source->change_nanoseconds % 1000000000u,
	};
	return 0;
}

long __dolly_fstat(int descriptor, struct kstat *metadata)
{
	const dolly_process_fd_request request = {(uint32_t)descriptor, 0};
	dolly_process_stat_response response;
	return decode_stat(dolly_process_call(DOLLY_PROCESS_FD_STAT, &request, sizeof(request),
	                                      &response, sizeof(response)), &response, metadata);
}

long __dolly_stat(int directory, const char *path, uint32_t flags, struct kstat *metadata)
{
	dolly_process_stat_response response;
	return decode_stat(__dolly_path_call(DOLLY_PROCESS_PATH_STAT, directory, flags, path,
	                                     &response, sizeof(response)), &response, metadata);
}

long __dolly_sys_fstat(long descriptor, long metadata)
{
	return __dolly_fstat(descriptor, (struct kstat *)metadata);
}

long __dolly_sys_newfstatat(long directory, long path, long metadata, long flags)
{
	/* No automounts: AT_NO_AUTOMOUNT is met by doing nothing. */
	if (flags & ~(AT_SYMLINK_NOFOLLOW | AT_NO_AUTOMOUNT | AT_EMPTY_PATH)) return -EINVAL;
	const char *name = (const char *)path;
	if ((flags & AT_EMPTY_PATH) && name && !*name) {
		return directory == AT_FDCWD ? __dolly_stat(AT_FDCWD, ".", 0, (struct kstat *)metadata)
		                             : __dolly_fstat(directory, (struct kstat *)metadata);
	}
	return __dolly_stat(directory, name, flags & AT_SYMLINK_NOFOLLOW ? DOLLY_PROCESS_PATH_NOFOLLOW : 0,
	                    (struct kstat *)metadata);
}

static long decode_filesystem_stat(int64_t result, const dolly_process_filesystem_stat_response *source,
                                   struct statfs *target)
{
	if (result < 0) return result;
	if (result != sizeof(*source) || source->reserved) return -EIO;
	*target = (struct statfs){
		.f_type = source->type,
		.f_bsize = source->block_size,
		.f_blocks = source->blocks,
		.f_bfree = source->blocks_free,
		.f_bavail = source->blocks_available,
		.f_files = source->files,
		.f_ffree = source->files_free,
		.f_fsid = {{source->filesystem_id[0], source->filesystem_id[1]}},
		.f_namelen = source->maximum_name_length,
		.f_frsize = source->fragment_size,
		.f_flags = source->flags,
	};
	return 0;
}

long __dolly_sys_statfs(long path, long metadata)
{
	dolly_process_filesystem_stat_response response;
	return decode_filesystem_stat(__dolly_path_call(DOLLY_PROCESS_PATH_STAT_FILESYSTEM, AT_FDCWD, 0,
	                                                (const char *)path, &response, sizeof(response)),
	                              &response, (struct statfs *)metadata);
}

long __dolly_sys_fstatfs(long descriptor, long metadata)
{
	const dolly_process_fd_request request = {(uint32_t)descriptor, 0};
	dolly_process_filesystem_stat_response response;
	return decode_filesystem_stat(dolly_process_call(DOLLY_PROCESS_FD_STAT_FILESYSTEM, &request,
	                                                 sizeof(request), &response, sizeof(response)),
	                              &response, (struct statfs *)metadata);
}

long __dolly_sys_ftruncate(long descriptor, long size)
{
	if (size < 0) return -EINVAL;
	const dolly_process_fd_truncate_request request = {(uint32_t)descriptor, 0, (uint64_t)size};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_TRUNCATE, &request, sizeof(request), NULL, 0);
	return result < 0 ? result : 0;
}

long __dolly_sys_truncate(long path, long size)
{
	if (size < 0) return -EINVAL;
	const long descriptor = __dolly_sys_openat(AT_FDCWD, path, O_WRONLY, 0);
	if (descriptor < 0) return descriptor;
	long result = __dolly_keep_locks(descriptor);
	if (!result) result = __dolly_sys_ftruncate(descriptor, size);
	const long closed = __dolly_sys_close(descriptor);
	return result ? result : closed < 0 ? closed : 0;
}

/* The file grows to cover the range; Dolly's files have no holes to fill. */
long __dolly_sys_fallocate(long descriptor, long mode, long offset, long length)
{
	if (mode) return -ENOTSUP;
	if (offset < 0 || length <= 0 || offset > INT64_MAX - length) return -EINVAL;
	struct kstat metadata;
	const long stated = __dolly_fstat(descriptor, &metadata);
	if (stated) return stated;
	return metadata.st_size >= offset + length ? 0 : __dolly_sys_ftruncate(descriptor, offset + length);
}

/* Advice never changes what a file holds: it is taken and ignored, for an
 * open descriptor. */
long __dolly_sys_fadvise64(long descriptor, long offset, long length, long advice)
{
	if (offset < 0 || length < 0 || advice < POSIX_FADV_NORMAL || advice > POSIX_FADV_NOREUSE) return -EINVAL;
	struct kstat metadata;
	return __dolly_fstat(descriptor, &metadata);
}

long __dolly_sys_fsync(long descriptor)
{
	const dolly_process_fd_request request = {(uint32_t)descriptor, 0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_SYNC, &request, sizeof(request), NULL, 0);
	return result < 0 ? result : 0;
}

long __dolly_sys_fdatasync(long descriptor)
{
	return __dolly_sys_fsync(descriptor);
}

/* The file system is in memory: nothing waits to be written. */
long __dolly_sys_sync(void)
{
	return 0;
}

static long encode_time(const struct timespec *source, dolly_process_timestamp *target)
{
	*target = (dolly_process_timestamp){0};
	if (source->tv_nsec == UTIME_NOW) target->flags = DOLLY_PROCESS_TIME_NOW;
	else if (source->tv_nsec == UTIME_OMIT) target->flags = DOLLY_PROCESS_TIME_OMIT;
	else if (source->tv_nsec < 0 || source->tv_nsec >= 1000000000L) return -EINVAL;
	else *target = (dolly_process_timestamp){source->tv_sec, (uint32_t)source->tv_nsec, 0};
	return 0;
}

static long encode_times(const struct timespec *times, dolly_process_timestamp *access,
                         dolly_process_timestamp *modification)
{
	static const struct timespec now[2] = {{.tv_nsec = UTIME_NOW}, {.tv_nsec = UTIME_NOW}};
	if (!times) times = now;
	const long result = encode_time(&times[0], access);
	return result ? result : encode_time(&times[1], modification);
}

/* A null path sets the times of the descriptor itself (futimens). */
long __dolly_sys_utimensat(long directory, long path, long times, long flags)
{
	if (flags & ~AT_SYMLINK_NOFOLLOW) return -EINVAL;
	long result;
	if (!path) {
		if (directory < 0) return directory == AT_FDCWD ? -EFAULT : -EBADF;
		dolly_process_fd_times_request request = {.descriptor = (uint32_t)directory};
		if ((result = encode_times((const struct timespec *)times, &request.access, &request.modification)))
			return result;
		const int64_t called = dolly_process_call(DOLLY_PROCESS_FD_SET_TIMES, &request, sizeof(request), NULL, 0);
		return called < 0 ? called : 0;
	}
	size_t path_size;
	if ((result = __dolly_path_size((const char *)path, &path_size))) return result;
	dolly_process_path_times_request request = {
		.directory_descriptor = __dolly_directory(directory),
		.flags = flags & AT_SYMLINK_NOFOLLOW ? DOLLY_PROCESS_PATH_NOFOLLOW : 0,
		.path_size = (uint32_t)path_size,
	};
	if ((result = encode_times((const struct timespec *)times, &request.access, &request.modification)))
		return result;
	const int64_t called = __dolly_call_with_path(DOLLY_PROCESS_PATH_SET_TIMES, &request, sizeof(request),
	                                              (const char *)path, path_size, NULL, 0);
	return called < 0 ? called : 0;
}
