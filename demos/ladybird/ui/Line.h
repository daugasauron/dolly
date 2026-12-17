/*
 * Ladybird's frontend on Dolly's whitney: the address line's text being edited.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#pragma once

#include <AK/ByteString.h>
#include <AK/StringView.h>
#include <AK/Vector.h>

namespace Ladybird {

class Line {
public:
    // The line holding the text, all of it selected (an edit begins so: typing replaces it).
    void begin(StringView text);
    // The typed text in place of the selection, or at the cursor.
    void insert(StringView text);
    void backspace();
    void erase();
    void left();
    void right();
    void home();
    void end();
    void select_all() { m_selected = true; }

    ByteString text() const;
    // The text before the cursor (where the cursor is drawn).
    ByteString before_cursor() const;
    bool selected() const { return m_selected; }

private:
    void replace_selection();

    Vector<u32> m_code_points;
    size_t m_cursor { 0 };
    bool m_selected { false };
};

}
