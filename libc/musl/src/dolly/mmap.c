/* Mappings in a process's private memory (today's process/mmap.c, as system
 * calls). A mapping is a block of the allocator filled through the file's
 * descriptor; a MAP_SHARED mapping of a descriptor open for writing retains a
 * duplicate for msync and munmap to write back, and every mapping outlives the
 * descriptor it came from. A retained descriptor takes a number the program
 * sees, which Linux's mappings do not: one that can never write (O_RDONLY)
 * keeps none, so musl's time zone file, mapped for good, holds no descriptor.
 *
 * WebAssembly cannot revoke access to part of its memory: munmap takes a
 * whole mapping, or a range holding none; mprotect only grants what is there. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include "dolly.h"
#include "kstat.h"
#include "lock.h"

struct mapping {
	unsigned char *address;
	size_t length;
	uint64_t file_offset;
	int descriptor, protection, flags;
	struct mapping *next;
};

static struct mapping *mappings;
static volatile int mapping_lock[1];

static struct mapping *find(uintptr_t start, size_t length)
{
	for (struct mapping *mapping = mappings; mapping; mapping = mapping->next) {
		const uintptr_t mapped = (uintptr_t)mapping->address;
		if (start >= mapped && length <= mapping->length && start - mapped <= mapping->length - length)
			return mapping;
	}
	return NULL;
}

/* The file's bytes from OFFSET, zero past its end. */
static long fill(int descriptor, unsigned char *address, size_t length, uint64_t offset)
{
	size_t done = 0;
	while (done < length) {
		const long result = __dolly_sys_pread64(descriptor, (long)(address + done), length - done, offset + done);
		if (result < 0) return result;
		if (result == 0) break;
		done += result;
	}
	memset(address + done, 0, length - done);
	return 0;
}

static long write_back(const struct mapping *mapping, const unsigned char *address, size_t length)
{
	if (mapping->descriptor < 0 || (mapping->flags & MAP_TYPE) != MAP_SHARED || !(mapping->protection & PROT_WRITE))
		return 0;
	struct kstat file;
	const long stated = __dolly_fstat(mapping->descriptor, &file);
	if (stated) return stated;
	const uint64_t offset = mapping->file_offset + (address - mapping->address);
	if (offset >= (uint64_t)file.st_size) return 0;
	if (length > file.st_size - offset) length = file.st_size - offset;
	for (size_t done = 0; done < length;) {
		const long result = __dolly_sys_pwrite64(mapping->descriptor, (long)(address + done), length - done, offset + done);
		if (result < 0) return result;
		if (result == 0) return -EIO;
		done += result;
	}
	return 0;
}

/* Zeroes the pages of the allocator's block that are not zero already. A page
 * nothing ever wrote, which memory.grow gave or the break never reached, only
 * reads zero and stays untouched: the browser makes it resident when the
 * program writes it, where zeroing it made all of a mapping resident at once. */
static void zero_written_pages(unsigned char *address, size_t length)
{
	for (size_t offset = 0; offset < length; offset += 4096) {
		const size_t size = length - offset < 4096 ? length - offset : 4096;
		unsigned char written = 0;
		for (size_t index = 0; index < size; ++index) written |= address[offset + index];
		if (written) memset(address + offset, 0, size);
	}
}

static long map(size_t length, int protection, int flags, int descriptor, off_t offset)
{
	if (!length || (protection & ~(PROT_READ | PROT_WRITE | PROT_EXEC))) return -EINVAL;
	/* POSIX's word for protections the implementation cannot give; musl turns
	 * an EPERM of an anonymous mapping into ENOMEM, which it is not. */
	if (protection & PROT_EXEC) return -ENOTSUP;
	const int type = flags & MAP_TYPE;
	if (type != MAP_PRIVATE && type != MAP_SHARED) return -EINVAL;
	if (flags & MAP_FIXED) return -ENOTSUP;
	if (offset < 0) return -EINVAL;
	int retained = -1;
	if (!(flags & MAP_ANONYMOUS)) {
		const long status = __dolly_sys_fcntl(descriptor, F_GETFL, 0);
		if (status < 0) return status;
		struct kstat file;
		const long stated = __dolly_fstat(descriptor, &file);
		if (stated) return stated;
		/* What has no bytes to map, a directory, pipe or socket (POSIX: ENODEV). */
		if (!S_ISREG(file.st_mode) && !S_ISCHR(file.st_mode)) return -ENODEV;
		if ((status & O_ACCMODE) == O_WRONLY ||
		    (type == MAP_SHARED && (protection & PROT_WRITE) && (status & O_ACCMODE) != O_RDWR)) return -EACCES;
		if (type == MAP_SHARED && (status & O_ACCMODE) == O_RDWR) {
			retained = __dolly_sys_dup(descriptor);
			if (retained < 0) return retained;
			const long kept = __dolly_keep_locks(retained);
			if (kept) {
				__dolly_sys_close(retained);
				return kept;
			}
		}
	}
	struct mapping *mapping = malloc(sizeof(*mapping));
	void *address = NULL;
	long result = mapping && !posix_memalign(&address, PAGESIZE, length) ? 0 : -ENOMEM;
	if (!result) {
		zero_written_pages(address, length);
		if (!(flags & MAP_ANONYMOUS)) result = fill(descriptor, address, length, offset);
	}
	if (result) {
		if (retained >= 0) __dolly_sys_close(retained);
		free(address);
		free(mapping);
		return result;
	}
	*mapping = (struct mapping){address, length, offset, retained, protection, flags, mappings};
	mappings = mapping;
	return (long)address;
}

