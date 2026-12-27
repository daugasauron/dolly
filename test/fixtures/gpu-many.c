// Twelve programs draw with gpu@0 at once: each opens an offscreen surface, says so to the first and waits until all
// twelve hold theirs, then clears 200 frames to its own colour. A frame that comes back in another's colour fails.
#include <dolly/gpu.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

enum { PROGRAMS = 12, FRAMES = 200, OPENED = 8, START = 9 };
extern char **environ;
static unsigned char shade;
static unsigned frames, wrong;

int dolly_gpu_window_frame(const void *pixels, uint32_t width, uint32_t height, size_t stride, int bgra) {
  (void)width, (void)height, (void)stride, (void)bgra;
  if (!pixels) return 1;
  frames++;
  wrong += ((const unsigned char *)pixels)[1] != shade;
  return 1;
}

static int draw(int program) {
  static dolly_gpu gpu;
  shade = 20 * (program + 1);
  if (dolly_gpu_open(&gpu, 64, 64) < 0) return perror("dolly_gpu_open"), 1;
  char byte = 0;
  if (write(OPENED, &byte, 1) != 1 || read(START, &byte, 1) != 0) return 1;
  for (unsigned frame = 0; frame < FRAMES; frame++) {
    const float colour[4] = {0, shade / 255.0f, 0, 1};
    const uint32_t size = 64, clear = 1;
    dolly_gpu_begin(&gpu);
    unsigned char *pass = dolly_gpu_record(&gpu, DOLLY_GPU_BEGIN_RENDER_PASS, 64);
    memcpy(pass + 24, &size, 4);
    memcpy(pass + 28, &size, 4);
    memcpy(pass + 32, &clear, 4);
    memcpy(pass + 40, colour, 16);
    dolly_gpu_record(&gpu, DOLLY_GPU_END_RENDER_PASS, 8);
    dolly_gpu_submit(&gpu);
    if (dolly_gpu_batch(&gpu) < 0) return perror("dolly_gpu_batch"), 1;
  }
  if (frames == FRAMES && wrong == 0) return 0;
  fprintf(stderr, "program %d: %u frames, %u in another's colour\n", program, frames, wrong);
  return 1;
}

int main(int argc, char **argv) {
  if (argc > 1) return draw(atoi(argv[1]));
  int opened[2], start[2];
  if (pipe(opened) || pipe(start)) return perror("pipe"), 1;
  posix_spawn_file_actions_t ends;
  posix_spawn_file_actions_init(&ends);
  posix_spawn_file_actions_adddup2(&ends, opened[1], OPENED);
  posix_spawn_file_actions_adddup2(&ends, start[0], START);
  // Only the first holds the end that starts them.
  posix_spawn_file_actions_addclose(&ends, start[1]);
  for (int program = 0; program < PROGRAMS; program++) {
    char number[4];
    snprintf(number, sizeof(number), "%d", program);
    if (posix_spawn(&(pid_t){0}, argv[0], &ends, NULL, (char *[]){argv[0], number, NULL}, environ)) return perror("spawn"), 1;
  }
  close(opened[1]);
  int holding = 0, ended = 0, failed = 0;
  // A program that could not open ends instead: the pipe then closes before twelve bytes came.
  for (char byte; holding < PROGRAMS && read(opened[0], &byte, 1) == 1;) holding++;
  close(start[1]);
  for (int status; wait(&status) > 0; ended++) failed += status != 0;
  printf("GPU many: %d held the card at once, %d failed\n", holding, failed);
  return holding == PROGRAMS && ended == PROGRAMS && failed == 0 ? 0 : 1;
}
