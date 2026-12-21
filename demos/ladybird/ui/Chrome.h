/*
 * The browser's chrome as Qt's frontend has it (tabs, toolbar, menus, find bar, dialogs), drawn with
 * Dear ImGui in the terminal's palette and font (Iosevka: whitney-fonts' where the image has it, else
 * the terminal's own), flat and square; Ladybird's
 * own actions and menus (LibWebView) as ImGui's buttons and menus.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <LibWebView/Menu.h>
#include <imgui.h>

namespace Ladybird::Chrome {

// An icon: Iosevka's Nerd Font icon (Font Awesome's code point) where the image has whitney-fonts,
// else a character the terminal's Iosevka has.
struct Icon {
    char const* nerd;
    char const* plain;
};
inline constexpr Icon BACK { "\uf060", "←" };
inline constexpr Icon FORWARD { "\uf061", "→" };
inline constexpr Icon RELOAD { "\uf01e", "↻" };
inline constexpr Icon MENU { "\uf0c9", "☰" };
inline constexpr Icon STAR { "\uf005", "★" };
inline constexpr Icon STAR_EMPTY { "\uf006", "☆" };
inline constexpr Icon UP { "\uf077", "↑" };
inline constexpr Icon DOWN { "\uf078", "↓" };
inline constexpr Icon CLOSE { "\uf00d", "✕" };
inline constexpr Icon FOLDER { "\uf07b", "▸" };

// The terminal's colours, RGB.
inline constexpr u32 GROUND = 0x262626, DEEP = 0x1A1A1A, RAISED = 0x363636, TEXT = 0xE8E3D7, QUIET = 0x77736C, ACCENT = 0xF2D45C;

// The font (once) and the style, at the window's scale.
void set_style(float scale);
// The icon's text in the font the chrome loaded.
char const* glyph(Icon const&);
// A toolbar button showing the icon, square and as tall as a field: whether it was pressed.
bool icon_button(Icon const&);
// The action as a toolbar button showing the icon, the action's text its tooltip; inactive where it is.
void button(Icon const&, WebView::Action&);
// The action as a menu item (ticked where it is checkable), which activates it as Qt's does: one of
// a radio group (`radio`) stays ticked, another checkable one toggles.
void item(WebView::Action&, char const* shortcut = nullptr, bool radio = false);
// The menu's items: actions, submenus, separators.
void items(WebView::Menu&);
// The menu as a submenu of the one open.
void submenu(WebView::Menu&);

}
