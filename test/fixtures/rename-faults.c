/* The kernel's own fs.c with an allocation failed inside a replacing rename: a refused rename
 * leaves both names with their files, one that succeeds leaves the new file, and a descriptor held on
 * the replaced file reads it either way. Only the kernel's imports are stubbed. After Codex's fixture. */
#define _GNU_SOURCE
#include <assert.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int armed, allocation, fail_on, failed;
static int fails(void) {
  if (!armed || ++allocation != fail_on) return 0;
  errno = ENOMEM;
  return failed = 1;
}
static void *faulty_malloc(size_t size) { return fails() ? NULL : malloc(size); }
static void *faulty_calloc(size_t count, size_t size) { return fails() ? NULL : calloc(count, size); }
static void *faulty_realloc(void *bytes, size_t size) { return fails() ? NULL : realloc(bytes, size); }
#define malloc faulty_malloc
#define calloc faulty_calloc
#define realloc faulty_realloc
#include "fs.c"
#undef malloc
#undef calloc
#undef realloc

uint64_t dolly_kernel_memory_maximum = UINT64_C(16) << 30;
uintptr_t *dolly_kernel_heap_break(void) { static uintptr_t at; return &at; }
size_t dolly_kernel_malloc_free(void) { return 0; }
int dolly_build_input_read(uint32_t input, uint64_t offset, uint8_t *bytes, uintptr_t length) {
  (void)input; (void)offset; (void)bytes; (void)length; abort();
}
int dolly_kernel_terminal_write(const unsigned char *bytes, uintptr_t length) { (void)bytes; (void)length; abort(); }
int dolly_bootstrap_write_bytes(const unsigned char *bytes, uintptr_t length) { (void)bytes; (void)length; abort(); }

static long opened(const char *path, int flags) { return __dolly_sys_openat(AT_FDCWD, (long)path, flags, 0600); }
static void put(const char *path, char byte) {
  const long file = opened(path, O_CREAT | O_EXCL | O_RDWR);
  assert(file >= 0 && __dolly_sys_write(file, (long)&byte, 1) == 1 && __dolly_sys_close(file) == 0);
}
/* The file's byte, or '-' where no file has the name. */
static char get(const char *path) {
  char byte;
  const long file = opened(path, O_RDONLY);
  if (file == -ENOENT) return '-';
  assert(file >= 0 && __dolly_sys_read(file, (long)&byte, 1) == 1 && __dolly_sys_close(file) == 0);
  return byte;
}
static long move(const char *from, const char *to, long flags) {
  return __dolly_sys_renameat2(AT_FDCWD, (long)from, AT_FDCWD, (long)to, flags);
}

static unsigned refused, lost;
/* The NTH allocation of the rename fails, in a directory of COUNT names, from it or from its parent. */
static void replace(int across, int count, int held, int nth) {
  char directory[64], from[80], to[80], other[80], byte;
  snprintf(directory, sizeof(directory), "/tmp/%d-%d-%d-%d", across, count, held, nth);
  snprintf(from, sizeof(from), "%s%s", directory, across ? "-new" : "/new");
  snprintf(to, sizeof(to), "%s/old", directory);
  assert(__dolly_sys_mkdirat(AT_FDCWD, (long)directory, 0700) == 0);
  put(from, 'N');
  put(to, 'O');
  for (int index = 2 - across; index < count; ++index) {
    snprintf(other, sizeof(other), "%s/other-%d", directory, index);
    put(other, 'X');
  }
  assert(move(from, to, RENAME_NOREPLACE) == -EEXIST && move(from, from, 0) == 0);
  const long descriptor = held ? opened(to, O_RDONLY) : -1;
  assert(!held || descriptor >= 0);
  allocation = failed = 0;
  fail_on = nth;
  armed = 1;
  const long result = move(from, to, 0);
  armed = 0;
  assert(result == (failed ? -ENOMEM : 0));
  if (held) assert(__dolly_sys_read(descriptor, (long)&byte, 1) == 1 && byte == 'O' && __dolly_sys_close(descriptor) == 0);
  refused += failed;
  if (get(from) == (failed ? 'N' : '-') && get(to) == (failed ? 'O' : 'N')) return;
  ++lost;
  fprintf(stderr, "allocation %d failed: %s holds %c, %s holds %c\n", nth, from, get(from), to, get(to));
}

int main(void) {
  assert(dolly_fs_start() == 0);
  for (int across = 0; across <= 1; ++across)
    for (int count = 2; count <= 8; count += 6)
      for (int held = 0; held <= 1; ++held)
        for (int nth = 1; nth <= 6; ++nth) replace(across, count, held, nth);
  assert(refused != 0);
  if (lost != 0) return 1;
  printf("RENAME-FAULTS-OK %u refused\n", refused);
  return 0;
}
