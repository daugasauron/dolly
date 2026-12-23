// The kernel's count of its free memory against dlmalloc's own walk of the heap (mallinfo), over a
// mixed load through musl's three entries: calloc allocates by malloc, reallocarray by realloc.
#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <sys/mman.h>

static char *heap;
static size_t taken;
enum { SIZE = 512 << 20, LIVE = 4096 };
/* Kernel memory at its maximum now and then: an allocation fails. */
static size_t limit = SIZE;
void *__dolly_sbrk(intptr_t increment) {
  if (increment < 0 || taken + (size_t)increment > limit) return (void *)-1;
  taken += (size_t)increment;
  return heap + taken - increment;
}
#include "malloc.c"

int main(void) {
  heap = mmap(NULL, SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  static void *live[LIVE];
  uint64_t random = 88172645463325252u;
  int refused = 0;
  if (heap == MAP_FAILED) return 2;
  for (int step = 0; step < 400000; ++step) {
    random ^= random << 13, random ^= random >> 7, random ^= random << 17;
    void **slot = &live[random % LIVE];
    const unsigned kind = random >> 12 & 15;
    const size_t size = kind == 0 ? random >> 20 & 0xfffff : random >> 20 & 0x7ff;
    limit = step % 5 == 4 ? taken : SIZE;
    if (random >> 16 & 1) {
      void *resized = __libc_realloc(*slot, size + 1);
      refused += resized == NULL;
      if (resized != NULL) *slot = resized;
    } else {
      __libc_free(*slot);
      refused += (*slot = __libc_malloc_impl(size)) == NULL;
    }
    if (step % 1000 == 0 && dolly_kernel_malloc_free() != dlmallinfo().fordblks)
      return printf("step %d: counted %zu free, mallinfo %zu\n", step, dolly_kernel_malloc_free(), dlmallinfo().fordblks), 1;
  }
  for (int index = 0; index < LIVE; ++index) __libc_free(live[index]);
  if (dolly_kernel_malloc_free() != dlmallinfo().fordblks || in_use != 0 || refused == 0) return 1;
  return printf("KERNEL-MALLOC-OK %d refused\n", refused), 0;
}
