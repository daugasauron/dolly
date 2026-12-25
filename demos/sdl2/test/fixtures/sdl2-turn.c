/* A window of 320 by 240 whose first finger or click makes it 640 by 360: prints where in the window each of the first two went down.
   "surface" draws through SDL's window surface, "gpu" through gpu@0; "late" is "surface" whose next frame comes 3 s after
   the change; "open" has drawn nothing before it, and then draws through gpu@0. A batch that fails ends it with 5. */
#include <SDL.h>
#include <dolly/gpu.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static dolly_gpu gpu;

static void draw(SDL_Window *window, int on_gpu) {
  int width, height;
  SDL_GetWindowSize(window, &width, &height);
  if (on_gpu) {
    const Uint32 size[] = {width, height, 1};
    const float colour[] = {.25f, .38f, 1, 1};
    dolly_gpu_begin(&gpu);
    char *pass = dolly_gpu_record(&gpu, DOLLY_GPU_BEGIN_RENDER_PASS, 64);
    memcpy(pass + 24, size, sizeof(size));
    memcpy(pass + 40, colour, sizeof(colour));
    dolly_gpu_record(&gpu, DOLLY_GPU_END_RENDER_PASS, 8);
    dolly_gpu_submit(&gpu);
    if (dolly_gpu_batch(&gpu) < 0) exit(5);
    return;
  }
  SDL_Surface *surface = SDL_GetWindowSurface(window);
  SDL_FillRect(surface, NULL, SDL_MapRGB(surface->format, 0x40, 0x60, 0xff));
  SDL_UpdateWindowSurface(window);
}

int main(int argc, char **argv) {
  const int opens = argc > 1 && !strcmp(argv[1], "open"), on_gpu = opens || (argc > 1 && !strcmp(argv[1], "gpu")), late = argc > 1 && !strcmp(argv[1], "late");
  int down = 0, turn = 0;
  Uint32 turned = 0;
  if (SDL_Init(SDL_INIT_VIDEO)) return 2;
  SDL_Window *window = SDL_CreateWindow("turn", 0, 0, 320, 240, 0);
  if (!window || (on_gpu && !opens && dolly_gpu_open(&gpu, 320, 240) < 0)) return 3;
  while (down < 2) {
    if (turn) {
      turn = 0;
      turned = SDL_GetTicks();
      SDL_SetWindowSize(window, 640, 360);
      if (on_gpu && ((!opens && dolly_gpu_close(&gpu) < 0) || dolly_gpu_open(&gpu, 640, 360) < 0)) return 4;
    }
    if (turned ? !late || SDL_GetTicks() - turned > 3000 : !opens) draw(window, on_gpu);
    for (SDL_Event event; SDL_PollEvent(&event);) {
      const int click = event.type == SDL_MOUSEBUTTONDOWN && event.button.which != SDL_TOUCH_MOUSEID;
      if (event.type != SDL_FINGERDOWN && !click) continue;
      int width, height;
      SDL_GetWindowSize(window, &width, &height);
      printf("%s%.3f,%.3f of %d", down ? ", then " : "down at ", click ? (double)event.button.x / width : event.tfinger.x,
        click ? (double)event.button.y / height : event.tfinger.y, width);
      turn = !down++;
    }
    SDL_Delay(8);
  }
  puts("");
  return 0;
}
