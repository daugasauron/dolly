/* gpu@0's IMPORT between processes (shared GPU surfaces). "produce" makes a buffer of a pattern,
 * prints its handle and holds it until /tmp/gpu-import.done, through a Ctrl+C meant for another
 * program; "consume HANDLE" imports it, reads it back, then tries a forged scope, a forged buffer,
 * too many bytes and more than 64 imports; "stale HANDLE" imports a handle whose scope has ended
 * or whose device was lost. */
#include <dolly/gpu.h>
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* The prototype's opcode; dolly-gpu-0.wat's DOLLY_GPU_IMPORT at the core round. */
enum { IMPORT = 55, WORDS = 1024, STORAGE = 128 | 4 | 8, READBACK = 1 | 8 };
static dolly_gpu g;

static int import(uint64_t id, uint64_t handle, uint64_t bytes) {
  dolly_gpu_begin(&g);
  char *record = dolly_gpu_record(&g, IMPORT, 32);
  memcpy(record + 8, &id, 8);
  memcpy(record + 16, &handle, 8);
  memcpy(record + 24, &bytes, 8);
  return dolly_gpu_batch(&g) < 0 ? errno : 0;
}

int main(int argc, char **argv) {
  if (argc < 2 || dolly_gpu_open(&g, 0, 0) < 0) return 1;
  if (!strcmp(argv[1], "produce")) {
    signal(SIGINT, SIG_IGN);
    static uint32_t words[WORDS];
    for (unsigned i = 0; i < WORDS; i++) words[i] = i * 2654435761u;
    dolly_gpu_begin(&g);
    dolly_gpu_buffer(&g, 1, WORDS * 4, STORAGE);
    dolly_gpu_write(&g, 1, words, sizeof words);
    if (dolly_gpu_batch(&g) < 0) return 1;
    printf("%llu\n", (unsigned long long)(g.scope << 32 | 1));
    fflush(stdout);
    while (access("/tmp/gpu-import.done", F_OK)) usleep(20000);
    return 0;
  }
  if (argc < 3) return 1;
  uint64_t handle = strtoull(argv[2], NULL, 10);
  if (!strcmp(argv[1], "stale")) return import(1, handle, WORDS * 4) == EBADF ? (puts("GPU import stale PASS"), 0) : 1;
  if (import(1, handle, WORDS * 4)) return 1;
  dolly_gpu_begin(&g);
  dolly_gpu_buffer(&g, 2, WORDS * 4, READBACK);
  char *copy = dolly_gpu_record(&g, DOLLY_GPU_COPY_BUFFER, 48);
  uint64_t one = 1, two = 2, zero = 0, size = WORDS * 4;
  memcpy(copy + 8, &one, 8);
  memcpy(copy + 16, &two, 8);
  memcpy(copy + 24, &zero, 8);
  memcpy(copy + 32, &zero, 8);
  memcpy(copy + 40, &size, 8);
  dolly_gpu_submit(&g);
  dolly_gpu_map(&g, 2, size);
  if (dolly_gpu_batch(&g) < 0 || dolly_gpu_read(&g, 2, 0, size) != (int)size) return 1;
  for (unsigned i = 0; i < WORDS; i++)
    if (((uint32_t *)g.reply)[i] != i * 2654435761u) return 1;
  if (import(3, handle ^ ((uint64_t)1 << 40), size) != EBADF || import(4, handle + 1, size) != EBADF ||
      import(5, handle, size * 2) != EINVAL)
    return 1;
  unsigned held = 1;
  uint64_t id = 6;
  while (!import(id++, handle, size)) held++;
  if (held != 64 || import(id, handle, size) != ENOSPC) return 1;
  puts("GPU import PASS");
  return 0;
}
