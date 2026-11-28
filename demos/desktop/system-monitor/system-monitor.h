// What system-monitor.zig calls in C: Dear ImGui through cimgui, its SDL2 and
// SDL_Renderer backends (built with C linkage), SDL2 and libc.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>

bool ImGui_ImplSDL2_InitForSDLRenderer(SDL_Window *window, SDL_Renderer *renderer);
bool ImGui_ImplSDL2_ProcessEvent(const SDL_Event *event);
void ImGui_ImplSDL2_NewFrame(void);
bool ImGui_ImplSDLRenderer2_Init(SDL_Renderer *renderer);
void ImGui_ImplSDLRenderer2_NewFrame(void);
void ImGui_ImplSDLRenderer2_RenderDrawData(ImDrawData *data, SDL_Renderer *renderer);

// system-monitor-io.c.
void system_monitor_io(const char *font, float pixels);
