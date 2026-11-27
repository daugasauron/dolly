#define _GNU_SOURCE

/*
 * Process-local mmap emulation for Dolly's WebAssembly target.
 *
 * A mapping is private Wasm memory, filled through Dolly's descriptor substrate.
 * A MAP_SHARED mapping of a descriptor open for writing retains one for
 * msync()/munmap() writeback; all mappings survive the caller closing the
 * original descriptor. A retained descriptor takes a number the program sees,
 * which Linux's mappings do not: one that can never write (O_RDONLY) keeps none,
 * so musl's time zone file, mapped for good, holds no descriptor.
 *
 * Wasm cannot revoke access to a subrange of linear memory. Version 0 therefore
 * supports whole-mapping munmap(), which is the only operation for which it can
 * provide honest lifetime semantics.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wasi/api.h>
#include "lock.h"

#define DOLLY_WASM_PAGE_SIZE 65536u
#define DOLLY_MMAP2_OFFSET_UNIT 4096u
#define DOLLY_HOST_PAGE_SIZE 4096u

typedef struct dolly_mapping {
  void *address;
  size_t length;
  uint64_t file_offset;
  int descriptor;
  int protection;
  int flags;
  struct dolly_mapping *next;
} dolly_mapping;

static dolly_mapping *mappings;
static dolly_lock mapping_lock;
int __dolly_keep_locks(int descriptor); /* libc-adapter.c */

static dolly_mapping *find_mapping(const void *address, size_t length) {
  const uintptr_t start = (uintptr_t)address;
  if (length > UINTPTR_MAX - start) return NULL;
  const uintptr_t end = start + length;
  for (dolly_mapping *mapping = mappings; mapping != NULL;
       mapping = mapping->next) {
    const uintptr_t mapped_start = (uintptr_t)mapping->address;
    if (mapping->length <= UINTPTR_MAX - mapped_start &&
        start >= mapped_start && end <= mapped_start + mapping->length) {
      return mapping;
    }
  }
  return NULL;
}

static int read_mapping(int descriptor, void *address, size_t length,
                        uint64_t offset) {
  unsigned char *cursor = address;
  size_t remaining = length;
  while (remaining != 0) {
    __wasi_iovec_t vector = {.buf = cursor, .buf_len = remaining};
    __wasi_size_t completed = 0;
    const __wasi_errno_t error = __wasi_fd_pread(
        (__wasi_fd_t)descriptor, &vector, 1, offset, &completed);
    if (error != 0) return -(int)error;
    if (completed > remaining) return -EIO;
    cursor += completed;
    remaining -= completed;
    offset += completed;
    if (completed == 0) break;
  }
  memset(cursor, 0, remaining);
  return 0;
}

static int write_mapping(const dolly_mapping *mapping,
                         const void *address, size_t length) {
  if (mapping->descriptor < 0 ||
      (mapping->flags & MAP_TYPE) != MAP_SHARED ||
      (mapping->protection & PROT_WRITE) == 0 || length == 0) {
    return 0;
  }
  const uintptr_t delta = (uintptr_t)address - (uintptr_t)mapping->address;
  const unsigned char *cursor = address;
  size_t remaining = length;
  uint64_t offset = mapping->file_offset + delta;
  struct stat metadata;
  if (fstat(mapping->descriptor, &metadata) != 0) return -errno;
  if (metadata.st_size < 0) return -EIO;
  if (offset >= (uint64_t)metadata.st_size) return 0;
  if (remaining > (uint64_t)metadata.st_size - offset) {
    remaining = (uint64_t)metadata.st_size - offset;
  }
  while (remaining != 0) {
    __wasi_ciovec_t vector = {.buf = cursor, .buf_len = remaining};
    __wasi_size_t completed = 0;
    const __wasi_errno_t error = __wasi_fd_pwrite(
        (__wasi_fd_t)mapping->descriptor, &vector, 1, offset, &completed);
    if (error != 0) return -(int)error;
    if (completed == 0 || completed > remaining) return -EIO;
    cursor += completed;
    remaining -= completed;
    offset += completed;
  }
  return 0;
}

/* Zeroes the pages of the allocator's block that are not zero already. A page
 * nothing ever wrote, which memory.grow gave or the break never reached, only
 * reads zero and stays untouched: the browser makes it resident when the
 * program writes it, where zeroing it made all of a mapping resident at once. */
