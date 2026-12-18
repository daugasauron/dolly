/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/CharacterTypes.h>
#include <AK/Utf8View.h>
#include <UI/Dolly/Keys.h>

namespace Ladybird {

struct Name {
    StringView dom;
    StringView web;
};

// The DOM's names of keys that type nothing, as LibWeb's key codes name them.
static constexpr Name named_keys[] = {
    { "ArrowLeft"sv, "Left"sv }, { "ArrowRight"sv, "Right"sv }, { "ArrowUp"sv, "Up"sv }, { "ArrowDown"sv, "Down"sv },
    { "Enter"sv, "Return"sv }, { "Backspace"sv, "Backspace"sv }, { "Tab"sv, "Tab"sv }, { "Escape"sv, "Escape"sv },
    { "Delete"sv, "Delete"sv }, { "Insert"sv, "Insert"sv }, { "Home"sv, "Home"sv }, { "End"sv, "End"sv },
    { "PageUp"sv, "PageUp"sv }, { "PageDown"sv, "PageDown"sv }, { "CapsLock"sv, "CapsLock"sv },
    { "NumLock"sv, "NumLock"sv }, { "ScrollLock"sv, "ScrollLock"sv }, { "Pause"sv, "PauseBreak"sv },
    { "PrintScreen"sv, "PrintScreen"sv }, { "ContextMenu"sv, "Menu"sv }, { "AltGraph"sv, "AltGr"sv },
};

// Keys by their place, where `key` names none of LibWeb's (a modifier's side, a letter typed with AltGr).
static constexpr Name codes[] = {
    { "ShiftLeft"sv, "LeftShift"sv }, { "ShiftRight"sv, "RightShift"sv }, { "ControlLeft"sv, "LeftControl"sv },
    { "ControlRight"sv, "RightControl"sv }, { "AltLeft"sv, "LeftAlt"sv }, { "AltRight"sv, "RightAlt"sv },
    { "MetaLeft"sv, "LeftSuper"sv }, { "MetaRight"sv, "RightSuper"sv }, { "Space"sv, "Space"sv },
    { "Minus"sv, "-"sv }, { "Equal"sv, "="sv }, { "BracketLeft"sv, "["sv }, { "BracketRight"sv, "]"sv },
    { "Backslash"sv, "\\"sv }, { "Semicolon"sv, ";"sv }, { "Quote"sv, "'"sv }, { "Backquote"sv, "`"sv },
    { "Comma"sv, ","sv }, { "Period"sv, "."sv }, { "Slash"sv, "/"sv },
};

Web::UIEvents::KeyCode key_code_from_dom(StringView key, StringView code)
{
    using Web::UIEvents::key_code_from_string;
    for (auto const& name : named_keys) {
        if (key == name.dom)
            return key_code_from_string(name.web);
    }
    if (key.length() >= 2 && key.length() <= 3 && key[0] == 'F' && is_ascii_digit(key[1]))
        return key_code_from_string(key);
    if (key == " "sv)
        return Web::UIEvents::Key_Space;
    if (key.length() == 1) {
        char character = to_ascii_uppercase(key[0]);
        if (auto found = key_code_from_string({ &character, 1 }); found != Web::UIEvents::Key_Invalid)
            return found;
    }
    for (auto const& name : codes) {
        if (code == name.dom)
            return key_code_from_string(name.web);
    }
    if (code.length() == 4 && code.starts_with("Key"sv))
        return key_code_from_string(code.substring_view(3));
    if (code.length() == 6 && code.starts_with("Digit"sv))
        return key_code_from_string(code.substring_view(5));
    return Web::UIEvents::Key_Invalid;
}

u32 code_point_from_dom(StringView key)
{
    Utf8View view { key };
    if (view.length() != 1)
        return 0;
    return *view.begin();
}

Web::UIEvents::KeyModifier modifiers_from_whitney(u32 modifiers)
{
    unsigned result = Web::UIEvents::Mod_None;
    if (modifiers & 1)
        result |= Web::UIEvents::Mod_Shift;
    if (modifiers & 2)
        result |= Web::UIEvents::Mod_Ctrl;
    if (modifiers & 4)
        result |= Web::UIEvents::Mod_Alt;
    if (modifiers & 8)
        result |= Web::UIEvents::Mod_Super;
    return static_cast<Web::UIEvents::KeyModifier>(result);
}

}
