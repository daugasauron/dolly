/*
 * Ladybird's frontend on Dolly's whitney: a key as the browser names it (whitney's KEY record, its DOM
 * `key` and `code`) as LibWeb's key code, and whitney's modifiers as LibWeb's.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/StringView.h>
#include <LibWeb/UIEvents/KeyCode.h>

namespace Ladybird {

// The key's code: its `key` where that names one (Enter, ArrowLeft, a letter, a symbol), else its
// `code`, the key's place on the keyboard (KeyA, Digit1, Minus).
Web::UIEvents::KeyCode key_code_from_dom(StringView key, StringView code);

// The character the key types: its `key` where that is one character, else 0.
u32 code_point_from_dom(StringView key);

// whitney's modifiers (1 Shift, 2 Control, 4 Alt, 8 Super).
Web::UIEvents::KeyModifier modifiers_from_whitney(u32 modifiers);

}