static void zero_written_pages(unsigned char *address, size_t length) {
  for (size_t offset = 0; offset < length; offset += DOLLY_HOST_PAGE_SIZE) {
    const size_t size = length - offset < DOLLY_HOST_PAGE_SIZE ? length - offset : DOLLY_HOST_PAGE_SIZE;
    unsigned char written = 0;
    for (size_t index = 0; index < size; ++index) written |= address[offset + index];
    if (written) memset(address + offset, 0, size);
  }
}

static intptr_t mmap2(void *requested_address, size_t length,
                         int protection, int flags, int descriptor,
                         off_t page_offset) {
  (void)requested_address; /* A hint; MAP_FIXED is refused below. */
  if (length == 0) return -EINVAL;
  if ((protection & ~(PROT_READ | PROT_WRITE | PROT_EXEC)) != 0) return -EINVAL;
  /* POSIX's word for protections the implementation cannot give; musl turns
   * an EPERM of an anonymous mapping into ENOMEM, which it is not. */
  if ((protection & PROT_EXEC) != 0) return -ENOTSUP;
  const int mapping_type = flags & MAP_TYPE;
  if (mapping_type != MAP_PRIVATE && mapping_type != MAP_SHARED) return -EINVAL;
  if ((flags & MAP_FIXED) != 0) return -ENOTSUP;
  if (page_offset < 0 ||
      (uint64_t)page_offset > UINT64_MAX / DOLLY_MMAP2_OFFSET_UNIT) {
    return -EINVAL;
  }

  dolly_mapping *mapping = malloc(sizeof(*mapping));
  if (mapping == NULL) return -ENOMEM;
  void *address = NULL;
  if (posix_memalign(&address, DOLLY_WASM_PAGE_SIZE, length) != 0) {
    free(mapping);
    return -ENOMEM;
  }
  zero_written_pages(address, length);

  int retained_descriptor = -1;
  const uint64_t file_offset =
      (uint64_t)page_offset * DOLLY_MMAP2_OFFSET_UNIT;
  if ((flags & MAP_ANONYMOUS) == 0) {
    const int descriptor_flags = fcntl(descriptor, F_GETFL);
    struct stat file;
    if (descriptor_flags < 0 || fstat(descriptor, &file) != 0) {
      free(address);
      free(mapping);
      return -errno;
    }
    /* What has no bytes to map, a directory, pipe or socket (POSIX: ENODEV). */
    if (!S_ISREG(file.st_mode) && !S_ISCHR(file.st_mode)) {
      free(address);
      free(mapping);
      return -ENODEV;
    }
    if ((descriptor_flags & O_ACCMODE) == O_WRONLY ||
        (mapping_type == MAP_SHARED && (protection & PROT_WRITE) != 0 &&
         (descriptor_flags & O_ACCMODE) != O_RDWR)) {
      free(address);
      free(mapping);
      return -EACCES;
    }
    if (mapping_type == MAP_SHARED && (descriptor_flags & O_ACCMODE) == O_RDWR) {
      retained_descriptor = dup(descriptor);
      const int error = retained_descriptor < 0 ? errno : -__dolly_keep_locks(retained_descriptor);
      if (error != 0) {
        if (retained_descriptor >= 0) close(retained_descriptor);
        free(address);
        free(mapping);
        return -error;
      }
    }
    const int result = read_mapping(
        descriptor, address, length, file_offset);
    if (result != 0) {
      if (retained_descriptor >= 0) close(retained_descriptor);
      free(address);
      free(mapping);
      return result;
    }
  }

  *mapping = (dolly_mapping){
      .address = address,
      .length = length,
      .file_offset = file_offset,
      .descriptor = retained_descriptor,
      .protection = protection,
      .flags = flags,
      .next = mappings,
  };
  mappings = mapping;
  return (intptr_t)address;
}

static int sync_mapping(void *address, size_t length, int flags) {
  if (length == 0 ||
      (flags & ~(MS_ASYNC | MS_SYNC | MS_INVALIDATE)) != 0 ||
      ((flags & MS_ASYNC) != 0) == ((flags & MS_SYNC) != 0)) {
    return -EINVAL;
  }
  dolly_mapping *mapping = find_mapping(address, length);
  return mapping == NULL ? -ENOMEM : write_mapping(mapping, address, length);
}

