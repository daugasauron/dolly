// Dear ImGui's platform and renderer backend on whitney (whitney.h): a whitney window's records as
// ImGui's input, ImGui's draw data as whitney's triangles, ImGui's textures as whitney's images.
#pragma once
#include "imgui.h"
#include "whitney.h"

IMGUI_IMPL_API bool ImGui_ImplWhitney_Init(whitney_window* window);
IMGUI_IMPL_API void ImGui_ImplWhitney_Shutdown();
// The window's records into ImGui's input; false once it asks to close.
IMGUI_IMPL_API bool ImGui_ImplWhitney_ProcessRecord(const whitney_record* record);
IMGUI_IMPL_API void ImGui_ImplWhitney_NewFrame();
// The frame, cleared to `clear` (RGBA), its draw data drawn and presented whole.
IMGUI_IMPL_API void ImGui_ImplWhitney_RenderDrawData(ImDrawData* draw_data, uint32_t clear);
// Its draw data drawn into the frame being made, over what is there: a program that draws more
// presents the frame itself.
IMGUI_IMPL_API void ImGui_ImplWhitney_DrawData(ImDrawData* draw_data);
