/* An SDL window that closes while the finger that went down in it is still down, and the next one: SDL keeps nothing of the
   first finger, and a tap in the second window is a finger and a click there. */
#include <SDL.h>
#include <stdio.h>

int main(void) {
  if (SDL_Init(SDL_INIT_VIDEO)) return 2;
  SDL_Window *window = SDL_CreateWindow("first", 0, 0, 320, 240, SDL_WINDOW_RESIZABLE);
  int second = 0, kept = -1, held = -1, down = 0, up = 0, clicks = 0;
  while (window && !up) {
    SDL_Surface *surface = SDL_GetWindowSurface(window);
    SDL_FillRect(surface, NULL, second ? SDL_MapRGB(surface->format, 0xff, 0xa0, 0x20) : SDL_MapRGB(surface->format, 0x40, 0x60, 0xff));
    SDL_UpdateWindowSurface(window);
    int closes = 0;
    for (SDL_Event event; SDL_PollEvent(&event);) {
      closes |= !second && event.type == SDL_FINGERDOWN;
      if (!second) continue;
      down += event.type == SDL_FINGERDOWN;
      up += event.type == SDL_FINGERUP;
      clicks += event.type == SDL_MOUSEBUTTONDOWN;
    }
    if (closes) {
      SDL_DestroyWindow(window);
      kept = SDL_GetNumTouchFingers(SDL_GetTouchDevice(0));
      held = SDL_GetMouseState(NULL, NULL) != 0;
      SDL_FlushEvents(SDL_FIRSTEVENT, SDL_LASTEVENT);
      window = SDL_CreateWindow("second", 0, 0, 320, 240, SDL_WINDOW_RESIZABLE);
      second = 1;
    }
    SDL_Delay(16);
  }
  printf("closed: fingers kept %d, button held %d; second window: down %d, up %d, clicks %d\n", kept, held, down, up, clicks);
  return kept || held || down != 1 || up != 1 || clicks != 1;
}