/* A whole mapping, or a range that holds none, which POSIX unmaps by doing
 * nothing; part of a mapping cannot be unmapped (EINVAL). */
static int unmap(void *address, size_t length) {
  if (length == 0) return -EINVAL;
  dolly_mapping **link = &mappings;
  while (*link != NULL &&
         ((*link)->address != address || (*link)->length != length)) {
    link = &(*link)->next;
  }
  if (*link == NULL) {
    const uintptr_t start = (uintptr_t)address, end = start + length;
    for (const dolly_mapping *mapping = mappings; mapping != NULL; mapping = mapping->next) {
      const uintptr_t mapped = (uintptr_t)mapping->address;
      if (mapped < end && start < mapped + mapping->length) return -EINVAL;
    }
    return 0;
  }
  dolly_mapping *mapping = *link;
  const int result = write_mapping(mapping, address, length);
  if (result != 0) return result;
  *link = mapping->next;
  if (mapping->descriptor >= 0) close(mapping->descriptor);
  free(mapping->address);
  free(mapping);
  return 0;
}

static int advise(void *address, size_t length, int advice) {
  const dolly_mapping *mapping = find_mapping(address, length);
  if (length == 0 || mapping == NULL) return -ENOMEM;
  switch (advice) {
    case MADV_NORMAL:
    case MADV_RANDOM:
    case MADV_SEQUENTIAL:
    case MADV_WILLNEED:
#ifdef MADV_FREE
    case MADV_FREE:
#endif
      return 0;
    case MADV_DONTNEED:
      /* The range reads as freshly mapped afterwards: zero when anonymous,
       * the file's bytes when shared. A private file mapping, or a shared one
       * of a read-only descriptor, keeps no descriptor to read from. */
      if ((mapping->flags & MAP_ANONYMOUS) != 0) {
        memset(address, 0, length);
        return 0;
      }
      if (mapping->descriptor < 0) return -ENOTSUP;
      return read_mapping(mapping->descriptor, address, length,
                          mapping->file_offset +
                              ((uintptr_t)address - (uintptr_t)mapping->address));
    default:
      return -EINVAL;
  }
}

/* Wasm memory is always readable and writable and never executable: a grant
 * of read and write is already true, and a shared mapping made without write
 * is then written back as one made with it. Revoking access or granting
 * execution is not done. */
static int protect(uintptr_t address, size_t length, int protection) {
  if (protection != (PROT_READ | PROT_WRITE)) return -ENOTSUP;
  for (dolly_mapping *mapping = mappings; mapping != NULL; mapping = mapping->next) {
    const uintptr_t start = (uintptr_t)mapping->address;
    if ((mapping->flags & (MAP_ANONYMOUS | MAP_TYPE)) != MAP_SHARED || (mapping->protection & PROT_WRITE) != 0 ||
        address >= start + mapping->length || start >= address + length) continue;
    /* A shared mapping keeps a descriptor only when it was opened for writing. */
    if (mapping->descriptor < 0) return -EACCES;
    mapping->protection |= PROT_WRITE;
  }
  return 0;
}

intptr_t __syscall_mmap2(void *address, size_t size, int protection, int flags, int fd, off_t offset) {
  dolly_lock_acquire(&mapping_lock);
  intptr_t result = mmap2(address, size, protection, flags, fd, offset);
  dolly_lock_release(&mapping_lock);
  return result;
}
int __syscall_msync(void *address, size_t size, int flags) {
  dolly_lock_acquire(&mapping_lock);
  int result = sync_mapping(address, size, flags);
  dolly_lock_release(&mapping_lock);
  return result;
}
int __syscall_munmap(void *address, size_t size) {
  dolly_lock_acquire(&mapping_lock);
  int result = unmap(address, size);
  dolly_lock_release(&mapping_lock);
  return result;
}
int __syscall_madvise(void *address, size_t size, int advice) {
  dolly_lock_acquire(&mapping_lock);
  int result = advise(address, size, advice);
  dolly_lock_release(&mapping_lock);
  return result;
}
int __syscall_mprotect(size_t address, size_t size, int protection) {
  dolly_lock_acquire(&mapping_lock);
  int result = protect(address, size, protection);
  dolly_lock_release(&mapping_lock);
  return result;
}
