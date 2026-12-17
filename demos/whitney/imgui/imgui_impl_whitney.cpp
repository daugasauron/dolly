// Dear ImGui's backend on whitney (imgui_impl_whitney.h), after upstream's SDL2 and SDL_Renderer ones.
#include "imgui_impl_whitney.h"

#include <string.h>
#include <time.h>

#include <vector>

namespace {

whitney_window* Window = nullptr;
double Time = 0;
std::vector<whitney_vertex> Vertices;
std::vector<uint32_t> Indices;

double Now() {
    timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec + now.tv_nsec / 1e9;
}

struct Code {
    const char* name;
    ImGuiKey key;
};

// The W3C codes a browser names keys by, as ImGui's keys.
const Code Codes[] = {
    {"Tab", ImGuiKey_Tab}, {"ArrowLeft", ImGuiKey_LeftArrow}, {"ArrowRight", ImGuiKey_RightArrow},
    {"ArrowUp", ImGuiKey_UpArrow}, {"ArrowDown", ImGuiKey_DownArrow}, {"PageUp", ImGuiKey_PageUp},
    {"PageDown", ImGuiKey_PageDown}, {"Home", ImGuiKey_Home}, {"End", ImGuiKey_End}, {"Insert", ImGuiKey_Insert},
    {"Delete", ImGuiKey_Delete}, {"Backspace", ImGuiKey_Backspace}, {"Space", ImGuiKey_Space},
    {"Enter", ImGuiKey_Enter}, {"Escape", ImGuiKey_Escape}, {"ControlLeft", ImGuiKey_LeftCtrl},
    {"ShiftLeft", ImGuiKey_LeftShift}, {"AltLeft", ImGuiKey_LeftAlt}, {"MetaLeft", ImGuiKey_LeftSuper},
    {"ControlRight", ImGuiKey_RightCtrl}, {"ShiftRight", ImGuiKey_RightShift}, {"AltRight", ImGuiKey_RightAlt},
    {"MetaRight", ImGuiKey_RightSuper}, {"Quote", ImGuiKey_Apostrophe}, {"Comma", ImGuiKey_Comma},
    {"Minus", ImGuiKey_Minus}, {"Period", ImGuiKey_Period}, {"Slash", ImGuiKey_Slash},
    {"Semicolon", ImGuiKey_Semicolon}, {"Equal", ImGuiKey_Equal}, {"BracketLeft", ImGuiKey_LeftBracket},
    {"Backslash", ImGuiKey_Backslash}, {"BracketRight", ImGuiKey_RightBracket}, {"Backquote", ImGuiKey_GraveAccent},
    {"CapsLock", ImGuiKey_CapsLock}, {"NumpadEnter", ImGuiKey_KeypadEnter},
};

ImGuiKey KeyOf(const char* code, int length) {
    if (length == 4 && strncmp(code, "Key", 3) == 0 && code[3] >= 'A' && code[3] <= 'Z') return ImGuiKey(ImGuiKey_A + code[3] - 'A');
    if (length == 6 && strncmp(code, "Digit", 5) == 0) return ImGuiKey(ImGuiKey_0 + code[5] - '0');
    if (length >= 2 && length <= 3 && code[0] == 'F' && code[1] >= '1' && code[1] <= '9') {
        const int number = length == 2 ? code[1] - '0' : (code[1] - '0') * 10 + code[2] - '0';
        if (number >= 1 && number <= 12) return ImGuiKey(ImGuiKey_F1 + number - 1);
    }
    for (const Code& c : Codes)
        if ((int)strlen(c.name) == length && strncmp(c.name, code, length) == 0) return c.key;
    return ImGuiKey_None;
}

// Whether a browser's key is the text it types rather than a name (Enter, F1, ArrowUp).
bool Printable(const char* key, int length) {
    if (length == 0 || (unsigned char)key[0] < 0x20 || key[0] == 0x7F) return false;
    if (length == 1) return true;
    for (int i = 0; i < length; i++) {
        const char c = key[i];
        if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))) return true;
    }
    return false;
}

void UpdateTexture(ImTextureData* tex) {
    if (tex->Status == ImTextureStatus_WantCreate) {
        const int32_t image = whitney_image(Window, tex->Width, tex->Height);
        whitney_image_rows(Window, image, 0, tex->Height, (const uint32_t*)tex->GetPixels());
        tex->SetTexID((ImTextureID)(intptr_t)(image + 1));  // 0 is none.
        tex->SetStatus(ImTextureStatus_OK);
    } else if (tex->Status == ImTextureStatus_WantUpdates) {
        // Whole rows: whitney's images take rows.
        const int32_t image = (int32_t)(intptr_t)tex->TexID - 1;
        for (ImTextureRect& r : tex->Updates)
            whitney_image_rows(Window, image, r.y, r.h, (const uint32_t*)tex->GetPixelsAt(0, r.y));
        tex->SetStatus(ImTextureStatus_OK);
    } else if (tex->Status == ImTextureStatus_WantDestroy) {
        // whitney keeps its images for the window's life: this one is not drawn again.
        tex->SetTexID(ImTextureID_Invalid);
        tex->SetStatus(ImTextureStatus_Destroyed);
    }
}

}  // namespace

bool ImGui_ImplWhitney_Init(whitney_window* window) {
    Window = window;
    Time = Now();
    ImGuiIO& io = ImGui::GetIO();
    io.BackendPlatformName = "imgui_impl_whitney";
    io.BackendRendererName = "imgui_impl_whitney";
    io.BackendFlags |= ImGuiBackendFlags_RendererHasVtxOffset | ImGuiBackendFlags_RendererHasTextures;
    return true;
}

