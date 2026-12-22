# A failed replacement can remove the old file

[Long sessions](README.md) · Dolly `3fdb9840f` · 22 December 2026

**Confirmed with allocation faults in the real filesystem code.** When a program saves via a temporary file and a replacement rename, a later allocation can fail. Dolly keeps the temporary file and returns `-ENOMEM`, but the previous destination has already disappeared. If the caller cleans up its temporary file on failure, neither pathname will remain. The loss of the old name was reproduced. The cleanup by an application is a possible consequence.

This is a data integrity issue during memory exhaustion. The browser study has not observed a spontaneous failure of this kind. Ordinary file-growth pressure has a 128 MiB reserve and an `ENOSPC` path at `kernel/fs.c:399–402`. Running out of the kernel allocator during rename is a narrower condition. Neither the frequency nor the effect on day-to-day typing follows from this test. This code is in the seed, so changing it requires all images to rebuild. Both browser and native hosts use it.

## Reproduction and outcome

Compile the release’s complete `kernel/fs.c` with address and undefined-behavior sanitizers and stubs for the surrounding host. Use the actual filesystem path walker, entry allocator and read/write calls. Only allocation calls **during** `__dolly_sys_renameat2` are faulted. Use distinct one-byte contents N and O in the source and old destination. Vary same or cross-parent moves, 2 or 8 entries in the destination directory, old destination closed or held open, and the first through fifth allocation. If fewer allocations occur, that case is a success control. Each case checks `RENAME_NOREPLACE` and a same-name rename first. When held, the old descriptor must always return O.

| Same 40 cases | Failed calls | Failure lost the old name | Successful calls with the new contents |
|---|---:|---:|---:|
| Release | 20 | **12** | 20 |
| Private trial below | 24 | **0** | 16 |

The counts are adversarial coverage, not a failure rate. The simplest failing case uses two files in one directory. The path buffer allocation succeeds and the entry allocation fails. The source reads N, and opening the destination gives `ENOENT`. With a full ordered array, failing `realloc` also reproduces it. Error before the mutation retained both names in all eight controls. No sanitizer errors occurred.

## Fix tested in isolation

At `kernel/fs.c:985–999`, insert while both names are still live. Once that succeeds, remove the superseded entry by pointer identity, then drop the source name. This preserves insertion order for listings and open descriptions. There is a brief duplicate entry within the non-yielding operation. `insert` links the new one first and `take` removes the prior pointer. No observer or callback should be introduced between them. At a full bucket table this approach can cause an additional rehash, explaining four more injected failures. An in-place substitution avoids allocation but would change listing order. The trial keeps the existing order.

The file SHA-256 before the change is `b5bb0c4e84df564d632b2ef341a2e5373e9432311462759c6a00e63b284cdbd3`. The patch SHA-256 is `0e1207d3933ba6c91fa49880007fec3d58b8f16b9e55f51aa15320d0f2a1ec00`. It passes `git apply --check` on the copy. There is no change to the release checkout. A full kernel build, image rebuild and release suites remain separate.

To run, copy the three blocks below into files with their indicated names in an empty directory. Point `DOLLY` at that revision's source directory.

```sh
set -eu
mkdir -p stock/kernel trial/kernel
cp "$DOLLY/kernel/fs.c" stock/kernel
cp stock/kernel/fs.c trial/kernel
(cd trial && git apply ../rename.patch)
for tree in stock trial
do
  cc -std=c11 -Wall -Wextra -Werror -Wno-attributes -I"$tree" \
    -I"$DOLLY/kernel" -I"$DOLLY/include" -O1 -g -fno-omit-frame-pointer \
    -fsanitize=address,undefined rename.c -o "$tree/rename"
  rc=0
  "$tree/rename" >"$tree.out" || rc=$?
  printf '%s exit %d\n' "$tree" "$rc"
  awk -F '\t' 'NR>1 { failures+=($6==-12); lost+=($9=="LOST") }
    END { print NR-1, "cases,", failures, "ENOMEM,", lost, "lost" }' "$tree.out"
done
```

### `rename.patch`

```diff
--- a/kernel/fs.c
+++ b/kernel/fs.c
@@ -983,20 +983,21 @@
   else if (replaced != NULL && moved->kind != DIRECTORY && replaced->kind == DIRECTORY) status = -EISDIR;
   else if (replaced != NULL && replaced->kind == DIRECTORY && replaced->directory.live != 0) status = -ENOTEMPTY;
   if (status == 0 && moved != replaced) {
-    /* The new name first: a failed allocation leaves the moved file its old one. */
+    /* Keep both names until the last allocation has succeeded. insert links
+     * the new entry first in its bucket. take removes the old one by identity. */
     entry *old_name = moved->named;
-    if (replaced != NULL) {
-      take(to->parent, replaced->named);
-      replaced->change = now();
-    }
     status = insert(to->parent, to->name, to->length, moved);
     if (status == 0) {
       entry *new_name = moved->named;
+      if (replaced != NULL) {
+        take(to->parent, replaced->named);
+        replaced->change = now();
+        unreferenced(replaced);
+      }
       take(from->parent, old_name);
       moved->named = new_name;
       moved->change = now();
     }
-    unreferenced(replaced);
   }
   free(from);
   return status;
```

