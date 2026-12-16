// A window of its own drawn on gpu@0, at the size its manager gives it: each frame a render pass
// clears the surface to a colour that walks the hue circle once a second. After SECONDS (10 by
// default) it prints the frames drawn, the milliseconds a frame took, and those of its batch. On
// the desktop the window is an X window (SDL's x11 driver), and libdolly-gpu reads each frame back
// within the batch for SDL to put in it; alone, the page shows the surface. Usage: gpu-window
// [SECONDS]
#include <SDL.h>
#include <dolly/gpu.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { WIDTH = 1280, HEIGHT = 720 };

static void u32(void *p, size_t at, uint32_t n) { memcpy((char *)p + at, &n, 4); }
static void f32(void *p, size_t at, float n) { memcpy((char *)p + at, &n, 4); }

int main(int argc, char **argv) {
  const int seconds = argc > 1 ? atoi(argv[1]) : 10;
  if (SDL_Init(SDL_INIT_VIDEO) < 0) {
    fprintf(stderr, "gpu-window: %s\n", SDL_GetError());
    return 1;
  }
  SDL_Window *window = SDL_CreateWindow("gpu-window", SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED, WIDTH, HEIGHT, 0);
  static dolly_gpu gpu;
  int width = WIDTH, height = HEIGHT;
  if (!window || dolly_gpu_open(&gpu, width, height) < 0) {
    fprintf(stderr, "gpu-window: %s\n", window ? "gpu@0 did not open" : SDL_GetError());
    return 1;
  }
  dolly_gpu_begin(&gpu);
  const Uint32 start = SDL_GetTicks();
  unsigned frames = 0;
  Uint64 batching = 0;
  for (Uint32 now = start; now - start < (Uint32)seconds * 1000; now = SDL_GetTicks()) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
      if (event.type == SDL_QUIT) goto done;
      // A manager that resizes the window (wm's full layout) gets frames of its size: the scope is
      // opened again at it, gpu.h having no resize.
      if (event.type == SDL_WINDOWEVENT && event.window.event == SDL_WINDOWEVENT_SIZE_CHANGED &&
          (event.window.data1 != width || event.window.data2 != height)) {
        width = event.window.data1, height = event.window.data2;
        dolly_gpu_close(&gpu);
        if (dolly_gpu_open(&gpu, width, height) < 0) {
          fprintf(stderr, "gpu-window: gpu@0 did not open at %dx%d\n", width, height);
          return 1;
        }
        dolly_gpu_begin(&gpu);
      }
    }
    const float hue = (now - start) % 1000 / 1000.0f * 6.2831853f;
    void *p = dolly_gpu_record(&gpu, DOLLY_GPU_BEGIN_RENDER_PASS, 64);
    u32(p, 24, width);
    u32(p, 28, height);
    u32(p, 32, 1);
    f32(p, 40, 0.5f + 0.5f * cosf(hue));
    f32(p, 44, 0.5f + 0.5f * cosf(hue - 2.0943951f));
    f32(p, 48, 0.5f + 0.5f * cosf(hue + 2.0943951f));
    f32(p, 52, 1);
    dolly_gpu_record(&gpu, DOLLY_GPU_END_RENDER_PASS, 8);
    dolly_gpu_submit(&gpu);
    const Uint64 sent = SDL_GetPerformanceCounter();
    const int status = dolly_gpu_batch(&gpu);
    batching += SDL_GetPerformanceCounter() - sent;
    if (status < 0) {
      perror("gpu-window: a frame");
      return 1;
    }
    dolly_gpu_begin(&gpu);
    frames++;
  }
done:;
  const Uint32 elapsed = SDL_GetTicks() - start;
  printf("gpu-window: %u frames of %dx%d in %.1f s, %.1f ms a frame, %.1f ms of it in its batch\n", frames, width,
         height, elapsed / 1000.0, frames ? (double)elapsed / frames : 0.0,
         frames ? batching * 1000.0 / SDL_GetPerformanceFrequency() / frames : 0.0);
  dolly_gpu_close(&gpu);
  SDL_Quit();
  return 0;
}
