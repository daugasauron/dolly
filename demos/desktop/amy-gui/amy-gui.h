// What amy-gui.zig calls in C: Dear ImGui through cimgui, its SDL2 and
// SDL_Renderer backends (built with C linkage), SDL2 and libc's processes.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

bool ImGui_ImplSDL2_InitForSDLRenderer(SDL_Window *window, SDL_Renderer *renderer);
bool ImGui_ImplSDL2_ProcessEvent(const SDL_Event *event);
void ImGui_ImplSDL2_NewFrame(void);
bool ImGui_ImplSDLRenderer2_Init(SDL_Renderer *renderer);
void ImGui_ImplSDLRenderer2_NewFrame(void);
void ImGui_ImplSDLRenderer2_RenderDrawData(ImDrawData *data, SDL_Renderer *renderer);

// amy-gui-io.c.
void amy_gui_io(const char *font, float pixels);
bool amy_gui_typing(void);
SDL_Texture *amy_gui_icon(SDL_Renderer *renderer, const char *base);

extern char **environ;
