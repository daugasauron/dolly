// The two fields of ImGuiIO amy-gui.zig sets. Zig's translation of cimgui.h
// cannot hold ImGuiIO (it points at ImGuiContext, which translates to an
// opaque type), so C sets them: no settings file, and the font if there is one.
// And the icons of the category view: a PNG read by stb_image into a texture.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <SDL.h>
#include <unistd.h>
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_PNG
#include "stb_image.h"

void amy_gui_io(const char *font, float pixels) {
  ImGuiIO *io = igGetIO_Nil();
  io->IniFilename = NULL;
  if (access(font, R_OK) == 0) ImFontAtlas_AddFontFromFileTTF(io->Fonts, font, pixels, NULL, NULL);
}

SDL_Texture *amy_gui_icon(SDL_Renderer *renderer, const char *path) {
  int width, height, channels;
  unsigned char *pixels = stbi_load(path, &width, &height, &channels, 4);
  if (!pixels) return NULL;
  SDL_Texture *texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ABGR8888, SDL_TEXTUREACCESS_STATIC, width, height);
  if (texture) {
    SDL_UpdateTexture(texture, NULL, pixels, width * 4);
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);
    SDL_SetTextureScaleMode(texture, SDL_ScaleModeLinear);
  }
  stbi_image_free(pixels);
  return texture;
}