### `driver.h`

```c
/* Compile the actual kernel filesystem, with its kernel imports stubbed.
 * Fail just the Nth allocation made by a call, never in test setup. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <errno.h>
#include <assert.h>

static int armed, allocation, fail_on;
static const char *failure;
static int fails(const char *what) {
  if (armed && ++allocation == fail_on) { failure = what; errno = ENOMEM; return 1; }
  return 0;
}
static void *tr_malloc(size_t size) { return fails("malloc") ? NULL : malloc(size); }
static void *tr_calloc(size_t n, size_t size) { return fails("calloc") ? NULL : calloc(n, size); }
static void *tr_realloc(void *p, size_t size) { return fails("realloc") ? NULL : realloc(p, size); }
#define malloc tr_malloc
#define calloc tr_calloc
#define realloc tr_realloc
#include "kernel/fs.c"
#undef malloc
#undef calloc
#undef realloc

uint64_t dolly_kernel_memory_maximum = UINT64_C(16) << 30;
uintptr_t *dolly_kernel_heap_break(void) { static uintptr_t brk; return &brk; }
size_t dolly_kernel_malloc_free(void) { return 0; }
int dolly_build_input_read(uint32_t input, uint64_t offset, uint8_t *bytes, uintptr_t length) {
  (void)input; (void)offset; (void)bytes; (void)length; abort();
}
int dolly_kernel_terminal_write(const unsigned char *bytes, uintptr_t length) {
  (void)bytes; (void)length; abort();
}
int dolly_bootstrap_write_bytes(const unsigned char *bytes, uintptr_t length) {
  (void)bytes; (void)length; abort();
}
```

### `rename.c`

```c
/* A file replacement under allocator failure, using the kernel's actual fs.c.
 * Keep a descriptor to the old target. A failed rename must leave both names intact. */
#include "driver.h"

static long op(const char *path, int flags) {
  return __dolly_sys_openat(AT_FDCWD, (long)path, flags, 0600);
}
static void put(const char *path, char byte) {
  long fd = op(path, O_CREAT | O_EXCL | O_RDWR);
  assert(fd >= 0 && __dolly_sys_write(fd, (long)&byte, 1) == 1);
  assert(__dolly_sys_close(fd) == 0);
}
static int get(const char *path) {
  long fd = op(path, O_RDONLY);
  if (fd == -ENOENT) return '-';
  assert(fd >= 0);
  char byte;
  assert(__dolly_sys_read(fd, (long)&byte, 1) == 1);
  assert(__dolly_sys_close(fd) == 0);
  return byte;
}
static long move(const char *src, const char *dst, long flags) {
  return __dolly_sys_renameat2(AT_FDCWD, (long)src, AT_FDCWD, (long)dst, flags);
}
static int test(int cross, int count, int hold, int nth) {
  char dir[80], src[96], dst[96], extra[96];
  snprintf(dir, sizeof dir, "/tmp/c-%d-%d-%d-%d", cross, count, hold, nth);
  snprintf(src, sizeof src, "%s%s", dir, cross ? "-new" : "/new");
  snprintf(dst, sizeof dst, "%s/old", dir);
  assert(__dolly_sys_mkdirat(AT_FDCWD, (long)dir, 0700) == 0);
  put(src, 'N'); put(dst, 'O');
  for (int i = 2 - cross; i < count; i++) {
    snprintf(extra, sizeof extra, "%s/x-%d", dir, i); put(extra, 'X');
  }
  assert(move(src, dst, RENAME_NOREPLACE) == -EEXIST);
  assert(move(src, src, 0) == 0);
  long opened = hold ? op(dst, O_RDONLY) : 0;
  assert(opened >= 0);
  failure = NULL; allocation = 0; fail_on = nth; armed = 1;
  const long rc = move(src, dst, 0);
  armed = 0;
  assert((failure && rc == -ENOMEM) || (!failure && rc == 0));
  int source = get(src), target = get(dst);
  if (hold) {
    char c;
    assert(__dolly_sys_read(opened, (long)&c, 1) == 1 && c == 'O');
    assert(__dolly_sys_close(opened) == 0);
  }
  int ok = (rc == 0 ? source == '-' && target == 'N' : source == 'N' && target == 'O');
  printf("%s\t%d\t%d\t%d\t%s\t%ld\t%c\t%c\t%s\n", cross ? "cross" : "same", count, hold, nth,
         failure ? failure : "-", rc, source, target, ok ? "ok" : "LOST");
  return !ok;
}
int main(void) {
  assert(dolly_fs_start() == 0);
  int failed = 0;
  puts("parent\tlive\thold\tfailNth\tallocator\trc\tsrc\tdst\tresult");
  for (int cross = 0; cross <= 1; ++cross)
    for (int count = 2; count <= 8; count += 6)
      for (int hold = 0; hold <= 1; ++hold)
        for (int nth = 1; nth <= 5; ++nth)
          failed += test(cross, count, hold, nth);
  return failed != 0;
}
```
