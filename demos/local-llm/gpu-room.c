/* gpu-room MEGABYTES: whether the graphics card has that much memory free. WebGPU does not say, so
 * it is asked for in pieces up to the first refusal, and given back. Status 0 yes, 1 no, 2 no card. */
#include <dolly/gpu.h>
#include <errno.h>
#include <stdlib.h>

static dolly_gpu gpu;

int main(int argc, char **argv) {
  const uint64_t piece = 256, storage = 0x80, megabytes = argc == 2 ? strtoull(argv[1], NULL, 10) : 0;
  if (megabytes == 0 || dolly_gpu_open(&gpu, 0, 0) < 0) return 2;
  int status = 0;
  for (uint64_t id = 1; status == 0 && (id - 1) * piece < megabytes; id++) {
    dolly_gpu_begin(&gpu);
    dolly_gpu_buffer(&gpu, id, piece << 20, storage);
    if (dolly_gpu_batch(&gpu) < 0 || dolly_gpu_wait(&gpu) < 0) status = errno == ENOMEM ? 1 : 2;
  }
  dolly_gpu_close(&gpu);
  return status;
}