/* A whole mapping, or a range that holds none, which POSIX unmaps by doing
 * nothing; part of a mapping cannot be unmapped (EINVAL). */
static long unmap(unsigned char *address, size_t length)
{
	if (!length) return -EINVAL;
	struct mapping **link = &mappings;
	while (*link && ((*link)->address != address || (*link)->length != length)) link = &(*link)->next;
	if (!*link) {
		for (const struct mapping *mapping = mappings; mapping; mapping = mapping->next)
			if (mapping->address < address + length && address < mapping->address + mapping->length) return -EINVAL;
		return 0;
	}
	struct mapping *mapping = *link;
	const long result = write_back(mapping, address, length);
	if (result) return result;
	*link = mapping->next;
	if (mapping->descriptor >= 0) __dolly_sys_close(mapping->descriptor);
	free(mapping->address);
	free(mapping);
	return 0;
}

static long advise(unsigned char *address, size_t length, int advice)
{
	const struct mapping *mapping = find((uintptr_t)address, length);
	if (!length || !mapping) return -ENOMEM;
	switch (advice) {
	case MADV_NORMAL:
	case MADV_RANDOM:
	case MADV_SEQUENTIAL:
	case MADV_WILLNEED:
	case MADV_FREE:
		return 0;
	case MADV_DONTNEED:
		/* The range reads as freshly mapped afterwards: zero when anonymous,
		 * the file's bytes when shared. A private file mapping, or a shared
		 * one of a read-only descriptor, keeps no descriptor to read from. */
		if (mapping->flags & MAP_ANONYMOUS) {
			memset(address, 0, length);
			return 0;
		}
		if (mapping->descriptor < 0) return -ENOTSUP;
		return fill(mapping->descriptor, address, length, mapping->file_offset + (address - mapping->address));
	default:
		return -EINVAL;
	}
}

/* WebAssembly memory is always readable and writable and never executable:
 * a grant of read and write is already true, and a shared mapping made without
 * write is then written back as one made with it. */
static long protect(uintptr_t address, size_t length, int protection)
{
	if (protection != (PROT_READ | PROT_WRITE)) return -ENOTSUP;
	for (struct mapping *mapping = mappings; mapping; mapping = mapping->next) {
		const uintptr_t start = (uintptr_t)mapping->address;
		if ((mapping->flags & (MAP_ANONYMOUS | MAP_TYPE)) != MAP_SHARED || (mapping->protection & PROT_WRITE) ||
		    address >= start + mapping->length || start >= address + length) continue;
		/* A shared mapping keeps a descriptor only when it was opened for writing. */
		if (mapping->descriptor < 0) return -EACCES;
		mapping->protection |= PROT_WRITE;
	}
	return 0;
}

long __dolly_sys_mmap(long address, long length, long protection, long flags, long descriptor, long offset)
{
	LOCK(mapping_lock);
	const long result = map(length, protection, flags, descriptor, offset);
	UNLOCK(mapping_lock);
	return result;
}

long __dolly_sys_munmap(long address, long length)
{
	LOCK(mapping_lock);
	const long result = unmap((unsigned char *)address, length);
	UNLOCK(mapping_lock);
	return result;
}

long __dolly_sys_msync(long address, long length, long flags)
{
	if (!length || (flags & ~(MS_ASYNC | MS_SYNC | MS_INVALIDATE)) || !(flags & MS_ASYNC) == !(flags & MS_SYNC))
		return -EINVAL;
	LOCK(mapping_lock);
	const struct mapping *mapping = find(address, length);
	const long result = mapping ? write_back(mapping, (unsigned char *)address, length) : -ENOMEM;
	UNLOCK(mapping_lock);
	return result;
}

long __dolly_sys_madvise(long address, long length, long advice)
{
	LOCK(mapping_lock);
	const long result = advise((unsigned char *)address, length, advice);
	UNLOCK(mapping_lock);
	return result;
}

/* No page of a process's memory is ever written out: locked is how it always
 * is. A mapping neither moves nor grows: realloc copies. */
long __dolly_sys_mlock(long address, long length)
{
	return 0;
}

long __dolly_sys_munlock(long address, long length)
{
	return 0;
}

long __dolly_sys_mlockall(long flags)
{
	return 0;
}

long __dolly_sys_munlockall(void)
{
	return 0;
}

long __dolly_sys_mremap(long address, long length, long new_length, long flags, long new_address)
{
	return -ENOMEM;
}

long __dolly_sys_mprotect(long address, long length, long protection)
{
	LOCK(mapping_lock);
	const long result = protect(address, length, protection);
	UNLOCK(mapping_lock);
	return result;
}