void ImGui_ImplWhitney_Shutdown() {
    for (ImTextureData* tex : ImGui::GetPlatformIO().Textures)
        if (tex->RefCount == 1) {
            tex->SetStatus(ImTextureStatus_WantDestroy);
            UpdateTexture(tex);
        }
    Window = nullptr;
}

bool ImGui_ImplWhitney_ProcessRecord(const whitney_record* r) {
    ImGuiIO& io = ImGui::GetIO();
    const char* key = (const char*)r->data;
    const char* code = key + r->key_length;
    const char* text = code + r->code_length;
    switch (r->type) {
    case 1: {  // KEY
        const bool down = r->action != 0;
        io.AddKeyEvent(ImGuiMod_Shift, (r->modifiers & 1) != 0);
        io.AddKeyEvent(ImGuiMod_Ctrl, (r->modifiers & 2) != 0);
        io.AddKeyEvent(ImGuiMod_Alt, (r->modifiers & 4) != 0);
        io.AddKeyEvent(ImGuiMod_Super, (r->modifiers & 8) != 0);
        const ImGuiKey k = KeyOf(code, r->code_length);
        if (k != ImGuiKey_None) io.AddKeyEvent(k, down);
        if (down && (r->modifiers & (2 | 8)) == 0 && Printable(key, r->key_length)) {
            char typed[45];
            memcpy(typed, key, r->key_length);
            typed[r->key_length] = 0;
            io.AddInputCharactersUTF8(typed);
        }
        break;
    }
    case 2: {  // TEXT
        char typed[89];
        memcpy(typed, text, r->text_length);
        typed[r->text_length] = 0;
        io.AddInputCharactersUTF8(typed);
        break;
    }
    case 4:  // FOCUS
        io.AddFocusEvent(r->action != 0);
        break;
    case 6: {  // POINTER: its button as a browser numbers them (primary, middle, secondary).
        io.AddMousePosEvent((float)r->x, (float)r->y);
        if (r->action != 2) {
            const int number = r->flags >> 8;
            io.AddMouseButtonEvent(number == 1 ? 2 : number == 2 ? 1 : 0, r->action == 1);
        }
        break;
    }
    case 7: {  // SCROLL: thousandths of its unit (pixels, lines, pages), down positive.
        const float per = r->action == 0 ? 40000.0f : r->action == 1 ? 1000.0f : 100.0f;
        io.AddMouseWheelEvent(-(float)r->x / per, -(float)r->y / per);
        break;
    }
    case 12:  // RESIZE
        if (r->x > 0 && r->y > 0) whitney_resize(Window, r->x, r->y);
        break;
    case 64:  // CLOSE
        return false;
    }
    return true;
}

void ImGui_ImplWhitney_NewFrame() {
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2((float)whitney_width(Window), (float)whitney_height(Window));
    const double now = Now();
    io.DeltaTime = now > Time ? (float)(now - Time) : 1.0f / 60.0f;
    Time = now;
}

void ImGui_ImplWhitney_RenderDrawData(ImDrawData* draw_data, uint32_t clear) {
    if (draw_data->Textures != nullptr)
        for (ImTextureData* tex : *draw_data->Textures)
            if (tex->Status != ImTextureStatus_OK) UpdateTexture(tex);
    const int32_t width = whitney_width(Window), height = whitney_height(Window);
    whitney_fill(Window, 0, 0, width, height, clear);
    const ImVec2 off = draw_data->DisplayPos;
    for (const ImDrawList* list : draw_data->CmdLists) {
        for (const ImDrawCmd& cmd : list->CmdBuffer) {
            if (cmd.UserCallback) {
                if (cmd.UserCallback != ImDrawCallback_ResetRenderState) cmd.UserCallback(list, &cmd);
                continue;
            }
            const int x0 = (int)(cmd.ClipRect.x - off.x), y0 = (int)(cmd.ClipRect.y - off.y);
            const int x1 = (int)(cmd.ClipRect.z - off.x), y1 = (int)(cmd.ClipRect.w - off.y);
            if (x1 <= x0 || y1 <= y0) continue;
            // The texture's size, to take ImGui's texture points (0 to 1) to its pixels.
            const ImTextureID id = cmd.GetTexID();
            ImTextureData* tex = nullptr;
            for (ImTextureData* t : ImGui::GetPlatformIO().Textures)
                if (t->TexID == id) tex = t;
            const float tw = tex ? (float)tex->Width : 1.0f, th = tex ? (float)tex->Height : 1.0f;
            const ImDrawIdx* idx = list->IdxBuffer.Data + cmd.IdxOffset;
            unsigned int last = 0;
            Indices.resize(cmd.ElemCount);
            for (unsigned int i = 0; i < cmd.ElemCount; i++) {
                Indices[i] = idx[i];
                if (idx[i] > last) last = idx[i];
            }
            Vertices.resize(last + 1);
            const ImDrawVert* v = list->VtxBuffer.Data + cmd.VtxOffset;
            for (unsigned int i = 0; i <= last; i++)
                Vertices[i] = {v[i].pos.x - off.x, v[i].pos.y - off.y, v[i].uv.x * tw, v[i].uv.y * th, v[i].col};
            whitney_triangles(Window, Vertices.data(), Indices.data(), (int32_t)cmd.ElemCount,
                              tex ? (int32_t)(intptr_t)id - 1 : -1, x0, y0, x1 - x0, y1 - y0);
        }
    }
    whitney_present(Window, 0, 0, width, height);
}
