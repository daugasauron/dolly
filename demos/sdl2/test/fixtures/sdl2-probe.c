#include <SDL.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static int unused_thread(void *data) { (void)data; return 0; }

int main(int argc, char **argv)
{
    SDL_atomic_t counter = { 0 };
    SDL_SpinLock lock = 0;
    assert(SDL_AtomicCAS(&counter, 0, 7));
    assert(SDL_AtomicAdd(&counter, 3) == 7 && SDL_AtomicGet(&counter) == 10);
    assert(SDL_AtomicTryLock(&lock) && !SDL_AtomicTryLock(&lock));
    SDL_AtomicUnlock(&lock);
    assert(SDL_Init(SDL_INIT_VIDEO) == 0);
    assert(strcmp(SDL_GetCurrentVideoDriver(), "dolly") == 0);
    assert(SDL_InitSubSystem(SDL_INIT_AUDIO) == 0 && strcmp(SDL_GetCurrentAudioDriver(), "dolly") == 0);
    assert(SDL_CreateThread(unused_thread, "unsupported", NULL) == NULL);
    SDL_Window *window = SDL_CreateWindow("SDL2 Dolly probe", 0, 0, 320, 240, 0);
    assert(window);
    assert(SDL_CreateWindow("second", 0, 0, 40, 40, 0) == NULL);
    SDL_Renderer *renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);
    assert(renderer);
    SDL_Texture *texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGB565,
        SDL_TEXTUREACCESS_STREAMING, 2, 2);
    assert(texture);
    const Uint16 colors[] = { 0xf800, 0x07e0, 0x001f, 0xffff };
    assert(SDL_UpdateTexture(texture, NULL, colors, 4) == 0);
    Uint64 started = SDL_GetTicks64();
    SDL_Delay(10);
    assert(SDL_GetTicks64() >= started + 5);
    SDL_StartTextInput();
    char typed[128] = "";
    int clicks = 0, right_clicks = 0, keys = 0, quit = 0;
    int enters = 0, leaves = 0, focus_losses = 0;
    /* Where each finger is, across the window: two go down, apart, and up. */
    const int fingers = argc > 1 && !strcmp(argv[1], "fingers");
    SDL_FingerID ids[2] = { 0 };
    float went_down[2] = { 0 }, across[2] = { 0 };
    int down = 0, up = 0;
    const int presence = argc > 1 && !strcmp(argv[1], "presence");
    for (int frame = 0; !quit; ++frame) {
        assert(SDL_RenderClear(renderer) == 0);
        assert(SDL_RenderCopy(renderer, texture, NULL, NULL) == 0);
        SDL_RenderPresent(renderer);
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_WINDOWEVENT && presence) {
                if (event.window.event == SDL_WINDOWEVENT_ENTER) ++enters;
                if (event.window.event == SDL_WINDOWEVENT_LEAVE) ++leaves;
                if (event.window.event == SDL_WINDOWEVENT_FOCUS_LOST) {
                    ++focus_losses;
                    assert(!SDL_GetKeyboardState(NULL)[SDL_SCANCODE_RIGHT]);
                    assert(!(SDL_GetMouseState(NULL, NULL) & SDL_BUTTON_LMASK));
                }
            }
            if (event.type == SDL_QUIT) quit = 1;
            if (fingers && event.type == SDL_FINGERDOWN && down < 2) {
                ids[down] = event.tfinger.fingerId;
                went_down[down] = across[down] = event.tfinger.x;
                ++down;
            }
            if (fingers && (event.type == SDL_FINGERMOTION || event.type == SDL_FINGERUP))
                for (int i = 0; i < down; ++i) if (ids[i] == event.tfinger.fingerId) across[i] = event.tfinger.x;
            if (fingers && event.type == SDL_FINGERUP && ++up == 2) quit = 1;
            if (event.type == SDL_TEXTINPUT) {
                assert(strlen(typed) + strlen(event.text.text) < sizeof(typed));
                strcat(typed, event.text.text);
            }
            if (event.type == SDL_KEYDOWN && event.key.keysym.scancode == SDL_SCANCODE_A) ++keys;
            if (event.type == SDL_MOUSEBUTTONDOWN) {
                assert(event.button.button == SDL_BUTTON_LEFT || event.button.button == SDL_BUTTON_RIGHT);
                assert(event.button.x >= 0 && event.button.x < 320);
                assert(event.button.y >= 0 && event.button.y < 240);
                if (event.button.button == SDL_BUTTON_LEFT) ++clicks;
                else ++right_clicks;
            }
            if (event.type == SDL_KEYDOWN && event.key.keysym.scancode == SDL_SCANCODE_ESCAPE) quit = 1;
        }
        if (argc == 1 && frame == 3) quit = 1;
        SDL_Delay(16);
    }
    SDL_DestroyTexture(texture);
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();
    if (argc > 1 && !strcmp(argv[1], "input")) {
        assert(clicks == 1 && right_clicks == 1 && keys == 1);
        printf("typed %s\n", typed);
        assert(!strcmp(typed, "aB!é😀xx日本語 ✓"));
    }
    if (fingers) {
        printf("fingers from %.2f %.2f to %.2f %.2f, clicks %d\n", went_down[0], went_down[1], across[0], across[1], clicks);
        assert(down == 2 && ids[0] != ids[1] && clicks == 1);
        assert(across[0] < went_down[0] - .1f && across[1] > went_down[1] + .1f);
    }
    if (presence) assert(enters >= 2 && leaves >= 1 && focus_losses >= 1);
    puts("SDL2-PROBE-OK");
    return 0;
}
