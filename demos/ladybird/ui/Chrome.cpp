/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/ByteString.h>
#include <UI/Dolly/Chrome.h>

namespace Ladybird::Chrome {

static constexpr char const* FONT = "/usr/share/fonts/iosevka-term-nerd/IosevkaTermNerdFontMono-Regular.ttf";
static constexpr float FONT_SIZE = 16;

static ImVec4 colour(u32 rgb, float alpha = 1)
{
    return { ((rgb >> 16) & 0xFF) / 255.0f, ((rgb >> 8) & 0xFF) / 255.0f, (rgb & 0xFF) / 255.0f, alpha };
}

void set_style(float scale)
{
    auto& io = ImGui::GetIO();
    if (io.Fonts->Fonts.empty() && !io.Fonts->AddFontFromFileTTF(FONT, FONT_SIZE))
        io.Fonts->AddFontDefault();

    ImGuiStyle style;
    style.WindowRounding = style.ChildRounding = style.FrameRounding = style.PopupRounding = 0;
    style.ScrollbarRounding = style.GrabRounding = style.TabRounding = 0;
    style.WindowBorderSize = style.FrameBorderSize = style.TabBorderSize = 0;
    style.PopupBorderSize = 1;
    style.TabBarBorderSize = 1;
    style.TabBarOverlineSize = 2;
    style.WindowPadding = { 6, 4 };
    style.FramePadding = { 8, 5 };
    style.ItemSpacing = { 4, 4 };
    style.ItemInnerSpacing = { 6, 4 };
    style.WindowMinSize = { 1, 1 };

    auto* c = style.Colors;
    for (int i = 0; i < ImGuiCol_COUNT; ++i)
        c[i] = colour(TEXT);
    c[ImGuiCol_Text] = colour(TEXT);
    c[ImGuiCol_TextDisabled] = colour(QUIET);
    c[ImGuiCol_WindowBg] = c[ImGuiCol_ChildBg] = colour(GROUND);
    c[ImGuiCol_PopupBg] = colour(DEEP);
    c[ImGuiCol_Border] = colour(QUIET, 0.6f);
    c[ImGuiCol_BorderShadow] = colour(0, 0);
    c[ImGuiCol_FrameBg] = c[ImGuiCol_FrameBgActive] = colour(DEEP);
    c[ImGuiCol_FrameBgHovered] = colour(0x202020);
    c[ImGuiCol_Button] = colour(GROUND, 0);
    c[ImGuiCol_ButtonHovered] = c[ImGuiCol_Header] = c[ImGuiCol_HeaderHovered] = colour(RAISED);
    c[ImGuiCol_ButtonActive] = c[ImGuiCol_HeaderActive] = colour(0x444444);
    c[ImGuiCol_Separator] = c[ImGuiCol_SeparatorHovered] = c[ImGuiCol_SeparatorActive] = colour(QUIET, 0.6f);
    c[ImGuiCol_CheckMark] = colour(ACCENT);
    c[ImGuiCol_Tab] = c[ImGuiCol_TabDimmed] = colour(DEEP);
    c[ImGuiCol_TabHovered] = colour(RAISED);
    c[ImGuiCol_TabSelected] = c[ImGuiCol_TabDimmedSelected] = colour(GROUND);
    c[ImGuiCol_TabSelectedOverline] = c[ImGuiCol_TabDimmedSelectedOverline] = colour(ACCENT);
    c[ImGuiCol_TextSelectedBg] = colour(ACCENT, 0.35f);
    c[ImGuiCol_ScrollbarBg] = colour(DEEP);
    c[ImGuiCol_ScrollbarGrab] = c[ImGuiCol_ScrollbarGrabHovered] = c[ImGuiCol_ScrollbarGrabActive] = colour(QUIET);
    c[ImGuiCol_ModalWindowDimBg] = colour(0, 0.4f);
    c[ImGuiCol_NavCursor] = colour(ACCENT);

    style.ScaleAllSizes(scale);
    style.FontSizeBase = FONT_SIZE;
    style.FontScaleDpi = scale;
    ImGui::GetStyle() = style;
}

void button(char const* icon, WebView::Action& action)
{
    ImGui::PushID(&action);
    ImGui::BeginDisabled(!action.enabled());
    if (ImGui::Button(icon))
        action.activate();
    ImGui::EndDisabled();
    ImGui::SetItemTooltip("%s", ByteString { action.text() }.characters());
    ImGui::PopID();
}

void item(WebView::Action& action, char const* shortcut, bool radio)
{
    if (!action.visible())
        return;
    ImGui::PushID(&action);
    ByteString text { action.text() };
    bool checkable = action.is_checkable();
    if (ImGui::MenuItem(text.characters(), shortcut, checkable && action.checked(), action.enabled())) {
        if (checkable)
            action.set_checked(radio || !action.checked());
        action.activate();
    }
    ImGui::PopID();
}

void items(WebView::Menu& menu)
{
    // LibWebView's radio groups (Menu::create_group: colour scheme, contrast, motion, user agent) are
    // its menus of checkable actions alone; its toggles stand among actions that are not.
    bool radio = true, any = false;
    for (auto& entry : menu.items()) {
        if (auto* action = entry.get_pointer<NonnullRefPtr<WebView::Action>>()) {
            any = true;
            radio = radio && (*action)->is_checkable();
        }
    }
    radio = radio && any;
    for (auto& entry : menu.items()) {
        entry.visit(
            [&](NonnullRefPtr<WebView::Action>& action) { item(*action, nullptr, radio); },
            [](NonnullRefPtr<WebView::Menu>& child) { submenu(*child); },
            [](WebView::Separator) { ImGui::Separator(); });
    }
}

void submenu(WebView::Menu& menu)
{
    if (!menu.visible())
        return;
    ImGui::PushID(&menu);
    if (ImGui::BeginMenu(ByteString { menu.title() }.characters())) {
        items(menu);
        ImGui::EndMenu();
    }
    ImGui::PopID();
}

}
