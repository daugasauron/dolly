/*
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include <AK/StringBuilder.h>
#include <AK/Utf8View.h>
#include <UI/Dolly/Line.h>

namespace Ladybird {

static ByteString utf8(ReadonlySpan<u32> code_points)
{
    StringBuilder builder;
    for (auto code_point : code_points)
        builder.append_code_point(code_point);
    return builder.to_byte_string();
}

void Line::begin(StringView text)
{
    m_code_points.clear();
    for (auto code_point : Utf8View { text })
        m_code_points.append(code_point);
    m_cursor = m_code_points.size();
    m_selected = true;
}

void Line::replace_selection()
{
    if (!m_selected)
        return;
    m_code_points.clear();
    m_cursor = 0;
    m_selected = false;
}

void Line::insert(StringView text)
{
    replace_selection();
    for (auto code_point : Utf8View { text }) {
        if (code_point < 0x20 || code_point == 0x7F)
            continue;
        m_code_points.insert(m_cursor++, code_point);
    }
}

void Line::backspace()
{
    if (m_selected)
        return replace_selection();
    if (m_cursor > 0)
        m_code_points.remove(--m_cursor);
}

void Line::erase()
{
    if (m_selected)
        return replace_selection();
    if (m_cursor < m_code_points.size())
        m_code_points.remove(m_cursor);
}

void Line::left()
{
    m_selected = false;
    if (m_cursor > 0)
        --m_cursor;
}

void Line::right()
{
    m_selected = false;
    if (m_cursor < m_code_points.size())
        ++m_cursor;
}

void Line::home()
{
    m_selected = false;
    m_cursor = 0;
}

void Line::end()
{
    m_selected = false;
    m_cursor = m_code_points.size();
}

ByteString Line::text() const
{
    return utf8(m_code_points);
}

ByteString Line::before_cursor() const
{
    return utf8(m_code_points.span().slice(0, m_cursor));
}

}
