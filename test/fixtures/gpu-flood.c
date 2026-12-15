/* Writes a GPU buffer as fast as gpu@0 takes it for SECONDS (WRITE_BUFFER records of 960 KiB, one
 * a batch, no submission), then prints "GPU flood MB" and the megabytes written. */
#include <dolly/gpu.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static double now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec + t.tv_nsec / 1e9;
}

int main(int argc, char **argv) {
  const double seconds = argc > 1 ? atof(argv[1]) : 20;
  static dolly_gpu g;
  static unsigned char data[960 * 1024];
  memset(data, 7, sizeof data);
  if (dolly_gpu_open(&g, 0, 0) < 0) return 1;
  dolly_gpu_begin(&g);
  dolly_gpu_buffer(&g, 1, sizeof data, 8);
  if (dolly_gpu_batch(&g) < 0) return 1;
  long writes = 0;
  for (const double start = now(); now() - start < seconds; ++writes) {
    dolly_gpu_begin(&g);
    dolly_gpu_write(&g, 1, data, sizeof data);
    if (dolly_gpu_batch(&g) < 0) return 1;
  }
  printf("GPU flood MB %ld\n", writes * (long)sizeof data / 1000000);
  return 0;
}
