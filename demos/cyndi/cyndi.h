// What cyndi.zig calls in C: Dear ImGui through cimgui, its SDL2 and
// SDL_Renderer backends (built with C linkage), SDL2 and libc's processes.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

bool ImGui_ImplSDL2_InitForSDLRenderer(SDL_Window *window, SDL_Renderer *renderer);
bool ImGui_ImplSDL2_ProcessEvent(const SDL_Event *event);
void ImGui_ImplSDL2_NewFrame(void);
bool ImGui_ImplSDLRenderer2_Init(SDL_Renderer *renderer);
void ImGui_ImplSDLRenderer2_NewFrame(void);
void ImGui_ImplSDLRenderer2_RenderDrawData(ImDrawData *data, SDL_Renderer *renderer);

// cyndi-io.c.
void cyndi_io(const char *font);
void cyndi_text_size(int step);
void cyndi_console_text(bool begin);
bool cyndi_finger(const SDL_Event *event);
void cyndi_page(void);
float cyndi_density(void);
void cyndi_resized(SDL_Window *window);
void cyndi_new_frame(SDL_Renderer *renderer);
void cyndi_event(SDL_Event event);
bool cyndi_editor(float width, float height, const char *marks, int count);
int cyndi_editor_pressed(void);
bool cyndi_editor_load(const char *text, size_t length);
const char *cyndi_editor_text(void);
size_t cyndi_editor_length(void);
size_t cyndi_editor_cursor(void);
void cyndi_editor_move(size_t offset);
void cyndi_editor_insert(size_t offset, const char *text);
bool cyndi_input_queued(void);
bool cyndi_vim_key(const SDL_Event *event);
bool cyndi_vim_busy(void);
void cyndi_vim_toggle(void);
const char *cyndi_vim_mode(void);
bool cyndi_vim_saving(void);
bool cyndi_editor_replace(const char *text, size_t length);

// cyndi-console.c.
bool cyndi_console_start(const char *socket);
bool cyndi_console_running(void);
void cyndi_console_stop(void);
bool cyndi_console_poll(void);
void cyndi_console_draw(float width, float height);
bool cyndi_console_focused(void);
bool cyndi_console_key(const SDL_Event *event);

extern char **environ;
