// The two fields of ImGuiIO amy-gui.zig sets. Zig's translation of cimgui.h
// cannot hold ImGuiIO (it points at ImGuiContext, which translates to an
// opaque type), so C sets them: no settings file, and the font if there is one.
// And the icons of the category view, read into textures: a PNG (stb_image),
// an SVG (nanosvg) or an XPM, as projects ship them.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <fcntl.h>
#include <math.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#include "stb_image.h"
#define NANOSVG_IMPLEMENTATION
#include "nanosvg.h"
#define NANOSVGRAST_IMPLEMENTATION
#include "nanosvgrast.h"

void amy_gui_io(const char *font, float pixels) {
  ImGuiIO *io = igGetIO_Nil();
  io->IniFilename = NULL;
  io->ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;
  if (access(font, R_OK) == 0) ImFontAtlas_AddFontFromFileTTF(io->Fonts, font, pixels, NULL, NULL);
}

// Whether a text field takes the keys (ImGuiIO is opaque to Zig: its context pointer).
bool amy_gui_typing(void) { return igGetIO_Nil()->WantTextInput; }

// An SVG drawn 128 pixels on its longer side.
static unsigned char *svg(const char *path, int *width, int *height) {
  NSVGimage *image = nsvgParseFromFile(path, "px", 96);
  if (!image || image->width <= 0 || image->height <= 0) return nsvgDelete(image), NULL;
  float scale = 128 / fmaxf(image->width, image->height);
  *width = (int)ceilf(image->width * scale);
  *height = (int)ceilf(image->height * scale);
  unsigned char *pixels = calloc((size_t)*width * *height, 4);
  NSVGrasterizer *rasterizer = nsvgCreateRasterizer();
  if (pixels && rasterizer) nsvgRasterize(rasterizer, image, 0, 0, scale, pixels, *width, *height, *width * 4);
  nsvgDeleteRasterizer(rasterizer);
  nsvgDelete(image);
  return pixels;
}

// An XPM: its quoted strings are "WIDTH HEIGHT COLOURS CHARS", a colour each
// ("CODE c #RRGGBB", "c None" or "c black"), then the rows.
static unsigned char *xpm(const char *path, int *width, int *height) {
  FILE *file = fopen(path, "rb");
  if (!file) return NULL;
  char *text = NULL;
  size_t size = 0;
  for (char chunk[4096];;) {
    size_t count = fread(chunk, 1, sizeof chunk, file);
    if (count == 0) break;
    char *grown = realloc(text, size + count + 1);
    if (!grown) break;
    text = grown;
    memcpy(text + size, chunk, count);
    size += count;
  }
  fclose(file);
  if (!text) return NULL;
  text[size] = 0;
  char **strings = NULL;
  int count = 0;
  for (char *at = text; (at = strchr(at, '"'));) {
    char *end = strchr(at + 1, '"');
    if (!end) break;
    *end = 0;
    char **grown = realloc(strings, sizeof *strings * (count + 1));
    if (!grown) break;
    strings = grown;
    strings[count++] = at + 1;
    at = end + 1;
  }
  int colours = 0, chars = 0;
  unsigned char *pixels = NULL;
  if (count > 0 && sscanf(strings[0], "%d %d %d %d", width, height, &colours, &chars) == 4 &&
      *width > 0 && *height > 0 && chars > 0 && count >= 1 + colours + *height &&
      (pixels = calloc((size_t)*width * *height, 4))) {
    unsigned *rgba = calloc(colours, sizeof *rgba);
    for (int i = 0; rgba && i < colours; i++) {
      const char *value = strstr(strings[1 + i] + chars, " c ");
      unsigned rgb = 0;
      if (!value || strstr(value, "None")) continue;
      value += 3;
      while (*value == ' ') value++;
      if (*value == '#' && strlen(value) >= 13) rgb = (unsigned)strtoul((char[]){value[1], value[2], value[5], value[6], value[9], value[10], 0}, NULL, 16);
      else if (*value == '#') rgb = (unsigned)strtoul(value + 1, NULL, 16);
      else if (strncmp(value, "white", 5) == 0) rgb = 0xffffff;
      rgba[i] = 0xff000000u | (rgb & 0xff) << 16 | (rgb & 0xff00) | (rgb >> 16 & 0xff);
    }
    for (int y = 0; rgba && y < *height; y++) {
      const char *row = strings[1 + colours + y];
      for (int x = 0; x < *width && (int)strlen(row) >= (x + 1) * chars; x++) {
        for (int i = 0; i < colours; i++) {
          if (strncmp(row + x * chars, strings[1 + i], chars) == 0) {
            memcpy(pixels + ((size_t)y * *width + x) * 4, &rgba[i], 4);
            break;
          }
        }
      }
    }
    free(rgba);
  }
  free(strings);
  free(text);
  return pixels;
}

// The icon BASE.png, BASE.svg or BASE.xpm, whichever there is.
SDL_Texture *amy_gui_icon(SDL_Renderer *renderer, const char *base) {
  int width = 0, height = 0, channels;
  char path[4096];
  unsigned char *pixels = NULL;
  if (snprintf(path, sizeof path, "%s.png", base) < (int)sizeof path && access(path, R_OK) == 0)
    pixels = stbi_load(path, &width, &height, &channels, 4);
  else if (snprintf(path, sizeof path, "%s.svg", base) < (int)sizeof path && access(path, R_OK) == 0)
    pixels = svg(path, &width, &height);
  else if (snprintf(path, sizeof path, "%s.xpm", base) < (int)sizeof path && access(path, R_OK) == 0)
    pixels = xpm(path, &width, &height);
  if (!pixels) return NULL;
  SDL_Texture *texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ABGR8888, SDL_TEXTUREACCESS_STATIC, width, height);
  if (texture) {
    SDL_UpdateTexture(texture, NULL, pixels, width * 4);
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);
    SDL_SetTextureScaleMode(texture, SDL_ScaleModeLinear);
  }
  free(pixels);
  return texture;
}

extern char **environ;

// Starts a program (Zig's library declares posix_spawn with types of its own, so C calls it): its process,
// or 0. With `output` it writes and complains into a pipe, whose end to read without waiting goes there.
pid_t amy_gui_start(const char *const *arguments, int *output) {
  int fds[2];
  if (output && pipe(fds) != 0) return 0;
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  if (output) {
    posix_spawn_file_actions_adddup2(&actions, fds[1], 1);
    posix_spawn_file_actions_adddup2(&actions, fds[1], 2);
    posix_spawn_file_actions_addclose(&actions, fds[0]);
    posix_spawn_file_actions_addclose(&actions, fds[1]);
  }
  pid_t pid;
  if (posix_spawnp(&pid, arguments[0], &actions, NULL, (char *const *)arguments, environ) != 0) pid = 0;
  posix_spawn_file_actions_destroy(&actions);
  if (!output) return pid;
  close(fds[1]);
  if (pid == 0) return close(fds[0]), 0;
  fcntl(fds[0], F_SETFL, O_NONBLOCK);
  *output = fds[0];
  return pid;
}
