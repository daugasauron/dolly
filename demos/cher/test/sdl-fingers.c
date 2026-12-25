/* An SDL window two fingers go down in, apart sideways and up again: each is a finger of SDL's with a number of its own,
   and SDL makes one click of the first. With "captured" it holds the pointer and puts its mouse back in the middle each
   frame, as games do: the mouse's motion is the first finger's all the same. */
#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
  const int captured = argc > 1;
  if (SDL_Init(SDL_INIT_VIDEO)) return 2;
  SDL_Window *window = SDL_CreateWindow("fingers", 0, 0, 320, 240, SDL_WINDOW_RESIZABLE);
  SDL_FingerID ids[2] = {0};
  float went_down[2] = {0}, across[2] = {0};
  int down = 0, up = 0, clicks = 0, turned_x = 0, turned_y = 0, width = 0;
  if (captured && SDL_SetRelativeMouseMode(SDL_TRUE)) return 4;
  while (window && up < 2) {
    SDL_Surface *surface = SDL_GetWindowSurface(window);
    SDL_FillRect(surface, NULL, SDL_MapRGB(surface->format, 0x40, 0x60, 0xff));
    SDL_UpdateWindowSurface(window);
    width = surface->w;
    if (captured) SDL_WarpMouseInWindow(window, surface->w / 2, surface->h / 2);
    for (SDL_Event event; SDL_PollEvent(&event);) {
      if (event.type == SDL_QUIT) return 3;
      if (event.type == SDL_MOUSEBUTTONDOWN) ++clicks;
      if (event.type == SDL_MOUSEMOTION) turned_x += event.motion.xrel, turned_y += event.motion.yrel;
      if (event.type == SDL_FINGERDOWN && down < 2) {
        ids[down] = event.tfinger.fingerId;
        went_down[down] = across[down] = event.tfinger.x;
        ++down;
      }
      if (event.type == SDL_FINGERMOTION || event.type == SDL_FINGERUP)
        for (int i = 0; i < down; ++i) if (ids[i] == event.tfinger.fingerId) across[i] = event.tfinger.x;
      up += event.type == SDL_FINGERUP;
    }
    SDL_Delay(16);
  }
  const int far = (int)((across[0] - went_down[0]) * width);
  printf("fingers %d from %.2f %.2f to %.2f %.2f, clicks %d, the first %d across, the mouse %d %d\n", down, went_down[0], went_down[1],
      across[0], across[1], clicks, far, turned_x, turned_y);
  if (captured && (abs(turned_x - far) > 2 || abs(turned_y) > 2)) return 5;
  return !(down == 2 && ids[0] != ids[1] && clicks == 1 && across[0] < went_down[0] - .1f && across[1] > went_down[1] + .1f);
}
