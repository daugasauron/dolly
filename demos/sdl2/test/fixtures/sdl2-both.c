/* Four coloured quarters in a window until Escape; then the name of SDL's
 * video driver goes to the file named. */
#include <SDL.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    if (argc != 2 || SDL_Init(SDL_INIT_VIDEO) != 0) return 1;
    SDL_Window *window = SDL_CreateWindow("both", 0, 0, 320, 240, 0);
    SDL_Renderer *renderer = window ? SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE) : NULL;
    if (!renderer) return 2;
    static const Uint8 colors[4][3] = { { 255, 0, 0 }, { 0, 255, 0 }, { 0, 0, 255 }, { 255, 255, 255 } };
    for (int quit = 0; !quit;) {
        for (int i = 0; i < 4; ++i) {
            const SDL_Rect quarter = { i % 2 * 160, i / 2 * 120, 160, 120 };
            SDL_SetRenderDrawColor(renderer, colors[i][0], colors[i][1], colors[i][2], 255);
            SDL_RenderFillRect(renderer, &quarter);
        }
        SDL_RenderPresent(renderer);
        SDL_Event event;
        if (SDL_WaitEventTimeout(&event, 100) && event.type == SDL_KEYDOWN &&
            event.key.keysym.scancode == SDL_SCANCODE_ESCAPE) quit = 1;
    }
    FILE *file = fopen(argv[1], "w");
    if (!file) return 3;
    fputs(SDL_GetCurrentVideoDriver(), file);
    return fclose(file) ? 3 : 0;
}
