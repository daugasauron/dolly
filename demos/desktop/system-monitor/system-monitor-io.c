// The two fields of ImGuiIO system-monitor.zig sets. Zig's translation of cimgui.h
// cannot hold ImGuiIO (it points at ImGuiContext, which translates to an
// opaque type), so C sets them: no settings file, and the font if there is one.
#define CIMGUI_DEFINE_ENUMS_AND_STRUCTS
#include "cimgui.h"
#include <unistd.h>

void system_monitor_io(const char *font, float pixels) {
  ImGuiIO *io = igGetIO_Nil();
  io->IniFilename = NULL;
  if (access(font, R_OK) == 0) ImFontAtlas_AddFontFromFileTTF(io->Fonts, font, pixels, NULL, NULL);
}
