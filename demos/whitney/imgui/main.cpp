// Dear ImGui's example on whitney: upstream's example_sdl2_sdlrenderer2's windows, drawn with
// whitney (aretha's triangles) rather than SDL's renderer, each frame once the last is shown. Every
// 120 frames and at its end it prints how long one took to make and draw. Usage: imgui-whitney.
#include <poll.h>
#include <stdio.h>
#include <time.h>

#include "imgui.h"
#include "imgui_impl_whitney.h"

static double now() {
    timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

int main() {
    whitney_window* window = whitney_open("imgui-whitney", 1280, 720);
    if (!window) return 1;
    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGuiIO& io = ImGui::GetIO();
    io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;
    ImGui::StyleColorsDark();
    // Dolly's palette: the dark style's blues as the terminal's yellow (#f2d45c), their brightness
    // kept, over its dark ground.
    for (ImVec4& colour : ImGui::GetStyle().Colors)
        if (colour.z > colour.x + 0.1f && colour.z > colour.y)
            colour = ImVec4(0.949f * colour.z, 0.831f * colour.z, 0.361f * colour.z, colour.w);
    ImGui_ImplWhitney_Init(window);

    bool show_demo_window = true;
    bool show_another_window = false;
    ImVec4 clear_color = ImVec4(0.15f, 0.15f, 0.15f, 1.00f);
    bool done = false, waiting = false;
    long frames = 0;
    double took = 0;
    while (!done) {
        pollfd ready = {whitney_fd(window), POLLIN, 0};
        poll(&ready, 1, waiting ? -1 : 0);
        whitney_record records[32];
        int32_t count;
        while ((count = whitney_read(window, records, 32)) > 0)
            for (int32_t i = 0; i < count; i++) {
                if (records[i].type == 65) waiting = false;  // FRAME: the last frame is shown.
                else if (!ImGui_ImplWhitney_ProcessRecord(&records[i])) done = true;
            }
        if (waiting || done) continue;
        const double start = now();
        ImGui_ImplWhitney_NewFrame();
        ImGui::NewFrame();
        if (show_demo_window) ImGui::ShowDemoWindow(&show_demo_window);
        {
            static float f = 0.0f;
            static int counter = 0;
            ImGui::Begin("Hello, world!");
            ImGui::Text("This is some useful text.");
            ImGui::Checkbox("Demo Window", &show_demo_window);
            ImGui::Checkbox("Another Window", &show_another_window);
            ImGui::SliderFloat("float", &f, 0.0f, 1.0f);
            ImGui::ColorEdit3("clear color", (float*)&clear_color);
            if (ImGui::Button("Button")) counter++;
            ImGui::SameLine();
            ImGui::Text("counter = %d", counter);
            ImGui::Text("Application average %.3f ms/frame (%.1f FPS)", 1000.0f / io.Framerate, io.Framerate);
            ImGui::End();
        }
        if (show_another_window) {
            ImGui::Begin("Another Window", &show_another_window);
            ImGui::Text("Hello from another window!");
            if (ImGui::Button("Close Me")) show_another_window = false;
            ImGui::End();
        }
        ImGui::Render();
        const uint32_t clear = 0xFF000000u | (uint32_t)(clear_color.z * 255) << 16 | (uint32_t)(clear_color.y * 255) << 8 |
                               (uint32_t)(clear_color.x * 255);
        ImGui_ImplWhitney_RenderDrawData(ImGui::GetDrawData(), clear);
        took += now() - start;
        frames++;
        if (frames % 120 == 0) {
            printf("imgui-whitney: %ld frames, %.2f ms a frame made and drawn (mean)\n", frames, took * 1000 / frames);
            fflush(stdout);  // Its last report there when it is ended.
        }
        waiting = true;
    }
    printf("imgui-whitney: %ld frames, %.2f ms a frame made and drawn (mean)\n", frames, frames ? took * 1000 / frames : 0.0);
    ImGui_ImplWhitney_Shutdown();
    ImGui::DestroyContext();
    whitney_close(window);
    return 0;
}
